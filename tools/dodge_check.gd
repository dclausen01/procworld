extends SceneTree

## T161: Gegner reagieren auf den Bogen (lokal, echte Pfeile ueber Bow.fire). Ausweichquote je Art ueber 200 Schuesse aus 15 m (Tabelle +-5 Prozentpunkte),
## Seitschritt 0,8 m, der Pfeil fliegt weiter; kein Ausweichen im Schlaf (Waechter dormant) und in der Erholung (Steinlaeufer): 0 von 50, Gegenprobe wach/erholt.
## Riese: Treffer aus 20 m -> Wurf mit Ring am Ort des Schuetzen, Einschlag nach 1,2 s +-0,2, 8 Viertel, wer stehen bleibt; Gegenprobe 2,5 m zur Seite -> 0;
## unter 12 m kein Wurf; hoechstens ein Wurf je 4 s (Zeiten im Bericht). Aufruf ueber tools/dodge_check.sh (danach Hub-Test und Koop).
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
var bow: Bow
var clock := 0.0
var rocks: Array = []        ## [Zeit, Index, getroffen]
var throw_starts: Array = [] ## [Zeit]
const DT := 1.0 / 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

func fly_out() -> void:
	var n := 0
	while not bow.flights.is_empty() and n < 600:
		bow.advance(DT)
		n += 1

static func aim(from: Vector3, to: Vector3, v: float) -> Vector3:
	var d := to - from
	var t := Vector2(d.x, d.z).length() / v
	return (d + Vector3(0, 0.5 * Bow.ARROW_G * t * t, 0)).normalized()

## Ebenste trockene Stelle: Mitte mit der kleinsten groessten Abweichung des Bodens im Umkreis von 20 m (Raster 8 m).
func flat_spot() -> Vector2:
	var half: float = f.config.size_m * 0.5
	var best := Vector2.INF
	var best_s := 1e9
	var x := -half + 40.0
	while x < half - 40.0:
		var z := -half + 40.0
		while z < half - 40.0:
			if f.above_water_at(x, z) > 1.0:
				var h := f.height_at(x, z)
				var worst := 0.0
				for a in 12:
					for r in [5.0, 10.0, 15.0, 20.0]:
						var q := Vector2(x, z) + Vector2(cos(a * TAU / 12.0), sin(a * TAU / 12.0)) * float(r)
						worst = maxf(worst, absf(f.height_at(q.x, q.y) - h) + (10.0 if f.above_water_at(q.x, q.y) < 1.0 else 0.0))
					if worst >= best_s:
						break
				if worst < best_s:
					best_s = worst
					best = Vector2(x, z)
			z += 8.0
		x += 8.0
	print("INFO ebenste Stelle %s, groesste Abweichung %.2f m in 20 m" % [str(best), best_s])
	return best

func put(i: int, p: Vector2, state: StringName, atk: StringName = &"") -> void:
	var cr: Dictionary = cs.list[i]
	cr["pos"] = ground(p)
	cr["home"] = cr["pos"]
	cr["state"] = state
	cr["atk"] = atk
	cr["at"] = 0.0
	cr["cd"] = 0.0
	cr["t"] = 5.0
	cr["hp"] = Creatures.max_hp(cr)
	cr["scent"] = -1.0

func body_h(i: int) -> float:
	match Creatures.kind_of(cs.list[i]):
		&"runner", &"wolf":
			return 0.6
		&"guard":
			return 1.3
		&"giant":
			return 2.2
	return 1.0

## n Pfeile aus `dist` m auf Kreatur i (rundum verteilt), vor jedem Schuss Zustand gesetzt. Gibt [ausgewichen, getroffen, Seitschritte].
func volley(i: int, n: int, L: Vector2, state: StringName, atk: StringName = &"", dist := 15.0) -> Array:
	var dodged := 0
	var hits := 0
	var steps := []
	for k in n:
		put(i, L, state, atk)
		if Creatures.is_guard(cs.list[i]) and state == &"dormant":
			var g: Dictionary = cs.guard_groups[cs.list[i]["site"]]
			g["awake"] = false
			g["aggro"] = false
		var ang := float(k) * 0.37
		var target: Vector3 = (cs.list[i]["pos"] as Vector3) + Vector3(0, body_h(i), 0)
		var sp := L + Vector2(cos(ang), sin(ang)) * dist
		var from := ground(sp) + Vector3(0, 1.6, 0)
		bow.log.clear()
		w.inventory.items[&"arrow"] = 1
		bow.fire(from, aim(from, target, Bow.speed_of(1.0)), 1.0)
		fly_out()
		var dg := bow.log.filter(func(e): return e["what"] == "dodged" and e["i"] == i)
		var ht := bow.log.filter(func(e): return e["what"] == "creature" and e["i"] == i)
		if not dg.is_empty():
			dodged += 1
			steps.append(Vector2(cs.list[i]["pos"].x - L.x, cs.list[i]["pos"].z - L.y).length())
		hits += ht.size()
	return [dodged, hits, steps]

