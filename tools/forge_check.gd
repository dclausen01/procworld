extends SceneTree

## T239: Waffen am Schmelzofen aufwerten (Shift+E). Welt "klein", Seed 1337, echte Tasten und Maustasten. Axt/Bogen gegen den Riesen (Leben aus
## data/creatures.gd), Schildkegel 15/20/25 Grad ueber den Angriffsschritt der Kreaturen, Hinweis als Pixel im Bild, Spielstand.
## Gegenprobe: am Stand ohne T239 bleibt alles auf Stufe 0 (rot).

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

func level(id: StringName) -> int:
	var v = w.hand.get("levels")
	return int(v.get(id, 0)) if v != null else 0

func hold(id: StringName) -> void:
	w.hand.select(id)

## Pixel, die der Hinweis (Interact-Label) im Bild ausmacht.
func hint_px() -> int:
	var lab: Label = w.interact.get("_label")
	var a := await shot()
	lab.visible = false
	var c := await shot()
	lab.visible = true
	return diff_px(a, c)

func only(i: int, at: Vector3) -> Dictionary:
	var cs = w.creatures
	for j in cs.list.size():
		if j != i:
			cs.list[j]["state"] = &"dead"
			cs.list[j]["respawn"] = 1e9
	var cr: Dictionary = cs.list[i]
	cr["state"] = &"rest"
	cr["atk"] = &""
	cr["cd"] = 0.0
	cr["pause"] = 0.0
	cr["t"] = 100.0
	cr["isle"] = &"heimat"
	cr["var"] = 1   # Variante B: Faktor 1 auf Leben und Schaden
	cr["hp"] = Creatures.max_hp(cr)
	cr["home"] = at
	cr["pos"] = at
	cr.erase("crowd")
	cr.erase("prov")
	cs._sync()
	return cr

## Echte Schlaege (LMB) gegen den Riesen, bis er faellt; gezaehlt werden die Hiebe, die Leben kosten (Ausweichen zaehlt nicht).
func axe_blows(i: int, spot: Vector2) -> int:
	var cs = w.creatures
	var cr := only(i, ground(spot.x, spot.y))
	p.position = ground(spot.x, spot.y + 2.2) + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	var hits := 0
	for k in 80:
		cr["state"] = &"rest" if cr["state"] != &"dead" else &"dead"
		look(cr["pos"] + Vector3(0, 1.6, 0))
		var hp0: float = cr["hp"]
		mouse(MOUSE_BUTTON_LEFT, true)
		mouse(MOUSE_BUTTON_LEFT, false)
		for s in 10:
			w.hand.advance(0.05)
		if float(cr["hp"]) < hp0 or cr["state"] == &"dead":
			hits += 1
		if cr["state"] == &"dead":
			return hits
	return -1

## Volle Zuege (LMB halten, loslassen), bis er faellt.
func bow_shots(i: int, spot: Vector2) -> int:
	var cr := only(i, ground(spot.x, spot.y))
	p.position = ground(spot.x, spot.y + 8.0) + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	var hits := 0
	for k in 60:
		w.inventory.items[&"arrow"] = 5
		cr["state"] = &"rest" if cr["state"] != &"dead" else &"dead"
		look(cr["pos"] + Vector3(0, 2.2, 0))
		var hp0: float = cr["hp"]
		mouse(MOUSE_BUTTON_LEFT, true)
		w.hand.bow.advance(1.5)
		mouse(MOUSE_BUTTON_LEFT, false)
		for s in 40:
			w.hand.bow.advance(0.05)
		if float(cr["hp"]) < hp0 or cr["state"] == &"dead":
			hits += 1
		if cr["state"] == &"dead":
			return hits
	return -1

