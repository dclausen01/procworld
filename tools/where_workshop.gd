extends SceneTree

## Support-Werkzeug: Wo liegt die Werkstatt-Ruine (Zimmermannsplan) und der Aussichtsturm?
## Aufruf: godot --headless --path . --script res://tools/where_workshop.gd -- --seed 1337 [--size 10000]
## Gibt Peilung (Kompassrichtung) und Entfernung vom Startpunkt aus an.

func _arg(name: String, def: String) -> String:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == name and i + 1 < a.size():
			return a[i + 1]
	return def

func compass(dx: float, dz: float) -> String:
	# Bildschirm-Nord = -z. 8 Sektoren.
	var deg := rad_to_deg(atan2(dx, -dz))
	if deg < 0.0:
		deg += 360.0
	var names := ["Norden", "Nordosten", "Osten", "Suedosten", "Sueden", "Suedwesten", "Westen", "Nordwesten"]
	return "%s (%.0f Grad)" % [names[int(round(deg / 45.0)) % 8], deg]

func _initialize() -> void:
	var seed_v := int(_arg("--seed", "1337"))
	var size_m := float(_arg("--size", "10000"))
	var cfg := WorldConfig.new()
	cfg.world_seed = seed_v
	cfg.size_m = size_m
	var f := HeightField.new()
	f.generate(cfg)
	var spawn: Vector2 = f.find_spawn()
	var r := Ruins.new()
	r.generate(f, seed_v)
	print("SEED %d, Welt %.0f m, Startpunkt %.0f / %.0f, Hoehe %.1f m" % [seed_v, size_m, spawn.x, spawn.y, f.height_at(spawn.x, spawn.y)])
	for l: Dictionary in r.landmarks:
		var p: Vector3 = l["pos"]
		var d := Vector2(p.x, p.y).distance_to(spawn)
		print("LANDMARKE %s bei %.0f / %.0f (Hoehe %.1f m), %.0f m entfernt, Richtung %s" % [l["kind"], p.x, p.z, p.y, d, compass(p.x - spawn.x, p.z - spawn.y)])
	quit()
