extends SceneTree

## T217: Maus im Flug und Auslegen am Hang - alles ueber den ECHTEN Weg: Tab und Klick auf "Auslegen" (InputEventMouseButton an der Knopfmitte),
## Esc/E/A ueber InputEventKey, Maus ueber InputEventMouseMotion/-Button (Input.parse_input_event), dazu echte Physikschritte (60 Hz, 1 Schritt je Bild).
## Die Plaetze sucht die Pruefung mit EIGENER Gelaenderechnung (nicht ueber Glider.can_start / place_carried), so laeuft sie unveraendert gegen den alten Stand.
## Faelle:
##  - Maus gefangen ohne Klick: Auslegen, dann Esc (Maus frei), dann E -> beim Start CAPTURED.
##  - Maus OHNE Taste 200 px/s 1 s nach links -> Richtungsaenderung wie A 1 s (+-5 %), Radius 40 m +-2; senkrecht -> Tempo bleibt 12 (T225).
##  - Rechte Maustaste halten, 1 s nach rechts -> Kamera >= 20 Grad, Flugrichtung 0,0 Grad; loslassen -> Kamera folgt wieder dem Flug.
##  - Auslegen am Steilhang 30..40 Grad -> 1 Figur, Start dort fliegt >= 2 s; im Wasser -> 0 Figuren + Meldung; flach -> E zeigt TOO_FLAT >= 2,5 s im HUD.
var fails := 0
var w: Node
var p: PlayerController
var g: Glider
var t: HeightField
var log := []

const RUN := 25.0
const HZ := 60.0
const FLAT_MSG := "Hang zu flach in Flugrichtung"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func h(x: float, z: float) -> float:
	return t.height_at(x, z)

static func fwd(yaw: float) -> Vector2:
	return Vector2(-sin(yaw), -cos(yaw))

func drop(a: Vector2, yaw: float, run := RUN) -> float:
	var e := a + fwd(yaw) * run
	return h(a.x, a.y) - h(e.x, e.y)

## Neigung (tan) wie beim Auslegen gemessen: Gradient ueber 1 m.
func slope(a: Vector2) -> float:
	return Vector2(h(a.x + 0.5, a.y) - h(a.x - 0.5, a.y), h(a.x, a.y + 0.5) - h(a.x, a.y - 0.5)).length()

func dry(a: Vector2) -> bool:
	if t.above_water_at(a.x, a.y) < 1.0:
		return false
	for d in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5), Vector2.ZERO]:
		if t.lake_id_at(a.x + d.x, a.y + d.y) >= 0:
			return false
	return true

## Erster Standort mit Blick, bei dem `ok.call(stand, a, yaw)` gilt (a = Platz des Drachen 1,5 m voraus).
func find(ok: Callable, from: Vector2) -> Dictionary:
	for r in range(0, 1200, 6):
		for k in 24:
			var s := from + Vector2.from_angle(TAU * k / 24.0) * r
			for j in 16:
				var yaw := TAU * j / 16.0
				var a := s + fwd(yaw) * Glider.PLACE_AHEAD
				if ok.call(s, a, yaw):
					return {"stand": s, "yaw": yaw, "a": a}
	return {}

func press_key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	press_key(code, true)
	press_key(code, false)

