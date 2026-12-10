extends SceneTree

## T225: Im Flug ohne Taste lenkt die Maus waagerecht (T217) und neigt senkrecht den Blick (pitch); rechte Taste = reines Schauen; am Boden unveraendert.
## Echter Weg wie tools/glide_mouse_check.gd: Auslegen per Tab und Klick, Start per E, Maus ueber InputEventMouseMotion/-Button (Input.parse_input_event),
## echte Physikschritte (60 Hz, 1 Schritt je Bild). Gegenprobe: im Stand vor T225 (Build 2915) bleibt pitch im Flug bei 0,00 Grad.
## Faelle:
##  - Flug ohne Taste, 200 px hoch in 1 s: pitch >= 10 Grad, Flugrichtung und Blick-yaw <= 1 Grad, seitlich 0,00 m, Tempo unveraendert.
##  - Flug ohne Taste, 400 px waagerecht in 1 s: Kurs 17,19 Grad +-5 % (T217), pitch <= 1 Grad.
##  - Grenzfall: beides zugleich (400 px waagerecht + 200 px hoch): Kurs wie allein, pitch wie allein (keine Achse stiehlt der anderen).
##  - Rechte Taste: 200 px senkrecht -> pitch >= 10 Grad, Kurs 0; 200 px waagerecht -> Kamera >= 20 Grad, Flugrichtung 0,0 Grad.
##  - Am Boden 200 px senkrecht -> pitch >= 10 Grad; Landung: pitch vor/nach dem Aufsetzen gleich (< 0,1 Grad).
var fails := 0
var w: Node
var p: PlayerController
var g: Glider
var t: HeightField
var log := []

const RUN := 25.0
const HZ := 60.0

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


static func deg(a: float) -> float:
	return rad_to_deg(absf(a))

## seitlicher Versatz (m) von der Linie durch p0 in Richtung heading0
static func lateral(p0: Vector3, heading0: float, p1: Vector3) -> float:
	var f := fwd(heading0)
	var d := Vector2(p1.x - p0.x, p1.z - p0.z)
	return absf(f.x * d.y - f.y * d.x)

## 1 s (60 Schritte) Maus mit `per_s` px/s; gibt {pitch, heading, yaw, cam, lat, speed, flew} als Aenderungen zurueck.
func probe(per_s: Vector2, right := false) -> Dictionary:
	var pi0 := p.pitch
	var h0 := p.glide_heading
	var y0 := p.yaw
	var c0 := cam_yaw()
	var q0 := p.position
	var v0 := p.glide_speed
	if right:
		mouse_button(MOUSE_BUTTON_RIGHT, true)
	var flew := await ticks(60, per_s / HZ)
	var r := {"pitch": deg(p.pitch - pi0), "heading": deg(angle_difference(h0, p.glide_heading)), "yaw": deg(angle_difference(y0, p.yaw)),
		"cam": deg(angle_difference(c0, cam_yaw())), "lat": lateral(q0, h0, p.position), "speed": absf(p.glide_speed - v0), "flew": flew}
	if right:
		mouse_button(MOUSE_BUTTON_RIGHT, false)
		await ticks(2)
	return r

func fmt(r: Dictionary) -> String:
	return "pitch %.2f Grad, Flugrichtung %.2f Grad, Blick-yaw %.2f Grad, Kamera %.2f Grad, seitlich %.3f m, Tempo %.3f m/s, Flug lief durch %s" % [
		r["pitch"], r["heading"], r["yaw"], r["cam"], r["lat"], r["speed"], str(r["flew"])]

