extends SceneTree

## T32: UI in der echten Szene (Xvfb/Vulkan): Bilder, echter Maus-Modus, Eingabe ueber Tastenevents.
## Aufruf ueber tools/ui_check.sh. Schreibt Bilder nach renders/.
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

func luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(maxi(n, 1))

func diff_in(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				n += 1
	return n

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.inventory.items.clear()
	w.inventory.add(&"wood", 7)
	w.inventory.add(&"stone", 2)
	w.inventory.add(&"fiber", 1)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await frames(4)
	var ui: GameUi = w.ui
	var full := Rect2i(0, 0, 1280, 720)
	# Hotbar sichtbar: gegen dasselbe Bild ohne HUD
	var with_ui: Image = root.get_viewport().get_texture().get_image()
	w._hud_layer.visible = false
	await frames(3)
	var without: Image = root.get_viewport().get_texture().get_image()
	w._hud_layer.visible = true
	await frames(2)
	with_ui.save_png("res://renders/22_ui_hotbar.png")
	var hb := Rect2i(ui._hotbar.get_global_rect())
	var d_hot := diff_in(with_ui, without, hb)
	check("T32 Hotbar im Bild", d_hot > 5000 and hb.size.x > 600 and hb.end.y <= 720, "%d abweichende Pixel im Hotbar-Rechteck %s" % [d_hot, str(hb)])
	var rb := Rect2i(ui._res_bar.get_global_rect())
	check("T32 Rohstoffleiste im Bild", diff_in(with_ui, without, rb) > 500, "%d Pixel im Rechteck %s" % [diff_in(with_ui, without, rb), str(rb)])
	# Echter Maus-Modus: Panel mit Tab oeffnen
	key(KEY_TAB)
	await frames(4)
	check("T32 Tab oeffnet Panel, Maus frei (echter Modus)", ui.panel_open and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE, "offen %s, mouse_mode %d (0 = frei)" % [ui.panel_open, Input.mouse_mode])
	var open_img: Image = root.get_viewport().get_texture().get_image()
	open_img.save_png("res://renders/22_ui_panel.png")
	var dark := luma(open_img, Rect2i(900, 100, 300, 200)) / luma(without, Rect2i(900, 100, 300, 200))
	check("T32 Panel dunkelt die Welt ab", dark < 0.75, "Luma-Verhaeltnis %.2f ausserhalb des Panels" % dark)
	var pr := Rect2i(ui._panel.get_global_rect())
	check("T32 Panel im Bildschirm", full.encloses(pr) and pr.size.x >= 700, str(pr))
	# T57: Fenster-Karte in der Stufe-1-Spalte (zweispaltig, scrollt wie die uebrigen Karten): sichtbar, mit Kosten
	var wrow: Button = ui._row_buttons[&"window"]
	ui._scroll.ensure_control_visible(wrow)
	await frames(3)
	var wr := Rect2i(wrow.get_global_rect())
	var win_img: Image = root.get_viewport().get_texture().get_image()
	win_img.save_png("res://renders/22_ui_panel_window.png")
	check("T57 Fenster-Karte im sichtbaren Panelbereich", Rect2i(ui._scroll.get_global_rect()).encloses(wr) and wrow.is_visible_in_tree(), "Karte %s in Scrollbereich %s" % [str(wr), str(Rect2i(ui._scroll.get_global_rect()))])
	check("T57 Fenster-Karte zeigt Stufe-1-Gruppe", ui._panel.find_child("Reason_window", true, false) != null and (ui._panel.find_child("Reason_window", true, false) as Label).text == "Gesperrt: Werkbank noetig", (ui._panel.find_child("Reason_window", true, false) as Label).text)
	key(KEY_ESCAPE)
	await frames(3)
	check("T32 Esc schliesst, Maus wieder gefangen (echter Modus)", not ui.panel_open and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED, "offen %s, mouse_mode %d (2 = gefangen)" % [ui.panel_open, Input.mouse_mode])
	# Gesperrte Vorschau im Bild
	Recipes.register({
		"id": &"saege", "name": "Saegewerk", "place": &"floor", "shape": &"box", "stack": true,
		"cost": {&"wood": 9, &"stone": 4}, "unlock": {"tech": "saegewerk"}, "color": Color(0.5, 0.3, 0.2),
		"boxes": [{"c": Vector3(0, 0.5, 0), "s": Vector3(3, 1, 3)}],
	})
	key(KEY_2)
	await frames(2)
	key(KEY_TAB)
	await frames(4)
	var locked_img: Image = root.get_viewport().get_texture().get_image()
	locked_img.save_png("res://renders/22_ui_panel_locked.png")
	var lrow: Button = ui._row_buttons[&"saege"]
	ui._scroll.ensure_control_visible(lrow)   # mit 10+ Rezepten scrollt das Panel (T35); die Reihe wird wie per Fokus sichtbar gemacht
	await frames(3)
	var lr := Rect2i(lrow.get_global_rect())
	var sr := Rect2i(ui._scroll.get_global_rect())
	check("T32 gesperrte Reihe liegt im sichtbaren Scrollbereich", sr.encloses(lr) and ui.panel_open, "Reihe %s in Scrollbereich %s" % [str(lr), str(sr)])
	var hint_r := Rect2i(ui._hint.get_global_rect())
	check("T32 Hinweiszeile ueberdeckt weder Hotbar noch Panel", not hint_r.intersects(hb) and not hint_r.intersects(pr), "Hinweis %s, Hotbar %s, Panel %s" % [str(hint_r), str(hb), str(pr)])
	check("T32 Panel ueberlappt die Hotbar nicht", pr.end.y <= hb.position.y, "Panel-Unterkante %d, Hotbar-Oberkante %d" % [pr.end.y, hb.position.y])
	key(KEY_ESCAPE)
	await frames(2)
	Recipes.extra.clear()
	# T33: Aufgabenkarte und Fundstueck im Inventar-Panel
	await frames(2)
	var qr := Rect2i(ui._quest_label.get_global_rect())
	check("T33 Aufgabenkarte sichtbar", ui._quest_label.text.begins_with("Aufgabe: Erste Schritte") and "> Sammle Holz (0/8)" in ui._quest_label.text and qr.size.y > 60, "%s | %s" % [str(qr), ui._quest_label.text.replace("\n", " / ")])
	for k in 3:
		w.quest.notify({"on": &"harvest", "kind": &"wood", "amount": 3})
	for k in 2:
		w.quest.notify({"on": &"harvest", "kind": &"stone", "amount": 2})
	w.quest.notify({"on": &"place", "recipe": &"floor"})
	await frames(3)
	var hint_txt: String = ui._quest_label.text
	check("T33 Richtungshinweis bei 'Ruine finden'", "> Finde die Ruine - ca. " in hint_txt and " m nach " in hint_txt, hint_txt.replace("\n", " / "))
	var quest_img: Image = root.get_viewport().get_texture().get_image()
	quest_img.save_png("res://renders/23_ui_quest.png")
	# Fundstueck einsammeln (nahe der Tutorial-Ruine) und im Panel sehen
	var s0: Dictionary = w.ruins.sites[0]
	w.player.global_position = Vector3(s0["pos"].x + 10.0, s0["pos"].y, s0["pos"].z)
	w.pois.poll_discovery(w.player.global_position)
	w.player.global_position = s0["relic"] + Vector3(0.5, -1.2, 0)
	key(KEY_E)
	await frames(3)
	check("T33 Fundstueck eingesammelt (E im echten Spiel), nicht im Inventar", w.pois.funde.has(&"verwitterter_plan") and w.quest.done and w.inventory.items.keys().size() <= 3, "Funde %s, Quest erledigt %s, Inventar-Schluessel %s" % [str(w.pois.funde.keys()), w.quest.done, str(w.inventory.items.keys())])
	check("T33 Aufgabenkarte zeigt Abschluss", ui._quest_label.text == "Aufgabe erledigt: Erste Schritte", ui._quest_label.text)
	key(KEY_TAB)
	await frames(4)
	var shows_relic := false
	for l in ui._inv_box.find_children("*", "Label", true, false):
		if (l as Label).text == "Verwitterter Plan":
			shows_relic = true
	check("T33 Fundstueck im Panel (Fundstuecke, kein Material)", shows_relic, "Panel offen %s" % ui.panel_open)
	root.get_viewport().get_texture().get_image().save_png("res://renders/23_ui_relic.png")
	key(KEY_ESCAPE)
	await frames(2)
	quit(1 if fails > 0 else 0)
