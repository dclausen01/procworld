extends SceneTree

## T99: Render 78_lake_edge: Seeufer vom Land und aus dem Wasser, an dem See, dessen alte Quads am weitesten ueber das Gelaende ragten. Aufruf ueber tools/lake_edge_check.sh.
func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._hud_layer.visible = false
	w.wildlife.visible = false
	var f: HeightField = w.terrain
	var lm := f.lake_map
	var n := f.config.resolution
	var best := -1
	var best_over := -1.0
	var best_pt := Vector3.ZERO
	for id in lm.lakes.size():
		if lm.lakes[id]["area"] < 1500.0:
			continue
		var level: float = lm.lakes[id]["level"]
		for c: int in lm.lakes[id]["cells"]:
			var x := ((c % n) - n * 0.5) * f.cell
			var z := ((c / n) - n * 0.5) * f.cell
			var over := level - f.height_at(x + f.cell * 0.5, z + f.cell * 0.5)
			if over > best_over:
				best_over = over
				best = id
				best_pt = Vector3(x, level, z)
	print("INFO T99 render: See ", best, " alte Quad-Ueberhoehe ", best_over, " bei ", best_pt)
	var cx := best_pt.x
	var cz := best_pt.z
	# Landseite: 30 m weg vom Seemittelpunkt-Gegenrichtung; Wasserseite: aus dem See Richtung Ufer
	var lc := Vector2.ZERO
	for c: int in lm.lakes[best]["cells"]:
		lc += Vector2(((c % n) - n * 0.5) * f.cell, ((c / n) - n * 0.5) * f.cell)
	lc /= float(lm.lakes[best]["cells"].size())
	var out := (Vector2(cx, cz) - lc).normalized()
	var shots := {"land": [Vector2(cx, cz) + out * 25.0, -out], "water": [Vector2(cx, cz) - out * 25.0, out]}
	for k in shots:
		var p: Vector2 = shots[k][0]
		var d: Vector2 = shots[k][1]
		w.player.place_at(p.x, p.y)
		w.player.yaw = atan2(-d.x, -d.y)
		w.player.rotation.y = w.player.yaw
		w.player.position.y = maxf(f.height_at(p.x, p.y), best_pt.y) + (0.0 if k == "land" else 0.4)
		await frames(6)
		root.get_viewport().get_texture().get_image().save_png("res://renders/78_lake_edge_%s.png" % k)
	quit()
