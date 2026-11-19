extends SceneTree

## T36: Fundstuecke und ihre Stufe in der echten Spielszene (Xvfb/Vulkan): E an der Ruine, Bauen weit weg, Panel, Bild,
## Spielstand-Rundlauf im Speicher (keine Datei). Aufruf ueber tools/fund_check.sh. Schreibt Bilder nach renders/.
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
	var pois: Pois = w.pois
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	var f: HeightField = w.terrain
	var S0: Dictionary = w.ruins.sites[0]
	var S1: Dictionary = w.ruins.sites[1]
	# flache Stelle weit weg von beiden Ruinen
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
				for qx in range(-14, 15, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			var d0 := Vector2(S0["pos"].x - px, S0["pos"].z - pz).length()
			var d1 := Vector2(S1["pos"].x - px, S1["pos"].z - pz).length()
			if hi - lo < best_span and lo > f.water_level + 3.0 and d0 > 40.0 and d1 > 40.0:
				best_span = hi - lo
				best = Vector2(px, pz)
	var h := f.height_at(best.x, best.y)
	var dist0 := Vector2(S0["pos"].x - best.x, S0["pos"].z - best.y).length()
	var dist1 := Vector2(S1["pos"].x - best.x, S1["pos"].z - best.y).length()
	# 1) vor dem Fund gesperrt
	player.place_at(best.x, best.y + 4.0)
	var r1 := b.place(&"towerwall", Vector3(best.x + 6.0, h, best.y), 0)
	check("T36 Steinturm-Wand vor dem Fund gesperrt (Szene)", r1 < 0 and b.message == "Fundstueck fehlt: Verwitterter Plan", "uid %d, Meldung '%s'" % [r1, b.message])
	# Panel mit Grund (Tab-Taste)
	key(KEY_TAB)
	await frames(4)
	var row: Button = ui._row_buttons[&"towerwall"]
	ui._scroll.ensure_control_visible(row)
	await frames(3)
	check("T36 Panel nennt den Grund 'Fundstueck fehlt'", "Gesperrt: Fundstueck fehlt: Verwitterter Plan" in texts(row), str(texts(row)))
	(await shot()).save_png("res://renders/26_ui_funde_locked.png")
	key(KEY_ESCAPE)
	await frames(2)
	# 2) Fundstueck an der Ruine: echtes E-Ereignis
	player.global_position = S0["relic"] + Vector3(0.5, -1.2, 0)
	key(KEY_E)
	check("T36 E an der Ruine nimmt den Verwitterten Plan mit", pois.funde.has(&"verwitterter_plan") and pois.funde.size() == 1, "Funde %s, Quest-Schritt %d" % [str(pois.funde.keys()), w.quest.step])
	key(KEY_E)
	check("T36 kein zweites Mal aufsammelbar", pois.funde.size() == 1 and pois.try_loot(player.global_position) == &"", "Funde %d" % pois.funde.size())
	check("T36 Fundstueck ist kein Material", w.inventory.items.keys().size() <= 3 and w.inventory.count(&"stone") == 60, str(w.inventory.items.keys()))
	# 3) weit weg bauen: Stufe 2 frei, Stufe 3 gesperrt
	player.place_at(best.x, best.y + 4.0)
	var tower := b.place(&"towerwall", Vector3(best.x + 6.0, h, best.y), 0)
	var fl := b.place(&"floor", Vector3(best.x + 12.0, h, best.y - 8.0), 0)
	var flp: Vector3 = b.piece_by_uid(fl)["pos"]
	var roof := b.place(&"slateroof", Vector3(flp.x, flp.y + 0.25, flp.z), 0)
	check("T36 Stufe 2 weit von der Ruine baubar (Szene)", tower > 0 and roof > 0, "%.0f m von der Ruine, uid %d/%d" % [dist0, tower, roof])
	var r3 := b.place(&"timberwall", Vector3(best.x - 6.0, h, best.y), 0)
	check("T36 Stufe 3 ohne Werkzeugkiste gesperrt", r3 < 0 and b.message == "Fundstueck fehlt: Alte Werkzeugkiste", "Meldung '%s'" % b.message)
	# 4) zweites Fundstueck
	player.global_position = S1["relic"] + Vector3(0.5, -1.2, 0)
	key(KEY_E)
	player.place_at(best.x, best.y + 4.0)
	var timber := b.place(&"timberwall", Vector3(best.x - 6.0, h, best.y), 0)
	var slant := b.place(&"slantwall", Vector3(best.x - 6.0, h, best.y + 8.0), 0)
	check("T36 Stufe 3 nach der Werkzeugkiste baubar (Szene)", pois.funde.size() == 2 and timber > 0 and slant > 0, "%.0f m von Ruine 2, uid %d/%d" % [dist1, timber, slant])
	# 5) Bild
	w._hud_layer.visible = false
	player.place_at(best.x, best.y + 16.0)
	player.yaw = 0.0
	player.pitch = -0.08
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	var day := await shot()
	day.save_png("res://renders/26_fundstufe.png")
	var calls_with := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var nodes := []
	for k in b._nodes:
		nodes.append(b._nodes[k])
	for n in nodes:
		(n as Node3D).visible = false
	var none := await shot()
	var calls_without := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	for n in nodes:
		(n as Node3D).visible = true
	var changed := 0
	for y in range(80, 640):
		for x in range(160, 1120):
			if day.get_pixel(x, y) != none.get_pixel(x, y):
				changed += 1
	check("T36 Bauten der Stufen 2 und 3 im Bild", changed >= 8000, "%d veraenderte Pixel gegen das Bild ohne gesetzte Module; Draw-Calls %d gegen %d (%d Module)" % [changed, calls_with, calls_without, b.pieces.size()])
	w._hud_layer.visible = true
	# 6) Panel nach dem Fund
	player.place_at(best.x, best.y + 4.0)
	key(KEY_TAB)
	await frames(4)
	row = ui._row_buttons[&"towerwall"]
	ui._scroll.ensure_control_visible(row)
	await frames(3)
	check("T36 Panel nach dem Fund: Reihe frei", "Baubar" in texts(row), str(texts(row)))
	(await shot()).save_png("res://renders/26_ui_funde_open.png")
	key(KEY_ESCAPE)
	await frames(2)
	# 7) Spielstand-Rundlauf im Speicher: Funde loeschen -> gesperrt, apply -> wieder frei (weit von der Ruine)
	var d := Savegame.capture(w.config, player, w.time_of_day, w.inventory, b, w.gathering, pois, w.quest)
	var parsed := Savegame.parse(Savegame.to_text(d))
	pois.restore({"discovered": []}, [])
	check("T36 ohne Funde wieder gesperrt", b.place(&"towerwall", Vector3(best.x + 6.0, h, best.y + 12.0), 0) < 0, "Meldung '%s'" % b.message)
	var err := Savegame.apply(parsed["data"], player, w.time_of_day, w.inventory, b, w.gathering, pois, w.quest)
	player.place_at(best.x, best.y + 4.0)
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	var after := b.place(&"towerwall", Vector3(best.x + 6.0, h, best.y + 12.0), 0)
	check("T36 nach dem Laden dauerhaft frei, ortsunabhaengig", err == "" and pois.funde.size() == 2 and after > 0, "apply '%s', Funde %d, uid %d, %.0f m von der Ruine" % [err, pois.funde.size(), after, dist0])
	quit(1 if fails > 0 else 0)
