extends SceneTree

## T130: Render 88_pony_herde: Herde auf der Weide, mindestens drei Ponys sichtbar (Pixelprobe: Bild mit gegen ohne Ponys, je Pony ein Fenster).
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(5)
	return root.get_viewport().get_texture().get_image()

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var po: Ponies = w.ponies
	po.set_process(false)
	var hd: Dictionary = po.herds[0]
	var home: Vector3 = hd["home"]
	# Standpunkt 13 m von der Herdenmitte, Blick auf die Herde
	var best := Vector2.ZERO
	var best_dy := 1e9
	for k in 16:
		var a := TAU * k / 16.0
		var px := home.x + cos(a) * 13.0
		var pz := home.z + sin(a) * 13.0
		var dy := absf(w.terrain.height_at(px, pz) - home.y)
		if dy < best_dy and w.terrain.above_water_at(px, pz) > 1.0:
			best_dy = dy
			best = Vector2(px, pz)
	w.player.place_at(best.x, best.y)
	var d := Vector2(home.x - best.x, home.z - best.y)
	w.player.yaw = atan2(-d.x, -d.y)
	w.player.pitch = -0.05
	w.player.rotation.y = w.player.yaw
	w.player.camera.rotation.x = w.player.pitch
	w.vegetation.update_tiles(w.player.position, true, 80.0)
	for k in 60:   # Herde einige Sekunden grasen lassen (Kopf unten)
		po.advance(0.1, Vector3(INF, 0, INF))
	var with_p := await shot()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	with_p.save_png("res://renders/88_pony_herde.png")
	po.set_shown(false)
	var without := await shot()
	po.set_shown(true)
	var cam: Camera3D = w.player.camera
	var visible_n := 0
	var report := []
	for i in range(hd["first"], hd["first"] + hd["count"]):
		var pp: Vector3 = po.list[i]["pos"] + Vector3(0, 0.8, 0)
		if cam.is_position_behind(pp):
			continue
		var c := cam.unproject_position(pp)
		if c.x < 30 or c.y < 30 or c.x > with_p.get_width() - 30 or c.y > with_p.get_height() - 30:
			continue
		var n := 0
		for y in range(int(c.y) - 30, int(c.y) + 30):
			for x in range(int(c.x) - 30, int(c.x) + 30):
				var a2 := with_p.get_pixel(x, y)
				var b2 := without.get_pixel(x, y)
				if absf(a2.r - b2.r) + absf(a2.g - b2.g) + absf(a2.b - b2.b) > 0.15:
					n += 1
		report.append(n)
		if n >= 40:
			visible_n += 1
	print("METRIC sichtbare_ponys %d von %d, Pixel je Pony im Fenster %s" % [visible_n, hd["count"], str(report)])
	check("Herde auf der Weide: mindestens drei Ponys sichtbar", visible_n >= 3, "%d von %d" % [visible_n, hd["count"]])
	quit(1 if fails > 0 else 0)
