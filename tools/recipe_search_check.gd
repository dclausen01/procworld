extends SceneTree

## T497: Rezeptsuche. Echte Tasten (Buchstaben ohne Klick ins Feld), echte Maus, Bildproben bei 1280x720, 1920x1080 und 2560x1080.
## Die Erwartung kommt aus data/recipes.gd (Name + Kategorie, selbst geglaettet), nicht aus der Suchfunktion. Neues nur ueber find_child/get, damit der alte Stand rot wird.

var fails := 0
var w: Node
var ctx := {}

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: int, pressed: bool, ch := 0) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code as Key
	ev.physical_keycode = code as Key
	ev.unicode = ch
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: int, ch := 0) -> void:
	key(code, true, ch)
	await process_frame
	key(code, false)
	await process_frame

## Ein Zeichen so tippen, wie es die Tastatur schickt (Buchstabe/Ziffer/Leerzeichen mit echtem Tastencode).
func type(s: String) -> void:
	for i in s.length():
		var ch := s.unicode_at(i)
		var code := 0
		if ch >= 97 and ch <= 122:
			code = KEY_A + ch - 97
		elif ch >= 48 and ch <= 57:
			code = KEY_0 + ch - 48
		elif ch == 32:
			code = KEY_SPACE
		await tap(code, ch)
	await frames(2)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.06:
				n += 1
	return n

func pixels_of(c: CanvasItem) -> int:
	if not c.is_visible_in_tree():
		return 0
	var a := await shot()
	var was := c.modulate
	c.modulate = Color(was.r, was.g, was.b, 0.0)
	var b := await shot()
	c.modulate = was
	return diff(a, b)

## Glaetten wie ein Spieler es erwartet, unabhaengig vom Spielcode.
static func smooth(s: String) -> String:
	return s.to_lower().replace("ä", "ae").replace("ö", "oe").replace("ü", "ue").replace("ß", "ss")

## Erwartete Treffer aus den Rezeptdaten: im Baum sichtbar (T195) und Name oder Kategorie enthaelt jedes Wort.
func expected(q: String) -> Array[StringName]:
	var out: Array[StringName] = []
	for r: Dictionary in Recipes.menu():
		if GameUi.plan_hidden(r, ctx):
			continue
		var hay := smooth(str(r["name"])) + " " + smooth(str(GameUi.CAT_NAMES[GameUi.recipe_cat(r)]))
		var ok := true
		for word: String in smooth(q).split(" ", false):
			ok = ok and hay.contains(word)
		if ok:
			out.append(r["id"])
	return out

func shown_ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for c in w.ui._rows_box.find_children("Row_*", "Button", true, false):
		out.append(StringName(str(c.name).trim_prefix("Row_")))
	return out

func same(a: Array, b: Array) -> bool:
	var x := a.duplicate()
	var y := b.duplicate()
	x.sort()
	y.sort()
	return x == y

func field() -> LineEdit:
	return w.ui.find_child("RecipeSearch", true, false) as LineEdit

