extends SceneTree

## T416: Tab-Menue - linke Spalte gedeckelt, Textumbruch, mehr Platz fuer Rezepte. Eine Fenstergroesse je Lauf (vom Skript gewaehlt: 1280x720, 1024x768, 640x480).
## Argument --messen: nur die Zahlen als "MEASURE ..." ausgeben (laeuft unveraendert am alten Stand; daraus tools/fixtures/tab_width_2965.txt).
## Breite der linken Spalte im BILD: Laenge der Trennlinie "Sep_Materials" (Farbe SEP_COL) in der Zeile des Knotens, Pixel gezaehlt.
## Hinweise: Zeilenzahl je Label aus der Schrift (get_line_count), Rezeptname/Knopf einzeilig. Rand: Pixel des Panelinhalts im 3-px-Band an der Kante
## (Bild mit Inhalt gegen Bild ohne Inhalt), Ecken ausgenommen.
var fails := 0
var w: Node
var ui: GameUi
const FIXTURE := "res://tools/fixtures/tab_width_2965.txt"
const SEP := Color(0.62, 0.86, 1.0, 0.55)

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

func rect_px(c: Control) -> Rect2i:
	var t := root.get_final_transform()
	var r := c.get_global_rect()
	return Rect2i(Vector2i(t * r.position), Vector2i(t * r.end - t * r.position))

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.solo_path = "user://t416_check.json"
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		check("Welt startet", false, "")
		quit(1)
		return
	ui = w.ui
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.inventory.items = {&"wood": 40, &"stone": 12, &"fiber": 7, &"wax": 2, &"resin": 1, &"honey": 3, Glider.ITEM: 1}
	ui._sig = ""
	ui.open_panel()
	await frames(6)
	var win := root.get_visible_rect().size
	var wpx := Vector2(root.size)   # Fenster in Pixeln (die Zeichenflaeche ist bei canvas_items immer ~1280 breit)
	var img := await shot()
	var P := rect_px(ui._panel)
	var inv_scroll: Control = ui._inv_box.get_parent()
	var left: Control = inv_scroll.get_parent()
	# --- Breite der linken Spalte im Bild (Trennlinie)
	var sep := ui._inv_box.find_child("Sep_Materials", true, false) as Control
	var sr := rect_px(sep)
	var panel_w := P.size.x
	left.modulate.a = 0.0   # Bild ohne die linke Spalte: ihre Pixel = Unterschied (Text, Reihen, Linien, Scrollbalken), daraus Breite von links nach rechts
	var no_left := await shot()
	left.modulate.a = 1.0
	var best := 0
	var minx := 100000
	var maxx := -1
	for yy in range(P.position.y + 8, P.end.y - 8):
		for x in range(P.position.x + 12, mini(P.position.x + int(panel_w * 0.6), img.get_width())):
			if _dev(img, no_left, x, yy, 0.05) > 0:
				minx = mini(minx, x)
				maxx = maxi(maxx, x)
	if maxx >= 0:
		best = maxx - minx + 1
	var left_px := best
	var left_node := rect_px(left).size.x
	# --- Hinweiszeilen: Zeilen je Label der linken Spalte
	var max_lines := 0
	var worst := ""
	var wide := 0
	var col := ui._inv_box.get_global_rect()
	for c in ui._inv_box.find_children("*", "Label", true, false):
		var l := c as Label
		if not l.is_visible_in_tree() or l.text == "":
			continue
		var lines := mini(l.get_line_count(), l.max_lines_visible if l.max_lines_visible > 0 else 99) if l.autowrap_mode != TextServer.AUTOWRAP_OFF else 1
		var font: Font = l.get_theme_font("font")
		var fs: int = l.get_theme_font_size("font_size")
		var need := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if l.autowrap_mode == TextServer.AUTOWRAP_OFF and need > l.size.x + 0.5:
			wide += 1   # einzeilig, aber breiter als sein Platz: schiebt die Spalte oder wird abgeschnitten
		if lines > max_lines:
			max_lines = lines
			worst = "%s '%s'" % [l.name, l.text]
	# --- Rezeptspalten
	var stage_w := []
	for s in ui._rows_box.get_children():
		if s.name.begins_with("Stage_"):
			stage_w.append(int(rect_px(s).size.x))
	var long_name := ""
	var long_need := 0.0
	var long_have := 0.0
	var cut_names := 0
	for n in ui._rows_box.find_children("Name_*", "Label", true, false):
		var l := n as Label
		var font: Font = l.get_theme_font("font")
		var need := font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x
		if need > l.size.x + 0.5:
			cut_names += 1
		if need > long_need:
			long_need = need
			long_have = l.size.x
			long_name = l.text
	# --- Rand: Inhalt gegen Bild ohne Inhalt
	var outer: Control = ui._panel.get_child(0)
	outer.visible = false
	var bare := await shot()
	outer.visible = true
	await frames(2)
	var touch := 0
	var band := 3
	for yy in range(P.position.y + 12, P.end.y - 12):
		for k in band:
			touch += _dev(img, bare, P.position.x + 1 + k, yy) + _dev(img, bare, P.end.x - 2 - k, yy)
	for xx in range(P.position.x + 12, P.end.x - 12):
		for k in band:
			touch += _dev(img, bare, xx, P.position.y + 1 + k) + _dev(img, bare, xx, P.end.y - 2 - k)
	var inside := P.position.x >= 0 and P.position.y >= 0 and P.end.x <= wpx.x and P.end.y <= wpx.y
	var tag := "%dx%d" % [int(wpx.x), int(wpx.y)]
	print("MEASURE ", tag, " links_bild=", left_px, " links_knoten=", left_node, " panel=", panel_w, " stage=", stage_w, " max_zeilen=", max_lines, " breit=", wide, " bild_x=", minx, "..", maxx, " knoten_x=", rect_px(left).position.x, "..", rect_px(left).end.x)
	if "--messen" in OS.get_cmdline_user_args():
		var f := FileAccess.open("res://tools/fixtures/tab_width_measure_%s.txt" % tag, FileAccess.WRITE)
		f.store_string("%s links=%d panel=%d stage=%s\n" % [tag, left_px, panel_w, ",".join(stage_w.map(func(v): return str(v)))])
		f.close()
		quit(0)
		return
	var cap := 460 if wpx.x >= 1280 else int(0.38 * panel_w)
	var cap_txt := "<= 460 px" if wpx.x >= 1280 else "<= 38 %% der Panelbreite (%d px)" % int(0.38 * panel_w)
	check("%s: linke Spalte im Bild %d px (%s); Panel %d px, Anteil %.1f %%" % [tag, left_px, cap_txt, panel_w, 100.0 * left_px / panel_w], left_px > 0 and left_px <= cap and left_px <= int(0.38 * panel_w) + 0, "")
	check("%s: Hinweiszeilen hoechstens 2 Zeilen (laengste: %d, %s), keine Zeile breiter als ihr Platz (%d)" % [tag, max_lines, worst, wide], max_lines <= 2 and wide == 0, "")
	check("%s: Rezeptnamen einzeilig und ohne Abschneiden (laengster '%s' %.0f von %.0f px, abgeschnitten: %d)" % [tag, long_name, long_need, long_have, cut_names], cut_names == 0, "")
	var base := _baseline(tag)
	var ok_w := not base.is_empty() and stage_w.size() == base.size()
	var ratios := []
	if ok_w:
		for i in stage_w.size():
			ratios.append(float(stage_w[i]) / float(base[i]))
			ok_w = ok_w and float(stage_w[i]) >= 1.25 * float(base[i])
	check("%s: Rezeptspalten %s px gegen Stand 2965 %s px: Faktoren %s (>= 1,25)" % [tag, str(stage_w), str(base), str(ratios.map(func(v): return snappedf(v, 0.01)))], ok_w, "")
	check("%s: kein Text beruehrt den Panelrand (%d Pixel im 3-px-Band), Panel im Fenster (%s)" % [tag, touch, str(P)], touch == 0 and inside, "")
	# linke Spalte scrollt weiter
	var sc := inv_scroll as ScrollContainer
	check("%s: linke Spalte scrollt (Inhalt %d px, Sicht %d px, Scrollbalken-Modus %s), Hoehe unveraendert (Panel %d px)" % [tag, int(ui._inv_box.get_combined_minimum_size().y), int(sc.size.y), str(sc.vertical_scroll_mode), int(ui._panel.size.y)], sc.vertical_scroll_mode != ScrollContainer.SCROLL_MODE_DISABLED and int(ui._panel.size.y) == int(ui.panel_size_for(root.get_visible_rect().size).y), "")
	img.save_png("res://docs/bilder/t416_%s.png" % tag)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func _dev(a: Image, b: Image, x: int, y: int, thr := 0.06) -> int:
	if x < 0 or y < 0 or x >= a.get_width() or y >= a.get_height():
		return 0
	var p := a.get_pixel(x, y)
	var q := b.get_pixel(x, y)
	return 1 if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > thr else 0

func _baseline(tag: String) -> Array:
	var out := []
	for line in FileAccess.get_file_as_string(FIXTURE).split("\n"):
		if line.begins_with(tag + " "):
			for part in line.split(" "):
				if part.begins_with("stage="):
					for v in part.substr(6).split(","):
						out.append(int(v))
	return out
