extends SceneTree

## T131: Fuettern mit Flachs (lokal, ohne Hub): Kosten, Zutraulichkeit, Zaehler, Auswahl ab der 5. Gabe, HUD-Zeile nur beim Zielen, "Kein Flachs", Spielstand.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func aim_at(w: Node, i: int, dist := 2.0) -> void:
	var pp: Vector3 = w.ponies.list[i]["pos"]
	w.player.place_at(pp.x + dist, pp.z)
	w.player.yaw = PI * 0.5   # blickt nach -X, das Pony liegt westlich
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(0.8 - 1.7, dist)
	w.player.camera.rotation.x = w.player.pitch

func _initialize() -> void:
	ToolGuard.watch(self, 200.0)
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var po: Ponies = w.ponies
	var pi: PonyInteract = w.pony_interact
	var inv: Inventory = w.inventory
	w.player.set_physics_process(false)
	po.set_process(false)
	var msgs := []
	pi.notice.connect(func(s): msgs.append(s))
	# --- 5 Gaben ---
	inv.items = {&"fiber": 8, &"wood": 5}
	var p0: Dictionary = po.list[0]
	p0["trust"] = 0.60
	p0["tame"] = true   # T169: Fuettern setzt zahm voraus (0,60 einmal erreicht)
	p0["feeds"] = 0
	aim_at(w, 0)
	pi._process(0.0)
	check("HUD beim Zielen: 'Pony: 0/5 gefuettert' und Aktion 'E: Pony fuettern (1 Flachs)'", pi.hud_text == "Pony: 0/5 gefuettert" and pi.action_text == "E: Pony fuettern (1 Flachs)", "'%s' / '%s'" % [pi.hud_text, pi.action_text])
	var trust_log := []
	var fiber_log := []
	var menu_before_fifth := false
	for k in 5:
		var used: bool = pi.press_e()
		trust_log.append("%.2f" % p0["trust"])
		fiber_log.append(inv.count(&"fiber"))
		if k < 4 and pi.menu_open:
			menu_before_fifth = true
		if k == 2:
			pi._process(0.0)
			check("nach 3 Gaben beim Zielen: 'Pony: 3/5 gefuettert'", pi.hud_text == "Pony: 3/5 gefuettert", pi.hud_text)
		if not used:
			break
	print("METRIC gaben_5 flachs_verlauf %s zutraulichkeit_verlauf %s zaehler %d" % [str(fiber_log), str(trust_log), p0["feeds"]])
	check("5 Gaben: Flachs genau um 5 gesunken (8 -> 3), Zaehler 5", inv.count(&"fiber") == 3 and p0["feeds"] == 5, "Flachs %d, Zaehler %d" % [inv.count(&"fiber"), p0["feeds"]])
	check("Zutraulichkeit +0,10 je Gabe, mit Futter ueber dem Deckel 0,65 (0,70 .. 1,00)", trust_log == ["0.70", "0.80", "0.90", "1.00", "1.00"], str(trust_log))
	check("vor der 5. Gabe nie die Auswahl (nur Fuettern)", not menu_before_fifth, "")
	check("nach der 5. Gabe hat E noch nichts geoeffnet (die Auswahl kommt mit dem naechsten E)", not pi.menu_open, "")
	# --- Auswahl ab jetzt ---
	var used2: bool = pi.press_e()
	check("E nach der 5. Gabe oeffnet die Auswahl mit beiden Eintraegen", used2 and pi.menu_open and pi.menu_items == ["Fuettern (1 Flachs)", "Aufsteigen"], str(pi.menu_items))
	var fiber_menu: int = inv.count(&"fiber")
	pi.choose(1)
	check("Auswahl [1] Fuettern: 6. Gabe kostet 1 Flachs (3 -> 2), Zaehler bleibt am Deckel 5 (T169), reitbar", inv.count(&"fiber") == fiber_menu - 1 and p0["feeds"] == 5 and bool(p0["rideable"]) and not pi.menu_open, "Flachs %d, Zaehler %d" % [inv.count(&"fiber"), p0["feeds"]])
	pi.press_e()
	var mounted := []
	pi.mount_requested.connect(func(i): mounted.append(i))
	pi.choose(2)
	var riding_now: bool = w.player.riding_pony == 0
	check("Auswahl [2] Aufsteigen meldet das Pony und der Spieler sitzt auf (T132)", mounted == [0] and not pi.menu_open and riding_now, str(mounted))
	w._end_ride()   # fuer die folgenden Pruefungen wieder zu Fuss, neu auf das Pony zielen
	aim_at(w, 0)
	# --- Esc schliesst die Auswahl ohne Folgen ---
	pi.press_e()
	var f_before: int = inv.count(&"fiber")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ESCAPE
	ev.pressed = true
	pi._input(ev)   # T155: die Auswahl liest ihre Tasten in _input
	check("Esc schliesst die Auswahl, nichts verbraucht", not pi.menu_open and inv.count(&"fiber") == f_before, "")
	# --- ohne Flachs ---
	inv.items[&"fiber"] = 0
	var feeds_before: int = p0["feeds"]
	var trust_before: float = p0["trust"]
	pi.press_e()
	pi.choose(1)
	check("Auswahl ohne Flachs: 'Kein Flachs', Zaehler und Zutraulichkeit unveraendert", "Kein Flachs" in msgs and p0["feeds"] == feeds_before and absf(float(p0["trust"]) - trust_before) < 1e-6, str(msgs.back()))
	var p1: Dictionary = po.list[1]
	p1["trust"] = 0.6
	p1["tame"] = true
	p1["feeds"] = 0
	aim_at(w, 1)
	msgs.clear()
	pi.press_e()
	check("ohne Flachs, 1. Gabe: 'Kein Flachs', Zaehler 0 und Zutraulichkeit 0,60 unveraendert", msgs == ["Kein Flachs"] and p1["feeds"] == 0 and absf(float(p1["trust"]) - 0.6) < 1e-6, str(msgs))
	# --- T169: nicht zahm (statt Zutraulichkeit unter 0,55) ---
	inv.items[&"fiber"] = 4
	p1["trust"] = 0.40
	p1["tame"] = false
	msgs.clear()
	pi._process(0.0)
	var act: String = pi.action_text
	pi.press_e()
	check("T169 nicht zahm (0,40): keine Gabe, Flachs bleibt (4), Hinweis 'traut dir noch nicht'", msgs == ["Das Pony traut dir noch nicht"] and inv.count(&"fiber") == 4 and p1["feeds"] == 0 and act == "Das Pony traut dir noch nicht", "%s / %s" % [str(msgs), act])
	# --- HUD nur beim Zielen ---
	w.player.yaw += PI
	w.player.rotation.y = w.player.yaw
	pi._process(0.0)
	check("weggedreht (nicht auf ein Pony gezielt): keine HUD-Zeile", pi.hud_text == "" and pi.action_text == "", "'%s'" % pi.hud_text)
	# --- Spielstand ---
	p0["trust"] = 0.83
	p0["feeds"] = 4
	p0["rideable"] = true
	var d_save := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, po)
	p0["trust"] = 0.0
	p0["feeds"] = 0
	p0["rideable"] = false
	var back := Savegame.parse(Savegame.to_text(d_save))
	var err := Savegame.apply(back["data"], w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, po)
	check("Futterzaehler, Zutraulichkeit und reitbar ueberleben Speichern/Laden", err == "" and p0["feeds"] == 4 and bool(p0["rideable"]) and absf(float(p0["trust"]) - 0.83) < 0.001, "%d / %.3f" % [p0["feeds"], p0["trust"]])
	quit(1 if fails > 0 else 0)
