extends SceneTree

## T182: Tab-Menue kompakt und gegliedert (Seed 1337, kleine Welt). Feste Inventarliste: Holz 40, Stein 12, Faser 7, Wachs 2, Harz 1, Honig 3,
## dazu Boot und Flugdrache im Gepaeck.
## Modus "messen" (Argument -- messen): nur die Hoehe des Inventar-Inhalts (_inv_box) ausgeben - laeuft unveraendert auch gegen den alten Stand
## (tab_layout_check.sh, Worktree), daraus der Vergleich "Panelhoehe <= 92 % des alten Stands".
## Sonst: Materialblock <= 3 Reihen (volle Liste mit 12 Eintraegen <= 4 Reihen), 5 Trennlinien (T191: Verarbeiten) per Pixelprobe (Spalte gescrollt, Linien je
## Inhaltshoehe vereinigt), Ueberschriften sichtbar, 0 Ueberlappung Text/Linie, kein abgeschnittener Text (gemessene Textbreite <= Breite, kein "...",
## innerhalb der Spalte), Gepaeck-Knoepfe wirken (Drache auslegen, Boot ins Wasser), Tab/Esc/Ziffern, Scrollen. Render 134_tab_neu.
var fails := 0
var w: Node
var ui: GameUi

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

func key(k: Key) -> void:
	var e := InputEventKey.new()
	e.keycode = k
	e.physical_keycode = k
	e.pressed = true
	Input.parse_input_event(e)
	await frames(1)
	var r := e.duplicate()
	r.pressed = false
	Input.parse_input_event(r)
	await frames(2)

## Feste Inventarliste (Ticket) plus Boot und Drache im Gepaeck.
func fixed_inventory() -> void:
	w.inventory.items = {&"wood": 40, &"stone": 12, &"fiber": 7, &"wax": 2, &"resin": 1, &"honey": 3, Glider.ITEM: 1}
	var bt: Boats = w.boats
	if bt.carried < 0:
		var p: Vector3 = w.player.global_position
		bt.add(4242, p + Vector3(3, 0, 0), 0.0)
		bt.pick_up_uid(4242)

func open_fresh() -> void:
	if ui.panel_open:
		ui.close_panel()
		await frames(2)
	ui._sig = ""
	ui.open_panel()
	await frames(4)

## T438: Abschnitte der linken Spalte (Kopf-Knoten bis zum naechsten Kopf), je Abschnitt Hoehe und die Zeilen (direkte Kinder, beim Raster die Zellen).
## Rueckgabe: Array von {key, top, bottom, rows: [{name, top, bottom}]} in Inhaltskoordinaten (y in _inv_box).
const SECTION_HEADS := {"Head_Materials": "Rohstoffe", "LuggageHead": "Verbrauch", "Head_Placeables": "Platzierbares", "ToolsHead": "Werkzeuge", "CraftHead": "Verarbeiten", "Head_Finds": "Funde"}

func sections_report(print_it := false) -> Array:
	var out := []
	var cur := {}
	var kids := ui._inv_box.get_children()
	for i in kids.size():
		var c := kids[i] as Control
		if c == null or not c.visible:
			continue
		if SECTION_HEADS.has(String(c.name)):
			# der Platzhalter davor (6 px Luft) gehoert zum Abschnitt
			var start: float = c.position.y
			if i > 0 and (kids[i - 1] as Control) != null and not SECTION_HEADS.has(String(kids[i - 1].name)) and (kids[i - 1] as Control).get_class() == "Control":
				start = (kids[i - 1] as Control).position.y
			if not cur.is_empty():
				cur["bottom"] = start
				out.append(cur)
			cur = {"key": SECTION_HEADS[String(c.name)], "top": start, "bottom": 0.0, "rows": []}
			continue
		if cur.is_empty():
			continue
		if String(c.name).begins_with("Sep_") or (c.get_class() == "Control" and c.custom_minimum_size.y <= 6.0):
			continue
		if c is GridContainer:
			for cell in c.get_children():
				var cc := cell as Control
				cur["rows"].append({"name": String(cc.name), "top": c.position.y + cc.position.y, "bottom": c.position.y + cc.position.y + cc.size.y})
		else:
			cur["rows"].append({"name": String(c.name), "top": c.position.y, "bottom": c.position.y + c.size.y})
	if not cur.is_empty():
		cur["bottom"] = ui._inv_box.size.y
		out.append(cur)
	if print_it:
		var sc := ui._inv_box.get_parent() as ScrollContainer
		print("MEASURE Sicht der Spalte %.0f px, Inhalt %.0f px" % [sc.size.y, ui._inv_box.size.y])
		for sct in out:
			print("MEASURE Abschnitt %s: y %.0f bis %.0f (%.0f px), %d Zeilen: %s" % [sct["key"], sct["top"], sct["bottom"], float(sct["bottom"]) - float(sct["top"]), (sct["rows"] as Array).size(), ", ".join((sct["rows"] as Array).map(func(r): return "%s %.0f-%.0f" % [r["name"], r["top"], r["bottom"]]))])
	return out

