extends SceneTree

## T311: Gegner laufen im Bogen und machen Pausen (lokale KI, Seed 1337, kleine Welt, Nacht; den Hub prueft procworld-server/tools/t311_test.py,
## dort laeuft auch der Messstand ai_metrics.py). Die Zeit laeuft in festen Schritten (Creatures.advance), Spieler = Fusspunkt.
##  A Gleiche Formel wie der Hub: arc_h01 an 25 Stellen = Werte aus creature_sim.arc_h01 (6 Nachkommastellen).
##  B Anlauf: Nachtkreatur und Schattenwolf laufen aus 14 m auf den stehenden Spieler zu - Anteil Bewegung in direkter Linie (< 10 Grad) <= 50 %,
##    solange sie weiter als ARC_FULL entfernt sind (alter Stand 100 %).
##  C Pause: Wolf am stehenden Spieler, 20 s - mittlere Zeit zwischen zwei Bissen >= 1,8 s (alter Stand: Takt W_CD = 1,5 s; die Schwelle 2,2 s gilt
##    fuer das Mittel im Messstand mit ausweichendem Bot, t311_test.py), in der Pause geht er auf Abstand (groesster Abstand >= Ring - 0,3 m).
##  D Antaeuschen: der Wolf steht einmal je Begegnung 0,4 s bei <= 4 m.
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
const DT := 1.0 / 60.0
## Zahlen aus dem Ticket (nicht aus Creatures gelesen, damit die Pruefung auch am alten Stand laeuft - Gegenprobe)
const ARC_FULL := 7.0
const PAUSE_RING := 1.0
const FEINT_R := 4.0
const FEINT_S := 0.4
const PY := "0.550500,0.588281,0.426535,0.360418,0.927855,0.652827,0.623667,0.624216,0.336385,0.808743,0.942779,0.555322,0.676219,0.276738,0.775296,0.759869,0.929732,0.445563,0.246601,0.635538,0.407996,0.190875,0.751522,0.006210,0.351965"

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
	for key in ["arc_side", "arc_n", "arc_next", "pause", "n_atk", "feint", "feinted", "prov", "prov_s"]:
		cr.erase(key)
	return cr

## Anlauf aus 14 m: Anteil der Bewegung in direkter Linie (> ARC_FULL entfernt)
func approach(i: int, c: Vector2) -> float:
	var cr := setup(i, c, c + Vector2(-14.0, 0.0))
	park_others(i)
	var pp := at(c)
	var mv := 0
	var direct := 0
	var t := 0.0
	while t < 8.0:
		var p0: Vector3 = cr["pos"]
		cs.advance(DT, pp, [])
		w.vitals.hearts = w.vitals.max_hearts
		t += DT
		var p1: Vector3 = cr["pos"]
		var d := Vector2(p1.x - p0.x, p1.z - p0.z)
		var to := Vector2(pp.x - p0.x, pp.z - p0.z)
		if d.length() > 1e-4 and cr["atk"] == &"" and to.length() > ARC_FULL:
			mv += 1
			if rad_to_deg(absf(angle_difference(d.angle(), to.angle()))) < 10.0:
				direct += 1
	return 100.0 * direct / maxi(mv, 1)

func _initialize() -> void:
	Creatures.test_dodge = 0.0
	ToolGuard.watch(self, 400.0)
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

	# ---------------- A: gleiche Formel
	var vals := []
	for i in [0, 1, 7, 26, 63]:
		for n in [0, 1, 2, 101, 137]:
			vals.append("%.6f" % float(cs.call("arc_h01", i, n)) if cs.has_method("arc_h01") else "-")
	check("A arc_h01 = creature_sim.arc_h01 (25 Werte)", ",".join(vals) == PY, ",".join(vals.slice(0, 4)))

	var c := flat_spot(Vector2(w.player.global_position.x, w.player.global_position.z))
	var ni := pick(&"")
	var wi := pick(&"wolf")
	check("Nachtkreatur und Schattenwolf vorhanden", ni >= 0 and wi >= 0, "%d / %d" % [ni, wi])
	if ni < 0 or wi < 0:
		quit(1)
		return

	# ---------------- B: Anlauf im Bogen
	var dn := approach(ni, c)
	var dw := approach(wi, c)
	print("METRIC B direkte Linie (> %.0f m): Nachtkreatur %.1f %%, Schattenwolf %.1f %%" % [ARC_FULL, dn, dw])
	check("B Nachtkreatur: direkte Linie <= 50 %", dn <= 50.0, "%.1f %%" % dn)
	check("B Schattenwolf: direkte Linie <= 50 %", dw <= 50.0, "%.1f %%" % dw)

	# ---------------- C/D: Wolf am stehenden Spieler
	var cr := setup(wi, c, c + Vector2(-8.0, 0.0))
	park_others(wi)
	var pp := at(c)
	var starts := []
	var prev: StringName = &""
	var max_pause_d := 0.0
	var stood := 0.0
	var feint_d := -1.0
	var t := 0.0
	var last: Vector3 = cr["pos"]
	while t < 20.0:
		cs.advance(DT, pp, [])
		w.vitals.hearts = w.vitals.max_hearts
		t += DT
		var a: StringName = cr["atk"]
		if a == &"windup" and prev != &"windup":
			starts.append(t)
		prev = a
		var p1: Vector3 = cr["pos"]
		var dpl := Vector2(p1.x - pp.x, p1.z - pp.z).length()
		if float(cr.get("pause", 0.0)) > 0.0:
			max_pause_d = maxf(max_pause_d, dpl)
		if a == &"" and float(cr.get("feint", 0.0)) > 0.0 and Vector2(p1.x - last.x, p1.z - last.z).length() < 1e-4:
			stood += DT
			feint_d = dpl
		last = p1
	var gaps := []
	for k in range(1, starts.size()):
		gaps.append(snappedf(float(starts[k]) - float(starts[k - 1]), 0.01))
	var gmean := 0.0
	for g in gaps:
		gmean += float(g) / maxf(gaps.size(), 1)
	print("METRIC C Wolf: Bisse %d, Abstaende %s, Mittel %.2f s, groesster Abstand zum Spieler in der Pause %.2f m; D angetaeuscht %.2f s bei %.2f m" % [starts.size(), str(gaps), gmean, max_pause_d, stood, feint_d])
	check("C Wolf: mittlere Zeit zwischen zwei Bissen >= 1,8 s (alter Stand 1,5 s)", gaps.size() >= 2 and gmean >= 1.8, "%.2f s" % gmean)
	check("C Wolf: geht in der Pause auf Abstand (groesster Abstand >= Ring - 0,3 m)", max_pause_d >= Creatures.W_BITE_R + PAUSE_RING - 0.3, "%.2f m" % max_pause_d)
	check("D Wolf taeuscht einmal an: 0,4 s (+- 1 Bild) bei <= 4 m", absf(stood - FEINT_S) <= DT * 1.5 and feint_d <= FEINT_R + 0.1, "%.2f s bei %.2f m" % [stood, feint_d])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
