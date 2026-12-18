extends SceneTree

## T335 (T305, nur Vulkan): Krater der Vulkaninsel. Je Seed: Gipfelrand 220..260 m, Durchmesser 120..200 m, 25..40 m tief, ebener Boden, Wand
## begehbar, kein Wasser darin. Gegenprobe: am Stand ohne Krater rot; Heimatsegmente bleiben unveraendert. Kopflos.

var fails := 0

func check(name: String, ok: bool, info: String = "") -> void:
	print("CHECK %s %s %s" % [name, "OK  " if ok else "FAIL", info])
	if not ok:
		fails += 1

func make(seed_v: int, isle: StringName, preset: StringName) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.world_seed = seed_v
	cfg.apply_preset(preset)
	cfg.island_type = isle
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg)
	f.make_lakes([])
	return f

func _initialize() -> void:
	for preset: StringName in [&"archipel_gross", &"klein"]:
		for seed_v in ([1337, 7, 42, 99] if preset == &"archipel_gross" else [1337, 7]):
			var f := make(seed_v, &"vulkan", preset)
			var c = f.get("crater")
			if c == null or not f.call("has_crater"):
				check("%s Seed %d: Krater vorhanden" % [preset, seed_v], false, "kein Krater")
				f.free()
				continue
			var floor_h: float = f.height_at(c.x, c.y)
			var rim_lo := INF
			var rim_hi := -INF
			var diam := 0.0
			var slope := 0.0
			var flat := 0.0
			var wet := 0
			for a in 36:
				var d := Vector2.from_angle(TAU * a / 36.0)
				var best := -INF
				var best_r := 0.0
				var prev := floor_h
				for k in range(1, 61):
					var r := k * 2.0
					var q: Vector2 = c + d * r
					var h: float = f.height_at(q.x, q.y)
					if r <= 26.0:
						flat = maxf(flat, absf(h - floor_h))
					if r <= 76.0:
						slope = maxf(slope, rad_to_deg(atan((h - prev) / 2.0)))
					if r <= 60.0 and f.water_surface_at(q.x, q.y) > h + 0.2:
						wet += 1
					prev = h
					if h > best + 0.05:
						best = h
						best_r = r
					if r >= 100.0:
						break
				rim_lo = minf(rim_lo, best)
				rim_hi = maxf(rim_hi, best)
				diam += best_r * 2.0 / 36.0
			check("%s Seed %d: Rand 220..260 m, Durchmesser 120..200 m, Tiefe 25..40 m" % [preset, seed_v],
					rim_lo >= 220.0 and rim_hi <= 260.0 and diam >= 120.0 and diam <= 200.0 and rim_lo - floor_h >= 25.0 and rim_hi - floor_h <= 40.0,
					"Rand %.1f..%.1f m, Ø %.0f m, Tiefe %.1f..%.1f m" % [rim_lo, rim_hi, diam, rim_lo - floor_h, rim_hi - floor_h])
			check("%s Seed %d: Boden eben (< 1 m), Wand <= 40 Grad, trocken" % [preset, seed_v], flat < 1.0 and slope <= 40.0 and wet == 0, "Boden %.2f m, Wand %.1f Grad, %d nasse Proben" % [flat, slope, wet])
			f.free()
	# Heimat unveraendert und am Kraterfuss stetig
	var h := make(1337, &"heimat", &"archipel_gross")
	check("Heimatsegment: kein Krater", h.get("crater") == null or not h.call("has_crater"), "")
	var v := make(1337, &"vulkan", &"archipel_gross")
	if v.get("crater") != null and v.call("has_crater"):
		var c: Vector2 = v.get("crater")
		var far := 0.0
		var step := 0.0
		for a in 24:
			var d := Vector2.from_angle(TAU * a / 24.0)
			var prev := INF
			for k in range(20, 150):
				var q: Vector2 = c + d * (k * 4.0)
				var hv: float = v.height_at(q.x, q.y)
				if k * 4.0 >= 520.0:
					far = maxf(far, absf(hv - h.height_at(q.x, q.y)))
				if prev != INF:
					step = maxf(step, absf(hv - prev) - absf(h.height_at(q.x, q.y) - h.height_at(q.x - d.x * 4.0, q.y - d.y * 4.0)))
				prev = hv
		check("jenseits 520 m identisch zum Gelaende ohne Krater, keine zusaetzliche Stufe am Kegelfuss (> 2,5 m je 4 m)", far < 0.01 and step < 2.5, "Abweichung %.3f m, Stufe +%.2f m" % [far, step])
	h.free()
	v.free()
	print("CRATER-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
