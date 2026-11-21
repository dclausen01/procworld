extends SceneTree

## T77: Gelaende vorher (ridge_soft 1,0) und nachher (Standard) aus derselben Pose. Schreibt renders/59_terrain_before.png und 59_terrain_after.png.
## Aufruf ueber tools/terrain_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	var stats := {}
	for tag in ["before", "after"]:
		var w = load("res://scenes/world.tscn").instantiate()
		var cfg := WorldConfig.new()
		cfg.ridge_soft = 1.0 if tag == "before" else 0.30
		w.config = cfg
		var args := OS.get_cmdline_user_args()
		root.add_child(w)
		for i in 3:
			await process_frame
		w.player.set_physics_process(false)
		w.set_process(false)
		w.time_of_day.hours_per_second = 0.0
		w.time_of_day.hour = 11.0
		w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
		w._set_water("time_override", 0.0)
		w._hud_layer.visible = false
		w.wildlife.visible = false
		w.creatures.visible = false
		var f: HeightField = w.terrain
		var cam: Camera3D = w.player.camera
		# feste Pose: bei (-150, ?, 150), 70 m ueber dem Gelaende dort, Blick nach Nordosten auf die Berge
		var px := -150.0
		var pz := 150.0
		w.player.place_at(px, pz)
		cam.global_position = Vector3(px, f.height_at(px, pz) + 70.0, pz)
		cam.look_at(Vector3(150.0, 120.0, -150.0))
		await frames(5)
		root.get_viewport().get_texture().get_image().save_png("res://renders/59_terrain_%s.png" % tag)
		stats[tag] = f.slope_stats()
		w.queue_free()
		await frames(3)
	var drop: float = 1.0 - float(stats["after"]["over45"]) / float(stats["before"]["over45"])
	print("INFO T77 Seed 1337: > 45 Grad %.1f %% -> %.1f %% (-%.0f %%), > 60 Grad %.1f %% -> %.1f %%" % [stats["before"]["over45"] * 100.0, stats["after"]["over45"] * 100.0, drop * 100.0, stats["before"]["over60"] * 100.0, stats["after"]["over60"] * 100.0])
	check("T77 Anteil > 45 Grad um mindestens 35 % gesunken", drop >= 0.35, "%.0f %%" % (drop * 100.0))
	check("T77 echte Waende bleiben, Gipfel > 200 m", stats["after"]["over60"] > 0.02 and stats["after"]["max_h"] > 200.0, "%.1f %% > 60 Grad, %.0f m" % [stats["after"]["over60"] * 100.0, stats["after"]["max_h"]])
	quit(1 if fails > 0 else 0)
