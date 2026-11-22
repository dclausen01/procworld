extends SceneTree

## T74: Ruderboot in der echten Szene: am Ufer absetzen (Builder), mit E einsteigen, rudern, mit E am Ufer aussteigen; Bild des Boots auf dem Wasser
## (Kamera hinter dem Boot, Spieler sitzt darin). Schreibt renders/57_boat.png. Aufruf ueber tools/boat_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key_e() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(3)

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
	var f: HeightField = w.terrain
	var boats: Boats = w.boats
	var player: PlayerController = w.player
	var b: Builder = w.builder
	# Ufer: Landpunkt (>= 1 m ueber Wasser) mit tiefem Wasser (>= 2 m) 4 m daneben und weiter 20 m freiem Wasser dahinter
	var shore := Vector2.ZERO
	var dir := Vector2.ZERO
	var found := false
	for gx in range(-480, 481, 4):
		if found:
			break
		for gz in range(-480, 481, 4):
			var x := float(gx)
			var z := float(gz)
			if boats.depth_at(x, z) > -1.0 or boats.depth_at(x, z) < -3.0 or f.height_at(x, z) < f.water_level + 1.0:
				continue
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				if boats.depth_at(x + d.x * 4.0, z + d.y * 4.0) > 1.0 and boats.depth_at(x + d.x * 14.0, z + d.y * 14.0) > 2.0 and boats.depth_at(x + d.x * 24.0, z + d.y * 24.0) > 2.0:
					shore = Vector2(x, z)
					dir = d
					found = true
					break
			if found:
				break
	check("T74 Ufer gefunden", found, "%s Richtung %s" % [str(shore), str(dir)])
	w.inventory.items = {&"wood": 30, &"fiber": 10}
	b.funde[&"verwitterte_karte"] = true
	player.place_at(shore.x - dir.x * 2.0, shore.y - dir.y * 2.0)
	player.yaw = atan2(dir.x, -dir.y) * -1.0   # Blick in Richtung `dir` (Norden = -z, yaw 0)
	player.rotation.y = player.yaw
	var uid := b.place(&"boat", Vector3(shore.x, f.height_at(shore.x, shore.y), shore.y), 0)
	check("T74 Boot abgesetzt", uid > 0 and boats.boats.size() == 1, "uid %d, %s" % [uid, b.message])
	var bp: Vector3 = boats.by_uid(uid)["pos"]
	# Spieler ans Boot, Blick zum Boot, E steigt ein
	player.place_at(bp.x - dir.x * 1.5, bp.z - dir.y * 1.5)
	await key_e()
	check("T74 E steigt ein", player.riding == uid, "riding %d" % player.riding)
	# 3 s rudern vom Ufer weg
	var p0 := Vector2(player.position.x, player.position.z)
	for i in 180:
		player.step(1.0 / 60.0, Vector2(0, 1), false, false)
	var dist := Vector2(player.position.x, player.position.z).distance_to(p0)
	check("T74 rudert (Strecke in 3 s)", dist > 13.0 and boats.in_water(player.position.x, player.position.z), "%.1f m, %.1f m/s" % [dist, dist / 3.0])
	# T90: Ruderschlaege im echten Spiel (Boats.stroke -> Feedback) und Blick aus dem Boot
	check("T90 Ruderschlaege hoerbar verdrahtet (3 s Fahrt)", w.feedback.strokes_played >= 5, "%d Schlaege (%.1f/s)" % [w.feedback.strokes_played, w.feedback.strokes_played / 3.0])
	await frames(3)
	root.get_viewport().get_texture().get_image().save_png("res://renders/71_boat_rowing.png")
	# Bild: Kamera 6 m hinter dem Boot, 3 m hoch
	var cam: Camera3D = player.camera
	var bpos: Vector3 = boats.by_uid(uid)["pos"]
	cam.global_position = bpos + Vector3(-dir.x * 6.0, 3.0, -dir.y * 6.0)
	cam.look_at(bpos + Vector3(0, 0.4, 0))
	await frames(4)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png("res://renders/57_boat.png")
	# Zurueck zum Ufer rudern und aussteigen
	player.yaw += PI
	for i in 220:
		player.step(1.0 / 60.0, Vector2(0, 1), false, false)
	await key_e()
	var depth := boats.depth_at(player.position.x, player.position.z)
	check("T74 E steigt am Ufer aus (nicht in die Tiefe)", player.riding == -1 and depth <= Boats.EXIT_MAX_DEPTH + 0.01, "Tiefe %.2f m" % depth)
	quit(1 if fails > 0 else 0)
