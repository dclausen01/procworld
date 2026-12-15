extends SceneTree

## T452 (Nachlauf, Koop): Autopilot ueberquert die Segmentgrenze mit ZWEI Clients gegen den ECHTEN Hub (zwei Godot-Prozesse, gesteuert von
## tools/boat_cross_coop_check.sh). Kleine Welt (Segmentabstand 4,1 km, Wechsel bei 2,45 km). Rollen: a = Anna segelt mit Kurs Ost (Taste P), b = Ben bleibt daheim.
## Argumente: -- --seed 1337 --world klein --role a|b --hub host:port --join-welt testwelt --join-pw test --join-name Name --sync <ordner>
## Pruefungen: (a) Anna: Kurs bleibt ueber die Grenze aktiv, Hub bestaetigt (seg_switch), Wechsel (0,0) -> (1,0), "Neues Archipel - Kurs laeuft weiter" genau einmal,
## keine Ablehnung, danach 5 s weiter in Fahrt (> 20 m Weg). (b) Ben: bleibt in (0,0) an seiner Stelle und bekommt "Anna ist nach Osten gesegelt".
## Die Ablehnung durch den Hub (Kampf) ist hier nicht herstellbar (der Hub entscheidet nach seinen Kreaturen); die Meldung bei Ablehnung steckt in boat_cross_check E.
var fails := 0
var sync := ""
var role := ""
var w: Node
const UID := 9453

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK [", role, "] ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func touch(name: String, text := "1") -> void:
	var f := FileAccess.open(sync.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()

func wait_file(name: String, timeout_s := 170.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(sync.path_join(name)):
			return true
		await process_frame
	return false

func wait_until(cond: Callable, timeout_s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func _initialize() -> void:
	ToolGuard.watch(self, 590.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	role = a[a.find("--role") + 1]
	sync = a[a.find("--sync") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	check("mit Hub verbunden", await wait_until(func(): return w.hub != null and w.hub.online, 20.0), "")
	if role == "a":
		await run_a()
	else:
		await run_b()
	print("ALLES OK" if fails == 0 else "FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)

func run_a() -> void:
	var p: PlayerController = w.player
	var sg: Segments = w.segments
	var msgs: Array[String] = []
	w.boats.notice.connect(func(s): msgs.append(s))
	var lim := sg.spacing * 0.5 + Segments.HYST_M
	var lane := sg.spacing * 0.5
	var q := Vector2(lim - 250.0, lane)
	check("Startpunkt offene See", w.boats.open_sea(q.x, q.y), str(q))
	w.boats.remove(UID)
	w.boats.add(UID, Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y), -PI / 2.0)
	w.boats.sails[UID] = true
	p.position = Vector3(q.x, w.terrain.water_surface_at(q.x, q.y), q.y)
	p.yaw = -PI / 2.0
	p.rotation.y = p.yaw
	check("Anna im Boot", p.board_boat(UID), "")
	touch("a_ready")
	if not await wait_file("b_ready"):
		check("Ben bereit", false, "keine Marke b_ready")
		return
	key(KEY_P)
	check("P schaltet den Kurs ein", w.boats.course_active(), str(msgs))
	# 1 Schritt je Bild (1/60 s): die Antwort des Hubs kommt in Echtzeit
	var steps := 0
	var vmin := INF
	var prev := Vector2(w.boats.by_uid(UID)["pos"].x, w.boats.by_uid(UID)["pos"].z)
	var switched_at := -1
	while steps < 60 * 150 and sg.cur == Vector2i.ZERO and (steps < 60 * 5 or w.boats.course_active()):   # am alten Stand endet der Kurs an der Grenze: dann nicht 150 s warten
		var near: bool = lim - float(w.boats.by_uid(UID)["pos"].x) <= 300.0
		if near and sg.has_method("prepare_ahead") and (sg.pre.is_empty() or sg.pre["ij"] != Vector2i(1, 0) or not sg._pre_ready()) and steps % 2 == 0:
			if sg.has_method("prepare_ahead"):
				sg.call("prepare_ahead", Vector2(lim + 10.0, lane))   # Vorbau abwarten wie im Spiel (dort beginnt er Minuten vorher)
			await process_frame
			continue
		p.step(1.0 / 60.0, p.read_move(), false, false)
		steps += 1
		await process_frame
		var b: Dictionary = w.boats.by_uid(UID)
		var now := Vector2(b["pos"].x, b["pos"].z)
		if sg.cur == Vector2i.ZERO and lim - now.x < 200.0:
			vmin = minf(vmin, (now - prev).length() * 60.0)
		prev = now
	var crossed := sg.cur == Vector2i(1, 0)
	print("METRIC Anna: Segment %s nach %d Schritten, Meldungen %s, Ablehnungen %s" % [str(sg.cur), steps, str(msgs), str(w.seg_denied_log)])
	check("Anna kommt ueber den Hub nach (1, 0) (Segment %s)" % str(sg.cur), crossed, "")
	check("Kurs nach dem Wechsel noch aktiv, keine Ablehnung", w.boats.course_active() and w.seg_denied_log.is_empty(), str(msgs))
	var n_new := 0
	for m in msgs:
		if m == "Neues Archipel - Kurs laeuft weiter":
			n_new += 1
	check("'Neues Archipel - Kurs laeuft weiter' genau einmal (%d)" % n_new, n_new == 1, "")
	var b2: Dictionary = w.boats.by_uid(UID)
	var p0 := Vector2(b2["pos"].x, b2["pos"].z)
	for i in 300:
		p.step(1.0 / 60.0, p.read_move(), false, false)
		await process_frame
	b2 = w.boats.by_uid(UID)
	var d := Vector2(b2["pos"].x, b2["pos"].z).distance_to(p0)
	check("nach dem Wechsel 5 s weiter in Fahrt (%.1f m, Kurs aktiv %s)" % [d, str(w.boats.course_active())], d > 20.0 and w.boats.course_active(), "")
	touch("a_crossed")
	await wait_file("all_done", 120.0)

func run_b() -> void:
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await process_frame
	var p0: Vector3 = w.player.position
	touch("b_ready")
	if not await wait_file("a_crossed", 175.0):
		check("Anna hat uebergesetzt (Marke)", false, "keine Marke a_crossed")
		return
	var note: bool = await wait_until(func(): return not w.seg_left_log.is_empty(), 20.0)
	check("Ben bekommt 'Anna ist nach Osten gesegelt'", note and w.seg_left_log[0] == "Anna ist nach Osten gesegelt", str(w.seg_left_log))
	check("Ben bleibt in (0, 0) an seiner Stelle (bewegt %.2f m)" % w.player.position.distance_to(p0), w.segments.cur == Vector2i.ZERO and w.player.position.distance_to(p0) < 0.5, "")
	touch("b_done")
	await wait_file("all_done", 120.0)
