extends SceneTree

## T552: Rauchzeichen. Welt "klein" Seed 1337, Lagerfeuer am Start. allein: Angebot nur mit Torf, E verbraucht genau 1, zweites Mal nur Meldung, Saeule
## aus 300 m am Tag und in der Nacht (dunkle Pixel gegen dieselbe Ansicht ohne Saeule), Flamme dunkler, Symbol auf Karte und Minikarte, Ende nach 120 s,
## Ende mit dem Feuer, Nacht (Shift+E neben Schlafen), Topf am Feuer. --hub: eigenes Zeichen geht an den Mitspieler, seines erscheint hier.
## --althub: ein Hub ohne `smoke` stoert nicht. Die Brenndauer laeuft ueber dieselbe Funktion wie im Spiel, nur in groesseren Schritten.

var fails := 0
var w: Node
var p: Node
var sig: Node
var fire_at := Vector3.ZERO
const UID := 900

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func press(shift := false) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_E
		ev.physical_keycode = KEY_E
		ev.shift_pressed = shift
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func shot() -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func lum(c: Color) -> float:
	return (c.r + c.g + c.b) / 3.0

## Pixel in r, die in `on` um mehr als `d` dunkler sind als in `off`.
static func darker(on: Image, off: Image, d: float, r: Rect2) -> int:
	var n := 0
	var q := Rect2i(r).intersection(Rect2i(Vector2i.ZERO, on.get_size()))
	for y in range(q.position.y, q.end.y):
		for x in range(q.position.x, q.end.x):
			if lum(off.get_pixel(x, y)) - lum(on.get_pixel(x, y)) > d:
				n += 1
	return n

static func changed(a: Image, c: Image, r: Rect2) -> int:
	var n := 0
	var q := Rect2i(r).intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	for y in range(q.position.y, q.end.y):
		for x in range(q.position.x, q.end.x):
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

func on_screen(c: Control, local: Vector2, half: float) -> Rect2:
	var xf := root.get_final_transform() * c.get_global_transform_with_canvas()
	return Rect2(xf * (local - Vector2(half, half)), Vector2(half, half) * 2.0 * xf.get_scale())

## Angebot des Rauchzeichens in dieser Runde (Sortierung wie im Spiel) oder {}.
func offer() -> Dictionary:
	w.interact.resolve()
	for o: Dictionary in w.interact.ordered_offers:
		if str(o.get("id", "")) == "smoke":
			return o
	return {}

func run(sec: float) -> void:   # Brenndauer ueber _process
	for i in int(sec * 10.0):
		sig._process(0.1)

func peat() -> int:
	return w.inventory.count(&"peat")

## Feuer auf ebenem, trockenem Boden, Spieler 1,6 m davor mit Blick darauf.
func setup(pot := false) -> void:
	if fire_at == Vector3.ZERO:
		var s: Vector2 = w.terrain.find_spawn()
		var best := INF
		for r in range(4, 60, 3):
			for k in 16:
				var q := s + Vector2.from_angle(TAU * k / 16.0) * float(r)
				var h: float = w.terrain.height_at(q.x, q.y)
				if h < w.terrain.water_level + 1.0:
					continue
				var d := absf(w.terrain.height_at(q.x + 1.6, q.y) - h) + absf(w.terrain.height_at(q.x, q.y + 1.6) - h)
				if d < best:
					best = d
					fire_at = Vector3(q.x, h, q.y)
	var pieces: Array[Dictionary] = [{"uid": UID, "id": &"campfire", "pos": fire_at, "rot": 0, "supported": true, "burn": 600.0}]
	if pot:
		pieces.append({"uid": UID + 1, "id": &"pot", "pos": fire_at + Vector3(0, 0.4, 0), "rot": 0, "supported": true})
	w.builder.restore(pieces, UID + 2)
	p.position = Vector3(fire_at.x, w.terrain.height_at(fire_at.x, fire_at.z + 1.6) + 0.1, fire_at.z + 1.6)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.camera.rotation.x = -0.4
	p.reset_fall()
	await frames(6)

## Ein Bild fertig gerechnet (Auslesen wartet auf den Renderer), Dauer in ms.
func frame_ms() -> float:
	RenderingServer.force_draw(false)
	RenderingServer.texture_2d_get(root.get_texture().get_rid())
	var t0 := Time.get_ticks_usec()
	RenderingServer.force_draw(false)
	RenderingServer.texture_2d_get(root.get_texture().get_rid())
	return (Time.get_ticks_usec() - t0) / 1000.0

