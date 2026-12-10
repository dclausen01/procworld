extends SceneTree

## T380 Stufe 1: Flussverlaeufe (Rivers.derive) fuer die Seeds 1337, 514372588, 42, kleine Welt und grosse (Ausschnitts-Seen).
## Geprueft wird am Gelaende, nicht an den Angaben der Ableitung: Anfang am See, Ende wirklich in Wasser, Spiegel faellt, <= 1,5 km, deterministisch.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	for preset: StringName in [&"klein", &"archipel_gross"]:
		for seed_v: int in [1337, 514372588, 42]:
			var cfg := WorldConfig.new()
			cfg.apply_preset(preset)
			cfg.world_seed = seed_v
			var f := HeightField.new()
			f.data_only = true
			f.generate(cfg)
			f.make_lakes([])
			var t0 := Time.get_ticks_msec()
			var rivers := Rivers.derive(f)
			var ms := Time.get_ticks_msec() - t0
			var ends := {}
			var bad_end := 0
			var bad_start := 0
			var rise := 0.0
			var longest := 0.0
			var cut := 0.0
			var n := cfg.resolution
			for r: Dictionary in rivers:
				ends[r["end"]] = int(ends.get(r["end"], 0)) + 1
				var pts: PackedVector2Array = r["points"]
				var lv: PackedFloat32Array = r["levels"]
				var a := pts[0]
				var z := pts[pts.size() - 1]
				if f.lake_map.id_at(roundi(a.x / f.cell + n * 0.5), roundi(a.y / f.cell + n * 0.5)) != int(r["lake"]):
					bad_start += 1
				var wet := f.height_at(z.x, z.y) <= f.water_level + 0.05 or f.lake_map.id_at(roundi(z.x / f.cell + n * 0.5), roundi(z.y / f.cell + n * 0.5)) >= 0
				if r["end"] == &"river":
					wet = rivers.any(func(o): return o != r and (o["points"] as PackedVector2Array).has(z))
				if not wet:
					bad_end += 1
				var length := 0.0
				for k in range(1, pts.size()):
					length += pts[k].distance_to(pts[k - 1])
					rise = maxf(rise, lv[k] - lv[k - 1])
				longest = maxf(longest, length)
				cut = maxf(cut, float(r["cut"]))
			var tag := "%s %d" % [preset, seed_v]
			print("METRIC %s: %d Seen, %d Fluesse %s, laengster %.0f m, tiefster Einschnitt %.1f m, %d ms" % [tag, f.lake_map.lakes.size(), rivers.size(), str(ends), longest, cut, ms])
			check("%s: mit Seen mindestens ein Fluss" % tag, f.lake_map.lakes.is_empty() or rivers.size() >= 1)
			check("%s: jeder Fluss beginnt am See und endet in Wasser" % tag, bad_start == 0 and bad_end == 0, "ohne Quelle %d, ohne Muendung %d" % [bad_start, bad_end])
			check("%s: Spiegel faellt monoton, hoechstens 1500 m" % tag, rise <= 0.0001 and longest <= 1500.1, "Anstieg %.3f m, %.0f m" % [rise, longest])
			check("%s: zweimal gerechnet gleich" % tag, str(Rivers.derive(f)) == str(rivers))
			check("%s: Rechenzeit <= 200 ms" % tag, ms <= 200, "%d ms" % ms)
			f.free()
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
