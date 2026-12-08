extends SceneTree

## T371: Binnenseen in grossen Welten. Teile (Argument):
##   daten:   Seeds/Segmente gross: Anzahl, Flaeche, Tiefe, Wasser steht (Gegenrechnung mit groesserem Ausschnitt), Netz, Abstand zu Ruinen,
##            deterministisch, Zeit; Wasserfall; Ruinen und Kreaturen wie am Stand 2935; kleine Welt wie am Stand 2935
##   welt:    echte grosse Welt (Seed der HuebscheWelt): E am Ufer (echte Taste), Winter/Eis, Wasserfall, Spielstand, Nachbarsegment (Vorbau)
##   bestand: -- bestand <save.json>: Bauteile eines Spielstands gegen die neuen Seen
##   bild:    Bilder von See und Wasserfall nach renders/t371_*.png (unter Xvfb)
## Laeuft auch am alten Stand (dort keine Seen: rot).
const BIG_SEED := 514372588
## Werte vom Stand 2935 (3b71314): Ruinen + Kreaturen der HuebscheWelt-Heimat, Seen der kleinen Welt (Seed 1337)
const REF_RUINS_CREATURES := 4246870555
const REF_SMALL := 1090588772
var fails := 0
var w: Node = null

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			data_part()
		"welt":
			await world_part()
		"bestand":
			stock_part(args[1])
		"bild":
			await picture_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- Daten

static func big_config(base: int, ij: Vector2i, preset := &"archipel_gross") -> WorldConfig:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = Segments.segment_seed(base, ij.x, ij.y)
	cfg.island_type = IslandTypes.type_of(base, ij.x, ij.y, cfg.islands)
	return cfg

func make_lakes(f: HeightField, ru: Ruins) -> void:
	if f.has_method("make_lakes"):
		f.call("make_lakes", ru.call("lake_avoid"))

static func cell_pos(f: HeightField, c: int) -> Vector2:
	var n := f.config.resolution
	return Vector2((c % n - n * 0.5) * f.cell, (c / n - n * 0.5) * f.cell)

static func signature(f: HeightField) -> int:
	var s := []
	for l: Dictionary in f.lake_map.lakes:
		s.append([snappedf(l["level"], 0.001), l["cells"].size(), l["cells"][0]])
	return hash(s)

static func ruins_creatures_hash(f: HeightField, ru: Ruins, seed_v: int) -> int:
	var cr := Creatures.new()
	cr.setup(f, null, null, ru, null)
	var sp := f.find_spawn()
	cr.generate(seed_v)
	cr.generate_runners(seed_v, sp)
	cr.generate_guards(seed_v)
	cr.generate_beasts(seed_v, sp)
	cr.generate_extra(seed_v, sp)
	cr.assign_variants(seed_v, sp)
	var s := []
	for r in ru.all_sites():
		s.append([snappedf(r["pos"].x, 0.01), snappedf(r["pos"].z, 0.01)])
	for c in cr.list:
		s.append([str(Creatures.kind_of(c)), snappedf(c["home"].x, 0.01), snappedf(c["home"].z, 0.01)])
	cr.free()
	return hash(s)

## Gelaendehoehe wie das Netz sie zeichnet (zwei Dreiecke je Zelle), unabhaengig von der Seenrechnung aus dem Gitter gelesen.
func ground(f: HeightField, x: float, z: float) -> float:
	var n := f.config.resolution
	var fx := x / f.cell + n * 0.5
	var fz := z / f.cell + n * 0.5
	var i := int(floor(fx + 1e-4))
	var j := int(floor(fz + 1e-4))
	var tx := fx - i
	var tz := fz - j
	var h00 := f.grid_height(i, j)
	var h10 := f.grid_height(i + 1, j)
	var h01 := f.grid_height(i, j + 1)
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	var h11 := f.grid_height(i + 1, j + 1)
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

## Gegenrechnung: derselbe See in einem dreimal so grossen Ausschnitt - sein Spiegel darf dort nicht tiefer liegen (sonst liefe er aus).
func holds_water(f: HeightField, lake: Dictionary) -> bool:
	var n := f.config.resolution
	var big := 132
	var c: int = lake["cells"][0]
	var i0 := clampi(c % n - big / 2, 0, n - big)
	var j0 := clampi(c / n - big / 2, 0, n - big)
	var h := PackedFloat32Array()
	h.resize(big * big)
	for b in big:
		for a in big:
			h[b * big + a] = f.grid_height(i0 + a, j0 + b)
	var lm := LakeMap.new()
	lm.compute(h, big, f.cell, f.water_level)
	for gc: int in lake["cells"]:
		var q := (gc / n - j0) * big + gc % n - i0
		if lm.filled[q] < float(lake["level"]) - 0.01:
			return false
	return true

