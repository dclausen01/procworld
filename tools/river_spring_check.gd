extends SceneTree

## T417 Teil C (kopflos): Quellen. Gemessen am fertigen Gelaende (HeightField.height_at/ice_at mit Rinnen), nicht an den Angaben der Ableitung.
## Quelle ab 150 m, Dichte hoechstens 1 je 4 km2 Flaeche ueber 150 m (mindestens 1), Absturz 3-8 m, Bach 1,5-2,5 m breit, muendet in Wasser oder
## endet im Tuempel (Radius 2-3 m, <= 400 m), Wintereis >= 90 % der Wasserflaeche, Tiefe >= 0,15 m, alte Welten (rivers = 0) ohne Quellen.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func make(preset: StringName, seed_v: int, rivers: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = seed_v
	cfg.set("rivers", rivers)
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg)
	f.make_lakes([])
	return f

func _initialize() -> void:
	var n_spr := 0
	var worlds := 0
	var high_bad := 0
	var drop_bad := 0
	var dens_bad := 0
	var width_bad := 0
	var no_water_end := 0
	var pond_far := 0
	var pond_r_bad := 0
	var depth_bad := 0
	var ice_n := 0
	var ice_in := 0
	var thaw_in := 0
	var old_springs := 0
	var widths := []
	var mind := 1e9
	for preset: StringName in [&"klein", &"archipel"]:
		for seed_v: int in [1337, 514372588, 42]:
			var f := make(preset, seed_v, 1)
			worlds += 1
			var sp := f.lake_map.falls.filter(func(x): return x.has("spring"))
			var area := 0.0
			var n := f.config.resolution
			for k in n * n:
				if f.heights[k] >= LakeMap.SPRING_MIN_H:
					area += f.cell * f.cell
			if sp.size() > maxi(1, int(area / 1e6 / LakeMap.SPRING_KM2)):
				dens_bad += 1
			var old := make(preset, seed_v, 0)
			old_springs += old.lake_map.falls.filter(func(x): return x.has("spring")).size()
			for s: Dictionary in sp:
				n_spr += 1
				var edge: Vector2 = s["edge"]
				var foot: Vector2 = s["foot"]
				var top := f.base_height_at(edge.x, edge.y)
				if f.base_height_at(foot.x, foot.y) < LakeMap.SPRING_MIN_H - 20.0 or float(s["top"]) < LakeMap.SPRING_MIN_H:
					high_bad += 1
				var dh := float(s["top"]) - f.base_height_at(foot.x, foot.y)
				mind = minf(mind, dh)
				if dh < 3.0 or dh > 8.0:
					drop_bad += 1
				# Tuempel am Fuss
				var pr := 0.0
				for a in 36:
					var dir := Vector2.from_angle(a * TAU / 36.0)
					var r := 0.0
					while r < 6.0 and f.rivers.pool_at(foot.x + dir.x * r, foot.y + dir.y * r) > -INF:
						r += 0.1
					pr += r
				pr /= 36.0
				if pr < 2.0 or pr > 3.0:
					pond_r_bad += 1
				# Bach: Fluss mit Anfang am Fuss
				var found := false
				for r: Dictionary in f.rivers.list:
					var pts: PackedVector2Array = r["points"]
					if int(r["lake"]) >= 0 or pts[0].distance_to(foot) > 3.0:
						continue
					found = true
					var lv: PackedFloat32Array = r["levels"]
					var z := pts[pts.size() - 1]
					if f.water_surface_at(z.x, z.y) < lv[lv.size() - 1] - 0.05 and f.rivers.water_at(z.x, z.y) <= -INF:
						no_water_end += 1
					print("INFO Bach %s: Laenge %.0f m, Ende %s" % [str(foot), float(r["length"]), str(r["end"])])
					# Breite quer zur Mitte und Tiefe an der Mittellinie in der Mitte des Bachs
					for q in range(8, pts.size() - 4, 4):   # Becken (Radius 2,4 m) und Muendung ausgenommen
						var tang := (pts[q + 1] - pts[q - 1]).normalized()
						var side := Vector2(-tang.y, tang.x)
						var wmin := 0.0
						var wmax := 0.0
						var step := 0.05
						while wmax < 4.0 and f.rivers.water_at(pts[q].x + side.x * wmax, pts[q].y + side.y * wmax) > -INF:
							wmax += step
						while wmin < 4.0 and f.rivers.water_at(pts[q].x - side.x * wmin, pts[q].y - side.y * wmin) > -INF:
							wmin += step
						var shared := false   # Zusammenfluss mit einem anderen Fluss: dort ist das Wasser breiter, kein Bachquerschnitt
						for r2: Dictionary in f.rivers.list:
							if r2 == r:
								continue
							for p2: Vector2 in r2["points"]:
								if p2.distance_to(pts[q]) < 8.0:
									shared = true
						if not shared:
							widths.append(wmin + wmax)
						if f.rivers.water_at(pts[q].x, pts[q].y) - f.height_at(pts[q].x, pts[q].y) < 0.15:
							depth_bad += 1
				if not found:
					# kein Bach: der Tuempel ist das Ende (0 m <= 400 m), Tiefe in der Mitte
					if f.rivers.pool_at(foot.x, foot.y) - f.height_at(foot.x, foot.y) < 0.15:
						depth_bad += 1
				# Eis: Rasterprobe ueber Bach und Tuempel; Wasserflaeche = rivers.water_at > -INF
				var box0 := foot - Vector2.ONE * 60.0
				var wet := 0
				var iced := 0
				var iced_thaw := 0
				f.lakes_frozen = true
				var x := box0.x
				while x < box0.x + 120.0:
					var z := box0.y
					while z < box0.y + 120.0:
						if f.rivers.water_at(x, z) > -INF and f.lake_id_at(x, z) < 0:
							wet += 1
							if f.ice_at(x, z) > -INF:
								iced += 1
						z += 0.5
					x += 0.5
				f.lakes_frozen = false
				x = box0.x
				while x < box0.x + 120.0:
					var z := box0.y
					while z < box0.y + 120.0:
						if f.rivers.water_at(x, z) > -INF and f.ice_at(x, z) > -INF:
							iced_thaw += 1
						z += 0.5
					x += 0.5
				ice_n += wet
				ice_in += iced
				thaw_in += iced_thaw
	widths.sort()
	var wlo: float = widths[0] if not widths.is_empty() else 0.0
	var whi: float = widths[widths.size() - 1] if not widths.is_empty() else 0.0
	check("C: Quellen in %d neuen Welten: %d (>= 1 je Welt)" % [worlds, n_spr], n_spr >= worlds, "")
	check("C: alle Quellen ab 150 m (%d darunter) und Dichte <= 1 je 4 km2 Flaeche ueber 150 m (%d Welten darueber)" % [high_bad, dens_bad], high_bad == 0 and dens_bad == 0, "")
	check("C: Absturz 3-8 m am Gelaende gemessen (%d ausserhalb, kleinster %.1f m)" % [drop_bad, mind], drop_bad == 0, "")
	check("C: Tuempel am Fuss Radius 2-3 m (%d ausserhalb)" % pond_r_bad, pond_r_bad == 0, "")
	check("C: Bach %d Querschnitte, Breite %.2f-%.2f m (1,5-2,5), Muendung ohne Wasser: %d" % [widths.size(), wlo, whi, no_water_end], widths.size() >= 6 and wlo >= 1.5 and whi <= 2.5 and no_water_end == 0, "")
	check("C: Wassertiefe in Bach und Tuempel >= 0,15 m (%d zu flach)" % depth_bad, depth_bad == 0, "")
	check("C: Winter: Eis auf %d von %d Wasserproben = %.1f %% (>= 90), ohne Winter %d" % [ice_in, ice_n, 100.0 * ice_in / maxf(ice_n, 1.0), thaw_in], ice_n > 0 and ice_in >= 0.9 * ice_n and thaw_in == 0, "")
	check("C: alte Welten (rivers = 0): %d Quellen" % old_springs, old_springs == 0, "")
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
