extends SceneTree

## T132: Render 90_reiten: Spieler im Sattel (Kamera 2,2 m, HUD "E: Absteigen"), Herde im Hintergrund (Pixelprobe: mindestens drei Ponys der Herde sichtbar).
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(5)
	return root.get_viewport().get_texture().get_image()

func _initialize() -> void:
	ToolGuard.watch(self, 220.0)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var po: Ponies = w.ponies
	po.set_process(false)
	var hd: Dictionary = po.herds[0]
	var home: Vector3 = hd["home"]
	# Das Reitpony ist ein Pony aus der ZWEITEN Herde (liegt weit weg); wir holen es an den Standpunkt, 17 m von der Herdenmitte
	var mount_i: int = po.herds[1]["first"]
	var best := Vector2.ZERO
	var best_dy := 1e9
	for k in 16:
		var a := TAU * k / 16.0
		var px := home.x + cos(a) * 17.0
		var pz := home.z + sin(a) * 17.0
		var dy := absf(w.terrain.height_at(px, pz) - home.y)
		if dy < best_dy and w.terrain.above_water_at(px, pz) > 1.0:
			best_dy = dy
			best = Vector2(px, pz)
	var rp := po.list[mount_i]
	rp["pos"] = Vector3(best.x, w.terrain.height_at(best.x, best.y), best.y)
	rp["trust"] = 0.9
	rp["feeds"] = 5
	rp["tame"] = true       # T169
	rp["rideable"] = true   # T169: fuenf Gaben haben das Reiten freigeschaltet
	w.player.place_at(best.x + 0.5, best.y)
	w._ride_request(mount_i)
	var d := Vector2(home.x - best.x, home.z - best.y)
	w.player.yaw = atan2(-d.x, -d.y)
	w.player.ride_heading = w.player.yaw
	w.player.pitch = -0.08
	w.player.camera.rotation.x = w.player.pitch
	for i in 90:   # Kamerahoehe einschwingen, Herde grasen lassen
		w.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
		po.advance(0.1, Vector3(INF, 0, INF))
	w.pony_interact._process(0.0)
	w.vegetation.update_tiles(w.player.position, true, 80.0)
	var with_p := await shot()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	with_p.save_png("res://renders/90_reiten.png")
	po.set_shown(false)
	var without := await shot()
	po.set_shown(true)
	var cam: Camera3D = w.player.camera
	var vis := 0
	var counts := []
	for i in range(hd["first"], hd["first"] + hd["count"]):
		var pp: Vector3 = po.list[i]["pos"] + Vector3(0, 0.8, 0)
		if cam.is_position_behind(pp):
			continue
		var c := cam.unproject_position(pp)
		if c.x < 30 or c.y < 30 or c.x > with_p.get_width() - 30 or c.y > with_p.get_height() - 30:
			continue
		var n := 0
		for y in range(int(c.y) - 25, int(c.y) + 25):
			for x in range(int(c.x) - 25, int(c.x) + 25):
				var a2 := with_p.get_pixel(x, y)
				var b2 := without.get_pixel(x, y)
				if absf(a2.r - b2.r) + absf(a2.g - b2.g) + absf(a2.b - b2.b) > 0.15:
					n += 1
		counts.append(n)
		if n >= 40:
			vis += 1
	print("METRIC kamerahoehe %.2f im_sattel %s herde_sichtbar %d von %d (Pixel %s) hud '%s'" % [w.player.camera.position.y, str(w.player.riding_pony >= 0), vis, hd["count"], str(counts), w.pony_interact._label.text])
	w.interact.resolve()
	check("Spieler im Sattel, Kamera ~2,0 m (T148), Hinweis 'E — Absteigen' (T171: der eine Hinweis des Vermittlers)", w.player.riding_pony >= 0 and absf(w.player.camera.position.y - 2.0) < 0.1 and w.interact.hint == "E — Absteigen", "%.2f m, '%s'" % [w.player.camera.position.y, w.interact.hint])
	check("Herde im Hintergrund: mindestens drei Ponys sichtbar", vis >= 3, "%d von %d" % [vis, hd["count"]])
	quit(1 if fails > 0 else 0)
