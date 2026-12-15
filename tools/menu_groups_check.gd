extends SceneTree

## T446: Baumenue: "baubar zuerst" mit Zaehler, Kosten als Materialfarb-Chips, feste Untergruppen je Stufe (Feld cat im Rezept).
## Alles im gerenderten Bild bzw. ueber echte Eingaben (Input.parse_input_event: Mausklick, Tab, Enter), Erwartungen aus data/recipes.gd.
## Aufruf ueber tools/menu_groups_check.sh.
var fails := 0
## Reihenfolge und Namen der Untergruppen laut Ticket T446 (nicht aus game_ui.gd, damit die Pruefung auch am alten Stand laeuft und dort rot wird)
const CAT_ORDER: Array[StringName] = [&"moebel", &"landwirtschaft", &"lichtquellen", &"bauen", &"sonstiges"]
const CAT_NAMES := {&"moebel": "Moebel", &"landwirtschaft": "Landwirtschaft", &"lichtquellen": "Lichtquellen", &"bauen": "Bauen", &"sonstiges": "Sonstiges"}

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key(code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code as Key
		ev.physical_keycode = code as Key
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func click(p: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = p
	mv.global_position = p
	Input.parse_input_event(mv)
	Input.flush_buffered_events()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = p
		ev.global_position = p
		ev.pressed = pressed
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func txt(ui: GameUi, n: String) -> String:
	var l := ui._panel.find_child(n, true, false)
	return (l as Label).text if l is Label else "<fehlt %s>" % n

## Rezepte der Stufe in Quellreihenfolge (data/recipes.gd), Gruppen in fester Reihenfolge
func stage_rows(ui: GameUi, st: int) -> Array:
	var out := []
	for r in Recipes.menu():
		if Unlocks.stage(r) == st and not GameUi.plan_hidden(r, ui._ctx()):
			out.append(r)
	return out

## Erwartung unabhaengig von GameUi.is_buildable: Kosten gegen die Inventarzahlen (Werkbank steht neben dem Spieler)
func cost_ok(r: Dictionary, inv: Inventory) -> bool:
	for m: StringName in r["cost"]:
		if inv.count(m) < int(r["cost"][m]):
			return false
	return true

func expected_groups(ui: GameUi, st: int, inv: Inventory, first_ok: bool) -> Array:
	var res := []
	var rows := stage_rows(ui, st)
	for cat: StringName in CAT_ORDER:
		var g := rows.filter(func(r): return StringName(r.get("cat", &"sonstiges")) == cat)
		if g.is_empty():
			continue
		var ok := g.filter(func(r): return first_ok and cost_ok(r, inv))
		var rest := g.filter(func(r): return not (first_ok and cost_ok(r, inv)))
		res.append({"cat": cat, "ids": (ok + rest).map(func(r): return r["id"]), "ok": ok.size()})
	return res

## Zeilen je Untergruppe im Layout (Knotenreihenfolge der Spalte), Zeilen nach y sortiert gegen die Knotenreihenfolge geprueft
func shown_groups(ui: GameUi, st: int) -> Array:
	var col := ui._rows_box.find_child("Stage_%d" % st, true, false) as Control
	var res := []
	for c in col.get_children():
		if str(c.name).begins_with("CatHead_"):
			res.append({"head": str(c.name).substr(8), "ids": []})
		elif str(c.name).begins_with("Row_") and not res.is_empty():
			(res[-1]["ids"] as Array).append(StringName(str(c.name).substr(4)))
	return res

func ys_ascending(ui: GameUi, ids: Array) -> bool:
	var last := -1e9
	for id in ids:
		var b := ui._row_buttons.get(id) as Button
		if b == null or b.get_global_rect().position.y <= last:
			return false
		last = b.get_global_rect().position.y
	return true

func hue_dist(a: Color, b: Color) -> float:
	var d := absf(a.h - b.h) * 360.0
	return minf(d, 360.0 - d)

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 10.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var b: Builder = w.builder
	var player: PlayerController = w.player
	var ui: GameUi = w.ui
	var inv: Inventory = w.inventory
	var f: HeightField = w.terrain
	var S0: Dictionary = w.ruins.sites[0]
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-120, 121, 8):
		for ox in range(-120, 121, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-8, 9, 2):
				for qx in range(-8, 9, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < best_span and lo > f.water_level + 3.0 and Vector2(S0["pos"].x - px, S0["pos"].z - pz).length() > 40.0:
				best_span = hi - lo
				best = Vector2(px, pz)
	var h := f.height_at(best.x, best.y)
	inv.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	player.place_at(best.x, best.y + 3.0)
	var ub := b.place(&"workbench", Vector3(best.x, h, best.y), 0)
	player.place_at(best.x, best.y + 3.0)
	check("Ausgangslage: Werkbank steht", ub > 0, "uid %d" % ub)
	w._hud_layer.visible = true

	# ---------------- 1. baubar zuerst + Zaehler (Inventar: nur Holz 3, Faser 1, Stein 4)
	inv.items = {&"wood": 3, &"fiber": 1, &"stone": 4}
	key(KEY_TAB)
	await frames(5)
	check("Tab oeffnet das Panel", ui.panel_open, "offen %s" % ui.panel_open)
	var exp := expected_groups(ui, 1, inv, true)
	var got := shown_groups(ui, 1)
	var rows1 := stage_rows(ui, 1)
	var n_ok := 0
	for g in exp:
		n_ok += int(g["ok"])
	print("METRIC Stufe 1: %d Rezepte, %d baubar, Gruppen %s" % [rows1.size(), n_ok, str(exp.map(func(g): return "%s=%d" % [g["cat"], g["ids"].size()]))])
	check("baubar zuerst: je Untergruppe stehen die Zeilen in erwarteter Reihenfolge (baubar zuerst, sonst Quellreihenfolge)", got.size() == exp.size() and range(exp.size()).all(func(i): return got[i]["ids"] == exp[i]["ids"]), "Bild %s | erwartet %s" % [str(got.map(func(g): return g["ids"])), str(exp.map(func(g): return g["ids"]))])
	check("baubar zuerst: die Zeilen stehen im Bild von oben nach unten in dieser Reihenfolge (y aufsteigend)", exp.all(func(g): return ys_ascending(ui, g["ids"])), "")
	check("Zaehler Kopfzeile: '%d von %d baubar'" % [n_ok, rows1.size()], txt(ui, "GroupBuildable_1") == "%d von %d baubar" % [n_ok, rows1.size()], txt(ui, "GroupBuildable_1"))
	var reason_ok := rows1.filter(func(r): return txt(ui, "Reason_%s" % r["id"]) == "Baubar").size()
	check("Zaehler = Anzahl der Zeilen mit 'Baubar' (Werkbank in Reichweite wirkt: nicht nur Kosten)", reason_ok == n_ok and n_ok >= 3, "%d Zeilen 'Baubar', Zaehler %d" % [reason_ok, n_ok])
	var must := [&"chair", &"torch", &"stonefloor"]
	var first_in_group := true
	for id in must:
		for g in exp:
			if (g["ids"] as Array).has(id):
				first_in_group = first_in_group and (g["ids"] as Array).find(id) < int(g["ok"])
	check("Stuhl, Fackel, Steinboden stehen im baubaren Teil ihrer Gruppe (vor allen nicht baubaren)", first_in_group, "")
	var sig_cnt: String = txt(ui, "GroupBuildable_0")
	print("METRIC Stufe 0: %s" % sig_cnt)

	# ---------------- Stabilitaet: nichts baubar -> Quellreihenfolge; ein Material holen -> nur diese Zeile rueckt
	inv.items = {}
	await frames(4)
	exp = expected_groups(ui, 1, inv, true)
	got = shown_groups(ui, 1)
	var plain := []
	for cat: StringName in CAT_ORDER:
		var g := rows1.filter(func(r): return StringName(r.get("cat", &"sonstiges")) == cat).map(func(r): return r["id"])
		if not g.is_empty():
			plain.append(g)
	check("nichts baubar: Kopf '0 von %d baubar', alle Zeilen in der Quellreihenfolge" % rows1.size(), txt(ui, "GroupBuildable_1") == "0 von %d baubar" % rows1.size() and got.map(func(g): return g["ids"]) == plain, "%s | %s" % [txt(ui, "GroupBuildable_1"), str(got.map(func(g): return g["ids"]))])
	var cand := rows1.filter(func(r): return (r["cost"] as Dictionary).size() == 1 and int(r["cost"].values()[0]) == 1)
	var pick: Dictionary = cand[0] if not cand.is_empty() else {}
	var pm: StringName = (pick["cost"] as Dictionary).keys()[0] if not pick.is_empty() else &"wood"
	inv.add(pm, 1)   # ein Material "geholt"
	await frames(4)
	got = shown_groups(ui, 1)
	var after_ids := []
	for g in got:
		after_ids.append_array(g["ids"])
	var exp_after := expected_groups(ui, 1, inv, true)
	var moved_up := false
	for g in got:
		if (g["ids"] as Array).has(pick.get("id", &"")):
			moved_up = (g["ids"] as Array)[0] == pick.get("id", &"") or (g["ids"] as Array).find(pick["id"]) < int(exp_after.filter(func(e): return str(e["cat"]) == g["head"].substr(g["head"].find("_") + 1))[0]["ok"])
	var others_after := after_ids.filter(func(i): return i != pick.get("id", &""))
	var others_plain := []
	for g in plain:
		others_plain.append_array(g)
	others_plain = others_plain.filter(func(i): return i != pick.get("id", &""))
	var buildable_now := rows1.filter(func(r): return cost_ok(r, inv)).map(func(r): return r["id"])
	var others_rest := others_after.filter(func(i): return not buildable_now.has(i))
	var others_rest_plain := others_plain.filter(func(i): return not buildable_now.has(i))
	check("ein Material geholt (%s): '%s' rueckt in seiner Gruppe nach oben, die uebrigen behalten ihre relative Reihenfolge" % [pm, pick.get("id", "?")], not pick.is_empty() and moved_up and others_rest == others_rest_plain and txt(ui, "GroupBuildable_1") == "%d von %d baubar" % [buildable_now.size(), rows1.size()], "%s | Zaehler %s" % [str(buildable_now), txt(ui, "GroupBuildable_1")])

	# ---------------- 2. Chips
	inv.items = {&"wood": 2, &"fiber": 0, &"stone": 0}   # Leiter: 2 Holz stimmt, Faser fehlt
	await frames(4)
	var two := rows1.filter(func(r): return (r["cost"] as Dictionary).size() == 2 and (r["cost"] as Dictionary).has(&"wood") and (r["cost"] as Dictionary).has(&"fiber"))
	var cr: Dictionary = two[0]
	var cid: StringName = cr["id"]
	var rowb: Button = ui._row_buttons[cid]
	ui._scroll.ensure_control_visible(rowb)
	await frames(3)
	var rr := Rect2i(rowb.get_global_rect())
	var chips := rowb.find_children("Chip_%s_*" % cid, "PanelContainer", true, false)
	check("Chips: %s (%s) hat je Materialsorte einen Chip" % [cid, str(cr["cost"])], chips.size() == (cr["cost"] as Dictionary).size() and chips.size() == 2, "%d Chips" % chips.size())
	var img: Image = root.get_viewport().get_texture().get_image()
	var bgc := img.get_pixel(rr.end.x - 6, rr.position.y + rr.size.y / 2)
	var info := []
	var boxes := {}
	if rowb.find_child("Chips_%s" % cid, true, false) != null:
		var crow := Rect2i((rowb.find_child("Chips_%s" % cid, true, false) as Control).get_global_rect()).grow(2)   # nur die Chip-Reihe (das Teilesymbol der Karte hat Holzfarbe)
		for m: StringName in cr["cost"]:
			var want: Color = GameUi.MAT_COLORS[m]
			var x0 := 1 << 30
			var x1 := -1
			var y0 := 1 << 30
			var y1 := -1
			var cnt := 0
			for y in range(crow.position.y, crow.end.y):
				for x in range(crow.position.x, crow.end.x):
					var c := img.get_pixel(x, y)
					if absf(c.r - want.r) < 0.03 and absf(c.g - want.g) < 0.03 and absf(c.b - want.b) < 0.03:
						cnt += 1
						x0 = mini(x0, x)
						x1 = maxi(x1, x)
						y0 = mini(y0, y)
						y1 = maxi(y1, y)
			boxes[m] = {"n": cnt, "r": Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1), "hue": hue_dist(want, bgc)}
			info.append("%s: %d Pixel in %s, Farbton-Abstand zur Zeile %.0f Grad" % [m, cnt, str(boxes[m]["r"]), boxes[m]["hue"]])
		print("METRIC ", " | ".join(info))
		var ms: Array = (cr["cost"] as Dictionary).keys()
		var ra: Rect2i = boxes[ms[0]]["r"]
		var rb: Rect2i = boxes[ms[1]]["r"]
		check("Chips im Bild: je Materialfarbe >= 40 Pixel, Farbton-Abstand zur uebrigen Zeile >= 20 Grad", ms.all(func(m): return boxes[m]["n"] >= 40 and boxes[m]["hue"] >= 20.0), "; ".join(info))
		check("Chips einzeilig: beide Chips auf gleicher Hoehe (+-1 px), nebeneinander, je <= 20 px hoch", absi(ra.position.y - rb.position.y) <= 1 and absi(ra.end.y - rb.end.y) <= 1 and (ra.end.x <= rb.position.x or rb.end.x <= ra.position.x) and ra.size.y <= 20 and rb.size.y <= 20, "%s / %s" % [str(ra), str(rb)])
		check("Chips ganz innerhalb der Zeile (nicht abgeschnitten)", rr.encloses(ra) and rr.encloses(rb), "Zeile %s" % str(rr))
		var chip_rects := chips.map(func(c): return Rect2i((c as Control).get_global_rect()))
		check("Chips: Knoten-Rechtecke liegen in der Zeile und haben Text '<Menge> <Name>'", chip_rects.all(func(q): return rr.encloses(q)) and chips.all(func(c): return ((c as Node).get_child(0) as Label).text.split(" ").size() == 2 and ((c as Node).get_child(0) as Label).text.split(" ")[0].is_valid_int()), str(chips.map(func(c): return ((c as Node).get_child(0) as Label).text)))
		# Mangel: Chip der fehlenden Faser heller umrandet, Reason bleibt lesbar (Herstellen nicht per disabled versteckt)
		var short_chip := rowb.find_child("Chip_%s_fiber" % cid, true, false) as PanelContainer
		var ok_chip := rowb.find_child("Chip_%s_wood" % cid, true, false) as PanelContainer
		var sbs := (short_chip.get_theme_stylebox("panel") as StyleBoxFlat).border_color
		var sbo := (ok_chip.get_theme_stylebox("panel") as StyleBoxFlat).border_color
		var cp := Rect2i(short_chip.get_global_rect())
		var edge := img.get_pixel(cp.position.x, cp.position.y + cp.size.y / 2)
		check("fehlende Menge: Chip heller umrandet (im Bild), vollstaendiger nicht", edge.get_luminance() > 0.85 and sbs != sbo and not rowb.disabled, "Randpixel Luma %.2f, Rahmen %s gegen %s" % [edge.get_luminance(), str(sbs), str(sbo)])
		var rs := rowb.find_child("Reason_%s" % cid, true, false) as Label
		var rsr := Rect2i(rs.get_global_rect())
		var light := 0
		for y in range(rsr.position.y, rsr.end.y):
			for x in range(rsr.position.x, mini(rsr.end.x, rsr.position.x + 160)):
				if img.get_pixel(x, y).get_luminance() > 0.35:
					light += 1
		check("Reason-Text weiter lesbar (Text '%s', helle Schriftpixel im Bild)" % rs.text, rs.text.begins_with("Fehlt") and light >= 60 and rr.encloses(rsr), "%d Pixel" % light)
		# Zeilenhoehe heute (Icon+Zahl) gegen jetzt: Inhaltshoehe der Karte
		var vb := chips[0].get_parent().get_parent() as Container
		var chiprow := chips[0].get_parent() as Control
		var old_row := ui._cost_row(cr, 12, 11, true)
		vb.add_child(old_row)
		await frames(2)
		var h_old := old_row.get_combined_minimum_size().y
		var h_new := chiprow.get_combined_minimum_size().y
		vb.remove_child(old_row)
		old_row.queue_free()
		check("Zeilenhoehe: Chip-Reihe hoechstens +4 px gegen Icon+Zahl-Reihe", h_new - h_old <= 4.0, "heute %.1f px, jetzt %.1f px (%+.1f)" % [h_old, h_new, h_new - h_old])
		check("Karte: Inhalt passt in die Karte (Karte %d px, Inhalt %.0f px)" % [rr.size.y, vb.get_combined_minimum_size().y], vb.get_combined_minimum_size().y <= rr.size.y, "")
		var colw := (ui._rows_box.find_child("Stage_1", true, false) as Control).size.x
		var pw := ui._panel.get_global_rect().size.x
		check("Spalte Stufe 1 nicht breiter als ihr Drittel des Panels (Chips verbreitern nichts)", colw <= pw / float(GameUi.TREE_COLUMNS) + 2.0, "Spalte %.0f px, Panel %.0f px" % [colw, pw])

	else:
		check("Chip-Reihe (Chips_<id>) vorhanden", false, "Knoten fehlt")
	# ---------------- 3. Untergruppen in Stufe 1
	inv.items = {&"wood": 3, &"fiber": 1, &"stone": 4}
	await frames(4)
	exp = expected_groups(ui, 1, inv, true)
	got = shown_groups(ui, 1)
	var want_heads := exp.map(func(g): return CAT_NAMES[g["cat"]])
	var head_texts := []
	for c in (ui._rows_box.find_child("Stage_1", true, false) as Control).get_children():
		if str(c.name).begins_with("CatHead_"):
			head_texts.append(((c as Node).get_child(1) as Label).text)
	check("Stufe 1: Koepfe in fester Reihenfolge, nur nicht leere", head_texts == want_heads and want_heads.size() >= 4, "%s" % str(head_texts))
	var counts := got.map(func(g): return (g["ids"] as Array).size())
	check("Stufe 1: Zeilen je Gruppe aus recipes.gd abgeleitet, Summe = alle Rezepte der Stufe, kein Kopf leer", counts == exp.map(func(g): return g["ids"].size()) and counts.reduce(func(a, c): return a + c, 0) == rows1.size() and counts.all(func(c): return c > 0), "%s = %d" % [str(counts), rows1.size()])
	check("Kategorie als Feld cat in jedem Menue-Rezept (nicht aus der UI geraten)", Recipes.menu().all(func(r): return CAT_NAMES.has(StringName(r.get("cat", &""))) ), str(Recipes.menu().filter(func(r): return not CAT_NAMES.has(StringName(r.get("cat", &"")))).map(func(r): return r["id"])))

	# ---------------- Einklappen per echtem Mausklick
	if ui._rows_box.find_child("CatToggle_1_%s" % str(exp[0]["cat"]), true, false) != null:
		var cat0: String = str(exp[0]["cat"])
		var tg := ui._rows_box.find_child("CatToggle_1_%s" % cat0, true, false) as Button
		ui._scroll.ensure_control_visible(tg)
		await frames(3)
		var ids0: Array = exp[0]["ids"]
		var next_head := ui._rows_box.find_child("CatHead_1_%s" % str(exp[1]["cat"]), true, false) as Control
		var y_next_before := next_head.get_global_rect().position.y
		click(tg.get_global_rect().get_center())
		await frames(4)
		var tg2 := ui._rows_box.find_child("CatToggle_1_%s" % cat0, true, false) as Button
		var head2 := ui._rows_box.find_child("CatHead_1_%s" % cat0, true, false) as Control
		var next2 := ui._rows_box.find_child("CatHead_1_%s" % str(exp[1]["cat"]), true, false) as Control
		var gone := ids0.all(func(i): return ui._panel.find_child("Row_%s" % i, true, false) == null)
		var gap := next2.get_global_rect().position.y - head2.get_global_rect().end.y
		check("Klick auf den Klappknopf '%s': Zeilen weg, Kopf bleibt, Knopf zeigt '+', Zeilenzahl steht da" % cat0, gone and head2 != null and tg2.text == "+" and txt(ui, "CatCount_1_%s" % cat0) == "(%d)" % ids0.size(), "weg %s, Zahl %s" % [gone, txt(ui, "CatCount_1_%s" % cat0)])
		check("Folgegruppen ruecken nach (Luecke zum naechsten Kopf <= 8 px, Kopf liegt hoeher)", gap <= 8.0 and next2.get_global_rect().position.y < y_next_before - 10.0, "Luecke %.1f px, Kopf von y %.0f auf %.0f" % [gap, y_next_before, next2.get_global_rect().position.y])
		check("Fokus bleibt auf dem Klappknopf", root.gui_get_focus_owner() == tg2, str(root.gui_get_focus_owner().name if root.gui_get_focus_owner() != null else "<keiner>"))
		var shot := root.get_viewport().get_texture().get_image()
		shot.save_png("res://renders/t446_eingeklappt.png")
		click(tg2.get_global_rect().get_center())
		await frames(4)
		got = shown_groups(ui, 1)
		check("wieder aufklappen: alle Zeilen und ihre Reihenfolge wie zuvor", got.map(func(g): return g["ids"]) == exp.map(func(g): return g["ids"]), str(got.map(func(g): return g["ids"].size())))

	else:
		check("Klappknopf der Untergruppe (CatToggle_1_<cat>) vorhanden", false, "Knoten fehlt")
	# ---------------- Tastatur (Tab schaltet das Panel um; im Panel laufen Fokus und Pfeile, wie heute)
	key(KEY_ESCAPE)
	await frames(3)
	key(KEY_TAB)
	await frames(4)
	if ui._rows_box.find_child("GroupToggle_0", true, false) != null and ui._rows_box.find_child("CatToggle_0_%s" % CAT_ORDER.filter(func(c): return stage_rows(ui, 0).any(func(r): return StringName(r.get("cat", &"sonstiges")) == c))[0], true, false) != null:
		var up_seq := []
		for k in 40:
			var fo := root.gui_get_focus_owner()
			up_seq.append(str(fo.name) if fo != null else "<keiner>")
			if str(up_seq[-1]) == "GroupToggle_0":
				break
			key(KEY_UP)
			await frames(1)
		print("METRIC Pfeil-hoch-Folge ab Menueeinstieg: %s" % str(up_seq))
		var cat_first0: StringName = CAT_ORDER.filter(func(c): return stage_rows(ui, 0).any(func(r): return StringName(r.get("cat", &"sonstiges")) == c))[0]
		var ids_first0: Array = expected_groups(ui, 0, inv, true)[0]["ids"]
		var down_seq := []
		for k in 2:
			key(KEY_DOWN)
			await frames(1)
			var fo2 := root.gui_get_focus_owner()
			down_seq.append(str(fo2.name) if fo2 != null else "<keiner>")
		print("METRIC Pfeil-runter von GroupToggle_0: %s" % str(down_seq))
		check("Tastatur: vom Stufen-Klappknopf runter erst zum Gruppenknopf, dann zur ersten Zeile dieser Gruppe", up_seq[-1] == "GroupToggle_0" and down_seq[0] == "CatToggle_0_%s" % cat_first0 and down_seq[1] == "Row_%s" % ids_first0[0], "hoch %s, runter %s, erste Zeile erwartet Row_%s" % [str(up_seq), str(down_seq), ids_first0[0]])
		key(KEY_UP)
		await frames(1)
		var ctg := ui._rows_box.find_child("CatToggle_0_%s" % cat_first0, true, false) as Button
		check("Tastatur: Fokus steht auf dem Gruppenschalter", root.gui_get_focus_owner() == ctg, str(root.gui_get_focus_owner().name if root.gui_get_focus_owner() != null else "<keiner>"))
		var nrows_before := ui._row_buttons.size()
		key(KEY_ENTER)
		await frames(4)
		var ctg2 := ui._rows_box.find_child("CatToggle_0_%s" % cat_first0, true, false) as Button
		var nrows_mid := ui._row_buttons.size()
		check("Enter auf Gruppenschalter klappt ein (Zeilen weg), Fokus bleibt auf dem Schalter", nrows_mid == nrows_before - ids_first0.size() and ctg2.text == "+" and root.gui_get_focus_owner() == ctg2, "Zeilen %d -> %d (Gruppe %d)" % [nrows_before, nrows_mid, ids_first0.size()])
		key(KEY_ENTER)
		await frames(4)
		check("Enter nochmal klappt wieder auf, Fokus bleibt", ui._row_buttons.size() == nrows_before and root.gui_get_focus_owner() == ui._rows_box.find_child("CatToggle_0_%s" % cat_first0, true, false), "Zeilen %d" % ui._row_buttons.size())

	else:
		check("Gruppenschalter in Stufe 0 vorhanden", false, "Knoten fehlt")
	# ---------------- kleines Fenster 640x480
	var res := Vector2i(640, 480)
	root.size = res
	await frames(6)
	ui._sig = ""
	ui._refresh(true)
	await frames(3)
	var tf := root.get_final_transform()
	var scr: Rect2 = tf * ui._scroll.get_global_rect()
	var bad := []
	var shown_heads := 0
	var img2: Image = root.get_viewport().get_texture().get_image()
	for hn in ["CatHeader_1_moebel", "CatHeader_1_bauen"]:
		var hl := ui._rows_box.find_child(hn, true, false) as Label
		if hl == null:
			continue
		ui._scroll.ensure_control_visible(hl)
		await frames(3)
		img2 = root.get_viewport().get_texture().get_image()
		var hr: Rect2i = Rect2i((tf * hl.get_global_rect()))
		hl.modulate.a = 0.0   # Vergleichsbild ohne die Schrift (Platz bleibt)
		await frames(3)
		var ref_img: Image = root.get_viewport().get_texture().get_image()
		hl.modulate.a = 1.0
		await frames(3)
		img2 = root.get_viewport().get_texture().get_image()
		var px := 0
		for y in range(maxi(hr.position.y, 0), mini(hr.end.y, res.y)):
			for x in range(maxi(hr.position.x, 0), mini(hr.end.x, res.x)):
				var ca := img2.get_pixel(x, y)
				var cb := ref_img.get_pixel(x, y)
				if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.25:
					px += 1
		shown_heads += 1
		if px < 60 or not Rect2i(Vector2i.ZERO, res).encloses(hr):
			bad.append("%s %d Pixel %s" % [hn, px, str(hr)])
	check("640x480: Gruppenkoepfe ganz im Fenster, je >= 60 Schriftpixel", shown_heads == 2 and bad.is_empty(), str(bad))
	var rowb2: Button = ui._row_buttons[cid]
	ui._scroll.ensure_control_visible(rowb2)
	await frames(3)
	img2 = root.get_viewport().get_texture().get_image()
	var rr2: Rect2 = tf * rowb2.get_global_rect()
	var chips2 := rowb2.find_children("Chip_%s_*" % cid, "PanelContainer", true, false)
	var chips_in := chips2.all(func(c): return rr2.grow(0.5).encloses(tf * (c as Control).get_global_rect()))
	print("INFO Bildgroesse %s, Zeile %s, Chips %s" % [str(img2.get_size()), str(rr2), str(chips2.map(func(c): return tf * (c as Control).get_global_rect()))])
	var cpx := 0
	for m: StringName in cr["cost"]:
		var want2: Color = GameUi.MAT_COLORS[m]
		for y in range(maxi(int(rr2.position.y), 0), mini(int(rr2.end.y), res.y)):
			for x in range(maxi(int(rr2.position.x), 0), mini(int(rr2.end.x), res.x)):
				var c := img2.get_pixel(x, y)
				if absf(c.r - want2.r) < 0.03 and absf(c.g - want2.g) < 0.03 and absf(c.b - want2.b) < 0.03:
					cpx += 1
	check("640x480: Chips ganz in der Zeile, im Bild vorhanden, kein horizontaler Ueberlauf", chips_in and chips2.size() == 2 and cpx >= 20 and scr.encloses(rr2.grow(-1.0)) and ui._scroll.get_h_scroll_bar().max_value <= ui._scroll.get_h_scroll_bar().page + 1.0, "%d Chip-Pixel, Zeile %s, h-Scroll max %.0f / Seite %.0f" % [cpx, str(rr2), ui._scroll.get_h_scroll_bar().max_value, ui._scroll.get_h_scroll_bar().page])
	img2.save_png("res://renders/t446_640.png")
	root.size = Vector2i(1280, 720)
	await frames(3)
	ui._scroll.scroll_vertical = 0
	await frames(3)
	root.get_viewport().get_texture().get_image().save_png("res://renders/t446_menu.png")
	print("INFO fails %d" % fails)
	quit(1 if fails > 0 else 0)