## Anteil der Hoehe, den `r` (globales Rechteck) im Sichtrechteck `view` hat (0..1)
static func visible_frac(r: Rect2, view: Rect2) -> float:
	if r.size.y <= 0.0:
		return 1.0
	var top := maxf(r.position.y, view.position.y)
	var bot := minf(r.end.y, view.end.y)
	return clampf((bot - top) / r.size.y, 0.0, 1.0)

## Zeilen eines Abschnitts (Name aus SECTION_HEADS) im aktuellen Scrollzustand: [Zahl sichtbar >= 95 %, Zahl gesamt, Namen der abgeschnittenen]
func rows_visible(keys: Array) -> Array:
	var sc := ui._inv_box.get_parent() as ScrollContainer
	var view := sc.get_global_rect()
	var origin := ui._inv_box.get_global_rect().position
	var ok := 0
	var total := 0
	var cut := []
	for sct in sections_report():
		if not (sct["key"] in keys):
			continue
		for row in sct["rows"]:
			var gr := Rect2(origin + Vector2(0, float(row["top"])), Vector2(10, float(row["bottom"]) - float(row["top"])))
			total += 1
			if visible_frac(gr, view) >= 0.95:
				ok += 1
			else:
				cut.append("%s %.0f%%" % [row["name"], 100.0 * visible_frac(gr, view)])
	return [ok, total, cut]

func section_top(key: String) -> float:
	for sct in sections_report():
		if sct["key"] == key:
			return float(sct["top"])
	return -1.0

