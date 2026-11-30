extends SceneTree

## T229: Boot-Autopilot. Welt "klein", Seed 1337, kopflos. Tasten T, A, W ueber Input.parse_input_event; der Bootsschritt liest sie selbst
## (PlayerController.step mit read_move wie _physics_process, 60 Hz). Aufruf ueber tools/boat_autopilot_check.sh.
## (1) Segelboot 1,5 km vor der Heimatkueste, T: Kursabweichung zur Ideallinie <= 3 Grad ueber 60 s, Ankunft <= 15 m am Zielpunkt, Autopilot aus,
##     Boot steht (<= 0,2 m in 2 s). (2) A waehrend der Fahrt: aus in <= 0,1 s, Kurs folgt der Hand; W ebenso.
## (3) Archipel 2 / 0 (nicht betreten, Heimat ausser Reichweite): T -> 0 Zielfahrten, "Kein Ziel - noch keine Insel besucht".
##     Grenzfall: dort an Land gehen (Welt merkt "betreten"), wieder ins Boot, T -> Zielfahrt zum Archipel 2 / 0.
## (4) Spielstand: "betreten" false/true/fehlend (alter Stand) wird richtig gelesen.
## Gegenprobe Stand 2915: T tut nichts (0 Zielfahrten, Boot bleibt stehen).
var fails := 0
var w: Node
var p: PlayerController
var msgs := []
const UID := 9229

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

func runs() -> int:
	var v = w.boats.get("auto_runs")
	return int(v) if v != null else 0

func active() -> bool:
	var v = w.boats.get("auto")
	return v != null and not (v as Dictionary).is_empty()

func boat_pos() -> Vector2:
	var b: Dictionary = w.boats.by_uid(UID)
	return Vector2(b["pos"].x, b["pos"].z)

var _n := 0
## Ein Spielschritt (1/60 s) ueber den echten Bootsweg; alle 30 Schritte ein Bild (Welt, Segmente, Meldungen laufen weiter).
func phys(n: int) -> void:
	for i in n:
		p.step(1.0 / 60.0, p.read_move(), false, false)
		_n += 1
		if _n % 30 == 0:
			await process_frame

## Segelboot an die lokale Stelle q setzen und einsteigen.
func board_at(q: Vector2) -> bool:
	if p.riding >= 0:
		p.riding = -1
	w.boats.remove(UID)
	w.boats.add(UID, Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y), 0.0)
	w.boats.sails[UID] = true
	p.position = Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y)
	return p.board_boat(UID)

static func coast_along(t: HeightField, c: Vector2, dir: Vector2) -> float:
	var r := 0.0
	var last := 0.0
	while r < 3000.0:
		var q := c + dir * r
		if t.height_at(q.x, q.y) > t.water_level:
			last = r
		r += 5.0
	return last

