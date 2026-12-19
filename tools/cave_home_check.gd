extends SceneTree

## T472: eine zusaetzliche Hoehle auf der Heimatinsel. `--nur ableitung` (kopflos): 20 Seeds je klein und archipel; die Heimatinsel wird hier mit einem
## EIGENEN Raster (6 m) gesucht. `--nur spiel` (mit Bild): klein, Seed 1337 - Eingang aus 15 m, Hinweis einmal, Gang mit echter Taste W.

var fails := 0
var w: Node
var p: Node
var CV = load("res://scripts/caves.gd")

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func derive_home(f: HeightField) -> Array:
	for m in CV.get_script_method_list():
		if m["name"] == "derive" and (m["args"] as Array).size() >= 2:
			return CV.callv("derive", [f, true])
	return CV.derive(f)   # alter Stand: keine Start-Hoehle

func land(f: HeightField) -> Dictionary:
	var sp := f.find_spawn()
	var half := f.config.size_m * 0.5 - 6.0
	var seen := {Vector2i.ZERO: true}
	var todo: Array[Vector2i] = [Vector2i.ZERO]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := c + d
			var pos := sp + Vector2(q) * 6.0
			if seen.has(q) or absf(pos.x) > half or absf(pos.y) > half or f.height_at(pos.x, pos.y) <= f.water_level + 0.3:
				continue
			seen[q] = true
			todo.append(q)
	return seen

func derivation() -> void:
	var bad := {"anzahl": [], "insel": [], "schwelle": [], "nass": [], "alt": [], "abstand": [], "det": []}
	var lo := 1e9
	var hi := 0.0
	var dlo := 1e9
	var dhi := 0.0
	var on_land_total := []
	for preset: StringName in [&"klein", &"archipel"]:
		for k in range(1, 21):
			var cfg := WorldConfig.new()
			cfg.apply_preset(preset)
			cfg.world_seed = k * 1337
			var f := HeightField.new()
			f.data_only = true
			f.generate(cfg)
			f.make_lakes([])
			var tag := "%s/%d" % [preset, cfg.world_seed]
			var old: Array = CV.derive(f)
			var all := derive_home(f)
			var homes := all.filter(func(c): return c.get("home", false))
			if homes.size() != 1 or all.size() != old.size() + 1:
				bad["anzahl"].append("%s: alt %d, neu %d, Start-Hoehlen %d" % [tag, old.size(), all.size(), homes.size()])
				continue
			if str(all.slice(0, old.size())) != str(old):
				bad["alt"].append(tag)
			if str(derive_home(f)) != str(all):
				bad["det"].append(tag)
			var h: Dictionary = homes[0]
			var m: Vector3 = h["mouth"]
			var d: Vector2 = h["dir"]
			var sp := f.find_spawn()
			var cell := Vector2i(roundi((m.x - sp.x) / 6.0), roundi((m.z - sp.y) / 6.0))
			var on := false
			var seen := land(f)
			for dx in range(-1, 2):
				for dz in range(-1, 2):
					on = on or seen.has(cell + Vector2i(dx, dz))
			if not on:
				bad["insel"].append(tag)
			var rise := f.height_at(m.x + d.x * 7.0, m.z + d.y * 7.0) - f.height_at(m.x, m.z)
			if m.y < 60.0 or rise < 4.9:
				bad["schwelle"].append("%s: %.0f m, %.1f auf 7 m" % [tag, m.y, rise])
			if m.y - maxf(f.water_surface_at(m.x, m.z), f.water_level) < 1.0:
				bad["nass"].append(tag)
			for o: Dictionary in old:
				if (o["mouth"] as Vector3).distance_to(m) < CV.SPACING - 1.0:
					bad["abstand"].append(tag)
			var dist := Vector2(m.x, m.z).distance_to(sp)
			lo = minf(lo, m.y)
			hi = maxf(hi, m.y)
			dlo = minf(dlo, dist)
			dhi = maxf(dhi, dist)
	var sp_t := "Start-Hoehle %.0f-%.0f m hoch, %.0f-%.0f m vom Start" % [lo, hi, dlo, dhi]
	check("1 in 40 Welten genau EINE Start-Hoehle, Gesamtzahl alt +1", bad["anzahl"].is_empty(), "%d Welten falsch %s" % [bad["anzahl"].size(), str(bad["anzahl"].slice(0, 3))])
	check("2 sie liegt auf der Landmasse des Startpunkts (eigenes 6-m-Raster)", bad["anzahl"].is_empty() and bad["insel"].is_empty(), "%s %s" % [sp_t, str(bad["insel"])])
	check("2 Fels ab 60 m, Wand ab 35 Grad, trocken", bad["anzahl"].is_empty() and bad["schwelle"].is_empty() and bad["nass"].is_empty(), "%s %s" % [str(bad["schwelle"]), str(bad["nass"])])
	check("3 alte Hoehlen bitgleich (Kennung, Gang, Adern), Mindestabstand, deterministisch", bad["anzahl"].is_empty() and bad["alt"].is_empty() and bad["det"].is_empty() and bad["abstand"].is_empty(), "%s %s %s" % [str(bad["alt"]), str(bad["det"]), str(bad["abstand"])])

