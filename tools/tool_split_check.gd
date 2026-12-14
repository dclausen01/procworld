extends SceneTree

## T444: Werkzeuge trennen - Stein mit der Spitzhacke, Holz und Faser mit der Axt, leere Hand erntet alles (1,2 s, sonst kaeme niemand an die erste Spitzhacke).
## Welt klein, Seed 1337. Zeiten ueber die ECHTE Ernte (E ueber den Vermittler, Gathering.advance_work in Bildschritten 1/60 s, Ende = Gepaeck waechst), Hinweise aus dem
## Interaktions-Register und im gerenderten Bild (Textpixel der Info-Zeile), Hiebe mit echtem Mausklick. Zugriffe auf neue Funktionen ueber has_method: im alten Stand rot.
var fails := 0
var w: Node
var g: Gathering
var hand: HandTool

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func node_of(kind: StringName) -> int:
	# der naechste Knoten dieser Art am Startpunkt, den der Blickstrahl auch wirklich erreicht (nichts davor, Gelaende eben genug)
	var sp: Vector2 = Vector2(w.terrain.find_spawn())
	var order := []
	for k in g.kinds.size():
		if g.kinds[k] == kind and g.regrow_at[k] <= 0.0:
			order.append([Vector2(g.positions[k].x - sp.x, g.positions[k].z - sp.y).length(), k])
	order.sort_custom(func(a, b): return a[0] < b[0])
	for e in order.slice(0, 40):
		if face(int(e[1])):
			return int(e[1])
	return int(order[0][1])

## Spieler 2,2 m ostwaerts vom Knoten, Blick darauf; true, wenn der Blickstrahl genau diesen Knoten trifft.
func face(id: int) -> bool:
	if g.regrow_at[id] > 0.0:   # nach einer Ernte wieder aufstellen (Knoten aktiv), damit der Blickstrahl ihn trifft
		g.regrow_at[id] = 0.0
		g.vegetation.set_node_active(g.kinds[id], g.indices[id], true)
	var tp: Vector3 = g.positions[id]
	var pl: PlayerController = w.player
	pl.place_at(tp.x + 2.2, tp.z)
	var eye: Vector3 = pl.position + Vector3(0, pl.eye_height, 0)
	var dd: Vector3 = (tp + Vector3(0, 0.5, 0) - eye).normalized()
	pl.yaw = atan2(-dd.x, -dd.z)
	pl.rotation.y = pl.yaw
	pl.pitch = asin(dd.y)
	pl.camera.rotation.x = pl.pitch
	var cam: Camera3D = pl.camera
	var t := Aim.resolve(cam.global_position, -cam.global_transform.basis.z, g, w.builder)
	return t["kind"] == &"harvest" and int(t["id"]) == id

## Ernte mit dem Werkzeug ueber E (Vermittler); Dauer in s bis das Gepaeck waechst, -1 = kein Angebot / nichts geerntet.
func work(id: int, tool: StringName) -> float:
	var kind: StringName = g.kinds[id]
	g.regrow_at[id] = 0.0
	hand.select(tool)
	w.inventory.items[kind] = 0
	if not w.interact.press(false):
		return -1.0
	var el := 0.0
	while g.is_working() and el < 4.0:
		g.advance_work(1.0 / 60.0)
		el += 1.0 / 60.0
	return el if w.inventory.count(kind) > 0 else -1.0

func line_for(id: int, tool: StringName) -> String:
	g.regrow_at[id] = 0.0
	hand.select(tool)
	w.interact.resolve()
	return w.interact.info

