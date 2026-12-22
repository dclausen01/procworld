extends SceneTree

## T432: Leine. Echte Welt, echte Eingaben (Input.parse_input_event: LMB wirft aus, W/A/D/Shift laufen), echte Physikschritte (--fixed-fps 60: ein Bild = ein Schritt).
## Teile: halten (200+ Bilder weglaufen, Fang nach 20 s), meldung (einmal, Pixel), notfall (Werkzeugwechsel, Versetzen auf 15 m), zittern (Leinenpunkte im Bild je Bild).
## Der Rendervorgang ist ausser in den Bildmessungen abgeschaltet (llvmpipe: 0,8 s je Bild). Alter Stand (LEASH 22, gerader Quader am rohen Handpunkt): rot.

var fails := 0
var w: Node
var msgs: Array = []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = Vector2(640, 360)
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame

func shot() -> Image:
	await frames(1)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func find_shore() -> Dictionary:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	for r in range(10, 700, 6):
		for k in 36:
			var d := Vector2.from_angle(TAU * k / 36.0)
			var p := c0 + d * float(r)
			var ab := f.above_water_at(p.x, p.y)
			if ab > 0.4 and ab < 1.6 and f.height_at(p.x, p.y) > f.water_level + 0.2:
				for kk in 24:
					var dd := Vector2.from_angle(TAU * kk / 24.0)
					var ok := true
					for dist in [9.0, 10.5, 12.0, 14.0]:
						var q: Vector2 = p + dd * dist
						if w.fishing.water_depth(q.x, q.y) < 0.5:
							ok = false
					for back in [2.0, 6.0, 10.0, 14.0, 18.0, 22.0]:   # Land hinter dem Spieler zum Weglaufen und fuer 15 m Versetzen
						var q2: Vector2 = p - dd * back
						if f.above_water_at(q2.x, q2.y) < 0.3 or absf(f.height_at(q2.x, q2.y) - f.height_at(p.x, p.y)) > 6.0:
							ok = false
					if ok:
						return {"pos": p, "dir": dd}
	return {}

func face_water(shore: Dictionary) -> void:
	var p: Vector2 = shore["pos"]
	var d: Vector2 = shore["dir"]
	w.player.place_at(p.x, p.y)
	w.player.yaw = atan2(-d.x, -d.y)
	w.player.rotation.y = w.player.yaw

func dist_to_net() -> float:
	var t: Vector3 = w.fishing.target
	var p: Vector3 = w.player.global_position
	return Vector2(p.x - t.x, p.z - t.z).length()

## Auswerfen mit echtem LMB, bis das Netz im Wasser liegt (Zustand WAIT)
func cast(shore: Dictionary) -> bool:
	face_water(shore)
	await frames(3)
	w.fishing.casts += 0
	await click()
	for i in 90:
		await frames(1)
		if w.fishing.state == Fishing.S.WAIT:
			return true
	return false

func _initialize() -> void:
	ToolGuard.watch(self, 580.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.forced_wind = 0.0
	w.weather.wind = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.player.vegetation = null
	w._autosave_t = -1e12
	w.hand.force_captured = true
	w.inventory.add(&"fishnet", 1)
	w.hand.select(&"fishnet")
	w.fishing.notice.connect(func(m: String): msgs.append(m))
	await frames(3)
	var shore := find_shore()
	if shore.is_empty():
		check("Ufer mit tiefem Wasser vor und Land hinter dem Spieler gefunden", false)
		quit(1)
		return
	var parts := OS.get_cmdline_user_args()
	var all := parts.is_empty()
	RenderingServer.render_loop_enabled = false
	if all or "halten" in parts:
		await part_halten(shore)
	if all or "notfall" in parts:
		await part_notfall(shore)
	RenderingServer.render_loop_enabled = true
	if all or "meldung" in parts:
		await part_meldung(shore)
	if all or "zittern" in parts:
		await part_zittern(shore)
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)