var _mask := 0
func mouse_button(idx: MouseButton, down: bool, at := Vector2(-1, -1)) -> void:
	var bit := 1 << (int(idx) - 1)
	_mask = (_mask | bit) if down else (_mask & ~bit)
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.pressed = down
	e.button_mask = _mask
	if at.x >= 0.0:
		e.position = at
		e.global_position = at
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func mouse_move(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	e.screen_relative = rel
	e.button_mask = _mask
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func ticks(n: int, px_per_tick := Vector2.ZERO) -> bool:
	var done := 0
	var last := Engine.get_physics_frames()
	var flew := true
	while done < n:
		if px_per_tick != Vector2.ZERO:
			mouse_move(px_per_tick)
		await physics_frame
		var f := Engine.get_physics_frames()
		done += f - last
		last = f
		flew = flew and p.gliding
	return flew

func cam_yaw() -> float:
	return p.camera.global_transform.basis.get_euler().y

## Auslegen ueber den echten Weg: Tab, Klick auf "Auslegen" an der Knopfmitte. Gibt die Zahl der liegenden Drachen danach zurueck.
func lay(spot: Dictionary) -> int:
	var s: Vector2 = spot["stand"]
	p.gliding = false
	p.place_at(s.x, s.y)
	p.yaw = spot["yaw"]
	p.rotation.y = p.yaw
	p.pitch = -0.35
	p.camera.rotation.x = p.pitch
	w.inventory.items[Glider.ITEM] = 1
	await frames(2)
	tap(KEY_TAB)
	await frames(4)
	var btn := w.ui._inv_box.find_child("LuggageBtn_glider", true, false) as Button
	if btn == null or not w.ui.panel_open:
		print("INFO Auslegen: Knopf %s, Panel offen %s" % [str(btn != null), str(w.ui.panel_open)])
		return -1
	var c := btn.get_global_rect().get_center()
	mouse_button(MOUSE_BUTTON_LEFT, true, c)
	mouse_button(MOUSE_BUTTON_LEFT, false, c)
	await frames(3)
	if w.ui.panel_open:
		tap(KEY_ESCAPE)
		await frames(2)
	return g._drops.size()

## E ueber die Eingabe (der Vermittler vergibt E im _process).
func press_e() -> void:
	await frames(3)
	tap(KEY_E)

func reset() -> void:
	p.gliding = false
	for d in g._drops:
		d.free()
	g._drops.clear()
	w.pois.glider_drops.clear()
	w.inventory.items[Glider.ITEM] = 0
	for b in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
		if _mask & (1 << (int(b) - 1)):
			mouse_button(b, false)
	for k in [KEY_A, KEY_D, KEY_W, KEY_S]:
		press_key(k, false)

## Start am Hochstart-Platz ueber den echten Weg und 0,7 s Flug (Startphase vorbei). Maus vorher per Esc frei.
func launch_high(high: Dictionary) -> bool:
	reset()
	await lay(high)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # T379: Esc oeffnet jetzt das Pause-Menue
	await frames(2)
	await press_e()
	return await ticks(42)

func _initialize() -> void:
	ToolGuard.watch(self, 1400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 5:
		await process_frame
	p = w.player
	g = w.glider
	t = w.terrain
	Engine.max_physics_steps_per_frame = 1
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)
	w.finds.visible = false
	for pn in w.ponies.list:
		pn["pos"] = Vector3(1e5, 0, 1e5)
	g.notice.connect(func(s): log.append(s))
	var sp: Vector2 = t.find_spawn()
	var pk := Vector2(t.peak.x, t.peak.z)

	# ---------------- Auslegen am Steilhang 30..40 Grad, bergab mit >= 6 m Gefaelle: muss liegen (1 Figur) und der Start fliegt >= 2 s
	var steep := find(func(s, a, yaw): return slope(a) >= tan(deg_to_rad(30.0)) and slope(a) <= tan(deg_to_rad(40.0)) and dry(a) and dry(s) and drop(a, yaw) >= 6.0 and drop(a, yaw, 60.0) >= 15.0, sp)
	check("Steilhang 30..40 Grad gefunden", not steep.is_empty(), str(steep))
	if not steep.is_empty():
		log.clear()
		var n := await lay(steep)
		var deg := rad_to_deg(atan(slope(steep["a"])))
		print("METRIC Steilhang %.1f Grad, Gefaelle %.2f m / 25 m: Figuren nach Auslegen %d, Gepaeck %d, Meldungen %s" % [deg, drop(steep["a"], steep["yaw"]), n, w.inventory.count(Glider.ITEM), str(log)])
		check("Auslegen am Steilhang (%.1f Grad): erlaubt, 1 Figur, Gepaeck leer" % deg, n == 1 and w.inventory.count(Glider.ITEM) == 0, "%d Figuren, %s" % [n, str(log)])
		if n == 1:
			log.clear()
			await press_e()
			var started := p.gliding
			var p0 := p.position
			var flew := started and await ticks(120)
			var dist := Vector2(p.position.x - p0.x, p.position.z - p0.z).length()
			print("METRIC Start am Steilhang: gestartet %s, 2 s durchgeflogen %s, Strecke %.2f m, Meldungen %s" % [str(started), str(flew), dist, str(log)])
			check("Start am Steilhang: fliegt >= 2 s (echte Physik), Strecke >= 20 m", started and flew and dist >= 20.0, "%.2f m, %s" % [dist, str(log)])
	reset()

	# ---------------- Auslegen ins Wasser: 0 Figuren, Meldung, Drache bleibt im Gepaeck
	var wet := find(func(s, a, yaw): return t.above_water_at(a.x, a.y) < -0.3 and t.above_water_at(s.x, s.y) > 0.3, sp)
	check("Ufer mit Wasser voraus gefunden", not wet.is_empty(), str(wet))
	if not wet.is_empty():
		log.clear()
		var nw := await lay(wet)
		print("METRIC Wasser: Figuren %d, Gepaeck %d, Meldungen %s" % [nw, w.inventory.count(Glider.ITEM), str(log)])
		check("Auslegen im Wasser: abgelehnt, 0 Figuren, 'Hier nicht auslegbar', Drache im Gepaeck", nw == 0 and "Hier nicht auslegbar" in log and w.inventory.count(Glider.ITEM) == 1, str(log))
	reset()

	# ---------------- Flach: E zeigt TOO_FLAT im HUD mindestens 2,5 s (Echtzeit, Summe der Bilddauern)
	var flat := find(func(s, a, yaw): return slope(a) < 0.1 and absf(drop(a, yaw)) < 1.0 and dry(a) and dry(s), sp)
	check("flache Stelle gefunden", not flat.is_empty(), str(flat))
	if not flat.is_empty():
		var nf := await lay(flat)
		log.clear()
		await press_e()
		var shown := 0.0
		var t0 := Time.get_ticks_msec()
		await process_frame
		while String(w.ui._status.text) == FLAT_MSG and shown < 6.0:
			var a0 := Time.get_ticks_msec()
			await process_frame
			shown = (Time.get_ticks_msec() - t0) / 1000.0
		print("METRIC flach: Figuren %d, gestartet %s, Meldungen %s, HUD zeigt '%s' %.2f s, danach '%s'" % [nf, str(p.gliding), str(log), FLAT_MSG, shown, w.ui._status.text])
		check("Start im Flachen: abgelehnt, HUD zeigt '%s' >= 2,5 s" % FLAT_MSG, not p.gliding and FLAT_MSG in log and shown >= 2.5, "%.2f s" % shown)
	reset()

	# ---------------- Hochstart fuer die Flugproben (>= 40 m Gefaelle auf 100 m)
	var high := find(func(s, a, yaw): return slope(a) < 0.4 and dry(a) and dry(s) and drop(a, yaw) >= 8.0 and drop(a, yaw, 100.0) >= 40.0 and drop(a, yaw, 60.0) >= 25.0, pk)
	check("Hochstart gefunden", not high.is_empty(), str(high))
	if high.is_empty():
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return

	# ---------------- Maus gefangen ohne Klick + Maus ohne Taste wie A
	var up_ok := await launch_high(high)
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	print("METRIC Start nach Esc ohne Klick: fliegt %s, Maus %s" % [str(p.gliding), ["sichtbar", "versteckt", "gefangen", "begrenzt", "begrenzt versteckt"][Input.mouse_mode]])
	check("Maus beim Start gefangen, ohne vorherigen Klick (nach Esc)", up_ok and captured, str(Input.mouse_mode))
	var h0 := p.glide_heading
	press_key(KEY_A, true)
	var fa := await ticks(60)
	press_key(KEY_A, false)
	var dA := absf(angle_difference(h0, p.glide_heading))
	var h1 := p.glide_heading
	var q := p.position
	var path := 0.0
	var fm := true
	for i in 60:
		mouse_move(Vector2(-200.0 / HZ, 0.0))
		await physics_frame
		fm = fm and p.gliding
		path += Vector2(p.position.x - q.x, p.position.z - q.z).length()
		q = p.position
	var dM := absf(angle_difference(h1, p.glide_heading))
	var radius := path / maxf(dM, 1e-6)
	var follow := rad_to_deg(absf(angle_difference(cam_yaw(), p.glide_heading)))
	print("METRIC Maus ohne Taste 200 px/s 1 s links: %.2f Grad gegen A 1 s %.2f Grad (Verhaeltnis %.4f), Radius %.2f m, Kamera zur Flugrichtung %.2f Grad, Flug lief durch %s" % [rad_to_deg(dM), rad_to_deg(dA), dM / maxf(dA, 1e-6), radius, follow, str(fa and fm)])
	check("Flug lief waehrend A- und Mausprobe durch", fa and fm, "")
	check("Maus ohne Taste 200 px/s 1 s: Richtungsaenderung wie A (+-5 %)", dA > 0.1 and absf(dM / dA - 1.0) <= 0.05, "%.2f / %.2f Grad" % [rad_to_deg(dM), rad_to_deg(dA)])
	check("Maus ohne Taste: Kurvenradius 40 m +-2", absf(radius - 40.0) <= 2.0, "%.2f m" % radius)

	# ---------------- T225: senkrecht neigt die Maus nur den Blick, das Tempo bleibt (vorher T217: runter -> 15, hoch -> 8)
	var v0 := p.glide_speed
	var fd := await ticks(90, Vector2(0.0, 200.0 / HZ))
	var v_dn := p.glide_speed
	up_ok = await launch_high(high)
	var fu := up_ok and await ticks(150, Vector2(0.0, -200.0 / HZ))
	var v_up := p.glide_speed
	print("METRIC Maus senkrecht (T225): Start %.2f m/s, 1,5 s runter -> %.2f m/s, 2,5 s hoch -> %.2f m/s, Flug lief durch %s/%s" % [v0, v_dn, v_up, str(fd), str(fu)])
	check("Maus senkrecht aendert das Tempo nicht (T225, 12 m/s +-0,05), Flug lief durch", fd and fu and absf(v_dn - PlayerController.GLIDE_SPEED) <= 0.05 and absf(v_up - PlayerController.GLIDE_SPEED) <= 0.05, "%.2f / %.2f m/s" % [v_dn, v_up])

	# ---------------- Freies Umschauen: rechte Maustaste halten
	up_ok = await launch_high(high)
	var hh := p.glide_heading
	var c0 := cam_yaw()
	mouse_button(MOUSE_BUTTON_RIGHT, true)
	var fl := up_ok and await ticks(60, Vector2(200.0 / HZ, 0.0))
	var look := rad_to_deg(absf(angle_difference(c0, cam_yaw())))
	var turn := rad_to_deg(absf(angle_difference(hh, p.glide_heading)))
	mouse_button(MOUSE_BUTTON_RIGHT, false)
	var fr := await ticks(30)
	var back := rad_to_deg(absf(angle_difference(cam_yaw(), p.glide_heading)))
	print("METRIC rechte Maustaste 1 s rechts: Kamera %.1f Grad, Flugrichtung %.4f Grad; 0,5 s nach Loslassen Kamera zur Flugrichtung %.2f Grad; Flug lief durch %s" % [look, turn, back, str(fl and fr)])
	check("Freies Umschauen (rechte Taste): Kamera >= 20 Grad, Flugrichtung 0,0 Grad, Flug lief durch", fl and fr and look >= 20.0 and turn < 0.05, "%.1f / %.4f Grad" % [look, turn])
	check("Nach Loslassen folgt die Kamera wieder dem Flug (< 1 Grad)", back < 1.0, "%.2f Grad" % back)
	reset()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