func clear_field() -> void:
	var f := field()
	if f != null:
		f.text = ""
		f.text_changed.emit("")
	await frames(2)

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	await frames(30)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.creatures.set_process(false)
	for r: Dictionary in Recipes.menu():   # die Bogen-Rezepte (Rundbogen-Fenster, Tor-Bogen) haengen an Fundstueck-Plaenen: freischalten, damit "bogen" etwas findet
		var u: Variant = r.get("unlock", {})
		if str(r["name"]).to_lower().contains("bogen") and typeof(u) == TYPE_DICTIONARY and StringName((u as Dictionary).get("art", &"")) == &"fundstueck":
			w.pois.funde[StringName(u["id"])] = true
	ctx = w.ui._ctx()
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		DisplayServer.window_set_size(size)
		root.size = size
		await frames(12)
		await body("%dx%d" % [size.x, size.y], size)
	print("RECIPE-SEARCH %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func body(s: String, size: Vector2i) -> void:
	var ui = w.ui
	# Bildzeit: UI-Code je Bild, Menue zu (laeuft auch im alten Stand, fuer den Vergleich vorher/nachher)
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		ui._process(0.016)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	print("INFO %s: UI-Code je Bild (Menue zu): %.1f us" % [s, us])
	check("%s: UI-Code je Bild (Menue zu) < 1,5 ms (Vorher/Nachher: INFO-Zeile)" % s, us < 1500.0, "%.1f us" % us)
	await tap(KEY_TAB)
	await frames(8)
	check("%s: Rezeptmenue offen" % s, ui.panel_open)
	var f := field()
	check("%s: Suchfeld RecipeSearch da, sichtbar, Platzhalter" % s, f != null and f.is_visible_in_tree() and f.placeholder_text == "Rezept suchen ...", "" if f == null else f.placeholder_text)
	if f == null:
		await tap(KEY_TAB)
		return
	# Lage: rechte Spalte, oberhalb der Karten, ueberdeckt keine Karte, ganz im Bild, eine Zeile hoch
	var fr := f.get_global_rect()
	var scroll_top: float = ui._scroll.get_global_rect().position.y
	var inv_right: float = ui._left.get_global_rect().end.x
	var hit_card := false
	for c in ui._rows_box.find_children("Row_*", "Button", true, false):
		hit_card = hit_card or fr.intersects((c as Control).get_global_rect())
	check("%s: Feld in der rechten Spalte, ueber den Karten, ueberdeckt keine, eine Zeile hoch, im Bild" % s, fr.position.x >= inv_right - 1.0 and fr.end.y <= scroll_top + 1.0 and not hit_card and fr.size.y <= 40.0 and Rect2(Vector2.ZERO, Vector2(size)).encloses(fr), "%s, Karten ab y %.0f" % [str(fr), scroll_top])
	var tree_ids := shown_ids()
	# Baum unveraendert bei leerem Feld
	check("%s: leeres Feld = Baum mit Gruppenkoepfen" % s, ui._rows_box.find_child("GroupHeader_*", true, false) != null and not tree_ids.is_empty(), "%d Karten" % tree_ids.size())
	# Tippen ohne Klick: Buchstaben landen im Feld, Treffer == Erwartung
	for q: String in ["bogen", "dach", "ue", "u", "licht", "dach schr", "BOGEN"]:
		await clear_field()
		await type(q.to_lower())
		var want := expected(q)
		var got: Array = ui.search_hits
		var rows := shown_ids()
		check("%s: Suche '%s' (getippt, ohne Klick): Feld, Treffer und Karten == Erwartung aus recipes.gd" % [s, q], f.text == q.to_lower() and same(got, want) and same(rows, want) and (not want.is_empty() or q == ""), "Feld '%s', %d Treffer, %d Karten, erwartet %d" % [f.text, got.size(), rows.size(), want.size()])
		if q == "dach" or q == "licht":
			var cats := {}
			for id in rows:
				cats[GameUi.recipe_cat(Recipes.find(id))] = true
			if q == "licht":
				check("%s: 'licht' findet die Kategorie Lichtquellen" % s, cats.has(&"lichtquellen") and rows.size() >= 2, str(cats.keys()))
	# Gross/Klein und Umlaut
	await clear_field()
	await type("ue")
	var ue: Array = ui.search_hits.duplicate()
	await clear_field()
	await tap(KEY_NONE, 0xFC)   # "ü" (nur Zeichen, keine Taste)
	var uml: Array = ui.search_hits.duplicate()
	check("%s: 'ü' liefert dieselben Treffer wie 'ue'" % s, f.text == "ü" and same(ue, uml) and not ue.is_empty(), "%d / %d" % [ue.size(), uml.size()])
	var uname: Array = Recipes.menu().filter(func(r: Dictionary) -> bool: return smooth(str(r["name"])).contains("ue") and not GameUi.plan_hidden(r, ctx))
	if not uname.is_empty():
		var uid: StringName = uname[0]["id"]
		await clear_field()
		await type("u")
		var a1: bool = ui.search_hits.has(uid)
		await clear_field()
		await type("ue")
		var a2: bool = ui.search_hits.has(uid)
		await clear_field()
		await type("t")
		await tap(KEY_NONE, 0xFC)
		await type("r")
		check("%s: 'u', 'ue' und 'tür' finden '%s'" % [s, uname[0]["name"]], a1 and a2 and ui.search_hits.has(uid) and f.text == "tür", "Feld '%s'" % f.text)
	# 0 Treffer
	await clear_field()
	await type("zzzz")
	var none := ui._rows_box.find_child("NoRecipeFound", true, false) as Label
	check("%s: 0 Treffer: Zeile 'Kein Rezept gefunden.'" % s, none != null and none.text == "Kein Rezept gefunden." and none.is_visible_in_tree() and ui.search_hits.is_empty() and shown_ids().is_empty(), "" if none == null else none.text)
	# Ausblendung (T195): ein Rezept ohne Plan ist auch kein Treffer
	var hidden_name := ""
	for r: Dictionary in Recipes.menu():
		if GameUi.plan_hidden(r, ctx):
			hidden_name = str(r["name"])
			break
	if hidden_name != "":
		await clear_field()
		await type(smooth(hidden_name).replace("-", " ").split(" ")[0])
		var leak := false
		for id in ui.search_hits:
			leak = leak or GameUi.plan_hidden(Recipes.find(id), ctx)
		check("%s: Rezept ohne Plan bleibt verborgen ('%s')" % [s, hidden_name], not leak and not shown_ids().has(StringName(str(Recipes.menu().filter(func(r): return str(r["name"]) == hidden_name)[0]["id"]))))
	# gesperrte Treffer grau mit Grund
	await clear_field()
	await type("stein")
	var locked_seen := 0
	var locked_ok := 0
	for id in ui.search_hits:
		var r := Recipes.find(id)
		if GameUi.is_locked(r, ctx):
			locked_seen += 1
			var reason := ui._rows_box.find_child("Reason_%s" % id, true, false) as Label
			var nm := ui._rows_box.find_child("Name_%s" % id, true, false) as Label
			if reason != null and reason.text == GameUi.state_text(r, w.inventory, ctx) and reason.text != "" and nm != null and nm.get_theme_color("font_color") == GameUi.COL_DIM:
				locked_ok += 1
	check("%s: gesperrte Treffer grau mit Grund wie im Baum" % s, locked_seen > 0 and locked_seen == locked_ok, "%d gesperrt, %d korrekt" % [locked_seen, locked_ok])
	# Bildprobe: Suche "dach"
	await clear_field()
	await type("dach")
	await frames(6)
	(await shot()).save_png("res://renders/t497_suche_%d.png" % size.x)
	var fp := await pixels_of(f)
	var first_px := 0
	if not ui.search_hits.is_empty():
		first_px = await pixels_of(ui._row_buttons[ui.search_hits[0]])
	check("%s: Feld und erste Trefferkarte im Bild (Pixel)" % s, fp >= 300 and first_px >= 300, "Feld %d px, Karte %d px" % [fp, first_px])
	var inside := true
	for id in ui.search_hits:
		var rr := (ui._row_buttons[id] as Control).get_global_rect()
		var vis: Rect2 = ui._scroll.get_global_rect()
		inside = inside and rr.position.x >= vis.position.x - 1.0 and rr.end.x <= vis.end.x + 1.0
	check("%s: Trefferkarten innerhalb der Spalte (3 Spalten, nichts abgeschnitten)" % s, inside)
	check("%s: Notiz nennt die Trefferzahl" % s, ui._detail.text == "%d Treffer" % ui.search_hits.size(), ui._detail.text)
	# Kuerzel bleiben aussen: B, E, Q, Ziffer tippen ins Feld, loesen nichts aus
	await clear_field()
	var sel: StringName = w.builder.selected
	var cur: StringName = w.hand.current
	var was_active: bool = w.builder.active
	await type("beq2")
	check("%s: B, E, Q und Ziffer stehen im Feld und loesen kein Kuerzel aus" % s, f.text == "beq2" and ui.panel_open and w.builder.selected == sel and w.hand.current == cur and w.builder.active == was_active, "Feld '%s'" % f.text)
	await tap(KEY_TAB)
	check("%s: Tab schliesst weiter und steht nicht im Feld" % s, not ui.panel_open and f.text == "beq2", "Feld '%s'" % f.text)
	# Neu oeffnen: leer
	await tap(KEY_TAB)
	await frames(4)
	check("%s: nach Neuoeffnen ist das Feld leer, Baum wie vorher" % s, ui.panel_open and f.text == "" and same(shown_ids(), tree_ids), "'%s', %d Karten" % [f.text, shown_ids().size()])
	# Esc: erst leeren, dann schliessen
	await type("dach")
	await tap(KEY_ESCAPE)
	check("%s: Esc leert die Suche, Menue bleibt offen" % s, ui.panel_open and f.text == "" and same(shown_ids(), tree_ids))
	await tap(KEY_ESCAPE)
	check("%s: zweites Esc schliesst" % s, not ui.panel_open)
	# Enter waehlt den ersten Treffer
	await tap(KEY_TAB)
	await frames(4)
	await type("boden")
	var first: StringName = ui.search_hits[0] if not ui.search_hits.is_empty() else &""
	var locked_first: bool = first != &"" and GameUi.is_locked(Recipes.find(first), ctx)
	await tap(KEY_ENTER)
	await frames(3)
	check("%s: Enter waehlt den ersten Treffer ('%s')" % [s, first], first != &"" and (w.builder.selected == first or locked_first) and (not ui.panel_open or locked_first), "gewaehlt %s" % str(w.builder.selected))
	if w.builder.active:
		await tap(KEY_B)
	if ui.panel_open:
		await tap(KEY_TAB)
	# Klick waehlt (echte Maus)
	await tap(KEY_TAB)
	await frames(4)
	await type("wand")
	var pick: StringName = &""
	for id in ui.search_hits:
		if not GameUi.is_locked(Recipes.find(id), ctx):
			pick = id
	if pick != &"":
		var btn := ui._row_buttons[pick] as Button
		var pos: Vector2 = root.get_final_transform() * btn.get_global_rect().get_center()
		for down in [true, false]:
			var ev := InputEventMouseButton.new()
			ev.button_index = MOUSE_BUTTON_LEFT
			ev.pressed = down
			ev.position = pos
			ev.global_position = pos
			Input.parse_input_event(ev)
			Input.flush_buffered_events()
			await frames(3)
		check("%s: Klick auf eine Trefferkarte waehlt sie ('%s')" % [s, pick], w.builder.selected == pick, str(w.builder.selected))
	if w.builder.active:
		await tap(KEY_B)
	if ui.panel_open:
		await tap(KEY_TAB)
