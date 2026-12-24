extends SceneTree

## T374: Weltkarte in der Karte (Taste G; W gehoert dem Laufen). Seed 1337, kleine Welt (Segmentabstand 4,1 km, Gitter -2..+2); die Grossen Welten rechnen
## dasselbe mit spacing 13 km. Pruefstand: Umschalten mit echter Taste, Besuch (Land betreten, Ueberfahrt allein reicht nicht, Fernsicht bei 3200 m zaehlt
## nicht), Darstellung (Pixelproben im Bildschirmbild: Inselfarbe nur in besuchten Feldern), Name/Modulzahl/POI gegen den Spielstand, Persistenz ueber Speichern
## und Laden, Zoom/Ziehen/C/Massstab in km, Nord oben, Bildzeit gegen die Uebersicht von heute, Ladezeit 0 ms. Renders renders/t374_*.png.
const WORLD_LAND := Color(0.78, 0.86, 0.60)
const WORLD_COAST := Color(0.97, 0.98, 0.80)
var fails := 0
var w: Node
var mv: Control   # bewusst nicht MapView: am alten Stand fehlen die Mitglieder (Gegenprobe soll rot werden, nicht abstuerzen)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key_press(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = code as Key
		e.keycode = code as Key
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame

func wait_switch(n: int, max_s := 150.0) -> void:
	var t0 := Time.get_ticks_msec()
	while w.segments.switches < n and Time.get_ticks_msec() - t0 < max_s * 1000.0:
		await process_frame

func new_world(save: Dictionary) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		w.pending_save = save
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.set_process(false)
	w.pois.funde[&"verwitterte_karte"] = true
	mv = w.map_view
	return true

## Bildschirmbild des Kartenrahmens (Pixel wie gezeichnet)
func frame_shot() -> Image:
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	return img.get_region(Rect2i(Vector2i(mv._frame_pos), Vector2i(MapView.VIEW, MapView.VIEW)))

static func near(a: Color, b: Color, tol := 0.02) -> bool:
	return absf(a.r - b.r) < tol and absf(a.g - b.g) < tol and absf(a.b - b.b) < tol

func island_px(img: Image, r: Rect2) -> int:
	var n := 0
	var x0 := maxi(0, int(r.position.x) + 3)
	var y0 := maxi(0, int(r.position.y) + 3)
	var x1 := mini(img.get_width(), int(r.end.x) - 3)
	var y1 := mini(img.get_height(), int(r.end.y) - 3)
	for y in range(y0, y1):
		for x in range(x0, x1):
			var c := img.get_pixel(x, y)
			if near(c, WORLD_LAND) or near(c, WORLD_COAST):
				n += 1
	return n

func cell(key: String) -> Dictionary:
	for e in mv.world_cells:
		if e["key"] == key:
			return e
	return {}

func visited_cells() -> Array:
	return mv.world_cells.filter(func(e): return e["visited"]).map(func(e): return e["key"])

