extends SceneTree

## Kopflose Selbsttests: godot --headless --path . --script res://tests/run_tests.gd
## Exit-Code 0 = grün, 1 = rot. Kein Addon, keine Abhängigkeiten.

var failures: Array[String] = []

func _initialize() -> void:
	_test_determinism()
	_test_sea_fraction()
	_test_max_height()
	_test_height_at_matches_grid()
	_test_lakes_count()
	_test_lakes_not_above_land()
	_test_lakes_deterministic()
	_test_player_drop()
	_test_player_walk()
	_test_player_water_slows()
	_test_player_jump()
	_test_player_slope_limit()
	_test_player_swims()
	_test_time_of_day()
	_test_vegetation()
	if failures.is_empty():
		print("TESTS OK")
		quit(0)
	else:
		for f in failures:
			printerr("FAIL: ", f)
		quit(1)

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
	_expect(absf(top - want) < 1.0, "Maximalhoehe %.1f statt %.1f" % [top, want])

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
			if h < f.water_level + 2.0:
				continue
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var s := (f.heights[(j + int(d.y) * 2) * n + i + int(d.x) * 2] - h) / (2.0 * f.cell)
				if s > 1.5 and s < 4.0 and s > best_s:
					best_s = s
					best = Vector2((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell)
					dir = d
	_expect(best_s > PlayerController.MAX_SLOPE, "keine Steilwand gefunden (%.2f)" % best_s)
	var p := _player(f, best.x, best.y)
	var h_start := p.position.y
	# Blick in Wandrichtung: wish = Basis(UP, yaw) * (0,0,-1)
	p.yaw = atan2(-dir.x, dir.y)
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
	sun.free()
	tod.free()

func _vegetation(seed_value: int) -> Vegetation:
	var v := Vegetation.new()
	v.build(_field(seed_value))
	return v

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
	_expect(a.trees.multimesh.instance_count == a.tree_xf.size(), "MultiMesh-Zahl != Baumzahl")
	var c := Vegetation.new()
	var cfg := WorldConfig.new()
	cfg.world_seed = 4242
	c.build(_field_from(cfg))
	_expect(c.tree_xf != a.tree_xf, "anderer Seed, gleiche Baeume")
	print("INFO Baeume ", a.tree_xf.size(), " Gras ", a.grass_xf.size())