func data_part() -> void:
	var worst_ms := 0.0
	var seg0_fall := 0
	for base in [BIG_SEED, 1337, 42]:
		for ij: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var cfg := big_config(base, ij)
			var f := HeightField.new()
			f.data_only = true
			f.generate(cfg)
			var ru := Ruins.new()
			ru.generate(f, cfg.world_seed)
			var times := []
			for r in 3:
				var t0 := Time.get_ticks_usec()
				make_lakes(f, ru)
				times.append((Time.get_ticks_usec() - t0) / 1000.0)
			times.sort()
			worst_ms = maxf(worst_ms, times[1])
			var lakes: Array = f.lake_map.lakes
			var name := "%d %d_%d %s" % [base, ij.x, ij.y, cfg.island_type]
			var min_area := 1e9
			var min_depth := 1e9
			var dry_edge := 0
			var near_ruin := 1e9
			var sp := f.find_spawn()
			var nearest := 1e9
			for l: Dictionary in lakes:
				min_area = minf(min_area, l["area"])
				var deepest := 0.0
				for c: int in l["cells"]:
					var p := cell_pos(f, c)
					min_depth = minf(min_depth, float(l["level"]) - f.height_at(p.x, p.y))
					nearest = minf(nearest, p.distance_to(sp))
					for r in ru.all_sites():
						near_ruin = minf(near_ruin, p.distance_to(Vector2(r["pos"].x, r["pos"].z)))
				if not holds_water(f, l):
					dry_edge += 1
			print("METRIC %s: %d Seen, %d Wasserfaelle, kleinste Flaeche %.0f m2, kleinste Tiefe %.2f m, naechster See %.0f m vom Start, naechste Ruine %.0f m, Seen %.0f ms" % [name, lakes.size(), f.lake_map.falls.size(), min_area, min_depth, nearest, near_ruin, times[1]])
			check("%s: 3 bis 12 Seen, Flaeche >= 150 m2, Tiefe >= 0,4 m" % name, lakes.size() >= 3 and lakes.size() <= 12 and min_area >= 150.0 and min_depth >= 0.39, "%d Seen" % lakes.size())
			check("%s: das Wasser steht (Gegenrechnung groesserer Ausschnitt), kein See an einer Ruine" % name, not lakes.is_empty() and dry_edge == 0 and near_ruin >= 30.0, "%d laufen aus" % dry_edge)
			var mesh_node: Node3D = load("res://scripts/world.gd")._lake_meshes(f)
			var bad := 0
			var verts := 0
			var meshes := 0
			for mi in mesh_node.get_children():
				if not (mi is MeshInstance3D):
					continue
				var k := int(str(mi.name).trim_prefix("Lake"))
				meshes += 1
				var pv: PackedVector3Array = (mi as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				for v in pv:
					verts += 1
					if absf(v.y - float(lakes[k]["level"])) > 0.01 or ground(f, v.x, v.z) > v.y + 0.01:
						bad += 1
			check("%s: je See eine Wasserflaeche an der richtigen Stelle (nicht im Hang)" % name, meshes == lakes.size() and meshes > 0 and bad == 0, "%d Netze, %d Punkte, %d daneben" % [meshes, verts, bad])
			mesh_node.free()
			var sig := signature(f)
			make_lakes(f, ru)
			check("%s: deterministisch" % name, not lakes.is_empty() and signature(f) == sig)
			if base == BIG_SEED and ij == Vector2i.ZERO:
				seg0_fall = f.lake_map.falls.size()
				var hs := ruins_creatures_hash(f, ru, cfg.world_seed)
				print("METRIC hash_ruinen_kreaturen ", hs)
				check("Bestand: Ruinen und Kreaturen der Heimat wie am Stand 2935", hs == REF_RUINS_CREATURES, "%d" % hs)
			f.free()
	check("HuebscheWelt-Heimat: mindestens ein Wasserfall an einem neuen See", seg0_fall >= 1, "%d" % seg0_fall)
	check("Seen je Segment <= +150 ms (Median aus 3, schlechtestes Segment)", worst_ms > 0.5 and worst_ms <= 150.0, "%.0f ms" % worst_ms)
	var small := big_config(1337, Vector2i.ZERO, &"klein")
	var fs := HeightField.new()
	root.add_child(fs)
	fs.generate(small)
	var before := signature(fs)
	var rs := Ruins.new()
	rs.generate(fs, small.world_seed)
	make_lakes(fs, rs)
	print("METRIC klein 1337: %d Seen, hash %d" % [fs.lake_map.lakes.size(), signature(fs)])
	check("kleine Welt unveraendert (wie am Stand 2935)", signature(fs) == REF_SMALL and before == REF_SMALL, "%d Seen" % fs.lake_map.lakes.size())
	fs.free()

# ---------------------------------------------------------------- Bestand eines Spielstands

func stock_part(path: String) -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	var by_seg := {}
	for pc: Dictionary in d["builder"]["pieces"]:
		var k := str(pc.get("seg", "0_0"))
		if not by_seg.has(k):
			by_seg[k] = []
		by_seg[k].append(pc["pos"])
	for k: String in by_seg:
		var ij := Vector2i(int(k.get_slice("_", 0)), int(k.get_slice("_", 1)))
		var cfg := big_config(int(d["seed"]), ij)
		var f := HeightField.new()
		f.data_only = true
		f.generate(cfg)
		var ru := Ruins.new()
		ru.generate(f, cfg.world_seed)
		make_lakes(f, ru)
		var closest := 1e9
		var wet := 0
		for p: Array in by_seg[k]:
			var q := Vector2(float(p[0]), float(p[2]))
			if f.water_surface_at(q.x, q.y) > f.water_level + 0.1 and f.water_surface_at(q.x, q.y) > float(p[1]):
				wet += 1
			for l: Dictionary in f.lake_map.lakes:
				for c: int in l["cells"]:
					closest = minf(closest, cell_pos(f, c).distance_to(q))
		print("METRIC Segment %s: %d Bauteile, %d Seen, naechster See %.0f m von einem Bauteil, %d Bauteile unter Seewasser" % [k, by_seg[k].size(), f.lake_map.lakes.size(), closest, wet])
		check("Segment %s: kein Bauteil steht im neuen See" % k, wet == 0 and closest > 4.0, "%.0f m" % closest)
		f.free()

# ---------------------------------------------------------------- Welt

func make_world(save: Dictionary = {}) -> Node:
	var world = load("res://scenes/world.tscn").instantiate()
	world.cli_args = PackedStringArray(["--seed", str(BIG_SEED), "--world", "archipel_gross"])
	if not save.is_empty():
		world.pending_save = save
	root.add_child(world)
	if not await ToolGuard.await_world(self, world):
		return null
	return world

func hold(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func key(code: Key) -> void:
	for down in [true, false]:
		hold(code, down)
		await frames(2)

## Naechster See zum Start: [Uferpunkt auf trockenem Land, yaw zum Wasser, Seenummer] oder [].
func shore_of_nearest(f: HeightField) -> Array:
	var sp := f.find_spawn()
	var order := []
	for k in f.lake_map.lakes.size():
		order.append([cell_pos(f, f.lake_map.lakes[k]["cells"][0]).distance_to(sp), k])
	order.sort()
	for o in order:
		var k: int = o[1]
		for c: int in f.lake_map.lakes[k]["cells"]:
			var q := cell_pos(f, c)
			if f.water_surface_at(q.x, q.y) - f.height_at(q.x, q.y) < 0.45:
				continue
			for a in 16:
				var dir := Vector2.from_angle(a * TAU / 16.0)
				for dist: float in [2.0, 2.4]:
					var land := q - dir * dist
					var mid := land + dir * 1.8
					if f.water_surface_at(land.x, land.y) < f.height_at(land.x, land.y) - 0.05 and f.lake_id_at(mid.x, mid.y) == k \
							and f.water_surface_at(mid.x, mid.y) > f.height_at(mid.x, mid.y) + 0.2:
						return [Vector3(land.x, f.height_at(land.x, land.y), land.y), atan2(-dir.x, -dir.y), k]
	return []

func stand(p: Vector3, yaw: float) -> void:
	var pl: PlayerController = w.player
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	await frames(30)

func world_part() -> void:
	w = await make_world()
	if w == null:
		check("grosse Welt baut auf", false)
		return
	w.creatures.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	var f: HeightField = w.terrain
	var ws: WaterSkin = w.water_skin
	var inv: Inventory = w.inventory
	print("METRIC welt: %d Seen, %d Wasserfaelle, Seenschritt %.0f ms" % [f.lake_map.lakes.size(), f.lake_map.falls.size(), float(w.seg_prof.get("seen", 0.0))])
	var ls := shore_of_nearest(f)
	check("Ufer eines neuen Sees in der grossen Welt gefunden", not ls.is_empty(), "%d Seen" % f.lake_map.lakes.size())
	if ls.is_empty():
		return
	inv.items = {}
	await stand(ls[0], ls[1])
	var off := ws.offers()
	var hint := str(w.interact.winner.get("text", "-"))
	await key(KEY_E)
	await frames(60)
	print("METRIC ufer %s (%.0f m vom Start): Hinweis '%s', nach E Wasser %d" % [str((ls[0] as Vector3).snapped(Vector3.ONE)), Vector2(ls[0].x, ls[0].z).distance_to(f.find_spawn()), hint, inv.count(&"water")])
	check("Am Ufer: Hinweis 'Wasser schoepfen (0/3)', Taste E fuellt auf 3", not off.is_empty() and hint == "Wasser schoepfen (0/3)" and inv.count(&"water") == 3, hint)
	# --- Winter ueber die Jahreszeit (nicht apply_ice von Hand)
	var day0: float = w.weather.season_forced
	w.weather.season_forced = 11.0   # Jahrestag (Uhr steht): die Welt friert die Seen selbst
	inv.items[&"water"] = 0
	await frames(30)
	var ice_hint := str(w.interact.winner.get("text", "-"))
	var mats := 0
	for mi in w.lakes_node.get_children():
		if mi is MeshInstance3D and str(mi.name).begins_with("Lake") and (mi as MeshInstance3D).material_override == w._ice_mat:
			mats += 1
	await key(KEY_E)
	await frames(30)
	var got_ice := inv.count(&"water")
	var level: float = f.lake_map.lakes[ls[2]]["level"] if not f.lake_map.lakes.is_empty() else 0.0
	var start_xz := Vector2(w.player.position.x, w.player.position.z)
	hold(KEY_W, true)   # aufs Eis laufen: echte Taste, echte Physikschritte
	for i in 400:
		await physics_frame
		var q: Vector3 = w.player.position
		if f.lake_id_at(q.x, q.z) == ls[2] and f.height_at(q.x, q.z) < level - 0.3:
			break
	hold(KEY_W, false)
	for i in 60:
		await physics_frame
	print("METRIC gelaufen %.1f m" % start_xz.distance_to(Vector2(w.player.position.x, w.player.position.z)))
	var pp: Vector3 = w.player.position
	print("METRIC winter: Hinweis '%s', E -> %d, %d Eisflaechen; auf dem Eis y %.2f (Spiegel %.2f, Grund %.2f)" % [ice_hint, got_ice, mats, pp.y, level, f.height_at(pp.x, pp.z)])
	check("Winter: See gefroren, 'Loch ins Eis hacken', E fuellt auf 3", f.lakes_frozen and ice_hint.begins_with("Loch ins Eis") and got_ice == 3 and mats == f.lake_map.lakes.size(), ice_hint)
	check("Winter: man steht auf dem Eis (nicht im Wasser)", f.height_at(pp.x, pp.z) < level - 0.25 and absf(pp.y - level) < 0.15, "y %.2f, Spiegel %.2f" % [pp.y, level])
	w.weather.season_forced = day0
	await frames(30)
	var falls: Node = w.lakes_node.get_node_or_null(Waterfalls.NODE_NAME)
	var n_falls := falls.get_child_count() if falls != null else 0
	check("nach dem Winter: aufgetaut, Wasserfall sichtbar", not f.lakes_frozen and n_falls >= 1 and falls.visible, "%d Faelle" % n_falls)
	# --- Spielstand: Seen stehen nicht darin, Seed und Seen nach dem Laden gleich
	await stand(ls[0], ls[1])
	var d: Dictionary = w.save_dict()
	var sig := signature(f)
	var txt := JSON.stringify(d)
	check("Spielstand enthaelt keine Seen, Seed unveraendert", not txt.contains("lake") and not txt.contains("\"seen\"") and int(d["seed"]) == BIG_SEED, "%d Zeichen" % txt.length())
	# --- Nachbarsegment (Vorbau im Hintergrund wie beim Reisen)
	var cfg := big_config(BIG_SEED, Vector2i(1, 0))
	var parts := {}
	var t0 := Time.get_ticks_msec()
	var task := WorkerThreadPool.add_task(func() -> void: parts.merge(w.segment_prebuild_job(cfg, "1_0")))
	while not WorkerThreadPool.is_task_completed(task):
		await process_frame
	WorkerThreadPool.wait_for_task_completion(task)
	var nf: HeightField = parts["terrain"]
	var nm := (parts["lakes"] as Node3D).get_children().filter(func(c): return str(c.name).begins_with("Lake")).size()
	print("METRIC Vorbau 1_0: %d Seen, %d Netze, %.1f s gesamt" % [nf.lake_map.lakes.size(), nm, (Time.get_ticks_msec() - t0) / 1000.0])
	check("Nachbarsegment aus dem Vorbau hat Seen mit Wasserflaechen", nf.lake_map.lakes.size() >= 3 and nm == nf.lake_map.lakes.size(), "%d" % nm)
	w.segment_parts_free(parts)
	w.queue_free()
	await frames(10)
	var w2 = await make_world(d)
	if w2 == null:
		check("Spielstand laedt", false)
		return
	check("nach dem Laden dieselben Seen", signature(w2.terrain) == sig and w2.terrain.lake_map.lakes.size() >= 3)
	# --- ins Nachbarsegment reisen (echter Weg: ueber die Grenze, die Welt wechselt selbst) und dort schoepfen
	w = w2
	w.creatures.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	var old_terrain = w.terrain
	w.player.set_physics_process(false)
	w.player.position = Vector3(w.segments.spacing * 0.5 + Segments.HYST_M + 60.0, w.terrain.water_level, 0.0)
	var t1 := Time.get_ticks_msec()
	while w.segments.cur != Vector2i(1, 0) and Time.get_ticks_msec() - t1 < 240000:
		await process_frame
	check("Reise nach 1_0: neues Gelaende", w.segments.cur == Vector2i(1, 0) and w.terrain != old_terrain, str(w.segments.cur))
	if w.segments.cur != Vector2i(1, 0):
		return
	w.creatures.set_process(false)
	await frames(10)
	var f2: HeightField = w.terrain
	var ls2 := shore_of_nearest(f2)
	check("1_0: Ufer eines Sees gefunden", not ls2.is_empty(), "%d Seen" % f2.lake_map.lakes.size())
	if ls2.is_empty():
		return
	w.player.set_physics_process(true)
	w.inventory.items = {}
	await stand(ls2[0], ls2[1])
	var hint2 := str(w.interact.winner.get("text", "-"))
	await key(KEY_E)
	await frames(30)
	check("1_0: am Ufer 'Wasser schoepfen', E fuellt auf 3", hint2 == "Wasser schoepfen (0/3)" and w.inventory.count(&"water") == 3, "'%s', Wasser %d" % [hint2, w.inventory.count(&"water")])

# ---------------------------------------------------------------- Bilder

func picture_part() -> void:
	w = await make_world()
	if w == null:
		return
	w.creatures.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w._hud_layer.visible = false
	var f: HeightField = w.terrain
	var ls := shore_of_nearest(f)
	if ls.is_empty():
		check("See fuer das Bild", false)
		return
	var cam := Camera3D.new()
	cam.far = 3000.0
	w.add_child(cam)
	w.player.set_physics_process(false)
	var shots := [["see", ls[0] as Vector3, Vector2(-sin(ls[1]), -cos(ls[1]))]]
	if not f.lake_map.falls.is_empty():
		var fl: Dictionary = f.lake_map.falls[0]
		var foot: Vector2 = fl["foot"]
		shots.append(["fall", Vector3(foot.x, fl["top"], foot.y), ((fl["edge"] as Vector2) - foot).normalized()])
	for s: Array in shots:
		var at: Vector3 = s[1]
		var dir: Vector2 = s[2]
		w.player.position = at   # Kacheln und Baeume um die Stelle
		var eye := at - Vector3(dir.x, 0, dir.y) * 18.0 + Vector3(0, 9.0, 0)
		eye.y = maxf(eye.y, f.height_at(eye.x, eye.z) + 5.0)
		cam.look_at_from_position(eye, at + Vector3(dir.x, 0, dir.y) * 8.0)
		cam.current = true
		await frames(120)
		var img: Image = root.get_texture().get_image()
		img.save_png("res://renders/t371_%s.png" % s[0])
		print("METRIC bild renders/t371_%s.png" % s[0])
	check("Bilder geschrieben", true)