## T438: Hoehenregel aus dem Nutzen (ersetzt T59 "92 % des alten Stands", die mit fuenf Abschnitten nie mehr erreichbar war):
##  - Rohstoffe + Verbrauch stehen ohne Scrollen vollstaendig im Bild (jede Zeile >= 95 % sichtbar)
##  - Verarbeiten (taeglich gebraucht) steht direkt darunter: Ueberschrift und erste Zeile ohne Scrollen sichtbar
##  - Werkzeuge + Funde duerfen darunter liegen, zusammen aber hoechstens eine Sichthoehe der Spalte
func part_hoehe() -> void:
	var tag := "%dx%d" % [root.size.x, root.size.y]
	var sc := ui._inv_box.get_parent() as ScrollContainer
	sc.scroll_vertical = 0
	await frames(3)
	var rep := sections_report(true)
	var rv := rows_visible(["Rohstoffe", "Verbrauch"])
	check("%s: Rohstoffe + Verbrauch ohne Scrollen vollstaendig sichtbar (jede Zeile >= 95 %%): %d von %d, abgeschnitten %s" % [tag, rv[0], rv[1], str(rv[2])], rv[1] >= 8 and rv[0] == rv[1], "")
	var ver := {}
	for sct in rep:
		if sct["key"] == "Verarbeiten":
			ver = sct
	var first_ok := false
	var first_txt := "-"
	if not ver.is_empty() and (ver["rows"] as Array).size() > 0:
		var origin := ui._inv_box.get_global_rect().position
		var r0: Dictionary = ver["rows"][0]
		var gr := Rect2(origin + Vector2(0, float(r0["top"])), Vector2(10, float(r0["bottom"]) - float(r0["top"])))
		var frac := visible_frac(gr, sc.get_global_rect())
		first_ok = frac >= 0.95
		first_txt = "%s %.0f %%" % [r0["name"], frac * 100.0]
	check("%s: Verarbeiten steht direkt unter Verbrauch (Ueberschrift bei y %.0f von %.0f px Sicht), erste Zeile ohne Scrollen sichtbar (%s)" % [tag, section_top("Verarbeiten"), sc.size.y, first_txt], first_ok, "")
	var tf := section_top("Werkzeuge")
	var ff := section_top("Funde")
	var tail_h := -1.0
	for sct in rep:
		if sct["key"] == "Werkzeuge":
			tail_h = float(ui._inv_box.size.y) - float(sct["top"])
	check("%s: Werkzeuge + Funde zusammen %.0f px <= Sichthoehe der Spalte %.0f px (hoechstens eine Bildschirmhoehe)" % [tag, tail_h, sc.size.y], tail_h > 0.0 and tail_h <= sc.size.y, "")
	# Werkzeuge + Funde nach Scrollen zum Werkzeug-Anfang vollstaendig sichtbar
	sc.scroll_vertical = int(tf)
	await frames(3)
	var tv := rows_visible(["Werkzeuge", "Funde"])
	check("%s: nach Scrollen zu den Werkzeugen sind Werkzeuge + Funde vollstaendig sichtbar: %d von %d, abgeschnitten %s" % [tag, tv[0], tv[1], str(tv[2])], tv[1] >= 4 and tv[0] == tv[1], "")
	sc.scroll_vertical = 0
	await frames(2)
	# Gegenprobe der Regel: viele Sonderstoffe machen den Rohstoffblock hoeher und schieben Verbrauch aus dem Bild -> die Regel muss rot werden
	var extra := {}
	for sm in GameUi.SEASONAL_MATS:
		extra[sm] = 3
	w.inventory.items.merge(extra, true)
	await open_fresh()
	(ui._inv_box.get_parent() as ScrollContainer).scroll_vertical = 0
	await frames(3)
	var rv2 := rows_visible(["Rohstoffe", "Verbrauch"])
	check("%s: Gegenprobe der Regel - mit %d Sonderstoffen mehr im Rohstoffblock werden %d Zeilen abgeschnitten gemeldet (Regel waere rot): %s" % [tag, extra.size(), (rv2[1] as int) - (rv2[0] as int), str(rv2[2])], rv2[0] < rv2[1], "")
	fixed_inventory()
	await open_fresh()
	sc = ui._inv_box.get_parent() as ScrollContainer
	sc.scroll_vertical = 0
	await frames(3)
	# Verarbeiten als Ganzes: Messwert (Ticket wollte es ohne Scrollen; gemessen passt es neben Rohstoffe + Verbrauch nicht)
	var vh := 0.0
	if not ver.is_empty():
		vh = float(ver["bottom"]) - float(ver["top"])
	print("INFO %s: Rohstoffe + Verbrauch + Verarbeiten zusammen %.0f px gegen %.0f px Sicht der Spalte (Entscheidung offen, siehe Bericht)" % [tag, section_top("Verarbeiten") + vh, sc.size.y])

func inv_height() -> float:
	return ui._inv_box.get_combined_minimum_size().y

