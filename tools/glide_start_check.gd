extends SceneTree

## T212: Flugstart ueber den ECHTEN Weg - Drache auslegen (Gepaeck), E ueber Input.parse_input_event (der Vermittler vergibt E), dann echte
## Physikschritte (PlayerController._physics_process, 60 Hz). Gemessen werden Flugzeit (Physikschritte im Flug / 60), Strecke, Hoehe ueber Grund
## nach dem ersten Flugschritt, Meldungen mit Zeitpunkt.
## Die Startplaetze sucht die Pruefung mit EIGENER Gelaenderechnung (Gefaelle auf 25 m, Hoehe ueber der Umgebung), nicht ueber Glider.can_start -
## so laeuft sie unveraendert auch gegen den alten Stand (Gegenprobe rot).
## Faelle: Grenzfall Hang knapp ueber 4 m / 25 m (frei nur durch die Flugrichtung), Hang der alten Freigabe (>= 8 m ueber der Umgebung, dort war der
## Befund), derselbe Hang bergauf (abgelehnt) und bergab (fliegt), Flachland (abgelehnt), Klippe (> 6 m Gefaelle, Flug > 3 s).
## Maus: Steuerung ueber InputEventMouseButton/-Motion mit eingefangener Maus, gemessen als Richtungsaenderung der FLUGBAHN in Grad.
var fails := 0
var w: Node
var p: PlayerController
var g: Glider
var t: HeightField
var log := []   ## [Meldung, Physikschritt]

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

## Gefaelle (m) von a ueber `run` m in Richtung yaw - eigene Rechnung.
func drop(a: Vector2, yaw: float, run := RUN) -> float:
	var e := a + fwd(yaw) * run
	return h(a.x, a.y) - h(e.x, e.y)

## Hoehe ueber dem niedrigsten Punkt im Ring 30 m (24 Proben) - eigene Rechnung.
func over_ring(a: Vector2) -> float:
	var low := h(a.x, a.y)
	for k in 24:
		var q := a + Vector2.from_angle(TAU * k / 24.0) * 30.0
		low = minf(low, h(q.x, q.y))
	return h(a.x, a.y) - low

## Auslegbar: flach genug (<= 20 Grad), trocken, kein See in 5 m.
func layable(a: Vector2) -> bool:
	var gx := h(a.x + 0.5, a.y) - h(a.x - 0.5, a.y)
	var gz := h(a.x, a.y + 0.5) - h(a.x, a.y - 0.5)
	if Vector2(gx, gz).length() > tan(deg_to_rad(20.0)) or t.above_water_at(a.x, a.y) < 1.0:
		return false
	for d in [Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5), Vector2.ZERO]:
		if t.lake_id_at(a.x + d.x, a.y + d.y) >= 0:
			return false
	return true

## Erste Stelle (Spieler-Standort, Blick) im Umkreis, an der der Drache 1,5 m voraus liegt und `ok.call(a, yaw)` gilt.
func find(ok: Callable, from: Vector2) -> Dictionary:
	for r in range(0, 900, 6):
		for k in 24:
			var s := from + Vector2.from_angle(TAU * k / 24.0) * r
			for j in 8:
				var yaw := TAU * j / 8.0
				var a := s + fwd(yaw) * Glider.PLACE_AHEAD
				if layable(a) and layable(s) and ok.call(a, yaw):
					return {"stand": s, "yaw": yaw, "a": a}
	return {}

