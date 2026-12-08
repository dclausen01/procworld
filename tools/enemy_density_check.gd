extends SceneTree

## T358: mehr Gegner (Client). Teile (Argument); Hub-Regeln: procworld-server/tools/enemy_density_check.py.
##   daten: Seeds/Weltgroessen/Segmente: Bestand unveraendert, Zahl tags/nachts gegen die Formel, Grenze 48, Startabstand, Verteilung, export_for_hub;
##          schreibt renders/t358_export.json (echte Listen fuer die Hub-Pruefung)
##   welt:  echte Welt: neue Welt / Spielstand von vor T358 / nie besuchtes Segment, Hub-Liste mit und ohne Zusaetze, Dreier-Grenze und Nacht im Einzelspiel
##   bild:  Bildzeit mit allen Gegnern im Blick gegen den Bestand (unter Xvfb)
## Die Datenpruefung laeuft auch am alten Stand (dort fehlen die Zusaetze: rot).
var fails := 0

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
		"bild":
			await picture_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

static func signature(list: Array, n: int) -> int:
	var s := []
	for i in n:
		var c: Dictionary = list[i]
		s.append([str(Creatures.kind_of(c)), snappedf(c["home"].x, 0.01), snappedf(c["home"].z, 0.01), int(c.get("var", 1)), float(c["hp"])])
	return hash(s)

func build(f: HeightField, ru: Ruins, sd: int, extra: bool) -> Creatures:
	var cr := Creatures.new()
	cr.setup(f, null, null, ru, null)
	var sp := f.find_spawn()
	cr.generate(sd)
	cr.generate_runners(sd, sp)
	cr.generate_guards(sd)
	cr.generate_beasts(sd, sp)
	if extra and cr.has_method("generate_extra"):
		cr.call("generate_extra", sd, sp)
	cr.assign_variants(sd, sp)
	return cr

func near_share(f: HeightField, ru: Ruins, sp: Vector2, list: Array) -> float:
	var n := 0
	for c in list:
		var p := Vector2(c["home"].x, c["home"].z)
		var near := false
		for s in ru.sites:
			if Geometry2D.get_closest_point_to_segment(p, sp, Vector2(s["pos"].x, s["pos"].z)).distance_to(p) <= 40.0:
				near = true
		var d := 10.0
		while d <= 60.0 and not near:
			for k in 16:
				var q := p + Vector2.from_angle(k * TAU / 16.0) * d
				if f.above_water_at(q.x, q.y) < 0.0:
					near = true
			d += 10.0
		n += int(near)
	return float(n) / maxi(list.size(), 1)

