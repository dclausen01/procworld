extends SceneTree

## T172: Karte zoombar und verschiebbar, Spieler bleibt im Bild; Minimap am HUD. Echte Szene (Seed 1337, Karte aufgedeckt, Verwitterte Karte vorhanden).
## Spieler im Bild an 20 Punkten entlang des Weltrands (alle 5 % Umfang, Zoom 1x und 8x): mindestens 8 % der Bildbreite vom Rand. Zoom: Abstand zweier
## Bau-Marker (Pixelprobe) bei 2x doppelt, bei 4x vierfach (+-3 %); 1x zeigt die ganze Welt. Ziehen 100 px = 100 px +-2; Pfeiltasten 0,5 s >= 40 px;
## C zentriert (< 2 px). Rand: >= 200 Pixel Schraffur, "Rand der Welt" lesbar (Pixelprobe). Massstab bei 1x/4x/8x. Minimap: Punkt an den 20 Randpunkten im
## Rahmen, Ausschnitt-Radius 180 m +-10 (aus der Laufzeit). Render 124 (1x, 4x, am Rand).
var fails := 0
var w: Node
var mv: MapView

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

## Rahmen-Ausschnitt des Bildschirmbilds.
func frame_img(img: Image) -> Image:
	return img.get_region(Rect2i(Vector2i(mv._frame_pos), Vector2i(MapView.VIEW, MapView.VIEW)))

## Mittelpunkte orange Bau-Marker (Fuellfarbe 1.0/0.62/0.25, T375) im Rahmen: einfache Flutfuellung.
func orange_blobs(img: Image) -> Array:
	var seen := {}
	var out := []
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if seen.has(Vector2i(x, y)) or not (c.r > 0.8 and c.g > 0.3 and c.g < 0.7 and c.b < 0.35):
				continue
			var stack := [Vector2i(x, y)]
			var sum := Vector2.ZERO
			var n := 0
			while not stack.is_empty():
				var q: Vector2i = stack.pop_back()
				if seen.has(q) or q.x < 0 or q.y < 0 or q.x >= img.get_width() or q.y >= img.get_height():
					continue
				var cq := img.get_pixelv(q)
				if not (cq.r > 0.8 and cq.g > 0.3 and cq.g < 0.7 and cq.b < 0.35):
					continue
				seen[q] = true
				sum += Vector2(q)
				n += 1
				stack.append_array([q + Vector2i(1, 0), q - Vector2i(1, 0), q + Vector2i(0, 1), q - Vector2i(0, 1)])
			if n >= 4:
				out.append(sum / n)
	return out

func key(code: int) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code as Key
	ev.physical_keycode = code as Key
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate()
	up.pressed = false
	root.push_input(up)

