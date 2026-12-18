extends SceneTree

## T335: Drache im Client (ohne Hub), echter Segmentwechsel auf die Vulkaninsel. Krater, Rauch von weitem, Feuerschlag, Flug (Axt 0, Pfeil trifft),
## Sieg mit 5 Drachenschuppen, bleibt nach Rueckkehr besiegt. Bilder renders/135_drache_boden.png und 136_drache_flug.png. Hub: tools/dragon_test.py.

var fails := 0
var w: Node
var p: PlayerController
var cs: Creatures

func check(name: String, ok: bool, info: String = "") -> void:
	print("CHECK %s %s %s" % [name, "OK  " if ok else "FAIL", info])
	if not ok:
		fails += 1

func done() -> void:
	print("DRAGON-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
				n += 4
	return n

func look(at: Vector3) -> void:
	var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
	var d := at - eye
	p.rotation.y = atan2(-d.x, -d.z)
	p.camera.rotation.x = atan2(d.y, Vector2(d.x, d.z).length())
	p.camera.force_update_transform()

func stand(x: float, z: float) -> void:
	p.position = Vector3(x, w.terrain.height_at(x, z) + 0.05, z)
	p.velocity = Vector3.ZERO
	p.reset_fall()

func mouse(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func step(seconds: float, until := Callable()) -> float:
	var t := 0.0
	while t < seconds - 1e-6:
		cs._process(0.05)
		t += 0.05
		if until.is_valid() and until.call():
			break
	return t

func dragons() -> Array:
	return range(cs.list.size()).filter(func(i): return cs.list[i]["kind"] == &"dragon" if cs.list[i].has("kind") else false)

func setup_segment() -> void:
	cs = w.creatures
	cs.set_process(false)
	for a in [w.wildlife, w.livestock, w.ponies]:
		if a != null:
			a.visible = false
			a.set_process(false)
	w.weather.force(&"clear")

## Alle anderen Kreaturen weg, damit nur der Drache zaehlt.
func alone(d: int) -> void:
	for i in cs.list.size():
		if i != d:
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9

## Pixel des Drachen: Bild mit und ohne seine Netze.
func dragon_px() -> int:
	var a := await shot()
	var nodes := [cs._mms[&"dragon"], cs._mms[&"dragon_up"], cs._mms[&"dragon_down"]]
	for n in nodes:
		n.visible = false
	var b := await shot()
	for n in nodes:
		n.visible = true
	return diff_px(a, b)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	p = w.player
	cs = w.creatures
	if not cs.has_method("generate_dragon"):
		check("Drache vorhanden", false, "alter Stand")
		done()
		return
	check("Heimatinsel: kein Drache", dragons().is_empty())
	var seg := Vector2i(99, 99)
	for i in range(-3, 4):
		for j in range(-3, 4):
			if seg.x == 99 and w.segments.island_type(Vector2i(i, j)) == &"vulkan":
				seg = Vector2i(i, j)
	w.segments.force_switch(seg)
	var sp: Vector2 = w.terrain.find_spawn()
	p.place_at(sp.x, sp.y)
	await frames(3)
	setup_segment()
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	w.hand.force_captured = true
	var ids := dragons()
	var c: Vector2 = w.terrain.crater
	var d: Dictionary = cs.list[ids[0]] if ids.size() == 1 else {}
	check("Vulkaninsel: genau ein Drache mit 750 Leben im Kraterboden", ids.size() == 1 and w.terrain.has_crater() and Vector2(d["pos"].x - c.x, d["pos"].z - c.y).length() < 1.0 and float(d["hp"]) == 750.0,
			"%d, Leben %.0f, Krater %s" % [ids.size(), d.get("hp", 0.0), str(c)])
	if d.is_empty():
		done()
		return
	var i: int = ids[0]
	alone(i)
	var floor_y: float = w.terrain.height_at(c.x, c.y)

	# ---- von weitem: Rauch und Glut
	var far := c + (Vector2.ZERO - c).normalized() * 600.0 if c.length() > 50.0 else c + Vector2(600, 0)
	stand(far.x, far.y)
	p.position.y = maxf(p.position.y, floor_y + 60.0)   # freie Sicht ueber die Huegel
	p.set_physics_process(false)
	w._hud_layer.visible = false
	await frames(4)
	look(Vector3(c.x, floor_y + 60.0, c.y))
	var with := await shot()
	cs.dragon_sign.visible = false
	var without := await shot()
	cs.dragon_sign.visible = true
	var sign_px := diff_px(with, without)
	var inside: Array = w.ruins.sites.filter(func(s): return Vector2(s["pos"].x - c.x, s["pos"].z - c.y).length() < 110.0)
	check("keine Ruine in der Arena", inside.is_empty() and not w.ruins.sites.is_empty(), "%d von %d" % [inside.size(), w.ruins.sites.size()])
	with.save_png("res://renders/135_drache_fern.png")
	check("Aus 600 m: Rauch und Glut ueber dem Krater sichtbar", sign_px >= 800, "%d Pixel" % sign_px)

	# ---- Boden: Feuerschlag
	stand(c.x + 7.0, c.y)
	w.vitals.restore()
	w.vitals.invuln = 0.0
	cs.shield_up = true
	p.rotation.y = PI / 2.0   # Blick zum Drachen, Schild oben
	cs.player_yaw = p.rotation.y
	var t_w := step(8.0, func(): return d["atk"] == &"windup")
	var t_f := step(3.0, func(): return d["atk"] == &"strike")
	check("Feuerschlag aus 7 m: Vorwarnung 1,8 +- 0,1 s, 3 Herzen trotz Schild", absf(t_f - 1.8) <= 0.1 and w.vitals.quarters == 0, "Start nach %.1f s, Warnung %.2f s, Viertel %d" % [t_w, t_f, w.vitals.quarters])
	w.vitals.restore()
	w.vitals.invuln = 0.0
	cs.shield_up = false
	step(8.0, func(): return d["atk"] == &"windup")
	var at: Vector3 = d["pos"]
	stand(at.x + 9.3, at.z)
	step(3.0, func(): return d["atk"] == &"strike")
	check("in 9,3 m: kein Schaden", w.vitals.quarters == w.vitals.max_quarters(), "Viertel %d/%d" % [w.vitals.quarters, w.vitals.max_quarters()])
	d["cd"] = 0.0
	stand(at.x + 7.0, at.z)
	step(6.0, func(): return d["atk"] == &"windup")
	step(0.9)
	# Bild: vom Kraterrand herunter
	stand(at.x + 20.0, at.z + 6.0)
	await frames(4)
	look((d["pos"] as Vector3) + Vector3(0, 1.0, 0))
	cs._sync()
	var img := await shot()
	img.save_png("res://renders/135_drache_boden.png")
	var body := await dragon_px()
	var mark: MeshInstance3D = cs._fire_marks[i]
	var was: bool = mark.visible
	mark.visible = false
	var nomark := await shot()
	mark.visible = was
	var ring := diff_px(img, nomark)
	check("Bild Boden: Drache und Warnkreis sichtbar", body >= 3000 and was and ring >= 1000, "Drache %d, Kreis %d Pixel" % [body, ring])

	# ---- Flug
	w.vitals.restore()
	w.vitals.invuln = 1e9
	stand(c.x + 9.0, c.y)
	step(40.0, func(): return d["state"] == &"fly")
	step(2.5)
	var alt: float = d["pos"].y - w.terrain.height_at(d["pos"].x, d["pos"].z)
	check("Flugphase: 14 m ueber Grund", d["state"] == &"fly" and absf(alt - 14.0) < 0.2, "%.1f m" % alt)
	var hp: float = d["hp"]
	var under: Vector3 = d["pos"]
	stand(under.x, under.z)
	await frames(3)
	look(under + Vector3(0, 1.4, 0))
	w.hand.owned[&"axe"] = true
	w.hand.select(&"axe")
	cs.player_strike(p.position + Vector3(0, 13.0, 0), Vector3.UP, 4)   # selbst in Reichweite: der Hieb prallt ab
	check("in der Luft: Axt ohne Wirkung", float(d["hp"]) == hp, "%.0f -> %.0f" % [hp, d["hp"]])
	w.hand.owned[&"bow"] = true
	w.hand.select(&"bow")
	w.inventory.items = {&"arrow": 6}
	w.hand.bow.set_process(false)
	var shoot := func() -> void:
		stand(d["pos"].x + 8.0, d["pos"].z)
		await frames(3)
		var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
		var aim: Vector3 = (d["pos"] as Vector3) + Vector3(0, 1.6, 0)
		var dist := Vector2(aim.x - eye.x, aim.z - eye.z).length()
		look(aim + Vector3(0, 0.5 * Bow.ARROW_G * pow(dist / Bow.SPEED, 2.0), 0))
		mouse(true)
		w.hand.bow.advance(1.5)
		mouse(false)
		for k in 60:
			w.hand.bow.advance(1.0 / 60.0)
	await shoot.call()
	check("in der Luft: der Pfeil (echter Schuss) trifft, keine Betaeubung", float(d["hp"]) == hp - 3.0 and d["state"] == &"fly", "%.0f -> %.0f, %s" % [hp, d["hp"], d["state"]])
	d["cd"] = 0.0
	stand(c.x + 9.0, c.y)
	step(6.0, func(): return d["atk"] == &"windup")
	step(0.7)
	stand(c.x + 34.0, c.y + 10.0)
	p.position.y += 1.0
	await frames(4)
	look((d["pos"] as Vector3).lerp(Vector3(d["beam"][0], floor_y, d["beam"][1]), 0.5))
	cs._sync()
	img = await shot()
	img.save_png("res://renders/136_drache_flug.png")
	body = await dragon_px()
	was = mark.visible
	mark.visible = false
	nomark = await shot()
	mark.visible = was
	ring = diff_px(img, nomark)
	check("Bild Flug: Drache und Strahlstreifen sichtbar", d["atk"] == &"windup" and body >= 1500 and was and ring >= 500, "Drache %d, Streifen %d Pixel" % [body, ring])

	# ---- Flucht
	var hp_f: float = d["hp"]
	stand(c.x + 250.0, c.y)
	step(20.0)
	check("Flucht (250 m): er bleibt im Krater, Leben unveraendert", d["state"] == &"rest" and Vector2(d["pos"].x - c.x, d["pos"].z - c.y).length() < 1.0 and float(d["hp"]) == hp_f, "%s, %.0f" % [d["state"], d["hp"]])

	# ---- Sieg
	stand(c.x + 9.0, c.y)
	step(1.0)
	d["hp"] = 3.0
	await shoot.call()
	check("Sieg durch den letzten Pfeil", d["state"] == &"dead", "%s %.0f" % [d["state"], d["hp"]])
	cs._sync()
	var scales := 0
	for l: Dictionary in w.loot.drops:
		if l["item"] == &"dragon_scale":
			scales += int(l["n"])
	scales += int(w.inventory.count(&"dragon_scale"))
	check("Beute: 5 Drachenschuppen", scales == 5, str(scales))
	check("Rauch und Glut erloschen", not cs.dragon_sign.visible)
	check("als besiegt vermerkt", w.pois.taken.has("%s:drache" % cs.seg_key), str(w.pois.taken.keys()))
	w.segments.force_switch(Vector2i.ZERO)
	await frames(3)
	w.segments.force_switch(seg)
	await frames(3)
	setup_segment()
	ids = dragons()
	check("nach Rueckkehr auf die Insel bleibt er besiegt", ids.size() == 1 and cs.list[ids[0]]["state"] == &"dead" and not cs.dragon_sign.visible, str(ids.size()))
	done()