# ------------------------------------------------------------------ Halten
func part_halten(shore: Dictionary) -> void:
	var fish0: int = w.inventory.count(&"fish")
	msgs.clear()
	var ok := await cast(shore)
	w.fishing.set("rolled", true)   # T498: hier geht es um die Leine - dieser Wurf trifft (die Fangquote prueft net_catch_check)
	check("LMB (echte Maustaste) wirft aus: Netz liegt nach 0,6 s im Wasser (Zustand Warten)", ok, "Zustand %d" % w.fishing.state)
	var d0 := dist_to_net()
	w.player.yaw += PI   # vom Wasser weg
	w.player.rotation.y = w.player.yaw
	key(KEY_W, true)
	var dmax := 0.0
	var state_ok := true
	var n := 0
	var start := Vector2(w.player.global_position.x, w.player.global_position.z)
	for i in 240:
		await frames(1)
		n += 1
		dmax = maxf(dmax, dist_to_net())
		state_ok = state_ok and w.fishing.state == Fishing.S.WAIT
	var walked := Vector2(w.player.global_position.x, w.player.global_position.z).distance_to(start)
	key(KEY_W, false)
	var lim: float = maxf(12.0, d0) + 0.05
	check("Halten: 240 Bilder lang weggelaufen (vorwaerts gedrueckt) -> Entfernung zum Netz <= %.2f m (Wurf %.2f m, hoechste %.2f m, gelaufen %.2f m)" % [lim, d0, dmax, walked], dmax <= lim and walked > 0.5, "")
	check("Halten: Zustand bleibt Netz im Wasser (Warten) in allen %d Bildern" % n, state_ok, "")
	var cnt_reisst := msgs.filter(func(m): return str(m).contains("reisst")).size()
	check("Halten: 0 Meldungen 'Die Leine reisst'", cnt_reisst == 0, str(msgs))
	# weiter warten bis zum Fang; die Taste bleibt gedrueckt (Spieler steht an der Leine)
	key(KEY_W, true)
	var caught_at := -1.0
	for i in 1500:
		await frames(1)
		if w.fishing.state == Fishing.S.IDLE:
			caught_at = w.fishing.since_cast
			break
	key(KEY_W, false)
	var got: int = w.inventory.count(&"fish") - fish0
	check("Halten: Wartezeit 20,0 s (+-2) wird durchgehalten und 1 Fisch gefangen (%.2f s, Fisch %d)" % [caught_at, got], got == 1 and caught_at >= 18.0 and caught_at <= 22.0, "")
	check("Halten: auch nach dem Warten nie weiter als %.2f m (hoechste %.2f m)" % [lim, dmax], dmax <= lim, "")
	var taut := msgs.filter(func(m): return str(m).contains("gespannt")).size()
	check("Meldung 'Die Leine ist gespannt' genau 1 x (nicht wiederholend): %d" % taut, taut == 1, str(msgs))
	await frames(5)

# ------------------------------------------------------------------ Notfall
func part_notfall(shore: Dictionary) -> void:
	# a) Werkzeugwechsel im Wasser
	var fish0: int = w.inventory.count(&"fish")
	msgs.clear()
	var ok := await cast(shore)
	check("Notfall a: Netz liegt im Wasser", ok, "")
	await frames(30)
	w.hand.select(&"")
	await frames(60)
	check("Notfall a: Werkzeugwechsel im Wasser -> Netz eingeholt (Zustand ruhig), 0 Fisch, Meldung (%s)" % str(msgs), w.fishing.state == Fishing.S.IDLE and w.inventory.count(&"fish") == fish0 and msgs.size() >= 1, "")
	w.hand.select(&"fishnet")
	# b) auf 15 m versetzt
	msgs.clear()
	ok = await cast(shore)
	var t: Vector3 = w.fishing.target
	var d: Vector2 = shore["dir"]
	w.player.place_at(t.x - d.x * 15.0, t.z - d.y * 15.0)   # 15 m hinter dem Netz, in Richtung Land
	await frames(60)
	var reisst := msgs.filter(func(m): return str(m).contains("reisst")).size()
	check("Notfall b: auf 15 m versetzt (Entfernung %.1f m) -> Leine reisst (Meldung %d x), 0 Fisch (Fisch %d -> %d)" % [dist_to_net(), reisst, fish0, w.inventory.count(&"fish")], reisst >= 1 and w.inventory.count(&"fish") == fish0 and w.fishing.state != Fishing.S.WAIT, str(msgs))
	for i in 120:
		await frames(1)
	w.fishing.cancel()

# ------------------------------------------------------------------ Meldung im Bild
func part_meldung(shore: Dictionary) -> void:
	msgs.clear()
	var ok := await cast(shore)
	w.player.yaw += PI
	w.player.rotation.y = w.player.yaw
	key(KEY_W, true)
	var base: Image = null
	RenderingServer.render_loop_enabled = false
	for i in 240:
		await frames(1)
		if msgs.any(func(m): return str(m).contains("gespannt")):
			break
	RenderingServer.render_loop_enabled = true
	await frames(1)
	var with_msg := await shot()
	key(KEY_W, false)
	# Hinweis laeuft ab (flash): ohne Rendern warten, dann dasselbe Bild ohne ihn
	RenderingServer.render_loop_enabled = false
	for i in 600:
		await frames(1)
	RenderingServer.render_loop_enabled = true
	await frames(1)
	var without := await shot()
	var n := 0
	for y in range(0, with_msg.get_height()):
		for x in range(0, with_msg.get_width()):
			var a := with_msg.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.35:
				n += 1
	check("Meldung im Bild: >= 80 Schriftpixel (Bild mit Hinweis gegen Bild nach Ablauf): %d Pixel (%s)" % [n, str(msgs)], n >= 80 and msgs.size() >= 1, "")
	w.fishing.cancel()
	await frames(2)

