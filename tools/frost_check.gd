extends SceneTree

## T401: Kaeltegrenze (kleine Welt, Seed 1337). Das Ticket nennt tools/cold_check.gd - die gibt es schon (T160, kaltes Wasser), daher frost_check.
## Anzeige: Thermometer + gefuehlte Temperatur ab unter +10 Grad, im Wasser und bei Regen (Entscheidung Dennis, 11.12.).
## Sollzahlen wie im Ticket, die Lufttemperatur wird hier selbst nachgerechnet. Sprint und Ausdauer ueber echte Tasten und Physikschritte.
## Gegenprobe (Stand 2956): bei -0,5 Grad rennt man so schnell wie im Warmen, es gibt keine Kaeltegrenze.

const HZ := 60.0
var fails := 0
var w: Node
var p: Node
var fr                      ## w.frost (untypisiert: im alten Stand gibt es die Klasse nicht)
var tick := 0
var way := 0.0
var home := Vector3.ZERO
var _last := Vector3.INF

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _on_tick() -> void:
	tick += 1
	var at: Vector3 = p.position
	if _last != Vector3.INF:
		var d := Vector2(at.x - _last.x, at.z - _last.z).length()
		if d < 1.0:
			way += d
	if home != Vector3.ZERO and Vector2(at.x - home.x, at.z - home.z).length() > 15.0:
		p.position = home
		p.velocity = Vector3.ZERO
	_last = p.position

func wait_s(s: float) -> void:
	var until := tick + int(round(s * HZ))
	while tick < until:
		await physics_frame

## Spielzeit (Summe der Bildschritte) vergehen lassen, bis `stop` oder `max_s`; gibt die vergangene Zeit.
func game_s(max_s: float, stop: Callable) -> float:
	var t := 0.0
	while t < max_s and not stop.call():
		await process_frame
		t += root.get_process_delta_time()
	return t

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func release_all() -> void:
	for k in [KEY_W, KEY_SHIFT]:
		key(k, false)

func stand(at: Vector3) -> void:
	release_all()
	home = Vector3.ZERO
	p.position = at
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	_last = Vector3.INF
	await wait_s(0.5)
	home = p.position

## Ebene, trockene Bahn: von hier 25 m nach -z hoechstens 0,8 m Hoehenunterschied.
func runway() -> Vector3:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	var best := Vector3.ZERO
	var bs := 1e9
	for dx in range(-150, 151, 10):
		for dz in range(-150, 151, 10):
			var c := c0 + Vector2(dx, dz)
			var h := f.height_at(c.x, c.y)
			var lo := h
			var hi := h
			var dry := true
			for k in range(-3, 26):
				for gx in [-1.0, 0.0, 1.0]:
					var y := f.height_at(c.x + gx, c.y - k)
					lo = minf(lo, y)
					hi = maxf(hi, y)
					dry = dry and f.above_water_at(c.x + gx, c.y - k) > 0.5
			if dry and hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, h, c.y)
	return best

## Lufttemperatur laut Ticket/Seasons, hier selbst gerechnet.
static func air(sd: float, h: float) -> float:
	return 10.0 + 14.0 * sin(TAU * (sd - 1.5) / 12.0) - 0.65 * maxf(h, 0.0) / 100.0

## Wetter setzen: Jahrestag, Wind, Himmel, Stunde.
func sky(sd: float, wind: float, kind: StringName = &"clear", hour := 0.0) -> void:
	w.time_of_day.hour = hour
	w.weather.force(kind, 1.0)
	w.weather.forced_wind = wind
	w.weather.wind = wind
	w.weather.force_season(sd)

## Nacht, klar, voller Wind: Jahrestag (Herbst/Winter) so, dass am Standort gefuehlt `t` Grad sind.
func feel(t: float) -> void:
	var c: float = (t + 3.0 - 10.0 + 0.65 * maxf(p.position.y, 0.0) / 100.0) / 14.0
	sky(1.5 + 12.0 * (PI - asin(c)) / TAU, 1.0)
	await frames(2)
	if fr != null:
		fr.update()

