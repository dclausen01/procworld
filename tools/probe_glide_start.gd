extends SceneTree

## Probe zu Befund #9 (Drittpruefung 29.11.): Endet der Flug direkt nach dem Start?
## Startet ueber den ECHTEN Weg (Auslegen aus dem Gepaeck, dann start_from am liegenden
## Drachen) und laesst 2 s echte Flugschritte laufen. Gemessen wird: Flugzeit bis zur
## Landung, zurueckgelegte Strecke, Meldung.
var fails := 0
var w: Node
var p: PlayerController
var g: Glider

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func probe(start_pos: Vector3, label: String, yaw := 0.0) -> Dictionary:
	p.gliding = false
	p.position = start_pos
	p.yaw = yaw
	p.rotation.y = yaw
	p.on_ground = true
	g.inventory.items[Glider.ITEM] = 1
	var laid: bool = g.place_carried()
	var notices: Array = []
	var cb: Callable = func(t): notices.append(t)
	g.notice.connect(cb)
	var started: bool = g.try_start()
	var t := 0.0
	var flew := 0.0
	var dt := 1.0 / 60.0
	var last := p.position
	while t < 2.0:
		if not p.gliding:
			break
		g._process(dt)
		p.step(dt, Vector2(0, 0), false, false)
		t += dt
		flew += Vector2(p.position.x - last.x, p.position.z - last.z).length()
		last = p.position
	g.notice.disconnect(cb)
	print("METRIC ", label, ": ausgelegt ", laid, " gestartet ", started,
		" | Flugzeit ", "%.3f" % t, " s | Strecke ", "%.2f" % flew, " m",
		" | Hoehe ueber Grund ", "%.2f" % (p.position.y - w.terrain.height_at(p.position.x, p.position.z)),
		" | Meldungen ", notices)
	return {"t": t, "m": flew, "notices": notices}

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 5:
		await RenderingServer.frame_post_draw
	p = w.player
	g = w.glider
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)

	# Stelle mit Startfreigabe (can_start) aus der bisherigen Pruefung
	var hill := Vector3(110.0, 0, 175.0)
	hill.y = w.terrain.height_at(hill.x, hill.z)
	print("METRIC Hang: can_start ", g.can_start(hill, 0.0), " Hoehe ueber Umgebung ", "%.2f" % g.height_over_surroundings(hill))

	var a := probe(hill, "Start am Hang (echter Weg)")
	check("Start am Hang: fliegt mindestens 1,5 s", a.t >= 1.5, "%.3f s" % a.t)
	check("Start am Hang: Strecke mindestens 10 m", a.m >= 10.0, "%.2f m" % a.m)

	# Flache Stelle
	var flat := Vector3(68.0, 0, 118.0)
	flat.y = w.terrain.height_at(flat.x, flat.z)
	print("METRIC Flach: can_start ", g.can_start(flat, 0.0), " Hoehe ueber Umgebung ", "%.2f" % g.height_over_surroundings(flat))
	var b := probe(flat, "Start im Flachland (Gegenprobe)")
	check("Gegenprobe Flachland: Ablehnung mit Meldung, kein Flug", b.t == 0.0 and b.m == 0.0, "%.3f s / %.2f m" % [b.t, b.m])

	print("PROBE-GLIDE-START ", "FAIL" if fails > 0 else "OK", " fails=", fails)
	quit(1 if fails > 0 else 0)
