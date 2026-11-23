extends SceneTree

## T106: Render 83_two_floors: Haus mit zwei Ebenen in der echten Szene (Boden, drei Waende, Decke mit Treppenloch, Treppe durch das Loch, obere Waende);
## die Vorderwand fehlt, damit man hineinsieht. Pruefung: Spieler steigt in der echten Szene die Treppe hinauf und steht auf der Decke.
## Aufruf ueber tools/two_floors_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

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
	w.flowers.visible = false
	w.wildlife.visible = false
	var f: HeightField = w.terrain
	var b: Builder = w.builder
	var player: PlayerController = w.player
	w.inventory.items = {&"wood": 120, &"stone": 40, &"fiber": 40}
	w.pois.funde[&"zimmermannsplan"] = true
	b.funde = w.pois.funde
	# ebene Stelle nahe dem Spawn
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-200, 201, 8):
		for ox in range(-200, 201, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-6, 7, 2):
				for qx in range(-12, 13, 2):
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
	player.place_at(best.x + 4.0, best.y + 5.0)   # Freischaltung (Werkbank in der Naehe) rechnet mit der Spielerposition
	b.player = player
	b.active = true
	var fl := b.place(&"floor", Vector3(best.x, f.height_at(best.x, best.y), best.y), 0)
	var fp: Vector3 = b.piece_by_uid(fl)["pos"]
	b.place(&"workbench", Vector3(fp.x + 7.0, f.height_at(fp.x + 7.0, fp.z), fp.z), 0)
	var y := fp.y + 0.25
	var lower := [b.place(&"wall", Vector3(fp.x, y + 1.0, fp.z - 2.0), 0), b.place(&"wall", Vector3(fp.x + 2.0, y + 1.0, fp.z), 0), b.place(&"wall", Vector3(fp.x - 2.0, y + 1.0, fp.z), 0)]
	var top := y + 3.0
	var ceil := b.place(&"ceiling_hole", Vector3(fp.x, top, fp.z - 1.8), 0)
	check("T106 Decke mit Treppenloch gesetzt (drei Waende genuegen)", ceil > 0 and lower.all(func(u): return u > 0), b.message)
	var stairs := b.place(&"stairs", Vector3(fp.x, y, fp.z), 0)
	check("T106 Treppe gesetzt", stairs > 0, b.message)
	var upper := [b.place(&"wall", Vector3(fp.x, top + 1.5, fp.z - 2.0), 0), b.place(&"wall", Vector3(fp.x + 2.0, top + 1.5, fp.z), 0), b.place(&"wall", Vector3(fp.x - 2.0, top + 1.5, fp.z), 0)]
	check("T106 obere Waende auf der Decke", upper.all(func(u): return u > 0), b.message)
	var roof := b.place(&"roof", Vector3(fp.x, top + 0.25 + 3.0, fp.z - 1.9), 0)
	# Spieler steigt in der echten Szene hinauf
	player.set_physics_process(false)
	player.place_at(fp.x + 1.1, fp.z - 1.5)
	player.builder = b
	player.yaw = PI * 0.5
	var g := 0
	while player.position.x > fp.x + 0.1 and g < 300:
		player.step(1.0 / 60.0, Vector2(0, 1), false, false)
		g += 1
	player.yaw = PI
	g = 0
	while player.position.y < y + 3.2 and g < 900:
		player.step(1.0 / 60.0, Vector2(0, 1), false, false)
		g += 1
	for k in 60:
		player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	check("T106 Spieler steht oben auf der Decke", absf(player.position.y - (top + 0.25)) < 0.03, "y %.3f, Decke %.3f" % [player.position.y, top + 0.25])
	w._hud_layer.visible = false
	# Aussenansicht
	player.place_at(fp.x + 12.0, fp.z + 14.0)
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(fp.x + 6.5, y + 4.5, fp.z + 9.0)
	cam.look_at(Vector3(fp.x, y + 2.2, fp.z - 0.5))
	await frames(8)
	root.get_viewport().get_texture().get_image().save_png("res://renders/83_two_floors.png")
	# Innenansicht von der Treppe (Blick hinauf durch das Loch)
	cam.global_position = Vector3(fp.x - 1.4, y + 0.9, fp.z - 1.3)
	cam.look_at(Vector3(fp.x, top + 0.5, fp.z + 0.6))
	await frames(6)
	root.get_viewport().get_texture().get_image().save_png("res://renders/83_two_floors_inside.png")
	quit(1 if fails > 0 else 0)
