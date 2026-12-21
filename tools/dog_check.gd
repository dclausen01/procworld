extends SceneTree

## T483: Huetehund. Echte Welt, echte Tasten (E, W, Shift), echte Physikschritte. Zugriff nur ueber w.get("dog"), damit der alte Stand rot wird.

var fails := 0
var w: Node
var d: Node3D
var said: Array[String] = []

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

func run(s: float, until := Callable()) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()
		if until.is_valid() and until.call():
			return

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func dry(q: Vector2, over := 0.15) -> bool:
	return w.terrain.height_at(q.x, q.y) > w.terrain.water_surface_at(q.x, q.y) + over

func ground(q: Vector2) -> Vector3:
	return Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y)

func face_to(t: Vector3) -> void:
	var v: Vector3 = t - w.player.position
	w.player.yaw = atan2(-v.x, -v.z)

## Ebene, trockene Gerade der Laenge `len` moeglichst nah am Hafen: [Start, Richtung].
func lane(length: float) -> Array:
	var h: Vector2 = w.terrain.find_spawn()
	var best := []
	var best_s := 1e9
	for r in range(0, 200, 10):
		for i in 16:
			var from := h + Vector2.from_angle(float(i) * TAU / 16.0) * r
			for k in 16:
				var dir := Vector2.from_angle(float(k) * TAU / 16.0)
				var worst := 0.0
				var prev: float = w.terrain.height_at(from.x, from.y)
				var m := -6.0
				while m <= length and worst < 1e8:
					var q := from + dir * m
					var y: float = w.terrain.height_at(q.x, q.y)
					if not dry(q, 0.8):
						worst = 1e9
					if m > -6.0:
						worst = maxf(worst, absf(y - prev))
					prev = y
					m += 1.0
				if worst < best_s:
					best_s = worst
					best = [from, dir]
		if best_s < 0.35:
			break
	print("INFO Laufstrecke: groesste Stufe je Meter %.2f" % best_s)
	return best

