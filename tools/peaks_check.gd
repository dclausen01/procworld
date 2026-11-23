extends SceneTree

## T103: Render 80_peaks_before / 80_peaks_after: Hochlagen mit spitzen (peak_round 0) und gerundeten Gipfeln (Standard), gleiche Kamera, zwei Ansichten
## (hoechster Punkt von der Seite; Gipfelgruppe aus der Ferne). Aufruf ueber tools/peaks_check.sh.
func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shoot(rnd: float, tag: String) -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	w.config = WorldConfig.new()
	w.config.peak_round = rnd
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 10.0
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.flowers.visible = false
	var f: HeightField = w.terrain
	# Blick auf die hoechste Stelle (mit Rundung weicht die Lage ab: immer die Spitze des jeweiligen Geländes), 260 m Abstand, 90 m ueber der Spitze
	var pk := f.peak
	var cam: Camera3D = w.player.camera
	var from := Vector3(pk.x - 260.0, pk.y + 40.0, pk.z + 40.0)
	w.player.place_at(from.x, from.z)
	cam.global_position = from
	cam.look_at(pk + Vector3(0, -20.0, 0))
	await frames(6)
	root.get_viewport().get_texture().get_image().save_png("res://renders/80_peaks_%s.png" % tag)
	var hs := f.highland_stats()
	print("INFO T103 render ", tag, ": Spitze ", pk, " Hochlagen ", hs["high_cells"], " Zellen, >55 Grad ", hs["over55"], ", Kruemmung ", hs["curvature"])
	w.queue_free()
	await process_frame

func _initialize() -> void:
	await shoot(0.0, "before")
	await shoot(1.0, "after")
	quit()