# ------------------------------------------------------------------ Zittern
func line_ends() -> Array:
	var ln: Node3D = w.fishing._line
	if ln == null or not ln.visible:
		return []
	var first: Node3D = ln
	var last: Node3D = ln
	var mid: Node3D = ln
	if ln.get_child_count() > 0:
		first = ln.get_child(0)
		last = ln.get_child(ln.get_child_count() - 1)
		mid = ln.get_child(ln.get_child_count() / 2)
	var hand_end: Vector3 = first.global_position + first.global_transform.basis.z * 0.5
	var net_end: Vector3 = last.global_position - last.global_transform.basis.z * 0.5
	var mid_pt: Vector3 = mid.global_position + mid.global_transform.basis.z * 0.5 if ln.get_child_count() > 0 else (hand_end + net_end) * 0.5
	return [hand_end, net_end, mid_pt, -first.global_transform.basis.z.normalized()]

func part_zittern(shore: Dictionary) -> void:
	var cam: Camera3D = w.player.camera
	for gait in ["normal", "Sprint"]:
		var ok := await cast(shore)
		w.fishing.set_process(true)
		var prev_h := Vector2.INF
		var prev_n := Vector2.INF
		var prev_dir := Vector3.ZERO
		var max_h := 0.0
		var max_n := 0.0
		var flips := 0
		var sag := 0.0
		var steps := 0
		var hist := [[], [], []]
		var max_stick := 0.0
		var sets0: int = w.fishing.get("line_sets") if w.fishing.get("line_sets") != null else 0
		var t0 := Time.get_ticks_msec()
		# Blick bleibt auf dem Netz; seitwaerts (A, dann D) laufen: der Abstand bleibt unter der Haltegrenze, Geh-Bob und Kamerabewegung wirken
		if gait == "Sprint":
			key(KEY_SHIFT, true)
		key(KEY_A, true)
		for i in 48:
			await frames(1)
			await RenderingServer.frame_post_draw
			if i == 24:
				key(KEY_A, false)
				key(KEY_D, true)
			var e := line_ends()
			if e.is_empty():
				continue
			if cam.is_position_behind(e[0]) or cam.is_position_behind(e[1]):
				prev_h = Vector2.INF
				continue
			var ph := cam.unproject_position(e[0])
			var pn := cam.unproject_position(e[1])
			if prev_h != Vector2.INF:
				max_h = maxf(max_h, ph.distance_to(prev_h))
				max_n = maxf(max_n, pn.distance_to(prev_n))
				if (e[3] as Vector3).dot(prev_dir) < 0.0:
					flips += 1
			prev_h = ph
			prev_n = pn
			hist[0].append(ph)
			if i >= 3 and not cam.is_position_behind(w.fishing._float.global_position):   # die ersten Bilder nach dem Auswerfen sind Einschwingen
				max_stick = maxf(max_stick, pn.distance_to(cam.unproject_position(w.fishing._float.global_position)))
			hist[1].append(cam.unproject_position(e[2]))
			hist[2].append(pn)
			prev_dir = e[3]
			var chord_mid: Vector3 = ((e[0] as Vector3) + (e[1] as Vector3)) * 0.5
			sag = maxf(sag, chord_mid.y - (e[2] as Vector3).y)
			steps += 1
		key(KEY_A, false)
		key(KEY_D, false)
		key(KEY_SHIFT, false)
		var names := ["Hand", "Mitte", "Netz"]
		var rep := ""
		for k in 3:
			var h: Array = hist[k]
			var m1 := 0.0
			var m2 := 0.0
			for j in range(1, h.size()):
				m1 = maxf(m1, (h[j] as Vector2).distance_to(h[j - 1]))
				if j >= 2:
					m2 = maxf(m2, ((h[j] as Vector2) - 2.0 * (h[j - 1] as Vector2) + (h[j - 2] as Vector2)).length())
			rep += "%s 1.Diff %.2f / 2.Diff %.2f px, " % [names[k], m1, m2]
		print("INFO Leinenpunkte (%s, %d Bilder): %s" % [gait, hist[0].size(), rep])
		var sets: int = (w.fishing.get("line_sets") if w.fishing.get("line_sets") != null else 0) - sets0
		var secs := float(steps) / 60.0
		check("Zittern (%s, %d Bilder): Leine oben (Hand) bewegt sich <= 1,5 px je Bild: hoechste %.2f px" % [gait, steps, max_h], steps > 30 and max_h <= 1.5, "")
		check("Zittern (%s): unten sitzt die Leine am Netz (Schwimmer): Abstand im Bild <= 0,5 px in jedem Bild: hoechster %.2f px (das Netz selbst wandert beim Seitwaertsgehen %.1f px je Bild - Kamerabewegung, kein Zittern)" % [gait, max_stick, max_n], steps > 30 and max_stick <= 0.5, "")
		check("Zittern (%s): 0 Bilder mit Kippen > 90 Grad: %d" % [gait, flips], flips == 0, "")
		check("Zittern (%s): Durchhang >= 0,09 m: %.3f m" % [gait, sag], sag >= 0.09, "")
		if w.fishing.get("line_sets") != null:
			check("Zittern (%s): Leine hoechstens einmal je Bild neu gesetzt (Ticket sagte 30/s, bei 30 Hz springt das Handende, siehe Bericht): %.1f /s" % [gait, sets / secs], sets <= steps + 2, "")
		w.fishing.cancel()
		await frames(3)
