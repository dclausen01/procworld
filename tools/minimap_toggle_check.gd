extends SceneTree

## T440: Minikarte (HUD oben rechts) mit Shift+V aus- und einblenden. Aufruf ueber tools/minimap_toggle_check.sh in drei Prozessen mit derselben
## Spieler-Datei: "eins" (Bedienung, endet ausgeblendet), "zwei" (Neustart: bleibt aus, Shift+V holt sie zurueck), "menue" (Startbildschirm: Shift+V ohne Wirkung).
## Alle Eingaben ueber Input.parse_input_event. Pixelprobe: Bild der HUD-Ecke gegen dasselbe Bild mit unsichtbarer Minikarte (modulate.a = 0);
## "weg" = 0 Pixel Unterschied, "da" = mindestens 5000 Pixel.
var fails := 0
var w
var rect := Rect2i()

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

func key(code: Key, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.shift_pressed = shift
	ev.pressed = true
	send(ev)
	var up: InputEventKey = ev.duplicate()
	up.pressed = false
	send(up)
	await frames(4)

func shot() -> Image:
	await frames(2)
	return root.get_viewport().get_texture().get_image()

func rect_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

## Pixel, die die Minikarte im Bild beitraegt (Bild mit gegen Bild ohne), erst messen, wenn das Bild ruhig ist.
func mm_pixels() -> int:
	var now := await shot()
	var until := Time.get_ticks_msec() + 20000
	while Time.get_ticks_msec() < until:
		var again := await shot()
		var still := rect_diff(now, again) == 0
		now = again
		if still:
			break
	w.minimap.modulate.a = 0.0
	var ref := await shot()
	w.minimap.modulate.a = 1.0
	await frames(2)
	return rect_diff(now, ref)

func gone(what: String) -> void:
	var px := await mm_pixels()
	check(what + ": Minikarte weg (unsichtbar, 0 Pixel)", not w.minimap.visible and px == 0, "visible=%s, %d px" % [w.minimap.visible, px])

func shown(what: String) -> void:
	var px := await mm_pixels()
	check(what + ": Minikarte da (sichtbar, >= 5000 Pixel)", w.minimap.visible and px >= 5000, "visible=%s, %d px" % [w.minimap.visible, px])

func file_has(on: bool) -> bool:
	return FileAccess.get_file_as_string(PlayerSettings.path()).contains("\"minimap\": %s" % str(on))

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
	var site: Vector3 = flat_site(w.terrain.find_spawn())
	w.player.place_at(site.x, site.z)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	w.builder.force_captured = true
	await frames(12)
	# Messrechteck: die Minikarte so, wie sie bei "an" liegt (Phase zwei startet ausgeblendet: kurz einblenden, ohne die Datei anzufassen)
	var was: bool = w.minimap.visible
	w.minimap.visible = true
	await frames(3)
	rect = Rect2i(w.minimap.get_global_rect())
	w.minimap.visible = was
	await frames(3)
	check("Messrechteck der Minikarte plausibel (sonst waeren '0 Pixel' wertlos)", rect.size.x >= 150 and rect.size.y >= 150 and rect.end.x <= 1280 and rect.end.y <= 720, str(rect))
	return true

func count_known() -> int:
	var n := 0
	for c in w.explore_map.cells:
		if c != 0:
			n += 1
	return n

## Eine feste Folge von Punkten aufdecken (wie beim Laufen: Spieler an den Punkt, ein paar Bilder), danach die Zellen als Zahl.
func reveal_route(from: Vector3) -> int:
	w.explore_map.cells.fill(0)
	for i in 6:
		w.player.place_at(from.x + 9.0 * i, from.z + 4.0 * i)
		await frames(3)
	return count_known()

func walk(sec: float) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_W
	ev.keycode = KEY_W
	ev.pressed = true
	send(ev)
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0) or n < int(sec * 30):
		await physics_frame
		n += 1
	var up: InputEventKey = ev.duplicate()
	up.pressed = false
	send(up)
	await frames(3)

