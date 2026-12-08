extends SceneTree

## T245: Bauliste (Hotbar) im Baumodus mit V aus- und einblenden, Baumodus bleibt; Wahl per 1-9 und Mausrad; Zustand ueber Neustart.
## Aufruf ueber tools/build_menu_toggle_check.sh: Phase "eins" (Bedienung, endet mit ausgeblendeter Liste), Phase "zwei" (neuer Prozess,
## gleiche Einstellungsdatei = Neustart). Alle Eingaben ueber Input.parse_input_event.
## T364: die Liste kommt nicht mehr von selbst zurueck (B, B und ausserhalb des Baumodus bleibt sie aus); nur V holt sie.
var fails := 0
var w
var hotbar_rect := Rect2i()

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

func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	send(ev)
	var up: InputEventKey = ev.duplicate()
	up.pressed = false
	send(up)
	await frames(3)

func mouse(button: MouseButton) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = true
	ev.position = Vector2(640, 360)
	send(ev)
	var up: InputEventMouseButton = ev.duplicate()
	up.pressed = false
	send(up)
	await frames(3)

func shot() -> Image:
	return root.get_viewport().get_texture().get_image()

## Pixel im Hotbar-Bereich (ohne die unteren 6 Zeilen, dort liegt die schmale Zeile), die zwischen a und b um > 0,06 abweichen.
func panel_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(hotbar_rect.position.y, hotbar_rect.end.y - 6):
		for x in range(hotbar_rect.position.x, hotbar_rect.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

## Sichtbare Listenpixel jetzt: aktuelles Bild gegen dasselbe Bild mit Hotbar und Zeile ueber modulate ausgeblendet (Spiellogik bestimmt visible).
func list_pixels() -> int:
	await frames(2)
	var now := shot()
	w.ui._hotbar.modulate.a = 0.0
	await frames(2)
	var ref := shot()
	w.ui._hotbar.modulate.a = 1.0
	await frames(2)
	return panel_diff(now, ref)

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
	var site := flat_site(w.terrain.find_spawn())   # Spawn liegt am Hang: dort trifft der Blick nach unten keinen Boden in Reichweite
	w.player.place_at(site.x, site.z)
	w.player.pitch = -0.6   # Blick schraeg auf den Boden vor den Fuessen
	w.player.camera.rotation.x = -0.6
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	w.builder.force_captured = true   # xvfb haelt den Mausfang nicht zuverlaessig
	for m in [&"wood", &"fiber", &"stone"]:
		w.inventory.add(m, 40)
	await frames(10)
	hotbar_rect = Rect2i(w.ui._hotbar.get_global_rect())
	return true

## Ueber get(), damit die Gegenprobe am alten Stand (ohne Zeile) sauber rot wird statt mit Skriptfehler abzubrechen.
func line_visible() -> bool:
	var l = w.ui.get("_build_line")
	return l != null and l.is_visible_in_tree()

func line_text() -> String:
	var l = w.ui.get("_build_line")
	return l.text if l != null else ""

## Ebenster Platz (7x7 Punkte auf 12 m) im Umkreis von 160 m, mindestens 2 m ueber Wasser (wie build_preview_check).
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

func ghost_ok() -> bool:
	return w.builder._ghost != null and is_instance_valid(w.builder._ghost) and w.builder._ghost.visible

func place_click() -> Dictionary:
	var before := {}
	for p in w.builder.pieces:
		before[p["uid"]] = true
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(2)
	for p in w.builder.pieces:   # neues Modul = neue uid (auch wenn es eine Wand ersetzt und die Anzahl gleich bleibt)
		if not before.has(p["uid"]):
			return p
	return {}

func phase_one() -> void:
	PlayerSettings.reload()
	check("Ausgangslage: Einstellung build_list_hidden aus", not PlayerSettings.get_bool("build_list_hidden"), "")
	print("METRIC t245 hotbar %s" % str(hotbar_rect))
	var off_px: int = await list_pixels()
	await key(KEY_B)
	check("B: Baumodus an", w.builder.active, "")
	var on_px: int = await list_pixels()
	print("METRIC t245 liste ausserhalb Baumodus %d px, im Baumodus %d px" % [off_px, on_px])
	check("Baumodus an: Liste sichtbar (>= 500 Pixel)", on_px >= 500, "%d" % on_px)
	await key(KEY_V)
	var hid_px: int = await list_pixels()
	print("METRIC t245 nach V %d px, Baumodus %s, Geist %s, Zeile '%s'" % [hid_px, w.builder.active, ghost_ok(), line_text()])
	check("V: Liste 0 Pixel im Panelbereich", hid_px == 0, "%d" % hid_px)
	check("V: Baumodus weiter aktiv, Geist vorhanden", w.builder.active and ghost_ok(), "aktiv %s, Geist %s" % [w.builder.active, ghost_ok()])
	check("V: schmale Zeile mit Modul und 'V: Liste' sichtbar", line_visible() and "V: Liste" in line_text() and Recipes.find(w.builder.selected)["name"] in line_text(), line_text())
	var p1 := await place_click()
	check("V aus: Linksklick setzt ein Modul (%s)" % w.builder.selected, not p1.is_empty() and p1["id"] == w.builder.selected, str(p1.get("id", "nichts")))
	# Taste 3 bei ausgeblendeter Liste
	var r3: Dictionary = GameUi.slot_recipe(2)
	w.player.yaw += 0.9   # anderer Fleck, damit nichts im Weg steht
	await frames(3)
	# Der Tuer-Rahmen (Platz 3) ersetzt eine Wand (data/recipes.gd:46 replaces wall): erst mit Taste 2 eine Wand stellen
	await key(KEY_2)
	var p2 := await place_click()
	print("METRIC t245 Taste 2 -> %s gesetzt (Meldung '%s')" % [p2.get("id", "nichts"), w.builder.message])
	check("Taste 2 bei ausgeblendeter Liste: Wand gesetzt", not p2.is_empty() and p2["id"] == GameUi.slot_recipe(1)["id"], str(p2.get("id", "nichts")))
	await key(KEY_3)
	check("Taste 3: drittes Modul gewaehlt, Name in der Zeile", w.builder.selected == r3["id"] and r3["name"] in line_text(), "%s / '%s'" % [w.builder.selected, line_text()])
	var p3 := await place_click()
	print("METRIC t245 Taste 3 -> %s, gesetzt %s (Meldung '%s')" % [r3["id"], p3.get("id", "nichts"), w.builder.message])
	check("Linksklick setzt genau das dritte Modul (%s)" % r3["id"], not p3.is_empty() and p3["id"] == r3["id"], str(p3.get("id", "nichts")))
	check("Liste weiter aus (0 Pixel)", await list_pixels() == 0, "")
	# Mausrad: vor ab 3, zurueck ueber den Anfang (gesperrte Plaetze 7-9 werden uebersprungen)
	await mouse(MOUSE_BUTTON_WHEEL_DOWN)
	var after_down: StringName = w.builder.selected
	await key(KEY_1)
	await mouse(MOUSE_BUTTON_WHEEL_UP)
	var after_wrap: StringName = w.builder.selected
	var last_free := &""
	for i in GameUi.SLOTS:
		var r := GameUi.slot_recipe(i)
		if not r.is_empty() and not GameUi.is_locked(r, w.ui._ctx()):
			last_free = r["id"]
	print("METRIC t245 Mausrad: ab 3 vor -> %s, ab 1 zurueck -> %s (letzter freier Platz %s)" % [after_down, after_wrap, last_free])
	check("Mausrad vor: von Platz 3 auf Platz 4 (%s)" % GameUi.slot_recipe(3)["id"], after_down == GameUi.slot_recipe(3)["id"], str(after_down))
	check("Mausrad zurueck ab Platz 1: letzter freier Platz, kein gesperrter", after_wrap == last_free and last_free != &"", str(after_wrap))
	# B, B: bleibt aus (T364), die Zeile unten zeigt den Baumodus
	await key(KEY_B)
	check("B: Baumodus aus", not w.builder.active, "")
	await key(KEY_B)
	var bb_px: int = await list_pixels()
	print("METRIC t245 nach B, B: %d px" % bb_px)
	check("B und erneut B: Liste bleibt aus, Zeile sichtbar (T364)", w.builder.active and bb_px == 0 and line_visible(), "%d" % bb_px)
	await key(KEY_V)
	check("V: Liste wieder da (>= 500 Pixel)", await list_pixels() >= 500, "")
	await key(KEY_V)   # so beenden: Baumodus an, Liste aus
	check("Ende Phase 1: Liste aus, Einstellung geschrieben", await list_pixels() == 0 and PlayerSettings.get_bool("build_list_hidden"), "")

func phase_two() -> void:
	PlayerSettings.reload()
	check("Neustart: Einstellung build_list_hidden gelesen", w.ui.get("list_hidden") == true, "")
	var off_px: int = await list_pixels()
	await key(KEY_B)
	var on_px: int = await list_pixels()
	print("METRIC t245 nach Neustart: ausserhalb Baumodus %d px, nach B %d px, Zeile '%s'" % [off_px, on_px, line_text()])
	check("Neustart: wie vor dem Beenden - B zeigt den Baumodus mit ausgeblendeter Liste (0 Pixel)", w.builder.active and on_px == 0 and line_visible(), "%d" % on_px)
	check("Neustart: auch ausserhalb des Baumodus ausgeblendet (T364)", off_px == 0, "%d" % off_px)

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	await process_frame
	if not await setup():
		return
	if "--zwei" in OS.get_cmdline_user_args():
		await phase_two()
	else:
		await phase_one()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