## Sprinttempo (m/s) ueber 3 s, immer von derselben Schrittphase an.
func sprint_speed(lane: Vector3) -> float:
	await stand(lane)
	if p.get("stamina") != null:
		p.stamina.value = 100.0
	p._gait_phase = 0.0
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait_s(0.5)
	var t0 := tick
	var w0 := way
	await wait_s(3.0)
	var v := (way - w0) / ((tick - t0) / HZ)
	release_all()
	return v

## Erholung der Ausdauer je Sekunde im Stand.
func regen_rate(lane: Vector3) -> float:
	await stand(lane)
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait_s(0.5)
	release_all()
	p.stamina.value = 20.0
	await wait_s(1.8)
	var t0 := tick
	var v0: float = p.stamina.value
	await wait_s(3.0)
	return (p.stamina.value - v0) / ((tick - t0) / HZ)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func badge_rect() -> Rect2i:
	return Rect2i((root.get_final_transform() * (w.ui.get_node("Frost") as Control).get_global_rect()).grow(2.0))

static func diff(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, a.get_width())):
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.15:
				n += 1
	return n

## Rechteck der Zahl (ohne das Thermometer links).
func text_rect() -> Rect2i:
	var r: Rect2 = (w.ui.get_node("Frost") as Control).get_global_rect()
	return Rect2i(root.get_final_transform() * Rect2(r.position + Vector2(19, 0), r.size - Vector2(19, 0)))

## Punkte in der Farbe `ink` (Schriftkern).
static func ink_pixels(img: Image, r: Rect2i, ink: Color) -> int:
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, img.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, img.get_width())):
			var c := img.get_pixel(x, y)
			if absf(c.r - ink.r) + absf(c.g - ink.g) + absf(c.b - ink.b) < 0.45:   # T405: kleiner gezeichnete Schrift braucht mehr Toleranz
				n += 1
	return n

## [Bildpunkte des Zeichens (mit gegen ohne Knoten), Bild]
func badge() -> Array:
	var node: Control = w.ui.get_node("Frost")
	var with_img := await shot()
	node.visible = false
	var without := await shot()
	node.visible = true
	return [diff(with_img, without, badge_rect()), with_img]

func pieces(list: Array) -> void:
	var typed: Array[Dictionary] = []
	typed.assign(list)
	w.builder.restore(typed, 100)

func piece(uid: int, id: StringName, at: Vector3) -> Dictionary:
	return {"uid": uid, "id": id, "pos": at, "rot": 0, "supported": true, "burn": 600.0}

