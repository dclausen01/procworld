extends SceneTree
func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw
func ml(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, 720, 4):
		for x in range(0, 1280, 4):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / n
func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._hud_layer.visible = false
	var wt: Weather = w.weather
	wt.force(&"rain", 1.0)
	wt.clock_running = false
	await frames(5)
	var a: Image = root.get_viewport().get_texture().get_image()
	wt.show_precip = false
	await frames(5)
	var b: Image = root.get_viewport().get_texture().get_image()
	wt.show_precip = true
	wt.force(&"rain", 1.0)
	await frames(5)
	var c: Image = root.get_viewport().get_texture().get_image()
	print("DBG luma with %.4f without %.4f again %.4f ; cloud=%.2f overcast=%.2f" % [ml(a), ml(b), ml(c), wt.cloud, w.time_of_day.overcast])
	quit(0)