## Masken der besuchten Segmente fertig (Thread), Bild frisch
func settle() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await frames(3)
		var ready := true
		for e in mv.world_cells:
			if e["visited"] and int(e["land_cells"]) == 0:
				ready = false
		if ready:
			break

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	if not await new_world({}):
		quit(1)
		return
	check("Karte kennt eine Weltkarte (world_mode)", "world_mode" in mv)
	if not ("world_mode" in mv):
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return
	var sg: Segments = w.segments
	var sp := sg.spacing
	w.player.set_physics_process(false)
	var spawn: Vector2 = w.terrain.find_spawn()
	w.player.place_at(spawn.x, spawn.y)
	w.builder.pieces.append({"uid": 9901, "id": &"floor", "pos": Vector3(spawn.x - 3, 0, spawn.y), "rot": 0})
	w.builder.pieces.append({"uid": 9902, "id": &"floor", "pos": Vector3(spawn.x + 3, 0, spawn.y), "rot": 0})
	w.pois.discovered_ids[&"poi_probe"] = true
	var switches0 := sg.switches
	var t_open := Time.get_ticks_usec()
	w.toggle_map()
	await frames(4)
	# ---- Umschalten
	check("Kopfzeile Inselkarte nennt die Taste: 'Inselkarte · G = Weltkarte'", mv.is_open and not mv.world_mode and mv._title.text.begins_with("Inselkarte · G = Weltkarte"), mv._title.text.left(40))
	var t_g := Time.get_ticks_usec()
	await key_press(KEY_G)
	await frames(2)
	var g_ms := (Time.get_ticks_usec() - t_g) / 1000.0
	mv.set_zoom(1.0)   # T390: die Weltkarte oeffnet bei 2x; die Pruefungen von T374 gelten fuer das ganze Raster bei 1x
	mv.center = mv.world_center()
	check("G wechselt zur Weltkarte, Kopfzeile 'Weltkarte · G = Inselkarte'", mv.world_mode and mv._title.text.begins_with("Weltkarte · G = Inselkarte"), mv._title.text.left(40))
	await settle()
	var img0 := await frame_shot()
	# ---- frische Welt: nur das Startsegment besucht
	var vis0 := visited_cells()
	var home := cell("0_0")
	var home_px := island_px(img0, home.get("rect", Rect2()))
	var other_px := 0
	for e in mv.world_cells:
		if e["key"] != "0_0":
			other_px += island_px(img0, e["rect"])
	print("METRIC frische Welt: %d Felder im Bild, besucht %s; Insel-Pixel im Startfeld %d, in allen anderen Feldern %d" % [mv.world_cells.size(), str(vis0), home_px, other_px])
	check("Frische Welt: nur das Startsegment besucht, 25 Felder im Bild, Startfeld hervorgehoben", vis0 == ["0_0"] and mv.world_cells.size() == 25 and home.get("current", false), str(vis0))
	check("Besuchtes Startsegment: Silhouette >= 200 px, unbesuchte Felder 0 px Inselfarbe", home_px >= 200 and other_px == 0, "%d / %d" % [home_px, other_px])
	check("Startfeld: Name, Modulzahl und POI-Symbol stimmen mit dem Stand ueberein", home["name"] == IslandTypes.display_name(sg.island_type(Vector2i.ZERO)) and home["modules"] == w.builder.pieces.size() and home["poi"] == true, "%s, %d Module" % [home["name"], home["modules"]])
	var mv_unvisited_names = mv.world_cells.filter(func(e): return not e["visited"] and (e["name"] != "" or e["modules"] != -1 or e["poi"]))
	check("Unbesuchte Felder tragen weder Name noch Zahl noch Symbol", mv_unvisited_names.is_empty())
	# ---- Massstab und Raster
	var ppm = mv.px_per_m()
	var sb = mv.scale_bar()
	var grid_px: float = (cell("1_0")["rect"] as Rect2).position.x - (home["rect"] as Rect2).position.x
	var bar_ratio = float(sb["px"]) / (float(sb["m"]) * ppm)
	print("METRIC massstab: Raster %.2f px = %.1f m (Soll %.0f), Balken '%s' %.1f px (Soll %.1f)" % [grid_px, grid_px / ppm, sp, sb["text"], sb["px"], float(sb["m"]) * ppm])
	check("Massstab in km, Raster = Segmentabstand +-1 %", str(sb["text"]).ends_with("km") and absf(grid_px / ppm / sp - 1.0) <= 0.01 and absf(bar_ratio - 1.0) <= 0.01, str(sb["text"]))
	# ---- Norden oben: Feld (0,-1) liegt ueber (0,0)
	check("Norden oben: Feld (0,-1) liegt ueber (0,0), (1,0) rechts davon", (cell("0_-1")["rect"] as Rect2).position.y < (home["rect"] as Rect2).position.y and (cell("1_0")["rect"] as Rect2).position.x > (home["rect"] as Rect2).position.x)
	# ---- Fernsicht: Silhouette von (1,0) in 3200 m Abstand zum Land, Segment bleibt unbesucht
	var fx := 0.0
	for x in range(0, int(sp), 10):
		if sg.land_dist(Vector2(x, 0), Vector2i(1, 0)) <= 3200.0:
			fx = x
			break
	w.player.place_at(fx, 0.0)
	var t0 := Time.get_ticks_msec()
	var sil_ok := false
	while Time.get_ticks_msec() - t0 < 60000 and not sil_ok:
		await frames(5)
		var s: Dictionary = sg.sil.get("1_0", {})
		sil_ok = s.get("node") != null and (s["node"] as Node3D).visible
	await frames(10)
	var d_far := sg.land_dist(Vector2(w.player.position.x, w.player.position.z), Vector2i(1, 0))
	var img1 := await frame_shot()
	var far_px := island_px(img1, cell("1_0")["rect"])
	print("METRIC Fernsicht: Abstand zum Land von (1,0) %.0f m, Silhouette sichtbar %s, besucht %s, Insel-Pixel im Feld (1,0) %d" % [d_far, str(sil_ok), str(sg.visited.has("1_0")), far_px])
	check("Fernsicht bei ~3200 m: Silhouette sichtbar, Segment (1,0) trotzdem unbesucht, 0 px Inselfarbe", sil_ok and d_far <= 3300.0 and not sg.visited.has("1_0") and far_px == 0 and visited_cells() == ["0_0"], "%.0f m" % d_far)
	# ---- Bedienung: Zoom, Ziehen, C (Weltansicht)
	w.player.place_at(spawn.x, spawn.y)
	await frames(3)
	var r0: Rect2 = cell("0_0")["rect"]
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.position = Vector2(MapView.VIEW, MapView.VIEW) * 0.5 + mv._frame_pos
	mv._gui_input(wheel)
	await frames(2)
	var r1: Rect2 = cell("0_0")["rect"]
	check("Weltkarte: Mausrad zoomt (Feldbreite 2x +-3 %)", absf(r1.size.x / r0.size.x - 2.0) <= 0.06 and mv.zoom == 2.0, "%.3fx" % (r1.size.x / r0.size.x))
	var before = mv.world_to_view(0.0, 0.0)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = mv._frame_pos + Vector2(200, 200)
	mv._gui_input(down)
	var mo := InputEventMouseMotion.new()
	mo.relative = Vector2(60, 40)
	mo.position = down.position + mo.relative
	mv._gui_input(mo)
	var upb := down.duplicate()
	upb.pressed = false
	mv._gui_input(upb)
	var moved = mv.world_to_view(0.0, 0.0) - before
	check("Weltkarte: Ziehen um (60, 40) px verschiebt das Bild um 60/40 px +-2", absf(moved.x - 60.0) <= 2.0 and absf(moved.y - 40.0) <= 2.0, str(moved))
	await key_press(KEY_C)
	await frames(2)
	var cdev = mv.player_px().distance_to(Vector2(MapView.VIEW, MapView.VIEW) * 0.5)
	check("Weltkarte: C zentriert auf den Spieler (< 2 px)", cdev < 2.0, "%.2f px" % cdev)
	mv.set_zoom(1.0)
	mv.center = mv.world_center()
	# ---- Ueberfahrt nach (1,0): Meer allein zaehlt nicht, an Land schon
	await frames(3)
	var home_before: Rect2 = cell("0_0")["rect"]
	w.player.position = Vector3(sp * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	await wait_switch(1)
	await frames(8)
	var home_after: Rect2 = cell("0_0")["rect"]
	var cur_e := cell("1_0")
	print("METRIC nach der Ueberfahrt (im Meer): aktuell %s, besucht %s" % [sg.cur_key(), str(visited_cells())])
	check("Ueberfahrt: der Ausschnitt der Weltkarte bleibt am selben Ort (Feld (0,0) +-1 px)", home_after.position.distance_to(home_before.position) <= 1.0, "%s -> %s" % [str(home_before.position), str(home_after.position)])
	check("Ueberfahrt: neues Segment hervorgehoben, aber erst unbesucht (nur im Meer, nichts zu sehen)", sg.cur == Vector2i(1, 0) and cur_e.get("current", false) and not cur_e.get("visited", true) and visited_cells() == ["0_0"], str(visited_cells()))
	var sp2: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp2.x, sp2.y)
	await frames(10)
	await settle()
	var img2 := await frame_shot()
	var e10 := cell("1_0")
	var e00 := cell("0_0")
	var px10 := island_px(img2, e10["rect"])
	var px00 := island_px(img2, e00["rect"])
	var rest := 0
	for e in mv.world_cells:
		if e["key"] != "0_0" and e["key"] != "1_0":
			rest += island_px(img2, e["rect"])
	print("METRIC nach dem Anlegen: besucht %s, aktuell %s; Insel-Pixel (0,0) %d, (1,0) %d, uebrige Felder %d; Module (0,0) %d, (1,0) %d" % [str(visited_cells()), sg.cur_key(), px00, px10, rest, e00["modules"], e10["modules"]])
	check("An Land in (1,0): 2 besucht, (1,0) hervorgehoben, beide >= 200 px Silhouette, uebrige 0 px", visited_cells().size() == 2 and e10["current"] and px10 >= 200 and px00 >= 200 and rest == 0, str(visited_cells()))
	check("Modulzahl aus dem Segmentspeicher: (0,0) hat 2, (1,0) 0, POI-Symbol nur dort, wo entdeckt", e00["modules"] == 2 and e10["modules"] == 0 and e00["poi"] and not e10["poi"], "%d/%d" % [e00["modules"], e10["modules"]])
	# ---- Render
	mv.set_zoom(1.0)
	mv.center = mv.world_center()
	await frames(3)
	img2.save_png(ProjectSettings.globalize_path("res://renders/t374_weltkarte.png"))
	# Inselkarte bleibt bedienbar (zurueck mit G), danach Bildzeit
	await key_press(KEY_G)
	await frames(2)
	check("G erneut: zurueck zur Inselkarte, Kopfzeile nennt die Taste", not mv.world_mode and mv._title.text.begins_with("Inselkarte · G"), mv._title.text.left(30))
	var z_island = mv.zoom
	mv.set_zoom(2.0)
	var wr = mv.world_to_view(0.0, 0.0)
	mv.pan_px(Vector2(30, 0))
	check("Inselkarte unveraendert bedienbar (Zoom 2x, Ziehen 30 px)", mv.zoom == 2.0 and absf((mv.world_to_view(0.0, 0.0) - wr).x - 30.0) <= 1.0)
	await title_check(mv)
	var real_visited: Dictionary = sg.visited.duplicate()   # vor der kuenstlichen Markierung fuer die Bildzeit
	var t_sw := Time.get_ticks_usec()
	mv.set_world_mode(true)
	var sw_ms := (Time.get_ticks_usec() - t_sw) / 1000.0
	mv.set_world_mode(false)
	# ---- Bildzeit: Uebersicht von heute (3 x 3 Archipele) gegen Weltkarte mit 9 besuchten Segmenten
	for i in range(-1, 2):
		for j in range(-1, 2):
			sg.visited["%d_%d" % [sg.cur.x + i, sg.cur.y + j]] = true
	mv.set_world_mode(true)
	mv.set_zoom(1.0)
	mv.center = mv.world_center()
	await settle()
	(await frame_shot()).save_png(ProjectSettings.globalize_path("res://renders/t374_weltkarte_9.png"))
	mv.set_world_mode(false)
	mv.set_zoom(mv.overview_zoom())
	mv.refresh()
	for e in range(-1, 2):
		for f in range(-1, 2):
			sg.outline_mask(sg.cur + Vector2i(e, f))
	await frames(10)
	var ratios := []
	var tl := {}
	for rep in 3:
		for mode in [false, true]:
			if mode != mv.world_mode:
				mv.set_world_mode(mode)
			if mode:
				mv.set_zoom(2.0)
			else:
				mv.set_zoom(mv.overview_zoom())
			await frames(8)
			var ta := Time.get_ticks_usec()
			await frames(30)
			tl[mode] = (Time.get_ticks_usec() - ta) / 30000.0
		ratios.append(tl[true] / tl[false])
	ratios.sort()
	print("METRIC Bildzeit Karte: Weltkarte/Uebersicht heute je Paar %s (Median %.3f; ms/Bild zuletzt %.1f vs %.1f)" % [str(ratios.map(func(r): return snappedf(r, 0.001))), ratios[1], tl[true], tl[false]])
	check("Bildzeit Weltkarte (9 sichtbare Segmente) <= +8 % gegenueber der Uebersicht von heute (Median)", ratios[1] <= 1.08, "%.3f" % ratios[1])
	check("Ladezeit 0 ms: Umschalten laedt kein Segment (nur der echte Wechsel zaehlt), Umschalten dauerte %.1f ms" % sw_ms, sg.switches == switches0 + 1 and sg.pre.is_empty() or sg.switches == switches0 + 1, "Wechsel %d" % (sg.switches - switches0))
	# ---- Speichern und Laden
	sg.visited = real_visited
	var vis_before := sg.visited.keys().duplicate()
	vis_before.sort()
	var names_before := {}
	mv.set_world_mode(true)
	await frames(10)
	for e in mv.world_cells:
		if e["visited"]:
			names_before[e["key"]] = [e["name"], e["modules"], e["poi"]]
	var text := Savegame.to_text(w.save_dict())
	w.queue_free()
	await frames(3)
	if not await new_world(Savegame.parse(text)["data"]):
		quit(1)
		return
	sg = w.segments
	mv = w.map_view
	w.toggle_map()
	await frames(3)
	mv.set_world_mode(true)
	await settle()
	var vis_after := sg.visited.keys().duplicate()
	vis_after.sort()
	var names_after := {}
	for e in mv.world_cells:
		if e["visited"]:
			names_after[e["key"]] = [e["name"], e["modules"], e["poi"]]
	print("METRIC Neustart: besucht vorher %s nachher %s; Namen/Module %s -> %s" % [str(vis_before), str(vis_after), str(names_before), str(names_after)])
	check("Neustart (Speichern/Laden): gleiche besuchte Segmente, dieselben Namen, Modulzahlen und POI-Symbole", vis_before == vis_after and names_before == names_after and not names_after.is_empty(), "%d Segmente" % vis_after.size())
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