func data_part() -> void:
	var out := []
	var worst_export := 0.0
	var shares := []
	for preset: StringName in [&"klein", &"archipel", &"archipel_gross"]:
		for sd in [1337, 42, 9001]:
			if preset == &"archipel_gross" and sd != 1337:
				continue
			for ij: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
				var cfg := WorldConfig.new()
				cfg.apply_preset(preset)
				cfg.world_seed = Segments.segment_seed(sd, ij.x, ij.y)
				cfg.island_type = IslandTypes.type_of(sd, ij.x, ij.y, cfg.islands)
				var f := HeightField.new()
				f.generate(cfg)
				var ru := Ruins.new()
				ru.segment = "%d_%d" % [ij.x, ij.y]
				ru.generate(f, cfg.world_seed)
				var sp := f.find_spawn()
				var old := build(f, ru, cfg.world_seed, false)
				var cr := build(f, ru, cfg.world_seed, true)
				var base := old.list.size()
				var name := "%s %d %d_%d %s" % [preset, sd, ij.x, ij.y, cfg.island_type]
				var night_only := cr.list.filter(func(c): return c.get("nacht", false)).size()
				var day := cr.list.size() - night_only
				var want_day := mini(roundi(base * 1.6), 48)
				var want_night := mini(roundi(want_day * 1.25), 48)
				var closest := 1e9
				var extra_closest := 1e9
				var day_list := cr.list.filter(func(c): return not c.get("nacht", false))
				for i in cr.list.size():
					var d := Vector2(cr.list[i]["home"].x, cr.list[i]["home"].z).distance_to(sp)
					closest = minf(closest, d)
					if i >= base:
						extra_closest = minf(extra_closest, d)
				var kinds_ok := true   # keine neue Art je Insel, Waechter/Riesen nicht vermehrt
				for k: StringName in [&"", &"runner", &"guard", &"wolf", &"giant"]:
					var a := old.list.filter(func(c): return Creatures.kind_of(c) == k).size()
					var b := cr.list.filter(func(c): return Creatures.kind_of(c) == k).size()
					if (k in [&"guard", &"giant"] and a != b) or (a == 0 and b > 0):
						kinds_ok = false
				var share := near_share(f, ru, sp, day_list)
				shares.append(share)
				var times := []
				var export := []
				for i in 3:
					var t0 := Time.get_ticks_usec()
					export = cr.export_for_hub()
					times.append((Time.get_ticks_usec() - t0) / 1000.0)
				times.sort()
				worst_export = maxf(worst_export, times[1])
				print("METRIC %s: %d -> tags %d / nachts %d, Start %.0f m (Zusaetze %.0f m), nah %.0f %% (vorher %.0f %%), export %.0f ms" % [name, base, day, cr.list.size(), closest, extra_closest if extra_closest < 1e9 else -1.0, share * 100.0, near_share(f, ru, sp, old.list) * 100.0, times[1]])
				check("%s: tags +60 %% (%d), nachts +25 %% obendrauf (%d), hoechstens 48" % [name, want_day, want_night], day == want_day and cr.list.size() == want_night and cr.list.size() <= 48, "tags %d, nachts %d" % [day, cr.list.size()])
				check("%s: Bestand unveraendert (die ersten %d wie vorher), Arten passen" % [name, base], cr.list.size() >= base and signature(cr.list, base) == signature(old.list, base) and kinds_ok, "Hash %d" % signature(old.list, base))
				check("%s: kein Gegner in 25 m um den Start, Zusaetze erst ab 80 m" % name, closest >= 25.0 and extra_closest >= 80.0 and extra_closest < 1e9, "%.0f / %.0f m" % [closest, extra_closest])
				check("%s: 70 %% nahe Weg oder Kueste (+-8)" % name, share >= 0.62 and share <= 0.78, "%.0f %%" % (share * 100.0))
				var again := build(f, ru, cfg.world_seed, true)
				check("%s: deterministisch" % name, again.list.size() == cr.list.size() and signature(again.list, again.list.size()) == signature(cr.list, cr.list.size()))
				if preset == &"klein" and sd == 1337 or preset == &"archipel_gross":
					out.append({"name": name, "isle": str(cfg.island_type), "seed": cfg.world_seed, "spawn": [sp.x, sp.y], "base": base, "list": export})
				again.free()
				old.free()
				cr.free()
				f.free()
	check("export_for_hub <= 500 ms je Segment (Median aus 3)", worst_export <= 500.0, "schlechtestes %.0f ms" % worst_export)
	DirAccess.make_dir_recursive_absolute("res://renders")
	FileAccess.open("res://renders/t358_export.json", FileAccess.WRITE).store_string(JSON.stringify(out))

# ---------------------------------------------------------------- Welt

func make_world(save: Dictionary = {}) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		w.pending_save = save
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	return w

func engaged_near(cs: Creatures, p: Vector3) -> int:
	var n := 0
	for c in cs.list:
		var waits: bool = c.get("crowd", false) or c.get("role", &"") == &"wait"   # T313/T358: Wartende sind nicht aktiv
		if not (c["state"] in [&"dead", &"hidden", &"dormant", &"stun"]) and (c["atk"] != &"" or (c["state"] == &"chase" and not waits)) \
				and Vector2(c["pos"].x - p.x, c["pos"].z - p.z).length() <= 15.0:
			n += 1
	return n

