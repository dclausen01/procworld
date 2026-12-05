extends SceneTree

## T260: F1-Menue grafisch: Reiter, Tastenkappen, Symbole, Suche. Echte Szene (Seed 1337, kleine Welt), alle Eingaben ueber Input.parse_input_event
## (F1, Mausklicks auf Reiter und Suchfeld, Tippen mit unicode, Pfeile, Esc). Danach weiterspielen: 1 s Laufen muss wieder > 3 m bringen.
## Renders 260_hilfe_steuerung / _anzeigen / _meldungen / _einstellungen / _suche. Aufruf ueber tools/help_menu_check.sh.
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

func key(code: int, uni: int = 0) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code
		ev.physical_keycode = code
		ev.unicode = uni if down else 0
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func type_text(t: String) -> void:
	for ch in t:
		var code := OS.find_keycode_from_string(ch.to_upper())
		key(code, ch.unicode_at(0))
		await process_frame

func click(c: Control) -> void:
	var pos := c.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = pos
		ev.global_position = pos
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame

func hold(code: int, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func walk_1s(p: PlayerController) -> float:
	var a := Vector2(p.position.x, p.position.z)
	hold(KEY_W, true)
	for i in 60:
		p._physics_process(1.0 / 60.0)
	hold(KEY_W, false)
	return Vector2(p.position.x, p.position.z).distance_to(a)

## sichtbare Seite (Index) oder -1
func page(cs: Node) -> int:
	var pages: Node = cs.find_child("Pages", true, false)
	if pages == null:
		return -1
	for i in pages.get_child_count():
		if (pages.get_child(i) as Control).visible:
			return i
	return -1

## helle Kappen-Pixel (Farbe der Tastenkappe 0,86/0,84/0,78) im Bild
func cap_pixels(img: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.8 and c.g > 0.78 and c.b > 0.7 and c.r - c.b < 0.15:
				n += 1
	return n

func rows_visible(cs: Node, nm: String) -> Array[Control]:
	var out: Array[Control] = []
	var kind: String = {"KeyRow": "key", "ScreenRow": "screen", "MsgRow": "msg"}[nm]
	for n in cs.find_children("*", "HBoxContainer", true, false):
		if n.get_meta("help_row", "") == kind and (n as Control).visible:
			out.append(n)
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	var cfg := PlayerSettings.path()
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	PlayerSettings.reload()
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	var p: PlayerController = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	var sp: Vector2 = w.terrain.find_spawn()
	p.place_at(sp.x, sp.y)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var cs: Node = w.cheat   # untypisiert: die Gegenprobe am alten Stand muss parsen und dann rot werden
	var vp := root.get_visible_rect().size

	key(KEY_F1)
	await frames(3)
	check("F1 oeffnet das Menue", cs.is_open, "")
	# --- Reiter ---
	var tabs: Node = cs.find_child("Tabs", true, false)
	var n_tabs := tabs.get_child_count() if tabs != null else 0
	check("vier Reiter (Steuerung, Anzeigen, Meldungen, Einstellungen), Start auf Steuerung", n_tabs == 4 and page(cs) == 0, "%d Reiter, Seite %d" % [n_tabs, page(cs)])
	if n_tabs != 4:
		print("ZUSAMMENFASSUNG ", fails + 1, " Fehler (alter Stand: keine Reiter)")
		quit(1)
		return
	var img_keys := await shot()
	img_keys.save_png("res://renders/260_hilfe_steuerung.png")
	var shown := []
	for i in [1, 2, 3]:
		await click(tabs.get_child(i))
		await frames(2)
		shown.append(page(cs))
		var img := await shot()
		img.save_png("res://renders/260_hilfe_%s.png" % ["", "anzeigen", "meldungen", "einstellungen"][i])
	check("Mausklick auf Reiter 2, 3, 4 zeigt genau diese Seite", shown == [1, 2, 3], str(shown))
	key(KEY_RIGHT)
	await frames(1)
	var after_right := page(cs)
	key(KEY_LEFT)
	await frames(1)
	check("Pfeil rechts nach dem letzten Reiter springt zum ersten, Pfeil links zurueck", after_right == 0 and page(cs) == 3, "%d, %d" % [after_right, page(cs)])
	await click(tabs.get_child(0))
	await frames(2)
	# --- Tastenkappen ---
	var key_rows := rows_visible(cs, "KeyRow")
	var no_cap := 0
	for r in key_rows:
		if r.find_children("Cap", "PanelContainer", true, false).is_empty():
			no_cap += 1
	check("jede der %d Steuerungszeilen hat mindestens eine Tastenkappe" % CheatSheet.KEYS.size(), key_rows.size() == CheatSheet.KEYS.size() and no_cap == 0, "%d Zeilen, %d ohne Kappe" % [key_rows.size(), no_cap])
	var mouse_caps := 0
	for n in cs.find_children("*", "Control", true, false):
		if str(n.get("kind")).begins_with("mouse_"):
			mouse_caps += 1
	check("Maustasten als gezeichnete Maus (links, rechts, Rad)", mouse_caps >= 3, "%d" % mouse_caps)
	var first_cap: Control = key_rows[0].find_child("Caps", true, false)
	var cap_rect := Rect2i(first_cap.get_global_rect().position, Vector2i(int(first_cap.size.x), int(vp.y) - int(first_cap.get_global_rect().position.y) - 40))
	var cp := cap_pixels(img_keys, cap_rect)
	print("METRIC kappen-pixel in der Kappenspalte: %d" % cp)
	check("Tastenkappen im Bild (helle Kappenpixel in der Kappenspalte)", cp > 400, "%d" % cp)
	# --- Layout: keine Zeile ragt aus dem Fenster, kein Text unter den Kappen ---
	var panel: Control = cs.find_child("Panel", true, false)
	var prect := panel.get_global_rect()
	var out_of := 0
	var overlap := 0
	for pg in 4:
		await click(tabs.get_child(pg))
		await frames(2)
		for l in cs.find_children("*", "Label", true, false):
			var lc := l as Control
			if lc.is_visible_in_tree() and lc.get_global_rect().end.x > prect.end.x + 0.5:
				out_of += 1
		for r in rows_visible(cs, "KeyRow") + rows_visible(cs, "MsgRow"):
			if r.is_visible_in_tree() and r.get_child(0).get_global_rect().intersects(r.get_child(1).get_global_rect()):
				overlap += 1
	check("Layout: auf allen vier Seiten ragt kein Text rechts aus dem Fenster, Kappen/Muster ueberlappen den Text nicht", out_of == 0 and overlap == 0, "%d / %d" % [out_of, overlap])
	await click(tabs.get_child(0))
	await frames(2)
	# --- Suche ---
	var search: LineEdit = cs.find_child("Search", true, false)
	var total := [rows_visible(cs, "KeyRow").size(), rows_visible(cs, "ScreenRow").size(), rows_visible(cs, "MsgRow").size()]
	await click(search)
	w.builder.active = false
	await type_text("boot")
	await frames(2)
	var hits := [cs.hit_count(0), cs.hit_count(1), cs.hit_count(2)]
	var bad := 0
	for nm in ["KeyRow", "ScreenRow", "MsgRow"]:
		for r in rows_visible(cs, nm):
			var txt := ""
			for l in r.find_children("*", "Label", true, false):
				txt += (l as Label).text.to_lower() + " "
			if not txt.contains("boot"):
				bad += 1
	print("METRIC suche 'boot': Feld '%s', Treffer Steuerung %d / Anzeigen %d / Meldungen %d (vorher %s)" % [search.text, hits[0], hits[1], hits[2], str(total)])
	check("Tippen ins Suchfeld (auch B): Feld enthaelt 'boot', Baumodus bleibt aus", search.text == "boot" and not w.builder.active, "'%s', Baumodus %s" % [search.text, str(w.builder.active)])
	check("Suche 'boot' filtert: weniger Zeilen als vorher, jede sichtbare Zeile enthaelt das Wort", hits[0] > 0 and hits[2] > 0 and hits[0] < total[0] and hits[2] < total[2] and bad == 0, "%s von %s, %d ohne Wort" % [str(hits), str(total), bad])
	var tab_txt: String = (tabs.get_child(2) as Button).text
	check("Reiter nennt die Trefferzahl", tab_txt.ends_with(str(hits[2])), "'%s'" % tab_txt)
	var img_s := await shot()
	img_s.save_png("res://renders/260_hilfe_suche.png")
	# Grenzfall 1: zwei Woerter (beide muessen vorkommen) - nicht aus der Umsetzung abgeleitet: 'pony' allein trifft mehr als 'pony flachs'
	search.text = ""
	await type_text("pony")
	var h_pony: int = cs.hit_count(0) + cs.hit_count(1) + cs.hit_count(2)
	await type_text(" flachs")
	var h_both: int = cs.hit_count(0) + cs.hit_count(1) + cs.hit_count(2)
	check("Grenzfall: 'pony flachs' trifft nur Zeilen mit beiden Woertern (weniger als 'pony', mehr als 0)", h_both > 0 and h_both < h_pony, "pony %d, pony flachs %d" % [h_pony, h_both])
	# Grenzfall 2: kein Treffer
	search.text = ""
	await type_text("xyzq")
	var empty: Node = cs._pages[page(cs)].find_child("Empty", true, false)
	check("Grenzfall: kein Treffer: 0 Zeilen, Hinweis 'Nichts gefunden' steht", cs.hit_count(0) + cs.hit_count(1) + cs.hit_count(2) == 0 and empty != null and (empty as Label).visible, "")
	# Esc: erst leeren, dann schliessen
	key(KEY_ESCAPE)
	await frames(1)
	var cleared: bool = search.text == "" and cs.is_open
	var back := [cs.hit_count(0), cs.hit_count(1), cs.hit_count(2)]
	check("Esc im Suchfeld leert erst das Feld (Menue bleibt offen); Gegenprobe: alle Zeilen wieder da", cleared and back == total, "%s gegen %s" % [str(back), str(total)])
	key(KEY_ESCAPE)
	await frames(1)
	check("zweites Esc schliesst das Menue", not cs.is_open and not Modals.any_open(), "")
	# weiterspielen: Fokus liegt nicht mehr im Feld, Bewegung geht
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	p.place_at(sp.x, sp.y)
	var d := walk_1s(p)
	key(KEY_B)
	await frames(1)
	check("nach dem Schliessen weiterspielen: 1 s Laufen > 3 m, B schaltet den Baumodus", d > 3.0 and w.builder.active, "%.2f m, Baumodus %s" % [d, str(w.builder.active)])
	w.builder.active = false
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
