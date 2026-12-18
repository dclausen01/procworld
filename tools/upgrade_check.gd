extends SceneTree

## T325: Veredelungen. Welt Seed 1337: Bauen per Klick im Tab-Menue an der Werkbank, hoechstens zwei je Werkzeug, Umstecken kostenlos, jede
## Wirkung im Spiel gemessen, Spielstand. Hub und Koop: procworld-server/tools/upgrade_test.py. Gegenprobe: am Stand ohne T325 rot.

var fails := 0
var w: Node
var b: Node
var p: Node
var farm: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff_px(a: Image, c: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

## n Sekunden Ofenzeit in 0,1-s-Schritten ueber dieselbe Funktion, die _process aufruft.
func run(sec: float) -> void:
	var s := 0.0
	while s < sec - 0.0001:
		farm.advance(0.1, 0.0)
		s += 0.1

func st(uid: int) -> Dictionary:
	return b.piece_by_uid(uid)

func inv(m: StringName) -> int:
	return w.inventory.count(m)

## Ersten Platz in Ringen um c, an dem sich id setzen laesst: uid oder -1.
func put(id: StringName, c: Vector3) -> int:
	for r in range(3, 150, 4):
		for k in 24:
			var q := Vector2.from_angle(TAU * k / 24.0) * float(r)
			var pt := Vector3(c.x + q.x, 0.0, c.z + q.y)
			pt.y = w.terrain.height_at(pt.x, pt.z)
			if pt.y <= w.terrain.water_level + 0.5:
				continue
			if absf(w.terrain.height_at(pt.x, pt.z + 1.7) - pt.y) > 0.35 or absf(w.terrain.height_at(pt.x + 1.5, pt.z) - pt.y) > 0.5:
				continue   # ebener Platz: der Spieler soll 1,7 m davor auf gleicher Hoehe stehen
			var uid: int = b.place(id, pt, 0)
			if uid > 0:
				return uid
	return -1

func key(k: Key, shift := false) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.shift_pressed = shift
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(3)

func mouse(btn: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = down
	ev.position = root.get_visible_rect().size * 0.5
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func look(target: Vector3) -> void:
	var d: Vector3 = (target - (p.position + Vector3(0, p.eye_height, 0))).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, w.terrain.height_at(x, z), z)

func click_at(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = root.get_final_transform() * at
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func n_of(m: StringName) -> int:
	return int(w.inventory.count(m))

func stand(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.reset_fall()

func flat_spot() -> Vector2:
	var t = w.terrain
	var best := Vector2.ZERO
	var rough := 1e9
	for k in 1500:
		var q := Vector2.from_angle(k * 2.399) * (10.0 + k * 0.4) + Vector2(p.position.x, p.position.z)
		var h: float = t.height_at(q.x, q.y)
		if h < t.water_level + 2.0:
			continue
		var r := 0.0
		for dz in range(-60, 13, 6):
			for dx in [-4.0, 0.0, 4.0]:
				r = maxf(r, absf(t.height_at(q.x + dx, q.y + dz) - h))
		if r < rough:
			rough = r
			best = q
		if rough < 1.0:
			break
	return best

## Einsetzen ohne Panel (die Wege ueber den Knopf sind oben geprueft).
func fit(ids: Array) -> void:
	w.hand.fitted.clear()
	for id: StringName in ids:
		w.hand.built[id] = true
		w.hand.fitted[id] = true
	w.hand.sync_levels()
	await frames(2)

func open_panel() -> void:
	w.ui.close_panel()
	await frames(2)
	w.ui.open_panel()
	await frames(6)

func press_button(name: String) -> bool:
	var btn: Button = w.ui.find_child(name, true, false) as Button
	if btn == null:
		return false
	var sc: Node = btn.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc != null:
		(sc as ScrollContainer).ensure_control_visible(btn)
		await frames(3)
	await click_at(btn.get_global_rect().get_center())
	await frames(4)
	return true

func text_of(name: String) -> String:
	var l: Label = w.ui.find_child(name, true, false) as Label
	return l.text if l != null else ""

func _initialize() -> void:
	ToolGuard.watch(self, 570.0)
	await process_frame
	Creatures.test_variant = 1
	Creatures.test_dodge = 0.0
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	b = w.builder
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	var cs = w.creatures
	cs.set_process(false)
	w.wildlife.process_mode = Node.PROCESS_MODE_DISABLED
	var hand = w.hand
	if hand.get("fitted") == null:
		check("Veredelungen vorhanden", false, "alter Stand, Axt %d" % hand.UPGRADES[&"axe"][0])
		print("UPGRADE-CHECK ROT (%d Fehler)" % fails)
		quit(1)
		return
	var bow = hand.bow
	hand.force_captured = true
	for t: StringName in [&"axe", &"bow", &"shield"]:
		hand.owned[t] = true

	# ---- Panel: bauen, hoechstens zwei, umstecken
	var spot := flat_spot()
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	stand(ground(spot.x, spot.y))
	await frames(3)
	var bench := -1
	for k in 24:
		var q := Vector2.from_angle(TAU * k / 24.0) * 7.0 + spot + Vector2(0, 8.0)
		bench = b.place(&"workbench", ground(q.x, q.y), 0)
		if bench > 0:
			break
	stand((b.piece_by_uid(bench)["pos"] as Vector3) + Vector3(0, 0.3, 1.5))
	await frames(5)
	w.inventory.items = {&"obsidian": 3, &"ember_stone": 2}
	await open_panel()
	var btn: Button = w.ui.find_child("ModBtn_obsidian_edge", true, false) as Button
	check("Panel: Veredelung sichtbar (Material gehabt), Bogen-Veredelungen ohne Material nicht", btn != null and w.ui.find_child("ModBtn_fletching", true, false) == null, "")
	await press_button("ModBtn_obsidian_edge")
	await press_button("ModBtn_ember_blade")
	check("Klick 'Bauen': zwei Axt-Veredelungen gebaut und eingesetzt, Material verbraucht", hand.mod(&"obsidian_edge") and hand.mod(&"ember_blade") and n_of(&"obsidian") == 0 and n_of(&"ember_stone") == 0, str(hand.fitted.keys()))
	var slots := text_of("ModSlotText_axe")
	check("Panel: Werkzeugzeile zeigt beide Plaetze", slots.contains("Obsidianschneide") and slots.contains("Glutklinge"), "'%s'" % slots)
	var with := await shot()
	(w.ui.find_child("ModSlotText_axe", true, false) as Label).visible = false
	var without := await shot()
	check("... im Bild", diff_px(with, without) >= 200, "%d Pixel" % diff_px(with, without))
	# dritte Veredelung: es gibt nur zwei je Axt - Grenzfall am Bogen
	w.inventory.items = {&"feather": 4, &"lizard_skin": 2, &"frost_crystal": 3, &"obsidian": 1}
	await open_panel()
	await press_button("ModBtn_fletching")
	await press_button("ModBtn_lizard_grip")
	await press_button("ModBtn_frost_string")
	var why := text_of("ModReason_frost_string")
	check("Grenzfall: dritte am Bogen abgelehnt ('hoechstens zwei'), Material bleibt", not hand.built.has(&"frost_string") and n_of(&"frost_crystal") == 3 and why.contains("hoechstens zwei"), "'%s'" % why)
	await press_button("ModBtn_fletching")   # abnehmen
	await press_button("ModBtn_frost_string")
	await press_button("ModBtn_frost_string")   # wieder ab
	var before: Dictionary = w.inventory.items.duplicate()
	await press_button("ModBtn_fletching")
	check("Umstecken kostet nichts", hand.mod(&"fletching") and not hand.mod(&"frost_string") and w.inventory.items == before, str(hand.fitted.keys()))

	# ---- Spielstand
	var path := "user://t325_probe.json"
	var d := Savegame.capture(w.config, p, w.time_of_day, w.inventory, b, w.gathering, w.pois, w.quest, w.weather, hand, w.explore_map, w.boats, w.ponies, w.clothing)
	Savegame.write(d, path)
	var want_b: Array = hand.built.keys()
	var want_f: Array = hand.fitted.keys()
	hand.built = {}
	hand.fitted = {}
	hand.sync_levels()
	var rd := Savegame.read(path)
	Savegame.apply(Savegame.live_view(rd["data"], w.segments, w.pois.taken), p, w.time_of_day, w.inventory, b, w.gathering, w.pois, w.quest, w.weather, hand, w.explore_map, w.boats, w.ponies, w.clothing)
	check("Speichern/Laden: gebaut und eingesetzt bleiben", hand.built.size() == want_b.size() and want_f.all(func(id): return hand.mod(id)) and hand.fitted.size() == want_f.size() and bow.speed_full == 42.0, "%s / %s" % [str(hand.built.keys()), str(hand.fitted.keys())])
	w.ui.close_panel()
	await frames(4)
	stand(ground(spot.x, spot.y))

	# ---- Axt: Schaden, Glutklinge
	hand.select(&"axe")
	await fit([])
	var d0: int = hand.attack_damage()
	await fit([&"obsidian_edge"])
	var d1: int = hand.attack_damage()
	hand.levels[&"axe"] = 2
	var d2: int = hand.attack_damage()
	hand.levels.erase(&"axe")
	check("Axt: 2, mit Obsidianschneide 3, Stahl 5", d0 == 2 and d1 == 3 and d2 == 5, "%d %d %d" % [d0, d1, d2])
	var gi := -1
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"giant":
			gi = i
			break
	for i in cs.list.size():
		if i != gi:
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9
	var giant: Dictionary = cs.list[gi]
	giant["state"] = &"rest"
	giant["pos"] = ground(spot.x, spot.y - 2.2)
	giant["home"] = giant["pos"]
	giant["hp"] = Creatures.max_hp(giant)
	cs._sync()
	await fit([&"ember_blade"])
	await frames(8)
	var hp: float = giant["hp"]
	look((giant["pos"] as Vector3) + Vector3(0, 1.6, 0))
	await click_at(root.get_visible_rect().size / 2.0)
	for k in 60:
		if float(giant["hp"]) < hp:
			break
		await frames(1)
	var first: float = hp - float(giant["hp"])
	var t := 0.0
	var at_t := 0.0
	var giant_hp: float = giant["hp"]
	giant["burns"] = [2.0] if giant.has("burns") else []
	while t < 3.0:
		cs.effects_step(0.05)
		t += 0.05
		if at_t == 0.0 and float(giant["hp"]) < giant_hp:
			at_t = t
	check("Glutklinge (echter Hieb): Treffer 2, nach 2,0 +- 0,1 s noch 1", first == 2.0 and absf(at_t - 2.0) <= 0.1 and hp - float(giant["hp"]) == 3.0, "Treffer %.0f, Nachbrennen nach %.2f s, zusammen %.0f" % [first, at_t, hp - float(giant["hp"])])

	# ---- Bogen
	hand.select(&"bow")
	bow.set_process(false)
	giant["state"] = &"dead"
	giant["respawn"] = 1e9
	cs._sync()
	var full_after := func() -> float:
		w.inventory.items = {&"arrow": 5}
		mouse(MOUSE_BUTTON_LEFT, true)
		var s := 0.0
		while bow.draw_frac() < 0.999 and s < 3.0:
			bow.advance(0.01)
			s += 0.01
		bow.cancel()
		mouse(MOUSE_BUTTON_LEFT, false)
		return s
	await fit([])
	var t0: float = full_after.call()
	await fit([&"lizard_grip"])
	var t1: float = full_after.call()
	check("Echsengriff: volle Spannung nach 0,9 +- 0,05 s (vorher 1,2)", absf(t1 - 0.9) <= 0.05 and absf(t0 - 1.2) <= 0.05, "%.2f -> %.2f s" % [t0, t1])
	var flight := func() -> Array:
		w.inventory.items = {&"arrow": 5}
		stand(ground(spot.x, spot.y))
		var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
		look(eye + Vector3(0, tan(deg_to_rad(15.0)) * 10.0, -10.0))
		await frames(3)
		var n: int = bow.log.size()
		mouse(MOUSE_BUTTON_LEFT, true)
		bow.advance(1.5)
		mouse(MOUSE_BUTTON_LEFT, false)
		var v: float = (bow.flights.back()["vel"] as Vector3).length() if not bow.flights.is_empty() else 0.0
		for k in 400:
			bow.advance(1.0 / 60.0)
			if bow.log.size() > n:
				break
		var hit: Vector3 = bow.log.back()["pos"]
		return [v, Vector2(hit.x - eye.x, hit.z - eye.z).length()]
	await fit([])
	var plain: Array = await flight.call()
	await fit([&"fletching"])
	var feather: Array = await flight.call()
	check("Befiederung: 42 +- 1 m/s, Reichweite bei 15 Grad >= 1,18 x", absf(feather[0] - 42.0) <= 1.0 and absf(plain[0] - 35.0) <= 1.0 and feather[1] >= 1.18 * plain[1], "%.1f -> %.1f m/s, %.1f -> %.1f m" % [plain[0], feather[0], plain[1], feather[1]])
	var recovered := func() -> int:
		bow.set_seed(325)
		w.inventory.items = {&"arrow": 100}
		bow.log.clear()
		var from := ground(spot.x, spot.y) + Vector3(0, 8, 0)
		for k in 100:
			bow.fire(from, Vector3(0, -1, -0.3).normalized(), 1.0)
		for k in 120:
			bow.advance(1.0 / 60.0)
		return bow.log.filter(func(e): return e["lying"]).size()
	stand(ground(spot.x, spot.y + 30.0))
	await fit([])
	var r0: int = recovered.call()
	await fit([&"iron_tips"])
	var r1: int = recovered.call()
	check("Eisenspitzen: von 100 Pfeilen 75 +- 5 aufsammelbar (ohne 50)", absi(r1 - 75) <= 5 and absi(r0 - 50) <= 5, "%d -> %d" % [r0, r1])

	# ---- Frostsehne: echter Schuss auf einen Wolf
	var wi := -1
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"wolf":
			wi = i
			break
	var wolf: Dictionary = cs.list[wi]
	var place := func() -> void:
		wolf["state"] = &"rest"
		wolf["atk"] = &""
		wolf["pos"] = ground(spot.x, spot.y - 8.0)
		wolf["home"] = wolf["pos"]
		wolf["hp"] = 100.0
		wolf["isle"] = &"heimat"
		wolf.erase("slow")
		cs._sync()
	var speed := func() -> float:
		var a: Vector3 = wolf["pos"]
		for k in 20:
			cs._walk(wolf, PI / 2.0, Creatures.W_SPEED * 0.05)
			cs.effects_step(0.05)
		return Vector2(wolf["pos"].x - a.x, wolf["pos"].z - a.z).length()
	await fit([&"frost_string"])
	place.call()
	stand(ground(spot.x, spot.y))
	w.inventory.items = {&"arrow": 5}
	look((wolf["pos"] as Vector3) + Vector3(0, 0.75, 0))
	await frames(3)
	mouse(MOUSE_BUTTON_LEFT, true)
	bow.advance(1.5)
	mouse(MOUSE_BUTTON_LEFT, false)
	for k in 60:
		bow.advance(1.0 / 60.0)
	var hit_ok: bool = float(wolf["hp"]) < 100.0
	var v1: float = speed.call()
	var v2: float = speed.call()
	var v3: float = speed.call()
	var v4: float = speed.call()
	check("Frostsehne: getroffener Wolf laeuft 2,5 +- 0,15 m/s fuer 3 s, danach 5,0", hit_ok and absf(v1 - 2.5) <= 0.15 and absf(v2 - 2.5) <= 0.15 and absf(v3 - 2.5) <= 0.15 and absf(v4 - 5.0) <= 0.2, "Treffer %s: %.2f %.2f %.2f, dann %.2f m/s" % [hit_ok, v1, v2, v3, v4])

	# ---- Schild: Panzerplatte und Feuerschild
	hand.select(&"")
	var push := func() -> void:
		await frames(4)   # die Welt gibt Kegel und Feuerschild an die Kreaturen weiter
		cs.shield_up = true
		p.rotation.y = 0.0
		cs.player_yaw = 0.0
	stand(ground(spot.x, spot.y))
	var at18: Vector3 = p.position + Vector3(sin(deg_to_rad(18.0)) * 3.0, 0, -cos(deg_to_rad(18.0)) * 3.0)
	await fit([])
	await push.call()
	var off: bool = Creatures.shield_blocks(true, 0.0, p.position, at18, cs.shield_half)
	await fit([&"armor_plating"])
	await push.call()
	var on: bool = Creatures.shield_blocks(true, 0.0, p.position, at18, cs.shield_half)
	check("Panzerplatte: Treffer aus 18 Grad geblockt, ohne nicht", on and not off, "Kegel %.0f Grad" % cs.shield_half)
	cs.isle = &"vulkan"
	cs.generate_embers(1337, Vector2(p.position.x, p.position.z))
	var ei := -1
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"ember":
			ei = i
			break
	var ember: Dictionary = cs.list[ei]
	var blast := func(deg: float) -> int:
		stand(ground(spot.x, spot.y))
		var q := Vector2(p.position.x + sin(deg_to_rad(deg)) * 3.0, p.position.z - cos(deg_to_rad(deg)) * 3.0)
		ember["pos"] = ground(q.x, q.y) + Vector3(0, 0.5, 0)
		ember["home"] = ember["pos"]
		ember["state"] = &"chase"
		ember["atk"] = &"windup"
		ember["at"] = 1.19
		ember["hp"] = 10.0
		w.vitals.restore()
		w.vitals.invuln = 0.0
		cs.shield_up = true
		cs.player_yaw = 0.0
		var had: int = w.vitals.quarters
		cs._ember_step(ei, ember, 0.05, p.position)
		return had - w.vitals.quarters
	await fit([])
	await push.call()
	var none: int = blast.call(0.0)
	await fit([&"fire_shield"])
	await push.call()
	var front: int = blast.call(0.0)
	var side: int = blast.call(60.0)
	check("Feuerschild: Feuerstoss frontal 0, aus 60 Grad -2 Herzen; ohne Feuerschild frontal -2", front == 0 and side == 8 and none == 8, "Viertel: ohne %d, frontal %d, Seite %d" % [none, front, side])
	# ---- Feuerschild gegen den Feuerschlag des Drachen (Hub-Weg) und Frostfellbezug
	cs.list.append({"kind": &"dragon", "state": &"chase", "atk": &"", "pos": ground(spot.x, spot.y - 6.0), "isle": &"vulkan", "hp": 750.0})
	var di: int = cs.list.size() - 1
	var dragon_hit := func() -> int:   # 1 = getroffen (der Feuerschlag ist toedlich ohne Ruestung, darum das Signal statt der Lebensdifferenz)
		w.vitals.restore()
		w.vitals.invuln = 0.0
		var got := []
		var probe := func(_i, h): got.append(h)
		cs.attack_struck.connect(probe)
		cs.on_hub_damage(cs.hub_of(di), p.position)
		cs.attack_struck.disconnect(probe)
		return 1 if got == [true] else 0
	stand(ground(spot.x, spot.y))
	await fit([])
	await push.call()
	var d_plain: int = dragon_hit.call()
	await fit([&"fire_shield"])
	stand(ground(spot.x, spot.y))   # der toedliche Treffer hat an den Start zurueckgesetzt
	await push.call()
	var d_shield: int = dragon_hit.call()
	check("Feuerschlag des Drachen: mit Feuerschild frontal 0, mit einfachem Schild Schaden", d_plain == 1 and d_shield == 0, "Treffer %d -> %d" % [d_plain, d_shield])
	cs.list.remove_at(di)
	var bites := func() -> Array:
		var out := []
		for isle: StringName in [&"tropen", &"nord"]:
			cs.poison_t = -1.0
			p.chill_t = 0.0
			w.vitals.restore()
			w.vitals.invuln = 0.0
			cs.shield_up = false
			cs._hurt({"kind": &"wolf", "isle": isle, "pos": p.position + Vector3(0, 0, -2)}, 1)
			out.append(cs.poison_t >= 0.0 if isle == &"tropen" else p.chill_t > 0.0)
		return out
	await fit([])
	await frames(2)
	var open_b: Array = bites.call()
	await fit([&"frost_cover"])
	await frames(2)
	var cover_b: Array = bites.call()
	check("Frostfellbezug: Gift- und Frostbiss wirken nicht (ohne Bezug beide)", open_b == [true, true] and cover_b == [false, false], "%s -> %s" % [str(open_b), str(cover_b)])
	print("UPGRADE-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
