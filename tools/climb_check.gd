extends SceneTree

## T78: Klettern an einer steilen Flanke in der echten Szene: ohne Ausruestung gesperrt, mit Ausruestung hinauf. Schreibt renders/60_climb.png.
## Aufruf ueber tools/climb_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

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
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	var f: HeightField = w.terrain
	var pl: PlayerController = w.player
	# Flanke: Gefaelle 55 +- 6 Grad auf 6 m Strecke bergauf in Blickrichtung, trockener Fuss, Anlauf flacher
	var found := false
	var spot := Vector2.ZERO
	var dir := Vector2.ZERO
	for gx in range(-400, 401, 4):
		if found:
			break
		for gz in range(-400, 401, 4):
			var x := float(gx)
			var z := float(gz)
			if f.height_at(x, z) < f.water_level + 5.0 or f.height_at(x, z) > 150.0:
				continue
			for k in 4:   # nur Himmelsrichtungen: an einer Diagonale liesse die Achsen-Rutschbewegung (T2) das Hochlaufen zu
				var a := float(k) / 4.0 * TAU
				var d := Vector2(sin(a), -cos(a))
				var okseg := true
				for seg in 4:
					var g := (f.height_at(x + d.x * float(seg + 1) * 2.0, z + d.y * float(seg + 1) * 2.0) - f.height_at(x + d.x * float(seg) * 2.0, z + d.y * float(seg) * 2.0)) / 2.0
					okseg = okseg and g > 1.3 and g < 2.0   # 52 bis 63 Grad auf den ersten 8 m
				if okseg:
					spot = Vector2(x, z)
					dir = d
					found = true
					break
			if found:
				break
	check("T78 Flanke gefunden", found, "%s Richtung %s" % [str(spot), str(dir)])
	pl.place_at(spot.x, spot.y)
	pl.yaw = atan2(-dir.x, -dir.y)
	pl.rotation.y = pl.yaw
	pl.can_climb = false
	var y0 := pl.position.y
	for i in 120:
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
	var moved_no := Vector2(pl.position.x - spot.x, pl.position.z - spot.y).dot(dir)
	check("T78 ohne Ausruestung gesperrt", moved_no < 1.0, "%.2f m in 2 s" % moved_no)
	pl.place_at(spot.x, spot.y)
	pl.can_climb = true
	var climbed := false
	for i in 150:
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		climbed = climbed or pl.climbing
	var moved := Vector2(pl.position.x - spot.x, pl.position.z - spot.y).dot(dir)
	check("T78 mit Ausruestung hinauf", climbed and moved > 2.0 and pl.position.y > y0 + 2.0, "%.1f m horizontal, %.1f m hoeher in 2,5 s" % [moved, pl.position.y - y0])
	var cam: Camera3D = pl.camera
	var target := Vector3(pl.position.x, pl.position.y + 1.0, pl.position.z)
	var side := Vector2(-dir.y, dir.x)
	var best_cam := Vector3.ZERO
	var best_free := -1
	for cand in [side * 9.0, -side * 9.0, -dir * 9.0 + side * 5.0, -dir * 9.0 - side * 5.0, side * 14.0, -side * 14.0]:
		var cp := Vector3(pl.position.x + cand.x, 0.0, pl.position.z + cand.y)
		cp.y = f.height_at(cp.x, cp.z) + 5.0
		var free := 0
		for i in range(1, 30):
			var q := cp.lerp(target, float(i) / 30.0)
			if f.height_at(q.x, q.z) < q.y - 0.4:
				free += 1
		if free > best_free:
			best_free = free
			best_cam = cp
	cam.global_position = best_cam
	cam.look_at(target)
	await frames(5)
	root.get_viewport().get_texture().get_image().save_png("res://renders/60_climb.png")
	quit(1 if fails > 0 else 0)
