extends SceneTree

## T71: Karte (M) und Kompass in der echten Szene. Ohne Verwitterte Karte oeffnet M nichts; mit ihr zeigt das Bild die aufgedeckten Bereiche
## aus der Hoehenkarte, Marker fuer entdeckte POIs, Bauten und die eigene Position. Schreibt renders/54_map.png und 54_compass.png.
## Aufruf ueber tools/map_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(3)

## Schwerpunkt der roten Pixel (Spielerpunkt) im Bild, (-1, -1) wenn keiner.
func red_center(img: Image) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	for y in range(0, img.get_height()):
		for x in range(0, img.get_width()):
			var c := img.get_pixel(x, y)
			if c.r > 0.9 and c.g < 0.25 and c.b < 0.25:
				sum += Vector2(x, y)
				n += 1
	return sum / float(n) if n > 0 else Vector2(-1, -1)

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
	var player: PlayerController = w.player
	var pois: Pois = w.pois
	var sp: Vector2 = w.terrain.find_spawn()
	player.place_at(sp.x, sp.y)
	await key(KEY_M)
	check("T415 ohne Verwitterte Karte oeffnet M die Karte (Aufdecken durch Laufen)", w.map_view.is_open and w.compass.visible, "offen %s, Kompass %s" % [w.map_view.is_open, w.compass.visible])
	await key(KEY_M)   # T415: die ohne Fund geoeffnete Karte wieder zu
	for site in w.ruins.all_sites():   # Verwitterte Karte (Turm, data/funde.gd:12); landmarks[1] ist inzwischen das Plateau
		if site.get("kind", &"") == &"tower" and site.has("relic"):
			pois.try_loot(site["relic"])
			break
	check("T71 Verwitterte Karte im Besitz", w.has_map(), str(pois.funde.keys()))
	w.minimap.visible = false   # T415: die Minikarte ist ab Start sichtbar (Prozess der Welt steht hier) - ihr roter Spielerpunkt stoert die Pixelprobe der grossen Karte
	w.karte_alles = false   # T415: die Pruefung misst das Laufen (Zellen, einzelne Marker); "alles verzeichnet" (alle POIs rot) prueft map_start_check
	w.explore_map.all_known = false
	w.explore_map.cells.fill(0)
	# Weg aufdecken: gerade Linie 500 m durch den Spawn nach Osten, dazu ein Bogen
	var x: float = sp.x - 250.0
	while x <= sp.x + 250.0:
		w.explore_map.reveal(x, sp.y + 60.0 * sin((x - sp.x) / 80.0))
		x += 5.0
	pois.discovered_ids[w.ruins.sites[0]["id"]] = true
	w.inventory.add(&"wood", 20)
	w.builder.place(&"floor", Vector3(sp.x + 6.0, w.terrain.height_at(sp.x + 6.0, sp.y), sp.y), 0)
	player.yaw = -PI * 0.5
	w.compass.set_state(player.yaw, true)
	await frames(3)
	var hud_img: Image = root.get_viewport().get_texture().get_image()
	hud_img.save_png("res://renders/54_compass.png")
	check("T71 Kompass sichtbar mit Karte", w.compass.visible, "Blick nach Osten: %s" % str(Compass.ticks(player.yaw).map(func(t): return t["label"])))
	w.finds.visible = false   # T172: Fundbanner ("Verwitterte Karte gefunden") liegt mittig ueber dem Spielerpunkt der Pixelprobe
	await key(KEY_M)
	check("T71 M oeffnet die Karte", w.map_view.is_open and w.map_view.visible, "Marker: %d" % w.map_view.marker_count)
	await frames(3)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png("res://renders/54_map.png")
	var mp: ExploreMap = w.explore_map
	var frac := float(mp.revealed_count()) / float(ExploreMap.N * ExploreMap.N)
	var lit := 0
	var dark := 0
	for y in range(0, 720, 4):
		for xx in range(0, 1280, 4):
			var c := img.get_pixel(xx, y)
			if c.r > 0.04 and absf(c.r - 0.10 * 0.4) > 0.02 and (c.b > 0.3 or c.g > 0.3):
				lit += 1
			else:
				dark += 1
	check("T71 Karte zeigt aufgedeckte Gegend (Bildanteil heller Pixel)", lit > 2500, "%d helle von %d Stichproben, %.1f %% der Zellen aufgedeckt" % [lit, lit + dark, frac * 100.0])
	check("T71 Marker: POI, Bau, Spieler", w.map_view.marker_count >= 3, "%d Marker" % w.map_view.marker_count)
	# T102: Punkt folgt live. Spieler (Physik laeuft nicht) versetzen, Karte bleibt offen: roter Punkt im Bild wandert mit
	var red0 := red_center(img)
	var before := player.global_position
	player.place_at(before.x + 60.0, before.z + 40.0)
	await frames(4)
	var img2: Image = root.get_viewport().get_texture().get_image()
	img2.save_png("res://renders/81_map_live.png")
	var red1 := red_center(img2)
	var want: Vector2 = Vector2(60.0, 40.0) * w.map_view.px_per_m()   # T172: Massstab der Ansicht
	check("T102 roter Punkt folgt dem Spieler bei offener Karte", red0.x >= 0.0 and red1.x >= 0.0 and ((red1 - red0) - want).length() < 3.0, "Bild %s -> %s (Soll Versatz %s)" % [str(red0), str(red1), str(want)])
	await key(KEY_M)
	check("T71 M schliesst die Karte", not w.map_view.is_open, "")
	quit(1 if fails > 0 else 0)
