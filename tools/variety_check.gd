extends SceneTree

## T85: Farbvielfalt vorher/nachher aus derselben Pose. vorher = Vegetation.variety false (keine Instanzfarben, flache Normalen) und Gelaende-Uniform variety 0.
## Kennzahlen im Landanteil des Bildes (untere zwei Drittel): lokale Farbstreuung (Mittel der RGB-Standardabweichung in 8x8-Bloecken), grossflaechige Streuung
## (Standardabweichung der Blockmittel in 64x64-Bloecken), mittlere Helligkeit, Draw-Calls, Bildzeit. Schreibt renders/66_variety_before.png und 66_variety_after.png.
## Aufruf ueber tools/variety_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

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

func lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func analyse(img: Image) -> Dictionary:
	var y0 := 240
	var local_sum := 0.0
	var nb := 0
	for by in range(y0, 720 - 8, 8):
		for bx in range(0, 1280 - 8, 8):
			var m := Vector3.ZERO
			var m2 := Vector3.ZERO
			for yy in 8:
				for xx in 8:
					var c := img.get_pixel(bx + xx, by + yy)
					var v := Vector3(c.r, c.g, c.b)
					m += v
					m2 += v * v
			m /= 64.0
			m2 /= 64.0
			var var3 := m2 - m * m
			local_sum += sqrt(maxf(var3.x, 0.0)) + sqrt(maxf(var3.y, 0.0)) + sqrt(maxf(var3.z, 0.0))
			nb += 1
	var means := []
	var bright := 0.0
	for by in range(y0, 720 - 64, 64):
		for bx in range(0, 1280 - 64, 64):
			var m := Vector3.ZERO
			for yy in range(0, 64, 4):
				for xx in range(0, 64, 4):
					var c := img.get_pixel(bx + xx, by + yy)
					m += Vector3(c.r, c.g, c.b)
			m /= 256.0
			means.append(m)
			bright += lum(Color(m.x, m.y, m.z))
	var mm := Vector3.ZERO
	for m: Vector3 in means:
		mm += m
	mm /= means.size()
	var ss := 0.0
	for m: Vector3 in means:
		ss += (m - mm).length_squared()
	return {"local": local_sum / nb, "large": sqrt(ss / means.size()), "bright": bright / means.size()}

func measure(after: bool) -> Dictionary:
	Vegetation.variety = after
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
	var f: HeightField = w.terrain
	f.terrain_material.set_shader_parameter("variety", 1.0 if after else 0.0)
	var sp: Vector2 = f.find_spawn()
	w.player.place_at(sp.x, sp.y)
	w.player.yaw = 0.6
	w.player.rotation.y = 0.6
	w.player.camera.rotation.x = -0.12
	await frames(5)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png("res://renders/66_variety_%s.png" % ("after" if after else "before"))
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var out := analyse(img)
	out["calls"] = calls
	out["ms"] = await median_frame_ms(15)
	w.queue_free()
	await frames(3)
	return out

func _initialize() -> void:
	var b: Dictionary = await measure(false)
	var a: Dictionary = await measure(true)
	var b2: Dictionary = await measure(false)
	var a2: Dictionary = await measure(true)
	Vegetation.variety = true
	var ms_b := (float(b["ms"]) + float(b2["ms"])) * 0.5
	var ms_a := (float(a["ms"]) + float(a2["ms"])) * 0.5
	print("INFO T85 vorher: lokale Farbstreuung %.4f, grossflaechig %.4f, Helligkeit %.3f, Draw-Calls %d; nachher: %.4f, %.4f, %.3f, %d; Bildzeit %.0f ms gegen %.0f ms" % [b["local"], b["large"], b["bright"], b["calls"], a["local"], a["large"], a["bright"], a["calls"], ms_b, ms_a])
	check("T85 lokale Farbstreuung steigt", a["local"] > b["local"], "%.4f -> %.4f (%+.1f %%)" % [b["local"], a["local"], (a["local"] / b["local"] - 1.0) * 100.0])
	check("T85 grossflaechige Farbstreuung steigt", a["large"] > b["large"], "%.4f -> %.4f (%+.1f %%)" % [b["large"], a["large"], (a["large"] / b["large"] - 1.0) * 100.0])
	check("T85 Gesamthelligkeit +-5 %", absf(a["bright"] / b["bright"] - 1.0) <= 0.05, "%.3f gegen %.3f (%+.1f %%)" % [a["bright"], b["bright"], (a["bright"] / b["bright"] - 1.0) * 100.0])
	check("T85 Draw-Calls unveraendert", a["calls"] == b["calls"], "%d gegen %d" % [a["calls"], b["calls"]])
	check("T85 Bildzeit hoechstens +5 %", ms_a <= ms_b * 1.05, "%.0f ms gegen %.0f ms (%+.1f %%)" % [ms_a, ms_b, (ms_a / ms_b - 1.0) * 100.0])
	quit(1 if fails > 0 else 0)
