extends SceneTree

## T59: Werkzeuge in der Hand in der echten Szene (Xvfb/Vulkan): Ansichtsmodell im Bild (Flaeche im unteren Bilddrittel gegen leere Hand),
## Hieb im Bild, echte Tasten (Q, E), Fackel leuchtet nachts. Aufruf ueber tools/hand_check.sh.
## Schreibt renders/43_tools_hand_axe.png, 43_tools_hand_torch.png (Nacht), 43_tools_hand_swing.png, 43_tools_hand_empty.png.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func key(code: int, release: bool = true) -> void:
	for pressed in ([true, false] if release else [true]):
		var ev := InputEventKey.new()
		ev.keycode = code as Key
		ev.physical_keycode = code as Key
		ev.pressed = pressed
		root.push_input(ev)

## Pixel im unteren Drittel, die sich merklich unterscheiden.
func bottom_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(480, 720):
		for x in range(0, 1280):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

func luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(maxi(n, 1))

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.flowers.visible = false
	w.wildlife.set_process(false)
	var hand: HandTool = w.hand
	var player: PlayerController = w.player
	var f: HeightField = w.terrain
	var b: Builder = w.builder
	var g: Gathering = w.gathering
	w.inventory.items = {&"wood": 20, &"stone": 10, &"fiber": 10}
	# flache Stelle suchen, Werkbank neben dem Spieler (Werkzeugstufe), Werkzeuge herstellen
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-160, 161, 8):
		for ox in range(-160, 161, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-8, 9, 2):
				for qx in range(-8, 9, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(s["pos"].x - px, s["pos"].z - pz).length() < 40.0:
					near_ruin = true
			if hi - lo < best_span and lo > f.water_level + 3.0 and not near_ruin:
				best_span = hi - lo
				best = Vector2(px, pz)
	player.place_at(best.x, best.y)
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var P := player.global_position
	check("T59 Werkbank", b.place(&"workbench", Vector3(snappedf(P.x + 3.0, 2.0), f.height_at(snappedf(P.x + 3.0, 2.0), snappedf(P.z, 2.0)), snappedf(P.z, 2.0)), 0) > 0, b.message)
	var ok_axe := hand.craft(&"axe")
	var msg_axe := hand.message
	var ok_torch := hand.craft(&"torch")
	check("T59 Axt und Fackel herstellbar", ok_axe and ok_torch, "Axt '%s', Fackel '%s', Holz %d, Stein %d, Faser %d" % [msg_axe, hand.message, w.inventory.count(&"wood"), w.inventory.count(&"stone"), w.inventory.count(&"fiber")])
	hand.select(&"")
	# Echte Taste Q: leer -> Axt
	player.camera.look_at(player.global_position + Vector3(0, 1.4, -6.0))
	await frames(3)
	var empty: Image = await shot()
	empty.save_png("res://renders/43_tools_hand_empty.png")
	key(KEY_Q)
	await frames(3)
	check("T59 Q waehlt die Axt (echte Taste)", hand.current == &"axe", str(hand.current))
	var with_axe: Image = await shot()
	with_axe.save_png("res://renders/43_tools_hand_axe.png")
	var d_axe := bottom_diff(with_axe, empty)
	check("T59 Axt im Bild (unteres Drittel, Pixel gegen leere Hand)", d_axe > 3000, "%d Pixel" % d_axe)
	# Hieb im Bild: mitten im Schwung (Pose von Hand gesteuert, die Bildzeit unter llvmpipe ist groesser als ein Hieb)
	hand.set_process(false)
	hand.swing()
	hand.advance(HandTool.SWING_S * 0.5)
	var swing_img: Image = await shot()
	swing_img.save_png("res://renders/43_tools_hand_swing.png")
	var d_swing := bottom_diff(swing_img, with_axe)
	check("T59 Hieb veraendert das Bild (Axt bewegt sich)", d_swing > 2000, "%d Pixel gegen Ruhe" % d_swing)
	hand.advance(1.0)
	hand.set_process(true)
	# Fackel am Tag: sichtbar, Licht aus; nachts: Licht an, Bild heller
	key(KEY_Q)
	await frames(3)
	check("T59 Q waehlt die Fackel", hand.current == &"torch", str(hand.current))
	hand.set_daylight(w.time_of_day.daylight(12.0))
	var torch_day: Image = await shot()
	var e_day := hand.light_energy()
	w.time_of_day.hour = 22.0
	hand.set_daylight(w.time_of_day.daylight(22.0))
	await frames(4)
	var e_night := hand.light_energy()
	var torch_night: Image = await shot()
	torch_night.save_png("res://renders/43_tools_hand_torch.png")
	check("T59 Fackel in der Hand: tags aus, nachts an", e_day == 0.0 and e_night > 1.0, "tags %.2f, nachts %.2f" % [e_day, e_night])
	hand.select(&"")
	await frames(3)
	var night_empty: Image = await shot()
	var d_torch := bottom_diff(torch_night, night_empty)
	check("T59 Fackel im Bild (unteres Drittel)", d_torch > 3000, "%d Pixel gegen leere Hand (Nacht)" % d_torch)
	var l_with := luma(torch_night, Rect2i(0, 0, 1280, 720))
	var l_without := luma(night_empty, Rect2i(0, 0, 1280, 720))
	check("T59 Nachtbild mit Fackel heller", l_with > l_without * 1.15, "Luma %.4f gegen %.4f" % [l_with, l_without])
	# Zeitliches Ernten mit echter Taste E: Busch unter dem Kreuz
	w.time_of_day.hour = 12.0
	hand.set_daylight(1.0)
	var bush := -1
	for id in g.kinds.size():
		if g.kinds[id] == &"fiber" and g.positions[id].y > f.water_level + 3.0:
			bush = id
			break
	var bp := g.positions[bush]
	player.place_at(bp.x + 2.0, bp.z)
	player.camera.look_at(bp + Vector3(0, 0.3, 0))
	await frames(3)
	var fiber0: int = w.inventory.count(&"fiber")
	key(KEY_E, false)   # T63-Nachtrag: E gehalten (Loslassen bricht ab)
	await frames(2)
	check("T59 E startet den Vorgang (nicht sofort geerntet)", g.is_working() and w.inventory.count(&"fiber") == fiber0, "arbeitet %s" % g.is_working())
	var t0 := Time.get_ticks_msec()
	while g.is_working() and Time.get_ticks_msec() - t0 < 8000:
		await process_frame
	check("T59 Ernte nach der Dauer (leere Hand)", w.inventory.count(&"fiber") == fiber0 + 2, "Faser %d -> %d nach %.1f s Echtzeit (Soll >= 1,2)" % [fiber0, w.inventory.count(&"fiber"), float(Time.get_ticks_msec() - t0) / 1000.0])
	quit(1 if fails > 0 else 0)
