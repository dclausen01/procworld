extends SceneTree

## T364: Bauleiste (Hotbar) mit V in JEDEM Modus aus- und einblenden. Aufruf ueber tools/hud_toggle_check.sh: Phase "eins" (Bedienung,
## endet mit ausgeblendeter Leiste), Phase "zwei" (neuer Prozess, gleiche Spieler-Datei = Neustart). Alle Eingaben ueber Input.parse_input_event.
## "Weg" heisst beides: keiner der 9 Knoepfe sichtbar UND im Bild unten 0 Pixel Leiste (Vergleich gegen dasselbe Bild mit ausgeblendeter Leiste).
var fails := 0
var w
var hotbar_rect := Rect2i()
var faints := 0
var start_hidden := false   ## Zustand der Oberflaeche direkt nach dem Laden, bevor setup() das Rechteck vermisst

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func send(ev: InputEvent) -> void:
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func key(code: Key, unicode: int = 0) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.unicode = unicode
	ev.pressed = true
	send(ev)
	var up: InputEventKey = ev.duplicate()
	up.pressed = false
	send(up)
	await frames(3)

func type_text(t: String) -> void:
	for ch in t:
		await key(OS.find_keycode_from_string(ch.to_upper()), ch.unicode_at(0))

func mouse(button: MouseButton, pos := Vector2(640, 360)) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = pos
	ev.global_position = pos
	send(ev)
	var up: InputEventMouseButton = ev.duplicate()
	up.pressed = false
	send(up)
	await frames(3)

func buttons_visible() -> int:
	var n := 0
	for b: Button in w.ui._slot_buttons:
		if b.is_visible_in_tree():
			n += 1
	return n