func visible_count(cs: Creatures) -> int:
	return cs.list.filter(func(c): return c["state"] != &"hidden").size()

func world_part() -> void:
	var w = await make_world()
	if w == null:
		return
	w.set_process(false)
	var cs: Creatures = w.creatures
	var n_new := cs.list.size()
	var n_extra := cs.list.filter(func(c): return c.get("extra", false)).size()
	check("neue Welt: 27 -> 48 Gegner (nachts), davon %d neu" % n_extra, n_new == 48 and n_extra == 21, "%d" % n_new)
	var d: Dictionary = w.save_dict()
	check("neue Welt merkt: kein Segment mit alter Dichte", d.get("gegner_alt") == [], str(d.get("gegner_alt")))
	# ---- Hub-Liste von vor T358 / neue Hub-Liste
	var full_roster := []
	for c in cs.list:
		full_roster.append([Creatures.hub_kind(c), c["home"].x, c["home"].z])
	if cs.has_method("match_density"):
		cs.call("match_density", full_roster.slice(0, 27))
		var a := cs.list.size()
		cs.call("match_density", full_roster)
		check("Hub-Liste von vor T358 (27): Zusaetze weg; neue Liste: wieder da", a == 27 and cs.list.size() == n_new, "%d, dann %d" % [a, cs.list.size()])
	else:
		check("Hub-Liste von vor T358 (27): Zusaetze weg; neue Liste: wieder da", false, "fehlt")
	# ---- Tag / Nacht und Dreier-Grenze im Einzelspiel (echter Takt advance)
	cs.set_process(false)
	var far := Vector3(1e6, 0, 1e6)
	cs.night = 0.0
	cs.advance(0.1, far)
	var day_vis := visible_count(cs) + cs.list.filter(func(c): return Creatures.is_wolf(c) and c["state"] == &"hidden" and not c.get("nacht", false)).size()
	var night_only := cs.list.filter(func(c): return c.get("nacht", false) and c["state"] == &"hidden").size()
	cs.night = 1.0
	cs.advance(0.1, far)
	check("Einzelspiel: nur-nachts-Gegner tags verborgen, nachts da", night_only == n_new - 43 and cs.list.filter(func(c): return c.get("nacht", false) and c["state"] == &"hidden").is_empty(), "%d tags verborgen" % night_only)
	var p: Vector3 = w.player.global_position
	var around := cs.list.filter(func(c): return Creatures.kind_of(c) == &"").slice(0, 8)
	for i in around.size():
		var c: Dictionary = around[i]
		var q := Vector2(p.x, p.z) + Vector2.from_angle(i * TAU / around.size()) * 12.0
		c["home"] = Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y)
		c["pos"] = c["home"]
		c["state"] = &"rest"
	var peak := 0
	var inside := 0
	var attacks := [0]
	cs.attack_started.connect(func(_i): attacks[0] += 1)
	for step in 300:
		w.vitals.restore()
		cs.advance(0.1, p, [])
		peak = maxi(peak, engaged_near(cs, p))
		inside = maxi(inside, around.filter(func(c): return Vector2(c["pos"].x - p.x, c["pos"].z - p.z).length() <= 15.0).size())
	check("Einzelspiel: 8 Gegner um den Spieler, nie mehr als 3 greifen im 15-m-Umkreis an", peak == 3 and attacks[0] > 0, "Spitze %d, %d Angriffe, dabei bis zu %d im Umkreis" % [peak, attacks[0], inside])
	var victim: Dictionary = around.filter(func(c): return c["state"] == &"chase" or c["atk"] != &"")[0] if peak > 0 else around[0]
	victim["state"] = &"dead"
	victim["atk"] = &""
	victim["respawn"] = 300.0
	for step in 100:
		w.vitals.restore()
		cs.advance(0.1, p, [])
		peak = maxi(peak, engaged_near(cs, p))
	check("faellt einer, rueckt ein Wartender nach", engaged_near(cs, p) == 3 and peak == 3, "jetzt %d" % engaged_near(cs, p))
	w.queue_free()
	await frames(5)
	# ---- Spielstand von vor T358: Feld fehlt
	var old_save: Dictionary = d.duplicate(true)
	old_save.erase("gegner_alt")
	var w2 = await make_world(old_save)
	if w2 == null:
		return
	w2.set_process(false)
	check("Spielstand von vor T358: Heimat hat weiter 27 Gegner", w2.creatures.list.size() == 27, "%d" % w2.creatures.list.size())
	check("... und bleibt so (Feld wird gespeichert)", w2.save_dict().get("gegner_alt") == ["0_0"], str(w2.save_dict().get("gegner_alt")))
	var cfg: WorldConfig = w2.config.duplicate()
	cfg.world_seed = Segments.segment_seed(1337, 3, 0)
	cfg.island_type = IslandTypes.type_of(1337, 3, 0, cfg.islands)
	var parts: Dictionary = w2.segment_prebuild_job(cfg, "3_0")
	var cr3: Creatures = parts["creatures"]
	var extra3 := cr3.list.filter(func(c): return c.get("extra", false)).size()
	check("nie besuchtes Segment derselben Welt bekommt die neue Dichte", extra3 > 0 and cr3.list.size() <= 48, "%d Gegner, %d neu" % [cr3.list.size(), extra3])
	var parts0: Dictionary = w2.segment_prebuild_job(w2.config.duplicate(), "0_0")
	check("zurueck in die Heimat (Vorbau): weiter 27", (parts0["creatures"] as Creatures).list.size() == 27, "%d" % (parts0["creatures"] as Creatures).list.size())