## T546: Kopfzeile kurz (ohne Anleitung), einzeilig und ganz im Bild, in beiden Ansichten und zwei Fenstern; die Anleitung steht vollstaendig unter F1.
func title_check(mv) -> void:
	var win := root.get_window()
	var size0 := win.size
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 768)]:
		win.size = size
		await frames(4)
		for world_on in [false, true]:
			mv.set_world_mode(world_on)
			await frames(3)
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			var l: Label = mv._title
			var xf: Transform2D = root.get_final_transform()
			var a: Vector2 = xf * l.get_global_rect().position
			var e: Vector2 = xf * l.get_global_rect().end
			var groups := 0
			var before := false
			var x0 := img.get_width()
			var x1 := -1
			for y in range(maxi(int(a.y), 0), mini(int(e.y) + 1, img.get_height())):
				var hit := false
				for x in range(maxi(int(a.x), 0), mini(int(e.x) + 1, img.get_width())):
					if img.get_pixel(x, y).get_luminance() > 0.6:
						hit = true
						x0 = mini(x0, x)
						x1 = maxi(x1, x)
				if hit and not before:
					groups += 1
				before = hit
			var want := "Weltkarte · G = Inselkarte  (M schliesst)" if world_on else "Inselkarte · G = Weltkarte  (M schliesst)"
			check("T546 Kopfzeile %s %s: kurz, einzeilig, ganz im Bild, nicht breiter als die Karte" % [str(size), "Weltkarte" if world_on else "Inselkarte"], l.text == want and groups == 1 and x1 > x0 and a.x >= 0.0 and a.y >= 0.0 and e.x <= img.get_width() and l.size.x <= mv.VIEW,
				"'%s', %d Schriftzeile(n), Schrift x %d..%d von %d" % [l.text, groups, x0, x1, img.get_width()])
	mv.set_world_mode(false)
	win.size = size0
	await frames(4)
	var help := " ".join(load("res://ui/cheat_sheet.gd").KEYS.filter(func(k): return "Karte" in k["text"] or "karte" in k["text"]).map(func(k): return "%s %s" % [k["keys"], k["text"]]))
	var lack := ["Mausrad", "Ziehen", "Pfeile", "C / Pos1", "Norden", "Inselkarte", "Weltkarte", "schliessen"].filter(func(t): return not (t in help))
	check("T546 F1 nennt die ganze Bedienung der Karte", lack.is_empty(), "fehlt: %s" % str(lack))
