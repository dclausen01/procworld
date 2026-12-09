extends SceneTree

## T390: Weltkarte, Inseln ueberzeichnet. Drei Seeds (kleine Welt), je 9 besuchte Felder um das Startsegment (echte Masken aus den Seeds; die Nachbarn sind
## kuenstlich als besucht markiert, die Masken rechnet der Thread). Die Karte oeffnet mit G bei dem Startzoom der Weltkarte (2x, Spieler in der Mitte, 3 x 3 Felder).
## Gemessen: laengste Seite der Silhouetten (>= 90 px, Faktor <= 2,5), Flaechenverhaeltnis kleinste/groesste Insel gegen die Maske (+-15 %), Umriss der Maske
## (Ecken, Kantenstufen), Kasten ausserhalb des Umrisses und im eigenen Feld, Beschriftungen ueberlappen nicht, Marker an drei Landpunkten, Hinweiszeile,
## Inselanteil am Feld, Bildzeit gegen die massstabsgetreue Darstellung. Render renders/t390_weltkarte_<seed>.png.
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

static func near(a: Color, b: Color, tol := 0.02) -> bool:
	return absf(a.r - b.r) < tol and absf(a.g - b.g) < tol and absf(a.b - b.b) < tol

func is_land(c: Color) -> bool:
	return near(c, WORLD_LAND) or near(c, WORLD_COAST)

func land_px(img: Image, r: Rect2) -> int:
	var n := 0
	for y in range(maxi(0, int(r.position.y)), mini(img.get_height(), int(r.end.y))):
		for x in range(maxi(0, int(r.position.x)), mini(img.get_width(), int(r.end.x))):
			if is_land(img.get_pixel(x, y)):
				n += 1
	return n

func shot() -> Image:
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	return img.get_region(Rect2i(Vector2i(mv._frame_pos), Vector2i(MapView.VIEW, MapView.VIEW)))

## Ecken (2x2-Fenster mit 1 oder 3 Landzellen, Diagonale zaehlt doppelt) und Kantenstufen (verschiedene Laengen waagerechter Randstuecke) der Maske
func contour(mask: PackedByteArray, g: int) -> Dictionary:
	var corners := 0
	for j in range(-1, g):
		for i in range(-1, g):
			var n := 0
			var d1 := 0
			var d2 := 0
			for dj in 2:
				for di in 2:
					var a := i + di
					var b := j + dj
					var v := 1 if a >= 0 and b >= 0 and a < g and b < g and mask[b * g + a] == 1 else 0
					n += v
					if di == dj:
						d1 += v
					else:
						d2 += v
			if n == 1 or n == 3:
				corners += 1
			elif n == 2 and (d1 == 2 or d2 == 2):
				corners += 2
	var lens := {}
	for j in range(0, g + 1):
		var run := 0
		for i in range(0, g + 1):
			var up := j > 0 and i < g and mask[(j - 1) * g + i] == 1
			var dn := j < g and i < g and mask[j * g + i] == 1
			if up != dn:
				run += 1
			else:
				if run > 0:
					lens[run] = true
				run = 0
	return {"corners": corners, "levels": lens.size()}

## T391: Hinweis im GERENDERTEN Bild messen (nicht nur die Knoten-Eigenschaften): >= 60 Pixel der Hinweisfarbe (1,0 / 0,95 / 0,80, Toleranz 12/255) im
## erwarteten Rechteck (Knoten-Rechteck, vom Fenster beschnitten). `where`: "unten" = unter dem Rahmen, "innen" = im Rahmen, "" = egal. Gibt die Pixelzahl zurueck.
const NOTE_COL := Color(1.0, 0.95, 0.80)
func note_line(tag: String, where: String) -> int:
	await frames(3)
	var win := root.get_viewport().get_texture().get_image()
	var nr := Rect2(mv._note.global_position, mv._note.size)   # Zeichenflaeche (Canvas)
	var px: Rect2 = root.get_final_transform() * nr             # Fensterpixel (Dehnung canvas_items beruecksichtigt)
	var n := 0
	for y in range(maxi(0, int(px.position.y)), mini(win.get_height(), int(px.end.y) + 1)):
		for x in range(maxi(0, int(px.position.x)), mini(win.get_width(), int(px.end.x) + 1)):
			if near(win.get_pixel(x, y), NOTE_COL, 12.0 / 255.0):
				n += 1
	var fr := Rect2(mv._frame_pos, Vector2(MapView.VIEW, MapView.VIEW))
	var in_win := Rect2(Vector2.ZERO, Vector2(win.get_size())).grow(0.5).encloses(px)
	var place_ok := true
	if where == "unten":
		place_ok = nr.position.y >= fr.end.y
	elif where == "innen":
		place_ok = fr.encloses(nr)
	print("METRIC %s: Fenster %dx%d, Hinweis-Rechteck Canvas %s = Pixel %s, %d Pixel Hinweisfarbe im Bild, im Fenster %s, Lage '%s' %s" % [tag, win.get_width(), win.get_height(), str(nr), str(px), n, str(in_win), where, str(place_ok)])
	check("%s: Hinweis im Bild gemessen (>= 60 Pixel Hinweisfarbe, %dx%d, Lage %s, ganz im Fenster)" % [tag, win.get_width(), win.get_height(), where], n >= 60 and in_win and place_ok, "%d Pixel" % n)
	win.save_png(ProjectSettings.globalize_path("res://renders/t391_%dx%d.png" % [win.get_width(), win.get_height()]))
	return n

