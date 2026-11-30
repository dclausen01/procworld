extends SceneTree

## T230: Zeitraffer auf offener See. Welt "klein", Seed 1337, kopflos, echte Physik (60 Hz, 1 Schritt je Bild), Tasten X/W ueber Input.parse_input_event.
## (1) Faktor: Spielzeit (Tageszeit, 60-min-Tag) 60 s in 20 s +-1 s Bildzeit; Strecke mit W in denselben Bildern 3,00 +-0,05 x der Strecke bei 1x.
## (2) Kurs aufs Land: Abbruch <= 0,2 s nachdem Land naeher als 80 m ist - gemessen mit einem EIGENEN, feineren Raster (2 m, 90 Richtungen), nicht mit dem
##     der Umsetzung; danach Faktor 1,00 (Strecke je Bild), Hinweis, Anzeige nach 0,5 s noch da, nach 1,2 s weg.
## (3) Kreatur 35 m neben dem Boot: Abbruch <= 0,2 s. (4) Schaden: Abbruch. (5) Koop (Hub verbunden): X tut nichts, Faktor 1,00, Meldung.
## Gegenprobe Stand 2915: kein Zeitraffer (Faktor 1,00), X ohne Wirkung.
var fails := 0
var w: Node
var p: PlayerController
var msgs := []
const UID := 9230
const HPS := 24.0 / 3600.0   ## Tageslaenge 60 min

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key) -> void:
	key(k, true)
	key(k, false)
	_poll_msg()

var _last_msg := ""
func _poll_msg() -> void:
	if w == null or not is_instance_valid(w) or w.ui == null:
		return
	var m := str(w.ui._flash)
	if m != _last_msg:
		_last_msg = m
		if m != "":
			msgs.append(m)

func tl() -> Node:
	return w.get("time_lapse")

func factor() -> int:
	return int(tl().factor) if tl() != null else 1

func boat_pos() -> Vector2:
	var b: Dictionary = w.boats.by_uid(UID)
	return Vector2(b["pos"].x, b["pos"].z)

func board_at(q: Vector2, dir: Vector2) -> bool:
	if p.riding >= 0:
		p.riding = -1
	w.boats.remove(UID)
	w.boats.add(UID, Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y), 0.0)
	w.boats.sails[UID] = true
	p.position = Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y)
	p.yaw = atan2(-dir.x, -dir.y)   # W faehrt in Blickrichtung
	p.rotation.y = p.yaw
	return p.board_boat(UID)

func frames(n: int) -> void:
	for i in n:
		await physics_frame

static func coast_along(t: HeightField, c: Vector2, dir: Vector2) -> float:
	var r := 0.0
	var last := 0.0
	while r < 3000.0:
		var q := c + dir * r
		if t.height_at(q.x, q.y) > t.water_level:
			last = r
		r += 5.0
	return last

## Eigenes Raster der Pruefung: kleinster Abstand zu Land (Boden ueber dem Meeresspiegel) bis 120 m, 1 m / 360 Richtungen
## (ab 70 m 0,25 m; feiner als die Umsetzung: 8-m-Ringe), nachtraeglich fuer die aufgezeichnete Bahn gerechnet.
func land_dist(c: Vector2) -> float:
	var t: HeightField = w.terrain
	var best := INF
	for k in 360:
		var d := Vector2.from_angle(TAU * k / 360.0)
		var r := 0.0
		while r <= 120.0 and r < best:
			var q := c + d * r
			if t.height_at(q.x, q.y) > t.water_level:
				best = r
				break
			r += 1.0 if r < 70.0 else 0.25
	return best

func game_s() -> float:
	return w.time_of_day.total_hours() / HPS

