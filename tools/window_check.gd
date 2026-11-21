extends SceneTree

## T57: Fenster in der echten Szene (Xvfb/Vulkan): Blick von innen durch die Scheibe nach draussen, Scheibe durchsichtig (Landschaft
## im Bild), Regen draussen. Aufruf ueber tools/window_check.sh. Schreibt renders/41_window_inside.png.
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
	check("T57 Werkbank", b.place(&"workbench", Vector3(best.x + 4.5, h, best.y + 1.0), 0) > 0, b.message)
	var uf := b.place(&"floor", Vector3(best.x, h, best.y), 0)
	var F: Vector3 = b.piece_by_uid(uf)["pos"]
	var top := F.y + 0.25
	var uwall := b.place(&"wall", Vector3(F.x, top, F.z - 2.0), 0)   # T75: das Fenster ersetzt eine bestehende Wand
	var n_before := b.pieces.size()
	var uwin := b.place(&"window", Vector3(F.x, top, F.z - 2.0), 0)
	check("T57 Fenster gesetzt", uwin > 0 and b.pieces.size() == n_before and b.piece_by_uid(uwall).is_empty(), "%s, Module %d (vorher %d)" % [b.message, b.pieces.size(), n_before])
	b.place(&"wall", Vector3(F.x - 2.0, top, F.z), 1)
	b.place(&"wall", Vector3(F.x + 2.0, top, F.z), 1)
	b.place(&"roof", Vector3(F.x, top + 3.0, F.z - 1.7), 0)
	var W: Vector3 = b.piece_by_uid(uwin)["pos"]
	player.place_at(F.x, F.z + 6.5)
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(F.x, top + 1.65, F.z + 1.4)
	cam.look_at(Vector3(F.x, top + 1.65, F.z - 2.0))
	await frames(4)
	var with_glass: Image = await shot()
	with_glass.save_png("res://renders/41_window_inside.png")
	with_glass.save_png("res://renders/58_window_in_wall_inside.png")
	# T75: Blick von aussen auf das Fenster in der Wand
	cam.global_position = Vector3(F.x, top + 1.8, F.z - 7.5)
	cam.look_at(Vector3(F.x, top + 1.5, F.z - 2.0))
	await frames(3)
	var outside: Image = await shot()
	outside.save_png("res://renders/58_window_in_wall_outside.png")
	cam.global_position = Vector3(F.x, top + 1.65, F.z + 1.4)
	cam.look_at(Vector3(F.x, top + 1.65, F.z - 2.0))
	await frames(3)
	# Gegenprobe 1: Scheibe ausgeblendet (reine Aussicht), Gegenprobe 2: Wand statt Fenster
	var node: Node3D = b._nodes[uwin]
	var gmesh: MeshInstance3D = null
	for mi in node.get_children():
		if ((mi as MeshInstance3D).material_override as StandardMaterial3D).has_meta("glass"):
			gmesh = mi
	gmesh.visible = false
	var no_glass: Image = await shot()
	gmesh.visible = true
	b.remove(uwin)
	b.inventory.items[&"wood"] = 40
	b.place(&"wall", Vector3(F.x, top, F.z - 2.0), 0)
	var as_wall: Image = await shot()
	# Scheibenbereich im Bild: Mitte (Scheibe 3 x 1,5 m, 3,4 m entfernt, FOV 58 Grad)
	var pane := Rect2i(440, 220, 400, 200)
	var d_glass := 0.0
	var d_wall := 0.0
	var n := 0
	for y in range(pane.position.y, pane.end.y, 2):
		for x in range(pane.position.x, pane.end.x, 2):
			var a := with_glass.get_pixel(x, y)
			var g := no_glass.get_pixel(x, y)
			var wl := as_wall.get_pixel(x, y)
			d_glass += absf(a.r - g.r) + absf(a.g - g.g) + absf(a.b - g.b)
			d_wall += absf(wl.r - g.r) + absf(wl.g - g.g) + absf(wl.b - g.b)
			n += 1
	d_glass /= n
	d_wall /= n
	check("T57 Scheibe laesst die Landschaft durch (Abweichung zur reinen Aussicht klein, zur Wand gross)", d_glass < 0.25 * d_wall and d_wall > 0.2, "Glas %.3f, Wand %.3f (mittlere Farbabweichung je Pixel)" % [d_glass, d_wall])
	# Aussicht ist echte Landschaft: Himmel/Gelaende, nicht das Holzbraun der Wand
	var avg := Color(0, 0, 0)
	for y in range(pane.position.y, pane.end.y, 4):
		for x in range(pane.position.x, pane.end.x, 4):
			avg += with_glass.get_pixel(x, y)
	var cnt := float(pane.size.x / 4 * pane.size.y / 4)
	avg = avg / cnt
	var wallc := Color(0, 0, 0)
	for y in range(pane.position.y, pane.end.y, 4):
		for x in range(pane.position.x, pane.end.x, 4):
			wallc += as_wall.get_pixel(x, y)
	wallc = wallc / cnt
	check("T57 Bild durch das Fenster weicht von der Wandfarbe ab", absf(avg.r - wallc.r) + absf(avg.g - wallc.g) + absf(avg.b - wallc.b) > 0.2, "Mittel Fenster (%.2f %.2f %.2f), Wand (%.2f %.2f %.2f)" % [avg.r, avg.g, avg.b, wallc.r, wallc.g, wallc.b])
	quit(1 if fails > 0 else 0)
