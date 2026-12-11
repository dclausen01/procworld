extends SceneTree

## T380: Fluesse. Teil 1 misst am Gelaende (Seeds 1337, 514372588, 42; Welt "klein" und "archipel_gross"), Teil 2 spielt in der Welt klein,
## Seed 1337, mit Fenster: Netz und Wasserflaeche im Bild, Fliessen, Waten mit echter Taste W, Wintereis, Bauverbot.
## Gegenprobe: ohne T380 Stufe 2/3 hat das Hoehenfeld keine Rinne.
const SEEDS := [1337, 514372588, 42]
var fails := 0
var w: Node
var t: HeightField
var p: PlayerController

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func make_field(preset: StringName, seed_v: int, with_rivers: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = seed_v
	cfg.set("rivers", with_rivers)
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg)
	f.make_lakes([])
	return f

func terrain_hash(f: HeightField) -> int:
	var hs := PackedFloat32Array()
	var half := f.config.size_m * 0.45
	for j in 120:
		for i in 120:
			hs.append(f.height_at(-half + i * half / 60.0 + 0.37, -half + j * half / 60.0 + 0.91))
	return hash(hs)

## Querschnitt an der Stelle (p, Richtung quer) auf dem echten Gelaende: {depth, width, bank (Grad)}
func section(f: HeightField, at: Vector2, side: Vector2, level: float) -> Dictionary:
	var depth := level - f.height_at(at.x, at.y)
	var width := 0.0
	var bank := 0.0
	for s: float in [-1.0, 1.0]:
		var d := 0.0
		while d < 5.0 and f.height_at(at.x + side.x * s * d, at.y + side.y * s * d) < level - 0.005:
			d += 0.05
		width += d
		var q := d
		while q < d + 1.5:
			var a := at + side * s * q
			var b := at + side * s * (q + 0.25)
			if f.height_at(b.x, b.y) < f.base_height_at(b.x, b.y) - 0.01:   # nur die ausgehobene Boeschung, nicht den natuerlichen Hang
				bank = maxf(bank, rad_to_deg(atan((f.height_at(b.x, b.y) - f.height_at(a.x, a.y)) / 0.25)))
			q += 0.25
	return {"depth": depth, "width": width, "bank": bank}

func geometry() -> void:
	for preset: StringName in [&"klein", &"archipel_gross"]:
		for seed_v: int in SEEDS:
			var tag := "%s/%d" % [preset, seed_v]
			var f := make_field(preset, seed_v, 0)
			var t0 := Time.get_ticks_msec()
			var net: Rivers = Rivers.build(f, [])
			var ms := Time.get_ticks_msec() - t0
			var count := net.list.size() if net != null else 0
			check("%s: mindestens ein Fluss (%d Seen)" % [tag, f.lake_map.lakes.size()], f.lake_map.lakes.is_empty() or count >= 1, "%d Fluesse" % count)
			check("%s: Erzeugung <= 200 ms" % tag, ms <= 200, "%d ms" % ms)
			if net == null:
				continue
			f.rivers = net
			var rise := 0.0
			var step_end := 0.0
			var dry_end := 0
			var longest := 0.0
			var depth := Vector2(INF, -INF)
			var width := Vector2(INF, -INF)
			var bank := 0.0
			var sections := 0
			for r: Dictionary in net.list:
				var pts: PackedVector2Array = r["points"]
				var lv: PackedFloat32Array = r["levels"]
				longest = maxf(longest, r["length"])
				for k in range(1, pts.size()):
					rise = maxf(rise, lv[k] - lv[k - 1])
				var z := pts[pts.size() - 1]
				var target := f.standing_water_at(z.x, z.y)
				if r["end"] == &"river":
					for o: Dictionary in net.list:
						if o != r:
							var op: PackedVector2Array = o["points"]
							for k in op.size():
								if op[k].distance_to(z) < Rivers.WET_HALF:
									target = o["levels"][k]
									break
				elif f.lake_id_at(z.x, z.y) < 0 and f.base_height_at(z.x, z.y) > f.water_level + 0.05:
					dry_end += 1
				step_end = maxf(step_end, absf(lv[lv.size() - 1] - target))
				# Querschnitte: fuenf Stellen je Fluss auf freier Strecke (ausserhalb von See und Meer)
				var free: Array[int] = []
				for k in range(2, pts.size() - 2):
					if f.base_height_at(pts[k].x, pts[k].y) > lv[k] + 0.05 and f.lake_id_at(pts[k].x, pts[k].y) < 0:
						free.append(k)
				for q in mini(5, free.size()):
					var k: int = free[(q * 2 + 1) * free.size() / 10] if free.size() >= 5 else free[q]
					var tang := (pts[k + 1] - pts[k - 1]).normalized()
					var s := section(f, pts[k], Vector2(-tang.y, tang.x), lv[k])
					sections += 1
					depth = Vector2(minf(depth.x, s["depth"]), maxf(depth.y, s["depth"]))
					width = Vector2(minf(width.x, s["width"]), maxf(width.y, s["width"]))
					bank = maxf(bank, s["bank"])
			check("%s: jeder Fluss endet in Wasser, Muendung ohne Kante (<= 0,05 m)" % tag, dry_end == 0 and step_end <= 0.05, "trocken %d, groesster Sprung %.3f m, laengster %.0f m" % [dry_end, step_end, longest])
			check("%s: Wasserspiegel faellt (Gegensteigung <= 0,05 m)" % tag, rise <= 0.05, "%.3f m" % rise)
			check("%s: Sohle 0,35-0,8 m unter Wasser" % tag, sections >= 5 and depth.x >= 0.35 and depth.y <= 0.8, "%.2f..%.2f m an %d Stellen" % [depth.x, depth.y, sections])
			check("%s: Wasserbreite 2-4 m" % tag, width.x >= 2.0 and width.y <= 4.0, "%.2f..%.2f m" % [width.x, width.y])
			check("%s: Boeschung <= 45 Grad" % tag, bank <= 45.0, "%.1f Grad" % bank)
			if seed_v == 1337:
				var again: Rivers = Rivers.build(f, [])
				var same := again.list.size() == net.list.size()
				for k in mini(again.list.size(), net.list.size()):
					same = same and again.list[k]["points"] == net.list[k]["points"] and again.list[k]["levels"] == net.list[k]["levels"]
				check("%s: gleicher Seed, gleiche Fluesse" % tag, same)

