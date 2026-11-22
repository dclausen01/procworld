extends SceneTree

## T95: Speichern/Laden in der 10-km-Welt in der echten Szene. Welt 1: Spieler 3 km vom Start, 20 Knoten ernten, Spielstand im Speicher erfassen.
## Welt 2 (neue Instanz) laedt diesen Stand: Position, Erntezustand, Ladezeit, Speicher.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"archipel_gross")
	var w1 = load("res://scenes/world.tscn").instantiate()
	w1.config = cfg
	root.add_child(w1)
	for i in 3:
		await process_frame
	print("METRIC welt1 load_ms ", w1.load_ms)
	var f: HeightField = w1.terrain
	w1.player.set_physics_process(false)
	var spot := Vector2.ZERO
	for r in range(0, 1500, 40):
		for k in 24:
			var x := snappedf(3000.0 + cos(k / 24.0 * TAU) * r, 2.0)
			var z := snappedf(-1500.0 + sin(k / 24.0 * TAU) * r, 2.0)
			if f.height_at(x, z) > f.water_level + 5.0 and spot == Vector2.ZERO:
				spot = Vector2(x, z)
	w1.player.place_at(spot.x, spot.y)
	w1.vegetation.update_tiles(w1.player.position, true)
	var g: Gathering = w1.gathering
	var keys := {}
	for id in g.kinds.size():
		if keys.size() >= 20:
			break
		if g.kinds[id] != &"" and g.positions[id].distance_to(w1.player.position) < 150.0:
			w1.inventory.items.clear()
			if g.harvest_id(id) >= 0:
				keys[g.keys[id]] = true
	g.advance(10.0)
	w1.inventory.items = {&"wood": 12, &"stone": 3}
	var pos1: Vector3 = w1.player.position
	var d := Savegame.parse(Savegame.to_text(Savegame.capture(w1.config, w1.player, w1.time_of_day, w1.inventory, w1.builder, w1.gathering, w1.pois, w1.quest, w1.weather, w1.hand, w1.explore_map, w1.boats)))
	check("T95 Spielstand in 10-km-Welt erfasst", d["ok"] and keys.size() == 20 and d["data"]["gathering"]["regrow_keys"].size() == 20, "%d Nachwuchs-Eintraege, Spieler bei %s" % [d["data"]["gathering"]["regrow_keys"].size() if d["ok"] else -1, str(pos1)])
	w1.queue_free()
	await frames(3)
	var cfg2 := WorldConfig.new()
	Savegame.adopt_gen(d["data"], cfg2)   # wie das Startmenue bei "Fortsetzen"
	var w2 = load("res://scenes/world.tscn").instantiate()
	w2.config = cfg2
	w2.pending_save = d["data"]
	root.add_child(w2)
	for i in 3:
		await process_frame
	check("T95 Weltform aus dem Spielstand (10 km)", w2.config.size_m == 10000.0 and w2.terrain.lazy, "size_m %.0f, lazy %s" % [w2.config.size_m, w2.terrain.lazy])
	print("METRIC welt2 load_ms ", w2.load_ms, " mem_static_mb ", "%.1f" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	check("T95 Laden unter 10 s", w2.load_ms < 10000, "%d ms" % w2.load_ms)
	check("T95 Position (+-0,5 m)", w2.player.position.distance_to(pos1) <= 0.5, "%.3f m Abweichung" % w2.player.position.distance_to(pos1))
	var g2: Gathering = w2.gathering
	var n := 0
	for i in g2.kinds.size():
		if g2.kinds[i] != &"" and g2.regrow_at[i] > g2.clock and keys.has(g2.keys[i]):
			n += 1
	check("T95 Erntezustand: 20 Knoten wachsen nach", n == 20, "%d von 20 (geparkt %d)" % [n, g2._parked.size()])
	check("T95 Inventar identisch", w2.inventory.items == {&"wood": 12, &"stone": 3}, str(w2.inventory.items))
	quit(1 if fails > 0 else 0)
