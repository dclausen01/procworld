extends SceneTree

## T152: Bogen lokal. Spannzeit, Reichweite bei 15 Grad (und ungespannt), Schaden voll/halb, Pfeile herstellen (2 Holz + 1 Faser -> 4), Einschlag/Liegenbleiben
## (fester Seed), Aufsammeln, hoechstens 12 im Umlauf, "Keine Pfeile" ohne Schuss, Reh ueberlebt einen Volltreffer (flieht, kein Loot), Pony, echte Maustasten,
## Render 103. Zeit laeuft in festen Schritten von Hand.
var fails := 0
var w: Node
var bow: Bow
const DT := 1.0 / 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func run(secs: float) -> void:
	var t := 0.0
	while t < secs - 1e-9:
		bow.advance(DT)
		t += DT

func fly_out() -> void:
	var n := 0
	while not bow.flights.is_empty() and n < 600:
		bow.advance(DT)
		n += 1

## Richtung von `from` auf `to`, um den Fall auf dieser Strecke angehoben (Tempo v).
static func aim(from: Vector3, to: Vector3, v: float) -> Vector3:
	var d := to - from
	var t := Vector2(d.x, d.z).length() / v
	return (d + Vector3(0, 0.5 * Bow.ARROW_G * t * t, 0)).normalized()