func finish() -> void:
	release_all()
	Engine.time_scale = 1.0
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	fr = w.get("frost")
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	p.vegetation = null
	root.disable_3d = true
	physics_frame.connect(_on_tick)
	var lane := runway()
	await stand(lane)

	# ---- Wirkung auf den Sprint (laeuft auch im alten Stand)
	sky(4.5, 0.0, &"clear", 12.0)
	var warm := await sprint_speed(lane)
	await feel(-0.5)
	var cold := await sprint_speed(lane)
	check("-0,5 Grad: Sprint -20 % (+-3)", absf(cold / warm - 0.8) <= 0.03, "%.2f statt %.2f m/s = x%.3f" % [cold, warm, cold / warm])
	if fr == null:
		check("Kaeltegrenze vorhanden (Gegenprobe: alter Stand hat keine)", false)
		finish()
		return
	check("Heimatinsel ohne Klima-Versatz", w.weather.island_type == &"heimat" or float(IslandClimate.params(w.weather.island_type)["temp"]) == 0.0, str(w.weather.island_type))

	# ---- Rechnung an fuenf Lagen
	p.set_physics_process(false)
	var cases := [
		["Meer, Sommer", 4.5, 0.0, &"clear", 0.0, false, air(4.5, 0.0)],
		["Berg 400 m, Winter", 10.5, 0.0, &"clear", 400.0, false, air(10.5, 400.0)],
		["Wind 1,0", 10.5, 1.0, &"clear", 0.0, false, air(10.5, 0.0) - 3.0],
		["Regen", 10.5, 0.0, &"rain", 0.0, false, air(10.5, 0.0) - 2.0],
		["im Wasser", 10.5, 0.0, &"clear", 0.0, true, air(10.5, 0.0) - 2.0],
	]
	for c in cases:
		sky(c[1], c[2], c[3])
		p.position = Vector3(lane.x, c[4], lane.z)
		p.in_water = c[5]
		await frames(2)
		p.position = Vector3(lane.x, c[4], lane.z)
		var got: float = fr.measure()
		check("Rechnung %s (+-0,2 K)" % c[0], absf(got - float(c[6])) <= 0.2, "%.2f, Formel %.2f" % [got, c[6]])
	p.in_water = false
	sky(10.5, 0.0, &"clear", 12.0)
	p.position = lane
	await frames(2)
	var day: float = fr.measure()
	check("Sonne am Tag +2 K", absf(day - air(10.5, lane.y) - 2.0) <= 0.2, "%.2f, Luft %.2f" % [day, air(10.5, lane.y)])
	p.set_physics_process(true)

	# ---- Gegenmittel (Grundlage -7 Grad)
	await stand(lane)
	sky(10.5, 1.0)
	await frames(2)
	var base: float = fr.measure()
	var at: Vector3 = p.position
	pieces([piece(1, &"campfire", at + Vector3(3.0, 0, 0))])
	var fire3: float = fr.measure() - base
	pieces([piece(1, &"campfire", at + Vector3(4.5, 0, 0))])
	var fire45: float = fr.measure() - base
	pieces([piece(1, &"campfire", at + Vector3(3.0, 0, 0))])
	w.builder.pieces[0]["burn"] = 0.0
	var ash: float = fr.measure() - base
	check("Feuer in 3 m: +8 K (+-0,5); in 4,5 m und ausgebrannt nichts", absf(fire3 - 8.0) <= 0.5 and absf(fire45) < 0.1 and absf(ash) < 0.1, "3 m %+.2f, 4,5 m %+.2f, Asche %+.2f" % [fire3, fire45, ash])
	pieces([piece(2, &"floor", at + Vector3(0, 3.0, 0))])
	var roof: float = fr.measure() - base
	check("Dach ueber dem Kopf: +4 K (+-0,5)", absf(roof - 4.0) <= 0.5, "%+.2f" % roof)
	pieces([piece(1, &"campfire", at + Vector3(3.0, 0, 0))])
	fr.update()
	await frames(3)
	var shown_fire: String = w.ui.get_node("Frost").text
	check("Angezeigt wird die gefuehlte Temperatur: mit Feuer 8 Grad mehr", shown_fire == "%d °C" % roundi(base + 8.0), "ohne Feuer %.1f, Anzeige mit Feuer '%s'" % [base, shown_fire])
	pieces([])
	w.satiety.left = 0.0
	w.satiety.meal(&"bread")
	var bread: float = fr.measure() - base
	w.satiety.left = 0.0
	w.satiety.meal(&"stew")
	var stew: float = fr.measure() - base
	w.satiety.left = 0.0
	check("Brot +5 K (+-0,3), Eintopf +3 K", absf(bread - 5.0) <= 0.3 and absf(stew - 3.0) <= 0.3, "Brot %+.2f, Eintopf %+.2f" % [bread, stew])

	# ---- Stufen
	sky(4.5, 0.0, &"clear", 12.0)
	await frames(2)
	fr.update()
	var r_warm := await regen_rate(lane)
	await feel(-0.5)
	check("-0,5 Grad ist \"kalt\"", fr.stage == 2, "Stufe %d, gefuehlt %.2f" % [fr.stage, fr.felt])
	var r_cold := await regen_rate(lane)
	check("kalt: Ausdauer erholt sich halb so schnell", absf(r_cold / r_warm - 0.5) <= 0.03, "%.2f statt %.2f/s" % [r_cold, r_warm])
	await feel(0.5)
	var mild := await sprint_speed(lane)
	check("Grenze: bei +0,5 volles Tempo", fr.stage == 1 and absf(mild / warm - 1.0) <= 0.03, "Stufe %d, x%.3f" % [fr.stage, mild / warm])

	await stand(lane)
	w.vitals.restore()
	await feel(-4.5)
	var full: int = w.vitals.quarters
	Engine.time_scale = 6.0
	await game_s(65.0, func(): return false)   # laenger als die 60 s, in denen die Meldung nicht wiederkommt
	check("-4,5 Grad: in 65 s kein Schaden", fr.stage == 2 and w.vitals.quarters == full, "Stufe %d, Viertel %d von %d" % [fr.stage, w.vitals.quarters, full])
	Engine.time_scale = 1.0
	await feel(-5.5)
	await frames(3)   # flash() merkt sich den Text, das Label zeigt ihn erst im naechsten Bild
	var told := false
	for l in w.find_children("*", "Label", true, false):
		told = told or ((l as Label).is_visible_in_tree() and (l as Label).text.contains("Beissende Kaelte"))
	Engine.time_scale = 6.0
	var t1 := await game_s(60.0, func(): return w.vitals.quarters < full)
	check("-5,5 Grad \"beissend\": Meldung, erstes Viertel nach 40 s (+-2, T410: vorher 20 s)", fr.stage == 3 and told and absf(t1 - 40.0) <= 2.0 and w.vitals.quarters == full - 1, "%.1f s, Viertel %d, Meldung %s" % [t1, w.vitals.quarters, str(told)])
	var t2 := await game_s(60.0, func(): return w.vitals.quarters < full - 1)
	check("... das zweite nach weiteren 40 s (nichts waechst dazwischen nach)", absf(t2 - 40.0) <= 2.0 and w.vitals.quarters == full - 2, "%.1f s, Viertel %d" % [t2, w.vitals.quarters])
	Engine.time_scale = 1.0

	# ---- Kein Tod: 20 Minuten
	var fainted := [0]
	w.vitals.fainted.connect(func(): fainted[0] += 1)
	var lowest := 99
	for i in 12000:
		fr.advance(0.1)
		w.vitals.advance(0.1)
		lowest = mini(lowest, w.vitals.quarters)
	check("20 min beissend: nie unter 1/4 Herz, keine Ohnmacht", lowest == 1 and w.vitals.quarters == 1 and fainted[0] == 0, "Tiefststand %d Viertel, jetzt %d" % [lowest, w.vitals.quarters])
	sky(4.5, 0.0, &"clear", 12.0)
	await frames(2)
	fr.update()
	for i in 400:
		w.vitals.advance(0.1)
	check("Wieder warm: die Herzen wachsen nach", w.vitals.quarters > 1, "%d Viertel nach 40 s" % w.vitals.quarters)
	w.vitals.restore()

	# ---- Anzeige im Bild
	DirAccess.make_dir_recursive_absolute("res://docs/bilder/t401")
	w.satiety.left = 0.0
	await stand(lane)
	fr.set_process(false)   # waehrend der Bilder keine Treffer
	var inks := [Color(0.66, 0.91, 1.0), Color(0.33, 0.60, 1.0), Color(0.80, 0.42, 1.0)]   # hellblau, blau, violett
	for res in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(640, 480)]:
		root.size = res
		await feel(10.6)
		var none: int = (await badge())[0]
		await feel(9.0)
		var nine: int = (await badge())[0]
		var nine_text: String = w.ui.get_node("Frost").text
		check("HUD %dx%d: bei +10,6 Grad 0 Punkte, bei +9 steht die Zahl da" % [res.x, res.y], none == 0 and nine > 100 and nine_text == "9 °C", "%d / %d Punkte, '%s'" % [none, nine, nine_text])
		var r := badge_rect()
		# T405: Schriftgroesse an die Ressourcenzahlen angeglichen (24 -> 20 px). Die Pixelzahlen
		# sind mitgesenkt worden, damit sie weiter messen "die Zahl ist da und lesbar", nicht "die alte Schrift".
		var need := 70 if res.x >= 1024 else 15
		var info := []
		var ok := true
		for k in 3:
			var t: float = [3.0, -3.0, -7.0][k]
			await feel(t)
			var img: Image = (await badge())[1]
			var text: String = w.ui.get_node("Frost").text
			var counts := []
			for ink in inks:
				counts.append(ink_pixels(img, text_rect(), ink))
			ok = ok and text == "%d °C" % int(t) and absf(fr.felt - t) <= 0.3 and counts[k] >= need and counts[k] == counts.max()
			info.append("'%s' (gefuehlt %.2f) Schrift %d, hellblau/blau/violett %s" % [text, fr.felt, counts[k], str(counts)])
			root.disable_3d = false
			await feel(t)
			(await shot()).save_png("res://docs/bilder/t401/t401_%d_stufe%d.png" % [res.x, k + 1])
			root.disable_3d = true
		check("HUD %dx%d: Zahl = gefuehlt, Farbe je Stufe, Schrift >= %d Punkte" % [res.x, res.y, need], ok, "; ".join(info))
		var others := false
		for n in ["Hearts", "Satiety", "Stamina"]:
			others = others or r.grow(-2).intersects(Rect2i(root.get_final_transform() * (w.ui.get_node(n) as Control).get_global_rect()))
		check("HUD %dx%d: ganz im Fenster, ueberdeckt nichts" % [res.x, res.y], not others and Rect2i(Vector2i.ZERO, res).encloses(r.grow(-2)), "%s, ueberdeckt %s" % [str(r), str(others)])
		await feel(15.0)
		var thawed: int = (await badge())[0]
		check("HUD %dx%d: beim Auftauen verschwindet sie" % [res.x, res.y], thawed == 0, "%d Punkte" % thawed)
	root.size = Vector2i(1280, 720)

	# ---- Nass zeigt auch im Warmen
	p.set_physics_process(false)
	sky(4.5, 0.0, &"clear", 0.0)
	await frames(2)
	fr.update()
	var dry: int = (await badge())[0]
	p.in_water = true
	fr.update()
	var swim: int = (await badge())[0]
	var swim_text: String = w.ui.get_node("Frost").text
	var swim_felt: float = fr.felt
	p.in_water = false
	fr.update()
	var out: int = (await badge())[0]
	check("Sommer: trocken nichts, im Wasser (ueber +20 Grad) sichtbar, heraus wieder weg", dry == 0 and swim > 100 and swim_felt > 20.0 and swim_text == "%d °C" % roundi(swim_felt) and out == 0, "%d / %d ('%s') / %d Punkte" % [dry, swim, swim_text, out])
	sky(4.5, 0.0, &"rain", 0.0)
	await frames(2)
	fr.update()
	var rainy: int = (await badge())[0]
	check("Sommerregen: sichtbar, ohne Wirkung", rainy > 100 and fr.stage == 0 and p.cold_x == 1.0, "%d Punkte, %.1f Grad" % [rainy, fr.felt])
	p.set_physics_process(true)
	fr.set_process(true)

	# ---- Sommer und heisse Inseln
	var quiet := true
	var seen := []
	for island in [&"heimat", &"tropen", &"vulkan"]:
		w.weather.island_type = island
		sky(4.5, 1.0, &"clear", 0.0)   # kaeltester trockener Sommer: Nacht, Sturm
		await frames(2)
		fr.update()
		var b := await badge()
		quiet = quiet and fr.stage == 0 and b[0] == 0 and p.cold_x == 1.0 and p.stamina.cold_x == 1.0 and not w.vitals.no_regen
		seen.append("%s %.1f Grad, %d Punkte" % [island, fr.felt, b[0]])
	check("Sommer (Heimat, Tropen, Vulkan): keine Anzeige, keine Wirkung", quiet, ", ".join(seen))
	w.weather.island_type = &"heimat"

	# ---- Aufwand je Bild
	var many := []
	for i in 300:
		many.append(piece(1000 + i, &"floor", lane + Vector3(30.0 + (i % 20) * 4.0, 0, (i / 20) * 4.0)))
	var cost := []
	for sd in [4.5, 10.5]:
		pieces(many)
		sky(sd, 1.0)
		await frames(2)
		var u0 := Time.get_ticks_usec()
		for i in 6000:
			fr.advance(1.0 / 60.0)
		cost.append((Time.get_ticks_usec() - u0) / 6000.0)
		w.vitals.restore()
	check("Aufwand je Bild unter 167 us (1 % von 16,7 ms), auch Winter mit 300 Bauteilen", cost[0] < 167.0 and cost[1] < 167.0, "Sommer %.2f us, Winter %.2f us" % [cost[0], cost[1]])
	finish()