func _initialize() -> void:
	ToolGuard.watch(self, 2400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if await ToolGuard.await_world(self, w):
		await body()
	print("DOG %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

## Spieler laeuft mit W (und ggf. Shift) `s` Sekunden; nach `warm` Sekunden wird der Abstand gemessen: [min, max, gelaufen, Hund nass].
func walk(s: float, warm: float, sprint: bool) -> Array:
	var pl: PlayerController = w.player
	var from := pl.position
	var lo := 1e9
	var hi := 0.0
	var wet := 0
	var t := 0.0
	Engine.max_physics_steps_per_frame = 1
	if sprint:
		key(KEY_SHIFT, true)
	key(KEY_W, true)
	while t < s:
		await physics_frame
		await process_frame
		t += 1.0 / 60.0
		if not dry(Vector2(d.position.x, d.position.z), 0.1):
			wet += 1
		if t > warm:
			var x := flat(d.position, pl.position)
			lo = minf(lo, x)
			hi = maxf(hi, x)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	Engine.max_physics_steps_per_frame = 8
	return [lo, hi, flat(pl.position, from), wet]

func body() -> void:
	await frames(5)
	d = w.get("dog")
	check("Welt hat einen Huetehund (Stand b3019: keinen)", d != null)
	if d == null:
		return
	var pl: PlayerController = w.player
	var tod: TimeOfDay = w.time_of_day
	var cr: Creatures = w.creatures
	var po: Ponies = w.ponies
	tod.hours_per_second = 0.0
	tod.set_hour(12.0)
	w.weather.force(&"clear")
	cr.set_process(false)
	cr.set_physics_process(false)
	cr.list.clear()
	d.notice.connect(func(s: String): said.append(s))
	var harbor: Vector2 = w.terrain.find_spawn()
	await run(1.0)
	var home := d.position
	check("Hund auf der Heimatinsel sichtbar, trocken, beim Hafen; Anfang: Bleib", d.visible and not d.follow and dry(Vector2(home.x, home.z)) and Vector2(home.x, home.z).distance_to(harbor) <= 10.0, "%.1f m" % Vector2(home.x, home.z).distance_to(harbor))
	# E mit echten Tasten: aus 2,6 m nichts, aus 1,4 m schaltet es um
	var out := Vector2.RIGHT
	for i in 16:
		out = Vector2.from_angle(float(i) * TAU / 16.0)
		if dry(Vector2(home.x, home.z) + out * 2.6, 0.5) and absf(w.terrain.height_at(home.x + out.x * 2.6, home.z + out.y * 2.6) - home.y) < 0.5:
			break
	pl.place_at(home.x + out.x * 2.6, home.z + out.y * 2.6)
	face_to(home)
	await run(0.7)
	await tap(KEY_E)
	check("E aus 2,6 m: nichts", not d.follow and said.is_empty())
	pl.place_at(home.x + out.x * 1.4, home.z + out.y * 1.4)
	face_to(home)
	await run(0.7)
	check("Hinweis unter dem Fadenkreuz", str(w.interact.hint).contains("Folge mir"), "'%s'" % w.interact.hint)
	await tap(KEY_E)
	await run(0.7)
	check("E: Folge mir", d.follow and said == (["Der Hund folgt dir."] as Array[String]), str(said))
	check("er bleibt neben dir stehen: Hinweis wechselt auf Bleib", str(w.interact.hint).contains("Bleib"), "'%s', %.2f m" % [w.interact.hint, flat(d.position, pl.position)])
	await tap(KEY_E)
	check("E: Bleib", not d.follow and said.size() == 2)
	var kept := d.position
	pl.place_at(home.x + out.x * 12.0, home.z + out.y * 12.0)
	await run(3.0)
	check("Bleib: er bewegt sich nicht", d.position.distance_to(kept) < 0.01)
	# Folgen ueber eine ebene Strecke
	var l := lane(110.0)
	var from: Vector2 = l[0]
	var dir: Vector2 = l[1]
	d.follow = true
	pl.place_at(from.x, from.y)
	d.position = ground(from - dir * 4.0)
	face_to(ground(from + dir * 30.0))
	await run(1.5)
	var res: Array = await walk(12.0, 2.0, false)
	check("Gehen 10 s: Abstand 3-5 m", res[0] >= 3.0 and res[1] <= 5.0 and res[2] > 30.0, "%.2f..%.2f m, %.0f m gelaufen, %d nass" % [res[0], res[1], res[2], res[3]])
	res = await walk(5.0, 2.5, true)
	check("Rennen: er haelt mit (3-5,5 m)", res[0] >= 3.0 and res[1] <= 5.5 and res[2] > 25.0, "%.2f..%.2f m, %.0f m gelaufen" % [res[0], res[1], res[2]])
	await run(2.0)
	var still := d.position
	await run(3.0)
	check("du stehst: er wartet", d.position.distance_to(still) < 0.01 and flat(d.position, pl.position) >= 3.0 and flat(d.position, pl.position) <= 5.0, "%.2f m" % flat(d.position, pl.position))
	# beim Folgen hingehen und "Bleib" sagen
	said.clear()
	face_to(d.position)
	Engine.max_physics_steps_per_frame = 1
	key(KEY_W, true)
	for i in 180:
		if flat(d.position, pl.position) <= 1.4:
			break
		await physics_frame
		await process_frame
	key(KEY_W, false)
	Engine.max_physics_steps_per_frame = 8
	await run(0.7)
	await tap(KEY_E)
	check("beim Folgen hingehen und E: Bleib", not d.follow and said == (["Der Hund bleibt hier."] as Array[String]), "%s, %.2f m" % [said, flat(d.position, pl.position)])
	d.follow = true
	# Wasser: Spieler steht weit draussen, der Hund bleibt am Ufer
	var shore := Vector2.INF
	var sea := Vector2.INF
	for i in 64:
		var a := Vector2.from_angle(float(i) * TAU / 64.0)
		var m := 0.0
		while m < 600.0 and dry(harbor + a * m):
			m += 1.0
		if m > 10.0 and m < 600.0 and not dry(harbor + a * (m + 10.0)):
			shore = harbor + a * (m - 6.0)
			sea = harbor + a * (m + 9.0)
			break
	check("Ufer fuer die Wasserprobe gefunden", shore != Vector2.INF)
	d.position = ground(shore)
	pl.set_physics_process(false)
	pl.position = ground(sea)
	d._last = Vector2.INF
	var wet := 0
	var moved := 0.0
	for i in 360:
		await process_frame
		moved = maxf(moved, flat(d.position, ground(shore)))
		if not dry(Vector2(d.position.x, d.position.z), 0.1):
			wet += 1
	check("Spieler im Wasser: der Hund laeuft bis ans Ufer, nie hinein", wet == 0 and moved > 1.0, "%.1f m zum Ufer, %d Bilder nass, Rest %.1f m" % [moved, wet, flat(d.position, pl.position)])
	pl.set_physics_process(true)
	d.follow = false
	# Ponys
	check("Herde vorhanden", not po.list.is_empty())
	var pony: Dictionary = po.list[0]
	var at := Vector2(pony["home"].x, pony["home"].z)
	d.position = ground(at + Vector2(6.0, 0.0))
	pl.place_at(at.x + 40.0, at.y)
	for p in po.list:
		if p != pony and Vector2(p["pos"].x - at.x, p["pos"].z - at.y).length() < 30.0:
			p["pos"] = ground(at + Vector2(-60.0, 0.0))
	for tame: bool in [false, true]:
		pony["pos"] = ground(at)
		pony["tame"] = tame
		pony["trust"] = 0.62 if tame else 0.3
		var trust: float = pony["trust"]
		var d0 := flat(pony["pos"], d.position)
		var p0: Vector3 = pony["pos"]
		var fleeing := false
		var t := 0.0
		while t < 4.0:
			await process_frame
			t += root.get_process_delta_time()
			fleeing = fleeing or pony["state"] == &"flee"
		var d1 := flat(pony["pos"], d.position)
		check("%s Pony 6 m vom Hund: in 4 s mindestens 2 m weg, ohne Panik" % ("zahmes" if tame else "scheues"), d1 - d0 >= 2.0 and not fleeing and absf(float(pony["trust"]) - trust) < 0.01, "%.1f -> %.1f m, %.1f m gegangen" % [d0, d1, flat(pony["pos"], p0)])
	await run(12.0)
	var far := flat(pony["pos"], d.position)
	check("hoechstens 12 m weit (und dann steht es)", far >= 11.5 and far <= 13.0, "%.1f m" % far)
	var d_at := d.position
	d.position = ground(at + Vector2(200.0, 0.0))
	pony["pos"] = ground(at)
	pony["tame"] = true
	await run(4.0)
	check("Gegenprobe: ohne Hund in der Naehe bleibt das zahme Pony stehen", flat(pony["pos"], ground(at)) < 0.1, "%.2f m" % flat(pony["pos"], ground(at)))
	d.position = d_at
	# Warnung
	d.position = ground(harbor)
	pl.place_at(harbor.x + 4.0, harbor.y)
	var line := "Der Hund knurrt — da ist etwas!"
	said.clear()
	cr.list.clear()
	cr.spawn_kind(&"wolf", ground(harbor + Vector2(27.0, 0.0)))
	for quiet: StringName in [&"giant", &"guard"]:
		cr.spawn_kind(quiet, ground(harbor + Vector2(0.0, 12.0)))
	await run(3.0)
	check("Wolf in 27 m, Riese und Waechter (wehrhaft) in 12 m: keine Warnung", said.is_empty(), str(said))
	cr.list[0]["pos"] = ground(harbor + Vector2(24.0, 0.0))
	await run(0.5)
	check("Wolf in 24 m: Zeile", said == ([line] as Array[String]), str(said))
	Engine.time_scale = 4.0
	await run(13.5)
	check("14 s spaeter noch immer nur eine", said.size() == 1, str(said.size()))
	await run(2.0)
	check("nach 15 s wieder", said.size() == 2, str(said.size()))
	for kind: StringName in [&"lizard", &"frostwolf", &"dragon", &"eagle", &""]:
		cr.list.clear()
		await run(15.5)
		said.clear()
		cr.spawn_kind(kind, ground(harbor + Vector2(20.0, 0.0)))
		await run(0.5)
		check("Raubtier '%s' in 20 m warnt" % CreatureTable.row(kind)["name"], said.size() == 1)
	cr.list[0]["state"] = &"dead"
	await run(15.5)
	said.clear()
	await run(1.0)
	check("totes Raubtier: still", said.is_empty())
	Engine.time_scale = 1.0
	cr.list.clear()
	# Schlafen am Feuer
	d.follow = true
	d.position = ground(harbor)
	pl.place_at(harbor.x + 4.0, harbor.y)
	var b: Builder = w.builder
	var fp := harbor + Vector2(4.0, 6.0)
	for i in 16:
		fp = harbor + Vector2(4.0, 0.0) + Vector2.from_angle(float(i) * TAU / 16.0) * 6.0
		if dry(fp, 0.5):
			break
	b.pieces.append({"uid": 9001, "id": &"campfire", "pos": ground(fp), "rot": 0, "supported": true})
	b._spawn_node(b.piece_by_uid(9001))
	b.pieces.append({"uid": 9002, "id": &"bed", "pos": ground(harbor + Vector2(4.0, 1.5)), "rot": 0, "supported": true})
	b._reg_check()
	tod.set_hour(22.0)
	await run(1.0)
	b.sleep_in(9002)
	await run(2.0)
	check("du schlaefst: er steht an deinem Feuer", flat(d.position, ground(fp)) < 2.0 and d.at_fire, "%.2f m vom Feuer" % flat(d.position, ground(fp)))
	tod.set_hour(12.0)
	b.pieces.erase(b.piece_by_uid(9001))
	b.pieces.erase(b.piece_by_uid(9002))
	b._reg_check()
	# Spielstand
	var saved: Dictionary = w.save_dict().get("hund", {})
	check("Spielstand merkt Folgen und Platz", saved.get("follow", false) == true and absf(float(saved.get("x", 1e9)) - d.position.x) < 0.02, str(saved))
	# Bild
	d.follow = false
	d.position = ground(harbor)
	pl.visible = false
	w._hud_layer.visible = false
	var cam := Camera3D.new()
	cam.fov = 45.0
	w.add_child(cam)
	var side := d.global_transform.basis.x
	cam.look_at_from_position(d.position + side * 2.2 - d.global_transform.basis.z * 0.9 + Vector3(0, 1.0, 0), d.position + Vector3(0, 0.4, 0))
	cam.current = true
	Engine.time_scale = 0.0
	await frames(3)
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	d.visible = false
	await frames(3)
	await RenderingServer.frame_post_draw
	var bb := root.get_texture().get_image()
	d.visible = true
	Engine.time_scale = 1.0
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := bb.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	a.save_png("res://renders/t483_hund.png")
	check("Hund im Bild (Pixel aus 2,4 m)", n > 6000, "%d px" % n)
	var box: AABB = (d.get_node("Body") as MeshInstance3D).mesh.get_aabb()
	check("groesser als die Katze (Schulter 0,55 m, Ohren hoechstens 0,9 m)", absf(box.end.y - 0.85) < 0.05, "%.2f m hoch" % box.end.y)
	cam.queue_free()
	d.follow = true
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		d._process(1.0 / 60.0)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	check("Bildzeit: Code-Anteil je Bild unter 0,33 ms", us < 330.0, "%.1f us" % us)
	w.segments.force_switch(Vector2i(1, 0))
	await frames(10)
	check("auf einer anderen Insel kein Hund", not w.dog.visible and w.dog.offers().is_empty())
	w.segments.force_switch(Vector2i.ZERO)
	await frames(10)
	check("zurueck: wieder da, folgt noch", w.dog.visible and w.dog.follow)
