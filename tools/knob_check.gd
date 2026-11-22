extends SceneTree

## T89: Tuerknauf von beiden Seiten sichtbar (Pixel gegen das Bild ohne Knauf in der Nahaufnahme) und Zusatzmeshes je Tuer. Schreibt renders/70_door_knob_front.png
## und 70_door_knob_back.png. Aufruf ueber tools/knob_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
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
	w.vegetation.visible = false
	w.flowers.visible = false
	var f: HeightField = w.terrain
	var b: Builder = w.builder
	w.inventory.items = {&"wood": 80, &"fiber": 10}
	# flachste Stelle (8 x 12 m) in der Naehe des Spawns
	var sp: Vector2 = f.find_spawn()
	var best := sp
	var best_span := 1e9
	for gx in range(-120, 121, 6):
		for gz in range(-120, 121, 6):
			var lo := 1e9
			var hi := -1e9
			for qx in range(-4, 5, 2):
				for qz in range(-6, 7, 2):
					var hh := f.height_at(sp.x + gx + qx, sp.y + gz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < best_span and lo > f.water_surface_at(sp.x + gx, sp.y + gz) + 4.0:
				best_span = hi - lo
				best = Vector2(sp.x + gx, sp.y + gz)
	var ox := snappedf(best.x, 2.0)
	var oz := snappedf(best.y, 2.0)
	var h := f.height_at(ox, oz)
	b.place(&"wall", Vector3(ox, h, oz), 0)
	b.place(&"door", Vector3(ox, h, oz), 0)
	var ul := b.place(&"doorleaf", Vector3(ox, h, oz), 0)
	check("T89 Tuer gesetzt", ul > 0, b.message)
	var P: Vector3 = b.piece_by_uid(ul)["pos"]
	var cam: Camera3D = w.player.camera
	var counts := {}
	var leaf := (b._nodes[ul] as Node3D).get_node("Leaf") as Node3D
	for side in [["front", 1.0], ["back", -1.0]]:
		var cp := Vector3(P.x + 1.2, P.y + 1.4, P.z + 2.2 * float(side[1]))
		w.player.place_at(cp.x, cp.z)
		cam.global_position = cp
		cam.look_at(Vector3(P.x + 1.2, P.y + 0.9, P.z))
		await frames(4)
		var img: Image = root.get_viewport().get_texture().get_image()
		img.save_png("res://renders/70_door_knob_%s.png" % side[0])
		var knob := (leaf as Node3D).get_node("Knob") as MeshInstance3D
		knob.visible = false
		await frames(3)
		var without: Image = root.get_viewport().get_texture().get_image()
		knob.visible = true
		counts[side[0]] = diff_px(img, without)
	check("T89 Knauf von aussen sichtbar", counts["front"] > 150, "%d Pixel Unterschied zum Bild ohne Knauf" % counts["front"])
	check("T89 Knauf von innen sichtbar", counts["back"] > 150, "%d Pixel Unterschied zum Bild ohne Knauf" % counts["back"])
	var meshes := leaf.get_children().filter(func(c): return c is MeshInstance3D).size()
	check("T89 hoechstens ein zusaetzliches Mesh je Tuer", meshes == 2, "%d Meshes am Blatt (Blatt + Knauf)" % meshes)
	quit(1 if fails > 0 else 0)
