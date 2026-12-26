extends SceneTree

## T418 Teil C: kleiner Schmelzofen. 3 Eisenerz + 1 Holz -> 1 Eisenbarren nach 45 s, hoechstens 5 im Ofen. Welt "klein", Seed 1337, echte Taste E am Modul.
## Grenzfaelle: 2 Erz (zu wenig), Erz ohne Holz, Ueberschuss (15 Erz + 10 Holz -> nur 5 Schuebe, Rest bleibt), 44 s vs. 45 s, Abbauen gibt zurueck.
## Bild: der Ofen steht im gerenderten Frame (Pixel gegen dieselbe Ansicht ohne Ofen). Zugriffe untypisiert: im alten Stand (ohne Ofen) laeuft die Pruefung rot bis zum Ende.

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

## Ofen leeren (auch Restwaerme) und das Gepaeck neu fuellen.
func fresh(uid: int, items: Dictionary) -> Dictionary:
	var pc := st(uid)
	for k in ["in", "out", "work", "heat", "heat_e", "wood_in", "ember_in"]:
		pc.erase(k)
	w.inventory.items = items.duplicate()
	return pc

func state(pc: Dictionary) -> String:
	return "in %d, Restwaerme %d, %s" % [int(pc.get("in", 0)), int(pc.get("heat", 0)), str(w.inventory.items)]

## T551: 1 Torf = 10 Barren, 1 Glutstein = 20 Barren. Eingelegt mit E, geschmolzen ueber die Ofenzeit.
func fuel(uid: int) -> void:
	for f: Array in [[&"peat", "Torf", 10], [&"ember_stone", "Glutstein", 20]]:
		var pc := fresh(uid, {&"iron_ore": 75, f[0]: 1})
		var made := 0
		for k in 6:   # hoechstens 5 je Schub; der letzte E-Druck findet keine Waerme mehr
			await tap(KEY_E)
			if k == 0:
				check("T551 15 Erz + 1 %s: 5 Schuebe, %d Restwaerme" % [f[1], int(f[2]) - 5], int(pc.get("in", 0)) == 5 and int(pc.get("heat", 0)) == int(f[2]) - 5 and inv(f[0]) == 0, state(pc))
			run(226.0)
			made += int(pc.get("out", 0))
		check("T551 1 %s schmilzt genau %d Barren, dann ist Schluss" % [f[1], f[2]], made == int(f[2]) and int(pc.get("heat", 0)) == 0 and inv(&"iron_ore") == 75 - 3 * int(f[2]), "%d Barren, %s" % [made, state(pc)])
	# Reihenfolge: Torf vor Holz vor Glutstein
	var pc := fresh(uid, {&"iron_ore": 15, &"peat": 1, &"wood": 5, &"ember_stone": 1})
	await tap(KEY_E)
	check("T551 Torf brennt vor Holz und Glutstein", inv(&"peat") == 0 and inv(&"wood") == 5 and inv(&"ember_stone") == 1, state(pc))
	pc = fresh(uid, {&"iron_ore": 15, &"wood": 3, &"ember_stone": 1})
	await tap(KEY_E)
	check("T551 Glutstein zuletzt: 3 Holz + 1 Glutstein fuer 5 Schuebe, 18 Restwaerme", inv(&"wood") == 0 and inv(&"ember_stone") == 0 and int(pc.get("heat", 0)) == 18, state(pc))
	w.inventory.items = {}
	farm.on_taken(pc)
	check("T551 Abbau gibt 3 Holz + 1 Glutstein zurueck, keinen Torf", inv(&"wood") == 3 and inv(&"ember_stone") == 1 and inv(&"peat") == 0 and inv(&"iron_ore") == 15, state(pc))
	# Glutstein-Restwaerme heizt spaeter Eingelegtes: beim Abbau wieder Glutstein, nicht zwei Torf
	pc = fresh(uid, {&"iron_ore": 9, &"ember_stone": 1})
	await tap(KEY_E)
	w.inventory.items = {&"iron_ore": 6}
	await tap(KEY_E)
	w.inventory.items = {}
	farm.on_taken(pc)
	check("T551 Restwaerme des Glutsteins bleibt Glutstein (3 + 2 Schuebe nacheinander)", inv(&"ember_stone") == 1 and inv(&"peat") == 0, state(pc))
	# angebrochener Torf ist verbraucht
	pc = fresh(uid, {&"iron_ore": 15, &"peat": 1})
	await tap(KEY_E)
	run(46.0)
	w.inventory.items = {}
	farm.on_taken(pc)
	check("T551 angebrochener Torf kommt nicht zurueck, auch nicht als Holz", inv(&"peat") == 0 and inv(&"wood") == 0 and inv(&"iron_ore") == 12 and inv(&"barren") == 1, state(pc))
	# Speichern und laden (Weg des Spielstands, durch JSON)
	pc = fresh(uid, {&"iron_ore": 15, &"peat": 1})
	await tap(KEY_E)
	var rec: Dictionary = JSON.parse_string(JSON.stringify(Savegame.record_of(pc, "0_0")))
	var back: Dictionary = Savegame.pieces_of([rec])[0]
	check("T551 Restwaerme uebersteht Speichern und Laden (5)", int(back.get("heat", 0)) == 5 and int(back.get("in", 0)) == 5, state(back))
	w.inventory.items = {}
	farm.on_taken(back)
	check("T551 nach dem Laden abgebaut: 1 Torf zurueck, kein Holz", inv(&"peat") == 1 and inv(&"wood") == 0 and inv(&"iron_ore") == 15, state(back))
	# aelterer Spielstand ohne die neuen Felder: wie bisher Holz
	for k in ["heat", "heat_e", "wood_in", "ember_in"]:
		rec.erase(k)
	w.inventory.items = {}
	farm.on_taken(Savegame.pieces_of([rec])[0])
	check("T551 aelterer Spielstand ohne Brennstoff-Felder: 5 Holz zurueck wie bisher", inv(&"wood") == 5 and inv(&"iron_ore") == 15, state({}))
	fresh(uid, {})
	await tap(KEY_E)
	check("T551 leerer Ofen nennt beide Werte", str(farm.message).contains("1 Torf = 10 Barren") and str(farm.message).contains("1 Glutstein = 20 Barren"), str(farm.message))

