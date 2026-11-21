extends SceneTree

## T77: Steigungskennzahlen und Wanderbarkeit des Gelaendes je Seed (kopflos), vor (ridge_soft 1,0) und nach (Standard).
## Aufruf: godot --headless --path . --script res://tools/terrain_stats.gd
func _initialize() -> void:
	for soft in [1.0, 0.30]:
		for sd in [1337, 1, 7, 42, 9001]:
			var cfg := WorldConfig.new()
			cfg.world_seed = sd
			cfg.ridge_soft = soft
			var f := HeightField.new()
			f.generate(cfg)
			var st := f.slope_stats()
			var sp := f.find_spawn()
			var res := []
			for sec in WalkProbe.sectors(f, sp):
				res.append("%.0f/%.0f m" % [sec["reach"], sec["land"]])
			print("STATS soft %.2f seed %d: >45 Grad %.2f %%, >60 Grad %.2f %%, max %.1f m | Sektoren erreichbar/Land: %s" % [soft, sd, st["over45"] * 100.0, st["over60"] * 100.0, st["max_h"], ", ".join(res)])
	quit()