func _initialize() -> void:
	ToolGuard.watch(self, 480.0)
	Engine.max_physics_steps_per_frame = 1
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	w.time_of_day.hours_per_second = HPS
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)
	physics_frame.connect(_poll_msg)   # Meldungen: GameUi.flash setzt _flash - jede Aenderung mitschreiben
	process_frame.connect(_poll_msg)
	var t: HeightField = w.terrain
	# offene See: 300 m vor der Kueste, Fahrt nach aussen (20 s x 27 m/s bleiben im Segment und weit vom Land)
	var dir := Vector2.RIGHT
	var cst := coast_along(t, Vector2.ZERO, dir)
	var start := dir * (cst + 300.0)
	print("INFO Kueste bei %.0f m, Start %s, Land %.0f m entfernt (Pruefraster)" % [cst, str(start), land_dist(start)])
	# ---------------- (1) 1x: 1200 Bilder W
	check("Boot auf offener See bestiegen", board_at(start, dir), "")
	key(KEY_W, true)
	await frames(2)
	var a0 := boat_pos()
	await frames(1200)
	var d1 := boat_pos().distance_to(a0)
	key(KEY_W, false)
	# 3x: W halten, dann X; bis 60 s Spielzeit vergangen sind
	board_at(start, dir)
	key(KEY_W, true)
	await frames(2)
	msgs.clear()
	_last_msg = ""
	w.ui._flash = ""
	tap(KEY_X)
	var f_on := factor()
	var g0 := game_s()
	var w0 := Time.get_ticks_usec()
	var b0 := boat_pos()
	var n3 := 0
	while game_s() - g0 < 60.0 and n3 < 4000:
		await physics_frame
		n3 += 1
	var wall := (Time.get_ticks_usec() - w0) / 1e6
	var d3 := boat_pos().distance_to(b0)
	key(KEY_W, false)
	var ratio := d3 / maxf(d1 * n3 / 1200.0, 1e-6)
	print("METRIC 1x: 1200 Bilder %.2f m; 3x (X, Faktor %d): 60 s Spielzeit nach %d Bildern = %.2f s Bildzeit (Uhr %.2f s), Strecke %.2f m -> Verhaeltnis %.3f; Meldungen %s" % [d1, f_on, n3, n3 / 60.0, wall, d3, ratio, str(msgs)])
	check("Faktor: 60 s Spielzeit in 20 s +-1 s Bildzeit", absf(n3 / 60.0 - 20.0) <= 1.0, "%.2f s" % (n3 / 60.0))
	check("Strecke bei 3x = 3,00 +-0,05 x der Strecke bei 1x (gleiche Eingabe W)", absf(ratio - 3.0) <= 0.05, "%.3f" % ratio)
	tap(KEY_X)   # aus
	await frames(5)
	# ---------------- (2) aufs Land zu
	var in_dir := -dir
	var s2 := dir * (cst + 160.0)
	board_at(s2, in_dir)
	key(KEY_W, true)
	await frames(2)
	msgs.clear()
	_last_msg = ""
	w.ui._flash = ""
	tap(KEY_X)
	var started2 := factor() == 3
	var f := 0
	var f_v := -1
	var f_a := -1
	var track := [boat_pos()]   # Bahn je Bild (Index = Bild)
	while f < 900 and f_a < 0:
		await physics_frame
		f += 1
		track.append(boat_pos())
		if factor() == 1:
			f_a = f
	# nachtraeglich fein vermessen: erstes Bild mit Land < 80 m (gesucht von hinten, ab dem Abbruch zurueck)
	var d_at_abort := land_dist(track[f_a]) if f_a >= 0 else INF
	var d_before := land_dist(track[f_a - 1]) if f_a >= 1 else INF
	if f_a >= 0:
		f_v = f_a + 1
		var k := f_a
		while k >= 0 and land_dist(track[k]) < 80.0:
			f_v = k
			k -= 1
	var c0 := boat_pos()
	await frames(30)
	var per := boat_pos().distance_to(c0) / 30.0
	var f_after := per / (Boats.SAIL_SPEED / 60.0)
	key(KEY_W, false)
	var lab_mid := false
	var lab_late := true
	var lab: Label = tl().label if tl() != null else null
	if lab != null:
		lab_mid = lab.visible   # 0,5 s nach dem Abbruch
		await frames(42)
		lab_late = lab.visible  # 1,2 s nach dem Abbruch
	var delay := maxf(f_a - f_v, 0) / 60.0 if f_a >= 0 else INF
	print("METRIC Land: Zeitraffer an %s; Faktor 1 in Bild %d, dort Land %.2f m (Bild davor %.2f m, Pruefraster 1 Grad, ab 70 m 0,25 m); Land < 80 m ab Bild %d -> Abbruch %.3f s danach; danach Faktor %.2f; Grund '%s'; Anzeige 0,5 s %s / 1,2 s %s; Meldungen %s" % [str(started2), f_a, d_at_abort, d_before, f_v, delay, f_after, str(tl().last_reason) if tl() != null else "-", str(lab_mid), str(lab_late), str(msgs)])
	check("Land naeher als 80 m: nach <= 0,2 s zurueck auf 1x (Pruefraster), Hinweis", started2 and f_a > 0 and delay <= 0.2 and msgs.any(func(m): return str(m).begins_with("Zeitraffer aus — Land")), "%.3f s" % delay)
	check("kein Abbruch zu frueh: beim Abbruch Land <= 80,5 m (ein Bild = 0,45 m), im Bild davor >= 79 m", d_before >= 79.0 and d_at_abort <= 80.5, "%.2f / %.2f m" % [d_before, d_at_abort])
	check("danach Faktor 1,00 (Strecke je Bild)", absf(f_after - 1.0) <= 0.02, "%.3f" % f_after)
	check("Anzeige '3× — offene See': 0,5 s nach dem Abbruch noch da, nach 1,2 s weg", lab_mid and not lab_late, "%s / %s" % [str(lab_mid), str(lab_late)])
	# ---------------- (3) Kreatur im 40-m-Kreis
	w.time_of_day.hour = 22.0
	await frames(30)
	board_at(start, dir)
	msgs.clear()
	_last_msg = ""
	w.ui._flash = ""
	tap(KEY_X)
	var started3 := factor() == 3
	await frames(30)
	var cs: Creatures = w.creatures
	var ci := -1
	for k in cs.list.size():
		if cs.list[k]["state"] != &"dead" and cs.list[k]["state"] != &"hidden":
			ci = k
			break
	var f3 := -1
	if ci >= 0:
		var bp := boat_pos()
		cs.list[ci]["pos"] = Vector3(bp.x + 35.0, w.terrain.water_level, bp.y)
		for i in 60:
			await physics_frame
			if factor() == 1:
				f3 = i + 1
				break
	print("METRIC Kreatur %d (%s) 35 m neben dem Boot: Zeitraffer an %s, aus nach %d Bild(ern) = %.3f s; Meldungen %s" % [ci, str(cs.list[ci]["state"]) if ci >= 0 else "-", str(started3), f3, f3 / 60.0, str(msgs)])
	check("Kreatur im 40-m-Kreis: Abbruch in <= 0,2 s", started3 and f3 >= 1 and f3 <= 12 and msgs.any(func(m): return str(m).begins_with("Zeitraffer aus — Kreatur")), "%d Bilder" % f3)
	if ci >= 0:
		cs.list[ci]["pos"] = cs.list[ci]["home"]
	w.time_of_day.hour = 11.0
	await frames(10)
	# ---------------- (4) Schaden
	board_at(start, dir)
	msgs.clear()
	_last_msg = ""
	w.ui._flash = ""
	tap(KEY_X)
	var started4 := factor() == 3
	await frames(10)
	w.vitals.invuln = 0.0
	w.vitals.damage(1)
	var f4 := -1
	for i in 30:
		await physics_frame
		if factor() == 1:
			f4 = i + 1
			break
	print("METRIC Schaden: Zeitraffer an %s, aus nach %d Bild(ern); Meldungen %s" % [str(started4), f4, str(msgs)])
	check("Schaden: Abbruch in <= 0,2 s", started4 and f4 >= 1 and f4 <= 12, "%d Bilder" % f4)
	# ---------------- (4b) eine Taste (Leertaste, im Boot ohne Wirkung) bricht ab
	board_at(start, dir)
	tap(KEY_X)
	var started5 := factor() == 3
	await frames(10)
	tap(KEY_SPACE)
	var f_key := factor()
	print("METRIC Taste: Zeitraffer an %s, nach Leertaste Faktor %d (gleiches Bild)" % [str(started5), f_key])
	check("Taste bricht ab (Leertaste: sofort 1x)", started5 and f_key == 1, "%d" % f_key)
	# ---------------- (5) Koop: Hub verbunden (Verbindung ohne Netz: online gesetzt, Senden landet in der Warteschlange)
	var hl := HubLink.new()
	hl.online = true
	var old_hub = w.hub
	w.hub = hl
	board_at(start, dir)
	key(KEY_W, true)
	await frames(2)
	msgs.clear()
	_last_msg = ""
	w.ui._flash = ""
	tap(KEY_X)
	var k0 := boat_pos()
	await frames(120)
	var fk := boat_pos().distance_to(k0) / (120.0 * Boats.SAIL_SPEED / 60.0)
	key(KEY_W, false)
	print("METRIC Koop: Faktor %d, Strecke je Bild = %.3f x 1x; Meldungen %s" % [factor(), fk, str(msgs)])
	check("Koop: X tut nichts, Faktor 1,00, Meldung 'Im Koop kein Zeitraffer'", factor() == 1 and absf(fk - 1.0) <= 0.02 and "Im Koop kein Zeitraffer" in msgs, "%.3f" % fk)
	w.hub = old_hub
	hl.free()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
