extends SceneTree

## T93: Optik des Kachelmodus gegen den Gesamtaufbau (kleine Welt, gleiche Kameras). Modi: eager, tiles (mit --veg-tiles), compare.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func compare(a: Image, b: Image) -> Vector2:
	var sum := 0.0
	var cnt := 0
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var d := absf(luma(a.get_pixel(x, y)) - luma(b.get_pixel(x, y)))
			sum += d
			n += 1
			if d > 0.02:
				cnt += 1
	return Vector2(sum / float(n), float(cnt) / float(n))

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[args.find("--mode") + 1]
	var views := ["spawn", "kuste", "hang"]
	if mode == "compare":
		for v in views:
			var a := Image.load_from_file(ProjectSettings.globalize_path("res://renders/93_eager_%s.png" % v))
			var b := Image.load_from_file(ProjectSettings.globalize_path("res://renders/93_tiles_%s.png" % v))
			var d := compare(a, b)
			print("METRIC compare ", v, " mean_luma_diff ", "%.4f" % d.x, " pixel_share_diff ", "%.4f" % d.y)
			check("T93 Optik %s unveraendert (Gesamtaufbau vs. Kacheln)" % v, d.x < 0.005 and d.y < 0.03, "mittlere Luma-Abweichung %.4f, %.2f %% der Pixel > 0.02" % [d.x, d.y * 100.0])
		quit(1 if fails > 0 else 0)
		return
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	var f: HeightField = w.terrain
	var spawn := f.find_spawn()
	if w.vegetation.tiled:
		w.vegetation.update_tiles(w.player.position, true)   # alles im Umkreis laden (Nebelende 700 m)
		print("METRIC tiles loaded ", w.vegetation.loaded_tiles().size())
	await frames(4)
	var cam: Camera3D = w.player.camera
	var h0 := f.height_at(spawn.x, spawn.y)
	var poses := {
		"spawn": [Vector3(spawn.x, h0 + 1.7, spawn.y), Vector3(spawn.x + 300.0, h0 + 20.0, spawn.y + 40.0)],
		"kuste": [Vector3(spawn.x, h0 + 1.7, spawn.y), Vector3(spawn.x - 200.0, h0 + 10.0, spawn.y - 250.0)],
		"hang": [Vector3(spawn.x, h0 + 60.0, spawn.y), Vector3(spawn.x + 40.0, h0, spawn.y + 120.0)],
	}
	for v in views:
		cam.global_position = poses[v][0]
		cam.look_at(poses[v][1])
		w.player.position = Vector3(poses[v][0].x, h0, poses[v][0].z)
		w.vegetation.update_near_grass(w.player.position)
		await frames(6)
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		print("METRIC ", mode, " ", v, " draw_calls ", calls, " prims ", prims)
		var img: Image = root.get_viewport().get_texture().get_image()
		img.save_png("res://renders/93_%s_%s.png" % [mode, v])
	quit(0)
