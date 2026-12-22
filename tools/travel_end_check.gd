extends SceneTree

## T506: Ohnmacht, PvP-Niederlage und Heimstein beenden jede Fortbewegung; im Hoehlengang gespeichert = im Gang geladen. Welt klein, Seed 1337.
## Aufsteigen, Klettern, Sitzen, Heimsprung laufen ueber echte Tasten, danach laeuft das Spiel mit echten Physikschritten weiter.
## (a) Boot, (b) Sattel, (c) Heimstein aus der Hoehle, (d) Spielstand im Gang, (e) Boot auf fremder Insel, (f) Schlitten/Leiter/Flug.
## Grenzfaelle: Ohnmacht in der Hoehle, im Stuhl, waehrend des Heimstein-Wirbels; alter Spielstand ohne Hoehlenfeld; Speichern UEBER dem Gang.

var fails := 0
var w: Node
var p: PlayerController
var f: HeightField
var b: Builder
var bed := Vector3.ZERO
var bed_mid := Vector3.ZERO   ## Mitte des Betts (der Aufwachpunkt `bed` liegt davor)
var _uid := 7000

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

## s Sekunden echte Physik.
func play(s: float) -> void:
	var to := Engine.get_physics_frames() + int(s * Engine.physics_ticks_per_second)
	while Engine.get_physics_frames() < to:
		await physics_frame

func key(k: Key, down: bool, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	ev.shift_pressed = shift
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key, shift := false) -> void:
	key(k, true, shift)
	await frames(2)
	key(k, false, shift)
	await frames(2)

func world(save: Dictionary) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	w.pending_save = save
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	refs()
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	w.weather.force(&"clear", 1.0)
	w.weather.set_process(false)
	return true

func refs() -> void:
	p = w.player
	f = w.terrain
	b = w.builder
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED

func drop() -> void:
	root.remove_child(w)
	w.free()
	await frames(3)

func ground(q: Vector2) -> Vector3:
	return Vector3(q.x, f.height_at(q.x, q.y), q.y)

func far2(a: Vector3, c: Vector3) -> float:
	return Vector2(a.x - c.x, a.z - c.z).length()

func look(at: Vector3) -> void:
	p.yaw = atan2(-(at.x - p.position.x), -(at.z - p.position.z))
	p.rotation.y = p.yaw
	p.pitch = -0.2
	p.camera.rotation.x = p.pitch

func piece(id: StringName, at: Vector3) -> int:
	_uid += 1
	b.pieces.append({"uid": _uid, "id": id, "pos": at, "rot": 0, "supported": true})
	b._spawn_node(b.piece_by_uid(_uid))
	return _uid

## Ebener, trockener, baumfreier Platz; `lo`..`hi` = Abstand vom Startpunkt.
func flat(lo: float, hi: float) -> Vector2:
	var c := f.find_spawn()
	var best := c
	var bs := 1e9
	for r in range(int(lo), int(hi), 5):
		for k in 24:
			var q := c + Vector2.from_angle(k * TAU / 24.0) * r
			if f.above_water_at(q.x, q.y) < 2.0 or w.vegetation.push_out(q, 3.0).distance_to(q) > 0.01:
				continue
			var a := 1e9
			var z := -1e9
			for d: Vector2 in [Vector2.ZERO, Vector2(5, 0), Vector2(-5, 0), Vector2(0, 5), Vector2(0, -5)]:
				a = minf(a, f.height_at(q.x + d.x, q.y + d.y))
				z = maxf(z, f.height_at(q.x + d.x, q.y + d.y))
			if z - a < bs:
				bs = z - a
				best = q
	return best

## Tiefes Wasser am Ufer, moeglichst weit weg vom Bett.
func shore() -> Vector2:
	var half := int(f.config.size_m * 0.5) - 20
	for gx in range(-half, half, 6):
		for gz in range(-half, half, 6):
			if w.boats.depth_at(gx, gz) < 1.0 or far2(Vector3(gx, 0, gz), bed) < 60.0:
				continue
			if not w.boats.exit_spot(Vector3(gx, 0, gz)).is_empty():
				return Vector2(gx, gz)
	return Vector2(INF, INF)

## Boot ans Ufer, mit E einsteigen.
func into_boat(uid: int) -> Vector3:
	var q := shore()
	var at := Vector3(q.x, f.water_surface_at(q.x, q.y), q.y)
	w.boats.add(uid, at, 0.0)
	p.position = at + Vector3(1.2, 0, 0)
	p.velocity = Vector3.ZERO
	look(at)
	await frames(3)
	await tap(KEY_E)
	return at

