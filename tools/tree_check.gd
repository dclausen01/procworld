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
	check("T37 vier Gruppen als Spalten", cols == ["Stage_0", "Stage_1", "Stage_2", "Stage_3"], str(cols))
	var pr := Rect2i(ui._panel.get_global_rect())
	var heads_ok := true
	for st in 4:
		var hd := ui._panel.find_child("GroupHeader_%d" % st, true, false) as Label
		heads_ok = heads_ok and hd != null and hd.is_visible_in_tree() and pr.encloses(Rect2i(hd.get_global_rect()))
	check("T37 Gruppenkoepfe sichtbar im Panel", heads_ok and Rect2i(0, 0, 1280, 720).encloses(pr), "Panel %s" % str(pr))
	check("T37 Stufe 0 und 1 frei (Werkbank in der Naehe)", txt(ui, "GroupStatus_0") == "frei" and txt(ui, "GroupStatus_1") == "frei" and txt(ui, "Reason_stonefloor") == "Baubar", "%s | %s | %s" % [txt(ui, "GroupStatus_0"), txt(ui, "GroupStatus_1"), txt(ui, "Reason_stonefloor")])
	check("T37 Stufe 2 frei (Plan gefunden), Zaehler 1/2", txt(ui, "GroupStatus_2") == "frei" and txt(ui, "Reason_towerwall") == "Baubar" and txt(ui, "FundCount") == "Fundstuecke: 1/2", "%s | %s | %s" % [txt(ui, "GroupStatus_2"), txt(ui, "Reason_towerwall"), txt(ui, "FundCount")])
	check("T37 Stufe 3 gesperrt mit Grund", txt(ui, "GroupStatus_3") == "Fundstueck fehlt: Alte Werkzeugkiste" and txt(ui, "Reason_timberwall") == "Gesperrt: Fundstueck fehlt: Alte Werkzeugkiste", "%s | %s" % [txt(ui, "GroupStatus_3"), txt(ui, "Reason_timberwall")])
	# alle 14 Karten ohne Scrollen sichtbar?
	var sr := Rect2i(ui._scroll.get_global_rect())
	var visible_cards := 0
	for id in ui._row_buttons:
		if sr.encloses(Rect2i((ui._row_buttons[id] as Button).get_global_rect())):
			visible_cards += 1
	check("T37 alle Karten im Panel ohne Scrollen sichtbar", visible_cards == ui._row_buttons.size(), "%d von %d Karten vollstaendig im Scrollbereich %s" % [visible_cards, ui._row_buttons.size(), str(sr)])
	var hb := Rect2i(ui._hotbar.get_global_rect())
	check("T37 Panel ueberlappt die Hotbar nicht", pr.end.y <= hb.position.y, "Panel-Unterkante %d, Hotbar-Oberkante %d" % [pr.end.y, hb.position.y])
	w._hud_layer.visible = true
	var img: Image = await (func():
		await frames(4)
		return root.get_viewport().get_texture().get_image()).call()
	img.save_png("res://renders/23_techtree.png")
	key(KEY_ESCAPE)
	await frames(2)
	check("T37 Esc schliesst, Maus wieder gefangen", not ui.panel_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "offen %s, mouse_mode %d" % [ui.panel_open, Input.mouse_mode])
	quit(1 if fails > 0 else 0)
