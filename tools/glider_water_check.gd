extends SceneTree

## T414: Drachen im Wasser aufnehmen (schwimmend). Echter Weg: Wasserlandung im Flug (glide_ended -> Drachen liegt), Shift+E ueber Input.parse_input_event
## im Vermittler, Hinweis im gerenderten Bild (Pixelvergleich mit/ohne Hinweiszeile). Erwartungen aus den Quellen (PICK_R, Wasserflaeche), nicht aus Festwerten.
## Aufruf ueber tools/glider_water_check.sh.
var fails := 0
var w: Node
const WATER_SINK := 0.10   ## laut Ticket T414: Wasserstand - 0,10 m (hier eigene Konstante, damit die Pruefung am alten Stand laeuft und rot wird)

## im Wasser: Wasserflaeche mehr als 0,3 m ueber dem Grund (wie die Wasserlandung des Spielers)
func in_water(q: Vector3) -> bool:
	return w.terrain.water_surface_at(q.x, q.z) > w.terrain.height_at(q.x, q.z) + 0.3

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func step(secs: float) -> void:
	var p: PlayerController = w.player
	for i in int(secs * 60.0):
		w.glider._process(1.0 / 60.0)
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)

func key_e(shift: bool) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_E
		ev.physical_keycode = KEY_E
		ev.shift_pressed = shift
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func texts(offers: Array, t: String) -> int:
	return offers.filter(func(o): return o["text"] == t).size()

func cam_fwd() -> Vector2:
	var cam := root.get_viewport().get_camera_3d()
	var cf := -cam.global_transform.basis.z
	return Vector2(cf.x, cf.z).normalized()

## Spieler 2 m hinter dem Punkt q (Blickrichtung der Kamera auf q), auf dessen Hoehe
func stand_behind(q: Vector3, dist: float) -> void:
	var p: PlayerController = w.player
	var f := cam_fwd()
	p.position = Vector3(q.x - f.x * dist, q.y, q.y * 0.0 + q.z - f.y * dist)
	p.velocity = Vector3.ZERO