func faint() -> void:
	w.vitals.drain(99)

func at_bed(tag: String) -> void:
	var d := far2(p.position, bed)
	check(tag + " nach 1 s am Bett", d < 1.0 and absf(p.position.y - bed.y) < 0.6, "%.1f m daneben, Hoehe %+.2f m" % [d, p.position.y - bed.y])

## Jeder Fall beginnt zu Fuss, auch wenn der vorige (alter Stand) den Spieler im Boot oder Sattel gelassen hat: sonst zaehlt die Gegenprobe Folgefehler.
func afoot() -> void:
	p.riding = -1
	p.sledding = -1
	if p.riding_pony >= 0:
		w._end_ride()
	p.riding_pony = -1
	p.gliding = false
	if p.sitting_on >= 0:
		p.stand_at(p.position)
	p.on_ladder = -1
	p.swimming = false
	p.velocity = Vector3.ZERO
	w.caves.leave()
	w.waystone.whirl_t = -1.0
	w.waystone.cooldown = 0.0
	w.vitals.quarters = w.vitals.max_quarters()

## Danach normal zu Fuss: 1 s W bewegt den Spieler frei. Am Bett: vom Bett weg (es ist fest, der Blick kommt noch vom vorigen Ort).
func walks(tag: String, away := Vector3.INF) -> void:
	var from := p.position
	if away.is_finite():
		var to_mid := Vector2(away.x - from.x, away.z - from.z)
		print("INFO %s Blick beim Aufwachen %.0f Grad neben der Bettmitte" % [tag, rad_to_deg(absf(Vector2(-sin(p.yaw), -cos(p.yaw)).angle_to(to_mid)))])
		look(from * 2.0 - away)
	key(KEY_W, true)
	await play(1.0)
	key(KEY_W, false)
	var d := far2(p.position, from)
	check(tag + " danach zu Fuss unterwegs (1 s W: 2 bis 8 m)", d > 2.0 and d < 8.0, "%.1f m" % d)

func walk_to(tgt: Vector2, secs := 40.0) -> bool:
	var to := Engine.get_physics_frames() + int(secs * Engine.physics_ticks_per_second)
	key(KEY_W, true)
	var ok := false
	while Engine.get_physics_frames() < to and not ok:
		look(Vector3(tgt.x, 0, tgt.y))
		await physics_frame
		ok = Vector2(p.position.x, p.position.z).distance_to(tgt) < 0.6
	key(KEY_W, false)
	await play(0.3)
	return ok

func home_cave() -> Dictionary:
	for c: Dictionary in w.caves.caves:
		if c.get("home", false):
			return c
	return {}