func press_key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func mouse_button(down: bool, idx := MOUSE_BUTTON_LEFT) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.pressed = down
	e.button_mask = (1 << (int(idx) - 1)) if down else 0
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func mouse_move(rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.relative = rel
	e.button_mask = (MOUSE_BUTTON_MASK_LEFT if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) else 0) | (MOUSE_BUTTON_MASK_RIGHT if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) else 0)
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## Auslegen, Blick auf den Drachen, E ueber die Eingabe; dann bis `secs` echte Physikschritte. Gibt Messwerte zurueck.
func launch(spot: Dictionary, secs: float, label: String) -> Dictionary:
	var s: Vector2 = spot["stand"]
	p.gliding = false
	p.place_at(s.x, s.y)
	p.yaw = spot["yaw"]
	p.rotation.y = p.yaw
	p.pitch = -0.35
	p.camera.rotation.x = p.pitch
	w.inventory.items[Glider.ITEM] = 1
	var laid := g.place_carried()
	var n_drops := g._drops.size()
	for i in 3:
		await process_frame   # der Vermittler loest im _process auf
	log.clear()
	var f0 := Engine.get_physics_frames()
	press_key(KEY_E, true)
	press_key(KEY_E, false)
	var started := p.gliding
	var start := p.position
	var ground0 := h(start.x, start.z)
	var lift0 := start.y - ground0
	var first_h := INF
	var ticks := 0
	var last_f := Engine.get_physics_frames()
	while started and p.gliding and ticks < int(secs * HZ):
		await physics_frame
		var f := Engine.get_physics_frames()
		ticks += f - last_f
		last_f = f
		if first_h == INF and p.position != start:
			first_h = p.position.y - h(p.position.x, p.position.z)
	# Flugzeit: Physikschritte, bis der Flug endete (oder die Messzeit um war)
	var t_fly := float(ticks) / HZ if started else 0.0
	var dist := Vector2(p.position.x - start.x, p.position.z - start.z).length() if started else 0.0
	var landed_early := false
	for m in log:
		if String(m[0]).begins_with("Gelandet") or String(m[0]).begins_with("Absturz") or String(m[0]).begins_with("Auf dem Wasser"):
			if float(int(m[1]) - f0) / HZ < 0.6:
				landed_early = true
	var msgs := log.map(func(m): return m[0])
	print("METRIC %s: Stand %s Blick %.0f Grad, Gefaelle %.2f m / 25 m, ueber Umgebung %.2f m | ausgelegt %s, gestartet %s | Starthoehe %.2f m, nach 1. Flugschritt %.3f m | Flugzeit %.3f s, Strecke %.2f m, fliegt noch %s | Meldungen %s" % [
		label, str(s.snapped(Vector2.ONE)), rad_to_deg(float(spot["yaw"])), drop(spot["a"], spot["yaw"]), over_ring(spot["a"]), str(laid), str(started),
		lift0 if started else 0.0, first_h if first_h != INF else 0.0, t_fly, dist, str(p.gliding), str(msgs)])
	return {"laid": laid, "started": started, "t": t_fly, "m": dist, "lift0": lift0, "first_h": first_h, "early": landed_early, "msgs": msgs, "drops_before": n_drops, "drops_after": g._drops.size(), "flying": p.gliding}

## Flug beenden und Drachen wegraeumen (zwischen den Faellen).
func reset() -> void:
	p.gliding = false
	for d in g._drops:
		d.free()
	g._drops.clear()
	w.pois.glider_drops.clear()
	w.inventory.items[Glider.ITEM] = 0
	if Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		mouse_button(false)
	for k in [KEY_A, KEY_D, KEY_W, KEY_S]:
		press_key(k, false)

## Richtung der Flugbahn (rad) aus zwei Positionen.
static func track(a: Vector3, b: Vector3) -> float:
	return atan2(b.x - a.x, b.z - a.z)

