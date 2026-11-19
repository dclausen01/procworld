extends SceneTree

## T42: UI skaliert mit der Fensterhoehe. Eine Aufloesung je Lauf (--resolution), Ausgabe: CHECK-Zeilen
## und renders/27_ui_skaliert_<Breite>x<Hoehe>.png. Vergleich zwischen Aufloesungen macht tools/ui_scale_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key(code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code as Key
		ev.physical_keycode = code as Key
		ev.pressed = pressed
		root.push_input(ev)

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.inventory.add(&"wood", 7)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await frames(4)
	var ui: GameUi = w.ui
	var win := Vector2(root.size)
	var sc: Vector2 = root.get_final_transform().get_scale()
	var tag := "%dx%d" % [int(win.x), int(win.y)]
	# Schriftzeile in Fensterpixeln relativ zur Fensterhoehe
	var line_px := ui._status.get_theme_font("font").get_height(ui._status.get_theme_font_size("font_size")) * sc.y
	print("METRIC line_rel %s %.5f" % [tag, line_px / win.y])
	var vis := Rect2(Vector2.ZERO, win)
	# Pixel-Rechtecke aller sichtbaren Bedienelemente
	var rects := {}
	for n in ["_hotbar", "_res_bar", "_status", "_quest_label", "_hint"]:
		var c: Control = ui.get(n)
		if c.is_visible_in_tree():
			rects[n] = Rect2(c.get_global_rect().position * sc, c.get_global_rect().size * sc)
	for n in rects:
		check("T42 %s im Fenster (%s)" % [n, tag], vis.grow(0.5).encloses(rects[n]), "%s in %s" % [str(rects[n]), str(vis)])
	await frames(2)
	var hud_img: Image = root.get_viewport().get_texture().get_image()
	check("T42 Bild hat Fenstergroesse (%s)" % tag, Vector2(hud_img.get_size()) == win, str(hud_img.get_size()))
	key(KEY_TAB)
	await frames(4)
	var pr := Rect2(ui._panel.get_global_rect().position * sc, ui._panel.get_global_rect().size * sc)
	check("T42 Panel im Fenster (%s)" % tag, ui.panel_open and vis.grow(0.5).encloses(pr), "%s in %s" % [str(pr), str(vis)])
	var hbr := Rect2(ui._hotbar.get_global_rect().position * sc, ui._hotbar.get_global_rect().size * sc)
	check("T42 Panel ueberdeckt Hotbar nicht (%s)" % tag, pr.end.y <= hbr.position.y + 0.5, "Panel-Unterkante %.0f, Hotbar-Oberkante %.0f" % [pr.end.y, hbr.position.y])
	var img: Image = root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	img.save_png("res://renders/27_ui_skaliert_%s.png" % tag)
	quit(1 if fails > 0 else 0)
