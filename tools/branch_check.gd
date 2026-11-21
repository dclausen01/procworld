extends SceneTree

## T69: Zweig BAUEN in der echten Szene (Xvfb/Vulkan): Treppe, Lagerkiste, Kamin nebeneinander. Rauch im Bild (Pixel ueber dem Schornstein gegen
## das Bild ohne Kamin), Kamin nachts leuchtend (Lichtenergie um 22:00, Bildhelligkeit gegen Tag), alle drei nur mit Zimmermannsplan.
## Schreibt renders/52_stairs_chest_fireplace.png (Tag) und 52_stairs_chest_fireplace_night.png. Aufruf ueber tools/branch_check.sh.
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

func diff_in(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.15:
				n += 1
	return n

func mean_lum(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / n

## Kameraplatz mit freier Sicht (Gelaende darunter) auf `target`.
func clear_view(f: HeightField, target: Vector3, d: float, lift: float) -> Vector3:
	var best := Vector3.ZERO
	var best_free := -1.0
	for k in 16:
		var a := PI * 0.5 - 0.9 + float(k) / 15.0 * 1.8   # nur von der +z-Seite, damit Treppe, Kiste und Kamin nebeneinander stehen
		var cp := Vector3(target.x + cos(a) * d, 0, target.z + sin(a) * d)
		cp.y = f.height_at(cp.x, cp.z) + lift
		var free := 0.0
		for i in range(1, 40):
			var q := cp.lerp(target, float(i) / 40.0)
			if f.height_at(q.x, q.z) < q.y - 0.5:
				free += 1.0
		# hinter dem Ziel: Hintergrund (Gelaende) soll den Schornstein nicht schlucken; bevorzugt freie Sicht
		if free > best_free:
			best_free = free
			best = cp
	return best

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	var td: TimeOfDay = w.time_of_day
	td.hours_per_second = 0.0
	td.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 10}
	# Platz: flachste Stelle (4 x 15 m) im Umkreis der Mitte, nicht bei Ruinen
	var best := Vector2.ZERO
	var best_span := 1e9
	for gx in range(-200, 201, 4):
		for gz in range(-200, 201, 4):
			var lo := 1e9
			var hi := -1e9
			var wet := -1e9
			for qx in range(-12, 13, 2):
				for qz in range(-10, 14, 2):
					var hh := f.height_at(float(gx + qx), float(gz + qz))
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
					wet = maxf(wet, f.water_surface_at(float(gx + qx), float(gz + qz)))
			if hi - lo < best_span and lo > wet + 3.0:
				var near := false
				for s in w.ruins.all_sites():
					if Vector2(s["pos"].x - gx, s["pos"].z - gz).length() < 40.0:
						near = true
				if not near:
					best_span = hi - lo
					best = Vector2(gx, gz)
	var bx := snappedf(best.x, 2.0)
	var bz := snappedf(best.y, 2.0)
	var h := f.height_at(bx, bz)
	player.place_at(bx, bz + 20.0)
	# 1) gesperrt ohne Plan
	var locked := []
	for id in [&"stairs", &"chest", &"fireplace"]:
		locked.append(b.place(id, Vector3(bx, h, bz), 0) < 0 and b.message == "Fundstueck fehlt: Zimmermannsplan")
	check("T69 Treppe, Kiste, Kamin ohne Zimmermannsplan gesperrt", locked == [true, true, true], str(locked))
	b.funde[&"zimmermannsplan"] = true
	# Unterlage zurechtruecken: die Stelle ist nicht ganz eben, Module stehen auf dem Gelaende-Hoehe ihrer Mitte
	var us := b.place(&"stairs", Vector3(bx - 4.0, f.height_at(bx - 4.0, bz), bz), 0)
	var uc := b.place(&"chest", Vector3(bx + 1.0, f.height_at(bx + 1.0, bz), bz), 0)
	var uf := b.place(&"fireplace", Vector3(bx + 6.0, f.height_at(bx + 6.0, bz), bz), 0)
	check("T69 alle drei mit Plan baubar", us > 0 and uc > 0 and uf > 0, "uid %d/%d/%d, %s" % [us, uc, uf, b.message])
	var fp: Vector3 = b.piece_by_uid(uf)["pos"]
	var mid := Vector3(bx + 1.5, fp.y + 1.6, bz)
	var cp := clear_view(f, mid, 13.0, 3.0)
	var cam: Camera3D = player.camera
	player.place_at(cp.x, cp.z)
	cam.global_position = cp
	cam.look_at(mid)
	b.set_daylight(1.0)
	await frames(3)
	var day: Image = await shot()
	day.save_png("res://renders/52_stairs_chest_fireplace.png")
	# Rauch: Fenster ueber dem Schornstein (Oberkante 3,4 m) bis 3 m darueber
	var top := fp + Vector3(0, 3.4, -0.35)
	var rt := cam.global_transform.basis.x
	var p0 := cam.unproject_position(top - rt * 0.7 + Vector3(0, 0.2, 0))
	var p1 := cam.unproject_position(top + rt * 0.7 + Vector3(0, 3.0, 0))
	var r := Rect2i(Vector2i(minf(p0.x, p1.x), minf(p0.y, p1.y)), Vector2i(absf(p1.x - p0.x), absf(p1.y - p0.y))).intersection(Rect2i(0, 0, 1280, 720))
	check("T69 Rauchfenster im Bild", r.size.x > 20 and r.size.y > 20, str(r))
	var fire_node := b._nodes[uf] as Node3D
	var with_smoke: Image = day
	fire_node.visible = false   # Kamin samt Rauch weg = Bild ohne Kamin
	var without: Image = await shot()
	fire_node.visible = true
	var smoke_px := diff_in(with_smoke, without, r)
	check("T69 Rauch sichtbar (Pixel ueber dem Schornstein gegen Bild ohne Kamin)", smoke_px > 80, "%d von %d Pixeln" % [smoke_px, r.get_area()])
	# Nacht
	td.hour = 22.0
	b.set_daylight(td.daylight())
	await frames(3)
	var night: Image = await shot()
	night.save_png("res://renders/52_stairs_chest_fireplace_night.png")
	var e := b.light_energy(uf)
	check("T69 Kamin leuchtet um 22:00 (Energie > 0)", e > 0.0, "Energie %.2f" % e)
	var lit := mean_lum(night)
	fire_node.visible = false
	var night_none: Image = await shot()
	fire_node.visible = true
	var near_rect := Rect2i(Vector2i(cam.unproject_position(fp + Vector3(-2.5, 2.0, 0)).x, cam.unproject_position(fp + Vector3(0, 2.0, 0)).y), Vector2i(300, 160)).intersection(Rect2i(0, 0, 1280, 720))
	var glow := diff_in(night, night_none, near_rect)
	check("T69 Kamin erhellt die Umgebung nachts", glow > 500, "%d Pixel unterscheiden sich gegen die Nacht ohne Kamin, mittlere Helligkeit Nacht %.3f" % [glow, lit])
	quit(1 if fails > 0 else 0)
