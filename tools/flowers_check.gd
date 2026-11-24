extends SceneTree

## T73: Blumen im Fruehling und im Winter im selben Blick; Draw-Calls (Blumen = ein MultiMesh). Schreibt renders/56_flowers_spring.png und 56_flowers_winter.png.
## Aufruf ueber tools/flowers_check.sh.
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

## Pixel, die sich zwischen zwei Bildern unterscheiden (Blumen an / aus)
func diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.2:
				n += 1
	return n * 4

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
	w.wildlife.visible = false
	w.creatures.visible = false
	var fl: Flowers = w.flowers
	var wt: Weather = w.weather
	# Blick: dichtestes Blumenbeet in der Naehe der Mitte
	var best := Vector3.ZERO
	var best_n := -1
	for k in range(0, fl.xf.size(), 5):
		var o := fl.xf[k].origin
		if absf(o.x) > 300.0 or absf(o.z) > 300.0:
			continue
		var n := 0
		for q in range(0, fl.xf.size(), 2):
			if Vector2(fl.xf[q].origin.x - o.x, fl.xf[q].origin.z - o.z).length() < 8.0:
				n += 1
		if n > best_n:
			best_n = n
			best = o
	var cam: Camera3D = w.player.camera
	w.player.place_at(best.x, best.z + 7.0)
	cam.global_position = best + Vector3(0, 3.2, 7.0)
	cam.look_at(best + Vector3(0, 0.2, 0))
	wt.force_season(3.0)
	await frames(3)
	var spring: Image = await shot()
	spring.save_png("res://renders/56_flowers_spring.png")
	var calls_spring := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	fl.visible = false
	await frames(3)
	var calls_off := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var spring_off: Image = await shot()
	fl.visible = true
	wt.force_season(Seasons.mid(3))
	await frames(3)
	var winter: Image = await shot()
	winter.save_png("res://renders/56_flowers_winter.png")
	var calls_winter := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	fl.visible = false
	var winter_off: Image = await shot()
	fl.visible = true
	var ds := diff_px(spring, spring_off)
	var dw := diff_px(winter, winter_off)
	print("INFO T73 Beet mit %d Blumen im Umkreis 8 m (Stichprobe)" % best_n)
	check("T73 Fruehling: Blumen im Bild (Pixel gegen Bild ohne Blumen)", ds > 300, "%d Pixel" % ds)
	check("T73 Winter: keine Blumen im Bild (Pixel gegen Bild ohne Blumen)", dw < ds / 10, "%d Pixel (Fruehling %d)" % [dw, ds])
	check("T73 Blumen kosten einen Draw-Call", calls_spring - calls_off == 1, "mit %d, ohne %d (Winter %d)" % [calls_spring, calls_off, calls_winter])
	quit(1 if fails > 0 else 0)
