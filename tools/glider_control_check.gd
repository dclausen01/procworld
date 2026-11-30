extends SceneTree

## T207: Drachen wie das Boot (Landen -> liegt; Shift+E -> Gepaeck; Tab Auslegen -> liegt 1,5 m voraus; E daran -> Flug) und Maussteuerung im Flug.
## Seed 1337, Standardwelt. Pixelprobe des Hinweises in der Bildmitte: Bild mit gegen ohne Hinweis-Label (nur dessen Rechteck).
var fails := 0
var w: Node
var p: PlayerController
var g: Glider

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func step(secs: float, move: Vector2, mouse_px_s := 0.0) -> void:
	for i in int(round(secs * 60.0)):
		g._process(1.0 / 60.0)
		if mouse_px_s != 0.0:
			p.glide_steer_mouse(mouse_px_s / 60.0)
		p.step(1.0 / 60.0, move, false, false)

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

## T228: Tempo ueber die echte Tastatur - Taste druecken, der Flugschritt liest sie selbst (read_move wie _physics_process).
func step_keys(secs: float, k: Key) -> void:
	key(k, true)
	for i in int(round(secs * 60.0)):
		g._process(1.0 / 60.0)
		p.step(1.0 / 60.0, p.read_move(), false, false)
	key(k, false)

## T228: Landebahn - Startpunkt, von dem aus 60 m in Flugrichtung flach sind (Gefaelle <= 0,15 je 4 m in Flugrichtung), trocken, kein See.
## Zusaetzlich faellt das Gelaende im Mittel hoechstens 0,05 je m: der Drache sinkt nur 0,125 je m (Gleitzahl 8) - an einem Hang mit
## 0,13 je m (gemessen: 138,6 -> 132,6 m auf 66 m) gleitet er knapp darueber weg und landet nie, obwohl jedes Stueck <= 0,15 ist.
## Rueckgabe {pos, yaw} oder {} (nichts gefunden).
func landing_strip(from: Vector2) -> Dictionary:
	var t: HeightField = w.terrain
	var r := 0.0
	while r < 800.0:
		for k in 24:
			var q := from + Vector2.from_angle(TAU * k / 24.0) * r
			for hk in 16:
				var yaw := TAU * hk / 16.0
				var d := Vector2(-sin(yaw), -cos(yaw))
				var ok := true
				var s := 0.0
				var h0 := t.height_at(q.x, q.y)
				var hp := h0
				while s <= 60.0 and ok:
					var c := q + d * s
					var h := t.height_at(c.x, c.y)
					if absf(h - hp) / 4.0 > 0.15 or h0 - h > 0.05 * s or t.above_water_at(c.x, c.y) < 1.0 or t.lake_id_at(c.x, c.y) >= 0 or t.water_surface_at(c.x, c.y) > h + 0.3:
						ok = false
					hp = h
					s += 4.0
				if ok:
					return {"pos": Vector3(q.x, t.height_at(q.x, q.y), q.y), "yaw": yaw}
		r += 8.0
	return {}

func begin_flight_at(pos: Vector3, yaw := 0.0) -> void:
	p.gliding = false
	p.position = pos
	p.yaw = yaw
	p.rotation.y = yaw
	p.start_glide()

## Hinweis in der Bildmitte: Pixel, die das Hinweis-Label beitraegt (Bild mit / ohne Label).
func hint_px() -> Dictionary:
	var it: Interact = w.interact
	it.resolve()
	var lab: Label = it._label
	await frames(3)
	var on := root.get_viewport().get_texture().get_image()
	var vis := lab.visible
	it.set_process(false)   # sonst setzt Interact._process die Sichtbarkeit in jedem Bild zurueck
	lab.visible = false
	await frames(3)
	var off := root.get_viewport().get_texture().get_image()
	lab.visible = vis
	it.set_process(true)
	var r := Rect2i(lab.get_global_rect()).grow(4).intersection(Rect2i(Vector2i.ZERO, on.get_size()))   # nur das Rechteck des Hinweises
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.1:
				n += 1
	return {"px": n, "text": it.hint}

func face(target: Vector3) -> void:
	var d := Vector2(target.x - p.position.x, target.z - p.position.z)
	p.yaw = atan2(-d.x, -d.y)
	p.rotation.y = p.yaw
	p.pitch = -0.35
	p.camera.rotation.x = p.pitch