## Reichweite auf ebenem Boden: Abschuss aus 1,6 m Hoehe unter `deg` Grad mit Spannung frac. Eigene Bahn ohne Gelaende (terrain = null).
func range_of(deg: float, frac: float) -> float:
	var b := Bow.new()
	b.inventory = Inventory.new()
	b.inventory.items = {&"arrow": 1}
	root.add_child(b)
	var a := deg_to_rad(deg)
	b.fire(Vector3(0, 1.6, 0), Vector3(cos(a), sin(a), 0), frac)
	var f: Dictionary = b.flights[0]
	var prev: Vector3 = f["pos"]
	for k in 1000:
		b.advance(DT)
		var p: Vector3 = f["pos"]
		if p.y <= 0.0:
			var u := prev.y / (prev.y - p.y)
			b.queue_free()
			return lerpf(prev.x, p.x, u)
		prev = p
	b.queue_free()
	return -1.0

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	Creatures.test_dodge = 0.0   # T161: Ausweichen aus (Treffer sicher); die Quoten prueft dodge_check
	ToolGuard.watch(self, 400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.creatures.set_process(false)
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	bow = w.bow
	bow.set_process(false)
	var inv: Inventory = w.inventory
	var hand: HandTool = w.hand

	# --- Herstellen ---
	inv.items = {&"wood": 8, &"fiber": 4, &"stone": 0}
	check("T152 ohne Bogen keine Pfeile herstellbar", not Bow.craft_arrows(inv, hand.owned.has(&"bow")), Bow.craft_state(inv, false)["reason"])
	hand.owned[&"bow"] = true
	var ok_c := Bow.craft_arrows(inv, true)
	check("T152 Pfeile: 2 Holz + 1 Faser -> 4 Pfeile", ok_c and inv.count(&"arrow") == 4 and inv.count(&"wood") == 6 and inv.count(&"fiber") == 3, "Pfeile %d, Holz %d, Faser %d" % [inv.count(&"arrow"), inv.count(&"wood"), inv.count(&"fiber")])
	var br := HandTool.recipe(&"bow")
	check("T152 Bogen-Rezept 4 Holz + 2 Faser", br["cost"] == {&"wood": 4, &"fiber": 2}, str(br["cost"]))

	# --- Spannzeit ---
	inv.items[&"arrow"] = 4
	bow.press()
	var t := 0.0
	while bow.draw_frac() < 1.0 and t < 3.0:
		bow.advance(DT)
		t += DT
	print("METRIC spannzeit %.3f s" % t)
	check("T152 Spannzeit 1,2 s +-0,1 bis volle Spannung", absf(t - 1.2) <= 0.1, "%.3f s" % t)
	bow.cancel()

	# --- Reichweite ---
	var r15 := range_of(15.0, 1.0)
	var r0 := range_of(15.0, 0.0)
	var r45 := range_of(45.0, 1.0)
	print("METRIC reichweite 15_grad voll %.1f m, ungespannt %.1f m (Verhaeltnis %.2f), 45_grad voll %.1f m" % [r15, r0, r0 / r15, r45])
	check("T152 Reichweite bei 15 Grad, voll gespannt: 40 m +-2", absf(r15 - 40.0) <= 2.0, "%.1f m" % r15)
	check("T152 ungespannt: halbe Reichweite (0,45 .. 0,55)", r0 / r15 >= 0.45 and r0 / r15 <= 0.55, "%.1f m" % r0)
	check("T152 Pfeil 35 m/s voll gespannt", absf(Bow.speed_of(1.0) - 35.0) < 1e-6, "%.1f m/s" % Bow.speed_of(1.0))

	# --- Schaden: voll 3, halb 1,5 (Nachtkreatur, 6 Leben) ---
	var cs: Creatures = w.creatures
	var ci := -1
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"":
			ci = i
			break
	var cr: Dictionary = cs.list[ci]
	var shots_dmg := []
	for frac in [1.0, 0.5]:
		cr["hp"] = Creatures.HP
		cr["state"] = &"rest"
		cr["atk"] = &""
		var target: Vector3 = (cr["pos"] as Vector3) + Vector3(0, 1.2, 0)
		var from: Vector3 = target + Vector3(8.0, 0.6, 0.0)
		inv.items[&"arrow"] = 1
		bow.fire(from, aim(from, target, Bow.speed_of(frac)), frac)
		fly_out()
		shots_dmg.append(Creatures.HP - float(cr["hp"]))
	print("METRIC schaden voll %.1f halb %.1f (Leben 6 -> %.1f / %.1f)" % [shots_dmg[0], shots_dmg[1], 6.0 - shots_dmg[0], 6.0 - shots_dmg[1]])
	check("T152 Schaden voll gespannt 3 (Leben 6 -> 3)", absf(shots_dmg[0] - 3.0) < 1e-6, "%.1f" % shots_dmg[0])
	check("T152 Schaden halb gespannt 1,5 (Leben 6 -> 4,5)", absf(shots_dmg[1] - 1.5) < 1e-6, "%.1f" % shots_dmg[1])
	cr["hp"] = Creatures.HP
	cr["state"] = &"rest"

	# --- 4 Pfeile in den Boden, liegen bleiben (fester Seed), aufsammeln ---
	for a in bow.lying:
		a["node"].queue_free()
	bow.lying.clear()
	bow.log.clear()
	bow.set_seed(1337)
	var sp: Vector2 = w.terrain.find_spawn()
	var origin := Vector3(sp.x, w.terrain.height_at(sp.x, sp.y) + 1.6, sp.y)
	w.player.place_at(sp.x + 200.0, sp.y)   # weit weg: nichts wird beim Schiessen schon aufgesammelt
	inv.items[&"arrow"] = 4
	for k in 4:
		var ang := float(k) * 0.4
		bow.fire(origin, Vector3(cos(ang), -0.25, sin(ang)).normalized(), 0.6)
		fly_out()
	var n_lying := bow.lying.size()
	var lands := bow.log.map(func(e): return e["lying"])
	print("METRIC vier_schuesse liegen_geblieben %d %s, Pfeile danach %d" % [n_lying, str(lands), inv.count(&"arrow")])
	check("T152 4 Pfeile geschossen: Vorrat 4 -> 0", inv.count(&"arrow") == 0 and bow.log.size() == 4, "%d" % inv.count(&"arrow"))
	check("T152 fester Seed: 2 von 4 bleiben liegen (je zwei Pfeile genau einer)", n_lying == 2, "%d %s" % [n_lying, str(lands)])
	for a in bow.lying.duplicate():
		w.player.global_position = a["pos"] + Vector3(0.5, 0.0, 0.0)
		bow.advance(DT)
	check("T152 Aufsammeln im Vorbeigehen: 2 Pfeile zurueck, nichts liegt mehr", inv.count(&"arrow") == n_lying and bow.lying.is_empty(), "%d" % inv.count(&"arrow"))
	# Haeufigkeit ueber 200 Schuesse
	w.player.place_at(sp.x + 200.0, sp.y)
	inv.items[&"arrow"] = 200
	bow.log.clear()
	var max_lying := 0
	for k in 200:
		var ang2 := float(k) * 0.7
		bow.fire(origin, Vector3(cos(ang2), -0.3, sin(ang2)).normalized(), 0.3)
		fly_out()
		max_lying = maxi(max_lying, bow.lying.size())
	var stay := bow.log.filter(func(e): return e["lying"]).size()
	print("METRIC 200_schuesse liegen_geblieben %d (%.0f %%), hoechstens %d gleichzeitig im Umlauf" % [stay, stay / 2.0, max_lying])
	check("T152 50 % bleiben liegen (200 Schuesse: genau 100)", stay == 100, "%d von 200" % stay)
	check("T152 hoechstens 12 im Umlauf (nie ueberschritten)", max_lying == 12 and bow.lying.size() == 12, "max %d" % max_lying)

	# --- ohne Pfeile ---
	inv.items[&"arrow"] = 0
	var notes := []
	bow.notice.connect(func(m): notes.append(m))
	var pressed := bow.press()
	var fired := bow.fire(origin, Vector3.FORWARD, 1.0)
	check("T152 ohne Pfeile: 'Keine Pfeile' und kein Schuss (Gegenprobe)", not pressed and not fired and bow.flights.is_empty() and notes.has("Keine Pfeile"), str(notes))

	# --- Reh: Volltreffer toetet nicht ---
	var wl: Wildlife = w.wildlife
	var di := -1
	for i in wl.animals.size():
		if wl.animals[i]["sp"] == &"deer":
			di = i
			break
	var deer: Dictionary = wl.animals[di]
	var n_animals := wl.animals.size()
	var dpos: Vector3 = (deer["pos"] as Vector3) + Vector3(0, 0.5, 0)
	var dfrom := dpos + Vector3(10.0, 0.8, 0.0)
	var inv_before := inv.items.duplicate()
	inv.items[&"arrow"] = 1
	inv_before[&"arrow"] = 0
	bow.log.clear()
	bow.fire(dfrom, aim(dfrom, dpos, Bow.speed_of(1.0)), 1.0)
	fly_out()
	var hit_deer: bool = bow.log.size() == 1 and bow.log[0]["what"] == "animal" and bow.log[0]["i"] == di
	var p0: Vector3 = deer["pos"]
	for k in 60:
		wl.advance(DT, Vector3(INF, 0, INF))
	var fled: float = Vector2(deer["pos"].x - p0.x, deer["pos"].z - p0.z).length()
	var loot := false
	for k in inv.items:
		if k != &"arrow" and inv.count(k) != int(inv_before.get(k, 0)):
			loot = true
	print("METRIC reh volltreffer %s, danach flucht %.1f m in 1 s (Zustand %s), Tiere %d -> %d" % [str(hit_deer), fled, deer["state"], n_animals, wl.animals.size()])
	check("T152 Reh: Volltreffer (3 Schaden) toetet nicht, es flieht, kein Loot", hit_deer and wl.animals.size() == n_animals and fled > 3.0 and not loot, "%.1f m geflohen" % fled)

	# --- Pony: wie ein Hieb ---
	var pn: Ponies = w.ponies
	var pi := 0
	pn.list[pi]["trust"] = 0.8
	var ppos: Vector3 = (pn.list[pi]["pos"] as Vector3) + Vector3(0, Ponies.MID_H, 0)
	var pfrom := ppos + Vector3(8.0, 0.5, 0.0)
	inv.items[&"arrow"] = 1
	bow.log.clear()
	bow.fire(pfrom, aim(pfrom, ppos, Bow.speed_of(1.0)), 1.0)
	fly_out()
	check("T152 Pony getroffen: Zutraulichkeit sinkt wie beim Hieb", bow.log.size() == 1 and bow.log[0]["what"] == "pony" and float(pn.list[pi]["trust"]) < 0.8, "%.2f" % float(pn.list[pi]["trust"]))

	# --- echte Maustasten: halten spannt, loslassen schiesst ---
	for a in bow.lying:   # die liegenden Pfeile der Testschuesse weg, sonst sammelt der Spieler sie hier auf
		a["node"].queue_free()
	bow.lying.clear()
	hand.force_captured = true
	hand.select(&"bow")
	inv.items[&"arrow"] = 3
	bow.set_process(true)
	w.player.place_at(sp.x, sp.y)
	w.player.pitch = 0.26
	w.player.camera.rotation.x = 0.26
	await frames(2)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	root.push_input(ev)
	await frames(2)
	var drew := bow.drawing
	await create_timer(0.6).timeout
	var mid_frac := bow.draw_frac()
	var ev2 := InputEventMouseButton.new()
	ev2.button_index = MOUSE_BUTTON_LEFT
	ev2.pressed = false
	root.push_input(ev2)
	await frames(2)
	print("METRIC maus spannt %s, Spannung nach 0,6 s %.2f, Pfeile 3 -> %d, im Flug %d" % [str(drew), mid_frac, inv.count(&"arrow"), bow.flights.size()])
	check("T152 Maustaste halten spannt, loslassen schiesst (echte Eingabe)", drew and mid_frac > 0.3 and mid_frac < 0.99 and inv.count(&"arrow") == 2 and bow.flights.size() >= 1, "Spannung %.2f" % mid_frac)
	# Schild bricht das Spannen ab
	hand.owned[&"shield"] = true
	root.push_input(ev)
	await frames(2)
	hand.set_shield(true)
	var cancelled := not bow.drawing
	hand.set_shield(false)
	root.push_input(ev2)
	await frames(2)
	check("T152 Schild hoch bricht das Spannen ab (kein Schuss)", cancelled and inv.count(&"arrow") == 2, "Pfeile %d" % inv.count(&"arrow"))

	# --- Render 103: Bogen gespannt, ein Pfeil im Flug ---
	bow.set_process(false)
	w.time_of_day.hour = 15.0
	w._hud_layer.visible = true
	inv.items[&"arrow"] = 6
	var cam: Camera3D = w.player.camera
	w.player.pitch = 0.12
	cam.rotation.x = 0.12
	await frames(4)
	var dir := -cam.global_transform.basis.z
	bow.fire(cam.global_position + dir * 0.4 + Vector3(0, -0.25, 0), (dir + cam.global_transform.basis.x * 0.06).normalized(), 1.0)
	for k in 4:
		bow.advance(DT)
	bow.press()
	bow.draw_t = 0.9
	hand.advance(0.0)
	w.ui._process(0.0)
	await frames(6)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://renders/103_bogen.png"))
	print("INFO Render renders/103_bogen.png")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