## Bildzeit bei stehender Welt: acht zusaetzliche Saeulen an derselben Stelle, zehn Paare an/aus (Reihenfolge wechselt), Median der Paarunterschiede
## durch acht. Prozent je Saeule.
func cost(plume: Node3D, where: String) -> float:
	var more: Array[Node3D] = []
	for k in 8:
		var c := SmokePlume.signal_column()
		root.add_child(c)
		c.global_position = plume.global_position
		more.append(c)
	await frames(3)
	for c in more:
		c.process_mode = Node.PROCESS_MODE_DISABLED
	var diff: Array[float] = []
	var base: Array[float] = []
	for k in 10:
		var t := {}
		for on: bool in ([true, false] if k % 2 == 0 else [false, true]):
			for c in more:
				c.visible = on
			t[on] = frame_ms()
		base.append(t[false])
		diff.append(t[true] - t[false])
	for c in more:
		c.queue_free()
	base.sort()
	diff.sort()
	var pct := (diff[4] + diff[5]) * 0.5 / 8.0 / base[5] * 100.0
	print("METRIC Bildzeit %s: %.1f ms, je Saeule %+.2f %% (mittlere Haelfte der Paare %+.2f bis %+.2f %%)" % [where, base[5], pct, diff[2] / 8.0 / base[5] * 100.0, diff[7] / 8.0 / base[5] * 100.0])
	return pct

func far_view(hour: float) -> int:
	w.time_of_day.hour = hour
	w._hud_layer.visible = false
	var cam := Camera3D.new()
	cam.far = 8000.0
	cam.fov = 70.0
	root.add_child(cam)
	var best := -INF
	var at := Vector3.ZERO
	for k in 24:   # Standort in 300 m, von dem aus der Hintergrund der Saeule moeglichst frei ist
		var q := Vector2(fire_at.x, fire_at.z) + Vector2.from_angle(TAU * k / 24.0) * 300.0
		var h := maxf(w.terrain.height_at(q.x, q.y), w.terrain.water_level) + 1.7
		var block := -INF
		for j in range(1, 40):
			var m := q.lerp(Vector2(fire_at.x, fire_at.z) * 2.0 - q, j / 40.0)
			block = maxf(block, (w.terrain.height_at(m.x, m.y) - h) / (300.0 * 2.0 * j / 40.0))
		if -block > best:
			best = -block
			at = Vector3(q.x, h, q.y)
	cam.global_position = at
	cam.look_at(fire_at + Vector3(0, 25, 0))
	cam.make_current()
	await frames(8)
	var plume: Node3D = sig.list[0]["plume"]
	w.process_mode = Node.PROCESS_MODE_DISABLED   # Wolken und Gras stehen still: nur die Saeule unterscheidet die Bilder
	var on := await shot()
	plume.visible = false
	var off := await shot()
	var off2 := await shot()
	plume.visible = true
	if hour > 6.0:
		var pct: float = await cost(plume, "aus 300 m")
		check("Bildzeit je Saeule hoechstens +2 %", pct <= 2.0, "%+.2f %%" % pct)
	w.process_mode = Node.PROCESS_MODE_INHERIT
	var need := 0.12 if hour > 6.0 else 0.02
	# nur der Streifen um die Saeule: Wolken und Wasser laufen zwischen den Bildern weiter (Shaderzeit)
	var foot := root.get_final_transform() * cam.unproject_position(fire_at)
	var top := root.get_final_transform() * cam.unproject_position(fire_at + Vector3(0, 70, 0))
	var strip := Rect2(foot.x - 40.0, top.y, 80.0, foot.y - top.y)
	var smoke := darker(on, off, need, strip)
	var noise := darker(off2, off, need, strip)
	var n := smoke - noise
	on.save_png("renders/t552_%s.png" % ("tag" if hour > 6.0 else "nacht"))
	print("METRIC Saeule aus 300 m, %02d Uhr: %d dunklere Pixel im Streifen %s (Bild ohne Saeule gegen sich selbst: %d)" % [int(hour), smoke, strip, noise])
	p.camera.make_current()
	cam.queue_free()
	w._hud_layer.visible = true
	w.time_of_day.hour = 12.0
	return n

