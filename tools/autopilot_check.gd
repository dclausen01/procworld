extends SceneTree

## T376: Autopilot auf hoher See (Taste P). Welt "klein", Seed 1337, Eingaben ueber Input.parse_input_event, Bootsschritt ueber PlayerController.step.
## (1) Kurs: Segelboot auf offener See, P: 30 s gerade (Abweichung <= 3 Grad, >= 250 m), ohne W.
## (2) A waehrend der Fahrt: Kurs aendert sich in 0,5 s >= 5 Grad, Autopilot aus. (3) Abschaltgruende: Land 35 m voraus, Rand der Welt (seit T452 nicht mehr die Segmentgrenze), Schaden, Gegner 10 m:
## Autopilot aus, Meldung nennt den Grund, Abstand zum Ufer >= 8 m. (4) Zustand ueberlebt keinen Neustart: to_array enthaelt keinen Kurs, frisches Boats ist aus.
## (5) Bild: HUD-Symbol (Pixel im Kopfbereich) sichtbar an, weg aus - nur mit Fenster (nicht kopflos). Gegenprobe Stand 2935: P tut nichts.
var fails := 0
var w: Node
var p: PlayerController
var msgs := []
const UID := 9376
var _n := 0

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

func pos() -> Vector2:
	var b: Dictionary = w.boats.by_uid(UID)
	return Vector2(b["pos"].x, b["pos"].z)

func phys(n: int) -> void:
	for i in n:
		p.step(1.0 / 60.0, p.read_move(), false, false)
		_n += 1
		if _n % 30 == 0:
			await process_frame

func board_at(q: Vector2, yaw := 0.0) -> bool:
	if p.riding >= 0:
		p.riding = -1
	if w.boats.get("course") != null:
		w.boats.set("course", {})
	w.boats.remove(UID)
	w.boats.add(UID, Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y), yaw)
	w.boats.sails[UID] = true
	p.position = Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y)
	return p.board_boat(UID)

func heading(v: Vector2) -> float:
	return rad_to_deg(atan2(v.x, -v.y))

## offene See ab `from` in Richtung dir: erste Stelle, an der Land beginnt (Abstand) oder INF
func land_dist(from: Vector2, dir: Vector2, maxd: float) -> float:
	var r := 0.0
	while r < maxd:
		var q := from + dir * r
		if not w.boats.in_water(q.x, q.y):
			return r
		r += 2.0
	return INF

## Anzeige im gerenderten Bild: Pixel, die sich im Kasten oben in der Mitte zwischen aus und an aendern, und davon die gelben (Kursstrich).
func grab() -> Image:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func picture(start: Vector2) -> void:
	board_at(start, 0.0)
	p.yaw = 0.4   # Blick neben dem Kurs: der gelbe Strich steht neben der Mitte
	p.rotation.y = p.yaw
	var off: Image = await grab()
	tap(KEY_P)
	var on_img: Image = await grab()
	var box: Control = null
	for n in root.find_children("CourseHud", "Control", true, false):
		box = n
	var yellow := 0
	var yellow_off := 0
	var text := 0
	var r := Rect2i()
	if box != null:
		var xf: Transform2D = root.get_final_transform() * box.get_global_transform_with_canvas()
		var a: Vector2 = xf * Vector2.ZERO
		var b: Vector2 = xf * box.size
		r = Rect2i(Vector2i(a), Vector2i(b - a))
	else:
		r = Rect2i(on_img.get_width() / 2 - 120, 14, 240, 44)
	for y in range(maxi(r.position.y, 0), mini(r.end.y, on_img.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, on_img.get_width())):
			var c := on_img.get_pixel(x, y)
			var o := off.get_pixel(x, y)
			if c.r > 0.9 and c.g > 0.75 and c.g < 0.93 and c.b < 0.4:
				yellow += 1
			if o.r > 0.9 and o.g > 0.75 and o.g < 0.93 and o.b < 0.4:
				yellow_off += 1
			if c.r > 0.9 and c.g > 0.85 and c.b > 0.65 and c.b < 0.92:
				text += 1
	var size := "%dx%d" % [on_img.get_width(), on_img.get_height()]
	on_img.save_png("res://renders/t376_hud_%s.png" % size)
	var inside := r.position.x >= 0 and r.position.y >= 0 and r.end.x <= on_img.get_width() and r.end.y <= on_img.get_height()
	print("METRIC Anzeige %s: Kasten %s, gelbe Pixel an %d / aus %d, Schriftpixel %d, Meldungen %s" % [size, str(r), yellow, yellow_off, text, str(msgs)])
	check("Anzeige im Bild (%s): Kursstrich >= 25 gelbe Pixel (aus 0), Schrift >= 60 Pixel, ganz im Fenster" % size, on() and yellow >= 25 and yellow_off < 5 and text >= 60 and inside, "%d / %d / %d" % [yellow, yellow_off, text])