## Pixel, die sich zwischen zwei Bildern im Rechteck unterscheiden.
func text_px(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n

func strikes(id: int, tool: StringName, n: int) -> int:
	var kind: StringName = g.kinds[id]
	g.regrow_at[id] = 0.0
	w.inventory.items[kind] = 0
	hand.owned[tool] = true
	hand.select(tool)
	for k in n:
		await click()
		for j in 30:
			hand.advance(0.02)
	return w.inventory.count(kind)

func _initialize() -> void:
	ToolGuard.watch(self, 540.0)
	await process_frame
	root.disable_3d = true
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(3)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.player.set_physics_process(false)
	w.set_process(false)
	g = w.gathering
	g.set_process(false)
	hand = w.hand
	hand.set_process(false)
	hand.owned[&"axe"] = true
	hand.owned[&"pickaxe"] = true
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	for cr in w.creatures.list:
		cr["pos"] = Vector3(9000.0, 0.0, 9000.0)   # keine Kreatur im Hiebkegel
	w.wildlife.set_process(false)
	var wt: Weather = w.weather
	wt.clock_running = false
	wt.force(&"clear")
	wt.set_cover(0.0)
	var stone := node_of(&"stone")
	var wood := node_of(&"wood")
	var fiber := node_of(&"fiber")
	# ------------------------------------------------ Zeiten ueber die echte Ernte
	var cases := [[wood, &"axe", 0.4], [fiber, &"axe", 0.6], [stone, &"pickaxe", 0.9], [stone, &"", 1.2], [wood, &"", 1.2]]
	for c: Array in cases:
		var seen: bool = face(int(c[0]))
		var t := work(int(c[0]), c[1])
		var nm := "%s/%s" % [str(c[1]) if str(c[1]) != "" else "leere Hand", str(g.kinds[int(c[0])])]
		check("Erntezeit %s %.1f s (+-0,05) ueber die echte Ernte" % [nm, c[2]], seen and absf(t - float(c[2])) <= 0.05, "gemessen %.3f s, Ziel im Blick %s" % [t, str(seen)])
	# ------------------------------------------------ Angebote und Hinweise im Register
	face(stone)
	var info_axe_stone := line_for(stone, &"axe")
	var winner_axe_stone: Dictionary = w.interact.winner.duplicate()
	check("Axt am Stein: kein Ernteangebot, genau 1 Hinweis mit 'Spitzhacke'", winner_axe_stone.is_empty() and "Spitzhacke" in info_axe_stone and "(Q)" in info_axe_stone, "'%s'" % info_axe_stone)
	face(wood)
	var info_pick_wood := line_for(wood, &"pickaxe")
	check("Spitzhacke am Baum: kein Angebot, Hinweis mit 'Axt'", w.interact.winner.is_empty() and "Axt" in info_pick_wood and "Holz" in info_pick_wood, "'%s'" % info_pick_wood)
	face(fiber)
	var info_pick_fiber := line_for(fiber, &"pickaxe")
	check("Spitzhacke an Faser: Hinweis mit 'Faser' und 'Axt'", "Faser" in info_pick_fiber and "Axt" in info_pick_fiber, "'%s'" % info_pick_fiber)
	face(stone)
	var info_pick_stone := line_for(stone, &"pickaxe")
	var offer_text := str(w.interact.winner.get("text", ""))
	check("Spitzhacke am Stein: Ernteangebot, kein Hinweis", offer_text.begins_with("Ernten") and info_pick_stone == "", "Angebot '%s', Hinweis '%s'" % [offer_text, info_pick_stone])
	face(stone)
	var info_bare := line_for(stone, &"")
	check("leere Hand am Stein: Ernteangebot, kein Hinweis", str(w.interact.winner.get("text", "")).begins_with("Ernten") and info_bare == "", "'%s'" % info_bare)
	# ------------------------------------------------ Hinweis im Bild: Textpixel der Info-Zeile auf flachem Hintergrund (3D aus: kein Bildrauschen der Welt), Gegenprobe Zeile aus
	w._hud_layer.visible = true
	face(stone)
	line_for(stone, &"axe")
	root.disable_3d = false
	for ch in w.get_children():   # flacher Hintergrund: Welt aus, einfarbiger Himmel - so bleibt vom Bild nur die HUD-Zeile uebrig
		if ch is Node3D:
			(ch as Node3D).visible = false
	w.env.background_mode = Environment.BG_COLOR
	w.env.background_color = Color(0.2, 0.3, 0.5)
	w.env.fog_enabled = false
	w.interact._process(0.0)
	var lab: Label = w.interact._info_label
	await frames(8)
	await RenderingServer.frame_post_draw
	var with_txt := root.get_viewport().get_texture().get_image()
	var rect := Rect2i(lab.get_global_rect()).intersection(Rect2i(0, 0, with_txt.get_width(), with_txt.get_height()))
	if OS.get_environment("PW_SHOT_DIR") != "":
		with_txt.save_png(OS.get_environment("PW_SHOT_DIR") + "/tsplit_with.png")
	var lab_txt := lab.text
	var lab_vis := lab.visible
	lab.modulate = Color(1, 1, 1, 0)   # (visible setzt der Vermittler jedes Bild neu)
	await frames(3)
	await RenderingServer.frame_post_draw
	var without := root.get_viewport().get_texture().get_image()
	lab.modulate = Color(1, 1, 1, 1)
	await frames(3)
	await RenderingServer.frame_post_draw
	var again := root.get_viewport().get_texture().get_image()
	var px := text_px(with_txt, without, rect)   # Welt aus, Rest des Bildes steht still
	var px0 := text_px(with_txt, again, rect)    # Gegenstueck: zweites Bild mit Zeile = 0 Unterschied
	for ch in w.get_children():
		if ch is Node3D:
			(ch as Node3D).visible = true
	root.disable_3d = true
	check("Hinweis 'Stein - Spitzhacke in die Hand (Q)' im Bild: Textpixel >= 400 gegen Bild ohne Zeile, Rauschen 0", px >= 400 and px0 == 0 and lab_vis, "%d Pixel, Rauschen %d, in %s, Text '%s' sichtbar %s" % [px, px0, str(rect), lab_txt, str(lab_vis)])
	lab.visible = true
	# ------------------------------------------------ Hiebe: Stein kommt nur mit der Spitzhacke
	face(stone)
	var axe_hits := await strikes(stone, &"axe", 10)
	check("Axt am Stein: 10 Hiebe = 0 Stein im Gepaeck", axe_hits == 0, "Stein %d, Knoten bereit %s" % [axe_hits, str(g.regrow_at[stone] <= 0.0)])
	face(stone)
	var pick_hits := await strikes(stone, &"pickaxe", 3)
	check("Gegenprobe Spitzhacke am Stein: 3 Hiebe = 1 Ernte (%d Stein)" % Gathering.YIELD[&"stone"], pick_hits == Gathering.YIELD[&"stone"], "Stein %d" % pick_hits)
	face(wood)
	var pick_wood := await strikes(wood, &"pickaxe", 3)
	check("Spitzhacke am Baum: 3 Hiebe = 0 Holz", pick_wood == 0, "Holz %d" % pick_wood)
	face(wood)
	var axe_wood := await strikes(wood, &"axe", 3)
	check("Gegenprobe Axt am Baum: 3 Hiebe ernten Holz", axe_wood > 0, "Holz %d" % axe_wood)
	# ------------------------------------------------ Kette: neue Welt -> 3 Stein mit leerer Hand -> Spitzhacke an der Werkbank
	hand.owned.clear()
	hand.select(&"")
	w.inventory.items = {}
	var s2 := node_of(&"stone")
	face(s2)
	var got := 0
	var guard := 0
	while w.inventory.count(&"stone") < 3 and guard < 4:
		var t2 := work(s2, &"")
		guard += 1
		s2 = node_of(&"stone")
		face(s2)
		got += 1 if t2 > 0.0 else 0
	var stone_n: int = w.inventory.count(&"stone")
	check("Kette: leere Hand erntet Stein (>= 3, ohne Werkzeug und Werkbank)", stone_n >= 3 and not hand.owned.has(&"axe") and not hand.owned.has(&"pickaxe"), "Stein %d nach %d Ernten" % [stone_n, got])
	w.inventory.items = {&"stone": 3, &"wood": 2}
	var bench := {"uid": 1, "id": &"workbench", "pos": w.player.position + Vector3(2.0, 0, 0), "rot": 0, "supported": true}
	var tl: Array[Dictionary] = []
	var no_bench: Dictionary = hand.craft_state(&"pickaxe")
	var typed: Array[Dictionary] = []
	typed.assign([bench])
	w.builder.restore(typed, 100)
	var made: bool = hand.craft(&"pickaxe")
	check("Kette: Spitzhacke an der Werkbank hergestellt (3 Stein + 2 Holz), ohne Werkbank nicht", (not no_bench["ok"]) and made and hand.owned.has(&"pickaxe") and w.inventory.count(&"stone") == 0, "ohne Werkbank '%s', Stein %d" % [str(no_bench["reason"]), w.inventory.count(&"stone")])
	w.builder.restore(tl, 100)
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
