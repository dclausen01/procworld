extends SceneTree

## T201: Ruinenwaechter an der Reviergrenze (lokale KI, kleine Welt, Seed 1337; der Hub spiegelt dasselbe, procworld-server/tools/t201_test.py).
## Spieler 6 m ausserhalb der Grenze, Waechter am Rand (0,5 m innerhalb): nach <= 0,3 s Rueckzug zum Posten, Tempo 1,5x (gemessen gegen den normalen
## Heimweg 1,0x), nach 2 s wieder normal; Pfeil auf den zurueckziehenden Waechter prallt ab (Lebenspunkte unveraendert, Meldung); Gegenprobe: Pfeil auf
## einen ausholenden Waechter trifft mit 3,0 (T152); nach dem Rueckzug kommt er dem Spieler nicht nach, sondern geht heim (T254). Aggro-Radius, Takt, Schaden unveraendert.
var fails := 0
var w: Node
var cr_node: Creatures
const DT := 1.0 / 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func step(sec: float, ppos: Vector3) -> void:
	for k in int(round(sec / DT)):
		cr_node.advance(DT, ppos)

func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	cr_node = w.creatures
	cr_node.process_mode = Node.PROCESS_MODE_DISABLED   # die KI rechnet nur dieser Pruefstand (advance), Bild fuer Bild
	var gi := -1
	for i in cr_node.list.size():
		if Creatures.is_guard(cr_node.list[i]):
			gi = i
			break
	check("Waechter vorhanden", gi >= 0, "")
	if gi < 0:
		quit(1)
		return
	var cr: Dictionary = cr_node.list[gi]
	var site: StringName = cr["site"]
	var g: Dictionary = cr_node.guard_groups[site]
	cr_node.wake_site(site)
	var c := Vector2(float(g["gx"]), float(g["gz"]))
	var home: Vector3 = cr["home"]
	var u := (flat(home) - c).normalized() if (flat(home) - c).length() > 0.1 else Vector2(1, 0)
	var edge_pt := c + u * (Creatures.G_AGGRO_R - 0.5)
	var outside := c + u * (Creatures.G_AGGRO_R + 6.0)
	var ppos := Vector3(outside.x, w.terrain.height_at(outside.x, outside.y), outside.y)
	var deflects := [0]
	cr_node.deflected.connect(func(_i): deflects[0] += 1)
	# ---------------- Normaler Heimweg (1,0x) als Bezug: Aggro aus, vom Rand zum Posten
	cr["pos"] = Vector3(edge_pt.x, w.terrain.height_at(edge_pt.x, edge_pt.y), edge_pt.y)
	cr["state"] = &"return"
	cr["atk"] = &""
	g["aggro"] = false
	var p0: Vector3 = cr["pos"]
	step(1.5, ppos)
	var v_norm := flat(cr["pos"]).distance_to(flat(p0)) / 1.5
	# ---------------- Rueckzug: Aggro an, Spieler draussen, Waechter am Rand
	cr["pos"] = Vector3(edge_pt.x, w.terrain.height_at(edge_pt.x, edge_pt.y), edge_pt.y)
	cr["state"] = &"chase"
	cr["atk"] = &""
	g["aggro"] = true
	g["away"] = 0.0
	var start: Vector3 = cr["pos"]
	var t_react := -1.0
	var t := 0.0
	var pos_at_react := start
	while t < 0.5:
		cr_node.advance(DT, ppos)
		t += DT
		if cr["state"] == &"retreat" and flat(cr["pos"]).distance_to(flat(home)) < flat(start).distance_to(flat(home)) - 0.001:
			t_react = t
			pos_at_react = cr["pos"]
			break
	# Pfeil waehrend des Rueckzugs
	var hp0 := float(cr["hp"])
	var shot := cr_node.hit(gi, 3.0, ppos, false, false)
	var hp_after_shot := float(cr["hp"])
	var flash_text: String = w.ui._flash
	var state_mid: StringName = cr["state"]
	# Tempo im Rueckzug (bis kurz vor Ende der 2 s)
	var q0: Vector3 = cr["pos"]
	step(1.2, ppos)
	var v_ret := flat(cr["pos"]).distance_to(flat(q0)) / 1.2
	var still_retreat: bool = cr["state"] == &"retreat"
	var hp_during := float(cr["hp"])
	step(2.0 - t_react - 1.2 + 0.1, ppos)
	var state_after: StringName = cr["state"]
	var d_end := flat(cr["pos"]).distance_to(flat(ppos))
	step(3.0, ppos)
	var d_later := flat(cr["pos"]).distance_to(flat(ppos))
	var ratio := v_ret / v_norm if v_norm > 0.0 else 0.0
	print("METRIC Reaktion nach %.3f s (Zustand %s), Tempo Rueckzug %.3f m/s gegen normal %.3f m/s = %.3fx; Pfeil im Rueckzug: Treffer %s, Lebenspunkte %.1f -> %.1f, abgeprallt %d, Zustand %s; nach 2 s Zustand %s; Abstand zum Spieler %.2f -> nach 3 s %.2f m" % [
		t_react, state_mid, v_ret, v_norm, ratio, str(shot), hp0, hp_after_shot, deflects[0], state_mid, state_after, d_end, d_later])
	check("An der Grenze nach <= 0,3 s Rueckzug Richtung Posten", t_react > 0.0 and t_react <= 0.3, "%.3f s" % t_react)
	check("Tempo im Rueckzug 1,5x (+-5 %)", absf(ratio - 1.5) <= 0.075 and still_retreat, "%.3fx" % ratio)
	check("Pfeil auf den zurueckziehenden Waechter prallt ab: Lebenspunkte unveraendert, Meldung", not shot and hp_after_shot == hp0 and deflects[0] == 1 and hp_during == hp0 and flash_text == "Der Waechter zieht sich zurueck", "%d, Meldung '%s'" % [deflects[0], flash_text])
	check("Nach 2 s heim (T254: return statt stehen bleiben), kein Heilen", state_after == &"return" and float(cr["hp"]) == hp0, str(state_after))
	check("Nach dem Rueckzug kommt er dem Spieler nicht nach (Abstand nimmt in 3 s nicht ab)", d_later >= d_end - 0.01, "%.2f -> %.2f m" % [d_end, d_later])
	# ---------------- Gegenprobe: ausholender Waechter (Spieler im Revier, in Reichweite) wird getroffen (3,0 wie T152)
	cr["state"] = &"chase"
	cr["atk"] = &""
	var near := flat(cr["pos"]) + (c - flat(cr["pos"])).normalized() * 1.5
	var pin := Vector3(near.x, w.terrain.height_at(near.x, near.y), near.y)
	cr["due"] = 0.0
	g["next_atk"] = 0.0
	var wound := false
	for k in 240:
		cr_node.advance(DT, pin)
		if cr["atk"] == &"windup":
			wound = true
			break
	var hp1 := float(cr["hp"])
	var hit2 := cr_node.hit(gi, 3.0, pin, false, false)
	var drop := hp1 - float(cr["hp"])
	print("METRIC Gegenprobe: ausholend %s, Treffer -%.1f (Lebenspunkte %.1f -> %.1f), Zustand %s" % [str(wound), drop, hp1, float(cr["hp"]), cr["state"]])
	check("Gegenprobe: Pfeil auf einen ausholenden Waechter trifft weiter (3,0 Schaden)", wound and drop == 3.0, "%.1f" % drop)
	check("Unveraendert: Aggro-Radius 40 m, Takt 2,5 s, Schaden 2 (T151)", Creatures.G_AGGRO_R == 40.0 and Creatures.G_PERIOD == 2.5 and Creatures.G_DAMAGE == 2, "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
