extends SceneTree

## T540: Eingesetzte Veredelungen sind am Geraet in der Hand zu sehen. Gemessen im Bild (Ego-Sicht vor dem Himmel): je Veredelung dasselbe Bild mit und
## ohne sie; gezaehlt werden nur geaenderte Pixel in ihrer Farbe. Eingesetzt wird ueber den Knopf der Werkbank (Veredelung.press), gespannt, geschossen,
## geschlagen und geblockt mit echten Maustasten. Grenzfaelle: zwei zugleich, Sattel, Pfeil im Flug, mitten im Hieb, wieder abgenommen = Bild wie vorher.
var fails := 0
var w: Node
var pl: PlayerController
var hand: HandTool
var win := Vector2i(1280, 720)
var k := 1.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(2)
	return root.get_texture().get_image()

func click(btn: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = down
	ev.position = Vector2(win) * 0.5
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func play(n: int) -> void:
	for i in n:
		hand.bow.advance(1.0 / 60.0)
		pl._physics_process(1.0 / 60.0)
		hand.advance(1.0 / 60.0)

func fit(id: StringName, on: bool) -> void:
	if hand.fitted.has(id) != on:
		var msg := Veredelung.press(id, hand, true)
		if hand.fitted.has(id) != on:
			print("INFO %s: %s" % [id, msg])

static func of_color(kind: StringName, c: Color) -> bool:
	match kind:
		&"fletching":
			return minf(c.r, minf(c.g, c.b)) > 0.5 and c.r > c.b - 0.12 or c.r > 0.35 and c.r > 1.8 * c.g and c.r > 1.6 * c.b
		&"plume":   # nur das Rot der Fahne: der befiederte Pfeil ist schneller, sein heller Rest liegt auch in b3036 woanders
			return c.r > 0.15 and c.r > 2.2 * c.g and c.r > 2.2 * c.b
		&"lizard_grip":
			return c.g > 1.25 * c.r and c.g > 1.25 * c.b
		&"frost_string":
			return c.b > 0.45 and c.b > 1.25 * c.r
		&"iron_tips":
			return c.b > 1.1 * c.r and maxf(c.r, maxf(c.g, c.b)) < 0.62
		&"obsidian_edge":
			return maxf(c.r, maxf(c.g, c.b)) < 0.42 and c.b >= c.g
		&"ember_blade":
			return c.r > 0.75 and c.r > 1.35 * c.b and c.g < 0.93 * c.r
		&"armor_plating":
			return c.b >= c.r and maxf(c.r, c.b) - minf(c.r, c.g) < 0.2
		&"frost_cover":
			return minf(c.r, minf(c.g, c.b)) > 0.45 and absf(c.r - c.b) < 0.2
		&"fire_shield":
			return c.r > 1.8 * c.g and c.r > 1.8 * c.b
	return false

## [geaenderte Pixel in der Farbe der Veredelung, geaenderte Pixel, davon im Fadenkreuz (+- 4 px)]
func diff(a: Image, b: Image, kind: StringName) -> Array:
	var n := 0
	var all := 0
	var cross := 0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.1:
				all += 1
				n += int(of_color(kind, p))
				cross += int(absi(x - win.x / 2) <= 4 and absi(y - win.y / 2) <= 4)
	return [n, all, cross]

func same(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			n += int(a.get_pixel(x, y) != b.get_pixel(x, y))
	return n

## Alle `ids` einzeln in der jetzigen Haltung: mit gegen ohne.
func each(ort: String, ids: Dictionary) -> void:
	for i in 4:   # der Arm stellt sich erst nach dem naechsten Schritt fertig (auch in b3036: 3063 Pixel mitten im Hieb)
		hand.advance(0.0)
		await frames(1)
	var off := await shot()
	for id: StringName in ids:
		fit(id, true)
		hand.advance(0.0)
		var on := await shot()
		on.save_png("res://renders/t540_%s_%s_%d.png" % [id, ort.replace(" ", "_").replace(",", ""), win.x])
		var d := diff(on, off, id)
		var need := int(ids[id] * k * k)
		check("T540 %s, %s: im Bild (>= %d Pixel in ihrer Farbe), Fadenkreuz frei" % [Veredelung.TABLE[id]["name"], ort, need], d[0] >= need and d[2] == 0, "%d (geaendert %d, Fadenkreuz %d)" % d)
		fit(id, false)
		hand.advance(0.0)
	var again := await shot()
	if same(again, off) > 0:   # wo weicht es ab? (Hintergrund oder Geraet)
		var box := Rect2i()
		for y in again.get_height():
			for x in again.get_width():
				if again.get_pixel(x, y) != off.get_pixel(x, y):
					box = Rect2i(x, y, 1, 1) if box.size == Vector2i.ZERO else box.merge(Rect2i(x, y, 1, 1))
		print("INFO %s: Abweichung in %s" % [ort, box])
		off.save_png("res://renders/t540_vorher_%s.png" % ort.replace(" ", "_"))
		again.save_png("res://renders/t540_nachher_%s.png" % ort.replace(" ", "_"))
	# b3036 zeigt an derselben Stelle ebenso bis zu 3 flimmernde Pixel im Gelaende; ein vergessenes Teil waeren Hunderte
	check("T540 %s: abgenommen sieht es aus wie vorher (hoechstens 4 Pixel)" % ort, same(again, off) <= 4, "%d" % same(again, off))

func pair(ort: String, a: StringName, b: StringName, need: int) -> void:
	for i in 4:   # der Arm stellt sich erst nach dem naechsten Schritt fertig (auch in b3036: 3063 Pixel mitten im Hieb)
		hand.advance(0.0)
		await frames(1)
	var off := await shot()
	fit(a, true)
	fit(b, true)
	hand.advance(0.0)
	var on := await shot()
	on.save_png("res://renders/t540_paar_%s_%s_%d.png" % [a, b, win.x])
	var da := diff(on, off, a)
	var db := diff(on, off, b)
	check("T540 %s: %s und %s zugleich (je >= %d Pixel)" % [ort, Veredelung.TABLE[a]["name"], Veredelung.TABLE[b]["name"], int(need * k * k)], da[0] >= need * k * k and db[0] >= need * k * k, "%d / %d" % [da[0], db[0]])
	fit(a, false)
	fit(b, false)
	hand.advance(0.0)

func take(id: StringName) -> void:
	hand.current = id
	hand._apply()
	play(40)

func draw_full() -> void:
	click(MOUSE_BUTTON_LEFT, true)
	play(100)

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(90)
	win = root.get_texture().get_image().get_size()
	k = float(win.y) / 720.0
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear", 1.0)
	w.weather.set_process(false)
	w._set_water("time_override", 0.0)
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	pl = w.player
	hand = w.hand
	hand.set_process(false)
	hand.bow.set_process(false)
	hand.force_captured = true
	for id in [&"axe", &"bow", &"shield"]:
		hand.owned[id] = true
	w.inventory.add(&"arrow", 60)
	for id: StringName in Veredelung.TABLE:
		for m: StringName in Veredelung.TABLE[id]["cost"]:
			w.inventory.add(m, Veredelung.TABLE[id]["cost"][m])
		fit(id, true)    # bauen (gleich eingesetzt) ...
		fit(id, false)   # ... und abnehmen
	check("Aufbau: 9 Veredelungen gebaut, keine eingesetzt", hand.built.size() == 9 and hand.fitted.is_empty(), "%d / %d" % [hand.built.size(), hand.fitted.size()])
	pl.camera.rotation.x = 0.6   # Himmel als ruhiger Hintergrund
	pl.pitch = 0.6
	await frames(30)

	take(&"axe")
	var bare := await shot()
	bare.save_png("res://renders/t540_ohne_axt_%d.png" % win.x)
	await each("Axt gehalten", {&"obsidian_edge": 500, &"ember_blade": 200})
	await pair("Axt", &"obsidian_edge", &"ember_blade", 150)
	click(MOUSE_BUTTON_LEFT, true)
	play(8)
	click(MOUSE_BUTTON_LEFT, false)
	await each("Axt im Hieb", {&"obsidian_edge": 200, &"ember_blade": 100})
	play(40)
	# Die Glut atmet
	fit(&"ember_blade", true)
	var glow := []
	for i in 4:
		hand._process(0.4)
		var im := await shot()
		var s := 0.0
		for y in range(0, im.get_height(), 2):
			for x in range(0, im.get_width(), 2):
				var c := im.get_pixel(x, y)
				if of_color(&"ember_blade", c):
					s += c.g
		glow.append(s)
	check("T540 Glutklinge pulsiert leicht (Helligkeit schwankt 1 bis 40 %)", glow.max() > glow.min() * 1.01 and glow.max() < glow.min() * 1.4, str(glow))
	fit(&"ember_blade", false)

	take(&"bow")
	(await shot()).save_png("res://renders/t540_ohne_bogen_%d.png" % win.x)
	await each("Bogen gehalten", {&"fletching": 100, &"lizard_grip": 200, &"frost_string": 200, &"iron_tips": 100})
	draw_full()
	check("Bogen voll gespannt", hand.bow.drawing and hand.bow.draw_frac() >= 1.0)
	(await shot()).save_png("res://renders/t540_ohne_gespannt_%d.png" % win.x)
	await each("Bogen gespannt", {&"fletching": 200, &"lizard_grip": 200, &"frost_string": 200, &"iron_tips": 100})
	await pair("Bogen gespannt", &"fletching", &"frost_string", 150)
	# Bildzeit: vier Bogenteile zugleich gibt es nicht (hoechstens zwei), gemessen wird das teuerste Paar
	var ratio := []
	for i in 11:
		var t := []
		for on in [true, false]:
			fit(&"fletching", on)
			fit(&"lizard_grip", on)
			hand.advance(0.0)
			await frames(2)
			var t0 := Time.get_ticks_usec()
			await frames(6)
			t.append(Time.get_ticks_usec() - t0)
		ratio.append(snappedf(float(t[0]) / t[1], 0.001))
	ratio.sort()
	print("METRIC Bildzeit mit Befiederung und Echsengriff gegen ohne: Median %.3f, %s" % [ratio[5], str(ratio)])
	click(MOUSE_BUTTON_LEFT, false)
	play(200)

	# Pfeil im Flug: gleicher Schuss mit und ohne
	pl.camera.rotation.x = 0.35
	var fly := {}
	for id: StringName in [&"", &"fletching", &"iron_tips"]:
		if id != &"":
			fit(id, true)
		draw_full()
		click(MOUSE_BUTTON_LEFT, false)
		if id != &"":
			fit(id, false)   # am Bogen wieder ab: der Unterschied im Bild ist nur der fliegende Pfeil
		for i in 2:
			hand.bow.advance(1.0 / 60.0)
		hand.advance(1.0)
		check("Pfeil fliegt", hand.bow.flights.size() == 1)
		hand._pivot.visible = false
		fly[id] = await shot()
		hand._pivot.visible = true
		(fly[id] as Image).save_png("res://renders/t540_flug_%s_%d.png" % [id, win.x])
		play(300)
	for id: StringName in [&"fletching", &"iron_tips"]:
		var d := diff(fly[id], fly[&""], &"plume" if id == &"fletching" else id)
		check("T540 %s am fliegenden Pfeil (>= %d Pixel)" % [Veredelung.TABLE[id]["name"], int(60 * k * k)], d[0] >= 60 * k * k, "%d (geaendert %d)" % [d[0], d[1]])
	pl.camera.rotation.x = 0.6

	# Schild hoch (rechte Maustaste)
	click(MOUSE_BUTTON_RIGHT, true)
	play(20)
	check("Schild oben", hand.shield_up)
	(await shot()).save_png("res://renders/t540_ohne_schild_%d.png" % win.x)
	await each("Schild oben", {&"armor_plating": 3000, &"frost_cover": 2000, &"fire_shield": 3000})
	await pair("Schild", &"armor_plating", &"fire_shield", 1500)
	click(MOUSE_BUTTON_RIGHT, false)
	play(20)

	# Sattel
	w.ponies.list[0]["pos"] = pl.position
	pl.mount_pony(0)
	pl.camera.rotation.x = 0.6
	take(&"bow")
	await each("im Sattel", {&"fletching": 100, &"lizard_grip": 200, &"frost_string": 200, &"iron_tips": 100})
	draw_full()
	await each("im Sattel gespannt", {&"fletching": 200, &"lizard_grip": 200, &"frost_string": 200, &"iron_tips": 100})
	click(MOUSE_BUTTON_LEFT, false)
	print("VEREDELUNG-LOOK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