func _initialize() -> void:
	ToolGuard.watch(self, 480.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.boats.notice.connect(func(s): msgs.append(s))
	var t: HeightField = w.terrain
	var sg: Segments = w.segments
	print("INFO Segmentabstand %.0f m, Land %.0f m" % [sg.spacing, sg.land_m])
	# ---------------- Startpunkt: 1,5 km vor der naechsten Heimatkueste, offenes Meer, innerhalb des Segments (kein Wechsel)
	var start := Vector2.INF
	var aim_probe := Vector2.INF
	for k in 16:
		var dir := Vector2.from_angle(TAU * k / 16.0)
		var x := coast_along(t, Vector2.ZERO, dir) + 1500.0
		for it in 4:
			var q := dir * x
			if not (w.boats.in_water(q.x, q.y)):
				break
			var a := Vector2.INF
			if w.boats.has_method("coast_aim"):
				a = w.boats.coast_aim(q)
			else:   # Stand 2915: kein Autopilot - Startpunkt nur nach dem Strahl
				a = dir * coast_along(t, Vector2.ZERO, dir)
			x += 1500.0 - q.distance_to(a)
			aim_probe = a
		var s := dir * x
		var lim := sg.spacing * 0.5 + Segments.HYST_M - 50.0
		if w.boats.in_water(s.x, s.y) and absf(s.x) < lim and absf(s.y) < lim:
			start = s
			break
	print("INFO Start %s, Ufer-Zielpunkt etwa %s (%.0f m)" % [str(start), str(aim_probe), start.distance_to(aim_probe)])
	check("Start 1,5 km vor der Heimatkueste gefunden, Boot bestiegen", start != Vector2.INF and board_at(start), str(start))
	# ---------------- (1) Zielfahrt
	msgs.clear()
	tap(KEY_T)
	var runs1 := runs()
	var aim := Vector2.INF
	if active():
		aim = w.boats.auto["aim_g"]
	print("METRIC T am Steuer: Zielfahrten %d, Meldungen %s, Zielpunkt %s (%.1f m)" % [runs1, str(msgs), str(aim), start.distance_to(aim) if aim != Vector2.INF else -1.0])
	var ideal := (aim - start).normalized() if aim != Vector2.INF else Vector2.ZERO
	var dev_max := 0.0
	var prev := boat_pos()
	for sec in 60:
		await phys(60)
		var now := boat_pos()
		var mv := now - prev
		prev = now
		var dev := rad_to_deg(absf(mv.angle_to(ideal))) if mv.length() > 0.01 and ideal != Vector2.ZERO else 180.0
		dev_max = maxf(dev_max, dev)
	var dist60 := boat_pos().distance_to(start)
	var t_arr := 60.0
	while active() and t_arr < 300.0:
		await phys(60)
		t_arr += 1.0
	var arr_d := boat_pos().distance_to(aim) if aim != Vector2.INF else INF
	var p0 := boat_pos()
	await phys(120)
	var still := boat_pos().distance_to(p0)
	print("METRIC Zielfahrt: 60 s %.1f m, Kursabweichung max %.2f Grad; Ankunft nach %.0f s, %.2f m vom Zielpunkt, Autopilot %s, Weg in 2 s danach %.3f m; Meldungen %s" % [dist60, dev_max, t_arr, arr_d, "an" if active() else "aus", still, str(msgs)])
	check("T startet eine Zielfahrt (1 Zielfahrt, Ziel ~1,5 km)", runs1 == 1 and aim != Vector2.INF and absf(start.distance_to(aim) - 1500.0) <= 60.0, "%d" % runs1)
	check("Kursabweichung zur Ideallinie <= 3 Grad ueber 60 s, volle Segelfahrt (>= 530 m in 60 s)", dev_max <= 3.0 and dist60 >= 530.0, "%.2f Grad, %.1f m" % [dev_max, dist60])
	check("Ankunft <= 15 m am Zielpunkt, Autopilot aus, Meldung 'Angekommen — Heimat'", arr_d <= 15.0 and not active() and "Angekommen — Heimat" in msgs, "%.2f m" % arr_d)
	check("Boot steht danach (<= 0,2 m in 2 s)", still <= 0.2, "%.3f m" % still)
	# ---------------- (2) A uebernimmt (und W)
	board_at(start)
	p.yaw = 0.0
	tap(KEY_T)
	await phys(300)
	var started := active()
	msgs.clear()
	key(KEY_A, true)
	var steps_off := 0
	while active() and steps_off < 60:
		await phys(1)
		steps_off += 1
	var a0 := boat_pos()
	await phys(120)
	key(KEY_A, false)
	var mvA := boat_pos() - a0
	var left := Vector2(-cos(p.yaw), sin(p.yaw))   # Basis(UP, yaw) * (-1, 0, 0)
	var devA := rad_to_deg(absf(mvA.angle_to(left))) if mvA.length() > 0.01 else 180.0
	print("METRIC A waehrend der Fahrt: Autopilot lief %s, aus nach %d Schritt(en) = %.3f s, danach 2 s A: %.1f m, %.1f Grad zur Hand-Richtung; Meldungen %s" % [str(started), steps_off, steps_off / 60.0, mvA.length(), devA, str(msgs)])
	check("A waehrend der Fahrt: Autopilot aus in <= 0,1 s, Meldung", started and not active() and steps_off <= 6 and "Autopilot aus — Hand am Ruder" in msgs, "%.3f s" % (steps_off / 60.0))
	check("Kurs folgt der Hand (2 s A: >= 10 m, <= 5 Grad zur linken Richtung)", mvA.length() >= 10.0 and devA <= 5.0, "%.1f m, %.1f Grad" % [mvA.length(), devA])
	board_at(start)
	tap(KEY_T)
	await phys(60)
	var startedW := active()
	key(KEY_W, true)
	await phys(6)
	var offW := not active()
	key(KEY_W, false)
	print("METRIC W waehrend der Fahrt: lief %s, nach 0,1 s aus %s" % [str(startedW), str(offW)])
	check("W waehrend der Fahrt: Autopilot aus in <= 0,1 s", startedW and offW, "")
	# ---------------- (3) Archipel 2 / 0, nicht betreten
	var runs_before := runs()
	if p.riding >= 0:
		p.riding = -1
	sg.force_switch(Vector2i(2, 0))
	for i in 10:
		await process_frame
	var seaq := Vector2(sg.spacing * 0.5 - 300.0, 0.0)
	var vis_before: Dictionary = (sg.get("visited") as Dictionary).duplicate() if sg.get("visited") != null else {}
	board_at(seaq)
	msgs.clear()
	tap(KEY_T)
	await phys(120)
	var runs_nv := runs() - runs_before
	print("METRIC Archipel %s (betreten: %s), Boot bei %s: Zielfahrten %d, Meldungen %s, Weg %.2f m" % [sg.cur_key(), str(vis_before.keys()), str(seaq), runs_nv, str(msgs), boat_pos().distance_to(seaq)])
	check("Ziel ohne Besuch: 0 Zielfahrten, Meldung 'keine Insel besucht'", runs_nv == 0 and msgs.any(func(m): return str(m).contains("keine Insel besucht")), "%d, %s" % [runs_nv, str(msgs)])
	# Grenzfall: an Land gehen (die Welt merkt es im naechsten Bild), wieder ins Boot -> jetzt gibt es ein Ziel
	p.riding = -1
	t = w.terrain   # nach dem Wechsel: Gelaende des Archipels 2 / 0
	var land := Vector2.INF
	for r in range(0, 600, 10):
		for k in 16:
			var q := Vector2.from_angle(TAU * k / 16.0) * r
			if land == Vector2.INF and t.height_at(q.x, q.y) > t.water_level + 2.0:
				land = q
	p.place_at(land.x, land.y)
	for i in 3:
		await process_frame
	var vis_after: Array = (sg.get("visited") as Dictionary).keys() if sg.get("visited") != null else []
	board_at(seaq)
	msgs.clear()
	tap(KEY_T)
	var runs_v := runs() - runs_before
	print("METRIC nach Landgang bei %s: betreten %s, T -> Zielfahrten %d, Meldungen %s" % [str(land), str(vis_after), runs_v, str(msgs)])
	check("Grenzfall: nach dem Landgang ist Archipel 2 / 0 Ziel (1 Zielfahrt)", runs_v == 1 and "2_0" in vis_after and msgs.any(func(m): return str(m).begins_with("Autopilot: Archipel 2 / 0")), str(msgs))
	# ---------------- (4) Spielstand
	var s2 := Segments.new()
	s2.setup(1337, 1100.0)
	var d := {"segment": [0, 0], "segments": {"0_0": {"seed": 1337, "heimat": true}, "1_0": {"betreten": false}, "2_0": {"betreten": true}, "0_1": {}}}
	Savegame.live_view(d, s2, {})
	var vk: Array = (s2.get("visited") as Dictionary).keys() if s2.get("visited") != null else []
	vk.sort()
	var out := Savegame.add_segments({"builder": {"pieces": []}}, sg, {})
	var e20: Dictionary = (out["segments"] as Dictionary).get("2_0", {})
	print("METRIC Spielstand: gelesen betreten %s; geschrieben 2_0 betreten %s" % [str(vk), str(e20.get("betreten", "-"))])
	check("Spielstand: betreten false/true/fehlend (alt) -> {0_0, 0_1, 2_0}; Schreiben traegt 'betreten' ein", vk == ["0_0", "0_1", "2_0"] and e20.get("betreten", false) == true, str(vk))
	s2.free()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
