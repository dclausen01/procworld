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
