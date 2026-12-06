extends SceneTree

## T313: Gruppen stimmen sich ab - einer greift an, die anderen flankieren (lokale KI, Seed 1337, kleine Welt, Nacht; den Hub prueft
## procworld-server/tools/t313_test.py). Zeit in festen Schritten (Creatures.advance), Spieler = Fusspunkt, Treffer am Spieler ueber das Signal
## attack_struck (hit = Herz abgezogen), Treffer an der Kreatur ueber Creatures.hit wie der Nahkampf des Spielers.
##  A Drei Nachtkreaturen, Spieler steht 8 s, geht 6 s seitlich (3 m/s), steht 8 s, geht 6 s zurueck: kleinster Winkelabstand der drei (alle jagend,
##    <= 8 m) im Mittel >= 90 Grad; nie mehr als 2 verschiedene Kreaturen treffen in derselben Sekunde; Rollenwechsel nach Zeit alle 4-6 s (role_log).
##  B Angreifer getroffen: <= 1 s spaeter ist ein anderer Angreifer.
##  C Grenzfall zwei Arten (2 Nachtkreaturen + 2 Schattenwoelfe): je Art eine eigene Gruppe, keine Rolle quer.
## Gegenprobe: am alten Stand (ohne Gruppen) rot (Winkel, Treffer, Rollen).
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
const DT := 1.0 / 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func at(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

## Flacher, trockener Platz: im Umkreis 16 m hoechstens 0,4 m Hoehenunterschied je 1 m, kein Wasser, keine Ruine.
func flat_spot(from: Vector2) -> Vector2:
	var best := Vector2(INF, INF)
	var best_v := 1e9
	for r in range(20, 400, 12):
		for k in 24:
			var c := from + Vector2.from_angle(TAU * k / 24.0) * r
			var v := 0.0
			var ok := true
			for gx in range(-16, 17, 4):
				for gz in range(-16, 17, 4):
					var q := c + Vector2(gx, gz)
					if f.above_water_at(q.x, q.y) < 1.0 or w.ruins.push_out(q, f.height_at(q.x, q.y), 1.0, 1.0, 0.3).distance_to(q) > 0.01:
						ok = false
					v = maxf(v, absf(f.height_at(q.x, q.y) - f.height_at(c.x, c.y)) / maxf(Vector2(gx, gz).length(), 1.0))
			if ok and v < best_v:
				best_v = v
				best = c
		if best_v < 0.15:
			break
	print("INFO Platz %s, Gefaelle %.2f" % [str(best), best_v])
	return best

func pick_n(kind: StringName, n: int) -> Array:
	var out := []
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == kind and out.size() < n:
			out.append(i)
	return out

func park_others(keep: Array) -> void:
	for i in cs.list.size():
		if not (i in keep):
			var cr: Dictionary = cs.list[i]
			cr["state"] = &"dead"
			cr["respawn"] = 1e9

func setup(i: int, home: Vector2, start: Vector2) -> Dictionary:
	var cr: Dictionary = cs.list[i]
	cr["home"] = at(home)
	cr["pos"] = at(start)
	cr["state"] = &"rest"
	cr["atk"] = &""
	cr["t"] = 0.0
	cr["cd"] = 0.0
	cr["hp"] = Creatures.max_hp(cr)
	cr.erase("path")
	for key in ["arc_side", "arc_n", "arc_next", "pause", "n_atk", "feint", "feinted", "prov", "prov_s", "flee", "regen", "regen_t", "last_seen", "ch", "role", "slot"]:
		cr.erase(key)
	return cr


func run(secs: float, pp: Vector3, fn: Callable = Callable()) -> float:
	var t := 0.0
	while t < secs - 1e-6:
		cs.advance(DT, pp, [])
		w.vitals.hearts = w.vitals.max_hearts
		t += DT
		if fn.is_valid() and fn.call(t):
			break
	return t


var hits: Array = []
var tnow := 0.0

var pnow := Vector3(INF, 0, INF)

## Schlag in Reichweite (wie der Treffer in _attack_step: ATTACK_R * STRIKE_REACH, ohne Licht/Wand) - das Herz zieht vitals nur ausserhalb der
## Unverwundbarkeit nach einem Treffer ab, darum zaehlt der Schlag selbst, nicht das Herz.
func _on_struck(i: int, _hit: bool) -> void:
	var cp: Vector3 = cs.list[i]["pos"]
	if is_finite(pnow.x) and Vector2(cp.x - pnow.x, cp.z - pnow.z).length() <= Creatures.ATTACK_R * Creatures.STRIKE_REACH:
		hits.append([tnow, i])

func role(i: int) -> String:
	return String(cs.list[i].get("role", &""))

func _initialize() -> void:
	Creatures.test_dodge = 0.0
	ToolGuard.watch(self, 500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	cs = w.creatures
	f = w.terrain
	cs.process_mode = Node.PROCESS_MODE_DISABLED
	w.wildlife.set_process(false)
	cs.night = 1.0
	cs.attack_struck.connect(_on_struck)
	var c := flat_spot(Vector2(w.player.global_position.x, w.player.global_position.z))
	var ns := pick_n(&"", 3)
	var ws := pick_n(&"wolf", 2)
	check("Arten vorhanden (3 Nachtkreaturen, 2 Schattenwoelfe)", ns.size() == 3 and ws.size() == 2, "%s %s" % [str(ns), str(ws)])
	if ns.size() < 3:
		quit(1)
		return

	# ---------------- A: drei Nachtkreaturen
	var u := Vector2(1.0, 0.0)
	for k in 3:
		setup(ns[k], c + Vector2(0.0, 2.0 * k - 2.0), c + Vector2(0.0, 2.0 * k - 2.0))
	park_others(ns)
	var pp := at(c + u * 9.0)
	var seps := []
	var t := 0.0
	var plan := [[8.0, Vector2.ZERO], [6.0, Vector2(0.0, 3.0)], [8.0, Vector2.ZERO], [6.0, Vector2(0.0, -3.0)]]
	for ph in plan:
		var tp := 0.0
		while tp < float(ph[0]) - 1e-6:
			var q := Vector2(pp.x, pp.z) + (ph[1] as Vector2) * DT
			pp = at(q)
			pnow = pp
			tnow = t + DT
			cs.advance(DT, pp, [])
			w.vitals.hearts = w.vitals.max_hearts
			for i in ns:   # Leben auffuellen: kein Tod, keine Flucht (T312)
				cs.list[i]["hp"] = Creatures.max_hp(cs.list[i])
			tp += DT
			t += DT
			tnow = t
			var angs := []
			for i in ns:
				var cr: Dictionary = cs.list[i]
				var cp: Vector3 = cr["pos"]
				if cr["state"] == &"chase" and Vector2(cp.x - pp.x, cp.z - pp.z).length() <= 8.0:
					angs.append(atan2(cp.z - pp.z, cp.x - pp.x))
			if angs.size() == 3:
				var m := 1e9
				for a in 3:
					for b in range(a + 1, 3):
						var d := fposmod(float(angs[a]) - float(angs[b]), TAU)
						m = minf(m, rad_to_deg(minf(d, TAU - d)))
				seps.append(m)
	var mean := 0.0
	for s in seps:
		mean += float(s)
	mean = mean / maxf(seps.size(), 1)
	var worst := 0
	for h in hits:
		var ids := {}
		for h2 in hits:
			if float(h2[0]) >= float(h[0]) and float(h2[0]) < float(h[0]) + 1.0 - 1e-9:
				ids[h2[1]] = true
		worst = maxi(worst, ids.size())
	var log: Array = cs.get("role_log") if cs.get("role_log") != null else []
	var sw := []
	var last := -1.0
	for e in log:
		if String(e[3]) == "zeit" and last >= 0.0:
			sw.append(snappedf(float(e[0]) - last, 0.01))
		last = float(e[0])
	print("METRIC A Winkel der drei %.1f Grad (n=%d), %d Schlaege in Reichweite, hoechstens %d Kreaturen je s, Rollenwechsel %s" % [mean, seps.size(), hits.size(), worst, str(sw)])
	check("A Winkelabstand der drei im Mittel >= 90 Grad", seps.size() > 100 and mean >= 90.0, "%.1f Grad (n=%d)" % [mean, seps.size()])
	check("A nie mehr als 2 Kreaturen treffen in derselben Sekunde", hits.size() > 0 and worst <= 2, "%d Schlaege in Reichweite, hoechstens %d Kreaturen je s" % [hits.size(), worst])
	var swok := sw.size() >= 3
	for s in sw:
		swok = swok and float(s) >= 4.0 - 1e-6 and float(s) <= 6.0 + DT + 1e-6
	check("A Rollenwechsel nach Zeit alle 4-6 s (Log)", swok, str(sw))

	# ---------------- B: Angreifer getroffen
	for k in 3:
		setup(ns[k], c + Vector2(0.0, 2.0 * k - 2.0), c + Vector2(6.0, 2.0 * k - 2.0))
	park_others(ns)
	var pb := at(c + u * 9.0)
	var found := [-1]   # Lambdas fangen Werte ein: Ergebnis ueber ein Array
	run(12.0, pb, func(tt):
		for i in ns:
			var cp: Vector3 = cs.list[i]["pos"]
			if role(i) == "atk" and Vector2(cp.x - pb.x, cp.z - pb.z).length() <= Creatures.ATTACK_R + 0.3:
				found[0] = i
				return true
		return false)
	var atk: int = found[0]
	if atk < 0:
		for i in ns:
			var cq: Vector3 = cs.list[i]["pos"]
			print("INFO B %d %s %s d=%.2f atk=%s pause=%s" % [i, role(i), cs.list[i]["state"], Vector2(cq.x - pb.x, cq.z - pb.z).length(), cs.list[i]["atk"], str(cs.list[i].get("pause", 0))])
	check("B ein Angreifer steht in Schlagweite (Aufbau)", atk >= 0, str(atk))
	var st := [-1.0]
	if atk >= 0:
		cs.hit(atk, 1.0, pb)
		run(1.0, pb, func(tt):
			for i in ns:
				if i != atk and role(i) == "atk":
					st[0] = tt
					return true
			return false)
	var stepped: float = st[0]
	print("METRIC B anderer Angreifer nach %.2f s" % stepped)
	check("B Angreifer getroffen: <= 1 s spaeter ist ein anderer Angreifer", stepped >= 0.0 and stepped <= 1.0 + 1e-6, "%.2f s" % stepped)

	# ---------------- C: zwei Arten
	if ws.size() == 2:
		var keep := [ns[0], ns[1], ws[0], ws[1]]
		setup(ns[0], c + Vector2(0.0, -4.0), c + Vector2(0.0, -4.0))
		setup(ns[1], c + Vector2(2.0, -4.0), c + Vector2(2.0, -4.0))
		setup(ws[0], c + Vector2(0.0, 4.0), c + Vector2(0.0, 4.0))
		setup(ws[1], c + Vector2(2.0, 4.0), c + Vector2(2.0, 4.0))
		park_others(keep)
		var pcx := at(c + u * 8.0)
		var bad := [0]
		var kinds := {}
		run(10.0, pcx, func(tt):
			var pk = cs.get("packs")
			if pk != null:
				for key in pk:
					kinds[String(key)] = true
			for grp in [[ns[0], ns[1]], [ws[0], ws[1]]]:
				var rl := []
				for i in grp:
					if role(i) != "":
						rl.append(role(i))
				if rl.size() > 0 and rl.count("atk") != 1:
					bad[0] += 1
			return false)
		var ks := kinds.keys()
		ks.sort()
		print("METRIC C Gruppen %s, Takte ohne genau einen Angreifer je Art %d" % [str(ks), bad[0]])
		check("C zwei Arten: je Art eine eigene Gruppe mit genau einem Angreifer", ks == ["", "wolf"] and bad[0] == 0, "%s / %d" % [str(ks), bad[0]])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