func bbox_of(mask: PackedByteArray, g: int) -> Array:
	var b := [g, g, -1, -1]
	for j in g:
		for i in g:
			if mask[j * g + i] == 1:
				b = [mini(b[0], i), mini(b[1], j), maxi(b[2], i), maxi(b[3], j)]
	return b

func new_world(seed_v: int) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", str(seed_v), "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.set_process(false)
	w.pois.funde[&"verwitterte_karte"] = true
	w.player.set_physics_process(false)
	mv = w.map_view
	return true

func world_part(seed_v: int) -> void:
	if not await new_world(seed_v):
		check("Seed %d: Welt baut auf" % seed_v, false)
		return
	var sg: Segments = w.segments
	var tag := "Seed %d" % seed_v
	for i in range(-1, 2):
		for j in range(-1, 2):
			sg.visited["%d_%d" % [i, j]] = true
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	w.toggle_map()
	await frames(3)
	await key_press(KEY_G)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		await frames(4)
		var ready = mv.world_cells.size() >= 9 and mv.world_cells.all(func(e): return not e["visited"] or e["land_cells"] > 0)
		if ready:
			break
	await frames(3)
	var img := await shot()
	# Pixelprobe unabhaengig von der Umsetzung: laengste Seite der Inselfarbe im aktuellen Feld (Mitte des Bildes bei Startzoom)
	var fr: Rect2 = mv.world_cells.filter(func(e): return e["current"])[0]["rect"]
	var bx0 := 9999
	var by0 := 9999
	var bx1 := -1
	var by1 := -1
	for y in range(maxi(0, int(fr.position.y)), mini(img.get_height(), int(fr.end.y))):
		for x in range(maxi(0, int(fr.position.x)), mini(img.get_width(), int(fr.end.x))):
			if is_land(img.get_pixel(x, y)):
				bx0 = mini(bx0, x)
				bx1 = maxi(bx1, x)
				by0 = mini(by0, y)
				by1 = maxi(by1, y)
	var pside := maxi(bx1 - bx0, by1 - by0) + 1
	check("%s: Pixelprobe: laengste Seite der Insel im aktuellen Feld >= 90 px bei 512-px-Karte (%d px)" % [tag, pside], pside >= 90, "%d px, Feld %.0f px" % [pside, fr.size.x])
	if not ("world_f" in mv):
		check("%s: Weltkarte kennt die Ueberzeichnung (world_f)" % tag, false)
		w.queue_free()
		await frames(3)
		return
	var vis: Array = mv.world_cells.filter(func(e): return e["visited"])
	check("%s: Weltkarte offen mit Startzoom 2x, 9 besuchte Felder im Bild" % tag, mv.world_mode and mv.zoom == 2.0 and vis.size() == 9, "zoom %s, %d Felder" % [str(mv.zoom), vis.size()])
	# ---- Groesse und Faktor
	var sides := []
	var areas := []
	var cells := []
	var worst := 1e9
	for e in vis:
		var sil: Rect2 = e["sil"]
		var side := maxf(sil.size.x, sil.size.y)
		var px := land_px(img, e["rect"])
		sides.append(snappedf(side, 0.1))
		areas.append(px)
		worst = minf(worst, side)
	print("METRIC %s: laengste Seite je Insel %s px, Flaeche %s px, Faktor %.2f" % [tag, str(sides), str(areas), mv.world_f])
	check("%s: laengste Seite jeder Silhouette >= 90 px (kleinste %.1f), Faktor <= 2,5 (%.2f)" % [tag, worst, mv.world_f], worst >= 89.5 and mv.world_f <= 2.5 and mv.world_f > 1.0, "%.1f px, Faktor %.2f" % [worst, mv.world_f])
	# ---- Groessenverhaeltnis: kleinste/groesste Insel, Pixelflaeche gegen Maskenflaeche
	var lo = vis[0]
	var hi = vis[0]
	for e in vis:
		if e["land_cells"] < lo["land_cells"]:
			lo = e
		if e["land_cells"] > hi["land_cells"]:
			hi = e
	var ratio_true := float(lo["land_cells"]) / float(hi["land_cells"])
	var ratio_drawn := float(land_px(img, lo["rect"])) / float(land_px(img, hi["rect"]))
	print("METRIC %s: kleinste Insel %s (%d Zellen) / groesste %s (%d Zellen): echt %.4f, gezeichnet %.4f (%+.1f %%)" % [tag, lo["key"], lo["land_cells"], hi["key"], hi["land_cells"], ratio_true, ratio_drawn, (ratio_drawn / ratio_true - 1.0) * 100.0])
	check("%s: Flaechenverhaeltnis klein/gross weicht <= 15 %% vom echten ab" % tag, absf(ratio_drawn / ratio_true - 1.0) <= 0.15 and lo["key"] != hi["key"] or absf(ratio_drawn / ratio_true - 1.0) <= 0.15, "%+.1f %%" % ((ratio_drawn / ratio_true - 1.0) * 100.0))
	# ---- Umriss
	var g := Silhouette.GRID
	var worst_corners := 1000
	var worst_levels := 1000
	for e in vis:
		var m: PackedByteArray = sg.outline_mask(e["ij"])
		var c := contour(m, g)
		worst_corners = mini(worst_corners, c["corners"])
		worst_levels = mini(worst_levels, c["levels"])
	print("METRIC %s: Umriss (kleinste Werte ueber 9 Inseln): %d Ecken, %d verschiedene Kantenlaengen" % [tag, worst_corners, worst_levels])
	check("%s: Umriss bleibt wahr: >= 8 Richtungswechsel, >= 3 Kantenstufen (kein Rechteck)" % tag, worst_corners >= 8 and worst_levels >= 3, "%d / %d" % [worst_corners, worst_levels])
	# ---- Text
	var inside := true
	var over_sil := 0
	var over_px := 0
	var over_lab := 0
	var labelled := 0
	for a in vis:
		var lr: Rect2 = a["label"]
		if lr.size == Vector2.ZERO:
			continue
		labelled += 1
		inside = inside and (a["rect"] as Rect2).encloses(lr)
		over_sil += int((lr.intersection(a["sil"]) as Rect2).get_area())
		over_px += land_px(img, lr)
		for b in vis:
			if a["key"] < b["key"] and (b["label"] as Rect2).size != Vector2.ZERO:
				over_lab += int((lr.intersection(b["label"]) as Rect2).get_area())
	print("METRIC %s: %d von 9 Inseln beschriftet; Kasten im Feld %s, Ueberdeckung mit der Silhouette %d px2, Inselpixel im Kasten %d, Kasten-Ueberlappung %d px2" % [tag, labelled, str(inside), over_sil, over_px, over_lab])
	check("%s: Beschriftung (alle 9) im eigenen Feld, ausserhalb des Umrisses, ohne Ueberlappung" % tag, labelled == 9 and inside and over_sil == 0 and over_px == 0 and over_lab == 0, "%d beschriftet" % labelled)
	# ---- Marker an drei Landpunkten der aktuellen Insel
	var cur: Dictionary = mv.world_cells.filter(func(e): return e["current"])[0]
	var m0: PackedByteArray = sg.outline_mask(Vector2i.ZERO)
	var bx: Array = bbox_of(m0, g)
	var step := sg.land_m / float(g - 1)
	var cs := (cur["sil"] as Rect2).size.x / float(bx[2] - bx[0] + 1)
	var found := []
	for k in 400:
		var p := Vector2(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4)) * sg.land_m
		var i := roundi((p.x + sg.land_m * 0.5) / step)
		var j := roundi((p.y + sg.land_m * 0.5) / step)
		if m0[j * g + i] == 1 and w.terrain.height_at(p.x, p.y) > w.terrain.water_level + 1.0 and found.size() < 3 and found.all(func(q): return q[0].distance_to(p) > 120.0):
			found.append([p, i, j])
	var worst_d := 0.0
	for q in found:
		w.player.place_at(q[0].x, q[0].y)
		await frames(3)
		var want: Vector2 = (cur["sil"] as Rect2).position + Vector2(cs, cs) * 0.5 + Vector2(q[1] - bx[0], q[2] - bx[1]) * cs
		worst_d = maxf(worst_d, mv.player_px().distance_to(want))
	print("METRIC %s: Spielerpunkt an %d Landpunkten, groesste Abweichung vom Maskenpunkt %.1f px (Zelle %.1f px)" % [tag, found.size(), worst_d, cs])
	check("%s: Spielerpunkt liegt an drei Landpunkten auf der gezeichneten Landzelle" % tag, found.size() == 3 and worst_d <= cs * 0.75, "%.1f px" % worst_d)
	# ---- Hinweiszeile
	check("%s: Knoten: Hinweis 'Inseln vergroessert dargestellt' sichtbar (Eigenschaften; zaehlt allein nicht)" % tag, mv._note.visible and mv._note.text == "Inseln vergroessert dargestellt")
	var win_h: float = mv.get_viewport_rect().size.y
	await note_line(tag, "innen" if win_h <= MapView.VIEW + 30.0 else "unten")
	# ---- Inselanteil am Feld
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	var img2 := await shot()
	var share: float = float(land_px(img2, cur["rect"])) / float((cur["rect"] as Rect2).get_area())
	print("METRIC %s: Inselflaeche im aktuellen Feld %.1f %% (massstabsgetreu: %.1f %%)" % [tag, share * 100.0, float(cur["land_cells"]) * pow(step * mv.px_per_m(), 2.0) / (cur["rect"] as Rect2).get_area() * 100.0])
	check("%s: Inselflaeche >= 12 %% des Feldes" % tag, share >= 0.12, "%.1f %%" % (share * 100.0))
	img2.save_png(ProjectSettings.globalize_path("res://renders/t390_weltkarte_%d.png" % seed_v))
	# ---- Gegenprobe im selben Stand: massstabsgetreu -> Hinweiszeile weg, Silhouette klein
	mv.enlarge = false
	await frames(4)
	var plain: Dictionary = mv.world_cells.filter(func(e): return e["current"])[0]
	var plain_side := maxf((plain["sil"] as Rect2).size.x, (plain["sil"] as Rect2).size.y)
	check("%s: ohne Ueberzeichnung (Gegenprobe) nur %.0f px und keine Hinweiszeile" % [tag, plain_side], plain_side < 90.0 and not mv._note.visible and mv.world_f == 1.0, "%.0f px" % plain_side)
	# ---- Bildzeit (nur im ersten Seed): ueberzeichnet gegen massstabsgetreu, abwechselnd
	if seed_v == 1337:
		var ratios := []
		var tl := {}
		for rep in 5:
			for on in [false, true]:
				mv.enlarge = on
				await frames(8)
				var ta := Time.get_ticks_usec()
				await frames(30)
				tl[on] = (Time.get_ticks_usec() - ta) / 30000.0
			ratios.append(tl[true] / tl[false])
		ratios.sort()
		print("METRIC Bildzeit ueberzeichnet/massstabsgetreu je Paar %s, Median %.3f (%.1f vs %.1f ms/Bild)" % [str(ratios.map(func(r): return snappedf(r, 0.001))), ratios[2], tl[true], tl[false]])
		check("Bildzeit der Weltkarte <= +1 % gegenueber der massstabsgetreuen (Median von 5 Paaren)", ratios[2] <= 1.01, "%.3f" % ratios[2])
		mv.enlarge = true
	w.queue_free()
	await frames(3)

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	if "hinweis" in OS.get_cmdline_user_args():   # T391: nur die Bildzeile, in dem Fenster, mit dem gestartet wurde (1024x768, 512x512)
		await hinweis_part()
	else:
		for sd in [1337, 7, 42]:
			await world_part(sd)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func hinweis_part() -> void:
	if "ungedehnt" in OS.get_cmdline_user_args():   # enger Fall: Zeichenflaeche = Fensterpixel (keine canvas_items-Dehnung), Karte fuellt das 512-px-Fenster
		root.content_scale_mode = Window.CONTENT_SCALE_MODE_DISABLED
	if not await new_world(1337):
		check("Hinweis: Welt baut auf", false)
		return
	var sg: Segments = w.segments
	for i in range(-1, 2):
		for j in range(-1, 2):
			sg.visited["%d_%d" % [i, j]] = true
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	w.toggle_map()
	await frames(3)
	await key_press(KEY_G)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 90000:
		await frames(4)
		var ready = mv.world_cells.size() >= 9 and mv.world_cells.all(func(e): return not e["visited"] or e["land_cells"] > 0)
		if ready:
			break
	await frames(3)
	var win_h: float = mv.get_viewport_rect().size.y   # Zeichenflaeche (Canvas), nicht Fensterpixel
	var where := "innen" if win_h <= MapView.VIEW + 30.0 else "unten"
	await note_line("Hinweis", where)
	# die Karte bleibt lesbar: Beschriftung und Silhouette weiter im Bild (Pixel der Inselfarbe im Rahmen)
	var img := await shot()
	var land := 0
	for e in mv.world_cells:
		if e["visited"]:
			land += land_px(img, e["rect"])
	check("Hinweis: Karte unveraendert lesbar (Inselpixel im Rahmen > 20000)", land > 20000, "%d" % land)
