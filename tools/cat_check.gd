extends SceneTree

## T480: Katze am Lagerfeuer. Teil A: Tagesbahn (zwei Seeds). Teil B: echte Welt (Feuer, Abend, Regen, E mit echten Tasten, Bild).
## Cat wird nur ueber load() angesprochen, damit der alte Stand rot wird statt nicht zu starten.

var fails := 0
var w: Node
var C: GDScript

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await process_frame
	key(code, false)
	await process_frame

## `s` Sekunden Spielablauf laufen lassen.
func run(s: float, until := Callable()) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()
		if until.is_valid() and until.call():
			return

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func part_a() -> void:
	for sd in [1337, 4242]:
		var cfg := WorldConfig.new()
		cfg.apply_preset(&"klein")
		cfg.world_seed = sd
		var t := HeightField.new()
		root.add_child(t)
		t.generate(cfg)
		var h := t.find_spawn()
		var far := 0.0
		var fast := 0.0
		var wet := 0
		var stops: Array[float] = []
		var prev := Vector2.INF
		var was_walking := true
		var same := true
		for i in 11520:   # 2 Spieltage in Schritten von 0,5 s
			var hours := float(i) * 0.5 / 150.0
			var r: Dictionary = C.wander(t, sd, h, hours)
			var p: Vector2 = r["pos"]
			far = maxf(far, p.distance_to(h))
			if prev != Vector2.INF:
				fast = maxf(fast, p.distance_to(prev) / 0.5)
			if t.height_at(p.x, p.y) <= t.water_surface_at(p.x, p.y):
				wet += 1
			if was_walking and not r["walking"]:
				stops.append(float(i) * 0.5)
			was_walking = r["walking"]
			prev = p
			if i % 97 == 0:
				same = same and C.wander(t, sd, h, hours)["pos"] == p
		var lo := 1e9
		var hi := 0.0
		for i in range(1, stops.size()):
			lo = minf(lo, stops[i] - stops[i - 1])
			hi = maxf(hi, stops[i] - stops[i - 1])
		check("Seed %d: 2 Tage in 40 m um den Hafen, nie im Wasser, gleiche Zeit = gleiche Stelle" % sd, far <= 40.0 and wet == 0 and same, "weiteste %.1f m, %d nass" % [far, wet])
		check("Seed %d: laeuft langsam (< 1,3 m/s), bleibt alle 20-40 s stehen" % sd, fast < 1.3 and stops.size() > 100 and lo >= 20.0 and hi <= 40.0, "schnellste %.2f m/s, %d Stopps, Abstand %.1f..%.1f s" % [fast, stops.size(), lo, hi])
		t.free()

func add_fire(uid: int, x: float, z: float) -> void:
	var b: Builder = w.builder
	b.pieces.append({"uid": uid, "id": &"campfire", "pos": Vector3(x, w.terrain.height_at(x, z), z), "rot": 0, "supported": true})
	b._spawn_node(b.piece_by_uid(uid))

func remove_fire(uid: int) -> void:
	var b: Builder = w.builder
	var pc := b.piece_by_uid(uid)
	b.pieces.erase(pc)
	b._reg_check()

## Trockene Stelle im Abstand d von p.
func spot_at(p: Vector3, d: float) -> Vector2:
	var f: HeightField = w.terrain
	for k in 32:
		var a := float(k) * TAU / 32.0
		var q := Vector2(p.x + cos(a) * d, p.z + sin(a) * d)
		if f.height_at(q.x, q.y) > f.water_surface_at(q.x, q.y) + 1.0 and absf(f.height_at(q.x, q.y) - p.y) < 3.0:
			return q
	return Vector2(p.x + d, p.z)

