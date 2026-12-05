extends SceneTree

## T312: Suchen an der letzten Sichtung, Rueckzug bei wenig Leben (lokale KI, Seed 1337, kleine Welt, Nacht; den Hub prueft
## procworld-server/tools/ai_retreat_test.py). Zeit in festen Schritten (Creatures.advance), Spieler = Fusspunkt, Treffer ueber Creatures.hit wie der
## Nahkampf des Spielers (Pfeil: arrow_hit).
##  A Sichtverlust (8 Richtungen): Spieler weicht seitlich aus und ist dann weg (58 m) - die Nachtkreatur erreicht die letzte Sichtung (<= 2 m, Weg
##    >= 4 m) in 8 von 8 Faellen und sucht dort 8,0 +- 0,5 s.
##  B Nachtkreatur auf 1 von 6 Leben: entfernt sich in 8 s >= 15 m vom Spieler; nach 60 s (Spieler weg) wieder 6 Leben.
##  C Grenzfall Steinlaeufer: genau 25 % (2,5 von 10) flieht, 3 nicht.
##  D Waechter und Riese auf 1 Leben fliehen nicht.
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

func pick(kind: StringName) -> int:
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == kind:
			return i
	return -1

func park_others(keep: int) -> void:
	for i in cs.list.size():
		if i != keep:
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
	for key in ["arc_side", "arc_n", "arc_next", "pause", "n_atk", "feint", "feinted", "prov", "prov_s", "flee", "regen", "regen_t", "last_seen", "ch"]:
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
	var c := flat_spot(Vector2(w.player.global_position.x, w.player.global_position.z))
	var ni := pick(&"")
	var ri := pick(&"runner")
	var gi := pick(&"guard")
	var bi := pick(&"giant")
	check("Arten vorhanden (Nachtkreatur, Steinlaeufer, Waechter, Riese)", ni >= 0 and ri >= 0 and gi >= 0 and bi >= 0, "%d %d %d %d" % [ni, ri, gi, bi])

	# ---------------- A: Sichtverlust
	var reached := 0
	var durs := []
	var ways := []
	for k in 8:
		var u := Vector2.from_angle(TAU * k / 8.0)
		var cr := setup(ni, c, c)
		park_others(ni)
		var pp := at(c + u * 12.0)
		run(0.5, pp)
		for n in 90:   # seitlich ausweichen, 1,5 s mit 4 m/s
			var q := Vector2(pp.x, pp.z) + Vector2(-u.y, u.x) * 4.0 * DT
			pp = at(q)
			run(DT, pp)
		var last := Vector2(pp.x, pp.z)
		var p0: Vector3 = cr["pos"]
		var gone := at(c - u * 58.0)
		var arr := [-1.0]
		var fin := [-1.0]
		var mind := [1e9]
		run(25.0, gone, func(t):
			var cp: Vector3 = cr["pos"]
			mind[0] = minf(mind[0], Vector2(cp.x, cp.z).distance_to(last))
			if arr[0] < 0.0 and cr.has("prov_s") and float(cr["prov_s"]) >= 0.0:
				arr[0] = t
			if arr[0] >= 0.0 and fin[0] < 0.0 and not cr.has("prov"):
				fin[0] = t
				return true
			return false)
		ways.append(snappedf(Vector2(p0.x, p0.z).distance_to(last), 0.1))
		if mind[0] <= 2.0 and fin[0] > 0.0:
			reached += 1
		if arr[0] >= 0.0 and fin[0] > 0.0:
			durs.append(snappedf(fin[0] - arr[0], 0.01))
	print("METRIC A erreicht %d von 8, Weg zur Sichtung %s m, Suchdauer %s s" % [reached, str(ways), str(durs)])
	check("A Sichtverlust: letzte Sichtung (<= 2 m) in 8 von 8 Faellen erreicht", reached == 8, str(reached))
	var wmin := 1e9
	for x in ways:
		wmin = minf(wmin, float(x))
	check("A Weg zur Sichtung >= 4 m", wmin >= 4.0, "%.1f m" % wmin)
	var dok := durs.size() == 8
	for d in durs:
		dok = dok and absf(float(d) - Creatures.PROV_SEARCH_S) <= 0.5
	check("A Suchdauer 8,0 +- 0,5 s", dok, str(durs))

	# ---------------- B: 1 von 6 Leben
	var cb := setup(ni, c, c + Vector2(2.0, 0.0))
	park_others(ni)
	var pc := at(c)
	cb["state"] = &"chase"
	cb["hp"] = 2.0
	cs.hit(ni, 1.0, pc)
	var st0: StringName = cb["state"]
	run(8.0, pc)
	var cp: Vector3 = cb["pos"]
	var d8 := Vector2(cp.x - pc.x, cp.z - pc.z).length()
	run(60.0, Vector3(INF, 0, INF))
	print("METRIC B nach dem Treffer %s, nach 8 s %.2f m vom Spieler, Leben nach 60 s %.1f" % [st0, d8, float(cb["hp"])])
	check("B 1 von 6 Leben: flieht", st0 == &"flee", str(st0))
	check("B entfernt sich in 8 s >= 15 m", d8 >= 15.0, "%.2f m" % d8)
	check("B nach 60 s wieder 6 Leben", float(cb["hp"]) == 6.0, "%.1f" % float(cb["hp"]))

	# ---------------- C: genau 25 %
	for case in [[3.5, &"flee"], [4.0, &"chase"]]:
		var cc := setup(ri, c, c + Vector2(3.0, 0.0))
		park_others(ri)
		cc["hp"] = float(case[0])
		cs.arrow_hit(ri, 1.0, at(c + Vector2(15.0, 0.0)))
		print("METRIC C Steinlaeufer %.1f - 1 -> %.1f, %s" % [float(case[0]), float(cc["hp"]), cc["state"]])
		check("C Steinlaeufer auf %.1f von 10: %s" % [float(case[0]) - 1.0, "flieht" if case[1] == &"flee" else "flieht nicht"], cc["state"] == case[1] or (case[1] == &"chase" and cc["state"] != &"flee"), str(cc["state"]))

	# ---------------- D: Waechter und Riese
	for k2 in [gi, bi]:
		var cd := list_setup(k2, c)
		cd["hp"] = 2.0
		cs.hit(k2, 1.0, at(c + Vector2(1.0, 0.0)))
		run(2.0, at(c + Vector2(2.0, 0.0)))
		print("METRIC D %s 1 Leben -> %s" % [Creatures.kind_of(cd), cd["state"]])
		check("D %s auf 1 Leben flieht nicht (lebt, Leben 1)" % Creatures.kind_of(cd), cd["state"] != &"flee" and cd["state"] != &"dead" and float(cd["hp"]) == 1.0, "%s %.1f" % [cd["state"], float(cd["hp"])])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func list_setup(k: int, c: Vector2) -> Dictionary:
	var cr: Dictionary = cs.list[k]
	if Creatures.is_guard(cr):
		cs.wake_site(cr["site"])
		cr["state"] = &"idle"
		cr["atk"] = &""
		cr["pos"] = cr["home"]
		return cr
	return setup(k, c, c)