func _initialize() -> void:
	ToolGuard.watch(self, 500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.pois.funde[&"verwitterte_karte"] = true
	var em: ExploreMap = w.explore_map
	for i in em.cells.size():
		em.cells[i] = 1   # ganze Welt aufgedeckt (Pruefstand)
	mv = w.map_view
	var half: float = em.size_m * 0.5
	var sp: Vector2 = w.terrain.find_spawn()
	# zwei Bauten als Marker (300 m auseinander), Spieler in der Mitte
	w.builder.pieces.append({"uid": 9901, "id": &"floor", "pos": Vector3(sp.x - 150.0, 0, sp.y), "rot": 0})
	w.builder.pieces.append({"uid": 9902, "id": &"floor", "pos": Vector3(sp.x + 150.0, 0, sp.y), "rot": 0})
	w.player.place_at(sp.x, sp.y - 60.0)
	w.toggle_map()
	await frames(4)
	check("Karte offen", mv.is_open, "")
	# --- 1x: ganze Welt im Bild ---
	var a := mv.world_to_view(-half, -half)
	var b := mv.world_to_view(half, half)
	check("T172 bei 1x passt die ganze Welt ins Bild", a.x >= 0.0 and a.y >= 0.0 and b.x <= MapView.VIEW and b.y <= MapView.VIEW, "%s .. %s" % [str(a), str(b)])
	# --- Zoom: Markerabstand (Pixelprobe) ---
	var dists := {}
	var zimgs := {}
	for z in [1, 2, 4]:
		mv.zoom = 1
		mv.center = Vector2(sp.x, sp.y)
		mv.set_zoom(z, mv.world_to_view(sp.x, sp.y))
		mv.center = Vector2(sp.x, sp.y)
		mv.refresh()
		var img := frame_img(await shot())
		zimgs[z] = img
		var bl := orange_blobs(img)
		var d := -1.0
		if bl.size() >= 2:
			bl.sort_custom(func(p, q): return p.x < q.x)
			d = (bl[-1] as Vector2).distance_to(bl[0])
		dists[z] = d
	print("METRIC zoom: Markerabstand 1x %.1f px, 2x %.1f px (%.3fx), 4x %.1f px (%.3fx)" % [dists[1], dists[2], dists[2] / dists[1], dists[4], dists[4] / dists[1]])
	check("T172 Zoom: 2x doppelt, 4x vierfach so weit (+-3 %, Pixelprobe der Marker)", dists[1] > 0 and absf(dists[2] / dists[1] - 2.0) <= 0.06 and absf(dists[4] / dists[1] - 4.0) <= 0.12, "%.3f / %.3f" % [dists[2] / dists[1], dists[4] / dists[1]])
	# --- Massstab ---
	var bars := []
	for z in [1, 4, 8]:
		mv.zoom = z
		var sb := mv.scale_bar()
		bars.append("%dx: %s = %.0f px" % [z, sb["text"], sb["px"]])
	print("METRIC massstab: %s" % ", ".join(bars))
	check("T172 Massstabsbalken aendert sich mit der Zoomstufe (drei Stichproben)", bars[0] != bars[1] and bars[1] != bars[2], ", ".join(bars))
	# --- Verschieben: Ziehen 100 px ---
	mv.zoom = 4
	mv.center = Vector2(sp.x, sp.y)
	mv.refresh()
	await frames(2)
	var ref := Vector2(sp.x + 50.0, sp.y + 30.0)
	var before := mv.world_to_view(ref.x, ref.y)
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = mv._frame_pos + Vector2(200, 200)
	mv._gui_input(down)
	var mo := InputEventMouseMotion.new()
	mo.relative = Vector2(100, 0)
	mo.position = down.position + Vector2(100, 0)
	mv._gui_input(mo)
	var upb := down.duplicate()
	upb.pressed = false
	mv._gui_input(upb)
	var after := mv.world_to_view(ref.x, ref.y)
	var off_img := mv.image_offset()
	print("METRIC ziehen 100 px: Weltpunkt %.1f px verschoben, Bild sofort %.1f px versetzt" % [(after - before).x, off_img.x])
	check("T172 Ziehen um 100 px verschiebt das Bild um 100 px +-2", absf((after - before).x - 100.0) <= 2.0 and absf((after - before).y) <= 2.0, "%s" % str(after - before))
	# Pfeiltasten 0,5 s
	var b2 := mv.world_to_view(ref.x, ref.y)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_LEFT
	ev.keycode = KEY_LEFT
	ev.pressed = true
	Input.parse_input_event(ev)
	await process_frame
	for k in 30:
		mv._process(1.0 / 60.0)
	var rel := ev.duplicate()
	rel.pressed = false
	Input.parse_input_event(rel)
	await process_frame
	var moved_k := (mv.world_to_view(ref.x, ref.y) - b2).length()
	print("METRIC pfeiltasten 0,5 s: %.1f px" % moved_k)
	check("T172 Pfeiltasten verschieben in 0,5 s mindestens 40 px", moved_k >= 40.0, "%.1f px" % moved_k)
	# C zentriert
	key(KEY_C)
	await frames(2)
	var pc := mv.player_px()
	var cdev := pc.distance_to(Vector2(MapView.VIEW, MapView.VIEW) * 0.5)
	print("METRIC C: Spielerpunkt %.2f px von der Bildmitte" % cdev)
	check("T172 C zentriert auf den Spieler (< 2 px)", cdev < 2.0, "%.2f px" % cdev)
	# --- Spieler am Weltrand: 20 Punkte, Zoom 1x und 8x ---
	var worst := {1: 1.0, 8: 1.0}
	var worst_mini := 1e9
	var rows := []
	for k in 20:
		var t := k / 20.0 * 4.0
		var e := half - 1.0
		var pos: Vector2
		if t < 1.0:
			pos = Vector2(lerpf(-e, e, t), -e)
		elif t < 2.0:
			pos = Vector2(e, lerpf(-e, e, t - 1.0))
		elif t < 3.0:
			pos = Vector2(lerpf(e, -e, t - 2.0), e)
		else:
			pos = Vector2(-e, lerpf(e, -e, t - 3.0))
		w.player.global_position = Vector3(pos.x, w.terrain.height_at(pos.x, pos.y), pos.y)
		for z in [1, 8]:
			mv.zoom = z
			mv.center = Vector2.ZERO if z == 1 else Vector2(pos.x * 0.5, pos.y * 0.5)   # 8x: Ausschnitt anderswo, die Karte muss nachruecken
			mv._process(1.0 / 60.0)
			var pp := mv.player_px()
			var m := minf(minf(pp.x, pp.y), minf(MapView.VIEW - pp.x, MapView.VIEW - pp.y)) / MapView.VIEW
			worst[z] = minf(worst[z], m)
		var mm: Minimap = w.minimap
		mm.refresh()
		var mp := mm.player_px()
		var mmin := minf(minf(mp.x, mp.y), minf(Minimap.SIZE - mp.x, Minimap.SIZE - mp.y))
		worst_mini = minf(worst_mini, mmin)
		if k % 5 == 0:
			rows.append("(%.0f, %.0f): 8x %.3f" % [pos.x, pos.y, worst[8]])
	print("METRIC weltrand 20 punkte: kleinster Abstand zum Bildrand 1x %.3f, 8x %.3f der Bildbreite; Minimap kleinster Abstand %.1f px von %d; %s" % [worst[1], worst[8], worst_mini, Minimap.SIZE, "; ".join(rows)])
	check("T172 Spieler am Weltrand (20 Punkte, alle 5 %% Umfang) mindestens 8 %% der Bildbreite vom Rand, bei 1x und 8x", worst[1] >= 0.08 - 1e-4 and worst[8] >= 0.08 - 1e-4, "1x %.3f, 8x %.3f" % [worst[1], worst[8]])
	check("T172 Minimap: an denselben 20 Randpunkten bleibt der Punkt im Rahmen", worst_mini >= 0.0, "%.1f px" % worst_mini)
	# --- Rand: Schraffur und Beschriftung (am Ostrand, 4x) ---
	var east := Vector2(half - 1.0, 0.0)
	w.player.global_position = Vector3(east.x, w.terrain.height_at(east.x, east.y), east.y)
	mv.zoom = 4
	mv.center = east
	mv._process(1.0)
	mv.refresh()
	mv._process(0.0)
	var edge_img := await shot()
	var fimg := frame_img(edge_img)
	var hatch := 0
	for y in fimg.get_height():
		for x in fimg.get_width():
			var c := fimg.get_pixel(x, y)
			if absf(c.r - ExploreMap.HATCH.r) < 0.006 and absf(c.g - ExploreMap.HATCH.g) < 0.006 and absf(c.b - ExploreMap.HATCH.b) < 0.006:   # T185: exakt (8 bit); +-0,04 traf auch tiefes Wasser
				hatch += 1
	var lab: Label = mv._edge_label
	var lr := Rect2i(lab.get_global_rect())
	var txt := 0
	for y in range(lr.position.y, lr.end.y):
		for x in range(lr.position.x, lr.end.x):
			if x >= 0 and y >= 0 and x < edge_img.get_width() and y < edge_img.get_height() and edge_img.get_pixel(x, y).get_luminance() > 0.85:
				txt += 1
	print("METRIC rand: %d Schraffurpixel im Rahmen, Beschriftung '%s' sichtbar %s, %d helle Schriftpixel" % [hatch, lab.text, str(lab.visible), txt])
	# T185: der Inselrand ist kein Rand der Welt mehr (dahinter liegen die Nachbar-Archipele); Schraffur und Beschriftung stehen nur am Ende des
	# Segmentgitters - das prueft tools/map_segment_check.sh (Gegenprobe in (2,0)).
	check("T172/T185 Inselrand: keine Schraffur, kein 'Rand der Welt' (Nachbarsegmente dahinter)", hatch == 0 and not lab.visible, "%d Pixel, Beschriftung %s" % [hatch, str(lab.visible)])
	# --- Minimap: Ausschnitt im Landesinnern ---
	w.toggle_map()
	await frames(2)
	w.player.global_position = Vector3(sp.x, w.terrain.height_at(sp.x, sp.y), sp.y)
	var mm2: Minimap = w.minimap
	await frames(3)
	mm2.refresh()
	var r_run := mm2.extent() * 0.5
	print("METRIC minimap: sichtbar %s, Radius %.1f m (Ausschnitt %.0f m breit), Bildmitte = Spieler %s" % [str(mm2.visible), r_run, mm2.extent(), str(mm2.view_center().distance_to(sp) < 0.01)])
	check("T172 Minimap sichtbar (mit Verwitterter Karte, Karte zu), um den Spieler, Radius 180 m +-10 (aus der Laufzeit)", mm2.visible and absf(r_run - 180.0) <= 10.0 and mm2.view_center().distance_to(sp) < 0.01, "%.1f m" % r_run)
	var hud_img := await shot()
	# --- Render 124: 1x, 4x, am Rand ---
	var out := Image.create(1290, 430, false, Image.FORMAT_RGB8)
	var parts := [zimgs[1], zimgs[4], fimg]
	for k in 3:
		var im: Image = (parts[k] as Image).duplicate()
		im.convert(Image.FORMAT_RGB8)
		im.resize(420, 420, Image.INTERPOLATE_NEAREST)
		out.blit_rect(im, Rect2i(0, 0, 420, 420), Vector2i(5 + k * 430, 5))
	out.save_png(ProjectSettings.globalize_path("res://renders/124_karte_zoom.png"))
	hud_img.save_png(ProjectSettings.globalize_path("res://renders/124_minimap_hud.png"))
	print("INFO Render renders/124_karte_zoom.png (1x, 4x, am Ostrand 4x), renders/124_minimap_hud.png")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