## secs echte Physikschritte; je Schritt optional Mausbewegung (px je Schritt). Gibt die Richtungsaenderung der FLUGBAHN in Grad
## (letzte 0,1 s gegen die erste 0,1 s vor der Eingabe).
func steer(secs: float, mouse_px_per_tick: Vector2, key: Key = KEY_NONE) -> float:
	var hist: Array[Vector3] = []
	for i in 6:   # Bahn vor der Eingabe
		await physics_frame
		hist.append(p.position)
	var dir0 := track(hist[0], hist[5])
	if key != KEY_NONE:
		press_key(key, true)
	var ticks := 0
	var last := Engine.get_physics_frames()
	while ticks < int(secs * HZ) and p.gliding:
		if mouse_px_per_tick != Vector2.ZERO:
			mouse_move(mouse_px_per_tick)
		await physics_frame
		var f := Engine.get_physics_frames()
		ticks += f - last
		last = f
	if key != KEY_NONE:
		press_key(key, false)
	hist.clear()
	for i in 6:   # Bahn nach der Eingabe (geradeaus)
		await physics_frame
		hist.append(p.position)
	return rad_to_deg(absf(angle_difference(dir0, track(hist[0], hist[5]))))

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
	Engine.max_physics_steps_per_frame = 1   # je Bild genau ein Physikschritt: Eingabe je Schritt, Zeit = Schritte / 60
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)
	w.finds.visible = false
	for pn in w.ponies.list:
		pn["pos"] = Vector3(1e5, 0, 1e5)
	g.notice.connect(func(s): log.append([s, Engine.get_physics_frames()]))
	var sp: Vector2 = t.find_spawn()
	var pk := Vector2(t.peak.x, t.peak.z)

	# ---------------- Grenzfall: Hang knapp ueber 4 m auf 25 m, nicht erhoeht (< 6 m ueber der Umgebung) - frei nur durch die Flugrichtung
	var edge := find(func(a, yaw): return drop(a, yaw) >= 4.2 and drop(a, yaw) <= 5.0 and over_ring(a) < 6.0 and drop(a, yaw, 12.5) >= 1.5, sp)
	check("Grenzfall-Hang gefunden", not edge.is_empty(), str(edge))
	if not edge.is_empty():
		var r := await launch(edge, 2.0, "Grenzfall-Hang 4-5 m / 25 m")
		check("Grenzfall-Hang: Start gelingt (Drache war ausgelegt)", r["laid"] and r["started"], str(r["msgs"]))
		check("Grenzfall-Hang: Starthoehe 1,5 m +-0,1 ueber dem Gelaende (nach dem 1. Flugschritt)", absf(float(r["first_h"]) - 1.5) <= 0.1, "%.3f m" % float(r["first_h"]))
		check("Grenzfall-Hang: Flugzeit >= 1,5 s", r["t"] >= 1.5, "%.3f s" % r["t"])
		check("Grenzfall-Hang: Strecke >= 10 m", r["m"] >= 10.0, "%.2f m" % r["m"])
		check("Grenzfall-Hang: keine Landemeldung in den ersten 0,6 s", not r["early"], str(r["msgs"]))
		reset()

	# ---------------- Hang der alten Freigabe (>= 8 m ueber der Umgebung, sanft): hier landete der alte Stand nach 0,017 s / 0,20 m
	var hill := find(func(a, yaw): return over_ring(a) >= 8.0 and drop(a, yaw) >= 4.0 and drop(a, yaw, 5.0) < 2.0, Vector2(110.0, 175.0))
	check("Hang der alten Freigabe gefunden", not hill.is_empty(), str(hill))
	if not hill.is_empty():
		var r2 := await launch(hill, 2.0, "Hang alte Freigabe")
		check("Hang (alte Freigabe): Flugzeit >= 1,5 s, Strecke >= 10 m, keine Landung in 0,6 s", r2["started"] and r2["t"] >= 1.5 and r2["m"] >= 10.0 and not r2["early"], "%.3f s / %.2f m" % [r2["t"], r2["m"]])
		check("Hang (alte Freigabe): Starthoehe 1,5 m +-0,1", absf(float(r2["first_h"]) - 1.5) <= 0.1, "%.3f m" % float(r2["first_h"]))
		reset()

	# ---------------- Grenzfall Kuppe (Befund 29.11.): acht Blickrichtungen am SELBEN Punkt (110, 175), 23 m ueber der Umgebung. Vorher waren alle
	# acht frei und 4 davon lagen nach 0,617 s wieder am Boden (bergauf). Erwartung aus der EIGENEN Gefaellerechnung: >= 4 m -> startet und fliegt
	# >= 2 s; sonst Ablehnung "Hang zu flach in Flugrichtung", 0 s. Beide Klassen muessen vorkommen, sonst ist der Fall aussagelos.
	var kuppe := Vector2(110.0, 175.0)
	var n_fly := 0
	var n_rej := 0
	var bad := []
	for k in 8:
		var yaw_k := TAU * k / 8.0
		var a_k := kuppe + fwd(yaw_k) * Glider.PLACE_AHEAD
		var d_k := drop(a_k, yaw_k)
		var rk := await launch({"stand": kuppe, "yaw": yaw_k, "a": a_k}, 2.0, "Kuppe %d Grad" % (k * 45))
		var ok_k := false
		if not rk["laid"]:
			ok_k = false
		elif d_k >= 4.0:
			n_fly += 1
			ok_k = rk["started"] and rk["t"] >= 2.0 - 1e-6 and not rk["early"] and rk["m"] <= 15.0 * rk["t"] + 1.0
		else:
			n_rej += 1
			ok_k = not rk["started"] and rk["t"] == 0.0 and rk["m"] == 0.0 and "Hang zu flach in Flugrichtung" in rk["msgs"] and rk["drops_after"] == rk["drops_before"]
		if not ok_k:
			bad.append("%d Grad (Gefaelle %.2f m, gestartet %s, %.3f s, %.2f m)" % [k * 45, d_k, str(rk["started"]), rk["t"], rk["m"]])
		reset()
	print("METRIC Kuppe (110, 175), %.2f m ueber der Umgebung: %d Richtungen mit >= 4 m Gefaelle fliegen, %d abgelehnt, abweichend %s" % [over_ring(kuppe), n_fly, n_rej, str(bad)])
	check("Kuppe, 8 Richtungen am selben Punkt: genau die mit >= 4 m Gefaelle starten und fliegen >= 2 s, alle anderen 'Hang zu flach in Flugrichtung' (beide Faelle vorhanden)", bad.is_empty() and n_fly > 0 and n_rej > 0, "%d fliegen / %d abgelehnt, abweichend %s" % [n_fly, n_rej, str(bad)])

	# ---------------- Derselbe Hang: bergauf abgelehnt, bergab fliegt (die Richtung entscheidet, nicht die Stelle)
	var two := find(func(a, yaw): return over_ring(a) < 6.0 and drop(a, yaw) <= -4.0 and drop(a, yaw + PI) >= 4.5, sp)
	check("Hang fuer bergauf/bergab gefunden", not two.is_empty(), str(two))
	if not two.is_empty():
		var up := await launch(two, 2.0, "Hang bergauf")
		check("bergauf: Ablehnung 'Hang zu flach in Flugrichtung', 0 s, 0 m, Drache bleibt liegen", not up["started"] and up["t"] == 0.0 and up["m"] == 0.0 and "Hang zu flach in Flugrichtung" in up["msgs"] and up["drops_after"] == up["drops_before"], str(up["msgs"]))
		reset()
		# umdrehen: Standort so, dass der Drache an derselben Stelle liegt, Blick bergab
		var yaw_dn := wrapf(float(two["yaw"]) + PI, 0.0, TAU)
		var a2: Vector2 = two["a"]
		var down := {"stand": a2 - fwd(yaw_dn) * Glider.PLACE_AHEAD, "yaw": yaw_dn, "a": a2}
		if layable(down["stand"]):
			var dn := await launch(down, 2.0, "derselbe Hang bergab")
			check("bergab (gleiche Stelle): Flugzeit >= 1,5 s, Strecke >= 10 m", dn["started"] and dn["t"] >= 1.5 and dn["m"] >= 10.0 and not dn["early"], "%.3f s / %.2f m" % [dn["t"], dn["m"]])
			reset()
		else:
			check("bergab: Standort auslegbar", false, str(down))

	# ---------------- Gegenprobe flach
	var flat := find(func(a, yaw): return over_ring(a) < 2.5 and absf(drop(a, yaw)) < 1.5, sp)
	check("flache Stelle gefunden", not flat.is_empty(), str(flat))
	if not flat.is_empty():
		var f := await launch(flat, 2.0, "Flachland")
		check("Gegenprobe flach: 'Hang zu flach in Flugrichtung', 0 s Flug, 0 m, Drache bleibt liegen", not f["started"] and f["t"] == 0.0 and f["m"] == 0.0 and "Hang zu flach in Flugrichtung" in f["msgs"] and f["drops_after"] == 1, str(f["msgs"]))
		reset()

	# ---------------- Gegenprobe Klippe: > 6 m Gefaelle auf den ersten 10 m, Flug bleibt ueber 3 s
	var cliff := find(func(a, yaw): return drop(a, yaw, 10.0) > 6.0 and drop(a, yaw) > 10.0, pk)
	check("Klippe gefunden", not cliff.is_empty(), str(cliff))
	var cl := {}
	if not cliff.is_empty():
		cl = await launch(cliff, 3.5, "Klippe")
		check("Klippe: Flug bleibt ueber 3 s", cl["started"] and cl["t"] > 3.0 and not cl["early"], "%.3f s / %.2f m, fliegt noch %s" % [cl["t"], cl["m"], str(cl["flying"])])

	reset()
	# ---------------- Maus ueber den echten Weg: eigener Start (Auslegen, E) an einem Hang mit >= 40 m Gefaelle auf 100 m - die Probe braucht ~7 s Flug
	var high := find(func(a, yaw): return drop(a, yaw) >= 8.0 and drop(a, yaw, 100.0) >= 40.0 and drop(a, yaw, 60.0) >= 25.0, pk)
	check("Startplatz fuer die Mausprobe gefunden", not high.is_empty(), str(high))
	if not high.is_empty():
		await launch(high, 0.7, "Start fuer die Mausprobe")   # nach der Startphase weiter im Flug
	if p.gliding:
		var straight := await steer(1.0, Vector2.ZERO)
		var a_deg := await steer(1.0, Vector2.ZERO, KEY_A)
		mouse_button(true)   # Klick faengt die Maus ein (PlayerController._unhandled_input)
		mouse_button(false)
		var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
		var yaw0 := p.yaw
		mouse_button(true, MOUSE_BUTTON_RIGHT)   # T217: rechte Taste gehalten = freies Umschauen (vorher: eingefangen ohne Taste)
		var free_deg := await steer(1.0, Vector2(-100.0 / HZ, 0.0))
		var look_deg := rad_to_deg(absf(angle_difference(yaw0, p.yaw)))
		mouse_button(false, MOUSE_BUTTON_RIGHT)
		mouse_button(true)
		var m_deg := await steer(1.5, Vector2(-100.0 / HZ, 0.0))
		mouse_button(false)
		var still := p.gliding
		print("METRIC Maus: Flug lief durch die ganze Probe %s;" % str(still))
		check("Mausprobe: Flug lief waehrend der ganzen Probe (sonst sind die Winkel aussagelos)", still, "")
		print("METRIC Maus: Bahn geradeaus %.2f Grad; A 1 s %.2f Grad; Maus 100 px/s 1,5 s mit Taste %.2f Grad (Verhaeltnis zu A %.3f, erwartet 0,75); rechte Taste (schauen) %.2f Grad; Blick dabei %.1f Grad; Maus eingefangen %s" % [straight, a_deg, m_deg, m_deg / maxf(a_deg, 1e-6), free_deg, look_deg, str(captured)])
		check("Maus: Klick faengt die Maus ein", captured, "")
		check("Rechte Maustaste (Umschauen): Blick dreht (> 5 Grad), Flugbahn nicht (< 0,5 Grad); geradeaus < 0,5 Grad", look_deg > 5.0 and free_deg < 0.5 and straight < 0.5, "Blick %.1f, Bahn %.2f / %.2f Grad" % [look_deg, free_deg, straight])
		check("A 1 s: Bahn dreht 15..20 Grad (40 m Radius bei 12 m/s)", a_deg >= 15.0 and a_deg <= 20.0, "%.2f Grad" % a_deg)
		check("Maus mit Taste 100 px/s 1,5 s: Bahn dreht 0,75 x so weit wie A 1 s (+-10 %)", absf(m_deg / maxf(a_deg, 1e-6) - 0.75) <= 0.075, "%.2f Grad" % m_deg)
	else:
		check("Maus: Flug fuer die Mausprobe vorhanden", false, "")
	reset()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