func old_saves() -> void:
	var old := {"gen": {"size_m": 1100.0, "resolution": 300, "max_height_m": 240.0, "sea_fraction": 0.22, "peak_round": 1.0, "ridge_soft": 0.3}}
	var cfg := WorldConfig.new()
	cfg.rivers = Savegame.gen_rivers(old)
	var plain := make_field(&"klein", 1337, 0)
	var loaded := make_field(&"klein", 1337, cfg.rivers)
	var new_world := make_field(&"klein", 1337, 1)
	check("Alter Spielstand (ohne Feld gen.rivers): keine Fluesse, Gelaendehash unveraendert", loaded.rivers == null and terrain_hash(loaded) == terrain_hash(plain), "%d / %d" % [terrain_hash(loaded), terrain_hash(plain)])
	check("Neue Welt: Gelaende hat Rinnen und der Spielstand merkt sich das", new_world.rivers != null and terrain_hash(new_world) != terrain_hash(plain) and Savegame.gen_rivers({"gen": Savegame.gen_of(new_world.config)}) == 1 and not Savegame.gen_of(plain.config).has("rivers"))

## Freie Stelle auf einem Fluss: weit weg von See und Meer, moeglichst flach. {pos, dir, level}
func spot() -> Dictionary:
	var best := {}
	var best_score := INF
	for r: Dictionary in t.rivers.list:
		var pts: PackedVector2Array = r["points"]
		var lv: PackedFloat32Array = r["levels"]
		for k in range(6, pts.size() - 6):
			var free := true
			for q in range(k - 4, k + 5):
				free = free and t.base_height_at(pts[q].x, pts[q].y) > lv[q] + 0.15 and t.lake_id_at(pts[q].x, pts[q].y) < 0
			if not free:
				continue
			var score := lv[k - 4] - lv[k + 4] + 0.3 * pts[k - 4].distance_to(pts[k + 4]) * 0.0 + (12.0 - pts[k - 4].distance_to(pts[k + 4])) * 0.1
			if score < best_score:
				best_score = score
				best = {"pos": pts[k], "dir": (pts[k + 3] - pts[k - 3]).normalized(), "level": lv[k], "k": k}
	return best

