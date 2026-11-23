extends SceneTree

## T103: Hochlagen-Kennzahlen (Flaeche > 55 Grad ueber 140 m, Gipfelkruemmung) und Wanderbarkeit je Seed, mit und ohne Gipfelrundung.
## Aufruf: godot --headless --path . --script res://tools/peak_stats.gd
func _initialize() -> void:
	for rnd in [0.0, 1.0]:
		for sd in [1337, 1, 7, 42, 9001]:
			var cfg := WorldConfig.new()
			cfg.world_seed = sd
			cfg.peak_round = rnd
			var f := HeightField.new()
			f.generate(cfg)
			var hs := f.highland_stats()
			var res := []
			for sec in WalkProbe.sectors(f, f.find_spawn()):
				res.append("%.0f" % sec["reach"])
			print("STATS rund %.1f seed %d: Hochlagen %d Zellen, >55 Grad %.2f %%, Gipfel %d, Kruemmung %.4f /m, max %.0f m | Sektoren %s" % [rnd, sd, hs["high_cells"], hs["over55"] * 100.0, hs["peaks"], hs["curvature"], f.slope_stats()["max_h"], ", ".join(res)])
	quit()
