extends SceneTree

## T216: Leiter statt Treppenloch. Ein Geschoss wie im Treppen-Test (Boden, vier Waende, Decke mit Treppenloch), Werkbank daneben. Die Leiter wird im
## Baumodus gesetzt (Builder.primary_click, Kosten/Werkbank wie im Spiel), geklettert wird ueber ECHTE Tasten (Input.parse_input_event: W, S, Leertaste)
## und echte Physikschritte (60 Hz, ein Schritt je Bild). Gemessen: Hoehe je Physikschritt.
##  - Aufstieg: 3,25 m +-0,05 in 2,17 s +-0,20, groesster Hoehensprung je Bild <= 0,03 m; oben steht man auf der Decke.
##  - Von oben: auf der Decke am Lochrand S -> klettert hinab, Endhoehe Erdgeschoss +-0,05, je Bild <= 0,03 m.
##    Gegenprobe ohne Leiter: dieselbe Stelle, S -> Fall 3,25 m in <= 0,85 s.
##  - Leertaste oben auf der Leiter -> freier Fall in <= 1,0 s, Hoehensprung je Bild > 0,10 m.
##  - Im Wasser / in der Luft: 0 m nach oben, Meldung. Gespannter Bogen: Meldung.
##  - Kosten 2 Holz + 1 Faser exakt; ohne Material abgelehnt mit Meldung.
##  - Render 160_leiter (Leiter an der Aussenwand, Blick von schraeg oben).
var fails := 0
var w: Node
var b: Builder
var pl: PlayerController
var notes := []
const HZ := 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func mouse_left(down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	e.position = Vector2(640, 360)
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func release_all() -> void:
	for k in [KEY_W, KEY_S, KEY_A, KEY_D, KEY_SPACE]:
		key(k, false)

## n echte Physikschritte; Hoehe je Schritt. stop.call() beendet frueher.
func run(n: int, stop: Callable = func(): return false) -> Array:
	var ys := [pl.position.y]
	var done := 0
	var last := Engine.get_physics_frames()
	while done < n:
		await physics_frame
		var f := Engine.get_physics_frames()
		done += f - last
		last = f
		ys.append(pl.position.y)
		if stop.call():
			break
	return ys

static func max_step(ys: Array) -> float:
	var m := 0.0
	for i in range(1, ys.size()):
		m = maxf(m, absf(float(ys[i]) - float(ys[i - 1])))
	return m

func flat_site() -> Vector3:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	var best := Vector3(c0.x, f.height_at(c0.x, c0.y), c0.y)
	var bs := 1e9
	for dx in range(-80, 81, 8):
		for dz in range(-80, 81, 8):
			var c := c0 + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 7:
				for k in 7:
					var h := f.height_at(c.x - 4.5 + i * 1.5, c.y - 4.5 + k * 1.5)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, f.height_at(c.x, c.y), c.y)
	return best