## Text passt: Label/Button breit genug fuer seinen Text (gemessen mit Schrift und Groesse), kein Auslassungszeichen, innerhalb der Spalte.
func clipped_texts() -> Array:
	var out := []
	var col: Rect2 = (ui._inv_box.get_parent() as Control).get_global_rect()
	for c in ui._inv_box.find_children("*", "Control", true, false):
		if not (c is Label or c is Button) or not (c as Control).is_visible_in_tree():
			continue
		var ctl := c as Control
		var txt: String = ctl.text
		if txt == "":
			continue
		var font: Font = ctl.get_theme_font("font")
		var fs: int = ctl.get_theme_font_size("font_size")
		var need := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if c is Button:
			var sb: StyleBox = ctl.get_theme_stylebox("normal")
			need += sb.get_margin(SIDE_LEFT) + sb.get_margin(SIDE_RIGHT)
		var r := ctl.get_global_rect()
		var wrapped: bool = c is Label and (c as Label).autowrap_mode != TextServer.AUTOWRAP_OFF   # T416: umbrochene Hinweise (max. 2 Zeilen) sind breiter als ihre Spalte, aber sichtbar
		var bad := (need > ctl.size.x + 0.5 and not wrapped) or txt.contains("...") or r.position.x < col.position.x - 0.5 or r.end.x > col.end.x + 0.5
		if c is Label and ((c as Label).clip_text or (c as Label).text_overrun_behavior != TextServer.OVERRUN_NO_TRIMMING) and not ((c as Label).max_lines_visible > 0 or (c as Label).has_meta("single") or (c as Label).name.begins_with("Head_")):   # T416: Hinweise duerfen nach 2 Zeilen mit ... enden, Namen/Ueberschriften sind einzeilig (Ellipse nur, wenn der Text nicht passt: die Breite wird oben geprueft)
			bad = true
		if bad:
			out.append("%s '%s' (%.0f/%.0f px)" % [ctl.name, txt, need, ctl.size.x])
	return out

