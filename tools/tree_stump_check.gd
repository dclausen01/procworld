extends SceneTree

## T514: Gefaellte Baeume sind kein Hindernis mehr. Kopflos; je Lauf eine Welt (--world archipel = Kachelwelt, klein = eine Insel).
## Baum mit E faellen, dann mit W durch die alte Stammstelle laufen; in der Kachelwelt auch nach Entladen und Laden der Kachel und nach dem Nachwachsen.
## Gegenprobe alter Stand: Kachelwelt rot (Radius unveraendert, der Spieler laeuft aussen herum), klein gruen.

var fails := 0
var w: Node
var p: Node
var v: Node
var g: Gathering

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func phys(n: int) -> void:
	for i in n:
		await physics_frame

## Stammradius, mit dem die Kollision rechnet (-1: Kachel nicht geladen).
func radius(h: int) -> float:
	if h >> Vegetation.TILE_SHIFT == 0:
		return v._tree_radius[h]
	var t: Dictionary = v._by_idx.get(h >> Vegetation.TILE_SHIFT, {})
	return -1.0 if t.is_empty() else float(t["radius"][h & Vegetation.HANDLE_MASK])

func stand(at: Vector3, dist: float) -> void:
	p.position = Vector3(at.x, w.terrain.height_at(at.x, at.z + dist) + 0.05, at.z + dist)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.pitch = -0.15
	p.camera.rotation.x = -0.15
	await phys(5)

## Von 2,2 m davor mit W geradeaus: kleinster Abstand zur Stammmitte (waagerecht) und seitliche Ablenkung.
func walk_through(at: Vector3) -> Array:
	await stand(at, 2.2)
	var near := INF
	var side := 0.0
	key(KEY_W, true)
	for i in 180:
		await physics_frame
		near = minf(near, Vector2(p.position.x - at.x, p.position.z - at.z).length())
		side = maxf(side, absf(p.position.x - at.x))
		if p.position.z < at.z - 1.5:
			break
	key(KEY_W, false)
	await phys(5)
	return [near, side, p.position.z < at.z - 1.0]

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	var world: String = a[a.find("--world") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", world])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	v = w.vegetation
	g = w.gathering
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	await phys(30)
	# freistehender Baum auf ebenem Boden, nahe am Spieler
	var best := -1
	var best_d := INF
	for id in g.kinds.size():
		if g.kinds[id] != &"wood" or not g.is_ready(id):
			continue
		var q: Vector3 = g.positions[id]
		var d: float = Vector2(q.x - p.position.x, q.z - p.position.z).length()
		if d > 160.0 or d >= best_d or radius(g.indices[id]) < 0.12:
			continue
		var ok := true
		for z in [-2.0, -1.0, 1.0, 2.2]:
			ok = ok and absf(w.terrain.height_at(q.x, q.z + z) - w.terrain.height_at(q.x, q.z)) < 0.35 * absf(z) and w.terrain.height_at(q.x, q.z + z) > w.terrain.water_level + 0.5
			ok = ok and (v.push_out(Vector2(q.x, q.z + z), 0.35) - Vector2(q.x, q.z + z)).length() < 0.001
		if ok:
			best = id
			best_d = d
	check("freistehender Baum gefunden", best >= 0)
	if best < 0:
		return done()
	var at: Vector3 = g.positions[best]
	var h: int = g.indices[best]
	var tiled: bool = h >> Vegetation.TILE_SHIFT != 0
	check("Welt %s: %s" % [world, "Kachelwelt" if tiled else "ohne Kacheln"], tiled == (world != "klein"))
	var r0 := radius(h)
	var before := await walk_through(at)
	check("stehender Baum haelt auf", before[0] >= r0 + 0.2, "Radius %.2f, naechster Punkt %.2f m" % [r0, before[0]])

	# ---- faellen
	await stand(at, 1.4)
	var wood: int = w.inventory.count(&"wood")
	key(KEY_E, true)
	for i in 900:   # E halten, bis der Baum faellt (Loslassen bricht ab)
		await physics_frame
		if not g.is_ready(best):
			break
	key(KEY_E, false)
	check("mit E gefaellt, Holz im Gepaeck", not g.is_ready(best) and w.inventory.count(&"wood") > wood, "+%d Holz" % (w.inventory.count(&"wood") - wood))
	check("Stammradius danach 0", radius(h) == 0.0, "%.2f -> %.2f" % [r0, radius(h)])
	var after := await walk_through(at)
	check("W fuehrt gerade durch die alte Stammstelle", after[2] and after[0] <= 0.1 and after[1] <= 0.1, "naechster Punkt %.2f m, seitlich %.2f m" % [after[0], after[1]])

	# ---- Kachel weg und wieder da
	if tiled:
		var tile: Dictionary = v._by_idx[h >> Vegetation.TILE_SHIFT]
		var tk: Vector2i = tile["key"]
		var gk: int = g.keys[best]
		v.unload_tile(tk)
		v.load_tile(tk)
		best = g.id_of_key(gk)
		h = g.indices[best]
		check("Kachel neu geladen: weiter gefaellt, Radius 0", not g.is_ready(best) and radius(h) == 0.0, "%.2f" % radius(h))
	# ---- nachgewachsen
	g.advance(g.regrow_at[best] - g.clock + 1.0)
	check("nachgewachsen: der Stamm ist wieder fest", g.is_ready(best) and absf(radius(h) - r0) < 0.001, "%.2f" % radius(h))
	done()

func done() -> void:
	print("BAUMSTAMM %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)