## Flaches Wasser 0,4..0,9 m tief (watend, nicht schwimmend) fuer die Wasserprobe.
func shallow_site(from: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	for r in range(5, 900, 5):
		for k in 36:
			var c := from + Vector2.from_angle(TAU * k / 36.0) * r
			c = Vector2(snappedf(c.x, 0.5), snappedf(c.y, 0.5))
			var g := f.height_at(c.x, c.y)
			var d := f.water_surface_at(c.x, c.y) - g
			var s2 := c + Vector2(0, 0.4)
			var d2 := f.water_surface_at(s2.x, s2.y) - f.height_at(s2.x, s2.y)
			if d > 0.4 and d < 0.9 and d2 > 0.4 and d2 < 0.9 and f.ice_at(c.x, c.y) == -INF:
				return Vector3(c.x, g, c.y)
	return Vector3.INF

var cx := 0.0
var cz := 0.0
var gy := 0.0
var y0 := 0.0
var top := 0.0

func house(extra: Array[Dictionary]) -> void:
	var ps: Array[Dictionary] = [
		{"uid": 1, "id": &"floor", "pos": Vector3(cx, gy, cz), "rot": 0, "supported": true},
		{"uid": 2, "id": &"wall", "pos": Vector3(cx, y0, cz - 2.0), "rot": 0, "supported": true},
		{"uid": 3, "id": &"wall", "pos": Vector3(cx, y0, cz + 2.0), "rot": 0, "supported": true},
		{"uid": 4, "id": &"wall", "pos": Vector3(cx + 2.0, y0, cz), "rot": 1, "supported": true},
		{"uid": 5, "id": &"wall", "pos": Vector3(cx - 2.0, y0, cz), "rot": 1, "supported": true},
		{"uid": 6, "id": &"ceiling_hole", "pos": Vector3(cx, y0 + 3.0, cz), "rot": 0, "supported": true},
		{"uid": 7, "id": &"workbench", "pos": Vector3(cx, w.terrain.height_at(cx, cz + 4.0), cz + 4.0), "rot": 0, "supported": true},
	]
	ps.append_array(extra)
	b.restore(ps, 50)

func stand(p: Vector3, yaw: float) -> void:
	release_all()
	pl.on_ladder = -1
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.on_ground = true
	pl.yaw = yaw
	pl.rotation.y = yaw
	await run(3)

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 5:
		await process_frame
	b = w.builder
	pl = w.player
	Engine.max_physics_steps_per_frame = 1
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	for pn in w.ponies.list:
		pn["pos"] = Vector3(1e5, 0, 1e5)
	pl.notice.connect(func(s): notes.append(s))
	var site := flat_site()
	cx = site.x
	cz = site.z
	gy = snappedf(site.y, 0.25)
	y0 = gy + 0.25
	top = y0 + 3.25
	var wet := shallow_site(Vector2(cx, cz))
	var extra: Array[Dictionary] = []
	if wet != Vector3.INF:
		extra.append({"uid": 20, "id": &"ladder", "pos": wet, "rot": 0, "supported": true})
	house(extra)
	await frames(2)
	print("INFO Bauplatz (%.1f, %.1f), Erdgeschoss %.2f, Obergeschoss %.2f, Wasserleiter %s" % [cx, cz, y0, top, str(wet)])

	# ---------------- Kosten: ohne Material abgelehnt, mit genau 2 Holz + 1 Faser gesetzt (im Treppenloch, Ebene quer zu z)
	pl.position = Vector3(cx, y0, cz + 1.0)
	b.active = true
	b.select(&"ladder")
	b.rot = 0
	var aim := Vector3(cx, y0 + 0.05, cz)
	w.inventory.items[&"wood"] = 1
	w.inventory.items[&"fiber"] = 0
	var no := b.primary_click(aim)
	var msg_no := b.message
	var inv_no := [w.inventory.count(&"wood"), w.inventory.count(&"fiber")]
	w.inventory.items[&"wood"] = 2
	w.inventory.items[&"fiber"] = 1
	var uid := b.primary_click(aim)
	var inv_yes := [w.inventory.count(&"wood"), w.inventory.count(&"fiber")]
	b.active = false
	var lp := b.piece_by_uid(uid)
	print("METRIC Kosten: ohne Material %d ('%s', Bestand %s); mit 2 Holz + 1 Faser uid %d bei %s, Bestand danach %s" % [no, msg_no, str(inv_no), uid, str(lp.get("pos", "-")), str(inv_yes)])
	check("Ohne Material abgelehnt (Meldung, Bestand unveraendert)", no < 0 and msg_no != "" and inv_no == [1, 0], msg_no)
	check("Kosten exakt 2 Holz + 1 Faser abgezogen, Leiter steht auf dem Erdgeschoss", uid > 0 and inv_yes == [0, 0] and not lp.is_empty() and absf(float(lp["pos"].y) - y0) < 0.01, str(inv_yes))
	if uid <= 0:
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return

	# ---------------- Aufstieg: von unten (z +0,9, Blick -z) W halten
	await stand(Vector3(cx, y0, cz + 0.9), 0.0)
	notes.clear()
	key(KEY_W, true)
	var t_on := -1
	var t_off := -1
	var k := 0
	var ys := [pl.position.y]
	while k < 400:
		await physics_frame
		k += 1
		ys.append(pl.position.y)
		if t_on < 0 and pl.on_ladder >= 0:
			t_on = k
		if t_on >= 0 and pl.on_ladder < 0:
			t_off = k
			break
	key(KEY_W, false)
	var rise: float = pl.position.y - y0
	var t_up := float(t_off - t_on + 1) / HZ if t_off > 0 else -1.0
	var up_step := max_step(ys)
	var on_ceiling: bool = absf(pl.position.y - top) <= 0.05 and pl.on_ladder < 0
	await run(30)
	var stays := absf(pl.position.y - top) <= 0.05
	print("METRIC Aufstieg: %.3f m in %.3f s (%d Bilder an der Leiter), groesster Hoehensprung je Bild %.4f m, oben auf der Decke %s (Hoehe %.3f, 0,5 s spaeter %.3f), Stelle %s" % [rise, t_up, t_off - t_on + 1, up_step, str(on_ceiling), top, pl.position.y, str(Vector2(pl.position.x - cx, pl.position.z - cz).snapped(Vector2.ONE * 0.01))])
	check("Aufstieg 3,25 m +-0,05 in 2,17 s +-0,20, je Bild <= 0,03 m, ohne Sprung", absf(rise - 3.25) <= 0.05 and absf(t_up - 2.17) <= 0.20 and up_step <= 0.03, "%.3f m / %.3f s / %.4f m" % [rise, t_up, up_step])
	check("Oben: steht auf der Decke (Obergeschoss +-0,05) und bleibt dort", stays and pl.on_ladder < 0, "%.3f" % pl.position.y)

	# ---------------- Von oben: auf der Decke am Lochrand (z -0,6, Rueckseite zum Loch), S halten
	await stand(Vector3(cx, top, cz - 0.6), 0.0)
	var start_top := pl.position.y
	key(KEY_S, true)
	var ys2 := await run(300, func(): return pl.on_ladder < 0 and pl.position.y <= y0 + 0.001)
	key(KEY_S, false)
	var dn_step := max_step(ys2)
	print("METRIC von oben: Start %.3f (Obergeschoss %.2f), Ende %.3f (Erdgeschoss %.2f), %.2f s, groesster Hoehensprung je Bild %.4f m" % [start_top, top, pl.position.y, y0, (ys2.size() - 1) / HZ, dn_step])
	check("Von oben S: klettert hinab, Endhoehe Erdgeschoss +-0,05, je Bild <= 0,03 m", absf(start_top - top) <= 0.05 and absf(pl.position.y - y0) <= 0.05 and dn_step <= 0.03, "%.3f / %.4f m" % [pl.position.y, dn_step])

	# ---------------- Leertaste oben auf der Leiter: freier Fall
	await stand(Vector3(cx, y0, cz + 0.9), 0.0)
	key(KEY_W, true)
	await run(400, func(): return pl.on_ladder >= 0 and pl.position.y >= top - 0.2)
	key(KEY_W, false)
	var h_rel := pl.position.y
	key(KEY_SPACE, true)
	var ys3 := await run(120, func(): return pl.position.y <= y0 + 0.001)
	key(KEY_SPACE, false)
	var t_fall := (ys3.size() - 1) / HZ
	var fall_step := max_step(ys3)
	print("METRIC Leertaste auf der Leiter: losgelassen bei %.3f m ueber dem Erdgeschoss, Fall bis %.3f in %.3f s, groesster Hoehensprung je Bild %.4f m" % [h_rel - y0, pl.position.y, t_fall, fall_step])
	check("Leertaste: freier Fall (%.2f m) in <= 1,0 s, je Bild > 0,10 m" % (h_rel - y0), h_rel - y0 >= 3.0 and absf(pl.position.y - y0) <= 0.05 and t_fall <= 1.0 and fall_step > 0.10, "%.3f s / %.4f m" % [t_fall, fall_step])

	# ---------------- In der Luft: neben der Leiter 1,5 m hoch, W -> keine Bewegung nach oben, Meldung
	release_all()
	pl.position = Vector3(cx, y0 + 1.5, cz + 0.35)
	pl.velocity = Vector3.ZERO
	pl.on_ground = false
	pl.on_ladder = -1
	notes.clear()
	var a0 := pl.position.y
	key(KEY_W, true)
	var ys4 := await run(60)
	key(KEY_W, false)
	var air_up := 0.0
	for y in ys4:
		air_up = maxf(air_up, float(y) - a0)
	print("METRIC in der Luft: groesste Bewegung nach oben %.4f m, an der Leiter %s, Meldungen %s" % [air_up, str(pl.on_ladder >= 0), str(notes)])
	check("In der Luft: 0 m nach oben, Meldung 'In der Luft kein Klettern'", air_up <= 0.0 and "In der Luft kein Klettern" in notes, str(notes))

	# ---------------- Gespannter Bogen: kein Einsteigen, Meldung
	await stand(Vector3(cx, y0, cz + 0.9), 0.0)
	notes.clear()
	var bw = pl.bow
	w.hand.owned[&"bow"] = true   # Bogen in der Hand, Pfeile im Gepaeck, Spannen mit der echten linken Maustaste
	w.hand.current = &"bow"
	w.inventory.items[&"arrow"] = 3
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	mouse_left(true)
	await run(2)
	var drawn: bool = bw != null and bw.drawing
	key(KEY_W, true)
	var ys5 := await run(60)
	key(KEY_W, false)
	if bw != null:
		bw.cancel()   # nicht schiessen
	mouse_left(false)
	w.hand.current = &""
	print("INFO Bogen gespannt vor W: %s" % str(drawn))
	var bow_up := 0.0
	for y in ys5:
		bow_up = maxf(bow_up, float(y) - y0)
	print("METRIC Bogen gespannt: groesste Hoehe ueber dem Erdgeschoss %.4f m, Meldungen %s" % [bow_up, str(notes)])
	check("Gespannter Bogen: 0 m nach oben, Meldung 'Erst den Bogen wegstecken'", drawn and bow_up <= 0.001 and "Erst den Bogen wegstecken" in notes, str(notes))

	# ---------------- Im Wasser: Leiter im flachen Wasser, W -> 0 m nach oben, Meldung
	check("Flaches Wasser fuer die Probe gefunden", wet != Vector3.INF, str(wet))
	if wet != Vector3.INF:
		await stand(Vector3(wet.x, w.terrain.height_at(wet.x, wet.z + 0.4), wet.z + 0.4), 0.0)
		notes.clear()
		var wy0 := pl.position.y
		var wet_in := pl.in_water
		key(KEY_W, true)
		var ys6 := await run(90)
		key(KEY_W, false)
		var wet_up := 0.0
		for y in ys6:
			wet_up = maxf(wet_up, float(y) - wy0)
		print("METRIC im Wasser (Tiefe %.2f m, im Wasser %s): groesste Bewegung nach oben %.4f m, an der Leiter %s, Meldungen %s" % [w.terrain.water_surface_at(wet.x, wet.z) - wet.y, str(wet_in), wet_up, str(pl.on_ladder >= 0), str(notes)])
		check("Im Wasser: 0 m nach oben, Meldung 'Im Wasser kein Klettern'", wet_in and wet_up <= 0.001 and "Im Wasser kein Klettern" in notes, str(notes))

	# ---------------- Gegenprobe ohne Leiter: dieselbe Stelle oben, S -> Fall
	b.remove(uid)
	await stand(Vector3(cx, top, cz - 0.6), 0.0)
	key(KEY_S, true)
	var ys7 := await run(120, func(): return pl.position.y <= y0 + 0.001)
	key(KEY_S, false)
	var t7 := (ys7.size() - 1) / HZ
	print("METRIC Gegenprobe ohne Leiter: von %.3f auf %.3f (%.2f m) in %.3f s, groesster Hoehensprung je Bild %.3f m" % [ys7[0], pl.position.y, float(ys7[0]) - pl.position.y, t7, max_step(ys7)])
	check("Gegenprobe ohne Leiter: 3,25 m Fall in <= 0,85 s", absf(float(ys7[0]) - pl.position.y - 3.25) <= 0.05 and t7 <= 0.85, "%.3f s" % t7)

	# ---------------- Render 160: Leiter an der Aussenwand (Ost), Blick von schraeg oben
	release_all()
	var ox := cx + 2.5
	var ps: Array[Dictionary] = []
	ps.assign(b.pieces.duplicate(true))
	ps.append({"uid": 30, "id": &"ladder", "pos": Vector3(ox, w.terrain.height_at(ox, cz), cz), "rot": 1, "supported": true})
	b.restore(ps, 60)
	pl.position = Vector3(cx + 6.0, w.terrain.height_at(cx + 6.0, cz + 3.0), cz + 3.0)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = Vector3(cx + 6.5, top + 2.5, cz + 4.5)
	cam.look_at(Vector3(ox, y0 + 1.4, cz))
	cam.current = true
	await frames(4)
	for i in 3:
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/160_leiter.png"))
	print("INFO Render renders/160_leiter.png (Leiter an der Ostwand, Blick von schraeg oben)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
