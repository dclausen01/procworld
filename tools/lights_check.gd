extends SceneTree

## T45: Fackel, Kerze und Bienenkorb in der echten Szene (Xvfb/Vulkan): Licht folgt der Tageszeit (Weltschleife laeuft),
## E sammelt Wachs, Bild der Huette bei Nacht. Aufruf ueber tools/lights_check.sh. Schreibt renders/30_lights_night.png.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(maxi(n, 1))

func key(code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code as Key
		ev.physical_keycode = code as Key
		ev.pressed = pressed
		root.push_input(ev)

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 13.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.flowers.visible = false
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	w.inventory.items = {&"wood": 80, &"stone": 10, &"fiber": 10}
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-160, 161, 8):
		for ox in range(-160, 161, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-8, 9, 2):
				for qx in range(-8, 9, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(s["pos"].x - px, s["pos"].z - pz).length() < 40.0:
					near_ruin = true
			if hi - lo < best_span and lo > f.water_level + 3.0 and not near_ruin:
				best_span = hi - lo
				best = Vector2(px, pz)
	var h := f.height_at(best.x, best.y)
	player.place_at(best.x + 3.0, best.y + 4.0)
	check("T45 Werkbank", b.place(&"workbench", Vector3(best.x + 4.5, h, best.y + 1.0), 0) > 0, b.message)
	var uf := b.place(&"floor", Vector3(best.x, h, best.y), 0)
	var F: Vector3 = b.piece_by_uid(uf)["pos"]
	var top := F.y + 0.25
	b.place(&"wall", Vector3(F.x, top, F.z - 2.0), 0)
	b.place(&"wall", Vector3(F.x - 2.0, top, F.z), 1)
	b.place(&"wall", Vector3(F.x + 2.0, top, F.z), 1)
	b.place(&"roof", Vector3(F.x, top + 3.0, F.z - 1.7), 0)
	var ut := b.place(&"table", Vector3(F.x, top, F.z - 0.3), 0)
	var T: Vector3 = b.piece_by_uid(ut)["pos"]
	b.place(&"chair", Vector3(T.x - 0.5, top, T.z + 0.95), 0)
	# Fackel: genau 1 Holz + 1 Faser (Inventar vorher/nachher)
	var wood0: int = w.inventory.count(&"wood")
	var fiber0: int = w.inventory.count(&"fiber")
	var utorch := b.place(&"torch", Vector3(F.x - 1.5, top, F.z + 1.2), 0)
	check("T45 Fackel kostet 1 Holz + 1 Faser (Szene)", utorch > 0 and wood0 - w.inventory.count(&"wood") == 1 and fiber0 - w.inventory.count(&"fiber") == 1, "Holz -%d, Faser -%d" % [wood0 - w.inventory.count(&"wood"), fiber0 - w.inventory.count(&"fiber")])
	# Bienenkorb draussen, Wachs sammeln mit E (echte Eingabe)
	var uh := b.place(&"beehive", Vector3(best.x + 4.0, h, best.y - 4.0), 0)
	check("T45 Bienenkorb gebaut", uh > 0, b.message)
	b.tick_hives(8.0)   # T147: 0,25 Wachs je Spielstunde -> 8 Spielstunden = 2 Wachs (vorher 4 h bei 0,5/h)
	var H: Vector3 = b.piece_by_uid(uh)["pos"]
	player.place_at(H.x + 1.0, H.z)
	player.position.y = H.y
	player.yaw = PI * 0.5   # T171: Blick auf den Korb (-x); E vergibt der Vermittler nur fuer Angebote im Blickfeld
	player.rotation.y = player.yaw
	var wax0: int = w.inventory.count(&"wax")
	key(KEY_E)
	await frames(2)
	check("T45 E sammelt Wachs (echte Eingabe)", w.inventory.count(&"wax") - wax0 == 2 and b.hive_stock(uh) == 0, "Wachs +%d, Korb %d" % [w.inventory.count(&"wax") - wax0, b.hive_stock(uh)])
	var uc := b.place(&"candle", Vector3(T.x + 0.2, top + 0.05, T.z), 0)
	check("T45 Kerze (1 Wachs) auf dem Tisch", uc > 0 and w.inventory.count(&"wax") == wax0 + 1, "uid %d, Wachs %d" % [uc, w.inventory.count(&"wax")])
	# Tag: Licht aus (Weltschleife setzt es aus der Uhrzeit)
	await frames(3)
	var day_t: float = b.light_energy(utorch)
	var day_c: float = b.light_energy(uc)
	check("T45 13:00: Fackel und Kerze aus", day_t == 0.0 and day_c == 0.0, "Fackel %.2f, Kerze %.2f" % [day_t, day_c])
	# Nacht: Licht an
	w.time_of_day.hour = 22.0
	await frames(3)
	var night_t: float = b.light_energy(utorch)
	var night_c: float = b.light_energy(uc)
	check("T45 22:00: Fackel und Kerze an", night_t > 1.0 and night_c > 0.3, "Fackel %.2f, Kerze %.2f" % [night_t, night_c])
	# Bild
	player.place_at(F.x, F.z + 6.5)
	var cam: Camera3D = player.camera
	cam.global_position = Vector3(F.x + 0.6, top + 2.1, F.z + 3.9)
	cam.look_at(Vector3(F.x, top + 0.5, F.z - 0.2))
	var lit: Image = await shot()
	lit.save_png("res://renders/30_lights_night.png")
	var lamps := [b._nodes[utorch].get_node("Light"), b._nodes[uc].get_node("Light")]
	for l in lamps:
		(l as Light3D).visible = false
	var dark: Image = await shot()
	var region := Rect2i(200, 150, 880, 450)
	var ll := luma(lit, region)
	var ld := luma(dark, region)
	check("T45 Hutte bei Nacht heller mit Fackel und Kerze", ll > ld * 1.2 and ll - ld > 0.005, "Luma %.4f mit Licht gegen %.4f ohne (Faktor %.2f)" % [ll, ld, ll / maxf(ld, 1e-6)])
	quit(1 if fails > 0 else 0)
