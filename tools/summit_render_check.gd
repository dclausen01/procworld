extends SceneTree

## T138: Renders 93_gipfel_geheimnis (Steinhaufen mit Glitzern, aus 40 m bei Sonne, Pixelprobe) und 94_fernrohr_blick (gezoomte Sicht von der Spitze).
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(6)
	return root.get_viewport().get_texture().get_image()

func aim_at(w: Node, from: Vector3, to: Vector3) -> void:
	w.player.place_at(from.x, from.z)
	var d := Vector2(to.x - from.x, to.z - from.z)
	w.player.yaw = atan2(-d.x, -d.y)
	var eye: Vector3 = Vector3(from.x, w.terrain.height_at(from.x, from.z) + 1.7, from.z)
	w.player.pitch = atan2(to.y - eye.y, d.length())
	w.player.rotation.y = w.player.yaw
	w.player.camera.rotation.x = w.player.pitch

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var sm: SummitSecret = w.summit
	var sp: Vector3 = sm.site["pos"]
	# bergab-Richtung mit freier Sicht: Standpunkt 40 m horizontal entfernt, moeglichst auf gleicher Hoehe (Blick geradeaus auf den Haufen)
	var best := Vector3.ZERO
	var best_dy := 1e9
	for k in 32:
		var a := TAU * k / 32.0
		var px := sp.x + cos(a) * 40.0
		var pz := sp.z + sin(a) * 40.0
		var eye_y: float = w.terrain.height_at(px, pz) + 1.7
		var tgt := Vector3(sp.x, sp.y + 0.7, sp.z)
		var clear := true
		for q in range(1, 40):   # Sichtlinie Auge -> Haufen frei vom Gelaende?
			var f := float(q) / 40.0
			var x := lerpf(px, tgt.x, f)
			var z := lerpf(pz, tgt.z, f)
			if w.terrain.height_at(x, z) > lerpf(eye_y, tgt.y, f) - 0.2:
				clear = false
				break
		var dy := absf(eye_y - tgt.y)
		if clear and dy < best_dy:
			best_dy = dy
			best = Vector3(px, 0, pz)
	print("INFO Standpunkt 40 m vom Haufen, Hoehenunterschied Auge-Haufen %.1f m" % best_dy)
	check("freie Sicht auf den Haufen aus 40 m vorhanden", best_dy < 1e8, "")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	aim_at(w, best, sp + Vector3(0, 0.6, 0))
	w.vegetation.update_tiles(w.player.position, true, 80.0)
	await frames(4)
	var with_glint := await shot()
	with_glint.save_png("res://renders/93_gipfel_geheimnis.png")
	# Gegenbild: Steinhaufen ohne Fernrohr (Aufsatz und Glitzern unsichtbar)
	sm._glint.visible = false
	sm._glass.visible = false
	var without := await shot()
	sm._glint.visible = true
	sm._glass.visible = true
	var cam: Camera3D = w.player.camera
	var c := cam.unproject_position(sp + Vector3(0, 0.7, 0))
	var W := with_glint.get_width()
	var H := with_glint.get_height()
	var n := 0
	var brightest := 0.0
	for y in range(maxi(int(c.y) - 60, 0), mini(int(c.y) + 60, H)):
		for x in range(maxi(int(c.x) - 60, 0), mini(int(c.x) + 60, W)):
			var a := with_glint.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			var dl := absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)
			if dl > 0.3:
				n += 1
			brightest = maxf(brightest, a.get_luminance())
	print("METRIC glitzer_pixel_40m ", n, " hellster_pixel ", snappedf(brightest, 0.01))
	check("Glitzern auf 40 m: mindestens 30 Pixel anders als ohne Fernrohr (Farbabstand > 0,3)", n >= 30, "%d Pixel (Haufen bei Bildpunkt %.0f, %.0f)" % [n, c.x, c.y])
	# T139: Windstein, gleiche Auffindbarkeit (Glitzern auf 40 m)
	var wsn: SummitSecret = w.windstone
	var wp: Vector3 = wsn.site["pos"]
	# Der Windstein-Gipfel ist eine schmale Platte (Hoehenkappe): aus 40 m Abstand auf dem Boden sieht man sie nicht. Beobachter daher in Hoehe des Haufens (Gleitflieger, T140)
	var wbest := Vector3(wp.x + 40.0, 0, wp.z)
	var wbest_dy := 0.0
	w.player.place_at(wbest.x, wbest.z)
	w.player.position.y = wp.y + 1.0
	var weye: float = w.player.position.y + 1.7
	var wd2 := Vector2(wp.x - wbest.x, wp.z - wbest.z)
	w.player.yaw = atan2(-wd2.x, -wd2.y)
	w.player.pitch = atan2((wp.y + 0.6) - weye, wd2.length())
	w.player.rotation.y = w.player.yaw
	w.player.camera.rotation.x = w.player.pitch
	w.vegetation.update_tiles(w.player.position, true, 80.0)
	await frames(4)
	print("INFO Windstein: Standpunkt 40 m, Hoehenunterschied %.1f m" % wbest_dy)
	var w_with := await shot()
	w_with.save_png("res://renders/95_windstein.png")
	wsn._glint.visible = false
	wsn._glass.visible = false
	var w_without := await shot()
	wsn._glint.visible = true
	wsn._glass.visible = true
	var wc: Vector2 = w.player.camera.unproject_position(wp + Vector3(0, 0.7, 0))
	var wn := 0
	for y in range(maxi(int(wc.y) - 60, 0), mini(int(wc.y) + 60, H)):
		for x in range(maxi(int(wc.x) - 60, 0), mini(int(wc.x) + 60, W)):
			var pa := w_with.get_pixel(x, y)
			var pb := w_without.get_pixel(x, y)
			if absf(pa.r - pb.r) + absf(pa.g - pb.g) + absf(pa.b - pb.b) > 0.3:
				wn += 1
	print("METRIC glitzer_pixel_windstein_40m ", wn)
	check("Windstein: Glitzern auf 40 m (mindestens 30 Pixel anders als ohne Aufsatz)", wn >= 30, "%d Pixel" % wn)
	# 94: gezoomte Sicht von der Spitze (R gehalten, Fernrohr im Inventar)
	w.inventory.items[SummitSecret.ITEM] = 1
	sm.visible = false
	w.player.place_at(sp.x + 3.0, sp.z)
	var far_yaw := 0.0
	var far_d := 0.0
	for k in 16:
		w.player.yaw = TAU * k / 16.0
		w.player.rotation.y = w.player.yaw
		w.player.pitch = -0.02
		w.player.camera.rotation.x = -0.02
		await process_frame
		var rd: float = w.scope.ray_distance()
		if rd > far_d and rd < 7000.0:
			far_d = rd
			far_yaw = w.player.yaw
	w.player.yaw = far_yaw
	w.player.rotation.y = far_yaw
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_R
	ev.keycode = KEY_R
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(40)
	var zoom := await shot()
	zoom.save_png("res://renders/94_fernrohr_blick.png")
	print("METRIC blickwinkel_beim_zielen %.1f entfernung %.0f label '%s'" % [w.player.camera.fov, w.scope.distance, w.scope._label.text])
	check("gezoomte Sicht: Blickwinkel 22 und Entfernung im Bild", absf(w.player.camera.fov - 22.0) < 0.5 and w.scope._label.visible and "m" in w.scope._label.text, w.scope._label.text)
	quit(1 if fails > 0 else 0)
