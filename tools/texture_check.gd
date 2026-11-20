extends SceneTree

## T52: Bauteil-Textur in der echten Szene (Xvfb/Vulkan): Huette mit Moebeln und Steinwand, gleiche Kamera mit und ohne Maserung.
## Misst lokale Kontraststreuung auf Bauteilflaechen, Gesamthelligkeit, Draw-Calls, Bildzeit, Kanten. Aufruf ueber tools/texture_check.sh.
## Schreibt renders/36_modules_plain.png und 36_modules_textured.png.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.flowers.visible = false
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	w.inventory.items = {&"wood": 80, &"stone": 30, &"fiber": 10}
	# flache Stelle (wie bench_check)
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-160, 161, 8):
		for ox in range(-160, 161, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-8, 9, 2):
				for qx in range(-8, 9, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(s["pos"].x - px, s["pos"].z - pz).length() < 40.0:
					near_ruin = true
			if hi - lo < best_span and lo > f.water_level + 3.0 and not near_ruin:
				best_span = hi - lo
				best = Vector2(px, pz)
	var h := f.height_at(best.x, best.y)
	player.place_at(best.x + 3.0, best.y + 4.0)   # Werkbank-Naehe (Unlocks.WORKBENCH_R)
	# Werkbank (Stufe 1 freischalten) abseits der Huette
	var ub := b.place(&"workbench", Vector3(best.x + 4.5, h, best.y + 1.0), 0)
	check("T52 Werkbank", ub > 0, b.message)
	# Huette: Boden, Rueck-/Seitenwaende, Dach; Vorderseite offen fuer die Kamera
	var uf := b.place(&"floor", Vector3(best.x, h, best.y), 0)
	var F: Vector3 = b.piece_by_uid(uf)["pos"]
	var top := F.y + 0.25
	var walls := [
		b.place(&"wall", Vector3(F.x, top, F.z - 2.0), 0),
		b.place(&"wall", Vector3(F.x - 2.0, top, F.z), 1),
		b.place(&"wall", Vector3(F.x + 2.0, top, F.z), 1),
	]
	var ur := b.place(&"roof", Vector3(F.x, top + 3.0, F.z - 1.7), 0)
	check("T52 Huette steht (Boden, 3 Waende, Dach)", uf > 0 and not walls.has(-1) and ur > 0, "Boden %d, Waende %s, Dach %d (%s)" % [uf, str(walls), ur, b.message])
	# Tisch und zwei Staehle drinnen
	var usw := b.place(&"stonewall", Vector3(F.x - 4.6, h, F.z - 0.5), 0)
	var ud := b.place(&"doorleaf", Vector3(F.x + 2.0, top, F.z + 2.0), 0)
	var ut := b.place(&"table", Vector3(F.x, top, F.z - 0.3), 0)
	check("T52 Tisch in der Huette gebaut (Szene)", ut > 0, b.message)
	var T: Vector3 = b.piece_by_uid(ut)["pos"]
	var uc1 := b.place(&"chair", Vector3(T.x - 0.5, top, T.z + 0.95), 0)
	var uc2 := b.place(&"chair", Vector3(T.x + 0.5, top, T.z - 0.95), 2)
	check("T52 zwei Staehle gebaut, einer gedreht", uc1 > 0 and uc2 > 0 and b.piece_by_uid(uc2)["rot"] == 2, "uid %d / %d, %s" % [uc1, uc2, b.message])
	check("T52 Steinwand und Tisch gebaut", usw > 0 and ut > 0, b.message)
	# Kamera
	player.place_at(F.x, F.z + 6.5)
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(F.x - 1.2, top + 2.0, F.z + 4.6)
	cam.look_at(Vector3(F.x - 1.4, top + 0.8, F.z - 0.4))
	await frames(4)
	var stats := {}
	var imgs := {}
	for mode in ["plain", "textured"]:
		b.set_piece_texture(mode == "textured")
		imgs[mode] = await shot()
		(imgs[mode] as Image).save_png("res://renders/36_modules_%s.png" % mode)
		stats[mode] = {"draw": RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)}
	# Maske: alle Bauteile einfarbig magenta und unbeleuchtet (Schatten und Gras stoeren so nicht)
	var saved := []
	for uid in b._nodes:
		var stack: Array = (b._nodes[uid] as Node3D).get_children()
		while not stack.is_empty():
			var c: Node = stack.pop_back()
			stack.append_array(c.get_children())
			if c is MeshInstance3D and (c as MeshInstance3D).material_override is StandardMaterial3D:
				var m := (c as MeshInstance3D).material_override as StandardMaterial3D
				saved.append([m, m.albedo_color, m.shading_mode, m.albedo_texture, m.emission_enabled])
				m.albedo_color = Color(1, 0, 1)
				m.albedo_texture = null
				m.emission_enabled = false
				m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var key: Image = await shot()
	for e in saved:
		var m: StandardMaterial3D = e[0]
		m.albedo_color = e[1]
		m.shading_mode = e[2]
		m.albedo_texture = e[3]
		m.emission_enabled = e[4]
	var mask := PackedByteArray()
	mask.resize(1280 * 720)
	var mcount := 0
	for y in 720:
		for x in 1280:
			var kc: Color = key.get_pixel(x, y)
			if kc.r > 0.9 and kc.b > 0.9 and kc.g < 0.1:
				mask[y * 1280 + x] = 1
				mcount += 1
	check("T52 Bauteilflaeche im Bild", mcount > 40000, "%d Pixel" % mcount)
	var res := {}
	for mode in ["plain", "textured"]:
		res[mode] = local_stats(imgs[mode], mask)
	var plain_c: float = res["plain"]["contrast"]
	var tex_c: float = res["textured"]["contrast"]
	var ratio := tex_c / maxf(plain_c, 1e-6)
	check("T52 Kontraststreuung steigt mindestens Faktor 1,5", ratio >= 1.5, "%.4f gegen %.4f (Faktor %.2f)" % [tex_c, plain_c, ratio])
	var lum_ratio: float = res["textured"]["lum"] / maxf(res["plain"]["lum"], 1e-6)
	check("T52 Gesamthelligkeit +-10 %", absf(lum_ratio - 1.0) <= 0.10, "%.4f gegen %.4f (%+.1f %%)" % [res["textured"]["lum"], res["plain"]["lum"], (lum_ratio - 1.0) * 100.0])
	var edge_ratio: float = res["textured"]["edge"] / maxf(res["plain"]["edge"], 1e-6)
	check("T52 Kanten bleiben klar (Silhouettenkontrast >= 90 %)", edge_ratio >= 0.9, "%.4f gegen %.4f (%.0f %%)" % [res["textured"]["edge"], res["plain"]["edge"], edge_ratio * 100.0])
	check("T52 Draw-Calls unveraendert", stats["plain"]["draw"] == stats["textured"]["draw"], "%d gegen %d" % [stats["plain"]["draw"], stats["textured"]["draw"]])
	# Bildzeit, abwechselnd, 3 Laeufe
	var ms := {"plain": [], "textured": []}
	for run in 3:
		for mode in ["plain", "textured"]:
			b.set_piece_texture(mode == "textured")
			await frames(4)
			(ms[mode] as Array).append(await median_frame_ms(15))
	var m_p: float = (ms["plain"] as Array).min()
	var m_t: float = (ms["textured"] as Array).min()
	check("T52 Bildzeit hoechstens +10 %", m_t <= m_p * 1.10, "%.2f ms mit, %.2f ms ohne (%+.1f %%)" % [m_t, m_p, (m_t / m_p - 1.0) * 100.0])
	print("TEXTURE-CHECK ", "ROT" if fails > 0 else "GRUEN")
	quit(1 if fails > 0 else 0)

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

