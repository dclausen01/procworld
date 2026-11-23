extends SceneTree

## T140: Render 95_drachen_flug: Spieler im Drachen ueber einem Tal, HUD mit Windanzeige (Windstein im Gepaeck) und Fluginfo.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 3:
		await process_frame
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.weather.force_wind(0.8)
	w.inventory.items[&"windstein"] = 1
	var p: PlayerController = w.player
	var peak: Vector3 = w.terrain.peak
	# vom Gipfel talwaerts: die Richtung mit dem groessten Gefaelle in 200 m
	var best_a := 0.0
	var best_drop := -1e9
	for k in 16:
		var a := TAU * k / 16.0
		var drop: float = peak.y - w.terrain.height_at(peak.x + cos(a) * 200.0, peak.z + sin(a) * 200.0)
		if drop > best_drop:
			best_drop = drop
			best_a = a
	p.position = Vector3(peak.x, peak.y + 12.0, peak.z)
	p.yaw = atan2(-cos(best_a), -sin(best_a))
	p.rotation.y = p.yaw
	p.pitch = -0.12
	p.camera.rotation.x = p.pitch
	p.start_glide()
	w.vegetation.update_tiles(p.position, true, 80.0)
	await frames(90)   # 1,5 s Flug
	var img: Image = root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	img.save_png("res://renders/95_drachen_flug.png")
	var white := 0
	for y in range(40, 120):
		for x in range(img.get_width() - 120, img.get_width()):
			var c := img.get_pixel(x, y)
			if c.r > 0.9 and c.g > 0.9 and c.b > 0.9:
				white += 1
	print("METRIC windanzeige_weisse_pixel %d fluginfo '%s' strokes %d tempo %.1f" % [white, w.glider._label.text, w.wind_gauge.strokes, p.glide_speed])
	check("im Flug (gliding), Fluginfo sichtbar", p.gliding and w.glider._label.visible, w.glider._label.text)
	check("Windanzeige sichtbar (Windstein im Gepaeck, Staerke 3 Striche)", w.wind_gauge.visible and w.wind_gauge.strokes == 3 and white >= 60, "%d weisse Pixel, %d Striche" % [white, w.wind_gauge.strokes])
	quit(1 if fails > 0 else 0)
