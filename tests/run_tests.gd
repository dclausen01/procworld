extends SceneTree

## Kopflose Selbsttests: godot --headless --path . --script res://tests/run_tests.gd
## Exit-Code 0 = grün, 1 = rot. Kein Addon, keine Abhängigkeiten.

var failures: Array[String] = []

## T211: Reihenfolge der Tests (unveraendert). Jeder Test baut seine Systeme (Gelaende, Spieler, Builder, Vegetation ...) mit .new() ausserhalb des
## Szenenbaums; vorher gab sie niemand frei - am Ende standen ~7600 verwaiste Knoten, 23 Skripte/Shader "still in use" und die Rendering-Warnungen
## "Leaked instance dependency". Dazu liessen einige Tests Knoten unter root haengen (GameUi, Builder mit Kamera), die in allen folgenden Tests weiter
## _process liefen und auf die Systeme ihres Tests zeigten. Regel: was ein Test erzeugt - ausserhalb des Baums oder unter root -, gehoert dem Test und
## wird nach ihm freigegeben (_release).
const TESTS: Array[StringName] = [
	&"_test_determinism",
	&"_test_interaction_targets",
	&"_test_sea_fraction",
	&"_test_max_height",
	&"_test_height_at_matches_grid",
	&"_test_lakes_count",
	&"_test_lakes_not_above_land",
	&"_test_lakes_deterministic",
	&"_test_player_drop",
	&"_test_player_walk",
	&"_test_player_water_slows",
	&"_test_player_jump",
	&"_test_player_slope_limit",
	&"_test_player_swims",
	&"_test_time_of_day",
	&"_test_vegetation",
	&"_test_gait",
	&"_test_swim_feel",
	&"_test_tree_collision",
	&"_test_tree_mesh_closed",
	&"_test_near_grass",
	&"_test_gathering",
	&"_test_light_basis",
	&"_test_builder",
	&"_test_roof_rules",
	&"_test_recipes",
	&"_test_statics",
	&"_test_walkable_builds",
	&"_test_alignment",
	&"_test_variance",
	&"_test_species_variants",
	&"_test_door_in_wall",
	&"_test_clusters",
	&"_test_roof_rotation",
	&"_test_roof_orient",
	&"_test_wind_material",
	&"_test_savegame_roundtrip",
	&"_test_savegame_reject",
	&"_test_seed_parse",
	&"_test_sfx_waveforms",
	&"_test_step_grass_soft",
	&"_test_floor_clears_grass",
	&"_test_furniture",
	&"_test_lights",
	&"_test_floor_clips",
	&"_test_season_switch_cover",
	&"_test_carpenter_branch",
	&"_test_t91_legacy_stock",
	&"_test_bed",
	&"_test_explore",
	&"_test_flower_patches",
	&"_test_boat",
	&"_test_seasonal_materials",
	&"_test_gentle_terrain",
	&"_test_world_edge",
	&"_test_lake_edge",
	&"_test_hand_view_shader",
	&"_test_map_live_marker",
	&"_test_segment_seeds",
	&"_test_round_peaks",
	&"_test_special_hud",
	&"_test_boat_carry",
	&"_test_ceiling",
	&"_test_variety",
	&"_test_door_press",
	&"_test_bevel",
	&"_test_climbing",
	&"_test_wax_seasons",
	&"_test_walltorch",
	&"_test_window",
	&"_test_t92_panel_layout",
	&"_test_t87_chunks",
	&"_test_t88_archipelago",
	&"_test_t88_parscatter",
	&"_test_t88_far_precision",
	&"_test_t93_stable_keys",
	&"_test_t93_tiles",
	&"_test_t93_lazy_field",
	&"_test_t95_big_world_save",
	&"_test_wildlife",
	&"_test_animal_motion",
	&"_test_hand_tool",
	&"_test_lantern",
	&"_test_tool_swimming",
	&"_test_creatures",
	&"_test_creature_attack",
	&"_test_weather",
	&"_test_snow_vegetation",
	&"_test_seasons",
	&"_test_debug_panel",
	&"_test_clouds",
	&"_test_rain_cover",
	&"_test_crosshair",
	&"_test_piece_material",
	&"_test_sfx_wind",
	&"_test_feedback_logic",
	&"_test_harvest_signal",
	&"_test_photo",
	&"_test_photo_home",
	&"_test_ruins_placement",
	&"_test_ruins_walls",
	&"_test_landmarks",
	&"_test_fund_segments",
	&"_test_landmark_loot",
	&"_test_ruins_mesh",
	&"_test_ruins_clear_vegetation",
	&"_test_flowers",
	&"_test_far_nodes_visible",
	&"_test_quest_log",
	&"_test_quest_text_compass",
	# Eingabetests brauchen Nodes im Baum: erst nach dem ersten Frame (root ist in _initialize noch nicht im Baum).
	&"_test_remove_input",
	&"_test_ui_input",
	&"_test_ruins_collision_input",
	&"_test_doorleaf_input",
	&"_test_doorleaf_savegame",
	&"_test_unlocks_logic",
	&"_test_workbench_input",
	&"_test_workbench_savegame",
	&"_test_fundstufe_logic",
	&"_test_fundstufe_input",
	&"_test_fundstufe_savegame",
	&"_test_techtree_input",
	&"_test_pois_loot_input",
	&"_test_quest_end_to_end",
	&"_test_quest_no_dead_end_wrapper",
	&"_test_savegame_v2",
]

func _initialize() -> void:
	var released := 0
	for t: StringName in TESTS:
		var before := {}
		for id in Node.get_orphan_node_ids():
			before[id] = true
		var kids := {}
		for c in root.get_children(true):
			kids[c.get_instance_id()] = true
		await call(t)
		released += _release(before, kids)
	print("INFO T211: nach den Tests freigegeben: %d verwaiste Knoten (Wurzeln samt Kindern), uebrig %d" % [released, Node.get_orphan_node_ids().size()])
	if failures.is_empty():
		print("TESTS OK")
		quit(0)
	else:
		for f in failures:
			printerr("FAIL: ", f)
		quit(1)

## T211: Knoten freigeben, die waehrend eines Tests entstanden sind: erst die neuen Kinder von root (nicht in `kids`), dann die neuen verwaisten Wurzeln
## (nicht in `before`, ohne Elternknoten) - free() nimmt die Kinder mit. Gibt die Zahl der freigegebenen Knoten (samt Kindern) zurueck.
func _release(before: Dictionary, kids: Dictionary) -> int:
	var n := 0
	for c in root.get_children(true):
		if kids.has(c.get_instance_id()):
			continue
		n += 1 + c.find_children("*", "", true, false).size()
		root.remove_child(c)
		c.free()
	for id in Node.get_orphan_node_ids():
		if before.has(id):
			continue
		var o := instance_from_id(id) as Node
		if o == null or o.get_parent() != null:
			continue
		n += 1 + o.find_children("*", "", true, false).size()
		o.free()
	return n

func _expect(cond: bool, msg: String) -> void:
	if not cond:
		failures.append(msg)

func _field(seed_value: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.world_seed = seed_value
	return _field_from(cfg)

func _field_from(cfg: WorldConfig) -> HeightField:
	var f := HeightField.new()
	f.generate(cfg)
	return f

## T511-Nachbar: Angebote mit Text-Ziel (Tauschen, Feld) und mit Knoten-Ziel (Katze, Hund) nebeneinander: E und Shift+E finden trotzdem ihr Paar.
func _test_interaction_targets() -> void:
	var cat := Node.new()
	var pet := {"key": &"e", "target": cat, "text": "Katze streicheln"}
	var deal := {"key": &"h", "target": "trade2", "text": "Tauschen"}
	var win: Dictionary = Interactions.winners([deal, pet])
	_expect(win.has("best") and win["best"] == deal and (win["e"] as Dictionary).is_empty(), "Vermittler: H-Angebot neben der Katze: %s" % [win])
	win = Interactions.winners([pet, deal, {"key": &"shift_e", "target": cat, "text": "Katze Zusatz"}])
	_expect(win["e"] == pet and win["shift"].get("text", "") == "Katze Zusatz", "Vermittler: E/Shift+E an der Katze neben einem Text-Ziel: %s" % [win])
	cat.free()

func _test_determinism() -> void:
	var a := _field(1337)
	var b := _field(1337)
	_expect(a.heights == b.heights, "gleicher Seed erzeugt unterschiedliche Hoehen")

func _test_sea_fraction() -> void:
	var f := _field(1337)
	var under := 0
	for h in f.heights:
		if h < f.water_level:
			under += 1
	var ratio := float(under) / float(f.heights.size())
	var want := f.config.sea_fraction
	_expect(absf(ratio - want) < 0.06, "Wasseranteil %.3f statt %.3f" % [ratio, want])

func _test_max_height() -> void:
	var f := _field(1337)
	var top := -1e9
	for h in f.heights:
		top = maxf(top, h)
	var want := f.config.max_height_m
	# T98: liegt die hoechste Stelle im Randstreifen, schneidet der Kuestendeckel sie an: dann darunter, nie darueber
	_expect(top <= want + 0.01 and top > want * 0.85, "Maximalhoehe %.1f (Soll %.1f, hoechstens angeschnitten)" % [top, want])

func _test_height_at_matches_grid() -> void:
	var f := _field(1337)
	var n := f.config.resolution
	var i := 150
	var j := 120
	var x := (i - n * 0.5) * f.cell
	var z := (j - n * 0.5) * f.cell
	var grid := f.heights[j * n + i]
	var sampled := f.height_at(x, z)
	_expect(absf(grid - sampled) < 0.05, "height_at %.3f != Gitter %.3f" % [sampled, grid])

func _test_lakes_count() -> void:
	var f := _field(1337)
	var big: int = f.lake_map.count_larger_than(2000.0)
	_expect(big >= 3, "nur %d Binnen-Seen > 2000 m2" % big)

## Wasser steht nie unter höherem Land: jede Seezelle liegt <= Seespiegel,
## und kein Seespiegel liegt unter dem Meer.
func _test_lakes_not_above_land() -> void:
	var f := _field(1337)
	var lm: LakeMap = f.lake_map
	var bad := 0
	for l in lm.lakes:
		for c in l["cells"]:
			if f.heights[c] > l["level"] + 0.001:
				bad += 1
		if l["level"] <= f.water_level:
			bad += 1
	_expect(bad == 0, "%d Seezellen liegen ueber dem Seespiegel" % bad)

func _test_lakes_deterministic() -> void:
	var a: LakeMap = _field(1337).lake_map
	var b: LakeMap = _field(1337).lake_map
	_expect(a.lakes.size() == b.lakes.size(), "Seenzahl nicht deterministisch")
	_expect(is_equal_approx(a.total_area(), b.total_area()), "Seenflaeche nicht deterministisch")
	_expect(a.lake_id == b.lake_id, "Seen-Zuordnung nicht deterministisch")

func _player(f: HeightField, x: float, z: float) -> PlayerController:
	var p := PlayerController.new()
	p.setup(f)
	p.place_at(x, z)
	return p

## Aus +200 m fallen lassen: landet auf dem Gelände.
func _test_player_drop() -> void:
	var f := _field(1337)
	var p := _player(f, 50.0, -80.0)
	p.position.y = f.height_at(50.0, -80.0) + 200.0
	for k in 600:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var want := f.height_at(p.position.x, p.position.z)
	_expect(absf(p.position.y - want) <= 0.2, "Fall: y %.2f statt Gelaende %.2f" % [p.position.y, want])
	_expect(absf(p.head_clearance() - PlayerController.EYE_HEIGHT) <= 0.2, "Kopfhoehe %.2f" % p.head_clearance())

## Geradeaus (Sprint) über hügeliges Gelände: nie unter dem Boden, Kopf auf 1,7 m.
func _test_player_walk() -> void:
	var f := _field(1337)
	var best := Vector2.ZERO
	var best_var := -1.0
	for sx in range(-300, 301, 100):
		for sz in range(-300, 301, 100):
			var lo := 1e9
			var hi := -1e9
			var steepest := 0.0
			var wet := false
			for t in 60:
				var h := f.height_at(sx, sz - t * 1.5)
				if t > 0:
					steepest = maxf(steepest, absf(h - f.height_at(sx, sz - (t - 1) * 1.5)) / 1.5)
				wet = wet or h < f.water_level + 3.0
				lo = minf(lo, h)
				hi = maxf(hi, h)
			# Strecke muss begehbar sein (unter dem Steigungslimit), trocken und hügelig.
			if not wet and steepest < 0.8 and hi - lo > best_var:
				best_var = hi - lo
				best = Vector2(sx, sz)
	_expect(best_var > 5.0, "kein huegeliger Teststart gefunden (%.1f m)" % best_var)
	var p := _player(f, best.x, best.y)
	var worst := 0.0
	var steps_ok := true
	for k in 100:
		p.step(1.0 / 60.0, Vector2(0, 1), false, true)
		worst = maxf(worst, f.height_at(p.position.x, p.position.z) - p.position.y)
		if absf(p.head_clearance() - PlayerController.EYE_HEIGHT) > 0.2:
			steps_ok = false
	_expect(worst <= 0.01, "Durchgefallen: %.2f m unter Gelaende" % worst)
	_expect(steps_ok, "Kopfhoehe weicht von 1,7 m ab")
	_expect(Vector2(p.position.x - best.x, p.position.z - best.y).length() > 5.0, "Spieler ist nicht vorangekommen")

## Im Wasser ist man langsamer als an Land.
func _test_player_water_slows() -> void:
	var f := _field(1337)
	var n := f.config.resolution
	var wet := Vector2.ZERO
	var found := false
	for j in range(40, n - 40, 7):
		for i in range(40, n - 40, 7):
			if not found and f.heights[j * n + i] < f.water_level - 3.0:
				wet = Vector2((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell)
				found = true
	_expect(found, "keine Wasserstelle gefunden")
	var p := _player(f, wet.x, wet.y)
	p.position.y = f.water_level - 1.0
	p.step(1.0 / 60.0, Vector2(0, 1), false, true)
	_expect(p.in_water, "in_water nicht gesetzt")
	var v := Vector2(p.velocity.x, p.velocity.z).length()
	_expect(v < PlayerController.WALK_SPEED, "Wasser bremst nicht: %.2f m/s" % v)

func _test_player_jump() -> void:
	var f := _field(1337)
	var p := _player(f, 50.0, -80.0)
	p.step(1.0 / 60.0, Vector2.ZERO, true, false)
	_expect(p.position.y > f.height_at(50.0, -80.0) + 0.05, "Sprung hebt nicht ab")
	for k in 120:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	_expect(p.on_ground, "nach Sprung nicht gelandet")

## Steilste Stelle der Karte: gegen die Flanke laufen führt nie über MAX_SLOPE hinaus.
func _test_player_slope_limit() -> void:
	var f := _field(1337)
	var n := f.config.resolution
	var best := Vector2.ZERO
	var best_s := 0.0
	var dir := Vector2.ZERO
	for j in range(8, n - 8, 3):
		for i in range(8, n - 8, 3):
			var h := f.heights[j * n + i]
			if h < f.water_level + 2.0 or f.lake_map.lake_id[j * n + i] >= 0 or f.water_surface_at((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell) > h - 2.0:
				continue   # T103: nicht in/an einem Bergsee (Auftrieb wuerde den Spieler hochtragen)
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var s := (f.heights[(j + int(d.y) * 2) * n + i + int(d.x) * 2] - h) / (2.0 * f.cell)
				var far_s := (f.heights[(j + int(d.y) * 8) * n + i + int(d.x) * 8] - h) / (8.0 * f.cell)   # T103: Wand muss auf 8 Zellen anhalten (gerundete Kuppen laufen oben flach aus)
				if s > 1.5 and s < 4.0 and far_s > 1.2 and s > best_s:
					best_s = s
					best = Vector2((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell)
					dir = d
	_expect(best_s > PlayerController.MAX_SLOPE, "keine Steilwand gefunden (%.2f)" % best_s)
	var p := _player(f, best.x, best.y)
	var h_start := p.position.y
	# Blick in Wandrichtung: wish = Basis(UP, yaw) * (0,0,-1)
	p.yaw = atan2(-dir.x, -dir.y)   # T103: Vorzeichen (vorher lief der Spieler bei z-Waenden von der Wand weg)
	for k in 240:
		p.step(1.0 / 60.0, Vector2(0, 1), false, true)
	var climbed := p.position.y - h_start
	var moved := Vector2(p.position.x - best.x, p.position.z - best.y).length()
	_expect(moved < 240.0 / 60.0 * PlayerController.SPRINT_SPEED * 0.9, "Steilwand ungebremst (%.1f m gelaufen)" % moved)
	_expect(climbed <= PlayerController.MAX_SLOPE * moved + 1.0, "Wand hochgelaufen: +%.1f m auf %.1f m" % [climbed, moved])

## Tiefes Wasser: der Spieler schwimmt an der Oberfläche statt am Grund zu laufen.
func _test_player_swims() -> void:
	var f := _field(1337)
	var n := f.config.resolution
	var deep := Vector2.ZERO
	var found := false
	for j in range(40, n - 40, 5):
		for i in range(40, n - 40, 5):
			if not found and f.heights[j * n + i] < f.water_level - 8.0:
				deep = Vector2((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell)
				found = true
	_expect(found, "keine tiefe Stelle gefunden")
	var p := _player(f, deep.x, deep.y)
	var surface := f.water_surface_at(deep.x, deep.y)
	p.position.y = surface + 2.0
	for k in 240:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	_expect(p.swimming, "schwimmt nicht")
	var ground := f.height_at(p.position.x, p.position.z)
	_expect(p.position.y > surface - PlayerController.SWIM_DEPTH - 0.3, "sinkt: y %.2f, Oberflaeche %.2f" % [p.position.y, surface])
	_expect(p.position.y > ground + 3.0, "am Grund statt an der Oberflaeche")
	_expect(p.position.y + PlayerController.EYE_HEIGHT > surface, "Kopf unter Wasser")

## Sonne wandert, Licht ändert Farbe/Stärke: 08:00, 13:00, 21:00 sind unterscheidbar.
func _test_time_of_day() -> void:
	var sun := DirectionalLight3D.new()
	var env := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	var tod := TimeOfDay.new()
	tod.setup(sun, env, sky)
	var morning := tod.sun_energy(8.0)
	var noon := tod.sun_energy(13.0)
	var night := tod.sun_energy(21.0)
	_expect(noon > morning and morning > night, "Energie 08/13/21: %.2f %.2f %.2f" % [morning, noon, night])
	_expect(night < 0.01, "Nacht nicht dunkel: %.3f" % night)
	_expect(tod.sun_color(8.0).b < tod.sun_color(13.0).b - 0.05, "Morgenlicht nicht waermer als Mittag")
	_expect(tod.elevation(13.0) > 0.8 and tod.elevation(21.0) < 0.0, "Sonnenstand falsch")
	_expect(tod.moon_energy(21.0) > 0.2 and tod.moon_energy(2.0) > 0.2, "Mond nachts zu schwach: %.2f %.2f" % [tod.moon_energy(21.0), tod.moon_energy(2.0)])
	_expect(tod.moon_energy(13.0) < 0.01, "Mond am Tag an")
	tod.hour = 13.0
	var noon_dir := -sun.basis.z
	tod.hour = 8.0
	_expect((-sun.basis.z).distance_to(noon_dir) > 0.3, "Sonne dreht sich nicht")
	tod.hour = 13.0
	var top_day := sky.sky_top_color
	tod.hour = 21.0
	_expect(sky.sky_top_color.get_luminance() < top_day.get_luminance() * 0.2, "Himmel folgt nicht")
	_expect(env.ambient_light_energy < 0.35 and env.ambient_light_energy > 0.1, "Umgebungslicht nachts nicht im Mondlicht-Bereich: %.2f" % env.ambient_light_energy)
	# T41/T147: Tageslaenge 3600 s (+-1 %), Start 09:00, Sonnenhoechststand 13:00 +- 1 h
	var fresh := TimeOfDay.new()
	_expect(is_equal_approx(fresh.hour, 9.0), "T41: Startzeit nicht 09:00")
	_expect(absf(24.0 / fresh.hours_per_second - 3600.0) <= 36.0, "T41: Tageslaenge %.0f s" % (24.0 / fresh.hours_per_second))
	var best_h := 0.0
	var best_e := -2.0
	for i in 240:
		var hh := i * 0.1
		if tod.elevation(hh) > best_e:
			best_e = tod.elevation(hh)
			best_h = hh
	_expect(absf(best_h - 12.0) <= 1.5, "T41: Hoechststand um %.1f h" % best_h)
	# Simulierter Lauf: 3600 Echtsekunden in 0,1-s-Schritten = genau ein Tag
	var sim := TimeOfDay.new()
	sim.hour = 9.0
	for i in 36000:
		sim.hour = sim.hour + sim.hours_per_second * 0.1
	_expect(absf(sim.hour - 9.0) < 0.01 or absf(sim.hour - 9.0 - 24.0) < 0.01 or absf(sim.hour - 9.0 + 24.0) < 0.01, "T41: nach 3600 s nicht wieder 09:00 (%.3f)" % sim.hour)
	print("INFO T41: Tag = %.0f s, Hoechststand der Sonne bei %.1f h (Tilt), Start %.1f h" % [24.0 / fresh.hours_per_second, best_h, fresh.hour])
	fresh.free()
	sim.free()
	sun.free()
	tod.free()

## Alte Vegetation (Spielstand ohne Inseltypen, gen.islands = ""): zwei Fichten-Varianten, 3 Holz je Baum. Die Baumarten (T302) pruefen
## _test_species_variants und tools/tree_species_check.sh.
func _vegetation(seed_value: int, islands := "") -> Vegetation:
	var cfg := WorldConfig.new()
	cfg.world_seed = seed_value
	cfg.islands = islands
	var v := Vegetation.new()
	v.build(_field_from(cfg))
	return v

## T302: Baumarten (neue Welt, Heimat): jeder Holzknoten liegt in genau der MultiMesh-Variante seiner Art (Abbildung bijektiv),
## leere Arten-Knoten sind unsichtbar, Gegenprobe alte Welt: nur Varianten 0/1.
func _test_species_variants() -> void:
	var v := _vegetation(1337, "types1")
	_expect(v.species_mode(), "T302: neue Welt ohne Baumarten")
	var seen := {}
	var ok := true
	var per := {}
	for k in v.tree_xf.size():
		var slot := v.slot_of(&"wood", k)
		var vi: int = v.variant_nodes[&"wood"].find(slot[0])
		var key := Vector2i(vi, slot[1])
		ok = ok and vi == v.wood_variant(v.tree_xf[k].origin) and vi == v.species_of(k) and slot[1] < slot[0].multimesh.instance_count and not seen.has(key)
		seen[key] = true
		per[vi] = int(per.get(vi, 0)) + 1
	_expect(ok and seen.size() == v.tree_xf.size(), "T302: Holz-Abbildung auf Arten nicht bijektiv")
	_expect(per.has(TreeSpecies.EICHE) and per.has(TreeSpecies.BIRKE) and not per.has(TreeSpecies.PALME), "T302: Heimat-Arten falsch %s" % str(per))
	var vis_ok := true
	for n: MultiMeshInstance3D in v.variant_nodes[&"wood"]:
		vis_ok = vis_ok and (n.visible == (n.multimesh.instance_count > 0))
	_expect(vis_ok, "T302: leere Arten-Knoten sichtbar oder volle unsichtbar")
	var old := _vegetation(1337)
	var olds := {}
	for k in old.tree_xf.size():
		olds[old.species_of(k)] = true
	_expect(olds.keys().all(func(x): return x <= 1) and old.variant_nodes[&"wood"].size() == 2, "T302: alte Welt hat Baumarten %s" % str(olds.keys()))
	print("INFO T302 Arten Heimat: ", per)

## Bäume: vorhanden, deterministisch, nie im Wasser/über der Schneegrenze, ein MultiMesh je Typ.
func _test_vegetation() -> void:
	var a := _vegetation(1337)
	var b := _vegetation(1337)
	_expect(a.tree_xf.size() > 0, "keine Baeume")
	_expect(a.grass_xf.size() > 0, "kein Gras")
	_expect(a.tree_xf == b.tree_xf and a.grass_xf == b.grass_xf, "Vegetation nicht deterministisch")
	var f := a.terrain
	var bad_water := 0
	var bad_snow := 0
	var bad_steep := 0
	for t in a.tree_xf:
		var o := t.origin
		if f.height_at(o.x, o.z) < f.water_surface_at(o.x, o.z):
			bad_water += 1
		if o.y > Vegetation.TREE_MAX_H:
			bad_snow += 1
		if a.slope_at(o.x, o.z) > Vegetation.TREE_MAX_SLOPE + 0.001:
			bad_steep += 1
	_expect(bad_water == 0, "%d Baeume im Wasser" % bad_water)
	_expect(bad_snow == 0, "%d Baeume ueber der Schneegrenze" % bad_snow)
	_expect(bad_steep == 0, "%d Baeume an Steilhaengen" % bad_steep)
	var mm_count := 0
	for ch in a.get_children():
		if ch is MultiMeshInstance3D:
			mm_count += 1
	_expect(mm_count > 0 and mm_count < 20, "MultiMesh-Zahl %d" % mm_count)
	var tcount := 0
	for n: MultiMeshInstance3D in a.variant_nodes[&"wood"]:
		tcount += n.multimesh.instance_count
	_expect(tcount == a.tree_xf.size(), "MultiMesh-Zahl != Baumzahl")
	var c := Vegetation.new()
	var cfg := WorldConfig.new()
	cfg.world_seed = 4242
	c.build(_field_from(cfg))
	_expect(c.tree_xf != a.tree_xf, "anderer Seed, gleiche Baeume")
	print("INFO Baeume ", a.tree_xf.size(), " Gras ", a.grass_xf.size())


## Vorwärtsgeschwindigkeit je Schritt (Strecke entlang der Blickrichtung / dt).
func _forward_speeds(p: PlayerController, steps: int, move: Vector2, sprint: bool) -> Array:
	var speeds: Array[float] = []
	var dir := Vector2(0, -1).rotated(-p.yaw)
	var min_adv := 1e9
	for k in steps:
		var before := Vector2(p.position.x, p.position.z)
		p.step(1.0 / 60.0, move, false, sprint)
		var d := Vector2(p.position.x, p.position.z) - before
		var adv := d.dot(dir * signf(move.y))
		min_adv = minf(min_adv, adv)
		speeds.append(adv * 60.0)
	return [speeds, min_adv]

func _mean_std(a: Array) -> Vector2:
	var m := 0.0
	for v in a:
		m += v
	m /= a.size()
	var q := 0.0
	for v in a:
		q += (v - m) * (v - m)
	return Vector2(m, sqrt(q / a.size()))

## Ebene trockene Stelle für Gangtests.
func _flat_spot(f: HeightField) -> Vector2:
	for r in range(0, 400, 25):
		for a in 16:
			var x := cos(a / 16.0 * TAU) * r
			var z := sin(a / 16.0 * TAU) * r
			var ok := f.height_at(x, z) > f.water_level + 4.0
			for k in range(0, 60, 4):
				if not ok:
					break
				ok = absf(f.height_at(x, z - k) - f.height_at(x, z)) < 1.0 and f.height_at(x, z - k) > f.water_level + 4.0
			if ok:
				return Vector2(x, z)
	return Vector2(50, -80)

## T103: ebene Stelle fuer Tests mit Zielen vor (+z) und neben dem Spieler (z -2..+5 m, x +-5 m, hoechstens 0,5 m Hoehenunterschied).
func _flat_spot_wide(f: HeightField) -> Vector2:
	for r in range(0, 500, 10):
		for a in 16:
			var x := snappedf(cos(a / 16.0 * TAU) * r, 2.0)
			var z := snappedf(sin(a / 16.0 * TAU) * r, 2.0)
			var ok := f.height_at(x, z) > f.water_level + 4.0
			for dz in range(-2, 6, 1):
				for dx in range(-5, 6, 1):
					if not ok:
						break
					ok = absf(f.height_at(x + dx, z + dz) - f.height_at(x, z)) < 0.5
			if ok:
				return Vector2(x, z)
	return _flat_spot(f)

func _test_gait() -> void:
	var f := _field(1337)
	var s := _flat_spot(f)
	var p := _player(f, s.x, s.y)
	var r := _forward_speeds(p, 180, Vector2(0, 1), false)
	var ms := _mean_std(r[0])
	_expect(ms.y / ms.x > 0.12, "Schritt zu gleichmaessig: Std %.1f %%" % (100.0 * ms.y / ms.x))
	_expect(absf(ms.x - PlayerController.WALK_SPEED) < PlayerController.WALK_SPEED * 0.10, "Mittel %.2f statt %.1f" % [ms.x, PlayerController.WALK_SPEED])
	_expect(r[1] > -0.01, "Rueckwaertssprung %.3f m" % r[1])
	var idle := _player(f, s.x, s.y)
	var ri := _forward_speeds(idle, 60, Vector2.ZERO, false)
	_expect(_mean_std(ri[0]).y < 0.001, "Stillstand schwankt")
	var back := _player(f, s.x, s.y)
	var rb := _forward_speeds(back, 120, Vector2(0, -1), false)
	_expect(_mean_std(rb[0]).y < 0.001, "Rueckwaertslauf schwankt")
	print("INFO Gang walk: mean %.2f std %.1f%%" % [ms.x, 100.0 * ms.y / ms.x])

func _deep_spot(f: HeightField) -> Vector2:
	var n := f.config.resolution
	for j in range(40, n - 40, 5):
		for i in range(40, n - 40, 5):
			if f.heights[j * n + i] < f.water_level - 8.0:
				return Vector2((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell)
	return Vector2.ZERO

func _test_swim_feel() -> void:
	var f := _field(1337)
	var d := _deep_spot(f)
	var surface := f.water_surface_at(d.x, d.y)
	var p := _player(f, d.x, d.y)
	p.position.y = surface - 0.5
	for k in 120:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	_expect(p.swimming, "schwimmt nicht")
	var eye_above := p.position.y + p.eye_height - surface
	_expect(eye_above <= 0.12 and eye_above > 0.0, "Auge %.2f m ueber Wasser" % eye_above)
	# Übergang ohne Sprung: Kamerahöhe ändert sich pro Frame nur wenig.
	var q := _player(f, d.x, d.y)
	q.position.y = surface - 0.5
	var last := q.eye_height
	var jump := 0.0
	for k in 120:
		q.step(1.0 / 60.0, Vector2.ZERO, false, false)
		jump = maxf(jump, absf(q.eye_height - last))
		last = q.eye_height
	_expect(jump < 0.1, "Kamerasprung %.3f m" % jump)
	# Tempo und Zyklus
	var sw := _forward_speeds(p, 240, Vector2(0, 1), false)
	var sms := _mean_std(sw[0])
	_expect(sms.x <= PlayerController.WALK_SPEED * 0.6, "Schwimmen zu schnell: %.2f" % sms.x)
	var sp := _player(f, d.x, d.y)
	sp.position.y = surface - 1.1
	for k in 30:
		sp.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var fast := _mean_std(_forward_speeds(sp, 240, Vector2(0, 1), true)[0])
	_expect(fast.x <= PlayerController.WALK_SPEED * 0.6, "Sprint-Schwimmen ueber 60 %%: %.2f" % fast.x)
	_expect(fast.x > sms.x, "Sprint beschleunigt Schwimmen nicht (%.2f <= %.2f)" % [fast.x, sms.x])
	var s := _flat_spot(f)
	var walker := _player(f, s.x, s.y)
	var wms := _mean_std(_forward_speeds(walker, 180, Vector2(0, 1), false)[0])
	_expect(sms.y / sms.x > wms.y / wms.x, "Schwimmzyklus nicht ausgepraegter (%.2f vs %.2f)" % [sms.y / sms.x, wms.y / wms.x])
	# Leertaste im Wasser: Höhe ändert sich nicht messbar.
	var j := _player(f, d.x, d.y)
	j.position.y = surface - 1.1
	for k in 120:
		j.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var y0 := j.position.y
	for k in 60:
		j.step(1.0 / 60.0, Vector2.ZERO, true, false)
	_expect(absf(j.position.y - y0) < 0.01, "Sprung im Wasser: %.3f m/s" % (j.position.y - y0))
	# An Land unverändert 1,7 m
	var land := _player(f, s.x, s.y)
	for k in 30:
		land.step(1.0 / 60.0, Vector2.ZERO, false, false)
	_expect(is_equal_approx(land.eye_height, 1.7) and absf(land.head_clearance() - 1.7) < 0.01, "Kopfhoehe an Land %.2f" % land.head_clearance())
	print("INFO Schwimmen: Auge %.2f m, mean %.2f std %.1f%% (Lauf %.1f%%), Sprint %.2f" % [eye_above, sms.x, 100.0 * sms.y / sms.x, 100.0 * wms.y / wms.x, fast.x])

func _test_tree_collision() -> void:
	var v := _vegetation(1337)
	_expect(v.tree_xf.size() > 0, "keine Baeume fuer Kollision")
	var f := v.terrain
	var hit := 0
	var tested := 0
	var min_ratio := 1e9
	for idx in range(0, v.tree_xf.size(), maxi(1, v.tree_xf.size() / 12)):
		var o := v.tree_xf[idx].origin
		var rad: float = v._tree_radius[idx]
		var p := PlayerController.new()
		p.setup(f, v)
		# 6 m vor dem Stamm starten, frontal (Blick auf die Stammachse)
		p.place_at(o.x, o.z + 6.0)
		p.yaw = 0.0
		var closest := 1e9
		for k in 200:
			p.step(1.0 / 60.0, Vector2(0, 1), false, false)
			closest = minf(closest, Vector2(p.position.x - o.x, p.position.z - o.z).length())
		tested += 1
		min_ratio = minf(min_ratio, closest - rad)
		if closest < rad - 0.001:
			hit += 1
	_expect(tested > 0 and hit == 0, "%d von %d Baeumen durchdrungen" % [hit, tested])
	# Gras/Buesche blockieren nicht: Raster kennt nur Baeume.
	var g := v.grass_xf[0].origin
	var free := v.push_out(Vector2(g.x, g.z), PlayerController.BODY_RADIUS)
	var near_tree := false
	for k in v.tree_xf.size():
		if Vector2(v.tree_xf[k].origin.x - g.x, v.tree_xf[k].origin.z - g.z).length() < v._tree_radius[k] + PlayerController.BODY_RADIUS:
			near_tree = true
	if not near_tree:
		_expect(free.is_equal_approx(Vector2(g.x, g.z)), "Gras blockiert")
	print("INFO Baumkollision: ", tested, " Baeume getestet, geringster Abstand ueber Stammradius ", "%.3f" % min_ratio, " m, Raster-Zellen ", v._tree_grid.size(), ", CollisionShapes 0")

func _test_tree_mesh_closed() -> void:
	var v := _vegetation(1337)
	var mesh: ArrayMesh = v.trees.multimesh.mesh
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var key := func(p: Vector3) -> String:
		return "%d,%d,%d" % [roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0)]
	var undirected := {}
	var directed := {}
	var volume := 0.0
	var degenerate := 0
	for t in range(0, idx.size(), 3):
		var ks := [key.call(verts[idx[t]]), key.call(verts[idx[t + 1]]), key.call(verts[idx[t + 2]])]
		if ks[0] == ks[1] or ks[1] == ks[2] or ks[0] == ks[2]:
			degenerate += 1
		volume += verts[idx[t]].dot(verts[idx[t + 1]].cross(verts[idx[t + 2]])) / 6.0
		for e in 3:
			var a: String = ks[e]
			var b: String = ks[(e + 1) % 3]
			var u := a + "|" + b if a < b else b + "|" + a
			undirected[u] = int(undirected.get(u, 0)) + 1
			directed[a + ">" + b] = int(directed.get(a + ">" + b, 0)) + 1
	var bad := 0
	for u in undirected:
		if undirected[u] != 2:
			bad += 1
	var bad_dir := 0
	for d in directed:
		if directed[d] != 1:
			bad_dir += 1
	_expect(degenerate == 0, "%d degenerierte Dreiecke" % degenerate)
	_expect(bad == 0, "%d Kanten nicht genau zweimal verwendet (von %d)" % [bad, undirected.size()])
	_expect(bad_dir == 0, "%d Kanten mit inkonsistenter Wicklung" % bad_dir)
	_expect(volume < 0.0, "Wicklung zeigt nach innen (Volumen %.2f)" % volume)
	print("INFO Baum-Mesh: ", undirected.size(), " Kanten, alle genau 2x, Volumen %.1f m3" % absf(volume))

func _test_near_grass() -> void:
	var a := _vegetation(1337)
	var b := _vegetation(1337)
	# Wiese suchen: mehrere Zentren, dort Nah-Gras bauen
	var total_max := 0
	var any := false
	for c in [Vector3(0, 0, 0), Vector3(200, 0, -150), Vector3(-250, 0, 100)]:
		a.update_near_grass(c)
		b.update_near_grass(c)
		any = any or a.near_xf.size() > 0
		total_max = maxi(total_max, a.grass_total())
		_expect(a.near_xf == b.near_xf, "Nah-Gras nicht deterministisch")
		_expect(a.near_xf.size() <= Vegetation.NEAR_MAX, "Nah-Gras ueber Limit")
	_expect(any, "kein Nah-Gras")
	_expect(total_max < 25000, "Gras-Instanzen %d >= 25000" % total_max)
	# Reihenfolge der Bewegung darf nichts ändern
	var c2 := _vegetation(1337)
	c2.update_near_grass(Vector3(900, 0, 900))
	c2.update_near_grass(Vector3(200, 0, -150))
	var d := _vegetation(1337)
	d.update_near_grass(Vector3(200, 0, -150))
	_expect(c2.near_xf == d.near_xf, "Nah-Gras haengt vom Weg ab")
	var mm := 0
	for ch in a.get_children():
		if ch is MultiMeshInstance3D:
			mm += 1
	_expect(mm == 5 + 3, "MultiMesh-Zahl %d statt 8 (5 Typen + je 1 zweite Variante fuer Baeume, Felsen, Buesche)" % mm)
	print("INFO Gras: fern ", a.grass_xf.size(), ", nah max ", total_max - a.grass_xf.size(), ", gesamt max ", total_max)

## T12: Ernte. Ein Knoten in Reichweite, der keine Nachbarn hat, damit "nur dieser" geerntet wird.
func _isolated(g: Gathering, kind: StringName) -> int:
	for id in g.kinds.size():
		if g.kinds[id] != kind:
			continue
		var alone := true   # T103: Abstand in der Ebene (wie nearest_ready), an Steilwaenden liegen Knoten uebereinander
		for o in g.kinds.size():
			if o != id and Vector2(g.positions[o].x - g.positions[id].x, g.positions[o].z - g.positions[id].z).length() < 12.0:
				alone = false
				break
		if alone:
			return id
	return -1

func _test_gathering() -> void:
	var a := _vegetation(1337)
	var b := _vegetation(1337)
	_expect(a.rock_xf.size() >= 20, "zu wenige Felsbrocken: %d" % a.rock_xf.size())
	_expect(a.bush_xf.size() >= 20, "zu wenige Buesche: %d" % a.bush_xf.size())
	_expect(a.rock_xf == b.rock_xf and a.bush_xf == b.bush_xf, "Felsen/Buesche nicht deterministisch")
	var steep := 0
	for r in a.rock_xf:
		if a.slope_at(r.origin.x, r.origin.z) >= Vegetation.ROCK_MIN_SLOPE - 0.1:
			steep += 1
	_expect(steep > a.rock_xf.size() * 0.8, "Felsbrocken liegen nicht am Hang (%d/%d)" % [steep, a.rock_xf.size()])
	var inv := Inventory.new()
	_expect(inv.is_empty(), "Inventar startet nicht leer")
	var g := Gathering.new()
	g.setup(a, inv)
	var want := {&"wood": 3, &"stone": 3, &"fiber": 2}
	for kind in [&"wood", &"stone", &"fiber"]:
		var id := _isolated(g, kind)
		_expect(id >= 0, "kein isolierter Knoten: %s" % kind)
		if id < 0:
			continue
		var pos := g.positions[id] + Vector3(2.0, 0, 0)
		_expect(g.harvest(pos + Vector3(10, 0, 0)) < 0, "Ernte ausser Reichweite")
		_expect(inv.count(kind) == 0, "Inventar nicht leer vor Ernte")
		_expect(g.harvest(pos) == id, "Ernte %s misslungen" % kind)
		_expect(inv.count(kind) == want[kind], "%s: %d statt %d" % [kind, inv.count(kind), want[kind]])
		_expect(g.harvest(pos) < 0, "zweimal E erntet doppelt (%s)" % kind)
		_expect(inv.count(kind) == want[kind], "%s doppelt geerntet: %d" % [kind, inv.count(kind)])
		g.advance(89.9)
		_expect(not g.is_ready(id), "%s nach 89,9 s schon zurueck" % kind)
		g.advance(0.2)
		_expect(g.is_ready(id), "%s nach 90 s nicht zurueck" % kind)
		_expect(g.harvest(pos) == id and inv.count(kind) == 2 * want[kind], "%s nach Nachwachsen nicht erntbar" % kind)
	# Gefaellter Baum hat keinen Stamm mehr, nachgewachsen wieder.
	var tid := _isolated(g, &"wood")
	var tp := Vector2(g.positions[tid].x, g.positions[tid].z)
	g.advance(100.0)
	g.harvest(g.positions[tid])
	var pushed := a.push_out(tp, 0.3)
	_expect(pushed.distance_to(tp) < 0.001, "gefaellter Baum blockiert noch")
	g.advance(100.0)
	_expect(a.push_out(tp, 0.3).distance_to(tp) > 0.2, "nachgewachsener Baum ohne Stamm")
	# Zwei getrennte Laeufe: gleiche Knoten, gleiche Ernte.
	var g2 := Gathering.new()
	var inv2 := Inventory.new()
	g2.setup(b, inv2)
	_expect(g2.kinds == g.kinds and g2.positions == g.positions, "Knoten nicht deterministisch")
	print("INFO Ernte: %d Baeume, %d Felsen, %d Buesche" % [a.tree_xf.size(), a.rock_xf.size(), a.bush_xf.size()])

## T16: Lichtrichtung ist für jede Viertelstunde ein gültiger, orthonormaler Basis-Vektor.
func _test_light_basis() -> void:
	var tod := TimeOfDay.new()
	var bad := 0
	for q in 96:
		var h := q * 0.25
		for dir in [tod.sun_direction(h), tod.moon_direction(h)]:
			var b := TimeOfDay.light_basis(dir)
			var fwd := -b.z
			if not (b.x.is_finite() and b.y.is_finite() and b.z.is_finite()) or absf(b.x.length() - 1.0) > 0.001 \
					or absf(b.y.length() - 1.0) > 0.001 or absf(b.z.length() - 1.0) > 0.001 \
					or absf(b.x.dot(b.y)) > 0.001 or absf(b.x.dot(b.z)) > 0.001:
				bad += 1
			elif dir.y > 0.0 and fwd.dot(-dir) < 0.999:
				bad += 1
	for dir in [Vector3.UP, Vector3.DOWN, Vector3(0, 0.99999, 0.001)]:
		var b := TimeOfDay.light_basis(dir)
		if not (b.x.is_finite() and b.y.is_finite() and b.z.is_finite()) or absf(b.x.dot(b.z)) > 0.001:
			bad += 1
	_expect(bad == 0, "%d ungueltige Lichtbasen" % bad)

## T13: Bau-Raster.
func _builder(f: HeightField, rich: bool = true) -> Builder:
	var inv := Inventory.new()
	if rich:
		inv.add(&"wood", 100)
		inv.add(&"stone", 100)
		inv.add(&"fiber", 100)
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	return b

func _on_grid(b: Builder, p: Dictionary) -> bool:
	var pos: Vector3 = p["pos"]
	return is_equal_approx(fposmod(pos.x, 2.0), 0.0) and is_equal_approx(fposmod(pos.z, 2.0), 0.0) \
		and is_equal_approx(fposmod(pos.y, 0.25), 0.0)

func _test_builder() -> void:
	var f := _field(1337)
	var s := _flat_spot(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var h := f.height_at(ox, oz)
	# Jedes Modul liegt exakt auf dem Raster, egal wo gezielt wird.
	var b := _builder(f)
	var ids := [&"floor", &"wall", &"door", &"roof"]
	for ii in ids.size():
		var id: StringName = ids[ii]
		for k in 5:
			var aim := Vector3(ox + 13.0 + 7.3 * k + 0.37, h, oz - 9.0 - 4.1 * k + 0.61 + 20.0 * ii)
			if id == &"door":
				# T19: Tuer geht nur in eine vorhandene Wand
				var wu := b.place(&"wall", aim, k % 4)
				aim = b.piece_by_uid(wu)["pos"] + Vector3(0.3, 1.0, 0.0)
			var uid := b.place(id, aim, k % 4)
			_expect(uid > 0, "%s nicht gesetzt" % id)
			_expect(_on_grid(b, b.piece_by_uid(uid)), "%s nicht auf Raster: %s" % [id, b.piece_by_uid(uid).get("pos")])
	# Snap an Kante: Boden bei (ox, oz), dann dicht an der Ostkante zielen.
	var c := _builder(f)
	# T388: der Nachbar uebernimmt die Hoehe nur innerhalb 1,25 m (darueber Klippe): ebene Stelle mit ebenem Osten waehlen
	var sw := _flat_spot_wide(f)
	var first := c.place(&"floor", Vector3(snappedf(sw.x, 2.0), f.height_at(sw.x, sw.y), snappedf(sw.y, 2.0)), 0)
	var fp: Vector3 = c.piece_by_uid(first)["pos"]
	var east := c.snap(&"floor", Vector3(fp.x + 2.5, fp.y, fp.z + 0.3), 0)
	_expect(is_equal_approx(east["pos"].x, fp.x + 4.0) and is_equal_approx(east["pos"].z, fp.z), "Boden snappt nicht an Ostkante: %s" % east["pos"])
	_expect(is_equal_approx(east["pos"].y, fp.y), "Nachbarboden andere Hoehe")
	var west := c.snap(&"floor", Vector3(fp.x - 2.4, fp.y, fp.z - 0.2), 0)
	_expect(is_equal_approx(west["pos"].x, fp.x - 4.0), "Boden snappt nicht an Westkante: %s" % west["pos"])
	# Wand: 0,5 m neben der Nordkante -> sitzt auf der Kante; 1,2 m daneben -> nicht.
	var wn := c.snap(&"wall", Vector3(fp.x + 0.4, fp.y, fp.z + 2.5), 3)
	_expect(is_equal_approx(wn["pos"].z, fp.z + 2.0) and is_equal_approx(wn["pos"].x, fp.x) and wn["rot"] == 0, "Wand snappt nicht auf Nordkante: %s rot %d" % [wn["pos"], wn["rot"]])
	var we := c.snap(&"wall", Vector3(fp.x + 2.4, fp.y, fp.z + 0.9), 0)
	_expect(is_equal_approx(we["pos"].x, fp.x + 2.0) and we["rot"] == 1, "Wand snappt nicht auf Ostkante: %s rot %d" % [we["pos"], we["rot"]])
	var far := c.snap(&"wall", Vector3(fp.x + 0.2, fp.y, fp.z + 3.4), 0)
	_expect(not (is_equal_approx(far["pos"].z, fp.z + 2.0)), "Wand snappt trotz 1,4 m Abstand")
	# Zwei Boeden nebeneinander setzen: lueckenlos, kein Duplikat auf demselben Platz.
	var second := c.place(&"floor", Vector3(fp.x + 2.5, fp.y, fp.z), 0)
	_expect(second > 0 and c.piece_by_uid(second)["pos"].x == fp.x + 4.0, "zweiter Boden nicht bündig")
	var wall1 := c.place(&"wall", Vector3(fp.x, fp.y, fp.z + 2.3), 0)
	_expect(wall1 > 0, "Wand nicht gesetzt")
	_expect(c.place(&"wall", Vector3(fp.x, fp.y, fp.z + 2.3), 0) < 0, "Wand doppelt auf gleicher Kante")
	# Entfernen gibt voll zurück, Kosten wurden vorher abgezogen.
	for id in [&"floor", &"wall", &"door", &"roof"]:
		var d := _builder(f)
		var before := d.inventory.items.duplicate()
		var spot := Vector3(ox + 40.0, h, oz + 40.0)
		if id == &"door":
			# Wand setzen und per Tuer ersetzen: Wand ist erstattet, Tuer bezahlt; Abriss gibt nur die Tuer zurueck
			spot = d.piece_by_uid(d.place(&"wall", spot, 0))["pos"] + Vector3(0, 1, 0)
		var uid := d.place(id, spot, 0)
		_expect(uid > 0, "%s nicht gesetzt (Refund-Test)" % id)
		var r := Recipes.find(id)
		for m: StringName in r["cost"]:
			_expect(d.inventory.count(m) == before[m] - r["cost"][m], "%s: Kosten %s falsch" % [id, m])
		_expect(d.remove(uid), "%s nicht entfernt" % id)
		_expect(d.inventory.items == before, "%s: Material nicht voll zurueck" % id)
		_expect(d.pieces.is_empty(), "%s noch vorhanden" % id)
	# Ohne Baumodus aendert Klicken nichts.
	var e := _builder(f)
	e.active = false
	var stock := e.inventory.items.duplicate()
	_expect(e.primary_click(Vector3(ox, h, oz)) < 0 and e.pieces.is_empty(), "Linksklick ohne Baumodus setzt")
	e.active = true
	var keep := e.place(&"floor", Vector3(ox, h, oz), 0)
	e.active = false
	var n_before := e.pieces.size()
	var inv_before := e.inventory.items.duplicate()
	_expect(not e.secondary_click(keep) and e.pieces.size() == n_before and e.inventory.items == inv_before, "Rechtsklick ohne Baumodus entfernt")
	# B schaltet, R dreht.
	e.toggle_build()
	_expect(e.active, "B schaltet nicht ein")
	e.rotate_piece()
	_expect(e.rot == 1, "R dreht nicht")
	for k in 3:
		e.rotate_piece()
	_expect(e.rot == 0, "vier Drehungen != 0")
	e.toggle_build()
	_expect(not e.active, "B schaltet nicht aus")
	# Strahl trifft den Boden von oben und liefert dessen Oberkante.
	var g := _builder(f)
	var gu := g.place(&"floor", Vector3(ox, h, oz), 0)
	var gp: Vector3 = g.piece_by_uid(gu)["pos"]
	var ray := g.raycast(Vector3(gp.x + 0.3, gp.y + 6.0, gp.z - 0.4), Vector3.DOWN)
	_expect(ray["hit"] and ray["uid"] == gu and absf(ray["point"].y - (gp.y + 0.25)) < 0.05, "Strahl trifft Boden nicht: %s" % ray)
	_expect(not e.pieces.is_empty() and stock.size() > 0, "Teststand")

## Lehre aus T13 (Huette im Render): ein Dach auf Bodenhoehe darf nicht im Boden liegen,
## ein Dach auf einer Wand liegt auf deren Oberkante, buendig an der Wandkante.
func _test_roof_rules() -> void:
	var f := _field(1337)
	var s := _flat_spot(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var h := f.height_at(ox, oz)
	var b := _builder(f)
	var fl := b.place(&"floor", Vector3(ox, h, oz), 0)
	var fp: Vector3 = b.piece_by_uid(fl)["pos"]
	# Dach mit Zielpunkt in der Luft ueber dem Boden, keine Auflage: Hoehe vom Gelaende = Boden-Raum -> belegt.
	_expect(b.place(&"roof", Vector3(fp.x, fp.y + 1.0, fp.z), 0) < 0 and b.message == "Platz belegt", "Dach im Boden gesetzt")
	# Zielpunkt auf der Bodenoberflaeche: Dach liegt AUF dem Boden (Oberkante), nicht darin.
	var on := b.snap(&"roof", Vector3(fp.x, fp.y + 0.25, fp.z), 0)
	_expect(is_equal_approx(on["pos"].y, fp.y + 0.25), "Dach nicht auf Bodenoberkante: %s" % on["pos"])
	var wl := b.place(&"wall", Vector3(fp.x, fp.y, fp.z + 2.2), 0)
	var wp: Vector3 = b.piece_by_uid(wl)["pos"]
	var top := wp.y + 3.0
	var rf := b.place(&"roof", Vector3(fp.x, top, wp.z - 0.3), 0)
	_expect(rf > 0, "Dach auf Wand nicht gesetzt: %s" % b.message)
	var rp: Vector3 = b.piece_by_uid(rf)["pos"]
	_expect(is_equal_approx(rp.y, top), "Dach nicht auf Wandoberkante: %.2f statt %.2f" % [rp.y, top])
	_expect(is_equal_approx(rp.z, wp.z - 2.0), "Dach nicht buendig an der Wandkante (innen): z %.2f" % rp.z)
	# Gleicher Zielpunkt noch mal: wird nicht doppelt belegt, sondern bündig daneben gesetzt.
	var rf2 := b.place(&"roof", Vector3(fp.x, top, wp.z - 0.3), 0)
	var rp2: Vector3 = b.piece_by_uid(rf2).get("pos", Vector3.ZERO)
	_expect(rf2 > 0 and is_equal_approx(maxf(absf(rp2.x - rp.x), absf(rp2.z - rp.z)), 4.0) and is_equal_approx(minf(absf(rp2.x - rp.x), absf(rp2.z - rp.z)), 0.0), "zweites Dach nicht buendig daneben: %s" % rp2)

## T14: Kosten, Vorrat, Fehlmenge im HUD, Erweiterbarkeit ueber Daten.
func _test_recipes() -> void:
	var f := _field(1337)
	var s := _flat_spot(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var h := f.height_at(ox, oz)
	# Kosten exakt wie im Design.
	var want := {&"floor": {&"wood": 4}, &"wall": {&"wood": 3}, &"door": {&"wood": 3, &"fiber": 1}, &"roof": {&"wood": 2, &"fiber": 2}}
	for id: StringName in want:
		_expect(Recipes.find(id)["cost"] == want[id], "Kosten %s: %s" % [id, Recipes.find(id)["cost"]])
	for r in Recipes.list():
		_expect(Recipes.valid(r), "Rezept %s ungueltig" % r["id"])
	# Abzug und nie negativ: Vorrat reicht fuer genau zwei Boeden (8 Holz), dann Fehlmenge.
	var b := _builder(f, false)
	b.inventory.add(&"wood", 9)
	_expect(b.place(&"floor", Vector3(ox, h, oz), 0) > 0 and b.inventory.count(&"wood") == 5, "Abzug Boden 1: %d" % b.inventory.count(&"wood"))
	_expect(b.place(&"floor", Vector3(ox + 4.0, h, oz), 0) > 0 and b.inventory.count(&"wood") == 1, "Abzug Boden 2: %d" % b.inventory.count(&"wood"))
	var n := b.pieces.size()
	_expect(b.place(&"floor", Vector3(ox + 8.0, h, oz), 0) < 0, "Boden ohne Vorrat gesetzt")
	_expect(b.pieces.size() == n and b.inventory.count(&"wood") == 1, "Fehlversuch aendert Zustand")
	_expect(b.message == "Fehlt: Holz 3", "Fehlmenge-Meldung: '%s'" % b.message)
	b.selected = &"door"
	var hud := b.hud_text()
	_expect(hud.contains("Fehlt: Holz 3"), "HUD ohne Fehlmenge: %s" % hud)
	# Tuer braucht Holz UND Faser: beide Fehlmengen nennen, nichts wird teilweise abgezogen.
	b.inventory.add(&"wood", 5)
	var wall_u := b.place(&"wall", Vector3(ox, h, oz + 40.0), 0)
	var wall_at: Vector3 = b.piece_by_uid(wall_u)["pos"] + Vector3(0, 1, 0)
	_expect(b.place(&"door", wall_at, 0) < 0 and b.message == "Fehlt: Faser 1", "Tuer-Fehlmenge: '%s'" % b.message)
	_expect(b.inventory.count(&"wood") == 3 and b.inventory.count(&"fiber") == 0 and b.piece_by_uid(wall_u)["id"] == &"wall", "Teilabzug bei Fehlversuch")
	for m in [&"wood", &"stone", &"fiber"]:
		_expect(b.inventory.count(m) >= 0, "Vorrat negativ: %s" % m)
	var inv_hud := b.inventory.hud_text()
	_expect(inv_hud.contains("Holz") and inv_hud.contains("Stein") and inv_hud.contains("Faser"), "HUD zeigt nicht alle drei Sorten: %s" % inv_hud)
	# Erweiterbarkeit: neues Rezept NUR als Daten, Bau-Code unveraendert.
	var pillar := {
		"id": &"pillar", "name": "Pfeiler", "place": &"wall", "shape": &"box", "stack": true,
		"cost": {&"stone": 2, &"wood": 1}, "unlock": {}, "color": Color(0.5, 0.5, 0.5),
		"boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(0.6, 3, 0.6)}],
	}
	_expect(not Recipes.register({"id": &"kaputt"}), "ungueltiges Rezept akzeptiert")
	_expect(Recipes.register(pillar), "Rezept nicht registriert")
	_expect(not Recipes.register(pillar), "Rezept-ID doppelt registriert")
	var c := _builder(f, false)
	c.inventory.add(&"stone", 5)
	c.inventory.add(&"wood", 5)
	var pu := c.place(&"pillar", Vector3(ox, h, oz), 0)
	_expect(pu > 0, "neues Rezept nicht baubar: %s" % c.message)
	_expect(c.inventory.count(&"stone") == 3 and c.inventory.count(&"wood") == 4, "neues Rezept Kosten falsch")
	_expect(c.piece_by_uid(pu).get("id") == &"pillar", "neues Rezept nicht als Modul gespeichert")
	_expect(c.remove(pu) and c.inventory.count(&"stone") == 5 and c.inventory.count(&"wood") == 5, "neues Rezept: Refund")
	c.inventory.items[&"stone"] = 1
	_expect(c.place(&"pillar", Vector3(ox, h, oz), 0) < 0 and c.message == "Fehlt: Stein 1", "neues Rezept Fehlmenge: '%s'" % c.message)
	Recipes.extra.clear()

## Ebene Flaeche (x -10..+14, z -6..+6) mit Spannweite < 0,3 m ueber Wasser: fuer Laufversuche auf Bauten.
func _flat_square(f: HeightField) -> Vector2:
	var best := Vector2.INF
	var best_span := 1e9
	for zi in range(-480, 481, 12):
		for xi in range(-480, 481, 12):
			var x := snappedf(xi, 2.0)
			var z := snappedf(zi, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-6, 7, 3):
				for qx in range(-10, 15, 3):
					var hh := f.height_at(x + qx, z + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if lo > f.water_level + 3.0 and hi - lo < best_span:
				best_span = hi - lo
				best = Vector2(x, z)
	print("INFO flachste Flaeche bei ", best, " Spanne %.2f m" % best_span)
	return best

func _walk(p: PlayerController, steps: int, move: Vector2) -> void:
	for k in steps:
		p.step(1.0 / 60.0, move, false, false)

## T15 Statik: Zustand abfragbar, rot bei fehlender Auflage, wieder gestuetzt nach Neubau.
func _test_statics() -> void:
	var f := _field(1337)
	var sq := _flat_square(f)
	_expect(sq != Vector2.INF, "keine ebene Flaeche gefunden")
	var h := f.height_at(sq.x, sq.y)
	var b := _builder(f)
	# Wand auf Erdboden: gestuetzt.
	var gw := b.place(&"wall", Vector3(sq.x, h, sq.y), 0)
	_expect(gw > 0 and b.is_supported(gw), "Wand auf Erdboden nicht gestuetzt")
	# Boden stapeln, bis die Wandunterkante deutlich ueber dem Gelaende liegt (>0,5 m):
	# so haelt nur noch der oberste Boden die Wand.
	var a := b.place(&"floor", Vector3(sq.x + 10.0, h, sq.y), 0)
	var apos: Vector3 = b.piece_by_uid(a)["pos"]
	var stack: Array[int] = [a]
	var top_pos := apos
	while top_pos.y + 0.25 - f.height_at(apos.x, apos.z + 2.0) <= 0.5 and stack.size() < 8:
		var nu := b.place(&"floor", Vector3(apos.x, top_pos.y + 0.25, apos.z), 0)
		_expect(nu > 0, "Boden nicht gestapelt: %s" % b.message)
		stack.append(nu)
		top_pos = b.piece_by_uid(nu)["pos"]
	var bb: int = stack.back()
	var bpos: Vector3 = top_pos
	var w := b.place(&"wall", Vector3(bpos.x, bpos.y + 0.25, bpos.z + 2.2), 0)
	_expect(w > 0 and b.is_supported(w), "Wand auf Boden nicht gestuetzt")
	var rf := b.place(&"roof", Vector3(bpos.x, bpos.y + 0.25 + 3.0, bpos.z + 1.9), 0)
	_expect(rf > 0 and b.is_supported(rf), "Dach auf Wand nicht gestuetzt")
	_expect(b.unsupported_count() == 0, "unerwartet ungestuetzte Module")
	# Auflage entfernen: Wand steht noch, ist aber als fehlend markiert; Dach auch (Wand ist seine Auflage).
	_expect(b.remove(bb), "Boden nicht entfernt")
	_expect(not b.piece_by_uid(w).is_empty(), "Wand verschwindet mit der Auflage")
	_expect(not b.is_supported(w), "Wand ohne Auflage nicht als fehlend markiert")
	_expect(b.is_supported(rf), "Dach auf Wand (Wand steht noch) faelschlich markiert")
	_expect(b.is_supported(a) and b.is_supported(gw), "andere Module faelschlich markiert")
	_expect(b.unsupported_count() == 1 and b.hud_text().contains("ohne Auflage"), "Zaehler/HUD: %d" % b.unsupported_count())
	# Wand ebenfalls weg: Dach hat keine Auflage mehr.
	var wall_piece := b.piece_by_uid(w)
	b.remove(w)
	_expect(not b.is_supported(rf), "Dach ohne Wand nicht als fehlend markiert")
	var w2 := b.place(&"wall", Vector3(bpos.x, bpos.y + 0.25, bpos.z + 2.2), 0)
	_expect(w2 < 0 or not wall_piece.is_empty(), "Teststand")
	var b2 := b.place(&"floor", Vector3(bpos.x, bpos.y, bpos.z), 0)
	_expect(b2 > 0, "Boden nicht neu gesetzt: %s" % b.message)
	w2 = b.place(&"wall", Vector3(bpos.x, bpos.y + 0.25, bpos.z + 2.2), 0)
	_expect(w2 > 0 and b.is_supported(w2) and b.is_supported(rf) and b.unsupported_count() == 0, "nach Neubau nicht wieder gestuetzt")
	# Dach in der Luft ohne Wand darunter: keine Auflage.
	var air := b.place(&"roof", Vector3(sq.x - 6.0, h + 2.0, sq.y), 0)
	_expect(air > 0 and not b.is_supported(air), "Dach ohne Auflage gilt als gestuetzt")

## T15 Begehbarkeit: Turm aus drei Boeden, Wand blockiert, Tuer laesst durch, ohne Bauten alles wie vorher.
func _test_walkable_builds() -> void:
	var f := _field(1337)
	var sq := _flat_square(f)
	var h := f.height_at(sq.x, sq.y)
	# Turm: drei Boeden, jeder versetzt um 2 m und 0,25 m hoeher (Treppe aus Boeden).
	var b := _builder(f)
	var f1 := b.place(&"floor", Vector3(sq.x, h, sq.y), 0)
	var p1: Vector3 = b.piece_by_uid(f1)["pos"]
	var f2 := b.place(&"floor", Vector3(p1.x + 2.0, p1.y + 0.25, p1.z), 0)
	var p2: Vector3 = b.piece_by_uid(f2)["pos"]
	var f3 := b.place(&"floor", Vector3(p2.x + 2.0, p2.y + 0.25, p2.z), 0)
	var p3: Vector3 = b.piece_by_uid(f3)["pos"]
	_expect(f1 > 0 and f2 > 0 and f3 > 0, "Turm nicht gebaut: %s" % b.message)
	_expect(is_equal_approx(p3.y, p1.y + 0.5), "Turm Hoehen: %.2f %.2f %.2f" % [p1.y, p2.y, p3.y])
	var p := _player(f, p1.x - 5.0, p1.z)
	p.builder = b
	p.yaw = -PI * 0.5
	var guard := 0
	while p.position.x < p3.x + 1.5 and guard < 600:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		guard += 1
	_expect(p.position.x >= p3.x + 1.5, "Turm nicht erreicht (x %.2f)" % p.position.x)
	var top_y: float = p3.y + 0.25
	_expect(absf(p.position.y - top_y) < 0.02, "nicht oben: y %.3f statt %.3f" % [p.position.y, top_y])
	_walk(p, 180, Vector2.ZERO)
	_expect(absf(p.position.y - top_y) < 0.02 and p.on_ground, "faellt vom Turm: y %.3f" % p.position.y)
	var terr := f.height_at(p.position.x, p.position.z)
	_expect(p.position.y > terr + 0.4, "Spieler nicht ueber dem Gelaende (%.2f vs %.2f)" % [p.position.y, terr])
	# Saeule aus vier uebereinander gestapelten Boeden (Oberkante 1 m): ab dem dritten (0,75 m) nicht
	# mehr ersteigbar, blockiert wie eine Wand.
	var hi := _builder(f)
	var col := hi.place(&"floor", Vector3(sq.x + 6.0, h, sq.y), 0)
	var cpos: Vector3 = hi.piece_by_uid(col)["pos"]
	for k in 3:
		hi.place(&"floor", Vector3(cpos.x, cpos.y + 0.25 * (k + 1), cpos.z), 0)
	_expect(hi.pieces.size() == 4, "Saeule nicht gebaut: %d Module" % hi.pieces.size())
	var q := _player(f, sq.x - 2.0, sq.y)
	q.builder = hi
	q.yaw = -PI * 0.5
	_walk(q, 240, Vector2(0, 1))
	_expect(q.position.x <= cpos.x - 2.0 - PlayerController.BODY_RADIUS + 0.02 and q.position.x > cpos.x - 4.0, "Saeule blockiert nicht (x %.2f, Kante %.2f)" % [q.position.x, cpos.x - 2.0])
	# Wand blockiert: Kante liegt bei x = sq.x (Wand quer zur Laufrichtung, rot 1).
	var wb := _builder(f)
	var wid := wb.place(&"wall", Vector3(sq.x, h, sq.y), 1)
	var wpos: Vector3 = wb.piece_by_uid(wid)["pos"]
	_expect(wid > 0 and wb.piece_by_uid(wid)["rot"] == 1, "Wand quer nicht gesetzt")
	var blocked := _player(f, wpos.x - 6.0, wpos.z)
	blocked.builder = wb
	blocked.yaw = -PI * 0.5
	_walk(blocked, 300, Vector2(0, 1))
	_expect(blocked.position.x <= wpos.x - 0.125 - PlayerController.BODY_RADIUS + 0.02, "Wand durchlaufen: x %.2f (Wand %.2f)" % [blocked.position.x, wpos.x])
	_expect(blocked.position.x > wpos.x - 1.5, "Spieler kam gar nicht an die Wand: x %.2f" % blocked.position.x)
	# Gegenprobe ohne Bauten: derselbe Weg geht durch.
	var free := _player(f, wpos.x - 6.0, wpos.z)
	free.yaw = -PI * 0.5
	_walk(free, 300, Vector2(0, 1))
	_expect(free.position.x > wpos.x + 1.0, "Gegenprobe: Weg nicht frei (x %.2f)" % free.position.x)
	# Tuer-Rahmen: Mitte der Oeffnung passierbar, Pfosten blockiert.
	var db := _builder(f)
	db.place(&"wall", Vector3(sq.x, h, sq.y), 1)
	var did := db.place(&"door", Vector3(sq.x, h + 1.0, sq.y), 1)
	var dpos: Vector3 = db.piece_by_uid(did)["pos"]
	var through := _player(f, dpos.x - 6.0, dpos.z)
	through.builder = db
	through.yaw = -PI * 0.5
	_walk(through, 300, Vector2(0, 1))
	_expect(through.position.x > dpos.x + 1.0, "durch die Tuer nicht gekommen (x %.2f)" % through.position.x)
	# Rahmen rot 1: lokale +X-Achse zeigt nach -Z; Pfosten bei lokal x=+-1,75 -> z = dpos.z -+ 1,75.
	var post := _player(f, dpos.x - 6.0, dpos.z + 1.75)
	post.builder = db
	post.yaw = -PI * 0.5
	_walk(post, 300, Vector2(0, 1))
	_expect(post.position.x <= dpos.x - 0.125 - PlayerController.BODY_RADIUS + 0.02, "Tuerpfosten durchlaufen (x %.2f)" % post.position.x)
	print("INFO Bauten: Turm oben y %.2f (Gelaende %.2f), Wand stoppt bei x %.2f (Wand %.2f)" % [p.position.y, terr, blocked.position.x, wpos.x])

## T17: Instanzen folgen der Geländenormal (begrenzt), Felsen schweben nicht und werden nicht verschluckt.
func _test_alignment() -> void:
	var v := _vegetation(1337)
	# Verteilung und Anzahl wie vor T17
	# Baeume/Gras unveraendert; Felsen/Buesche seit T22 in Gruppen (Groessenordnung wie vorher: 2763 / 579)
	_expect(v.tree_xf.size() == 583 and v.grass_xf.size() == 15714 and v.rock_xf.size() == 3310 and v.bush_xf.size() == 1899,   # T442: 3310 Felsen (vorher 3311: ein Fels stand im Wasser); T103: gerundete Gipfel (vorher 663 / 18012 / 3196 / 1975); T98: Randstreifen gedeckelt (vorher 700 / 12889 / 3026 / 971); T77: sanfteres Gelaende (vorher 443 / 7699 / 2840 / 592): mehr bewachsbare Flaeche
		"Anzahl geaendert: B%d F%d Bu%d G%d" % [v.tree_xf.size(), v.rock_xf.size(), v.bush_xf.size(), v.grass_xf.size()])
	var worst := {}
	for kind in ["tree", "rock", "bush", "grass"]:
		var xf: Array[Transform3D] = {"tree": v.tree_xf, "rock": v.rock_xf, "bush": v.bush_xf, "grass": v.grass_xf}[kind]
		var w := 0.0
		for k in 200:
			var t := xf[(k * 7919) % xf.size()]
			var n := v.normal_at(t.origin.x, t.origin.z)
			var up := t.basis.y.normalized()
			w = maxf(w, rad_to_deg(up.angle_to(n)))
			_expect(absf(t.basis.x.length() - t.basis.z.length()) < 1e-4, "%s: Skalierung xz ungleich" % kind)
		worst[kind] = w
		_expect(w < 25.0, "%s: Winkel Hochachse/Normal %.1f Grad >= 25" % [kind, w])
	# Felsen auf allen Steilflanken: Fussring schwebt nie, ist nie tief eingegraben
	var float_max := -1e9
	var bury_max := 0.0
	var bury_cliff := 0.0
	var deep := 0
	var steep := 0
	for t in v.rock_xf:
		var cliff := v.slope_at(t.origin.x, t.origin.z) >= 3.0
		if v.slope_at(t.origin.x, t.origin.z) < 0.8:
			continue
		steep += 1
		for k in 8:
			var a := float(k) / 8.0 * TAU
			var o := t.basis * Vector3(cos(a) * Vegetation.ROCK_BASE_R, 0.0, sin(a) * Vegetation.ROCK_BASE_R)
			var d := t.origin.y + o.y - v.terrain.height_at(t.origin.x + o.x, t.origin.z + o.z)
			float_max = maxf(float_max, d)
			if cliff:
				bury_cliff = maxf(bury_cliff, -d)
			else:
				bury_max = maxf(bury_max, -d)
				if -d > 1.5:
					deep += 1
	_expect(steep > 100, "zu wenige Steilfelsen getestet: %d" % steep)
	_expect(float_max <= 0.001, "Fels schwebt %.2f m ueber dem Gelaende" % float_max)
	_expect(bury_max < 5.0 and deep < 100, "Fels %.2f m tief eingegraben (Hang < 72 Grad), %d Ringpunkte > 1,5 m" % [bury_max, deep])
	print("INFO Ausrichtung: max Winkel zur Normal ", worst, ", Steilfelsen ", steep, ", Fussring max ueber Gelaende %.3f, max eingegraben %.2f (Wand >= 72 Grad: %.2f)" % [float_max, bury_max, bury_cliff])

## T18: Größenstreuung, Formvarianten, Draw-Calls, Ernte trifft die richtige Variante.
func _test_variance() -> void:
	var v := _vegetation(1337)
	var w := _vegetation(1337)
	for kind in [&"wood", &"stone", &"fiber"]:
		var xf: Array[Transform3D] = {&"wood": v.tree_xf, &"stone": v.rock_xf, &"fiber": v.bush_xf}[kind]
		var sizes: Array[float] = []
		var cnt := [0, 0]
		for k in xf.size():
			sizes.append(xf[k].basis.x.length())
			cnt[v.variant_at(xf[k].origin, 21)] += 1
		var m := 0.0
		for q in sizes:
			m += q
		m /= sizes.size()
		var sd := 0.0
		for q in sizes:
			sd += (q - m) * (q - m)
		sd = sqrt(sd / sizes.size())
		_expect(sd >= 0.10 * m, "%s: Streuung %.1f %% < 10 %%" % [kind, sd / m * 100.0])
		_expect(cnt[0] > 0 and cnt[1] > 0, "%s: nur eine Variante genutzt %s" % [kind, cnt])
		var nodes: Array = v.variant_nodes[kind]
		_expect(nodes.size() >= 2, "%s: weniger als zwei Varianten" % kind)
		_expect(nodes[0].multimesh.mesh != nodes[1].multimesh.mesh and nodes[0].multimesh.mesh.get_aabb() != nodes[1].multimesh.mesh.get_aabb(), "%s: Varianten gleich" % kind)
		var total := 0
		for n: MultiMeshInstance3D in nodes:
			total += n.multimesh.instance_count
		_expect(total == xf.size(), "%s: Instanzsumme %d != %d" % [kind, total, xf.size()])
		var wv := PackedInt32Array()
		for k in xf.size():
			if v.variant_at(xf[k].origin, 21) != w.variant_at(xf[k].origin, 21):
				wv.append(k)
		_expect(wv.is_empty(), "%s: Variantenwahl nicht deterministisch" % kind)
		var mn := 1e9
		var mx := 0.0
		for q in sizes:
			mn = minf(mn, q)
			mx = maxf(mx, q)
		print("INFO Varianz ", kind, ": n ", xf.size(), " Mittel %.2f Std %.1f %% Grenzen %.2f .. %.2f, Varianten %s" % [m, sd / m * 100.0, mn, mx, cnt])
	# Draw-Calls: vorher 5 MultiMesh-Knoten, jetzt hoechstens 5 + Zahl der Zusatzvarianten (3)
	var mmc := 0
	for ch in v.get_children():
		if ch is MultiMeshInstance3D:
			mmc += 1
	_expect(mmc <= 5 + 3, "MultiMesh-Knoten %d > 8" % mmc)
	# Ernte: jeder Knoten zeigt auf genau seinen Platz in seiner Variante (Abbildung bijektiv)
	for kind in [&"wood", &"stone", &"fiber"]:
		var xf: Array[Transform3D] = {&"wood": v.tree_xf, &"stone": v.rock_xf, &"fiber": v.bush_xf}[kind]
		var seen := {}
		var ok := true
		for k in xf.size():
			var slot := v.slot_of(kind, k)
			var vi: int = v.variant_nodes[kind].find(slot[0])
			var key := Vector2i(vi, slot[1])
			ok = ok and vi == v.variant_at(xf[k].origin, 21) and slot[1] < slot[0].multimesh.instance_count and not seen.has(key)
			seen[key] = true
		_expect(ok and seen.size() == xf.size(), "%s: Ernte-Abbildung auf Varianten nicht bijektiv" % kind)

## T19: Tuer ersetzt die Wand an derselben Rasterzelle.
func _test_door_in_wall() -> void:
	var f := _field(1337)
	var s := _flat_spot(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var h := f.height_at(ox, oz)
	var b := _builder(f)
	b.inventory.add(&"fiber", 5)
	var wu := b.place(&"wall", Vector3(ox, h, oz), 1)
	var wp: Vector3 = b.piece_by_uid(wu)["pos"]
	# Zweite Wand daneben und eine ungleiche Drehung: nur die gezielte wird getauscht
	var w2 := b.place(&"wall", Vector3(wp.x, h, wp.z + 4.0), 1)
	_expect(wu > 0 and w2 > 0, "Testwaende nicht gesetzt")
	var n := b.pieces.size()
	var wood := b.inventory.count(&"wood")
	var fiber := b.inventory.count(&"fiber")
	# Knapp neben der Wandflaeche zielen (der Strahl liegt dort), nicht in der Mitte
	var did := b.place(&"door", Vector3(wp.x + 0.3, wp.y + 1.2, wp.z + 0.7), 3)
	_expect(did > 0, "Tuer nicht gesetzt: %s" % b.message)
	_expect(b.pieces.size() == n, "Modulzahl %d statt %d" % [b.pieces.size(), n])
	_expect(b.piece_by_uid(wu).is_empty() and not b.piece_by_uid(w2).is_empty(), "falsche Wand ersetzt")
	var dp := b.piece_by_uid(did)
	_expect(dp["pos"] == wp and dp["rot"] == 1, "Tuer nicht auf Wandplatz/-drehung: %s rot %s" % [dp["pos"], dp["rot"]])
	var cnt_here := 0
	for p in b.pieces:
		if Vector2(p["pos"].x, p["pos"].z).distance_to(Vector2(wp.x, wp.z)) < 1.0:
			cnt_here += 1
	_expect(cnt_here == 1, "%d Module an der Stelle" % cnt_here)
	# Kosten: Tuer (3 Holz, 1 Faser) bezahlt, Wand (3 Holz) erstattet
	_expect(b.inventory.count(&"wood") == wood and b.inventory.count(&"fiber") == fiber - 1, "Kosten: Holz %d (soll %d), Faser %d (soll %d)" % [b.inventory.count(&"wood"), wood, b.inventory.count(&"fiber"), fiber - 1])
	# Abriss gibt Tuer (3 Holz, 1 Faser) zurueck, nicht die Wand (3 Holz)
	var before := b.inventory.items.duplicate()
	_expect(b.remove(did), "Tuer nicht entfernt")
	_expect(b.inventory.count(&"wood") == before[&"wood"] + 3 and b.inventory.count(&"fiber") == before[&"fiber"] + 1, "Refund Tuer: %s -> %s" % [before, b.inventory.items])
	# Durchgang: Mitte frei, Rest blockiert
	var d2 := b.place(&"wall", Vector3(wp.x, h, wp.z), 1)
	b.place(&"door", Vector3(wp.x, wp.y + 1.0, wp.z), 1)
	_expect(d2 > 0, "Wand fuer Gehtest nicht erneut gesetzt")
	var through := _player(f, wp.x - 6.0, wp.z)
	through.builder = b
	through.yaw = -PI * 0.5
	_walk(through, 300, Vector2(0, 1))
	_expect(through.position.x > wp.x + 1.0, "Tuermitte nicht passierbar (x %.2f)" % through.position.x)
	var side := _player(f, wp.x - 6.0, wp.z + 1.75)
	side.builder = b
	side.yaw = -PI * 0.5
	_walk(side, 300, Vector2(0, 1))
	_expect(side.position.x <= wp.x - 0.125 - PlayerController.BODY_RADIUS + 0.02, "seitlicher Wandrest durchlaufen (x %.2f)" % side.position.x)
	# Ohne Wand: nichts gesetzt, Meldung im HUD, nichts abgezogen
	var c := _builder(f)
	c.inventory.add(&"fiber", 5)
	var inv := c.inventory.items.duplicate()
	_expect(c.place(&"door", Vector3(ox + 20.0, h, oz), 0) < 0 and c.pieces.is_empty(), "Tuer ohne Wand gesetzt")
	_expect(c.inventory.items == inv, "Tuer ohne Wand kostet Material")
	c.active = true
	c.selected = &"door"
	_expect(c.hud_text().contains("braucht eine Wand"), "HUD ohne Rueckmeldung: %s" % c.hud_text())
	# Eine Tuer ersetzt keine Tuer und keinen Boden
	var fl := c.place(&"floor", Vector3(ox + 20.0, h, oz), 0)
	_expect(c.place(&"door", c.piece_by_uid(fl)["pos"] + Vector3(0, 0.1, 0), 0) < 0, "Tuer ersetzt Boden")

## Szene für Eingabetests: Spieler + Builder mit dessen Kamera, Maus gefangen, Baumodus an.
func _input_rig(f: HeightField, x: float, z: float) -> Dictionary:
	var player := PlayerController.new()
	root.add_child(player)
	player.setup(f)
	player.place_at(x, z)
	var inv := Inventory.new()
	for m in [&"wood", &"stone", &"fiber"]:
		inv.add(m, 20)
	var b := Builder.new()
	root.add_child(b)
	b.setup(f, inv, player.camera)
	player.builder = b
	b.active = true
	b.force_captured = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	return {"player": player, "builder": b}

func _click(button: int, pressed: bool = true) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = pressed
	ev.position = root.get_visible_rect().size * 0.5
	return ev

## T20: Rechtsklick als echtes InputEvent durch den Viewport (nicht nur remove()-Aufruf).
func _test_remove_input() -> void:
	await process_frame
	var f := _field(1337)
	var s := _flat_spot(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var rig := _input_rig(f, ox, oz - 6.0)
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	var h := f.height_at(ox, oz)
	var before := b.inventory.items.duplicate()
	var uid := b.place(&"wall", Vector3(ox, h, oz), 0)
	_expect(uid > 0, "Wand fuer Rechtsklick nicht gesetzt")
	var wpos: Vector3 = b.piece_by_uid(uid)["pos"]
	# Blick (Fadenkreuz) auf die Wandmitte
	player.position = Vector3(wpos.x, wpos.y, wpos.z - 5.0)
	player.on_ground = false
	player.yaw = PI
	player.pitch = 0.0
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var cam_before := player.camera.global_transform
	var yaw_before := player.yaw
	var pitch_before := player.pitch
	var hit := b.raycast(player.camera.global_position, -player.camera.global_transform.basis.z)
	_expect(hit["uid"] == uid, "Fadenkreuzstrahl trifft die Wand nicht: %s Kamera %s Blick %s Wand %s" % [hit, player.camera.global_position, -player.camera.global_transform.basis.z, wpos])
	var wood := b.inventory.count(&"wood")
	root.push_input(_click(MOUSE_BUTTON_RIGHT))
	root.push_input(_click(MOUSE_BUTTON_RIGHT, false))
	_expect(b.piece_by_uid(uid).is_empty() and b.pieces.is_empty(), "Rechtsklick-Event entfernt die Wand nicht (Module: %d)" % b.pieces.size())
	_expect(b.inventory.items == before, "Rechtsklick: Material nicht voll erstattet %s statt %s" % [b.inventory.items, before])
	_expect(b.inventory.count(&"wood") == wood + 3, "Holz +3 erwartet")
	_expect(player.camera.global_transform == cam_before and player.yaw == yaw_before and player.pitch == pitch_before, "Rechtsklick hat die Kamera veraendert")
	_expect(player.camera.global_transform.basis == cam_before.basis, "Kamera gedreht")
	# Zweiter Rechtsklick ins Leere: nichts passiert, Vorrat bleibt
	var inv_now := b.inventory.items.duplicate()
	root.push_input(_click(MOUSE_BUTTON_RIGHT))
	_expect(b.inventory.items == inv_now, "Rechtsklick ins Leere veraendert Vorrat")
	# Linksklick setzt (Gegenprobe, dass der Rig echte Events verarbeitet), Rechtsklick darauf entfernt
	var lu := b.place(&"floor", Vector3(ox + 20.0, h, oz), 0)
	_expect(lu > 0, "Boden nicht gesetzt")
	for m in [&"wood", &"stone", &"fiber"]:
		_expect(b.inventory.count(m) >= 0, "Vorrat negativ")
	# Ohne Baumodus und ohne gefangene Maus: kein Entfernen
	var keep := b.place(&"wall", Vector3(ox, h, oz), 0)
	var kp: Vector3 = b.piece_by_uid(keep)["pos"]
	player.position = Vector3(kp.x, kp.y, kp.z - 5.0)
	player.on_ground = false
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	b.active = false
	root.push_input(_click(MOUSE_BUTTON_RIGHT))
	_expect(not b.piece_by_uid(keep).is_empty(), "Rechtsklick ohne Baumodus entfernt")
	b.active = true
	b.force_captured = false
	root.push_input(_click(MOUSE_BUTTON_RIGHT))
	_expect(not b.piece_by_uid(keep).is_empty(), "Rechtsklick ohne gefangene Maus entfernt")
	# Boden, auf dem man steht: Blick ca. 50 Grad nach unten, Rechtsklick entfernt genau diesen Boden
	b.force_captured = true
	b.remove(keep)
	var fu := b.place(&"floor", Vector3(ox, h, oz), 0)
	var fpos: Vector3 = b.piece_by_uid(fu)["pos"]
	player.position = Vector3(fpos.x, fpos.y + 0.25, fpos.z - 1.0)
	player.on_ground = false
	player.yaw = PI
	player.pitch = -0.9
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	player.camera.rotation.x = player.pitch  # sonst nur ueber Mausbewegung gesetzt
	var fh := b.raycast(player.camera.global_position, -player.camera.global_transform.basis.z)
	_expect(b.pick(player.camera.global_position, -player.camera.global_transform.basis.z) == fu, "Blick nach unten trifft den Boden nicht: %s, Boden %s, Gelaende %.2f" % [fh, fpos, f.height_at(fpos.x, fpos.z)])
	print("INFO T20 Boden unter den Fuessen: raycast-uid ", fh["uid"], " (Boden ", fu, "), Boden-Oberkante ", fpos.y + 0.25, ", Gelaende an der Mitte ", f.height_at(fpos.x, fpos.z))
	var stock := b.inventory.items.duplicate()
	root.push_input(_click(MOUSE_BUTTON_RIGHT))
	_expect(b.piece_by_uid(fu).is_empty(), "Rechtsklick entfernt den Boden unter den Fuessen nicht")
	_expect(b.inventory.count(&"wood") == stock[&"wood"] + 4, "Boden-Refund fehlt")
	# Huette: jedes Modul, aus 4 m Abstand auf seine Mitte gezielt, wird per Rechtsklick entfernt und voll erstattet
	var hut := _builder(f)
	hut.camera = player.camera
	hut.force_captured = true
	var hb := hut.place(&"floor", Vector3(ox, h, oz), 0)
	var hy: float = hut.piece_by_uid(hb)["pos"].y + 0.25
	var parts: Array[int] = [hb, hut.place(&"wall", Vector3(ox, hy, oz + 2.0), 0), hut.place(&"wall", Vector3(ox + 2.0, hy, oz), 0)]
	root.remove_child(b)
	root.add_child(hut)
	var hut_before := hut.inventory.items.duplicate()
	var removed := 0
	for part in parts:
		var pc := hut.piece_by_uid(part)
		var pr := Recipes.find(pc["id"])
		var target: Vector3 = pc["pos"] + Basis(Vector3.UP, pc["rot"] * PI * 0.5) * pr["boxes"][0]["c"]
		for from in [Vector3(-4, 0, 0), Vector3(4, 0, 0), Vector3(0, 0, -4), Vector3(0, 0, 4)]:
			var eye: Vector3 = target + from
			eye.y = target.y + (1.7 if pc["id"] == &"floor" else 0.2)
			player.position = eye - Vector3(0, 1.7, 0)
			player.on_ground = false
			var dir := (target - eye).normalized()
			player.yaw = atan2(-dir.x, -dir.z)
			player.pitch = asin(dir.y)
			player.step(1.0 / 60.0, Vector2.ZERO, false, false)
			player.camera.rotation.x = player.pitch
			if hut.pick(player.camera.global_position, -player.camera.global_transform.basis.z) != part:
				continue  # verdeckt durch ein anderes Modul
			var n0 := hut.pieces.size()
			root.push_input(_click(MOUSE_BUTTON_RIGHT))
			_expect(hut.piece_by_uid(part).is_empty() and hut.pieces.size() == n0 - 1, "%s: Rechtsklick entfernt nicht" % pc["id"])
			removed += 1
			break
		if hut.piece_by_uid(part).size() > 0:
			failures.append("Huette: %s (uid %d) von keiner der vier Seiten erreichbar" % [pc["id"], part])
	_expect(removed == parts.size(), "nur %d von %d Modulen per Rechtsklick entfernt" % [removed, parts.size()])
	_expect(hut.inventory.count(&"wood") == 100 and hut_before[&"wood"] == 90, "Huette: nicht alles erstattet %s" % hut.inventory.items)
	for m in [&"wood", &"stone", &"fiber"]:
		_expect(hut.inventory.count(m) >= 0, "Vorrat negativ")
	# T23 auf Eingabeebene: echte R-Tasten-Events drehen den Geist; ohne Baumodus passiert nichts.
	hut.select(&"roof")
	for k in 3:
		var ev := InputEventKey.new()
		ev.physical_keycode = KEY_R
		ev.pressed = true
		root.push_input(ev)
	_expect(hut.rot == 3, "3x R-Event: rot %d statt 3" % hut.rot)
	hut.active = false
	var ev2 := InputEventKey.new()
	ev2.physical_keycode = KEY_R
	ev2.pressed = true
	root.push_input(ev2)
	_expect(hut.rot == 3, "R ohne Baumodus dreht")
	player.free()
	b.free()
	hut.free()

## T22: Felsen in Haufen, Büsche in Gruppen abseits der Bäume, deterministisch, Größenordnung gewahrt.
func _share_with_neighbor(xf: Array[Transform3D], r: float) -> float:
	var cells := {}
	for t in xf:
		var key := Vector2i(floori(t.origin.x / r), floori(t.origin.z / r))
		if not cells.has(key):
			cells[key] = []
		cells[key].append(t.origin)
	var with := 0
	for t in xf:
		var c := Vector2i(floori(t.origin.x / r), floori(t.origin.z / r))
		var found := false
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				for o: Vector3 in cells.get(Vector2i(c.x + dx, c.y + dz), []):
					if o != t.origin and o.distance_to(t.origin) < r:
						found = true
		if found:
			with += 1
	return float(with) / float(maxi(xf.size(), 1))

func _test_clusters() -> void:
	var a := _vegetation(1337)
	var b := _vegetation(1337)
	_expect(a.rock_xf == b.rock_xf and a.bush_xf == b.bush_xf, "Gruppen nicht deterministisch")
	var rs := _share_with_neighbor(a.rock_xf, 8.0)
	_expect(rs >= 0.8, "Felsen: nur %.0f %% mit Nachbar im Umkreis 8 m" % (rs * 100.0))
	var bs := _share_with_neighbor(a.bush_xf, 4.0)
	_expect(bs >= 0.8, "Buesche: nur %.0f %% mit Nachbar im Umkreis 4 m" % (bs * 100.0))
	var dmin := INF
	for bx in a.bush_xf:
		for tx in a.tree_xf:
			dmin = minf(dmin, Vector2(bx.origin.x - tx.origin.x, bx.origin.z - tx.origin.z).length())
	_expect(dmin >= Vegetation.BUSH_TREE_MIN, "Busch %.2f m an einem Baum (Minimum %.1f)" % [dmin, Vegetation.BUSH_TREE_MIN])
	_expect(a.rock_xf.size() > 2763 * 0.8 and a.rock_xf.size() < 2763 * 1.25, "Felsenzahl %d ausserhalb Groessenordnung" % a.rock_xf.size())
	_expect(a.bush_xf.size() > 579 * 0.8 and a.bush_xf.size() < 579 * 3.6, "Bueschezahl %d ausserhalb Groessenordnung" % a.bush_xf.size())
	print("INFO Gruppen: Felsen %d (%.1f %% mit Nachbar < 8 m), Buesche %d (%.1f %% mit Nachbar < 4 m), kleinster Busch-Baum-Abstand %.2f m (Minimum %.1f)" % [a.rock_xf.size(), rs * 100.0, a.bush_xf.size(), bs * 100.0, dmin, Vegetation.BUSH_TREE_MIN])

## T23: R dreht den Dach-Geist in 90-Grad-Schritten, gesetzt wird exakt die Ausrichtung des Geists.
func _test_roof_rotation() -> void:
	var f := _field(1337)
	var s := _flat_square(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	# Wand-Rotation 0 (Nord) und 1 (Ost) als Auflage, Dach darauf in allen vier Richtungen.
	for wall_rot in [0, 1]:
		for want in 4:
			var b := _builder(f)
			var h := f.height_at(ox, oz)
			var fl := b.place(&"floor", Vector3(ox, h, oz), 0)
			var fp: Vector3 = b.piece_by_uid(fl)["pos"]
			var wall_aim := Vector3(fp.x, fp.y + 0.25, fp.z + 2.0) if wall_rot == 0 else Vector3(fp.x + 2.0, fp.y + 0.25, fp.z)
			var wl := b.place(&"wall", wall_aim, 0)
			var wp: Dictionary = b.piece_by_uid(wl)
			_expect(wp["rot"] == wall_rot, "Testaufbau: Wand rot %d statt %d" % [wp["rot"], wall_rot])
			b.select(&"roof")
			var aim: Vector3 = wp["pos"] + Vector3(0, 3.0, 0) + (Vector3(0, 0, -0.3) if wall_rot == 0 else Vector3(-0.3, 0, 0))
			# Ohne R (T55): automatisch, Schraege faellt zur Wand (nach aussen); mit R: genau die gedrehte Ausrichtung
			var auto_rot: int = b.ghost_target(aim)["snap"]["rot"]
			var to_wall := Vector2(0, 1) if wall_rot == 0 else Vector2(1, 0)
			_expect(Builder.roof_outward_dir(auto_rot).dot(to_wall) > 0.99, "T55: Dach ohne R nicht nach aussen (rot %d, Wand %d)" % [auto_rot, wall_rot])
			for k in want:
				b.rotate_piece()
			var g := b.ghost_target(aim)
			_expect(g["plan"]["ok"] and g["plan"]["rot"] == (want if want > 0 else auto_rot), "Geist-Ausrichtung %d statt %d (Wand %d)" % [g["plan"]["rot"], want, wall_rot])
			var want_rot: int = want if want > 0 else auto_rot
			var uid := b.primary_click(aim)
			_expect(uid > 0, "Dach nicht gesetzt (Wand %d, Drehung %d): %s" % [wall_rot, want, b.message])
			if uid > 0:
				var pc: Dictionary = b.piece_by_uid(uid)
				_expect(pc["rot"] == g["plan"]["rot"] and pc["pos"].is_equal_approx(g["plan"]["pos"]), "gesetztes Dach weicht vom Geist ab: rot %d/%d pos %s/%s" % [pc["rot"], g["plan"]["rot"], pc["pos"], g["plan"]["pos"]])
				var node: Node3D = b._nodes[uid]
				_expect(is_equal_approx(node.rotation.y, want_rot * PI * 0.5) or is_equal_approx(absf(node.rotation.y), absf(want_rot * PI * 0.5)), "Node-Drehung %.3f statt %.3f" % [node.rotation.y, want_rot * PI * 0.5])
			b.free()
	print("INFO Dachrichtung: 2 Wandrichtungen x 4 Drehungen, Geist == gesetztes Modul")

## T55: Dachschraege richtet sich an der Wand nach aussen aus: vier Wandrichtungen, Winkel zwischen Schraegen-Aussennormale und Richtung Gebaeudemitte -> Wand;
## R uebersteuert, Auswahl eines anderen Moduls hebt die Uebersteuerung auf.
func _test_roof_orient() -> void:
	var f := _field(1337)
	var s := _flat_square(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var report := []
	for side in 4:
		var b := _builder(f)
		var h := f.height_at(ox, oz)
		var fl := b.place(&"floor", Vector3(ox, h, oz), 0)
		var fp: Vector3 = b.piece_by_uid(fl)["pos"]
		# Wand an Seite `side`: 0 = +z (Sued), 1 = +x (Ost), 2 = -z (Nord), 3 = -x (West); outward = Richtung Gebaeudemitte -> Wand
		var out := [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)][side] as Vector3
		var wall_rot := 0 if side % 2 == 0 else 1
		var wl := b.place(&"wall", Vector3(fp.x, fp.y + 0.25, fp.z) + out * 2.0, wall_rot)
		_expect(wl > 0, "T55: Wand Seite %d nicht gesetzt: %s" % [side, b.message])
		var wp: Vector3 = b.piece_by_uid(wl)["pos"]
		b.select(&"roof")
		var aim := wp + Vector3(0, 3.0, 0) - out * 0.3   # Zielpunkt auf der Innenseite der Wandkrone
		var uid := b.primary_click(aim)
		_expect(uid > 0, "T55: Dach Seite %d nicht gesetzt: %s" % [side, b.message])
		if uid > 0:
			var rp: Dictionary = b.piece_by_uid(uid)
			var d := Builder.roof_outward_dir(rp["rot"])
			var ang := rad_to_deg(acos(clampf(d.dot(Vector2(out.x, out.z)), -1.0, 1.0)))
			report.append("%s %.0f Grad" % [["Sued", "Ost", "Nord", "West"][side], ang])
			_expect(ang < 1.0, "T55: Dach Seite %d zeigt nicht nach aussen (%.0f Grad)" % [side, ang])
			# Die Schraege steigt zur Gebaeudemitte: Hoehe der Abdeckungskarte innen (Mitte-Seite) hoeher als an der Wand
			# R uebersteuert: danach wird die gedrehte Ausrichtung benutzt (rot_manual), nicht die automatische
			var auto_rot: int = rp["rot"]
			b.remove(uid)
			b.rotate_piece()
			var g := b.ghost_target(aim)
			_expect(b.rot_manual and g["plan"]["rot"] == 1, "T55: R uebersteuert nicht (rot %d)" % g["plan"]["rot"])
			b.select(&"roof")
			_expect(not b.rot_manual and b.ghost_target(aim)["plan"]["rot"] == auto_rot, "T55: Auswahl hebt Uebersteuerung nicht auf")
		b.free()
	print("INFO T55 Aussennormale der Schraege gegen Richtung Gebaeude -> Wand: ", ", ".join(report))

## T27: Fern- und Nah-Gras teilen ein Wind-Shader-Material; Spitzenauslenkung ueberschreitet 0,3 m nicht.
func _test_wind_material() -> void:
	var v := _vegetation(1337)
	var gm := v.grass_material
	_expect(gm != null and gm.shader != null and gm.shader.code.contains("shader_type spatial"), "Gras ohne Wind-Shader")
	_expect(v.grass.multimesh.mesh.surface_get_material(0) == gm and v.grass_near.multimesh.mesh.surface_get_material(0) == gm, "Fern-/Nah-Gras teilen das Material nicht")
	var uniforms: Array = gm.shader.get_shader_uniform_list().map(func(u): return u["name"])
	for u in ["wind_strength", "wind_dir", "wind_speed", "blade_height", "time_override"]:
		_expect(uniforms.has(u), "Uniform %s fehlt" % u)
	# Standardstaerke aus dem Shadercode lesen: Spitze = Staerke * 1,35 <= 0,3 m
	var rx := RegEx.new()
	rx.compile("uniform float wind_strength = ([0-9.]+)")
	var m := rx.search(gm.shader.code)
	_expect(m != null and float(m.get_string(1)) * 1.35 <= 0.3, "Windstaerke ueber 0,3 m Spitzenauslenkung")
	# Halmhoehe im Shader passt zum Mesh (Fuss = 0, Spitze <= blade_height)
	var verts: PackedVector3Array = v.grass.multimesh.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var top := 0.0
	var base := 1e9
	for p3 in verts:
		top = maxf(top, p3.y)
		base = minf(base, p3.y)
	_expect(is_equal_approx(base, 0.0) and top <= 0.95 + 1e-4, "Halmgeometrie: Fuss %.3f, Spitze %.3f (Shader erwartet 0 .. 0,95)" % [base, top])
	print("INFO Wind: Material geteilt, Uniforms vorhanden, Halm y %.2f .. %.2f, Spitzenauslenkung %.3f m" % [base, top, float(m.get_string(1)) * 1.35])


# ---------------------------------------------------------------- T28 Savegame

## Spielwelt in Teilen (ohne Szene): Welt, Ernte, Bauer, Spieler, Uhr.
func _sg_world(seed_value: int) -> Dictionary:
	var cfg := WorldConfig.new()
	cfg.world_seed = seed_value
	var f := _field_from(cfg)
	var veg := Vegetation.new()
	veg.build(f)
	var inv := Inventory.new()
	var g := Gathering.new()
	g.setup(veg, inv)
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	var pl := PlayerController.new()
	pl.setup(f, veg)
	return {"cfg": cfg, "f": f, "veg": veg, "inv": inv, "g": g, "b": b, "pl": pl, "tod": TimeOfDay.new()}

func _sg_capture(w: Dictionary) -> Dictionary:
	return Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"])

func _test_savegame_roundtrip() -> void:
	var a := _sg_world(1337)
	var inv: Inventory = a["inv"]
	inv.add(&"wood", 40)
	inv.add(&"stone", 40)
	inv.add(&"fiber", 40)
	var f: HeightField = a["f"]
	var s := _flat_spot(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var b: Builder = a["b"]
	var aim := Vector3(ox, f.height_at(ox, oz), oz)
	_expect(b.place(&"floor", aim, 0) >= 0, "T28: Boden nicht setzbar")
	_expect(b.place(&"wall", aim + Vector3(0, 0.3, 2.0), 1) >= 0, "T28: Wand nicht setzbar")
	var g: Gathering = a["g"]
	var wood := _isolated(g, &"wood")
	var rock := _isolated(g, &"stone")
	g.harvest(g.positions[wood])
	g.advance(30.0)
	g.harvest(g.positions[rock])
	var pl: PlayerController = a["pl"]
	pl.place_at(12.5, -7.25)
	pl.yaw = 1.25
	pl.pitch = -0.4
	(a["tod"] as TimeOfDay).hour = 17.5
	var d1 := _sg_capture(a)
	var text := Savegame.to_text(d1)
	var parsed := Savegame.parse(text)
	_expect(parsed["ok"], "T28: eigener Spielstand nicht lesbar: " + str(parsed["error"]))
	if not parsed["ok"]:
		return
	var c := _sg_world(1337)
	_expect(Savegame.gen_mismatch(parsed["data"], c["cfg"]) == "", "T28: Welt-Parameter faelschlich abweichend")
	var err := Savegame.apply(parsed["data"], c["pl"], c["tod"], c["inv"], c["b"], c["g"])
	_expect(err == "", "T28: apply: " + err)
	# Erst nach dem Wiederherstellen erfasst, muss identisch sein (Text-Vergleich deckt alles ab).
	var d2 := _sg_capture(c)
	_expect(Savegame.to_text(d2) == text, "T28: Rundlauf veraendert den Zustand")
	_expect((c["inv"] as Inventory).items == inv.items, "T28: Inventar nach Rundlauf anders")
	_expect((c["b"] as Builder).pieces.size() == 2, "T28: Module nach Rundlauf: %d" % (c["b"] as Builder).pieces.size())
	var cg: Gathering = c["g"]
	_expect(not cg.is_ready(wood) and not cg.is_ready(rock), "T28: Ernte-Knoten nicht als leer wiederhergestellt")
	_expect(is_equal_approx(cg.regrow_at[wood] - cg.clock, 60.0), "T28: Restzeit Holz %f" % (cg.regrow_at[wood] - cg.clock))
	cg.advance(60.5)
	_expect(cg.is_ready(wood) and not cg.is_ready(rock), "T28: Nachwachsen nach Laden falsch")
	_expect(is_equal_approx((c["tod"] as TimeOfDay).hour, 17.5), "T28: Stunde")
	_expect((c["pl"] as PlayerController).position.is_equal_approx(pl.position), "T28: Spielerposition")
	# Neues Setzen nach dem Laden vergibt keine doppelte uid.
	var uid: int = (c["b"] as Builder).place(&"floor", aim + Vector3(4, 0, 0), 0)
	_expect(uid > 0 and uid != b.pieces[0]["uid"] and uid != b.pieces[1]["uid"], "T28: uid-Kollision nach Laden")
	# Datei: atomar schreiben, .bak beim zweiten Schreiben.
	var path := "user://test_save.json"
	DirAccess.remove_absolute(path + ".bak")
	_expect(Savegame.write(d1, path), "T28: Schreiben")
	_expect(not FileAccess.file_exists(path + ".tmp"), "T28: tmp-Datei bleibt liegen")
	_expect(Savegame.write(d1, path) and FileAccess.file_exists(path + ".bak"), "T28: kein .bak")
	_expect(Savegame.read(path)["ok"], "T28: Lesen aus Datei")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(path + ".bak")
	_expect(not Savegame.read(path)["ok"], "T28: fehlende Datei gilt als vorhanden")

func _test_savegame_reject() -> void:
	var a := _sg_world(1337)
	var good: Dictionary = _sg_capture(a)
	_expect(good["version"] == Savegame.SAVE_VERSION, "T28: Version fehlt im Spielstand")
	var newer := good.duplicate(true)
	newer["version"] = Savegame.SAVE_VERSION + 1
	var r := Savegame.parse(Savegame.to_text(newer))
	_expect(not r["ok"] and "neuer" in r["error"], "T28: hoehere Version nicht abgelehnt: " + str(r["error"]))
	_expect(not Savegame.parse("{kaputt")["ok"], "T28: kaputtes JSON akzeptiert")
	_expect(not Savegame.parse("[1,2]")["ok"], "T28: Array als Spielstand akzeptiert")
	var nov := good.duplicate(true)
	nov.erase("version")
	_expect(not Savegame.parse(Savegame.to_text(nov))["ok"], "T28: ohne Version akzeptiert")
	var missing := good.duplicate(true)
	missing.erase("inventory")
	var rm := Savegame.parse(Savegame.to_text(missing))
	_expect(not rm["ok"] and "inventory" in rm["error"], "T28: fehlendes Feld nicht gemeldet")
	# Abweichende Generator-Parameter.
	var other := WorldConfig.new()
	other.max_height_m = 200.0
	_expect(Savegame.gen_mismatch(good, other) != "", "T28: abweichende Parameter nicht erkannt")
	_expect(Savegame.gen_mismatch(good, a["cfg"]) == "", "T28: gleiche Parameter als abweichend")
	# Knotenzahl passt nicht: Fehler, Zustand unveraendert.
	var bad := good.duplicate(true)
	bad["gathering"]["nodes"] = 5
	bad["gathering"].erase("regrow_keys")   # T93: die Knotenzahl-Pruefung gilt nur fuer Staende der alten Version (Ordnungszahlen)
	(a["inv"] as Inventory).add(&"wood", 7)
	var err := Savegame.apply(bad, a["pl"], a["tod"], a["inv"], a["b"], a["g"])
	_expect(err != "" and (a["inv"] as Inventory).count(&"wood") == 7, "T28: apply bei Knotenzahl-Abweichung veraendert Zustand")
	# Altformat Version 0: "time" statt "hour" wird migriert.
	var v0 := good.duplicate(true)
	v0["version"] = 0
	v0["time"] = 6.5
	v0.erase("hour")
	var m := Savegame.parse(Savegame.to_text(v0))
	_expect(m["ok"] and is_equal_approx(float(m["data"]["hour"]), 6.5) and m["data"]["version"] == Savegame.SAVE_VERSION,
			"T28: Migration v0 -> v1 fehlgeschlagen: " + str(m["error"]))

func _test_seed_parse() -> void:
	_expect(Savegame.parse_seed("1337") == 1337, "T28: Zahl-Seed")
	_expect(Savegame.parse_seed("  42 ") == 42, "T28: Zahl-Seed mit Leerraum")
	_expect(Savegame.parse_seed("-7") == -7, "T28: negative Zahl")
	var h1 := Savegame.parse_seed("Hallo Welt")
	_expect(h1 == Savegame.parse_seed("Hallo Welt") and h1 != Savegame.parse_seed("hallo welt") and h1 >= 0, "T28: Text-Seed nicht deterministisch/unterscheidbar")
	var r1 := RandomNumberGenerator.new()
	r1.seed = 1
	var r2 := RandomNumberGenerator.new()
	r2.seed = 2
	_expect(Savegame.parse_seed("", r1) != Savegame.parse_seed("", r2), "T28: leerer Seed nicht zufaellig")
	_expect(Savegame.parse_seed("99999999999999999999") >= 0, "T28: zu lange Zahl wird nicht gehasht")


# ---------------------------------------------------------------- T29 Sound und Feedback

func _check_wave(name: String, s: PackedFloat32Array, min_dur: float, max_dur: float) -> void:
	var dur := float(s.size()) / float(Sfx.RATE)
	var pk := Sfx.peak(s)
	_expect(Sfx.is_finite_all(s), "T29 %s: NaN/Inf" % name)
	_expect(pk >= 0.2 and pk <= 0.95, "T29 %s: Spitze %.3f ausserhalb 0.2..0.95" % [name, pk])
	_expect(absf(Sfx.mean(s)) < 0.02 * pk, "T29 %s: DC-Anteil %.4f" % [name, Sfx.mean(s)])
	_expect(dur >= min_dur and dur <= max_dur, "T29 %s: Dauer %.3f s" % [name, dur])

func _test_sfx_waveforms() -> void:
	var zc := {}
	for surf in Sfx.SURFACES:
		var a := Sfx.step(surf, 0)
		_check_wave("step " + str(surf), a, 0.08, 0.4)
		_expect(a == Sfx.step(surf, 0), "T29 step %s nicht deterministisch" % surf)
		_expect(a != Sfx.step(surf, 1), "T29 step %s: Varianten gleich" % surf)
		# Klang klingt ab: letztes Zehntel viel leiser als erstes Viertel.
		var q := a.size() / 4
		_expect(Sfx.rms(a, a.size() - a.size() / 10) < 0.1 * Sfx.rms(a, 0, q), "T29 step %s klingt nicht ab" % surf)
		zc[surf] = Sfx.zero_cross_rate(a)
	_expect(zc[&"rock"] > zc[&"grass"] * 1.5, "T29: Fels-Schritt nicht heller als Gras (%.0f vs %.0f Hz)" % [zc[&"rock"], zc[&"grass"]])
	var hz := {}
	for k in Sfx.HARVESTS:
		var h := Sfx.harvest(k)
		_check_wave("harvest " + str(k), h, 0.25, 0.6)
		_expect(h == Sfx.harvest(k), "T29 harvest %s nicht deterministisch" % k)
		hz[k] = Sfx.zero_cross_rate(h)
	_expect(hz[&"wood"] < hz[&"stone"] and hz[&"stone"] != hz[&"fiber"] and hz[&"wood"] < hz[&"fiber"],
			"T29: Ernteklaenge nicht unterscheidbar (ZCR %s)" % str(hz))
	_expect(Sfx.harvest(&"wood").size() != Sfx.harvest(&"stone").size(), "T29: Holz/Stein gleich lang")
	var st := Sfx.to_stream(Sfx.step(&"grass", 0))
	_expect(st.get_length() > 0.1 and st.mix_rate == Sfx.RATE and st.data.size() == Sfx.step(&"grass", 0).size() * 2, "T29: AudioStreamWAV passt nicht")
	print("INFO Sound-ZCR: Schritt ", zc, " Ernte ", hz)

func _test_sfx_wind() -> void:
	var t0 := Time.get_ticks_msec()
	var w := Sfx.wind(1)
	var ms := Time.get_ticks_msec() - t0
	_check_wave("wind", w, 11.9, 12.1)
	_expect(w == Sfx.wind(1) and w != Sfx.wind(2), "T29 wind: Determinismus/Seed")
	# Nahtlos: Sprung am Uebergang gegen die mittlere Sample-Differenz.
	var mean_diff := 0.0
	for i in range(1, w.size()):
		mean_diff += absf(w[i] - w[i - 1])
	mean_diff /= float(w.size() - 1)
	var seam := absf(w[0] - w[w.size() - 1])
	_expect(seam <= 3.0 * mean_diff, "T29 wind: Naht %.5f gegen mittlere Differenz %.5f" % [seam, mean_diff])
	# Boen: Kurzzeit-RMS (0,5 s) max/min.
	var win := Sfx.RATE / 2
	var lo := 1e9
	var hi := 0.0
	for i in range(0, w.size() - win, win):
		var r := Sfx.rms(w, i, i + win)
		lo = minf(lo, r)
		hi = maxf(hi, r)
	_expect(hi / lo >= 1.5, "T29 wind: Boen-Pegel max/min %.2f < 1.5" % (hi / lo))
	var zc := Sfx.zero_cross_rate(w)
	_expect(zc < 0.5 * Sfx.zero_cross_rate(Sfx.step(&"rock", 0)), "T29 wind: nicht tieffrequent (ZCR %.0f)" % zc)
	var st := Sfx.to_stream(w, true)
	_expect(st.loop_mode == AudioStreamWAV.LOOP_FORWARD and st.loop_end == w.size(), "T29 wind: Schleife nicht gesetzt")
	print("INFO Wind: Synthese %d ms, Spitze %.2f, Naht %.5f (mittl. Diff %.5f), Boen %.2f, ZCR %.0f Hz" % [ms, Sfx.peak(w), seam, mean_diff, hi / lo, zc])

func _test_feedback_logic() -> void:
	var fb := Feedback.new()
	# Takt nach Strecke: 10 m bei 2,4 m Schritt = 4 Schritte, Rest 0,4 m.
	var n := 0
	for i in 100:
		n += fb.advance_steps(0.1, true, Feedback.STRIDE_WALK)
	_expect(n == 4, "T29: Schritte auf 10 m: %d (erwartet 4)" % n)
	_expect(fb.advance_steps(0.0, true, Feedback.STRIDE_WALK) == 0, "T29: Stillstand loest Schritt aus")
	_expect(fb.advance_steps(50.0, false, Feedback.STRIDE_WALK) == 0, "T29: Schritt in der Luft")
	_expect(is_equal_approx(fb._stride_acc, 0.4), "T29: Reststrecke %.3f" % fb._stride_acc)
	# Kamerawackeln: begrenzt, klingt ab, danach exakt 0.
	var mx := 0.0
	for k in 1000:
		var o := Feedback.shake_offset(k * 0.001, 0.0)
		mx = maxf(mx, maxf(absf(o.x), absf(o.y)))
	_expect(mx > 0.005 and mx <= Feedback.SHAKE_AMP + 1e-6, "T29: Wackel-Amplitude %.4f" % mx)
	_expect(Feedback.shake_offset(Feedback.SHAKE_S, 0.0) == Vector2.ZERO and Feedback.shake_offset(5.0, 2.0) == Vector2.ZERO, "T29: Wackeln endet nicht bei 0")
	_expect(Feedback.SHAKE_S <= 0.25, "T29: Wackeldauer zu lang")
	_expect(Feedback.popup_text(&"wood", 3) == "+3 Holz" and Feedback.popup_text(&"fiber", 2) == "+2 Faser", "T29: Popup-Text")
	# Untergrund aus Gelaende.
	var f := _field(1337)
	var v := Vegetation.new()
	v.build(f)
	var seen := {}
	for j in range(-500, 500, 20):
		for i in range(-500, 500, 20):
			seen[Feedback.surface_at(f, v, i, j, false)] = true
	_expect(seen.has(&"grass") and seen.has(&"sand") and seen.has(&"rock"), "T29: nicht alle Untergruende gefunden: %s" % str(seen.keys()))
	_expect(Feedback.surface_at(f, v, 0, 0, true) == &"water", "T29: Waten = Wasser")
	fb.free()

func _test_harvest_signal() -> void:
	var v := _vegetation(1337)
	var inv := Inventory.new()
	var g := Gathering.new()
	g.setup(v, inv)
	var calls := []
	g.harvested.connect(func(id, kind, amount, pos): calls.append([id, kind, amount, pos]))
	var id := _isolated(g, &"stone")
	g.harvest(g.positions[id])
	# T353: ein Stein kann zusaetzlich Schwefel oder Kohle abwerfen (eigenes Signal danach); geprueft wird der Stein-Ertrag als erstes Signal
	var n0 := calls.size()
	_expect(n0 >= 1 and calls[0][0] == id and calls[0][1] == &"stone" and calls[0][2] == 3 and calls[0][3] == g.positions[id] and calls.slice(1).all(func(c): return c[1] in [&"sulfur", &"coal"] and c[2] == 1), "T29: harvested-Signal falsch: %s" % str(calls))
	g.harvest(g.positions[id])
	_expect(calls.size() == n0, "T29: Signal ohne Ernte (leerer Knoten)")


# ---------------------------------------------------------------- T30 Foto

func _test_photo_home() -> void:
	# ohne Override: <Home>/ProcWorld aus der Umgebung
	Photo.home_override = ""
	var env_home := OS.get_environment("HOME") if OS.get_environment("HOME") != "" else OS.get_environment("USERPROFILE")
	_expect(env_home == "" or Photo.dir() == env_home.path_join("ProcWorld"), "T83: Fotoordner '%s' statt '%s/ProcWorld'" % [Photo.dir(), env_home])
	_expect(Photo.dir().ends_with("/ProcWorld") or Photo.dir() == Photo.FALLBACK_DIR, "T83: Ordnername")
	# Home-Pfad: Ordner wird angelegt, nie ueberschrieben, Name mit Datum und Uhrzeit
	var fake_home := ProjectSettings.globalize_path("user://test_home")
	Photo.home_override = fake_home
	var dir := Photo.dir()
	_expect(dir == fake_home + "/ProcWorld" and not DirAccess.dir_exists_absolute(dir), "T83: Zielordner existiert vorab nicht (%s)" % dir)
	var img := Image.create(32, 24, false, Image.FORMAT_RGB8)
	img.fill(Color(0.3, 0.5, 0.2))
	var dt := {"year": 2026, "month": 11, "day": 21, "hour": 18, "minute": 3, "second": 7}
	var name := Photo.filename(1337, dt)
	var p1 := Photo.save(img, dir, name)
	var p2 := Photo.save(img, dir, name)
	_expect(p1 == dir + "/" + name and DirAccess.dir_exists_absolute(dir) and FileAccess.file_exists(p1), "T83: Foto im Home-Ordner angelegt (%s)" % p1)
	_expect(p2 != p1 and FileAccess.file_exists(p2) and FileAccess.file_exists(p1) and name.contains("20261121_180307"), "T83: zweites Foto ueberschreibt (%s)" % p2)
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(fake_home)
	Photo.home_override = ""
	print("INFO T83: Fotoordner %s (aus HOME/USERPROFILE), Name %s" % [Photo.dir(), name])

func _test_photo() -> void:
	var dt := {"year": 2026, "month": 11, "day": 8, "hour": 7, "minute": 5, "second": 9}
	_expect(Photo.filename(1337, dt) == "procworld_1337_20261108_070509.png", "T30: Dateiname %s" % Photo.filename(1337, dt))
	var dir := "user://test_photos"
	_expect(not DirAccess.dir_exists_absolute(dir) or DirAccess.get_files_at(dir).is_empty(), "T30: Testordner nicht leer")
	var img := Image.create(64, 48, false, Image.FORMAT_RGB8)
	img.fill(Color(0.2, 0.4, 0.6))
	img.set_pixel(10, 20, Color(1, 0, 0))
	var p1 := Photo.save(img, dir, "a.png")
	var p2 := Photo.save(img, dir, "a.png")
	var p3 := Photo.save(img, dir, "a.png")
	_expect(p1 == dir + "/a.png" and p2 == dir + "/a_2.png" and p3 == dir + "/a_3.png", "T30: Kollision: %s %s %s" % [p1, p2, p3])
	var back := Image.load_from_file(p1)
	_expect(back != null and back.get_size() == img.get_size() and back.get_pixel(10, 20).is_equal_approx(Color(1, 0, 0)) and back.get_pixel(0, 0).is_equal_approx(img.get_pixel(0, 0)), "T30: Foto nach Speichern anders")
	_expect(Photo.save(null, dir, "n.png") == "" and Photo.save(Image.new(), dir, "n.png") == "", "T30: leeres Bild nicht abgelehnt")
	_expect(Photo.save(img, "/proc/nicht/schreibbar", "x.png") == "", "T30: nicht schreibbarer Pfad kein Fehler")
	for f in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(f))
	DirAccess.remove_absolute(dir)


# ---------------------------------------------------------------- T32 UI auf Eingabeebene

func _key_ev(code: int, pressed := true) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = code as Key
	ev.physical_keycode = code as Key
	ev.pressed = pressed
	return ev

func _press_key(code: int) -> void:
	root.push_input(_key_ev(code))
	root.push_input(_key_ev(code, false))

## Mausklick an einer Bildschirmposition: erst Bewegung (Hover), dann Press und Release.
func _click_at(pos: Vector2) -> void:
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	root.push_input(mv)
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = pressed
		ev.position = pos
		ev.global_position = pos
		root.push_input(ev)

func _settle(n := 3) -> void:
	for i in n:
		await process_frame

func _label_texts(n: Node) -> Array[String]:
	var out: Array[String] = []
	for c in n.find_children("*", "Label", true, false):
		out.append((c as Label).text)
	return out

func _test_ui_input() -> void:
	root.size = Vector2i(1280, 720)  # Headless-Fenster ist 64x64: ohne Groesse kein Layout
	await _settle(2)
	var f := _field(1337)
	var s := _flat_spot(f)
	var rig := _input_rig(f, snappedf(s.x, 2.0), snappedf(s.y, 2.0))
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.active = false
	b.force_captured = true
	var inv := b.inventory
	inv.items.clear()
	inv.add(&"wood", 5)
	var veg := _vegetation(1337)
	var g := Gathering.new()
	root.add_child(g)
	g.setup(veg, inv)
	g.player = player
	var ui := GameUi.new()
	root.add_child(ui)
	ui.setup(inv, b, player, g)
	ui.mouse_captured = true  # Spiel laeuft mit gefangener Maus
	await _settle()
	var n_rec := Recipes.list().size()

	# --- Rohstoffleiste und Hotbar (Grundzustand)
	_expect((ui._res_labels[&"wood"] as Label).text == "5" and (ui._res_labels[&"fiber"] as Label).text == "0", "T32: Rohstoffleiste zeigt Holz 5/Faser 0 nicht")
	inv.add(&"fiber", 2)
	await _settle(2)
	_expect((ui._res_labels[&"fiber"] as Label).text == "2", "T32: Rohstoffleiste folgt dem Inventar nicht")
	inv.items[&"fiber"] = 0
	await _settle(2)
	_expect(ui._slot_buttons.size() == 9, "T32: Hotbar hat nicht 9 Plaetze")
	var slot_names := []
	for i in 9:
		var t := _label_texts(ui._slot_buttons[i])
		slot_names.append(t)
	_expect("Boden" in slot_names[0] and "Wand" in slot_names[1] and "Tuer-Rahmen" in slot_names[2], "T32: Hotbar-Namen: %s" % str(slot_names))
	_expect(GameUi.slot_recipe(9).is_empty() and "Leiter" in slot_names[8] and n_rec > 9, "T32: Hotbar zeigt die ersten 9 von %d Rezepten (Platz 9: %s)" % [n_rec, str(slot_names[8])])
	var tur_cost_red := false
	for l in ui._slot_buttons[2].find_children("*", "Label", true, false):
		if (l as Label).text == "1" and (l as Label).get_theme_color("font_color") == GameUi.COL_MISSING:
			tur_cost_red = true
	_expect(tur_cost_red, "T32: fehlende Faser im Tuer-Platz nicht rot")
	for l in ui._slot_buttons[0].find_children("*", "Label", true, false):
		if (l as Label).text == "4":
			_expect((l as Label).get_theme_color("font_color") == GameUi.COL_TEXT, "T32: bezahlbare Kosten faelschlich rot")

	# --- 1) Tab oeffnet, Tab schliesst, Esc schliesst
	_press_key(KEY_TAB)
	await _settle()
	_expect(ui.panel_open and ui._panel_wrap.visible and not ui.mouse_captured and player.ui_blocked, "T32: Tab oeffnet das Panel nicht (offen %s, Maus gefangen %s, blockiert %s)" % [ui.panel_open, ui.mouse_captured, player.ui_blocked])
	# --- 7) Spieler bewegt sich nicht, E erntet nicht
	var kd := _key_ev(KEY_W)
	Input.parse_input_event(kd)
	_expect(player.read_move() == Vector2.ZERO, "T32: Bewegungseingabe bei offenem Panel %s" % str(player.read_move()))
	var nid := _isolated(g, &"wood")
	player.position = g.positions[nid]
	var wood_before := inv.count(&"wood")
	_press_key(KEY_E)
	_expect(inv.count(&"wood") == wood_before and g.is_ready(nid), "T32: E erntet bei offenem Panel")
	_press_key(KEY_TAB)
	await _settle()
	_expect(not ui.panel_open and not ui._panel_wrap.visible and ui.mouse_captured and not player.ui_blocked, "T32: zweites Tab schliesst nicht sauber (Maus gefangen %s)" % ui.mouse_captured)
	_expect(player.read_move() == Vector2(0, 1), "T32: Bewegung nach dem Schliessen nicht frei (%s)" % str(player.read_move()))
	Input.parse_input_event(_key_ev(KEY_W, false))
	_press_key(KEY_E)
	var want_wood := 3 if not g.vegetation.species_mode() else int(TreeSpecies.info(g.vegetation.species_of(g.indices[nid]))["wood"])   # T302: Ertrag je Art
	_expect(inv.count(&"wood") == wood_before + want_wood and not g.is_ready(nid), "T32: E erntet nach dem Schliessen nicht (Gegenprobe)")
	inv.items[&"wood"] = 5
	_press_key(KEY_TAB)
	await _settle()
	_press_key(KEY_ESCAPE)
	await _settle()
	_expect(not ui.panel_open and ui.mouse_captured, "T32: Esc schliesst das Panel nicht")

	# --- 2) Zifferntaste
	_expect(not b.active, "T32: Baumodus vor dem Test schon an")
	_press_key(KEY_2)
	await _settle(2)
	_expect(b.selected == &"wall" and b.active, "T32: Zifferntaste 2 waehlt Wand nicht (gewaehlt %s, Bau %s)" % [b.selected, b.active])
	var st0 := ui._slot_buttons[1].get_theme_stylebox("normal") as StyleBoxFlat
	var st1 := ui._slot_buttons[0].get_theme_stylebox("normal") as StyleBoxFlat
	_expect(st0.border_color == GameUi.COL_SELECT and st1.border_color != GameUi.COL_SELECT, "T32: Hotbar markiert Platz 2 nicht als gewaehlt")
	_press_key(KEY_8)
	_expect(b.selected == &"wall", "T32: Zifferntaste ohne Rezept aendert die Auswahl")
	b.toggle_build()

	# --- 3) Mausklick auf eine Rezeptreihe
	_press_key(KEY_TAB)
	await _settle()
	var row: Button = ui._row_buttons[&"floor"]
	_expect(row.is_visible_in_tree() and root.get_visible_rect().encloses(row.get_global_rect()), "T32: Rezeptreihe nicht im sichtbaren Bereich %s" % str(row.get_global_rect()))
	var door_row: Button = ui._row_buttons[&"door"]
	_expect("Fehlt: Faser 1" in _label_texts(door_row), "T32: Tuer-Reihe ohne 'Fehlt: Faser 1': %s" % str(_label_texts(door_row)))
	_expect("Baubar" in _label_texts(row), "T32: Boden-Reihe nicht 'Baubar'")
	# Klick neben das Panel (Abdunklung): nichts passiert, Panel bleibt, Maus bleibt frei
	_click_at(Vector2(4, 4))
	await _settle(2)
	_expect(ui.panel_open and not b.active and not ui.mouse_captured, "T32: Klick neben das Panel veraendert Zustand (offen %s, Bau %s, Maus gefangen %s)" % [ui.panel_open, b.active, ui.mouse_captured])
	var wall_row: Button = ui._row_buttons[&"wall"]
	_click_at(wall_row.get_global_rect().get_center())
	await _settle(2)
	_expect(b.selected == &"wall" and b.active and not ui.panel_open and ui.mouse_captured, "T32: Mausklick auf Wand-Reihe: gewaehlt %s, Bau %s, offen %s, Maus gefangen %s" % [b.selected, b.active, ui.panel_open, ui.mouse_captured])
	b.toggle_build()
	b.select(&"floor")

	# --- 4) Pfeiltasten + Enter
	_press_key(KEY_TAB)
	await _settle()
	var first: Button = ui._row_buttons[&"floor"]
	_expect(first.has_focus(), "T32: Fokus liegt nicht auf der gewaehlten Reihe")
	_press_key(KEY_DOWN)
	await _settle(1)
	_expect((ui._row_buttons[&"wall"] as Button).has_focus(), "T32: Pfeil runter bewegt den Fokus nicht auf die naechste Reihe")
	_press_key(KEY_DOWN)
	_press_key(KEY_UP)
	await _settle(1)
	_expect((ui._row_buttons[&"wall"] as Button).has_focus(), "T32: Pfeil hoch/runter nicht symmetrisch")
	_press_key(KEY_DOWN)
	await _settle(1)
	_press_key(KEY_ENTER)
	await _settle(2)
	_expect(b.selected == &"door" and b.active and not ui.panel_open, "T32: Enter waehlt die fokussierte Reihe nicht (gewaehlt %s, offen %s)" % [b.selected, ui.panel_open])
	b.toggle_build()
	b.select(&"floor")

	# --- 5) gesperrte Rezepte: Steinboden ist ohne Werkbank gesperrt (T35); zwei Testrezepte mit unbekannter Bedingung (Reihe im Panel, jenseits der Hotbar)
	var locked := {
		"id": &"saege", "name": "Saegewerk", "place": &"floor", "shape": &"box", "stack": true,
		"cost": {&"wood": 9}, "unlock": {"tech": "saegewerk"}, "color": Color(0.5, 0.3, 0.2),
		"boxes": [{"c": Vector3(0, 0.5, 0), "s": Vector3(3, 1, 3)}],
	}
	var odd := locked.duplicate(true)
	odd["id"] = &"seltsam"
	odd["name"] = "Seltsam"
	odd["unlock"] = {"irgendwas": 42, "x": ""}
	_expect(Recipes.register(locked) and Recipes.register(odd), "T32: gesperrte Testrezepte nicht registriert")
	await _settle(2)
	_expect(not GameUi.is_locked(Recipes.find(&"floor")) and GameUi.is_locked(locked) and GameUi.is_locked(odd), "T32: is_locked")
	var sel_before := b.selected
	var act_before := b.active
	_press_key(KEY_7)   # Platz 7 = Steinboden, ohne Werkbank gesperrt (T35)
	await _settle(2)
	_expect(b.selected == sel_before and b.active == act_before, "T32: Zifferntaste waehlt gesperrtes Rezept")
	_expect(ui._status.text.begins_with("Gesperrt"), "T32: keine Sperr-Meldung: '%s'" % ui._status.text)
	var slot5_texts := _label_texts(ui._slot_buttons[6])
	_expect("Steinboden" in slot5_texts and "gesperrt" in slot5_texts, "T32: Hotbar zeigt gesperrtes Rezept nicht als gesperrt: %s" % str(slot5_texts))
	_press_key(KEY_TAB)
	await _settle()
	var lrow: Button = ui._row_buttons[&"saege"]
	var ltexts := _label_texts(lrow)
	var shows_cond := false
	for t in ltexts:
		if t.begins_with("Gesperrt") and "saegewerk" in t:
			shows_cond = true
	_expect(shows_cond, "T32: gesperrte Reihe zeigt Bedingung nicht: %s" % str(ltexts))
	_click_at(lrow.get_global_rect().get_center())
	await _settle(2)
	_expect(b.selected == sel_before and ui.panel_open, "T32: Klick auf gesperrte Reihe waehlt/schliesst (gewaehlt %s, offen %s)" % [b.selected, ui.panel_open])
	lrow.grab_focus()
	_press_key(KEY_ENTER)
	await _settle(2)
	_expect(b.selected == sel_before and ui.panel_open, "T32: Enter auf gesperrter Reihe waehlt/schliesst")
	var orow: Button = ui._row_buttons[&"seltsam"]
	orow.grab_focus()
	_press_key(KEY_ENTER)
	await _settle(2)
	_expect(b.selected == sel_before and ui.panel_open, "T32: Rezept mit anderem unlock-Inhalt verhaelt sich anders")
	_expect(b.hud_text().find("saege") < 0, "T32: Builder kennt die Sperre nicht (unveraendert, nur Anzeige)")
	_press_key(KEY_ESCAPE)
	await _settle(2)
	_expect(not ui.panel_open and ui.mouse_captured, "T32: Esc schliesst Panel mit gesperrten Reihen nicht")

	Recipes.extra.clear()
	ui.queue_free()
	g.queue_free()
	await _settle(2)


# ---------------------------------------------------------------- T33 Ruinen, Loot, Quest

## T198: Fundstellen je Segment: Heimat ohne Werkstatt (Turm, Plateau, zwei Ruinen-Funde), (1,0) nur die Werkstatt; die Lage der uebrigen POIs bleibt.
func _test_fund_segments() -> void:
	var cfg := WorldConfig.new()
	cfg.world_seed = 1337
	var f := _field_from(cfg)
	var all := Ruins.new()
	all.generate(f, 1337)
	var home := Ruins.new()
	home.segment = "0_0"
	home.generate(f, 1337)
	var funds := home.all_sites().filter(func(s): return s["fund"] != &"").map(func(s): return str(s["fund"]))
	funds.sort()
	_expect(funds == ["alte_werkzeugkiste", "bernsteinherz", "brunnenbauerplan", "verwitterte_karte", "verwitterter_plan"], "T198/T210: Fundstuecke der Heimat %s" % str(funds))
	var kinds := home.landmarks.map(func(l): return l["kind"])
	_expect(kinds == [&"tower", &"plateau", &"well_ruin"], "T198/T210: Heimat ohne Werkstatt-Ruine, mit Brunnen-Ruine %s" % str(kinds))
	_expect(home.landmarks[0]["pos"] == all.landmarks[1]["pos"] and home.sites.size() == all.sites.size() and home.sites[0]["pos"] == all.sites[0]["pos"], "T198: Turm und Ruinen der Heimat an derselben Stelle wie vorher")
	var nb := Ruins.new()
	nb.segment = "1_0"
	nb.generate(f, 1337)
	var nf := nb.all_sites().filter(func(s): return s["fund"] != &"").map(func(s): return [str(s.get("kind", &"ruin")), str(s["fund"])])
	_expect(nf == [["workshop", "zimmermannsplan"], ["workshop_chest", "steinmetzplan"]], "T198/T210: (1,0) Zimmermannsplan und Steinmetz-Plan in der Werkstatt %s" % str(nf))
	var other := Ruins.new()
	other.segment = "2_0"
	other.generate(f, 1337)
	var third := other.all_sites().filter(func(s): return s["fund"] != &"").map(func(s): return "%s@%s" % [s["fund"], s["id"]])   # T190: dritte Insel (2,0)
	_expect(third.is_empty() and other.landmarks.is_empty(), "T198/T210: (2,0) ohne Fundstueck (beide Plaene liegen seit T210 in (1,0) und (0,0)), keine Landmarken %s" % str(third))
	var fourth := Ruins.new()
	fourth.segment = "-1_0"
	fourth.generate(f, 1337)
	_expect(fourth.all_sites().all(func(s): return s["fund"] == &"") and fourth.landmarks.is_empty(), "T198: weitere Segmente ohne Fundstellen")
	f.free()

func _ruins(seed_value: int) -> Dictionary:
	var cfg := WorldConfig.new()
	cfg.world_seed = seed_value
	var f := _field_from(cfg)
	var r := Ruins.new()
	r.generate(f, seed_value)
	return {"f": f, "r": r}

func _ground_min_max(f: HeightField, w: Dictionary, plan := false) -> Vector2:
	var lo := 1e9
	var hi := -1e9
	for cx in [-0.5, 0.5]:
		for cz in [-0.5, 0.5]:
			var hx: float = w["c"].x + cx * w["s"].x
			var hz: float = w["c"].z + cz * w["s"].z
			var h := f.plan_height_at(hx, hz) if plan else f.height_at(hx, hz)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)

func _test_ruins_placement() -> void:
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var r: Ruins = a["r"]
	var b := _ruins(1337)
	var same: bool = r.sites.size() == b["r"].sites.size()
	for i in mini(r.sites.size(), b["r"].sites.size()):
		same = same and r.sites[i]["pos"] == b["r"].sites[i]["pos"] and r.sites[i]["walls"] == b["r"].sites[i]["walls"] and r.sites[i]["relic"] == b["r"].sites[i]["relic"]
	_expect(same, "T33: Ruinen nicht deterministisch")
	var other := _ruins(42)["r"] as Ruins
	_expect(other.sites.size() == 0 or r.sites[0]["pos"] != other.sites[0]["pos"], "T33: anderer Seed, gleiche Ruine")
	_expect(r.sites.size() >= 4 and r.sites.size() <= Ruins.MAX_RUINS, "T33: Ruinenzahl %d ausserhalb 4..12" % r.sites.size())
	var spawn := f.find_spawn()
	var tut := 0
	for i in r.sites.size():
		var s: Dictionary = r.sites[i]
		var c := Vector2(s["pos"].x, s["pos"].z)
		var limit: float = 6.0 if s["tutorial"] else Ruins.MAX_SPAN
		_expect(s["span"] <= limit and s["span"] < INF, "T33: %s Spanne %.2f > %.1f" % [s["id"], s["span"], limit])
		for iz in 5:
			for ix in 5:
				var x := c.x + (float(ix) / 4.0 - 0.5) * 11.0
				var z := c.y + (float(iz) / 4.0 - 0.5) * 9.0
				_expect(f.height_at(x, z) - f.water_surface_at(x, z) >= Ruins.MIN_ABOVE_WATER - 0.001, "T33: %s steht im/nahe Wasser" % s["id"])
		_expect(absf(s["pos"].y - f.plan_height_at(c.x, c.y)) < 0.01, "T33: %s Hoehe passt nicht zum Gelaende" % s["id"])
		for j in range(i + 1, r.sites.size()):
			var d := c.distance_to(Vector2(r.sites[j]["pos"].x, r.sites[j]["pos"].z))
			_expect(d >= Ruins.MIN_SPACING - 0.001, "T33: Ruinen %d/%d nur %.0f m auseinander" % [i, j, d])
		if s["tutorial"]:
			tut += 1
			var ds := c.distance_to(spawn)
			_expect(ds >= 90.0 and ds <= 300.0, "T33: Tutorial-Ruine %.0f m vom Spawn" % ds)
	_expect(tut == 1 and r.sites[0]["tutorial"], "T33: genau eine Tutorial-Ruine als Nr. 0 erwartet (%d)" % tut)
	# Fundstuecke (docs/tech-tree.md): Ruine i traegt das i-te der Liste, jedes einmalig, weitere Ruinen keins
	var funds := []
	for i in r.sites.size():
		var want: StringName = Funde.ruin_fund(i)
		_expect(r.sites[i]["fund"] == want, "T33: Ruine %d traegt Fundstueck '%s' statt '%s'" % [i, r.sites[i]["fund"], want])
		if r.sites[i]["fund"] != &"":
			funds.append(r.sites[i]["fund"])
	_expect(funds == [&"verwitterter_plan", &"alte_werkzeugkiste"], "T33: Fundstueck-Zuordnung %s" % str(funds))
	# Weitere Seeds: Tutorial-Ruine existiert immer in Reichweite
	var infos := []
	for sd in [1, 9001, 7]:
		var o := _ruins(sd)
		var ro: Ruins = o["r"]
		var ok: bool = not ro.sites.is_empty() and ro.sites[0]["tutorial"]
		var d := 0.0
		if ok:
			d = Vector2(ro.sites[0]["pos"].x, ro.sites[0]["pos"].z).distance_to((o["f"] as HeightField).find_spawn())
			ok = d >= 90.0 and d <= 300.0
		_expect(ok, "T33: Seed %d ohne Tutorial-Ruine in 90..300 m (%.0f)" % [sd, d])
		infos.append("%d: %d Ruinen, Tutorial %.0f m" % [sd, ro.sites.size(), d])
	print("INFO Ruinen Seed 1337: ", r.sites.size(), " (Tutorial ", roundi(Vector2(r.sites[0]["pos"].x, r.sites[0]["pos"].z).distance_to(spawn)), " m vom Spawn); weitere Seeds ", infos)

## T68: Werkstatt-Ruine (Zimmermannsplan) und Aussichtsturm (Verwitterte Karte): je einer je Seed, deterministisch, Mindestabstand,
## einmal einsammelbar, im Spielstand gesichert, Stufen im Tech-Tree mit Grund.
func _test_landmarks() -> void:
	var infos := []
	for sd in [1337, 1, 9001, 7, 42]:
		var o := _ruins(sd)
		var f: HeightField = o["f"]
		var r: Ruins = o["r"]
		var kinds := r.landmarks.map(func(l): return l["kind"])
		_expect(kinds == [&"workshop", &"tower", &"plateau", &"workshop_chest", &"well_ruin"], "T68/T159/T210: Seed %d: Landmarken (Plateau, Werkstatt-Truhe, Brunnen-Ruine) %s" % [sd, str(kinds)])
		if kinds != [&"workshop", &"tower", &"plateau", &"workshop_chest", &"well_ruin"]:
			continue
		var all := r.all_sites()
		for l in r.landmarks:
			var c := Vector2(l["pos"].x, l["pos"].z)
			for q in all:
				if q != l and not (l["kind"] == &"workshop_chest" or q.get("kind", &"") == &"workshop_chest"):   # T210: die Truhe steht absichtlich in der Werkstatt
					var d := c.distance_to(Vector2(q["pos"].x, q["pos"].z))
					_expect(d >= Ruins.MIN_SPACING - 0.001, "T68: Seed %d: %s nur %.0f m von %s" % [sd, l["id"], d, q["id"]])
			_expect(l["span"] <= 6.0 and absf(l["pos"].y - f.plan_height_at(c.x, c.y)) < 0.01 and f.plan_height_at(c.x, c.y) - f.water_surface_at(c.x, c.y) >= Ruins.MIN_ABOVE_WATER - 0.001, "T68: Seed %d: %s Lage (Spanne %.1f)" % [sd, l["id"], l["span"]])
		_expect(r.landmarks[0]["fund"] == &"zimmermannsplan" and r.landmarks[1]["fund"] == &"verwitterte_karte", "T68: Fundstuecke der Landmarken")
		var top: float = -1e9
		for wd in r.landmarks[1]["wood"]:
			top = maxf(top, wd["c"].y + wd["s"].y * 0.5)
		_expect(top - r.landmarks[1]["pos"].y >= 6.0, "T68: Turmplattform %.1f m ueber dem Boden" % (top - r.landmarks[1]["pos"].y))
		infos.append("%d: Werkstatt %.0f m / Turm %.0f m (Hoehe %.0f m) vom Spawn" % [sd, Vector2(r.landmarks[0]["pos"].x, r.landmarks[0]["pos"].z).distance_to(f.find_spawn()), Vector2(r.landmarks[1]["pos"].x, r.landmarks[1]["pos"].z).distance_to(f.find_spawn()), r.landmarks[1]["pos"].y])
	print("INFO T68: je ein POI je Typ und Seed; ", " | ".join(infos))
	var a := _ruins(1337)
	var b := _ruins(1337)
	var same := true
	for i in 2:
		same = same and a["r"].landmarks[i]["pos"] == b["r"].landmarks[i]["pos"] and a["r"].landmarks[i]["walls"] == b["r"].landmarks[i]["walls"] and a["r"].landmarks[i]["wood"] == b["r"].landmarks[i]["wood"] and a["r"].landmarks[i]["relic"] == b["r"].landmarks[i]["relic"]
	_expect(same, "T68: Landmarken nicht deterministisch")
	_expect((_ruins(42)["r"] as Ruins).landmarks[1]["pos"] != a["r"].landmarks[1]["pos"], "T68: anderer Seed, gleicher Turm")
	# Ruinen unveraendert: Landmarken zaehlen nicht zu den Ruinen
	_expect(a["r"].sites.size() >= 4 and a["r"].sites.size() <= Ruins.MAX_RUINS and a["r"].sites[0]["kind"] == &"ruin", "T68: Ruinenliste unveraendert")
	# Mesh mit Holz, Kollision der Turmpfeiler, Platte ueber dem Kopf
	var tw: Dictionary = a["r"].landmarks[1]
	var m := Ruins.build_mesh(tw)
	_expect(m.get_surface_count() == 1 and (m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() > 24 * 10, "T68: Turm-Mesh")
	var leg: Dictionary = tw["walls"][0]
	var in_leg := Vector2(leg["c"].x, leg["c"].z)
	var pushed: Vector2 = a["r"].push_out(in_leg, tw["pos"].y, 0.3, 1.5, 0.6)
	_expect(pushed.distance_to(in_leg) > 0.3, "T68: Turmpfeiler schiebt nicht hinaus")
	var centre := Vector2(tw["pos"].x, tw["pos"].z)
	_expect(a["r"].push_out(centre, tw["pos"].y, 0.3, 1.5, 0.6).distance_to(centre) < 0.01, "T68: Platz unter der Plattform nicht frei")

func _test_landmark_loot() -> void:
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var r: Ruins = a["r"]
	var pois := Pois.new()
	pois.setup(f, r)
	var ws: Dictionary = r.landmarks[0]
	var tw: Dictionary = r.landmarks[1]
	_expect(not pois.is_looted(ws["id"]) and not pois.is_looted(tw["id"]), "T68: Fundstuecke am Anfang geplundert")
	_expect(pois.try_loot(ws["relic"] + Vector3(0.5, -1.0, 0)) == ws["id"] and pois.funde.has(&"zimmermannsplan"), "T68: Zimmermannsplan nicht einsammelbar")
	_expect(pois.try_loot(ws["relic"]) == &"" and pois.funde.size() == 1, "T68: Zimmermannsplan zweimal einsammelbar")
	_expect(pois.try_loot(tw["relic"]) == tw["id"] and pois.funde.has(&"verwitterte_karte") and pois.funde.size() == 2, "T68: Karte nicht einsammelbar")
	_expect(pois.try_loot(tw["relic"]) == &"", "T68: Karte zweimal einsammelbar")
	var d := pois.to_dict()
	var fl := pois.funde_ids()
	var pois2 := Pois.new()
	pois2.setup(f, r)
	pois2.restore(d, fl)
	_expect(pois2.funde.has(&"zimmermannsplan") and pois2.funde.has(&"verwitterte_karte") and pois2.is_looted(ws["id"]) and not (pois2._relic_nodes[tw["id"]] as Node3D).visible, "T68: Funde nach dem Laden %s" % str(pois2.funde.keys()))
	# Entdecken einer Landmarke wird gesichert
	pois2.discovered_ids.clear()
	pois2.poll_discovery(Vector3(tw["pos"].x + 10.0, tw["pos"].y, tw["pos"].z))
	var pois3 := Pois.new()
	pois3.setup(f, r)
	pois3.restore(pois2.to_dict(), pois2.funde_ids())
	_expect(pois3.discovered_ids.has(tw["id"]), "T68: Entdeckung der Landmarke nicht gesichert")
	# Spielstand (Savegame) mit Funden
	var w := _sg_world(1337)
	var d2 := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"], pois)
	_expect(d2["funde"].has("zimmermannsplan") and d2["funde"].has("verwitterte_karte"), "T68: Savegame-Funde %s" % str(d2["funde"]))
	# Tech-Tree: Stufentitel und Grund fuer ein Rezept dieser Stufen
	_expect(Unlocks.stage_title(4) == "Stufe 4 - Zimmermannsplan" and Unlocks.stage_title(5) == "Stufe 5 - Verwitterte Karte", "T68: Stufentitel '%s' / '%s'" % [Unlocks.stage_title(4), Unlocks.stage_title(5)])
	var probe := {"unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}}
	var no := Unlocks.check(probe, {"funde": {}})
	var yes := Unlocks.check(probe, {"funde": {&"zimmermannsplan": true}})
	_expect(not no["ok"] and no["reason"] == "Fundstueck fehlt: Zimmermannsplan" and yes["ok"] and Unlocks.stage(probe) == 4, "T68: Grund '%s'" % no["reason"])
	var probe2 := {"unlock": {"art": &"fundstueck", "id": &"verwitterte_karte"}}
	_expect(Unlocks.check(probe2, {"funde": {}})["reason"] == "Fundstueck fehlt: Verwitterte Karte" and Unlocks.stage(probe2) == 5, "T68: Grund Karte")
	pois.free()
	pois2.free()
	pois3.free()

func _test_ruins_walls() -> void:
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var r: Ruins = a["r"]
	var worst_top := 1e9
	var low_count := 0
	for s in r.sites:
		var walls: Array = s["walls"]
		_expect(walls.size() >= 4 and walls.size() <= 12, "T33: %s hat %d Mauerstuecke" % [s["id"], walls.size()])
		var tallest := 0.0
		for w: Dictionary in walls:
			var gmm := _ground_min_max(f, w, true)   # T560: Mauermasse entstehen aus der Rechenhoehe ...
			var seen := _ground_min_max(f, w).x   # ... schweben darf sie ueber dem gezeichneten Boden nicht
			var lo: float = w["c"].y - w["s"].y * 0.5
			var hi: float = w["c"].y + w["s"].y * 0.5
			_expect(lo < seen, "T33: %s Mauerstueck schwebt (Unterkante %.2f, tiefstes Gelaende %.2f)" % [s["id"], lo, seen])
			var above := hi - f.height_at(w["c"].x, w["c"].z)
			worst_top = minf(worst_top, above)
			_expect(above >= 0.3 - 0.001, "T33: %s Mauer nur %.2f m ueber Gelaende" % [s["id"], above])
			_expect(hi - gmm.y <= 2.6 + 0.001, "T33: %s Mauer %.2f m hoch (> 2.6)" % [s["id"], hi - gmm.y])
			_expect(minf(w["s"].x, w["s"].z) <= Ruins.WALL_T + 0.001, "T33: Mauerdicke %.2f" % minf(w["s"].x, w["s"].z))
			tallest = maxf(tallest, hi - gmm.y)
			if hi - gmm.y <= 0.55:
				low_count += 1
		_expect(tallest >= 1.8, "T33: %s ohne hohes Mauerstueck (%.2f)" % [s["id"], tallest])
		# Fundstueck liegt innerhalb der Grundflaeche, nicht in einer Mauer
		var rel: Vector3 = s["relic"]
		_expect(absf(rel.x - s["pos"].x) <= s["size"].x * 0.5 - 1.0 and absf(rel.z - s["pos"].z) <= s["size"].y * 0.5 - 1.0, "T33: %s Fundstueck nicht im Inneren" % s["id"])
		_expect(rel.y > f.height_at(rel.x, rel.z) + 0.8, "T33: %s Fundstueck liegt im Boden" % s["id"])
		# Erreichbarkeit: Flutfuellung mit echter Kollision (push_out), Raster 0.5 m, Start ausserhalb
		_expect(_ruin_reachable(f, r, s), "T33: %s: Fundstueck von aussen nicht erreichbar (Koerperradius %.1f)" % [s["id"], 0.3])
	print("INFO Mauern: niedrigstes Mauerstueck ueber Gelaende ", snappedf(worst_top, 0.01), " m, niedrige Reste (<= 0,55 m) gesamt ", low_count, ", Draw-Calls je Ruine 1 Mesh")

## Flutfuellung ueber das Raster um die Ruine; Zelle frei, wenn push_out sie nicht verschiebt.
func _ruin_reachable(f: HeightField, r: Ruins, s: Dictionary) -> bool:
	var step := 0.5
	var half := Vector2(s["size"].x * 0.5 + 6.0, s["size"].y * 0.5 + 6.0)
	var nx := int(half.x * 2.0 / step)
	var nz := int(half.y * 2.0 / step)
	var origin := Vector2(s["pos"].x - half.x, s["pos"].z - half.y)
	var free := func(i: int, j: int) -> bool:
		var p := origin + Vector2(i, j) * step
		var y := f.height_at(p.x, p.y)
		return r.push_out(p, y, 0.3, 1.5, 0.6).is_equal_approx(p)
	var seen := {}
	var stack: Array[Vector2i] = [Vector2i(0, 0)]
	if not free.call(0, 0):
		return false
	seen[Vector2i(0, 0)] = true
	var goal := Vector2i(roundi((s["relic"].x - origin.x) / step), roundi((s["relic"].z - origin.y) / step))
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		if c == goal:
			return true
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if n.x < 0 or n.y < 0 or n.x > nx or n.y > nz or seen.has(n):
				continue
			if free.call(n.x, n.y):
				seen[n] = true
				stack.append(n)
	return false

func _test_ruins_mesh() -> void:
	var a := _ruins(1337)
	var r: Ruins = a["r"]
	for s in r.sites:
		var m := Ruins.build_mesh(s)
		var boxes: int = s["walls"].size() + s["rubble"].size()
		var arr := m.surface_get_arrays(0)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		_expect(verts.size() == 24 * boxes and idx.size() == 36 * boxes, "T33: %s Mesh %d Vertices fuer %d Quader" % [s["id"], verts.size(), boxes])
		# Orientierung: geometrische Normale (Uhrzeigersinn = vorne) zeigt in Richtung der Vertexnormale
		var wrong := 0
		for t in range(0, idx.size(), 3):
			var p0 := verts[idx[t]]
			var p1 := verts[idx[t + 1]]
			var p2 := verts[idx[t + 2]]
			var gn := (p1 - p0).cross(p2 - p0)
			# Godot: Vorderseite im Uhrzeigersinn -> Normale = (p2-p0) x (p1-p0)
			if (-gn).dot(norms[idx[t]]) <= 0.0:
				wrong += 1
		_expect(wrong == 0, "T33: %s: %d Dreiecke zeigen nach innen" % [s["id"], wrong])
		# Mesh liegt um die Ruinenmitte: Welt-AABB aus Mesh + Ursprung deckt alle Mauern ab
		var aabb := m.get_aabb()
		aabb.position += s["pos"]
		for w: Dictionary in s["walls"]:
			_expect(aabb.grow(0.01).has_point(w["c"]), "T33: %s Mauerstueck ausserhalb der Mesh-Huelle" % s["id"])

## Kollision mit echten Schritten des Spielers (PlayerController.step), nicht nur push_out.
func _test_ruins_collision_input() -> void:
	await process_frame
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var r: Ruins = a["r"]
	var s: Dictionary = r.sites[0]
	# hoechste Mauer, ihre Aussenrichtung vom Ruinenzentrum
	var tw: Dictionary = {}
	var th := 0.0
	for w: Dictionary in s["walls"]:
		var h: float = w["s"].y
		if h > th:
			th = h
			tw = w
	var center := Vector2(s["pos"].x, s["pos"].z)
	var wc := Vector2(tw["c"].x, tw["c"].z)
	var out := (wc - center)
	out = Vector2(signf(out.x), 0.0) if absf(out.x) > absf(out.y) else Vector2(0.0, signf(out.y))
	var half_along: float = (tw["s"].x if out.x != 0.0 else tw["s"].z) * 0.5
	var start: Vector2 = wc + out * (half_along + 3.0)
	var walked := {}
	for with_ruins in [true, false]:
		var player := PlayerController.new()
		root.add_child(player)
		player.setup(f)
		if with_ruins:
			player.ruins = r
		player.place_at(start.x, start.y)
		var dir := -out
		player.yaw = atan2(-dir.x, -dir.y)
		for k in 90:
			player.step(1.0 / 60.0, Vector2(0, 1), false, false)
		walked[with_ruins] = Vector2(player.position.x, player.position.z)
		player.queue_free()
	var rel_with: Vector2 = (walked[true] as Vector2) - wc
	var rel_without: Vector2 = (walked[false] as Vector2) - wc
	var depth_with := rel_with.dot(out)       # > 0: noch vor der Mauer (aussen)
	var depth_without := rel_without.dot(out)
	_expect(depth_without < 0.0, "T33: Kontrolle ohne Kollision laeuft nicht durch die Mauer (%.2f); Test aussagelos" % depth_without)
	_expect(depth_with >= half_along + 0.3 - 0.02, "T33: Spieler dringt in die Mauer ein (Abstand zur Mauermitte %.2f, Mindest %.2f)" % [depth_with, half_along + 0.3])
	# Durch die Luecke hinein: Eingang anpeilen, Fundstueck erreichbar zu Fuss
	var ent: Vector2 = s["entrance"]
	var ed := (ent - center)
	var eout := Vector2(signf(ed.x), 0.0) if absf(ed.x) > absf(ed.y) else Vector2(0.0, signf(ed.y))
	var player2 := PlayerController.new()
	root.add_child(player2)
	player2.setup(f)
	player2.ruins = r
	var st := ent + eout * 4.0
	player2.place_at(st.x, st.y)
	var tgt := center  # geradeaus durch die Luecke zur Mitte
	var inside := false
	for k in 240:
		var to := tgt - Vector2(player2.position.x, player2.position.z)
		if to.length() < 0.8:
			inside = true
			break
		player2.yaw = atan2(-to.x, -to.y)
		player2.step(1.0 / 60.0, Vector2(0, 1), false, false)
	_expect(inside, "T33: Spieler kommt durch den Eingang nicht ins Innere (Rest %.1f m)" % (tgt - Vector2(player2.position.x, player2.position.z)).length())
	player2.queue_free()
	# Niedriger Rest (<= Steighoehe 0,6 m ueber dem Fuss) ist kein Hindernis: kuenstliche Mauer 0,5 m
	var low := Ruins.new()
	low.sites = [{"pos": Vector3(0, 10, 0), "walls": [{"c": Vector3(0, 10.25, 0), "s": Vector3(2, 0.5, 0.5)}]}]
	_expect(low.push_out(Vector2(0.0, 0.1), 10.0, 0.3, 1.5, 0.6).is_equal_approx(Vector2(0.0, 0.1)), "T33: niedriger Rest (0,5 m) schiebt hinaus")
	var high := Ruins.new()
	high.sites = [{"pos": Vector3(0, 10, 0), "walls": [{"c": Vector3(0, 11.0, 0), "s": Vector3(2, 2.0, 0.5)}]}]
	var pushed := high.push_out(Vector2(0.0, 0.1), 10.0, 0.3, 1.5, 0.6)
	_expect(absf(pushed.y) >= 0.25 + 0.3 - 0.001, "T33: hohe Mauer schiebt nicht hinaus (%s)" % str(pushed))

## Fundstueck per echtem E-Event, Entdecken per Naehe, Spielstand. Fundstuecke sind kein Material (Inventar bleibt unberuehrt).
func _test_pois_loot_input() -> void:
	await process_frame
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var r: Ruins = a["r"]
	var pois := Pois.new()
	root.add_child(pois)
	pois.setup(f, r)
	var player := Node3D.new()
	root.add_child(player)
	pois.player = player
	var got := []
	pois.looted.connect(func(id, fund, pos): got.append([id, fund, pos]))
	var disc := []
	pois.discovered.connect(func(id): disc.append(id))
	var s0: Dictionary = r.sites[0]
	var relic: Vector3 = s0["relic"]
	_expect(s0["fund"] == &"verwitterter_plan" and not pois.is_looted(s0["id"]), "T33: Ruine 0 ohne Fundstueck am Anfang")
	# zu weit weg
	player.global_position = relic + Vector3(8, 0, 0)
	_press_key(KEY_E)
	_expect(pois.funde.is_empty() and got.is_empty(), "T33: E ausser Reichweite nimmt Fundstueck mit")
	# bei offener UI
	player.global_position = relic + Vector3(1.0, -1.0, 0)
	pois.blocked = true
	_press_key(KEY_E)
	_expect(pois.funde.is_empty(), "T33: E bei offener UI nimmt Fundstueck mit")
	pois.blocked = false
	# in Reichweite
	_press_key(KEY_E)
	_expect(pois.funde.has(&"verwitterter_plan") and pois.funde.size() == 1 and got.size() == 1 and got[0][0] == s0["id"] and got[0][1] == &"verwitterter_plan", "T33: E in Reichweite: Funde %s, Signale %d" % [str(pois.funde.keys()), got.size()])
	_expect(not (pois._relic_nodes[s0["id"]] as Node3D).visible and pois.is_looted(s0["id"]), "T33: Fundstueck bleibt sichtbar")
	_press_key(KEY_E)
	_expect(pois.funde.size() == 1 and got.size() == 1, "T33: zweites E nimmt noch einmal mit")
	# Ruine ohne Fundstueck: E am Sockel tut nichts
	var s2: Dictionary = r.sites[2]
	_expect(s2["fund"] == &"" and not _name_exists(pois, str(s2["id"]) + "_relic"), "T33: Ruine 2 hat ein Fundstueck-Objekt")
	player.global_position = s2["relic"] + Vector3(0.5, -1.0, 0)
	_press_key(KEY_E)
	_expect(pois.funde.size() == 1 and got.size() == 1 and pois.try_loot(player.global_position) == &"", "T33: E an Ruine ohne Fundstueck tut etwas")
	# Entdecken
	player.global_position = Vector3(s0["pos"].x + 25.0, s0["pos"].y, s0["pos"].z)
	_expect(pois.poll_discovery(player.global_position).is_empty() and disc.is_empty(), "T33: Entdeckung bei 25 m")
	player.global_position = Vector3(s0["pos"].x + 15.0, s0["pos"].y, s0["pos"].z)
	_expect(pois.poll_discovery(player.global_position) == [s0["id"]] and disc.size() == 1, "T33: Entdeckung bei 15 m fehlt")
	_expect(pois.poll_discovery(player.global_position).is_empty() and disc.size() == 1, "T33: Entdeckung zweimal gemeldet")
	# Hinweis zeigt auf naechste unentdeckte Ruine
	var hint := pois.hint_from(Vector3(s0["pos"].x, 0, s0["pos"].z))
	_expect(not hint.is_empty() and hint["id"] != s0["id"] and hint["dist"] > 0.0, "T33: Hinweis zeigt auf entdeckte Ruine")
	# Zustand sichern und in frischem Pois wiederherstellen
	var d := pois.to_dict()
	var fl := pois.funde_ids()
	_expect(fl == ["verwitterter_plan"] and d["discovered"] == ["ruin_0"], "T33: to_dict/funde_ids: %s %s" % [str(d), str(fl)])
	var pois2 := Pois.new()
	root.add_child(pois2)
	pois2.setup(f, r)
	pois2.restore(d, fl)
	_expect(pois2.funde.has(&"verwitterter_plan") and pois2.discovered_ids.has(s0["id"]) and not (pois2._relic_nodes[s0["id"]] as Node3D).visible, "T33: Pois-Zustand nicht wiederhergestellt")
	pois2.restore({"discovered": ["ruin_99"]}, ["gibt_es_nicht"])
	_expect(pois2.funde.is_empty() and pois2.discovered_ids.is_empty() and (pois2._relic_nodes[s0["id"]] as Node3D).visible, "T33: unbekannte Restore-Daten aendern den Zustand falsch")
	pois.queue_free()
	pois2.queue_free()
	player.queue_free()

func _name_exists(n: Node, node_name: String) -> bool:
	return n.find_child(node_name, true, false) != null

func _test_quest_log() -> void:
	_expect(Quests.valid(Quests.find(&"tutorial")), "T33: Tutorial-Quest ungueltig")
	_expect(not Quests.valid({"id": &"x", "title": "x", "steps": []}) and not Quests.valid({"id": &"x", "title": "x", "steps": [{"on": &"fliegen", "text": "?"}]}), "T33: ungueltige Quests akzeptiert")
	var q := QuestLog.new()
	_expect(not q.setup({}) and q.current().is_empty(), "T33: leerer Quest")
	var finished := []
	var done_n := [0]
	q.step_done.connect(func(i): finished.append(i))
	q.completed.connect(func(): done_n[0] += 1)
	_expect(q.setup(Quests.find(&"tutorial")), "T33: Quest-Setup")
	_expect(q.steps().size() == 5 and q.step == 0 and not q.done, "T33: Anfangszustand")
	# T468: jeder Schritt zaehlt fuer sich, in beliebiger Reihenfolge; die falsche Sorte zaehlt beim passenden Schritt, nicht beim Holz
	_expect(q.notify({"on": &"harvest", "kind": &"stone", "amount": 3}) and q.counts == [0, 3, 0, 0, 0] and q.step == 0, "T468: Stein vor Holz: %s" % str(q.counts))
	_expect(q.notify({"on": &"harvest", "kind": &"wood", "amount": 3}) and q.progress == 3 and q.step == 0, "T33: Fortschritt 3/8")
	_expect(q.step_text(0) == "Sammle Holz (3/8)" and q.state_of(0) == 2 and q.state_of(1) == 2, "T33: Schritttext '%s'" % q.step_text(0))
	q.notify({"on": &"harvest", "kind": &"wood", "amount": 3})
	q.notify({"on": &"harvest", "kind": &"wood", "amount": 3})
	_expect(q.step == 1 and q.progress == 3 and finished == [0] and q.state_of(0) == 0, "T33: Schritt 1 nicht abgeschlossen (Schritt %d, Fortschritt %d)" % [q.step, q.progress])
	_expect(q.step_text(0) == "Sammle Holz (8/8)", "T33: erledigter Schritt zeigt nicht 8/8: %s" % q.step_text(0))
	# Teilstand sichern/wiederherstellen
	var snap := q.to_dict()
	var q2 := QuestLog.new()
	q2.setup(Quests.find(&"tutorial"))
	_expect(q2.restore(snap) and q2.counts == q.counts and q2.step == 1 and not q2.done, "T33: Restore Teilstand %s" % str(q2.counts))
	_expect(not q2.restore({"id": "anderer", "step": 0, "progress": 0, "done": false}) and not q2.restore({"id": "tutorial", "step": 9, "progress": 0, "done": false}) and not q2.restore({"id": "tutorial", "step": 1, "progress": -1, "done": false}), "T33: ungueltige Restore-Daten akzeptiert")
	_expect(q2.step == 1, "T33: fehlgeschlagener Restore veraendert Zustand")
	# T468: alter Stand (step, progress): erste Schritte erledigt, der laufende behaelt seinen Fortschritt, der Rest 0
	var qa := QuestLog.new()
	qa.setup(Quests.find(&"tutorial"))
	_expect(qa.restore({"id": "tutorial", "step": 1, "progress": 3, "done": false}) and qa.counts == [8, 3, 0, 0, 0], "T468: alter Stand step=1: %s" % str(qa.counts))
	_expect(qa.restore({"id": "tutorial", "step": 2, "progress": 3, "done": false}) and qa.counts == [8, 4, 0, 0, 0], "T468: alter Stand step=2: %s" % str(qa.counts))
	q.notify({"on": &"harvest", "kind": &"stone", "amount": 2})
	q.notify({"on": &"place", "recipe": &"wall"})
	_expect(q.step == 2, "T33: falsches Rezept zaehlt fuer 'baue Boden' (Schritt %d)" % q.step)
	q.notify({"on": &"place", "recipe": &"floor"})
	q.notify({"on": &"discover", "poi": &"ruin"})
	_expect(q.step == 4 and not q.done, "T33: Schritt 4 nicht erreicht (%d)" % q.step)
	q.notify({"on": &"loot", "fund": &"verwitterter_plan"})
	_expect(q.done and done_n[0] == 1 and finished == [0, 1, 2, 3, 4] and q.current().is_empty(), "T33: Abschluss: done %s, completed %d, Schritte %s" % [q.done, done_n[0], str(finished)])
	q.notify({"on": &"loot", "fund": &"verwitterter_plan"})
	_expect(done_n[0] == 1 and q.step == 5, "T33: Abschluss mehrfach")
	_expect(q.to_dict()["done"] == true and QuestLog.new().to_dict()["id"] == "", "T33: to_dict")
	var q3 := QuestLog.new()
	q3.setup(Quests.find(&"tutorial"))
	_expect(q3.restore(q.to_dict()) and q3.done and q3.current().is_empty(), "T33: erledigten Quest wiederherstellen")
	# Datengetrieben: ein anderer Quest nur aus Daten funktioniert ohne Codeaenderung
	var custom := {"id": &"c", "title": "C", "steps": [{"on": &"place", "recipe": &"wall", "amount": 2, "text": "Zwei Waende"}]}
	var q4 := QuestLog.new()
	_expect(q4.setup(custom), "T33: eigener Quest")
	q4.notify({"on": &"place", "recipe": &"wall"})
	_expect(not q4.done, "T33: eigener Quest zu frueh fertig")
	q4.notify({"on": &"place", "recipe": &"wall"})
	_expect(q4.done, "T33: eigener Quest nicht fertig")

func _test_quest_text_compass() -> void:
	_expect(Pois.compass(Vector2(0, -10)) == "Norden" and Pois.compass(Vector2(10, 0)) == "Osten" and Pois.compass(Vector2(0, 10)) == "Sueden" and Pois.compass(Vector2(-10, 0)) == "Westen", "T33: Himmelsrichtungen")
	_expect(Pois.compass(Vector2(10, -10)) == "Nordosten" and Pois.compass(Vector2(-10, 10)) == "Suedwesten" and Pois.compass(Vector2(-1, -10)) == "Norden", "T33: Zwischenrichtungen")
	var q := QuestLog.new()
	q.setup(Quests.find(&"tutorial"))
	q.notify({"on": &"harvest", "kind": &"wood", "amount": 9})
	q.notify({"on": &"harvest", "kind": &"stone", "amount": 5})
	q.notify({"on": &"place", "recipe": &"floor"})
	var t := GameUi.quest_text(q, {"dist": 183.0, "dir": "Nordosten"})
	_expect("[x] Sammle Holz (8/8)" in t and "[x] Sammle Stein (4/4)" in t and "[x] Baue einen Boden" in t, "T33: erledigte Schritte nicht abgehakt:\n" + t)
	_expect("[ ] Finde die Ruine - ca. 180 m nach Nordosten" in t and "[ ] Nimm ein Fundstueck mit (E)" in t, "T33: aktueller/offener Schritt:\n" + t)
	_expect(not ("ca." in GameUi.quest_text(q, {})), "T33: Hinweis ohne Daten")
	q.notify({"on": &"discover", "poi": &"ruin"})
	_expect(not ("ca." in GameUi.quest_text(q, {"dist": 5.0, "dir": "Norden"})), "T33: Hinweis nach dem Finden noch sichtbar")
	q.notify({"on": &"loot", "fund": &"verwitterter_plan"})
	_expect(GameUi.quest_text(q, {}) == "Aufgabe erledigt: Erste Schritte" and GameUi.quest_text(null, {}) == "", "T33: Text bei erledigtem Quest")

## Alles zusammen mit echten Objekten: Ernte-Signal, Bauen, Naehe, E-Event -> Quest erledigt, nichts wird freigeschaltet.
func _test_quest_end_to_end() -> void:
	await process_frame
	var cfg := WorldConfig.new()
	var f := _field_from(cfg)
	var veg := Vegetation.new()
	veg.build(f)
	var inv := Inventory.new()
	var g := Gathering.new()
	root.add_child(g)
	g.setup(veg, inv)
	var b := Builder.new()
	root.add_child(b)
	b.setup(f, inv)
	var ru := Ruins.new()
	ru.generate(f, cfg.world_seed)
	var pois := Pois.new()
	root.add_child(pois)
	pois.setup(f, ru)
	var player := Node3D.new()
	root.add_child(player)
	pois.player = player
	var log := QuestLog.new()
	log.setup(Quests.find(&"tutorial"))
	QuestLog.wire(log, g, b, pois)
	var unlocks_before := Recipes.list().map(func(r): return str(r["unlock"]))
	var locks_before := Recipes.list().map(func(r): return GameUi.is_locked(r, {"pos": Vector3.ZERO, "pieces": []}))
	# 1) Holz: drei Ernten am selben Baum (3 x 3 = 9 >= 8)
	var wood := _isolated(g, &"wood")
	for k in 3:
		g.harvest(g.positions[wood])
		g.advance(100.0)
	_expect(log.step == 1, "T33 E2E: nach 3 Holzernten Schritt %d (erwartet 1)" % log.step)
	# 2) Stein: zwei Ernten (6 >= 4)
	var rock := _isolated(g, &"stone")
	for k in 2:
		g.harvest(g.positions[rock])
		g.advance(100.0)
	_expect(log.step == 2, "T33 E2E: nach Steinernte Schritt %d (erwartet 2)" % log.step)
	# 3) Bauen: Boden (Holz reicht: 9 Holz im Inventar)
	var sp := _flat_spot(f)
	var uid := b.place(&"floor", Vector3(snappedf(sp.x, 2.0), f.height_at(sp.x, sp.y), snappedf(sp.y, 2.0)), 0)
	_expect(uid > 0 and log.step == 3, "T33 E2E: Boden gesetzt (uid %d), Schritt %d (erwartet 3)" % [uid, log.step])
	var s0: Dictionary = ru.sites[0]
	player.global_position = s0["relic"] + Vector3(0.5, -1.0, 0)
	_press_key(KEY_E)   # Fundstueck VOR dem Finden der Ruine: wird eingesammelt, Quest bleibt bei Schritt 3
	_expect(log.step == 3 and pois.funde.size() == 1, "T33 E2E: vorzeitiges Einsammeln: Schritt %d, Fundstuecke %d" % [log.step, pois.funde.size()])
	# 4) Finden: Naehe. Das schon mitgenommene Fundstueck wird beim Erreichen des Schritts angerechnet -> Quest fertig
	player.global_position = Vector3(s0["pos"].x + 12.0, s0["pos"].y, s0["pos"].z)
	pois.poll_discovery(player.global_position)
	_expect(log.done and pois.funde.size() == 1, "T33 E2E: nach dem Finden nicht fertig (Schritt %d, done %s)" % [log.step, log.done])
	# Fundstuecke sind kein Material: im Inventar stehen nur die drei Rohstoffe
	for k in inv.items:
		_expect(k in [&"wood", &"stone", &"fiber", &"sulfur", &"coal"] or Seasons.is_seasonal(k), "T33 E2E: '%s' im Inventar (Fundstuecke gehoeren nicht hinein)" % k)
	# Nichts freigeschaltet: Rezepte unveraendert, kein Rezept gesperrt/entsperrt durch Quest oder Fundstueck
	_expect(Recipes.list().map(func(r): return str(r["unlock"])) == unlocks_before, "T33 E2E: Rezept-unlock veraendert")
	# Der Quest selbst schaltet nichts frei: Sperrzustand ohne Werkbank und OHNE Fundstueck-Kontext vor und nach dem Quest identisch
	# (das Fundstueck schaltet seit T36 Rezepte frei, aber nur ueber ctx["funde"], siehe _test_fundstufe_*)
	var locks_after := Recipes.list().map(func(r): return GameUi.is_locked(r, {"pos": Vector3.ZERO, "pieces": []}))
	_expect(locks_after == locks_before, "T33 E2E: Sperrzustand durch Quest/Fundstueck veraendert")
	# Erwartung aus der QUELLE (data/recipes.gd, Block ALL), keine feste Zahl: Menge UND Anzahl der IDs muessen mit Recipes.ALL / list() uebereinstimmen.
	# Untergrenze 53 (Stand vor T418 Teil C): kein Rezept darf still verschwinden; neue Rezepte schalten die Zeile nicht auf Dauerrot.
	var src_ids := _recipe_ids_from_source()
	var all_ids := []
	for r: Dictionary in Recipes.ALL:
		all_ids.append(str(r["id"]))
	var src_sorted := src_ids.duplicate()
	src_sorted.sort()
	all_ids.sort()
	_expect(src_ids.size() > 0 and src_sorted == all_ids, "T33 E2E: Rezepte in data/recipes.gd (%d) != Recipes.ALL (%d)" % [src_ids.size(), all_ids.size()])
	_expect(Recipes.list().size() == Recipes.ALL.size() + Recipes.LANDMARKS.size() + Recipes.extra.size(), "T33 E2E: Recipes.list() falsch gebaut (%d)" % Recipes.list().size())
	_expect(Recipes.list().size() >= 53, "T33 E2E: Rezept verschwunden (%d, Untergrenze 53)" % Recipes.list().size())
	for n in [g, b, pois, player]:
		n.queue_free()

func _test_quest_no_dead_end_wrapper() -> void:
	await process_frame
	_test_quest_no_dead_end()

## Sackgasse vermeiden: alle Ruinen schon entdeckt, bevor der Quest beim Schritt ist.
func _test_quest_no_dead_end() -> void:
	var cfg := WorldConfig.new()
	var f := _field_from(cfg)
	var ru := Ruins.new()
	ru.generate(f, cfg.world_seed)
	var pois := Pois.new()
	root.add_child(pois)
	pois.setup(f, ru)
	var log := QuestLog.new()
	log.setup(Quests.find(&"tutorial"))
	QuestLog.wire(log, null, null, pois)
	for s in ru.sites:
		pois.poll_discovery(Vector3(s["pos"].x, s["pos"].y, s["pos"].z))
	_expect(pois.discovered_ids.size() == ru.sites.size() and log.step == 0 and log.state_of(3) == 0, "T468: Ruine vor Holz zaehlt sofort")
	log.notify({"on": &"harvest", "kind": &"wood", "amount": 8})
	log.notify({"on": &"harvest", "kind": &"stone", "amount": 4})
	log.notify({"on": &"place", "recipe": &"floor"})
	_expect(log.step == 4 and not log.done, "T33: Schritt 'Ruine finden' nicht angerechnet (Schritt %d)" % log.step)
	pois.try_loot(ru.sites[1]["relic"])
	_expect(log.done, "T33: Quest nach Einsammeln nicht fertig")
	pois.queue_free()

func _test_savegame_v2() -> void:
	var w := _sg_world(1337)
	var ru := Ruins.new()
	ru.generate(w["f"], 1337)
	var pois := Pois.new()
	pois.setup(w["f"], ru)
	var q := QuestLog.new()
	q.setup(Quests.find(&"tutorial"))
	q.notify({"on": &"harvest", "kind": &"wood", "amount": 5})
	pois.funde[&"verwitterter_plan"] = true
	pois.discovered_ids[ru.sites[0]["id"]] = true
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"], pois, q)
	_expect(d["version"] == Savegame.SAVE_VERSION and d["quest"]["step"] == 0 and d["quest"]["progress"] == 5 and d["poi"]["discovered"] == ["ruin_0"] and d["funde"] == ["verwitterter_plan"], "T33: capture v2: %s %s" % [str(d["quest"]), str(d["funde"])])
	var text := Savegame.to_text(d)
	var p := Savegame.parse(text)
	_expect(p["ok"], "T33: v2 nicht lesbar: " + str(p["error"]))
	var w2 := _sg_world(1337)
	var pois2 := Pois.new()
	pois2.setup(w2["f"], ru)
	var q2 := QuestLog.new()
	q2.setup(Quests.find(&"tutorial"))
	var err := Savegame.apply(p["data"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"], pois2, q2)
	_expect(err == "" and q2.progress == 5 and pois2.funde.has(&"verwitterter_plan") and pois2.discovered_ids.has(&"ruin_0") and pois2.is_looted(&"ruin_0"), "T33: apply v2: '%s', Fortschritt %d" % [err, q2.progress])
	var d2 := Savegame.capture(w2["cfg"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"], pois2, q2)
	_expect(Savegame.to_text(d2) == text, "T33: Rundlauf v2 veraendert den Zustand")
	# Version 1 (vor T33): ohne poi/quest, wird migriert; Quest beginnt neu
	var v1 := d.duplicate(true)
	v1["version"] = 1
	v1.erase("poi")
	v1.erase("funde")
	v1.erase("quest")
	var m := Savegame.parse(Savegame.to_text(v1))
	_expect(m["ok"] and m["data"]["version"] == Savegame.SAVE_VERSION and m["data"]["segment"] == [0, 0] and m["data"]["poi"]["discovered"] == [] and m["data"]["funde"] == [] and m["data"]["quest"] == {}, "T33: Migration v1 -> v2: %s" % str(m["error"]))
	var w3 := _sg_world(1337)
	var q3 := QuestLog.new()
	q3.setup(Quests.find(&"tutorial"))
	var pois3 := Pois.new()
	pois3.setup(w3["f"], ru)
	_expect(Savegame.apply(m["data"], w3["pl"], w3["tod"], w3["inv"], w3["b"], w3["g"], pois3, q3) == "" and q3.step == 0 and q3.progress == 0 and pois3.funde.is_empty(), "T33: v1-Spielstand: Quest nicht frisch")
	# Kaputter Quest-Zustand im Spielstand: Spiel laedt, Quest bleibt frisch
	var bad := d.duplicate(true)
	bad["quest"] = {"id": "tutorial", "step": 42, "progress": 0, "done": false}
	var q5 := QuestLog.new()
	q5.setup(Quests.find(&"tutorial"))
	_expect(Savegame.apply(bad, w3["pl"], w3["tod"], w3["inv"], w3["b"], w3["g"], pois3, q5) == "" and q5.step == 0, "T33: kaputter Quest-Zustand")


## Sperrzonen: in den Zonen nichts, ausserhalb exakt wie ohne Zonen (Zufallsfolge unveraendert).
func _test_ruins_clear_vegetation() -> void:
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var r: Ruins = a["r"]
	var zones := r.avoid_zones()
	_expect(zones.size() == r.all_sites().size() and zones[0].y == Ruins.AVOID_R, "T33: Sperrzonen")
	var base := Vegetation.new()
	base.build(f)
	var cut := Vegetation.new()
	cut.avoid = zones
	cut.build(f)
	var inside := func(o: Vector3) -> bool:
		for z in zones:
			if (o.x - z.x) * (o.x - z.x) + (o.z - z.z) * (o.z - z.z) < z.y * z.y:
				return true
		return false
	var removed := {}
	for pair in [["Baeume", base.tree_xf, cut.tree_xf], ["Felsen", base.rock_xf, cut.rock_xf], ["Buesche", base.bush_xf, cut.bush_xf], ["Gras", base.grass_xf, cut.grass_xf]]:
		var want: Array[Transform3D] = []
		var cnt_in := 0
		for t: Transform3D in pair[1]:
			if inside.call(t.origin):
				cnt_in += 1
			else:
				want.append(t)
		var got: Array[Transform3D] = pair[2]
		if pair[0] == "Baeume" or pair[0] == "Gras":
			_expect(got == want, "T33: %s: Ergebnis mit Sperrzonen != Basis ohne die Zone (%d gegen %d)" % [pair[0], got.size(), want.size()])
		else:
			# Haufen mit Mittelpunkt in der Zone entfallen samt Satelliten; Buesche, die ein entfernter Baum verdraengt hatte, duerfen erscheinen.
			var in_base := 0
			for t: Transform3D in got:
				if want.has(t):
					in_base += 1
			_expect(absi(got.size() - want.size()) <= 6 and in_base >= int(got.size() * 0.98), "T33: %s: %d mit Zonen, %d erwartet, davon %d in der Basis" % [pair[0], got.size(), want.size(), in_base])
		for t: Transform3D in got:
			_expect(not inside.call(t.origin), "T33: %s in der Sperrzone" % pair[0])
		removed[pair[0]] = cnt_in
	# Naehgras: Zone bei der Ruine leer
	var c0 := Vector3(r.sites[0]["pos"].x, r.sites[0]["pos"].y, r.sites[0]["pos"].z)
	var gn := MultiMeshInstance3D.new()
	gn.multimesh = MultiMesh.new()
	gn.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	cut.grass_near = gn
	cut.update_near_grass(c0)
	var near_in := 0
	for t: Transform3D in cut.near_xf:
		if inside.call(t.origin):
			near_in += 1
	_expect(near_in == 0 and cut.near_xf.size() > 0, "T33: Naehgras in der Sperrzone (%d von %d) oder gar keins" % [near_in, cut.near_xf.size()])
	print("INFO Sperrzonen (", zones.size(), " x ", Ruins.AVOID_R, " m) entfernen: ", removed, ", Naehgras in Zone ", near_in)


# ---------------------------------------------------------------- T34 Blumen

func _flowers(seed_value: int, avoid: Array[Vector3] = []) -> Dictionary:
	var cfg := WorldConfig.new()
	cfg.world_seed = seed_value
	var f := _field_from(cfg)
	var fl := Flowers.new()
	fl.avoid = avoid
	fl.build(f)
	return {"f": f, "fl": fl}

func _test_flowers() -> void:
	var a := _flowers(1337)
	var f: HeightField = a["f"]
	var fl: Flowers = a["fl"]
	var b := _flowers(1337)
	_expect(fl.xf == (b["fl"] as Flowers).xf and fl.color_idx == (b["fl"] as Flowers).color_idx, "T34: Blumen nicht deterministisch")
	var other := _flowers(42)["fl"] as Flowers
	_expect(other.xf != fl.xf, "T34: anderer Seed, gleiche Blumen")
	_expect(fl.xf.size() >= 1500 and fl.xf.size() <= 20000, "T34: Blumenzahl %d ausserhalb 1500..20000" % fl.xf.size())
	_expect(fl.color_idx.size() == fl.xf.size(), "T34: Farbindizes passen nicht")
	# Standorte gegen Feuchte, Hoehe, Neigung, Wasser/Sand (unabhaengig von Flowers.site_ok nachgerechnet)
	var worst_above := 1e9
	var worst_moist := 1e9
	var max_h := -1e9
	var max_slope := 0.0
	var bad := 0
	for t in fl.xf:
		var x := t.origin.x
		var z := t.origin.z
		var h := f.plan_height_at(x, z)   # T560: die Standortregeln gelten fuer die Rechenhoehe, der Fuss steht auf dem gezeichneten Boden
		var above := h - f.water_surface_at(x, z)
		var m := f.moisture_at(x, z)
		var gx := f.plan_height_at(x + 1.5, z) - f.plan_height_at(x - 1.5, z)
		var gz := f.plan_height_at(x, z + 1.5) - f.plan_height_at(x, z - 1.5)
		var sl := Vector2(gx, gz).length() / 3.0
		worst_above = minf(worst_above, above)
		worst_moist = minf(worst_moist, m)
		max_h = maxf(max_h, h)
		max_slope = maxf(max_slope, sl)
		if above < Flowers.MIN_ABOVE_WATER - 0.001 or m < Flowers.MIN_MOISTURE - 0.001 or h > Flowers.MAX_H + 0.001 or sl > Flowers.MAX_SLOPE + 0.001:
			bad += 1
		_expect(absf(t.origin.y - (f.height_at(x, z) - 0.03)) < 0.001, "T34: Blume schwebt/steckt im Boden")
	_expect(bad == 0, "T34: %d Blumen ausserhalb der Standortregeln" % bad)
	# harte Zusagen aus dem Ticket: nicht im Wasser, nicht im Sand (Shader: bis ~4,4 m), nicht im Schnee (165 m)
	_expect(worst_above >= 4.5, "T34: Blume im Sandbereich (%.2f m ueber Wasser, Sand reicht bis ~4,4 m)" % worst_above)
	_expect(max_h < 110.0, "T34: Blume in der Alpin-Toenung/Schnee (%.1f m)" % max_h)
	# Dichte: Flecken, nicht zugepflastert
	var share := float(fl.xf.size()) / float(maxi(fl.eligible, 1))
	_expect(share >= 0.1 and share <= 0.5, "T34: Blumen auf %.0f %% der geeigneten Punkte (erwartet 10..50 %%)" % (share * 100.0))
	var cells := {}
	for t in fl.xf:
		var k := Vector2i(floori(t.origin.x / 10.0), floori(t.origin.z / 10.0))
		cells[k] = cells.get(k, 0) + 1
	var mx := 0
	for k in cells:
		mx = maxi(mx, cells[k])
	_expect(mx <= 50, "T34: %d Blumen in einer 10x10-m-Zelle (zugepflastert)" % mx)
	# Farben: alle vier benutzt, keine dominiert
	var counts := [0, 0, 0, 0]
	for c in fl.color_idx:
		counts[c] += 1
	for i in 4:
		_expect(counts[i] >= fl.xf.size() * 0.1 and counts[i] <= fl.xf.size() * 0.5, "T34: Farbe %d hat Anteil %.0f %%" % [i, 100.0 * counts[i] / float(fl.xf.size())])
	# Sperrzonen (Ruinen)
	var zone: Array[Vector3] = [Vector3(fl.xf[0].origin.x, 12.0, fl.xf[0].origin.z)]
	var z2 := _flowers(1337, zone)["fl"] as Flowers
	var in_zone := 0
	for t in z2.xf:
		if (t.origin.x - zone[0].x) * (t.origin.x - zone[0].x) + (t.origin.z - zone[0].z) * (t.origin.z - zone[0].z) < 144.0:
			in_zone += 1
	_expect(in_zone == 0 and z2.xf.size() < fl.xf.size() and z2.xf.size() > fl.xf.size() - 400, "T34: Sperrzone: %d in der Zone, %d statt %d" % [in_zone, z2.xf.size(), fl.xf.size()])
	# Aufbau: genau ein MultiMesh (ein Draw-Call), Farbe pro Instanz, Mesh mit Bluetenmaske
	var mmis := fl.find_children("*", "MultiMeshInstance3D", true, false)
	_expect(mmis.size() == 1, "T34: %d MultiMesh-Knoten (erwartet 1)" % mmis.size())
	var mm: MultiMesh = fl.mmi.multimesh
	_expect(mm.instance_count == fl.xf.size() and mm.use_custom_data and mm.mesh.get_surface_count() == 1, "T34: MultiMesh-Aufbau")
	# Instanzfarben lassen sich headless nicht zuruecklesen (Dummy-Renderer liefert 0); sie werden im Render-Check (tools/render.sh, t34) im Bild belegt.
	var arr := mm.mesh.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	var head := 0
	var stem := 0
	for c in cols:
		if c.a > 0.99:
			head += 1
		elif c.a < 0.01:
			stem += 1
	_expect(head == 6 and stem >= 10, "T34: Meshmaske: %d Bluetenrand-, %d Stiel-/Herzvertices" % [head, stem])
	_expect(fl.material.shader != null and fl.mmi.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and fl.mmi.visibility_range_end == 0.0, "T34: Material/Schatten/keine Sichtweite")
	# Baeume/Gras unveraendert: die Vegetation kennt keine Blumen
	var shares := []
	for i in 4:
		shares.append(snappedf(100.0 * counts[i] / float(fl.xf.size()), 0.1))
	print("INFO Blumen Seed 1337: ", fl.xf.size(), " (", snappedf(share * 100.0, 0.1), " % der ", fl.eligible, " geeigneten Punkte), Farbanteile % ", shares, ", max ", mx, " je 10x10 m, niedrigste Lage ", snappedf(worst_above, 0.01), " m ueber Wasser, hoechste ", snappedf(max_h, 0.1), " m, steilste ", snappedf(max_slope, 0.001), ", Seed 42: ", other.xf.size())


# ---------------------------------------------------------------- T38 Tuerblatt

## Wand -> Tuer-Rahmen -> Tuerblatt an einer Stelle; gibt die uid des Blattes (oder -1).
func _build_leaf_door(b: Builder, f: HeightField, x: float, z: float) -> int:
	var h := f.height_at(x, z)
	var wu := b.place(&"wall", Vector3(x, h, z), 0)
	if wu < 0:
		return -1
	var wp: Vector3 = b.piece_by_uid(wu)["pos"]
	var aim := wp + Vector3(0, 1.0, 0)
	if b.place(&"door", aim, 0) < 0:
		return -1
	return b.place(&"doorleaf", aim, 0)

func _walk_dir(player: PlayerController, dir: Vector2, steps: int) -> void:
	player.yaw = atan2(-dir.x, -dir.y)
	for k in steps:
		player.step(1.0 / 60.0, Vector2(0, 1), false, false)

func _test_doorleaf_input() -> void:
	await process_frame
	var r := Recipes.find(&"doorleaf")
	_expect(Recipes.valid(r) and Recipes.has_leaf(r) and Unlocks.check(r, {})["ok"] and not GameUi.is_locked(r), "T38: Rezept Tuerblatt ungueltig/gesperrt (Stufe 0 erwartet)")
	_expect(Recipes.list().map(func(x): return x["id"]).slice(0, 5) == [&"floor", &"wall", &"door", &"roof", &"doorleaf"], "T38: Reihenfolge/Hotbar-Platz 5")
	var f := _field(1337)
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var rig := _input_rig(f, ox, oz + 2.5)
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.player = player
	b.auto_animate = false
	b.active = false
	var inv := b.inventory
	# --- Platzieren: nur in einem Tuer-Rahmen, ersetzt ihn
	var h := f.height_at(ox, oz)
	var wu := b.place(&"wall", Vector3(ox, h, oz), 0)
	var wp: Vector3 = b.piece_by_uid(wu)["pos"]
	var aim := wp + Vector3(0, 1.0, 0)
	_expect(b.place(&"doorleaf", aim, 0) < 0 and b.message == "Tuerblatt braucht einen Tuer-Rahmen an der Stelle", "T38: Tuerblatt auf blanker Wand/ohne Rahmen: '%s'" % b.message)
	_expect(b.place(&"door", aim, 0) > 0, "T38: Rahmen nicht gesetzt")
	var n_before := b.pieces.size()
	var wood0 := inv.count(&"wood")
	var fiber0 := inv.count(&"fiber")
	var uid := b.place(&"doorleaf", aim, 0)
	_expect(uid > 0 and b.pieces.size() == n_before and b.piece_by_uid(uid)["id"] == &"doorleaf" and b.piece_by_uid(uid)["pos"] == wp and b.piece_by_uid(uid).get("open") == false, "T38: Tuerblatt ersetzt den Rahmen nicht (Module %d, vorher %d)" % [b.pieces.size(), n_before])
	_expect(inv.count(&"wood") == wood0 + 3 - 5 and inv.count(&"fiber") == fiber0 + 1 - 1, "T38: Kosten/Erstattung: Holz %d (erwartet %d), Faser %d" % [inv.count(&"wood"), wood0 - 2, inv.count(&"fiber")])
	_expect(b.place(&"doorleaf", aim, 0) < 0, "T38: zweites Tuerblatt in dasselbe Modul")
	_expect(not (b._nodes[uid].get_node("Leaf") as Node3D == null) and b.door_angle(uid) == 0.0, "T38: Blatt-Knoten/Anfangswinkel")
	var ghost := b._make_node(Recipes.find(&"doorleaf"), Color.GREEN, 0.45)
	_expect(ghost.get_node_or_null("Leaf") != null, "T38: Geist ohne Blatt")
	ghost.free()
	var P: Vector3 = wp
	# --- geschlossen blockiert wie eine Wand (echte Spielerschritte)
	player.place_at(P.x, P.z + 2.5)
	_walk_dir(player, Vector2(0, -1), 90)
	var stop_z := player.position.z
	_expect(stop_z >= P.z + 0.05 + Builder.BODY_RADIUS - 0.03 and absf(player.position.x - P.x) < 0.5, "T38: geschlossene Tuer laesst durch (z %.2f, Wandmitte %.2f)" % [stop_z, P.z])
	# --- E (echtes Taste-Event) oeffnet; Animation
	var notices := []
	b.notice.connect(func(t): notices.append(t))
	var toggled := []
	b.door_toggled.connect(func(u, o): toggled.append([u, o]))
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid)["open"] == true and toggled == [[uid, true]], "T38: E oeffnet nicht (offen %s)" % b.piece_by_uid(uid).get("open"))
	_expect(b.door_angle(uid) == 0.0, "T38: Blatt springt beim Oeffnen sofort (Winkel %.3f)" % b.door_angle(uid))
	var target := -PI * 0.5
	var prev := 0.0
	var max_step := 0.0
	var frames := 0
	var t := 0.0
	while b.door_angle(uid) > target + 1e-6 and frames < 100:
		b.advance_doors(1.0 / 60.0)
		t += 1.0 / 60.0
		frames += 1
		var a := b.door_angle(uid)
		max_step = maxf(max_step, absf(a - prev))
		_expect(a <= prev + 1e-9, "T38: Winkel nicht monoton")
		prev = a
		if frames == 6:
			_expect(absf(a - target * 0.5) < 0.12, "T38: nach 0,1 s nicht ungefaehr halb offen (%.3f)" % a)
	_expect(frames >= 11 and frames <= 14, "T38: Oeffnen dauert %d Bilder (%.2f s), erwartet ~0,2 s" % [frames, t])
	_expect(max_step <= PI * 0.5 / 0.2 / 60.0 + 0.001 and b.door_angle(uid) == target, "T38: Sprung im Winkel (max %.3f je Bild, Ziel erreicht %s)" % [max_step, b.door_angle(uid) == target])
	var pivot := b._leaves[uid]["pivot"] as Node3D
	_expect(is_equal_approx(pivot.rotation.y, target), "T38: sichtbarer Knoten dreht nicht mit")
	# --- offen: Mitte passierbar (Eingabeebene), Spieler steht an der Wand und laeuft hindurch
	player.place_at(P.x, P.z + 2.5)
	_walk_dir(player, Vector2(0, -1), 90)
	_expect(player.position.z < P.z - 1.0 and absf(player.position.x - P.x) < 0.5, "T38: offene Tuer blockiert (z %.2f, Mitte %.2f)" % [player.position.z, P.z])
	# E ausser Reichweite (Spieler jetzt ~5 m dahinter) tut nichts
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid)["open"] == true and toggled.size() == 1, "T38: E ausser Reichweite schaltet")
	# --- Zumachen im Durchgang wird abgelehnt
	b.advance_doors(0.5)   # T89: Sperrzeit nach dem Oeffnen (0,4 s) verstreichen lassen
	player.place_at(P.x, P.z)
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid)["open"] == true and notices.size() == 1 and "klemmt" in notices[0] and toggled.size() == 1, "T38: Zumachen im Durchgang nicht abgelehnt (Meldungen %s)" % str(notices))
	player.place_at(P.x, P.z + 1.2)
	b.advance_doors(0.5)
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid)["open"] == false and toggled.size() == 2, "T38: E schliesst nicht (nach Verlassen des Durchgangs)")
	for k in 15:
		b.advance_doors(1.0 / 60.0)
	_expect(b.door_angle(uid) == 0.0, "T38: Blatt nicht wieder geschlossen")
	# --- wieder blockiert
	player.place_at(P.x, P.z + 2.5)
	_walk_dir(player, Vector2(0, -1), 90)
	_expect(player.position.z >= P.z + 0.05 + Builder.BODY_RADIUS - 0.03, "T38: wieder geschlossene Tuer laesst durch (z %.2f)" % player.position.z)
	# --- UI offen: E schaltet nicht
	b.blocked = true
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid)["open"] == false and toggled.size() == 2, "T38: E schaltet bei offener UI")
	b.blocked = false

	# --- E gehoert der Tuer: Ernten daneben bleibt aus; weit weg von der Tuer erntet E weiterhin
	var veg := _vegetation(1337)
	var g := Gathering.new()
	root.add_child(g)
	g.setup(veg, inv)
	g.player = player
	g.builder = b   # E-Prioritaet fuer Tueren (unabhaengig von der Knotenreihenfolge)
	g.camera = player.camera
	b.gathering = g
	g.kinds.clear()
	g.positions.clear()
	g.indices.clear()
	g.regrow_at.clear()
	g._grid.clear()
	g._add(&"wood", Vector3(P.x + 1.0, P.y, P.z + 2.0), 0)
	var wood_now := inv.count(&"wood")
	player.place_at(P.x + 0.5, P.z + 1.5)
	player.camera.look_at(P + Vector3(0, 1.2, 0))   # T54-Nachtrag: E wirkt auf das Objekt unter dem Kreuz
	b.advance_doors(0.5)   # T89: Sperrzeit
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid)["open"] == true and inv.count(&"wood") == wood_now and g.is_ready(0), "T38: E neben der Tuer erntet statt zu schalten (Holz %d -> %d)" % [wood_now, inv.count(&"wood")])
	b.toggle_door(uid)   # wieder zu (API), fuer die Gegenprobe
	g.player = player
	player.place_at(P.x + 8.0, P.z + 8.0)   # weit von der Tuer
	var tree_y := f.height_at(P.x + 8.5, P.z + 8.5)
	g.positions[0] = Vector3(P.x + 8.5, tree_y, P.z + 8.5)
	player.camera.look_at(Vector3(P.x + 8.5, tree_y + 0.5, P.z + 8.5))   # Blick auf den Baum
	g._grid.clear()
	g._grid[Vector2i(floori((P.x + 8.5) / Gathering.GRID_CELL), floori((P.z + 8.5) / Gathering.GRID_CELL))] = PackedInt32Array([0])
	_press_key(KEY_E)
	_expect(inv.count(&"wood") == wood_now + 3 and not g.is_ready(0), "T38: E weit von der Tuer erntet nicht mehr (Gegenprobe) (Holz %d)" % inv.count(&"wood"))
	g.queue_free()

	# --- Zwei Tueren nebeneinander: unabhaengig
	var uid2 := _build_leaf_door(b, f, ox + 4.0, oz)
	_expect(uid2 > 0 and uid2 != uid, "T38: zweite Tuer nicht gesetzt")
	var P2: Vector3 = b.piece_by_uid(uid2)["pos"]
	_expect(absf(P2.x - P.x - 4.0) < 0.01 and absf(P2.z - P.z) < 0.01, "T38: Tueren nicht nebeneinander (%s / %s)" % [str(P), str(P2)])
	player.place_at(P.x, P.z + 1.5)
	player.camera.look_at(P + Vector3(0, 1.2, 0))
	b.piece_by_uid(uid)["open"] = false
	b.advance_doors(0.5)
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid)["open"] == true and b.piece_by_uid(uid2)["open"] == false, "T38: Schalten von Tuer A beruehrt Tuer B (%s/%s)" % [b.piece_by_uid(uid)["open"], b.piece_by_uid(uid2)["open"]])
	for k in 15:
		b.advance_doors(1.0 / 60.0)
	_expect(b.door_angle(uid) == target and b.door_angle(uid2) == 0.0, "T38: Winkel A %.2f / B %.2f" % [b.door_angle(uid), b.door_angle(uid2)])
	player.place_at(P.x, P.z + 2.5)
	_walk_dir(player, Vector2(0, -1), 90)
	var pass_a := player.position.z < P.z - 1.0
	player.place_at(P2.x, P2.z + 2.5)
	_walk_dir(player, Vector2(0, -1), 90)
	var stop_b := player.position.z
	_expect(pass_a and stop_b >= P2.z + 0.05 + Builder.BODY_RADIUS - 0.03, "T38: A offen/B zu: A passierbar %s, B stoppt bei z %.2f" % [pass_a, stop_b])
	player.place_at(P2.x, P2.z + 1.5)
	player.camera.look_at(P2 + Vector3(0, 1.2, 0))
	_press_key(KEY_E)
	_expect(b.piece_by_uid(uid2)["open"] == true and b.piece_by_uid(uid)["open"] == true, "T38: Schalten von Tuer B beruehrt Tuer A")
	# --- Abriss erstattet die Kosten des Tuerblatts
	var wood_before := inv.count(&"wood")
	var fiber_before := inv.count(&"fiber")
	_expect(b.remove(uid2) and inv.count(&"wood") == wood_before + 5 and inv.count(&"fiber") == fiber_before + 1 and b._leaves.has(uid2) == false, "T38: Abriss/Erstattung")
	player.queue_free()
	b.queue_free()

func _test_doorleaf_savegame() -> void:
	var w := _sg_world(1337)
	var b: Builder = w["b"]
	b.auto_animate = false
	for m in [&"wood", &"stone", &"fiber"]:
		(w["inv"] as Inventory).add(m, 50)
	var f: HeightField = w["f"]
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var ua := _build_leaf_door(b, f, ox, oz)
	var ub := _build_leaf_door(b, f, ox + 4.0, oz)
	_expect(ua > 0 and ub > 0, "T38: Spielstand-Test: Tueren nicht gesetzt")
	b.toggle_door(ua)   # A offen, B zu
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], b, w["g"])
	var opens := []
	var wall_has_open := false
	for p in d["builder"]["pieces"]:
		if p["id"] == "doorleaf":
			opens.append(p["open"])
		elif p.has("open"):
			wall_has_open = true
	_expect(opens == [true, false] and not wall_has_open, "T38: capture: open-Felder %s" % str(opens))
	var text := Savegame.to_text(d)
	var parsed := Savegame.parse(text)
	_expect(parsed["ok"], "T38: Spielstand nicht lesbar")
	var w2 := _sg_world(1337)
	var b2: Builder = w2["b"]
	b2.auto_animate = false
	_expect(Savegame.apply(parsed["data"], w2["pl"], w2["tod"], w2["inv"], b2, w2["g"]) == "", "T38: apply")
	var pa := b2.piece_by_uid(ua)
	var pb := b2.piece_by_uid(ub)
	_expect(pa["open"] == true and pb["open"] == false, "T38: Zustaende nach Laden: %s/%s" % [pa.get("open"), pb.get("open")])
	_expect(b2.door_angle(ua) == -PI * 0.5 and b2.door_angle(ub) == 0.0, "T38: Winkel nach Laden (ohne Animation): %.2f / %.2f" % [b2.door_angle(ua), b2.door_angle(ub)])
	_expect(Savegame.to_text(Savegame.capture(w2["cfg"], w2["pl"], w2["tod"], w2["inv"], b2, w2["g"])) == text, "T38: Rundlauf veraendert den Zustand")
	# Kollision nach dem Laden: offene Tuer A hat die Mitte frei, geschlossene B nicht
	var PA: Vector3 = pa["pos"]
	var PB: Vector3 = pb["pos"]
	var free_a := b2.push_out(Vector2(PA.x, PA.z), PA.y, 0.3, 1.5, 0.6).is_equal_approx(Vector2(PA.x, PA.z))
	var free_b := b2.push_out(Vector2(PB.x, PB.z), PB.y, 0.3, 1.5, 0.6).is_equal_approx(Vector2(PB.x, PB.z))
	_expect(free_a and not free_b, "T38: Kollision nach dem Laden: A-Mitte frei %s, B-Mitte frei %s" % [free_a, free_b])
	# aelterer Spielstand ohne "open": alles geschlossen
	var old: Dictionary = parsed["data"].duplicate(true)
	for p in old["builder"]["pieces"]:
		p.erase("open")
	var w3 := _sg_world(1337)
	var b3: Builder = w3["b"]
	_expect(Savegame.apply(old, w3["pl"], w3["tod"], w3["inv"], b3, w3["g"]) == "" and b3.piece_by_uid(ua)["open"] == false and b3.piece_by_uid(ub)["open"] == false, "T38: Spielstand ohne open-Feld nicht geschlossen")


# ---------------------------------------------------------------- T39 Knoten in der Ferne

## Zwei Teile. (1) Engine-Eigenschaft statt Pixel: ohne visibility_range wird jede Instanz gezeichnet, solange der Knoten im Sichtkegel
## liegt. (2) Die alten Sichtweiten haetten Instanzen tatsaechlich abgeschnitten: es gibt Instanzen, die weiter von der Mitte der Instanz-
## Huelle liegen als die alte Sichtweite (aus den eigenen Instanzlisten gerechnet: der Dummy-Renderer liefert headless keine AABB/Transforms).
## Die echte Sichtbarkeit belegt der Render (tools/render.sh, t39) ueber die Draw-Call-Zaehler der Engine.
func _test_far_nodes_visible() -> void:
	var cfg := WorldConfig.new()
	var f := _field_from(cfg)
	var veg := Vegetation.new()
	veg.build(f)
	var groups := {
		"Felsen": [veg.variant_nodes[&"stone"], veg.rock_xf, 400.0],
		"Buesche": [veg.variant_nodes[&"fiber"], veg.bush_xf, 300.0],
		"Baeume": [veg.variant_nodes[&"wood"], veg.tree_xf, 0.0],
		"Fern-Gras": [[veg.grass], veg.grass_xf, 160.0],
	}
	var far := {}
	for name in groups:
		var nodes: Array = groups[name][0]
		var xf: Array = groups[name][1]
		var old_range: float = groups[name][2]
		var total := 0
		for n: MultiMeshInstance3D in nodes:
			_expect(n.visibility_range_end == 0.0 and n.visibility_range_begin == 0.0, "T39: %s (%s) hat Sichtweite %.0f/%.0f" % [name, n.name, n.visibility_range_begin, n.visibility_range_end])
			# T302: Arten, die auf dieser Insel nicht vorkommen, haben leere (und unsichtbare) Knoten
			_expect((n.multimesh.instance_count > 0 and n.visible) or (name == "Baeume" and n.multimesh.instance_count == 0 and not n.visible), "T39: %s (%s) leer/unsichtbar" % [name, n.name])
			total += n.multimesh.instance_count
		_expect(total == xf.size(), "T39: %s: %d Instanzen in den Knoten, %d in der Liste" % [name, total, xf.size()])
		# Mitte der Instanzhuelle (x/z) und weiteste Instanz davon
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		for t: Transform3D in xf:
			lo = Vector2(minf(lo.x, t.origin.x), minf(lo.y, t.origin.z))
			hi = Vector2(maxf(hi.x, t.origin.x), maxf(hi.y, t.origin.z))
		var c := (lo + hi) * 0.5
		var worst := 0.0
		for t: Transform3D in xf:
			worst = maxf(worst, Vector2(t.origin.x - c.x, t.origin.z - c.y).length())
		far[name] = snappedf(worst, 1.0)
		if old_range > 0.0:
			_expect(worst > old_range, "T39: %s: weiteste Instanz nur %.0f m von der Huellenmitte (alte Sichtweite %.0f): Test aussagelos" % [name, worst, old_range])
	_expect(veg.grass_near.visibility_range_end == 70.0, "T39: Nah-Gras behaelt seine Sichtweite (Ring um den Spieler)")
	# Schatten bleiben wie bisher aus (Kosten): Felsen, Buesche, Fern-Gras aus; Baeume werfen Schatten
	for n: MultiMeshInstance3D in veg.variant_nodes[&"stone"] + veg.variant_nodes[&"fiber"] + [veg.grass]:
		_expect(n.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "T39: %s wirft Schatten (Kosten)" % n.name)
	for n: MultiMeshInstance3D in veg.variant_nodes[&"wood"]:
		_expect(n.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "T39: Baeume ohne Schatten")
	print("INFO T39 weiteste Instanz von der AABB-Mitte (m): ", far, " (alte Sichtweiten: Felsen 400, Buesche 300, Fern-Gras 160)")


# ---------------------------------------------------------------- T35 Werkbank und Freischaltung

func _test_unlocks_logic() -> void:
	var start := {"unlock": {"art": &"start"}}
	var bench := {"unlock": {"art": &"werkbank"}}
	var bp := {"id": &"workbench", "pos": Vector3(10, 5, 10)}
	var ctx := {"pos": Vector3(10, 5, 10), "pieces": [bp]}
	_expect(Unlocks.check(start, {})["ok"] and Unlocks.check({"unlock": {}}, {})["ok"] and Unlocks.check({}, {})["ok"], "T35: start/leer/fehlend nicht frei")
	_expect(Unlocks.check(bench, {})["ok"] == false and Unlocks.check(bench, {})["reason"] == "Werkbank noetig", "T35: Werkbank-Rezept ohne Kontext")
	_expect(Unlocks.check(bench, {"pos": Vector3.ZERO, "pieces": []})["reason"] == "Werkbank noetig", "T35: ohne Werkbank")
	_expect(Unlocks.WORKBENCH_R == 8.0, "T35: Radius %f" % Unlocks.WORKBENCH_R)
	# Radius: 0, 7,9 ok; 8,1 und 12 gesperrt (waagerecht)
	for d in [0.0, 7.9, 8.0]:
		_expect(Unlocks.check(bench, {"pos": Vector3(10 + d, 5, 10), "pieces": [bp]})["ok"], "T35: %.1f m von der Werkbank gesperrt" % d)
	for d in [8.1, 12.0, 50.0]:
		_expect(not Unlocks.check(bench, {"pos": Vector3(10 + d, 5, 10), "pieces": [bp]})["ok"], "T35: %.1f m von der Werkbank frei" % d)
	_expect(Unlocks.check(bench, {"pos": Vector3(10, 8.0, 10), "pieces": [bp]})["ok"] and not Unlocks.check(bench, {"pos": Vector3(10, 10.5, 10), "pieces": [bp]})["ok"], "T35: Hoehenunterschied (Etagen) nicht beachtet")
	# nur eine Werkbank zaehlt, keine andere Bauart; mehrere: die naechste genuegt
	_expect(not Unlocks.check(bench, {"pos": Vector3(10, 5, 10), "pieces": [{"id": &"wall", "pos": Vector3(10, 5, 10)}]})["ok"], "T35: Wand zaehlt als Werkbank")
	_expect(Unlocks.check(bench, {"pos": Vector3(10, 5, 10), "pieces": [{"id": &"workbench", "pos": Vector3(100, 5, 100)}, bp]})["ok"], "T35: zweite, naehere Werkbank zaehlt nicht")
	# Fundstueck-Art (T36 wertet sie im Spiel aus): ohne `funde` im Kontext gesperrt, mit ID frei
	var fund := {"unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}}
	_expect(Unlocks.check(fund, ctx)["reason"] == "Fundstueck fehlt: Verwitterter Plan" and Unlocks.check({"unlock": {"art": &"fundstueck", "id": &"unbekannt"}}, ctx)["reason"] == "Fundstueck fehlt" and Unlocks.check(fund, {"funde": {&"verwitterter_plan": true}})["ok"] and not Unlocks.check(fund, {"funde": {&"anderes": true}})["ok"], "T35: Fundstueck-Art")
	# unbekannte Bedingungen: gesperrt, Grund = Text
	var odd := {"unlock": {"tech": "saegewerk"}}
	_expect(not Unlocks.check(odd, ctx)["ok"] and Unlocks.check(odd, ctx)["reason"] == "tech saegewerk", "T35: unbekannte Art")
	_expect(not Unlocks.check({"unlock": "kaputt"}, ctx)["ok"], "T35: unlock kein Dictionary")
	# Daten: alle fuenf alten Rezepte und die Werkbank sind Stufe 0, die vier neuen Stufe 1
	for id in [&"floor", &"wall", &"door", &"roof", &"doorleaf", &"workbench"]:
		_expect(Recipes.find(id)["unlock"]["art"] == &"start" and Unlocks.check(Recipes.find(id), {})["ok"], "T35: %s nicht Stufe 0" % id)
	for id in [&"stonefloor", &"stonewall", &"ladder", &"torch"]:
		_expect(Recipes.valid(Recipes.find(id)) and Recipes.find(id)["unlock"]["art"] == &"werkbank", "T35: %s nicht Stufe 1" % id)
	_expect(Recipes.find(&"workbench")["cost"] == {&"wood": 4, &"stone": 4}, "T35: Werkbank kostet %s" % str(Recipes.find(&"workbench")["cost"]))
	_expect(Recipes.valid(Recipes.find(&"workbench")) and Recipes.find(&"workbench")["place"] == &"free", "T35: Werkbank ungueltig")

func _test_workbench_input() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	var f := _field(1337)
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var rig := _input_rig(f, ox, oz + 6.0)
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.player = player
	b.auto_animate = false
	b.active = false
	var inv := b.inventory
	inv.items.clear()
	var h := f.height_at(ox, oz)
	# --- ohne Werkbank: alle vier Stufe-1-Rezepte gesperrt (Meldung mit Grund), Stufe 0 frei
	inv.add(&"wood", 30)
	inv.add(&"stone", 30)
	inv.add(&"fiber", 30)
	for id in [&"stonefloor", &"stonewall", &"ladder", &"torch"]:
		_expect(b.place(id, Vector3(ox + 6.0, h, oz + 4.0), 0) < 0 and b.message == "Werkbank noetig", "T35: %s ohne Werkbank: '%s'" % [id, b.message])
	_expect(inv.count(&"wood") == 30 and inv.count(&"stone") == 30, "T35: Fehlversuch zieht Material ab")
	# --- Werkbank ist immer baubar und kostet genau 4 Holz + 4 Stein
	inv.items = {&"wood": 4, &"stone": 4}
	var ub := b.place(&"workbench", Vector3(ox + 0.3, h, oz + 0.2), 0)
	_expect(ub > 0 and inv.count(&"wood") == 0 and inv.count(&"stone") == 0, "T35: Werkbank (4 Holz + 4 Stein) nicht baubar/Kosten falsch: uid %d, Holz %d, Stein %d (%s)" % [ub, inv.count(&"wood"), inv.count(&"stone"), b.message])
	inv.items = {&"wood": 3, &"stone": 4}
	_expect(b.place(&"workbench", Vector3(ox + 20.0, h, oz), 0) < 0 and b.message == "Fehlt: Holz 1", "T35: Werkbank mit zu wenig Holz: '%s'" % b.message)
	inv.items = {&"wood": 40, &"stone": 40, &"fiber": 40}
	var bpiece := b.piece_by_uid(ub)
	var B: Vector3 = bpiece["pos"]
	_expect(absf(fmod(B.x, 0.5)) < 1e-4 and absf(fmod(B.z, 0.5)) < 1e-4 and absf(B.y - f.height_at(B.x, B.z)) < 0.01, "T35: Werkbank nicht auf dem 0,5-m-Raster/Boden: %s" % str(B))
	# T216: Die Leiter ist jetzt Geschosshoehe (3,25 m = Boden 0,25 + Wand 3,0 + Decke 0,25),
	# damit man oben auf den Boden steigen kann; vorher 3,025 m (reichte nicht bis zur Kante).
	_expect(absf(Recipes.height(Recipes.find(&"workbench")) - 0.91) < 0.01 and absf(Recipes.height(Recipes.find(&"ladder")) - 3.25) < 0.05, "T35: Hoehen")
	# --- mit Spieler im Radius: alle vier baubar (Kosten), ausserhalb gesperrt
	var costs := {&"stonefloor": {&"stone": 4}, &"stonewall": {&"stone": 4}, &"ladder": {&"wood": 2}, &"torch": {&"wood": 1, &"fiber": 1}}
	var aims := {&"stonefloor": Vector3(B.x + 6.0, h, B.z - 6.0), &"stonewall": Vector3(B.x - 6.0, h, B.z + 4.0), &"ladder": Vector3(B.x + 2.5, h, B.z + 2.5), &"torch": Vector3(B.x - 2.5, h, B.z - 2.0)}
	player.position = Vector3(B.x + 5.0, B.y, B.z + 3.0)
	var placed := {}
	for id in costs:
		var before := inv.items.duplicate()
		var uid := b.place(id, aims[id], 0)
		_expect(uid > 0, "T35: %s mit Werkbank in 5,8 m nicht baubar: '%s'" % [id, b.message])
		placed[id] = uid
		for m in costs[id]:
			_expect(inv.count(m) == before.get(m, 0) - costs[id][m], "T35: %s Kosten %s: %d -> %d" % [id, m, before.get(m, 0), inv.count(m)])
	# Radius 7,9 / 8,1 / 12 m um die Werkbank (Spielerposition)
	var probe := {"x": Vector3(B.x + 7.9, B.y, B.z), "y": Vector3(B.x + 8.1, B.y, B.z), "z": Vector3(B.x + 12.0, B.y, B.z)}
	player.position = probe["x"]
	_expect(b.place(&"torch", Vector3(B.x + 9.0, h, B.z + 5.0), 0) > 0, "T35: 7,9 m von der Werkbank: gesperrt (%s)" % b.message)
	player.position = probe["y"]
	_expect(b.place(&"torch", Vector3(B.x + 10.0, h, B.z + 5.0), 0) < 0 and b.message == "Werkbank noetig", "T35: 8,1 m von der Werkbank: frei (%s)" % b.message)
	player.position = probe["z"]
	_expect(b.place(&"torch", Vector3(B.x + 11.0, h, B.z + 5.0), 0) < 0 and b.message == "Werkbank noetig", "T35: 12 m von der Werkbank: frei (%s)" % b.message)
	# --- Fackel: Licht im gesetzten Modul, nicht im Geist; Flamme leuchtet
	var tn: Node3D = b._nodes[placed[&"torch"]]
	var lights := tn.find_children("*", "OmniLight3D", false, false)
	_expect(lights.size() == 1 and absf((lights[0] as OmniLight3D).light_energy - 1.4) < 0.01 and (lights[0] as OmniLight3D).omni_range == 9.0, "T35: Fackellicht fehlt/falsch (%d)" % lights.size())
	var glow := false
	for c in tn.get_children():
		if c is MeshInstance3D and ((c as MeshInstance3D).material_override as StandardMaterial3D).emission_enabled:
			glow = true
	_expect(glow, "T35: Flamme leuchtet nicht")
	var ghost := b._make_node(Recipes.find(&"torch"), Color.GREEN, 0.45)
	_expect(ghost.find_children("*", "OmniLight3D", false, false).is_empty(), "T35: Geist leuchtet")
	ghost.free()
	# --- Belegung: Freies belegt Raum
	player.position = Vector3(B.x + 3.0, B.y, B.z + 3.0)
	_expect(b.place(&"ladder", B, 0) < 0 and b.message == "Platz belegt", "T35: Leiter in die Werkbank: '%s'" % b.message)
	_expect(b.place(&"workbench", B + Vector3(0.5, 0, 0), 0) < 0 and b.message == "Platz belegt", "T35: Werkbank in die Werkbank: '%s'" % b.message)
	# Boden ueber der Werkbank: Ergebnis folgt der Geometrie (Boden unter dem Fuss der Werkbank ueberschneidet sie nicht)
	var fsnap := b.snap(&"floor", Vector3(B.x, h, B.z), 0)
	var overlaps := false   # gegen alle bisher gesetzten Module (nicht nur die Werkbank): freie Module belegen ihren Raum
	for pc in b.pieces:
		overlaps = overlaps or Builder._boxes_overlap(Recipes.find(&"floor"), fsnap["pos"], fsnap["rot"], Recipes.find(pc["id"]), pc["pos"], pc["rot"])
	var floor_try := b.place(&"floor", Vector3(B.x, h, B.z), 0)
	_expect((floor_try < 0) == overlaps, "T35: Boden ueber der Werkbank: Ueberschneidung %s, gesetzt %s (%s)" % [overlaps, floor_try >= 0, b.message])
	if floor_try > 0:
		b.remove(floor_try)
	# Geometrie deterministisch: Boden und Werkbank auf gleicher Hoehe ueberschneiden sich, Werkbank AUF dem Boden nicht
	var fr := Recipes.find(&"floor")
	var wr := Recipes.find(&"workbench")
	_expect(Builder._boxes_overlap(fr, Vector3.ZERO, 0, wr, Vector3.ZERO, 0) and Builder._boxes_overlap(fr, Vector3.ZERO, 0, wr, Vector3(0, 0.2, 0), 0) and not Builder._boxes_overlap(fr, Vector3.ZERO, 0, wr, Vector3(0, 0.25, 0), 0) and not Builder._boxes_overlap(fr, Vector3.ZERO, 0, wr, Vector3(3.0, 0, 0), 0), "T35: Box-Ueberschneidung (Werkbank/Boden) falsch")
	# Drehung: Werkbank um 90 Grad (Box tauscht Breite/Tiefe)
	b.remove(placed[&"ladder"])
	var ur := b.place(&"workbench", Vector3(B.x - 4.0, h, B.z - 6.0), 1)
	_expect(ur > 0 and b.piece_by_uid(ur)["rot"] == 1, "T35: gedrehte Werkbank (%s)" % b.message)
	var wb_rot: Array = Builder._world_boxes(Recipes.find(&"workbench"), Vector3.ZERO, 1)[0]
	_expect(absf(wb_rot[1].x - wb_rot[0].x - 0.8) < 0.001 and absf(wb_rot[1].z - wb_rot[0].z - 1.6) < 0.001, "T35: gedrehte Box-Abmessung")
	# Werkbank auf einem Holzboden: Fusspunkt = Oberkante des Bodens
	var ufl := b.place(&"floor", Vector3(B.x - 12.0, h, B.z + 12.0), 0)
	var flp: Vector3 = b.piece_by_uid(ufl)["pos"]
	var on := b.place(&"workbench", Vector3(flp.x, flp.y + 0.25, flp.z + 0.5), 0)
	var want_y := maxf(flp.y + 0.25, f.height_at(b.piece_by_uid(on)["pos"].x, b.piece_by_uid(on)["pos"].z)) if on > 0 else NAN
	_expect(on > 0 and absf(b.piece_by_uid(on)["pos"].y - want_y) < 0.01 and b.piece_by_uid(on)["pos"].y >= flp.y + 0.25 - 0.01, "T35: Werkbank auf dem Boden: %s, Bodenoberkante %.2f (%s)" % [str(b.piece_by_uid(on).get("pos")), flp.y + 0.25, b.message])
	# --- Tuer in einer Steinwand
	player.position = Vector3(B.x - 6.0, B.y, B.z + 3.0)
	var swp: Vector3 = b.piece_by_uid(placed[&"stonewall"])["pos"]
	_expect(b.place(&"door", swp + Vector3(0, 1.0, 0), 0) > 0 and b.pieces.any(func(p): return p["id"] == &"door") and not b.pieces.any(func(p): return p["id"] == &"stonewall"), "T35: Tuer ersetzt die Steinwand nicht (%s)" % b.message)
	# --- Kollision: Werkbank blockiert den Spieler (echte Schritte, von Sueden)
	var Bn: Vector3 = b.piece_by_uid(ub)["pos"]
	player.place_at(Bn.x, Bn.z + 3.0)
	_walk_dir(player, Vector2(0, -1), 90)
	_expect(player.position.z >= Bn.z + 0.4 + Builder.BODY_RADIUS - 0.04, "T35: Spieler laeuft durch die Werkbank (z %.2f, Werkbankmitte %.2f)" % [player.position.z, Bn.z])
	# --- Abriss erstattet
	var torch_before := inv.items.duplicate()
	_expect(b.remove(placed[&"torch"]) and inv.count(&"wood") == torch_before[&"wood"] + 1 and inv.count(&"fiber") == torch_before[&"fiber"] + 1, "T35: Fackel-Abriss erstattet nicht")
	# --- ohne Spieler (API): Bezugspunkt = Zielpunkt
	b.player = null
	_expect(b.place(&"stonefloor", Vector3(B.x + 2.0, h, B.z + 12.0), 0) < 0 and b.message == "Werkbank noetig", "T35: API ohne Spieler: Zielpunkt in 12 m frei (%s)" % b.message)
	_expect(b.place(&"stonefloor", Vector3(B.x + 30.0, h, B.z + 30.0), 0) < 0 and b.message == "Werkbank noetig", "T35: API ohne Spieler: Zielpunkt 40 m weit frei (%s)" % b.message)
	_expect(b.place(&"stonewall", Vector3(B.x + 6.0, h, B.z + 4.0), 0) > 0, "T35: API ohne Spieler: Zielpunkt in 7 m gesperrt (%s)" % b.message)
	b.player = player

	# --- Panel auf Eingabeebene: Grund sichtbar, Klick gesperrt/frei folgt der Spielerposition
	var ui := GameUi.new()
	root.add_child(ui)
	ui.setup(inv, b, player, null)
	ui.mouse_captured = true
	player.position = Vector3(B.x + 20.0, B.y, B.z + 20.0)   # weit weg
	b.select(&"floor")
	await _settle()
	_press_key(KEY_TAB)
	await _settle()
	var row: Button = ui._row_buttons[&"stonefloor"]
	_expect("Gesperrt: Werkbank noetig" in _label_texts(row), "T35: Panelreihe Steinboden ohne Grund: %s" % str(_label_texts(row)))
	for pid in [&"stonewall", &"ladder", &"torch"]:
		_expect("Gesperrt: Werkbank noetig" in _label_texts(ui._row_buttons[pid]), "T35: Panelreihe %s ohne Grund" % pid)
	_expect("Baubar" in _label_texts(ui._row_buttons[&"workbench"]) and "Baubar" in _label_texts(ui._row_buttons[&"floor"]), "T35: Stufe-0-Reihen nicht baubar")
	_expect("gesperrt" in _label_texts(ui._slot_buttons[6]) and "Steinboden" in _label_texts(ui._slot_buttons[6]), "T35: Hotbar-Platz 7 nicht gesperrt: %s" % str(_label_texts(ui._slot_buttons[6])))
	var sel := b.selected
	ui._scroll.ensure_control_visible(row)   # 10 Rezepte: Reihe 7 liegt ausserhalb des Scrollbereichs
	await _settle(2)
	_click_at(row.get_global_rect().get_center())
	await _settle(2)
	_expect(b.selected == sel and ui.panel_open and ui._status.text.contains("Werkbank noetig"), "T35: Klick auf gesperrte Reihe waehlt (gewaehlt %s, Status '%s')" % [b.selected, ui._status.text])
	# Spieler tritt in den Radius, waehrend das Panel offen ist: Reihe wird frei (Signatur folgt der Position)
	player.position = Vector3(B.x, B.y, B.z - 4.0)   # entlang der flachen Richtung (Hoehenunterschied < 4 m)
	await _settle(3)
	row = ui._row_buttons[&"stonefloor"]
	_expect("Baubar" in _label_texts(row) and not ("Gesperrt: Werkbank noetig" in _label_texts(row)), "T35: Reihe wird in Werkbank-Naehe nicht frei: %s" % str(_label_texts(row)))
	ui._scroll.ensure_control_visible(row)
	await _settle(2)
	_click_at(row.get_global_rect().get_center())
	await _settle(2)
	_expect(b.selected == &"stonefloor" and b.active and not ui.panel_open, "T35: Klick auf freie Reihe: gewaehlt %s, Bau %s, offen %s" % [b.selected, b.active, ui.panel_open])
	# Zifferntaste 7 (Steinboden) in der Naehe waehlt, weit weg nicht
	b.toggle_build()
	b.select(&"floor")
	_press_key(KEY_7)
	_expect(b.selected == &"stonefloor", "T35: Ziffer 7 in Werkbank-Naehe waehlt nicht")
	b.toggle_build()
	b.select(&"floor")
	player.position = Vector3(B.x + 30.0, B.y, B.z + 30.0)
	await _settle(3)
	_press_key(KEY_7)
	_expect(b.selected == &"floor" and not b.active and ui._status.text.contains("Werkbank"), "T35: Ziffer 7 weit weg waehlt (gewaehlt %s)" % b.selected)
	ui.queue_free()
	player.queue_free()
	b.queue_free()

func _test_workbench_savegame() -> void:
	var w := _sg_world(1337)
	var b: Builder = w["b"]
	b.auto_animate = false
	(w["inv"] as Inventory).items = {&"wood": 50, &"stone": 50, &"fiber": 50}
	var f: HeightField = w["f"]
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var ub := b.place(&"workbench", Vector3(ox, h, oz), 0)
	var ut := b.place(&"torch", Vector3(ox + 3.0, h, oz), 0)   # ohne Spieler: Bezugspunkt = Zielpunkt, 3 m von der Werkbank
	var us := b.place(&"stonefloor", Vector3(ox + 4.0, h, oz + 4.0), 0)
	_expect(ub > 0 and ut > 0 and us > 0, "T35: Spielstand-Test: Module nicht gesetzt (%s)" % b.message)
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], b, w["g"])
	var ids := []
	for p in d["builder"]["pieces"]:
		ids.append(p["id"])
	_expect(ids == ["workbench", "torch", "stonefloor"], "T35: gespeicherte Module %s" % str(ids))
	var text := Savegame.to_text(d)
	var parsed := Savegame.parse(text)
	var w2 := _sg_world(1337)
	var b2: Builder = w2["b"]
	_expect(parsed["ok"] and Savegame.apply(parsed["data"], w2["pl"], w2["tod"], w2["inv"], b2, w2["g"]) == "", "T35: Spielstand laden")
	_expect(b2.pieces.size() == 3 and b2.piece_by_uid(ub)["id"] == &"workbench" and b2.piece_by_uid(ub)["pos"] == b.piece_by_uid(ub)["pos"], "T35: Module nach dem Laden")
	_expect((b2._nodes[ut] as Node3D).find_children("*", "OmniLight3D", false, false).size() == 1, "T35: Fackellicht nach dem Laden fehlt")
	_expect(Savegame.to_text(Savegame.capture(w2["cfg"], w2["pl"], w2["tod"], w2["inv"], b2, w2["g"])) == text, "T35: Rundlauf veraendert den Zustand")
	# Werkbank bleibt nach dem Laden wirksam (Unlocks liest die Module)
	_expect(Unlocks.check(Recipes.find(&"stonewall"), {"pos": Vector3(ox + 4.0, h, oz), "pieces": b2.pieces})["ok"], "T35: Werkbank nach dem Laden ohne Wirkung")


# ---------------------------------------------------------------- T36 Fundstuecke und ihre Stufe

const _PLAN := &"verwitterter_plan"
const _KISTE := &"alte_werkzeugkiste"

func _test_fundstufe_logic() -> void:
	# Daten: zwei Rezepte je Fundstueck
	var by_fund := {_PLAN: [], _KISTE: [], &"zimmermannsplan": [], &"verwitterte_karte": [], &"steinmetzplan": [], &"brunnenbauerplan": []}   # T190
	for r in Recipes.list():
		var u: Dictionary = r["unlock"]
		if u.get("art") == &"fundstueck":
			(by_fund[u["id"]] as Array).append(r["id"])
			_expect(Recipes.valid(r), "T36: Rezept %s ungueltig" % r["id"])
	_expect(by_fund[_PLAN] == [&"towerwall", &"slateroof", &"slateridge", &"stonepost", &"crenel", &"archwindow", &"stonestep", &"glider"] and by_fund[_KISTE] == [&"timberwall", &"slantwall"] and by_fund[&"zimmermannsplan"] == [&"stairs", &"resintorch", &"honeycandle", &"herbbed", &"bed", &"chest", &"fireplace", &"waystone"] and by_fund[&"verwitterte_karte"] == [&"boat", &"icelamp"] and by_fund[&"steinmetzplan"] == [&"stonestair", &"stonearch", &"stonebridge"] and by_fund[&"brunnenbauerplan"] == [&"well", &"jetty", &"cistern"], "T36: Zuordnung %s" % str(by_fund))
	_expect(Recipes.find(&"towerwall")["name"] == "Steinturm-Wand" and Recipes.find(&"slateroof")["name"] == "Schieferdach" and Recipes.find(&"timberwall")["name"] == "Fachwerkwand" and Recipes.find(&"slantwall")["name"] == "Schraege Wand", "T36: Namen")
	_expect(Recipes.height(Recipes.find(&"towerwall")) == 5.0 and Recipes.find(&"slantwall")["shape"] == &"slope" and Recipes.find(&"slantwall")["place"] == &"wall" and Recipes.find(&"slateroof")["place"] == &"floor", "T36: Geometrie-Daten")
	var tw := Recipes.find(&"timberwall")
	var colored := 0
	for bx: Dictionary in tw["boxes"]:
		if bx.has("color"):
			colored += 1
	_expect(tw["boxes"].size() >= 5 and colored == 1, "T36: Fachwerk-Boxen (%d, davon eigene Farbe %d)" % [tw["boxes"].size(), colored])
	# Auswertung: vor dem Fund gesperrt (Grund nennt das Fundstueck), danach frei; unabhaengig vom Ort
	var far := Vector3(1e6, 0, -1e6)
	var none := {"pos": far, "pieces": [], "funde": {}}
	for id in [&"towerwall", &"slateroof"]:
		_expect(Unlocks.check(Recipes.find(id), none)["reason"] == "Fundstueck fehlt: Verwitterter Plan", "T36: %s ohne Fund: '%s'" % [id, Unlocks.check(Recipes.find(id), none)["reason"]])
	for id in [&"timberwall", &"slantwall"]:
		_expect(Unlocks.check(Recipes.find(id), none)["reason"] == "Fundstueck fehlt: Alte Werkzeugkiste", "T36: %s ohne Fund" % id)
	var plan := {"pos": far, "pieces": [], "funde": {_PLAN: true}}
	_expect(Unlocks.check(Recipes.find(&"towerwall"), plan)["ok"] and Unlocks.check(Recipes.find(&"slateroof"), plan)["ok"] and not Unlocks.check(Recipes.find(&"timberwall"), plan)["ok"] and not Unlocks.check(Recipes.find(&"slantwall"), plan)["ok"], "T36: nur der Plan: falsche Freischaltung")
	var both := {"pos": Vector3.ZERO, "pieces": [], "funde": {_PLAN: true, _KISTE: true}}
	for id in [&"towerwall", &"slateroof", &"timberwall", &"slantwall"]:
		_expect(Unlocks.check(Recipes.find(id), both)["ok"], "T36: %s mit beiden Fundstuecken gesperrt" % id)
	# Stufe 2/3 haengen NICHT an der Werkbank
	_expect(Unlocks.check(Recipes.find(&"towerwall"), plan)["ok"] and not Unlocks.workbench_near(plan), "T36: Fundstueck-Rezept haengt an der Werkbank")

func _test_fundstufe_input() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var ru: Ruins = a["r"]
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var rig := _input_rig(f, ox, oz + 4.0)
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.player = player
	b.auto_animate = false
	b.active = false
	var inv := b.inventory
	inv.items = {&"wood": 40, &"stone": 40, &"fiber": 40}
	var pois := Pois.new()
	root.add_child(pois)
	pois.setup(f, ru)
	pois.player = player
	b.funde = pois.funde
	var looted := []
	pois.looted.connect(func(id, fund, pos): looted.append(fund))
	var ui := GameUi.new()
	root.add_child(ui)
	ui.setup(inv, b, player, null)
	ui.pois = pois
	ui.mouse_captured = true
	await _settle()
	var S0: Dictionary = ru.sites[0]
	var S1: Dictionary = ru.sites[1]
	# --- Builder: vor dem Fund gesperrt, mit Meldung und ohne Abzug
	var names := {&"towerwall": "Verwitterter Plan", &"slateroof": "Verwitterter Plan", &"timberwall": "Alte Werkzeugkiste", &"slantwall": "Alte Werkzeugkiste"}
	var before := inv.items.duplicate()
	player.position = Vector3(ox, h, oz + 4.0)
	for id in names:
		_expect(b.place(id, Vector3(ox + 6.0, h, oz), 0) < 0 and b.message == "Fundstueck fehlt: " + names[id], "T36: %s vor dem Fund: '%s'" % [id, b.message])
	_expect(inv.items == before, "T36: Fehlversuch zieht Material ab")
	# --- Panel (Eingabeebene): Grund sichtbar, Klick waehlt nicht
	_press_key(KEY_TAB)
	await _settle()
	# T195: Zeilen ohne gefundenen Plan erscheinen gar nicht (statt gesperrt mit Grund)
	_expect(not ui._row_buttons.has(&"towerwall") and not ui._row_buttons.has(&"timberwall") and ui.panel_open, "T36/T195: Plan-Zeilen vor dem Fund im Panel: %s" % str(ui._row_buttons.keys()))
	var row: Button
	# --- bei offenem Panel nimmt E nichts mit (Pois.blocked folgt der UI)
	player.global_position = S0["relic"] + Vector3(0.5, -1.2, 0)
	_press_key(KEY_E)
	_expect(pois.funde.is_empty() and looted.is_empty(), "T36: E bei offenem Panel nimmt Fundstueck mit")
	_press_key(KEY_ESCAPE)
	await _settle(2)
	# --- Fundstueck "Verwitterter Plan" per echtem E-Ereignis
	_press_key(KEY_E)
	_expect(pois.funde.has(_PLAN) and pois.funde.size() == 1 and looted == [_PLAN], "T36: E nimmt den Plan nicht mit (Funde %s)" % str(pois.funde.keys()))
	_expect(inv.items == before, "T36: Fundstueck veraendert das Inventar (kein Material)")
	# nicht doppelt
	_press_key(KEY_E)
	_expect(pois.funde.size() == 1 and looted.size() == 1 and pois.try_loot(player.global_position) == &"", "T36: Fundstueck doppelt aufgesammelt (%d Signale)" % looted.size())
	# --- weit weg vom Fundort: Stufe 2 frei, Stufe 3 noch gesperrt
	player.position = Vector3(ox, h, oz + 4.0)
	var dist := Vector2(S0["pos"].x - ox, S0["pos"].z - oz).length()
	_expect(dist > 20.0, "T36: Teststelle liegt bei der Ruine (%.0f m)" % dist)
	var tower := b.place(&"towerwall", Vector3(ox + 6.0, h, oz), 0)
	_expect(tower > 0, "T36: Steinturm-Wand nach dem Fund nicht baubar (%.0f m von der Ruine): '%s'" % [dist, b.message])
	_expect(b.place(&"timberwall", Vector3(ox - 6.0, h, oz), 0) < 0 and b.message == "Fundstueck fehlt: Alte Werkzeugkiste", "T36: Fachwerkwand mit dem Plan baubar: '%s'" % b.message)
	var fl := b.place(&"floor", Vector3(ox + 12.0, h, oz - 8.0), 0)
	var flp: Vector3 = b.piece_by_uid(fl)["pos"]
	var roof := b.place(&"slateroof", Vector3(flp.x, flp.y + 0.25, flp.z), 0)
	_expect(roof > 0, "T36: Schieferdach auf dem Boden nicht baubar: '%s'" % b.message)
	_expect(inv.count(&"stone") == 40 - 6 - 4, "T36: Kosten Steinturm-Wand 6 + Schieferdach 4 Stein (Rest %d)" % inv.count(&"stone"))
	# --- Panel: Reihe wird frei, solange es offen ist, ohne Neuoeffnen
	_press_key(KEY_TAB)
	await _settle()
	row = ui._row_buttons[&"towerwall"]
	ui._scroll.ensure_control_visible(row)
	await _settle(2)
	_expect("Baubar" in _label_texts(row) and not ui._row_buttons.has(&"timberwall"), "T36/T195: Panel nach dem Fund: %s, Fachwerkwand (Werkzeugkiste fehlt) sichtbar %s" % [str(_label_texts(row)), str(ui._row_buttons.has(&"timberwall"))])
	_click_at(row.get_global_rect().get_center())
	await _settle(2)
	_expect(b.selected == &"towerwall" and b.active and not ui.panel_open, "T36: Klick auf freigeschaltete Reihe waehlt nicht (gewaehlt %s)" % b.selected)
	b.toggle_build()
	b.select(&"floor")
	# --- zweites Fundstueck (Ruine 1) -> Stufe 3
	player.global_position = S1["relic"] + Vector3(0.5, -1.2, 0)
	_press_key(KEY_E)
	_expect(pois.funde.has(_KISTE) and pois.funde.size() == 2 and looted == [_PLAN, _KISTE], "T36: Werkzeugkiste nicht aufgenommen (%s)" % str(looted))
	player.position = Vector3(ox, h, oz + 4.0)
	var timber := b.place(&"timberwall", Vector3(ox - 6.0, h, oz), 0)
	var slant := b.place(&"slantwall", Vector3(ox - 6.0, h, oz + 8.0), 0)
	_expect(timber > 0 and slant > 0, "T36: Stufe 3 nach der Werkzeugkiste nicht baubar (%d/%d): '%s'" % [timber, slant, b.message])
	_expect(inv.count(&"wood") == 40 - 4 - 3 - 2 and inv.count(&"fiber") == 40 - 1 - 1, "T36: Kosten Boden 4 Holz, Fachwerk 3 Holz + 1 Faser, Schraege 2 Holz + 1 Faser (Holz %d, Faser %d)" % [inv.count(&"wood"), inv.count(&"fiber")])
	# Fachwerk: Balken behalten ihre Farbe (nicht auf Einheitsfarbe getintet), Gefach hell
	var tn: Node3D = b._nodes[timber]
	var colors := {}
	for c in tn.get_children():
		if c is MeshInstance3D:
			colors[((c as MeshInstance3D).material_override as StandardMaterial3D).albedo_color.to_html(false)] = true
	_expect(colors.size() >= 2, "T36: Fachwerk einfarbig (%s)" % str(colors.keys()))
	# Keilwand: Prisma statt Quader
	var sn: Node3D = b._nodes[slant]
	_expect((sn.get_child(0) as MeshInstance3D).mesh is PrismMesh, "T36: Schraege Wand ist kein Keil")
	# Kollision: Steinturm-Wand blockiert und ist 5 m hoch (Spieler kommt nicht ueber 5 m Wand)
	var tp: Vector3 = b.piece_by_uid(tower)["pos"]
	player.place_at(tp.x, tp.z + 3.0)
	_walk_dir(player, Vector2(0, -1), 90)
	_expect(player.position.z >= tp.z + 0.25 + Builder.BODY_RADIUS - 0.04, "T36: Spieler laeuft durch die Steinturm-Wand (z %.2f, Wand %.2f)" % [player.position.z, tp.z])
	ui.queue_free()
	pois.queue_free()
	player.queue_free()
	b.queue_free()

func _test_fundstufe_savegame() -> void:
	var cfg := WorldConfig.new()
	var w := _sg_world(1337)
	var f: HeightField = w["f"]
	var ru := Ruins.new()
	ru.generate(f, 1337)
	var pois := Pois.new()
	pois.setup(f, ru)
	(w["b"] as Builder).funde = pois.funde
	pois.funde[_PLAN] = true
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"], pois)
	_expect(d["funde"] == ["verwitterter_plan"], "T36: gespeicherte Funde %s" % str(d["funde"]))
	var parsed := Savegame.parse(Savegame.to_text(d))
	# frische Welt: vor dem Laden gesperrt, nach dem Laden frei - auch weit weg
	var w2 := _sg_world(1337)
	var pois2 := Pois.new()
	pois2.setup(f, ru)
	var b2: Builder = w2["b"]
	b2.funde = pois2.funde
	(w2["inv"] as Inventory).items = {&"wood": 20, &"stone": 20, &"fiber": 20}
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	_expect(b2.place(&"towerwall", Vector3(ox, h, oz), 0) < 0 and b2.message.begins_with("Fundstueck fehlt"), "T36: vor dem Laden frei: '%s'" % b2.message)
	_expect(Savegame.apply(parsed["data"], w2["pl"], w2["tod"], w2["inv"], b2, w2["g"], pois2) == "", "T36: apply")
	_expect(pois2.funde.has(_PLAN) and not pois2.funde.has(_KISTE), "T36: Funde nach dem Laden %s" % str(pois2.funde.keys()))
	(w2["inv"] as Inventory).items = {&"wood": 20, &"stone": 20, &"fiber": 20}   # apply stellt das Inventar des Spielstands her
	_expect(b2.place(&"towerwall", Vector3(ox, h, oz), 0) > 0, "T36: nach dem Laden nicht baubar: '%s'" % b2.message)
	_expect(b2.place(&"timberwall", Vector3(ox - 6.0, h, oz), 0) < 0 and b2.message == "Fundstueck fehlt: Alte Werkzeugkiste", "T36: Stufe 3 nach dem Laden: '%s'" % b2.message)
	_expect(pois2.is_looted(&"ruin_0") and not (pois2._relic_nodes[&"ruin_0"] as Node3D).visible and pois2.try_loot(ru.sites[0]["relic"]) == &"", "T36: Fundstueck nach dem Laden wieder aufnehmbar")
	# Rundlauf
	var d2 := Savegame.capture(w2["cfg"], w2["pl"], w2["tod"], w2["inv"], b2, w2["g"], pois2)
	_expect(d2["funde"] == d["funde"], "T36: Rundlauf Funde")
	# alter Spielstand (v1) ohne funde: nichts freigeschaltet
	var v1 := d.duplicate(true)
	v1["version"] = 1
	v1.erase("funde")
	v1.erase("poi")
	v1.erase("quest")
	var m := Savegame.parse(Savegame.to_text(v1))
	var w3 := _sg_world(1337)
	var pois3 := Pois.new()
	pois3.setup(f, ru)
	var b3: Builder = w3["b"]
	b3.funde = pois3.funde
	_expect(m["ok"] and Savegame.apply(m["data"], w3["pl"], w3["tod"], w3["inv"], b3, w3["g"], pois3) == "" and pois3.funde.is_empty() and not Unlocks.check(Recipes.find(&"towerwall"), b3.unlock_ctx())["ok"], "T36: v1-Spielstand schaltet frei")
	# fremde Fundstueck-ID im Spielstand: ignoriert
	var bad := d.duplicate(true)
	bad["funde"] = ["gibt_es_nicht", "verwitterter_plan"]
	_expect(Savegame.apply(bad, w3["pl"], w3["tod"], w3["inv"], b3, w3["g"], pois3) == "" and pois3.funde.keys() == [_PLAN], "T36: fremde ID im Spielstand: %s" % str(pois3.funde.keys()))


## T92: Panel an Fenstergroesse gebunden, kein Ueberlauf, auch mit 20+ Rezepten ist jede Karte per Scrollen erreichbar.
func _test_t92_panel_layout() -> void:
	for i in 24:
		Recipes.register({"id": StringName("t92_%d" % i), "name": "Testrezept %d" % i, "place": &"floor", "shape": &"box", "stack": true,
			"cost": {&"wood": 1}, "unlock": {}, "color": Color(0.5, 0.3, 0.2), "boxes": [{"c": Vector3(0, 0.5, 0), "s": Vector3(1, 1, 1)}]})
	var report := []
	for res in [Vector2i(1120, 720), Vector2i(1280, 720)]:
		var svp := SubViewport.new()   # headless-Fenster laesst sich nicht verkleinern: Panel in einem Viewport der Zielgroesse pruefen
		svp.size = res
		root.add_child(svp)
		await process_frame
		var a := _ruins(1337)
		var f: HeightField = a["f"]
		var sp := _flat_spot(f)
		var rig := _input_rig(f, snappedf(sp.x, 2.0), snappedf(sp.y, 2.0) + 4.0)
		var b: Builder = rig["builder"]
		var player: PlayerController = rig["player"]
		b.active = false
		var ui := GameUi.new()
		svp.add_child(ui)
		ui.setup(b.inventory, b, player, null)
		ui.mouse_captured = true
		await _settle()
		ui.open_panel()
		await _settle(3)
		var pr := ui._panel.get_global_rect()
		var tag := "%dx%d" % [res.x, res.y]
		_expect(ui.panel_open and pr.position.x >= 0.0 and pr.end.x <= float(res.x) and pr.position.y >= 0.0 and pr.end.y <= float(res.y), "T92 %s: Panel im Bild %s" % [tag, str(pr)])
		_expect(pr.size.x <= float(res.x) * 0.9 + 1.0 and ui._scroll.get_h_scroll_bar().max_value <= ui._scroll.size.x + 1.0, "T92 %s: Breite %.0f (max %.0f), kein horizontaler Ueberlauf" % [tag, pr.size.x, res.x * 0.9])
		var sr := ui._scroll.get_global_rect()
		var unreachable := []
		var count := 0
		for id in ui._row_buttons:
			var btn := ui._row_buttons[id] as Button
			count += 1
			ui._scroll.ensure_control_visible(btn)
			await process_frame
			var r := btn.get_global_rect()
			if not (r.position.y >= sr.position.y - 1.0 and r.end.y <= sr.end.y + 1.0 and r.position.x >= sr.position.x - 1.0 and r.end.x <= sr.end.x + 1.0):
				unreachable.append(str(id))
		_expect(count >= 20 and unreachable.is_empty(), "T92 %s: %d Karten, nicht erreichbar: %s" % [tag, count, str(unreachable)])
		# Boot: Fundstueck da -> Karte per Scrollen erreichbar, Klick waehlt es und schaltet den Baumodus ein
		var pois2 := Pois.new()
		svp.add_child(pois2)
		pois2.setup(f, a["r"])
		pois2.player = player
		pois2.funde[&"verwitterte_karte"] = true
		ui.pois = pois2
		b.funde = pois2.funde
		b.inventory.items = {&"wood": 20, &"fiber": 8}
		ui.close_panel()
		ui.open_panel()
		await _settle(3)
		var boat_btn := ui._row_buttons.get(&"boat") as Button
		_expect(boat_btn != null, "T92 %s: Boot-Karte vorhanden" % tag)
		if boat_btn != null:
			ui._scroll.ensure_control_visible(boat_btn)
			await process_frame
			var br := boat_btn.get_global_rect()
			var sr2 := ui._scroll.get_global_rect()
			_expect(br.position.x >= sr2.position.x - 1.0 and br.end.x <= sr2.end.x + 1.0 and br.position.y >= sr2.position.y - 1.0 and br.end.y <= sr2.end.y + 1.0, "T92 %s: Boot-Karte sichtbar %s in %s" % [tag, str(br), str(sr2)])
			boat_btn.pressed.emit()
			_expect(b.selected == &"boat" and b.active and not ui.panel_open, "T92 %s: Boot gewaehlt (selected %s, Baumodus %s)" % [tag, b.selected, b.active])
		report.append("%s Panel %s rechts %.0f/%d, %d Karten" % [tag, str(pr.size), pr.end.x, res.x, count])
		ui.close_panel()
		svp.queue_free()
		await _settle(2)
	print("INFO T92: ", " | ".join(report))


## T87: Gelaende in Kacheln mit LOD: Struktur, lueckenlose Abdeckung, Hoehenfehler je Stufe, Rocktiefe, Stufenwahl.
func _test_t87_chunks() -> void:
	var f := _field(1337)
	var ch := f.chunks
	_expect(ch != null and HeightField.chunked, "T87: Kacheln aktiv")
	var n := f.config.resolution
	var cells := n - 1
	var per_axis := ceili(float(cells) / float(TerrainChunks.CHUNK_CELLS))
	_expect(ch.tiles.size() == per_axis * per_axis and ch.get_node_or_null("Tile_0_0") != null and ch.get_node_or_null("Tile_%d_%d" % [per_axis - 1, per_axis - 1]) != null, "T87: %d Kacheln (%dx%d), Namen Tile_x_z" % [ch.tiles.size(), per_axis, per_axis])
	var world_area := pow(float(cells) * f.cell, 2.0)
	var report := []
	for lod in 3:
		var area := 0.0
		var verts := 0
		var tris := 0
		var worst := 0.0
		var err_sum := 0.0
		var err_n := 0
		for k in ch.tiles.size():
			var m := ch.mesh_for(k, lod)
			var arr := m.surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ix: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			verts += vs.size()
			tris += ix.size() / 3
			var t: Dictionary = ch.tiles[k]
			var grid_n := (ix.size() / 3)
			# Oberflaeche (Dreiecke, die nicht senkrecht stehen): Projektionsflaeche; Rock steht senkrecht und traegt 0 bei
			for q in range(0, ix.size(), 3):
				var a := vs[ix[q]]
				var b := vs[ix[q + 1]]
				var c := vs[ix[q + 2]]
				area += absf((b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z)) * 0.5
			# Hoehenfehler: Oberflaechenvertices liegen auf der Karte; Abweichung der groeberen Flaeche zur Karte in Zellmitten
			if lod > 0:
				var step := TerrainChunks.LOD_STEPS[lod]
				var i0: int = t["i0"]
				var j0: int = t["j0"]
				for jj in range(j0, int(t["j1"]), 3):
					for ii in range(i0, int(t["i1"]), 3):
						var x := (ii + 0.5 - n * 0.5) * f.cell
						var z := (jj + 0.5 - n * 0.5) * f.cell
						var ax := (ii - i0) / step * step + i0
						var az := (jj - j0) / step * step + j0
						var tx := float(ii + 0.5 - ax) / float(step)
						var tz := float(jj + 0.5 - az) / float(step)
						if ax + step > int(t["i1"]) or az + step > int(t["j1"]):
							continue
						var h := lerpf(lerpf(f.heights[az * n + ax], f.heights[az * n + ax + step], tx), lerpf(f.heights[(az + step) * n + ax], f.heights[(az + step) * n + ax + step], tx), tz)
						worst = maxf(worst, absf(h - f.height_at(x, z)))
						err_sum += absf(h - f.height_at(x, z))
						err_n += 1
		_expect(absf(area - world_area) / world_area < 1e-3, "T87 Stufe %d: Flaeche %.0f gegen Welt %.0f m2 (lueckenlos)" % [lod, area, world_area])
		var mean_err := err_sum / float(maxi(err_n, 1))
		report.append("Stufe %d: %d Vertices, %d Dreiecke, Hoehenfehler mittel %.2f / max %.1f m" % [lod, verts, tris, mean_err, worst])
		_expect(verts > 0 and (lod == 0 or mean_err < 2.5), "T87 Stufe %d: mittlerer Hoehenfehler %.2f m" % [lod, mean_err])
	var apron := f.get_node_or_null("EdgeApron") as MeshInstance3D
	_expect(apron != null and apron.mesh.surface_get_array_len(0) == 8 * cells and not f.has_node("TerrainMesh"), "T87: Randschuerze als eigenes kompaktes Mesh (%d Vertices, erwartet %d)" % [apron.mesh.surface_get_array_len(0) if apron != null else -1, 8 * cells])
	# Stufe 0 deckt jeden Gitterpunkt mit der Kartenhoehe ab
	var seen := {}
	for k in ch.tiles.size():
		for v in (ch.mesh_for(k, 0).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array):
			var gi := int(roundf(v.x / f.cell + n * 0.5))
			var gj := int(roundf(v.z / f.cell + n * 0.5))
			if v.y > f.heights[gj * n + gi] - 0.001:
				seen[gj * n + gi] = true
	_expect(seen.size() == n * n, "T87: Stufe 0 deckt %d von %d Gitterpunkten" % [seen.size(), n * n])
	# Naht: Rocktiefe (aus den Daten gemessen) deckt den Hoehenunterschied zweier Kanten verschiedener Stufe
	var e1 := ch.edge_error(1)
	var e2 := ch.edge_error(2)
	_expect(ch.skirt_depth(2) >= e2 + e1 and ch.skirt_depth(2) >= 2.0 * e2 and ch.skirt_depth(1) >= 2.0 * e1, "T87: Rocktiefe Stufe 2 %.1f m (Sehnenfehler %.1f), Stufe 1 %.1f m (Sehnenfehler %.1f)" % [ch.skirt_depth(2), e2, ch.skirt_depth(1), e1])
	var worst_chord := e2
	# Stufenwahl und Hysterese
	_expect(TerrainChunks.lod_for(100.0) == 0 and TerrainChunks.lod_for(600.0) == 1 and TerrainChunks.lod_for(1500.0) == 2, "T87: Stufenwahl")
	_expect(TerrainChunks.lod_for(460.0, 0) == 0 and TerrainChunks.lod_for(520.0, 0) == 1 and TerrainChunks.lod_for(440.0, 1) == 1 and TerrainChunks.lod_for(380.0, 1) == 0, "T87: Hysterese (kein Flackern an der Grenze)")
	ch.update_lods()
	_expect(ch.lod_counts() == {0: ch.tiles.size()}, "T87: ohne Kamera alles Stufe 0 (%s)" % str(ch.lod_counts()))
	ch.force_lod = 2
	ch.update_lods()
	_expect(ch.lod_counts() == {2: ch.tiles.size()}, "T87: erzwungene Stufe 2")
	var at2 := ch.current_totals()
	ch.force_lod = 0
	ch.update_lods()
	var at0 := ch.current_totals()
	_expect(at2["verts"] < at0["verts"] / 4 and at2["tris"] < at0["tris"] / 8, "T87: Stufe 2 spart Vertices %d -> %d, Dreiecke %d -> %d" % [at0["verts"], at2["verts"], at0["tris"], at2["tris"]])
	print("INFO T87: %d Kacheln a %d Zellen (%.0f m), %s | gesamt Stufe 0: %d Vertices (Einzelmesh vorher %d), Rock/Naht-Sehnenfehler %.1f m" % [ch.tiles.size(), TerrainChunks.CHUNK_CELLS, TerrainChunks.CHUNK_CELLS * f.cell, " | ".join(report), at0["verts"], n * n, worst_chord])
	f.free()


## T88: Landmassen (4-zusammenhaengende Zellen ueber dem Wasserstand), Flaeche in m2.
func _landmasses(f: HeightField) -> Array:
	var n := f.config.resolution
	var seen := PackedByteArray()
	seen.resize(n * n)
	var out := []
	for s0 in n * n:
		if seen[s0] == 1 or f.heights[s0] <= f.water_level:
			continue
		var stack: Array[int] = [s0]
		seen[s0] = 1
		var cnt := 0
		while not stack.is_empty():
			var c: int = stack.pop_back()
			cnt += 1
			var x := c % n
			var y := c / n
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nx: int = x + d.x
				var ny: int = y + d.y
				if nx < 0 or ny < 0 or nx >= n or ny >= n:
					continue
				var q := ny * n + nx
				if seen[q] == 0 and f.heights[q] > f.water_level:
					seen[q] = 1
					stack.append(q)
		out.append(float(cnt) * f.cell * f.cell)
	out.sort()
	out.reverse()
	return out

## T88: Weltgroesse als Parameter: Voreinstellung "archipel" zerfaellt in mehrere Landmassen, "klein" bleibt wie vor T88; der Spielstand traegt die Weltform.
func _test_t88_archipelago() -> void:
	var base := WorldConfig.new()
	_expect(base.size_m == 1100.0 and base.resolution == 300 and is_equal_approx(base.sea_fraction, 0.22), "T88: Standardwelt unveraendert")
	_expect(not base.apply_preset(&"gibtsnicht") and base.apply_preset(&"klein") and base.size_m == 1100.0, "T88: Voreinstellung klein / unbekannt")
	var report := []
	for sd in [1337, 7, 2024]:
		var cfg := WorldConfig.new()
		cfg.apply_preset(&"archipel")
		cfg.world_seed = sd
		var f := _field_from(cfg)
		var lm := _landmasses(f)
		var big := lm.filter(func(a): return a >= 50000.0)
		var ch := f.chunks
		_expect(big.size() >= 3, "T88 Seed %d: %d Landmassen >= 5 ha (gesamt %d)" % [sd, big.size(), lm.size()])
		_expect(ch.tiles.size() == int(pow(ceili(float(cfg.resolution - 1) / TerrainChunks.CHUNK_CELLS), 2.0)) and f.cell < 4.0, "T88 Seed %d: %d Kacheln, Zelle %.2f m" % [sd, ch.tiles.size(), f.cell])
		report.append("Seed %d: %d >= 5 ha (%s km2), %d insgesamt, Wasserstand %.1f m" % [sd, big.size(), ", ".join(big.slice(0, 5).map(func(a): return "%.2f" % (a / 1e6))), lm.size(), f.water_level])
		f.free()
	# Spielstand traegt die Weltform und stellt sie wieder her
	var d: Dictionary = {"gen": {"size_m": 2200.0, "resolution": 598, "max_height_m": 240.0, "sea_fraction": 0.5}}
	var back := WorldConfig.new()
	_expect(Savegame.adopt_gen(d, back) and back.size_m == 2200.0 and back.resolution == 598 and is_equal_approx(back.sea_fraction, 0.5) and Savegame.gen_mismatch(d, back) == "", "T88: Spielstand uebernimmt Weltform")
	_expect(not Savegame.adopt_gen({"gen": {"size_m": 2200.0}}, WorldConfig.new()), "T88: unvollstaendiger Spielstand abgelehnt")
	print("INFO T88: ", " | ".join(report))


## T88: Streuung auf mehreren Kernen ist bitgleich zur sequentiellen Version (Vegetation, Blumen), RNG-Sprung stimmt, kein Sicherheits-Rueckfall.
func _test_t88_parscatter() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4711
	var s0 := r.state
	for i in 5000:
		r.randf()
		r.randi()
		r.randf_range(0.8, 1.4)
	_expect(ParScatter.jump(s0, 5000 * 5) == r.state, "T88: RNG-Sprung (5 Schritte je Dreierzug)")
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var avoid: Array[Vector3] = a["r"].avoid_zones()
	var fb0 := ParScatter.fallbacks
	var results := {}
	var ms := {}
	for par in [false, true]:
		ParScatter.enabled = par
		var t0 := Time.get_ticks_msec()
		var v := Vegetation.new()
		v.avoid = avoid
		v.terrain = f
		v._scatter()
		var t1 := Time.get_ticks_msec()
		var fl := Flowers.new()
		fl.avoid = avoid
		fl.terrain = f
		fl._scatter()
		var t2 := Time.get_ticks_msec()
		results[par] = [v.tree_xf, v.grass_xf, v.rock_xf, v.bush_xf, fl.xf, fl.color_idx, fl.eligible]
		ms[par] = [t1 - t0, t2 - t1]
		_expect(not par or ParScatter.last_parallel, "T88: Flowers laufen parallel")
		v.free()
		fl.free()
	ParScatter.enabled = true
	var names := ["Baeume", "Gras", "Felsen", "Buesche", "Blumen", "Blumenfarben", "geeignete Punkte"]
	for k in names.size():
		_expect(results[false][k] == results[true][k], "T88: %s bitgleich parallel/sequentiell (%s)" % [names[k], str(results[true][k].size() if results[true][k] is Array or results[true][k] is PackedInt32Array else results[true][k])])
	_expect(results[true][0].size() > 100 and results[true][4].size() > 100, "T88: Testwelt nicht leer")
	_expect(ParScatter.fallbacks == fb0, "T88: kein Sicherheits-Rueckfall (%d)" % (ParScatter.fallbacks - fb0))
	print("INFO T88 Streuung: Vegetation %d ms sequentiell / %d ms parallel, Blumen %d ms / %d ms (Seed 1337, %d Baeume, %d Gras, %d Felsen, %d Buesche, %d Blumen)" % [ms[false][0], ms[true][0], ms[false][1], ms[true][1], results[true][0].size(), results[true][1].size(), results[true][2].size(), results[true][3].size(), results[true][4].size()])


## T88: Positionsstabilitaet fern vom Ursprung. Kamera faehrt 100 Bilder lang 0,1 m je Bild; Objekt steht fest. Gemessen wird die kamerarelative
## Position (so rechnet der Renderer, Einfachgenauigkeit) gegen die exakte Rechnung in Doppelgenauigkeit. Ein Floating Origin (Welt zurueckschieben)
## lohnt sich erst, wenn dieser Fehler 1 cm erreicht: float32 hat bei |x| in [4096, 8192) eine Aufloesung von 0,49 mm, bei 65-131 km 7,8 mm.
func _test_t88_far_precision() -> void:
	var report := []
	for base_x in [0.0, 5000.0, 10000.0, 50000.0]:
		var scene := Node3D.new()
		root.add_child(scene)
		var cam := Camera3D.new()
		scene.add_child(cam)
		var obj := Node3D.new()
		scene.add_child(obj)
		var obj_pos := Vector3(base_x + 3.3, 41.7, base_x * 0.5 + 8.9)
		obj.global_position = obj_pos
		var worst := 0.0
		for frame in 100:
			var cx: float = base_x + frame * 0.1
			cam.global_position = Vector3(cx, 42.0, base_x * 0.5)
			var rel := cam.global_transform.affine_inverse() * obj.global_position
			var exact := Vector3(float(obj_pos.x) - cx, float(obj_pos.y) - 42.0, float(obj_pos.z) - base_x * 0.5)
			worst = maxf(worst, (rel - exact).length())
		_expect(worst < 0.01, "T88: kamerarelative Abweichung bei %.0f km: %.2f mm (Grenze 10 mm)" % [base_x / 1000.0, worst * 1000.0])
		report.append("%.0f km: %.2f mm" % [base_x / 1000.0, worst * 1000.0])
		scene.free()
	print("INFO T88 Positionsstabilitaet (max. kamerarelativer Fehler ueber 100 Bilder): ", " | ".join(report), " -> Floating Origin erst jenseits ~260 km noetig")


## T93.1: Ernteknoten haben stabile Schluessel (Art + Position); Nachwachs-Zustaende ueberleben Speichern/Laden, auch aus einem Stand der alten Version.
func _test_t93_stable_keys() -> void:
	var a := _sg_world(1337)
	var ga: Gathering = a["g"]
	var inv: Inventory = a["inv"]
	_expect(ga.keys.size() == ga.kinds.size() and ga._key_id.size() == ga.kinds.size(), "T93: ein eindeutiger Schluessel je Knoten (%d)" % ga.keys.size())
	var bumped := 0
	for id in ga.kinds.size():
		if ga.keys[id] != Gathering.make_key(ga.kinds[id], ga.positions[id]):
			bumped += 1
	_expect(bumped == 0, "T93: Schluesselkollisionen (1/32-m-Zelle): %d von %d" % [bumped, ga.keys.size()])
	# 50 Knoten ernten (jede 7. ID, damit alle Arten dabei sind)
	var picked: Array[int] = []
	var kinds_seen := {}
	var stride := ga.kinds.size() / 50
	for q in 50:
		var id := q * stride + 3
		inv.items.clear()
		if ga.harvest_id(id) >= 0:
			picked.append(id)
			kinds_seen[ga.kinds[id]] = true
	_expect(picked.size() == 50 and kinds_seen.size() == 3, "T93: 50 Knoten geerntet (%d Arten)" % kinds_seen.size())
	ga.advance(30.0)
	var picked_keys := {}
	for pid in picked:
		picked_keys[ga.keys[pid]] = true
	var d := Savegame.parse(Savegame.to_text(_sg_capture(a)))
	_expect(d["ok"] and d["data"]["gathering"]["regrow_keys"].size() == 50, "T93: Spielstand traegt 50 Nachwachs-Eintraege")
	# neue Welt, gleicher Seed: dieselben Knoten wachsen nach, mit der Restzeit
	var b := _sg_world(1337)
	var gb: Gathering = b["g"]
	var err := Savegame.apply(d["data"], b["pl"], b["tod"], b["inv"], b["b"], gb)
	var again := {}
	var left_ok := true
	for i in gb.kinds.size():
		if gb.regrow_at[i] > 0.0:
			again[gb.keys[i]] = true
			left_ok = left_ok and absf((gb.regrow_at[i] - gb.clock) - (Gathering.RESPAWN_S - 30.0)) < 0.01
	_expect(err == "" and again == picked_keys and left_ok, "T93: nach dem Laden dieselben 50 Knoten im Nachwuchs (%d, Restzeit %.0f s, Fehler '%s')" % [again.size(), Gathering.RESPAWN_S - 30.0, err])
	# aelterer Stand (nur Ordnungszahlen, ohne regrow_keys) laedt gleich
	var old: Dictionary = d["data"].duplicate(true)
	old["gathering"].erase("regrow_keys")
	var c := _sg_world(1337)
	var gc: Gathering = c["g"]
	var err2 := Savegame.apply(old, c["pl"], c["tod"], c["inv"], c["b"], gc)
	var again2 := {}
	for i in gc.kinds.size():
		if gc.regrow_at[i] > 0.0:
			again2[gc.keys[i]] = true
	_expect(err2 == "" and again2 == picked_keys, "T93: Stand der alten Version (Ordnungszahlen) laedt dieselben Knoten (%d, '%s')" % [again2.size(), err2])
	# Schluessel unabhaengig von der Erzeugungsreihenfolge: gleicher Knoten, gleicher Schluessel; Zusatzstoff haengt am Schluessel
	var rolls := {}
	for i in ga.kinds.size():
		rolls[ga.keys[i]] = ga.bonus_roll(i)
	var same := true
	for i in gb.kinds.size():
		same = same and rolls.get(gb.keys[i], -1) == gb.bonus_roll(i)
	_expect(same, "T93: Zusatzstoff-Wurf haengt nur am Schluessel")
	print("INFO T93.1: %d Knoten, %d Schluessel eindeutig, 50 Nachwachs-Knoten ueber Speichern/Laden und aus altem Stand erhalten" % [ga.kinds.size(), ga._key_id.size()])


## T93.2: Kachelweise Vegetation. Alle Kacheln zusammen = Gesamtaufbau (bitgleiche Instanzen), Laden/Entladen folgt der Position,
## Ernte-Zustand ueberlebt Entladen und Speichern, Baumkollision arbeitet ueber Kacheln.
func _tiled_veg(f: HeightField, avoid: Array[Vector3]) -> Dictionary:
	var fl := Flowers.new()
	fl.avoid = avoid
	fl.build_tiled(f)
	var v := Vegetation.new()
	v.avoid = avoid
	v.build_tiled(f, fl)
	return {"v": v, "fl": fl}

func _test_t93_tiles() -> void:
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var avoid: Array[Vector3] = a["r"].avoid_zones()
	# --- Aequivalenz: Gesamtaufbau gegen Vereinigung aller Kacheln
	var eager := Vegetation.new()
	eager.avoid = avoid
	eager.terrain = f
	eager._scatter()
	var efl := Flowers.new()
	efl.avoid = avoid
	efl.terrain = f
	efl._scatter()
	var t := _tiled_veg(f, avoid)
	var v: Vegetation = t["v"]
	var rng_t := v.tile_range()
	var t0 := Time.get_ticks_msec()
	for tz in range(rng_t.y, rng_t.w + 1):
		for tx in range(rng_t.x, rng_t.z + 1):
			v.load_tile(Vector2i(tx, tz))
	var gen_ms := Time.get_ticks_msec() - t0
	var names := {&"wood": "Baeume", &"stone": "Felsen", &"fiber": "Buesche", &"grass": "Gras"}
	var eager_lists := {&"wood": eager.tree_xf, &"stone": eager.rock_xf, &"fiber": eager.bush_xf, &"grass": eager.grass_xf}
	for kind in names:
		var e := {}
		for x in eager_lists[kind]:
			e[x.origin] = x
		var n := 0
		var same := true
		for tile: Dictionary in v._by_idx.values():
			for x in tile["xf"][kind]:
				n += 1
				same = same and e.has(x.origin) and e[x.origin] == x
		_expect(n == e.size() and same, "T93 %s: %d Kacheln-Instanzen = %d im Gesamtaufbau, bitgleich" % [names[kind], n, e.size()])
	var fe := {}
	for k in efl.xf.size():
		fe[efl.xf[k].origin] = efl.color_idx[k]
	var fn := 0
	var fsame := true
	for tile: Dictionary in v._by_idx.values():
		for k in (tile["fl_xf"] as Array).size():
			fn += 1
			var o: Vector3 = tile["fl_xf"][k].origin
			fsame = fsame and fe.get(o, -1) == tile["fl_ci"][k]
	_expect(fn == fe.size() and fsame, "T93 Blumen: %d Kacheln-Instanzen = %d, gleiche Farben" % [fn, fe.size()])
	# --- Ernte ueber Kacheln: Knoten, Schluessel gleich wie im Gesamtaufbau
	var inv := Inventory.new()
	var g := Gathering.new()
	g.setup(v, inv)
	var ge := Gathering.new()
	ge.setup(eager, Inventory.new())
	var ek := {}
	for i in ge.kinds.size():
		ek[ge.keys[i]] = ge.kinds[i]
	var tk := {}
	for i in g.kinds.size():
		if g.kinds[i] != &"":
			tk[g.keys[i]] = g.kinds[i]
	_expect(tk == ek, "T93: Knoten-Schluessel der Kacheln = Gesamtaufbau (%d)" % tk.size())
	# --- 50 Knoten ernten, Kachel entladen und wieder laden: Nachwuchs bleibt
	var ids: Array[int] = []
	var stride := g.kinds.size() / 50
	for q in 50:
		inv.items.clear()
		var id := q * stride + 3
		if g.kinds[id] != &"" and g.harvest_id(id) >= 0:
			ids.append(id)
	_expect(ids.size() == 50, "T93: 50 Knoten in %d Kacheln geerntet" % v._by_idx.size())
	g.advance(25.0)
	var picked := {}
	for id in ids:
		picked[g.keys[id]] = true
	var d := Savegame.parse(Savegame.to_text(Savegame.capture(WorldConfig.new(), PlayerController.new(), TimeOfDay.new(), inv, Builder.new(), g)))
	_expect(d["ok"] and d["data"]["gathering"]["regrow_keys"].size() == 50, "T93: Stand traegt 50 Nachwuchs-Eintraege (Kacheln)")
	for key in v.loaded_tiles():
		v.unload_tile(key)
	_expect(v._by_idx.is_empty() and g._parked.size() == 50 and g.regrow_state().size() == 50, "T93: alle Kacheln entladen: %d Knoten geparkt, Stand haelt sie" % g._parked.size())
	for key in [Vector2i(rng_t.x, rng_t.y)]:
		pass
	for tz in range(rng_t.y, rng_t.w + 1):
		for tx in range(rng_t.x, rng_t.z + 1):
			v.load_tile(Vector2i(tx, tz))
	var back := {}
	var left_ok := true
	for i in g.kinds.size():
		if g.kinds[i] != &"" and g.regrow_at[i] > 0.0:
			back[g.keys[i]] = true
			left_ok = left_ok and absf(g.regrow_at[i] - g.clock - (Gathering.RESPAWN_S - 25.0)) < 0.01
	_expect(back == picked and left_ok and g._parked.is_empty(), "T93: nach dem Wiederladen dieselben 50 Knoten im Nachwuchs (%d, Rest %.0f s)" % [back.size(), Gathering.RESPAWN_S - 25.0])
	# --- Spielstand in eine NEUE Welt, in der zunaechst nur eine Kachel geladen ist
	var t2 := _tiled_veg(f, avoid)
	var v2: Vegetation = t2["v"]
	v2.load_radius = 300.0
	v2.update_tiles(Vector3(-450, 0, -450), true)
	var g2 := Gathering.new()
	g2.setup(v2, Inventory.new())
	var inv2 := Inventory.new()
	var pl2 := PlayerController.new()
	var err := Savegame.apply(d["data"], pl2, TimeOfDay.new(), inv2, Builder.new(), g2)
	_expect(err == "", "T93: Spielstand laedt in Welt mit teilweise geladenen Kacheln ('%s')" % err)
	var loaded_n := 0
	var parked_n := g2._parked.size()
	for i in g2.kinds.size():
		if g2.kinds[i] != &"" and g2.regrow_at[i] > 0.0:
			loaded_n += 1
	_expect(loaded_n + parked_n == 50 and parked_n > 0 and loaded_n > 0, "T93: %d Knoten sofort im Nachwuchs, %d geparkt bis ihre Kachel laedt" % [loaded_n, parked_n])
	for tz in range(rng_t.y, rng_t.w + 1):
		for tx in range(rng_t.x, rng_t.z + 1):
			v2.load_tile(Vector2i(tx, tz))
	var back2 := {}
	for i in g2.kinds.size():
		if g2.kinds[i] != &"" and g2.regrow_at[i] > 0.0:
			back2[g2.keys[i]] = true
	_expect(back2 == picked and g2._parked.is_empty(), "T93: nach dem Nachladen aller Kacheln dieselben 50 Knoten (%d)" % back2.size())
	# --- Baumkollision ueber Kachelgrenzen
	var tree_tile: Dictionary = {}
	for tile: Dictionary in v2._by_idx.values():
		if (tile["xf"][&"wood"] as Array).size() > 0:
			tree_tile = tile
			break
	var tr: Transform3D = tree_tile["xf"][&"wood"][0]
	var out := v2.push_out(Vector2(tr.origin.x + 0.05, tr.origin.z), 0.3)
	_expect(Vector2(out.x - tr.origin.x, out.y - tr.origin.z).length() >= Vegetation.TRUNK_RADIUS * tr.basis.x.length() + 0.3 - 0.01, "T93: Baumstamm in Kachel schiebt Kreis hinaus")
	# --- Laden/Entladen folgt der Position (Archipel, 36 Kacheln)
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"archipel")
	var f2 := _field_from(cfg)
	var t3 := _tiled_veg(f2, [] as Array[Vector3])
	var v3: Vegetation = t3["v"]
	var checks := []
	for p in [Vector3(-900, 0, -900), Vector3(900, 0, 900), Vector3(0, 0, 0)]:
		v3.update_tiles(p, true)
		var want := 0
		var r3 := v3.tile_range()
		for tz in range(r3.y, r3.w + 1):
			for tx in range(r3.x, r3.z + 1):
				var key := Vector2i(tx, tz)
				var near := v3.tile_distance(key, p) <= v3.load_radius
				var far := v3.tile_distance(key, p) > v3.unload_radius
				want += 1 if near else 0
				_expect(not near or v3._by_key.has(key), "T93: Kachel %s nahe %s geladen" % [str(key), str(p)])
				_expect(not far or not v3._by_key.has(key), "T93: Kachel %s fern von %s entladen" % [str(key), str(p)])
		checks.append("%s: %d/%d geladen" % [str(p), v3._by_key.size(), (r3.z - r3.x + 1) * (r3.w - r3.y + 1)])
	_expect(v3._by_key.size() < 36 and v3._by_key.size() >= 9, "T93: nicht die ganze Welt geladen (%d von 36)" % v3._by_key.size())
	print("INFO T93.2: alle Kacheln der kleinen Welt in %d ms erzeugt (%d Kacheln); Archipel Laden folgt Position: %s" % [gen_ms, v._by_idx.size(), " | ".join(checks)])


## T93.3: Lazy-Hoehenfeld. Mit der exakten Normierung des Gesamtfelds liefert es dieselben Hoehen/Vertexdaten; mit der Stichproben-Normierung ist der
## Fehler klein; Gelaendekacheln folgen der Kamera; eine 10-km-Welt startet sofort und braucht kein Gesamtarray.
func _test_t93_lazy_field() -> void:
	var cfg := WorldConfig.new()
	cfg.world_seed = 1337
	var legacy := _field_from(cfg)
	# exakte Normierung des Gesamtfelds nachrechnen (gleiche Formeln wie _normalize_heights)
	var n := cfg.resolution
	var raw := PackedFloat32Array()
	raw.resize(n * n)
	for j in n:
		for i in n:
			raw[j * n + i] = legacy.h_at((i - n * 0.5) * legacy.cell, (j - n * 0.5) * legacy.cell)
	var sorted := raw.duplicate()
	sorted.sort()
	var lo: float = sorted[0]
	var span: float = sorted[sorted.size() - 1] - lo
	var sea_raw: float = sorted[int(sorted.size() * cfg.sea_fraction)]
	HeightField.lazy_min_size = 0.0
	var lz := HeightField.new()
	lz.lazy_norm_override = Vector3(lo, span, sea_raw)
	lz.generate(cfg)
	_expect(lz.lazy and absf(lz.water_level - legacy.water_level) < 1e-3, "T93 lazy: Wasserstand %.4f gegen %.4f" % [lz.water_level, legacy.water_level])
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var worst := 0.0
	var worst_pt := 0.0
	for k in 3000:
		var x := rng.randf_range(-440.0, 440.0)   # T98: der Randstreifen (Stufenbegrenzung) gilt nur im Gesamtfeld
		var z := rng.randf_range(-440.0, 440.0)
		var d := absf(lz.height_at(x, z) - legacy.height_at(x, z))
		worst = maxf(worst, d)
		if k < 500:
			worst_pt = maxf(worst_pt, d)
	_expect(worst < 1e-3, "T93 lazy: Hoehe an 3000 Punkten gleich dem Gesamtfeld (max. Abweichung %.6f m; erste 500 als Einzelabfragen %.6f)" % [worst, worst_pt])
	# Vertexdaten einer Kachel: Lazy gegen Gesamtfeld (Positionen, Normalen, Farben)
	var lc := lz.chunks
	var k_mid := 2 * legacy.chunks.tiles_x + 2
	var tinfo: Dictionary = legacy.chunks.tiles[k_mid]
	var lm: ArrayMesh = lc._build_tile(int(tinfo["i0"]), int(tinfo["j0"]), int(tinfo["i1"]), int(tinfo["j1"]), 1)
	var la := lm.surface_get_arrays(0)
	var ga := legacy.chunks.mesh_for(k_mid, 0).surface_get_arrays(0)
	var nv := ((int(tinfo["i1"]) - int(tinfo["i0"])) + 1) * ((int(tinfo["j1"]) - int(tinfo["j0"])) + 1)
	var vmax := 0.0
	var nmax := 0.0
	var cmax := 0.0
	for q in nv:
		vmax = maxf(vmax, ((la[Mesh.ARRAY_VERTEX] as PackedVector3Array)[q] - (ga[Mesh.ARRAY_VERTEX] as PackedVector3Array)[q]).length())
		nmax = maxf(nmax, ((la[Mesh.ARRAY_NORMAL] as PackedVector3Array)[q] - (ga[Mesh.ARRAY_NORMAL] as PackedVector3Array)[q]).length())
		var c1: Color = (la[Mesh.ARRAY_COLOR] as PackedColorArray)[q]
		var c2: Color = (ga[Mesh.ARRAY_COLOR] as PackedColorArray)[q]
		cmax = maxf(cmax, absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b))
	_expect(vmax < 1e-3 and nmax < 1e-4 and cmax < 1e-4, "T93 lazy: Kachel %d: %d Vertices gleich (Position %.5f, Normale %.6f, Farbe %.6f)" % [k_mid, nv, vmax, nmax, cmax])
	lz.free()
	legacy.free()
	# Stichproben-Normierung (ohne Override): Fehler gegen die exakte Normierung
	var ls := HeightField.new()
	ls.generate(cfg)
	var dm := ls.water_level - (sea_raw - lo) / span * cfg.max_height_m
	ls.free()
	HeightField.lazy_min_size = 3000.0
	# 10-km-Welt: Start sofort, kein Gesamtarray, Hoehen an weit entfernten Punkten stabil
	var big := WorldConfig.new()
	big.apply_preset(&"archipel_gross")
	var t0 := Time.get_ticks_msec()
	var bf := HeightField.new()
	bf.generate(big)
	var gen_ms := Time.get_ticks_msec() - t0
	_expect(bf.lazy and bf.heights.is_empty() and gen_ms < 3000, "T93 lazy: 10-km-Feld in %d ms erzeugt, Gesamtarray leer (%d Werte)" % [gen_ms, bf.heights.size()])
	# Gelaendekacheln folgen der Kamera
	var ch := bf.chunks
	ch.load_r = 600.0
	ch.unload_r = 700.0
	ch.update_lazy(Vector3(-3500, 0, -3500), -1)
	var near_a := ch._lazy_tiles.size()
	var corner_a := ch._lazy_tiles.has(Vector2i(ch.tiles_x - 1, ch.tiles_x - 1))
	var first_key: Vector2i = ch._lazy_tiles.keys()[0]
	ch.update_lazy(Vector3(3500, 0, 3500), -1)
	_expect(near_a >= 15 and near_a < 60 and not corner_a and not ch._lazy_tiles.has(first_key) and ch._lazy_tiles.size() >= 15, "T93 lazy: Gelaendekacheln folgen der Kamera (%d bei A, %d bei B, alte Kachel %s entladen)" % [near_a, ch._lazy_tiles.size(), str(first_key)])
	var h1 := bf.height_at(4321.0, -3987.0)
	var h2 := bf.height_at(4321.0, -3987.0)
	var spawn := bf.find_spawn()
	_expect(h1 == h2 and h1 > -1.0 and bf.height_at(spawn.x, spawn.y) >= bf.water_level + 4.0, "T93 lazy: Hoehe stabil, Spawn %s auf Land (%.1f m ueber dem Meer)" % [str(spawn), bf.height_at(spawn.x, spawn.y) - bf.water_level])
	print("INFO T93.3: lazy gegen Gesamtfeld max. %.6f m (Einzelabfragen %.6f), Wasserstand Stichprobe %+.2f m daneben, 10-km-Feld in %d ms, Cache %d Kacheln" % [worst, worst_pt, dm, gen_ms, bf._tiles_h.size()])
	bf.free()


## T95: Speichern/Laden in der 10-km-Welt (Lazy-Hoehenfeld + Kachelvegetation): Spieler 3 km vom Start, 20 Knoten geerntet, 5 Module gebaut,
## dazu Erntezustand in einer NICHT geladenen Kachel; Rundlauf in eine neue Welt, in der anfangs nur die Kacheln am Start geladen sind.
func _big_world() -> Dictionary:
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"archipel_gross")
	cfg.world_seed = 1337
	var f := _field_from(cfg)
	var t := _tiled_veg(f, [] as Array[Vector3])
	var v: Vegetation = t["v"]
	var inv := Inventory.new()
	var g := Gathering.new()
	g.setup(v, inv)
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	var pl := PlayerController.new()
	pl.setup(f, v)
	return {"cfg": cfg, "f": f, "v": v, "fl": t["fl"], "inv": inv, "g": g, "b": b, "pl": pl, "tod": TimeOfDay.new()}

func _test_t95_big_world_save() -> void:
	var a := _big_world()
	var f: HeightField = a["f"]
	var v: Vegetation = a["v"]
	var g: Gathering = a["g"]
	var inv: Inventory = a["inv"]
	var b: Builder = a["b"]
	# flacher Landpunkt ~3 km vom Start
	var spot := Vector2.ZERO
	var found := false
	for r in range(0, 1500, 40):
		for k in 24:
			var x := 3000.0 + cos(k / 24.0 * TAU) * r
			var z := -1500.0 + sin(k / 24.0 * TAU) * r
			x = snappedf(x, 2.0)
			z = snappedf(z, 2.0)
			var ok := f.height_at(x, z) > f.water_level + 5.0
			for dx in range(0, 12, 2):
				for dz in range(0, 8, 2):
					ok = ok and absf(f.height_at(x + dx, z + dz) - f.height_at(x, z)) < 0.8 and f.height_at(x + dx, z + dz) > f.water_level + 4.0
			if ok:
				spot = Vector2(x, z)
				found = true
				break
		if found:
			break
	_expect(found and spot.length() > 2500.0, "T95: Bauplatz 3 km vom Start gefunden %s (%.0f m)" % [str(spot), spot.length()])
	var pl: PlayerController = a["pl"]
	pl.place_at(spot.x, spot.y)
	pl.yaw = 0.75
	v.update_tiles(pl.position, true)
	var far_tiles := v.loaded_tiles().size()
	inv.add(&"wood", 50)
	inv.add(&"stone", 40)
	inv.add(&"fiber", 40)
	var aim := Vector3(spot.x, f.height_at(spot.x, spot.y), spot.y)
	var placed := 0
	for q in 3:
		var at := aim + Vector3(4.0 * q, 0, 0)
		at.y = f.height_at(at.x, at.z)
		placed += 1 if b.place(&"floor", at, 0) >= 0 else 0
	for q in 2:
		var at := aim + Vector3(4.0 * q, 0.3, 2.0)
		placed += 1 if b.place(&"wall", at, 1) >= 0 else 0
	_expect(placed == 5, "T95: 5 Module gebaut (%d)" % placed)
	# 20 Knoten in Spielernaehe ernten
	var near: Array[int] = []
	for id in g.kinds.size():
		if g.kinds[id] != &"" and g.positions[id].distance_to(pl.position) < 120.0:
			near.append(id)
	var picked := {}
	for id in near:
		if picked.size() >= 20:
			break
		inv.items = {&"wood": 10, &"stone": 10, &"fiber": 10}
		if g.harvest_id(id) >= 0:
			picked[g.keys[id]] = true
	g.advance(12.0)
	inv.items = {&"wood": 17, &"stone": 9, &"fiber": 3}
	# dazu: Knoten am Start ernten und deren Kachel ENTLADEN (Zustand in nicht geladener Kachel)
	v.update_tiles(Vector3(0, 0, 0), true)
	var start_picked := {}
	for id in g.kinds.size():
		if start_picked.size() >= 5:
			break
		if g.kinds[id] != &"" and g.positions[id].distance_to(Vector3.ZERO) < 100.0:
			inv.items = {}
			if g.harvest_id(id) >= 0:
				start_picked[g.keys[id]] = true
	g.advance(8.0)
	v.update_tiles(pl.position, true)   # Start-Kacheln liegen > 950 m entfernt: entladen
	var parked := 0
	for key in start_picked:
		parked += 1 if g._parked.has(key) else 0
	_expect(picked.size() == 20 and start_picked.size() == 5 and parked == 5, "T95: 20 Knoten geerntet, 5 weitere am Start in entladener Kachel geparkt (%d)" % parked)
	inv.items = {&"wood": 17, &"stone": 9, &"fiber": 3}
	pl.position = Vector3(spot.x + 1.3, f.height_at(spot.x + 1.3, spot.y + 0.7) + 0.0, spot.y + 0.7)
	var d1 := Savegame.capture(a["cfg"], pl, a["tod"], inv, b, g)
	var text := Savegame.to_text(d1)
	var parsed := Savegame.parse(text)
	_expect(parsed["ok"] and parsed["data"]["gathering"]["regrow_keys"].size() == 25, "T95: Spielstand traegt 25 Nachwuchs-Eintraege (%d)" % (parsed["data"]["gathering"]["regrow_keys"].size() if parsed["ok"] else -1))
	_expect(Savegame.gen_mismatch(parsed["data"], a["cfg"]) == "" and int(parsed["data"]["gen"]["size_m"]) == 10000, "T95: Weltform 10 km im Spielstand")
	# neue Welt: anfangs nur Start-Kacheln geladen (wie beim Programmstart), dann Spielstand, dann Kacheln am Spieler
	var c := _big_world()
	var cv: Vegetation = c["v"]
	var cg: Gathering = c["g"]
	var t0 := Time.get_ticks_msec()
	var err := Savegame.apply(parsed["data"], c["pl"], c["tod"], c["inv"], c["b"], cg)
	cv.update_tiles((c["pl"] as PlayerController).position, true)
	var apply_ms := Time.get_ticks_msec() - t0
	_expect(err == "", "T95: apply in grosser Welt ('%s')" % err)
	var cpl: PlayerController = c["pl"]
	_expect(cpl.position.distance_to(pl.position) <= 0.5, "T95: Position auf %.3f m genau" % cpl.position.distance_to(pl.position))
	_expect((c["inv"] as Inventory).items == inv.items, "T95: Inventar identisch %s" % str((c["inv"] as Inventory).items))
	var cb: Builder = c["b"]
	var same_pieces := cb.pieces.size() == 5
	for i in mini(cb.pieces.size(), b.pieces.size()):
		same_pieces = same_pieces and cb.pieces[i]["id"] == b.pieces[i]["id"] and cb.pieces[i]["pos"].is_equal_approx(b.pieces[i]["pos"]) and cb.pieces[i]["rot"] == b.pieces[i]["rot"]
	_expect(same_pieces, "T95: 5 Module identisch (%d)" % cb.pieces.size())
	var back := {}
	var left_ok := true
	for i in cg.kinds.size():
		if cg.kinds[i] != &"" and cg.regrow_at[i] > 0.0:
			back[cg.keys[i]] = true
			left_ok = left_ok and cg.regrow_at[i] - cg.clock <= Gathering.RESPAWN_S - 8.0 + 0.01 and cg.regrow_at[i] - cg.clock > 0.0
	_expect(back.size() == 20 and cg._parked.size() == 5, "T95: 20 Knoten am Spieler im Nachwuchs, 5 am Start geparkt (%d / %d)" % [back.size(), cg._parked.size()])
	# Start-Kachel spaeter laden: die 5 wachsen weiter nach (Restzeit), wenn sie noch nicht fertig sind
	cv.update_tiles(Vector3(0, 0, 0), true)
	var late := 0
	for key in start_picked:
		var id := cg.id_of_key(key)
		if id >= 0 and cg.regrow_at[id] > cg.clock:
			late += 1
	var still_parked := 0
	for key in start_picked:
		still_parked += 1 if cg._parked.has(key) else 0
	_expect(late == 5 and still_parked == 0 and cg._parked.size() == 20, "T95: spaeter geladene Kachel: 5 Knoten wachsen nach (%d), die 20 am (jetzt entladenen) Spieler bleiben geparkt (%d)" % [late, cg._parked.size()])
	cv.update_tiles(cpl.position, true)
	var back3 := 0
	for i in cg.kinds.size():
		back3 += 1 if cg.kinds[i] != &"" and cg.regrow_at[i] > cg.clock and picked.has(cg.keys[i]) else 0
	_expect(back3 == 20 and cg._parked.size() == 5, "T95: Rueckkehr zum Spieler: die 20 wachsen weiter nach (%d), Start-Knoten wieder geparkt (%d)" % [back3, cg._parked.size()])
	cv.update_tiles(Vector3(0, 0, 0), true)
	cg.advance(Gathering.RESPAWN_S)
	var all_ready := true
	for i in cg.kinds.size():
		all_ready = all_ready and (cg.kinds[i] == &"" or cg.regrow_at[i] == 0.0)
	_expect(all_ready, "T95: nach Ablauf der Zeit alle Knoten wieder bereit")
	# Erneut erfasst: der Spielstand der geladenen Welt ist wieder gueltig (kein Verlust beim Weiterreichen)
	var d3 := Savegame.parse(Savegame.to_text(Savegame.capture(c["cfg"], cpl, c["tod"], c["inv"], cb, cg)))
	_expect(d3["ok"], "T95: erneutes Speichern moeglich")
	print("INFO T95: %d Vegetationskacheln am Spieler (3 km vom Start), 20+5 Nachwuchs-Knoten, 5 Module, Laden+Kacheln %d ms" % [far_tiles, apply_ms])

# ---------------------------------------------------------------- T37 Tech-Tree im Panel

func _text_of(ui: GameUi, node_name: String) -> String:
	var n := ui._panel.find_child(node_name, true, false)
	return (n as Label).text if n is Label else "<fehlt: %s>" % node_name

## IDs der Rezepte im Block `const ALL` von data/recipes.gd (Zeilen mit zwei Tabs Einrueckung: `\t\t"id": &"name"`), direkt aus der Quelldatei.
func _recipe_ids_from_source() -> Array:
	var ids := []
	var f := FileAccess.open("res://data/recipes.gd", FileAccess.READ)
	if f == null:
		return ids
	var txt := f.get_as_text()
	var a := txt.find("const ALL := [")
	var b := txt.find("static var extra", a)
	var re := RegEx.new()
	re.compile("(?m)^\\t\\t\"id\": &\"(\\w+)\"")
	for m in re.search_all(txt.substr(a, b - a)):
		ids.append(m.get_string(1))
	return ids

func _row_names(ui: GameUi, stage: int) -> Array:
	var col := ui._rows_box.find_child("Stage_%d" % stage, false, false)
	var out := []
	if col != null:
		for c in col.find_children("Row_*", "Button", true, false):   # T45: dichte Stufen liegen in einem Grid unter der Spalte
			out.append(str(c.name))
	return out

## Name der Stufen-Spalte ("Stage_n"), in der ein Knoten liegt ("" ausserhalb).
func _stage_name(n: Node) -> String:
	while n != null:
		if str(n.name).begins_with("Stage_"):
			return str(n.name)
		n = n.get_parent()
	return ""

func _test_techtree_input() -> void:
	await process_frame
	root.size = Vector2i(1280, 720)
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var ru: Ruins = a["r"]
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var rig := _input_rig(f, ox, oz + 4.0)
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.player = player
	b.auto_animate = false
	b.active = false
	var inv := b.inventory
	inv.items = {&"wood": 40, &"stone": 40, &"fiber": 40}
	var pois := Pois.new()
	root.add_child(pois)
	pois.setup(f, ru)
	pois.player = player
	b.funde = pois.funde
	var ui := GameUi.new()
	root.add_child(ui)
	ui.setup(inv, b, player, null)
	ui.pois = pois
	ui.mouse_captured = true
	ui.hide_missing_plans = false   # T195: dieser Test prueft das Layout aller Stufen; das Ausblenden fehlender Plaene prueft der Abschnitt am Ende
	player.position = Vector3(ox, h, oz + 4.0)
	await _settle()
	# --- Tab oeffnet; Gruppen als Spalten in Stufenreihenfolge, sichtbar und von links nach rechts
	_press_key(KEY_TAB)
	await _settle(2)
	_expect(ui.panel_open and ui._panel_wrap.visible, "T37: Tab oeffnet das Panel nicht")
	var cols := ui._rows_box.get_children().map(func(c): return str(c.name))
	_expect(cols == ["Stage_0", "Stage_1", "Stage_2", "Stage_3", "Stage_4", "Stage_5", "Stage_6", "Stage_7", "Stage_8"], "T37: Spalten %s" % str(cols))   # T190: Stufe 6 Steinmetz, 7 Brunnenbauer   # T166: Stufe 8 = Trophaeen
	var titles := {0: "Stufe 0 - Von Anfang an", 1: "Stufe 1 - Werkbank", 2: "Stufe 2 - Verwitterter Plan", 3: "Stufe 3 - Alte Werkzeugkiste", 4: "Stufe 4 - Zimmermannsplan", 5: "Stufe 5 - Verwitterte Karte"}
	var last_x := -1.0
	var panel_rect := ui._panel.get_global_rect()
	for st in titles:
		var head := ui._panel.find_child("GroupHeader_%d" % st, true, false) as Label
		_expect(head != null and head.text == titles[st] and head.is_visible_in_tree(), "T37: Gruppenkopf %d: '%s'" % [st, head.text if head != null else "fehlt"])
		var hx := head.get_global_rect().position.x if head != null else -1.0
		var hy := head.get_global_rect().position.y if head != null else -1.0
		var order_key := hy * 10000.0 + hx   # T92: Stufen in 3 Spalten, Zeile fuer Zeile
		_expect(order_key > last_x and panel_rect.position.x <= hx and head.get_global_rect().end.x <= panel_rect.end.x, "T37: Gruppenkopf %d nicht in Leserichtung im Panel (x %.0f y %.0f)" % [st, hx, hy])
		last_x = order_key
	# --- Mitgliedschaft der Rezepte je Stufe (Knotennamen)
	_expect(_row_names(ui, 0) == ["Row_campfire", "Row_floor", "Row_wall", "Row_door", "Row_roof", "Row_doorleaf", "Row_workbench", "Row_bamboofloor", "Row_peatwall", "Row_bamboofence", "Row_lighthouse", "Row_lookout", "Row_raft"], "T37: Stufe 0: %s" % str(_row_names(ui, 0)))   # T446: Untergruppen Lichtquellen (Lagerfeuer) vor Bauen; alles baubar, also Quellreihenfolge je Gruppe; T353: Lagerfeuer von Anfang an; T373: der Topf ist kein Bauteil mehr (getragenes Gut)
	# T419: Stufe 1 aus der Quelle abgeleitet (alle Rezepte mit Freischaltung "werkbank", in Listenreihenfolge), nicht als feste Liste, die bei jedem neuen Bauteil verrottet.
	# Untergrenze: die zwoelf bekannten Eintraege muessen weiter in Stufe 1 stehen.
	var stage1_src: Array = []
	for r in Recipes.list():
		if r["unlock"]["art"] == &"werkbank":
			stage1_src.append("Row_%s" % str(r["id"]))
	# T446: Untergruppen in fester Reihenfolge (Feld cat im Rezept); Stufe 1 ist hier gesperrt (keine Werkbank), also nichts baubar: je Gruppe Quellreihenfolge
	var cat_order := [&"moebel", &"landwirtschaft", &"lichtquellen", &"bauen", &"sonstiges"]
	var stage1_grouped: Array = []
	for cat in cat_order:
		for r in Recipes.list():
			if r["unlock"]["art"] == &"werkbank" and StringName(r.get("cat", &"")) == cat:
				stage1_grouped.append("Row_%s" % str(r["id"]))
	stage1_src = stage1_grouped
	var stage1_ui := _row_names(ui, 1)
	var stage1_min := ["Row_stonefloor", "Row_stonewall", "Row_ladder", "Row_torch", "Row_table", "Row_chair", "Row_beehive", "Row_candle", "Row_window", "Row_ceiling", "Row_ceiling_hole", "Row_smelter"]
	var stage1_missing := stage1_min.filter(func(n): return not stage1_ui.has(n))
	_expect(stage1_ui == stage1_src and stage1_missing.is_empty() and stage1_ui.size() >= 12, "T37: Stufe 1: %s (Quelle %s, fehlt %s)" % [str(stage1_ui), str(stage1_src), str(stage1_missing)])
	_expect(_row_names(ui, 2) == ["Row_towerwall", "Row_slateroof", "Row_slateridge", "Row_stonepost", "Row_crenel", "Row_archwindow", "Row_stonestep", "Row_glider"] and _row_names(ui, 3) == ["Row_timberwall", "Row_slantwall"], "T37: Stufe 2/3: %s / %s" % [str(_row_names(ui, 2)), str(_row_names(ui, 3))])
	# --- Grundtexte ueber Knotennamen (nicht ueber Pixel)
	_expect(_text_of(ui, "Reason_floor") == "Baubar" and _text_of(ui, "Reason_workbench") == "Baubar", "T37: Stufe-0-Karten: '%s'" % _text_of(ui, "Reason_floor"))
	for id in [&"stonefloor", &"stonewall", &"ladder", &"torch", &"window"]:
		_expect(_text_of(ui, "Reason_%s" % id) == "Gesperrt: Werkbank noetig", "T37: %s ohne Werkbank: '%s'" % [id, _text_of(ui, "Reason_%s" % id)])
	for id in [&"towerwall", &"slateroof"]:
		_expect(_text_of(ui, "Reason_%s" % id) == "Gesperrt: Fundstueck fehlt: Verwitterter Plan", "T37: %s: '%s'" % [id, _text_of(ui, "Reason_%s" % id)])
	for id in [&"timberwall", &"slantwall"]:
		_expect(_text_of(ui, "Reason_%s" % id) == "Gesperrt: Fundstueck fehlt: Alte Werkzeugkiste", "T37: %s: '%s'" % [id, _text_of(ui, "Reason_%s" % id)])
	_expect(_text_of(ui, "GroupStatus_0") == "frei" and _text_of(ui, "GroupStatus_1") == "Werkbank noetig" and _text_of(ui, "GroupStatus_2") == "Fundstueck fehlt: Verwitterter Plan" and _text_of(ui, "GroupStatus_3") == "Fundstueck fehlt: Alte Werkzeugkiste", "T37: Gruppenzustaende %s | %s | %s | %s" % [_text_of(ui, "GroupStatus_0"), _text_of(ui, "GroupStatus_1"), _text_of(ui, "GroupStatus_2"), _text_of(ui, "GroupStatus_3")])
	_expect(_text_of(ui, "FundCount") == "Fundstuecke: 0/%d" % Funde.ALL.size() + "", "T37: Fundzaehler '%s'" % _text_of(ui, "FundCount"))
	# grau: gesperrte Namen gedaempft, freie hell
	var nl := ui._panel.find_child("Name_stonefloor", true, false) as Label
	var nf := ui._panel.find_child("Name_floor", true, false) as Label
	_expect(nl.get_theme_color("font_color") == GameUi.COL_DIM and nf.get_theme_color("font_color") == GameUi.COL_TEXT, "T37: gesperrte Eintraege nicht grau")
	# --- Tastatur ueber die Spalten: Rechts springt in die naechste Stufe (Fokus liegt auf der gewaehlten Karte)
	var f0 := ui.get_viewport().gui_get_focus_owner()
	_expect(f0 != null and f0.name == "Row_floor", "T37: Fokus startet nicht auf der gewaehlten Karte (%s)" % str(f0.name if f0 != null else "-"))
	_press_key(KEY_RIGHT)
	await _settle(1)
	var f1 := ui.get_viewport().gui_get_focus_owner()
	_expect(f1 != null and _stage_name(f1) == "Stage_1", "T37: Pfeil rechts: Fokus in %s statt Stufe 1" % (_stage_name(f1) if f1 != null else "-"))
	_press_key(KEY_DOWN)
	await _settle(1)
	var f2 := ui.get_viewport().gui_get_focus_owner()
	_expect(f2 != null and _stage_name(f2) == "Stage_1" and f2 != f1, "T37: Pfeil runter bleibt nicht in der Spalte")
	_press_key(KEY_ESCAPE)
	await _settle(2)
	# --- Werkbank bauen und in die Naehe: Stufe 1 und ihr Kopf kippen auf frei, solange das Panel offen ist
	_expect(b.place(&"workbench", Vector3(ox, h, oz), 0) > 0, "T37: Werkbank nicht gesetzt (%s)" % b.message)
	_press_key(KEY_TAB)
	await _settle(2)
	_expect(_text_of(ui, "Reason_stonefloor") == "Baubar" and _text_of(ui, "GroupStatus_1") == "frei", "T37: Stufe 1 mit Werkbank: '%s' / '%s'" % [_text_of(ui, "Reason_stonefloor"), _text_of(ui, "GroupStatus_1")])
	player.position = Vector3(ox, h, oz - 20.0)   # ausserhalb 8 m (flache Richtung)
	await _settle(3)
	_expect(_text_of(ui, "Reason_stonefloor") == "Gesperrt: Werkbank noetig" and _text_of(ui, "GroupStatus_1") == "Werkbank noetig", "T37: Stufe 1 wieder gesperrt: '%s'" % _text_of(ui, "Reason_stonefloor"))
	_press_key(KEY_ESCAPE)
	await _settle(2)
	# --- Fundstueck per E (Panel zu), Panel wieder auf: Stufe 2 frei, Zaehler 1/2, Stufe 3 weiter gesperrt
	player.global_position = ru.sites[0]["relic"] + Vector3(0.5, -1.2, 0)
	_press_key(KEY_E)
	_expect(pois.funde.size() == 1, "T37: Fundstueck nicht aufgenommen")
	_press_key(KEY_TAB)
	await _settle(2)
	_expect(_text_of(ui, "FundCount") == "Fundstuecke: 1/%d" % Funde.ALL.size() and _text_of(ui, "Reason_towerwall") == "Baubar" and _text_of(ui, "GroupStatus_2") == "frei", "T37: nach dem Plan: '%s' '%s' '%s'" % [_text_of(ui, "FundCount"), _text_of(ui, "Reason_towerwall"), _text_of(ui, "GroupStatus_2")])
	_expect(_text_of(ui, "Reason_timberwall") == "Gesperrt: Fundstueck fehlt: Alte Werkzeugkiste" and _text_of(ui, "GroupStatus_3") == "Fundstueck fehlt: Alte Werkzeugkiste", "T37: Stufe 3 nach dem Plan")
	_expect((ui._panel.find_child("Name_towerwall", true, false) as Label).get_theme_color("font_color") == GameUi.COL_TEXT, "T37: freigeschaltete Karte weiter grau")
	# --- Klick auf die freigeschaltete Karte waehlt sie (Mausklick an der Bildschirmposition)
	var card: Button = ui._row_buttons[&"towerwall"]
	ui._scroll.ensure_control_visible(card)
	await _settle(2)
	_click_at(card.get_global_rect().get_center())
	await _settle(2)
	_expect(b.selected == &"towerwall" and b.active and not ui.panel_open, "T37: Klick auf die Karte: gewaehlt %s, offen %s" % [b.selected, ui.panel_open])
	# --- T195: fehlende Plaene ausgeblendet (Verwitterter Plan gefunden, Werkzeugkiste/Zimmermannsplan/Karte fehlen): keine Zeile, keine Gruppe
	ui.hide_missing_plans = true   # T383: Stage_7 (Wissen) ist kein Plan und bleibt sichtbar
	ui.open_panel()
	await _settle(2)
	var cols195 := ui._rows_box.get_children().map(func(c): return str(c.name))
	_expect(cols195 == ["Stage_0", "Stage_1", "Stage_2", "Stage_7", "Stage_8"] and ui._panel.find_child("Row_timberwall", true, false) == null and ui._panel.find_child("Row_stairs", true, false) == null, "T195: Spalten ohne fehlende Plaene %s" % str(cols195))
	ui.close_panel()
	ui.queue_free()
	pois.queue_free()
	player.queue_free()
	b.queue_free()


## T40: Gras-Schritte weicher. Vorher-Werte (Stand T39, gemessen mit tools/step_check.gd):
## Gras hf=0.07193 (Energieanteil > 4 kHz), Anschlag 5,2 ms; Sand/Fels/Wasser per Hash festgenagelt.
func _test_step_grass_soft() -> void:
	var sc = load("res://tools/step_check.gd")
	var hf := 0.0
	var cg := 0.0
	var cr := 0.0
	for v in Sfx.STEP_VARIANTS:
		var g := Sfx.step(&"grass", v)
		var spg: Array = sc.spectrum(g)
		hf += spg[0]
		cg += spg[1]
		cr += sc.spectrum(Sfx.step(&"rock", v))[1]
		_expect(sc.attack_ms(g) >= 20.0, "T40: Gras-Anschlag Variante %d nur %.1f ms" % [v, sc.attack_ms(g)])
	hf /= float(Sfx.STEP_VARIANTS)
	_expect(hf <= 0.07193 * 0.6, "T40: Gras-Hoehenanteil %.5f nicht >= 40 %% unter 0.07193" % hf)
	_expect(cg < cr, "T40: Gras-Schwerpunkt nicht unter Fels")
	var expect := {&"sand": 40830490338753, &"rock": 50114508842912, &"water": 34390253200305}
	for surf in expect:
		var h := 0
		for v in Sfx.STEP_VARIANTS:
			h = h * 31 + hash(Sfx.step(surf, v))
		_expect(h == expect[surf], "T40: %s-Schritt hat sich geaendert" % surf)
	print("INFO T40: Gras hf=%.5f (vorher 0.07193), Schwerpunkt %.0f Hz < Fels %.0f Hz" % [hf, cg / 4.0, cr / 4.0])


## T43: Bodenplatte blendet Fern-Gras, Nah-Gras und Blumen in ihrer Grundflaeche (+ Rand) aus; Abriss bringt sie zurueck.
func _test_floor_clears_grass() -> void:
	var f := _field(1337)
	var veg := Vegetation.new()
	veg.build(f)
	var fl := Flowers.new()
	fl.build(f)
	var inv := Inventory.new()
	inv.add(&"wood", 20)
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	b.footprint_changed.connect(func(d: Rect2):
		var rs := b.floor_rects()
		veg.apply_blocked(rs, d)
		fl.apply_blocked(rs, d))
	_expect(fl.xf.size() > 100 and veg.grass_xf.size() > 100, "T43: Testwelt ohne Blumen/Gras")
	var o := fl.xf[fl.xf.size() / 2].origin   # Platte mitten in ein Blumenbeet
	# Nah-Gras um diese Stelle erzeugen, dabei Zaehler vor dem Bauen
	veg.follow = null
	veg.update_near_grass(o)
	var near_before := veg.near_xf.size()
	var near_pos: Array[Vector2] = []
	for t in veg.near_xf:
		near_pos.append(Vector2(t.origin.x, t.origin.z))
	var aim := Vector3(o.x, f.height_at(o.x, o.z), o.z)
	var uid := b.place(&"floor", aim, 0)
	_expect(uid >= 0, "T43: Boden nicht setzbar (%s)" % b.message)
	var rects := b.floor_rects()
	_expect(rects.size() == 1, "T43: %d Rechtecke statt 1" % rects.size())
	var rect: Rect2 = rects[0]
	_expect(rect.size.x > 2.0, "T43: Rechteck zu klein %s" % str(rect))
	# Soll-Zaehlung unabhaengig vom Builder-Zustand: Instanzen im Rechteck
	var want_far := 0
	for t in veg.grass_xf:
		if rect.has_point(Vector2(t.origin.x, t.origin.z)):
			want_far += 1
	var want_fl := 0
	for t in fl.xf:
		if rect.has_point(Vector2(t.origin.x, t.origin.z)):
			want_fl += 1
	_expect(want_fl > 0, "T43: kein Blumenbeet unter dem Boden (Test aussagelos)")
	_expect(fl.hidden_count() == want_fl, "T43: Blumen ausgeblendet %d, im Bereich %d" % [fl.hidden_count(), want_fl])
	_expect(veg.hidden_far_count() == want_far, "T43: Fern-Gras ausgeblendet %d, im Bereich %d" % [veg.hidden_far_count(), want_far])
	# Nah-Gras: nach dem Setzen darf in dem Rechteck nichts mehr stehen
	veg.update_near_grass(o)
	var near_in := 0
	for t in veg.near_xf:
		if rect.has_point(Vector2(t.origin.x, t.origin.z)):
			near_in += 1
	var near_was := 0
	for q in near_pos:
		if rect.has_point(q):
			near_was += 1
	_expect(near_was > 0, "T43: kein Nah-Gras unter dem Boden (Test aussagelos)")
	_expect(near_in == 0, "T43: %d Nah-Halme stehen im Boden (vorher %d)" % [near_in, near_was])
	# Rand: eine Instanz knapp ausserhalb der Platte (> Rand) bleibt sichtbar
	var plate := Rect2(rect.position + Vector2.ONE * Builder.FOOTPRINT_MARGIN, rect.size - Vector2.ONE * 2.0 * Builder.FOOTPRINT_MARGIN)
	_expect(is_equal_approx(rect.size.x - plate.size.x, 0.6), "T43: Rand nicht 0,3 m")
	var outside_hidden := false
	for k in fl.xf.size():
		var p2 := Vector2(fl.xf[k].origin.x, fl.xf[k].origin.z)
		if fl._hidden.has(k) and not rect.has_point(p2):
			outside_hidden = true
	_expect(not outside_hidden, "T43: Blume ausserhalb des Bodens ausgeblendet")
	# Abriss: alles wieder da
	_expect(b.remove(uid), "T43: Abriss fehlgeschlagen")
	_expect(fl.hidden_count() == 0 and veg.hidden_far_count() == 0, "T43: nach Abriss noch ausgeblendet (%d / %d)" % [fl.hidden_count(), veg.hidden_far_count()])
	veg.update_near_grass(o + Vector3(100, 0, 0))
	veg.update_near_grass(o)
	_expect(veg.near_xf.size() == near_before, "T43: Nah-Gras nach Abriss %d statt %d" % [veg.near_xf.size(), near_before])
	# Laden eines Spielstands mit Boden blendet ebenfalls aus
	var uid2 := b.place(&"floor", aim, 0)
	var saved := b.pieces.duplicate(true)
	var nu := b._next_uid
	b.restore([] as Array[Dictionary], nu)
	_expect(fl.hidden_count() == 0, "T43: restore leer blendet noch aus")
	var arr: Array[Dictionary] = []
	arr.assign(saved)
	b.restore(arr, nu)
	_expect(fl.hidden_count() == want_fl and uid2 >= 0, "T43: restore mit Boden: %d statt %d ausgeblendet" % [fl.hidden_count(), want_fl])
	print("INFO T43: Boden %s: Fern-Gras %d, Blumen %d, Nah-Gras %d (vorher im Bereich) entfernt; nach Abriss 0 ausgeblendet, Nah-Gras wieder %d" % [str(rect), want_far, want_fl, near_was, veg.near_xf.size()])


## T44: Tisch und Stuhl: Rezepte, Kosten, Stufe 1 (Werkbank), Drehung, Kollision (Hindernis, aber umgehbar).
func _test_furniture() -> void:
	var f := _field(1337)
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var inv := Inventory.new()
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	for id in [&"table", &"chair"]:
		var r := Recipes.find(id)
		_expect(not r.is_empty() and Recipes.valid(r) and r["place"] == &"free" and not Recipes.walkable(r), "T44: %s ungueltig/begehbar" % id)
		_expect(r["unlock"] == {"art": &"werkbank"}, "T44: %s nicht Stufe 1 (Werkbank)" % id)
	_expect(Recipes.find(&"table")["cost"] == {&"wood": 6} and Recipes.find(&"chair")["cost"] == {&"wood": 3}, "T44: Kosten Tisch/Stuhl")
	inv.items = {&"wood": 40, &"stone": 10}
	_expect(b.place(&"table", Vector3(ox + 6.0, h, oz), 0) < 0 and b.message == "Werkbank noetig", "T44: Tisch ohne Werkbank: '%s'" % b.message)
	var ub := b.place(&"workbench", Vector3(ox, h, oz), 0)
	_expect(ub > 0, "T44: Werkbank (%s)" % b.message)
	inv.items = {&"wood": 40}
	var tp := Vector3(ox + 3.0, h, oz + 3.0)
	var ut := b.place(&"table", tp, 0)
	_expect(ut > 0 and inv.count(&"wood") == 34, "T44: Tisch baubar, Kosten 6 Holz (uid %d, Holz %d, %s)" % [ut, inv.count(&"wood"), b.message])
	var T: Vector3 = b.piece_by_uid(ut)["pos"]
	# zwei Staehle am Tisch, einer gedreht
	var uc1 := b.place(&"chair", Vector3(T.x - 0.5, h, T.z + 1.3), 0)
	var uc2 := b.place(&"chair", Vector3(T.x + 0.5, h, T.z - 1.3), 2)
	_expect(uc1 > 0 and uc2 > 0 and inv.count(&"wood") == 28, "T44: zwei Staehle, 3 Holz je Stuhl (Holz %d, %s)" % [inv.count(&"wood"), b.message])
	var c0: Array = Builder._world_boxes(Recipes.find(&"chair"), Vector3.ZERO, 0)[5]
	var c1: Array = Builder._world_boxes(Recipes.find(&"chair"), Vector3.ZERO, 1)[5]
	var back0: Vector3 = (c0[0] + c0[1]) * 0.5
	var back1: Vector3 = (c1[0] + c1[1]) * 0.5
	_expect(back0.z < -0.2 and absf(back1.x) > 0.2 and absf(back1.z) < 0.01 and absf(back0.distance_to(back1) - 0.22 * sqrt(2.0)) < 0.01, "T44: Stuhl-Lehne dreht nicht mit (%s -> %s)" % [str(back0), str(back1)])
	_expect(b.piece_by_uid(uc2)["rot"] == 2, "T44: Stuhl-Drehung nicht gespeichert")
	# Kollision: Punkt auf der Tischplatte wird hinausgeschoben, Punkt 1,5 m daneben bleibt, Spieler kommt vorbei
	var inside := Vector2(T.x + 0.2, T.z + 0.1)
	var out := b.push_out(inside, T.y, 0.3, 1.7, 0.5)
	_expect(inside.distance_to(out) > 0.2 and (absf(out.x - T.x) >= 0.8 + 0.3 - 0.01 or absf(out.y - T.z) >= 0.45 + 0.3 - 0.01), "T44: Tisch blockiert nicht (%s -> %s)" % [str(inside), str(out)])
	var beside := Vector2(T.x + 2.0, T.z + 0.0)
	_expect(b.push_out(beside, T.y, 0.3, 1.7, 0.5).is_equal_approx(beside), "T44: Tisch blockiert auch 1,2 m daneben")
	# laufend: von +x her in Richtung Tisch, Hindernis hält an; seitlich daran vorbei geht es durch
	var pos := Vector2(T.x + 3.0, T.z)
	for i in 120:
		pos.x -= 0.05
		pos = b.push_out(pos, T.y, 0.3, 1.7, 0.5)
	_expect(pos.x >= T.x + 0.8 + 0.3 - 0.01, "T44: Spieler laeuft durch den Tisch (x %.2f, Kante %.2f)" % [pos.x, T.x + 1.1])
	pos = Vector2(T.x + 3.0, T.z + 3.0)
	for i in 120:
		pos.x -= 0.05
		pos = b.push_out(pos, T.y, 0.3, 1.7, 0.5)
	_expect(pos.x < T.x - 1.0, "T44: Spieler kommt am Tisch nicht vorbei (x %.2f)" % pos.x)
	# Stuhlsitz blockiert ebenfalls
	var C: Vector3 = b.piece_by_uid(uc1)["pos"]
	var cp := b.push_out(Vector2(C.x + 0.05, C.z), C.y, 0.3, 1.7, 0.5)
	_expect(Vector2(C.x + 0.05, C.z).distance_to(cp) > 0.2, "T44: Stuhl blockiert nicht")
	# Abriss erstattet voll, Spielstand-Roundtrip behaelt Tisch und Drehung
	_expect(b.remove(uc2) and inv.count(&"wood") == 28 + 3, "T44: Stuhl-Abriss erstattet nicht (Holz %d)" % inv.count(&"wood"))
	print("INFO T44: Tisch 6 Holz, Stuhl 3 Holz (Stufe 1, Werkbank); Tischplatte %.2f x %.2f m, Hoehe %.2f m, Stuhl %.2f m" % [1.6, 0.9, Recipes.height(Recipes.find(&"table")), Recipes.height(Recipes.find(&"chair"))])


## T78: Kletterausruestung (Rezept, nur mit Verwitterter Karte) und Klettern: 55-Grad-Flanke ohne Ausruestung gesperrt, mit Ausruestung langsam machbar, > 65 Grad gesperrt.
func _ramp_field(slope: float) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.resolution = 64
	cfg.size_m = 126.0
	var f := _field_from(cfg)
	var n := cfg.resolution
	for j in n:
		for i in n:
			f.heights[j * n + i] = 100.0 + slope * maxf(0.0, (j - n * 0.5) * f.cell)   # steigt nach +z ab Kartenmitte
	f.water_level = -1000.0
	f.lake_map.lake_id.fill(-1)
	return f

func _climb(f: HeightField, with_gear: bool, seconds: float) -> Dictionary:
	var pl := PlayerController.new()
	pl.setup(f, null)
	pl.can_climb = with_gear
	pl.place_at(0.0, 0.0)
	pl.yaw = PI   # Blick nach +z (bergauf)
	var any_climb := false
	for i in int(seconds * 60.0):
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		any_climb = any_climb or pl.climbing
	var out := {"dz": pl.position.z, "y": pl.position.y, "climbed": any_climb}
	pl.free()
	return out

func _test_climbing() -> void:
	# Rezept: Tragewerkzeug, nur mit Verwitterter Karte, Kosten exakt
	var r := HandTool.recipe(&"climbing")
	_expect(HandTool.TOOLS[&"climbing"]["carry"] and r["cost"] == {&"stone": 3, &"fiber": 4, &"wood": 1} and Unlocks.stage(r) == 5, "T78: Rezept (Stufe %d, Kosten %s)" % [Unlocks.stage(r), str(r["cost"])])
	_expect(not Unlocks.check(r, {"funde": {}})["ok"] and Unlocks.check(r, {"funde": {}})["reason"] == "Fundstueck fehlt: Verwitterte Karte" and Unlocks.check(r, {"funde": {&"verwitterte_karte": true}})["ok"], "T78: Freischaltung")
	var flat := _climb(_ramp_field(0.0), false, 2.0)
	var walk_speed: float = (flat["dz"] - 0.0) / 2.0
	var gentle := _climb(_ramp_field(tan(deg_to_rad(40.0))), false, 2.0)
	var steep := tan(deg_to_rad(55.0))
	var no_gear := _climb(_ramp_field(steep), false, 2.0)
	var gear := _climb(_ramp_field(steep), true, 2.0)
	var wall := _climb(_ramp_field(tan(deg_to_rad(70.0))), true, 2.0)
	var edge := _climb(_ramp_field(tan(deg_to_rad(64.0))), true, 2.0)
	var gear_speed: float = gear["dz"] / 2.0
	_expect(gentle["dz"] / 2.0 > walk_speed * 0.6 and not gentle["climbed"], "T78: 40-Grad-Hang laeuft normal (%.2f m/s gegen %.2f)" % [gentle["dz"] / 2.0, walk_speed])
	_expect(absf(no_gear["dz"]) < 0.2 and not no_gear["climbed"], "T78: 55 Grad ohne Ausruestung nicht gesperrt (dz %.2f)" % no_gear["dz"])
	_expect(gear["climbed"] and gear["dz"] > 1.0 and gear_speed < walk_speed * 0.5 and gear_speed > walk_speed * 0.15, "T78: 55 Grad mit Ausruestung %.2f m/s (Laufen %.2f), dz %.1f" % [gear_speed, walk_speed, gear["dz"]])
	_expect(gear["y"] > 100.0 + 1.0, "T78: Spieler kam nicht hinauf (y %.2f)" % gear["y"])
	_expect(edge["climbed"] and edge["dz"] > 1.0, "T78: 64 Grad mit Ausruestung nicht kletterbar (dz %.2f)" % edge["dz"])
	_expect(absf(wall["dz"]) < 0.2 and not wall["climbed"], "T78: 70 Grad mit Ausruestung nicht gesperrt (dz %.2f)" % wall["dz"])
	# Wasser: kein Klettern (Ausruestung aendert nichts)
	var fw := _ramp_field(steep)
	var pw := PlayerController.new()
	pw.setup(fw, null)
	pw.can_climb = true
	pw.place_at(0.0, 0.0)
	pw.in_water = true
	var z0 := pw.position.z
	pw._move_horizontal(Vector2(0, 0.1))
	_expect(pw.position.z == z0 and not pw.climbing, "T78: Klettern im Wasser moeglich")
	pw.free()
	print("INFO T78: Laufen %.2f m/s, Klettern an 55 Grad %.2f m/s (Faktor %.2f, Ausdauer gibt es nicht), Grenze 65 Grad: 64 Grad geht (%.1f m in 2 s), 70 Grad nicht" % [walk_speed, gear_speed, gear_speed / walk_speed, edge["dz"]])

## T85/Fase: gleiche Polygonzahl wie BoxMesh, gleiche Huellkoerper, richtig herum (Vorderseite aussen), Normalen geneigt aber normiert; Module nutzen es.
func _test_bevel() -> void:
	var size := Vector3(4.0, 3.0, 0.25)
	var bm := BoxMesh.new()
	bm.size = size
	var ref := bm.get_mesh_arrays()
	var bv := Builder.bevel_box(size)
	var arr := bv.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	_expect(verts.size() == (ref[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() and idx.size() == (ref[Mesh.ARRAY_INDEX] as PackedInt32Array).size(), "Fase: Polygonzahl %d/%d gegen %d/%d" % [verts.size(), idx.size(), (ref[Mesh.ARRAY_VERTEX] as PackedVector3Array).size(), (ref[Mesh.ARRAY_INDEX] as PackedInt32Array).size()])
	_expect(bv.get_aabb().is_equal_approx(bm.get_aabb()), "Fase: Huellkoerper %s gegen %s" % [str(bv.get_aabb()), str(bm.get_aabb())])
	var wrong := 0
	var unit_bad := 0
	for t in range(0, idx.size(), 3):
		var a0 := verts[idx[t]]
		var cr := (verts[idx[t + 1]] - a0).cross(verts[idx[t + 2]] - a0)
		var mean_n := (norms[idx[t]] + norms[idx[t + 1]] + norms[idx[t + 2]])
		if cr.dot(mean_n) >= 0.0:
			wrong += 1   # Godot: Vorderseite = Uhrzeigersinn, geometrische Normale zeigt nach innen
	for n in norms:
		if absf(n.length() - 1.0) > 1e-4:
			unit_bad += 1
	var axis_aligned := 0
	for n in norms:
		if (absf(n.x) > 0.999 or absf(n.y) > 0.999 or absf(n.z) > 0.999):
			axis_aligned += 1
	_expect(wrong == 0 and unit_bad == 0 and axis_aligned == 0, "Fase: %d Dreiecke verkehrt, %d Normalen nicht normiert, %d unveraendert" % [wrong, unit_bad, axis_aligned])
	var f := _field(1337)
	var b := _builder(f)
	var node := b._make_node(Recipes.find(&"wall"), Color.WHITE, 1.0)
	var m0 := (node.get_child(0) as MeshInstance3D).mesh
	_expect(m0 is ArrayMesh and Builder.bevel, "Fase: Module nutzen die Fase nicht (%s)" % m0.get_class())
	node.free()
	Builder.bevel = false
	var node2 := b._make_node(Recipes.find(&"wall"), Color.WHITE, 1.0)
	_expect((node2.get_child(0) as MeshInstance3D).mesh is BoxMesh, "Fase: Vergleichsschalter wirkt nicht")
	node2.free()
	Builder.bevel = true

## T89: Tuer reagiert sofort (Zustand im selben Aufruf), Zielkegel (4 m, 20 Grad, beide Seiten), Sperrzeit 0,4 s, Knauf (ein Mesh).
func _test_door_press() -> void:
	var f := _field(1337)
	var sq := _flat_square(f)
	var ox := snappedf(sq.x, 2.0)
	var oz := snappedf(sq.y, 2.0)
	var h := f.height_at(ox, oz)
	var b := _builder(f)
	b.inventory.items = {&"wood": 80, &"fiber": 10}
	var uw := b.place(&"wall", Vector3(ox, h, oz), 0)
	var ud := b.place(&"door", Vector3(ox, h, oz), 0)
	var ul := b.place(&"doorleaf", Vector3(ox, h, oz), 0)
	_expect(uw > 0 and ul > 0, "T89: Tuer aufgebaut (%s)" % b.message)
	var dp: Vector3 = b.piece_by_uid(ul)["pos"]
	# 1) Zustand im selben Aufruf, Kollision folgt ohne Animation
	_expect(not bool(b.piece_by_uid(ul).get("open", false)), "T89: Tuer startet offen")
	var closed_box: Dictionary = b.boxes_of(b.piece_by_uid(ul)).back()
	var pressed := b.press_door(ul)
	var now_open := bool(b.piece_by_uid(ul).get("open", false))
	var open_box: Dictionary = b.boxes_of(b.piece_by_uid(ul)).back()
	_expect(pressed and now_open and open_box != closed_box, "T89: Zustand nicht im selben Aufruf (offen %s, Kollisionsbox gewechselt %s)" % [now_open, open_box != closed_box])
	_expect(is_zero_approx(float(b.door_angle(ul))), "T89: Drehung springt statt zu animieren (Winkel %.2f direkt nach dem Druck)" % float(b.door_angle(ul)))   # Zustand sofort, Winkel nur Optik
	# 2) Sperrzeit: Doppeldruck im Abstand 0,1 s schaltet einmal, nach 0,4 s wieder
	b.advance_doors(0.1)
	var second := b.press_door(ul)
	_expect(not second and bool(b.piece_by_uid(ul).get("open", false)), "T89: zweiter Druck nach 0,1 s schaltet zurueck")
	b.advance_doors(0.35)
	var third := b.press_door(ul)
	_expect(third and not bool(b.piece_by_uid(ul).get("open", false)), "T89: Druck nach 0,45 s schaltet nicht")
	b.advance_doors(0.5)
	# 3) Zielkegel: 4 m und 20 Grad neben der Mitte, von vorn und hinten
	var center := dp + Vector3(0, 1.5, 0)
	var seen := []
	for side in [1.0, -1.0]:
		var cam := center + Vector3(0.0, 0.2, 4.0 * side)
		var to_c := (center - cam).normalized()
		for dev in [0.0, 20.0, -20.0, 24.0]:
			var dir := to_c.rotated(Vector3.UP, deg_to_rad(dev))
			seen.append(Aim.resolve(cam, dir, null, b)["kind"] == &"door")
	_expect(seen.all(func(x): return x), "T89: Tuer aus 4 m / bis 24 Grad nicht zielbar %s" % str(seen))
	var cam2 := center + Vector3(0.0, 0.2, 4.0)
	var to2 := (center - cam2).normalized()
	_expect(Aim.resolve(cam2, to2.rotated(Vector3.UP, deg_to_rad(30.0)), null, b)["kind"] != &"door", "T89: Tuer bei 30 Grad zielbar")
	var cam_far := center + Vector3(0.0, 0.2, 6.0)
	_expect(Aim.resolve(cam_far, (center - cam_far).normalized(), null, b)["kind"] != &"door", "T89: Tuer aus 6 m zielbar")
	# verdeckt: ein Modul zwischen Kamera und Tuer
	b.inventory.items = {&"wood": 80, &"fiber": 10}
	var occ := b.place(&"wall", Vector3(dp.x, dp.y, dp.z + 2.0), 0)
	var behind := Aim.resolve(cam2, to2, null, b)
	_expect(occ > 0 and behind["kind"] != &"door", "T89: Tuer durch eine Wand zielbar (%s, %s)" % [str(behind["kind"]), b.message])
	# 4) Knauf: ein zusaetzliches Mesh am Blatt, ragt auf beiden Seiten heraus
	var leaf := (b._nodes[ul] as Node3D).get_node("Leaf") as Node3D
	var meshes := leaf.get_children().filter(func(c): return c is MeshInstance3D)
	var knob := leaf.get_node_or_null("Knob") as MeshInstance3D
	var leaf_d: float = float(Recipes.find(&"doorleaf")["leaf"]["closed"]["s"].z)
	_expect(meshes.size() == 2 and knob != null and (knob.mesh as BoxMesh).size.z >= leaf_d + 0.2, "T89: Knauf (Meshes am Blatt %d)" % meshes.size())
	print("INFO T89: Zielkegel %d Grad bis %.1f m (vorher: Strahl auf 4 x 3 x 0,7 m, Kamera bis 3,5 m), Sperrzeit %.1f s, Knauf ein Mesh (%.2f m durch das Blatt)" % [int(Builder.DOOR_AIM_ANGLE), Builder.DOOR_AIM_REACH, Builder.DOOR_LOCK_S, (knob.mesh as BoxMesh).size.z])

## T86: Tierbewegung weich: stetige Position, gedaempfte Drehung, Auf-und-Ab nur beim Laufen, Flucht mit schnellerem Takt.
func _test_animal_motion() -> void:
	var v := _vegetation(1337)
	var f := v.terrain
	var w := Wildlife.new()
	w.setup(f, v)
	w.generate(1337)
	var dt := 1.0 / 60.0
	var report := []
	# Spieler 60 m neben dem Tier: ausserhalb der Fluchtreichweite, innerhalb von LOD_DIST (ferne Tiere werden nur jedes 4. Bild fortgeschrieben)
	var near_player := func(an: Dictionary) -> Vector3:
		return Vector3(an["pos"].x + 60.0, an["pos"].y, an["pos"].z)
	for sp in [&"deer", &"hare"]:
		var a: Dictionary = {}
		for q in w.animals:
			if q["sp"] == sp and absf(q["pos"].x) < 380.0 and absf(q["pos"].z) < 380.0:   # T98: nicht im Randstreifen (Kuestendeckel)
				a = q
				break
		_expect(not a.is_empty(), "T86: kein %s" % sp)
		var spec: Dictionary = Wildlife.SPECIES[sp]
		# Gehen mit Richtungswechseln um 120 Grad jede Sekunde (Hindernisse drehen zusaetzlich ab). T178: gelenkt wird ueber einen Zielpunkt (5 m voraus,
		# jede Sekunde um 120 Grad gedreht); das Revier liegt am Startpunkt, damit die Rueckkehr-Regel nicht eingreift.
		a["state"] = &"walk"
		a["t"] = 1000.0
		a["facing"] = a["yaw"]
		a["home"] = Vector2(a["pos"].x, a["pos"].z)
		var heading: float = a["yaw"]
		var prev: Transform3D = Wildlife.pose_of(a)
		var prev_facing: float = a["facing"]
		var max_jump := 0.0
		var max_turn := 0.0
		var max_y := 0.0
		var min_y := 1e9
		var walked := 0.0
		for i in 600:
			if i % 60 == 0:
				heading += deg_to_rad(120.0)
				a["target"] = Vector2(a["pos"].x, a["pos"].z) + Vector2.from_angle(heading) * 5.0
			w.advance(dt, near_player.call(a))
			if a["state"] != &"walk":
				a["state"] = &"walk"
				a["t"] = 1000.0
			var pose: Transform3D = Wildlife.pose_of(a)
			var step := Vector2(pose.origin.x - prev.origin.x, pose.origin.z - prev.origin.z).length()
			walked += step
			max_jump = maxf(max_jump, step)
			max_turn = maxf(max_turn, absf(rad_to_deg(angle_difference(prev_facing, a["facing"]))))
			prev_facing = a["facing"]
			var gy := f.height_at(pose.origin.x, pose.origin.z)
			if i > 20:
				max_y = maxf(max_y, pose.origin.y - gy)
				min_y = minf(min_y, pose.origin.y - gy)
			prev = pose
		var limit: float = 0.15 * (float(spec["walk"]) * dt * 10.0)
		_expect(max_jump <= limit and max_jump <= float(spec["walk"]) * dt * 1.01 + 1e-4, "T86: %s groesster Sprung %.4f m/Bild (Grenze %.4f, v*dt %.4f)" % [sp, max_jump, limit, float(spec["walk"]) * dt])
		_expect(max_turn < 8.0 and max_turn > 0.5, "T86: %s Drehung %.2f Grad/Bild" % [sp, max_turn])
		var amp: float = float(Wildlife.BOB[sp]) + float(spec["hop"])
		_expect(max_y > amp * 0.5 and max_y <= amp + 0.35, "T86: %s Auf-und-Ab %.3f m (Soll %.2f m)" % [sp, max_y, amp])
		# Stand: keine Bewegung der Pose
		a["state"] = &"idle"
		a["t"] = 1000.0
		for i in 40:
			w.advance(dt, near_player.call(a))
		var still: Transform3D = Wildlife.pose_of(a)
		var gy2 := f.height_at(still.origin.x, still.origin.z)
		_expect(absf(still.origin.y - gy2) < 1e-4 and still.basis.is_equal_approx(Basis(Vector3.UP, atan2(-cos(a["facing"]), -sin(a["facing"])))), "T86: %s bewegt sich im Stand (Hoehe +%.4f)" % [sp, still.origin.y - gy2])
		# Flucht: Spieler 6 m neben dem Tier; Takt schneller als beim Gehen, Drehung < 8 Grad/Bild, Sprung stetig
		var pos: Vector3 = a["pos"]
		var ph0: float = a["phase"]
		var pf: Vector3 = Vector3(pos.x + 6.0, pos.y, pos.z)
		var fl_prev: Vector3 = pos
		var fl_turn := 0.0
		var fl_jump := 0.0
		var fl_prev_f: float = a["facing"]
		var moved_frames := 0
		for i in 120:
			w.advance(dt, pf)
			var p2: Vector3 = a["pos"]
			var st := Vector2(p2.x - fl_prev.x, p2.z - fl_prev.z).length()
			fl_jump = maxf(fl_jump, st)
			if st > 1e-5:
				moved_frames += 1
			fl_turn = maxf(fl_turn, absf(rad_to_deg(angle_difference(fl_prev_f, a["facing"]))))
			fl_prev_f = a["facing"]
			fl_prev = p2
		var gait_flee := (float(a["phase"]) - ph0) / (moved_frames * dt) if moved_frames > 0 else 0.0
		_expect(a["state"] == &"flee" and moved_frames > 60 and fl_turn < 8.0 and fl_jump <= float(spec["flee"]) * dt * 1.01 + 1e-4, "T86: %s Flucht (Zustand %s, Bilder in Bewegung %d, Drehung %.2f, Sprung %.4f)" % [sp, a["state"], moved_frames, fl_turn, fl_jump])
		_expect(absf(gait_flee - Wildlife.GAIT_FLEE) < 0.5 and Wildlife.GAIT_FLEE > Wildlife.GAIT_WALK * 1.5, "T86: %s Fluchttakt %.1f gegen Gehen %.1f rad/s" % [sp, gait_flee, Wildlife.GAIT_WALK])
		report.append("%s: Sprung %.4f m/Bild (v*dt %.4f), Drehung %.1f / Flucht %.1f Grad/Bild, Auf-und-Ab %.3f m" % [sp, max_jump, float(spec["walk"]) * dt, max_turn, fl_turn, max_y])
	print("INFO T86: ", " | ".join(report), " | Takt Gehen %.1f, Flucht %.1f Schritte/s (Phase %.0f / %.0f rad/s)" % [Wildlife.GAIT_WALK / PI, Wildlife.GAIT_FLEE / PI, Wildlife.GAIT_WALK, Wildlife.GAIT_FLEE])
	w.free()

## T85: Instanzfarben (messbare Streuung, deterministisch), geglaettete Normalen, Blumen; Schalter fuer den Vergleichsrender.
## T255: Die Normalen-Glaettung (T85) betrifft die Kegelbaeume; die runden Baeume (T255) haben Profil-Normalen und indizierte Eckpunkte
## (weniger doppelte Positionen) und werden in tools/round_shapes_check.gd geprueft. Hier daher die Kegel (round_shapes = false).
func _test_variety() -> void:
	var form_level: Array = FormStyle.snapshot()   # T341: Formstufe merken und am Ende zurueckgeben (round_shapes setzt Stufe 0/2)
	Vegetation.round_shapes = false
	var v1 := _vegetation(1337)
	var v2 := _vegetation(1337)
	var mm1: MultiMesh = v1.trees.multimesh
	var mm2: MultiMesh = v2.trees.multimesh
	_expect(mm1.use_colors and mm1.instance_count > 100, "T85: Baeume ohne Instanzfarben")
	var same := true
	var sum := 0.0
	var sum2 := 0.0
	var warm_sum := 0.0
	var mn := 9.0
	var mx := 0.0
	var count := 0
	# Tonung neu berechnet (headless liefert der MultiMesh-Puffer keine Farben zurueck): Salz je Art wie in _make_variants
	var salts := {&"wood": 41, &"stone": 43, &"fiber": 47}
	var lists := {&"wood": v1.tree_xf, &"stone": v1.rock_xf, &"fiber": v1.bush_xf}
	for kind in salts:
		for node: MultiMeshInstance3D in v1.variant_nodes[kind]:
			_expect(node.multimesh.use_colors, "T85: %s ohne Instanzfarben" % kind)
		for t: Transform3D in lists[kind]:
			var c := v1.instance_tint(t.origin, salts[kind])
			same = same and c == v2.instance_tint(t.origin, salts[kind])
			var l := (c.r + c.g + c.b) / 3.0
			sum += l
			sum2 += l * l
			warm_sum += c.r - c.b
			mn = minf(mn, l)
			mx = maxf(mx, l)
			count += 1
	var mean := sum / count
	var sd := sqrt(maxf(sum2 / count - mean * mean, 0.0))
	_expect(same and mm1.instance_count == mm2.instance_count and mm1.use_colors == mm2.use_colors, "T85: Instanzfarben nicht deterministisch")
	_expect(sd > 0.03 and sd < 0.06 and mn >= 0.91 and mx <= 1.09 and absf(mean - 1.0) < 0.01, "T85: Helligkeitsstreuung %.4f (Mittel %.3f, %.3f..%.3f)" % [sd, mean, mn, mx])
	_expect(absf(warm_sum / count) < 0.01, "T85: Farbton einseitig verschoben (%.4f)" % (warm_sum / count))
	# andere Welt: andere Tonung
	var v3 := _vegetation(42)
	var differs := false
	for k in 20:
		differs = differs or v3.instance_tint(v3.tree_xf[k].origin, 41) != v1.instance_tint(v3.tree_xf[k].origin, 41)
	_expect(differs, "T85: anderer Seed, gleiche Tonung")
	# Normalen: an gemeinsamen Eckpunkten gleich und normiert (geglaettet), mit Schalter flach
	var arr := (v1.trees.multimesh.mesh as ArrayMesh).surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var by_pos := {}
	var bad := 0
	var shared := 0
	for k in verts.size():
		var key := Vector3i(roundi(verts[k].x * 1000.0), roundi(verts[k].y * 1000.0), roundi(verts[k].z * 1000.0))
		if by_pos.has(key):
			shared += 1
			if not (by_pos[key] as Vector3).is_equal_approx(norms[k]):
				bad += 1
		else:
			by_pos[key] = norms[k]
		if absf(norms[k].length() - 1.0) > 0.01:
			bad += 1
	_expect(shared > 100 and bad == 0, "T85: Normalen nicht geglaettet (%d gemeinsame Punkte, %d abweichend)" % [shared, bad])
	Vegetation.variety = false
	var v4 := _vegetation(1337)
	var flat_arr := (v4.trees.multimesh.mesh as ArrayMesh).surface_get_arrays(0)
	var flat_norms: PackedVector3Array = flat_arr[Mesh.ARRAY_NORMAL]
	var differing := 0
	for k in verts.size():
		if not norms[k].is_equal_approx(flat_norms[k]):
			differing += 1
	_expect(not v4.trees.multimesh.use_colors and differing > verts.size() / 3, "T85: Vergleichsschalter wirkt nicht (Farben %s, %d von %d Normalen anders)" % [v4.trees.multimesh.use_colors, differing, verts.size()])
	Vegetation.variety = true
	FormStyle.restore(form_level)   # T341 (vorher: round_shapes = true, T255)
	# Blumen: Tonung je Blume, deterministisch
	var fl := Flowers.new()
	fl.terrain = _field(1337)
	var t0 := fl.flower_tint(Vector3(10.0, 0.0, 20.0))
	_expect(t0 == fl.flower_tint(Vector3(10.0, 0.0, 20.0)) and t0 != fl.flower_tint(Vector3(10.2, 0.0, 20.0)) and t0.r > 0.9 and t0.r < 1.1, "T85: Blumentonung %s" % str(t0))
	print("INFO T85: Instanzfarben von %d Baeumen/Felsen/Buesche: Helligkeit Streuung %.4f (Spanne %.3f..%.3f), Normalen an %d gemeinsamen Eckpunkten geglaettet" % [count, sd, mn, mx, shared])

## T77: Gelaende sanfter: Anteil > 45 Grad sinkt um mindestens 35 %, echte Waende (> 60 Grad) und Gipfel (> 200 m) bleiben, Sektoren erreichbar, Seed bestimmt weiter alles.
func _test_gentle_terrain() -> void:
	var old_cfg := WorldConfig.new()
	old_cfg.ridge_soft = 1.0
	old_cfg.peak_round = 0.0   # T103: Gelaende wie vor T77 (spitz, steil)
	var old_f := _field_from(old_cfg)
	var new_f := _field(1337)
	var so := old_f.slope_stats()
	var sn := new_f.slope_stats()
	var drop: float = 1.0 - float(sn["over45"]) / float(so["over45"])
	_expect(drop >= 0.35, "T77: Anteil > 45 Grad %.1f %% -> %.1f %% (Rueckgang %.0f %%, gefordert >= 35 %%)" % [so["over45"] * 100.0, sn["over45"] * 100.0, drop * 100.0])
	_expect(sn["over60"] > 0.02 and sn["max_h"] > 200.0, "T77: Waende/Gipfel: > 60 Grad %.1f %%, hoechster Punkt %.1f m" % [sn["over60"] * 100.0, sn["max_h"]])
	var secs := WalkProbe.sectors(new_f, new_f.find_spawn())
	var ok := secs.size() == 5
	var parts := []
	for sec in secs:
		ok = ok and sec["reach"] >= 300.0
		parts.append("%.0f/%.0f" % [sec["reach"], sec["land"]])
	_expect(ok, "T77: Sektoren (erreichbar/Land m): %s" % ", ".join(parts))
	# Spielstaende: neue speichern die Form, alte ohne Feld laden mit dem alten Gelaende (1,0)
	var w := _sg_world(1337)
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"])
	var old_save: Dictionary = d.duplicate(true)
	(old_save["gen"] as Dictionary).erase("ridge_soft")
	_expect(is_equal_approx(Savegame.gen_ridge_soft(d), 0.30) and is_equal_approx(Savegame.gen_ridge_soft(old_save), 1.0) and Savegame.gen_mismatch(old_save, w["cfg"]) == "", "T77: Gelaendeform im Spielstand (%.2f / alt %.2f)" % [Savegame.gen_ridge_soft(d), Savegame.gen_ridge_soft(old_save)])
	# Standardkonfiguration deterministisch; Wasserstand weiter nach sea_fraction (Perzentil)
	var again := _field(1337)
	_expect(again.heights == new_f.heights and absf(new_f.water_level - again.water_level) < 1e-6, "T77: Gelaende nicht deterministisch")
	var sorted := new_f.heights.duplicate()
	sorted.sort()
	var share := 0.0
	for hh in new_f.heights:
		if hh <= new_f.water_level:
			share += 1.0
	_expect(absf(share / new_f.heights.size() - new_f.config.sea_fraction) < 0.04, "T77: Meeresanteil (T98: plus Randstreifen) %.3f statt %.2f" % [share / new_f.heights.size(), new_f.config.sea_fraction])
	print("INFO T77: Land > 45 Grad %.1f %% -> %.1f %% (-%.0f %%), > 60 Grad %.1f %% -> %.1f %%, hoechster Punkt %.1f m -> %.1f m, Sektoren erreichbar/Land m: %s" % [so["over45"] * 100.0, sn["over45"] * 100.0, drop * 100.0, so["over60"] * 100.0, sn["over60"] * 100.0, so["max_h"], sn["max_h"], ", ".join(parts)])

## T76: Saisonale Rohstoffe: nur in ihrer Jahreszeit erntbar, getrennt vom Grundlimit, je ein Rezept (nie Stufe 0-3), Jahreszeit als Grund.
func _test_seasonal_materials() -> void:
	var mids := {&"resin": Seasons.mid(0), &"honey": Seasons.mid(1), &"mushroom": Seasons.mid(2), &"ice": Seasons.mid(3)}
	var spans := {&"resin": [0], &"honey": [0, 1], &"mushroom": [1, 2], &"ice": [3]}   # T387: Jahreszeiten je Stoff
	var ok := true
	for m in spans:
		for i in 4:
			ok = ok and (Seasons.available(m, Seasons.mid(i)) == (spans[m] as Array).has(i))
	_expect(ok and Seasons.available(&"wood", Seasons.mid(3)) and Seasons.available(&"wax", Seasons.mid(3)), "T76: Verfuegbarkeit je Jahreszeit")
	# Ernte ueber die vier Jahreszeiten
	var w := _sg_world(1337)
	var g: Gathering = w["g"]
	var inv: Inventory = w["inv"]
	var cand := {&"resin": -1, &"mushroom": -1, &"ice": -1}
	var plain := {&"wood": -1, &"fiber": -1, &"stone": -1}
	for i in g.kinds.size():
		if g.kinds[i] == &"wood" and g.bonus_roll(i) % Gathering.RESIN_EVERY == 0 and cand[&"resin"] < 0:
			cand[&"resin"] = i
		elif g.kinds[i] == &"fiber" and g.bonus_roll(i) % Gathering.MUSHROOM_EVERY == 0 and cand[&"mushroom"] < 0:
			cand[&"mushroom"] = i
		elif g.kinds[i] == &"stone" and g.positions[i].y >= Gathering.ICE_MIN_H and cand[&"ice"] < 0:
			cand[&"ice"] = i
		if g.kinds[i] == &"wood" and g.bonus_roll(i) % Gathering.RESIN_EVERY != 0 and plain[&"wood"] < 0:
			plain[&"wood"] = i
		elif g.kinds[i] == &"fiber" and g.bonus_roll(i) % Gathering.MUSHROOM_EVERY != 0 and plain[&"fiber"] < 0:
			plain[&"fiber"] = i
		elif g.kinds[i] == &"stone" and g.positions[i].y < Gathering.ICE_MIN_H and plain[&"stone"] < 0:
			plain[&"stone"] = i
	_expect(cand[&"resin"] >= 0 and cand[&"mushroom"] >= 0 and cand[&"ice"] >= 0, "T76: keine Kandidatenknoten (%s)" % str(cand))
	var table := []
	var right := true
	for season_m in mids:
		g.season_day = mids[season_m]
		var row := [Seasons.season_name(g.season_day)]
		for src in [&"resin", &"mushroom", &"ice"]:
			g.regrow_at[cand[src]] = 0.0
			inv.items = {}
			g.harvest_id(cand[src])
			var got := inv.count(src)
			row.append("%s %d" % [src, got])
			right = right and got == (1 if (spans[src] as Array).has(mids.keys().find(season_m)) else 0)
		for kind in plain:
			g.regrow_at[plain[kind]] = 0.0
			inv.items = {}
			g.harvest_id(plain[kind])
			right = right and inv.count(&"resin") + inv.count(&"mushroom") + inv.count(&"ice") == 0 and inv.count(kind) > 0
		table.append(" ".join(row))
	_expect(right, "T76: Ernte je Jahreszeit %s" % str(table))
	# Honig vom Bienenkorb, nur im Sommer
	var b: Builder = w["b"]
	var f: HeightField = w["f"]
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	b.inventory.items = {&"wood": 4, &"stone": 4}
	b.place(&"workbench", Vector3(ox, h, oz), 0)
	b.inventory.items = {&"wood": 10, &"fiber": 4}
	var uh := b.place(&"beehive", Vector3(ox - 3.0, h, oz), 0)
	b.tick_hives(8.0, 1.0, false)
	_expect(b.hive_honey(uh) == 0, "T76: Honig ausserhalb des Sommers")
	b.tick_hives(8.0, 2.0, true)   # T539: 0,25 je Stunde
	_expect(b.hive_honey(uh) == 2 and is_equal_approx(float(b.piece_by_uid(uh)["honey"]), 2.0), "T76/T147: Honig nach 8 Sommerstunden %.2f" % float(b.piece_by_uid(uh).get("honey", -1.0)))
	b.tick_hives(100.0, 2.0, true)
	_expect(float(b.piece_by_uid(uh)["honey"]) == Builder.HONEY_CAP, "T76: Honigkappe")
	b.inventory.items = {}
	b.collect_hive(uh)
	_expect(b.inventory.count(&"honey") == 3 and b.hive_honey(uh) == 0 and b.inventory.count(&"wax") == 5, "T76: Honig sammeln (Honig %d, Wachs %d)" % [b.inventory.count(&"honey"), b.inventory.count(&"wax")])
	# Spielstand: Honig im Korb
	b.tick_hives(4.0, 1.0, true)
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], b.inventory, b, g)
	var w2 := _sg_world(1337)
	_expect(Savegame.apply(Savegame.parse(Savegame.to_text(d))["data"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"]) == "" and is_equal_approx(float((w2["b"] as Builder).piece_by_uid(uh)["honey"]), 1.0), "T76: Honig im Spielstand")
	# getrennt vom Grundlimit
	var capped := Inventory.new()
	capped.base_cap = Inventory.BASE_CAP
	for m in mids:
		capped.add(m, 500)
	capped.add(&"wood", 500)
	_expect(capped.count(&"resin") == 500 and capped.count(&"ice") == 500 and capped.count(&"wood") == 60 and not capped.is_full(&"honey"), "T76: Zusatzstoffe zaehlen ins Grundlimit")
	# Rezepte: je genau ein saisonaler Stoff, keine in Stufe 0-3, Jahreszeit als Grund
	var per := {}
	var low := false
	for r in Recipes.list():
		if r.has("carry_item"):
			continue   # T140: der Flugdrachen (Gepaeckstueck, Stufe 2) braucht laut Ticket Harz schon vor Stufe 4: bewusste Ausnahme
		if r.has("islands"):
			continue   # T323: der Aussichtsturm kostet im Mischwald Harz und ist von Anfang an sichtbar (Entscheid Dennis: "Ja mit Harz")
		var used := []
		for mat in r["cost"]:
			if Seasons.is_seasonal(mat):
				used.append(mat)
		if used.is_empty():
			continue
		_expect(used.size() == 1, "T76: Rezept %s verbraucht %d saisonale Stoffe" % [r["id"], used.size()])
		per[used[0]] = r["id"]
		low = low or Unlocks.stage(r) <= 3
	_expect(per == {&"resin": &"resintorch", &"honey": &"honeycandle", &"mushroom": &"herbbed", &"ice": &"icelamp"} and not low, "T76: Rezepte je Stoff %s (Stufe <= 3: %s)" % [str(per), low])
	_expect(GameUi.missing_text({&"resin": 2, &"wood": 1}) == "Holz 1, Harz 2 (nur Fruehling)", "T76: Panel-Grund '%s'" % GameUi.missing_text({&"resin": 2, &"wood": 1}))
	b.funde[&"zimmermannsplan"] = true
	b.inventory.items = {&"wood": 5}
	_expect(b.place(&"resintorch", Vector3(ox + 3.0, h, oz), 0) < 0 and b.message == "Fehlt: Harz 1 (nur Fruehling)\nQuelle: Baeume", "T76/T386: Meldung beim Bauen '%s'" % b.message)
	b.inventory.items = {&"wood": 5, &"resin": 1}
	_expect(b.place(&"resintorch", Vector3(ox + 3.0, h, oz), 0) > 0 and b.inventory.count(&"resin") == 0 and b.inventory.count(&"wood") == 4, "T76: Pechfackel '%s'" % b.message)
	_expect(Recipes.find(&"herbbed")["bed"] and Recipes.find(&"herbbed")["heals"] and not Recipes.find(&"bed").has("heals"), "T76: Pilzbett heilt, Bett nicht")
	print("INFO T76: ", " | ".join(table))

## T74: Ruderboot: am Ufer absetzen, einsteigen, rudern (>= 2x Schwimmen), an Land wirkungslos, Aussteigen nie in die Tiefe, Spielstand.
func _test_boat() -> void:
	var w := _sg_world(1337)
	var f: HeightField = w["f"]
	var inv: Inventory = w["inv"]
	var b: Builder = w["b"]
	var pl: PlayerController = w["pl"]
	var boats := Boats.new()
	boats.setup(f)
	b.boats = boats
	pl.boats = boats
	# tiefes Wasser mit 30 m freier Strecke nach Osten; Ufer: Landpunkt mit Wasser (>= 1 m tief) in 3 m Naehe
	var deep := Vector2.ZERO
	var shore := Vector2.ZERO
	var land_in := Vector2.ZERO
	var found_d := false
	var found_s := false
	var found_l := false
	for gx in range(-480, 481, 6):
		for gz in range(-480, 481, 6):
			var x := float(gx)
			var z := float(gz)
			if not found_d and boats.depth_at(x, z) > 3.0 and boats.depth_at(x + 30.0, z) > 3.0 and boats.depth_at(x + 15.0, z) > 3.0 and boats.exit_spot(Vector3(x, 0.0, z)).is_empty():
				deep = Vector2(x, z)
				found_d = true
			if not found_s and boats.depth_at(x, z) < -1.0 and boats.depth_at(x - 3.0, z) > 0.8 and f.height_at(x, z) > f.water_surface_at(x, z) + 1.0:
				shore = Vector2(x, z)
				found_s = true
			if not found_l and boats.depth_at(x, z) < -30.0 and f.height_at(x, z) > f.water_level + 40.0:
				land_in = Vector2(x, z)
				found_l = true
	_expect(found_d and found_s and found_l, "T74: Testgelaende (tief %s, Ufer %s, Land %s)" % [found_d, found_s, found_l])
	# --- Rezept, Sperre, Kosten, Absetzen
	inv.items = {&"wood": 20, &"fiber": 8}
	var sig := []
	b.vehicle_placed.connect(func(id, uid, pos, rot): sig.append([id, uid, pos, rot]))
	_expect(b.place(&"boat", Vector3(shore.x, f.height_at(shore.x, shore.y), shore.y), 0) < 0 and b.message == "Fundstueck fehlt: Verwitterte Karte", "T74: Boot ohne Karte: '%s'" % b.message)
	b.funde[&"verwitterte_karte"] = true
	_expect(Recipes.find(&"boat")["cost"] == {&"wood": 12, &"fiber": 4}, "T74: Kosten")
	var inland := b.place(&"boat", Vector3(land_in.x, f.height_at(land_in.x, land_in.y), land_in.y), 0)
	_expect(inland < 0 and b.message.begins_with("Ruderboot braucht Wasser") and inv.count(&"wood") == 20, "T74: Boot im Binnenland: '%s'" % b.message)
	var uid := b.place(&"boat", Vector3(shore.x, f.height_at(shore.x, shore.y), shore.y), 0)
	_expect(uid > 0 and sig.size() == 1 and inv.count(&"wood") == 8 and inv.count(&"fiber") == 4 and b.pieces.is_empty(), "T74: Boot am Ufer abgesetzt (%s), Holz %d" % [b.message, inv.count(&"wood")])
	var sp3: Vector3 = sig[0][2] if sig.size() == 1 else Vector3.ZERO
	_expect(boats.in_water(sp3.x, sp3.z) and absf(sp3.y - f.water_surface_at(sp3.x, sp3.z)) < 0.01 and Vector2(sp3.x - shore.x, sp3.z - shore.y).length() <= Boats.SHORE_SPOT_R + 0.01, "T74: Absetzpunkt %s" % str(sp3))
	inv.items = {&"wood": 5, &"fiber": 8}
	_expect(b.place(&"boat", Vector3(shore.x, f.height_at(shore.x, shore.y), shore.y), 0) < 0 and b.message == "Fehlt: Holz 7", "T74: zu wenig Holz '%s'" % b.message)
	# --- Geschwindigkeit: Schwimmen gegen Rudern (je 3 s Vorwaertslauf nach Osten, Blick yaw = -90 Grad)
	pl.setup(f, null)
	var speeds := {}
	for mode in ["swim", "row"]:
		pl.riding = -1
		pl.position = Vector3(deep.x, f.water_surface_at(deep.x, deep.y), deep.y)
		pl.yaw = -PI * 0.5
		pl.velocity = Vector3.ZERO
		pl.eye_height = PlayerController.EYE_HEIGHT
		boats.boats.clear()
		if mode == "row":
			boats.add(77, Vector3(deep.x, f.water_surface_at(deep.x, deep.y), deep.y), 0.0)
			_expect(pl.board_boat(77) and pl.riding == 77, "T74: Einsteigen im Wasser")
		var p0 := Vector2(pl.position.x, pl.position.z)
		for i in 180:
			pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		speeds[mode] = Vector2(pl.position.x, pl.position.z).distance_to(p0) / 3.0
	_expect(speeds["row"] >= 2.0 * speeds["swim"] and absf(speeds["row"] - Boats.ROW_SPEED) < 0.2, "T74: Rudern %.2f m/s, Schwimmen %.2f m/s (Faktor %.1f)" % [speeds["row"], speeds["swim"], speeds["row"] / speeds["swim"]])
	# --- T90: Ruderschlaege, Wiegen, Kamerahoehe, Klang
	pl.riding = -1
	boats.boats.clear()
	var ssurf := f.water_surface_at(deep.x, deep.y)
	boats.add(91, Vector3(deep.x, ssurf, deep.y), 0.0)
	pl.position = Vector3(deep.x, ssurf, deep.y)
	pl.yaw = -PI * 0.5
	pl.eye_height = PlayerController.EYE_HEIGHT
	_expect(pl.board_boat(91), "T90: Einsteigen")
	var strokes := [0]
	boats.stroke.connect(func(_u, _p): strokes[0] += 1)
	var lo := 0.0
	var hi := 0.0
	for i in 300:   # 5 s volle Fahrt
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		var so := boats.sway_offset(91)
		lo = minf(lo, so)
		hi = maxf(hi, so)
	var cam_h := pl.position.y + pl.camera.position.y - f.water_surface_at(pl.position.x, pl.position.z)
	var rate := float(strokes[0]) / 5.0
	_expect(rate >= 1.5, "T90: Schlagrate %.2f/s (mind. 1,5)" % rate)
	_expect(hi <= Boats.SWAY_AMP + 1e-4 and lo >= -Boats.SWAY_AMP - 1e-4 and hi - lo > 0.04, "T90: Wiegen %.3f..%.3f m (Amplitude %.1f cm)" % [lo, hi, (hi - lo) * 50.0])
	_expect(absf(cam_h - 1.3) <= 0.05, "T90: Kamerahoehe im Boot %.3f m ueber Wasser" % cam_h)
	var n_before: int = strokes[0]
	var p_stand := pl.position
	for i in 180:   # 3 s stehen
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	_expect(strokes[0] == n_before and boats.sway_offset(91) == 0.0 and Vector2(pl.position.x - p_stand.x, pl.position.z - p_stand.z).length() < 0.01, "T90: Stehen: %d Schlaege, Wiegen %.4f" % [strokes[0] - n_before, boats.sway_offset(91)])
	for i in 120:   # halbe Fahrt, 2 s: Takt 0,9/s, erster Schlag nach ~1,1 s
		pl.step(1.0 / 60.0, Vector2(0, 0.5), false, false)
	var n_half: int = strokes[0] - n_before
	_expect(n_half >= 1 and n_half <= 2, "T90: halbe Fahrt %d Schlaege in 2 s" % n_half)
	var rs := Sfx.row_stroke(0)
	var dur := float(rs.size()) / float(Sfx.RATE)
	_check_wave("row_stroke", rs, 0.03, 0.6)
	_expect(dur >= 0.15 and dur <= 0.4 and Sfx.peak(rs) <= 0.6 and rs == Sfx.row_stroke(0) and rs != Sfx.row_stroke(1), "T90: Ruderschlag %.2f s, Spitze %.2f, RMS %.3f" % [dur, Sfx.peak(rs), Sfx.rms(rs)])
	pl.riding = -1
	print("INFO T90: Schlagrate %.2f/s, Wiegen %.3f..%.3f m, Kamera %.3f m, Ton %.2f s Spitze %.2f RMS %.3f" % [rate, lo, hi, cam_h, dur, Sfx.peak(rs), Sfx.rms(rs)])
	# --- Aussteigen: mitten im Wasser nicht, am Ufer in seichtes Wasser/Land
	pl.riding = -1
	boats.boats.clear()
	boats.add(78, Vector3(deep.x, f.water_surface_at(deep.x, deep.y), deep.y), 0.0)
	pl.position = Vector3(deep.x, f.water_surface_at(deep.x, deep.y), deep.y)
	_expect(pl.board_boat(78) and not pl.leave_boat() and pl.riding == 78, "T74: Aussteigen in der Tiefe")
	pl.riding = -1
	boats.boats.clear()
	boats.add(79, Vector3(sp3.x, sp3.y, sp3.z), 0.0)
	pl.position = sp3
	_expect(pl.board_boat(79), "T74: Einsteigen am Ufer")
	_expect(pl.leave_boat() and pl.riding == -1, "T74: Aussteigen am Ufer")
	var out_depth := boats.depth_at(pl.position.x, pl.position.z)
	_expect(out_depth <= Boats.EXIT_MAX_DEPTH + 0.01 and absf(pl.position.y - f.height_at(pl.position.x, pl.position.z)) < 0.01, "T74: Aussteigepunkt Tiefe %.2f m (hoechstens %.1f)" % [out_depth, Boats.EXIT_MAX_DEPTH])
	# --- An Land: kein Einsteigen, kein Rudern
	boats.boats.clear()
	var land3 := Vector3(land_in.x, f.height_at(land_in.x, land_in.y), land_in.y)
	boats.add(80, land3, 0.0)
	pl.position = land3
	_expect(not boats.afloat(80) and not pl.board_boat(80) and pl.riding == -1, "T74: Einsteigen an Land moeglich")
	var moved := boats.row(80, Vector2(1, 0), 1.0)
	_expect(moved == land3, "T74: Boot an Land bewegt sich (%s)" % str(moved))
	# --- Ufer: Rudern gegen die Kueste bleibt im Wasser
	boats.boats.clear()
	boats.add(81, sp3, 0.0)
	var dir := Vector2(shore.x - sp3.x, shore.y - sp3.z).normalized()
	for i in 240:
		boats.row(81, dir, 1.0 / 60.0)
	var bp: Vector3 = boats.by_uid(81)["pos"]
	_expect(boats.in_water(bp.x, bp.z), "T74: Boot ist an Land gerudert (%s, Tiefe %.2f)" % [str(bp), boats.depth_at(bp.x, bp.z)])
	# --- Spielstand
	boats.boats.clear()
	boats.add(90, Vector3(deep.x, f.water_surface_at(deep.x, deep.y), deep.y), 1.2)
	pl.position = Vector3(deep.x, f.water_surface_at(deep.x, deep.y), deep.y)
	pl.board_boat(90)
	boats.row(90, Vector2(1, 0), 0.5)
	pl.step(0.0, Vector2.ZERO, false, false)
	var d := Savegame.capture(w["cfg"], pl, w["tod"], inv, b, w["g"], null, null, null, null, null, boats)
	var parsed := Savegame.parse(Savegame.to_text(d))
	var w2 := _sg_world(1337)
	var boats2 := Boats.new()
	boats2.setup(f)
	var pl2: PlayerController = w2["pl"]
	pl2.boats = boats2
	_expect(Savegame.apply(parsed["data"], pl2, w2["tod"], w2["inv"], w2["b"], w2["g"], null, null, null, null, null, boats2) == "", "T74: apply")
	var b90 := boats2.by_uid(90)
	_expect(boats2.boats.size() == 1 and not b90.is_empty() and b90["pos"].distance_to(boats.by_uid(90)["pos"]) < 0.001 and is_equal_approx(b90["yaw"], boats.by_uid(90)["yaw"]) and pl2.riding == 90, "T74: Boot nach dem Laden %s, sitzt %d" % [str(b90), pl2.riding])
	# aelterer Spielstand ohne Felder: keine Boote
	var old: Dictionary = parsed["data"].duplicate(true)
	old.erase("boats")
	old.erase("riding")
	var w3 := _sg_world(1337)
	var boats3 := Boats.new()
	boats3.setup(f)
	(w3["pl"] as PlayerController).boats = boats3
	_expect(Savegame.apply(old, w3["pl"], w3["tod"], w3["inv"], w3["b"], w3["g"], null, null, null, null, null, boats3) == "" and boats3.boats.is_empty() and (w3["pl"] as PlayerController).riding == -1, "T74: alter Spielstand")
	print("INFO T74: Rudern %.2f m/s gegen Schwimmen %.2f m/s (Faktor %.1f); Aussteigen hoechstens %.1f m tief, Suchradius %.0f m" % [speeds["row"], speeds["swim"], speeds["row"] / speeds["swim"], Boats.EXIT_MAX_DEPTH, Boats.EXIT_SEARCH_R])
	boats.free()
	boats2.free()
	boats3.free()

## T73: Blumen: Winter 0, Fruehling/Sommer alle, Herbst reduziert (T47); ungleichmaessig verteilt (Fleckenkennzahlen).
func _test_flower_patches() -> void:
	var a := _ruins(1337)
	var fl := Flowers.new()
	fl.avoid = a["r"].avoid_zones()
	fl.terrain = a["f"]
	fl._scatter()
	var st := fl.patch_stats()
	var n := fl.xf.size()
	var winter := Seasons.bloom(Seasons.mid(3))
	var v_win := Flowers.visible_count(n, winter)
	var v_spr := Flowers.visible_count(n, Seasons.bloom(Seasons.mid(0)))
	var v_sum := Flowers.visible_count(n, Seasons.bloom(Seasons.mid(1)))
	var v_aut := Flowers.visible_count(n, Seasons.bloom(Seasons.mid(2)))
	_expect(v_win == 0 and v_spr == n and v_sum == n, "T73: Winter %d, Fruehling %d, Sommer %d von %d" % [v_win, v_spr, v_sum, n])
	_expect(v_aut > n * 0.2 and v_aut < n * 0.5, "T73: Herbst %d von %d (erwartet ca. 35 %%)" % [v_aut, n])
	# Verteilung: vorher 30,9 % kahle Zellen (Schwellen 0,5/0,64, Dichte 0,9): jetzt deutlich mehr; Anzahl bleibt im Rahmen von T34
	_expect(st["bare_share"] >= 0.45 and st["bare_share"] >= 0.309 + 0.15, "T73: kahle Zellen %.1f %% (vorher 30,9 %%)" % (st["bare_share"] * 100.0))
	_expect(n >= 1500 and st["max_cluster"] >= 3, "T73: Blumen %d, groesster Fleck %d Zellen" % [n, st["max_cluster"]])
	print("INFO T73 Verteilung: kahle Zellen %.1f %% (vorher 30,9 %%), %d Flecken, mittlere Flecken %.1f Zellen (~%.0f m Durchmesser, vorher 3,5 / 21 m, 142 Flecken), groesster %d Zellen; Blumen %d (vorher 3486); sichtbar Winter %d, Fruehling %d, Sommer %d, Herbst %d" % [st["bare_share"] * 100.0, st["clusters"], st["mean_cluster"], st["mean_diam_m"], st["max_cluster"], n, v_win, v_spr, v_sum, v_aut])

## T71: Karte (Aufdeckung, Marker, Spielstand) und Kompass (Peilung), beides nur mit der Verwitterten Karte.
func _test_explore() -> void:
	var a := _ruins(1337)
	var f: HeightField = a["f"]
	var r: Ruins = a["r"]
	var m := ExploreMap.new(f.config.size_m)
	_expect(m.revealed_count() == 0 and not m.is_revealed(0, 0), "T71: Karte startet nicht leer")
	# simulierter Weg: von (-300, 0) nach (300, 0) in 5-m-Schritten
	var x := -300.0
	while x <= 300.0:
		m.reveal(x, 0.0)
		x += 5.0
	_expect(m.is_revealed(-300, 0) and m.is_revealed(0, 30) and m.is_revealed(300, 0), "T71: Weg nicht aufgedeckt")
	_expect(not m.is_revealed(0, 200) and not m.is_revealed(-300, -250) and not m.is_revealed(450, 450), "T71: abseits des Wegs aufgedeckt")
	var n1 := m.revealed_count()
	m.reveal(0, 0)
	_expect(m.revealed_count() == n1, "T71: erneutes Betreten deckt mehr auf")
	# Spielstand: Rundlauf, fehlerhaft/leer = nichts
	var m2 := ExploreMap.new(f.config.size_m)
	m2.restore(m.to_text())
	_expect(m2.cells == m.cells and m2.revealed_count() == n1, "T71: Aufdeckung nach dem Laden")
	m2.restore("")
	_expect(m2.revealed_count() == 0, "T71: leerer Spielstand")
	m2.restore("kaputt!!")
	_expect(m2.revealed_count() == 0, "T71: kaputter Spielstand")
	var w := _sg_world(1337)
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"], null, null, null, null, m)
	var w2 := _sg_world(1337)
	var m3 := ExploreMap.new(f.config.size_m)
	_expect(Savegame.apply(Savegame.parse(Savegame.to_text(d))["data"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"], null, null, null, null, m3) == "" and m3.cells == m.cells, "T71: Karte im Savegame")
	# Kartenbild: aufgedeckt gezeichnet, Rest dunkel; Marker
	var disc := {r.sites[0]["id"]: true}
	var pieces: Array[Dictionary] = [{"pos": Vector3(10, 0, 10), "id": &"floor"}, {"pos": Vector3(11, 0, 11), "id": &"floor"}, {"pos": Vector3(100, 0, 100), "id": &"floor"}]
	var marks := ExploreMap.markers(r, disc, pieces, Vector3(5, 0, 5), m)
	var kinds := {}
	for mk in marks:
		kinds[mk["kind"]] = int(kinds.get(mk["kind"], 0)) + 1
	_expect(kinds.get(&"poi", 0) == 1 and kinds.get(&"build", 0) == 2 and kinds.get(&"player", 0) == 1, "T71: Marker %s" % str(kinds))
	var img := m.render(f, marks, 0.0)
	var p_lit := m.px_of(0, 0)
	var p_dark := m.px_of(0, 250)
	var dark_px := img.get_pixelv(Vector2i(p_dark))
	var lit_px := img.get_pixelv(Vector2i(p_lit + Vector2(40, 0)))
	_expect(dark_px.is_equal_approx(ExploreMap.HIDDEN) or absf(dark_px.r - ExploreMap.HIDDEN.r) < 0.01 and not lit_px.is_equal_approx(dark_px) and absf(lit_px.r - ExploreMap.HIDDEN.r) > 0.02, "T71: Kartenbild deckt falsch auf (%s / %s)" % [str(dark_px), str(lit_px)])
	_expect(img.get_pixelv(Vector2i(m.px_of(5, 5))).r > 0.9 and img.get_pixelv(Vector2i(m.px_of(5, 5))).g < 0.3, "T71: Spielermarker fehlt")
	# Kompass: Blick 0 = Norden (-z); Linksdrehung (yaw +90 Grad) blickt nach Westen (-x)
	_expect(is_equal_approx(Compass.bearing_deg(0.0), 0.0) and is_equal_approx(Compass.bearing_deg(-PI * 0.5), 90.0) and is_equal_approx(Compass.bearing_deg(PI), 180.0) and is_equal_approx(Compass.bearing_deg(PI * 0.5), 270.0), "T71: Peilung %s" % str([Compass.bearing_deg(0.0), Compass.bearing_deg(-PI * 0.5), Compass.bearing_deg(PI), Compass.bearing_deg(PI * 0.5)]))
	# gegen die echte Spielerbewegung: Blickvektor aus yaw
	var ok := true
	for yaw_deg in [0.0, 90.0, 180.0, 270.0, -90.0, 45.0]:
		var yaw := deg_to_rad(yaw_deg)
		var fwd := Basis(Vector3.UP, yaw) * Vector3(0, 0, -1)
		var want := fposmod(rad_to_deg(atan2(fwd.x, -fwd.z)), 360.0)
		ok = ok and absf(angle_difference(deg_to_rad(want), deg_to_rad(Compass.bearing_deg(yaw)))) < 1e-4
	_expect(ok, "T71: Peilung gegen Blickvektor")
	var t0 := Compass.ticks(0.0)
	var north_x := -9.0
	for t in t0:
		if t["label"] == "N":
			north_x = t["x"]
	_expect(is_zero_approx(north_x), "T71: Norden nicht in der Mitte bei Blick nach Norden (%.2f)" % north_x)
	var t90 := Compass.ticks(-PI * 0.5)   # Blick nach Osten: O in der Mitte, N links
	var labels := {}
	for t in t90:
		labels[t["label"]] = t["x"]
	_expect(is_zero_approx(labels.get("O", 9.0)) and labels.get("NO", 9.0) < 0.0 and labels.get("SO", -9.0) > 0.0 and not labels.has("N") and not labels.has("S"), "T71: Kompass bei Blick nach Osten %s" % str(labels))
	# nur mit Verwitterter Karte: Pois ohne Fund
	var pois := Pois.new()
	pois.setup(f, r)
	_expect(not pois.funde.has(&"verwitterte_karte"), "T71: Karte ohne Fund freigeschaltet")
	pois.try_loot(r.landmarks[1]["relic"])
	_expect(pois.funde.has(&"verwitterte_karte"), "T71: Karte nach dem Turmfund nicht freigeschaltet")
	pois.free()
	print("INFO T71: Karte %d x %d Zellen, Aufdeckradius %.0f m; Weg von 600 m deckt %d von %d Zellen auf; Marker im Test %s" % [ExploreMap.N, ExploreMap.N, ExploreMap.REVEAL_R, n1, ExploreMap.N * ExploreMap.N, str(kinds)])

## T70: Bett: Aufwachpunkt nach Ohnmacht (zuletzt benutztes Bett, sonst Startpunkt), Zeit bis 06:00, Spielstand, nur mit Zimmermannsplan.
func _test_bed() -> void:
	var w := _sg_world(1337)
	var f: HeightField = w["f"]
	var inv: Inventory = w["inv"]
	var b: Builder = w["b"]
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var spawn := f.find_spawn()
	var spawn3 := Vector3(spawn.x, f.height_at(spawn.x, spawn.y), spawn.y)
	inv.items = {&"wood": 20, &"fiber": 10}
	_expect(Recipes.find(&"bed")["cost"] == {&"wood": 5, &"fiber": 3}, "T70: Kosten")
	_expect(b.place(&"bed", Vector3(ox, h, oz), 0) < 0 and b.message == "Fundstueck fehlt: Zimmermannsplan", "T70: Bett ohne Plan: '%s'" % b.message)
	b.funde[&"zimmermannsplan"] = true
	# ohne Bett: Startpunkt
	_expect(b.wake_point(spawn3) == spawn3, "T70: ohne Bett nicht der Startpunkt")
	var u1 := b.place(&"bed", Vector3(ox, h, oz), 0)
	_expect(u1 > 0 and inv.count(&"wood") == 15 and inv.count(&"fiber") == 7, "T70: Bett (%s)" % b.message)
	_expect(b.wake_point(spawn3) == spawn3, "T70: gebautes, aber nie benutztes Bett wirkt")
	var slept := []
	b.slept.connect(func(uid): slept.append(uid))
	_expect(not b.sleep_in(9999) and slept.is_empty(), "T70: Schlafen in Nichts")
	# Zielerfassung: Strahl auf das Bett
	var bp: Vector3 = b.piece_by_uid(u1)["pos"]
	var aim := b.aimed_piece(bp + Vector3(0, 1.4, 2.0), Vector3(0, -0.6, -0.8).normalized())
	_expect(aim["kind"] == &"bed" and aim["uid"] == u1, "T70: Ziel unter dem Kreuz %s" % str(aim))
	_expect(b.sleep_in(u1) and slept == [u1] and b.spawn_bed == u1, "T70: Schlafen")
	var wp := b.wake_point(spawn3)
	_expect(Vector2(wp.x - bp.x, wp.z - bp.z).length() <= 1.5 and Vector2(wp.x - bp.x, wp.z - bp.z).length() >= 0.8 and wp.distance_to(spawn3) > 5.0, "T70: Aufwachpunkt %s, Bett %s, Startpunkt %s" % [str(wp), str(bp), str(spawn3)])
	# zwei Betten: das zuletzt benutzte zaehlt
	inv.items = {&"wood": 20, &"fiber": 10}
	var u2 := b.place(&"bed", Vector3(ox + 6.0, f.height_at(ox + 6.0, oz), oz), 0)
	_expect(u2 > 0, "T70: zweites Bett (%s)" % b.message)
	_expect(b.wake_point(spawn3).distance_to(wp) < 0.01, "T70: unbenutztes zweites Bett uebernimmt")
	b.sleep_in(u2)
	var bp2: Vector3 = b.piece_by_uid(u2)["pos"]
	_expect(Vector2(b.wake_point(spawn3).x - bp2.x, b.wake_point(spawn3).z - bp2.z).length() <= 1.5, "T70: zuletzt benutztes Bett zaehlt nicht")
	# Spielstand
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], inv, b, w["g"])
	_expect(d["spawn_bed"] == u2, "T70: gespeichert %s" % str(d.get("spawn_bed")))
	var parsed := Savegame.parse(Savegame.to_text(d))
	var w2 := _sg_world(1337)
	var b2: Builder = w2["b"]
	_expect(Savegame.apply(parsed["data"], w2["pl"], w2["tod"], w2["inv"], b2, w2["g"]) == "", "T70: apply")
	_expect(b2.spawn_bed == u2 and b2.wake_point(spawn3).distance_to(b.wake_point(spawn3)) < 0.01, "T70: Bett nach dem Laden %d" % b2.spawn_bed)
	# aelterer Spielstand ohne Feld: kein Bett
	var old: Dictionary = parsed["data"].duplicate(true)
	old.erase("spawn_bed")
	var w3 := _sg_world(1337)
	_expect(Savegame.apply(old, w3["pl"], w3["tod"], w3["inv"], w3["b"], w3["g"]) == "" and (w3["b"] as Builder).spawn_bed == -1, "T70: alter Spielstand")
	# Bett abgerissen: zurueck zum Startpunkt (oder das andere benutzte? nein: nur das zuletzt benutzte zaehlt)
	b.remove(u2)
	_expect(b.wake_point(spawn3) == spawn3, "T70: abgerissenes Bett wirkt weiter")
	# Zeit: Schlafen legt auf 06:00
	var cases := [[3, 22.5, 4], [3, 2.0, 3], [3, 6.0, 4], [3, 5.9, 3], [3, 12.0, 4]]
	var ok := true
	for c in cases:
		var m := Builder.morning_after(c[0], c[1])
		ok = ok and m["day"] == c[2] and is_equal_approx(m["hour"], 6.0)
	_expect(ok, "T70: Uhrzeit nach dem Schlafen")
	b.free()

## T91: Altbestand ueber dem Limit blockiert das Ernten nicht dauerhaft; frische Welt bleibt bei 60.
func _test_t91_legacy_stock() -> void:
	var w := _sg_world(1337)
	var inv: Inventory = w["inv"]
	var g: Gathering = w["g"]
	inv.base_cap = Inventory.BASE_CAP
	inv.items = {&"wood": 93, &"stone": 278, &"fiber": 57}
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], inv, w["b"], g)
	var w2 := _sg_world(1337)
	var inv2: Inventory = w2["inv"]
	inv2.base_cap = Inventory.BASE_CAP
	_expect(Savegame.apply(Savegame.parse(Savegame.to_text(d))["data"], w2["pl"], w2["tod"], inv2, w2["b"], w2["g"]) == "", "T91: apply")
	_expect(inv2.count(&"wood") == 93 and inv2.count(&"stone") == 278 and inv2.count(&"fiber") == 57, "T91: kein Materialverlust")
	_expect(inv2.capacity_for(&"wood") >= 93 and inv2.capacity_for(&"stone") >= 278 and inv2.capacity_for(&"fiber") == 60, "T91: Kapazitaet Holz %d Stein %d Faser %d" % [inv2.capacity_for(&"wood"), inv2.capacity_for(&"stone"), inv2.capacity_for(&"fiber")])
	var g2: Gathering = w2["g"]
	g2.inventory = inv2
	var fid := -1
	for i in g2.kinds.size():
		if g2.kinds[i] == &"fiber":
			fid = i
			break
	var f0 := inv2.count(&"fiber")
	_expect(fid >= 0 and g2.harvest_id(fid) == fid and inv2.count(&"fiber") == f0 + Gathering.YIELD[&"fiber"], "T91: Ernte mit Altbestand (Faser %d -> %d)" % [f0, inv2.count(&"fiber")])
	_expect(inv2.add(&"wood", 5) == 0 and inv2.count(&"wood") == 93, "T91: add schneidet bei Kapazitaet")
	inv2.items[&"wood"] = 80
	_expect(inv2.add(&"wood", 30) == 13 and inv2.count(&"wood") == 93, "T91: nach Verbrauch bis zur alten Kapazitaet auffuellbar")
	# frische Welt: 60 blockiert, Signal, keine Animation (begin_work liefert -1, kein _work)
	var w3 := _sg_world(1337)
	var inv3: Inventory = w3["inv"]
	inv3.base_cap = Inventory.BASE_CAP
	inv3.items = {&"wood": 60}
	var g3: Gathering = w3["g"]
	g3.inventory = inv3
	var sig := []
	g3.inventory_full.connect(func(k): sig.append(k))
	var wid := -1
	for i in g3.kinds.size():
		if g3.kinds[i] == &"wood":
			wid = i
			break
	_expect(inv3.capacity_for(&"wood") == 60 and g3.begin_work(wid) < 0.0 and not g3.is_working() and sig == [&"wood"] and g3.harvest_id(wid) == -1, "T91: frische Welt, Holz 60 blockiert (%s)" % str(sig))
	print("INFO T91: Altbestand Holz 93/Stein 278/Faser 57 -> Kapazitaet %d/%d/%d" % [inv2.capacity_for(&"wood"), inv2.capacity_for(&"stone"), inv2.capacity_for(&"fiber")])

## T69: Zweig BAUEN: Treppe (begehbar auf 3 m Hoehe), Lagerkiste (Inventarlimit), Kamin (Licht, Rauch, Waerme); alles nur mit Zimmermannsplan.
func _test_carpenter_branch() -> void:
	var w := _sg_world(1337)
	var f: HeightField = w["f"]
	var inv: Inventory = w["inv"]
	var b: Builder = w["b"]
	var pl: PlayerController = w["pl"]
	# Treppe samt Plattform braucht ebenen Grund: 4 m breit, von 4 m vor bis 9 m hinter der Mitte (z) hoechstens 0,8 m Spanne (das Gelaende ist zerklueftet, flacher gibt es nichts)
	var sp := _flat_spot(f)
	var best_span := 1e9
	for gx in range(-200, 201, 4):
		for gz in range(-200, 201, 4):
			var lo := 1e9
			var hi := -1e9
			for qx in range(-2, 3, 2):
				for qz in range(-4, 10, 2):
					var hh := f.height_at(float(gx + qx), float(gz + qz))
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < best_span and lo > f.water_level + 3.0:
				best_span = hi - lo
				sp = Vector2(gx, gz)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	_expect(best_span < 0.8, "T69: kein ebener Grund fuer die Treppe (Spanne %.2f)" % best_span)
	inv.base_cap = Inventory.BASE_CAP
	inv.items = {&"wood": 40, &"stone": 40, &"fiber": 10}
	# gesperrt ohne Zimmermannsplan, Grund im Text
	for id in [&"stairs", &"chest", &"fireplace"]:
		_expect(b.place(id, Vector3(ox, h, oz), 0) < 0 and b.message == "Fundstueck fehlt: Zimmermannsplan", "T69: %s ohne Plan: '%s'" % [id, b.message])
	b.funde[&"zimmermannsplan"] = true
	_expect(Recipes.find(&"stairs")["cost"] == {&"wood": 4} and Recipes.find(&"chest")["cost"] == {&"wood": 3, &"fiber": 1} and Recipes.find(&"fireplace")["cost"] == {&"stone": 6}, "T69: Kosten")
	# --- Treppe: aufsteigen auf eine Plattform 3 m hoeher
	var us := b.place(&"stairs", Vector3(ox, h, oz), 0)
	_expect(us > 0 and inv.count(&"wood") == 36, "T69: Treppe setzen (%s), Holz %d" % [b.message, inv.count(&"wood")])
	var sp_pos: Vector3 = b.piece_by_uid(us)["pos"]
	var top := sp_pos.y + 3.0
	b.pieces.append({"uid": 900, "id": &"floor", "pos": Vector3(sp_pos.x, top - 0.25, sp_pos.z + 3.8), "rot": 0, "supported": true})
	b.revision += 1
	pl.builder = b
	var start := Vector3(sp_pos.x, f.height_at(sp_pos.x, sp_pos.z - 2.6), sp_pos.z - 2.6)
	var heights := []
	for with_stairs in [true, false]:
		if not with_stairs:
			b.pieces = b.pieces.filter(func(p): return p["id"] != &"stairs")
		pl.position = start
		for i in 110:
			pl._move_horizontal(Vector2(0, 0.06))
			pl._push_out_of_pieces()
			pl.position.y = pl._ground(pl.position.x, pl.position.z)
		heights.append([pl.position.y, pl.position.z])
	_expect(absf(heights[0][0] - top) < 0.05 and heights[0][1] > sp_pos.z + 2.0, "T69: Treppe: Hoehe %.2f (Ziel %.2f), z %.1f" % [heights[0][0], top, heights[0][1]])
	_expect(heights[1][0] < top - 1.0, "T69: Ohne Treppe erreicht man die Plattform (%.2f)" % heights[1][0])
	_expect(absf(Recipes.height(Recipes.find(&"stairs")) - 3.0) < 1e-6 and Recipes.walkable(Recipes.find(&"stairs")) and not Recipes.is_floor(Recipes.find(&"stairs")), "T69: Treppe Daten")
	# --- Lagerkiste: Limit steigt, Inhalt bleibt im Spielstand
	inv.items = {&"wood": 60, &"stone": 0, &"fiber": 5}
	var cap0 := inv.capacity()
	var got0 := inv.add(&"wood", 30)
	_expect(cap0 == 60 and got0 == 0 and inv.count(&"wood") == 60 and inv.is_full(&"wood"), "T69: Limit %d, aufgenommen %d" % [cap0, got0])
	var uc := b.place(&"chest", Vector3(ox + 6.0, h, oz), 0)
	_expect(uc > 0 and inv.capacity() == 100 and inv.count(&"wood") == 57 and inv.count(&"fiber") == 4, "T69: Kiste (%s) Limit %d" % [b.message, inv.capacity()])
	var got1 := inv.add(&"wood", 60)
	_expect(got1 == 43 and inv.count(&"wood") == 100, "T69: mit Kiste aufgenommen %d, Holz %d" % [got1, inv.count(&"wood")])
	var wax_before := inv.count(&"wax")
	inv.add(&"wax", 500)
	_expect(inv.count(&"wax") == wax_before + 500, "T69: Wachs zaehlt nicht ins Grundlimit")
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], inv, b, w["g"])
	var parsed := Savegame.parse(Savegame.to_text(d))
	var w2 := _sg_world(1337)
	(w2["inv"] as Inventory).base_cap = Inventory.BASE_CAP
	_expect(Savegame.apply(parsed["data"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"]) == "", "T69: apply")
	_expect((w2["inv"] as Inventory).count(&"wood") == 100 and (w2["inv"] as Inventory).capacity() == 100, "T69: Inhalt nach dem Laden Holz %d, Limit %d" % [(w2["inv"] as Inventory).count(&"wood"), (w2["inv"] as Inventory).capacity()])
	b.remove(uc)
	_expect(inv.capacity() == 60 and inv.count(&"wood") >= 100 and inv.add(&"wood", 5) == 0, "T69: Kiste abgerissen: Limit %d, Holz %d bleibt" % [inv.capacity(), inv.count(&"wood")])
	# Ernte bei vollem Lager wird abgelehnt (Knoten bleibt)
	var g: Gathering = w["g"]
	g.inventory = inv
	var wood_id := -1
	for i in g.kinds.size():
		if g.kinds[i] == &"wood":
			wood_id = i
			break
	var full_sig := []
	g.inventory_full.connect(func(k): full_sig.append(k))
	_expect(wood_id >= 0 and g.harvest_id(wood_id) == -1 and full_sig == [&"wood"] and g.is_ready(wood_id), "T69: Ernte bei vollem Lager (%s)" % str(full_sig))
	# --- Kamin: Licht nachts, Rauch, Waerme (unter Dach voll)
	inv.items = {&"stone": 20}
	var uf := b.place(&"fireplace", Vector3(ox - 6.0, h, oz), 0)
	_expect(uf > 0 and inv.count(&"stone") == 14, "T69: Kamin (%s)" % b.message)
	b.set_daylight(0.0)
	var night_e := b.light_energy(uf)
	b.set_daylight(1.0)
	var day_e := b.light_energy(uf)
	_expect(night_e > 0.0 and is_zero_approx(day_e), "T69: Kamin Licht nachts %.2f, tags %.2f" % [night_e, day_e])
	_expect(is_equal_approx(night_e, 1.6) or night_e > 1.0, "T69: Kamin-Licht mindestens wie die Fackel (%.2f gegen %.2f)" % [night_e, float(Recipes.find(&"torch")["light"]["energy"])])
	var smoke := (b._nodes[uf] as Node3D).get_node_or_null("Smoke") as SmokePlume   # T197: duenne Kamin-Fahne statt CPU-Partikel
	_expect(smoke != null and smoke.puffs == 4 and smoke.alpha_max <= 0.26 and smoke.vis_end <= 60.0, "T69/T197: Rauch fehlt oder nicht duenn")
	var fp: Vector3 = b.piece_by_uid(uf)["pos"]
	var near := Vector3(fp.x + 1.0, fp.y, fp.z + 1.0)
	var open_w := b.warmth_at(near)
	b.pieces.append({"uid": 901, "id": &"floor", "pos": Vector3(fp.x, fp.y + 3.0, fp.z), "rot": 0, "supported": true})
	var roof_w := b.warmth_at(near)
	var far_w := b.warmth_at(Vector3(fp.x + 8.0, fp.y, fp.z))
	_expect(roof_w > open_w and open_w > 0.0 and far_w == 0.0 and roof_w > 6.0, "T69: Waerme unter Dach %.1f, im Freien %.1f, fern %.1f Grad" % [roof_w, open_w, far_w])
	print("INFO T69: Treppe 6 Stufen a 0,5 m (3,0 m), Lager 60 -> 100 je Material mit Kiste (+40), Kamin Licht %.1f (Fackel %.1f), Waerme %.1f Grad unter Dach / %.1f frei" % [night_e, float(Recipes.find(&"torch")["light"]["energy"]), roof_w, open_w])

## T67: Jahreszeitsprung treibt die Schneedecke zum Zielwert der neuen Jahreszeit (Abtauen 1 -> 0 in 5 Spielminuten, Aufbau im Winter
## 0 -> 1 in 15), stetiger Jahreszeitenfortgang loest das nicht aus, Schneefall bleibt unabhaengig, Module bleiben unberuehrt.
func _season_wt(day: int) -> Array:
	var td := TimeOfDay.new()
	td.hours_per_second = 1.0   # 1 Spielstunde je Sekunde: ein Schritt von 1/60 s = 1 Spielminute
	td.day = day
	td.hour = 12.0
	var wt := Weather.new()
	wt.tod = td
	wt.follow_time = false
	wt._process(0.0)   # merkt sich die Jahreszeit
	return [wt, td]

func _test_season_switch_cover() -> void:
	# reine Funktionen
	_expect(Weather.advance_switch(1.0, -1, 5.0 / 60.0) < 0.1 and Weather.advance_switch(1.0, -1, 10.0 / 60.0) == 0.0, "T67: Abtauen %.2f nach 5 min" % Weather.advance_switch(1.0, -1, 5.0 / 60.0))
	_expect(Weather.advance_switch(0.0, 1, 20.0 / 60.0) == 1.0 and Weather.advance_switch(0.4, 0, 1.0) == 0.4, "T67: Aufbau/Neutral")
	# Winter -> Herbst
	var a := _season_wt(9)   # Tag 9 = Jahrestag 10,5 = Wintermitte (T147)
	var wt: Weather = a[0]
	var td: TimeOfDay = a[1]
	wt.snow_cover = 1.0
	td.day = 6                # Jahrestag 7,5 = Herbstmitte (T147)
	var c5 := -1.0
	for i in 10:
		wt._process(1.0 / 60.0)
		if i == 4:
			c5 = wt.snow_cover
	_expect(c5 < 0.1 and wt.snow_cover == 0.0 and wt.cover_mode == 0, "T67: Winter -> Herbst: nach 5 min %.3f, nach 10 min %.3f, Modus %d" % [c5, wt.snow_cover, wt.cover_mode])
	# Herbst -> Winter: stetig aufbauen, kein Sprung von 0 auf 1
	td.day = 9
	var last := 0.0
	var max_step := 0.0
	var c10 := 0.0
	var c15 := 0.0
	var mono := true
	for i in 20:
		wt._process(1.0 / 60.0)
		max_step = maxf(max_step, wt.snow_cover - last)
		if i < 15:
			mono = mono and wt.snow_cover >= last
		last = wt.snow_cover
		if i == 9:
			c10 = wt.snow_cover
		if i == 14:
			c15 = wt.snow_cover
	_expect(c15 > 0.999 and wt.snow_cover > 0.99 and mono and max_step < 0.1 and c10 > 0.3 and c10 < 0.9, "T67: Herbst -> Winter: nach 10 min %.2f, nach 15 min %.2f, groesster Schritt %.3f" % [c10, c15, max_step])
	# Schneefall im Herbst: Decke taut trotzdem in 5 Minuten, Modus endet, danach gilt wieder die Wetterdynamik
	wt.snow_cover = 1.0
	wt.force(&"snow", 1.0)
	td.day = 12
	var s5 := -1.0
	for i in 10:
		wt._process(1.0 / 60.0)
		if i == 4:
			s5 = wt.snow_cover
	_expect(s5 < 0.1 and wt.cover_mode == 0, "T67: Schneefall: nach 5 min %.3f, Modus %d" % [s5, wt.cover_mode])
	for i in 30:
		wt._process(1.0 / 60.0)
	_expect(wt.snow_cover > 0.2, "T67: danach baut Schneefall wieder auf (%.2f)" % wt.snow_cover)
	wt.free()
	td.free()
	# stetiger Fortgang ueber die Grenze Herbst/Winter: kein Sprungmodus
	var b2 := _season_wt(17)
	var wt2: Weather = b2[0]
	var td2: TimeOfDay = b2[1]
	td2.hour = 23.0
	wt2._process(0.0)
	wt2.snow_cover = 0.5
	var cm := 0
	for i in 40:
		td2._process(0.1)   # 0,1 Spielstunden je Schritt: Grenze Tag 17/18 wird ueberschritten
		wt2._process(0.1)
		cm += absi(wt2.cover_mode)
	_expect(cm == 0 and td2.day >= 18, "T67: stetiger Jahreszeitenfortgang loest den Sprungmodus aus (Tag %d)" % td2.day)
	wt2.free()
	td2.free()
	# Module bleiben unberuehrt
	var f := _field(1337)
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var inv := Inventory.new()
	var bd := Builder.new()
	bd.setup(f, inv)
	bd.active = true
	inv.items = {&"wood": 20}
	var uf := bd.place(&"floor", Vector3(ox, f.height_at(ox, oz), oz), 0)
	var before: Color = (bd._nodes[uf].get_child(0) as MeshInstance3D).material_override.albedo_color if uf > 0 else Color.BLACK
	var c3 := _season_wt(18)
	var wt3: Weather = c3[0]
	wt3.cover_builder = bd
	wt3.snow_cover = 1.0
	(c3[1] as TimeOfDay).day = 12
	for i in 10:
		wt3._process(1.0 / 60.0)
	var after: Color = (bd._nodes[uf].get_child(0) as MeshInstance3D).material_override.albedo_color if uf > 0 else Color.WHITE
	_expect(uf > 0 and before == after and wt3.snow_cover == 0.0, "T67: Boden veraendert (%s -> %s)" % [str(before), str(after)])
	wt3.free()
	(c3[1] as TimeOfDay).free()
	bd.free()
	print("INFO T67: Abtauen 1 -> 0 in 5 Spielminuten (12/h), Aufbau im Winter 0 -> 1 in 15 Spielminuten (4/h)")

## T66: floor_clips liefert Grundflaeche und Oberkante je begehbarem Boden; Mauern/Dach nicht; Abriss entfernt den Eintrag.
func _test_floor_clips() -> void:
	var f := _field(1337)
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var inv := Inventory.new()
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	inv.items = {&"wood": 50}
	_expect(b.floor_clips().is_empty(), "T66: ohne Boeden keine Eintraege")
	var u1 := b.place(&"floor", Vector3(ox, h, oz), 0)
	var u2 := b.place(&"floor", Vector3(ox + 8.0, h + 3.0, oz), 0)
	var w1 := b.place(&"wall", Vector3(ox, h + 0.2, oz - 2.0), 0)
	var cl := b.floor_clips()
	_expect(u1 > 0 and cl.size() >= 1, "T66: Boden gesetzt (%s)" % b.message)
	if cl.size() >= 1:
		var r: Rect2 = cl[0]["rect"]
		var pos: Vector3 = b.piece_by_uid(u1)["pos"]
		_expect(r.has_point(Vector2(pos.x, pos.z)) and float(cl[0]["top"]) > pos.y and float(cl[0]["top"]) < pos.y + 1.0, "T66: Rechteck %s, Oberkante %.2f (Fusspunkt %.2f)" % [str(r), float(cl[0]["top"]), pos.y])
	var floors := 1 + (1 if u2 > 0 else 0)
	_expect(cl.size() == floors, "T66: %d Eintraege, erwartet %d (Wand %d zaehlt nicht)" % [cl.size(), floors, w1])
	b.remove(u1)
	_expect(b.floor_clips().size() == floors - 1, "T66: Abriss entfernt den Eintrag")
	b.free()

## T65: Wachsrate je Jahreszeit (Winter 0, Fruehling/Herbst Basis, Sommer doppelt), Kappe 5, Winterwachs bleibt sammelbar, HUD-Text.
func _test_wax_seasons() -> void:
	var f := _field(1337)
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var inv := Inventory.new()
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	inv.items = {&"wood": 4, &"stone": 4}
	b.place(&"workbench", Vector3(ox, h, oz), 0)
	inv.items = {&"wood": 6, &"fiber": 2}
	var uh := b.place(&"beehive", Vector3(ox - 3.0, h, oz), 0)
	_expect(uh > 0, "T65: Bienenkorb (%s)" % b.message)
	await process_frame   # erst danach liegt root im Baum (global_position, get_viewport)
	var player := PlayerController.new()
	root.add_child(player)
	player.global_position = Vector3(ox - 3.0, h, oz + 1.0)
	var ui := GameUi.new()
	root.add_child(ui)
	ui.setup(inv, b, player, null)
	var rates := {}
	var mids := {"Fruehling": Seasons.mid(0), "Sommer": Seasons.mid(1), "Herbst": Seasons.mid(2), "Winter": Seasons.mid(3)}
	var parts := []
	for nm in mids:
		var sd: float = mids[nm]
		b.piece_by_uid(uh)["wax"] = 0.0
		for i in 4:   # 4 Spielstunden in Stundenschritten, Faktor aus Seasons wie in world.gd
			b.tick_hives(1.0, Seasons.wax_factor(sd))
		rates[nm] = float(b.piece_by_uid(uh)["wax"]) / 4.0
		parts.append("%s %.2f/h" % [nm, rates[nm]])
		if nm == "Winter":
			_expect(ui.hive_text().begins_with("Die Bienen ruhen"), "T65: HUD im Winter: '%s'" % ui.hive_text())
		if nm == "Sommer":
			_expect(ui.hive_text().contains("doppelt"), "T65: HUD im Sommer: '%s'" % ui.hive_text())
		if nm == "Fruehling":
			_expect(ui.hive_text() == "", "T65: HUD im Fruehling: '%s'" % ui.hive_text())
	_expect(is_zero_approx(rates["Winter"]) and is_equal_approx(rates["Fruehling"], 0.25) and is_equal_approx(rates["Herbst"], 0.25) and is_equal_approx(rates["Sommer"], 0.5), "T65: Raten %s" % ", ".join(parts))
	# Jahreszeitgrenzen: letzter Herbsttag 8,99 normal, erster Wintertag 9,0 null
	_expect(Seasons.wax_factor(8.99) == 1.0 and Seasons.wax_factor(9.0) == 0.0 and Seasons.wax_factor(11.99) == 0.0 and Seasons.wax_factor(12.0) == 1.0, "T65: Jahreszeitgrenzen")
	# Kappe gilt im Sommer weiter; Winter waechst nichts und nimmt nichts weg
	b.piece_by_uid(uh)["wax"] = 0.0
	b.tick_hives(100.0, 2.0)
	_expect(float(b.piece_by_uid(uh)["wax"]) == 5.0, "T65: Kappe im Sommer (%.2f)" % float(b.piece_by_uid(uh)["wax"]))
	b.tick_hives(100.0, 0.0)
	_expect(float(b.piece_by_uid(uh)["wax"]) == 5.0 and b.hive_stock(uh) == 5, "T65: Winter veraendert Vorrat")
	_expect(b.collect_hive(uh) == 5 and inv.count(&"wax") == 5, "T65: Winterwachs sammelbar")
	ui.free()
	player.free()
	b.free()
	print("INFO T65: Wachs je Spielstunde: ", ", ".join(parts), " (Kappe 5)")

## T45: Fackel (1 Holz + 1 Faser), Bienenkorb (Wachs ueber Spielzeit, begrenzt), Kerze (1 Wachs, auch auf dem Tisch),
## Lichter nachts an und tagsueber aus (TimeOfDay.daylight), Spielstand.
func _test_lights() -> void:
	var f := _field(1337)
	var sp := _flat_spot(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var inv := Inventory.new()
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	inv.items = {&"wood": 4, &"stone": 4}
	_expect(b.place(&"workbench", Vector3(ox, h, oz), 0) > 0, "T45: Werkbank")
	# Fackel: exakt 1 Holz + 1 Faser
	_expect(Recipes.find(&"torch")["cost"] == {&"wood": 1, &"fiber": 1}, "T45: Fackelkosten im Rezept %s" % str(Recipes.find(&"torch")["cost"]))
	inv.items = {&"wood": 1}
	_expect(b.place(&"torch", Vector3(ox + 3.0, h, oz), 0) < 0 and b.message == "Fehlt: Faser 1", "T45: Fackel ohne Faser: '%s'" % b.message)
	inv.items = {&"wood": 1, &"fiber": 1}
	var ut := b.place(&"torch", Vector3(ox + 3.0, h, oz), 0)
	_expect(ut > 0 and inv.count(&"wood") == 0 and inv.count(&"fiber") == 0, "T45: Fackel kostet nicht exakt 1 Holz + 1 Faser (Holz %d, Faser %d)" % [inv.count(&"wood"), inv.count(&"fiber")])
	# Bienenkorb: Wachs waechst ueber simulierte Zeit, begrenzt
	var hr := Recipes.find(&"beehive")
	_expect(hr["produces"]["kind"] == &"wax" and hr["produces"]["cap"] == 5, "T45: Bienenkorb-Rezept")
	inv.items = {&"wood": 6, &"fiber": 2}
	var uh := b.place(&"beehive", Vector3(ox - 3.0, h, oz), 0)
	_expect(uh > 0 and b.hive_stock(uh) == 0, "T45: Bienenkorb (%s)" % b.message)
	b.tick_hives(3.0)
	_expect(b.hive_stock(uh) == 0, "T147: nach 3 h schon Wachs (%.2f)" % float(b.piece_by_uid(uh)["wax"]))
	b.tick_hives(1.0)
	_expect(b.hive_stock(uh) == 1, "T147: nach 4 Spielstunden (10 Echtminuten) nicht 1 Wachs (%.2f)" % float(b.piece_by_uid(uh)["wax"]))
	b.tick_hives(1000.0)
	_expect(b.hive_stock(uh) == 5 and float(b.piece_by_uid(uh)["wax"]) == 5.0, "T45: Wachs nicht auf 5 begrenzt (%.2f)" % float(b.piece_by_uid(uh)["wax"]))
	_expect(b.nearest_hive(Vector3(ox - 3.5, h, oz + 1.0)) == uh and b.nearest_hive(Vector3(ox - 3.0, h, oz + 6.0)) < 0, "T45: Sammelreichweite")
	var got := b.collect_hive(uh)
	_expect(got == 5 and inv.count(&"wax") == 5 and b.hive_stock(uh) == 0 and b.collect_hive(uh) == 0, "T45: Wachs sammeln (%d, Inventar %d)" % [got, inv.count(&"wax")])
	# Kerze: 1 Wachs; auf Tisch stellbar
	_expect(Recipes.find(&"candle")["cost"] == {&"wax": 1}, "T45: Kerzenkosten")
	inv.items = {&"wood": 6}
	var utb := b.place(&"table", Vector3(ox, h, oz + 4.0), 0)
	_expect(utb > 0, "T45: Tisch (%s)" % b.message)
	var T: Vector3 = b.piece_by_uid(utb)["pos"]
	var top := T.y + 0.8
	_expect(b.place(&"candle", Vector3(T.x, top, T.z), 0) < 0 and b.message == "Fehlt: Wachs 1", "T45: Kerze ohne Wachs: '%s'" % b.message)
	inv.items = {&"wax": 1}
	var uc := b.place(&"candle", Vector3(T.x + 0.2, top + 0.05, T.z), 0)
	_expect(uc > 0 and inv.count(&"wax") == 0, "T45: Kerze (1 Wachs) nicht gesetzt: %s" % b.message)
	var C: Vector3 = b.piece_by_uid(uc)["pos"]
	_expect(absf(C.y - top) < 0.01 and b.is_supported(uc), "T45: Kerze nicht auf der Tischplatte (y %.2f, Platte %.2f)" % [C.y, top])
	inv.items = {&"wax": 1}
	var ug := b.place(&"candle", Vector3(ox + 8.0, h, oz), 0)
	_expect(ug > 0 and absf(b.piece_by_uid(ug)["pos"].y - f.height_at(b.piece_by_uid(ug)["pos"].x, b.piece_by_uid(ug)["pos"].z)) < 0.01, "T45: Kerze am Boden")
	# Tag/Nacht
	var tod := TimeOfDay.new()
	b.set_daylight(tod.daylight(13.0))
	var tn: float = b.light_energy(ut)
	_expect(tn == 0.0 and b.light_energy(uc) == 0.0 and b.light_energy(ug) == 0.0, "T45: um 13:00 Licht nicht aus (Fackel %.2f, Kerze %.2f)" % [tn, b.light_energy(uc)])
	_expect(not (b._nodes[ut].get_node("Light") as OmniLight3D).visible, "T45: Fackellicht tagsueber sichtbar")
	b.set_daylight(tod.daylight(22.0))
	_expect(absf(b.light_energy(ut) - 1.4) < 0.01 and absf(b.light_energy(uc) - 0.5) < 0.01, "T45: um 22:00 Licht nicht an (Fackel %.2f, Kerze %.2f)" % [b.light_energy(ut), b.light_energy(uc)])
	_expect(b.light_energy(uc) < b.light_energy(ut), "T45: Kerze nicht schwaecher als Fackel")
	b.set_daylight(tod.daylight(13.0))
	inv.items = {&"wood": 1, &"fiber": 1}
	var ut2 := b.place(&"torch", Vector3(ox + 4.5, h, oz + 2.0), 0)
	_expect(ut2 > 0 and b.light_energy(ut2) == 0.0, "T45: bei Tag neu gesetzte Fackel leuchtet")
	b.set_daylight(tod.daylight(5.0))
	var dawn := b.light_energy(ut)
	b.set_daylight(tod.daylight(6.5))
	_expect(dawn > b.light_energy(ut) and b.light_energy(ut) >= 0.0, "T45: Licht blendet zum Morgen nicht aus (5:00 %.2f, 6:30 %.2f)" % [dawn, b.light_energy(ut)])
	# Kerze faellt, wenn der Tisch weg ist
	b.remove(utb)
	_expect(not b.is_supported(uc), "T45: Kerze schwebt nach Tisch-Abriss")
	# Spielstand: Wachs im Korb bleibt
	var w := _sg_world(1337)
	var wb: Builder = w["b"]
	var winv: Inventory = w["inv"]
	winv.items = {&"wood": 4, &"stone": 4}
	wb.place(&"workbench", Vector3(ox, h, oz), 0)
	winv.items = {&"wood": 6, &"fiber": 2}
	var wh := wb.place(&"beehive", Vector3(ox - 3.0, h, oz), 0)
	wb.tick_hives(6.0)   # T147: 0,25 Wachs je Spielstunde -> 1,5
	var d := _sg_capture(w)
	var parsed := Savegame.parse(Savegame.to_text(d))
	var c := _sg_world(1337)
	var err := Savegame.apply(parsed["data"], c["pl"], c["tod"], c["inv"], c["b"], c["g"])
	_expect(err == "" and absf(float((c["b"] as Builder).piece_by_uid(wh)["wax"]) - 1.5) < 0.001, "T45: Wachs im Spielstand (%s, %s)" % [err, str((c["b"] as Builder).piece_by_uid(wh).get("wax"))])
	tod.free()
	print("INFO T45: Fackel 1 Holz + 1 Faser; Wachs 0,25/h (1 je 4 Spielstunden = 10 Echtminuten, T147), Korb fasst 5; Licht 13:00 aus, 22:00 an (Fackel %.1f, Kerze %.1f)" % [1.4, 0.5])


## T56: Fackel stehend und an der Wand (eine Fackel, zwei Setzarten): Hoehe, keine Ueberlappung, Licht nachts, Kosten, Halt.
func _test_walltorch() -> void:
	var f := _field(1337)
	var sp := _flat_square(f)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	var inv := Inventory.new()
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	inv.items = {&"wood": 40, &"stone": 4, &"fiber": 10}
	_expect(b.place(&"workbench", Vector3(ox, h, oz), 0) > 0, "T56: Werkbank")
	_expect(Recipes.find(&"walltorch").size() > 0 and Recipes.list().all(func(r): return r["id"] != &"walltorch"), "T56: Wandfackel nicht verborgen (Hotbar/Panel)")
	_expect(Recipes.find(&"walltorch")["cost"] == Recipes.find(&"torch")["cost"], "T56: Kosten der Varianten verschieden")
	# Wand 3 m neben der Werkbank
	var wl := b.place(&"wall", Vector3(ox + 4.0, h, oz + 2.0), 0)
	_expect(wl > 0, "T56: Testwand: %s" % b.message)
	var wp: Vector3 = b.piece_by_uid(wl)["pos"]
	# freistehend: weit von der Wand, am Boden
	var w0 := inv.count(&"wood")
	var f0 := inv.count(&"fiber")
	var us := b.place(&"torch", Vector3(ox + 4.0, h, oz + 6.0), 0)
	_expect(us > 0 and b.piece_by_uid(us)["id"] == &"torch", "T56: freistehende Fackel nicht als torch gesetzt (%s)" % b.message)
	var sp_pos: Vector3 = b.piece_by_uid(us)["pos"]
	_expect(absf(sp_pos.y - f.height_at(sp_pos.x, sp_pos.z)) < 0.01, "T56: freistehende Fackel nicht am Boden (y %.2f, Gelaende %.2f)" % [sp_pos.y, f.height_at(sp_pos.x, sp_pos.z)])
	_expect(w0 - inv.count(&"wood") == 1 and f0 - inv.count(&"fiber") == 1, "T56: Kosten stehend")
	# an der Wand: Zielpunkt 0,2 m vor der Wandflaeche (Seite +z und Seite -z), auf Augenhoehe der Wand
	var heights := []
	var uw := []
	for side in [1.0, -1.0]:
		var aim := Vector3(wp.x + 0.5, wp.y + 1.7, wp.z + side * 0.32)
		w0 = inv.count(&"wood")
		f0 = inv.count(&"fiber")
		var u := b.place(&"torch", aim, 0)
		_expect(u > 0 and b.piece_by_uid(u)["id"] == &"walltorch", "T56: Fackel an Wand (Seite %.0f) nicht als Wandfackel gesetzt (%s)" % [side, b.message])
		if u < 0:
			continue
		uw.append(u)
		var tp: Dictionary = b.piece_by_uid(u)
		var rel: float = tp["pos"].y - wp.y
		heights.append(rel)
		_expect(rel >= 1.5 and rel <= 2.5, "T56: Wandfackel nicht auf Wandhoehe (%.2f m ueber dem Wandfuss)" % rel)
		_expect(w0 - inv.count(&"wood") == 1 and f0 - inv.count(&"fiber") == 1, "T56: Kosten Wand")
		_expect(absf(tp["pos"].z - (wp.z + side * 0.125)) < 0.01, "T56: Halterung nicht auf der Wandflaeche (z %.3f, Flaeche %.3f)" % [tp["pos"].z, wp.z + side * 0.125])
		# keine Ueberlappung mit der Wand
		_expect(not Builder._boxes_overlap(Recipes.find(&"walltorch"), tp["pos"], tp["rot"], Recipes.find(&"wall"), wp, 0), "T56: Wandfackel ueberlappt die Wand (Seite %.0f)" % side)
		# Flamme liegt vor der Wand (weg von der Wand)
		var fb: Array = Builder._world_boxes(Recipes.find(&"walltorch"), tp["pos"], tp["rot"])[3]
		var flame_z: float = (fb[0].z + fb[1].z) * 0.5
		_expect((flame_z - wp.z) * side > 0.2, "T56: Flamme nicht vor der Wand (%.2f)" % flame_z)
		_expect(b.is_supported(u), "T56: Wandfackel ohne Halt")
	# Wand-Variante ohne Wand: nicht setzbar
	_expect(b.place(&"walltorch", Vector3(ox - 3.0, h + 1.8, oz - 3.0), 0) < 0 and b.message.contains("Wand"), "T56: Wandfackel frei in der Luft gesetzt (%s)" % b.message)
	# Leuchten: 22:00 an, 13:00 aus, beide Arten
	var tod := TimeOfDay.new()
	b.set_daylight(tod.daylight(13.0))
	_expect(b.light_energy(us) == 0.0 and b.light_energy(uw[0]) == 0.0, "T56: tags leuchtet eine Fackel")
	b.set_daylight(tod.daylight(22.0))
	_expect(b.light_energy(us) > 0.0 and b.light_energy(uw[0]) > 0.0 and b.light_energy(uw[1]) > 0.0, "T56: nachts leuchtet nicht jede Fackel (stehend %.2f, Wand %.2f)" % [b.light_energy(us), b.light_energy(uw[0])])
	tod.free()
	# Wand weg -> Wandfackel verliert den Halt (rot), Erstattung beim Abriss
	b.remove(wl)
	_expect(not b.is_supported(uw[0]) and not b.is_supported(uw[1]), "T56: Wandfackel haelt ohne Wand")
	w0 = inv.count(&"wood")
	_expect(b.remove(uw[0]) and inv.count(&"wood") == w0 + 1, "T56: Wandfackel-Abriss erstattet nicht")
	print("INFO T56: Wandfackel haengt %.2f / %.2f m ueber dem Wandfuss (Bereich 1,5 bis 2,5 m), Kosten 1 Holz + 1 Faser in beiden Varianten, nachts Energie %.1f" % [heights[0], heights[1], 1.4])
	b.free()

## T57: Fenster: Rezept (Stufe 1, Kosten), setzt sich wie eine Wand, blockiert den Spieler, Scheibe durchsichtig, deckt Niederschlag.
func _test_window() -> void:
	var r := Recipes.find(&"window")
	_expect(Recipes.valid(r) and Unlocks.stage(r) == 1 and r["place"] == &"wall" and r["cost"] == {&"wood": 3, &"stone": 1} and is_equal_approx(Recipes.height(r), Recipes.height(Recipes.find(&"wall"))), "T57: Rezept Fenster (Stufe %d, Kosten %s, Hoehe %.2f gegen Wand %.2f)" % [Unlocks.stage(r), str(r["cost"]), Recipes.height(r), Recipes.height(Recipes.find(&"wall"))])
	_expect(not Unlocks.check(r, {})["ok"] and Unlocks.check(r, {})["reason"] == "Werkbank noetig", "T57: Fenster ohne Werkbank nicht gesperrt")
	var f := _field(1337)
	var sq := _flat_square(f)
	var ox := snappedf(sq.x, 2.0)
	var oz := snappedf(sq.y, 2.0)
	var h := f.height_at(ox, oz)
	var b := _builder(f)
	b.inventory.items = {&"wood": 40, &"stone": 10, &"fiber": 4}
	_expect(b.place(&"window", Vector3(ox, h, oz), 1) < 0 and b.message == "Werkbank noetig", "T57: Fenster ohne Werkbank gesetzt (%s)" % b.message)
	_expect(b.place(&"workbench", Vector3(ox - 4.0, h, oz + 3.0), 0) > 0, "T57: Werkbank (%s)" % b.message)
	var wood0 := b.inventory.count(&"wood")
	var stone0 := b.inventory.count(&"stone")
	# T75: ohne Wand an der Stelle abgelehnt, nichts bezahlt; mit Wand ersetzt das Fenster genau diese Wand
	var pieces0 := b.pieces.size()
	_expect(b.place(&"window", Vector3(ox, h, oz), 1) < 0 and b.message == "Fenster braucht eine Wand an der Stelle" and b.inventory.count(&"wood") == wood0 and b.inventory.count(&"stone") == stone0 and b.pieces.size() == pieces0, "T75: Fenster ohne Wand: '%s'" % b.message)
	var uwall := b.place(&"wall", Vector3(ox, h, oz), 1)
	_expect(uwall > 0 and b.pieces.size() == pieces0 + 1, "T75: Wand fuer das Fenster (%s)" % b.message)
	var uw := b.place(&"window", Vector3(ox, h, oz), 1)
	_expect(uw > 0 and b.pieces.size() == pieces0 + 1 and b.piece_by_uid(uwall).is_empty() and b.piece_by_uid(uw)["id"] == &"window", "T75: Fenster ersetzt die Wand (Module %d, vorher %d): %s" % [b.pieces.size(), pieces0 + 1, b.message])
	_expect(wood0 - b.inventory.count(&"wood") == 3 and stone0 - b.inventory.count(&"stone") == 1, "T75: Nettokosten sind die des Fensters (Holz -%d, Stein -%d; Wand erstattet)" % [wood0 - b.inventory.count(&"wood"), stone0 - b.inventory.count(&"stone")])
	var after_wood := b.inventory.count(&"wood")
	var after_stone := b.inventory.count(&"stone")
	_expect(b.remove(uw) and b.inventory.count(&"wood") == after_wood + 3 and b.inventory.count(&"stone") == after_stone + 1 and b.piece_by_uid(uw).is_empty(), "T75: Abriss erstattet Fensterkosten (Holz +%d, Stein +%d)" % [b.inventory.count(&"wood") - after_wood, b.inventory.count(&"stone") - after_stone])
	b.place(&"wall", Vector3(ox, h, oz), 1)
	uw = b.place(&"window", Vector3(ox, h, oz), 1)
	wood0 = b.inventory.count(&"wood") + 3
	stone0 = b.inventory.count(&"stone") + 1
	_expect(uw > 0, "T57: Fenster nicht gesetzt: %s" % b.message)
	var wp: Dictionary = b.piece_by_uid(uw)
	var wall_ref := b.snap(&"wall", Vector3(ox, h, oz), 1)
	_expect(wp["pos"].is_equal_approx(wall_ref["pos"]) and wp["rot"] == wall_ref["rot"], "T57: Fenster sitzt nicht wie eine Wand (%s gegen %s)" % [wp["pos"], wall_ref["pos"]])
	_expect(wood0 - b.inventory.count(&"wood") == 3 and stone0 - b.inventory.count(&"stone") == 1, "T57: Kosten (Holz -%d, Stein -%d)" % [wood0 - b.inventory.count(&"wood"), stone0 - b.inventory.count(&"stone")])
	# gleiche Kante zweimal belegt -> abgelehnt (wie Wand)
	_expect(b.place(&"wall", Vector3(ox, h, oz), 1) < 0 and b.message == "Platz belegt", "T57: Wand auf Fenster erlaubt (%s)" % b.message)
	# Dach liegt auf dem Fenster auf (gleiche Oberkante wie Wand)
	_expect(b.place(&"roof", Vector3(wp["pos"].x - 0.3, wp["pos"].y + 3.0, wp["pos"].z), 1) > 0, "T57: Dach nicht auf Fenster: %s" % b.message)
	# Material: Rahmen deckend, Scheibe durchsichtig
	var node: Node3D = b._nodes[uw]
	var glass := 0
	var opaque := 0
	for mi in node.get_children():
		var m := (mi as MeshInstance3D).material_override as StandardMaterial3D
		if m.has_meta("glass"):
			glass += 1
			_expect(m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and m.albedo_color.a < 0.4 and m.albedo_color.a > 0.05, "T57: Scheibe nicht durchsichtig (a %.2f)" % m.albedo_color.a)
		else:
			opaque += 1
			_expect(m.albedo_color.a == 1.0 and m.transparency == BaseMaterial3D.TRANSPARENCY_DISABLED, "T57: Rahmen durchsichtig")
	_expect(glass == 1 and opaque == 4, "T57: %d Scheiben, %d Rahmenteile" % [glass, opaque])
	# Spieler wird blockiert, auch in der Mitte der Scheibe (Wand Rot 1: quer zur x-Achse)
	var P: Vector3 = wp["pos"]
	var blocked := _player(f, P.x - 6.0, P.z)
	blocked.builder = b
	blocked.yaw = -PI * 0.5
	_walk(blocked, 300, Vector2(0, 1))
	_expect(blocked.position.x <= P.x - 0.03 - PlayerController.BODY_RADIUS + 0.02 and blocked.position.x > P.x - 1.5, "T57: Fenster durchlaufen (x %.2f, Fenster %.2f)" % [blocked.position.x, P.x])
	# und seitlich am Rahmen
	var blocked2 := _player(f, P.x - 6.0, P.z + 1.75)
	blocked2.builder = b
	blocked2.yaw = -PI * 0.5
	_walk(blocked2, 300, Vector2(0, 1))
	_expect(blocked2.position.x <= P.x - 0.125 - PlayerController.BODY_RADIUS + 0.02 and blocked2.position.x > P.x - 1.5, "T57: Fensterrahmen durchlaufen (x %.2f)" % blocked2.position.x)
	# Niederschlag: Abdeckung im Fenstervolumen, Teilchen darin fehlen; daneben (freie Luft) unveraendert
	var wt := Weather.new()
	wt.cover_builder = b
	wt.refresh_cover(Vector3(P.x, P.y, P.z), true)
	_expect(wt.covered_at(Vector3(P.x, P.y + 1.0, P.z)) and wt.covered_at(Vector3(P.x, P.y + 2.9, P.z + 1.0)), "T57: Fenstervolumen deckt nicht")
	_expect(not wt.covered_at(Vector3(P.x + 1.5, P.y + 1.0, P.z)) and not wt.covered_at(Vector3(P.x, P.y + 3.4, P.z)), "T57: Abdeckung ausserhalb des Fensters")
	for kind in [true, false]:
		var in_all := 0
		var in_vis := 0
		var out_all := 0
		var out_vis := 0
		var cam := Vector3(P.x, P.y + 1.0, P.z)
		for ti in 120:
			var t := float(ti) * 1.3
			for id in (Weather.RAIN_N if kind else Weather.SNOW_N):
				var q := Weather.particle_pos(id, t, cam, kind)
				if q.y < P.y + 0.1 or q.y > P.y + 2.9:
					continue
				if absf(q.x - P.x) < 0.1 and absf(q.z - P.z) < 2.0:
					in_all += 1
					if not wt.covered_at(q):
						in_vis += 1
				elif absf(q.x - (P.x + 1.5)) < 0.1 and absf(q.z - P.z) < 2.0:
					out_all += 1
					if not wt.covered_at(q):
						out_vis += 1
		var nm := "Regen" if kind else "Schnee"
		print("INFO T57 %s: im Fenstervolumen %d von %d sichtbar, daneben %d von %d" % [nm, in_vis, in_all, out_vis, out_all])
		_expect(in_all > 5 and in_vis == 0, "T57: %s im Fenster sichtbar (%d von %d)" % [nm, in_vis, in_all])
		_expect(out_all > 5 and out_vis == out_all, "T57: %s neben dem Fenster veraendert (%d von %d)" % [nm, out_vis, out_all])
	wt.free()
	print("INFO T57: Fenster Stufe %d (Werkbank), Kosten Holz 3 + Stein 1, 4 x 3 m wie eine Wand, Scheibe Alpha %.2f" % [Unlocks.stage(r), 0.22])
	b.free()

## T60: Kreatur: Revier, Licht, Kampf, Ohnmacht (Herzen), Tag/Nacht.
func _make_creatures(f: HeightField, ru: Ruins, vit: Vitals, b: Builder = null) -> Creatures:
	var c := Creatures.new()
	c.setup(f, null, b, ru, vit)
	c.generate(1337)
	return c

func _test_creatures() -> void:
	var f := _field(1337)
	var ru := Ruins.new()
	ru.generate(f, 1337)
	var vit := Vitals.new()
	var c := _make_creatures(f, ru, vit)
	var n_sites := ru.sites.size()
	_expect(c.list.size() == mini(2 * (n_sites - 1), 48 - 8 - 8 - 8 - 4) and c.list.size() > 3, "T60/T549: Kreaturen %d bei %d Ruinen (zwei je Ruine ohne Tutorial-Ruine, Platz neben 8 Laeufern, 8 Waechtern, 8 Woelfen, 4 Riesen)" % [c.list.size(), n_sites])
	var c2 := _make_creatures(f, ru, Vitals.new())
	_expect(c.list.map(func(e): return e["pos"]) == c2.list.map(func(e): return e["pos"]), "T60: Verteilung nicht deterministisch")
	for e in c.list:
		_expect(Vector2(e["pos"].x - e["home"].x, e["pos"].z - e["home"].z).length() <= Creatures.REVIER_R, "T60: Start ausserhalb des Reviers")
	var far := Vector3(INF, 0, INF)
	# --- Revier: 20 Spielminuten, der Spieler kreist nachts um das Revier (lockt die Kreatur an den Rand)
	var maxd := 0.0
	var cr := c.list[0]
	var home: Vector3 = cr["home"]
	c.night = 1.0
	for k in 12000:
		var a := float(k) * 0.01
		var pp := Vector3(home.x + cos(a) * (14.0 + 12.0 * sin(a * 0.37)), home.y, home.z + sin(a) * (14.0 + 12.0 * sin(a * 0.37)))
		c.advance(0.1, pp, [])
		maxd = maxf(maxd, Vector2(cr["pos"].x - home.x, cr["pos"].z - home.z).length())
		vit.restore()   # der Spieler soll nicht ohnmaechtig werden: nur das Revier wird gemessen
	_expect(maxd <= Creatures.REVIER_R + 0.01 and maxd > 5.0, "T60: Revier verlassen oder nie bewegt (max %.2f m, Revier %.0f m)" % [maxd, Creatures.REVIER_R])
	# --- Tag/Nacht: Aktivitaet ohne Spieler (zurueckgelegter Weg in 10 Spielminuten) und Verfolgung bei 15 m Abstand
	var act := {}
	for nt in [0.0, 1.0]:
		var cc := _make_creatures(f, ru, Vitals.new())
		cc.night = nt
		for k in 6000:
			cc.advance(0.1, far, [])
		var tot := 0.0
		for e in cc.list:
			tot += e["moved"]
		act[nt] = tot / float(cc.list.size())
		cc.free()
	_expect(act[1.0] > 2.0 * act[0.0] and act[0.0] > 0.0, "T60: nachts nicht aktiver (Tag %.0f m, Nacht %.0f m je Kreatur in 10 min)" % [act[0.0], act[1.0]])
	var chase := {}
	for nt in [0.0, 1.0]:
		var cc := _make_creatures(f, ru, Vitals.new())
		cc.night = nt
		var e0 := cc.list[0]
		var h0: Vector3 = e0["home"]
		e0["pos"] = Vector3(h0.x + 3.0, f.height_at(h0.x + 3.0, h0.z), h0.z)
		var pp := Vector3(h0.x + 3.0 + 15.0, f.height_at(h0.x + 18.0, h0.z), h0.z)
		for k in 20:
			cc.advance(0.1, pp, [])
		chase[nt] = e0["state"] == &"chase"
		cc.free()
	_expect(chase[1.0] and not chase[0.0], "T60: Verfolgung bei 15 m: nachts %s, tags %s" % [chase[1.0], chase[0.0]])
	# --- Licht: Spieler 8 m von der Kreatur, nachts; ohne Licht greift sie an, mit Fackel haelt sie Abstand
	var dmin := {}
	var hearts_after := {}
	for lit in [false, true]:
		var v2 := Vitals.new()
		var cc := _make_creatures(f, ru, v2)
		cc.night = 1.0
		var e1 := cc.list[0]
		var h1: Vector3 = e1["home"]
		e1["pos"] = Vector3(h1.x + 9.0, f.height_at(h1.x + 9.0, h1.z), h1.z)   # ausserhalb der Ruinenmauern
		var pp := Vector3(h1.x + 15.0, f.height_at(h1.x + 15.0, h1.z), h1.z)
		var best := 1e9
		for k in 400:
			var src := [{"pos": pp, "r": Creatures.LIGHT_R}] if lit else []
			cc.advance(0.1, pp, src)
			v2.advance(0.1)
			best = minf(best, Vector2(pp.x - e1["pos"].x, pp.z - e1["pos"].z).length())
		dmin[lit] = best
		hearts_after[lit] = v2.hearts
		cc.free()
	_expect(dmin[false] <= Creatures.ATTACK_R + 0.3 and hearts_after[false] < 3, "T60: ohne Licht kein Angriff (Abstand %.2f, Herzen %d)" % [dmin[false], hearts_after[false]])
	_expect(dmin[true] >= Creatures.LIGHT_R - 0.5 and hearts_after[true] == 3, "T60: Fackel haelt die Kreatur nicht fern (Abstand %.2f, Herzen %d)" % [dmin[true], hearts_after[true]])
	# gebaute Fackel und Hand-Fackel liefern Lichtquellen (nachts), tags keine
	var bf := _builder(f)
	var sq := _flat_square(f)
	var ox := snappedf(sq.x, 2.0)
	var oz := snappedf(sq.y, 2.0)
	var hh := f.height_at(ox, oz)
	bf.inventory.items = {&"wood": 20, &"stone": 8, &"fiber": 4}
	bf.place(&"workbench", Vector3(ox - 4.0, hh, oz), 0)
	var ut := bf.place(&"torch", Vector3(ox, hh, oz + 2.0), 0)
	_expect(ut > 0, "T60: Testfackel: %s" % bf.message)
	var tdn := TimeOfDay.new()
	bf.set_daylight(tdn.daylight(22.0))
	var hand := HandTool.new()
	hand.setup(bf.inventory, bf, null)
	hand.owned[&"torch"] = true
	hand.select(&"torch")
	hand.set_daylight(tdn.daylight(22.0))
	var src_n := Creatures.light_sources(hand, Vector3(ox, hh, oz), bf)
	bf.set_daylight(tdn.daylight(13.0))
	hand.set_daylight(tdn.daylight(13.0))
	var src_d := Creatures.light_sources(hand, Vector3(ox, hh, oz), bf)
	_expect(src_n.size() == 2 and src_d.is_empty(), "T60: Lichtquellen nachts %d (Soll 2: gebaute + Hand-Fackel), tags %d" % [src_n.size(), src_d.size()])
	tdn.free()
	# --- Kampf: drei Treffer mit Werkzeug erledigen sie, leere Hand schadet nicht, Winkel und Reichweite zaehlen
	var vc := Vitals.new()
	var cx := _make_creatures(f, ru, vc)
	cx.night = 0.0
	var ek := cx.list[0]
	var hk: Vector3 = ek["home"]
	ek["pos"] = Vector3(hk.x, f.height_at(hk.x, hk.z), hk.z)
	var eye: Vector3 = Vector3(hk.x + 1.8, ek["pos"].y + 1.7, hk.z)
	var dir: Vector3 = (ek["pos"] + Vector3(0, 0.8, 0) - eye).normalized()
	_expect(cx.player_strike(eye, dir, 0) == -1 and ek["hp"] == Creatures.HP, "T60: leere Hand (Schaden 0) verletzt")
	_expect(cx.player_strike(eye, -dir, 2) == -1 and cx.player_strike(eye + Vector3(5, 0, 0), dir, 2) == -1 and ek["hp"] == Creatures.HP, "T60: Hieb trifft hinter dem Spieler oder aus 6 m")
	var p_before: Vector3 = ek["pos"]
	_expect(cx.player_strike(eye, dir, 2) == 0 and ek["hp"] == 4 and ek["state"] == &"stun", "T60: erster Treffer (hp %d, %s)" % [ek["hp"], ek["state"]])
	_expect(Vector2(ek["pos"].x - p_before.x, ek["pos"].z - p_before.z).length() > 0.5, "T60: kein Rueckstoss")
	ek["state"] = &"rest"
	var eye2: Vector3 = Vector3(ek["pos"].x + 1.8, ek["pos"].y + 1.7, ek["pos"].z)
	var dir2: Vector3 = (ek["pos"] + Vector3(0, 0.8, 0) - eye2).normalized()
	_expect(cx.player_strike(eye2, dir2, 2) == 0 and ek["hp"] == 2 and ek["state"] == &"stun", "T60: zweiter Treffer (hp %d)" % ek["hp"])
	ek["state"] = &"rest"
	var eye3: Vector3 = Vector3(ek["pos"].x + 1.8, ek["pos"].y + 1.7, ek["pos"].z)
	var dir3: Vector3 = (ek["pos"] + Vector3(0, 0.8, 0) - eye3).normalized()
	var alive0 := cx.alive_count()
	_expect(cx.player_strike(eye3, dir3, 2) == 0 and ek["state"] == &"dead" and cx.alive_count() == alive0 - 1, "T60: dritter Treffer erledigt sie nicht (%s)" % ek["state"])
	# T61-Nachtrag: Trefferrueckmeldung auf einer frischen Kreatur (Aufblitzen, Rueckstoss, Signal, Lebensanzeige) und Gegenprobe
	var cf := _make_creatures(f, ru, Vitals.new())
	cf.night = 0.0
	var cf_hits := []
	cf.hit_landed.connect(func(i, killed, _pos): cf_hits.append([i, killed]))
	var ef := cf.list[0]
	var hf: Vector3 = ef["home"]
	ef["pos"] = Vector3(hf.x, f.height_at(hf.x, hf.z), hf.z)
	ef["state"] = &"rest"
	ef["t"] = 99.0
	var eyef := Vector3(hf.x + 1.8, ef["pos"].y + 1.7, hf.z)
	var dirf: Vector3 = (ef["pos"] + Vector3(0, 0.8, 0) - eyef).normalized()
	cf.advance(0.05, Vector3(hf.x + 1.8, ef["pos"].y, hf.z), [])
	_expect(cf.bar_visible(0), "T61: Lebensanzeige nah nicht sichtbar")
	_expect(is_equal_approx(((cf._bars[0].material_override as ShaderMaterial).get_shader_parameter("frac")), 1.0), "T61: Lebensanzeige voll")
	cf.player_strike(eyef, -dirf, 2)
	cf.player_strike(eyef + Vector3(5, 0, 0), dirf, 2)
	_expect(cf.flash_level(0) == 0.0 and cf_hits.is_empty() and ef["hp"] == Creatures.HP, "T61: Hieb ins Leere blitzt auf (Aufhellung %.2f)" % cf.flash_level(0))
	var pos_f: Vector3 = ef["pos"]
	_expect(cf.player_strike(eyef, dirf, 2) == 0, "T61: Rueckmeldungstreffer")
	var kb := Vector2(ef["pos"].x - pos_f.x, ef["pos"].z - pos_f.z).length()
	var d_before := Vector2(pos_f.x - eyef.x, pos_f.z - eyef.z).length()
	var d_after := Vector2(ef["pos"].x - eyef.x, ef["pos"].z - eyef.z).length()
	_expect(cf.flash_level(0) == 1.0, "T61: Aufhellung nach Treffer nicht gesetzt (%.2f)" % cf.flash_level(0))
	_expect(d_after > d_before + 0.5 and kb > 0.5, "T61: Rueckstoss %.2f m, Abstand zum Spieler %.2f -> %.2f m" % [kb, d_before, d_after])
	_expect(cf_hits == [[0, false]], "T61: Treffer-Signal (Klang) %s" % str(cf_hits))
	cf.advance(0.05, eyef, [])
	_expect(cf.flash_level(0) > 0.0 and cf.flash_level(0) < 1.0, "T61: Aufhellung klingt nicht ab (%.2f)" % cf.flash_level(0))
	cf.advance(0.12, eyef, [])
	_expect(cf.flash_level(0) == 0.0, "T61: Aufhellung laeuft nach 0,15 s nicht ab (%.2f)" % cf.flash_level(0))
	_expect(is_equal_approx(((cf._bars[0].material_override as ShaderMaterial).get_shader_parameter("frac")), float(Creatures.HP - 2) / Creatures.HP), "T61: Lebensanzeige nach Treffer")
	print("INFO T61-Nachtrag: Rueckstoss %.2f m (Spieler %.2f -> %.2f m), Aufhellung %.2f s, Lebensanzeige sichtbar bis %.0f m, Trefferklang Sfx.hit (%d Samples)" % [kb, d_before, d_after, Creatures.FLASH_S, Creatures.BAR_R, Sfx.hit().size()])
	cf.free()
	# kehrt nach RESPAWN_S im Revier zurueck
	for k in int(Creatures.RESPAWN_S / 1.0) + 2:
		cx.advance(1.0, far, [])
	_expect(ek["state"] != &"dead" and ek["hp"] == Creatures.HP and Vector2(ek["pos"].x - hk.x, ek["pos"].z - hk.z).length() <= Creatures.REVIER_R, "T60: Kreatur kommt nicht zurueck (%s)" % ek["state"])
	# Werkzeug in der Hand: Schaden und Schlag-Signal in der Mitte des Hiebs
	var hw := HandTool.new()
	hw.setup(Inventory.new(), null, null)
	hw.owned[&"axe"] = true
	var got := []
	hw.struck.connect(func(d): got.append(d))
	hw.select(&"axe")
	hw.swing(false)
	for k in 30:
		hw.advance(0.02)
	_expect(got.is_empty(), "T60: Ernte-Hieb loest Schlag aus")
	hw.swing(true)
	for k in 30:
		hw.advance(0.02)
	_expect(got == [2], "T60: Schlag-Signal %s (Axt: 2 Schaden)" % str(got))
	hw.select(&"")
	_expect(hw.attack_damage() == 0, "T60: leere Hand hat Schaden")
	# --- Ohnmacht: Herzen in Vierteln (T158), Schonzeit, Nachwachsen
	var vv := Vitals.new()
	var fainted := []
	vv.fainted.connect(func(): fainted.append(true))
	_expect(vv.quarters == 12 and vv.hearts == 3, "T158: Ausgangslage 12 Viertel (%d)" % vv.quarters)
	_expect(vv.damage(4) and vv.quarters == 8 and not vv.damage(4) and vv.quarters == 8, "T60/T158: Schonzeit nach Treffer (%d)" % vv.quarters)
	vv.advance(1.1)
	vv.damage(4)
	vv.advance(1.1)
	_expect(fainted.is_empty() and vv.quarters == 4 and vv.hearts == 1, "T60: zu frueh ohnmaechtig")
	vv.damage(3)
	_expect(fainted.is_empty() and vv.quarters == 1 and vv.hearts == 1, "T158: 1 Viertel = angefangenes Herz (%d)" % vv.quarters)
	vv.advance(1.1)
	vv.damage(4)
	_expect(fainted.size() == 1 and vv.quarters == 0, "T60: keine Ohnmacht bei null Vierteln")
	vv.restore()
	_expect(vv.quarters == 12, "T60: restore")
	vv.damage(4)
	vv.advance(15.0 + 30.1)
	_expect(vv.quarters == 11, "T545: nach 15 + 30 s erst drei Viertel (%d)" % vv.quarters)
	vv.advance(10.0)
	_expect(vv.quarters == 12, "T158/T545: vier Viertel wachsen in 15 + 40 s nach (%d)" % vv.quarters)
	var vd := Vitals.new()
	vd.damage(4)
	vd.drain(1)
	_expect(vd.quarters == 7 and vd.drain(1) and vd.quarters == 6, "T158: andauernder Schaden (drain) laeuft an der Schonzeit vorbei (%d)" % vd.quarters)
	# Angriffe der Kreatur kosten Herzen im Takt ATTACK_CD bis zur Ohnmacht; Inventar bleibt (wird nie angefasst)
	var v3 := Vitals.new()
	var inv_snapshot := {&"wood": 7, &"stone": 3}
	var inv_live := inv_snapshot.duplicate()
	var faints := []
	v3.fainted.connect(func(): faints.append(true))
	var cy := _make_creatures(f, ru, v3)
	cy.night = 1.0
	var ey := cy.list[0]
	var hy: Vector3 = ey["home"]
	ey["pos"] = Vector3(hy.x, f.height_at(hy.x, hy.z), hy.z)
	var ppy := Vector3(hy.x + 2.0, f.height_at(hy.x + 2.0, hy.z), hy.z)
	var t_first := -1.0
	var t_faint := -1.0
	var tcur := 0.0
	for k in 300:
		cy.advance(0.05, ppy, [])
		v3.advance(0.05)
		tcur += 0.05
		if v3.hearts < 3 and t_first < 0.0:
			t_first = tcur
		if not faints.is_empty() and t_faint < 0.0:
			t_faint = tcur
	_expect(faints.size() == 1 and t_faint > 2.0 * Creatures.ATTACK_CD and inv_live == inv_snapshot, "T60: Ohnmacht durch Angriffe (Ohnmachten %d, nach %.1f s)" % [faints.size(), t_faint])
	print("INFO T60: %d Kreaturen (%d Ruinen, Tutorial-Ruine frei); Revier %.0f m (weitester Abstand %.1f m in 20 min); Nacht %.0f m gegen Tag %.0f m je Kreatur in 10 min (%.1fx); ohne Licht Abstand %.1f m und Herzen %d, mit Fackel Abstand %.1f m (Lichtradius %.1f m) und Herzen %d; Axt 2 von %d Trefferpunkten (3 Treffer), leere Hand 0; erste Ohnmacht nach %.1f s" % [c.list.size(), n_sites, Creatures.REVIER_R, maxd, act[1.0], act[0.0], act[1.0] / maxf(act[0.0], 0.001), dmin[false], hearts_after[false], dmin[true], Creatures.LIGHT_R, hearts_after[true], Creatures.HP, t_faint])
	for x in [c, c2, cx, cy, hw, hand, bf]:
		x.free()

## T59: Werkzeug in der Hand: Herstellen (Werkbank, Kosten), Handplatz (Q), Hieb (Winkel ueber die Dauer, Rueckkehr), Erntedauer ohne/mit Axt,
## Fackel leuchtet nachts, Spielstand, HUD und Panel.
## T81: Werkzeug im tiefen Wasser wegstecken (~0,3 s), an Land dasselbe wieder in der Hand, Fackel im Wasser dunkel, Ernten mit leerer Hand.
func _test_tool_swimming() -> void:
	await _settle(2)
	var f := _field(1337)
	var s := _flat_spot(f)
	var rig := _input_rig(f, snappedf(s.x, 2.0), snappedf(s.y, 2.0))
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.active = false
	b.player = player
	var hand := HandTool.new()
	hand.setup(b.inventory, b, player.camera)
	hand.player = player
	hand.owned[&"axe"] = true
	hand.owned[&"torch"] = true
	var tod := TimeOfDay.new()
	for tool in [&"axe", &"torch"]:
		hand.select(tool)
		hand.set_daylight(tod.daylight(22.0))
		var lit_before := hand.light_energy()
		var dropped := []
		player.swimming = true
		for i in 6:
			hand.advance(0.1)   # 0,6 s im Wasser
			dropped.append(hand._pivot.position.y)
		_expect(hand.current == &"" and hand.stowed == tool and hand.current_name() == "leer", "T81: %s im Wasser nicht weggesteckt (Hand '%s', stowed '%s')" % [tool, hand.current, hand.stowed])
		_expect(is_zero_approx(hand.light_energy()) and (tool != &"torch" or lit_before > 0.0), "T81: Fackel leuchtet im Wasser (%.2f, an Land %.2f)" % [hand.light_energy(), lit_before])
		# Uebergang: Modell sinkt stetig ueber ~0,3 s (kein Sprung)
		var max_step := 0.0
		for i in range(1, 3):
			max_step = maxf(max_step, absf(float(dropped[i]) - float(dropped[i - 1])))
		_expect(float(dropped[0]) < HandTool.REST_POS.y - 0.05 and float(dropped[2]) <= float(dropped[0]) and max_step < HandTool.STOW_DROP * 0.8, "T81: Uebergang %s" % str(dropped.map(func(v): return snappedf(v, 0.01))))
		# Cycle im Wasser tut nichts
		_expect(hand.cycle() == &"" and hand.current == &"", "T81: Q im Wasser nimmt ein Werkzeug")
		# Spielstand im Wasser: das weggesteckte Werkzeug zaehlt
		_expect(hand.current_or_stowed() == tool, "T81: Spielstand-Werkzeug")
		# an Land: dasselbe Werkzeug zurueck
		player.swimming = false
		for i in 6:
			hand.advance(0.1)
		_expect(hand.current == tool and hand.stowed == &"" and absf(hand._pivot.position.y - HandTool.REST_POS.y) < 0.001, "T81: %s nach dem Wasser nicht zurueck (Hand '%s')" % [tool, hand.current])
	# leere Hand bleibt leer
	hand.select(&"")
	player.swimming = true
	for i in 5:
		hand.advance(0.1)
	player.swimming = false
	for i in 5:
		hand.advance(0.1)
	_expect(hand.current == &"" and hand.stowed == &"", "T81: leere Hand wurde gefuellt")
	# Ernten im Wasser: leere Hand, Dauer wie ohne Werkzeug
	hand.select(&"axe")
	player.swimming = true
	for i in 5:
		hand.advance(0.1)
	_expect(hand.harvest_time(&"wood") == HandTool.HARVEST_BARE_S and hand.attack_damage() == 0, "T81: Ernten im Wasser (Dauer %.1f s)" % hand.harvest_time(&"wood"))
	print("INFO T81: Wegstecken in %.1f s (Absenkung %.2f m), Fackel im Wasser Energie 0, Hand nach dem Wasser wieder gefuellt" % [HandTool.STOW_S, HandTool.STOW_DROP])
	tod.free()
	hand.free()

## T72: Handlaterne: Verwitterte Karte noetig, Kosten exakt, leuchtet nachts schwaecher als die Fackel, belegt keinen Handplatz (Axt erntet weiter).
func _test_lantern() -> void:
	await _settle(2)
	var f := _field(1337)
	var s := _flat_spot(f)
	var rig := _input_rig(f, snappedf(s.x, 2.0), snappedf(s.y, 2.0))
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.active = false
	b.player = player
	var inv := b.inventory
	var hand := HandTool.new()
	hand.setup(inv, b, player.camera)
	var ox := player.position.x
	var oz := player.position.z
	inv.items = {&"wood": 20, &"stone": 10, &"fiber": 10, &"wax": 3}
	b.place(&"workbench", Vector3(ox + 2.0, f.height_at(ox + 2.0, oz), oz), 0)
	inv.items = {&"wood": 20, &"stone": 10, &"fiber": 10, &"wax": 3}
	_expect(HandTool.TOOLS[&"lantern"]["cost"] == {&"wood": 2, &"fiber": 1, &"wax": 1}, "T72: Kosten im Rezept")
	_expect(not hand.craft(&"lantern") and hand.message == "Fundstueck fehlt: Verwitterte Karte" and not hand.owned.has(&"lantern"), "T72: ohne Karte hergestellt (%s)" % hand.message)
	b.funde[&"verwitterte_karte"] = true
	inv.items = {&"wood": 20, &"fiber": 10, &"wax": 0}
	_expect(not hand.craft(&"lantern") and hand.message == "Fehlt: Wachs 1", "T72: ohne Wachs hergestellt (%s)" % hand.message)
	inv.items = {&"wood": 20, &"stone": 10, &"fiber": 10, &"wax": 3}
	hand.owned[&"axe"] = true
	hand.select(&"axe")
	_expect(hand.craft(&"lantern") and inv.count(&"wood") == 18 and inv.count(&"fiber") == 9 and inv.count(&"wax") == 2 and inv.count(&"stone") == 10, "T72: Kosten 2 Holz + 1 Faser + 1 Wachs")
	_expect(hand.current == &"axe" and hand.owned.has(&"lantern"), "T72: Laterne nahm die Hand (aktuell '%s')" % hand.current)
	# Licht: nachts an, tags aus, schwaecher und kuerzer als die Fackel
	var tod := TimeOfDay.new()
	hand.set_daylight(tod.daylight(22.0))
	var night_e := hand.lantern_energy()
	hand.set_daylight(tod.daylight(13.0))
	var day_e := hand.lantern_energy()
	_expect(night_e > 0.0 and is_zero_approx(day_e), "T72: Energie nachts %.2f, tags %.2f" % [night_e, day_e])
	_expect(night_e < HandTool.TORCH_ENERGY and HandTool.LANTERN_RANGE < 9.0, "T72: nicht schwaecher als die Fackel (%.2f gegen %.2f, Reichweite %.0f m gegen 9 m)" % [night_e, HandTool.TORCH_ENERGY, HandTool.LANTERN_RANGE])
	# Hand frei: Q wechselt weiter Axt/Fackel/leer ohne Laterne, Axt hat ihre Erntedauer und schlaegt zu
	hand.select(&"axe")
	_expect(hand.harvest_time(&"wood") == HandTool.HARVEST_AXE_S[&"wood"] and hand.attack_damage() == HandTool.DAMAGE[&"axe"], "T72: Axt mit Laterne im Gepaeck")
	var hits := []
	hand.struck.connect(func(dmg): hits.append(dmg))
	hand.force_captured = true
	hand.swing(true)
	hand.advance(0.3)
	_expect(hits == [2], "T72: Hieb mit Laterne im Gepaeck %s" % str(hits))
	hand.advance(0.3)
	hand.select(&"")
	var order := []
	for k in 3:
		order.append(hand.cycle())
	_expect(not order.has(&"lantern"), "T72: Laterne im Handplatz-Wechsel %s" % str(order))
	_expect(hand._lantern.visible and hand._lantern_light.omni_range == HandTool.LANTERN_RANGE, "T72: Laternenmodell")
	# Spielstand: Besitz bleibt
	var w := _sg_world(1337)
	var h2 := HandTool.new()
	h2.setup(w["inv"], w["b"], null)
	h2.owned[&"lantern"] = true
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"], null, null, null, h2)
	var w2 := _sg_world(1337)
	var h3 := HandTool.new()
	h3.setup(w2["inv"], w2["b"], null)
	_expect(Savegame.apply(Savegame.parse(Savegame.to_text(d))["data"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"], null, null, null, h3) == "" and h3.owned.has(&"lantern"), "T72: Besitz im Spielstand")
	print("INFO T72: Handlaterne Energie %.2f, Reichweite %.0f m (Fackel %.1f, 9 m)" % [night_e, HandTool.LANTERN_RANGE, HandTool.TORCH_ENERGY])
	tod.free()
	for n in [hand, h2, h3]:
		n.free()

func _test_hand_tool() -> void:
	root.size = Vector2i(1280, 720)
	await _settle(2)
	var f := _field(1337)
	var s := _flat_spot(f)
	var rig := _input_rig(f, snappedf(s.x, 2.0), snappedf(s.y, 2.0))
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.active = false
	b.player = player
	var inv := b.inventory
	inv.items = {&"wood": 40, &"stone": 10, &"fiber": 10}
	var hand := HandTool.new()
	hand.setup(inv, b, player.camera)
	_expect(hand.current == &"" and hand.current_name() == "leer" and hand.cycle() == &"", "T59: Start nicht leer / cycle ohne Werkzeug")
	# Werkzeugstufe: ohne Werkbank gesperrt, Kosten exakt, nie teilweise
	var w0 := inv.count(&"wood")
	var s0 := inv.count(&"stone")
	_expect(not hand.craft(&"axe") and hand.message == "Werkbank noetig" and inv.count(&"wood") == w0, "T59: Axt ohne Werkbank hergestellt (%s)" % hand.message)
	var ox := player.position.x
	var oz := player.position.z
	_expect(b.place(&"workbench", Vector3(ox + 2.0, f.height_at(ox + 2.0, oz), oz), 0) > 0, "T59: Werkbank (%s)" % b.message)
	inv.items = {&"wood": 3, &"stone": 1, &"fiber": 0}
	_expect(not hand.craft(&"axe") and hand.message == "Fehlt: Stein 1" and inv.count(&"wood") == 3 and inv.count(&"stone") == 1, "T59: Axt mit zu wenig Stein (%s)" % hand.message)
	inv.items = {&"wood": 10, &"stone": 5, &"fiber": 3}
	_expect(hand.craft(&"axe") and inv.count(&"wood") == 7 and inv.count(&"stone") == 3 and hand.owned.has(&"axe") and hand.current == &"axe", "T59: Axt Kosten 3 Holz + 2 Stein (Holz %d, Stein %d)" % [inv.count(&"wood"), inv.count(&"stone")])
	_expect(not hand.craft(&"axe") and hand.message == "Schon hergestellt", "T59: Axt doppelt hergestellt")
	_expect(hand.craft(&"torch") and inv.count(&"wood") == 6 and inv.count(&"fiber") == 2, "T59: Fackel Kosten 1 Holz + 1 Faser")
	# Handplatz: Axt -> Fackel -> leer -> Axt, Modell sichtbar nur fuer das Werkzeug in der Hand
	hand.select(&"")
	var order := []
	for k in 4:
		order.append(hand.cycle())
	_expect(order == [&"axe", &"torch", &"", &"axe"], "T59: Handplatz-Reihenfolge %s" % str(order))
	_expect(hand._models[&"axe"].visible and not hand._models[&"torch"].visible, "T59: Modell nicht nur fuer das Werkzeug in der Hand")
	hand.select(&"")
	_expect(not hand._models[&"axe"].visible and not hand._models[&"torch"].visible, "T59: leere Hand zeigt ein Modell")
	var q := InputEventKey.new()
	q.physical_keycode = KEY_Q
	q.pressed = true
	hand._unhandled_input(q)
	_expect(hand.current == &"axe", "T59: Q wechselt nicht")
	hand.blocked = true
	hand._unhandled_input(q)
	_expect(hand.current == &"axe", "T59: Q wirkt bei offenem Panel")
	hand.blocked = false
	# Hieb: Winkel ueber die Dauer, kehrt zurueck
	for id in [&"axe", &"torch"]:
		hand.select(id)
		var rest := hand._pivot.rotation
		hand.swing()
		var peak := 0.0
		var rot_peak := 0.0
		var t := 0.0
		var swung_back := false
		while t < HandTool.SWING_S + 0.1:
			hand.advance(0.02)
			t += 0.02
			peak = maxf(peak, hand.swing_angle())
			rot_peak = maxf(rot_peak, absf(hand._pivot.rotation.x - rest.x))
			if t > HandTool.SWING_S + 0.02 and not hand.is_swinging():
				swung_back = true
		_expect(peak >= HandTool.SWING_PEAK[id] * 0.95 and rot_peak > 0.4 * HandTool.SWING_PEAK[id], "T59: %s Hieb ohne Bewegung (Spitze %.2f rad, Pose %.2f)" % [id, peak, rot_peak])
		_expect(swung_back and hand.swing_angle() == 0.0 and hand._pivot.rotation.is_equal_approx(rest), "T59: %s Hieb kehrt nicht zurueck" % id)
	hand.select(&"")
	hand.swing()
	_expect(not hand.is_swinging(), "T59: leere Hand schlaegt")
	# Erntedauer: Zahlen
	_expect(hand.harvest_time(&"wood") == 1.2 and hand.harvest_time(&"stone") == 1.2 and hand.harvest_time(&"fiber") == 1.2, "T59: Erntedauer ohne Werkzeug")
	hand.select(&"axe")
	_expect(hand.harvest_time(&"wood") == 0.4 and hand.harvest_time(&"fiber") == 0.6 and not hand.can_harvest(&"stone"), "T59: Erntedauer mit Axt (T444: Stein nicht mehr)")
	hand.owned[&"pickaxe"] = true
	hand.select(&"pickaxe")
	_expect(hand.harvest_time(&"stone") == 0.9 and hand.can_harvest(&"stone") and not hand.can_harvest(&"wood") and not hand.can_harvest(&"fiber"), "T444: Erntedauer mit Spitzhacke")
	hand.owned.erase(&"pickaxe")
	hand.select(&"axe")
	hand.select(&"torch")
	_expect(hand.harvest_time(&"wood") == 1.2, "T59: Fackel in der Hand schneller als leer")
	# Zeitliches Ernten mit echtem Strahl
	var veg := _vegetation(1337)
	var g := Gathering.new()
	root.add_child(g)
	g.setup(veg, inv)
	g.player = player
	g.camera = player.camera
	g.builder = b
	g.hand = hand
	g.timed = true
	var spot := Vector2.ZERO
	for k in 600:
		var cand := Vector2(s.x + 40.0 + k * 3.0, s.y)
		var near := false
		for id in g.kinds.size():
			if Vector2(g.positions[id].x - cand.x, g.positions[id].z - cand.y).length() < 12.0:
				near = true
				break
		if not near:
			spot = cand
			break
	player.place_at(spot.x, spot.y)
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var feet := player.global_position
	var tree_idx := -1
	for id in g.kinds.size():
		if g.kinds[id] == &"wood":
			tree_idx = g.indices[id]
			break
	var e_key := InputEventKey.new()
	e_key.physical_keycode = KEY_E
	e_key.pressed = true
	var results := {}
	for mode in [&"", &"axe"]:
		hand.select(mode)
		var pt := Vector3(feet.x, f.height_at(feet.x, feet.z - 2.5), feet.z - 2.5)
		g._add(&"wood", pt, tree_idx)
		var tid := g.kinds.size() - 1
		player.camera.look_at(pt + Vector3(0, 0.8, 0))
		var wood_before := inv.count(&"wood")
		g._unhandled_input(e_key)
		_expect(g.is_working() and g.is_ready(tid) and inv.count(&"wood") == wood_before, "T59: E erntet sofort statt zeitlich (%s)" % str(mode))
		var elapsed := 0.0
		while g.is_working() and elapsed < 3.0:
			g.advance_work(0.05)
			hand.advance(0.05)
			elapsed += 0.05
		results[mode] = elapsed
		_expect(not g.is_ready(tid) and inv.count(&"wood") == wood_before + 3, "T59: Ernte nach Dauer fehlt (%s, Holz %d -> %d)" % [str(mode), wood_before, inv.count(&"wood")])
	_expect(results[&""] >= 1.15 and results[&""] <= 1.3 and results[&"axe"] >= 0.35 and results[&"axe"] <= 0.5, "T59: Erntedauern %s" % str(results))
	# Abbruch beim Wegsehen
	hand.select(&"")
	var pt2 := Vector3(feet.x, f.height_at(feet.x, feet.z - 2.5), feet.z - 2.5)
	g._add(&"wood", pt2, tree_idx)
	var tid2 := g.kinds.size() - 1
	player.camera.look_at(pt2 + Vector3(0, 0.8, 0))
	g._unhandled_input(e_key)
	g.advance_work(0.4)
	player.camera.look_at(feet + Vector3(5, 1.7, 0))
	g.advance_work(0.1)
	_expect(not g.is_working() and g.is_ready(tid2), "T59: Wegsehen bricht den Erntevorgang nicht ab")
	# Fackel in der Hand leuchtet nachts, tags aus; Axt in der Hand: aus
	var tod := TimeOfDay.new()
	hand.select(&"torch")
	hand.set_daylight(tod.daylight(13.0))
	var day_e := hand.light_energy()
	hand.set_daylight(tod.daylight(22.0))
	var night_e := hand.light_energy()
	hand.select(&"axe")
	_expect(day_e == 0.0 and night_e > 1.0 and hand.light_energy() == 0.0, "T59: Fackel in der Hand: tags %.2f, nachts %.2f, Axt %.2f" % [day_e, night_e, hand.light_energy()])
	tod.free()
	# T61: Linksklick = Hieb (echtes Maus-Ereignis): Axt erntet sofort, Fackel/leere Hand nicht, zu weit nichts
	var lmb := InputEventMouseButton.new()
	lmb.button_index = MOUSE_BUTTON_LEFT
	lmb.pressed = true
	var strikes := []
	hand.struck.connect(func(dmg: int):
		strikes.append(dmg)
		g.strike_harvest(player.camera.global_position, -player.camera.global_transform.basis.z))
	hand.force_captured = true
	var click := func() -> float:
		while hand.is_swinging():
			hand.advance(0.02)
		hand._unhandled_input(lmb)
		var tt := 0.0
		while hand.is_swinging() and tt < 1.0:
			hand.advance(0.02)
			tt += 0.02
		return tt
	var pt3 := Vector3(feet.x, f.height_at(feet.x, feet.z - 2.5), feet.z - 2.5)
	g._add(&"wood", pt3, tree_idx)
	var tid3 := g.kinds.size() - 1
	player.camera.look_at(pt3 + Vector3(0, 0.8, 0))
	hand.select(&"")
	strikes.clear()
	var w3 := inv.count(&"wood")
	click.call()
	_expect(strikes.is_empty() and g.is_ready(tid3) and inv.count(&"wood") == w3 and not hand.is_swinging(), "T61: leere Hand schlaegt per Linksklick zu")
	hand.select(&"torch")
	var dur_t: float = click.call()
	_expect(strikes == [HandTool.DAMAGE[&"torch"]] and g.is_ready(tid3) and inv.count(&"wood") == w3 and dur_t > 0.3, "T61: Fackel schlaegt (Schaden %s), erntet aber nicht" % str(strikes))
	hand.select(&"axe")
	strikes.clear()
	var dur: float = click.call()
	_expect(strikes == [HandTool.DAMAGE[&"axe"]] and not g.is_ready(tid3) and inv.count(&"wood") == w3 + 3 and dur < 0.6 and not g.is_working(), "T61: Axt-Linksklick erntet sofort (Holz %d -> %d, Hieb %.2f s, Ernte-Wartezeit 0,4 s vorher)" % [w3, inv.count(&"wood"), dur])
	_expect(HandTool.DAMAGE[&"axe"] > HandTool.DAMAGE[&"torch"], "T61: Fackel nicht schwaecher als Axt")
	# Fels und Busch ebenfalls in einem Hieb
	var kinds_hit := {}
	for kd in [&"stone", &"fiber"]:
		var any_idx := -1
		for id in g.kinds.size():
			if g.kinds[id] == kd:
				any_idx = g.indices[id]
				break
		var pk := Vector3(feet.x, f.height_at(feet.x, feet.z - 2.5), feet.z - 2.5)
		g._add(kd, pk, any_idx)
		var kid := g.kinds.size() - 1
		player.camera.look_at(pk + Vector3(0, 0.5, 0))
		var c0 := inv.count(kd)
		hand.owned[&"pickaxe"] = true
		hand.select(&"pickaxe" if kd == &"stone" else &"axe")   # T444: Stein mit der Spitzhacke, Busch (Faser) mit der Axt
		click.call()
		kinds_hit[kd] = not g.is_ready(kid) and inv.count(kd) > c0
		hand.owned.erase(&"pickaxe")
		hand.select(&"axe")
	_expect(kinds_hit[&"stone"] and kinds_hit[&"fiber"], "T61: Fels/Busch per Hieb %s" % str(kinds_hit))
	# zu weit (6 m) und daneben: nichts
	var far_pt := Vector3(feet.x, f.height_at(feet.x, feet.z - 6.0), feet.z - 6.0)
	g._add(&"wood", far_pt, tree_idx)
	var fid := g.kinds.size() - 1
	player.camera.look_at(far_pt + Vector3(0, 0.8, 0))
	click.call()
	_expect(g.is_ready(fid), "T61: Hieb erntet Baum in 6 m")
	var near_pt := Vector3(feet.x, f.height_at(feet.x, feet.z - 2.5), feet.z - 2.5)
	g._add(&"wood", near_pt, tree_idx)
	var nid := g.kinds.size() - 1
	player.camera.look_at(feet + Vector3(5, 1.7, 0))
	click.call()
	_expect(g.is_ready(nid), "T61: Hieb erntet den Baum neben dem Kreuz")
	# T63-Nachtrag: Fortschritt, Wackeln, Abbruch beim Loslassen (E halten)
	hand.select(&"")
	hand.force_captured = true
	var wpt := Vector3(feet.x, f.height_at(feet.x, feet.z - 2.5), feet.z - 2.5)
	g._add(&"fiber", wpt, g.indices[g.kinds.find(&"fiber")])
	var wid := g.kinds.size() - 1
	player.camera.look_at(wpt + Vector3(0, 0.5, 0))
	var e_up := InputEventKey.new()
	e_up.physical_keycode = KEY_E
	e_up.pressed = false
	g.advance_work(0.5)   # Rest eines frueheren Abbruchs auslaufen lassen
	_expect(g.progress_display() == 0.0 and g.wobble_angle == 0.0, "T63n: Fortschritt in Ruhe nicht 0")
	g._unhandled_input(e_key)
	var maxw := 0.0
	g.advance_work(0.3)
	maxw = maxf(maxw, absf(g.wobble_angle))
	g.advance_work(0.03)
	maxw = maxf(maxw, absf(g.wobble_angle))
	var p_mid := g.progress_display()
	_expect(g.is_working() and p_mid > 0.2 and p_mid < 0.5 and maxw > 0.005, "T63n: Fortschritt %.2f und Wackeln %.3f rad sofort nach dem Start (leere Hand 1,2 s)" % [p_mid, maxw])
	g._unhandled_input(e_up)
	_expect(not g.is_working() and g.is_ready(wid) and g.wobble_angle == 0.0 and g.progress_display() > 0.9 * p_mid, "T63n: Loslassen bricht nicht ab (Fortschritt %.2f)" % g.progress_display())
	g.advance_work(0.15)
	var p_half := g.progress_display()
	g.advance_work(0.2)
	_expect(p_half < p_mid * 0.7 and p_half > 0.0 and g.progress_display() == 0.0, "T63n: Fortschritt faellt nicht sichtbar zurueck (%.2f -> %.2f -> %.2f)" % [p_mid, p_half, g.progress_display()])
	# Weggesehen bricht ebenfalls sichtbar zurueck
	g._unhandled_input(e_key)
	g.advance_work(0.3)
	player.camera.look_at(feet + Vector3(5, 1.7, 0))
	g.advance_work(0.05)
	_expect(not g.is_working() and g.progress_display() > 0.0 and g.wobble_angle == 0.0, "T63n: Wegsehen: Fortschritt springt auf 0 (%.2f)" % g.progress_display())
	g.advance_work(0.4)
	hand.force_captured = false
	# Dauer bleibt: vollstaendig halten erntet nach 1,2 s
	player.camera.look_at(wpt + Vector3(0, 0.5, 0))
	g._unhandled_input(e_key)
	var el := 0.0
	while g.is_working() and el < 3.0:
		g.advance_work(1.0 / 60.0)
		el += 1.0 / 60.0
	_expect(not g.is_ready(wid) and absf(el - 1.2) < 0.05, "T63n: Dauer %.2f s bei gehaltener Taste" % el)
	# E bleibt: mit Axt in der Hand weiter zeitlich
	player.camera.look_at(near_pt + Vector3(0, 0.8, 0))
	g._unhandled_input(e_key)
	_expect(g.is_working(), "T61: E mit Axt in der Hand erntet nicht mehr")
	g._work = {}
	# Maus nicht gefangen (Panel/Menue): kein Hieb
	hand.force_captured = false
	var st0 := strikes.size()
	hand._unhandled_input(lmb)
	hand.advance(0.3)
	_expect(strikes.size() == st0, "T61: Klick bei freier Maus schlaegt zu")
	print("INFO T61: Hieb erntet Baum/Fels/Busch in Aim.REACH %.1f m (Kamera bis Ziel) mit der Axt, Hieb-Dauer %.1f s, Treffer in der Hiebmitte (%.1f s); Schaden Axt %d, Fackel %d, leere Hand 0 (Kreatur %d Trefferpunkte, Reichweite %.1f m, halber Winkel %.0f Grad)" % [Aim.REACH, HandTool.SWING_S, HandTool.SWING_S * 0.5, HandTool.DAMAGE[&"axe"], HandTool.DAMAGE[&"torch"], Creatures.HP, Creatures.REACH, rad_to_deg(acos(Creatures.REACH_COS))])
	# T62: eine Fackel, ein Rezept, zwei Verwendungen (Hand und Bauen)
	var torch_recipes := Recipes.list().filter(func(r): return str(r["name"]).contains("Fackel"))
	_expect(torch_recipes.size() == 1 and torch_recipes[0]["id"] == &"torch", "T62: Fackel-Rezepte im Panel %d (Soll 1)" % torch_recipes.size())
	_expect(not HandTool.PANEL_ORDER.has(&"torch") and not HandTool.TOOLS[&"torch"].has("cost") and HandTool.recipe(&"torch")["cost"] == Recipes.find(&"torch")["cost"], "T62: Handfackel hat ein eigenes Rezept")
	player.place_at(ox, oz)   # zurueck an die Werkbank
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	hand.owned.erase(&"torch")
	hand.select(&"")
	inv.items = {&"wood": 5, &"stone": 0, &"fiber": 0}
	var notices := []
	hand.notice.connect(func(m): notices.append(m))
	hand.select(&"axe")
	hand.cycle()
	_expect(hand.current == &"" and not hand.owned.has(&"torch") and notices.size() == 1 and inv.count(&"wood") == 5, "T62: Q ohne Faser: keine Fackel, Meldung (%s)" % str(notices))
	inv.items = {&"wood": 5, &"stone": 0, &"fiber": 2}
	hand.select(&"axe")
	hand.cycle()
	_expect(hand.current == &"torch" and hand.owned.has(&"torch") and inv.count(&"wood") == 4 and inv.count(&"fiber") == 1, "T62: Q stellt die Fackel zum Rezeptpreis her (Holz %d, Faser %d)" % [inv.count(&"wood"), inv.count(&"fiber")])
	var tod2 := TimeOfDay.new()
	hand.set_daylight(tod2.daylight(13.0))
	var hd := hand.light_energy()
	hand.set_daylight(tod2.daylight(22.0))
	var hn := hand.light_energy()
	_expect(hd == 0.0 and hn > 1.0, "T62: Handfackel leuchtet tags %.2f / nachts %.2f" % [hd, hn])
	# dieselbe Fackel setzen: Rezept `torch` im Baumodus, leuchtet nachts, tags nicht
	var tspot := Vector3(ox - 2.0, f.height_at(ox - 2.0, oz), oz)
	b.set_daylight(tod2.daylight(22.0))
	inv.items = {&"wood": 5, &"stone": 0, &"fiber": 2}
	var tuid := b.place(&"torch", tspot, 0)
	var e_night := b.light_energy(tuid) if tuid > 0 else -1.0
	b.set_daylight(tod2.daylight(13.0))
	var e_day := b.light_energy(tuid) if tuid > 0 else -1.0
	_expect(tuid > 0 and e_night > 1.0 and e_day == 0.0, "T62: gesetzte Fackel (id %d): nachts %.2f, tags %.2f (%s)" % [tuid, e_night, e_day, b.message])
	_expect(inv.count(&"wood") == 4 and inv.count(&"fiber") == 1, "T62: Setzen kostet das Rezept (Holz %d, Faser %d)" % [inv.count(&"wood"), inv.count(&"fiber")])
	# altes Wandfackel-Stueck bleibt in Spielstaenden (Rezept `walltorch` unveraendert, nur versteckt)
	_expect(not Recipes.find(&"walltorch").is_empty() and not Recipes.list().any(func(r): return r["id"] == &"walltorch"), "T62: Wandfackel-Rezept fehlt/steht im Panel")
	tod2.free()
	hand.select(&"axe")
	print("INFO T62: ein Fackel-Rezept (1 Holz + 1 Faser, Werkbank) fuer Hand (Q stellt beim ersten Wechsel her) und Bauen (steht oder haengt an der Wand, `walltorch` bleibt nur interne Setzart); Nacht 22:00 Hand %.2f / gesetzt %.2f, 13:00 %.2f / %.2f" % [hn, e_night, hd, e_day])
	# Spielstand
	var sw := _sg_world(1337)
	var d_empty := Savegame.capture(sw["cfg"], sw["pl"], sw["tod"], sw["inv"], sw["b"], sw["g"], null, null, null, hand)
	var parsed := Savegame.parse(Savegame.to_text(d_empty))
	var hand2 := HandTool.new()
	hand2.setup(Inventory.new(), null, null)
	var sw2 := _sg_world(1337)
	_expect(parsed["ok"] and Savegame.apply(parsed["data"], sw2["pl"], sw2["tod"], sw2["inv"], sw2["b"], sw2["g"], null, null, null, hand2) == "", "T59: Spielstand laden")
	_expect(hand2.owned.has(&"axe") and hand2.owned.has(&"torch") and hand2.current == &"axe", "T59: Werkzeuge im Spielstand (%s, %s)" % [str(hand2.owned), str(hand2.current)])
	var old := d_empty.duplicate(true)
	old.erase("hand")
	var hand3 := HandTool.new()
	hand3.setup(Inventory.new(), null, null)
	hand3.owned[&"axe"] = true
	_expect(Savegame.apply(old, sw2["pl"], sw2["tod"], sw2["inv"], sw2["b"], sw2["g"], null, null, null, hand3) == "" and hand3.owned.is_empty() and hand3.current == &"", "T59: alter Spielstand ohne Werkzeugfeld")
	# HUD und Panel (Spieler zurueck an die Werkbank)
	player.place_at(ox, oz)
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var ui := GameUi.new()
	root.add_child(ui)
	ui.hand = hand
	ui.setup(inv, b, player, g)
	ui.mouse_captured = true
	hand.select(&"axe")
	await _settle(2)
	_expect(ui._hand_label.text == "[Q] Hand: Axt" and ui._hand_label.is_visible_in_tree(), "T59: HUD Handplatz '%s'" % ui._hand_label.text)
	hand.select(&"")
	await _settle(2)
	_expect(ui._hand_label.text == "[Q] Hand: leer", "T59: HUD Handplatz leer '%s'" % ui._hand_label.text)
	ui.open_panel()
	await _settle(2)
	hand.owned.clear()
	inv.items = {&"wood": 40, &"stone": 0, &"fiber": 10}
	ui._sig = ""
	ui._refresh(true)
	await _settle(2)
	var btn := ui._panel.find_child("ToolBtn_axe", true, false) as Button
	var why := ui._panel.find_child("ToolReason_axe", true, false) as Label
	_expect(btn != null and btn.disabled and why.text == "Fehlt: Stein 2", "T59: Panel Axt ohne Stein: '%s'" % (why.text if why != null else "fehlt"))
	inv.items[&"stone"] = 4
	await _settle(2)
	btn = ui._panel.find_child("ToolBtn_axe", true, false) as Button
	_expect(btn != null and not btn.disabled, "T59: Panel Axt bezahlbar, Knopf gesperrt")
	btn.pressed.emit()
	await _settle(2)
	_expect(hand.owned.has(&"axe") and hand.current == &"axe" and inv.count(&"stone") == 2 and (ui._panel.find_child("ToolReason_axe", true, false) as Label).text == "in der Hand", "T59: Panel stellt die Axt nicht her")   # T182: Zustand statt "im Besitz"
	print("INFO T59: Erntedauer ohne Werkzeug 1,2 s; mit Axt Holz 0,4 s (3x schneller), Faser 0,6 s, Stein 0,9 s; Hieb %.1f s, Ausschlag Axt %.1f rad, Fackel %.1f rad; Axt 3 Holz + 2 Stein, Fackel 1 Holz + 1 Faser (Werkbank)" % [HandTool.SWING_S, HandTool.SWING_PEAK[&"axe"], HandTool.SWING_PEAK[&"torch"]])
	for n in [ui, g, hand, hand2, hand3, player, b]:
		n.free()

## T58: Wildtiere: deterministische Verteilung, Lebensraum, Flucht (Abstand waechst, nie im Wasser/in Waenden), keine Hindernisse,
## zwei MultiMeshes ohne Sichtweite, auch weit von der Kartenmitte aktiv.
func _test_wildlife() -> void:
	var v := _vegetation(1337)
	var f := v.terrain
	var w := Wildlife.new()
	w.setup(f, v)
	var n := w.generate(1337)
	var first := w.animals.map(func(a): return a["pos"])
	var w2 := Wildlife.new()
	w2.setup(f, v)
	w2.generate(1337)
	_expect(n > 30 and first == w2.animals.map(func(a): return a["pos"]), "T58: Verteilung nicht deterministisch/zu klein (%d)" % n)
	var w3 := Wildlife.new()
	w3.setup(f, v)
	w3.generate(42)
	_expect(w3.animals.map(func(a): return a["pos"]) != first, "T58: anderer Seed gleiche Tiere")
	var deer := w.count(&"deer")
	var hare := w.count(&"hare")
	_expect(deer > 5 and hare > 5, "T58: Rehe %d, Hasen %d" % [deer, hare])
	# Lebensraum und Verteilung ueber die ganze Karte
	var far := 0.0
	var bad := 0
	var forest_deer := 0
	for a in w.animals:
		var p: Vector3 = a["pos"]
		if f.above_water_at(p.x, p.z) < Wildlife.MIN_ABOVE_WATER - 0.01 or p.y > f.water_level + Wildlife.MAX_ABOVE_WATER + 0.01 or w._slope(p.x, p.z) > Wildlife.MAX_SLOPE + 0.01:
			bad += 1
		far = maxf(far, Vector2(p.x, p.z).length())
		if a["sp"] == &"deer" and w._trees_near(p.x, p.z):
			forest_deer += 1
	_expect(bad == 0, "T58: %d Tiere im falschen Lebensraum (Wasser/Gipfel/Steilhang)" % bad)
	_expect(far > 300.0, "T58: Tiere nur nahe der Kartenmitte (weitester %.0f m)" % far)
	_expect(float(forest_deer) / float(maxi(deer, 1)) > 0.5, "T58: Rehe nicht an Waldraendern (%d von %d)" % [forest_deer, deer])
	# Zwei MultiMeshes (je Art), dazu seit T257 je Art eine Fernstufe (WildFar_*, gleiche Platzzahl); keine Sichtweite, keine Kollision
	var mms := w.get_children().filter(func(c): return c is MultiMeshInstance3D)
	var near_mm := mms.filter(func(c): return String(c.name).begins_with("Wild_"))
	var far_mm := mms.filter(func(c): return String(c.name).begins_with("WildFar_"))
	_expect(mms.size() == 4 and near_mm.size() == 2 and far_mm.size() == 2 and (near_mm[0] as MultiMeshInstance3D).multimesh.instance_count + (near_mm[1] as MultiMeshInstance3D).multimesh.instance_count == n
		and (far_mm[0] as MultiMeshInstance3D).multimesh.instance_count + (far_mm[1] as MultiMeshInstance3D).multimesh.instance_count == n, "T58: MultiMeshes %d (nah %d, fern %d)" % [mms.size(), near_mm.size(), far_mm.size()])
	var no_range := true
	for m in mms:
		no_range = no_range and (m as GeometryInstance3D).visibility_range_end == 0.0 and (m as MultiMeshInstance3D).custom_aabb.size.x >= 1e5
	_expect(no_range, "T58: Sichtweite an den Tier-MultiMeshes (T39-Fehler)")
	_expect(w.find_children("*", "CollisionObject3D", true, false).is_empty(), "T58: Tiere haben Kollision")
	# Flucht: Rehe, Hasen und das am weitesten entfernte Tier. Spieler 6 m daneben, 40 Schritte a 0,1 s.
	var tests: Array[int] = []
	for sp in [&"deer", &"hare"]:
		for i in w.animals.size():
			if w.animals[i]["sp"] == sp:
				tests.append(i)
				break
	var far_i := 0
	var far_d := 0.0
	for i in w.animals.size():
		var d2: float = Vector2(w.animals[i]["pos"].x, w.animals[i]["pos"].z).length()
		if d2 > far_d:
			far_d = d2
			far_i = i
	tests.append(far_i)
	var report := []
	for i in tests:
		var a: Dictionary = w.animals[i]
		var p0: Vector3 = a["pos"]
		var pl := Vector3(p0.x + 6.0, p0.y, p0.z)
		var d0 := Vector2(pl.x - p0.x, pl.z - p0.z).length()
		var wet := false
		var inwall := false
		for k in 40:
			w.advance(0.1, pl)
			var q: Vector3 = a["pos"]
			if f.above_water_at(q.x, q.z) < Wildlife.WATER_MARGIN - 0.01:
				wet = true
		var q2: Vector3 = a["pos"]
		var d1 := Vector2(pl.x - q2.x, pl.z - q2.z).length()
		report.append("%s %.0f -> %.0f m" % [a["sp"], d0, d1])
		_expect(d1 >= d0 + 5.0 and not wet, "T58: %s flieht nicht (Abstand %.1f -> %.1f, nass %s)" % [a["sp"], d0, d1, wet])
		_expect(a["state"] != &"flee" or d1 < Wildlife.SPECIES[a["sp"]]["calm_r"] + 1.0, "T58: Zustand flee trotz Abstand %.1f" % d1)
	# ruhiger Spieler weit weg: Tiere bleiben im Revier (Radius home_r) und im Lebensraum, auch nach 10 Spielminuten
	var w4 := Wildlife.new()
	w4.setup(f, v)
	w4.generate(1337)
	for k in 6000:
		w4.advance(0.1, Vector3(INF, 0, INF))
	var out := 0
	var moved := 0
	for i in w4.animals.size():
		var a4: Dictionary = w4.animals[i]
		var h: Vector2 = a4["home"]
		var q4: Vector3 = a4["pos"]
		if Vector2(q4.x - h.x, q4.z - h.y).length() > Wildlife.SPECIES[a4["sp"]]["home_r"] + 3.0 or f.above_water_at(q4.x, q4.z) < Wildlife.WATER_MARGIN - 0.01:
			out += 1
		if q4.distance_to(w.animals[i]["pos"]) > 1.0:
			moved += 1
	_expect(out == 0, "T58: %d Tiere ausserhalb des Reviers oder im Wasser nach 10 min" % out)
	_expect(moved > w4.animals.size() / 2, "T58: Tiere bewegen sich nicht (%d von %d)" % [moved, w4.animals.size()])
	# Waende: ein Reh flieht auf eine Wand zu und tritt nicht hinein
	var sq := Vector2(w.animals[0]["pos"].x, w.animals[0]["pos"].z)   # Tierlebensraum: weit genug ueber dem Wasser
	var ox := snappedf(sq.x, 2.0)
	var oz := snappedf(sq.y, 2.0)
	var h0 := f.height_at(ox, oz)
	var b := _builder(f)
	b.place(&"wall", Vector3(ox, h0, oz), 1)   # Wand quer zur x-Achse
	var wp: Vector3 = b.pieces[0]["pos"]
	var w5 := Wildlife.new()
	w5.setup(f, null, b)
	w5.animals.append({"sp": &"deer", "pos": Vector3(wp.x - 3.0, f.height_at(wp.x - 3.0, wp.z), wp.z), "yaw": 0.0, "state": &"idle", "t": 5.0, "home": Vector2(wp.x - 3.0, wp.z), "rng": RandomNumberGenerator.new(), "phase": 0.0})
	var a5: Dictionary = w5.animals[0]
	var max_x := -1e9
	for k in 80:
		w5.advance(0.1, Vector3(wp.x - 8.0, a5["pos"].y, wp.z + 0.3))   # Spieler westlich: Flucht Richtung Wand (Ost)
		max_x = maxf(max_x, a5["pos"].x)
		var q5: Vector3 = a5["pos"]
		var pushed := b.push_out(Vector2(q5.x, q5.z), q5.y, Wildlife.BODY_R * 0.98, 0.9, 0.3)
		_expect(pushed.distance_to(Vector2(q5.x, q5.z)) < 0.02, "T58: Reh in der Wand (Schritt %d, x %.2f, Wand %.2f)" % [k, q5.x, wp.x])
	_expect(max_x > wp.x - 3.0 + 3.0, "T58: Reh flieht nicht von der Wand weg/auf sie zu (max x %.2f, Start %.2f)" % [max_x, wp.x - 3.0])
	# Spieler laeuft durch eine Tierposition (kein Hindernis)
	var pl2 := _player(f, wp.x + 6.0, wp.z + 6.0)
	var apos := Vector3(wp.x + 6.0, 0, wp.z + 8.0)
	pl2.yaw = PI
	_walk(pl2, 90, Vector2(0, 1))
	_expect(pl2.position.z > apos.z + 0.5, "T58: Spieler am Tier gehindert (z %.2f, Tier bei %.2f)" % [pl2.position.z, apos.z])
	print("INFO T58: %d Tiere (%d Rehe, %d Hasen) auf 1100 x 1100 m, weitestes %.0f m von der Mitte, Rehe am Wald %d von %d; Flucht: %s; 2 MultiMeshes (2 Draw-Calls)" % [n, deer, hare, far, forest_deer, deer, "; ".join(report)])
	for x in [w, w2, w3, w4, w5, b]:
		x.free()

## T46: Wettermodell (deterministisch, stetig), Schneedecke (Zeitfortschreibung), Tageszaehler, Bewoelkung im Licht, Spielstand.
func _test_weather() -> void:
	# Determinismus
	var same := true
	var differs := false
	for i in 200:
		var th := i * 1.37
		var a := Weather.at(1337, th)
		same = same and a == Weather.at(1337, th)
		differs = differs or a != Weather.at(42, th)
	_expect(same, "T46: Weather.at nicht deterministisch")
	_expect(differs, "T46: anderer Seed liefert dieselbe Folge")
	# 60 Spieltage (2,5 Jahre): Anteile grob nach Tabelle (Feuchte der Jahreszeit schiebt sie, T47), alle Zustaende kommen vor
	for sd in [1337, 42, 7]:
		var cnt := {&"clear": 0, &"overcast": 0, &"rain": 0, &"snow": 0}
		var n := 240
		for k in n:
			var th3 := float(k) * Weather.SEG_H + 3.0   # Mitte des Abschnitts, ausserhalb des Uebergangs
			var w := Weather.at(sd, th3)
			cnt[Weather.kind_of(w)] += 1
			var temp := Seasons.temperature(Seasons.season_day(th3))
			# T47: Regen und Schnee schliessen sich ausser im Schneeregen-Bereich (0..2 Grad) aus
			if temp >= 2.0:
				_expect(w["snow"] == 0.0, "T46: Schnee bei %.1f Grad (Abschnitt %d, Seed %d)" % [temp, k, sd])
			if temp <= 0.0:
				_expect(w["rain"] == 0.0, "T46: Regen bei %.1f Grad (Abschnitt %d, Seed %d)" % [temp, k, sd])
		for kind in cnt:
			_expect(cnt[kind] >= 1, "T46: Seed %d: Zustand %s kommt in 60 Tagen nie vor" % [sd, kind])
		var wet := float(cnt[&"rain"] + cnt[&"snow"]) / n
		_expect(absf(float(cnt[&"clear"]) / n - 0.5) <= 0.12 and absf(float(cnt[&"overcast"]) / n - 0.15) <= 0.10 and absf(wet - 0.35) <= 0.12, "T46: Seed %d: Anteile klar %.2f bedeckt %.2f nass %.2f (erwartet 0,50 / 0,15 / 0,35)" % [sd, float(cnt[&"clear"]) / n, float(cnt[&"overcast"]) / n, wet])
	# Stetigkeit: Aenderung je Spielminute hoechstens 0,03
	var worst := 0.0
	var prev := Weather.at(1337, 0.0)
	var th2 := 1.0 / 60.0
	while th2 < 240.0:
		var cur := Weather.at(1337, th2)
		for key in ["cloud", "rain", "snow"]:
			worst = maxf(worst, absf(cur[key] - prev[key]))
		prev = cur
		th2 += 1.0 / 60.0
	_expect(worst <= 0.03, "T46: Wetter springt (%.4f je Spielminute)" % worst)
	# Schneedecke mit simulierter Zeit
	var c := Weather.advance_cover(0.0, 0.0, 1.0, 4.0)
	_expect(c >= 0.9, "T46: nach 4 h Schnee nur %.2f Decke" % c)
	var c12 := Weather.advance_cover(c, 0.0, 0.0, 12.0)
	var c30 := Weather.advance_cover(c, 0.0, 0.0, 30.0)
	_expect(c12 > 0.4 and c12 < c, "T46: nach 12 h klar %.2f (erwartet > 0,4 und < %.2f)" % [c12, c])
	_expect(c30 == 0.0, "T46: nach 30 h klar noch %.2f Decke" % c30)
	var cr := Weather.advance_cover(c, 1.0, 0.0, 6.0)
	_expect(cr < Weather.advance_cover(c, 0.0, 0.0, 6.0) - 0.3, "T46: Regen taut nicht deutlich schneller (%.2f)" % cr)
	var one := Weather.advance_cover(0.5, 0.0, 0.4, 3.0)
	var many := 0.5
	for i in 300:
		many = Weather.advance_cover(many, 0.0, 0.4, 0.01)
	_expect(absf(one - many) <= 0.01, "T46: Schneedecke haengt an der Schrittweite (%.4f gegen %.4f)" % [one, many])
	# Tageszaehler und Gesamtstunden
	var tod := TimeOfDay.new()
	tod.hour = 23.9
	tod.hours_per_second = 1.0
	tod._process(0.5)
	_expect(tod.day == 1 and absf(tod.hour - 0.4) < 1e-6 and absf(tod.total_hours() - 24.4) < 1e-6, "T46: Tageswechsel (Tag %d, Stunde %.2f)" % [tod.day, tod.hour])
	# Bewoelkung dimmt Sonne, ergraut Himmel, klar bleibt unveraendert
	var sun := DirectionalLight3D.new()
	var env := Environment.new()
	var sky := ProceduralSkyMaterial.new()
	var td := TimeOfDay.new()
	td.setup(sun, env, sky)
	td.hour = 13.0
	var e0 := sun.light_energy
	var top0 := sky.sky_top_color
	td.overcast = 0.0
	_expect(is_equal_approx(sun.light_energy, e0) and sky.sky_top_color == top0, "T46: Bewoelkung 0 veraendert das Licht")
	td.overcast = 1.0
	_expect(sun.light_energy < e0 * 0.5, "T46: Bewoelkung dimmt die Sonne nicht (%.2f gegen %.2f)" % [sun.light_energy, e0])
	_expect(sky.sky_top_color.s < top0.s * 0.5, "T46: Himmel ergraut nicht (S %.2f gegen %.2f)" % [sky.sky_top_color.s, top0.s])
	sun.free()
	td.free()
	tod.free()
	# Spielstand: Tag und Schneedecke bleiben
	var w1 := _sg_world(1337)
	var wt1 := Weather.new()
	wt1.snow_cover = 0.37
	(w1["tod"] as TimeOfDay).day = 5
	var d := Savegame.capture(w1["cfg"], w1["pl"], w1["tod"], w1["inv"], w1["b"], w1["g"], null, null, wt1)
	var parsed := Savegame.parse(Savegame.to_text(d))
	var w2 := _sg_world(1337)
	var wt2 := Weather.new()
	var err := Savegame.apply(parsed["data"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"], null, null, wt2)
	_expect(err == "" and (w2["tod"] as TimeOfDay).day == 5 and absf(wt2.snow_cover - 0.37) < 1e-6, "T46: Spielstand Tag/Schneedecke (%s, Tag %d, Decke %.2f)" % [err, (w2["tod"] as TimeOfDay).day, wt2.snow_cover])
	# alter Spielstand ohne die Felder laedt mit 0
	var old: Dictionary = parsed["data"].duplicate(true)
	old.erase("day")
	old.erase("snow_cover")
	var w3 := _sg_world(1337)
	var wt3 := Weather.new()
	wt3.snow_cover = 0.9
	(w3["tod"] as TimeOfDay).day = 9
	_expect(Savegame.apply(old, w3["pl"], w3["tod"], w3["inv"], w3["b"], w3["g"], null, null, wt3) == "" and (w3["tod"] as TimeOfDay).day == 0 and wt3.snow_cover == 0.0, "T46: alter Spielstand ohne Wetterfelder")
	wt1.free()
	wt2.free()
	wt3.free()
	print("INFO T46: Stetigkeit max %.4f je Spielminute; Schneedecke 4 h Schnee %.2f, +12 h klar %.2f, +30 h klar %.2f, Regen 6 h %.2f" % [worst, c, c12, c30, cr])


static func _col_dist(a: Color, b: Color) -> float:
	return sqrt((a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b))

## Sonnenauf-/untergang (Stunde) und Mittagshoehe aus der Sonnenbahn, Zeitschritt 1 Minute.
func _sun_times(sd: float) -> Dictionary:
	var td := TimeOfDay.new()
	td.day_shift = Seasons.day_shift(sd)
	var rise := -1.0
	var set_h := -1.0
	var prev := td.elevation(0.0)
	for i in range(1, 24 * 60 + 1):
		var h := float(i) / 60.0
		var e := td.elevation(h)
		if prev <= 0.0 and e > 0.0 and rise < 0.0:
			rise = h
		if prev > 0.0 and e <= 0.0:
			set_h = h
		prev = e
	var noon := td.elevation(12.0)
	td.free()
	return {"rise": rise, "set": set_h, "len": set_h - rise, "noon": noon}

## T47: Jahreszeiten (Kalender, Temperatur, Schneegrenze, Feuchte, Tageslaenge, Vegetationsfarbe, Niederschlagsart, Spielstand).
func _test_seasons() -> void:
	# Kalender (T147): Tag 0 Fruehling, 3 Sommer, 6 Herbst, 9 Winter, 12 wieder Fruehling
	var names := []
	for d in [0, 3, 6, 9, 12]:
		names.append(Seasons.season_name(Seasons.season_day(float(d) * 24.0 + 12.0)))
	_expect(names == ["Fruehling", "Sommer", "Herbst", "Winter", "Fruehling"], "T47: Jahreszeitnamen %s" % str(names))
	_expect(Seasons.season_name(Seasons.season_day(0.0)) == "Fruehling" and absf(Seasons.curve(Seasons.season_day(0.0))) < 1e-9, "T47: Spielbeginn nicht neutral (Mitte Fruehling)")
	# Temperatur, Hoehe, Schneegrenze, Feuchte
	var summer := Seasons.mid(1)
	var winter := Seasons.mid(3)
	_expect(Seasons.temperature(summer) - Seasons.temperature(winter) >= 25.0, "T47: Temperatur Sommer %.1f Winter %.1f" % [Seasons.temperature(summer), Seasons.temperature(winter)])
	_expect(is_equal_approx(Seasons.temperature(summer, 200.0), Seasons.temperature(summer) - 1.3), "T47: Hoehenabnahme")
	_expect(Seasons.snow_line(winter) <= Seasons.snow_line(summer) - 80.0 and Seasons.snow_line(summer) == 165.0 and Seasons.snow_line(Seasons.mid(0)) == 165.0, "T47: Schneegrenze Winter %.0f Sommer %.0f" % [Seasons.snow_line(winter), Seasons.snow_line(summer)])
	var mmax := 0.0
	for i in 240:
		mmax = maxf(mmax, absf(Seasons.moisture_shift(float(i) * 0.05)))
	_expect(mmax <= 0.12 + 1e-9 and Seasons.moisture_shift(Seasons.mid(0)) > 0.1 and Seasons.moisture_shift(Seasons.mid(2)) > 0.1 and Seasons.moisture_shift(summer) < -0.1 and Seasons.moisture_shift(winter) < -0.1, "T47: Feuchte-Verschiebung (max %.3f)" % mmax)
	# Vegetationsfarbe
	var ts := Seasons.veg_tint(Seasons.mid(0))
	var tu := Seasons.veg_tint(summer)
	var ta := Seasons.veg_tint(Seasons.mid(2))
	var tw := Seasons.veg_tint(winter)
	_expect(ts == Color(1, 1, 1), "T47: Fruehling nicht neutral (%s)" % str(ts))
	_expect(_col_dist(tu, ta) > 0.15 and _col_dist(ta, tw) > 0.15 and _col_dist(tu, tw) > 0.15 and _col_dist(ts, tu) > 0.15, "T47: Toenungen Sommer/Herbst/Winter nicht deutlich verschieden")
	var step_max := 0.0
	for i in 240:
		step_max = maxf(step_max, _col_dist(Seasons.veg_tint(float(i) * 0.05), Seasons.veg_tint(float(i) * 0.05 + 0.5)))
	_expect(step_max <= 0.2, "T47: Toenung springt (%.3f je halben Tag)" % step_max)
	var half := _col_dist(tu, Seasons.veg_tint(6.0)) / _col_dist(tu, ta)
	_expect(half > 0.35 and half < 0.65 and Seasons.veg_tint(5.0) != ta and _col_dist(Seasons.veg_tint(Seasons.mid(2)), ta) < 1e-6, "T47: Wechsel dauert nicht mehrere Tage (nach 1,5 von 3 Tagen %.2f des Weges)" % half)
	var periodic := true
	for i in 100:
		var s0 := float(i) * 0.37
		periodic = periodic and Seasons.veg_tint(s0) == Seasons.veg_tint(s0 + 12.0) and is_equal_approx(Seasons.temperature(s0), Seasons.temperature(s0 + 12.0)) and is_equal_approx(Seasons.bloom(s0), Seasons.bloom(s0 + 12.0))
	_expect(periodic, "T47: nicht periodisch mit 12 Tagen")
	_expect(Seasons.bloom(Seasons.mid(0)) == 1.0 and Seasons.bloom(winter) == 0.0 and Seasons.bloom(Seasons.mid(2)) < Seasons.bloom(summer), "T47: Blumenbluete")
	# Tageslaenge aus der Sonnenbahn
	var sw := _sun_times(winter)
	var ss := _sun_times(summer)
	var se := _sun_times(Seasons.mid(0))
	_expect(sw["len"] < 9.0 and ss["len"] > 15.0 and absf(se["len"] - 12.0) <= 0.1, "T47: Tageslaenge Winter %.2f Sommer %.2f Tagundnachtgleiche %.2f h" % [sw["len"], ss["len"], se["len"]])
	_expect(sw["rise"] > ss["rise"] and sw["set"] < ss["set"] and sw["noon"] < ss["noon"], "T47: Auf-/Untergang/Mittagshoehe (Winter %.2f-%.2f h, %.2f; Sommer %.2f-%.2f h, %.2f)" % [sw["rise"], sw["set"], sw["noon"], ss["rise"], ss["set"], ss["noon"]])
	var dl_step := 0.0
	var prev_dl := Seasons.day_length_h(0.0)
	for i in range(1, 49):
		var dl := Seasons.day_length_h(float(i) * 0.25)
		dl_step = maxf(dl_step, absf(dl - prev_dl))
		prev_dl = dl
	_expect(dl_step <= 0.6, "T47: Tageslaenge springt (%.2f h je Vierteltag)" % dl_step)
	# Niederschlagsart nach Temperatur, Feuchte
	var wet_n := {&"fa": 0, &"sw": 0}
	var tot_n := {&"fa": 0, &"sw": 0}
	var bad_summer := 0
	var bad_winter := 0
	var mountain := 0
	var plain_snow_in_spring := 0
	for sd in [1337, 42, 7]:
		for k in 600:
			var th := float(k) * Weather.SEG_H + 3.0
			var yd := Seasons.year_day(Seasons.season_day(th))
			var grp := &"fa" if (yd < 3.0 or (yd >= 6.0 and yd < 9.0)) else &"sw"
			tot_n[grp] += 1
			if Weather.segment(sd, k)["precip"] > 0.0:
				wet_n[grp] += 1
			var w0 := Weather.at(sd, th)
			var w1 := Weather.at(sd, th, 200.0)
			if yd >= 3.5 and yd < 5.5 and w0["snow"] > 0.0:
				bad_summer += 1
			if yd >= 9.5 and yd < 11.5 and w0["rain"] > 0.0:
				bad_winter += 1
			if w0["snow"] < 0.05 and w1["snow"] > 0.5:
				mountain += 1
			if yd >= 0.5 and yd < 2.5 and w0["snow"] > 0.0:
				plain_snow_in_spring += 1
	_expect(bad_summer == 0, "T47: %d Schneeabschnitte im Hochsommer" % bad_summer)
	_expect(bad_winter == 0, "T47: %d Regenabschnitte im Hochwinter" % bad_winter)
	_expect(plain_snow_in_spring == 0, "T47: Schnee im Fruehling auf Meereshoehe")
	_expect(mountain >= 3, "T47: in 200 m Hoehe faellt nie frueher Schnee als unten (%d Faelle)" % mountain)
	var fa: float = float(wet_n[&"fa"]) / float(tot_n[&"fa"])
	var sw_share: float = float(wet_n[&"sw"]) / float(tot_n[&"sw"])
	_expect(fa > sw_share + 0.10, "T47: Fruehling/Herbst nicht nasser als Sommer/Winter (%.3f gegen %.3f)" % [fa, sw_share])
	# Spielstand: Winter bleibt Winter, alter Spielstand ohne day laedt als Fruehling
	var w1 := _sg_world(1337)
	(w1["tod"] as TimeOfDay).day = 20
	(w1["tod"] as TimeOfDay).hour = 10.0
	var d := Savegame.capture(w1["cfg"], w1["pl"], w1["tod"], w1["inv"], w1["b"], w1["g"])
	var parsed := Savegame.parse(Savegame.to_text(d))
	var w2 := _sg_world(1337)
	_expect(Savegame.apply(parsed["data"], w2["pl"], w2["tod"], w2["inv"], w2["b"], w2["g"]) == "", "T47: apply")
	var sd2 := Seasons.season_day((w2["tod"] as TimeOfDay).total_hours())
	_expect(Seasons.season_name(sd2) == "Winter" and Seasons.snow_line(sd2) < 100.0 and Seasons.temperature(sd2) < 0.0, "T47: Spielstand im Winter laedt als %s (%.1f Grad, Schneegrenze %.0f)" % [Seasons.season_name(sd2), Seasons.temperature(sd2), Seasons.snow_line(sd2)])
	var old: Dictionary = parsed["data"].duplicate(true)
	old.erase("day")
	var w3 := _sg_world(1337)
	_expect(Savegame.apply(old, w3["pl"], w3["tod"], w3["inv"], w3["b"], w3["g"]) == "" and Seasons.season_name(Seasons.season_day((w3["tod"] as TimeOfDay).total_hours())) == "Fruehling", "T47: alter Spielstand ohne Tag nicht Fruehling")
	print("INFO T47: Temperatur Sommer %.1f / Winter %.1f Grad, Schneegrenze %.0f / %.0f m, Tageslaenge %.2f / %.2f / %.2f h (Sommer/Winter/Tagundnachtgleiche), Sonnenaufgang Sommer %.2f Winter %.2f h, Fruehling/Herbst nass %.3f gegen Sommer/Winter %.3f, Toenung max %.3f je Tag, Bergschnee-Faelle %d" % [Seasons.temperature(summer), Seasons.temperature(winter), Seasons.snow_line(summer), Seasons.snow_line(winter), ss["len"], sw["len"], se["len"], ss["rise"], sw["rise"], fa, sw_share, step_max, mountain])

## T48: Schnee auf Vegetation: Baeume/Buesche nutzen den Schnee-Shader, Vertex-Alpha (Schneegewicht) waechst nach oben, Stamm 0; Gras und Baeume bekommen snow_cover.
func _test_snow_vegetation() -> void:
	var v := _vegetation(1337)
	_expect(v.tree_material != null and v.tree_material.shader != null, "T48: kein Baum-Material")
	for node in [v.trees, v.bushes]:
		var mm: MultiMesh = node.multimesh
		var arr: Array = mm.mesh.surface_get_arrays(0)
		_expect(mm.mesh.surface_get_material(0) == v.tree_material, "T48: %s nicht mit dem Schnee-Shader" % node.name)
		var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var top_a := 0.0
		var low_a := 1.0
		var top_y := -1e9
		var low_y := 1e9
		for i in verts.size():
			if cols[i].a > 0.0 and verts[i].y > top_y:
				top_y = verts[i].y
				top_a = cols[i].a
			if cols[i].a > 0.0 and verts[i].y < low_y:
				low_y = verts[i].y
				low_a = cols[i].a
			_expect(cols[i].a >= 0.0 and cols[i].a <= 1.0, "T48: Schneegewicht ausserhalb 0..1")
		_expect(top_a > low_a + 0.5, "T48: %s Schneegewicht oben %.2f nicht deutlich ueber unten %.2f" % [node.name, top_a, low_a])
	# Stamm (unterste Vertices des Baums bis 2 m) traegt kein Schneegewicht
	var tarr: Array = v.trees.multimesh.mesh.surface_get_arrays(0)
	var tc: PackedColorArray = tarr[Mesh.ARRAY_COLOR]
	var tv: PackedVector3Array = tarr[Mesh.ARRAY_VERTEX]
	var trunk_snow := 0.0
	for i in tv.size():
		if tv[i].y < 0.5:
			trunk_snow = maxf(trunk_snow, tc[i].a)
	_expect(trunk_snow < 0.01, "T48: Stamm traegt Schneegewicht %.2f" % trunk_snow)
	# Wetter schreibt snow_cover in Gras und Baeume
	var wt := Weather.new()
	wt.grass_material = v.grass_material
	wt.tree_material = v.tree_material
	var td := TimeOfDay.new()
	wt.tod = td
	wt.snow_cover = 0.6
	wt._apply()
	_expect(is_equal_approx(float(v.tree_material.get_shader_parameter("snow_cover")), 0.6) and is_equal_approx(float(v.grass_material.get_shader_parameter("snow_cover")), 0.6), "T48: snow_cover erreicht Gras/Baeume nicht")
	wt.free()
	td.free()
	v.free()

## T50: Debug-Menue (F3): Zeit, Jahreszeit, Wetter ohne Spielstand-Nebenwirkung.
func _test_debug_panel() -> void:
	var td := TimeOfDay.new()
	var sun := DirectionalLight3D.new()
	var env := Environment.new()
	td.setup(sun, env, ProceduralSkyMaterial.new())
	var wt := Weather.new()
	wt.tod = td
	wt.env = env
	var dp := DebugPanel.new()
	dp.setup(td, wt)
	_expect(not dp.is_open, "T50: Menue startet offen")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_F3
	ev.pressed = true
	dp._input(ev)
	_expect(dp.is_open, "T50: F3 oeffnet nicht")
	dp._input(ev)
	_expect(not dp.is_open, "T50: F3 schliesst nicht")
	dp.set_hour(2.0)
	var e2 := td.elevation()
	var l2 := td.daylight()
	dp.set_hour(22.0)
	var e22 := td.elevation()
	_expect(is_equal_approx(td.hour, 22.0) and e2 < 0.0 and e22 < 0.0 and td.daylight() < 0.05 and l2 < 0.05, "T50: 2:00/22:00 nicht Nacht (Hoehe %.2f/%.2f)" % [e2, e22])
	dp.set_hour(12.0)
	_expect(td.elevation() > 0.5 and td.sun.light_energy > 0.5, "T50: 12:00 nicht hell")
	var names := []
	var tints := []
	for i in 4:
		dp.set_season(i)
		names.append(Seasons.season_name(Seasons.season_day(td.total_hours())))
		tints.append(Seasons.veg_tint(Seasons.season_day(td.total_hours())))
	_expect(names == ["Fruehling", "Sommer", "Herbst", "Winter"], "T50: Jahreszeiten %s" % str(names))
	_expect((tints[2] as Color).r > (tints[1] as Color).r + 0.5 and (tints[3] as Color).r < 1.0, "T50: Vegetationszustand aendert sich nicht")
	_expect(Seasons.temperature(Seasons.season_day(td.total_hours())) < 0.0, "T50: Winter nicht kalt")
	dp.set_weather(&"rain")
	_expect(wt.forced["rain"] > 0.9 and not wt.follow_time and not dp.free_weather, "T50: Regen nicht erzwungen")
	dp.set_weather(&"snow")
	_expect(wt.forced["snow"] > 0.9, "T50: Schnee nicht erzwungen")
	dp.set_free_weather(true)
	_expect(wt.follow_time and dp.free_weather, "T50: freies Wetter nicht wieder an")
	# Spielstand: nur Zeit (hour, day), sonst identisch
	var cfg := WorldConfig.new()
	var f := _field_from(cfg)
	var veg := Vegetation.new()
	veg.build(f)
	var inv := Inventory.new()
	var g := Gathering.new()
	g.setup(veg, inv)
	var b := Builder.new()
	b.setup(f, inv)
	var pl := PlayerController.new()
	pl.setup(f, veg)
	var td2 := TimeOfDay.new()
	var before := Savegame.capture(cfg, pl, td2, inv, b, g)
	var dp2 := DebugPanel.new()
	dp2.setup(td2, null)
	dp2.set_hour(22.0)
	dp2.set_season(3)
	var after := Savegame.capture(cfg, pl, td2, inv, b, g)
	var diff := []
	for k in after:
		if str(after[k]) != str(before.get(k)):
			diff.append(k)
	diff.sort()
	_expect(diff == ["day", "hour"], "T50: Debug-Menue aendert Spielstand ausser Zeit: %s" % str(diff))
	var parsed := Savegame.parse(Savegame.to_text(after))
	_expect(parsed["ok"], "T50: Spielstand nach Debug ungueltig")
	dp.free()
	dp2.free()
	wt.free()
	td.free()
	td2.free()

## T51: Wolkenmodell: Verdichtung vor Niederschlag, Stetigkeit, Wind, Zug.
func _test_clouds() -> void:
	var near := 0.0
	var far := 0.0
	var n := 0
	var worst := 0.0
	for sd in [1337, 42, 7, 99, 2026, 5]:
		for k in range(3, 400):
			if Weather.segment(sd, k - 3)["precip"] <= 0.0 and Weather.segment(sd, k - 3)["cloud"] < 0.1 and Weather.segment(sd, k)["precip"] > 0.0 and Weather.segment(sd, k - 1)["precip"] <= 0.0 and Weather.segment(sd, k - 1)["cloud"] < 0.1 and Weather.segment(sd, k - 2)["precip"] <= 0.0 and Weather.segment(sd, k - 2)["cloud"] < 0.1:
				var start := float(k) * Weather.SEG_H
				near += Weather.at(sd, start - 3.0)["cloud"]
				far += Weather.at(sd, start - 12.0)["cloud"]
				n += 1
	_expect(n >= 10, "T51: zu wenige Regenfronten zum Messen (%d)" % n)
	_expect(n > 0 and near / n > far / n + 0.15, "T51: 3 h vor Regen nicht dichter als 12 h davor (%.2f gegen %.2f, %d Faelle)" % [near / maxf(n, 1), far / maxf(n, 1), n])
	for sd in [1337, 42]:
		var prev: float = Weather.at(sd, 0.0)["cloud"]
		var th := 0.02
		while th < 400.0:
			var c: float = Weather.at(sd, th)["cloud"]
			worst = maxf(worst, absf(c - prev))
			prev = c
			th += 0.02
	_expect(worst < 0.03, "T51: Bewoelkung springt (%.3f je 0,02 h)" % worst)
	var lo := 1.0
	var hi := 0.0
	for i in 400:
		var wv := Weather.wind_at(1337, float(i) * 0.7, 0.0)
		lo = minf(lo, wv)
		hi = maxf(hi, wv)
	_expect(lo >= 0.0 and hi <= 1.0 and hi - lo > 0.2, "T51: Windbereich %.2f .. %.2f" % [lo, hi])
	_expect(Weather.wind_at(1337, 10.0, 1.0) > Weather.wind_at(1337, 10.0, 0.0), "T51: Bewoelkung bringt keinen Wind")
	var wt := Weather.new()
	wt.force_wind(0.1)
	wt.advance_clouds(20.0)
	var d1 := wt.cloud_offset.length()
	wt.cloud_offset = Vector2.ZERO
	wt.force_wind(0.3)
	wt.advance_clouds(20.0)
	var d3 := wt.cloud_offset.length()
	_expect(d1 > 100.0 and d3 >= 2.0 * d1, "T51: Zug in 20 s %.0f m (Wind 0,1), %.0f m (Wind 0,3)" % [d1, d3])
	wt.free()

## T54: Fadenkreuz und Zielbestimmung per Blickstrahl (T54-Nachtrag): E wirkt nur auf das Objekt UNTER dem Kreuz.
func _test_crosshair() -> void:
	root.size = Vector2i(1280, 720)
	await _settle(2)
	var f := _field(1337)
	var s := _flat_spot_wide(f)
	var rig := _input_rig(f, snappedf(s.x, 2.0), snappedf(s.y, 2.0))
	var player: PlayerController = rig["player"]
	var b: Builder = rig["builder"]
	b.active = false
	var inv := b.inventory
	var veg := _vegetation(1337)
	var g := Gathering.new()
	root.add_child(g)
	g.setup(veg, inv)
	g.player = player
	g.camera = player.camera
	g.builder = b
	b.gathering = g
	b.player = player
	var ui := GameUi.new()
	root.add_child(ui)
	ui.setup(inv, b, player, g)
	ui.mouse_captured = true
	var ch := Crosshair.new()
	root.add_child(ch)
	ch.setup(ui, b, g, player)
	await _settle(2)
	_expect(ch.size == root.get_visible_rect().size, "T54: Kreuz fuellt den Bildschirm nicht (%s gegen %s)" % [ch.size, root.get_visible_rect().size])
	# freie Stelle ohne echte Erntepunkte im Umkreis 12 m
	var spot := Vector2.ZERO
	for k in 600:
		var cand := Vector2(s.x + 40.0 + k * 3.0, s.y)
		var near_node := false
		for id in g.kinds.size():
			if Vector2(g.positions[id].x - cand.x, g.positions[id].z - cand.y).length() < 12.0:
				near_node = true
				break
		if not near_node:
			spot = cand
			break
	_expect(spot != Vector2.ZERO, "T54: keine freie Teststelle")
	player.place_at(spot.x, spot.y)
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var cam := player.camera
	var feet := player.global_position
	# zwei Buesche: A vor dem Spieler (-z), B seitlich (-x), beide 2,5 m entfernt (gleiche Reichweite)
	var bush_idx := -1
	for id in g.kinds.size():
		if g.kinds[id] == &"fiber":
			bush_idx = g.indices[id]
			break
	var pa := Vector3(feet.x, f.height_at(feet.x, feet.z - 2.5), feet.z - 2.5)
	var pb := Vector3(feet.x - 2.5, f.height_at(feet.x - 2.5, feet.z), feet.z)
	g._add(&"fiber", pa, bush_idx)
	g._add(&"fiber", pb, bush_idx)
	var ida := g.kinds.size() - 2
	var idb := g.kinds.size() - 1
	var e_key := InputEventKey.new()
	e_key.physical_keycode = KEY_E
	e_key.pressed = true
	# 1) Blick auf A: Kreuz gueltig, E erntet A, nicht B
	cam.look_at(pa + Vector3(0, 0.3, 0))
	_expect(ch.compute_state() == &"harvest", "T54-N: Busch unter dem Kreuz nicht 'harvest' (%s)" % ch.compute_state())
	var fiber0 := inv.count(&"fiber")
	g._unhandled_input(e_key)
	_expect(not g.is_ready(ida) and g.is_ready(idb) and inv.count(&"fiber") == fiber0 + 2, "T54-N: E erntet nicht genau den Busch unter dem Kreuz (A bereit %s, B bereit %s)" % [g.is_ready(ida), g.is_ready(idb)])
	# 2) Blick ins Leere (weg vom seitlichen Busch B): neutral, E erntet nichts
	cam.look_at(feet + Vector3(2.0, 1.7, 3.0))
	_expect(ch.compute_state() == &"none", "T54-N: Blick ins Leere nicht neutral (%s)" % ch.compute_state())
	var fiber1 := inv.count(&"fiber")
	g._unhandled_input(e_key)
	_expect(g.is_ready(idb) and inv.count(&"fiber") == fiber1, "T54-N: E erntet seitlichen Busch bei Blick ins Leere")
	# hinter dem Spieler liegender Busch zaehlt auch nicht
	cam.look_at(feet + Vector3(0, 1.7, 5.0))
	_expect(ch.compute_state() == &"none", "T54-N: Blick weg vom Busch nicht neutral")
	# 3) Busch unter dem Kreuz, aber zu weit (6 m)
	var pc := Vector3(feet.x + 6.0, f.height_at(feet.x + 6.0, feet.z), feet.z)
	g._add(&"fiber", pc, bush_idx)
	var idc := g.kinds.size() - 1
	cam.look_at(pc + Vector3(0, 0.3, 0))
	_expect(ch.compute_state() == &"none", "T54-N: Busch in 6 m zeigt Ziel (%s)" % ch.compute_state())
	var fiber2 := inv.count(&"fiber")
	g._unhandled_input(e_key)
	_expect(g.is_ready(idc) and inv.count(&"fiber") == fiber2, "T54-N: E erntet Busch in 6 m")
	# 4) zwei Buesche auf dem Strahl: der naechste gewinnt
	var pd := Vector3(feet.x + 1.2, f.height_at(feet.x + 1.2, feet.z - 0.0), feet.z)
	g._add(&"fiber", pd, bush_idx)
	var idd := g.kinds.size() - 1
	cam.look_at(pd + Vector3(0, 0.3, 0))
	g._unhandled_input(e_key)
	_expect(not g.is_ready(idd), "T54-N: naechster Busch auf dem Strahl nicht geerntet")
	# Zielgenauigkeit: groesster Winkel neben der Mitte, bei dem der Busch noch Ziel ist (2 m und 3 m Abstand)
	var tol := {}
	for nid in g.kinds.size():   # T103: echte Knoten in der Naehe (Gelaende bestimmt, wo welche stehen) stoeren die Winkelmessung nicht
		if Vector2(g.positions[nid].x - feet.x, g.positions[nid].z - feet.z).length() < 10.0:
			g.regrow_at[nid] = 1e9
	for dist in [2.0, 3.0]:
		var pe := Vector3(feet.x, f.height_at(feet.x, feet.z + dist), feet.z + dist)
		g._add(&"fiber", pe, bush_idx)
		var ide := g.kinds.size() - 1
		var best_deg := 0.0
		for deg in range(0, 60):
			var yaw := deg2rad_(float(deg))
			var tgt: Vector3 = cam.global_position + Vector3(sin(yaw), 0.0, cos(yaw)) * dist
			tgt.y = pe.y + 0.3
			cam.look_at(tgt)
			var hit := g.aimed(cam.global_position, -cam.global_transform.basis.z)
			if hit["id"] == ide:
				best_deg = float(deg)
		tol[dist] = best_deg
		g.regrow_at[ide] = 1e9
	print("INFO T54-N Zielgenauigkeit (Busch, Blick neben die Mitte): Reichweite Kamera-Ziel %.1f m; Toleranz bis %.0f Grad bei 2 m, %.0f Grad bei 3 m" % [Aim.REACH, tol[2.0], tol[3.0]])
	_expect(tol[2.0] >= 10.0 and tol[3.0] >= 6.0 and tol[2.0] <= 40.0, "T54-N: Zielgenauigkeit unplausibel (%s)" % str(tol))
	# Stil
	var st_none := Crosshair.style_of(&"none")
	var st_val := Crosshair.style_of(&"harvest")
	_expect(st_val["len"] > st_none["len"] and st_val["gap"] > st_none["gap"] and st_val["ring"] > 0.0 and st_none["ring"] == 0.0 and st_val["color"] != st_none["color"], "T54: gueltiges Ziel unterscheidet sich nicht von 'kein Ziel'")
	# Tuer: nur unter dem Kreuz
	var dpos := Vector3(snappedf(spot.x, 2.0) + 8.0, f.height_at(snappedf(spot.x, 2.0) + 8.0, snappedf(spot.y, 2.0)), snappedf(spot.y, 2.0))
	b.place(&"wall", dpos, 0)
	b.place(&"door", dpos, 0)
	var duid := b.place(&"doorleaf", dpos, 0)
	_expect(duid > 0, "T54: Tuerblatt nicht gesetzt: %s" % b.message)
	player.place_at(dpos.x, dpos.z + 2.0)
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var dc := Vector3(dpos.x, dpos.y + 1.2, dpos.z)
	cam.look_at(dc)
	_expect(ch.compute_state() == &"door", "T54-N: Tuer unter dem Kreuz nicht 'door' (%s)" % ch.compute_state())
	var open0: bool = b.piece_by_uid(duid).get("open", false)
	b._unhandled_input(e_key)
	_expect(b.piece_by_uid(duid).get("open", false) != open0, "T54-N: E oeffnet die Tuer unter dem Kreuz nicht")
	cam.look_at(player.global_position + Vector3(6.0, 1.7, 1.0))   # Tuer seitlich, Blick weg
	_expect(ch.compute_state() == &"none", "T54-N: Tuer seitlich zeigt Ziel (%s)" % ch.compute_state())
	var open1: bool = b.piece_by_uid(duid).get("open", false)
	b._unhandled_input(e_key)
	_expect(b.piece_by_uid(duid).get("open", false) == open1, "T54-N: E oeffnet seitliche Tuer")
	# Aus bei offenem Rezeptpanel
	cam.look_at(dc)
	ui.open_panel()
	_expect(ch.compute_state() == &"off", "T54: Kreuz bei offenem Rezeptpanel nicht aus")
	ch._process(0.0)
	_expect(not ch.visible and Crosshair.style_of(&"off").is_empty(), "T54: Kreuz bei offenem Panel sichtbar")
	ui.close_panel()
	ui.mouse_captured = true
	ch._process(0.0)
	_expect(ch.visible, "T54: Kreuz nach Schliessen nicht wieder sichtbar")
	# Aus bei offenem Debug-Menue
	var td := TimeOfDay.new()
	td.setup(DirectionalLight3D.new(), Environment.new(), ProceduralSkyMaterial.new())
	var dp := DebugPanel.new()
	dp.setup(td, Weather.new())
	ch.debug_panel = dp
	dp.is_open = true
	_expect(ch.compute_state() == &"off", "T54: Kreuz bei offenem Debug-Menue nicht aus")
	dp.is_open = false
	# Bauen: Geist setzbar -> 'build', sonst 'none'
	b.active = true
	b.selected = &"floor"
	player.place_at(snappedf(s.x, 2.0), snappedf(s.y, 2.0))
	player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	cam.global_position = Vector3(s.x, f.height_at(s.x, s.y) + 1.7, s.y)
	cam.look_at(Vector3(s.x + 2.0, f.height_at(s.x + 2.0, s.y), s.y))
	var cs := ch.compute_state()
	_expect(cs == &"build" or cs == &"none", "T54: Baumodus liefert %s" % cs)
	for n in [ch, ui, g, player, b]:
		n.free()
	td.free()
	dp.free()

func deg2rad_(d: float) -> float:
	return d * PI / 180.0

## T53: Niederschlag endet an Dach und Mauerkrone. Zaehlt die Teilchen (CPU-Spiegel des Shaders) in einer Saeule unter dem Dach
## gegen eine gleich grosse Saeule im Freien, fuer Regen und Schnee; die Karte ist dieselbe wie im Shader.
func _test_rain_cover() -> void:
	var f := _field(1337)
	var s := _flat_spot(f)
	var ox := snappedf(s.x, 2.0)
	var oz := snappedf(s.y, 2.0)
	var b := _builder(f)
	var fl := b.place(&"floor", Vector3(ox, f.height_at(ox, oz), oz), 0)
	var fp: Vector3 = b.piece_by_uid(fl)["pos"]
	var wl := b.place(&"wall", Vector3(fp.x, fp.y, fp.z + 2.2), 0)
	var wp: Vector3 = b.piece_by_uid(wl)["pos"]
	var rf := b.place(&"roof", Vector3(fp.x, wp.y + 3.0, wp.z - 0.3), 0)
	_expect(rf > 0, "T53: Testdach nicht gesetzt: %s" % b.message)
	var rpc: Dictionary = b.piece_by_uid(rf)
	var rp: Vector3 = rpc["pos"]
	var wt := Weather.new()
	wt.cover_builder = b
	var center := Vector3(rp.x, rp.y, rp.z)
	wt.refresh_cover(center, true)
	# Dachflaeche: Hoehe folgt der Schraege (Grat an der +x-Kante bei Drehung 0), ueber dem Dach und im Freien nichts
	var lo := Vector3(rp.x - 1.9, rp.y + 0.1, rp.z)
	var hi := Vector3(rp.x + 1.9, rp.y + 0.1, rp.z)
	_expect(wt.covered_at(hi) and not wt.covered_at(lo), "T53: Abdeckung folgt der Schraege nicht (niedrige Kante %s, hohe Kante %s)" % [wt.covered_at(lo), wt.covered_at(hi)])
	_expect(not wt.covered_at(Vector3(rp.x, rp.y + 3.0, rp.z)) and not wt.covered_at(Vector3(rp.x + 12.0, rp.y - 1.0, rp.z)), "T53: Abdeckung ueber dem Dach oder im Freien")
	# Saeulen zaehlen: unter dem Dach (Kopfhoehe bis Dachflaeche) gegen gleich grosse Saeule im Freien daneben
	for kind in [true, false]:
		var under_all := 0
		var under_vis := 0
		var out_all := 0
		var out_vis := 0
		var above_vis := 0
		var above_all := 0
		var cam := center + Vector3(0, 1.0, 0)
		for ti in 40:
			var t := float(ti) * 1.7
			for id in (Weather.RAIN_N if kind else Weather.SNOW_N):
				var q := Weather.particle_pos(id, t, cam, kind)
				var dx := q.x - rp.x
				var dz := q.z - rp.z
				if absf(dx) < 1.5 and absf(dz) < 1.5:
					if q.y > fp.y + 0.3 and q.y < rp.y + 0.2:
						under_all += 1
						if not wt.covered_at(q):
							under_vis += 1
					elif q.y > rp.y + 1.7:
						above_all += 1
						if not wt.covered_at(q):
							above_vis += 1
				# gleich grosse Saeule im Freien (6 m neben dem Dach in x, nicht abgedeckt)
				var ex := q.x - (rp.x + 8.0)
				if absf(ex) < 1.5 and absf(dz) < 1.5 and q.y > fp.y + 0.3 and q.y < rp.y + 0.2:
					out_all += 1
					if not wt.covered_at(q):
						out_vis += 1
		var nm := "Regen" if kind else "Schnee"
		print("INFO T53 %s: unter Dach %d von %d sichtbar, ueber Dach %d von %d, im Freien %d von %d" % [nm, under_vis, under_all, above_vis, above_all, out_vis, out_all])
		_expect(under_all > 15 and under_vis == 0, "T53: %s unter dem Dach sichtbar (%d von %d)" % [nm, under_vis, under_all])
		_expect(out_all > 15 and out_vis == out_all, "T53: %s im Freien veraendert (%d von %d)" % [nm, out_vis, out_all])
		_expect(above_all > 5 and above_vis == above_all, "T53: %s ueber dem Dach verschwindet (%d von %d)" % [nm, above_vis, above_all])
	# Abbau des Dachs hebt die Abdeckung auf (Modulmenge geaendert -> Karte neu)
	var rev0 := b.revision
	b.remove(rf)
	_expect(b.revision != rev0, "T53: Revision aendert sich beim Abbau nicht")
	wt.refresh_cover(center)
	_expect(not wt.covered_at(hi), "T53: Abdeckung bleibt nach Abbau des Dachs")
	# Ruine: Mauerkronen decken, innen bleibt es nass (kein Dach)
	var ru := Ruins.new()
	ru.generate(f, 1337)
	if not ru.sites.is_empty():
		var site: Dictionary = ru.sites[0]
		var w: Dictionary = site["walls"][0]
		var wt2 := Weather.new()
		wt2.cover_ruins = ru
		wt2.refresh_cover(Vector3(w["c"].x, w["c"].y, w["c"].z), true)
		var wtop: float = w["c"].y + w["s"].y * 0.5
		_expect(wt2.covered_at(Vector3(w["c"].x, wtop - 0.1, w["c"].z)) and not wt2.covered_at(Vector3(w["c"].x, wtop + 0.5, w["c"].z)), "T53: Mauerkrone deckt nicht")
		print("INFO T53 Ruine: Mauerkronen decken, Innenraum ohne Dach bleibt nass (Ruinen haben kein Dach)")
	wt.free()
	b.free()

## T52: Bauteil-Textur: Materialart, Bilder (Mittelwert, nahtlos, Faserrichtung), gleiche Materiallogik fuer alle Rezepte, Tint bleibt.
func _test_piece_material() -> void:
	_expect(PieceMaterial.kind_of(Recipes.find(&"stonewall")) == PieceMaterial.STONE and PieceMaterial.kind_of(Recipes.find(&"slateroof")) == PieceMaterial.STONE and PieceMaterial.kind_of(Recipes.find(&"towerwall")) == PieceMaterial.STONE, "T52: Steinrezepte nicht als Stein erkannt")
	for id in [&"wall", &"floor", &"table", &"chair", &"workbench", &"doorleaf", &"timberwall"]:
		_expect(PieceMaterial.kind_of(Recipes.find(id)) == PieceMaterial.WOOD, "T52: %s nicht Holz" % id)
	var stats := {}
	for kind in [PieceMaterial.WOOD, PieceMaterial.STONE]:
		var img := PieceMaterial.image(kind)
		var sum := 0.0
		var sum2 := 0.0
		var dx := 0.0
		var dy := 0.0
		var n := PieceMaterial.SIZE
		for y in n:
			for x in n:
				var l := img.get_pixel(x, y).g
				sum += l
				sum2 += l * l
				dx += absf(l - img.get_pixel((x + 1) % n, y).g)
				dy += absf(l - img.get_pixel(x, (y + 1) % n).g)
		var m := sum / float(n * n)
		var sd := sqrt(maxf(sum2 / float(n * n) - m * m, 0.0))
		stats[kind] = {"mean": m, "sd": sd, "dx": dx, "dy": dy}
		_expect(absf(m - 0.95 * (0.97 if kind == PieceMaterial.WOOD else 0.98)) < 0.02, "T52: %s Mittelwert %.3f" % [kind, m])
		_expect(sd > 0.02 and sd < 0.12, "T52: %s Streuung %.3f nicht zurueckhaltend/sichtbar" % [kind, sd])
		_expect(img.get_pixel(0, 5).g > 0.0 and PieceMaterial.image(kind).get_pixel(17, 33) == img.get_pixel(17, 33), "T52: %s nicht deterministisch" % kind)
		# nahtlos: Sprung ueber den Rand wie im Inneren (gleiche Funktion, periodisch)
		var edge := 0.0
		for y in n:
			edge += absf(img.get_pixel(n - 1, y).g - img.get_pixel(0, y).g)
		_expect(edge / float(n) < 0.05, "T52: %s Kachelrand springt (%.3f)" % [kind, edge / float(n)])
	# Faserrichtung: Holz aendert sich viel laengs u, wenig laengs v; Stein gleich in beiden
	var w: Dictionary = stats[PieceMaterial.WOOD]
	var st: Dictionary = stats[PieceMaterial.STONE]
	_expect(w["dx"] > 2.0 * w["dy"], "T52: Holz ohne Faserrichtung (%.1f gegen %.1f)" % [w["dx"], w["dy"]])
	_expect(st["dx"] < 2.0 * st["dy"] and st["dy"] < 2.0 * st["dx"], "T52: Stein richtungsabhaengig (%.1f gegen %.1f)" % [st["dx"], st["dy"]])
	# Materiallogik an allen Stellen: Baukasten-Module, Moebel, Tuerblatt, Werkbank
	var b := Builder.new()
	PieceMaterial.enabled = true
	for id in [&"floor", &"stonewall", &"table", &"workbench", &"doorleaf", &"timberwall", &"torch"]:
		var r := Recipes.find(id)
		var node := b._make_node(r, r["color"], 1.0)
		var textured := 0
		var meshes := 0
		var stack: Array = node.get_children()
		while not stack.is_empty():
			var c: Node = stack.pop_back()
			stack.append_array(c.get_children())
			if c is MeshInstance3D:
				meshes += 1
				var m := (c as MeshInstance3D).material_override as StandardMaterial3D
				_expect(m != null, "T52: %s ohne StandardMaterial3D" % id)
				if m != null and m.albedo_texture != null and m.uv1_triplanar:
					textured += 1
		_expect(meshes > 0 and (textured == meshes or id == &"torch" or (id == &"doorleaf" and textured == meshes - 1)), "T52: %s hat %d von %d Meshes mit Maserung" % [id, textured, meshes])
		node.free()
	# Vorschau (alpha < 1) bleibt ohne Textur; Umschalten wirkt; Tint bleibt Rezeptfarbe
	var ghost := b._make_node(Recipes.find(&"wall"), Color(1, 1, 1), 0.5)
	_expect(((ghost.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D).albedo_texture == null, "T52: Vorschau texturiert")
	ghost.free()
	var rw := Recipes.find(&"wall")
	var nw := b._make_node(rw, rw["color"], 1.0)
	var mat := (nw.get_child(0) as MeshInstance3D).material_override as StandardMaterial3D
	_expect(mat.albedo_color.is_equal_approx(rw["color"]), "T52: Albedofarbe nicht Rezeptfarbe")
	PieceMaterial.set_textured(mat, false)
	_expect(mat.albedo_texture == null and not mat.uv1_triplanar, "T52: Ausschalten wirkt nicht")
	PieceMaterial.set_textured(mat, true)
	_expect(mat.albedo_texture != null and mat.uv1_triplanar, "T52: Einschalten wirkt nicht")
	nw.free()
	b.free()


## T98: Weltrand ist ein Kuestenstreifen: Spieler laeuft in 8 Richtungen hinaus, Hoehe folgt der Karte (kein Schweben, kein Durchfallen);
## der Randstreifen (64 m) faellt nach aussen monoton, keine Stufe ueber 1,5 m zwischen Nachbarzellen.
func _test_world_edge() -> void:
	var f := _field(1337)
	var n := f.config.resolution
	var half := f.config.size_m * 0.5
	# Streifen: Ringmittel nach aussen nicht steigend, Stufen <= 1,5 m
	var ring_n := int(ceil(64.0 / f.cell))
	var sums := PackedFloat64Array()
	var cnt := PackedInt32Array()
	sums.resize(ring_n + 1)
	cnt.resize(ring_n + 1)
	var worst_step := 0.0
	for j in n:
		for i in n:
			var ring := mini(mini(i, j), mini(n - 1 - i, n - 1 - j))
			if ring > ring_n:
				continue
			sums[ring] += f.heights[j * n + i]
			cnt[ring] += 1
			if i < n - 1:
				worst_step = maxf(worst_step, absf(f.heights[j * n + i + 1] - f.heights[j * n + i]))
			if j < n - 1:
				worst_step = maxf(worst_step, absf(f.heights[(j + 1) * n + i] - f.heights[j * n + i]))
	var mono := true
	for r in range(1, ring_n + 1):
		mono = mono and sums[r] / cnt[r] >= sums[r - 1] / cnt[r - 1] - 1e-6
	_expect(mono, "T98: Ringmittel im Randstreifen nicht steigend nach innen")
	_expect(worst_step <= 1.5, "T98: Stufe im Randstreifen %.2f m" % worst_step)
	# Laufen in 8 Richtungen vom Rand her
	var report := []
	for k in 8:
		var dir := Vector2(1, 0).rotated(k * PI / 4.0)
		var start := Vector2(clampf(dir.x * 1000.0, -half + 90.0, half - 90.0), clampf(dir.y * 1000.0, -half + 90.0, half - 90.0))
		var p := _player(f, start.x, start.y)
		p.yaw = atan2(-dir.x, -dir.y)
		var worst_air := 0.0
		var worst_under := 0.0
		for t in 60 * 40:
			p.step(1.0 / 60.0, Vector2(0, 1), false, false)
			var g := f.height_at(p.position.x, p.position.z)
			if p.swimming:
				continue
			if maxf(absf(p.position.x), absf(p.position.z)) < half - 100.0:
				continue   # nur der Randbereich (letzte 100 m) zaehlt; im Inneren gilt die allgemeine Spielerphysik
			worst_air = maxf(worst_air, p.position.y - g)
			worst_under = maxf(worst_under, g - p.position.y)
		report.append("%d: (%.0f, %.0f) y %.1f%s" % [k, p.position.x, p.position.z, p.position.y, " schwimmt" if p.swimming else ""])
		_expect(worst_air <= 0.05 and worst_under <= 0.05, "T98: Richtung %d Schweben %.3f / Durchfallen %.3f" % [k, worst_air, worst_under])
	print("INFO T98: Randstreifen Stufe max %.2f m; Lauf: %s" % [worst_step, " | ".join(report)])


## Hoehe der Gelaendedreiecke ((a,b,c) fuer fx+fz <= 1, sonst (b,d,c)) -- wie das Mesh, nicht bilinear.
func _tri_height(f: HeightField, x: float, z: float) -> float:
	var n := f.config.resolution
	var fx := x / f.cell + n * 0.5
	var fz := z / f.cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := fx - i
	var tz := fz - j
	var h00 := f.heights[j * n + i]
	var h10 := f.heights[j * n + i + 1]
	var h01 := f.heights[(j + 1) * n + i]
	var h11 := f.heights[(j + 1) * n + i + 1]
	if tx + tz <= 1.0:
		return h00 + (h10 - h00) * tx + (h01 - h00) * tz
	return h11 + (h01 - h11) * (1.0 - tx) + (h10 - h11) * (1.0 - tz)

## T99: Seeflaeche endet an der Uferlinie: 50 Uferpunkte (Randvertices der Flaeche) liegen hoechstens 0,05 m ueber dem Gelaende; die alten Quads ragten ueber.
func _test_lake_edge() -> void:
	var f := _field(1337)
	var lm := f.lake_map
	var n := f.config.resolution
	var shore: Array[Vector3] = []
	var area_new := 0.0
	var area_old := 0.0
	var old_worst := 0.0
	var upward := true
	for id in lm.lakes.size():
		var surf := lm.surface_arrays(id, f.heights)
		var vs: PackedVector3Array = surf["verts"]
		var ix: PackedInt32Array = surf["idxs"]
		area_new += surf["area"]
		area_old += float(lm.lakes[id]["cells"].size()) * f.cell * f.cell
		for t in range(0, ix.size(), 3):
			var cr := (vs[ix[t + 1]] - vs[ix[t]]).cross(vs[ix[t + 2]] - vs[ix[t]])
			if cr.y > 0.0:
				upward = false   # Umlaufsinn muss dem Gelaende entsprechen (von oben im Uhrzeigersinn = Normale nach unten im Kreuzprodukt)
		for v in vs:
			if absf(_tri_height(f, v.x, v.z) - v.y) < 0.02 and shore.size() < 4000:
				shore.append(v)
		var half := f.cell * 0.5
		for c: int in lm.lakes[id]["cells"]:
			var x := ((c % n) - n * 0.5) * f.cell
			var z := ((c / n) - n * 0.5) * f.cell
			for o in [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1)]:
				var over: float = float(lm.lakes[id]["level"]) - _tri_height(f, x + o.x * half, z + o.y * half)
				old_worst = maxf(old_worst, over)
	_expect(shore.size() >= 50, "T99: zu wenige Uferpunkte (%d)" % shore.size())
	var worst := 0.0
	var step: int = maxi(shore.size() / 50, 1)
	var checked := 0
	for k in range(0, shore.size(), step):
		var v := shore[k]
		worst = maxf(worst, v.y - _tri_height(f, v.x, v.z))
		checked += 1
	_expect(checked >= 50 and worst <= 0.05, "T99: Wasser ueber Gelaende am Ufer %.3f m (%d Punkte)" % [worst, checked])
	var ratio := area_new / maxf(area_old, 1.0)
	print("INFO T99: %d Seen, Flaeche neu %.0f m2 gegen Quads %.0f m2 (%.1f %%), Uferpunkte %d (hoechste Abweichung %.3f m), alte Quad-Ecke bis %.2f m ueber dem Gelaende" % [lm.lakes.size(), area_new, area_old, ratio * 100.0, checked, worst, old_worst])
	_expect(upward, "T99: Dreiecke nicht von oben sichtbar")
	_expect(ratio > 0.9 and ratio < 1.2, "T99: Flaechenverhaeltnis %.2f" % ratio)   # T442: bis 1,2 - der flache Rand (unter dem Spiegel, aber nicht MIN_DEPTH tief) wird mitgezeichnet, sonst endete das Wasser in der Luft


## T101: Alle Teile des Handmodells (Axt, Fackel, Laterne) nutzen den Ansichts-Shader (Tiefe an der Kamera): nahes Gelaende verdeckt sie nie.
## Die Pixelprobe an der steilen Flanke macht tools/hand_wall_check.sh (braucht Bild).
func _test_hand_view_shader() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	var h := HandTool.new()
	h.setup(Inventory.new(), null, cam)
	var meshes := 0
	var other := 0
	var stack: Array[Node] = [h]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		stack.append_array(nd.get_children())
		if nd is MeshInstance3D:
			meshes += 1
			var m: Material = (nd as MeshInstance3D).material_override
			if not (m is ShaderMaterial and (m as ShaderMaterial).shader.resource_path == "res://shaders/hand_view.gdshader"):
				other += 1
	_expect(meshes >= 8 and other == 0, "T101: Handmodell-Teile ohne Ansichts-Shader: %d von %d" % [other, meshes])
	cam.queue_free()


## T174: Segment-Seeds rein rechnerisch (splitmix64 gegen Referenzwerte, Python), Heimat = Grund-Seed, Nachbarn verschieden und wiederholbar;
## Wechsel erst 400 m jenseits der Mitte, zurueck erst 400 m jenseits von der anderen Seite (Hysterese), Gitter endet bei +-2.
func _test_segment_seeds() -> void:
	_expect(Segments.splitmix64(0) == -2152535657050944081, "T174: splitmix64(0) = %d" % Segments.splitmix64(0))   # 0xE220A8397B1DCDAF
	_expect(Segments.splitmix64(1337) == -5284787576122990581, "T174: splitmix64(1337) = %d" % Segments.splitmix64(1337))
	var want := {Vector2i(1, 0): 774925131, Vector2i(0, 1): 235679388, Vector2i(-1, 0): 1767215013, Vector2i(0, -1): 1107990038, Vector2i(1, 1): 1555841046, Vector2i(-2, 2): 1285256969}
	for ij: Vector2i in want:
		_expect(Segments.segment_seed(1337, ij.x, ij.y) == want[ij], "T174: segment_seed(1337, %s) = %d, Soll %d" % [str(ij), Segments.segment_seed(1337, ij.x, ij.y), want[ij]])
	_expect(Segments.segment_seed(1337, 0, 0) == 1337, "T174: Heimat-Seed")
	var seen := {}
	for i in range(-2, 3):
		for j in range(-2, 3):
			seen[Segments.segment_seed(1337, i, j)] = true
	_expect(seen.size() == 25, "T174: 25 Segmente, %d verschiedene Seeds" % seen.size())
	var sg := Segments.new()
	sg.setup(1337, 10000.0)
	_expect(is_equal_approx(sg.spacing, 13000.0), "T174: Mittelpunktabstand %.0f m" % sg.spacing)
	_expect(sg.step_for(Vector2(6500.0 + 399.0, 0)) == Vector2i.ZERO and sg.step_for(Vector2(6500.0 + 401.0, 0)) == Vector2i(1, 0), "T174: Wechsel erst 400 m jenseits der Mitte")
	_expect(sg.step_for(Vector2(0, -6901.0)) == Vector2i(0, -1), "T174: Wechsel nach Norden")
	# nach dem Wechsel liegt der Spieler bei 6901 - 13000 = -6099: zurueck erst unter -6900
	sg.cur = Vector2i(1, 0)
	_expect(sg.step_for(Vector2(-6099.0, 0)) == Vector2i.ZERO and sg.step_for(Vector2(-6899.0, 0)) == Vector2i.ZERO and sg.step_for(Vector2(-6901.0, 0)) == Vector2i(-1, 0), "T174: Hysterese 2 x 400 m")
	sg.cur = Vector2i(2, 0)
	_expect(sg.step_for(Vector2(7000.0, 0)) == Vector2i.ZERO, "T174: Gitter endet bei +2")
	sg.free()
	print("INFO T174: splitmix64(0) = %d, segment_seed(1337, 1, 0) = %d, Abstand %.0f m, Wechsel ab %.0f m" % [Segments.splitmix64(0), Segments.segment_seed(1337, 1, 0), 13000.0, 6900.0])


## T102: Karte offen, 3 s laufen: der Spielerpunkt folgt in Echtzeit (Pixel = Weg des Spielers auf der Karte), ohne Spruenge ueber 20 % der Kartengroesse je Bild;
## das Kartenbild frischt gedrosselt auf, wenn sich die Aufdeckung aendert (auch ueber Aufdeckzellen- und Kachelgrenzen hinweg).
func _test_map_live_marker() -> void:
	var f := _field(1337)
	var sp := f.find_spawn()
	var p := _player(f, sp.x, sp.y)
	var em := ExploreMap.new(f.config.size_m)
	em.reveal(sp.x, sp.y)
	var mv := MapView.new()
	mv.map = em
	mv.field = f
	mv.player = p
	root.add_child(p)
	root.add_child(mv)
	await process_frame
	mv.open()
	var start := mv.player_px()
	var prev := start
	var worst_jump := 0.0
	var seen0 := mv._revealed_seen
	# Richtung mit dem laengsten Weg in 3 s (an Land, ohne Hang/Wasser)
	var best_yaw := 0.0
	var best_len := -1.0
	for d in 8:
		var probe := _player(f, sp.x, sp.y)
		probe.yaw = d * PI / 4.0
		for k in 180:
			probe.step(1.0 / 60.0, Vector2(0, 1), false, false)
		var l := Vector2(probe.position.x - sp.x, probe.position.z - sp.y).length()
		if l > best_len:
			best_len = l
			best_yaw = probe.yaw
	p.yaw = best_yaw
	var consistent := true
	for k in 180:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		em.reveal(p.global_position.x, p.global_position.z)
		mv._process(1.0 / 60.0)
		var q := mv.player_px()
		worst_jump = maxf(worst_jump, q.distance_to(prev))
		prev = q
		if q.distance_to(mv.world_to_view(p.global_position.x, p.global_position.z)) > 0.001:   # T172: Ansicht mit Zoom/Ausschnitt
			consistent = false
	var moved_m := Vector2(p.global_position.x - sp.x, p.global_position.z - sp.y).length()
	var moved_px := prev.distance_to(start)
	var want_px := moved_m * mv.px_per_m()   # T172: Massstab der Ansicht (1x: ganze Welt plus 8 % Rand)
	_expect(moved_m > 3.0 and absf(moved_px - want_px) < 0.5 and consistent, "T102: Punkt %.2f px, Spielerweg %.1f m = %.2f px" % [moved_px, moved_m, want_px])
	_expect(worst_jump <= MapView.VIEW * 0.2, "T102: groesster Sprung %.2f px je Bild" % worst_jump)
	_expect(mv._revealed_seen != seen0 and mv._revealed_seen == em.revealed_count(), "T102: Kartenbild nicht aufgefrischt (%d gegen %d)" % [mv._revealed_seen, em.revealed_count()])
	print("INFO T102: 3 s Laufen %.1f m = %.2f px (Soll %.2f), groesster Sprung %.2f px/Bild (Grenze %.0f), Aufdeckung %d -> %d Zellen" % [moved_m, moved_px, want_px, worst_jump, MapView.VIEW * 0.2, seen0, mv._revealed_seen])
	mv.queue_free()
	p.queue_free()


## T100: Angriff mit Vorwarnung: Ausholen (Modell neigt sich), dann erst der Treffer; kein Treffer ohne Ausholen; ein Spielertreffer bricht den Angriff ab.
func _test_creature_attack() -> void:
	var f := _field(1337)
	var ru := Ruins.new()
	ru.generate(f, 1337)
	var vit := Vitals.new()
	var c := _make_creatures(f, ru, vit)
	c.night = 1.0
	var cr := c.list[0]
	var h: Vector3 = cr["home"]
	cr["pos"] = Vector3(h.x + 9.0, f.height_at(h.x + 9.0, h.z), h.z)   # ausserhalb der Mauern
	var pp := Vector3(h.x + 10.4, f.height_at(h.x + 10.4, h.z), h.z)   # 1,4 m daneben: sofort in Angriffsreichweite
	var events := []
	c.attack_started.connect(func(i): events.append(["start", i]))
	c.attack_struck.connect(func(i, hit): events.append(["strike", i, hit]))
	var dt := 1.0 / 60.0
	var t := 0.0
	var t_start := -1.0
	var t_tilt := -1.0
	var t_strike := -1.0
	var max_tilt_before := 0.0
	var max_tilt_after := 0.0
	var hearts_prev := vit.hearts
	var hurt_frames := 0
	var hurt_without_strike := 0
	var strikes_seen := 0
	for k in 60 * 12:
		var n_ev := events.size()
		c.advance(dt, pp, [])
		vit.advance(dt)
		t += dt
		var struck_now := false
		for q in range(n_ev, events.size()):
			if events[q][0] == "start" and t_start < 0.0:
				t_start = t
			if events[q][0] == "strike":
				struck_now = true
				strikes_seen += 1
				if t_strike < 0.0:
					t_strike = t
		var tilt := absf(c.attack_pose(0).x)
		if t_tilt < 0.0 and tilt > 0.05:
			t_tilt = t
		if t_strike < 0.0:
			max_tilt_before = maxf(max_tilt_before, tilt)
		if cr["atk"] == &"":
			max_tilt_after = maxf(max_tilt_after, tilt)   # ausserhalb eines Angriffs gerade
		if vit.hearts < hearts_prev:
			hurt_frames += 1
			if not struck_now:
				hurt_without_strike += 1
		hearts_prev = vit.hearts
		if vit.hearts <= 1:
			break
	var starts := events.filter(func(e): return e[0] == "start").size()
	_expect(t_start > 0.0 and t_strike - t_start >= Creatures.WINDUP_S - 0.02, "T100: Vorwarnung %.2f s (Soll >= %.2f)" % [t_strike - t_start, Creatures.WINDUP_S])
	_expect(max_tilt_before >= 0.4, "T100: Neigung vor dem Treffer %.2f rad" % max_tilt_before)
	_expect(hurt_frames >= 1 and hurt_without_strike == 0 and starts >= strikes_seen and starts >= 1, "T100: Treffer ohne Vorwarnung (Treffer %d, davon ohne Schlag-Ereignis %d, Angriffe %d, Schlaege %d)" % [hurt_frames, hurt_without_strike, starts, strikes_seen])
	_expect(max_tilt_after < 0.001, "T100: Neigung ausserhalb des Angriffs %.3f rad" % max_tilt_after)
	_expect(events[0][0] == "start", "T100: erstes Ereignis ist nicht das Ausholen")
	# Wiederholung: Treffer nur nach jeweils eigenem Ausholen (Starts und Schlaege paarweise)
	var order_ok := true
	var open_start := false
	for e in events:
		if e[0] == "start":
			order_ok = order_ok and not open_start
			open_start = true
		else:
			order_ok = order_ok and open_start
			open_start = false
	_expect(order_ok, "T100: Reihenfolge Ausholen/Schlag verletzt: %s" % str(events.map(func(e): return e[0])))
	# Spielertreffer waehrend des Ausholens bricht ab, kein Schaden
	var vit2 := Vitals.new()
	var c2 := _make_creatures(f, ru, vit2)
	c2.night = 1.0
	var e2 := c2.list[0]
	e2["pos"] = Vector3(h.x + 9.0, f.height_at(h.x + 9.0, h.z), h.z)
	var ev2 := []
	c2.attack_struck.connect(func(i, hit): ev2.append(hit))
	for k in 10:
		c2.advance(dt, pp, [])
	var winding: bool = e2["atk"] == &"windup"
	c2.hit(0, 2, pp)
	for k in 90:
		c2.advance(dt, Vector3(INF, 0, INF), [])
	_expect(winding and ev2.is_empty() and vit2.hearts == Vitals.MAX_HEARTS, "T100: Abbruch durch Treffer (Ausholen %s, Schlaege %d, Herzen %d)" % [winding, ev2.size(), vit2.hearts])
	print("INFO T100: Ausholen beginnt %.2f s, Schlag %.2f s (Vorwarnung %.2f s), Neigung vor Treffer %.2f rad (Soll >= 0,4), ausserhalb des Angriffs %.3f rad, Treffer %d / Schlaege %d" % [t_start, t_strike, t_strike - t_start, max_tilt_before, max_tilt_after, hurt_frames, strikes_seen])


## T103: gerundete Gipfel: Anteil > 55 Grad in Hochlagen (> 140 m) sinkt um mindestens 30 %, bleibt > 0; Kruemmung der Gipfel nimmt ab; Wanderbarkeit (T77) mindestens gleich;
## Spielstaende ohne Feld behalten spitze Gipfel.
func _test_round_peaks() -> void:
	var old_cfg := WorldConfig.new()
	old_cfg.peak_round = 0.0
	var old_f := _field_from(old_cfg)
	var new_f := _field(1337)
	var so := old_f.highland_stats()
	var sn := new_f.highland_stats()
	var drop: float = 1.0 - float(sn["over55"]) / float(so["over55"])
	_expect(drop >= 0.30 and sn["over55"] > 0.0, "T103: Anteil > 55 Grad in Hochlagen %.1f %% -> %.1f %% (Rueckgang %.0f %%, gefordert >= 30 %%, > 0)" % [so["over55"] * 100.0, sn["over55"] * 100.0, drop * 100.0])
	_expect(sn["curvature"] < so["curvature"] * 0.8, "T103: Gipfelkruemmung %.3f -> %.3f /m" % [so["curvature"], sn["curvature"]])
	var sec_old := WalkProbe.sectors(old_f, old_f.find_spawn())
	var sec_new := WalkProbe.sectors(new_f, new_f.find_spawn())
	var walk_ok := sec_new.size() == 5
	var parts := []
	for k in sec_new.size():
		walk_ok = walk_ok and float(sec_new[k]["reach"]) >= float(sec_old[k]["reach"]) - 1.0 and float(sec_new[k]["reach"]) >= 300.0
		parts.append("%.0f/%.0f" % [sec_old[k]["reach"], sec_new[k]["reach"]])
	_expect(walk_ok, "T103: Wanderbarkeit (vorher/nachher je Sektor, m): %s" % ", ".join(parts))
	_expect(old_f.heights != new_f.heights and new_f.highland_stats()["high_cells"] > 0, "T103: Gelaende unveraendert")
	# Spielstand: neu speichert die Rundung, alt (ohne Feld) = 0
	var w := _sg_world(1337)
	var d := Savegame.capture(w["cfg"], w["pl"], w["tod"], w["inv"], w["b"], w["g"])
	var old_save: Dictionary = d.duplicate(true)
	(old_save["gen"] as Dictionary).erase("peak_round")
	_expect(is_equal_approx(Savegame.gen_peak_round(d), 1.0) and is_equal_approx(Savegame.gen_peak_round(old_save), 0.0), "T103: Gipfelform im Spielstand (%.1f / alt %.1f)" % [Savegame.gen_peak_round(d), Savegame.gen_peak_round(old_save)])
	print("INFO T103: Hochlagen %d -> %d Zellen, > 55 Grad %.1f %% -> %.1f %% (%.0f %%), Gipfelkruemmung %.3f -> %.3f /m, Gipfel %d -> %d" % [so["high_cells"], sn["high_cells"], so["over55"] * 100.0, sn["over55"] * 100.0, drop * 100.0, so["curvature"], sn["curvature"], so["peaks"], sn["peaks"]])


## T104: Sonderstoffe im HUD und Panel: Zeile nur mit Bestand, Eiskristall aus echter Ernte erscheint mit Menge 1, Rezept nennt "Eiskristall 1" bei Bedarf,
## HUD bleibt bei 1120 px Breite im Bild.
func _test_special_hud() -> void:
	var svp := SubViewport.new()
	svp.size = Vector2i(1120, 720)
	root.add_child(svp)
	await process_frame
	var w := _sg_world(1337)
	var g: Gathering = w["g"]
	var inv: Inventory = w["inv"]
	var b: Builder = w["b"]
	var player: PlayerController = w["pl"]
	var ui := GameUi.new()
	svp.add_child(ui)
	ui.setup(inv, b, player, g)
	await _settle(3)
	inv.items = {}
	ui._refresh(true)
	_expect(not ui._special_bar.visible, "T104: Sonderzeile ohne Sonderstoffe sichtbar")
	# echte Ernte: Fels in der Hoehe im Winter
	var winter := -1.0
	for d in range(0, 100):
		if Seasons.available(&"ice", float(d)):
			winter = float(d)
			break
	var stone := -1
	for i in g.kinds.size():
		if g.kinds[i] == &"stone" and g.positions[i].y >= Gathering.ICE_MIN_H:
			stone = i
			break
	_expect(winter >= 0.0 and stone >= 0, "T104: kein Winter/Eisfels gefunden")
	g.season_day = winter
	g.regrow_at[stone] = 0.0
	g.harvest_id(stone)
	ui._refresh(false)
	var box := ui._special_boxes[&"ice"] as Control
	_expect(inv.count(&"ice") == 1 and ui._special_bar.visible and box.visible and (ui._special_labels[&"ice"] as Label).text == "1", "T104: Eiskristall %d, Zeile sichtbar %s, Text '%s'" % [inv.count(&"ice"), ui._special_bar.visible, (ui._special_labels[&"ice"] as Label).text])
	_expect(not (ui._special_boxes[&"resin"] as Control).visible and not (ui._special_boxes[&"honey"] as Control).visible, "T104: Zeilen ohne Bestand sichtbar")
	# alle vier: im HUD vollstaendig im Bild (1120 px)
	inv.items = {&"resin": 12, &"honey": 3, &"mushroom": 25, &"ice": 7, &"wood": 40, &"stone": 40, &"fiber": 40, &"wax": 9}
	ui._refresh(false)
	await _settle(2)
	var br := ui._special_bar.get_global_rect()
	var rr := ui._res_bar.get_global_rect()
	_expect(br.position.x >= 0.0 and br.end.x <= 1120.0 and rr.end.x <= 1120.0 and br.size.x > 100.0, "T104: Sonderzeile %s, Grundstoffzeile %s bei 1120 px" % [str(br), str(rr)])
	var sr := ui._status.get_global_rect()
	_expect(sr.position.y >= br.end.y - 1.0, "T104: Status ueberlappt Sonderzeile (%s / %s)" % [str(sr), str(br)])
	# Panel: Zeile je Sonderstoff mit Menge
	ui.open_panel()
	await _settle(3)
	var found := 0
	for sm in GameUi.SEASONAL_MATS:
		var row := ui._inv_box.find_child("Special_" + String(sm), true, false)   # T182: Zellen im Material-Raster
		if row != null:
			found += 1
	_expect(found == 4, "T104: Panelzeilen fuer Sonderstoffe %d von 4" % found)
	inv.items = {&"wood": 5}
	ui._refresh(true)
	_expect(ui._inv_box.find_child("Special_ice", true, false) == null and not ui._special_bar.visible, "T104: Panelzeile ohne Bestand sichtbar")
	# Rezept mit Sonderstoff: "Fehlt: Eiskristall 1"
	var rec := {"id": &"t104", "cost": {&"ice": 1}, "unlock": {}}
	_expect(GameUi.state_text(rec, inv) == "Fehlt: Eiskristall 1" + Seasons.season_note(&"ice"), "T104: Rezepttext '%s'" % GameUi.state_text(rec, inv))
	print("INFO T104: Sonderzeile %s bei 1120 px (Grundstoffzeile endet bei %.0f), Rezepttext '%s'" % [str(br), rr.end.x, GameUi.state_text(rec, inv)])
	svp.queue_free()


func _key_e(shift: bool) -> InputEventKey:
	var ev := InputEventKey.new()
	ev.keycode = KEY_E
	ev.physical_keycode = KEY_E
	ev.pressed = true
	ev.shift_pressed = shift
	return ev

## T105: Ruder am Boot (Griff im Boot, Dolle am Rand, Blatt an der Wasserlinie), Shift+E nimmt auf (E steigt weiter ein), Absetzen ueber das Tab-Menue (Gepaeck),
## nur ein Boot tragbar, Spielstand sichert das getragene Boot.
func _test_boat_carry() -> void:
	var svp := SubViewport.new()
	svp.size = Vector2i(1120, 720)
	root.add_child(svp)
	await process_frame
	var w := _sg_world(1337)
	var f: HeightField = w["f"]
	var inv: Inventory = w["inv"]
	var b: Builder = w["b"]
	var pl: PlayerController = w["pl"]
	var boats := Boats.new()
	boats.setup(f)
	root.add_child(boats)
	root.add_child(pl)
	b.boats = boats
	pl.boats = boats
	boats.player = pl
	var shore := Vector2.ZERO
	var land_in := Vector2.ZERO
	var found_s := false
	var found_l := false
	for gx in range(-480, 481, 6):
		for gz in range(-480, 481, 6):
			var x := float(gx)
			var z := float(gz)
			if not found_s and boats.depth_at(x, z) < -1.0 and boats.depth_at(x - 3.0, z) > 0.8 and f.height_at(x, z) > f.water_surface_at(x, z) + 1.0 and boats.depth_at(x - 6.0, z) > 0.8:
				shore = Vector2(x, z)
				found_s = true
			if not found_l and boats.depth_at(x, z) < -30.0 and f.height_at(x, z) > f.water_level + 40.0:
				land_in = Vector2(x, z)
				found_l = true
	_expect(found_s and found_l, "T105: Testgelaende (Ufer %s, Land %s)" % [found_s, found_l])
	pl.setup(f, null)
	pl.place_at(shore.x, shore.y)
	pl.yaw = PI * 0.5   # Blick nach Westen (zum Wasser)
	pl.rotation.y = pl.yaw
	var msgs := []
	boats.notice.connect(func(t): msgs.append(t))
	var wp := Vector3(shore.x - 3.0, f.water_surface_at(shore.x - 3.0, shore.y), shore.y)
	boats.add(777, wp, 0.0)
	# --- Ruder: zwei, am Boot befestigt, Blatt an der Wasserlinie, keine freistehenden Leisten
	var bn := boats.get_node("Boat_777") as Node3D
	var oars := [bn.get_node_or_null("OarL"), bn.get_node_or_null("OarR")]
	_expect(oars[0] != null and oars[1] != null, "T105: Ruder fehlen")
	var oar_ok := true
	var oar_txt := ""
	for o in oars:
		if o == null:
			continue
		var grip: Vector3 = o.get_meta("grip")
		var blade: Vector3 = o.get_meta("blade")
		var side := signf(blade.x)
		# Dolle (|x| = 0,62) muss auf der Linie Griff - Blatt liegen (Schaft laeuft durch die Dolle)
		var t := (0.62 * side - grip.x) / (blade.x - grip.x)
		var on_line := absf(grip.y + (blade.y - grip.y) * t - 0.53) < 0.05
		oar_ok = oar_ok and absf(grip.x) < 0.6 and absf(blade.x) > 1.2 and blade.y <= 0.12 and blade.y >= 0.0 and on_line and signf(grip.x) == side
		oar_txt += "%s Griff x %.2f y %.2f, Blatt x %.2f y %.2f, Dolle auf Linie %s; " % [o.name, grip.x, grip.y, blade.x, blade.y, on_line]
	var loose := 0
	for c in bn.get_children():
		if c is MeshInstance3D and (c.mesh as BoxMesh).size.is_equal_approx(Vector3(0.06, 0.06, 1.3)):
			loose += 1
	_expect(oar_ok and loose == 0, "T105: Ruder %s, freistehende Leisten %d" % [oar_txt, loose])
	# --- Shift+E nimmt auf, E steigt ein (getrennt)
	boats._unhandled_input(_key_e(false))
	_expect(pl.riding == 777 and boats.carried < 0, "T105: E steigt nicht ein (riding %d, getragen %d)" % [pl.riding, boats.carried])
	boats._unhandled_input(_key_e(true))   # im Boot mit Shift: aussteigen (nie aufnehmen)
	_expect(pl.riding < 0 and boats.carried < 0 and not boats.by_uid(777).is_empty(), "T105: Shift+E im Boot nimmt auf statt auszusteigen (riding %d, getragen %d)" % [pl.riding, boats.carried])
	pl.place_at(shore.x, shore.y)
	pl.yaw = PI * 0.5
	pl.rotation.y = pl.yaw
	boats._unhandled_input(_key_e(true))
	_expect(boats.carried == 777 and boats.by_uid(777).is_empty(), "T105: Shift+E nimmt nicht auf (getragen %d)" % boats.carried)
	_expect(pl.riding < 0, "T105: Shift+E steigt ein")
	# Shift+E ohne Boot in Reichweite: nicht verbraucht (Ernten darf greifen)
	_expect(not boats.pick_up(), "T105: Shift+E ohne Boot verbraucht")
	# --- nur ein Boot gleichzeitig: zweites Boot bleibt liegen
	boats.add(778, wp, 0.0)
	var before := msgs.size()
	boats._unhandled_input(_key_e(true))
	_expect(boats.carried == 777 and not boats.by_uid(778).is_empty() and msgs.size() > before and msgs[msgs.size() - 1] == "Du traegst schon ein Boot", "T105: zweites Boot aufgenommen / keine Meldung (getragen %d)" % boats.carried)
	boats.remove(778)
	# --- Tab-Menue: Gepaeck, Ins Wasser setzen
	var ui := GameUi.new()
	svp.add_child(ui)
	ui.boats = boats
	ui.setup(inv, b, pl, null)
	await _settle(3)
	ui.open_panel()
	await _settle(3)
	var btn := ui._inv_box.find_child("LuggageBtn_boat", true, false) as Button
	_expect(ui._inv_box.find_child("LuggageHead", true, false) != null and btn != null and btn.text == "Ins Wasser setzen", "T105: Gepaeck-Bereich/Knopf fehlt")
	# ohne Wasser in Reichweite: Meldung, Boot bleibt im Gepaeck
	var pos_save := pl.global_position
	pl.place_at(land_in.x, land_in.y)
	msgs.clear()
	if btn != null:
		btn.pressed.emit()
	_expect(boats.carried == 777 and boats.by_uid(777).is_empty() and msgs.size() == 1 and msgs[0].begins_with("Kein Wasser") and ui.panel_open, "T105: ohne Wasser (getragen %d, Meldungen %s, Panel offen %s)" % [boats.carried, str(msgs), ui.panel_open])
	# am Ufer, Blick zum Wasser: wird abgesetzt, Panel schliesst, Boot liegt im Wasser vor dem Spieler
	pl.place_at(shore.x, shore.y)
	pl.yaw = PI * 0.5
	pl.rotation.y = pl.yaw
	if btn != null:
		btn.pressed.emit()
	var nb := boats.by_uid(777)
	var placed_ok := not nb.is_empty() and boats.in_water(nb["pos"].x, nb["pos"].z) and Vector2(nb["pos"].x - shore.x, nb["pos"].z - shore.y).length() <= Boats.PLACE_AHEAD + Boats.SHORE_SPOT_R
	_expect(placed_ok and boats.carried < 0 and not ui.panel_open, "T105: Absetzen (Boot %s, getragen %d, Panel offen %s)" % [str(nb.get("pos", "-")), boats.carried, ui.panel_open])
	ui.open_panel()
	await _settle(3)
	_expect(ui._inv_box.find_child("LuggageBtn_boat", true, false) == null and ui._inv_box.find_child("LuggageEmpty", true, false) != null, "T105: Knopf nach dem Absetzen noch da")
	ui.close_panel()
	# --- Spielstand: getragenes Boot gesichert
	boats.pick_up()
	var d := Savegame.capture(w["cfg"], pl, w["tod"], inv, b, w["g"], null, null, null, null, null, boats)
	var boats2 := Boats.new()
	boats2.setup(f)
	boats2.restore(d["boats"], int(d["carried_boat"]))
	_expect(d["carried_boat"] == 777 and boats2.carried == 777 and boats2.boats.is_empty(), "T105: Spielstand (getragen %s, nach Laden %d)" % [str(d["carried_boat"]), boats2.carried])
	var old := d.duplicate(true)
	old.erase("carried_boat")
	boats2.restore(old.get("boats", []), int(old.get("carried_boat", -1)))
	_expect(boats2.carried < 0, "T105: alter Spielstand traegt kein Boot")
	print("INFO T105: %s" % oar_txt)
	boats2.free()
	svp.queue_free()
	boats.queue_free()
	pl.queue_free()


## T106: Haus (Boden + vier Waende) fuer die Deckentests: gibt {b, floor_pos} zurueck; Werkbank daneben (Decke ist ab Stufe 1 baubar).
func _house(f: HeightField, cx: float, cz: float) -> Dictionary:
	var b := _builder(f)
	b.funde[&"zimmermannsplan"] = true
	var h := f.height_at(cx, cz)
	var fl := b.place(&"floor", Vector3(cx, h, cz), 0)
	var fp: Vector3 = b.piece_by_uid(fl)["pos"]
	var wb := b.place(&"workbench", Vector3(fp.x + 6.0, f.height_at(fp.x + 6.0, fp.z), fp.z), 0)
	var y := fp.y + 0.25
	var walls := [b.place(&"wall", Vector3(fp.x, y + 1.0, fp.z + 2.0), 0), b.place(&"wall", Vector3(fp.x, y + 1.0, fp.z - 2.0), 0),
		b.place(&"wall", Vector3(fp.x + 2.0, y + 1.0, fp.z), 0), b.place(&"wall", Vector3(fp.x - 2.0, y + 1.0, fp.z), 0)]
	return {"b": b, "fp": fp, "floor": fl, "walls": walls, "wb": wb}

## T106: Decke auf der Oberkante der Waende, Waende/Boeden darauf, Variante mit Treppenloch (Treppe hinauf, Decke traegt), ohne Wand abgelehnt.
func _test_ceiling() -> void:
	var f := _field(1337)
	var sq := _flat_square(f)
	var house := _house(f, sq.x, sq.y)
	var b: Builder = house["b"]
	var fp: Vector3 = house["fp"]
	_expect(house["floor"] > 0 and house["wb"] > 0 and (house["walls"] as Array).all(func(u): return u > 0), "T106: Haus nicht gebaut (%s)" % b.message)
	var wall_top := fp.y + 0.25 + 3.0
	# --- Decke ohne Wand darunter: abgelehnt, Meldung, nichts bezahlt
	var wood0 := b.inventory.count(&"wood")
	var lone := b.place(&"ceiling", Vector3(fp.x + 12.0, f.height_at(fp.x + 12.0, fp.z) + 3.0, fp.z), 0)
	_expect(lone < 0 and b.message == "Decke braucht Waende darunter" and b.inventory.count(&"wood") == wood0, "T106: Decke ohne Wand (%d, '%s')" % [lone, b.message])
	var on_floor := b.place(&"ceiling", Vector3(fp.x, fp.y + 0.25, fp.z), 0)   # auf dem Boden (keine Wand mit passender Oberkante)
	_expect(on_floor < 0 and b.message == "Decke braucht Waende darunter", "T106: Decke auf blossem Boden (%d, '%s')" % [on_floor, b.message])
	# --- Decke auf vier Waenden
	var c := b.place(&"ceiling", Vector3(fp.x, wall_top, fp.z + 1.8), 0)
	_expect(c > 0, "T106: Decke nicht gesetzt (%s)" % b.message)
	var cp: Vector3 = b.piece_by_uid(c).get("pos", Vector3.ZERO)
	_expect(absf(cp.y - wall_top) <= 0.05 and absf(cp.x - fp.x) < 0.01 and absf(cp.z - fp.z) < 0.01 and b.is_supported(c), "T106: Decke sitzt auf (%.3f, %.3f, %.3f) statt y %.3f, Mitte (%.1f, %.1f)" % [cp.x, cp.y, cp.z, wall_top, fp.x, fp.z])
	_expect(b.support_of(b.piece_by_uid(c)).is_empty() and b.floor_clips().filter(func(r): return absf(r["top"] - (wall_top + 0.25)) < 0.01).is_empty(), "T106: Decke mit Sockel/Gelaendeausschnitt")
	# --- Wand auf der Decke setzt sich und traegt; Boden daneben rastet ein
	var uw := b.place(&"wall", Vector3(fp.x, wall_top + 1.5, fp.z + 2.0), 0)
	var uwp: Vector3 = b.piece_by_uid(uw).get("pos", Vector3.ZERO)
	_expect(uw > 0 and absf(uwp.y - (wall_top + 0.25)) <= 0.05 and b.is_supported(uw), "T106: Wand auf Decke (%s) y %.3f statt %.3f" % [b.message, uwp.y, wall_top + 0.25])
	var uf := b.place(&"floor", Vector3(fp.x, wall_top + 0.25, fp.z - 0.5), 0)
	var ufp: Vector3 = b.piece_by_uid(uf).get("pos", Vector3.ZERO)
	_expect(uf > 0 and absf(ufp.y - (wall_top + 0.25)) <= 0.05, "T106: Boden auf Decke (%s) y %.3f" % [b.message, ufp.y])
	# Statik: Wand unter der Decke weg -> Decke markiert; alle vier weg -> ungestuetzt
	var removed := 0
	for u in house["walls"]:
		if b.remove(u):
			removed += 1
	_expect(removed == 4 and not b.is_supported(c), "T106: Decke ohne Waende bleibt gestuetzt")
	# --- Variante mit Treppenloch: Treppe hinauf, Decke traegt
	var house2 := _house(f, sq.x, sq.y)
	var b2: Builder = house2["b"]
	var fp2: Vector3 = house2["fp"]
	var ch := b2.place(&"ceiling_hole", Vector3(fp2.x, wall_top, fp2.z + 1.8), 0)
	_expect(ch > 0, "T106: Decke mit Loch nicht gesetzt (%s)" % b2.message)
	var st := b2.place(&"stairs", Vector3(fp2.x, fp2.y + 0.25, fp2.z), 0)
	_expect(st > 0, "T106: Treppe nicht gesetzt (%s)" % b2.message)
	var p := _player(f, fp2.x + 1.1, fp2.z - 1.5)   # neben der Treppe (im 4-m-Raum bleibt vor der ersten Stufe kein Platz): seitlich auf Stufe 1 gehen
	p.builder = b2
	p.yaw = PI * 0.5   # Blick nach -x
	for k in 60:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var y_start := p.position.y
	var guard := 0
	while p.position.x > fp2.x + 0.1 and guard < 300:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		guard += 1
	p.yaw = PI   # Blick nach +z: die Treppe hinauf
	guard = 0
	while p.position.y < fp2.y + 0.25 + 3.2 and guard < 900:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		guard += 1
	for k in 60:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var deck_y: float = wall_top + 0.25
	_expect(absf(p.position.y - deck_y) < 0.03 and p.on_ground, "T106: Treppe -> Decke: y %.3f statt %.3f (Start %.3f, nach %d Bildern, z %.2f)" % [p.position.y, deck_y, y_start, guard, p.position.z - fp2.z])
	# die Decke traegt ausserhalb des Lochs (aus 1 m Hoehe), im Loch faellt man auf den Boden darunter
	var q := _player(f, fp2.x + 1.6, fp2.z)
	q.builder = b2
	q.position.y = deck_y + 1.0
	for k in 120:
		q.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var r := _player(f, fp2.x - 0.9, fp2.z + 0.5)   # im Loch (x -1..1, z -0,4..1,6), neben der Treppe (x -0,6..0,6)
	r.builder = b2
	r.position.y = deck_y + 1.0
	# T184: im Loch mit Treppe darunter (auch im Spalt neben der Treppe) faellt man nicht mehr frei, man sinkt hoechstens mit 1,5 m/s bis unten
	var r_vmax := 0.0
	for k in 240:
		var ry := r.position.y
		r.step(1.0 / 60.0, Vector2.ZERO, false, false)
		r_vmax = maxf(r_vmax, (ry - r.position.y) * 60.0)
	_expect(absf(q.position.y - deck_y) < 0.03 and r.position.y < fp2.y + 1.0 and r_vmax <= PlayerController.STAIR_DESCENT + 1e-3, "T106: Decke traegt %.3f (Soll %.3f), im Loch y %.3f (Boden %.3f), sinkt hoechstens %.2f m/s" % [q.position.y, deck_y, r.position.y, fp2.y + 0.25, r_vmax])
	print("INFO T106: Decke sitzt auf y %.3f (Wandoberkante %.3f), Treppe hinauf: Start y %.3f -> Decke y %.3f (Soll %.3f), nach %d Bildern (%.1f s); traegt aussen y %.3f, im Loch y %.3f" % [cp.y, wall_top, y_start, p.position.y, deck_y, guard, float(guard) / 60.0, q.position.y, r.position.y])
