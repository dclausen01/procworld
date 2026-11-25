extends SceneTree

## T157: Spickzettel im Spiel. F1 oeffnet/schliesst, Esc schliesst; modal (Bewegung < 0,1 m in 1 s, Bauen gesperrt mit Meldung, danach beides wieder normal);
## Lesbarkeit (Schrift >= 16 px, rechte Spalte endet vor dem Rand, Pixelprobe); die zwei Haken (HUD-Zeile, Fund-Hinweis): sofort wirksam, in world_cfg.json gesichert,
## im Koop je Spieler lokal; F1 geht auch mit beiden Haken aus. Render 109. Aufruf ueber tools/cheat_sheet_check.sh.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = true
	root.push_input(ev)
	var up := InputEventKey.new()
	up.keycode = code
	up.physical_keycode = code
	up.pressed = false
	root.push_input(up)

func hold(code: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func region_diff(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.3:
				n += 1
	return n

## Strecke in 1 s ueber den echten Eingabeweg (WASD gedrueckt, _physics_process liest read_move)
func walk_1s(p: PlayerController) -> float:
	var a := Vector2(p.position.x, p.position.z)
	hold(KEY_W, true)
	for i in 60:
		p._physics_process(1.0 / 60.0)
	hold(KEY_W, false)
	return Vector2(p.position.x, p.position.z).distance_to(a)

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	OS.set_environment("PW_CFG_PATH", "user://cheat_sheet_check_cfg.json")
	var gp := ProjectSettings.globalize_path(PlayerSettings.path())
	var rm := DirAccess.remove_absolute(gp)
	PlayerSettings.reload()
	print("INFO Start: Datei vorher entfernt rc=%d, existiert jetzt %s, hud_hints=%s" % [rm, str(FileAccess.file_exists(PlayerSettings.path())), str(PlayerSettings.get_bool("hud_hints"))])
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var p: PlayerController = w.player
	var cs: CheatSheet = w.cheat
	var spawn := Vector2.ZERO
	var got_flat := false
	for oz in range(-300, 301, 20):
		for ox in range(-300, 301, 20):
			if got_flat:
				break
			var h0: float = w.terrain.height_at(ox, oz)
			var okf: bool = h0 >= w.terrain.water_level + 4.0
			for k in range(0, 21, 2):
				if not okf:
					break
				if absf(w.terrain.height_at(ox + k, oz) - h0) > 0.25 or w.terrain.above_water_at(ox + k, oz) < 2.0:
					okf = false
			if okf:
				spawn = Vector2(ox, oz)
				got_flat = true
	p.place_at(spawn.x, spawn.y)
	p.yaw = -PI / 2.0
	check("T157 Spickzettel angelegt, ueber Hinweis-Band (10), unter Abstimmung (60)", cs != null and cs.layer > 10 and cs.layer < 60, "Layer %d" % (cs.layer if cs else -1))

	# --- Gegenprobe: ohne Tafel laeuft der Spieler ---
	var d_free := walk_1s(p)
	check("T157 Gegenprobe: Tafel zu, Spieler geht (Strecke in 1 s > 3 m)", d_free > 3.0, "%.2f m" % d_free)
	p.place_at(spawn.x, spawn.y)

	# --- F1 oeffnet, F1 schliesst, Esc schliesst ---
	key(KEY_F1)
	check("T157 F1 oeffnet die Tafel (modal angemeldet, Spieler gesperrt)", cs.is_open and Modals.is_open(&"cheat_sheet") and p.ui_blocked, "")
	key(KEY_F1)
	check("T157 F1 schliesst die Tafel", not cs.is_open and not Modals.any_open() and not p.ui_blocked, "")
	key(KEY_F1)
	key(KEY_ESCAPE)
	check("T157 Esc schliesst die Tafel (Spiel laeuft weiter)", not cs.is_open and not Modals.any_open() and is_instance_valid(w), "")
	# --- modal: Bewegung und Bauen ruhen ---
	key(KEY_F1)
	await frames(2)
	p.place_at(spawn.x, spawn.y)
	var d_open := walk_1s(p)
	check("T157 Tafel offen: Spieler bewegt sich nicht (Strecke < 0,1 m in 1 s)", d_open < 0.1, "%.3f m" % d_open)
	w.builder.active = false
	key(KEY_B)
	check("T157 Tafel offen: Bauen unmoeglich (B tut nichts), Meldung steht", not w.builder.active and "Spickzettel offen" in w.ui._flash, "Meldung '%s'" % w.ui._flash)
	var hot0 := str(w.builder.selected)
	key(KEY_3)
	check("T157 Tafel offen: Ziffern wechseln die Hotbar nicht", str(w.builder.selected) == hot0 and not w.builder.active, "")
	key(KEY_F1)
	p.place_at(spawn.x, spawn.y)
	var d_after := walk_1s(p)
	key(KEY_B)
	check("T157 Gegenprobe nach dem Schliessen: Bewegung (> 3 m) und Bauen wieder normal", d_after > 3.0 and w.builder.active, "%.2f m, Baumodus %s" % [d_after, str(w.builder.active)])
	w.builder.active = false

	# --- Lesbarkeit ---
	cs.set_open(true)
	await frames(3)
	var vp := root.get_visible_rect().size
	var min_font := 999
	var labels := 0
	var stack: Array[Node] = [cs]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is Label:
			labels += 1
			min_font = mini(min_font, (n as Label).get_theme_font_size("font_size"))
	var f1080 := cs._font(1080.0)
	print("METRIC spickzettel zeilen %d kleinste_schrift %d px bei %d p, bei 1080 p: %d px" % [labels, min_font, int(vp.y), f1080])
	check("T157 Schrift mindestens 16 px bei 1080 p (Zeilen: %d)" % labels, f1080 >= 16 and min_font >= 16, "bei 1080 p %d px, kleinste im Test (%d p) %d px" % [f1080, int(vp.y), min_font])
	var img: Image = await shot()
	var rx := cs.right_edge_x()
	var bright_edge := 0
	for y in range(0, int(vp.y), 2):
		for x in range(int(vp.x * 0.965), int(vp.x), 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.75 and c.g > 0.75 and c.b > 0.75:
				bright_edge += 1
	check("T157 zwei Spalten, rechte Spalte endet vor dem Bildschirmrand (Pixelprobe, nichts abgeschnitten)", rx < vp.x - 20.0 and bright_edge == 0, "rechte Spalte endet bei x=%.0f von %d, helle Pixel im Randstreifen: %d" % [rx, int(vp.x), bright_edge])
	img.save_png("res://renders/109_spickzettel.png")
	cs.set_open(false)

	# --- Haken 1: Tasten-Hinweise im HUD ---
	check("T157 Vorgabe: beide Haken an", PlayerSettings.get_bool("hud_hints") and PlayerSettings.get_bool("find_banner"), "hud %s finds %s Datei '%s'" % [str(PlayerSettings.get_bool("hud_hints")), str(PlayerSettings.get_bool("find_banner")), FileAccess.get_file_as_string(PlayerSettings.path()).replace("\n", " ")])
	var top_right := Rect2i(int(vp.x * 0.5), 6, int(vp.x * 0.5), 36)
	w._hud_layer.visible = true
	w.ui._hint.visible = true
	await frames(2)
	w.ui._process(0.0)
	var with_hint: Image = await shot()
	cs.set_open(true)
	await frames(2)
	cs._hud_check.button_pressed = false   # derselbe Weg wie ein Klick: toggled -> PlayerSettings
	cs.set_open(false)
	w.ui._process(0.0)
	var no_hint: Image = await shot()
	var d_hint := region_diff(with_hint, no_hint, top_right)
	var json_text := FileAccess.get_file_as_string(PlayerSettings.path())
	check("T157 Haken 'Tasten-Hinweise' aus: HUD-Zeile oben rechts ist weg (Pixelprobe)", d_hint > 150 and not w.ui._hint.visible, "%d Pixel Unterschied" % d_hint)
	check("T157 Einstellung steht in world_cfg-Datei (hud_hints false)", json_text.contains("\"hud_hints\": false"), json_text.replace("\n", " ").replace("\t", ""))
	PlayerSettings.reload()
	check("T157 'nach Neustart' (Datei neu gelesen): Zustand erhalten", not PlayerSettings.get_bool("hud_hints") and PlayerSettings.get_bool("find_banner"), "")
	cs.set_open(true)
	cs._hud_check.button_pressed = true
	cs.set_open(false)
	w.ui._process(0.0)
	var back_hint: Image = await shot()
	check("T157 Gegenprobe: Haken wieder an: Zeile ist zurueck", w.ui._hint.visible and region_diff(back_hint, with_hint, top_right) < 60, "%d Pixel Rest" % region_diff(back_hint, with_hint, top_right))

	# --- Haken 2: Funde melden ---
	var fb: FindsBanner = w.finds
	fb.set_process(false)
	var vis := Rect2i(300, 280, 680, 160)
	cs.set_open(true)
	cs._find_check.button_pressed = false
	cs.set_open(false)
	var fb_empty: Image = await shot()
	var announced := fb.announce("t:aus", "Wetterstein gefunden!")
	fb.advance(0.5)
	var fb_off: Image = await shot()
	check("T157 Haken 'Funde melden' aus: Fund loest kein Band aus (Pixelprobe, nichts in der Warteschlange)", not announced and not fb.is_showing() and region_diff(fb_off, fb_empty, vis) < 150, "%d Pixel" % region_diff(fb_off, fb_empty, vis))
	cs.set_open(true)
	cs._find_check.button_pressed = true
	cs.set_open(false)
	var ann2 := fb.announce("t:an", "Wetterstein gefunden!")
	fb.advance(0.5)
	var fb_on: Image = await shot()
	var d_on := region_diff(fb_on, fb_empty, vis)
	check("T157 Gegenprobe: Haken an: derselbe Fund-Typ loest das Band aus", ann2 and fb.is_showing() and d_on > 800, "%d Pixel" % d_on)
	fb.advance(5.0)

	# --- beide aus: F1 geht weiter ---
	PlayerSettings.set_bool("hud_hints", false)
	PlayerSettings.set_bool("find_banner", false)
	await frames(2)
	key(KEY_F1)
	var open_both_off := cs.is_open
	key(KEY_F1)
	check("T157 Beide Haken aus: F1 oeffnet den Spickzettel weiterhin", open_both_off and not cs.is_open, "")
	# --- kein Aufblitzen: die HUD-Zeile bekommt ihre Sichtbarkeit aus der Einstellung schon beim Anlegen (Zeile direkt nach dem Text), nicht erst im naechsten Bild ---
	var gsrc := FileAccess.get_file_as_string("res://scripts/game_ui.gd").split("\n")
	var born_ok := false
	for i in gsrc.size() - 1:
		if "_hint.text = " in gsrc[i] and "PlayerSettings.get_bool(\"hud_hints\")" in gsrc[i + 1] and "_hint.visible" in gsrc[i + 1]:
			born_ok = true
	check("T157 kein Aufblitzen: die HUD-Zeile ist bei ausgeschaltetem Haken von Anfang an unsichtbar (Sichtbarkeit wird beim Anlegen gesetzt)", born_ok and not w.ui._hint.visible, "")

	# --- Koop: je Spieler lokal ---
	var path_b := "user://cheat_sheet_check_cfg_b.json"
	var path_a := PlayerSettings.path()
	OS.set_environment("PW_CFG_PATH", path_b)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path_b))
	PlayerSettings.reload()
	var b_sees_hint := PlayerSettings.get_bool("hud_hints") and PlayerSettings.get_bool("find_banner")
	print("INFO B: Datei existiert %s, hud_hints %s, find_banner %s" % [str(FileAccess.file_exists(path_b)), str(PlayerSettings.get_bool("hud_hints")), str(PlayerSettings.get_bool("find_banner"))])
	OS.set_environment("PW_CFG_PATH", path_a)
	PlayerSettings.reload()
	var a_off := not PlayerSettings.get_bool("hud_hints") and not PlayerSettings.get_bool("find_banner")
	check("T157 Koop: A hat die Hinweise abgeschaltet, B (eigene Einstellungsdatei) sieht seine weiter", a_off and b_sees_hint, "A aus: %s, B an: %s" % [str(a_off), str(b_sees_hint)])
	var net_src := ""
	for f in DirAccess.get_files_at("res://scripts"):
		if f.ends_with(".gd"):
			net_src += FileAccess.get_file_as_string("res://scripts/" + f)
	var leaks := 0
	for line in net_src.split("\n"):
		if ("hub.send" in line or "link.send" in line) and ("hud_hints" in line or "find_banner" in line or "PlayerSettings" in line):
			leaks += 1
	check("T157 Koop: Einstellungen gehen nie ueber das Netz (kein hub.send mit Einstellungen)", leaks == 0, "%d Treffer" % leaks)
	DirAccess.remove_absolute(gp)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path_b))
	quit(1 if fails > 0 else 0)
