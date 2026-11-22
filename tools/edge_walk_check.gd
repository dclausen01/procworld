extends SceneTree

## T98: Render 77_world_edge_walk: Blick vom Rand aus nach aussen (Kuestenstreifen statt Schnittkante). Aufruf ueber tools/edge_walk_check.sh.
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
	var f: HeightField = w.terrain
	var half := f.config.size_m * 0.5
	var names := ["ost", "nord", "west"]
	var spots := [Vector2(half - 60.0, 120.0), Vector2(-100.0, -half + 60.0), Vector2(-half + 60.0, -200.0)]
	var dirs := [Vector2(1, 0), Vector2(0, -1), Vector2(-1, 0)]
	for k in 3:
		var s: Vector2 = spots[k]
		w.player.place_at(s.x, s.y)
		w.player.yaw = atan2(-dirs[k].x, -dirs[k].y)
		w.player.rotation.y = w.player.yaw
		await frames(6)
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("res://renders/77_world_edge_walk_%s.png" % names[k])
		print("INFO T98 render ", names[k], " h ", f.height_at(s.x, s.y))
	quit()
