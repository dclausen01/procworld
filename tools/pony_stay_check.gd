extends SceneTree

## T509: Ponys bleiben, wo und wie sie sind. Teil welt10 (10-km-Welt, Seed 1337): Laden 800 m weiter, alter Spielstand. Teil reise: Inselreise,
## Speichern in der Fremde, Abstellort ueber 100 m von der Herde. Teil koop (ECHTER Hub, Ben ueber eine trennbare Leitung): Abriss im Sattel, Besetzung, Niederlage im Sattel.
var fails := 0
var w: Node
var args: PackedStringArray
var size := "archipel_gross"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func until(cond: Callable, s := 15.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0 and not cond.call():
		await process_frame
	return cond.call()

func secs(s: float) -> void:
	await create_timer(s).timeout

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
		await physics_frame

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func make(extra: Array, save := {}) -> Node:
	var n: Node = load("res://scenes/world.tscn").instantiate()
	n.cli_args = args + PackedStringArray(extra)
	if not save.is_empty():
		n.pending_save = save
	root.add_child(n)
	if not await ToolGuard.await_world(self, n):
		return null
	n._autosave_t = -1e12
	n.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	return n

func renew(save: Dictionary) -> void:
	w.queue_free()
	await process_frame
	await process_frame
	w = await make(["--seed", "1337", "--world", size], save)

func homes() -> Array:
	return w.ponies.herds.map(func(h): return Vector2(h["home"].x, h["home"].z))

func same(a: Array, b: Array) -> bool:
	return a.size() == b.size() and range(a.size()).all(func(i): return (a[i] as Vector2).distance_to(b[i]) < 0.1)

func ready_ponies() -> Array:
	return w.ponies.list.filter(func(p): return bool(p.get("rideable", false)))

func saved() -> Dictionary:
	w.save_game(false)
	return Savegame.read(w._local_save_path())["data"]

func make_ready(p: Dictionary) -> void:
	p["trust"] = 0.9
	p["tame"] = true
	p["rideable"] = true
	p["feeds"] = 5

## Trockene, flache Stelle rund `dist` m von `from`.
func meadow(world: Node, from: Vector3, dist: float) -> Vector2:
	for r in range(0, 200, 10):
		for k in 48:
			var q := Vector2(from.x, from.z) + Vector2.from_angle(k / 48.0 * TAU) * (dist + r)
			var ok := true
			for o: Vector2 in [Vector2.ZERO, Vector2(12, 0), Vector2(-12, 0), Vector2(0, 12), Vector2(0, -12), Vector2(6, 6), Vector2(-6, -6)]:
				if world.terrain.above_water_at(q.x + o.x, q.y + o.y) < 2.0 or PlayerController.slope_of(world.terrain, q.x + o.x, q.y + o.y) > 0.25:
					ok = false
					break
			if ok:
				return q
	return Vector2(from.x, from.z)

## Platz einer anderen Herde: trocken, flach und mindestens HERD_SEP (150 m) entfernt.
func other_herd(world: Node, from: Vector3) -> Vector2:
	var best := Vector2(from.x, from.z)
	var near := 1e9
	for h: Dictionary in world.ponies.herds:
		var d := flat(h["home"], from)
		if d > 100.0 and d < near:
			near = d
			best = Vector2(h["home"].x + 4.0, h["home"].z)
	return best

## Reiter samt Pony an eine Stelle setzen (der Weg selbst ist nicht Gegenstand, siehe pony_ride_check).
func ride_to(world: Node, q: Vector2) -> void:
	world.player.position = Vector3(q.x, world.terrain.height_at(q.x, q.y), q.y)
	world.player.ride_speed = 0.0

## Floete in 9 m Abstand: [naeher gekommen, groesster Sprung je Bild].
func call_pony(p: Dictionary) -> Array:
	var at: Vector3 = p["pos"]
	w.player.place_at(at.x + 9.0, at.z)
	await secs(0.3)
	w.ponies.lure(w.player.global_position)
	var d0 := flat(p["pos"], w.player.position)
	var jump := 0.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 3000:
		var was: Vector3 = p["pos"]
		await process_frame
		jump = maxf(jump, flat(was, p["pos"]))
	return [d0 - flat(p["pos"], w.player.position), jump]

func big_part() -> void:
	w = await make(["--seed", "1337", "--world", size])
	var h0 := homes()
	var n0: int = w.ponies.list.size()
	var p: Dictionary = w.ponies.list[1]
	make_ready(p)
	var stand: Vector3 = p["pos"]
	var sp: Vector2 = w.terrain.find_spawn()
	var start := Vector3(sp.x, 0, sp.y)
	var far := Vector2(sp.x, sp.y)   # trocken und flach: der Platz der fernsten Herde
	for h: Vector2 in h0:
		if h.distance_to(sp) > far.distance_to(sp):
			far = h
	check("Vorbedingung: Ort ueber 800 m vom Startpunkt", far.distance_to(sp) > 800.0, "%.0f m" % far.distance_to(sp))
	w.player.place_at(far.x, far.y)
	var d := saved()
	await renew(d)
	check("(a) 800 m weiter geladen: dieselben Herden", n0 > 0 and same(h0, homes()) and w.ponies.list.size() == n0, "%d Ponys, %d Herden -> %d Ponys, %d Herden, gleich %s" % [n0, h0.size(), w.ponies.list.size(), homes().size(), same(h0, homes())])
	var r := ready_ponies()
	check("(a) genau das gezaehmte Pony ist zahm", r.size() == 1 and flat(r[0]["pos"], stand) < 1.0, "%d reitbar, Abstand %s m" % [r.size(), "%.1f" % flat(r[0]["pos"], stand) if r.size() > 0 else "-"])
	# Von einer Insel zurueck landet man an der Kueste: die Herden duerfen sich nicht nach dem Landeplatz richten
	w.player.place_at(far.x, far.y)
	w.segments.switch_to(Vector2i(1, 0))
	await secs(0.5)
	w.segments.switch_to(Vector2i.ZERO)
	await secs(0.5)
	var off := flat(w.player.position, start)
	r = ready_ponies()
	check("(a) von der Insel zurueck, 800 m vom Startpunkt: dieselben Herden, das Pony zahm an seiner Stelle", off > 500.0 and same(h0, homes()) and r.size() == 1 and flat(r[0]["pos"], stand) < 1.0, "%.0f m vom Start, gleich %s, %d reitbar" % [off, same(h0, homes()), r.size()])
	# Grenzfall: Spielstand von vor T509 (ohne Herde/Heimat), das zahme Pony stand bei einer Herde, die es jetzt nicht mehr gibt
	var old := d.duplicate(true)
	for s: Dictionary in old["ponies"]["list"]:
		for k in ["herd", "nr", "hx", "hz"]:
			s.erase(k)
	var spot := meadow(w, Vector3(far.x, 0, far.y), 60.0)
	old["ponies"]["list"][1]["x"] = spot.x
	old["ponies"]["list"][1]["z"] = spot.y
	w.ponies.free()
	w._make_ponies()
	w.ponies.restore(old["ponies"])
	r = ready_ponies()
	check("(a) alter Spielstand: das zahme Pony steht noch an seiner Stelle", r.size() == 1 and Vector2(r[0]["pos"].x, r[0]["pos"].z).distance_to(spot) < 1.0, "%d reitbar von %d" % [r.size(), w.ponies.list.size()])

func travel_part() -> void:
	size = "archipel"
	w = await make(["--seed", "1337", "--world", size])
	var p: Dictionary = w.ponies.list[1]
	make_ready(p)
	# (b)
	w.segments.switch_to(Vector2i(1, 0))
	await secs(1.0)
	var away := saved()
	w.segments.switch_to(Vector2i.ZERO)
	await secs(1.0)
	var r := ready_ponies()
	check("(b) Insel hin und zurueck: noch reitbar, Vertrauen >= 0,9", r.size() == 1 and float(r[0]["trust"]) >= 0.89, "%d reitbar" % r.size())
	await renew(away)
	check("(b) in der Fremde geladen: Insel 1/0, dort kein zahmes Pony", w.segments.cur == Vector2i(1, 0) and ready_ponies().is_empty(), str(w.segments.cur))
	w.segments.switch_to(Vector2i.ZERO)
	await secs(1.0)
	r = ready_ponies()
	check("(b) in der Fremde gespeichert, geladen, heimgekehrt: noch reitbar", r.size() == 1, "%d reitbar" % r.size())
	# (c)
	if r.is_empty():
		make_ready(w.ponies.list[1])
		r = ready_ponies()
	p = r[0]
	var herd: Vector3 = p["home"]
	var goal := other_herd(w, herd)
	w.player.place_at(p["pos"].x + 2.0, p["pos"].z)
	w._ride_request(w.ponies.list.find(p))
	await secs(0.3)
	print("CHECK Vorbedingung im Sattel, Wiese gefunden: %.0f m %s" % [goal.distance_to(Vector2(herd.x, herd.z)), "OK" if w.player.riding_pony >= 0 and goal.distance_to(Vector2(herd.x, herd.z)) > 100.0 else "FAIL " + w.ui._flash])
	ride_to(w, goal)
	await secs(0.5)
	await key(KEY_E)
	await secs(0.5)
	check("(c) E: abgestiegen, Pony ueber 100 m von der alten Herde", w.player.riding_pony < 0 and flat(p["pos"], herd) > 100.0, "%.0f m" % flat(p["pos"], herd))
	var c := await call_pony(p)
	check("(c) Floete: es kommt mindestens 2 m naeher, ohne Sprung (< 0,5 m je Bild)", c[0] >= 2.0 and c[1] < 0.5, "%.1f m naeher, groesster Schritt %.2f m" % c)
	# weit weg lassen, dann laden
	var left: Vector3 = p["pos"]
	var d2 := saved()
	await renew(d2)
	r = ready_ponies()
	if r.is_empty():
		check("(c) nach dem Laden noch da", false)
		return
	c = await call_pony(r[0])
	check("(c) nach dem Laden: Floete ohne Sprung, Pony bleibt am Abstellort", c[0] >= 2.0 and c[1] < 0.5 and flat(r[0]["pos"], left) < 15.0, "%.1f m naeher, groesster Schritt %.2f m, %.0f m vom Abstellort" % [c[0], c[1], flat(r[0]["pos"], left)])

func coop_part() -> void:
	var sync := args[args.find("--sync") + 1]
	var direct := args[args.find("--direkt") + 1]
	var line := args[args.find("--leitung") + 1]
	Ponies.test_start_trust = 0.6
	var a := await make(["--seed", "1337", "--hub", direct, "--join-name", "Anna", "--join-pid", "aaaa1111"])
	var b := await make(["--seed", "1337", "--hub", line, "--join-name", "Ben", "--join-pid", "bbbb2222"])
	w = b
	var ok := await until(func(): return a.ponies.hub_mode and b.ponies.hub_mode)
	check("beide am Hub", ok)
	if not ok:
		return
	for x in [a, b]:
		x.player.set_physics_process(false)
		x.inventory.items = {&"fiber": 12}
	var near := func(x: Node, dx: float) -> void:
		var pp: Vector3 = x.ponies.list[0]["pos"]
		x.player.place_at(pp.x + dx, pp.z)
	near.call(b, 2.0)
	near.call(a, 5.0)
	await secs(1.0)
	for k in 5:
		b.hub.send({"t": "pfeed", "i": 0})
		await secs(0.3)
	ok = await until(func(): return bool(b.ponies.list[0].get("rideable", false)) and bool(a.ponies.list[0].get("rideable", false)))
	var mount := func(x: Node, dx: float) -> bool:
		for k in 6:   # ein erschrecktes Pony tritt weg, waehrend man herankommt
			near.call(x, dx)
			await secs(0.25)
			x._ride_request(0)
			if await until(func(): return x.player.riding_pony == 0, 1.0):
				return true
		return false
	var step := func(x: Node) -> void: x.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var cut := func(on: bool) -> void:
		if on:
			FileAccess.open(sync.path_join("cut"), FileAccess.WRITE).store_string("1")
		else:
			DirAccess.remove_absolute(sync.path_join("cut"))
		await until(func(): return b.hub.online != on, 25.0)
	check("Ben sitzt auf", ok and await mount.call(b, 2.0))
	# Abstellen weit weg
	var herd: Vector3 = b.ponies.list[0]["home"]
	var goal := other_herd(b, herd)
	ride_to(b, goal)
	step.call(b)
	a.player.place_at(goal.x + 6.0, goal.y)
	await secs(1.0)
	await until(func(): return flat(a.ponies.list[0]["pos"], b.player.position) < 1.0, 45.0)   # Annas Bild folgt mit 16 m/s
	b._dismount_request()
	await until(func(): return b.player.riding_pony < 0, 4.0)
	# Ein Hieb erschreckt es: es weicht zur Seite - und darf dabei nicht zur alten Herde springen
	near.call(b, 2.0)
	await secs(0.4)
	var at: Vector3 = b.ponies.list[0]["pos"]
	b.hub.send({"t": "phit", "i": 0})
	await secs(2.0)
	var moved := flat(b.ponies.list[0]["pos"], at)
	check("(c) Koop: ueber 100 m entfernt abgestellt, erschreckt: weicht 1 bis 15 m aus, bei beiden gleich", flat(at, herd) > 100.0 and moved > 1.0 and moved < 15.0 and flat(a.ponies.list[0]["pos"], b.ponies.list[0]["pos"]) < 1.0, "%.0f m von der Herde, %.1f m Ausweichen, Anna-Ben %.2f m" % [flat(at, herd), moved, flat(a.ponies.list[0]["pos"], b.ponies.list[0]["pos"])])
	# (d) kurzer Abriss, Pony noch frei: weiterreiten
	check("Ben sitzt wieder auf", await mount.call(b, 2.0))
	await cut.call(true)
	await until(func(): return int(a.ponies.list[0]["rider"]) == 0, 10.0)
	check("(d) Abriss: der Hub gibt den Reiter frei", int(a.ponies.list[0]["rider"]) == 0, "Reiter %d" % a.ponies.list[0]["rider"])
	await cut.call(false)
	ok = await until(func(): return int(a.ponies.list[0]["rider"]) == b.hub.my_id, 6.0)
	await secs(4.0)
	check("(d) wieder verbunden, Pony war frei: Ben reitet weiter, auch fuer Anna", ok and b.player.riding_pony == 0 and int(a.ponies.list[0]["rider"]) == b.hub.my_id, "Reiter bei Anna %d, Ben ist %d" % [a.ponies.list[0]["rider"], b.hub.my_id])
	# (d) Abriss, Anna steigt inzwischen auf
	await cut.call(true)
	await until(func(): return int(a.ponies.list[0]["rider"]) == 0, 10.0)
	check("(d) Anna nimmt das freie Pony", await mount.call(a, 1.5))
	await cut.call(false)
	await secs(3.0)
	check("(d) Ben wieder da: nur Anna sitzt darauf", a.player.riding_pony == 0 and b.player.riding_pony < 0, "Anna %d, Ben %d" % [a.player.riding_pony, b.player.riding_pony])
	check("(d) Ben kann wieder ernten und bauen", not b.gathering.blocked and not b.builder.blocked)
	a._dismount_request()
	await until(func(): return a.player.riding_pony < 0, 4.0)
	# (d) Niederlage im Sattel
	check("Ben sitzt zum dritten Mal auf", await mount.call(b, 2.0))
	b.player.set_physics_process(true)
	PlayerSettings.set_bool("pvp", true)
	for k in 40:
		if b.pvp.down_t >= 0.0:
			break
		b.vitals.invuln = 0.0   # die Schonzeit zwischen zwei Treffern ist nicht Gegenstand
		b.pvp.take_hit("Anna")
	check("Ben ist besiegt", b.pvp.down_t >= 0.0, "PvP %s, Herzviertel %d" % [PlayerSettings.get_bool("pvp"), b.vitals.quarters])
	await until(func(): return b.pvp.down_t < 0.0, 20.0)
	await secs(1.5)
	check("(d) nach der Niederlage: abgestiegen, Reiter bei beiden frei", b.player.riding_pony < 0 and int(a.ponies.list[0]["rider"]) == 0 and int(b.ponies.list[0]["rider"]) == 0)
	check("(d) nach der Niederlage: Ernten und Bauen frei, ohne ein Menue zu oeffnen", not b.gathering.blocked and not b.builder.blocked)

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	args = OS.get_cmdline_user_args()
	if args.has("--koop"):
		await coop_part()
	elif args.has("--welt10"):
		await big_part()
	else:
		await travel_part()
	print("ENDE")
	quit(1 if fails > 0 else 0)