func _initialize() -> void:
	ToolGuard.watch(self, 480.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.boats.notice.connect(func(s): msgs.append(s))
	var lim: float = w.segments.spacing * 0.5 + Segments.HYST_M
	# Startpunkt: offene See, 600 m freie Strecke nach Norden (-z)
	var start := Vector2.INF
	for k in 200:
		var q := Vector2(-lim * 0.6 + float(k % 20) * lim * 0.06, lim * 0.5 - float(k / 20) * lim * 0.1)
		if w.boats.open_sea(q.x, q.y) and land_dist(q, Vector2(0, -1), 600.0) == INF and q.y - 600.0 > -lim + 300.0:
			start = q
			break
	check("Startpunkt auf offener See mit 600 m freiem Kurs gefunden", start != Vector2.INF, str(start))
	if start == Vector2.INF:
		quit(1)
		return
	if "bild" in OS.get_cmdline_user_args():
		await picture(start)
		print("RESULT fails=", fails)
		quit(1 if fails > 0 else 0)
		return
	# (1) gerade
	check("Boot bestiegen", board_at(start, 0.0))
	msgs.clear()
	tap(KEY_P)
	check("P schaltet den Kurs ein (Gegenprobe Stand 2935: nichts)", on(), str(msgs))
	var a0 := pos()
	var dev := 0.0
	var prev := a0
	for s in 30:
		await phys(60)
		var d := pos() - prev
		prev = pos()
		if d.length() > 0.01:
			dev = maxf(dev, absf(angle_difference(deg_to_rad(heading(d)), 0.0)) * 180.0 / PI)
	var dist := pos().distance_to(a0)
	print("METRIC Kurs 30 s: %.1f m, Abweichung max %.2f Grad, Meldungen %s" % [dist, dev, str(msgs)])
	check("30 s gerade: Abweichung <= 3 Grad und >= 250 m", on() and dev <= 3.0 and dist >= 250.0, "%.2f Grad, %.0f m" % [dev, dist])
	# (2) Hand am Ruder
	var h0 := heading(pos() - prev) if false else 0.0
	var yaw0: float = float(w.boats.by_uid(UID)["yaw"])
	msgs.clear()
	key(KEY_A, true)
	await phys(30)
	key(KEY_A, false)
	var yaw1: float = float(w.boats.by_uid(UID)["yaw"])
	var turn := absf(rad_to_deg(angle_difference(yaw0, yaw1)))
	check("A: Autopilot aus und Kurs aendert sich in 0,5 s >= 5 Grad", not on() and turn >= 5.0, "%.1f Grad, aus=%s, %s" % [turn, str(not on()), str(msgs)])
	# (3a) Land voraus 35 m: Boot 400 m vor Land nach Norden/ besser: Land in Fahrtrichtung suchen
	var land_start := Vector2.INF
	var land_dir := Vector2(0, -1)
	for k in 200:
		var q2 := Vector2(-lim * 0.6 + float(k % 20) * lim * 0.06, lim * 0.5 - float(k / 20) * lim * 0.1)
		if not w.boats.open_sea(q2.x, q2.y):
			continue
		var ld := land_dist(q2, land_dir, 1500.0)
		if ld != INF and ld > 200.0:
			land_start = q2 + land_dir * (ld - 120.0)
			break
	if land_start != Vector2.INF and w.boats.open_sea(land_start.x, land_start.y):
		board_at(land_start, 0.0)
		msgs.clear()
		tap(KEY_P)
		var t_off := 0.0
		while on() and t_off < 60.0:
			await phys(6)
			t_off += 0.1
		var ld2 := land_dist(pos(), land_dir, 200.0)
		check("Land voraus: Autopilot aus, Meldung nennt Land oder Untiefe davor, Abstand zur Kueste 8..60 m", not on() and ("Land voraus" in " ".join(msgs) or "Untiefe voraus" in " ".join(msgs)) and ld2 >= 8.0 and ld2 <= 60.0, "%.1f m, %s" % [ld2, str(msgs)])
	else:
		check("Land-Fall: Startpunkt gefunden", false, "keiner")
	# (3b) Segmentgrenze
	var sg_start := Vector2(0.0, 0.0)
	var found := false
	for k in 100:
		var q3 := Vector2(-lim * 0.8 + float(k % 10) * 20.0, lim - 120.0 - float(k / 10) * 5.0)
		if w.boats.open_sea(q3.x, q3.y):
			sg_start = q3
			found = true
			break
	if found:
		board_at(sg_start, PI)   # yaw PI: Bug nach +z
		msgs.clear()
		tap(KEY_P)
		if on():
			await phys(60 * 20)
		check("Segmentgrenze (T452): kein Abbruchgrund mehr - Meldung nennt keine Segmentgrenze", on() and not ("Segmentgrenze" in " ".join(msgs)), str(msgs))
	else:
		check("Segment-Fall: Startpunkt gefunden", false, "keiner")
	# (3c) Schaden
	board_at(start, 0.0)
	msgs.clear()
	tap(KEY_P)
	await phys(60)
	if w.vitals != null:
		w.vitals.quarters = maxi(0, w.vitals.quarters - 1)
	await phys(10)
	check("Schaden: Autopilot aus, Meldung nennt Schaden", not on() and "Schaden" in " ".join(msgs), str(msgs))
	if w.vitals != null:
		w.vitals.quarters = w.vitals.MAX_HEARTS * w.vitals.QUARTERS
	# (3d) Gegner 10 m
	board_at(start, 0.0)
	msgs.clear()
	tap(KEY_P)
	await phys(30)
	var cr = w.creatures
	if cr != null and cr.list.size() > 0:
		var c: Dictionary = cr.list[0]
		var old = c["pos"]
		var old_state = c["state"]
		c["pos"] = Vector3(pos().x + 3.0, 0.0, pos().y - 10.0)
		c["state"] = &"idle"
		await phys(10)
		check("Gegner 10 m: Autopilot aus, Meldung nennt Gegner", not on() and "Gegner" in " ".join(msgs), str(msgs))
		c["pos"] = old
		c["state"] = old_state
	else:
		check("Gegner-Fall: Kreatur vorhanden", false, "keine")
	# Kosten: die Abschaltpruefung laeuft einmal je Physikschritt; Grenze 2 % eines 60-Hz-Bildes (333 us)
	if w.boats.has_method("course_violation"):
		board_at(start, 0.0)
		tap(KEY_P)
		var bd: Dictionary = w.boats.by_uid(UID)
		var t0 := Time.get_ticks_usec()
		for i in 2000:
			w.boats.course_violation(bd)
		var us := float(Time.get_ticks_usec() - t0) / 2000.0
		check("Bildzeit: Abschaltpruefung <= 2 % eines 60-Hz-Bildes (333 us)", on() and us <= 333.0, "%.1f us" % us)
	else:
		check("Bildzeit: Abschaltpruefung vorhanden", false, "fehlt")
	# (4) Neustart
	var arr: Array = w.boats.to_array()
	check("Spielstand enthaelt keinen Kurs; frisches Boats ist aus", not ("course" in str(arr)) and w.boats.get("course") != null and (Boats.new().get("course") as Dictionary).is_empty() if w.boats.get("course") != null else false)
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