func _initialize() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	for i in 4:
		await process_frame
	var p: PlayerController = w.player
	var inv: Inventory = w.inventory
	var g = w.glider
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 10.0
	w.weather.force_wind(0.0)
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	w._hud_layer.visible = true
	var msgs := []
	g.notice.connect(func(s): msgs.append(s))
	# tiefes Wasser suchen (Grund >= 2 m unter der Flaeche im 20-m-Ring)
	var wp := Vector3.ZERO
	var found := false
	for k in 400:
		var a := TAU * k / 400.0
		for rad in [150.0, 300.0, 450.0]:
			var x: float = cos(a) * rad
			var z: float = sin(a) * rad
			var deep := true
			for q in 9:
				var qa := TAU * q / 8.0
				var qx: float = x + cos(qa) * 20.0 * float(q > 0)
				var qz: float = z + sin(qa) * 20.0 * float(q > 0)
				if w.terrain.water_surface_at(qx, qz) - w.terrain.height_at(qx, qz) < 2.0:
					deep = false
			if deep:
				wp = Vector3(x, w.terrain.water_surface_at(x, z), z)
				found = true
				break
		if found:
			break
	check("Ausgangslage: tiefes Wasser gefunden", found, str(wp))
	# ---- 1. Wasserlandung im Flug: der Drachen liegt auf der Flaeche
	inv.items[&"drachen"] = 0
	w.pois.glider_drops.clear()
	g.respawn_drops()
	p.gliding = false
	p.position = wp + Vector3(0, 1.5, 0)
	p.start_glide()
	for i in 600:
		g._process(1.0 / 60.0)
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
		if not p.gliding:
			break
	var drop: Node3D = g._drops[0] if g._drops.size() == 1 else null
	var surf: float = w.terrain.water_surface_at(p.position.x, p.position.z)
	check("Wasserlandung: genau ein Drachen liegt, im Wasser", drop != null and in_water(drop.position), "Drachen %s, Flaeche %.2f" % [str(drop.position if drop else "-"), surf])
	# ---- 2. Schwimmfaehigkeit: Wasserstand - 0,10 m (+-0,05), 10 s Spielzeit kein Wegdriften
	var d0 := drop.position
	step(10.0)
	var dsurf: float = w.terrain.water_surface_at(drop.position.x, drop.position.z)
	var dxz := Vector2(drop.position.x - d0.x, drop.position.z - d0.z).length()
	check("Drachen schwimmt oben: nach 10 s bei Wasserstand - %.2f m (+-0,05), Drift <= 0,1 m" % WATER_SINK, absf(drop.position.y - (dsurf - WATER_SINK)) <= 0.05 and dxz <= 0.1, "y %.3f, Soll %.3f, Drift %.3f m" % [drop.position.y, dsurf - WATER_SINK, dxz])
	# nach Segmentwechsel (neu aus pois.glider_drops) bleibt er oben
	g.respawn_drops()
	var d1: Node3D = g._drops[0]
	check("nach respawn_drops (Segmentwechsel) wieder auf der Flaeche", absf(d1.position.y - (w.terrain.water_surface_at(d1.position.x, d1.position.z) - WATER_SINK)) <= 0.05, "y %.3f" % d1.position.y)
	# ---- 3. Schwimmer 2 m neben dem Drachen: Angebot da, Losfliegen nicht
	stand_behind(d1.position, 2.0)
	p.position.y = w.terrain.water_surface_at(p.position.x, p.position.z)
	step(1.5)
	var swim: bool = p.swimming
	var offs: Array = g.offers()
	check("Schwimmer 2 m neben dem Drachen (PICK_R %.1f m): Angebot 'Drachen aufnehmen' ist da (heute 0), 'Losfliegen' 0" % g.PICK_R, swim and texts(offs, "Drachen aufnehmen") == 1 and texts(offs, "Losfliegen") == 0, "schwimmt %s, Angebote %s" % [swim, str(offs.map(func(o): return o["text"]))])
	# Hinweis im Bild: Hinweiszeile an/aus, Pixelvergleich
	await frames(4)
	w.interact.resolve()
	var lab: Label = w.interact._label
	var hint_txt: String = lab.text
	await frames(3)
	var img_on: Image = root.get_viewport().get_texture().get_image()
	lab.modulate.a = 0.0   # Interact._process setzt visible selbst; ausblenden per Deckkraft
	await frames(3)
	var img_off: Image = root.get_viewport().get_texture().get_image()
	lab.modulate.a = 1.0
	var lr := Rect2i(root.get_final_transform() * lab.get_global_rect()).grow(4).intersection(Rect2i(Vector2i.ZERO, img_on.get_size()))
	await frames(3)
	var img_on2: Image = root.get_viewport().get_texture().get_image()   # Rauschen: zweimal mit Hinweis, ohne Aenderung
	var diff := 0
	var noise := 0
	for y in range(lr.position.y, lr.end.y):
		for x in range(lr.position.x, lr.end.x):
			var a := img_on.get_pixel(x, y)
			var b := img_off.get_pixel(x, y)
			var c := img_on2.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.3:
				diff += 1
			if absf(a.r - c.r) + absf(a.g - c.g) + absf(a.b - c.b) > 0.3:
				noise += 1
	diff -= noise
	check("Hinweis im Bild: 'Drachen aufnehmen' wie an Land (>= 60 Schriftpixel), keine Sondermeldung", "Drachen aufnehmen" in hint_txt and "Losfliegen" not in hint_txt and diff >= 60, "Text '%s', %d Pixel (Rauschen %d abgezogen)" % [hint_txt.replace("\n", " / "), diff, noise])
	img_on.save_png("res://renders/t414_wasser.png")
	# ---- 4. Shift+E ueber den echten Eingabeweg nimmt auf, weiterspielen
	inv.items[&"drachen"] = 0
	key_e(true)
	await frames(3)
	step(1.0)
	check("Shift+E (parse_input_event) nimmt den Drachen auf: Gepaeck 1, Drachen weg, auch im Spielstand-Eintrag", inv.count(&"drachen") == 1 and g._drops.is_empty() and w.pois.glider_drops.is_empty(), "Gepaeck %d, liegend %d, Eintraege %d" % [inv.count(&"drachen"), g._drops.size(), w.pois.glider_drops.size()])
	# ---- 5. Auslegen aus dem Wasser verweigert (T173)
	msgs.clear()
	p.position = Vector3(wp.x, wp.y, wp.z)
	step(1.0)
	var laid: bool = g.place_carried()
	check("Auslegen im tiefen Wasser verweigert: Meldung, Drachen bleibt im Gepaeck", not laid and inv.count(&"drachen") == 1 and g._drops.is_empty() and msgs.has("Hier nicht auslegbar"), str(msgs))
	# ---- 6. Gegenproben: gleiten, Sattel, Boot: keine Angebote; Drachen im Wasser, Spieler an Land: kein Losfliegen; Start aus dem Wasser verweigert
	inv.items[&"drachen"] = 0
	w.pois.glider_drops.append(Vector3(wp.x, wp.y, wp.z))
	g.respawn_drops()
	stand_behind(g._drops[0].position, 1.0)
	p.position.y = wp.y
	step(1.5)
	var base_n: int = g.offers().size()
	p.gliding = true
	var n_gl: int = g.offers().size()
	p.gliding = false
	p.riding_pony = 0
	var n_pony: int = g.offers().size()
	p.riding_pony = -1
	p.riding = 0
	var n_boat: int = g.offers().size()
	p.riding = -1
	check("Gleiten / Sattel / Boot: keine Angebote (Gegenprobe bleibt), im Wasser sonst %d Angebot" % base_n, base_n == 1 and n_gl == 0 and n_pony == 0 and n_boat == 0, "Gleiten %d, Sattel %d, Boot %d" % [n_gl, n_pony, n_boat])
	msgs.clear()
	var at_before: Vector3 = g._drops[0].position
	var started: bool = g.start_from(0)
	check("Start aus dem Wasser verweigert (Meldung, Drachen bleibt, kein Gleiten)", started and not p.gliding and g._drops.size() == 1 and g._drops[0].position == at_before and msgs.any(func(s): return "kein Start" in s), str(msgs))
	var try_e: bool = g.try_start()
	check("E am Wasserdrachen (schwimmend) tut nichts", not try_e and not p.gliding, "")
	# an Land beides wie bisher
	var land := Vector3.ZERO
	var sp: Vector2 = w.terrain.find_spawn()
	for rad0 in range(0, 400, 10):
		for k in 16:
			var a0 := TAU * k / 16.0
			var fx: float = sp.x + cos(a0) * rad0
			var fz: float = sp.y + sin(a0) * rad0
			if w.terrain.above_water_at(fx, fz) > 1.5 and land == Vector3.ZERO:
				land = Vector3(fx, w.terrain.height_at(fx, fz), fz)
	w.pois.glider_drops.clear()
	w.pois.glider_drops.append(land)
	g.respawn_drops()
	p.position = land + Vector3(1.0, 0.0, 0.0)
	p.velocity = Vector3.ZERO
	step(0.5)
	var lo: Array = g.offers()
	check("an Land wie heute: 'Drachen aufnehmen' und 'Losfliegen' je 1", not p.swimming and texts(lo, "Drachen aufnehmen") == 1 and texts(lo, "Losfliegen") == 1, str(lo.map(func(o): return o["text"])))
	# Drachen im Wasser, Spieler steht an Land: Losfliegen nicht (kein Start ohne Anlauf). Ufer: von der tiefen See zur Inselmitte laufen.
	var shore := Vector3.ZERO
	var toward := Vector2(-wp.x, -wp.z).normalized()
	var t := 0.0
	while t < Vector2(wp.x, wp.z).length():
		var qx: float = wp.x + toward.x * t
		var qz: float = wp.z + toward.y * t
		if w.terrain.above_water_at(qx, qz) > 0.3:
			var lt := t + 1.0
			land = Vector3(wp.x + toward.x * lt, w.terrain.height_at(wp.x + toward.x * lt, wp.z + toward.y * lt), wp.z + toward.y * lt)
			var back := lt
			while back > 0.0:
				var bx: float = wp.x + toward.x * back
				var bz: float = wp.z + toward.y * back
				if w.terrain.water_surface_at(bx, bz) > w.terrain.height_at(bx, bz) + 0.35:
					shore = Vector3(bx, w.terrain.water_surface_at(bx, bz), bz)
					break
				back -= 0.25
			break
		t += 0.5
	if shore != Vector3.ZERO:
		w.pois.glider_drops.clear()
		w.pois.glider_drops.append(shore)
		g.respawn_drops()
		p.position = land
		p.velocity = Vector3.ZERO
		step(0.5)
		var so: Array = g.offers()
		check("Drachen im Wasser, Spieler steht am Ufer (%.1f m): Aufnehmen ja, Losfliegen nein" % Vector2(shore.x - land.x, shore.z - land.z).length(), not p.swimming and texts(so, "Drachen aufnehmen") == 1 and texts(so, "Losfliegen") == 0, "schwimmt %s, %s" % [p.swimming, str(so.map(func(o): return o["text"]))])
	else:
		check("Ufer fuer den Randfall gefunden", false, "")
	print("INFO fails %d" % fails)
	quit(1 if fails > 0 else 0)
