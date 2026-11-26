extends SceneTree

## T105: Boot in der echten Szene: Ruder seitlich (Render 82_boat_oars), Shift+E nimmt das Boot auf, E steigt ein (echte Tasten ueber push_input),
## Absetzen ueber das Tab-Menue (Gepaeck, Ins Wasser setzen). Aufruf ueber tools/boat_oars_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key(code: int, shift: bool = false) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code as Key
		ev.physical_keycode = code as Key
		ev.pressed = pressed
		ev.shift_pressed = shift and pressed
		root.push_input(ev)

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	var f: HeightField = w.terrain
	var boats: Boats = w.boats
	var player: PlayerController = w.player
	# Ufer mit Wasser westlich davon (>= 6 m)
	var shore := Vector2.ZERO
	var found := false
	for gx in range(-480, 481, 6):
		for gz in range(-480, 481, 6):
			var x := float(gx)
			var z := float(gz)
			if not found and boats.depth_at(x, z) < -1.0 and boats.depth_at(x - 3.0, z) > 1.0 and boats.depth_at(x - 6.0, z) > 1.0 and f.height_at(x, z) > f.water_surface_at(x, z) + 1.0:
				shore = Vector2(x, z)
				found = true
	check("T105 Ufer gefunden", found, str(shore))
	var wp := Vector3(shore.x - 3.0, f.water_surface_at(shore.x - 3.0, shore.y), shore.y)
	boats.add(901, wp, 0.0)
	player.place_at(shore.x, shore.y)
	player.yaw = PI * 0.5
	player.rotation.y = player.yaw
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(wp.x + 0.5, wp.y + 3.2, wp.z + 3.4)
	cam.look_at(wp + Vector3(0, 0.3, 0))
	await frames(6)
	root.get_viewport().get_texture().get_image().save_png("res://renders/82_boat_oars.png")
	# T171: Kamera nach dem Bild zurueck auf Augenhoehe des Spielers (das Fadenkreuz entscheidet, was E/Shift+E trifft); Blick aufs Boot (-x)
	cam.position = Vector3(0, player.eye_height, 0)
	cam.rotation = Vector3(-0.3, 0, 0)
	await frames(2)
	# Shift+E nimmt auf
	var wood0: int = w.inventory.count(&"wood")
	key(KEY_E, true)
	await frames(2)
	check("T105 Shift+E nimmt das Boot auf (echte Taste)", boats.carried == 901 and boats.by_uid(901).is_empty() and player.riding < 0, "getragen %d, Boot im Wasser %s" % [boats.carried, not boats.by_uid(901).is_empty()])
	check("T105 Shift+E erntet nicht zusaetzlich", w.inventory.count(&"wood") == wood0, "Holz %d -> %d" % [wood0, w.inventory.count(&"wood")])
	# Tab-Menue: Gepaeck, Ins Wasser setzen
	w._hud_layer.visible = true
	key(KEY_TAB)
	await frames(4)
	var ui: GameUi = w.ui
	var btn := ui._inv_box.find_child("LuggageBtn_boat", true, false) as Button
	check("T105 Tab-Menue: Gepaeck mit Ins Wasser setzen", ui.panel_open and btn != null, "Panel %s, Knopf %s" % [ui.panel_open, btn != null])
	root.get_viewport().get_texture().get_image().save_png("res://renders/82_boat_luggage.png")
	if btn != null:
		btn.pressed.emit()
	await frames(4)
	check("T105 Ins Wasser setzen setzt das Boot ab", boats.carried < 0 and not boats.by_uid(901).is_empty() and not ui.panel_open, "getragen %d, Boot da %s, Panel offen %s" % [boats.carried, not boats.by_uid(901).is_empty(), ui.panel_open])
	# E steigt ein (Boot ist vor dem Spieler)
	player.place_at(shore.x, shore.y)
	var nb := boats.by_uid(901)
	if not nb.is_empty():
		boats.remove(901)
		boats.add(901, wp, 0.0)
	player.yaw = PI * 0.5
	player.rotation.y = player.yaw
	key(KEY_E)
	await frames(2)
	check("T105 E steigt ein (getrennt von Shift+E)", player.riding == 901 and boats.carried < 0, "riding %d" % player.riding)
	quit(1 if fails > 0 else 0)