func flat_spot(from: Vector2) -> Vector3:
	var r := 0.0
	while r < 600.0:
		for k in 24:
			var q := from + Vector2.from_angle(TAU * k / 24.0) * r
			var h: float = w.terrain.height_at(q.x, q.y)
			if h > w.terrain.water_level + 2.0 and not g.can_start(Vector3(q.x, h, q.y), 0.0):
				var ok := true
				for d in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
					if absf(w.terrain.height_at(q.x + d.x, q.y + d.y) - h) > 0.4:
						ok = false
				for d in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5), Vector2(0, 0)]:   # kein See in 5 m (sonst "Wasser schoepfen")
					if w.terrain.lake_id_at(q.x + d.x, q.y + d.y) >= 0:
						ok = false
				if ok:
					return Vector3(q.x, h, q.y)
		r += 8.0
	return Vector3.INF

## Startplatz: hoch genug (can_start) und flach genug zum Auslegen (<= 25 Grad) 1,5 m vor dem Spieler (Blick nach -z).
func launch_spot() -> Vector3:
	var pk: Vector3 = w.terrain.peak
	for r in range(0, 400, 4):
		for k in 24:
			var q := Vector2(pk.x, pk.z) + Vector2.from_angle(TAU * k / 24.0) * r
			var h: float = w.terrain.height_at(q.x, q.y)
			var a := Vector3(q.x, h, q.y - Glider.PLACE_AHEAD)
			a.y = w.terrain.height_at(a.x, a.z)
			var gx: float = w.terrain.height_at(a.x + 0.5, a.z) - w.terrain.height_at(a.x - 0.5, a.z)
			var gz: float = w.terrain.height_at(a.x, a.z + 0.5) - w.terrain.height_at(a.x, a.z - 0.5)
			if g.can_start(a, 0.0) and Vector2(gx, gz).length() <= 0.4663 * 0.8 and w.terrain.above_water_at(a.x, a.z) > 1.0:
				return Vector3(q.x, h, q.y)
	return Vector3.INF

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	g = w.glider
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)
	w.finds.visible = false
	var msgs := []
	g.notice.connect(func(s): msgs.append(s))
	var inv: Inventory = w.inventory
	for pn in w.ponies.list:   # Ponys weit weg (die Pony-Probe holt eines heran)
		pn["pos"] = Vector3(1e5, 0, 1e5)
	# ---------------- Drache im Gepaeck, flach, Blick ins Leere: kein Hinweis, E tut nichts
	var fs := flat_spot(Vector2(w.terrain.find_spawn().x, w.terrain.find_spawn().y))
	if fs == Vector3.INF:
		check("flache Stelle ohne See gefunden", false, "")
		quit(1)
		return
	print("INFO flache Stelle %s" % str(fs.snapped(Vector3.ONE)))
	p.place_at(fs.x, fs.z)
	face(fs + Vector3(0, 0, -20))
	inv.items[Glider.ITEM] = 1
	var h0 := await hint_px()
	var e0: bool = w.interact.press(false)
	print("METRIC Gepaeck 1, flach, Blick ins Leere: Hinweis '%s' (%d Pixel), E verbraucht %s, Gepaeck %d, liegende Drachen %d" % [h0["text"], h0["px"], str(e0), inv.count(Glider.ITEM), g._drops.size()])
	check("Kein Dauerhinweis: Drache im Gepaeck, Blick ins Leere -> 0 Pixel Hinweis; E tut nichts (nichts abgelegt, kein Start)", h0["px"] == 0 and h0["text"] == "" and not e0 and inv.count(Glider.ITEM) == 1 and g._drops.is_empty() and not p.gliding, "%d px" % h0["px"])
	# ---------------- Auslegen (Tab - Gepaeck), E am liegenden Drachen im Flachland
	var laid: bool = g.place_carried()
	var dp: Vector3 = g._drops[0].position if not g._drops.is_empty() else Vector3.INF
	var ahead := Vector2(dp.x - fs.x, dp.z - fs.z).length()
	face(dp)
	var h1 := await hint_px()
	msgs.clear()
	var e1: bool = w.interact.press(false)
	print("METRIC Auslegen: %s, Drache %.2f m voraus, Gepaeck %d; Blick auf den Drachen: '%s' (%d Pixel); E im Flachland -> %s, fliegt %s, liegend %d" % [str(laid), ahead, inv.count(Glider.ITEM), h1["text"], h1["px"], str(msgs), str(p.gliding), g._drops.size()])
	check("Auslegen: 1 Figur 1,5 m voraus, Gepaeck 0", laid and g._drops.size() == 1 and absf(ahead - Glider.PLACE_AHEAD) < 0.05 and inv.count(Glider.ITEM) == 0, "%.2f m" % ahead)
	check("Blick auf den liegenden Drachen: Hinweis 'E — Losfliegen' (>= 200 Pixel)", String(h1["text"]).begins_with("E — Losfliegen") and h1["px"] >= 200, "%s / %d px" % [h1["text"], h1["px"]])
	check("E am liegenden Drachen im Flachland: 'Hang zu flach in Flugrichtung', kein Flug, er bleibt liegen", e1 and Glider.TOO_FLAT in msgs and not p.gliding and g._drops.size() == 1, str(msgs))
	# ---------------- Pony im Blick: Hinweis nennt das Pony
	if not w.ponies.list.is_empty():
		var pp := fs + Vector3(1.4, 0, 1.4)
		pp.y = w.terrain.height_at(pp.x, pp.z)
		w.ponies.list[0]["pos"] = pp
		w.ponies._process(0.0)
		face(pp)
		var h2 := await hint_px()
		print("METRIC Blick aufs Pony: '%s' (%d Pixel)" % [h2["text"], h2["px"]])
		check("Blick aufs Pony: Hinweis nennt das Pony", String(h2["text"]).contains("Pony") and not String(h2["text"]).contains("Losfliegen"), h2["text"])
		w.ponies.list[0]["pos"] = Vector3(1e5, 0, 1e5)
	# ---------------- Ablauf: Shift+E -> Gepaeck; am Hang auslegen; E -> Flug
	face(dp)
	w.interact.resolve()
	var picked: bool = w.interact.press(true)
	var after_pick := [inv.count(Glider.ITEM), g._drops.size()]
	var ls := launch_spot()
	p.place_at(ls.x, ls.z)
	p.yaw = 0.0
	p.rotation.y = 0.0
	var laid2: bool = g.place_carried()
	var dp2: Vector3 = g._drops[0].position if not g._drops.is_empty() else Vector3.INF
	face(dp2)
	w.interact.resolve()
	msgs.clear()
	var e2: bool = w.interact.press(false)
	print("METRIC Ablauf: Shift+E -> Gepaeck %d, liegend %d; am Hang (%s) ausgelegt %s, E -> fliegt %s (%s), liegend %d, Gepaeck %d" % [after_pick[0], after_pick[1], str(ls.snapped(Vector3.ONE)), str(laid2), str(p.gliding), str(msgs), g._drops.size(), inv.count(Glider.ITEM)])
	check("Shift+E nimmt auf (Gepaeck 1, 0 Figuren); Auslegen am Hang und E daran startet den Flug", picked and after_pick == [1, 0] and laid2 and e2 and p.gliding and g._drops.is_empty() and inv.count(Glider.ITEM) == 0 and Glider.FLY_HINT in msgs, str(msgs))
	# ---------------- Maus: 200 px/s seitlich = A; Tempo nur W/S ueber die Tastatur (T228); Radius
	var start := p.position + Vector3(0, 200, 0)
	begin_flight_at(start)
	var hA0 := p.glide_heading
	step(1.0, Vector2(-1, 0))
	var dA := p.glide_heading - hA0
	begin_flight_at(start)
	var hM0 := p.glide_heading
	step(1.0, Vector2.ZERO, -200.0)
	var dM := p.glide_heading - hM0
	var cam_follows := absf(wrapf(p.yaw - p.glide_heading, -PI, PI)) < 1e-4
	begin_flight_at(start)
	step_keys(2.0, KEY_W)
	var v_w := p.glide_speed
	begin_flight_at(start)
	step_keys(2.0, KEY_S)
	var v_s := p.glide_speed
	begin_flight_at(start)
	var pts := []
	for k in 3:
		step(1.0, Vector2.ZERO, 200.0)
		pts.append(Vector2(p.position.x, p.position.z))
	var a := pts[0] as Vector2
	var b := pts[1] as Vector2
	var c := pts[2] as Vector2
	var area := absf((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) * 0.5
	var radius := a.distance_to(b) * b.distance_to(c) * c.distance_to(a) / (4.0 * maxf(area, 1e-6))
	# freies Umschauen: Blick dreht, Flug nicht (ohne Steuer-Maus)
	begin_flight_at(start)
	var hF0 := p.glide_heading
	p.glide_look = true   # T217: rechte Maustaste gehalten
	p.yaw += 1.0
	step(0.5, Vector2.ZERO)
	var free_ok := absf(p.glide_heading - hF0) < 1e-6
	p.glide_look = false
	var ws := ("W/S: %.2f m/s vor, %.2f m/s zurueck" % [v_w, v_s]).replace(".", ",")
	print("METRIC Maus: Richtungsaenderung 1 s Maus links 200 px/s %.4f rad gegen A %.4f rad (%.2f %%), Kamera folgt %s; %s (2 s Taste); Radius mit Maus %.2f m; freies Umschauen aendert den Flug nicht %s" % [dM, dA, (dM / dA - 1.0) * 100.0, str(cam_follows), ws, radius, str(free_ok)])
	check("Maus 200 px/s fuer 1 s dreht wie A (+-5 %), Kamera folgt der Flugrichtung", absf(dM / dA - 1.0) <= 0.05 and cam_follows, "%.4f / %.4f" % [dM, dA])
	check("Tempo ueber die Tastatur: W 2 s -> GLIDE_FAST, S 2 s -> GLIDE_SLOW (T228)", absf(v_w - PlayerController.GLIDE_FAST) <= 0.01 and absf(v_s - PlayerController.GLIDE_SLOW) <= 0.01, ws)
	check("Kurvenradius mit Maus 40,0 m +-2; freies Umschauen aendert den Flug nicht", absf(radius - 40.0) <= 2.0 and free_ok, "%.2f m" % radius)
	# ---------------- Landung (normal) und Absturz ins Wasser: der Drache liegt
	# T228: vorher flat_spot + Flug nach -z - dort fiel das Gelaende (140 -> 61 m), der Drache glitt 10 s ueber einen Ruecken und landete nie.
	# Jetzt: 60 m flache Bahn in Flugrichtung, Start 3 m ueber dem Boden; Landung muss in <= 5 s eintreten, danach noch 1 s weiterspielen.
	var strip := landing_strip(Vector2(fs.x, fs.z))
	var land_case := [-1, -1]
	var t_land := -1.0
	var still_gliding := true
	if strip.is_empty():
		print("INFO keine 60-m-Landebahn gefunden")
	else:
		var land_at: Vector3 = strip["pos"]
		begin_flight_at(land_at + Vector3(0, 3.0, 0), strip["yaw"])
		var n0 := g._drops.size()
		for i in 600:
			g._process(1.0 / 60.0)
			p.step(1.0 / 60.0, Vector2.ZERO, false, false)
			if not p.gliding:
				t_land = (i + 1) / 60.0
				break
		for i in 60:   # weiterspielen: liegt er noch, fliegt nichts wieder los
			g._process(1.0 / 60.0)
			p.step(1.0 / 60.0, Vector2.ZERO, false, false)
		still_gliding = p.gliding
		land_case = [g._drops.size() - n0, inv.count(Glider.ITEM)]
		var lp: Vector3 = g._drops[g._drops.size() - 1].position if not g._drops.is_empty() else Vector3.INF
		print("METRIC Landebahn %s Richtung %.0f Grad: gelandet nach %.2f s, %.1f m geflogen, gliding danach %s" % [str(land_at.snapped(Vector3.ONE)), rad_to_deg(strip["yaw"]), t_land, Vector2(lp.x - land_at.x, lp.z - land_at.z).length(), str(still_gliding)])
	check("Landungsfall landet wirklich: <= 5 s, gliding danach false (T228)", t_land > 0.0 and t_land <= 5.0 and not still_gliding, "%.2f s" % t_land)
	var sea := Vector3(w.terrain.config.size_m * 0.5 - 20.0, w.terrain.water_level + 3.0, 0.0)
	for k in 64:
		var q: Vector2 = Vector2.from_angle(TAU * k / 64.0) * (w.terrain.config.size_m * 0.45)
		if w.terrain.water_surface_at(q.x, q.y) > w.terrain.height_at(q.x, q.y) + 2.0:
			sea = Vector3(q.x, w.terrain.water_level + 3.0, q.y)
			break
	msgs.clear()
	begin_flight_at(sea)
	var n1 := g._drops.size()
	for i in 900:
		g._process(1.0 / 60.0)
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
		if not p.gliding:
			break
	var water_case := [g._drops.size() - n1, inv.count(Glider.ITEM)]
	print("METRIC Landung: %d liegende Figur, Gepaeck %d (normal) / %d, %d (im Wasser)" % [land_case[0], land_case[1], water_case[0], water_case[1]])
	print("METRIC Landung normal: +%d liegend, Gepaeck %d; Absturz ins Wasser: +%d liegend, Gepaeck %d, Meldungen %s" % [land_case[0], land_case[1], water_case[0], water_case[1], str(msgs)])
	check("Landung: 1 liegende Figur, Gepaeck 0 (normal und im Wasser)", land_case == [1, 0] and water_case == [1, 0], "%s / %s" % [str(land_case), str(water_case)])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