func run(secs: float, ppos: Vector3) -> void:
	var t := 0.0
	while t < secs - 1e-9:
		w.vitals.invuln = maxf(w.vitals.invuln - DT, 0.0)
		cs.advance(DT, ppos, [])
		clock += DT
		t += DT

func shoot_at(i: int, from: Vector3) -> void:
	var target: Vector3 = (cs.list[i]["pos"] as Vector3) + Vector3(0, body_h(i), 0)
	w.inventory.items[&"arrow"] = 1
	bow.log.clear()
	bow.fire(from, aim(from, target, Bow.speed_of(1.0)), 1.0)
	fly_out()

func _initialize() -> void:
	Creatures.test_variant = 1   # Grundwerte (Variante B)
	ToolGuard.watch(self, 500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.hand.set_process(false)
	cs = w.creatures
	cs.set_process(false)
	f = w.terrain
	bow = w.bow
	bow.set_process(false)
	bow.wildlife = null
	bow.ponies = null
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	cs.vegetation = null
	cs.ruins = null
	cs.builder = null
	cs.rock_landed.connect(func(i, _p, hurt): rocks.append([clock, i, hurt]))
	cs.attack_started.connect(func(i): if cs.list[i]["atk"] == &"throw": throw_starts.append(clock))
	var L := flat_spot()
	check("ebene, freie Flaeche (22 m Umkreis) gefunden", L != Vector2.INF, str(L))
	w.player.place_at(L.x + 300.0, L.y)   # Spieler weit weg: kein Aufsammeln, keine Angriffe
	var pick := {}
	for i in cs.list.size():
		var k: StringName = Creatures.kind_of(cs.list[i])
		if not pick.has(k):
			pick[k] = i
	for i in cs.list.size():
		cs.list[i]["state"] = &"dead"   # alle anderen aus dem Weg (stehen nicht in der Schusslinie)
		cs.list[i]["respawn"] = 1e9
	cs.night = 1.0

	# --- Ausweichquote je Art ---
	var table := {&"": [25, "Nachtkreatur"], &"runner": [33, "Steinlaeufer"], &"guard": [25, "Waechter"], &"wolf": [45, "Schattenwolf"], &"giant": [5, "Bergriese"]}   # T437: Riese 0 -> 5 %
	for k: StringName in table:
		var i: int = pick[k]
		var r := volley(i, 200, L, &"chase")
		var q: float = float(r[0]) / 2.0
		var st: Array = r[2]
		var smin := 99.0
		var smax := 0.0
		for s in st:
			smin = minf(smin, s)
			smax = maxf(smax, s)
		print("METRIC ausweichen %s %d von 200 = %.1f %% (Tabelle %d %%), Treffer %d, Seitschritt %.2f..%.2f m" % [table[k][1], r[0], q, table[k][0], r[1], smin if st.size() > 0 else 0.0, smax])
		check("T161 Ausweichquote %s %d %% +-5 (200 Pfeile, jeder kam an)" % [table[k][1], table[k][0]], absf(q - table[k][0]) <= 5.0 and r[0] + r[1] == 200, "%.1f %%, %d + %d" % [q, r[0], r[1]])
		if r[0] > 0:
			check("T161 %s: Seitschritt 0,8 m" % table[k][1], absf(smin - 0.8) < 0.02 and absf(smax - 0.8) < 0.02, "%.2f..%.2f" % [smin, smax])
		cs.list[i]["state"] = &"dead"

	# --- Schlaf und Erholung ---
	var gi_: int = pick[&"guard"]
	var sleep := volley(gi_, 50, L, &"dormant")
	var awake := volley(gi_, 50, L, &"idle")
	cs.list[gi_]["state"] = &"dead"
	var ri: int = pick[&"runner"]
	var rec := volley(ri, 50, L, &"chase", &"recover")
	var fresh := volley(ri, 50, L, &"chase")
	cs.list[ri]["state"] = &"dead"
	print("METRIC schlaf %d/50 ausgewichen (%d Treffer), erholung %d/50 (%d Treffer); gegenprobe wach %d/50, erholt %d/50" % [sleep[0], sleep[1], rec[0], rec[1], awake[0], fresh[0]])
	check("T161 kein Ausweichen im Schlaf (Waechter dormant): 0 von 50, alle 50 treffen", sleep[0] == 0 and sleep[1] == 50, "%d / %d" % [sleep[0], sleep[1]])
	check("T161 kein Ausweichen in der Erholung (Steinlaeufer): 0 von 50, alle 50 treffen", rec[0] == 0 and rec[1] == 50, "%d / %d" % [rec[0], rec[1]])
	check("Gegenprobe: wach (Waechter) und erholt (Steinlaeufer) -> Ausweichen kommt vor", awake[0] > 0 and fresh[0] > 0, "%d / %d" % [awake[0], fresh[0]])

	# --- Riese: Felswurf ---
	var gi: int = pick[&"giant"]
	var vit: Vitals = w.vitals
	var P := L + Vector2(20.0, 0.0)
	var pp := ground(P)
	run(Creatures.TH_CD, Vector3(INF, 0, INF))   # Wurfpause aus den 200 Schuessen oben abwarten
	put(gi, L, &"rest")
	cs.list[gi]["dbag"] = []
	var nodge: Array = []
	nodge.resize(100)
	nodge.fill(false)
	cs.list[gi]["dbag"] = nodge   # T437: der Riese weicht jetzt zu 5 % aus - dieser Teil prueft den Felswurf, nicht das Ausweichen: Beutel ohne Treffer-Verfehlen
	vit.restore()
	vit.invuln = 0.0
	run(0.1, pp)
	var t_hit := clock
	shoot_at(gi, pp + Vector3(0, 1.6, 0))
	var q0 := vit.quarters
	var mid := {}
	rocks.clear()
	var t := 0.0
	while rocks.is_empty() and t < 3.0:
		run(DT, pp)
		t += DT
		if mid.is_empty() and t >= 0.6:
			mid = cs.throw_state(gi)
	var warn: float = rocks[0][0] - t_hit if not rocks.is_empty() else -1.0
	var lost := q0 - vit.quarters
	print("METRIC wurf aus 20 m: Ring %s bei (%.1f, %.1f) (Spieler %.1f, %.1f), Einschlag nach %.2f s, %d Viertel" % [str(mid.get("ring", false)), float(mid.get("x", 0)), float(mid.get("z", 0)), P.x, P.y, warn, lost])
	check("T161 Riese aus 20 m getroffen -> Wurf, Ring am Ort des Schuetzen sichtbar", not mid.is_empty() and mid["on"] and mid["ring"] and Vector2(mid["x"], mid["z"]).distance_to(P) < 0.05, str(mid))
	check("T161 Vorwarnung 1,20 s +-0,2 bis zum Einschlag", absf(warn - 1.2) <= 0.2, "%.2f s" % warn)
	check("T161 stehen geblieben: 8 Viertel", lost == 8 and not rocks.is_empty() and rocks[0][2], "%d" % lost)
	# Gegenprobe 2,5 m zur Seite
	run(Creatures.TH_CD, pp)
	put(gi, L, &"rest")
	vit.restore()
	vit.invuln = 0.0
	shoot_at(gi, pp + Vector3(0, 1.6, 0))
	var side := ground(P + Vector2(0.0, 2.5))
	rocks.clear()
	t = 0.0
	while rocks.is_empty() and t < 3.0:
		run(DT, side)
		t += DT
	print("METRIC gegenprobe 2,5 m zur seite: Einschlag %s, %d Viertel" % [str(not rocks.is_empty()), 16 - vit.quarters if vit.max_hearts == 4 else 12 - vit.quarters])
	check("Gegenprobe: 2,5 m zur Seite -> 0 Viertel (der Fels kam)", not rocks.is_empty() and not rocks[0][2] and vit.quarters == vit.max_hearts * 4, "%d" % vit.quarters)
	# hoechstens ein Wurf je 4 s: sechs Treffer im Sekundentakt
	run(Creatures.TH_CD, pp)
	put(gi, L, &"rest")
	throw_starts.clear()
	var t0 := clock
	var hit_times := []
	for k in 6:
		vit.restore()
		vit.invuln = 0.0
		hit_times.append(snappedf(clock - t0, 0.01))
		shoot_at(gi, pp + Vector3(0, 1.6, 0))
		run(1.0, pp)
	var rel := throw_starts.map(func(x): return snappedf(x - t0, 0.01))
	var gaps := []
	for k in range(1, rel.size()):
		gaps.append(snappedf(rel[k] - rel[k - 1], 0.01))
	print("METRIC wuerfe: Treffer bei %s s, Wurfbeginn bei %s s, Abstaende %s s" % [str(hit_times), str(rel), str(gaps)])
	check("T161 hoechstens ein Wurf je 4 s (6 Treffer in 6 s -> 2 Wuerfe, Abstand >= 4 s)", rel.size() == 2 and gaps.all(func(g): return g >= 4.0 - 0.02), str(rel))
	# unter 12 m kein Wurf
	run(Creatures.TH_CD, pp)
	put(gi, P + Vector2(-8.0, 0.0), &"rest")
	throw_starts.clear()
	shoot_at(gi, pp + Vector3(0, 1.6, 0))
	var hit8: bool = bow.log.any(func(e): return e["what"] == "creature")
	run(1.0, pp)
	check("T161 unter 12 m (8 m) getroffen: kein Wurf (Nahkampf wie bisher)", hit8 and throw_starts.is_empty(), "Treffer %s, Wuerfe %d" % [str(hit8), throw_starts.size()])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