# ---------------------------------------------------------------- Bildzeit

func picture_part() -> void:
	var w = await make_world()
	if w == null:
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w._hud_layer.visible = false
	w.player.set_physics_process(false)
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	var cs: Creatures = w.creatures
	var p: Vector3 = w.player.global_position
	var fwd: Vector3 = -w.player.camera.global_transform.basis.z
	var ahead := Vector2(fwd.x, fwd.z).normalized()
	var side := Vector2(-ahead.y, ahead.x)
	for i in cs.list.size():   # schlechtester Fall: ALLE im Blick, 20..40 m voraus
		var q := Vector2(p.x, p.z) + ahead * (22.0 + float(i / 8) * 4.0) + side * (float(i % 8) - 3.5) * 2.5
		cs.list[i]["home"] = Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y)
		cs.list[i]["pos"] = cs.list[i]["home"]
	var times := {true: PackedFloat32Array(), false: PackedFloat32Array()}
	var code := {true: 0.0, false: 0.0}
	var sizes := {}
	await frames(10)
	for round_i in 10:
		for on: bool in ([true, false] if round_i % 2 == 0 else [false, true]):
			cs.use_extras(on)
			sizes[on] = cs.list.size()
			await frames(4)
			var last := Time.get_ticks_usec()
			for i in 8:
				await process_frame
				var now := Time.get_ticks_usec()
				times[on].append((now - last) / 1000.0)
				last = now
			var t0 := Time.get_ticks_usec()
			for i in 60:
				cs.advance(1.0 / 60.0, Vector3(1e6, 0, 1e6))
			code[on] += (Time.get_ticks_usec() - t0) / 1000.0 / 60.0 / 10.0
	var med := {}
	for on in times:
		var t: PackedFloat32Array = times[on]
		t.sort()
		med[on] = t[t.size() / 2]
	var ratio: float = med[true] / med[false]
	print("METRIC Bildzeit: %d Gegner %.0f ms, %d Gegner %.0f ms (llvmpipe), Verhaeltnis %.3f; Kreaturen-Code je Bild %.2f gegen %.2f ms" % [sizes[true], med[true], sizes[false], med[false], ratio, code[true], code[false]])
	check("Bildzeit mit allen Gegnern im Blick <= +5 %", sizes[true] > sizes[false] and ratio <= 1.05, "%.3f" % ratio)
