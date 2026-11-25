extends SceneTree

## T162: Warnring des Riesen zuruecknehmen. Gleiche Szene wie Render 105 (beast_check: Seed 1337, Ufer, Riese in der Vorwarnung bei 1,1 s, Kamera 14 m).
## Misst rote Pixel (gegenueber dem Bild ohne Ring veraendert, Farbton 0 +-30 Grad, Saettigung > 0,6), Deckkraft (aus Bild und Material) und Spitzenhelligkeit
## in Rot. Mit RING_OUT schreibt es die Zahlen als JSON (fuer den Lauf auf dem alten Stand), mit RING_BEFORE vergleicht es: mindestens 40 % weniger rote
## Pixel, Deckkraft <= 0,35, mindestens 300 rote Pixel, Ring liegt auf dem Boden (projizierte Bodenpunkte), Radius 6,00. Render 113 (+ Vergleichsbild).
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

func xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func put(i: int, p: Vector2, state: StringName = &"rest") -> void:
	var cr: Dictionary = cs.list[i]
	cr["pos"] = ground(p)
	cr["home"] = cr["pos"]
	cr["state"] = state
	cr["atk"] = &""
	cr["at"] = 0.0
	cr["cd"] = 0.0
	cr["t"] = 5.0
	cr["hp"] = Creatures.max_hp(cr)
	cr["scent"] = -1.0

func depth(p: Vector2) -> float:
	return f.water_surface_at(p.x, p.y) - f.height_at(p.x, p.y)

## Ufer: Landpunkt L (>= 2 m ueber Wasser, eben genug) und Tiefwasserpunkt P (Tiefe >= 2 m) in 9..12 m, dazu ein Flachwasserpunkt S (0,3..0,9 m) in 8..14 m.
## Ufer: Landpunkt L (>= 2 m ueber Wasser, eben genug) und Tiefwasserpunkt P (Tiefe >= 2 m) in 9..12 m, dazu ein Flachwasserpunkt S (0,3..0,9 m) in 8..14 m.
func shore() -> Dictionary:
	var half: float = f.config.size_m * 0.5
	var x := -half + 20.0
	while x < half - 20.0:
		var z := -half + 20.0
		while z < half - 20.0:
			if f.above_water_at(x, z) >= 2.0 and Creatures.slope_deg(f, x, z) < 15.0:
				var deep := Vector2.INF
				var shallow := Vector2.INF
				for a in 24:
					for r in [8.0, 10.0, 12.0, 14.0]:
						var q: Vector2 = Vector2(x, z) + Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * r
						var dq := depth(q)
						if deep == Vector2.INF and dq >= 2.0 and r <= 12.0:
							deep = q
						if shallow == Vector2.INF and dq >= 0.3 and dq <= 0.9:
							shallow = q
				if deep != Vector2.INF and shallow != Vector2.INF:
					return {"land": Vector2(x, z), "deep": deep, "shallow": shallow}
			z += 6.0
		x += 6.0
	return {}

## Kamera fuer einen Render: Standpunkt in `dist` m um `target`, dessen Boden der Zielhoehe am naechsten ist (keine Kuppe dazwischen), Blick auf target + aim_h.
## Kamera fuer einen Render: Standpunkt in `dist` m um `target`, dessen Boden der Zielhoehe am naechsten ist (keine Kuppe dazwischen), Blick auf target + aim_h.
func aim_camera(target: Vector2, dist: float, aim_h: float) -> Vector2:
	var best := target + Vector2(dist, 0)
	var best_s := 1e9
	for a in 24:
		var c := target + Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * dist
		if f.above_water_at(c.x, c.y) < 0.5:
			continue
		var worst := 0.0   # hoechster Buckel auf der Sichtlinie ueber der Linie Auge -> Ziel
		var eye := f.height_at(c.x, c.y) + 1.6
		var tgt := f.height_at(target.x, target.y) + aim_h
		for k in range(1, 10):
			var q := c.lerp(target, k / 10.0)
			worst = maxf(worst, f.height_at(q.x, q.y) - lerpf(eye, tgt, k / 10.0))
		var score := worst * 10.0 + absf(eye - 1.6 - f.height_at(target.x, target.y) - 1.0)
		if score < best_s:
			best_s = score
			best = c
	w.player.place_at(best.x, best.y)
	var look := target - best
	w.player.yaw = atan2(-look.x, -look.y)
	w.player.rotation.y = w.player.yaw
	var eye2 := f.height_at(best.x, best.y) + 1.6
	w.player.pitch = atan2(f.height_at(target.x, target.y) + aim_h - eye2, look.length())
	w.player.camera.rotation.x = w.player.pitch
	return best