func phase_one() -> void:
	check("Ausgangslage: Einstellung an (Vorgabe), Datei ohne 'minimap: false'", PlayerSettings.get_bool("minimap") and not file_has(false))
	await shown("Start")
	# V allein: nur die Bauliste
	var list_before: bool = w.ui.list_hidden
	await key(KEY_V)
	check("V allein: Bauliste schaltet um", w.ui.list_hidden != list_before, "list_hidden %s -> %s" % [list_before, w.ui.list_hidden])
	await shown("V allein laesst die Minikarte")
	check("V allein schreibt nichts in 'minimap'", not file_has(false) and PlayerSettings.get_bool("minimap"))
	await key(KEY_V)
	check("V nochmal: Bauliste zurueck", w.ui.list_hidden == list_before)
	# Shift+V aus, genau eine Meldung
	w.ui._flash = ""
	w.ui._flash_t = 0.0
	await key(KEY_V, true)
	var msg: String = w.ui._flash
	check("Shift+V: Meldung mit 'Shift+V' beim Ausblenden", "Shift+V" in msg and "Minikarte" in msg and w.ui._flash_t > 0.0, "'%s' (%.1f s)" % [msg, w.ui._flash_t])
	check("Shift+V beruehrt die Bauliste nicht", w.ui.list_hidden == list_before)
	await gone("Shift+V")
	check("Spieler-Datei merkt es sofort: \"minimap\": false", file_has(false))
	w.ui._flash = ""
	w.ui._flash_t = 0.0
	# Grenzfall: Aufdecken laeuft bei ausgeblendeter Minikarte weiter (Laufen mit W, 3 s)
	var k0: int = count_known()
	var p0: Vector3 = w.player.global_position
	await walk(3.0)
	var moved: float = p0.distance_to(w.player.global_position)
	var k1: int = count_known()
	check("Aufdecken laeuft bei ausgeblendeter Minikarte weiter (Laufen)", moved > 3.0 and k1 > k0, "%.1f m gelaufen, %d -> %d Zellen" % [moved, k0, k1])
	await gone("nach dem Laufen")
	# Gegenprobe: gleiche Route mit und ohne Minikarte -> gleiche Zellen
	var site: Vector3 = flat_site(w.terrain.find_spawn())
	var off_cells: int = await reveal_route(site)
	var off_map := PackedByteArray(w.explore_map.cells)
	# grosse Karte (M) bei ausgeblendeter Minikarte: Bild
	await key(KEY_M)
	check("M oeffnet die grosse Karte bei ausgeblendeter Minikarte", w.map_view.is_open)
	await frames(6)
	var map_off: Image = w.map_view._tex.texture.get_image()
	var shot_off: Image = await shot()
	await key(KEY_M)
	check("M schliesst sie wieder, Minikarte bleibt weg", not w.map_view.is_open and not w.minimap.visible)
	w.ui._flash = ""
	w.ui._flash_t = 0.0
	await key(KEY_V, true)
	await shown("Shift+V zurueck")
	check("Einblenden: keine Meldung", w.ui._flash == "" and w.ui._flash_t <= 0.0, "'%s'" % w.ui._flash)
	check("Spieler-Datei: \"minimap\": true", file_has(true))
	var on_cells: int = await reveal_route(site)
	var diffc := 0
	var first := -1
	for i in off_map.size():
		if off_map[i] != w.explore_map.cells[i]:
			diffc += 1
			if first < 0:
				first = i
	print("INFO Zellen verschieden: %d, erste %d (x %d, z %d)" % [diffc, first, first % ExploreMap.N, first / ExploreMap.N])
	check("Reveal-Zellen mit/ohne Minikarte gleich (gleiche Route)", on_cells == off_cells and PackedByteArray(w.explore_map.cells) == off_map and off_cells > 50, "ohne %d, mit %d Zellen" % [off_cells, on_cells])
	await key(KEY_M)
	await frames(6)
	var map_on: Image = w.map_view._tex.texture.get_image()
	var shot_on: Image = await shot()
	await key(KEY_M)
	var dm := 0
	for y in map_off.get_height():
		for x in map_off.get_width():
			if map_off.get_pixel(x, y) != map_on.get_pixel(x, y):
				dm += 1
	check("grosse Karte zeigt mit und ohne Minikarte dasselbe (Kartenbild, 0 Pixel Unterschied)", map_off.get_size() == map_on.get_size() and dm == 0 and map_off.get_width() >= 256, "%d px von %dx%d" % [dm, map_off.get_width(), map_off.get_height()])
	# Bildschirm: die Minikarte ist bei offener Karte ohnehin weg, die Ecke sieht in beiden Faellen gleich aus
	rect = Rect2i(w.minimap.get_global_rect())
	check("bei offener grosser Karte ist die HUD-Ecke in beiden Faellen gleich (Bild)", rect_diff(shot_off, shot_on) < 500, "%d px" % rect_diff(shot_off, shot_on))
	# zum Schluss ausgeblendet beenden
	rect = Rect2i(w.minimap.get_global_rect())
	await key(KEY_V, true)
	await gone("Ende Phase eins")
	check("Spieler-Datei: \"minimap\": false (fuer den Neustart)", file_has(false))

func phase_two() -> void:
	check("Neustart: Einstellung gelesen (aus)", not PlayerSettings.get_bool("minimap") and file_has(false))
	await gone("Neustart")
	await key(KEY_V, true)
	await shown("Shift+V nach Neustart")
	check("Spieler-Datei: \"minimap\": true", file_has(true))

func phase_menu() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	var until := Time.get_ticks_msec() + 30000
	while w.get("start_screen") == null and Time.get_ticks_msec() < until:
		await process_frame
	await frames(6)
	check("Startbildschirm steht, noch kein Spieler", w.start_screen != null and w.player == null)
	await key(KEY_V, true)
	await frames(6)
	check("Shift+V im Startbildschirm: keine Wirkung (Einstellung unveraendert, Datei ohne 'minimap')", PlayerSettings.get_bool("minimap") and not file_has(false) and not file_has(true) and w.start_screen != null)

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	PlayerSettings.reload()
	var args := OS.get_cmdline_user_args()
	if "--menue" in args:
		await phase_menu()
	elif not await setup():
		return
	elif "--zwei" in args:
		await phase_two()
	else:
		await phase_one()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