## Helligkeit der Flamme (hellste 400 Pixel) bei fester Flammenzeit.
func flame() -> float:
	var node: Node3D = w.builder._nodes[UID]
	(node.get_node("Flame") as FireAnim).time_override = 5.0
	var plume: Variant = sig.list[0]["plume"] if not sig.list.is_empty() else null
	if plume != null:
		plume.visible = false
	var on := await shot()
	(node.get_node("Flame") as Node3D).process_mode = Node.PROCESS_MODE_DISABLED
	(node.get_node("Flame") as Node3D).visible = false
	var off := await shot()
	(node.get_node("Flame") as Node3D).process_mode = Node.PROCESS_MODE_INHERIT
	if plume != null:
		plume.visible = true
	var s := 0.0
	var n := 0
	# nur der Ausschnitt um die Flamme: Gras und Wolken bewegen sich zwischen den Bildern
	var cam: Camera3D = root.get_camera_3d()
	var base := (node.get_node("Flame") as Node3D).global_position
	var mid := root.get_final_transform() * cam.unproject_position(base + Vector3(0, 0.5, 0))
	var half := mid.distance_to(root.get_final_transform() * cam.unproject_position(base + Vector3(0, 0.5, 0) + cam.global_basis.x * 0.7))
	var q := Rect2i(Rect2(mid - Vector2(half, half), Vector2(half, half) * 2.0)).intersection(Rect2i(Vector2i.ZERO, on.get_size()))
	for y in range(q.position.y, q.end.y):
		for x in range(q.position.x, q.end.x):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.12:
				s += lum(a)
				n += 1
	print("METRIC Flamme: %d Pixel, Helligkeit %.3f (Ausschnitt %s)" % [n, s / maxi(n, 1), q])
	return s / maxi(n, 1) if n >= 200 else -1.0

