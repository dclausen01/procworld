extends SceneTree

## T510: Flugdrachen und Feuerdrache. (a) Speichern im Flug (echte Taste E, 2 s Physik), Weiterfliegen, Laden; Grenzfall ueber dem Meer.
## (b) besiegter Feuerdrache: 301 s ohne Laden und Inselwechsel. (c) zwei Drachen bzw. Schlitten im Gepaeck: Auslegen nimmt genau einen.
var fails := 0
var w: Node
var p: PlayerController
var g: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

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

func make(seed_v: String, save := {}) -> bool:
	if w != null:
		w.queue_free()
		await process_frame
		await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", seed_v])
	if not save.is_empty():
		w.pending_save = save
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	w._autosave_t = -1e12
	p = w.player
	g = w.glider
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	return true

func saved() -> Dictionary:
	w.save_game(false)
	return Savegame.read(w._local_save_path())["data"]

## Startplatz mit dem groessten Gefaelle nach -Z (Blick 0), damit der Flug 2 s sicher traegt.
func launch_spot() -> Vector3:
	var pk: Vector3 = w.terrain.peak
	var best := Vector3.INF
	var most := 0.0
	for r in range(0, 400, 4):
		for k in 24:
			var q := Vector2(pk.x, pk.z) + Vector2.from_angle(TAU * k / 24.0) * r
			var a := Vector3(q.x, 0, q.y - Glider.PLACE_AHEAD)
			a.y = w.terrain.height_at(a.x, a.z)
			var fall: float = a.y - w.terrain.height_at(a.x, a.z - 40.0)
			if g.can_start(a, 0.0) and fall > most and w.terrain.above_water_at(a.x, a.z) > 1.0 and PlayerController.slope_of(w.terrain, a.x, a.z) < 0.6:
				most = fall
				best = Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y)
	print("INFO Startplatz: %.0f m Gefaelle auf 40 m" % most)
	return best