func rect_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(hotbar_rect.position.y, hotbar_rect.end.y - 6):
		for x in range(hotbar_rect.position.x, hotbar_rect.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

func shot() -> Image:
	await frames(2)
	return root.get_viewport().get_texture().get_image()

## Sichtbare Pixel der Leiste (ohne die unteren 6 Zeilen, dort liegt die schmale Zeile des Baumodus). Erst messen, wenn das Bild dort ruhig ist
## (sonst zaehlt Bewegung in der Szene mit); -1 = wurde nicht ruhig.
func bar_pixels() -> int:
	var now := await shot()
	var until := Time.get_ticks_msec() + 20000
	while true:
		var again := await shot()
		var still := rect_diff(now, again) == 0
		now = again
		if still:
			break
		if Time.get_ticks_msec() > until:
			return -1
	w.ui._hotbar.modulate.a = 0.0
	var ref := await shot()
	w.ui._hotbar.modulate.a = 1.0
	await frames(2)
	return rect_diff(now, ref)

func gone(what: String) -> void:
	var px := await bar_pixels()
	check(what + ": Leiste weg (0 Knoepfe, 0 Pixel)", buttons_visible() == 0 and px == 0, "%d Knoepfe, %d px" % [buttons_visible(), px])

func shown(what: String) -> void:
	var px := await bar_pixels()
	check(what + ": Leiste da (9 Knoepfe, >= 500 Pixel)", buttons_visible() == 9 and px >= 500, "%d Knoepfe, %d px" % [buttons_visible(), px])

func file_says(on: bool) -> bool:
	return FileAccess.get_file_as_string(PlayerSettings.path()).contains("\"build_list_hidden\": %s" % str(on))

func line_visible() -> bool:
	var l = w.ui.get("_build_line")
	return l != null and l.is_visible_in_tree()

## Ebenster Platz (7x7 Punkte auf 12 m) im Umkreis von 160 m, mindestens 2 m ueber Wasser (wie build_menu_toggle_check).
func flat_site(near: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3(near.x, 0, near.y)
	var bs := 1e9
	for dx in range(-160, 161, 8):
		for dz in range(-160, 161, 8):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 7:
				for k in 7:
					var h := f.height_at(c.x - 6.0 + i * 2.0, c.y - 6.0 + k * 2.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, (lo + hi) * 0.5, c.y)
	return best

func look_down() -> void:
	w.player.pitch = -0.6
	w.player.camera.rotation.x = -0.6

func setup() -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.finds.visible = false
	for n in [w.creatures, w.ponies, w.wildlife]:
		if n != null:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	var site := flat_site(w.terrain.find_spawn())
	w.player.place_at(site.x, site.z)
	look_down()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	w.builder.force_captured = true   # xvfb haelt den Mausfang nicht zuverlaessig
	for m in [&"wood", &"fiber", &"stone"]:
		w.inventory.add(m, 60)
	await frames(10)
	start_hidden = w.ui.list_hidden
	if start_hidden:   # Phase zwei: Rechteck mit sichtbarer Leiste vermessen (ohne die Spieler-Datei anzufassen), dann zurueck
		w.ui.list_hidden = false
	await frames(4)
	hotbar_rect = Rect2i(w.ui._hotbar.get_global_rect())
	w.ui.list_hidden = start_hidden
	await frames(4)
	check("Messrechteck der Leiste plausibel (sonst waeren '0 Pixel' wertlos)", hotbar_rect.size.x > 500 and hotbar_rect.size.y >= 90, str(hotbar_rect))
	return true

func place_click() -> Dictionary:
	var before := {}
	for p in w.builder.pieces:
		before[p["uid"]] = true
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(2)
	for p in w.builder.pieces:
		if not before.has(p["uid"]):
			return p
	return {}

func slot_id(i: int) -> StringName:
	return GameUi.slot_recipe(i)["id"]

func phase_one() -> void:
	check("Ausgangslage: Einstellung aus, kein Baumodus", not PlayerSettings.get_bool("build_list_hidden") and not w.builder.active)
	await shown("Start")
	# ---------------- normaler Modus
	await key(KEY_V)
	await gone("V im normalen Modus")
	check("V schaltet nicht in den Baumodus, unten steht auch keine Bauzeile", not w.builder.active and not line_visible())
	check("V sagt, wie man die Leiste zurueckholt", "V holt sie zurueck" in str(w.ui._flash), "'%s'" % w.ui._flash)
	check("Spieler-Datei merkt es sofort", file_says(true))
	# ---------------- bauen mit ausgeblendeter Leiste
	await key(KEY_1)
	var p1 := await place_click()
	check("Taste 1 aus dem normalen Modus: Baumodus an, Modul gesetzt", w.builder.active and not p1.is_empty() and p1["id"] == slot_id(0), str(p1.get("id", "nichts")))
	await gone("nach dem Bauen")
	w.player.yaw += 0.9
	await frames(3)
	await key(KEY_2)
	var p2 := await place_click()
	check("Taste 2: zweites Modul gesetzt", not p2.is_empty() and p2["id"] == slot_id(1), str(p2.get("id", "nichts")))
	await mouse(MOUSE_BUTTON_WHEEL_DOWN)
	check("Mausrad waehlt bei ausgeblendeter Leiste weiter", w.builder.selected == slot_id(2), str(w.builder.selected))
	await key(KEY_B)
	check("B: Baumodus aus", not w.builder.active)
	await gone("Baumodus verlassen (kein Zurueckspringen)")
	await key(KEY_B)
	check("B: Baumodus wieder an, Zeile unten nennt die Wahl", w.builder.active and line_visible())
	await gone("Baumodus erneut betreten")
	# ---------------- V im Baumodus (T245)
	await key(KEY_V)
	await shown("V im Baumodus holt die Leiste")
	await key(KEY_V)
	await gone("V im Baumodus blendet aus")
	w.player.yaw += 0.9
	await frames(3)
	await key(KEY_1)
	var p3 := await place_click()
	check("V im Baumodus: Baumodus bleibt, Setzen geht", w.builder.active and not p3.is_empty(), str(p3.get("id", "nichts")))
	await key(KEY_B)
	# ---------------- Inventar
	await key(KEY_TAB)
	check("Tab oeffnet das Inventar", w.ui.panel_open)
	await key(KEY_V)
	check("V bei offenem Inventar aendert nichts", w.ui.panel_open and w.ui.list_hidden)
	await key(KEY_TAB)
	check("Tab schliesst es", not w.ui.panel_open)
	await gone("Inventar auf und zu")
	await key(KEY_TAB)
	await key(KEY_ESCAPE)
	await gone("Inventar auf, mit Esc zu")
	await key(KEY_TAB)
	await key(KEY_ENTER)   # Rezept aus dem Panel waehlen = Bauen oeffnen
	check("Rezeptwahl im Inventar oeffnet den Baumodus", w.builder.active and not w.ui.panel_open)
	await gone("nach der Rezeptwahl")
	await key(KEY_B)
	check("Spieler-Datei unveraendert", file_says(true))
	# ---------------- Tod und Wiederbeleben
	w.vitals.fainted.connect(func(): faints += 1)
	var before: Vector3 = w.player.global_position
	w.vitals.invuln = 0.0
	w.vitals.damage(w.vitals.max_quarters())
	var until := Time.get_ticks_msec() + 4000
	while Time.get_ticks_msec() < until:
		await process_frame
	check("Tod und Wiederbeleben", faints == 1 and w.vitals.quarters > 0, "ohnmaechtig %d mal, %d Viertel, %.0f m versetzt" % [faints, w.vitals.quarters, before.distance_to(w.player.global_position)])
	var site := flat_site(w.terrain.find_spawn())   # zurueck an den ruhigen Bauplatz
	w.player.place_at(site.x, site.z)
	look_down()
	await frames(10)
	await gone("nach dem Wiederbeleben")
	# ---------------- F1
	await key(KEY_F1)
	var cs: Node = w.cheat
	check("F1 oeffnet die Hilfe", cs.is_open)
	var search: LineEdit = cs.find_child("Search", true, false)
	var pos := search.get_global_rect().get_center()
	await mouse(MOUSE_BUTTON_LEFT, pos)
	await type_text("v")
	check("v im Suchfeld tippen schaltet die Leiste nicht um", search.text == "v" and w.ui.list_hidden, "Feld '%s'" % search.text)
	search.text = ""
	await type_text("bauleiste ausblenden")
	var found := ""
	var cap_v := false
	for r in cs.find_children("*", "HBoxContainer", true, false):
		if r.get_meta("help_row", "") != "key" or not (r as Control).is_visible_in_tree():
			continue
		var texts := []
		for l in r.find_children("*", "Label", true, false):
			texts.append((l as Label).text)
		for t: String in texts:
			if t.contains("Bauleiste ausblenden"):
				found = t
				cap_v = texts.has("V")
	check("F1-Eintrag 'Bauleiste ausblenden' mit Tastenkappe V", found != "" and cap_v, "'%s'" % found.left(60))
	await key(KEY_ESCAPE)
	await key(KEY_ESCAPE)
	check("Hilfe wieder zu", not cs.is_open and not Modals.any_open())
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await gone("nach der Hilfe")
	# ---------------- zurueckholen, dann ausgeblendet beenden
	await key(KEY_V)
	await shown("V erneut im normalen Modus")
	check("Spieler-Datei: wieder an", file_says(false))
	await key(KEY_V)
	await gone("Ende Phase eins")

func phase_two() -> void:
	check("Neustart: Einstellung gelesen", PlayerSettings.get_bool("build_list_hidden") and start_hidden)
	await gone("Neustart, normaler Modus")
	await key(KEY_B)
	check("B nach Neustart: Baumodus mit Zeile", w.builder.active and line_visible())
	await gone("Neustart, Baumodus")
	await key(KEY_B)
	await key(KEY_V)
	await shown("V nach Neustart")
	check("Spieler-Datei: an", file_says(false))

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	PlayerSettings.reload()
	if not await setup():
		return
	if "--zwei" in OS.get_cmdline_user_args():
		await phase_two()
	else:
		await phase_one()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