static func reddish(c: Color) -> bool:
	return (c.h <= 30.0 / 360.0 or c.h >= 330.0 / 360.0) and c.s > 0.6

func _initialize() -> void:
	Creatures.test_variant = 1   # wie Render 105 (beast_check): Variante B
	ToolGuard.watch(self, 400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.hand.set_process(false)
	cs = w.creatures
	cs.set_process(false)
	f = w.terrain
	var gi := -1
	for i in cs.list.size():
		if Creatures.is_giant(cs.list[i]):
			gi = i
			break
	for i in cs.list.size():
		if i != gi:
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9
	var sh := shore()
	var L: Vector2 = sh["land"]
	w._hud_layer.visible = false
	w.flowers.visible = false
	w.time_of_day.hour = 16.0
	cs.night = 0.0
	put(gi, L)
	cs.list[gi]["state"] = &"chase"
	cs.list[gi]["flash"] = 0.0
	var cam2 := aim_camera(L, 14.0, 1.5)
	cs.list[gi]["yaw"] = atan2(cam2.y - L.y, cam2.x - L.x)
	cs.list[gi]["atk"] = &"windup"
	cs.list[gi]["at"] = 1.1
	cs._sync()
	w._process(0.0)
	await frames(10)
	var img: Image = root.get_viewport().get_texture().get_image()
	var ring: MeshInstance3D = cs._rings[gi]
	var col: Color = (ring.material_override as StandardMaterial3D).albedo_color
	ring.visible = false
	await frames(6)
	var base: Image = root.get_viewport().get_texture().get_image()
	ring.visible = true
	var red := 0
	var changed := 0
	var alphas := []
	var peak := 0.0
	var mask := {}
	var shift := {}
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			var b := base.get_pixel(x, y)
			var d := Vector3(p.r - b.r, p.g - b.g, p.b - b.b)
			if d.length() < 0.04:
				continue
			changed += 1
			if d.x > 0.04 and d.x > d.y + 0.03 and d.x > d.z + 0.03:
				shift[Vector2i(x, y)] = true   # Veraenderung zum Rot hin (Ring), fuer die Bodenprobe
			if reddish(p) and not reddish(b):   # Wasser und Wolken laufen weiter: nur, was ohne Ring nicht rot ist
				red += 1
				mask[Vector2i(x, y)] = true
				var cb := Vector3(col.r - b.r, col.g - b.g, col.b - b.b)
				if cb.length_squared() > 0.01:
					alphas.append(clampf(d.dot(cb) / cb.length_squared(), 0.0, 1.0))
				peak = maxf(peak, p.r - b.r)
	alphas.sort()
	var a99: float = alphas[int(alphas.size() * 0.99)] if not alphas.is_empty() else 0.0
	var amed: float = alphas[alphas.size() / 2] if not alphas.is_empty() else 0.0
	print("METRIC ring: rote Pixel %d (veraendert %d), Deckkraft Material %.2f, aus dem Bild Median %.2f / 99 %%-Wert %.2f, Spitzenhelligkeit Rot +%.2f" % [red, changed, col.a, amed, a99, peak])
	var res := {"red": red, "changed": changed, "alpha_mat": col.a, "alpha_img": a99, "peak": peak}
	var out_p := OS.get_environment("RING_OUT")
	var png_p := OS.get_environment("RING_PNG")
	if png_p != "":
		img.save_png(png_p)
	if out_p != "":
		var fo := FileAccess.open(out_p, FileAccess.WRITE)
		fo.store_string(JSON.stringify(res))
		fo.close()
		print("INFO Zahlen nach %s" % out_p)
		quit(0)
		return
	var before := {}
	var bp := OS.get_environment("RING_BEFORE")
	if bp != "" and FileAccess.file_exists(bp):
		before = JSON.parse_string(FileAccess.get_file_as_string(bp))
	print("METRIC vorher: rote Pixel %d, Deckkraft Material %.2f, Bild 99 %% %.2f, Spitzenhelligkeit Rot +%.2f" % [int(before.get("red", -1)), float(before.get("alpha_mat", -1)), float(before.get("alpha_img", -1)), float(before.get("peak", -1))])
	var less := 1.0 - float(red) / maxf(float(before.get("red", 0)), 1.0)
	print("METRIC rote Pixel %d -> %d (%.0f %% weniger), Deckkraft %.2f -> %.2f, Spitzenhelligkeit +%.2f -> +%.2f" % [int(before.get("red", -1)), red, less * 100.0, float(before.get("alpha_mat", -1)), cs.call("ring_info", gi)["a_max"], float(before.get("peak", -1)), peak])
	check("T162 mindestens 40 % weniger rote Pixel als vorher", not before.is_empty() and less >= 0.40, "%.0f %%" % (less * 100.0))
	check("T162 groesste Deckkraft <= 0,35 (Material, hoechster Wert am Ende der Vorwarnung; vorher 0,58)", cs.call("ring_info", gi)["a_max"] <= 0.35 + 1e-6, "Material %.2f (aus dem Bild geschaetzt %.2f, vorher %.2f: im sRGB-Bild hoeher als die lineare Deckkraft)" % [cs.call("ring_info", gi)["a_max"], a99, float(before.get("alpha_img", -1))])
	check("T162 Spitzenhelligkeit in Rot nimmt ab", not before.is_empty() and peak < float(before["peak"]), "%.2f -> %.2f" % [float(before.get("peak", -1)), peak])
	check("T162 Warnung bleibt lesbar: >= 300 rote Pixel", red >= 300, "%d" % red)
	# liegt auf dem Boden: Mittellinie des Rings auf Bodenhoehe projizieren, dort muss ein rotes Pixel sein (+-2 px)
	var camn: Camera3D = w.player.camera
	var gp: Vector3 = cs.list[gi]["pos"]
	var vis := 0
	var on := 0
	var ring_r: float = cs.call("ring_info", gi)["r"]
	for k in 72:
		var a := k * TAU / 72.0
		var q := Vector2(gp.x, gp.z) + Vector2(cos(a), sin(a)) * ring_r
		var wp := Vector3(q.x, f.height_at(q.x, q.y), q.y)
		if camn.is_position_behind(wp):
			continue
		var sp := camn.unproject_position(wp)
		var xi := int(sp.x)
		var yi := int(sp.y)
		if xi < 2 or yi < 2 or xi >= img.get_width() - 2 or yi >= img.get_height() - 2:
			continue
		var hit := false
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				if shift.has(Vector2i(xi + dx, yi + dy)):
					hit = true
		# sichtbar ist der Ring hier nur, wenn in 8 px rote Ringpixel liegen (sonst verdeckt: Riese oder Kuppe davor)
		var near := false
		for dy in range(-8, 9, 2):
			for dx in range(-8, 9, 2):
				if shift.has(Vector2i(xi + dx, yi + dy)):
					near = true
		if not near:
			continue
		vis += 1
		on += 1 if hit else 0
	print("METRIC boden: %d von %d sichtbaren Punkten der Ring-Mittellinie (auf Bodenhoehe projiziert) haben Ringpixel (zum Rot hin veraendert) in 2 px (verdeckte Punkte zaehlen nicht)" % [on, vis])
	check("T162 Ring liegt auf dem Boden (>= 90 % der projizierten Bodenpunkte rot, >= 20 Punkte)", vis >= 20 and float(on) / vis >= 0.9, "%d / %d" % [on, vis])
	check("T162 Radius unveraendert 6,00 +-0,1 (Mittellinie)", absf(ring_r - Creatures.GI_SLAM_R) <= 0.1 and absf(ring_r - 6.0) <= 0.1, "%.2f m" % ring_r)
	img.save_png(ProjectSettings.globalize_path("res://renders/113_riese_ring_neu.png"))
	var bpng := OS.get_environment("RING_BEFORE_PNG")
	if bpng != "" and FileAccess.file_exists(bpng):
		var old := Image.load_from_file(bpng)
		var cw := img.get_width() / 2
		var comp := Image.create(img.get_width(), img.get_height() / 2, false, Image.FORMAT_RGB8)
		for pair in [[old, 0], [img, cw]]:
			var im: Image = (pair[0] as Image).duplicate()
			im.convert(Image.FORMAT_RGB8)
			im.resize(cw, img.get_height() / 2, Image.INTERPOLATE_BILINEAR)
			comp.blit_rect(im, Rect2i(0, 0, cw, img.get_height() / 2), Vector2i(pair[1], 0))
		comp.save_png(ProjectSettings.globalize_path("res://renders/113_riese_ring_vergleich.png"))
	print("INFO Render renders/113_riese_ring_neu.png, Vergleich vorher|nachher renders/113_riese_ring_vergleich.png (gleiche Kamera wie 105)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
