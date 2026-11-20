extends SceneTree

## T55: Dachausrichtung in der echten Szene (Xvfb/Vulkan): Haus aus 2 x 2 Boeden, acht Waenden ringsum und vier Daechern; jedes Dach wird
## per primary_click (Wandkrone angezielt) automatisch gesetzt und muss nach aussen abfallen. Aufruf ueber tools/roof_orient_check.sh.
## Schreibt renders/39_roof_orient.png.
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
	w._hud_layer.visible = false
	w.flowers.visible = false
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	w.inventory.items = {&"wood": 200, &"stone": 30, &"fiber": 60}
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-160, 161, 8):
		for ox in range(-160, 161, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-12, 13, 2):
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
	var C := Vector3(best.x, f.height_at(best.x, best.y), best.y)
	b.active = true
	for fx in [-2.0, 2.0]:
		for fz in [-2.0, 2.0]:
			b.place(&"floor", C + Vector3(fx, 0, fz), 0)
	var top: float = b.pieces[0]["pos"].y + 0.25
	var n_walls := 0
	for t in [-2.0, 2.0]:
		for e in [[Vector3(t, 0, -4), 0], [Vector3(t, 0, 4), 0], [Vector3(-4, 0, t), 1], [Vector3(4, 0, t), 1]]:
			var pos: Vector3 = C + (e[0] as Vector3)
			pos.y = top
			if b.place(&"wall", pos, e[1]) > 0:
				n_walls += 1
	check("T55 Haus: acht Waende", n_walls == 8, "%d Waende, Meldung: %s" % [n_walls, b.message])
	b.select(&"roof")
	# vier Daecher: Wandkrone anzielen, Innenseite. Nord-West-Zelle auf die Nordwand, Nord-Ost auf die Ostwand, Sued-Ost auf Suedwand, Sued-West auf Westwand
	var cells := [
		["NW", Vector3(-2, 0, -4), Vector3(0, 0, 0.3), Vector2(0, -1)],
		["NO", Vector3(4, 0, -2), Vector3(-0.3, 0, 0), Vector2(1, 0)],
		["SO", Vector3(2, 0, 4), Vector3(0, 0, -0.3), Vector2(0, 1)],
		["SW", Vector3(-4, 0, 2), Vector3(0.3, 0, 0), Vector2(-1, 0)],
	]
	var angs := []
	for c in cells:
		var aim: Vector3 = C + (c[1] as Vector3) + (c[2] as Vector3)
		aim.y = top + 3.0
		var uid := b.primary_click(aim)
		if uid < 0:
			check("T55 Dach %s gesetzt" % c[0], false, b.message)
			continue
		var d := Builder.roof_outward_dir(b.piece_by_uid(uid)["rot"])
		var ang := rad_to_deg(acos(clampf(d.dot(c[3]), -1.0, 1.0)))
		angs.append("%s %.0f Grad" % [c[0], ang])
		check("T55 Dach %s faellt nach aussen" % c[0], ang < 1.0, "%.0f Grad (Soll 0)" % ang)
	print("INFO T55 Winkel Aussennormale gegen Richtung nach aussen: ", ", ".join(angs))
	var cam: Camera3D = player.camera
	player.place_at(C.x + 2.0, C.z + 9.0)
	cam.global_position = Vector3(C.x + 2.0, top + 13.0, C.z + 8.0)
	cam.look_at(Vector3(C.x, top + 1.5, C.z))
	b.active = false   # Geist weg
	w.vegetation.grass.visible = false
	w.vegetation.grass_near.visible = false
	await frames(6)
	root.get_viewport().get_texture().get_image().save_png("res://renders/39_roof_orient.png")
	quit(1 if fails > 0 else 0)
