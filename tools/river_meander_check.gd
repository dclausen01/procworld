extends SceneTree

## T417 Teil A + B (kopflos, kein Rendern): gebaute Fluesse (Rivers.build) fuer die Seeds 1337, 514372588, 42 in der kleinen und der grossen Archipelwelt.
## A: krumm (Richtungswechsel je 200 m, gemessen an der Mittellinie mit Totzone), streng bergab (Spiegel faellt nie um mehr als 0,05 m), Muendung im Wasser,
##    Mindestabstand zweier Arme >= 3 m (Stichprobe), seitliche Abweichung von der Sehne in Metern.
## B: Seen mit Abfluss (gebauter Fluss ODER Wasserfall) gegen den Bestand 2964 (Zahlen fest eingetragen, am Stand origin/master gemessen), nie mehr als 2 Fluesse
##    je See, jeder Fluss <= 1,5 km.
## Teil C (Quellen) ist hier noch nicht geprueft.
var fails := 0

## Bestand (origin/master vor T417, derselbe Aufbau): Seen mit Abfluss = Fluss oder Wasserfall, je [preset, seed]
const BASE := {"klein_1337": 10, "klein_514372588": 10, "klein_42": 11, "archipel_gross_1337": 4, "archipel_gross_514372588": 6, "archipel_gross_42": 3}
const BASE_FLOOR := 0.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

## Richtungswechsel der Mittellinie: Vorzeichenwechsel der Kruemmung (Kreuzprodukt ueber +-6 Punkte = +-9 m) mit Totzone sin > 0,12
static func flips(pts: PackedVector2Array) -> int:
	var cnt := 0
	var last := 0.0
	var w := 6
	for k in range(w, pts.size() - w):
		var a := pts[k] - pts[k - w]
		var b := pts[k + w] - pts[k]
		var s := a.normalized().cross(b.normalized())
		if absf(s) > 0.12:
			if last != 0.0 and s * last < 0.0:
				cnt += 1
			last = s
	return cnt

static func chord_dev(pts: PackedVector2Array) -> float:
	var a := pts[0]
	var b := pts[pts.size() - 1]
	var d := (b - a).normalized()
	var m := 0.0
	for p in pts:
		m = maxf(m, absf((p - a).cross(d)))
	return m

func _initialize() -> void:
	var tot := 0
	var tot_base := 0
	var min_fl := 1e9
	var non_down := 0
	var bad_mouth := 0
	var too_long := 0
	var over2 := 0
	var close := 0
	var close_n := 0
	var flip_rate := []
	var devs := []
	var skipped := 0
	for preset: StringName in [&"klein", &"archipel_gross"]:
		for seed_v: int in [1337, 514372588, 42]:
			var cfg := WorldConfig.new()
			cfg.apply_preset(preset)
			cfg.world_seed = seed_v
			var f := HeightField.new()
			f.data_only = true
			f.generate(cfg)
			f.make_lakes([])
			var net := Rivers.build(f, [])
			var lakes := {}
			var per := {}
			var list: Array = net.list if net != null else []
			for r: Dictionary in list:
				var pts: PackedVector2Array = r["points"]
				var lv: PackedFloat32Array = r["levels"]
				if int(r["lake"]) >= 0:
					lakes[r["lake"]] = true
					per[r["lake"]] = int(per.get(r["lake"], 0)) + 1
				if float(r["length"]) > 1500.0:
					too_long += 1
				for k in range(1, lv.size()):
					if lv[k] > lv[k - 1] + 0.05:
						non_down += 1
				var z := pts[pts.size() - 1]
				var wet := f.water_surface_at(z.x, z.y) >= lv[lv.size() - 1] - 0.05 or f.height_at(z.x, z.y) <= f.water_level + 0.05 or net.water_at(z.x, z.y) > -INF
				if not wet:
					bad_mouth += 1
				if float(r["length"]) >= 80.0 and int(r["lake"]) >= 0:
					flip_rate.append(float(flips(pts)) * 200.0 / float(r["length"]))
					devs.append(chord_dev(pts))
			for k in per:
				if per[k] > 2:
					over2 += 1
			# Mindestabstand zweier Arme: Stichprobe 20 Stellen je Welt (Punkt gegen alle Punkte anderer Fluesse bzw. >= 30 m entfernter Punkte desselben)
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_v
			for t in 20:
				if list.is_empty():
					break
				var ri := rng.randi() % list.size()
				var pa: PackedVector2Array = list[ri]["points"]
				var ka := rng.randi() % pa.size()
				var dmin := 1e9
				for rj in list.size():
					var pb: PackedVector2Array = list[rj]["points"]
					for kb in pb.size():
						if rj == ri and absi(kb - ka) * Rivers.STEP < 30.0:
							continue
						if rj != ri and kb > pb.size() - 12:
							continue   # Muendungen (Zufluss in Fluss, Fluss in See): die letzten 18 m laufen absichtlich zusammen
						if ka > pa.size() - 12:
							continue
						dmin = minf(dmin, pa[ka].distance_to(pb[kb]))
				if dmin < 1e8:
					close_n += 1
					if dmin < 3.0:
						close += 1
						print("INFO nah: %s Fluss %d (%s, Laenge %.0f) Punkt %d von %d, %.2f m" % [str(preset) + str(seed_v), ri, str(list[ri]["end"]), float(list[ri]["length"]), ka, pa.size(), dmin])
			var fl := {}
			for fa in f.lake_map.falls:
				fl[fa["lake"]] = true
			for fa in f.lake_map.cascades:
				fl[fa["lake"]] = true
			var uni := lakes.duplicate()
			for k in fl:
				uni[k] = true
			var key := "%s_%d" % [preset, seed_v]
			tot += uni.size()
			tot_base += int(BASE[key])
			print("INFO %s: Seen %d, Abfluss %d (Fluss %d, Fall %d), Bestand %d" % [key, f.lake_map.lakes.size(), uni.size(), lakes.size(), fl.size(), BASE[key]])
	flip_rate.sort()
	var med_flip: float = flip_rate[flip_rate.size() / 2] if not flip_rate.is_empty() else 0.0
	var min_flip: float = flip_rate[0] if not flip_rate.is_empty() else 0.0
	devs.sort()
	var med_dev: float = devs[devs.size() / 2] if not devs.is_empty() else 0.0
	check("A: krumm - Richtungswechsel je 200 m (Fluesse >= 80 m, %d Stueck): Median %.1f, kleinster %.1f (>= 2)" % [flip_rate.size(), med_flip, min_flip], flip_rate.size() >= 8 and min_flip >= 2.0, "")
	check("A: seitliche Abweichung von der Sehne im Median %.1f m (>= 1,5 m)" % med_dev, med_dev >= 1.5, "")
	check("A: streng bergab - Spiegelspruenge nach oben > 0,05 m: %d" % non_down, non_down == 0, "")
	check("A: Muendung in Wasser (Fluss, See oder Meer): %d ohne" % bad_mouth, bad_mouth == 0, "")
	check("A: Mindestabstand zweier Arme >= 3 m: %d zu nah von %d Stichproben" % [close, close_n], close_n >= 20 and close == 0, "")
	check("B: Seen mit Abfluss (Fluss, Wasserfall oder Kaskade) %d gegen Bestand %d = %.2fx (>= 1,6x)" % [tot, tot_base, float(tot) / float(tot_base)], float(tot) >= 1.6 * float(tot_base), "")
	check("B: nie mehr als 2 Fluesse je See (%d Seen mit mehr) und kein Fluss laenger als 1,5 km (%d)" % [over2, too_long], over2 == 0 and too_long == 0, "")
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
