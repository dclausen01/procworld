extends SceneTree

## T79: Ruine mit und ohne Maserung (echte Szene). Kontraststreuung der Ruinenflaechen (Standardabweichung der Helligkeit in der Ruinenmaske, Maske = Pixel,
## die sich gegen das Bild ohne POIs unterscheiden), Gesamthelligkeit der Maske, Draw-Calls, Bildzeit. Schreibt renders/61_ruin_textured.png und 61_ruin_plain.png.
## Aufruf ueber tools/ruin_tex_check.sh.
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

func lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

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

func clear_view(f: HeightField, target: Vector3, d: float, lift: float) -> Vector3:
	var best := Vector3.ZERO
	var best_free := -1.0
	for k in 16:
		var a := float(k) / 16.0 * TAU
		var cp := Vector3(target.x + cos(a) * d, 0, target.z + sin(a) * d)
		cp.y = f.height_at(cp.x, cp.z) + lift
		var free := 0.0
		for i in range(1, 40):
			var q := cp.lerp(target, float(i) / 40.0)
			if f.height_at(q.x, q.z) < q.y - 0.5:
				free += 1.0
		if free > best_free:
			best_free = free
			best = cp
	return best

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 10.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	w.flowers.visible = false
	var f: HeightField = w.terrain
	var pois: Pois = w.pois
	var s: Dictionary = w.ruins.sites[0]
	var c: Vector3 = s["pos"]
	var tgt := Vector3(c.x, c.y + 1.2, c.z)
	var cp := clear_view(f, tgt, 9.0, 2.2)
	w.player.place_at(cp.x, cp.z)
	var cam: Camera3D = w.player.camera
	cam.global_position = cp
	cam.look_at(tgt)
	await frames(3)
	pois.visible = false
	var none: Image = await shot()
	pois.visible = true
	PieceMaterial.set_textured(pois.ruin_material, true)
	var tex: Image = await shot()
	tex.save_png("res://renders/61_ruin_textured.png")
	var calls_tex := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	PieceMaterial.set_textured(pois.ruin_material, false)
	var plain: Image = await shot()
	plain.save_png("res://renders/61_ruin_plain.png")
	var calls_plain := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	# Maske: Steinpixel der Ruine = Unterschied zum Bild ohne POIs UND farbarm (Gelaende ist gruen/sandig, Schattenwurf auf Gras faellt heraus)
	var mask := PackedByteArray()
	mask.resize(1280 * 720)
	var n_mask := 0
	for y in 720:
		for x in 1280:
			var cn := none.get_pixel(x, y)
			var cpl := plain.get_pixel(x, y)
			var ct := tex.get_pixel(x, y)
			var diff := absf(cn.r - cpl.r) + absf(cn.g - cpl.g) + absf(cn.b - cpl.b) > 0.15 and absf(cn.r - ct.r) + absf(cn.g - ct.g) + absf(cn.b - ct.b) > 0.15
			var sat := maxf(cpl.r, maxf(cpl.g, cpl.b)) - minf(cpl.r, minf(cpl.g, cpl.b))
			if diff and sat < 0.12 and lum(cpl) > 0.08:
				mask[y * 1280 + x] = 1
				n_mask += 1
	# Streuung: Mittel der Standardabweichung der Helligkeit in 6x6-Bloecken, die ganz in der Maske liegen (Textur, nicht Kanten); Helligkeit: Mittel der Maske
	var bsd := {"plain": 0.0, "tex": 0.0}
	var bmean := {"plain": 0.0, "tex": 0.0}
	var blocks := 0
	var npx := 0
	for by in range(0, 720 - 6, 6):
		for bx in range(0, 1280 - 6, 6):
			var full := true
			for yy in 6:
				for xx in 6:
					if mask[(by + yy) * 1280 + bx + xx] == 0:
						full = false
			if not full:
				continue
			blocks += 1
			for k in ["plain", "tex"]:
				var img: Image = plain if k == "plain" else tex
				var sm := 0.0
				var sq := 0.0
				for yy in 6:
					for xx in 6:
						var l := lum(img.get_pixel(bx + xx, by + yy))
						sm += l
						sq += l * l
				sm /= 36.0
				bsd[k] += sqrt(maxf(sq / 36.0 - sm * sm, 0.0))
				bmean[k] += sm
	var stats := {"plain": [bmean["plain"] / maxf(blocks, 1), bsd["plain"] / maxf(blocks, 1), blocks], "tex": [bmean["tex"] / maxf(blocks, 1), bsd["tex"] / maxf(blocks, 1), blocks]}
	print("INFO T79 Steinmaske %d Pixel, %d volle 6x6-Bloecke; Helligkeit plain %.3f, textured %.3f; Blockstreuung plain %.4f, textured %.4f" % [n_mask, blocks, stats["plain"][0], stats["tex"][0], stats["plain"][1], stats["tex"][1]])
	var loc := {"plain": stats["plain"][1], "tex": stats["tex"][1]}
	var cnt := 1
	var ratio_sd := 1.0
	var ratio_local: float = loc["tex"] / maxf(loc["plain"], 1e-9)
	check("T79 lokale Kontraststreuung auf Ruinenflaechen steigt um Faktor >= 1,5", ratio_local >= 1.5, "Faktor %.2f (%d Bloecke)" % [ratio_local, blocks])
	var bright: float = stats["tex"][0] / maxf(stats["plain"][0], 1e-9)
	check("T79 Gesamthelligkeit +-10 %", bright > 0.9 and bright < 1.1, "%.3f gegen %.3f (%.1f %%)" % [stats["tex"][0], stats["plain"][0], (bright - 1.0) * 100.0])
	check("T79 Draw-Calls unveraendert", calls_tex == calls_plain, "%d gegen %d" % [calls_tex, calls_plain])
	var ms_t := []
	var ms_p := []
	for r in 5:
		PieceMaterial.set_textured(pois.ruin_material, true)
		ms_t.append(await median_frame_ms(12))
		PieceMaterial.set_textured(pois.ruin_material, false)
		ms_p.append(await median_frame_ms(12))
	ms_t.sort()
	ms_p.sort()
	var ratio_t: float = float(ms_t[2]) / float(ms_p[2])
	check("T79 Bildzeit hoechstens +5 %", ratio_t <= 1.05, "%.1f ms gegen %.1f ms (%+.1f %%)" % [ms_t[2], ms_p[2], (ratio_t - 1.0) * 100.0])
	quit(1 if fails > 0 else 0)
