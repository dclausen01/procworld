extends SceneTree

## T490: die rechte Hand haelt die Floete. Echte Welt, Floete ueber Tab - Gepaeck in die Hand, Bildproben 1280x720.
## Zugriff nur ueber Knotennamen, damit der alte Stand rot wird statt nicht zu starten.
## "Hand beruehrt Floete": Anteil der Floeten-Silhouette (ohne Hand gerendert), der von Handpixeln bedeckt ist oder an sie grenzt (8er-Nachbarschaft).

var fails := 0
var w: Node
var win: Vector2i

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await process_frame
	key(code, false)
	await process_frame

func run(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()

func grab() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func diff(a: Image, b: Image) -> PackedByteArray:
	var m := PackedByteArray()
	m.resize(win.x * win.y)
	for y in win.y:
		for x in win.x:
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.04:
				m[y * win.x + x] = 1
	return m

## Pixel, die verschwinden, wenn man `nodes` ausblendet.
func mask(nodes: Array) -> PackedByteArray:
	var a := await grab()
	var was: Array = []
	for n: Node3D in nodes:
		was.append(n.visible)
		n.visible = false
	var b := await grab()
	for i in nodes.size():
		(nodes[i] as Node3D).visible = was[i]
	return diff(a, b)

func count(m: PackedByteArray) -> int:
	return m.count(1)

## Anteil der Pixel von `a`, die in `b` liegen oder an `b` grenzen.
func touching(a: PackedByteArray, b: PackedByteArray) -> float:
	var all := 0
	var hit := 0
	for y in range(1, win.y - 1):
		for x in range(1, win.x - 1):
			var i := y * win.x + x
			if a[i] == 0:
				continue
			all += 1
			for d in [-win.x - 1, -win.x, -win.x + 1, -1, 0, 1, win.x - 1, win.x, win.x + 1]:
				if b[i + d] == 1:
					hit += 1
					break
	return float(hit) / maxf(all, 1)

## Mitte der Handflaeche und Finger (Netzpunkte nahe am Griff, ohne Aermel) in Weltkoordinaten.
func hand_centre(h: MeshInstance3D) -> Vector3:
	var sum := Vector3.ZERO
	var n := 0
	for v: Vector3 in h.mesh.get_faces():
		if v.length() < 0.085:
			sum += v
			n += 1
	return h.global_transform * (sum / maxf(n, 1))

func flat_spot(f: HeightField) -> Vector2:
	var s := f.find_spawn()
	for ring in range(1, 40):
		for k in 24:
			var p := s + Vector2.from_angle(float(k) * TAU / 24.0) * float(ring) * 4.0
			var ok := true
			for d in 13:   # 12 m nach Norden eben und trocken
				var h := f.height_at(p.x, p.y - d)
				ok = ok and h > f.water_surface_at(p.x, p.y - d) + 0.4 and absf(h - f.height_at(p.x, p.y)) < 1.5
			if ok:
				return p
	return s

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if await ToolGuard.await_world(self, w):
		await body()
	print("FLUTEHOLD %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func body() -> void:
	await frames(5)
	win = root.size
	var hand: HandTool = w.hand
	var pl: PlayerController = w.player
	var b: Builder = w.builder
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	var spot := flat_spot(w.terrain)
	pl.place_at(spot.x, spot.y)
	pl.yaw = 0.0
	b.pieces.append({"uid": 8801, "id": &"workbench", "pos": pl.position + Vector3(6, 0, 0), "rot": 0, "supported": true})
	b._reg_check()
	w.inventory.items[&"wood"] = 2
	w.inventory.items[&"fiber"] = 1
	hand.craft(&"flute")
	await tap(KEY_TAB)
	await frames(3)
	var btn := w.ui.find_child("LuggageBtn_flute", true, false) as Button
	if btn != null:
		btn.pressed.emit()
	await run(1.0)
	check("Floete ueber Tab - Gepaeck in der Hand", hand.flute_out and not w.ui.panel_open)
	var flute := hand.get_node_or_null("Flute") as Node3D
	var fist := hand.get_node_or_null("Flute/Hand") as MeshInstance3D
	var empty := hand.get_node_or_null("EmptyHand") as Node3D
	var tube: Array = flute.get_children().filter(func(n: Node): return n.name != "Hand")
	var cam := root.get_camera_3d()
	await run(0.5)
	Engine.time_scale = 0.0
	(await grab()).save_png("res://renders/t490_floete.png")   # Sichtprobe: ebener Grund, Blick geradeaus
	print("INFO Sichtprobe gespeichert")
	# Bildproben vor dem Himmel
	Engine.time_scale = 1.0
	pl.pitch = 0.7
	await run(1.0)
	Engine.time_scale = 0.0
	var m_tube := await mask(tube)
	var m_fist := await mask([fist] if fist != null else [])
	var n_fist := count(m_fist)
	var m_alone := PackedByteArray()
	if fist != null:
		fist.visible = false
		m_alone = await mask(tube)
		fist.visible = true
	else:
		m_alone = m_tube
	var share := touching(m_alone, m_fist)
	check("Hand greift: >= 25 % der Floeten-Silhouette an/unter Handpixeln", share >= 0.25, "%.0f %% von %d px (sichtbar %d px)" % [share * 100.0, count(m_alone), count(m_tube)])
	check("Hand in Griffpose: >= 3000 Handpixel", n_fist >= 3000, "%d px" % n_fist)
	var hc := hand_centre(fist) if fist != null else (empty.global_transform.origin if empty != null else Vector3.ZERO)
	var axis := flute.global_transform.basis.y.normalized() if fist != null else flute.global_transform.basis.z.normalized()
	var rel := hc - flute.global_position
	var off := (rel - axis * rel.dot(axis)).length()
	check("Handmitte <= 0,03 m von der Rohrachse", off <= 0.03, "%.3f m" % off)
	var m_empty := await mask([empty])
	check("die leere Ruhehand ist nicht zusaetzlich sichtbar (Rauschen <= 20 px)", count(m_empty) <= 20 and not empty.visible, "%d px" % count(m_empty))
	var centre := Vector2(win) * 0.5
	var near := 0
	for y in range(int(centre.y) - 40, int(centre.y) + 41):
		for x in range(int(centre.x) - 40, int(centre.x) + 41):
			if Vector2(x, y).distance_to(centre) <= 40.0 and (m_tube[y * win.x + x] == 1 or m_fist[y * win.x + x] == 1):
				near += 1
	check("Fadenkreuz frei (40 px um die Mitte)", near == 0 and count(m_tube) > 300, "%d px" % near)
	Engine.time_scale = 1.0
	pl.pitch = 0.0
	await run(1.0)
	# Stillstand und Gehen (2 s)
	var still := await track(flute, fist, cam, 2.0)
	check("Stillstand: <= 1 px", still[0] <= 1.0, "%.2f px" % still[0])
	key(KEY_W, true)
	await run(0.5)
	var z0 := pl.position
	var walk := await track(flute, fist, cam, 2.0)
	var went := pl.position.distance_to(z0)
	key(KEY_W, false)
	await run(1.0)
	check("Gehen: Hand und Floete wippen >= 6 px Spitze-Spitze", walk[0] >= 6.0 and went > 3.0, "%.1f px, %.1f m gelaufen" % [walk[0], went])
	check("Gehen: Abstand Hand-Floete konstant (< 0,005 m)", fist != null and walk[1] < 0.005, "%.4f m" % walk[1])
	# Ton: kleines Heben
	var y0 := cam.unproject_position(flute.global_position).y
	key(KEY_1, true)
	var top := y0
	for i in 8:
		await process_frame
		top = minf(top, cam.unproject_position(flute.global_position).y)
	key(KEY_1, false)
	await run(0.5)
	var y1 := cam.unproject_position(flute.global_position).y
	check("Ton: Rohr hebt sich kurz und kommt zurueck", y0 - top > 2.0 and absf(y1 - y0) < 0.5, "%.1f px, danach %.2f" % [y0 - top, y1 - y0])
	print("INFO Menues")
	# Pausenmenue (Esc) und Spickzettel (F1): Hand und Floete im Bild weg (T464)
	for spec in [["Pausenmenue (Esc)", KEY_ESCAPE, &"pause"], ["Spickzettel (F1)", KEY_F1, &"cheat_sheet"]]:
		await tap(spec[1])
		await run(0.5)
		Engine.time_scale = 0.0
		var open := Modals.is_open(spec[2])
		var px := count(await mask([flute, empty]))
		Engine.time_scale = 1.0
		check("%s offen: Hand und Floete 0 Pixel" % spec[0], open and px <= 20, "offen %s, %d px" % [open, px])
		await tap(spec[1])
		await run(0.5)
	print("INFO Schwimmen")
	# Schwimmen
	var f: HeightField = w.terrain
	var deep := Vector2.INF
	for ring in range(1, 200):
		for k in 24:
			var p := spot + Vector2.from_angle(float(k) * TAU / 24.0) * float(ring) * 4.0
			if f.water_surface_at(p.x, p.y) - f.height_at(p.x, p.y) > 2.5:
				deep = p
				break
		if deep != Vector2.INF:
			break
	pl.place_at(deep.x, deep.y)
	pl.position.y = f.water_surface_at(deep.x, deep.y)
	await run(2.0)
	pl.pitch = 0.7
	await run(0.5)
	Engine.time_scale = 0.0
	var wet := await mask([flute, empty])
	Engine.time_scale = 1.0
	check("Schwimmen: 0 Pixel Hand und Floete", pl.swimming and count(wet) == 0, "schwimmt %s, %d px" % [pl.swimming, count(wet)])

## `s` Sekunden verfolgen: [Spitze-Spitze der Floete im Bild (px), Schwankung des Abstands Hand-Floete (m)].
func track(flute: Node3D, fist: MeshInstance3D, cam: Camera3D, s: float) -> Array:
	var lo := Vector2(INF, INF)
	var hi := -lo
	var dmin := INF
	var dmax := -INF
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()
		var p := cam.unproject_position(flute.global_position)
		lo = lo.min(p)
		hi = hi.max(p)
		if fist != null:
			var d := hand_centre(fist).distance_to(flute.global_position)
			dmin = minf(dmin, d)
			dmax = maxf(dmax, d)
	return [(hi - lo).length(), dmax - dmin if fist != null else INF]