func part_b() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	var c: Node3D = w.get("cat")
	check("Welt hat eine Katze (Stand b3019: keine)", c != null)
	if c == null:
		return
	var pl: PlayerController = w.player
	var tod: TimeOfDay = w.time_of_day
	tod.hours_per_second = 0.0
	w.weather.force(&"clear")
	w.creatures.set_process(false)
	w.creatures.set_physics_process(false)
	var harbor: Vector2 = w.terrain.find_spawn()
	tod.set_hour(12.0)
	await run(3.0)
	var noon := c.position
	check("Katze auf der Heimatinsel sichtbar, in 40 m um den Hafen", c.visible and Vector2(noon.x, noon.z).distance_to(harbor) <= 40.0, "%.1f m" % Vector2(noon.x, noon.z).distance_to(harbor))
	# Grenzfall Reichweite: 26 m nicht, 24 m doch
	tod.set_hour(19.5)
	await run(1.0)
	var eve := c.position      # ohne Feuer: ihr Platz der Tagesbahn um 19:30
	var q := spot_at(eve, 26.5)
	add_fire(9001, q.x, q.y)
	Engine.time_scale = 4.0
	await run(12.0)
	check("Feuer in 26,5 m: sie bleibt auf ihrer Tagesbahn", c.fire_uid == -1 and flat(c.position, eve) < 0.1, "%.1f m vom Platz" % flat(c.position, eve))
	remove_fire(9001)
	q = spot_at(c.position, 24.0)
	add_fire(9002, q.x, q.y)
	var fire := Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y)
	check("Ausgang: um 19:30 noch weiter als 4 m vom Feuer", flat(c.position, fire) > 4.0, "%.1f m" % flat(c.position, fire))
	await run(30.0, func(): return c.sitting)
	await run(2.0)
	check("19:30 am brennenden Feuer (< 4 m), sitzt", c.sitting and flat(c.position, fire) < 4.0, "%.2f m" % flat(c.position, fire))
	tod.set_hour(5.5)
	await run(1.0)
	await run(30.0, func(): return c.sitting)
	check("05:30 (vor 6 Uhr) am Feuer", c.sitting and flat(c.position, fire) < 4.0, "%.2f m" % flat(c.position, fire))
	tod.set_hour(12.0)
	await run(3.0)
	check("12:00 nicht am Feuer: zurueck auf der Tagesbahn", not c.sitting and c.fire_uid == -1 and flat(c.position, noon) < 1.0 and flat(c.position, fire) > 4.0, "%.1f m vom Feuer" % flat(c.position, fire))
	# Regen am Abend: bleibt, wo sie ist
	w.weather.force(&"rain")
	await run(3.0, func(): return float(w.weather.rain) > 0.2)
	tod.set_hour(19.5)
	await frames(3)
	var wet_at := c.position
	await run(10.0)
	check("Regen um 19:30: bleibt, wo sie ist", float(w.weather.rain) > 0.05 and flat(c.position, wet_at) < 0.05 and flat(c.position, fire) > 4.0, "Regen %.2f, %.2f m bewegt" % [w.weather.rain, flat(c.position, wet_at)])
	w.weather.force(&"clear")
	await run(8.0, func(): return float(w.weather.rain) <= 0.05)
	await run(30.0, func(): return c.sitting)
	await run(1.0)
	Engine.time_scale = 1.0
	check("Regen vorbei: wieder am Feuer", c.sitting and flat(c.position, fire) < 4.0, "%.2f m" % flat(c.position, fire))
	# E mit echten Tasten
	var said: Array[String] = []
	c.notice.connect(func(s: String): said.append(s))
	var out := (c.position - fire)
	out.y = 0.0
	out = out.normalized()
	pl.place_at(c.position.x + out.x * 3.0, c.position.z + out.z * 3.0)
	face(c)
	await run(0.5)
	await tap(KEY_E)
	check("E aus %.1f m: nichts" % flat(pl.position, c.position), said.is_empty())
	var health0: float = w.vitals.health if "health" in w.vitals else -1.0
	Engine.max_physics_steps_per_frame = 1
	key(KEY_W, true)
	for i in 240:
		if flat(pl.position, c.position) <= 1.2:
			break
		await physics_frame
		await process_frame
	key(KEY_W, false)
	Engine.max_physics_steps_per_frame = 8
	await run(0.5)
	check("Hinweis unter dem Fadenkreuz", str(w.interact.hint).contains("Katze streicheln"), "'%s', %.2f m" % [w.interact.hint, flat(pl.position, c.position)])
	await tap(KEY_E)
	await run(1.0)
	await tap(KEY_E)
	check("E in 1,5 m: die Zeile, zweimal binnen 5 s nur einmal", said == (["Miau — die Katze schnurrt."] as Array[String]), str(said))
	await run(4.5)
	await tap(KEY_E)
	check("nach 5 s wieder", said.size() == 2, str(said.size()))
	# keine Kollision, kein Schaden
	var at := c.position
	face(c)
	key(KEY_W, true)
	var min_d := 9.0
	Engine.max_physics_steps_per_frame = 1
	for i in 180:
		await physics_frame
		await process_frame
		min_d = minf(min_d, flat(pl.position, at))
		if flat(pl.position, at) > min_d + 1.0:
			break
	key(KEY_W, false)
	Engine.max_physics_steps_per_frame = 8
	check("keine Kollision: man laeuft durch sie hindurch", min_d < 0.3 and flat(pl.position, at) > 0.8 and c.position.distance_to(at) < 0.05, "naechster Abstand %.2f m" % min_d)
	var bodies := c.find_children("*", "CollisionObject3D", true, false)
	check("kein Schaden, kein Koerper, nicht jagbar", bodies.is_empty() and not w.creatures.list.any(func(cr): return str(cr.get("kind", "")) == "cat"), "Koerper %d, Leben %s" % [bodies.size(), str(health0)])
	# Bild
	w.player.visible = false
	w._hud_layer.visible = false
	var cam := Camera3D.new()
	cam.fov = 40.0
	w.add_child(cam)
	var side := c.global_transform.basis.x
	cam.look_at_from_position(c.position + side * 1.3 + Vector3(0, 0.55, 0), c.position + Vector3(0, 0.14, 0))
	cam.current = true
	Engine.time_scale = 0.0
	await frames(3)
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	c.visible = false
	await frames(3)
	await RenderingServer.frame_post_draw
	var b := root.get_texture().get_image()
	c.visible = true
	Engine.time_scale = 1.0
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	a.save_png("res://renders/t480_katze.png")
	check("Katze im Bild (Pixel aus 1,3 m)", n > 4000, "%d px" % n)
	var hi := 0.0
	for mi: MeshInstance3D in c.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "Body":
			hi = mi.mesh.get_aabb().end.y
	check("0,28 m hoch", absf(hi - 0.28) < 0.015, "%.3f m" % hi)
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		c._process(1.0 / 60.0)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	check("Bildzeit: Code-Anteil je Bild unter 0,33 ms", us < 330.0, "%.1f us" % us)
	w.segments.force_switch(Vector2i(1, 0))
	await frames(10)
	check("auf einer anderen Insel keine Katze", not w.cat.visible and w.cat.offers().is_empty())
	w.segments.force_switch(Vector2i.ZERO)
	await frames(10)
	check("zurueck auf der Heimatinsel wieder da", w.cat.visible)

func face(c: Node3D) -> void:
	var d: Vector3 = c.position - w.player.position
	w.player.yaw = atan2(-d.x, -d.z)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = -0.4
	w.player.camera.rotation.x = -0.4

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	if ResourceLoader.exists("res://scripts/cat.gd"):
		C = load("res://scripts/cat.gd")
		part_a()
		await part_b()
	else:
		check("Katze vorhanden (Stand b3019: keine)", false)
	print("CAT %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