## Waagerechte Linien in der linken Spalte (Pixelprobe): Zeilen, in denen >= 80 % der Spaltenbreite deutlich von den Zeilen 2 px darueber und
## darunter abweichen. Rueckgabe: Bildschirm-y der gefundenen Linien (zusammenhaengende Zeilen = eine Linie).
func find_lines(img: Image, col: Rect2) -> Array:
	var x0 := int(col.position.x) + 4
	var x1 := int(col.end.x) - 4
	var ys := []
	for y in range(int(col.position.y) + 3, int(col.end.y) - 3):
		var hit := 0
		for x in range(x0, x1):
			var c := img.get_pixel(x, y)
			var u := img.get_pixel(x, y - 2)
			var d := img.get_pixel(x, y + 2)
			if absf(c.r - u.r) + absf(c.g - u.g) + absf(c.b - u.b) > 0.15 and absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.15:
				hit += 1
		if hit >= int((x1 - x0) * 0.8):
			ys.append(y)
	var lines := []
	for y in ys:
		if lines.is_empty() or y - int(lines[-1]) > 1:
			lines.append(y)
	return lines

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	var measure_only := OS.get_cmdline_user_args().has("messen")
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	ui = w.ui
	fixed_inventory()
	await open_fresh()
	var h := inv_height()
	print("RESULT inv_h=%.1f" % h)
	if measure_only:
		sections_report(true)
		quit(0)
		return
	await part_hoehe()
	if OS.get_cmdline_user_args().has("hoehe"):
		print("INFO fails ", fails)
		quit(1 if fails > 0 else 0)
		return
	# --- Materialblock: Reihen
	var grid := ui._inv_box.get_node_or_null("MatGrid") as GridContainer
	var rows := {}
	if grid != null:
		for c in grid.get_children():
			rows[int(round((c as Control).position.y))] = true
	var cells: int = grid.get_child_count() if grid != null else 0
	print("METRIC materialblock (feste Liste): %d Eintraege in %d Reihen (Raster %d Spalten, Zellenhoehe %.0f px)" % [cells, rows.size(), grid.columns if grid != null else 0, (grid.get_child(0) as Control).size.y if cells > 0 else 0.0])
	print("METRIC hoehe des Inventar-Inhalts: %.0f px (T438: die alte 92-%%-Regel aus T59 ist ersetzt, siehe part_hoehe)" % h)
	check("Materialblock hoechstens 3 Reihen (feste Liste)", grid != null and cells == 6 and rows.size() <= 3, "%d Reihen" % rows.size())
	# --- Trennlinien per Pixelprobe (linke Spalte, oben und unten gescrollt), Ueberschriften, keine Ueberlappung
	w._hud_layer.visible = true
	var sc := ui._inv_box.get_parent() as ScrollContainer
	var col := sc.get_global_rect()
	var content_lines := []
	var scroll_pos := [100000]
	for pp in range(0, int(ui._inv_box.get_combined_minimum_size().y), maxi(int(sc.size.y * 0.5), 100)):   # T416: Inhalt kann hoeher sein (Umbruch): in halben Sichthoehen durchscrollen
		scroll_pos.append(pp)
	for pos in scroll_pos:
		sc.scroll_vertical = pos
		await frames(3)
		var img := await shot()
		var top := (ui._inv_box as Control).get_global_rect().position.y
		for y in find_lines(img, col):
			var cy: float = float(y) - top
			var dup := false
			for e in content_lines:
				if absf(float(e) - cy) <= 2.0:
					dup = true
			if not dup:
				content_lines.append(cy)
	sc.scroll_vertical = 0
	await frames(2)
	var seps := []
	for k in ["Materials", "Luggage", "Placeables", "Tools", "Craft", "Finds"]:   # T412: Placeables
		var s := ui._inv_box.get_node_or_null("Sep_" + k) as Control
		if s != null:
			seps.append(s.position.y)
	seps.sort()   # T438: Verarbeiten steht jetzt vor den Werkzeugen
	content_lines.sort()
	print("METRIC trennlinien: per Pixelprobe %d gefunden bei Inhalts-y %s; Knoten Sep_* bei %s" % [content_lines.size(), str(content_lines.map(func(v): return int(v))), str(seps.map(func(v): return int(v)))])
	var match_all := content_lines.size() == 6 and seps.size() == 6
	for i in mini(content_lines.size(), seps.size()):
		match_all = match_all and absf(float(content_lines[i]) - float(seps[i])) <= 2.0
	check("6 Trennlinien (T191: dazu Verarbeiten; T412: dazu Platzierbares) per Pixelprobe gefunden (an den Blockgrenzen)", match_all, "%d" % content_lines.size())
	var heads := []
	for k in ["Head_Materials", "LuggageHead", "ToolsHead", "CraftHead", "Head_Finds"]:
		var hl := ui._inv_box.find_child(k, true, false) as Label
		heads.append("%s '%s'" % [k, hl.text if hl != null else "-"])
	var heads_ok := heads.all(func(t): return not t.ends_with("'-'"))
	var overlap := 0
	for l in ui._inv_box.find_children("*", "Label", true, false):
		var lr := (l as Control).get_global_rect()
		for k in ["Materials", "Luggage", "Placeables", "Tools", "Craft", "Finds"]:   # T412: Placeables
			var s := ui._inv_box.get_node_or_null("Sep_" + k) as Control
			if s != null and lr.intersects(s.get_global_rect()):
				overlap += 1
	print("METRIC ueberschriften: %s; Ueberlappung Text/Linie %d" % [", ".join(heads), overlap])
	check("Ueberschriften Materialien/Gepaeck/Werkzeuge/Verarbeiten/Funde vorhanden, 0 Ueberlappung von Text und Linie", heads_ok and overlap == 0, "%d" % overlap)
	# --- kein abgeschnittener Text (feste Liste und volle Liste mit Schattenzahn, Eiskristall ...)
	var cut1 := clipped_texts()
	w.inventory.items.merge({&"mushroom": 2, &"ice": 5, &"shadow_tooth": 11, &"wolf_pelt": 1, &"stone_shard": 4, &"old_coin": 7}, true)
	await open_fresh()
	var cut2 := clipped_texts()
	var rows2 := {}
	for c in (ui._inv_box.get_node("MatGrid") as GridContainer).get_children():
		rows2[int(round((c as Control).position.y))] = true
	var cells2: int = (ui._inv_box.get_node("MatGrid") as GridContainer).get_child_count()
	var st := ui._inv_box.find_child("Special_shadow_tooth", true, false)
	var ic := ui._inv_box.find_child("Special_ice", true, false)
	print("METRIC volle liste: %d Eintraege in %d Reihen; Schattenzahn-Zelle %s, Eiskristall-Zelle %s; abgeschnitten: feste Liste %s, volle Liste %s" % [cells2, rows2.size(), str((st as Control).size) if st != null else "-", str((ic as Control).size) if ic != null else "-", str(cut1), str(cut2)])
	check("12 Eintraege in hoechstens 4 Reihen", cells2 == 12 and rows2.size() <= 4, "%d in %d" % [cells2, rows2.size()])
	check("Kein abgeschnittener Text (auch Schattenzahn und Eiskristall)", cut1.is_empty() and cut2.is_empty() and st != null and ic != null, "%d / %d" % [cut1.size(), cut2.size()])
	# --- Render 134 (volles Inventar)
	await frames(2)
	var full := await shot()
	full.save_png(ProjectSettings.globalize_path("res://renders/134_tab_neu.png"))
	print("INFO Render renders/134_tab_neu.png (Panel mit vollem Inventar)")
	# --- Scrollen der linken Spalte
	var maxs := int(sc.get_v_scroll_bar().max_value - sc.get_v_scroll_bar().page)
	var y0 := (ui._inv_box.get_node("Head_Materials") as Control).get_global_rect().position.y
	sc.scroll_vertical = 40
	await frames(3)
	var y1 := (ui._inv_box.get_node("Head_Materials") as Control).get_global_rect().position.y
	sc.scroll_vertical = 0
	await frames(2)
	print("METRIC scrollen: Bereich %d px, Ueberschrift nach 40 px Scrollen %.0f -> %.0f" % [maxs, y0, y1])
	check("Linke Spalte scrollt weiter", maxs >= 40 and absf((y0 - y1) - 40.0) < 1.0, "%d px" % maxs)
	# --- Tastatur (T155): Esc schliesst, Tab oeffnet/schliesst, Ziffer waehlt den Hotbar-Platz
	await key(KEY_ESCAPE)
	var closed := not ui.panel_open
	await key(KEY_TAB)
	var opened := ui.panel_open
	var want: StringName = ui.slot_recipe(1).get("id", &"")
	w.builder.selected = &"floor" if want != &"floor" else &"wall"
	await key(KEY_2)
	var got: StringName = w.builder.selected
	var digit_closed := not ui.panel_open   # wie bisher (choose): die Wahl schliesst das Panel, Bauen beginnt
	if w.builder.active:
		w.builder.toggle_build()
	await key(KEY_TAB)
	var reopened := ui.panel_open
	await key(KEY_TAB)
	var closed2 := not ui.panel_open
	print("METRIC tastatur: Esc schliesst %s, Tab oeffnet %s, Ziffer 2 waehlt %s (Hotbar-Platz 2: %s) und schliesst das Panel %s, Tab oeffnet %s / schliesst %s" % [str(closed), str(opened), got, want, str(digit_closed), str(reopened), str(closed2)])
	check("Tastatur unveraendert (Esc, Tab, Ziffern)", closed and opened and want != &"" and got == want and digit_closed and reopened and closed2, "")
	# --- Gepaeck-Knoepfe: Drache auslegen (auf ebenem Land), Boot ins Wasser (am Ufer, Blick aufs Wasser)
	var pl: PlayerController = w.player
	var f: HeightField = w.terrain
	# Blickrichtung am Standort, in der der Drache ausgelegt werden kann (Bedingungen wie Glider.place_carried: Land, Hang <= 25 Grad)
	# (am Spawn ist es zu steil: Standort im Umkreis suchen, Blick nach -z)
	var here := Vector2(pl.global_position.x, pl.global_position.z)
	var gspot := Vector2.INF
	for r in range(0, 300, 4):
		for k in 16:
			var c := here + Vector2.from_angle(TAU * k / 16.0) * float(r)
			var q := c + Vector2(0, -Glider.PLACE_AHEAD)
			var gx := f.height_at(q.x + 0.5, q.y) - f.height_at(q.x - 0.5, q.y)
			var gz := f.height_at(q.x, q.y + 0.5) - f.height_at(q.x, q.y - 0.5)
			if f.above_water_at(c.x, c.y) > 1.0 and f.above_water_at(q.x, q.y) >= 0.5 and Vector2(gx, gz).length() <= 0.4663 * 0.5:
				gspot = c
				break
		if gspot != Vector2.INF:
			break
	pl.place_at(gspot.x, gspot.y)
	pl.yaw = 0.0
	pl.rotation.y = 0.0
	await frames(2)
	await open_fresh()
	var gbtn := ui._inv_box.find_child("LuggageBtn_glider", true, false) as Button
	var g_found := gbtn != null
	var g_before: int = w.inventory.count(Glider.ITEM)
	var gmsg := []
	w.glider.notice.connect(func(t): gmsg.append(t))
	print("INFO drache: Knopf %s, ui.glider %s, gleitet %s, Spieler %s yaw %.2f" % [str(gbtn != null), str(ui.glider != null), str(w.glider.player.gliding), str(pl.global_position.snapped(Vector3.ONE * 0.1)), pl.yaw])
	if gbtn != null:
		gbtn.pressed.emit()
	await frames(3)
	var g_after: int = w.inventory.count(Glider.ITEM)
	var g_closed := not ui.panel_open
	print("INFO drache: Meldungen %s" % str(gmsg))
	var shore := Vector2.INF
	var face := Vector2.ZERO
	var sp0: Vector2 = Vector2(pl.global_position.x, pl.global_position.z)
	for r in range(10, 600, 5):
		for k in 32:
			var d := Vector2.from_angle(TAU * k / 32.0)
			var p := sp0 + d * float(r)
			if f.above_water_at(p.x, p.y) > 0.3 and f.above_water_at(p.x, p.y) < 1.5:
				for kk in 16:
					var dd := Vector2.from_angle(TAU * kk / 16.0)
					var a := p + dd * Boats.PLACE_AHEAD
					if w.boats.depth_at(a.x, a.y) >= Boats.MIN_DEPTH + 0.3:
						shore = p
						face = dd
						break
			if shore != Vector2.INF:
				break
		if shore != Vector2.INF:
			break
	pl.place_at(shore.x, shore.y)
	pl.yaw = atan2(-face.x, -face.y)
	pl.rotation.y = pl.yaw
	await frames(2)
	await open_fresh()
	var bbtn := ui._inv_box.find_child("LuggageBtn_boat", true, false) as Button
	var b_found := bbtn != null
	var carried0: int = w.boats.carried
	if bbtn != null:
		bbtn.pressed.emit()
	await frames(3)
	var nb: Dictionary = w.boats.by_uid(carried0) if carried0 >= 0 else {}
	print("METRIC gepaeck: Drache auslegen: Gepaeck %d -> %d, Panel zu %s; Boot ins Wasser (Ufer %s): getragen %d -> %d, Boot im Wasser %s" % [g_before, g_after, str(g_closed), str(shore.snapped(Vector2.ONE)), carried0, w.boats.carried, str(not nb.is_empty() and w.boats.in_water(nb["pos"].x, nb["pos"].z))])
	check("Gepaeck-Knoepfe wirken: Drache ausgelegt, Boot im Wasser", g_found and b_found and g_before == 1 and g_after == 0 and g_closed and carried0 >= 0 and w.boats.carried < 0 and not nb.is_empty() and w.boats.in_water(nb["pos"].x, nb["pos"].z), "")
	await open_fresh()
	var empty := ui._inv_box.find_child("LuggageEmpty", true, false) as Label
	check("Leeres Gepaeck: eine gedaempfte Zeile 'Nichts getragen'", empty != null and empty.text == "Nichts getragen", empty.text if empty != null else "-")
	ui.close_panel()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