func luma(c: Color) -> float:
	return 0.3 * c.r + 0.59 * c.g + 0.11 * c.b

## Auf Bauteilpixeln: mittlere lokale Streuung (Grauwert, 5 x 5, nur Pixel, deren Fenster ganz im Bauteil liegt), mittlere Helligkeit,
## mittlerer Kantenkontrast an der Silhouette (Grauwertsprung zwischen Bauteil- und Nachbarpixel ausserhalb der Maske).
func local_stats(img: Image, mask: PackedByteArray) -> Dictionary:
	var sum_sd := 0.0
	var n_sd := 0
	var sum_l := 0.0
	var n_l := 0
	var sum_e := 0.0
	var n_e := 0
	for y in range(3, 717, 2):
		for x in range(3, 1277, 2):
			if mask[y * 1280 + x] == 0:
				continue
			sum_l += luma(img.get_pixel(x, y))
			n_l += 1
			var inside := true
			for dy in range(-2, 3):
				for dx in range(-2, 3):
					if mask[(y + dy) * 1280 + x + dx] == 0:
						inside = false
			if inside:
				var s := 0.0
				var s2 := 0.0
				for dy in range(-2, 3):
					for dx in range(-2, 3):
						var l := luma(img.get_pixel(x + dx, y + dy))
						s += l
						s2 += l * l
				var m := s / 25.0
				sum_sd += sqrt(maxf(s2 / 25.0 - m * m, 0.0))
				n_sd += 1
			elif mask[y * 1280 + x + 1] == 0:
				sum_e += absf(luma(img.get_pixel(x, y)) - luma(img.get_pixel(x + 1, y)))
				n_e += 1
	return {"contrast": sum_sd / float(maxi(n_sd, 1)), "lum": sum_l / float(maxi(n_l, 1)), "edge": sum_e / float(maxi(n_e, 1))}
