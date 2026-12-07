extends SceneTree

## T352/T353: Bildzeit am Kochplatz (unter xvfb, Aufruf ueber tools/cooking_time_check.sh). Welt Seed 1337 "klein", Nacht 23 Uhr, ebener Platz,
## Kamera 6 m davor. Im neuen Stand brennen dort ein Lagerfeuer und ein Kamin, ein Topf steht am Feuer und es wird gekocht (Fortschrittsbalken);
## im Referenzstand (vor T352) steht nur der Kamin (Lagerfeuer/Topf gibt es dort nicht). Ausgabe: Median ueber 60 Bilder nach 20 Bildern Anlauf.
var w: Node

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		quit(1)
		return
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 23.0
	w.creatures.set_process(false)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.player.set_physics_process(false)
	var b: Builder = w.builder
	var inv: Inventory = w.inventory
	inv.base_cap = -1
	b.funde[&"zimmermannsplan"] = true
	var sp := flat_site(w.terrain.find_spawn())
	var at := Vector3(sp.x, w.terrain.height_at(sp.x, sp.y), sp.y)
	inv.add(&"stone", 6)
	var fp := b.place(&"fireplace", at + Vector3(-2.0, 0, 0), 0)
	var extra := []
	if not Recipes.find(&"campfire").is_empty():
		inv.items[&"wood"] = 3
		inv.items[&"gunpowder"] = 1
		extra.append(b.place(&"campfire", at + Vector3(2.0, 0, 0), 0))
		inv.items[&"pot"] = 1
		extra.append(b.place(&"pot", at + Vector3(2.0, 0, 1.2), 0))
		w.player.place_at(at.x + 2.0, at.z + 2.2)
		w.player.yaw = 0.0
		for i in 3:
			await process_frame
		for m in [&"water", &"mushroom", &"honey"]:
			inv.items[m] = 1
		var c = w.get("cooking")
		if c != null:
			print("INFO Spieler %s, Feuer %s, Lagerfeuer %s" % [w.player.global_position, c.fire_near(w.player.global_position), b.piece_by_uid(extra[0]).get("pos")])
			print("INFO kochen: %s" % c.start(WaterSkin.recipe(&"stew")["cost"]))
			if not c.active.is_empty():
				c.active["left"] = 1e6   # Balken bleibt fuer die ganze Messung sichtbar (Kochen laeuft weiter)
	else:
		w.player.place_at(at.x, at.z + 4.0)
	print("INFO Kamin %d, neu %s" % [fp, extra])
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = at + Vector3(0, 2.5, 6.0)
	cam.look_at(at + Vector3(0, 0.5, 0), Vector3.UP)
	cam.make_current()
	for i in 20:
		await RenderingServer.frame_post_draw
	var ts: Array[float] = []
	var t0 := Time.get_ticks_usec()
	for i in 60:
		await RenderingServer.frame_post_draw
		var t1 := Time.get_ticks_usec()
		ts.append((t1 - t0) / 1000.0)
		t0 = t1
	ts.sort()
	print("METRIC zeit Kochplatz Median %.1f ms" % ts[30])
	quit(0)

## Ebener Platz (12 x 12 m, +-0,4 m) nahe `from`, wie in campfire_check/pot_check.
func flat_site(from: Vector2) -> Vector2:
	var f: HeightField = w.terrain
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var h: float = f.height_at(p.x, p.y)
			var ok: bool = h > f.water_level + 1.5
			for gx in [-6.0, 0.0, 6.0]:
				for gz in [-6.0, 0.0, 6.0]:
					if absf(f.height_at(p.x + gx, p.y + gz) - h) > 0.4:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
		r += 6.0
	return from
