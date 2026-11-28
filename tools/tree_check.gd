extends SceneTree

## T37: Tech-Tree im Panel in der echten Spielszene (Xvfb/Vulkan): Tab, Gruppen als Spalten, Grundtexte ueber Knotennamen,
## Render 23_techtree (Werkbank in der Naehe, Plan gefunden, Werkzeugkiste fehlt). Aufruf ueber tools/tree_check.sh.
var fails := 0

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
		root.push_input(ev)

func txt(ui: GameUi, n: String) -> String:
	var l := ui._panel.find_child(n, true, false)
	return (l as Label).text if l is Label else "<fehlt %s>" % n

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
	var pois: Pois = w.pois
	w.inventory.items = {&"wood": 12, &"stone": 9, &"fiber": 4}
	var f: HeightField = w.terrain
	var S0: Dictionary = w.ruins.sites[0]
	# flache Stelle abseits der Ruinen fuer die Werkbank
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
	# Zustand: Werkbank gebaut und Spieler daneben, Plan gefunden (E an der Ruine), Werkzeugkiste fehlt
	var inv_backup: Dictionary = w.inventory.items.duplicate()
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	player.place_at(best.x, best.y + 3.0)
	var ub := b.place(&"workbench", Vector3(best.x, h, best.y), 0)
	player.global_position = S0["relic"] + Vector3(0.5, -1.2, 0)
	key(KEY_E)
	player.place_at(best.x, best.y + 3.0)
	w.inventory.items = inv_backup
	check("T37 Ausgangslage: Werkbank, Plan", ub > 0 and pois.funde.size() == 1 and not pois.funde.has(&"alte_werkzeugkiste"), "Werkbank uid %d, Funde %s" % [ub, str(pois.funde.keys())])
	# Tab: Panel auf
	key(KEY_TAB)
	await frames(5)
	check("T37 Tab oeffnet das Panel (echter Maus-Modus frei)", ui.panel_open and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "offen %s, mouse_mode %d" % [ui.panel_open, Input.mouse_mode])
	var cols := ui._rows_box.get_children().map(func(c): return str(c.name))
	var want_cols := []
	for r in Recipes.list():
		if GameUi.plan_hidden(r, ui._ctx()):
			continue   # T195: Zeilen ohne gefundenen Plan (und ihre Gruppe) erscheinen nicht
		var stn := "Stage_%d" % Unlocks.stage(r)
		if not want_cols.has(stn):
			want_cols.append(stn)
	want_cols.sort_custom(func(x, y): return int(x.substr(6)) < int(y.substr(6)))
	check("T37/T195 je Stufe mit sichtbarer Zeile eine Gruppe (aus den Rezepten abgeleitet, Trophaeen als Stufe 8)", cols == want_cols and cols.has("Stage_8"), str(cols))
	var pr := Rect2i(ui._panel.get_global_rect())
	var sc := ui._scroll
	var vp := Rect2i(sc.get_global_rect())
	# Gruppenkoepfe: an jeder Scrollstelle ist fuer jede sichtbare Gruppe ihr Titel zu sehen - als eigener Kopf im Sichtbereich oder im klebenden Streifen
	var bar := sc.get_v_scroll_bar()
	var heads_ok := true
	var stops := []
	var max_v: float = maxf(bar.max_value - bar.page, 0.0)
	for k in 6:
		sc.scroll_vertical = int(max_v * k / 5.0)
		await frames(2)
		var shown: Array = ui.update_sticky()
		var miss := []
		for c in ui._rows_box.get_children():
			var cr := Rect2i((c as Control).get_global_rect())
			var hd := c.find_child("GroupHeader_*", true, false) as Label
			if cr.end.y <= vp.position.y or cr.position.y >= vp.end.y - int(hd.size.y):
				continue   # Gruppe gar nicht im Bild (T195: oder nur ihr oberster Rand unten angeschnitten - der Kopf kommt erst beim Weiterscrollen)
			var own := vp.encloses(Rect2i(hd.get_global_rect()))
			if not own and not shown.has(hd.text):
				miss.append("%s Spalte %s Kopf %s Sicht %s" % [hd.text, str(cr), str(Rect2i(hd.get_global_rect())), str(vp)])
		stops.append("%d:%s" % [sc.scroll_vertical, "ok" if miss.is_empty() else str(miss)])
		heads_ok = heads_ok and miss.is_empty()
	print("METRIC koepfe beim scrollen: %s" % ", ".join(stops))
	check("T37 Gruppenkoepfe sichtbar im Panel (an 6 Scrollstellen jede sichtbare Gruppe mit Titel, eigener Kopf oder klebender Kopf)", heads_ok and Rect2i(0, 0, 1280, 720).encloses(pr), "Panel %s" % str(pr))
	# Pixelprobe nach dem Scrollen: der Streifen traegt Schrift
	sc.scroll_vertical = int(max_v * 0.5)
	await frames(3)
	var shown_mid: Array = ui.update_sticky()
	w._hud_layer.visible = true
	await frames(3)
	var img_s: Image = root.get_viewport().get_texture().get_image()
	var sr2 := Rect2i(ui._sticky.get_global_rect())
	var txt_px := 0
	for y in range(sr2.position.y, sr2.end.y):
		for x in range(sr2.position.x, sr2.end.x):
			var c2 := img_s.get_pixel(x, y)
			if c2.get_luminance() > 0.55:
				txt_px += 1
	print("METRIC klebende koepfe bei Scrollstelle %d: %s, %d helle Schriftpixel im Streifen %s" % [sc.scroll_vertical, str(shown_mid), txt_px, str(sr2)])
	check("T166-Nachtrag Pixelprobe nach dem Scrollen: Koepfe im Streifen sichtbar (Schrift im Bild)", not shown_mid.is_empty() and txt_px > 60, "%d Pixel" % txt_px)
	sc.scroll_vertical = 0
	await frames(2)
	check("T37 Stufe 0 und 1 frei (Werkbank in der Naehe)", txt(ui, "GroupStatus_0") == "frei" and txt(ui, "GroupStatus_1") == "frei" and txt(ui, "Reason_stonefloor") == "Baubar", "%s | %s | %s" % [txt(ui, "GroupStatus_0"), txt(ui, "GroupStatus_1"), txt(ui, "Reason_stonefloor")])
	var want_cnt := "Fundstuecke: %d/%d" % [pois.funde.size(), Funde.ALL.size()]
	check("T37 Stufe 2 frei (Plan gefunden), Zaehler n/Funde.ALL.size()", txt(ui, "GroupStatus_2") == "frei" and txt(ui, "Reason_towerwall") == "Baubar" and txt(ui, "FundCount") == want_cnt and pois.funde.size() == 1, "%s | %s | %s (erwartet %s)" % [txt(ui, "GroupStatus_2"), txt(ui, "Reason_towerwall"), txt(ui, "FundCount"), want_cnt])
	check("T37/T195 Stufe 3 (Werkzeugkiste fehlt) gar nicht im Menue: keine Gruppe, keine Zeile", ui._rows_box.find_child("GroupStatus_3", true, false) == null and ui._panel.find_child("Reason_timberwall", true, false) == null, "")
	# Trophaeen beim Oeffnen eingeklappt
	var trophy_ids := Recipes.list().filter(func(r): return Unlocks.stage(r) == Unlocks.STAGE_TROPHY).map(func(r): return r["id"])
	var none_shown := trophy_ids.all(func(id): return not ui._row_buttons.has(id))
	check("T166-Nachtrag Trophaeen-Gruppe beim Oeffnen eingeklappt (Knopf '+', keine Karte)", none_shown and txt(ui, "GroupCollapsed_8") != "<fehlt GroupCollapsed_8>" and (ui._panel.find_child("GroupToggle_8", true, false) as Button).text == "+", "%s" % txt(ui, "GroupCollapsed_8"))
	# alle Karten erreichbar (Scrollen erlaubt): jede Karte laesst sich vollstaendig in den Sichtbereich holen; zuerst eingeklappt, dann aufgeklappt
	var reach := func() -> Array:
		var okn := 0
		for id in ui._row_buttons:
			var btn := ui._row_buttons[id] as Button
			sc.ensure_control_visible(btn)
			await frames(1)
			if Rect2i(sc.get_global_rect()).grow(1).encloses(Rect2i(btn.get_global_rect())):
				okn += 1
		return [okn, ui._row_buttons.size()]
	var r1: Array = await reach.call()
	(ui._panel.find_child("GroupToggle_8", true, false) as Button).pressed.emit()
	await frames(3)
	var all_trophy := trophy_ids.all(func(id): return ui._row_buttons.has(id))
	var r2: Array = await reach.call()
	print("METRIC karten erreichbar: eingeklappt %d/%d, aufgeklappt %d/%d (Trophaeen %s)" % [r1[0], r1[1], r2[0], r2[1], str(trophy_ids)])
	check("T37 alle Karten im Panel erreichbar (Scrollen erlaubt), eingeklappt und aufgeklappt", r1[0] == r1[1] and r2[0] == r2[1] and r2[1] == Recipes.list().filter(func(r): return not GameUi.plan_hidden(r, ui._ctx())).size(), "%d/%d, %d/%d" % [r1[0], r1[1], r2[0], r2[1]])
	check("T166-Nachtrag aufgeklappt: alle fuenf Trophaeen-Module stehen da", trophy_ids.size() == 5 and all_trophy, str(trophy_ids))
	pr = Rect2i(ui._panel.get_global_rect())
	var hb := Rect2i(ui._hotbar.get_global_rect())
	check("T37 Panel ueberlappt die Hotbar nicht", pr.end.y <= hb.position.y, "Panel-Unterkante %d, Hotbar-Oberkante %d" % [pr.end.y, hb.position.y])
	sc.scroll_vertical = int(maxf(bar.max_value - bar.page, 0.0))
	await frames(3)
	ui.update_sticky()
	await frames(3)
	root.get_viewport().get_texture().get_image().save_png("res://renders/118_baumodus_trophaeen.png")
	print("INFO Render renders/118_baumodus_trophaeen.png (ganz unten, Trophaeen aufgeklappt, klebende Koepfe)")
	# Gegenprobe Zaehler: zwei Fundstuecke -> 2/5
	pois.funde[&"alte_werkzeugkiste"] = true
	ui._sig = ""
	ui._refresh(true)
	await frames(2)
	check("Gegenprobe: mit zwei Fundstuecken zeigt der Zaehler 2/%d" % Funde.ALL.size(), txt(ui, "FundCount") == "Fundstuecke: 2/%d" % Funde.ALL.size(), txt(ui, "FundCount"))
	pois.funde.erase(&"alte_werkzeugkiste")
	ui._sig = ""
	ui._refresh(true)
	sc.scroll_vertical = 0
	await frames(2)
	w._hud_layer.visible = true
	var img: Image = await (func():
		await frames(4)
		return root.get_viewport().get_texture().get_image()).call()
	img.save_png("res://renders/23_techtree.png")
	key(KEY_ESCAPE)
	await frames(2)
	check("T37 Esc schliesst, Maus wieder gefangen", not ui.panel_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "offen %s, mouse_mode %d" % [ui.panel_open, Input.mouse_mode])
	quit(1 if fails > 0 else 0)
