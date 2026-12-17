extends SceneTree
## T451: Ego-Koerper am Hang (Fuesse folgen der Bodennormale) und Haende in der Ego-Sicht (leer, Werkzeuge, Bogen, Schwimmen).
## Echter Weg: Welt-Szene, Player.step, Mausklicks ueber Input.parse_input_event (hand.force_captured), Bilder aus dem gerenderten Frame (Pixel mit/ohne Hand).
## Laeuft auch am alten Stand (Gegenprobe): fehlende Knoten zaehlen als 0 Pixel/FAIL. Fenstergroesse kommt vom Aufrufer (xvfb --resolution).
var fails := 0
var w
var win := Vector2i(1280, 720)
var k_area := 1.0   ## Flaechenfaktor der Pixelschwellen gegen 1280x720

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func click(btn: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = down
	ev.position = Vector2(win) * 0.5
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func shot() -> Image:
	await frames(2)
	return root.get_texture().get_image()

## Pixel, die verschwinden, wenn `n` unsichtbar wird (Bild mit/ohne), und die Pixel im Fadenkreuzbereich (Mitte +- 4 px)
func px_of(n: Node3D) -> Dictionary:
	if n == null:
		return {"px": 0, "cross": 0, "rect": Rect2i()}
	var a := await shot()
	n.visible = false
	var b := await shot()
	n.visible = true
	var cnt := 0
	var cross := 0
	var x0 := win.x
	var y0 := win.y
	var x1 := 0
	var y1 := 0
	var c := win / 2
	var mask := PackedByteArray()   # T463: 1 = Pixel gehoert zu `n`
	mask.resize(win.x * win.y)
	var sum := Vector3.ZERO
	var edge := 0                   # T463: Pixel an der rechten oder unteren Bildkante (12 px breit)
	for y in win.y:
		for x in win.x:
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				cnt += 1
				mask[y * win.x + x] = 1
				sum += Vector3(p.r, p.g, p.b)
				if x >= win.x - 12 or y >= win.y - 12:
					edge += 1
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
				if absi(x - c.x) <= 4 and absi(y - c.y) <= 4:
					cross += 1
	return {"px": cnt, "cross": cross, "rect": Rect2i(x0, y0, maxi(x1 - x0 + 1, 0), maxi(y1 - y0 + 1, 0)), "edge": edge, "mask": mask, "col": sum / maxf(cnt, 1.0)}

## T463: groesste Zahl getrennter Stuecke (>= 2 px breit) in einer Pixelzeile der oberen Haelfte = sichtbare Fingerspitzen.
func finger_runs(m: Dictionary) -> int:
	var mask: PackedByteArray = m.get("mask", PackedByteArray())
	var r: Rect2i = m["rect"]
	var best := 0
	for y in range(r.position.y, r.position.y + r.size.y / 2):
		var runs := 0
		var run := 0
		for x in range(r.position.x, r.end.x + 1):
			if x < r.end.x and mask[y * win.x + x] == 1:
				run += 1
			else:
				if run >= 2:
					runs += 1
				run = 0
		best = maxi(best, runs)
	return best

## T463: kommt ein Pixel von `a` einem Pixel von `b` naeher als r? (statt umschliessender Rechtecke: die schraegen Unterarme ueberschneiden deren Flaechen)
func touches(a: Dictionary, b: Dictionary, r: int) -> bool:
	var ma: PackedByteArray = a.get("mask", PackedByteArray())
	var mb: PackedByteArray = b.get("mask", PackedByteArray())
	if ma.is_empty() or mb.is_empty():
		return true
	var zone: Rect2i = (b["rect"] as Rect2i).grow(r).intersection(a["rect"])
	for y in range(zone.position.y, zone.end.y):
		for x in range(zone.position.x, zone.end.x):
			if ma[y * win.x + x] == 0:
				continue
			for dy in range(maxi(y - r, 0), mini(y + r + 1, win.y)):
				for dx in range(maxi(x - r, 0), mini(x + r + 1, win.x)):
					if mb[dy * win.x + dx] == 1:
						return true
	return false

func draw_calls() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

func slope_deg(x: float, z: float) -> float:
	return rad_to_deg(atan(PlayerController.slope_of(w.terrain, x, z)))

func find_spot(lo: float, hi: float, flat_around := false) -> Vector2:
	var t: HeightField = w.terrain
	for gx in range(-480, 481, 6):
		for gz in range(-480, 481, 6):
			var x := float(gx)
			var z := float(gz)
			if t.height_at(x, z) < t.water_level + 3.0:
				continue
			var d := slope_deg(x, z)
			if d < lo or d > hi:
				continue
			# gleichmaessig: Nachbarn in 1 m Abstand haben fast dieselbe Neigung (kein Grat)
			var ok := true
			for o in [Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
				if absf(slope_deg(x + o.x, z + o.y) - d) > (1.0 if not flat_around else 1.5):
					ok = false
			if ok:
				return Vector2(x, z)
	return Vector2(INF, INF)

## Bodennormale unabhaengig vom Spielcode aus der Hoehenkarte (Mittel ueber 0,3 m)
func normal_at(x: float, z: float) -> Vector3:
	var t: HeightField = w.terrain
	var gx := (t.height_at(x + 0.3, z) - t.height_at(x - 0.3, z)) / 0.6
	var gz := (t.height_at(x, z + 0.3) - t.height_at(x, z - 0.3)) / 0.6
	return Vector3(-gx, 1.0, -gz).normalized()

func stand_at(p: Vector2, yaw: float) -> void:
	var pl: PlayerController = w.player
	pl.swimming = false
	pl.place_at(p.x, p.y)
	pl.yaw = yaw
	pl.rotation.y = yaw
	for i in 30:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	await frames(8)

## Sohlenpunkte (Zehen/Ferse, innen/aussen beider Fuesse) in Weltkoordinaten; Abstand zur Hoehenkarte darunter: [kleinster, groesster]
func sole_gap() -> Array:
	var eb = w.player.get("ego_body")
	if eb == null:
		return [-9.9, -9.9]
	var fig = eb.figure
	var lo := 99.0
	var hi := -99.0
	for bone in [8, 10]:   # Knochen SHIN_L / SHIN_R (BodyFigure)
		for dx in [-0.0475, 0.0475]:
			for dz in [-0.175, 0.095]:
				var wp: Vector3 = fig.bone_point(bone, Vector3(dx, -0.48, dz))
				var d: float = wp.y - w.terrain.height_at(wp.x, wp.z)
				lo = minf(lo, d)
				hi = maxf(hi, d)
	return [lo, hi]

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func look(deg: float) -> void:
	w.player.pitch = deg_to_rad(deg)
	w.player.camera.rotation.x = w.player.pitch
	await frames(4)

## Koerperpixel: Bild mit und ohne die Figur (nicht den EgoBody selbst - dessen Sichtbarkeit setzt das Spiel je Bild)
func body_px() -> int:
	var eb = w.player.get("ego_body")
	if eb == null:
		return 0
	return int((await px_of(eb.figure))["px"])

## T464: Ego-Koerper nur beim Blick nach unten, am Hang nicht im Blick, bei Menue/Spickzettel weg, oben mit Kragen.
func t464(flat: Vector2) -> void:
	var pl: PlayerController = w.player
	var eb = pl.get("ego_body")
	var hand = w.hand
	hand.current = &""
	hand._apply()
	hand._pose()
	await stand_at(flat, 0.0)
	await look(0.0)
	var p0 := await body_px()
	await look(20.0)
	var pu := await body_px()
	check("T464 eben, Blick geradeaus und 20 Grad hoch: 0 Koerperpixel", p0 == 0 and pu == 0, "%d / %d" % [p0, pu])
	await look(-19.0)
	var v19: bool = eb.is_visible_in_tree()
	await look(-21.0)
	var v21: bool = eb.is_visible_in_tree()
	check("T464 Schwelle 20 Grad: bei -19 ausgeblendet, bei -21 sichtbar", not v19 and v21, "%s / %s" % [str(v19), str(v21)])
	await look(-77.0)
	var down := await body_px()
	check("T464 eben, Blick 77 Grad nach unten: Koerper im Bild (>= %d Pixel)" % int(1500.0 * k_area), down >= 1500.0 * k_area, "%d Pixel" % down)
	(await shot()).save_png("res://renders/t464_unten.png")
	# 25-Grad-Hang in vier Richtungen: die Neigung darf den Rumpf nicht in den Blick schieben
	var s25 := find_spot(24.0, 27.0)
	var worst0 := 0
	var worst25 := 0
	var worst_down := 99999999
	var most_down := 0
	for yaw in [0.0, PI * 0.5, PI, PI * 1.5]:
		await stand_at(s25, yaw)
		await look(0.0)
		worst0 = maxi(worst0, await body_px())
		await look(-25.0)
		worst25 = maxi(worst25, await body_px())
		await look(-77.0)
		var d := await body_px()
		worst_down = mini(worst_down, d)
		most_down = maxi(most_down, d)
	check("T464 25-Grad-Hang, vier Richtungen: geradeaus 0 Koerperpixel", s25.x < 1e8 and worst0 == 0, "Hang %.1f Grad, groesste Zahl %d" % [slope_deg(s25.x, s25.y), worst0])
	check("T464 25-Grad-Hang, vier Richtungen: bei 25 Grad nach unten 0 Koerperpixel (wie auf ebenem Grund)", worst25 == 0, "groesste Zahl %d" % worst25)
	check("T464 25-Grad-Hang, Blick 77 Grad nach unten: Koerper in jeder Richtung im Bild und hoechstens doppelt so gross wie eben", worst_down >= 300.0 * k_area and most_down <= 2 * down, "%d .. %d Pixel, eben %d" % [worst_down, most_down, down])
	# Pausenmenue (Esc) und Spickzettel (F1): echte Tasten, ohne die Tafel selbst gemessen
	await stand_at(flat, 0.0)
	await look(-77.0)
	for spec in [["Pausenmenue (Esc)", KEY_ESCAPE, w.pause_menu], ["Spickzettel (F1)", KEY_F1, w.cheat]]:
		var hand_mi: Node3D = hand.get("_empty_hand").get_node("Hand")
		var h_before: int = (await px_of(hand_mi))["px"]
		var b_before := await body_px()
		key(spec[1])
		await frames(6)
		var menu: CanvasLayer = spec[2]
		var opened: bool = menu.is_open
		menu.visible = false
		await frames(3)
		var b_open := await body_px()
		var h_open: int = (await px_of(hand_mi))["px"]
		menu.visible = true
		key(spec[1])
		await frames(6)
		for i in 60:
			pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
		await frames(4)
		var b_after := await body_px()
		var h_after: int = (await px_of(hand_mi))["px"]
		check("T464 %s offen: Koerper und Hand weg, danach wie vorher" % spec[0], opened and not menu.is_open and b_open == 0 and h_open == 0 and b_after >= b_before * 0.9 and h_after >= h_before * 0.9 and b_before > 0 and h_before > 0, "offen %s, Koerper %d -> %d -> %d, Hand %d -> %d -> %d" % [str(opened), b_before, b_open, b_after, h_before, h_open, h_after])
	# Abschluss oben: aus der Ego-Sicht nie im Bild (ueber 1,33 m), deshalb eine Hilfskamera schraeg von vorn
	var side := Camera3D.new()
	root.add_child(side)
	side.fov = 30.0
	side.position = pl.global_position + Vector3(0, 2.2, -1.6)
	side.look_at(pl.global_position + Vector3(0, 1.35, 0.22))
	side.current = true
	var fm: Dictionary = await px_of(eb.figure)
	var img := await shot()
	img.save_png("res://renders/t464_kragen.png")
	var mask: PackedByteArray = fm["mask"]
	var r: Rect2i = fm["rect"]
	var rows := maxi(r.size.y / 40, 3)
	var red := 0
	var all := 0
	for y in range(r.position.y, r.position.y + rows):
		for x in range(r.position.x, r.end.x):
			if mask[y * win.x + x] == 1:
				all += 1
				var c := img.get_pixel(x, y)
				if c.r > 0.35 and c.r > c.g * 1.8:
					red += 1
	check("T464 Abschluss oben: die obersten Koerperzeilen sind nicht die offene rote Schnittflaeche (Kragen/Hals, Rot-Anteil < 30 %)", all > 0 and red < all * 0.3, "%d von %d rot" % [red, all])
	side.current = false
	side.queue_free()
	pl.camera.current = true
	await look(0.0)

func _initialize() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	await frames(2)
	win = root.get_texture().get_image().get_size()   # Fenstergroesse erst nach den ersten Bildern gesetzt
	k_area = pow(float(win.y) / 720.0, 2.0)
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	var pl: PlayerController = w.player
	var hand = w.hand
	print("INFO Fenster ", win, " Flaechenfaktor ", k_area)

	# ======== A. Hang ====================================================================================================================
	var flat := find_spot(0.0, 1.0, true)
	var s20 := find_spot(20.0, 23.0)
	var s30 := find_spot(30.0, 40.0)
	print("INFO Stellen: eben %s (%.1f Grad), 20 Grad %s (%.1f), 30 Grad %s (%.1f)" % [str(flat), slope_deg(flat.x, flat.y), str(s20), slope_deg(s20.x, s20.y), str(s30), slope_deg(s30.x, s30.y)])
	check("Stellen gefunden (eben, 20-23 Grad, >= 30 Grad)", flat.x < 1e8 and s20.x < 1e8 and s30.x < 1e8, "")
	if flat.x > 1e8 or s20.x > 1e8:
		quit(1)
		return
	await stand_at(flat, 0.0)
	var g := sole_gap()
	var eb = pl.get("ego_body")
	check("eben: Sohle liegt 0,00 bis 0,02 m ueber der Oberflaeche (Anhebung klein, kein Raster-Flimmern)", g[0] >= -0.002 and g[1] <= 0.02, "%.4f .. %.4f m" % [g[0], g[1]])
	var cam_h: float = pl.camera.global_position.y - pl.global_position.y
	check("Ego-Kamera unveraendert 1,700 m", absf(cam_h - 1.7) < 0.005, "%.4f" % cam_h)
	var worst_lo := 99.0
	var worst_hi := -99.0
	var tilt_err := 0.0
	var below := 0
	for yaw in [0.0, PI * 0.5, PI, PI * 1.5]:   # Blick bergauf, quer, bergab: die Neigung folgt der Normale in jede Richtung
		await stand_at(s20, yaw)
		var gg := sole_gap()
		worst_lo = minf(worst_lo, gg[0])
		worst_hi = maxf(worst_hi, gg[1])
		var n: Vector3 = normal_at(pl.position.x, pl.position.z)
		var want := rad_to_deg(n.angle_to(Vector3.UP))
		var have := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 0.0
		tilt_err = maxf(tilt_err, absf(want - have))
		print("INFO yaw %.0f: Sohle %.3f .. %.3f m, Normale %.1f Grad, Figur %.1f Grad" % [rad_to_deg(yaw), gg[0], gg[1], want, have])
	check("20-Grad-Hang: beide Fuesse ueber der Oberflaeche, Abstand 0,00 bis 0,05 m (alle vier Blickrichtungen)", worst_lo >= -0.005 and worst_hi <= 0.05, "%.3f .. %.3f m" % [worst_lo, worst_hi])
	check("Neigung der Figur entspricht der Normale (+- 3 Grad)", tilt_err <= 3.0 and eb != null, "groesste Abweichung %.2f Grad" % tilt_err)
	await stand_at(s30, 0.0)
	var n30: Vector3 = normal_at(pl.position.x, pl.position.z)
	var want30 := rad_to_deg(n30.angle_to(Vector3.UP))
	var have30 := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 0.0
	check("30-Grad-Hang (Normale %.1f Grad): Neigung auf 25 Grad begrenzt (+- 3)" % want30, want30 >= 28.0 and absf(have30 - 25.0) <= 3.0, "%.1f Grad" % have30)
	# keine Neigung in den Posen Schwimmen, Gleiten, Sitzen (Hang 20 Grad)
	await stand_at(s20, 0.0)
	var tilt_walk := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 0.0
	pl.swimming = true
	await frames(30)
	var tilt_swim := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 99.0
	pl.swimming = false
	pl.gliding = true
	await frames(30)
	var tilt_glide := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 99.0
	pl.gliding = false
	check("Schwimmen und Gleiten: keine Neigung (Gehen am selben Hang %.1f Grad)" % tilt_walk, tilt_walk > 15.0 and tilt_swim < 0.5 and tilt_glide < 0.5, "Schwimmen %.2f, Gleiten %.2f Grad" % [tilt_swim, tilt_glide])
	await stand_at(s20, 0.0)
	# Bild am Hang: Blick nach unten (Beleg, kein Urteil)
	pl.camera.rotation.x = -1.35
	var im := await shot()
	im.save_png("res://renders/t451_hang.png")
	pl.camera.rotation.x = 0.0

	await t464(flat)
	# ======== B. Haende ==================================================================================================================
	await stand_at(flat, 0.0)
	pl.camera.rotation.x = 0.0
	hand.set_process(false)
	hand.force_captured = true
	for id in [&"axe", &"torch", &"pickaxe", &"fishnet", &"bow"]:
		hand.owned[id] = true
	w.inventory.add(&"arrow", 20)
	var thr := 300.0 * k_area
	var thr2 := 200.0 * k_area
	var has_hand: bool = hand.get("_empty_hand") != null
	# --- leere Hand
	hand.current = &""
	hand._apply()
	hand._pose()
	var eh: Node3D = hand.get("_empty_hand")
	var m0: Dictionary = await px_of(eh.get_node_or_null("Hand") if eh != null else null)
	check("leere Hand: Handpixel >= %d, Fadenkreuzbereich (Mitte +- 4 px) 0 Handpixel" % int(thr), m0["px"] >= thr and m0["cross"] == 0, "%d Pixel, Fadenkreuz %d, Rechteck %s" % [m0["px"], m0["cross"], str(m0["rect"])])
	var im0 := await shot()
	im0.save_png("res://renders/t451_hand_leer.png")
	# T463: Unterarm bis an den Bildrand, Finger zaehlbar, Aermel in der Kleidungsfarbe
	check("T463 leere Hand: Unterarm reicht an die rechte/untere Bildkante (>= 200 Pixel im 12-px-Rand)", m0.get("edge", 0) >= 200, "%d Pixel" % m0.get("edge", 0))
	check("T463 leere Hand: Finger erkennbar (>= 4 getrennte Fingerspitzen in einer Pixelzeile)", finger_runs(m0) >= 4, "%d Stuecke" % finger_runs(m0))
	var eh_hand: Node3D = eh.get_node_or_null("Hand") if eh != null else null
	w.clothing.owned[&"wool_coat"] = true
	w.clothing.put_on(&"wool_coat")
	var mc: Dictionary = await px_of(eh_hand)
	var bare: Vector3 = m0.get("col", Vector3.ZERO)
	var coat: Vector3 = mc.get("col", Vector3.ZERO)
	(await shot()).save_png("res://renders/t463_mantel.png")
	w.clothing.take_off(&"wool_coat")
	var mc2: Dictionary = await px_of(eh_hand)
	check("T463 Aermel folgt der Kleidung: mit Wollmantel dunkler (mittlere Farbe der Hand), ausgezogen wieder wie vorher", bare.length() > 0.1 and coat.x < bare.x * 0.93 and (mc2.get("col", Vector3.ZERO) as Vector3).distance_to(bare) < 0.02, "Rot %.3f -> %.3f -> %.3f" % [bare.x, coat.x, (mc2.get("col", Vector3.ZERO) as Vector3).x])
	# --- Werkzeuge: Werkzeug bleibt sichtbar UND Hand zusaetzlich
	for id in [&"axe", &"torch", &"pickaxe", &"fishnet"]:
		hand.current = id
		hand._apply()
		hand._pose()
		var model: Node3D = hand._models[id]
		var hn: Node3D = model.get_node_or_null("Hand")
		var mh: Dictionary = await px_of(hn)
		var mt: Dictionary = await px_of(model)
		var tool_only: int = int(mt["px"]) - int(mh["px"])
		check("T463 %s: Unterarm/Hand laeuft aus dem Bild (>= 200 Pixel an der rechten/unteren Kante)" % id, mh.get("edge", 0) >= 200, "%d Pixel" % mh.get("edge", 0))
		(await shot()).save_png("res://renders/t463_%s.png" % id)
		check("%s: Werkzeug sichtbar (%d Pixel ohne Hand >= %d) und zusaetzlich Hand >= %d Pixel, Fadenkreuz frei" % [id, tool_only, int(thr2), int(thr2)], tool_only >= thr2 and mh["px"] >= thr2 and mh["cross"] == 0 and mt["cross"] == 0, "Hand %d, Fadenkreuz %d" % [mh["px"], mh["cross"]])
	# --- Hieb: Hand schwingt mit
	hand.current = &"axe"
	hand._apply()
	hand._pose()
	var ah: Node3D = hand._models[&"axe"].get_node_or_null("Hand")
	var q0 := Quaternion(ah.global_transform.basis.orthonormalized()) if ah != null else Quaternion.IDENTITY
	click(MOUSE_BUTTON_LEFT, true)
	click(MOUSE_BUTTON_LEFT, false)
	for i in 4:
		hand.advance(0.05)
	var q1 := Quaternion(ah.global_transform.basis.orthonormalized()) if ah != null else Quaternion.IDENTITY
	check("Hieb (echter Mausklick): nach 0,20 s hat sich die Hand um >= 0,5 rad gedreht", hand.is_swinging() and q0.angle_to(q1) >= 0.5, "%.2f rad" % q0.angle_to(q1))
	for i in 12:
		hand.advance(0.05)
	# --- Bogen: zwei Haende
	hand.current = &"bow"
	hand._apply()
	hand._pose()
	var bm: Node3D = hand._models[&"bow"]
	var hb: Node3D = bm.get_node_or_null("HandBack")
	var hs: Node3D = bm.get_node_or_null("HandString")
	var cam: Camera3D = pl.camera
	var z0 := (cam.global_transform.affine_inverse() * hs.global_position).z if hs != null else 0.0
	click(MOUSE_BUTTON_LEFT, true)
	for i in 14:
		hand.bow.advance(0.1)
		hand.advance(0.0)
	var z1 := (cam.global_transform.affine_inverse() * hs.global_position).z if hs != null else 0.0
	var mb: Dictionary = await px_of(hb)
	var ms: Dictionary = await px_of(hs)
	var ra: Rect2i = mb["rect"]
	var rb: Rect2i = ms["rect"]
	check("Bogen gespannt: zwei getrennte Haende, je >= %d Pixel (Ruecken %d, Sehne %d), Luecke >= 8 px zwischen ihren Pixeln, Fadenkreuz frei" % [int(thr2), mb["px"], ms["px"]], hand.bow.drawing and mb["px"] >= thr2 and ms["px"] >= thr2 and not touches(mb, ms, 8) and mb["cross"] == 0 and ms["cross"] == 0, "Ruecken %s, Sehne %s, Fadenkreuz %d/%d" % [str(ra), str(rb), mb["cross"], ms["cross"]])
	check("T463 Bogen gespannt: beide Haende mit Unterarm bis an den Bildrand (je >= 200)", mb.get("edge", 0) >= 200 and ms.get("edge", 0) >= 200, "Ruecken %d, Sehne %d Pixel" % [mb.get("edge", 0), ms.get("edge", 0)])
	check("Bogen: Sehnenhand wandert beim Spannen nach hinten (>= 0,05 m)", z1 - z0 >= 0.05, "%.3f m (z %.3f -> %.3f)" % [z1 - z0, z0, z1])
	var im1 := await shot()
	im1.save_png("res://renders/t451_bogen.png")
	click(MOUSE_BUTTON_LEFT, false)
	hand.bow.cancel()
	hand._pose()
	var mb2: Dictionary = await px_of(hb)
	check("Bogen entspannt: Bogenhand sichtbar (>= %d), Sehnenhand weg" % int(thr2), mb2["px"] >= thr2 and hs != null and not hs.visible, "%d Pixel, Sehnenhand sichtbar %s" % [mb2["px"], str(hs.visible if hs != null else "-")])
	# --- Schwimmen: Hand leer und sichtbar, Werkzeug weg
	hand.current = &"axe"
	hand._apply()
	pl.swimming = true
	for i in 12:
		hand.advance(0.05)
	var eh2: Node3D = hand.get("_empty_hand")
	var ms2: Dictionary = await px_of(eh2.get_node_or_null("Hand") if eh2 != null else null)
	var axe_vis: bool = hand._models[&"axe"].visible
	check("Schwimmen: Werkzeug weggesteckt, Hand leer und sichtbar (>= %d Pixel)" % int(thr), hand.current == &"" and not axe_vis and ms2["px"] >= thr and ms2["cross"] == 0, "Hand %d Pixel, Axt sichtbar %s, current '%s'" % [ms2["px"], str(axe_vis), str(hand.current)])
	pl.swimming = false
	for i in 12:
		hand.advance(0.05)
	check("an Land: Axt kommt zurueck (Hand am Stiel, leere Hand weg)", hand.current == &"axe" and hand._models[&"axe"].visible and eh2 != null and not eh2.visible, "current '%s'" % str(hand.current))
	# --- Kosten
	var tris := 999
	if hand.has_method("hand_mesh"):
		var hm: ArrayMesh = hand.call("hand_mesh")
		tris = (hm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3 if hm.surface_get_arrays(0)[Mesh.ARRAY_INDEX] == null else (hm.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	hand.current = &"axe"
	hand._apply()
	hand._pose()
	await frames(3)
	var d1 := draw_calls()
	if ah != null:
		ah.visible = false
	await frames(3)
	var d0 := draw_calls()
	if ah != null:
		ah.visible = true
	check("Kosten: Hand <= 96 Dreiecke (%d), +1 Draw Call je Hand (Axt mit Hand %d, ohne %d)" % [tris, d1, d0], tris <= 96 and d1 - d0 == 1, "%+d" % (d1 - d0))
	print("CHECK Haende vorhanden (leere Hand als Knoten): ", "OK" if has_hand else "FAIL (alter Stand)")
	if not has_hand:
		fails += 1
	print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
