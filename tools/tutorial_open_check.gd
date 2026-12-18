extends SceneTree

## T468: Tutorial "Erste Schritte" in beliebiger Reihenfolge, mit echten Tasten: Stein (E halten) vor Holz, eine andere Ruine als die
## empfohlene entdecken und dort mit E nehmen, Holz in Teilen, Boden zuletzt (B, Klick). Karte und Abschluss-Banner im Bild gemessen.
## Danach: Beute (Loot) zaehlt fuer "Nimm ein Fundstueck mit". Gegenprobe: am Stand 3014 rot.

var fails := 0
var w: Node
var p: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func send(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key) -> void:
	for down in [true, false]:
		send(k, down)
		await frames(3)

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = root.get_visible_rect().size * 0.5
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(3)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Pixel, die verschwinden, wenn `c` ausgeblendet wird.
func pixels_of(c: CanvasItem) -> int:
	var a := await shot()
	var was := c.visible
	c.visible = false
	var b := await shot()
	c.visible = was
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.25:
				n += 1
	return n

func card() -> String:
	return w.ui._quest_label.text

func stand(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.reset_fall()

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, w.terrain.height_at(x, z), z)

func look(target: Vector3) -> void:
	var d: Vector3 = (target - (p.position + Vector3(0, p.eye_height, 0))).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

## Einzeln stehende Erntepunkte der Sorte, die noch Ertrag haben.
func spots(kind: StringName) -> Array:
	var g = w.gathering
	var out := []
	for id in g.kinds.size():
		if g.kinds[id] != kind or g.positions[id].y < w.terrain.water_level + 1.0:
			continue
		out.append(id)
	return out

## Ernten ueber die E-Taste, bis das Gepaeck `kind` mindestens `want` hat (Vorrat vorher gezaehlt).
var used := {}
func harvest(kind: StringName, want: int) -> void:
	var g = w.gathering
	var tries := 0
	for id in spots(kind):
		if int(w.inventory.count(kind)) >= want or tries >= 40:
			return
		if used.has(id):
			continue
		var at: Vector3 = g.positions[id]
		var from := ground(at.x, at.z + (1.6 if kind == &"wood" else 2.0))
		if absf(from.y - at.y) > 0.8:
			continue
		tries += 1
		stand(from)
		await frames(3)
		look(at + Vector3(0, 0.8 if kind == &"wood" else 0.4, 0))
		await frames(3)
		var before := int(w.inventory.count(kind))
		send(KEY_E, true)
		for i in 120:
			await frames(1)
			if int(w.inventory.count(kind)) > before:
				used[id] = true
				break
		send(KEY_E, false)
		await frames(3)

