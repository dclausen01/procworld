extends SceneTree

## T58: Wildtiere in der echten Szene (Xvfb/Vulkan): Tiere im Bild (Differenz mit/ohne), weit von der Kartenmitte sichtbar (kein T39-Fehler),
## Draw-Calls und Bildzeit mit/ohne. Aufruf ueber tools/wildlife_check.sh. Schreibt renders/42_wildlife.png und 42_wildlife_far.png.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

## Fenster um das Tier im Bild (Projektion der Tierposition), damit Bewegung ausserhalb (Wasser, Gras) nicht mitzaehlt.
var win := Rect2i(0, 0, 1280, 720)

func set_window(w: Node, a: Dictionary) -> void:
	var cam: Camera3D = w.player.camera
	var p: Vector3 = a["pos"] + Vector3(0, 0.6, 0)
	var s := cam.unproject_position(p)
	win = Rect2i(int(s.x) - 90, int(s.y) - 80, 180, 160).intersection(Rect2i(0, 0, 1280, 720))

func diff_count(a: Image, b: Image) -> int:
	var n := 0
	for y in range(win.position.y, win.end.y):
		for x in range(win.position.x, win.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

func median_frame_ms(n: int) -> float:
	var ts := []
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		ts.append(float(now - last) / 1000.0)
		last = now
	ts.sort()
	return ts[n / 2]

func look_at_animal(w: Node, a: Dictionary, dist: float, up: float) -> void:
	var p: Vector3 = a["pos"]
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	# Kamera seitlich versetzt, auf dem Boden darunter, Blick zum Tier
	var cx := p.x + dist
	var cz := p.z + dist * 0.4
	player.place_at(cx, cz)
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(cx, f.height_at(cx, cz) + up, cz)
	cam.look_at(p + Vector3(0, 0.7, 0))

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.flowers.visible = false
	var wl: Wildlife = w.wildlife
	wl.set_process(false)   # Tiere stehen fuer die Vergleichsbilder
	var n := wl.animals.size()
	check("T58 Tiere in der Welt", n > 30 and wl.count(&"deer") > 5 and wl.count(&"hare") > 5, "%d Tiere (%d Rehe, %d Hasen)" % [n, wl.count(&"deer"), wl.count(&"hare")])
	# Gruppe von Rehen
	var deer: Dictionary = {}
	for a in wl.animals:
		if a["sp"] == &"deer":
			deer = a
			break
	look_at_animal(w, deer, 6.5, 2.4)
	set_window(w, deer)
	await frames(4)
	wl.visible = true
	var with_a: Image = await shot()
	var draw_with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	wl.visible = false
	var without_a: Image = await shot()
	var draw_without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	wl.visible = true
	with_a.save_png("res://renders/42_wildlife.png")
	var d1 := diff_count(with_a, without_a)
	check("T58 Reh im Bild (Differenz mit/ohne Tiere)", d1 > 300, "%d Pixel im Fenster %s" % [d1, str(win)])
	check("T58 Draw-Calls: hoechstens 2 mehr (zwei MultiMeshes)", draw_with - draw_without <= 2 and draw_with - draw_without >= 0, "%d mit, %d ohne" % [draw_with, draw_without])
	# Hase aus der Naehe
	var hare: Dictionary = {}
	for a in wl.animals:
		if a["sp"] == &"hare":
			hare = a
			break
	look_at_animal(w, hare, 4.0, 1.2)
	set_window(w, hare)
	await frames(4)
	var h_with: Image = await shot()
	h_with.save_png("res://renders/42_wildlife_hare.png")
	wl.visible = false
	var h_without: Image = await shot()
	wl.visible = true
	check("T58 Hase im Bild", diff_count(h_with, h_without) > 60, "%d Pixel" % diff_count(h_with, h_without))
	# Das am weitesten von der Kartenmitte entfernte Tier (T39: nichts darf in der Ferne verschwinden)
	var far_a: Dictionary = wl.animals[0]
	var far_d := 0.0
	for a in wl.animals:
		if a["sp"] != &"deer":
			continue
		var d: float = Vector2(a["pos"].x, a["pos"].z).length()
		if d > far_d:
			far_d = d
			far_a = a
	look_at_animal(w, far_a, 6.5, 2.4)
	set_window(w, far_a)
	await frames(4)
	var f_with: Image = await shot()
	f_with.save_png("res://renders/42_wildlife_far.png")
	wl.visible = false
	var f_without: Image = await shot()
	wl.visible = true
	var d3 := diff_count(f_with, f_without)
	check("T58 Tier %.0f m von der Kartenmitte sichtbar" % far_d, far_d > 300.0 and d3 > 200, "%d Pixel im Fenster" % d3)
	# Flucht in der echten Szene: Spieler 6 m neben das Tier, Zeit laeuft ueber advance
	var p0: Vector3 = deer["pos"]
	var pl := Vector3(p0.x + 6.0, p0.y, p0.z)
	for k in 30:
		wl.advance(0.1, pl)
	var p1: Vector3 = deer["pos"]
	check("T58 Flucht in der Szene: Abstand waechst", Vector2(pl.x - p1.x, pl.z - p1.z).length() >= 12.0, "6 m -> %.1f m" % Vector2(pl.x - p1.x, pl.z - p1.z).length())
	# Simulationskosten je Bild (alle Tiere, auch die fernen)
	var t0 := Time.get_ticks_usec()
	for k in 200:
		wl.advance(0.016, pl)
	var per := float(Time.get_ticks_usec() - t0) / 200.0 / 1000.0
	check("T58 Simulation aller Tiere je Bild unter 1 ms", per < 1.0, "%.3f ms fuer %d Tiere" % [per, n])
	# Bildzeit mit/ohne (abwechselnd, 3 Laeufe), Tiere laufen (Simulation je Bild)
	look_at_animal(w, deer, 9.0, 1.7)
	var ms := {"mit": [], "ohne": []}
	wl.set_process(true)
	for run in 3:
		for mode in ["mit", "ohne"]:
			wl.visible = mode == "mit"
			wl.set_process(mode == "mit")
			await frames(4)
			(ms[mode] as Array).append(await median_frame_ms(15))
	var mm: float = (ms["mit"] as Array).min()
	var mo: float = (ms["ohne"] as Array).min()
	check("T58 Bildzeit hoechstens +5 %", mm <= mo * 1.05, "%.2f ms mit, %.2f ms ohne (%+.1f %%)" % [mm, mo, (mm / mo - 1.0) * 100.0])
	quit(1 if fails > 0 else 0)
