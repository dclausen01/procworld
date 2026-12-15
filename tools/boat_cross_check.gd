extends SceneTree
## T452: Autopilot (Kurs halten, Taste P) ueberquert Segmentgrenzen. Echte Welt "archipel_gross" (Segmentabstand 13 km, Wechsel bei 6,9 km), Seed 1337, kopflos.
## Boot und Kurs: Segelboot auf der Meeresrinne zwischen den Landquadraten (y = Segmentabstand / 2), Kurs Ost; Taste P ueber Input.parse_input_event; jeder
## Schritt laeuft ueber den echten Bootsweg (PlayerController.step mit read_move). Strecken weit weg von den Grenzen mit dt = 0,1 s (schnell), die Grenzen selbst
## mit dt = 1/60 s; vor jeder Grenze wartet die Pruefung, bis der Vorbau des Nachbarn fertig ist (so wie im Spiel, wo er Minuten vorher beginnt).
## Laeuft auch am alten Stand (Gegenprobe): fehlende Dinge werden ueber get()/has_method gelesen.
var fails := 0
var w: Node
var p: PlayerController
var sg: Segments
var msgs: Array[String] = []
const UID := 9452

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key) -> void:
	key(k, true)
	key(k, false)

func on() -> bool:
	var v = w.boats.get("course")
	return v != null and not (v as Dictionary).is_empty()

func crossings() -> int:
	var v = w.boats.get("course_crossings")
	return int(v) if v != null else 0

func paused() -> bool:
	var v = w.boats.get("course_paused")
	return v != null and bool(v)

func lpos() -> Vector2:
	var b: Dictionary = w.boats.by_uid(UID)
	return Vector2(b["pos"].x, b["pos"].z) if not b.is_empty() else Vector2.INF

func gpos() -> Vector2:
	return lpos() + Vector2(sg.cur) * sg.spacing

func lim() -> float:
	return sg.spacing * 0.5 + Segments.HYST_M

var _n := 0
## n Schritte der Laenge dt; Rueckgabe: kleinste Geschwindigkeit, laengster Halt (s), zurueckgelegte globale Strecke
func phys(n: int, dt: float) -> Dictionary:
	var vmin := INF
	var halt := 0.0
	var halt_max := 0.0
	var dist := 0.0
	var prev := gpos()
	for i in n:
		p.step(dt, p.read_move(), false, false)
		_n += 1
		var now := gpos()
		var d := now.distance_to(prev)
		dist += d
		var v := d / dt
		vmin = minf(vmin, v)
		if v < 0.1:
			halt += dt
			halt_max = maxf(halt_max, halt)
		else:
			halt = 0.0
		prev = now
		if _n % 30 == 0:
			await process_frame
	return {"vmin": vmin, "halt": halt_max, "dist": dist}

## Boot an die lokale Stelle q setzen (Bug nach dir), einsteigen
func board_at(q: Vector2, dir: Vector2) -> bool:
	if p.riding >= 0:
		p.riding = -1
	if w.boats.get("course") != null:
		w.boats.set("course", {})
	w.boats.remove(UID)
	var yaw := atan2(-dir.x, -dir.y)
	w.boats.add(UID, Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y), yaw)
	w.boats.sails[UID] = true
	p.position = Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y)
	p.yaw = yaw
	p.rotation.y = yaw
	return p.board_boat(UID)

## fahren (grob dt 0,1), bis noch `before` Meter bis zur Wechselgrenze in Richtung +x; dann warten, bis der Vorbau des Nachbarn fertig ist
func approach(before: float) -> void:
	var guard := 0
	while lim() - lpos().x > before and on() and guard < 6000:
		await phys(30, 0.1)
		guard += 1
	var t0 := Time.get_ticks_msec()
	while on() and Time.get_ticks_msec() - t0 < 220000:
		var ready: bool = (not sg.pre.is_empty()) and sg.pre["ij"] == sg.cur + Vector2i(1, 0) and sg._pre_ready()
		if ready:
			break
		await process_frame
	print("INFO Vorbau des Nachbarn: %.1f s echte Zeit bis fertig (Boot bei x = %.0f, Grenze %.0f)" % [float(Time.get_ticks_msec() - t0) / 1000.0, lpos().x, lim()])

