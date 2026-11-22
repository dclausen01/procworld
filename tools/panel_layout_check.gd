extends SceneTree

## T92: Panel-Layout in der echten Szene. Aufloesung kommt per --resolution (siehe panel_layout_check.sh).
## Rendert das offene Panel, scrollt zum Boot und prueft: Panel im Bild, Boot sichtbar und anwaehlbar.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.inventory.items.clear()
	w.inventory.add(&"wood", 30)
	w.inventory.add(&"fiber", 10)
	w.pois.funde[&"verwitterte_karte"] = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await frames(4)
	var ui: GameUi = w.ui
	var vp := root.get_viewport().get_visible_rect().size
	ui.open_panel()
	await frames(4)
	var pr := ui._panel.get_global_rect()
	var tag := "%dx%d" % [int(vp.x), int(vp.y)]
	check("T92 %s Panel im Bild" % tag, pr.position.x >= 0.0 and pr.end.x <= vp.x and pr.end.y <= vp.y, "rect %s, rechts %.0f/%.0f" % [str(pr), pr.end.x, vp.x])
	root.get_viewport().get_texture().get_image().save_png("res://renders/72_panel_layout_%s.png" % tag)
	var btn := ui._row_buttons.get(&"boat") as Button
	check("T92 %s Boot-Karte vorhanden" % tag, btn != null, "")
	if btn != null:
		ui._scroll.ensure_control_visible(btn)
		await frames(3)
		var br := btn.get_global_rect()
		var sr := ui._scroll.get_global_rect()
		check("T92 %s Boot sichtbar" % tag, sr.encloses(br), "Karte %s in %s" % [str(br), str(sr)])
		root.get_viewport().get_texture().get_image().save_png("res://renders/72_panel_layout_boat_%s.png" % tag)
		btn.pressed.emit()
		check("T92 %s Boot waehlbar" % tag, w.builder.selected == &"boat" and w.builder.active, "selected %s" % w.builder.selected)
	quit(1 if fails > 0 else 0)
