extends SceneTree

## T149: Schild. Rezept, Block nur im Kegel von vorn (lokale Kreatur, Gegenproben ohne Schild und von der Seite), Gehtempo 2,0 m/s ohne Rennen,
## Werkzeugsperre, rechte Maustaste, Render 100_schild. Aufruf ueber tools/shield_check.sh.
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

## Eine Kreatur schlaegt einmal zu: Spieler `pp` blickt mit `yaw`; gibt die Herzen danach.
func strike_once(w: Node, cr_pos: Vector3, pp: Vector3, yaw: float, shield: bool) -> int:
	var cs: Creatures = w.creatures
	w.vitals.restore()
	var cr: Dictionary = cs.list[0]
	cr["pos"] = cr_pos
	cr["state"] = &"chase"
	cr["atk"] = &"windup"
	cr["at"] = 0.0
	cr["cd"] = 0.0
	cs.shield_up = shield
	cs.player_yaw = yaw
	var t := 0.0
	while t < 0.8:
		cs._attack_step(0, cr, 1.0 / 60.0, pp)
		w.vitals.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	return w.vitals.hearts

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	ToolGuard.watch(self, 300.0)
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._hud_layer.visible = false
	w.wildlife.set_process(false)
	w.flowers.visible = false
	var cs: Creatures = w.creatures
	cs.set_process(false)
	w.hand.set_process(false)
	w.hand.force_captured = true
	var f: HeightField = w.terrain
	var hand: HandTool = w.hand
	var inv: Inventory = w.inventory
	var notices: Array = []
	hand.notice.connect(func(m): notices.append(m))

	# --- Rezept: 3 Holz + 1 Faser, ohne Werkbank, sofort baubar ---
	inv.items[&"wood"] = 5
	inv.items[&"fiber"] = 3
	var st := hand.craft_state(&"shield")
	check("T149 Rezept: baubar ohne Werkbank, Kosten 3 Holz + 1 Faser", st["ok"] and HandTool.recipe(&"shield")["cost"] == {&"wood": 3, &"fiber": 1}, str(st))
	var ok_craft := hand.craft(&"shield")
	check("T149 Rezept: hergestellt, Kosten abgezogen (Holz 5->2, Faser 3->2)", ok_craft and hand.owned.has(&"shield") and inv.count(&"wood") == 2 and inv.count(&"fiber") == 2, "Holz %d, Faser %d" % [inv.count(&"wood"), inv.count(&"fiber")])
	check("T149 Rezept: Schild nimmt keinen Handplatz (Hand bleibt leer)", hand.current == &"", "Hand '%s'" % hand.current)
	var again := hand.craft_state(&"shield")
	check("T149 Rezept: zweites Mal 'Schon hergestellt'", not again["ok"] and again["reason"] == "Schon hergestellt", again["reason"])

	# --- Rechte Maustaste: halten hebt, loslassen senkt ---
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_RIGHT
	ev.pressed = true
	hand._unhandled_input(ev)
	var up_after_press: bool = hand.shield_up and w.player.shielding
	var ev2 := InputEventMouseButton.new()
	ev2.button_index = MOUSE_BUTTON_RIGHT
	ev2.pressed = false
	hand._unhandled_input(ev2)
	check("T149 RMB gehalten: Schild oben, losgelassen: unten", up_after_press and not hand.shield_up and not w.player.shielding, "oben nach Druck %s, danach %s" % [up_after_press, hand.shield_up])
	# Gegenprobe: ohne Schild im Besitz tut RMB nichts
	hand.owned.erase(&"shield")
	hand._unhandled_input(ev)
	check("T149 Gegenprobe: ohne Schild im Besitz bleibt RMB wirkungslos", not hand.shield_up, "")
	hand._unhandled_input(ev2)
	hand.owned[&"shield"] = true

	# --- Block: lokale Kreatur, Spieler und Kreatur 1,2 m auseinander ---
	var home: Vector3 = cs.list[0]["home"]
	var cp := Vector3(home.x + 9.0, f.height_at(home.x + 9.0, home.z), home.z)
	var pp := Vector3(cp.x + 1.2, f.height_at(cp.x + 1.2, cp.z), cp.z)
	var yaw_to := atan2(1.2, 0.0)   # Blick von pp nach Westen zur Kreatur (-x)
	var h_front := strike_once(w, cp, pp, yaw_to, true)
	check("T149 Schild frontal: Herzen unveraendert (3)", h_front == 3, "%d Herzen" % h_front)
	var h_none := strike_once(w, cp, pp, yaw_to, false)
	check("T149 Gegenprobe ohne Schild frontal: -1 (2 Herzen)", h_none == 2, "%d Herzen" % h_none)
	var h_side := strike_once(w, cp, pp, yaw_to + deg_to_rad(60.0), true)
	check("T149 Schlag von der Seite (60 Grad) trotz Schild: -1", h_side == 2, "%d Herzen" % h_side)
	var h_in := strike_once(w, cp, pp, yaw_to + deg_to_rad(10.0), true)
	var h_out := strike_once(w, cp, pp, yaw_to + deg_to_rad(20.0), true)
	check("T149 Kegel: 10 Grad versetzt blockt, 20 Grad nicht", h_in == 3 and h_out == 2, "10 Grad: %d, 20 Grad: %d Herzen" % [h_in, h_out])
	var h_back := strike_once(w, cp, pp, yaw_to + PI, true)
	check("T149 Schlag von hinten trotz Schild: -1", h_back == 2, "%d Herzen" % h_back)
	cs.shield_up = false

	# --- Gehtempo ---
	var best := Vector2.ZERO
	var found := false
	for oz in range(-300, 301, 20):
		for ox in range(-300, 301, 20):
			if found:
				break
			var h0 := f.height_at(ox, oz)
			if h0 < f.water_level + 4.0:
				continue
			var flat := true
			for k in range(0, 17, 2):
				if absf(f.height_at(ox + k, oz) - h0) > 0.25 or f.height_at(ox + k, oz) < f.water_level + 3.0:
					flat = false
					break
			if flat:
				best = Vector2(ox, oz)
				found = true
	check("T149 ebene Teststrecke gefunden", found, str(best))
	var p: PlayerController = w.player
	var speeds := {}
	for mode in ["schild", "ohne", "schild_rennen"]:
		hand.set_shield(mode != "ohne")
		p.place_at(best.x, best.y)
		p.yaw = -PI / 2.0   # Blick nach +x
		var x0 := p.position.x
		var z0 := p.position.z
		var t := 0.0
		while Vector2(p.position.x - x0, p.position.z - z0).length() < 10.0 and t < 12.0:
			p.step(1.0 / 60.0, Vector2(0, 1), false, mode == "schild_rennen")
			t += 1.0 / 60.0
		speeds[mode] = 10.0 / t
	hand.set_shield(false)
	check("T149 Tempo mit Schild 2,0 m/s +-0,1 ueber 10 m", absf(speeds["schild"] - 2.0) <= 0.1, "%.2f m/s" % speeds["schild"])
	check("T149 Rennen mit Schild nicht moeglich (Shift aendert nichts)", absf(speeds["schild_rennen"] - 2.0) <= 0.1, "%.2f m/s" % speeds["schild_rennen"])
	check("T149 Gegenprobe ohne Schild: Gehtempo um 5 m/s", speeds["ohne"] > 4.4 and speeds["ohne"] < 5.6, "%.2f m/s" % speeds["ohne"])

	# --- Werkzeugsperre ---
	hand.owned[&"axe"] = true
	hand.select(&"axe")
	notices.clear()
	hand.set_shield(true)
	hand.swing(true)
	var blocked_swing := not hand.is_swinging()
	var msg_ok := notices.has("Schild oben - Werkzeug gesperrt")
	var bw: float = w.gathering.begin_work(0)
	check("T149 Schild oben: Axt nicht benutzbar, Meldung kommt, Ernten gesperrt", blocked_swing and msg_ok and bw < 0.0, "swing blockiert %s, Meldung %s, begin_work %.1f" % [blocked_swing, msg_ok, bw])
	hand.set_shield(false)
	hand.swing(true)
	check("T149 Gegenprobe: Schild unten, Axt schwingt wieder", hand.is_swinging(), "")
	hand.advance(1.0)
	# Schild im Wasser/Baumodus nicht
	hand.swimming_now = true
	hand.set_shield(true)
	check("T149 Im Wasser kein Schild", not hand.shield_up, "")
	hand.swimming_now = false

	# --- Render 100_schild: Schild oben gegen unten ---
	p.place_at(best.x, best.y)
	p.yaw = -PI / 2.0
	p.pitch = 0.05
	p.camera.rotation.x = p.pitch
	p.rotation.y = p.yaw
	hand.select(&"")
	hand.set_shield(false)
	await frames(2)
	var down: Image = await shot()
	hand.set_shield(true)
	await frames(2)
	var up: Image = await shot()
	up.save_png("res://renders/100_schild.png")
	var n := 0
	for y in range(300, 720, 2):
		for x in range(380, 900, 2):
			var a := down.get_pixel(x, y)
			var b := up.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.08:
				n += 1
	check("T149 Render: Schild im Bild (Pixel, die sich gegen 'unten' aendern)", n > 1500, "%d Pixel" % n)
	print("METRIC schild_tempo %.2f ohne %.2f block_frontal %d seite %d" % [speeds["schild"], speeds["ohne"], h_front, h_side])
	quit(1 if fails > 0 else 0)
