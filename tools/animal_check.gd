extends SceneTree

## T86: Flucht eines Rehs in drei Aufnahmen kurz hintereinander (je 0,35 s Spielzeit), Bewegung sichtbar. Schreibt renders/67_animal_run_1..3.png und 67_animal_run.png (Streifen).
## Aufruf ueber tools/animal_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.15:
				n += 1
	return n * 4

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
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
	w.creatures.visible = false
	w.wildlife.set_process(false)
	var f: HeightField = w.terrain
	var sp: Vector2 = f.find_spawn()
	# naechstes Reh zum Spawn
	var best := -1
	var best_d := 1e18
	for i in w.wildlife.animals.size():
		var a: Dictionary = w.wildlife.animals[i]
		if a["sp"] != &"deer":
			continue
		var d := Vector2(a["pos"].x - sp.x, a["pos"].z - sp.y).length_squared()
		if d < best_d:
			best_d = d
			best = i
	check("T86 Reh gefunden", best >= 0, "Index %d, %.0f m vom Spawn" % [best, sqrt(best_d)])
	var deer: Dictionary = w.wildlife.animals[best]
	var dp: Vector3 = deer["pos"]
	# Spieler 7 m seitlich-hinten, Kamera schaut quer zur Fluchtrichtung
	var pl_pos := Vector3(dp.x + 7.0, 0.0, dp.z)
	pl_pos.y = f.height_at(pl_pos.x, pl_pos.z)
	w.player.place_at(pl_pos.x, pl_pos.z)
	w.wildlife.advance(0.05, pl_pos)   # Flucht beginnt (nach Westen, weg vom Spieler)
	var cam: Camera3D = w.player.camera
	var cam_p := Vector3(dp.x - 4.0, f.height_at(dp.x - 4.0, dp.z + 9.0) + 2.6, dp.z + 9.0)   # quer zur Fluchtrichtung
	cam.global_position = cam_p
	var shots: Array[Image] = []
	var xs := []
	for k in 3:
		for s in 7:
			w.wildlife.advance(0.05, pl_pos)
		deer = w.wildlife.animals[best]
		var pos: Vector3 = deer["pos"]
		xs.append(pos.x)
		cam.look_at(Vector3(pos.x, pos.y + 1.0, pos.z))
		await frames(4)
		var img: Image = root.get_viewport().get_texture().get_image()
		img.save_png("res://renders/67_animal_run_%d.png" % (k + 1))
		shots.append(img)
	var strip := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	for k in 3:
		var small := shots[k].duplicate() as Image
		small.resize(1280, 240, Image.INTERPOLATE_BILINEAR)
		strip.blit_rect(small, Rect2i(0, 0, 1280, 240), Vector2i(0, 240 * k))
	strip.save_png("res://renders/67_animal_run.png")
	check("T86 Reh flieht (weiter weg)", deer["state"] == &"flee" and absf(float(xs[2]) - float(xs[0])) > 4.0, "x: %.1f -> %.1f -> %.1f, Zustand %s" % [xs[0], xs[1], xs[2], deer["state"]])
	var d01 := diff_px(shots[0], shots[1])
	var d12 := diff_px(shots[1], shots[2])
	check("T86 Bewegung sichtbar (Pixelunterschied zwischen den Aufnahmen)", d01 > 3000 and d12 > 3000, "%d und %d Pixel" % [d01, d12])
	quit(1 if fails > 0 else 0)