## Schild oben (RMB), Nachtkreatur greift unter `deg` Grad zur Blickrichtung an: verlorene Viertel (0 = geblockt).
func shield_loss(i: int, spot: Vector2, deg: float) -> int:
	var cs = w.creatures
	p.position = ground(spot.x, spot.y) + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.pitch = 0.0
	p.camera.rotation.x = 0.0
	var a := deg_to_rad(deg)
	var at := ground(spot.x - sin(a) * 1.6, spot.y - cos(a) * 1.6)
	var cr := only(i, at)
	cr["state"] = &"chase"
	cr["target"] = p.position
	mouse(MOUSE_BUTTON_RIGHT, true)
	await frames(3)
	w.vitals.restore()
	w.vitals.invuln = 0.0
	cs.shield_up = w.hand.shield_up
	cs.player_yaw = p.yaw
	cs.shield_half = p.get("shield_half") if p.get("shield_half") != null else 15.0
	var q0: int = w.vitals.quarters
	for k in 240:
		cs.advance(1.0 / 60.0, p.position)
		if w.vitals.quarters < q0 or cr["atk"] == &"strike":
			break
	var up: bool = w.hand.shield_up
	mouse(MOUSE_BUTTON_RIGHT, false)
	await frames(2)
	var lost: int = q0 - w.vitals.quarters
	w.vitals.restore()
	return lost if up else -99

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	b = w.builder
	p = w.player
	farm = w.get_node_or_null("Farm")
	w.time_of_day.hours_per_second = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	var hand = w.hand
	hand.force_captured = true
	for id in [&"axe", &"bow", &"shield"]:
		hand.owned[id] = true
	var pos0: Vector3 = p.position
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	var bench: int = put(&"workbench", pos0)
	var bpos: Vector3 = st(bench)["pos"] if bench > 0 else pos0
	p.position = bpos + Vector3(0, 0.3, 1.5)
	await frames(2)
	var oven: int = put(&"smelter", bpos)
	check("Ofen steht", oven > 0, b.message)
	var op: Vector3 = st(oven)["pos"]
	var front := ground(op.x, op.z + 1.7) + Vector3(0, 0.05, 0)
	var at_oven := func() -> void:
		p.position = front
		p.velocity = Vector3.ZERO
		look(op + Vector3(0, 0.6, 0))

	# ---- Aufwerten per Shift+E
	for spec in [[&"axe", &"axe"], [&"bow", &"bow"], [&"", &"shield"]]:
		var id: StringName = spec[1]
		var nm: String = HandTool.tool_name(id)
		at_oven.call()
		hold(spec[0])
		w.inventory.items = {}
		await frames(20)
		await key(KEY_E, true)
		var msg1: String = hand.message
		check("%s: ohne Barren abgelehnt mit Meldung" % nm, level(id) == 0 and msg1.contains("fehlt") and msg1.contains("Eisenbarren"), "Stufe %d, '%s'" % [level(id), msg1])
		w.inventory.items = {&"barren": 2}
		await frames(20)
		var line := str(w.interact.get("_label").text)
		var px := await hint_px()
		check("%s: Hinweis am Ofen nennt Shift+E, Stufe und Kosten (im Bild)" % nm, line.contains("Shift+E") and line.contains("%s auf Eisen aufwerten (2 Eisenbarren)" % nm) and px >= 400, "'%s', %d Pixel" % [line.replace("\n", " | "), px])
		await key(KEY_E)
		check("%s: E allein wertet nicht auf (bleibt Einlegen/Entnehmen)" % nm, level(id) == 0 and w.inventory.count(&"barren") == 2, "Stufe %d, Barren %d" % [level(id), w.inventory.count(&"barren")])
		await key(KEY_E, true)
		check("%s: 2 Barren -> Eisen, genau einmal bezahlt" % nm, level(id) == 1 and w.inventory.count(&"barren") == 0, "Stufe %d, Barren %d" % [level(id), w.inventory.count(&"barren")])
		w.inventory.items = {&"barren": 4, &"iron_ore": 1}
		await key(KEY_E, true)
		check("%s: Stahl mit 4 Barren + 1 Erz abgelehnt, nichts verbraucht" % nm, level(id) == 1 and w.inventory.count(&"barren") == 4 and w.inventory.count(&"iron_ore") == 1 and hand.message.contains("Eisenerz"), "Stufe %d, '%s'" % [level(id), hand.message])
		w.inventory.items = {&"barren": 5, &"iron_ore": 3}
		await key(KEY_E, true)
		check("%s: 4 Barren + 2 Erz -> Stahl" % nm, level(id) == 2 and w.inventory.count(&"barren") == 1 and w.inventory.count(&"iron_ore") == 1, "Stufe %d, Barren %d, Erz %d" % [level(id), w.inventory.count(&"barren"), w.inventory.count(&"iron_ore")])
		await key(KEY_E, true)
		check("%s: weiter geht es nicht (Meldung 'schon Stahl', nichts verbraucht)" % nm, level(id) == 2 and w.inventory.count(&"barren") == 1 and hand.message.contains("schon Stahl"), "'%s'" % hand.message)

	# ---- Spielstand
	DirAccess.make_dir_recursive_absolute(OS.get_user_data_dir())
	w.solo_path = "user://forge_check.save"
	var lv0 := [level(&"axe"), level(&"bow"), level(&"shield")]
	w.inventory.items[&"barren"] = 3
	w.inventory.items[&"iron_ore"] = 7
	var saved_ok: bool = w.save_game()
	if hand.get("levels") != null:
		hand.levels.clear()
		hand.sync_levels()
	w.inventory.items = {}
	Savegame.apply(Savegame.live_view(Savegame.read("user://forge_check.save")["data"], w.segments, w.pois.taken), w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand)
	await frames(5)
	print("INFO gespeichert ", saved_ok)
	check("Speichern/Laden: Stufen, Barren und Erz bleiben", [level(&"axe"), level(&"bow"), level(&"shield")] == lv0 and lv0 == [2, 2, 2] and w.inventory.count(&"barren") == 3 and w.inventory.count(&"iron_ore") == 7, "%s, Barren %d, Erz %d" % [str([level(&"axe"), level(&"bow"), level(&"shield")]), w.inventory.count(&"barren"), w.inventory.count(&"iron_ore")])

	# ---- Schaden gegen den Riesen und Schildkegel
	var cs = w.creatures
	var giant := -1
	var night := -1
	for i in cs.list.size():
		var k := Creatures.kind_of(cs.list[i])
		if k == &"giant" and giant < 0:
			giant = i
		if k == &"" and night < 0:
			night = i
	check("Riese und Nachtkreatur vorhanden", giant >= 0 and night >= 0, "%d / %d von %d" % [giant, night, cs.list.size()])
	if giant >= 0:
		var spot := open_spot()
		var hp: float = float(CreatureTable.ROWS[&"giant"]["leben"])
		var blows := []
		var arrows := []
		for l in 3:
			if hand.get("levels") != null:
				hand.levels = {&"axe": l, &"bow": l, &"shield": l}
				hand.sync_levels()
			hold(&"axe")
			blows.append(axe_blows(giant, spot))
			hold(&"bow")
			arrows.append(bow_shots(giant, spot))
		var wa := [ceili(hp / 2.0), ceili(hp / 3.0), ceili(hp / 4.0)]
		var wb := [ceili(hp / 3.0), ceili(hp / 4.0), ceili(hp / 5.0)]
		check("Axt gegen Riesen (%d Leben): Hiebe %s (+-1)" % [hp, str(wa)], range(3).all(func(l): return absi(blows[l] - wa[l]) <= 1), str(blows))
		check("Bogen voll gegen Riesen: Pfeile %s (+-1)" % str(wb), range(3).all(func(l): return absi(arrows[l] - wb[l]) <= 1), str(arrows))
	if night >= 0:
		var spot2 := open_spot()
		w.time_of_day.hour = 23.0
		var table := {}
		for l in 3:
			if hand.get("levels") != null:
				hand.levels = {&"shield": l}
				hand.sync_levels()
			hold(&"")
			var row := []
			for deg in [8.0, 18.0, 22.0, 30.0]:
				row.append(await shield_loss(night, spot2, deg) > 0)
			table[l] = row
		check("Schild (getroffen bei 8/18/22/30 Grad): Stufe 0 nein/ja/ja/ja, Eisen nein/nein/ja/ja, Stahl nein/nein/nein/ja", table[0] == [false, true, true, true] and table[1] == [false, false, true, true] and table[2] == [false, false, false, true], str(table))
	print("FORGE-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

## Flache, trockene Stelle mit freiem Feld nach +Z (Riese, 8 m Abstand).
func open_spot() -> Vector2:
	var t = w.terrain
	var best := Vector2.ZERO
	var rough := 1e9
	for k in 700:
		var q := Vector2.from_angle(k * 2.399) * (20.0 + k * 0.5) + Vector2(p.position.x, p.position.z)
		var h: float = t.height_at(q.x, q.y)
		if h < t.water_level + 2.0:
			continue
		var r := 0.0
		for dz in [-3.0, 0.0, 3.0, 6.0, 9.0]:
			for dx in [-3.0, 0.0, 3.0]:
				r = maxf(r, absf(t.height_at(q.x + dx, q.y + dz) - h))
		if r < rough:
			rough = r
			best = q
		if rough < 0.4:
			break
	return best
