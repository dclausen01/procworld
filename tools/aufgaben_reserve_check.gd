extends SceneTree

## T550: Regel (Entscheid Dennis): Was eine Aufgabe X-mal verlangt, muss mindestens 2X-mal zugleich in ihrer Welt stehen. Je Aufgabe aus Quests (Inselaufgaben
## und Tutorial) wird das Segment mit den Funktionen des Spiels erzeugt und gezaehlt, was wirklich da ist - kein Nachwachsen, keine Obergrenze `want`.
## Eine neue Aufgabe mit unbekannter Ereignisart ist rot, bis hier steht, wie man sie zaehlt.
## Argumente: Weltgroesse (archipel), Zahl der Seeds (20), Inseltyp (sonst alle).
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var preset: StringName = StringName(args[0]) if args.size() > 0 else &"archipel"
	var seeds: int = int(args[1]) if args.size() > 1 else 20
	var tasks := []
	for q: Dictionary in Quests.ALL:
		tasks.append([&"heimat", q])
	for q: Dictionary in Quests.ISLAND:
		tasks.append([q["segment_type"], q])
	for task: Array in tasks:
		var isle: StringName = task[0]
		if args.size() > 2 and args[2] != str(isle):
			continue
		var steps: Array = task[1]["steps"]
		var got := []   # je Schritt: [verfuegbar je Seed]
		for s in steps:
			got.append([])
		var t0 := Time.get_ticks_msec()
		for sd in range(1, seeds + 1):
			var seg := make_segment(preset, sd * 7919, isle, steps)
			for i in steps.size():
				got[i].append(available(steps[i], seg))
			for n in seg["free"]:
				n.free()
		for i in steps.size():
			var need: int = int(steps[i].get("amount", 1))
			var have: Array = got[i]
			var low: float = have.min()
			check("%s, %s: Bedarf %d, verfuegbar mindestens %d" % [task[1]["title"], steps[i]["text"], need, 2 * need], low >= 2 * need, "kleinster %d, je Seed %s" % [low, str(have)])
		print("METRIC %s %d Seeds in %.1f s" % [isle, seeds, (Time.get_ticks_msec() - t0) / 1000.0])
	print("ERGEBNIS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

## Reihenfolge wie World.
func make_segment(preset: StringName, seed_v: int, isle: StringName, steps: Array) -> Dictionary:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = seed_v
	cfg.island_type = isle
	var f := HeightField.new()
	f.generate(cfg)
	var ru := Ruins.new()
	ru.generate(f, seed_v)
	f.make_lakes(ru.lake_avoid(), ru.pond_block(f))   # T371/T547: ohne sie fehlten die Tuempel der Echsen
	var seg := {"f": f, "ruins": ru, "free": [f]}
	if steps.any(func(s): return s["on"] == &"kill"):
		var cr := Creatures.new()
		cr.isle = isle
		cr.setup(f, null, null, ru, null)
		var sp := f.find_spawn()
		cr.generate(seed_v)
		cr.generate_runners(seed_v, sp)
		cr.generate_guards(seed_v)
		cr.generate_beasts(seed_v, sp)
		cr.generate_crabs(seed_v, sp)
		cr.generate_frost(seed_v, sp)
		cr.generate_lizards(seed_v, sp)
		cr.generate_eagles(seed_v, sp)
		cr.generate_embers(seed_v, sp)
		cr.generate_dragon()
		seg["creatures"] = cr
		seg["free"].append(cr)
	if steps.any(func(s): return s["on"] in [&"harvest", &"place", &"craft"]):
		var veg := Vegetation.new()
		veg.avoid = ru.avoid_zones()
		veg.path_cells = Paths.clear_cells(ru.paths)
		veg.build(f)
		seg["veg"] = veg
		seg["free"].append(veg)
	return seg

func available(step: Dictionary, seg: Dictionary) -> int:
	var f: HeightField = seg["f"]
	match step["on"]:
		&"kill":
			return (seg["creatures"] as Creatures).list.filter(func(c): return Creatures.kind_of(c) == step["kind"]).size()
		&"harvest":
			return raw(seg["veg"], step["kind"])
		&"place":   # so oft reichen die Rohstoffe der Insel fuer das Teil
			var n := 1 << 30
			var cost: Dictionary = Recipes.find(step["recipe"])["cost"]
			for m: StringName in cost:
				n = mini(n, raw(seg["veg"], m) / int(cost[m]))
			return n
		&"discover":
			return (seg["ruins"] as Ruins).sites.size()
		&"loot":
			return (seg["ruins"] as Ruins).all_sites().filter(func(s): return s.get("fund", &"") != &"").size()
		&"catch":   # unbegrenzt, sobald Wasser tief genug fuers Netz ist: gezaehlt werden Stellen am Ufer, mit Land in Netzweite
			return fishing_spots(f)
		&"craft":
			if step["recipe"] == &"herb_stew":
				return stews(seg)
	fails += 1
	print("CHECK Aufgabe mit unbekannter Art FAIL ", step)
	return 0

func raw(veg: Vegetation, kind: StringName) -> int:
	match kind:
		&"wood": return veg.tree_xf.size() * 2   # Birke und Palme geben am wenigsten: 2
		&"stone": return veg.rock_xf.size() * int(Gathering.YIELD[&"stone"])
		&"fiber": return veg.bush_xf.size() * int(Gathering.YIELD[&"fiber"])
	return 0

func fishing_spots(f: HeightField) -> int:
	var n := 0
	var half := f.config.size_m * 0.5 - 20.0
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			if f.water_surface_at(x, z) - f.height_at(x, z) >= Fishing.MIN_DEPTH:
				for k in 8:
					var q := Vector2(x, z) + Vector2.from_angle(TAU * k / 8.0) * Fishing.REACH_MAX
					if f.height_at(q.x, q.y) > f.water_surface_at(q.x, q.y):
						n += 1
						break
			z += 20.0
		x += 20.0
	return n

## Kraeuter-Eintoepfe, die zugleich moeglich sind: je 1 Pilz und 2 Kraeuter derselben Art, im schlechteren der beiden Pilz-Halbjahre (Sommer, Herbst).
func stews(seg: Dictionary) -> int:
	var f: HeightField = seg["f"]
	var veg: Vegetation = seg["veg"]
	var shrooms := 0
	for t: Transform3D in veg.bush_xf:
		if Gathering.key_roll(Gathering.make_key(&"fiber", t.origin)) % Gathering.MUSHROOM_EVERY == 0:
			shrooms += 1
	var patch := Herbs.patch_noise(f.config.world_seed)
	var members := []
	var avoid: Array[Vector3] = []
	for s in (seg["ruins"] as Ruins).all_sites():
		var sz: Vector2 = s.get("size", Vector2(8, 8))   # Sperrzonen wie World._make_wildgrain
		avoid.append(Vector3(s["pos"].x, maxf(sz.x, sz.y) * 0.5 + 3.0, s["pos"].z))
	var n := int(f.config.size_m * 0.5 / Herbs.CELL) + 1
	for ci in range(-n, n):
		for cj in range(-n, n):
			var m := Herbs.cell_member(f, patch, "0_0", ci, cj, avoid)
			if not m.is_empty():
				members.append(m)
	var worst := 1 << 30
	var txt := []
	for season in [1, 2]:
		var per := {}
		for m in members:
			var k := Herbs.species(m, season, f.config.island_type)
			if k != &"":
				per[k] = int(per.get(k, 0)) + 1
		var pairs := 0
		for k in per:
			pairs += int(per[k]) / 2
		worst = mini(worst, mini(shrooms, pairs))
		txt.append(str(per))
	print("METRIC Eintopf Seed %d: Pilze %d, Kraeuter Sommer/Herbst %s" % [f.config.world_seed, shrooms, " / ".join(txt)])
	return worst