func _initialize() -> void:
	ToolGuard.watch(self, 1100.0)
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
	var sp: Vector2 = t.find_spawn()
	var pk := Vector2(t.peak.x, t.peak.z)
	print("INFO Kamera-fov %.1f, MOUSE_SENS %.4f" % [p.camera.fov, PlayerController.MOUSE_SENS])

	# ---------------- Am Boden (Regression): 200 px senkrecht -> pitch >= 10 Grad
	var flat := find(func(s, a, yaw): return slope(s) < 0.1 and dry(s), sp)
	p.gliding = false
	p.place_at(flat["stand"].x, flat["stand"].y)
	p.pitch = 0.0
	p.camera.rotation.x = 0.0
	await frames(2)
	mouse_button(MOUSE_BUTTON_LEFT, true)   # Maus fangen wie im Spiel (Klick)
	mouse_button(MOUSE_BUTTON_LEFT, false)
	await frames(2)
	var gp0 := p.pitch
	var gy0 := p.yaw
	await ticks(60, Vector2(0.0, -200.0 / HZ))
	print("METRIC Boden 200 px hoch: pitch %.2f Grad, yaw %.2f Grad" % [deg(p.pitch - gp0), deg(angle_difference(gy0, p.yaw))])
	check("Am Boden 200 px senkrecht: pitch >= 10 Grad, yaw unveraendert", deg(p.pitch - gp0) >= 10.0 and deg(angle_difference(gy0, p.yaw)) < 0.01, "%.2f Grad" % deg(p.pitch - gp0))
	reset()

	var high := find(func(s, a, yaw): return slope(a) < 0.4 and dry(a) and dry(s) and drop(a, yaw) >= 8.0 and drop(a, yaw, 100.0) >= 40.0 and drop(a, yaw, 60.0) >= 25.0, pk)
	check("Hochstart gefunden", not high.is_empty(), str(high))
	if high.is_empty():
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return

	# ---------------- Alle Flugproben in EINEM Flug (je 1 s; llvmpipe: 1 Schritt je Bild ist teuer). Vor jeder Probe Blick auf -0,2 rad (Aufbau, nicht die Probe).
	var ok := await launch_high(high)
	p.pitch = -0.2
	var up := await probe(Vector2(0.0, -200.0))
	print("METRIC Flug ohne Taste 200 px hoch: ", fmt(up))
	check("Flug ohne Taste 200 px hoch: pitch >= 10 Grad", ok and up["flew"] and up["pitch"] >= 10.0, "%.2f Grad" % up["pitch"])
	check("Flug ohne Taste 200 px hoch: Flugrichtung und Blick-yaw <= 1 Grad, seitlich 0,00 m, Tempo gleich", up["heading"] <= 1.0 and up["yaw"] <= 1.0 and up["lat"] < 0.005 and up["speed"] < 0.01,
		"%.2f / %.2f Grad, %.3f m, %.3f m/s" % [up["heading"], up["yaw"], up["lat"], up["speed"]])

	p.pitch = -0.2
	var side := await probe(Vector2(-400.0, 0.0))
	print("METRIC Flug ohne Taste 400 px waagerecht: ", fmt(side))
	check("Flug ohne Taste 400 px waagerecht: Kurs 17,19 Grad +-5 % (T217), pitch <= 1 Grad", side["flew"] and absf(side["heading"] / 17.19 - 1.0) <= 0.05 and side["pitch"] <= 1.0,
		"%.2f Grad, pitch %.2f Grad" % [side["heading"], side["pitch"]])
	check("Blick folgt dem Kurs (Blick-yaw = Flugrichtung, T217)", absf(side["yaw"] - side["heading"]) < 0.01, "%.2f / %.2f Grad" % [side["yaw"], side["heading"]])

	p.pitch = -0.2
	var both := await probe(Vector2(-400.0, -200.0))
	print("METRIC Flug ohne Taste 400 px waagerecht + 200 px hoch zugleich: ", fmt(both))
	check("Beides zugleich: Kurs wie allein (+-1 %) und pitch wie allein (+-1 %)", both["flew"] and absf(both["heading"] / maxf(side["heading"], 1e-6) - 1.0) <= 0.01 and absf(both["pitch"] / maxf(up["pitch"], 1e-6) - 1.0) <= 0.01,
		"Kurs %.2f / %.2f Grad, pitch %.2f / %.2f Grad" % [both["heading"], side["heading"], both["pitch"], up["pitch"]])

	p.pitch = -0.2
	var rv := await probe(Vector2(0.0, -200.0), true)
	var rh := await probe(Vector2(200.0, 0.0), true)
	print("METRIC rechte Taste 200 px senkrecht: ", fmt(rv))
	print("METRIC rechte Taste 200 px waagerecht: ", fmt(rh))
	check("Rechte Taste 200 px senkrecht: pitch >= 10 Grad, Kurs 0", rv["flew"] and rv["pitch"] >= 10.0 and rv["heading"] < 0.01, "%.2f Grad, Kurs %.4f Grad" % [rv["pitch"], rv["heading"]])
	check("Rechte Taste 200 px waagerecht: Kamera >= 20 Grad, Flugrichtung 0,0 Grad", rh["flew"] and rh["cam"] >= 20.0 and rh["heading"] < 0.05, "%.1f / %.4f Grad" % [rh["cam"], rh["heading"]])

	# ---------------- Landung: Blickneigung bleibt (kein Sprung beim Aufsetzen)
	reset()
	var short := find(func(s, a, yaw): return slope(a) < 0.4 and dry(a) and dry(s) and drop(a, yaw) >= 6.0 and h(a.x, a.y) - h((a + fwd(yaw) * 45.0).x, (a + fwd(yaw) * 45.0).y) <= 2.0 and dry(a + fwd(yaw) * 45.0) and slope(a + fwd(yaw) * 45.0) < 0.3, sp)
	check("Kurzflug-Platz (Landung binnen Sekunden) gefunden", not short.is_empty(), str(short))
	if not short.is_empty():
		await lay(short)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # T379: Esc oeffnet jetzt das Pause-Menue
		await frames(2)
		await press_e()
		var started := p.gliding
		await ticks(30, Vector2(0.0, 150.0 / HZ))   # Blick nach unten neigen
		var before := p.pitch
		var n := 0
		while p.gliding and n < 480:
			await ticks(1)
			before = p.pitch
			n += 1
		var landed := started and not p.gliding
		await ticks(30)
		var jump := deg(p.pitch - before)
		print("METRIC Landung nach %.2f s: pitch vor %.2f Grad, 0,5 s nach dem Aufsetzen %.2f Grad (Sprung %.3f Grad), Kamera %.2f Grad" % [(n + 30) / HZ, rad_to_deg(before), rad_to_deg(p.pitch), jump, rad_to_deg(p.camera.rotation.x)])
		check("Landung: Blickneigung bleibt (< 0,1 Grad), Kamera zeigt sie", landed and jump < 0.1 and absf(p.camera.rotation.x - p.pitch) < 1e-4 and absf(before) > 0.05, "%.3f Grad, gelandet %s" % [jump, str(landed)])
	reset()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
