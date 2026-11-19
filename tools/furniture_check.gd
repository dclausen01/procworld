extends SceneTree

## T44: Tisch und zwei Staehle in einer Huette, in der echten Szene (Xvfb/Vulkan): Verdrahtung, Kollision mit dem
## echten Spieler, Bild. Aufruf ueber tools/furniture_check.sh. Schreibt renders/29_furniture.png.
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
	w.inventory.items = {&"wood": 80, &"stone": 10, &"fiber": 10}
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
	check("T44 Werkbank", ub > 0, b.message)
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
	check("T44 Huette steht (Boden, 3 Waende, Dach)", uf > 0 and not walls.has(-1) and ur > 0, "Boden %d, Waende %s, Dach %d (%s)" % [uf, str(walls), ur, b.message])
	# Tisch und zwei Staehle drinnen
	var ut := b.place(&"table", Vector3(F.x, top, F.z - 0.3), 0)
	check("T44 Tisch in der Huette gebaut (Szene)", ut > 0, b.message)
	var T: Vector3 = b.piece_by_uid(ut)["pos"]
	var uc1 := b.place(&"chair", Vector3(T.x - 0.5, top, T.z + 0.95), 0)
	var uc2 := b.place(&"chair", Vector3(T.x + 0.5, top, T.z - 0.95), 2)
	check("T44 zwei Staehle gebaut, einer gedreht", uc1 > 0 and uc2 > 0 and b.piece_by_uid(uc2)["rot"] == 2, "uid %d / %d, %s" % [uc1, uc2, b.message])
	var wood_left: int = w.inventory.count(&"wood")
	check("T44 Kosten im Bericht", wood_left == 80 - 4 - 4 - 9 - 2 - 6 - 3 - 3, "Holz uebrig %d (Boden 4, Waende 3x3, Dach 2, Tisch 6, Stuhl 3+3, Werkbank 4)" % wood_left)
	# Hotbar/Panel: Reihen vorhanden und baubar
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var ev := InputEventKey.new()
	ev.keycode = KEY_TAB
	ev.physical_keycode = KEY_TAB
	ev.pressed = true
	root.push_input(ev)
	await frames(4)
	check("T44 Panel-Reihen fuer Tisch und Stuhl", w.ui._row_buttons.has(&"table") and w.ui._row_buttons.has(&"chair"), str(w.ui._row_buttons.keys()))
	ev = ev.duplicate()
	ev.pressed = false
	root.push_input(ev)
	var ev2 := InputEventKey.new()
	ev2.keycode = KEY_ESCAPE
	ev2.physical_keycode = KEY_ESCAPE
	ev2.pressed = true
	root.push_input(ev2)
	await frames(3)
	check("T44 Panel wieder zu", not w.ui.panel_open, "")
	# Kollision mit dem echten Spieler: gegen den Tisch laufen
	player.place_at(T.x + 1.9, T.z - 0.3)
	player.position.y = top
	for k in 60:
		player.step(1.0 / 60.0, Vector2(0, -1), false, false)   # nach vorn (-Z) bei yaw 0
	var p1 := Vector2(player.position.x, player.position.z)
	# laeuft entlang -z aus der Huette? Stattdessen quer: Spieler von +x gegen den Tisch
	player.yaw = PI * 0.5
	player.rotation.y = player.yaw
	player.place_at(T.x + 1.7, T.z - 0.3)
	player.position.y = top
	for k in 90:
		player.step(1.0 / 60.0, Vector2(0, -1), false, false)
	var hit := player.position.x
	check("T44 Spieler laeuft nicht durch den Tisch", hit >= T.x + 0.8 + 0.3 - 0.05, "Spieler stoppt bei x %.2f (Tischkante %.2f, +Radius %.2f)" % [hit, T.x + 0.8, T.x + 1.1])
	# Bild: Kamera vor der offenen Seite, leicht erhoeht
	player.place_at(F.x, F.z + 6.5)
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(F.x + 0.6, top + 2.1, F.z + 3.9)
	cam.look_at(Vector3(F.x, top + 0.5, F.z - 0.2))
	var with_f: Image = await shot()
	with_f.save_png("res://renders/29_furniture.png")
	for id in [ut, uc1, uc2]:
		b._nodes[id].visible = false
	var without: Image = await shot()
	var changed := 0
	for y in range(0, 720):
		for x in range(0, 1280):
			if with_f.get_pixel(x, y) != without.get_pixel(x, y):
				changed += 1
	check("T44 Moebel im Bild", changed > 6000, "%d veraenderte Pixel gegen das Bild ohne Tisch und Staehle" % changed)
	quit(1 if fails > 0 else 0)
