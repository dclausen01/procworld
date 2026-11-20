extends SceneTree

## T50: Debug-Menue in der echten Szene. F3 per Eingabeereignis, Uhrzeit 2:00/22:00 (Sonne/Licht), Jahreszeit (Vegetationsfarbe),
## Wetter erzwingen; Render renders/34_debug_panel.png. Aufruf ueber tools/debug_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key(k: int) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	await process_frame

func lum(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var c := img.get_pixel(x, y)
			s += 0.3 * c.r + 0.59 * c.g + 0.11 * c.b
			n += 1
	return s / float(n)

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	var dp: DebugPanel = w.debug_panel
	var td: TimeOfDay = w.time_of_day
	var wt: Weather = w.weather
	check("T50 Menue vorhanden und geschlossen", dp != null and not dp.is_open, "")
	await key(KEY_F3)
	check("T50 F3 oeffnet", dp.is_open and dp._root.visible and w.player.ui_blocked, "")
	await key(KEY_F3)
	check("T50 F3 schliesst", not dp.is_open and not w.player.ui_blocked, "")
	await key(KEY_F3)
	td.hours_per_second = 0.0
	dp.set_hour(22.0)
	await frames(4)
	var night := lum(root.get_viewport().get_texture().get_image())
	dp.set_hour(12.0)
	await frames(4)
	var noon := lum(root.get_viewport().get_texture().get_image())
	check("T50 Uhrzeit: 22:00 dunkel, 12:00 hell", night < noon * 0.5 and td.sun.light_energy > 0.5, "Helligkeit %.3f gegen %.3f" % [night, noon])
	dp.set_hour(2.0)
	await frames(2)
	check("T50 Uhrzeit 2:00 Nacht", td.sun.light_energy < 0.01 and td.moon.light_energy > 0.0, "Sonne %.2f Mond %.2f" % [td.sun.light_energy, td.moon.light_energy])
	dp.set_hour(12.0)
	dp.set_season(2)
	await frames(3)
	var autumn := wt.season_day
	check("T50 Jahreszeit Herbst", Seasons.season_name(autumn) == "Herbst", str(autumn))
	dp.set_season(3)
	dp.set_weather(&"snow")
	await frames(3)
	check("T50 Winter und Schnee erzwungen", wt.snow > 0.9 and Seasons.season_name(wt.season_day) == "Winter", "Schnee %.2f" % wt.snow)
	dp.set_free_weather(true)
	dp.set_season(0)
	dp.set_weather(&"clear")
	dp.set_hour(11.0)
	await frames(6)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("res://renders/34_debug_panel.png")
	print("INFO T50 Render renders/34_debug_panel.png")
	print("DEBUG-CHECK ", "ROT" if fails > 0 else "GRUEN")
	quit(1 if fails > 0 else 0)