func w_key(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

## Spieler an `at` stellen, in Richtung `dir` 60 Physikschritte lang W halten; Weg in m.
func walk(at: Vector2, dir: Vector2) -> float:
	p.position = Vector3(at.x, maxf(t.height_at(at.x, at.y), t.ice_at(at.x, at.y)) + 0.02, at.y)
	p.velocity = Vector3.ZERO
	p.yaw = atan2(-dir.x, -dir.y)
	p.rotation.y = p.yaw
	p.reset_fall()
	for i in 20:
		await physics_frame
	var a := Vector2(p.position.x, p.position.z)
	w_key(true)
	for i in 60:
		await physics_frame
	w_key(false)
	var b := Vector2(p.position.x, p.position.z)
	await physics_frame
	return a.distance_to(b)

func shot() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func differing(a: Image, b: Image, limit := 0.025) -> Array:
	var out := []
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > limit * 3.0:
				out.append(Vector2i(x, y))
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	var probe := WorldConfig.new()
	if not ("rivers" in probe):
		check("Fluesse im Gelaende vorhanden (Gegenprobe: alter Stand hat keine Rinne)", false)
		quit(1)
		return
	geometry()
	old_saves()

	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	t = w.terrain
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	var node: Node3D = w.lakes_node.get_node_or_null("Rivers")
	var surfaces := 0   # nur die Flussbaender; die Becken der Wasserfaelle (T381, "Pool<n>") haengen im selben Knoten
	var basins := 0
	if node != null:
		for c in node.get_children():
			surfaces += 1 if str(c.name).begins_with("River") else 0
			basins += 1 if str(c.name).begins_with("Pool") else 0
	check("Welt klein: Fluesse im Spiel, Wasserflaeche je Fluss und je Becken", t.rivers != null and node != null and surfaces == t.rivers.list.size() and basins == t.rivers.pools.size(), "%d Fluesse, %d Flaechen, %d Becken" % [t.rivers.list.size() if t.rivers != null else 0, surfaces, basins])
	if t.rivers == null or node == null:
		quit(1)
		return
	var s := spot()
	var at: Vector2 = s["pos"]
	var dir: Vector2 = s["dir"]
	var side := Vector2(-dir.y, dir.x)
	var level: float = s["level"]
	print("INFO Messstelle ", at, " Spiegel %.2f" % level)

	# ---- Netz = Gelaende: Ecken der nahen Kacheln liegen auf height_at, auch in der Rinne
	t.chunks.force_lod = 0
	t.chunks.update_lods()
	var worst := 0.0
	var in_bed := 0
	var t_mesh := 0.0
	for k in t.chunks.tiles.size():
		var rect: Rect2 = t.chunks.tiles[k]["rect"]
		if not rect.grow(1.0).has_point(at):
			continue
		var t0 := Time.get_ticks_usec()
		t.chunks._build_tile(int(t.chunks.tiles[k]["i0"]), int(t.chunks.tiles[k]["j0"]), int(t.chunks.tiles[k]["i1"]), int(t.chunks.tiles[k]["j1"]), 1)
		t_mesh = (Time.get_ticks_usec() - t0) / 1000.0
		var arr := t.chunks.mesh_for(k, 0).surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var used := {}   # nur Ecken, die ein Dreieck benutzt (die alten Gitterecken verfeinerter Zellen liegen ungenutzt im Puffer)
		for ix: int in arr[Mesh.ARRAY_INDEX]:
			used[ix] = true
		for ix: int in used:
			var v := verts[ix]
			if Vector2(v.x, v.z).distance_to(at) < 4.0 and v.y > t.height_at(v.x, v.z) - 0.5:   # ohne den Rock der Kachelkante
				worst = maxf(worst, absf(v.y - t.height_at(v.x, v.z)))
				if v.y < level - 0.4:
					in_bed += 1
	check("Gelaendenetz zeigt die Rinne (Ecken auf der Laufhoehe, Ecken in der Sohle)", in_bed >= 3 and worst <= 0.02, "%d Ecken in der Sohle, Abweichung %.3f m, Kachel in %.0f ms" % [in_bed, worst, t_mesh])

	# ---- Waten mit echter Taste
	var in_river := await walk(at - dir * 1.5, dir)
	var wet := p.in_water
	var swim := p.swimming
	var feet := p.position.y
	var dry_at := Vector2.INF
	for r in range(8, 200, 4):
		for k in 24:
			var q := at + Vector2.from_angle(TAU * k / 24.0) * float(r)
			var flat := t.rivers.nearest(q.x, q.y).x > 20.0 and t.height_at(q.x, q.y) > t.water_surface_at(q.x, q.y) + 1.0
			for e: float in [2.0, 4.0, 6.0]:
				flat = flat and absf(t.height_at(q.x + dir.x * e, q.y + dir.y * e) - t.height_at(q.x, q.y)) < 0.12 * e
			if flat and w.vegetation.push_out(q + dir * 3.0, 1.5).distance_to(q + dir * 3.0) < 0.01:
				dry_at = q
				break
		if dry_at != Vector2.INF:
			break
	var on_land := await walk(dry_at, dir)
	check("Im Fluss watet man: Fuesse unter Wasser, kein Schwimmen, langsamer als an Land", wet and not swim and feet < level - 0.2 and in_river > 0.5 and in_river < on_land * 0.75, "im Fluss %.2f m, an Land %.2f m je Sekunde; Fuesse %.2f m unter dem Spiegel" % [in_river, on_land, level - feet])

	# ---- Bild: Wasserflaeche sichtbar und sie fliesst
	p.set_physics_process(false)
	var cam := Camera3D.new()
	root.add_child(cam)
	w.vegetation.visible = false
	w.flowers.visible = false
	var eye := Vector3(at.x + side.x * 3.0 - dir.x * 5.0, level + 7.0, at.y + side.y * 3.0 - dir.y * 5.0)
	cam.look_at_from_position(eye, Vector3(at.x, level, at.y))
	cam.make_current()
	w.set_process(false)   # Wolken und Zeit stehen: nur das Wasser darf sich bewegen
	w._set_water("time_override", 0.0)
	var with_a := await shot()
	node.visible = false
	var without := await shot()
	node.visible = true
	w._set_water("time_override", 0.7)
	var with_b := await shot()
	var area := differing(with_a, without)
	var moved := 0
	for px: Vector2i in area:
		var c := with_a.get_pixelv(px)
		var d := with_b.get_pixelv(px)
		if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.03:
			moved += 1
	var share := float(moved) / maxf(area.size(), 1.0)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/bilder/t380"))
	with_a.save_png("res://docs/bilder/t380/t380_fluss.png")
	check("Wasserflaeche im Bild sichtbar", area.size() >= 1500, "%d Bildpunkte (jeder zweite je Richtung)" % area.size())
	var blue := 0
	for px: Vector2i in area:
		var c := with_a.get_pixelv(px)
		if c.b > c.r + 0.05:
			blue += 1
	check("Wasser im Bild blau (nicht der Grund)", float(blue) / maxf(area.size(), 1.0) >= 0.7, "%.0f %% der Flaeche" % (100.0 * blue / maxf(area.size(), 1.0)))
	check("Wasser fliesst: >= 2 % der Flussflaeche aendern sich", share >= 0.02, "%.0f %%" % (share * 100.0))

	# ---- Winter
	w.set_process(true)
	w.weather.season_forced = 11.0
	for i in 12:
		await process_frame
	check("Winter: Fluss gefroren", t.lakes_frozen and absf(t.ice_at(at.x, at.y) - level) < 0.02, "Eis %.2f, Spiegel %.2f" % [t.ice_at(at.x, at.y), level])
	w.set_process(false)
	var ice_img := await shot()
	ice_img.save_png("res://docs/bilder/t380/t380_eis.png")
	var changed := 0
	for px: Vector2i in area:
		var c := with_b.get_pixelv(px)
		var d := ice_img.get_pixelv(px)
		if d.get_luminance() > c.get_luminance() + 0.08 and d.b > d.r + 0.02:   # hell UND blaeulich: Sandboden waere hell, aber gelblich
			changed += 1
	check("Winter: Eis im Bild (Flussflaeche hell und blaeulich)", float(changed) / maxf(area.size(), 1.0) >= 0.5, "%.0f %% der Flaeche" % (100.0 * changed / maxf(area.size(), 1.0)))
	w.set_process(true)
	p.set_physics_process(true)
	p.camera.make_current()
	var on_ice := await walk(at - dir * 1.5, dir)
	check("Auf dem Eis laeuft man oben", p.on_ice and not p.in_water and p.position.y >= level - 0.05 and on_ice > 0.5, "Fuesse %.2f m ueber dem Spiegel, %.2f m in 1 s" % [p.position.y - level, on_ice])
	w.weather.season_forced = 3.0
	for i in 12:
		await process_frame
	check("Fruehling: wieder offen", not t.lakes_frozen and t.ice_at(at.x, at.y) == -INF)

	# ---- Bauen
	var b: Builder = w.builder
	for m: StringName in [&"wood", &"stone", &"fiber", &"clay"]:
		w.inventory.items[m] = 60
	p.position = Vector3(at.x + side.x * 6.0, t.height_at(at.x + side.x * 6.0, at.y + side.y * 6.0), at.y + side.y * 6.0)
	var before := b.pieces.size()
	var r1: int = b.place(&"floor", Vector3(at.x, t.height_at(at.x, at.y), at.y), 0)
	check("Bauen im Flussbett verweigert, mit Meldung, nichts gesetzt", r1 < 0 and b.pieces.size() == before and b.message.contains("Flussbett"), b.message)
	var placed := -1
	for d in range(8, 120, 4):
		for k in 16:
			var q := at + Vector2.from_angle(TAU * k / 16.0) * float(d)
			if t.rivers.nearest(q.x, q.y).x < 6.0:
				continue
			placed = b.place(&"floor", Vector3(q.x, t.height_at(q.x, q.y), q.y), 0)
			if placed > 0:
				break
		if placed > 0:
			break
	check("Neben dem Fluss laesst sich derselbe Boden setzen", placed > 0, b.message)

	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