## Zu Fuss durch die Tuer bis t Meter in den Gang.
func into_cave(t: float) -> Vector3:
	var c := home_cave()
	var m: Dictionary = c["segs"][0]
	var d: Vector2 = m["d"]
	var mouth: Vector3 = c["mouth"]
	p.position = ground(Vector2(mouth.x - d.x * 4.0, mouth.z - d.y * 4.0))
	p.velocity = Vector3.ZERO
	await play(0.2)
	await walk_to(w.caves.call("_xz", m, t, 0.0))
	return p.position

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	if not await world({}):
		return
	await play(0.5)
	# Bett, Stuhl, Leiter, Heimstein auf ebenem Platz
	var spot := flat(20.0, 120.0)
	b.spawn_bed = piece(&"bed", ground(spot))
	bed = b.wake_point(Vector3.ZERO)
	bed_mid = ground(spot)
	var pack: Vector3 = ground(flat(130.0, 260.0))   # Platz fuer Pony, Schlitten, Stuhl, Leiter
	check("Aufbau: Bett und zweiter Platz", far2(pack, bed) > 20.0, "%.0f m auseinander" % far2(pack, bed))

	# (a) Boot
	var boat_at: Vector3 = await into_boat(501)
	check("(a) E steigt ins Boot", p.riding == 501, "riding %d" % p.riding)
	faint()
	await play(1.0)
	at_bed("(a) Boot:")
	check("(a) Boot bleibt am Ufer, niemand sitzt darin", p.riding < 0 and far2(w.boats.by_uid(501)["pos"], boat_at) < 1.5, "riding %d, Boot %.1f m versetzt" % [p.riding, far2(w.boats.by_uid(501)["pos"], boat_at)])
	await walks("(a)", bed_mid)

	afoot()
	# (b) Sattel
	var pony: Dictionary = w.ponies.list[0]
	w.ponies.set_process(false)
	pony["pos"] = pack
	pony["trust"] = 0.9
	pony["tame"] = true
	pony["feeds"] = 5
	pony["rideable"] = true
	p.place_at(pack.x + 1.2, pack.z)
	w._ride_request(0)
	await play(0.5)
	check("(b) im Sattel", p.riding_pony == 0 and w.gathering.blocked and w.builder.blocked, "riding_pony %d" % p.riding_pony)
	var pony_at: Vector3 = pony["pos"]
	faint()
	await play(1.0)
	at_bed("(b) Sattel:")
	check("(b) Pony bleibt am Ort", p.riding_pony < 0 and far2(pony["pos"], pony_at) < 1.0, "riding_pony %d, Pony %.1f m versetzt" % [p.riding_pony, far2(pony["pos"], pony_at)])
	await tap(KEY_B)
	var building: bool = b.active
	if building:
		await tap(KEY_B)
	check("(b) Bauen (Taste B) und Ernten gehen sofort", building and not w.gathering.blocked and not b.blocked, "Baumodus %s, Ernten gesperrt %s" % [building, w.gathering.blocked])
	b.active = false

	afoot()
	# Stuhl
	var chair := piece(&"chair", pack + Vector3(4, 0, 0))
	w.seat.sit(chair)
	await play(0.3)
	check("Stuhl: sitzt", p.sitting_on == chair)
	faint()
	await play(1.0)
	at_bed("Stuhl:")
	await walks("Stuhl:", bed_mid)

	afoot()
	# (f) Schlitten: Heimsprung verweigert, Ohnmacht beendet ihn
	var ws: Waystone = w.waystone
	var stone := ground(flat(60.0, 125.0))
	var su := piece(&"waystone", stone)
	w.inventory.items[Waystone.SHARD] = 1
	ws.bind(su)
	w.weather.snow_cover = 0.9
	p.place_at(pack.x + 1.0, pack.z + 6.0)
	w.sleds.add(601, ground(Vector2(pack.x, pack.z + 6.0)), 0.0)
	look(w.boats.by_uid(601)["pos"])
	await frames(3)
	await tap(KEY_E)
	check("(f) E setzt auf den Schlitten", p.sledding == 601, "sledding %d" % p.sledding)
	await tap(KEY_R, true)
	check("(f) Heimstein auf dem Schlitten: verweigert, kein Wirbel", ws.whirl_t < 0.0, "Grund '%s'" % ws.block_reason())
	ws.whirl_t = -1.0
	faint()
	await play(1.0)
	at_bed("(f) Schlitten:")
	w.weather.snow_cover = 0.0
	afoot()
	# Leiter
	var lad := piece(&"ladder", pack + Vector3(-5, 0, 0))
	p.place_at(pack.x - 5.0, pack.z + 0.5)
	look(pack + Vector3(-5, 0, 0))
	key(KEY_W, true)
	await play(0.8)
	key(KEY_W, false)
	check("(f) haengt an der Leiter", p.on_ladder == lad, "on_ladder %d" % p.on_ladder)
	await tap(KEY_R, true)
	check("(f) Heimstein an der Leiter: verweigert, kein Wirbel", ws.whirl_t < 0.0, "Grund '%s'" % ws.block_reason())
	ws.whirl_t = -1.0
	faint()
	await play(1.0)
	at_bed("(f) Leiter:")
	afoot()
	# Flug: Ohnmacht in 40 m Hoehe
	w.weather.wind = 0.0
	p.position = pack + Vector3(0, 40, 0)
	p.start_glide()
	await play(0.5)
	await tap(KEY_R, true)
	check("(f) Heimstein im Flug: verweigert", ws.whirl_t < 0.0 and p.gliding, "Grund '%s'" % ws.block_reason())
	var under := p.position
	var lying: int = w.pois.glider_drops.size()
	faint()
	await play(1.0)
	at_bed("(f) Flug:")
	var dr: Array = w.pois.glider_drops
	check("(f) der Drachen liegt unter der Absturzstelle am Boden", dr.size() == lying + 1 and far2(dr[-1], under) < 3.0 and absf(dr[-1].y - f.height_at(dr[-1].x, dr[-1].z)) < 0.1, "%d neu" % (dr.size() - lying))

	afoot()
	# Ohnmacht waehrend des Wirbels
	p.place_at(pack.x + 8.0, pack.z)
	await tap(KEY_R, true)
	await play(0.4)
	var whirling := ws.whirl_t >= 0.0
	faint()
	await play(2.5)
	check("Wirbel lief", whirling)
	at_bed("Ohnmacht im Wirbel:")
	ws.cooldown = 0.0
	ws.whirl_t = -1.0

	afoot()
	# (c) Heimstein aus der Hoehle
	var in_at: Vector3 = await into_cave(8.0)
	check("(c) steht im Gang", w.caves.inside and f.height_at(in_at.x, in_at.z) - in_at.y > 1.0, "Gelaende %.1f m darueber" % (f.height_at(in_at.x, in_at.z) - in_at.y))
	await tap(KEY_R, true)
	check("(c) Wirbel beginnt", ws.whirl_t >= 0.0, "Grund '%s'" % ws.block_reason())
	await play(Waystone.WHIRL_S + 2.0)
	var front := Waystone.front_point(stone, 0)
	check("(c) 2 s nach dem Sprung vor dem Stein, nicht in der Hoehle", far2(p.position, front) < 1.0 and not w.caves.inside, "%.1f m daneben, inside %s" % [far2(p.position, front), w.caves.inside])
	await walks("(c)")
	w.caves.leave()
	await into_cave(8.0)
	var was: bool = w.caves.inside
	faint()
	await play(1.0)
	check("Hoehle: war drinnen, nach der Ohnmacht draussen", was and not w.caves.inside, "%s -> %s" % [was, w.caves.inside])
	at_bed("Hoehle:")
	w.caves.leave()

	afoot()
	# (e) fremde Insel: Boot, dann Niederlage
	w.segments.force_switch(Vector2i(1, 0))
	await frames(5)
	refs()
	var there: Vector3 = await into_boat(502)
	check("(e) auf 1_0 im Boot", p.riding == 502 and w.segments.cur == Vector2i(1, 0), "riding %d" % p.riding)
	there = w.boats.by_uid(502)["pos"]
	w.wake_home()
	await play(1.0)
	refs()
	var sp := f.find_spawn()
	check("(e) zu Hause am Startpunkt, nicht im Boot", w.segments.cur == Vector2i.ZERO and p.riding < 0 and far2(p.position, ground(sp)) < 1.0, "%.1f m daneben, 502 hier: %s" % [far2(p.position, ground(sp)), not w.boats.by_uid(502).is_empty()])
	check("(e) Boot ist nicht mitgefahren", w.boats.by_uid(502).is_empty())
	w.segments.force_switch(Vector2i(1, 0))
	await frames(5)
	refs()
	var bb: Dictionary = w.boats.by_uid(502)
	check("(e) Boot liegt noch an seinem Ort auf 1_0", not bb.is_empty() and far2(bb["pos"], there) < 0.5, "%.1f m versetzt" % (far2(bb["pos"], there) if not bb.is_empty() else INF))
	w.segments.force_switch(Vector2i.ZERO)
	await frames(5)
	refs()

	# (d) im Gang speichern
	var gp: Vector3 = await into_cave(10.0)
	check("(d) 10 m im Gang", w.caves.inside, "Gelaende %.1f m darueber" % (f.height_at(gp.x, gp.z) - gp.y))
	var text := JSON.stringify(w.save_dict())
	p.position = ground(Vector2(gp.x, gp.z))   # auf dem Berg genau ueber dem Gang
	w.caves.leave()
	await play(0.3)
	var above := JSON.stringify(w.save_dict())
	var above_y := p.position.y
	await drop()
	for old: bool in [false, true]:
		var tag := "(d) alter Spielstand ohne Feld:" if old else "(d) geladen:"
		var d: Dictionary = JSON.parse_string(text)
		if old:
			(d["player"] as Dictionary).erase("cave")
		if not await world(d):
			return
		await play(1.0)
		check(tag + " nach 1 s auf der Hoehe des Gangs", absf(p.position.y - gp.y) < 0.3 and far2(p.position, gp) < 0.5, "%+.2f m, %.2f m versetzt" % [p.position.y - gp.y, far2(p.position, gp)])
		if not old:
			var c := home_cave()
			var dd: Vector2 = c["segs"][0]["d"]
			var mouth: Vector3 = c["mouth"]
			var out := await walk_to(Vector2(mouth.x - dd.x * 3.0, mouth.z - dd.y * 3.0))
			check(tag + " zur Tuer hinaus", out and not w.caves.inside, "%s, inside %s" % [out, w.caves.inside])
		await drop()
	if not await world(JSON.parse_string(above)):
		return
	await play(1.0)
	check("(d) UEBER dem Gang gespeichert: bleibt auf dem Berg", not w.caves.inside and absf(p.position.y - above_y) < 0.5, "%+.2f m, inside %s" % [p.position.y - above_y, w.caves.inside])
	print("TRAVEL-END %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