func _initialize() -> void:
	ToolGuard.watch(self, 880.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	sg = w.segments
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.boats.notice.connect(func(s): msgs.append(s))
	sg.switch_to(Vector2i(-2, 0))   # Gitter -2..2: drei Uebergaenge nach Osten gehen von (-2, 0) bis (1, 0)
	for i in 5:
		await process_frame
	var lane := sg.spacing * 0.5
	var east := Vector2(1, 0)
	print("INFO Segmentabstand %.0f m, Wechselgrenze bei %.0f m, Rinne y = %.0f m" % [sg.spacing, lim(), lane])
	check("Boot auf der Rinne bestiegen, offene See", w.boats.open_sea(0.0, lane) and board_at(Vector2(0.0, lane), east), "")
	msgs.clear()
	tap(KEY_P)
	check("P schaltet den Kurs ein", on(), str(msgs))
	var dir0: Vector2 = (w.boats.course["dir"] as Vector2) if on() else Vector2.ZERO
	var dist_total := 0.0
	var start_g := gpos()

	# ======== A. ein Uebergang, dann zwei weitere (Meeruberquerung) =======================================================================
	var cross_log: Array = []
	for n in 3:
		var before_n := crossings()
		var r0: Dictionary = await phys(0, 0.1)
		await approach(300.0)
		var seg_before := sg.cur
		msgs.clear()
		var near: Dictionary = await phys(60 * 40, 1.0 / 60.0)   # 40 s mit 1/60 s: die Grenze liegt 300 m voraus (9 m/s = 360 m)
		dist_total += float(near["dist"])
		var dir_now: Vector2 = (w.boats.course["dir"] as Vector2) if on() else Vector2.ZERO
		var ang := rad_to_deg(dir0.angle_to(dir_now)) if on() else 999.0
		var texts := " | ".join(msgs)
		cross_log.append([seg_before, sg.cur, near["vmin"], near["halt"], ang, texts])
		print("INFO Uebergang %d: %s -> %s, kleinste Fahrt %.2f m/s, laengster Halt %.2f s, dir-Abweichung %.2f Grad, Kurs aktiv %s, Meldungen %s" % [n + 1, str(seg_before), str(sg.cur), near["vmin"], near["halt"], ang, str(on()), texts])
		if not on():
			break
	var c1: Array = cross_log[0] if cross_log.size() > 0 else [Vector2i.ZERO, Vector2i.ZERO, 0.0, 99.0, 999.0, ""]
	check("Ein Uebergang: das Boot ueberquert die Grenze (Segment %s -> %s), Kurs danach noch aktiv" % [str(c1[0]), str(c1[1])], cross_log.size() > 0 and c1[1] == c1[0] + Vector2i(1, 0) and on(), "")
	check("Ein Uebergang: dir weicht hoechstens 2 Grad ab (%.2f), Fahrt nie unter 2,4 m/s (%.2f), kein Halt > 0,5 s (%.2f s)" % [c1[4], c1[2], c1[3]], absf(float(c1[4])) <= 2.0 and float(c1[2]) >= 2.4 and float(c1[3]) <= 0.5, "")
	# weiterfahren, bis der dritte Uebergang durch ist
	var more := 0
	while crossings() < 3 and on() and more < 6:
		var seg_b := sg.cur
		await approach(300.0)
		msgs.clear()
		var nr: Dictionary = await phys(60 * 40, 1.0 / 60.0)
		dist_total += float(nr["dist"])
		cross_log.append([seg_b, sg.cur, nr["vmin"], nr["halt"], 0.0, " | ".join(msgs)])
		more += 1
	var new_arch := 0
	for e in cross_log:
		if "Neues Archipel" in str(e[5]):
			new_arch += 1
	var total := gpos().distance_to(start_g)
	print("METRIC Meeresueberquerung: %d Uebergaenge, Segment %s, globale Strecke %.0f m, Meldungen 'Neues Archipel' %d, Kurs aktiv %s" % [crossings(), str(sg.cur), total, new_arch, str(on())])
	check("Drei Uebergaenge hintereinander: Kurs durchgehend aktiv, Boot im Segment (1, 0) (hier %s), Strecke > 20 km (%.1f km)" % [str(sg.cur), total / 1000.0], on() and crossings() == 3 and sg.cur == Vector2i(1, 0) and total > 20000.0, "")
	check("dreimal 'Neues Archipel - Kurs laeuft weiter' gemeldet (%d)" % new_arch, new_arch >= 3, "")
	tap(KEY_P)   # aus
	await process_frame
	check("P schaltet den Kurs wieder aus", not on(), "")

	# ======== B. Segment verzoegert: Pause, 0 m waehrend der Pause, danach weiter ==========================================================
	# Der Nachbar (2, 0) gibt es im Gitter nicht (MAX_IJ 2 -> (2, 0) schon), der Wechsel wird 4 s lang zurueckgehalten (cross_hold, Pruefhaken).
	var segB := sg.cur
	check("B: Boot erneut auf der Rinne, 250 m vor der Grenze", board_at(Vector2(lim() - 250.0, lane), east), str(segB))
	msgs.clear()
	tap(KEY_P)
	sg.set("cross_hold", true)
	var cr0 := crossings()
	await approach(60.0)
	# approach() wartet erst, bis der Vorbau fertig ist; das Boot steht dann ~34 m vor der Grenze, das Laden beginnt sofort (30 m davor)
	await phys(60 * 2, 1.0 / 60.0)
	var win: Dictionary = await phys(30, 1.0 / 60.0)   # Ladefenster (Sekunde 2 bis 2,5 von 3): halbe Fahrt
	var loading_v := float(win["dist"]) / 0.5
	await phys(60 * 2, 1.0 / 60.0)   # nach 3 s Laden: Pause
	var texts_b := " | ".join(msgs)
	var gp0 := gpos()
	await phys(60 * 4, 1.0 / 60.0)
	var still_d := gpos().distance_to(gp0)
	print("INFO B: Meldungen %s, Pause %s, mittlere Fahrt im Ladefenster %.2f m/s, Weg waehrend 4 s Pause %.3f m, Segment %s" % [texts_b, str(paused()), loading_v, still_d, str(sg.cur)])
	check("B: nach hoechstens 3 s Laden meldet der Autopilot 'Segment laedt noch - Autopilot pausiert'", "Segment laedt noch - Autopilot pausiert" in texts_b and paused() and on(), texts_b)
	check("B: waehrend der Pause 0 m Weg (%.3f m), Kurs bleibt aktiv, noch im alten Segment" % still_d, still_d < 0.05 and on() and sg.cur == segB, "")
	check("B: waehrend des Ladens halbe Fahrt (%.2f m/s, zwischen 2,4 und 6)" % loading_v, loading_v >= 2.4 and loading_v <= 6.0, "")
	sg.set("cross_hold", false)
	var after: Dictionary = await phys(60 * 15, 1.0 / 60.0)
	check("B: nach dem Laden faehrt der Kurs weiter und wechselt (Segment %s -> %s, Uebergaenge %d -> %d, Pause aus: %s)" % [str(segB), str(sg.cur), cr0, crossings(), str(not paused())], sg.cur == segB + Vector2i(1, 0) and crossings() == cr0 + 1 and not paused() and on(), "")
	tap(KEY_P)

	# ======== C. Abbrueche bleiben scharf, im neu geladenen Segment ===========================================================================
	# C1 Land voraus: im Segment (%s) von Westen auf das Landquadrat zu
	var cx := -6000.0
	var coast := INF
	var xx := cx
	while xx < 0.0:
		if not w.boats.in_water(xx, 0.0):
			coast = xx
			break
		xx += 4.0
	if coast == INF:
		check("C: Kueste auf y = 0 gefunden", false, "keine")
	else:
		var sx := maxf(coast - 500.0, -6600.0)
		check("C1: Boot 500 m vor der Kueste im neuen Segment %s, Kurs Ost" % str(sg.cur), w.boats.open_sea(sx, 0.0) and board_at(Vector2(sx, 0.0), east), "")
		msgs.clear()
		tap(KEY_P)
		var tt := 0.0
		while on() and tt < 120.0:
			await phys(30, 0.1)
			tt += 3.0
		var dcoast := coast - lpos().x
		check("C1: 'Land/Untiefe voraus' vor der Kueste (Abstand %.0f m, 8..60 m)" % dcoast, not on() and ("Land voraus" in " ".join(msgs) or "Untiefe voraus" in " ".join(msgs)) and dcoast >= 8.0 and dcoast <= 60.0, str(msgs))
	# C2 Gegner 15 m neben dem Boot im neuen Segment
	if w.creatures != null and w.creatures.list.size() > 0 and w.boats.open_sea(-4000.0, lane):
		board_at(Vector2(-4000.0, lane), east)
		msgs.clear()
		tap(KEY_P)
		await phys(30, 1.0 / 60.0)
		var cc: Dictionary = w.creatures.list[0]
		var old_pos = cc["pos"]
		var old_st = cc["state"]
		cc["pos"] = Vector3(lpos().x + 5.0, 0.0, lpos().y - 14.0)
		cc["state"] = &"idle"
		await phys(10, 1.0 / 60.0)
		check("C2: Gegner in 15 m: 'Gegner in der Naehe', Kurs aus", not on() and "Gegner" in " ".join(msgs), str(msgs))
		cc["pos"] = old_pos
		cc["state"] = old_st
	else:
		check("C2: Kreatur vorhanden", false, "keine")

	# ======== D. Kein Wasser nach dem Wechsel: zurueck an die letzte Wasserstelle, Kurs aus ====================================================
	# Das Boot steht nach dem Wechsel auf Land (Pruefstand: die Stelle wird im neuen Segment auf Land gelegt, indem der Wechsel das Boot dort absetzt).
	var lw_before := Vector2.INF
	if w.boats.has_method("_on_seg_switched"):
		board_at(Vector2(-4000.0, lane), east)
		msgs.clear()
		tap(KEY_P)
		await phys(30, 1.0 / 60.0)
		var landp := Vector2(0.0, 0.0)   # Segmentmitte = Insel
		var bb: Dictionary = w.boats.by_uid(UID)
		lw_before = lpos()
		bb["pos"] = Vector3(landp.x, 5.0, landp.y)
		w.boats.call("_on_seg_switched", Vector2i.ZERO, Vector2i.ZERO)   # so meldet es Segments.switched
		await phys(5, 1.0 / 60.0)
		var back := lpos()
		check("D: Boot auf Land nach dem Wechsel: Kurs aus mit 'Kein Wasser voraus', Boot wieder im Wasser (%.0f, %.0f)" % [back.x, back.y], not on() and "Kein Wasser voraus" in " ".join(msgs) and w.boats.in_water(back.x, back.y), str(msgs))
	else:
		check("D: Wechsel-Handler vorhanden", false, "fehlt")

	# ======== E. Koop: der Hub lehnt ab -> Kurs endet mit der Hub-Meldung ===================================================================
	board_at(Vector2(-4000.0, lane), east)
	msgs.clear()
	tap(KEY_P)
	await phys(30, 1.0 / 60.0)
	w.call("_segment_hub_message", {"t": "seg_denied", "apart": ["Ben"], "fight": []})
	await phys(5, 1.0 / 60.0)
	var denied := " | ".join(msgs)
	check("E: Hub lehnt ab: Kurs aus, Meldung 'Ueberfahrt abgelehnt - nicht an Bord: Ben'", not on() and "Ueberfahrt abgelehnt - nicht an Bord: Ben" in denied, denied)
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