# ---------------------------------------------------------------- im Spiel

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func dark_count(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).get_luminance() < 0.10:
				n += 1
	return n

static func diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in range(a.get_height() / 3, a.get_height() * 2 / 3):
		for x in a.get_width():
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.3:
				n += 1
	return n

func aim(at: Vector3) -> void:
	var from: Vector3 = p.position + Vector3(0, 1.7, 0)
	var d := at - from
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	p.camera.rotation.x = p.pitch

func walk_to(tgt: Vector2) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		var here := Vector2(p.position.x, p.position.z)
		if here.distance_to(tgt) < 0.9:
			return true
		var dir := (tgt - here).normalized()
		p.yaw = atan2(-dir.x, -dir.y)
		p.rotation.y = p.yaw
		await physics_frame
	return false

func game() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		quit(1)
		return
	await frames(5)
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.weather.force(&"clear", 1.0)
	var cw = w.caves
	var homes: Array = cw.caves.filter(func(c): return c.get("home", false))
	check("4 Spielwelt (klein, 1337) hat die Start-Hoehle", homes.size() == 1, "%d" % homes.size())
	if homes.is_empty():
		return
	var c: Dictionary = homes[0]
	var m: Dictionary = c["segs"][0]
	var d: Vector2 = m["d"]
	var mouth: Vector3 = c["mouth"]
	var door := Vector3(mouth.x + d.x * c["approach"], mouth.y + 1.2, mouth.z + d.y * c["approach"])
	for n in w.get_children():
		if n is CanvasLayer and n != w.finds:
			(n as CanvasLayer).visible = false
	var eye := Vector2(mouth.x - d.x * 13.0, mouth.z - d.y * 13.0)   # 15 m vor der Tuer
	p.set_physics_process(false)
	p.position = Vector3(eye.x, w.terrain.height_at(eye.x, eye.y), eye.y)
	# erst wegschauen: kein Hinweis
	aim(Vector3(eye.x - d.x * 10.0, p.position.y + 1.7, eye.y - d.y * 10.0))
	w.finds.seen.erase("cave:home")
	await create_timer(1.5).timeout
	var said := func() -> int: return w.finds.log.filter(func(t): return t.begins_with("Dunkel da drin")).size()
	check("5 weggedreht: noch kein Hinweis", said.call() == 0, "%d" % said.call())
	while w.finds.is_showing():
		await process_frame
	aim(door)
	var portal: Node3D = cw.get_node("Portal_%d" % int(c["id"]))
	await frames(4)
	var t0 := Time.get_ticks_msec()
	while said.call() == 0 and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	w.finds._t = 1.0   # voll eingeblendet messen
	w.finds.set_process(false)
	w.finds._apply()
	var with_note := await shot()
	w.finds.visible = false
	var without_note := await shot()
	w.finds.visible = true
	check("5 Blick in den Eingang: Hinweis im Bild", said.call() == 1 and diff_px(with_note, without_note) >= 500, "%d x, %d Pixel Schrift" % [said.call(), diff_px(with_note, without_note)])
	w.finds.set_process(true)
	w.finds.visible = false
	var with_img := await shot()
	var shots := OS.get_environment("PW_CAVE_SHOTS")
	if shots != "":
		with_note.save_png(shots + "/start_hoehle_hinweis.png")
		with_img.save_png(shots + "/start_hoehle.png")
	portal.visible = false
	var without := await shot()
	portal.visible = true
	var dk := dark_count(with_img) - dark_count(without)
	check("4 Eingang aus 15 m sichtbar: >= 300 dunkle Pixel mehr als ohne Portal", dk >= 300, "%d (%d gegen %d)" % [dk, dark_count(with_img), dark_count(without)])
	aim(Vector3(eye.x - d.x * 10.0, p.position.y + 1.7, eye.y - d.y * 10.0))
	await create_timer(4.0).timeout
	aim(door)
	await create_timer(1.5).timeout
	check("5 zweiter Blick: kein zweiter Hinweis", said.call() == 1, "%d x" % said.call())

	# Gang: mit echter Taste W hinein bis zum Ende und wieder heraus
	p.set_physics_process(true)
	var start := Vector2(mouth.x - d.x * 4.0, mouth.z - d.y * 4.0)
	p.position = Vector3(start.x, w.terrain.height_at(start.x, start.y), start.y)
	p.velocity = Vector3.ZERO
	await frames(3)
	key(KEY_W, true)
	var there := await walk_to(cw.call("_xz", m, float(m["len"]) - 1.0, 0.0))
	var inside: bool = cw.inside
	var back := await walk_to(Vector2(mouth.x - d.x * 3.0, mouth.z - d.y * 3.0))
	key(KEY_W, false)
	check("6 Gang begehbar: bis ans Ende (%.0f m) und wieder heraus" % float(m["len"]), there and inside and back and not cw.inside, "hin %s, drinnen %s, zurueck %s" % [there, inside, back])

func _initialize() -> void:
	ToolGuard.watch(self, 880.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.has("spiel"):
		await game()
	else:
		derivation()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