func _initialize() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	await frames(30)
	p = w.player
	w.builder.force_captured = true
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.creatures.set_process(false)
	var q = w.quest
	var pois = w.pois

	# ---- Stein zuerst
	await harvest(&"stone", 4)
	await frames(10)
	check("Stein vor Holz zaehlt: Stein abgehakt, Holz offen bei 0", "[x] Sammle Stein (4/4)" in card() and "[ ] Sammle Holz (0/8)" in card(), "Gepaeck Stein %d | %s" % [w.inventory.count(&"stone"), card()])

	# ---- eine andere Ruine als die empfohlene: entdecken, Fund nehmen
	var sites: Array = w.ruins.sites
	var here := Vector2(p.position.x, p.position.z)
	var order := range(sites.size()).filter(func(i): return sites[i].get("fund", &"") != &"")
	order.sort_custom(func(a, b): return here.distance_squared_to(Vector2(sites[a]["pos"].x, sites[a]["pos"].z)) < here.distance_squared_to(Vector2(sites[b]["pos"].x, sites[b]["pos"].z)))
	var other: Dictionary = sites[order[order.size() - 1]]   # die am weitesten entfernte, nicht die, zu der der Hinweis zeigt
	stand(other["relic"] + Vector3(0.5, -1.2, 0))
	await frames(40)
	check("Andere Ruine entdeckt, vor dem Boden: abgehakt", "[x] Finde die Ruine" in card(), "%s entdeckt %s | %s" % [other["id"], str(pois.discovered_ids.keys()), card()])
	look(other["relic"] + Vector3(0, 0.3, 0))
	await frames(5)
	await tap(KEY_E)
	await frames(10)
	check("Fund aus dieser Ruine (E), vor dem Boden: abgehakt", "[x] Nimm ein Fundstueck mit (E)" in card() and not pois.funde.is_empty(), "Funde %s | %s" % [str(pois.funde.keys()), card()])

	# ---- Holz in Teilen
	await harvest(&"wood", 1)
	await frames(10)
	var part := int(w.inventory.count(&"wood"))
	var text := card()
	var marks := text.count("[x]")
	check("Teilmenge Holz: Fortschritt %d/8, alle 5 Schritte sichtbar, 3 mit Haken, keine Sperre" % part, part >= 1 and part < 8 and ("[ ] Sammle Holz (%d/8)" % part) in text and marks == 3 and text.count("[ ]") == 2 and not ("> " in text.get_slice("\n\n", 0)), text)
	var lines := card().count("\n")
	var px := await pixels_of(w.ui._quest_label)
	check("Karte im Bild (6 Zeilen)", lines >= 5 and px >= 1500, "%d Pixel" % px)
	(await shot()).save_png("res://renders/t468_karte.png")
	await harvest(&"wood", 8)
	await frames(10)
	check("Rest Holz: erledigt, offen nur noch der Boden", "[x] Sammle Holz (8/8)" in card() and card().count("[ ]") == 1 and "[ ] Baue einen Boden" in card(), card())
	check("Noch nicht fertig, kein Banner", not q.done and not ("Erste Schritte geschafft" in w.finds.log), str(w.finds.log))

	# ---- Boden zuletzt (B, Klick)
	for i in 400:
		if not w.finds.is_showing():
			break
		await frames(2)
	var base := Vector2(p.position.x, p.position.z)
	var placed := false
	await tap(KEY_B)
	await tap(KEY_1)
	for k in 300:
		var c := base + Vector2.from_angle(k * 2.399) * (4.0 + k * 0.5)
		var h: float = w.terrain.height_at(c.x, c.y)
		if h < w.terrain.water_level + 2.0 or absf(w.terrain.height_at(c.x, c.y - 3.0) - h) > 0.2 or absf(w.terrain.height_at(c.x + 2.0, c.y - 3.0) - h) > 0.2:
			continue
		stand(ground(c.x, c.y))
		await frames(3)
		look(ground(c.x, c.y - 3.0))
		await frames(3)
		var before: int = q.counts[2] if "counts" in q else q.step
		await click()
		if "[x] Baue einen Boden" in card() or q.done:
			placed = true
			break
	await tap(KEY_B)
	await frames(10)
	check("Boden zuletzt: Tutorial fertig", placed and q.done and card().begins_with("Aufgabe erledigt: Erste Schritte"), "%s | %s" % [card(), w.builder.message])
	check("Abschluss-Banner genau einmal", w.finds.log.count("Erste Schritte geschafft") == 1, str(w.finds.log))
	var shown := 0
	for i in 600:
		if w.finds.current_text() == "Erste Schritte geschafft":
			await frames(12)
			shown = await pixels_of(w.finds.get_node("Text"))
			(await shot()).save_png("res://renders/t468_banner.png")
			break
		if not w.finds.is_showing():
			break
		await frames(2)
	check("... und er ist im Bild", shown >= 800, "%d Pixel" % shown)

	# ---- Beute zaehlt auch (E)
	q.setup(Quests.find(&"tutorial"))
	var spot := Vector3(p.position.x, p.position.y, p.position.z - 1.0)
	w.loot.drop(&"wolf", spot, "t468", 0.0)
	await frames(10)
	look(spot + Vector3(0, 0.3, 0))
	await tap(KEY_E)
	await frames(10)
	check("Beute aufheben zaehlt fuer 'Nimm ein Fundstueck mit'", "[x] Nimm ein Fundstueck mit (E)" in card(), "%s | uebrig %d" % [card(), w.loot.visible_drops().size()])

	print("TUTORIAL-OPEN %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
