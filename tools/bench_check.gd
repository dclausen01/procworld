extends SceneTree

## T35: Werkbank und Werkbank-Stufe in der echten Spielszene (Xvfb/Vulkan): Sperre mit echter Spielerposition, Panel mit Grund,
## Bauten im Bild, Fackellicht bei Nacht. Aufruf ueber tools/bench_check.sh. Schreibt Bilder nach renders/.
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

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(maxi(n, 1))

func texts(n: Node) -> Array[String]:
	var out: Array[String] = []
	for c in n.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	return out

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
	w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 40}
	# flache Stelle in der Naehe (Spanne gering, nicht in der Naehe einer Ruine)
	var f: HeightField = w.terrain
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-160, 161, 8):
		for ox in range(-160, 161, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-12, 13, 2):
				for qx in range(-12, 13, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < best_span and lo > f.water_level + 3.0 and Vector2(w.ruins.sites[0]["pos"].x - px, w.ruins.sites[0]["pos"].z - pz).length() > 25.0:
				best_span = hi - lo
				best = Vector2(px, pz)
	var h := f.height_at(best.x, best.y)
	# 1) ohne Werkbank gesperrt (echte Spielerposition)
	player.place_at(best.x, best.y + 6.0)
	var r1 := b.place(&"stonefloor", Vector3(best.x + 4.0, h, best.y), 0)
	check("T35 Steinboden ohne Werkbank gesperrt (Szene)", r1 < 0 and b.message == "Werkbank noetig", "uid %d, Meldung '%s'" % [r1, b.message])
	# 2) Werkbank bauen (Stufe 0)
	var ub := b.place(&"workbench", Vector3(best.x, h, best.y), 0)
	check("T35 Werkbank baubar ohne Werkbank", ub > 0, "uid %d, Flaeche %.2f m Spanne" % [ub, best_span])
	var B: Vector3 = b.piece_by_uid(ub)["pos"]
	# Hotbar Platz 6
	var slot_ok := "Werkbank" in texts(ui._slot_buttons[5])
	check("T35 Hotbar Platz 6 zeigt Werkbank", slot_ok, str(texts(ui._slot_buttons[5])))
	# 3) in der Naehe: vier Stufe-1-Bauten
	player.place_at(B.x, B.z + 4.0)
	var ids := {}
	ids[&"stonefloor"] = b.place(&"stonefloor", Vector3(B.x + 6.0, h, B.z - 4.0), 0)
	ids[&"stonewall"] = b.place(&"stonewall", Vector3(B.x - 6.0, h, B.z - 1.0), 0)
	ids[&"ladder"] = b.place(&"ladder", Vector3(B.x + 2.5, h, B.z + 1.5), 0)
	ids[&"torch"] = b.place(&"torch", Vector3(B.x - 2.0, h, B.z + 1.5), 0)
	var all_ok := true
	for k in ids:
		all_ok = all_ok and ids[k] > 0
	check("T35 alle vier Stufe-1-Rezepte in Werkbank-Naehe baubar (Szene)", all_ok, str(ids))
	# 4) Weit weg: wieder gesperrt
	player.place_at(B.x + 30.0, B.z + 30.0)
	var r4 := b.place(&"torch", Vector3(B.x + 31.0, h, B.z + 30.0), 0)
	check("T35 30 m von der Werkbank wieder gesperrt", r4 < 0 and b.message == "Werkbank noetig", "uid %d, Meldung '%s'" % [r4, b.message])
	# 5) Panel mit Grund (weit weg) und ohne (nah): echte Szene, Tab-Taste
	w._hud_layer.visible = true
	player.place_at(B.x + 30.0, B.z + 30.0)
	key(KEY_TAB)
	await frames(4)
	var far_row: Button = ui._row_buttons[&"stonefloor"]
	ui._scroll.ensure_control_visible(far_row)
	await frames(3)
	check("T35 Panel weit weg: Grund 'Werkbank noetig' sichtbar", "Gesperrt: Werkbank noetig" in texts(far_row), str(texts(far_row)))
	(await shot()).save_png("res://renders/25_ui_bench_locked.png")
	player.place_at(B.x, B.z + 4.0)
	await frames(4)
	var near_row: Button = ui._row_buttons[&"stonefloor"]
	ui._scroll.ensure_control_visible(near_row)
	await frames(3)
	check("T35 Panel in Werkbank-Naehe: Reihe frei", "Baubar" in texts(near_row) and not ("Gesperrt: Werkbank noetig" in texts(near_row)), str(texts(near_row)))
	(await shot()).save_png("res://renders/25_ui_bench_open.png")
	key(KEY_ESCAPE)
	await frames(2)
	# 6) Bild der Bauten
	w._hud_layer.visible = false
	player.place_at(B.x, B.z + 9.0)
	player.yaw = 0.0
	player.pitch = -0.12
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	var day := await shot()
	day.save_png("res://renders/25_workbench.png")
	var calls_with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var shown := []
	for k in b._nodes:
		shown.append(b._nodes[k])
	for n in shown:
		(n as Node3D).visible = false
	var none := await shot()
	var calls_without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	for n in shown:
		(n as Node3D).visible = true
	var changed := 0
	for y in range(120, 620):
		for x in range(240, 1040):
			if day.get_pixel(x, y) != none.get_pixel(x, y):
				changed += 1
	check("T35 Bauten im Bild", changed >= 6000, "%d veraenderte Pixel gegen das Bild ohne gesetzte Module; Draw-Calls %d gegen %d (%d Module, Differenz %d)" % [changed, calls_with, calls_without, b.pieces.size(), calls_with - calls_without])
	# 7) Fackellicht bei Nacht: Helligkeit rund um die Fackel mit/ohne Licht
	w.time_of_day.hour = 23.0
	b.set_daylight(w.time_of_day.daylight())   # Weltschleife ist hier aus: Lichter (T45) folgen der Uhrzeit nur ueber diesen Aufruf
	var torch_node: Node3D = b._nodes[ids[&"torch"]]
	var tp := torch_node.global_position
	player.place_at(B.x - 2.0, B.z + 7.0)
	player.camera.look_at(tp + Vector3(0, 0.8, 0))
	var lamp := torch_node.get_node("Light") as OmniLight3D
	lamp.visible = true
	var lit := await shot()
	lamp.visible = false
	var dark := await shot()
	lamp.visible = true
	var sp := player.camera.unproject_position(tp + Vector3(0, 0.3, 0))
	var box := Rect2i(int(sp.x) - 160, int(sp.y) - 100, 320, 200).intersection(Rect2i(0, 0, 1280, 720))
	var l_on := luma(lit, box)
	var l_off := luma(dark, box)
	lit.save_png("res://renders/25_torch_night.png")
	check("T35 Fackel leuchtet bei Nacht", l_on > l_off * 1.15 and l_on - l_off > 0.01, "Luma um die Fackel %.4f mit Licht gegen %.4f ohne (Faktor %.2f)" % [l_on, l_off, l_on / maxf(l_off, 1e-6)])
	quit(1 if fails > 0 else 0)