func symbols() -> Array:   # [Pixel Minikarte, Text auf der Karte, Pixel Karte]
	var out := []
	var held: Array[Dictionary] = []
	held.assign(sig.list)
	var mm: Control = w.minimap._dot
	var r := on_screen(mm, Vector2(Minimap.SIZE, Minimap.SIZE) * 0.5, Minimap.SIZE * 0.5)
	var empty: Array[Dictionary] = []
	var a := await shot()
	sig.list = empty
	mm.queue_redraw()
	var b := await shot()
	sig.list = held
	out.append(changed(a, b, r))
	w.map_view.open()
	await frames(8)
	a = await shot()
	var shown: Array = w.map_view.mark_shown.filter(func(m): return str(m["text"]).begins_with("Rauchzeichen"))
	out.append(str(shown[0]["text"]) if not shown.is_empty() else "")
	sig.list = empty
	await frames(2)
	b = await shot()
	sig.list = held
	out.append(changed(a, b, on_screen(w.map_view._you, shown[0]["px"], 12.0)) if not shown.is_empty() else 0)
	w.map_view.close()
	await frames(3)
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 1200.0)   # unter Last bis 1,6 s je Bild; der Waechter soll nur echte Haenger fangen
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	var args := OS.get_cmdline_user_args()
	if not args.has("--hub"):
		w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	sig = w.get("signals")
	if sig == null:
		check("Rauchzeichen vorhanden", false, "alter Stand: 0 Pixel Rauch, kein Angebot")
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w._autosave_t = -1e12
	if args.has("--hub"):
		await coop(args.has("--althub"))
	else:
		await solo()
	print("RAUCHZEICHEN %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)

func solo() -> void:
	await setup()
	w.inventory.items = {}
	check("ohne Torf kein Angebot", offer().is_empty())
	w.inventory.items = {&"peat": 2}
	check("mit Torf Angebot auf E", offer().get("key", &"") == &"e" and w.interact.winner.get("id", "") == "smoke", w.interact.hint)
	var bright: float = await flame()
	var said := []
	sig.notice.connect(func(t): said.append(t))
	await press()
	check("E zuendet: genau 1 Torf weg, Meldung mit Dauer", peat() == 1 and sig.list.size() == 1 and said.size() == 1 and str(said[0]).contains("brennt (120 s)"), "Torf %d, %s" % [peat(), str(said)])
	run(5.0)
	var dim: float = await flame()
	check("Feuer brennt dunkler (Flammenpixel hoechstens 60 % so hell)", bright > 0.0 and dim > 0.0 and dim <= 0.6 * bright, "%.3f -> %.3f" % [bright, dim])
	said.clear()
	await press()
	check("zweites Mal: nur Meldung mit Restzeit, kein Torf weg", peat() == 1 and sig.list.size() == 1 and said.size() == 1 and str(said[0]).contains("brennt schon (noch"), str(said))
	run(20.0)
	check("Tag: >= 200 dunkle Rauchpixel aus 300 m", await far_view(12.0) >= 200)
	check("Nacht: >= 200 dunklere Pixel aus 300 m", await far_view(0.5) >= 200)
	var s := await symbols()
	check("Symbol auf der Minikarte (>= 30 Pixel) und Karte (>= 60 Pixel, mit Namen)", int(s[0]) >= 30 and str(s[1]) != "" and int(s[2]) >= 60, str(s))
	var left: float = sig.list[0]["left"]
	run(left - 1.0)
	check("1 s vor Schluss brennt es noch", sig.list.size() == 1, "Rest vorher %.1f s" % left)
	run(1.3)
	await frames(3)
	check("nach 120 s vorbei: keine Saeule, kein Symbol", sig.list.is_empty() and sig.get_child_count() == 0 and sig.marks().is_empty())
	var again: float = await flame()
	check("Feuer wieder so hell wie vorher (+-5 %)", absf(again - bright) <= 0.05 * bright, "%.3f gegen %.3f" % [again, bright])
	# Feuer weg: das Zeichen endet
	await press()
	check("danach laesst sich ein neues zuenden", sig.list.size() == 1 and peat() == 0)
	w.builder.restore([] as Array[Dictionary], UID + 2)
	run(2.0)
	var still: int = sig.list.size()
	run(2.0)
	check("Feuer abgebaut: Zeichen endet nach 3 s", still == 1 and sig.list.is_empty(), "%d, %d" % [still, sig.list.size()])
	# Nacht: Schlafen behaelt E
	await setup()
	w.inventory.items = {&"peat": 3}
	w.time_of_day.hour = 23.0
	await frames(3)
	w.interact.resolve()
	check("Nacht: E schlaeft, Shift+E Rauchzeichen", w.interact.winner.get("id", "") == "camp" and w.interact.winner_shift.get("id", "") == "smoke", w.interact.hint)
	await press(true)
	check("Shift+E zuendet nachts", sig.list.size() == 1 and peat() == 2 and absf(w.time_of_day.hour - 23.0) < 0.1)
	sig.list[0]["left"] = 0.01
	run(0.2)
	w.time_of_day.hour = 12.0
	# Topf am Feuer
	await setup(true)
	w.interact.resolve()
	check("leerer Topf: E Rauchzeichen, Shift+E Topf aufnehmen", w.interact.winner.get("id", "") == "smoke" and str(w.interact.winner_shift.get("text", "")).begins_with("Topf aufnehmen"), w.interact.hint)
	w.cooking.set_content(w.builder.piece_by_uid(UID + 1), 1)
	w.interact.resolve()
	check("Eintopf im Topf: E bleibt Eintopf nehmen", str(w.interact.winner.get("text", "")).begins_with("Eintopf nehmen"), w.interact.hint)

func coop(old_hub: bool) -> void:
	var t0 := Time.get_ticks_msec()
	while (w.hub == null or not w.hub.online) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	check("am Hub", w.hub != null and w.hub.online)
	await setup()
	w.inventory.items = {&"peat": 1}
	var log := OS.get_environment("PW_BOT_LOG")
	var pid := OS.create_process("python3", ["tools/smoke_signal_bot.py", OS.get_environment("PW_PORT"), log, str(fire_at.x), str(fire_at.y), str(fire_at.z), OS.get_environment("SRV")])
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 25000 and (sig.list.is_empty() or old_hub) and (not old_hub or Time.get_ticks_msec() - t0 < 6000):
		await process_frame
	if not old_hub:
		check("Zeichen des Mitspielers kommt an: Saeule und Symbol", sig.list.size() == 1 and sig.list[0]["plume"] != null and sig.marks().size() == 1 and absf(float(sig.list[0]["pos"].x) - fire_at.x - 6.0) < 0.1, str(sig.marks()))
		var s := await symbols()
		check("sein Symbol steht im Bild (Minikarte >= 30, Karte >= 60 Pixel)", int(s[0]) >= 30 and int(s[2]) >= 60, str(s))
	var flashed := []
	await press()
	t0 = Time.get_ticks_msec()
	var got := ""
	while Time.get_ticks_msec() - t0 < 6000:
		await process_frame
		for l in root.find_children("*", "Label", true, false):
			if (l as Label).is_visible_in_tree() and (l as Label).text.contains("Unbekannter Typ"):
				flashed.append((l as Label).text)
		got = FileAccess.get_file_as_string(log)
		if not old_hub and got.contains("\"smoke\""):
			break
	var own: Dictionary = sig.at(Vector2i.ZERO, fire_at)
	if old_hub:
		check("alter Hub: eigenes Zeichen brennt, keine Fehlermeldung, Verbindung bleibt", not own.is_empty() and flashed.is_empty() and w.hub.online and peat() == 0, str(flashed))
	else:
		check("eigenes Zeichen kommt beim Mitspieler an (Ort, Rest bis 120 s)", not own.is_empty() and got.contains("\"smoke\"") and got.contains("\"name\""), got.right(200))
	OS.kill(pid)
