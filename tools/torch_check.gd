extends SceneTree

## T56: Fackel stehend und an der Wand in der echten Szene (Xvfb/Vulkan): Hoehe, Kosten, Licht folgt der Tageszeit (Weltschleife laeuft),
## Bild bei Nacht. Aufruf ueber tools/torch_check.sh. Schreibt renders/40_torch_wall.png.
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

func luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(maxi(n, 1))

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 13.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.flowers.visible = false
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	w.inventory.items = {&"wood": 80, &"stone": 10, &"fiber": 10}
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
	player.place_at(best.x + 3.0, best.y + 4.0)
	check("T56 Werkbank", b.place(&"workbench", Vector3(best.x + 4.5, h, best.y + 1.0), 0) > 0, b.message)
	var uf := b.place(&"floor", Vector3(best.x, h, best.y), 0)
	var F: Vector3 = b.piece_by_uid(uf)["pos"]
	var top := F.y + 0.25
	var uwall := b.place(&"wall", Vector3(F.x, top, F.z - 2.0), 0)
	b.place(&"wall", Vector3(F.x - 2.0, top, F.z), 1)
	b.place(&"wall", Vector3(F.x + 2.0, top, F.z), 1)
	b.place(&"roof", Vector3(F.x, top + 3.0, F.z - 1.7), 0)
	var W: Vector3 = b.piece_by_uid(uwall)["pos"]
	var wood0: int = w.inventory.count(&"wood")
	var fiber0: int = w.inventory.count(&"fiber")
	# stehend: freie Stelle im Raum, Zielpunkt auf dem Boden
	var us := b.place(&"torch", Vector3(F.x + 1.2, top, F.z + 1.0), 0)
	check("T56 stehende Fackel", us > 0 and b.piece_by_uid(us)["id"] == &"torch" and absf(b.piece_by_uid(us)["pos"].y - top) < 0.3, "id %s, y %.2f (Boden %.2f)" % [b.piece_by_uid(us)["id"], b.piece_by_uid(us)["pos"].y, top])
	# an der Wand: Zielpunkt 0,25 m vor der Rueckwand (Innenseite, +z), auf Augenhoehe
	var uw := b.place(&"torch", Vector3(F.x - 0.5, top + 1.8, W.z + 0.3), 0)
	check("T56 Wandfackel", uw > 0 and b.piece_by_uid(uw)["id"] == &"walltorch", "id %s (%s)" % [b.piece_by_uid(uw).get("id", "-"), b.message])
	var tp: Vector3 = b.piece_by_uid(uw)["pos"]
	check("T56 Wandfackel auf Wandhoehe", tp.y - W.y >= 1.5 and tp.y - W.y <= 2.5, "%.2f m ueber dem Wandfuss, Boden-Fackel %.2f m" % [tp.y - W.y, b.piece_by_uid(us)["pos"].y - W.y])
	check("T56 Kosten 1 Holz + 1 Faser je Fackel", wood0 - w.inventory.count(&"wood") == 2 and fiber0 - w.inventory.count(&"fiber") == 2, "Holz -%d, Faser -%d fuer zwei Fackeln" % [wood0 - w.inventory.count(&"wood"), fiber0 - w.inventory.count(&"fiber")])
	check("T56 keine Ueberlappung mit der Wand", not Builder._boxes_overlap(Recipes.find(&"walltorch"), tp, b.piece_by_uid(uw)["rot"], Recipes.find(&"wall"), W, 0), "")
	await frames(3)
	var day_s: float = b.light_energy(us)
	var day_w: float = b.light_energy(uw)
	check("T56 13:00: beide aus", day_s == 0.0 and day_w == 0.0, "stehend %.2f, Wand %.2f" % [day_s, day_w])
	w.time_of_day.hour = 22.0
	await frames(3)
	var ns: float = b.light_energy(us)
	var nw: float = b.light_energy(uw)
	check("T56 22:00: beide an", ns > 1.0 and nw > 1.0, "stehend %.2f, Wand %.2f" % [ns, nw])
	# Bild: Kamera im Raum, Blick auf die Rueckwand mit der Wandfackel, stehende Fackel rechts im Bild
	player.place_at(F.x, F.z + 6.5)
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(F.x + 0.6, top + 1.7, F.z + 3.9)
	cam.look_at(Vector3(F.x - 0.2, top + 1.3, F.z - 2.0))
	var lit: Image = await shot()
	lit.save_png("res://renders/40_torch_wall.png")
	var lamps := [b._nodes[us].get_node("Light"), b._nodes[uw].get_node("Light")]
	for l in lamps:
		(l as Light3D).visible = false
	var dark: Image = await shot()
	var region := Rect2i(200, 100, 880, 450)
	var ll := luma(lit, region)
	var ld := luma(dark, region)
	check("T56 Nachtbild heller mit beiden Fackeln", ll > ld * 1.2 and ll - ld > 0.005, "Luma %.4f mit Licht gegen %.4f ohne (Faktor %.2f)" % [ll, ld, ll / maxf(ld, 1e-6)])
	# Nur die Wandfackel: Rueckwand um die Fackel heller als ohne sie
	(lamps[0] as Light3D).visible = false
	(lamps[1] as Light3D).visible = true
	var only_w: Image = await shot()
	var wr := Rect2i(380, 120, 520, 330)
	check("T56 Wandfackel allein beleuchtet die Rueckwand", luma(only_w, wr) > luma(dark, wr) * 1.15, "Luma %.4f gegen %.4f" % [luma(only_w, wr), luma(dark, wr)])
	quit(1 if fails > 0 else 0)