func near(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func flight() -> void:
	if not await make("1337"):
		return check("Welt", false)
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.weather.force_wind(0.0)
	# (c) zwei im Gepaeck
	var at := launch_spot()
	p.place_at(at.x, at.z)
	p.yaw = 0.0
	p.rotation.y = 0.0
	w.inventory.items[&"drachen"] = 2
	g.place_carried()
	check("(c) zwei Flugdrachen, einen ausgelegt: einer bleibt im Gepaeck", w.inventory.count(&"drachen") == 1 and g._drops.size() == 1, "Gepaeck %d, liegend %d" % [w.inventory.count(&"drachen"), g._drops.size()])
	w.inventory.items[&"drachen"] = 0
	w.inventory.items[&"schlitten"] = 2
	var put: bool = w.sleds.place_carried()
	check("(c) zwei Schlitten, einen ausgelegt: einer bleibt im Gepaeck", put and w.inventory.count(&"schlitten") == 1, "Gepaeck %d" % w.inventory.count(&"schlitten"))
	w.inventory.items[&"schlitten"] = 0
	for b in w.sleds.all().duplicate():
		w.sleds.pick_up(int(b["uid"]))
	w.inventory.items[&"schlitten"] = 0
	w.inventory.items[&"drachen"] = 0
	# (a) echte Taste, 2 s fliegen
	p.place_at(at.x, at.z)
	p.yaw = 0.0
	p.rotation.y = 0.0
	await secs(0.5)
	w.interact.resolve()
	print("INFO Hinweis '%s'" % w.interact.hint)
	await key(KEY_E)
	print("INFO nach E: fliegt %s, Meldung '%s'" % [p.gliding, w.ui._flash])
	await secs(2.0)
	var up: float = p.position.y - w.terrain.height_at(p.position.x, p.position.z)
	check("(a) E: Flug laeuft nach 2 s noch", p.gliding and up > 1.0, "%.1f m ueber Grund" % up)
	var d := saved()
	var here := p.position
	check("(a) Speichern unterbricht den Flug nicht, nichts liegt doppelt", p.gliding and w.pois.glider_drops.is_empty(), "liegend %d" % w.pois.glider_drops.size())
	# Grenzfall: ueber dem Meer
	var sea := Vector2.INF
	for r in range(100, 1400, 20):
		for k in 24:
			var q := Vector2.from_angle(TAU * k / 24.0) * r
			if sea == Vector2.INF and w.terrain.water_surface_at(q.x, q.y) - w.terrain.height_at(q.x, q.y) > 4.0:
				sea = q
	p.position = Vector3(sea.x, w.terrain.water_surface_at(sea.x, sea.y) + 30.0, sea.y)
	var d_sea := saved()
	g.abandon()
	check("(a) nach der Landung genau ein Drachen", w.pois.glider_drops.size() == 1, str(w.pois.glider_drops.size()))
	if not await make("1337", d):
		return check("Laden", false)
	await secs(1.0)
	up = p.position.y - w.terrain.height_at(p.position.x, p.position.z)
	var dist := near(g._drops[0].position, here) if g._drops.size() > 0 else 1e9
	check("(a) im Flug gespeichert, geladen: Drachen liegt da, Spieler steht daneben am Boden", g._drops.size() == 1 and dist < 1.0 and near(p.position, here) < 1.5 and absf(up) < 0.5 and not p.gliding, "liegend %d, %.1f m vom Speicherort, Spieler %.2f m ueber Grund" % [g._drops.size(), dist, up])
	await key(KEY_NONE)
	w.interact.resolve()
	w.interact.press(true)
	await secs(0.3)
	check("(a) Shift+E nimmt ihn wieder auf", w.inventory.count(&"drachen") == 1 and g._drops.is_empty(), "Gepaeck %d" % w.inventory.count(&"drachen"))
	if not await make("1337", d_sea):
		return check("Laden Meer", false)
	await secs(1.0)
	var surf: float = w.terrain.water_surface_at(sea.x, sea.y)
	check("(a) ueber dem Meer gespeichert: Drachen schwimmt, Spieler an der Oberflaeche", g._drops.size() == 1 and absf(g._drops[0].position.y - surf) < 0.3 and absf(p.position.y - surf) < 2.0 and p.swimming, "Drachen %+.1f m, Spieler %+.1f m zum Wasser, schwimmt %s" % [(g._drops[0].position.y if g._drops.size() > 0 else 0.0) - surf, p.position.y - surf, p.swimming])

func dragon() -> void:
	if not await make("1"):
		return check("Welt", false)
	var seg := Vector2i(99, 99)
	for i in range(-3, 4):
		for j in range(-3, 4):
			if seg.x == 99 and w.segments.island_type(Vector2i(i, j)) == &"vulkan":
				seg = Vector2i(i, j)
	w.segments.force_switch(seg)
	await secs(0.5)
	var cs: Creatures = w.creatures
	cs.process_mode = Node.PROCESS_MODE_DISABLED
	var idx := -1
	for i in cs.list.size():
		if Dragon.is_dragon(cs.list[i]):
			idx = i
	if idx < 0:
		return check("Feuerdrache vorhanden", false)
	var wins := [0]
	cs.hit_landed.connect(func(i, killed, _pos): wins[0] += 1 if killed and i == idx else 0)
	var cr: Dictionary = cs.list[idx]
	var strike := func() -> void:
		for k in 24:
			if cr["state"] == &"dead":
				return
			cr["hp"] = 1.0
			var o: Vector3 = cr["pos"] + Vector3(cos(k * TAU / 24.0) * 2.0, 1.5, sin(k * TAU / 24.0) * 2.0)
			cs.player_strike(o, ((cr["pos"] as Vector3) + Vector3(0, 1.5, 0) - o).normalized(), 5)
	strike.call()
	check("(b) Feuerdrache besiegt", cr["state"] == &"dead" and wins[0] == 1, "%s, Siege %d" % [cr["state"], wins[0]])
	var far: Vector3 = cr["pos"] + Vector3(60, 0, 0)
	for k in 3010:
		cs.advance(0.1, far)
	strike.call()
	check("(b) 301 s spaeter: noch tot, kein zweiter Sieg", cr["state"] == &"dead" and wins[0] == 1, "%s, Siege %d" % [cr["state"], wins[0]])

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	if OS.get_cmdline_user_args().has("--feuer"):
		await dragon()
	else:
		await flight()
	print("ENDE")
	quit(1 if fails > 0 else 0)