func _initialize() -> void:
	ToolGuard.watch(self, 450.0)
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
	var rec: Dictionary = Recipes.find(&"smelter")
	check("Rezept Schmelzofen: 6 Stein + 2 Holz + 1 Faser, Werkbank", rec.get("cost", {}) == {&"stone": 6, &"wood": 2, &"fiber": 1} and (rec.get("unlock", {}) as Dictionary).get("art", &"") == &"werkbank", str(rec.get("cost", "kein Rezept")))
	if rec.is_empty() or farm == null:
		check("Ofen nicht pruefbar (alter Stand: kein Modul smelter)", false, "")
		print("INFO fails ", fails)
		quit(1)
		return
	var pos0: Vector3 = p.position
	w.inventory.items = {&"wood": 2, &"stone": 6, &"fiber": 1}
	var nobench: int = put(&"smelter", pos0)
	check("Grenzfall: ohne Werkbank laesst sich der Ofen nicht setzen", nobench <= 0 and b.message.contains("Werkbank"), "uid %d, '%s'" % [nobench, b.message])
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	var bench: int = put(&"workbench", pos0)
	var bpos: Vector3 = st(bench)["pos"] if bench > 0 else pos0
	p.position = bpos + Vector3(0, 0.3, 1.5)   # die Werkbank zaehlt in der Naehe des SPIELERS (Unlocks.workbench_near)
	p.velocity = Vector3.ZERO
	await frames(2)
	w.inventory.items = {&"wood": 2, &"stone": 5, &"fiber": 1}
	var short: int = put(&"smelter", bpos)
	check("Grenzfall Kosten: mit 5 Stein (statt 6) nicht baubar", bench > 0 and short <= 0, "Werkbank %d, uid %d, '%s'" % [bench, short, b.message])
	w.inventory.items = {&"wood": 2, &"stone": 6, &"fiber": 1}
	var uid: int = put(&"smelter", bpos)
	check("Ofen gesetzt, Kosten exakt abgezogen (Stein 0, Holz 0, Faser 0)", uid > 0 and inv(&"stone") == 0 and inv(&"wood") == 0 and inv(&"fiber") == 0, "uid %d, %s, '%s'" % [uid, str(w.inventory.items), b.message])
	if uid <= 0:
		print("INFO fails ", fails)
		quit(1)
		return
	var q: Vector3 = st(uid)["pos"]
	p.position = Vector3(q.x, q.y + 0.15, q.z + 1.7)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.camera.rotation.x = -0.45
	p.reset_fall()
	await frames(6)
	# Bild: Ofen im Frame
	var node: Node3D = b._nodes[uid]
	var img_on := await shot()
	node.visible = false
	var img_off := await shot()
	node.visible = true
	var px := diff_px(img_on, img_off)
	check("Ofen im Bild: >= 3000 Pixel gegen dieselbe Ansicht ohne Ofen (1280x720)", px >= 3000, "%d Pixel" % px)
	# Grenzfall: zu wenig Erz / kein Holz -> nichts verbraucht
	w.inventory.items = {&"iron_ore": 2, &"wood": 1}
	await tap(KEY_E)
	check("Grenzfall 2 Eisenerz + 1 Holz: nichts eingelegt, nichts verbraucht", int(st(uid).get("in", 0)) == 0 and inv(&"iron_ore") == 2 and inv(&"wood") == 1, "in %d, Erz %d, Holz %d" % [int(st(uid).get("in", 0)), inv(&"iron_ore"), inv(&"wood")])
	w.inventory.items = {&"iron_ore": 3}
	await tap(KEY_E)
	check("Grenzfall 3 Eisenerz ohne Holz: nichts eingelegt", int(st(uid).get("in", 0)) == 0 and inv(&"iron_ore") == 3, "in %d, Erz %d" % [int(st(uid).get("in", 0)), inv(&"iron_ore")])
	# Regelfall
	w.inventory.items = {&"iron_ore": 3, &"wood": 1}
	check("Angebot am Ofen: E-Hinweis nennt den Ofen (1 Angebot in Reichweite)", farm.offers().size() == 1 and str(farm.offers()[0]["text"]).contains("Schmelzofen"), str(farm.offers().map(func(o): return o["text"])))
	await tap(KEY_E)
	check("3 Eisenerz + 1 Holz: eingelegt (in 1), Erz und Holz verbraucht", int(st(uid).get("in", 0)) == 1 and inv(&"iron_ore") == 0 and inv(&"wood") == 0, "in %d, %s" % [int(st(uid).get("in", 0)), str(w.inventory.items)])
	run(44.0)
	check("nach 44 s noch kein Barren (Grenzfall unter 45 s)", int(st(uid).get("out", 0)) == 0 and int(st(uid).get("in", 0)) == 1, "out %d, in %d" % [int(st(uid).get("out", 0)), int(st(uid).get("in", 0))])
	run(1.2)
	check("nach 45,2 s genau 1 Barren fertig, nichts mehr in Arbeit", int(st(uid).get("out", 0)) == 1 and int(st(uid).get("in", 0)) == 0, "out %d, in %d" % [int(st(uid).get("out", 0)), int(st(uid).get("in", 0))])
	run(100.0)
	check("danach entsteht nichts von allein (100 s weiter: weiter 1 Barren)", int(st(uid).get("out", 0)) == 1, "out %d" % int(st(uid).get("out", 0)))
	await tap(KEY_E)
	check("E nimmt den Barren (1 Eisenbarren im Gepaeck)", inv(&"barren") == 1 and int(st(uid).get("out", 0)) == 0, "Barren %d" % inv(&"barren"))
	# Grenzfall: Ueberschuss, Kapazitaet 5
	w.inventory.items = {&"iron_ore": 15, &"wood": 10}
	await tap(KEY_E)
	check("Grenzfall 15 Erz + 10 Holz: nur 5 Schuebe (Kapazitaet 5), Rest bleibt (Erz 0, Holz 5)", int(st(uid).get("in", 0)) == 5 and inv(&"iron_ore") == 0 and inv(&"wood") == 5, "in %d, %s" % [int(st(uid).get("in", 0)), str(w.inventory.items)])
	run(45.0 * 5.0 + 1.0)
	check("5 Schuebe ergeben nach 226 s 5 Barren", int(st(uid).get("out", 0)) == 5, "out %d" % int(st(uid).get("out", 0)))
	await tap(KEY_E)   # die 5 fertigen Barren abholen
	check("E gibt die 5 fertigen Barren", inv(&"barren") == 5 and int(st(uid).get("out", 0)) == 0, "Barren %d" % inv(&"barren"))
	await fuel(uid)
	# Grenzfall voll: 5 Schuebe in Arbeit, ein sechster wird abgelehnt (nichts verbraucht)
	w.inventory.items = {&"iron_ore": 15, &"wood": 5}
	await tap(KEY_E)
	w.inventory.items = {&"iron_ore": 3, &"wood": 1}
	var full_in := int(st(uid).get("in", 0))
	await tap(KEY_E)
	check("Ofen voll (5 in Arbeit): sechster Schub abgelehnt, Erz 3 und Holz 1 bleiben, Meldung nennt das Limit", full_in == 5 and int(st(uid).get("in", 0)) == 5 and inv(&"iron_ore") == 3 and inv(&"wood") == 1 and str(farm.message).contains("voll"), "in %d, Erz %d, Holz %d, '%s'" % [int(st(uid).get("in", 0)), inv(&"iron_ore"), inv(&"wood"), str(farm.message)])
	# Abbauen gibt Eingelegtes und Fertiges zurueck: nach 91 s sind 2 fertig, 3 in Arbeit
	run(91.0)
	var ore0 := inv(&"iron_ore")
	var wood0 := inv(&"wood")
	var bar0 := inv(&"barren")
	var o2 := int(st(uid).get("out", 0))
	var i2 := int(st(uid).get("in", 0))
	b.remove(uid)
	check("Ofen abbauen: %d fertige Barren + %d eingelegte Schuebe (je 3 Erz + 1 Holz) kommen zurueck (Holz +5: 3 Schuebe + 2 aus den Baukosten)" % [o2, i2], o2 == 2 and i2 == 3 and inv(&"barren") == bar0 + 2 and inv(&"iron_ore") == ore0 + 9 and inv(&"wood") == wood0 + 3 + 2, "Barren %d (+%d), Erz %d (+%d), Holz %d (+%d)" % [inv(&"barren"), inv(&"barren") - bar0, inv(&"iron_ore"), inv(&"iron_ore") - ore0, inv(&"wood"), inv(&"wood") - wood0])
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
