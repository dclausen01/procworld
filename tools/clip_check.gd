extends SceneTree

## T66: Gelaende unter gebauten Bodenplatten ausgeblendet (echte Szene, Xvfb/Vulkan). Zwei Platten am Hang in unterschiedlicher Hoehe.
## Bilder (Draufsicht): N = vor dem Bauen, A = mit Platten (Spielzustand), B = Ausblendung aus (alter Fehler), P = nur Platten (Gelaende
## unsichtbar), R = nach Abriss. Pruefung: in der Plattenflaeche A == P (kein Gelaendepixel ueber der Oberseite) und B != P (nicht
## aussagelos); ausserhalb A == B; nach Abriss R == N; Kosten (Draw-Calls, Bildzeit). Schreibt renders/48_floor_clip.png (Seitenansicht)
## und 48_floor_clip_old.png (ohne Ausblendung). Aufruf ueber tools/clip_check.sh.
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

func differs(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.25   # Schwelle ueber dem Grunddrift der Szene (Wolken/Wind, mittlere Abweichung ~0,07)

func diff_in(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if differs(a.get_pixel(x, y), b.get_pixel(x, y)):
				n += 1
	return n

## Pixel ausserhalb aller Rechtecke (Fuellung `pad` Pixel um jedes), in denen sich a und b unterscheiden.
func diff_outside(a: Image, b: Image, rs: Array, pad: int) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var inside := false
			for r: Rect2i in rs:
				if r.grow(pad).has_point(Vector2i(x, y)):
					inside = true
					break
			if not inside and differs(a.get_pixel(x, y), b.get_pixel(x, y)):
				n += 1
	return n

func median_frame_ms(n: int) -> float:
	var ts := []
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		ts.append(float(now - last) / 1000.0)
		last = now
	ts.sort()
	return ts[n / 2]

func hrange(f: HeightField, x: float, z: float, s: float) -> Vector2:
	var lo := 1e9
	var hi := -1e9
	for dx in [-s, 0.0, s]:
		for dz in [-s, 0.0, s]:
			var h := f.height_at(x + dx, z + dz)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return Vector2(lo, hi)

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false   # bewegte Tiere wuerden die Bildvergleiche stoeren
	w.creatures.visible = false
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	w.inventory.add(&"wood", 200)
	# Zwei Hangstellen 8-14 m auseinander, Hoehenunterschied je Platte 1,2-3 m, Hoehe der Stellen verschieden
	var spot_a := Vector2.ZERO
	var spot_b := Vector2.ZERO
	var found := false
	for x in range(-300, 300, 4):
		if found:
			break
		for z in range(-300, 300, 4):
			var ra := hrange(f, x, z, 2.0)
			if ra.x < f.water_level + 4.0 or ra.y - ra.x < 1.2 or ra.y - ra.x > 3.0:
				continue
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(x - s["pos"].x, z - s["pos"].z).length() < 60.0:
					near_ruin = true
			if near_ruin:
				continue
			for d in [Vector2(10, 0), Vector2(0, 10), Vector2(-10, 0), Vector2(0, -10)]:
				var rb := hrange(f, x + d.x, z + d.y, 2.0)
				if rb.x >= f.water_level + 4.0 and rb.y - rb.x >= 1.2 and rb.y - rb.x <= 3.0 and absf(rb.x - ra.x) >= 1.5:
					spot_a = Vector2(x, z)
					spot_b = Vector2(x, z) + d
					found = true
					break
			if found:
				break
	check("T66 Hangstellen gefunden", found, "%s und %s" % [str(spot_a), str(spot_b)])
	var mid := (spot_a + spot_b) * 0.5
	var cam: Camera3D = player.camera
	player.place_at(mid.x, mid.y + 20.0)
	w.vegetation.update_near_grass(Vector3(mid.x, f.height_at(mid.x, mid.y), mid.y))
	cam.global_position = Vector3(mid.x, f.height_at(mid.x, mid.y) + 28.0, mid.y)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	await frames(3)
	var n_img: Image = await shot()
	var n2_img: Image = await shot()
	print("INFO T66 Grundrauschen (zwei Bilder desselben Zustands): ", diff_in(n_img, n2_img, Rect2i(0, 0, 1280, 720)), " Pixel")
	# Platten setzen
	var uids := []
	for sp in [spot_a, spot_b]:
		var hh := hrange(f, sp.x, sp.y, 2.0)
		var u := b.place(&"floor", Vector3(snappedf(sp.x, 2.0), hh.x, snappedf(sp.y, 2.0)), 0)
		uids.append(u)
	check("T66 beide Platten gesetzt", uids[0] > 0 and uids[1] > 0, str(uids) + " " + b.message)
	var clips := b.floor_clips()
	check("T66 Platten liegen in unterschiedlicher Hoehe", clips.size() == 2 and absf(float(clips[0]["top"]) - float(clips[1]["top"])) > 0.5, "Oberseiten %s" % str(clips.map(func(c): return snappedf(c["top"], 0.01))))
	await frames(3)
	var masks := []
	var over := []
	for c in clips:
		var r: Rect2 = c["rect"]
		var t: float = c["top"]
		var lo := Vector2(1e9, 1e9)
		var hi := Vector2(-1e9, -1e9)
		for q in [r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
			var p := cam.unproject_position(Vector3(q.x, t, q.y))
			lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
			hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
		var m := Rect2i(Vector2i(lo), Vector2i(hi - lo)).grow(-10)
		masks.append(m)
		var hr := hrange(f, r.get_center().x, r.get_center().y, 1.9)
		over.append(hr.y - t)
	check("T66 Messflaechen im Bild", masks.all(func(m): return Rect2i(0, 0, 1280, 720).encloses(m) and m.size.x > 40 and m.size.y > 40), str(masks))
	print("INFO T66 Gelaende ragt ueber die Oberseite: ", over.map(func(o): return "%.2f m" % o))
	var a_img: Image = await shot()
	# Draw-Calls und Bildzeit mit Ausblendung
	var calls_a := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var tm: ShaderMaterial = f.terrain_material
	var ms_a := []
	var ms_b := []
	var ms_c := []
	for round_i in 7:
		tm.set_shader_parameter("clip_count", 2)
		ms_a.append(await median_frame_ms(15))
		tm.set_shader_parameter("clip_count", 0)
		ms_b.append(await median_frame_ms(15))
		ms_c.append(await median_frame_ms(15))   # Kontrolle: nochmals ohne Ausblendung (Messrauschen)
	ms_a.sort()
	ms_b.sort()
	ms_c.sort()
	print("INFO T66 Messrauschen Bildzeit: %.1f ms gegen %.1f ms (beide ohne Ausblendung)" % [ms_b[3], ms_c[3]])
	var b_img: Image = await shot()
	var calls_b := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	# P: nur Platten
	f.visible = false
	var p_img: Image = await shot()
	f.visible = true
	tm.set_shader_parameter("clip_count", 2)
	var okmask := true
	for i in 2:
		var d_ap := diff_in(a_img, p_img, masks[i])
		var d_bp := diff_in(b_img, p_img, masks[i])
		var area: int = masks[i].get_area()
		check("T66 Platte %d: kein Gelaende ueber der Oberseite (Bild == nur Platte)" % i, d_ap <= area / 200, "%d von %d Pixeln weichen ab (Grenze 0,5 %%)" % [d_ap, area])
		check("T66 Platte %d: Test nicht aussagelos (ohne Ausblendung verdeckt Gelaende die Platte)" % i, d_bp > area / 10, "%d von %d Pixeln weichen ohne Ausblendung ab" % [d_bp, area])
	var out_n := diff_outside(a_img, b_img, masks, 40)
	check("T66 ausserhalb der Platten unveraendert (A == B)", out_n == 0, "%d abweichende Pixel ausserhalb" % out_n)
	check("T66 Kosten: Draw-Calls unveraendert", calls_a == calls_b, "%d mit, %d ohne" % [calls_a, calls_b])
	var ratio: float = float(ms_a[3]) / float(ms_b[3])
	check("T66 Kosten: Bildzeit hoechstens +3 %", ratio <= 1.03, "%.1f ms mit, %.1f ms ohne (%+.1f %%)" % [ms_a[3], ms_b[3], (ratio - 1.0) * 100.0])
	# Mehrere Platten unabhaengig: nur Platte 0 abreissen -> Platte 1 bleibt frei, Platte 0 zeigt wieder Gelaende
	b.remove(uids[0])
	await frames(3)
	var one_img: Image = await shot()
	var d_p1 := diff_in(one_img, p_img, masks[1])
	var d_p0 := diff_in(one_img, n_img, masks[0])
	check("T66 unabhaengig: Platte 1 bleibt frei von Gelaende nach Abriss von Platte 0", d_p1 <= masks[1].get_area() / 200, "%d Pixel" % d_p1)
	check("T66 unabhaengig: Platte 0 abgerissen, Gelaende dort wie vorher", d_p0 <= masks[0].get_area() / 200, "%d Pixel gegen Bild vor dem Bauen" % d_p0)
	# Abriss: Gelaende wieder wie vorher
	b.remove(uids[1])
	await frames(3)
	var r_img: Image = await shot()
	var d_full := diff_in(r_img, n_img, Rect2i(0, 0, 1280, 720))
	check("T66 nach Abriss wie vor dem Bauen", d_full <= 200, "%d von 921600 Pixeln weichen ab" % d_full)
	# Render: Platte am Hang von der Seite (Platte 1 wieder bauen), mit und ohne Ausblendung
	var u2 := b.place(&"floor", Vector3(snappedf(spot_b.x, 2.0), hrange(f, spot_b.x, spot_b.y, 2.0).x, snappedf(spot_b.y, 2.0)), 0)
	var P: Vector3 = b.piece_by_uid(u2)["pos"]
	var uphill := Vector3(0, 0, 0)
	var best_h := -1e9
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		var hv := f.height_at(P.x + d.x * 4.0, P.z + d.z * 4.0)
		if hv > best_h:
			best_h = hv
			uphill = d
	var side := Vector3(-uphill.z, 0, uphill.x)   # quer zum Hang
	cam.global_position = P + side * 9.0 + Vector3(0, 2.0, 0) - uphill * 1.0
	cam.rotation_degrees = Vector3.ZERO
	cam.look_at(P + Vector3(0, 0.6, 0))
	await frames(3)
	var s_new: Image = await shot()
	s_new.save_png("res://renders/48_floor_clip.png")
	tm.set_shader_parameter("clip_count", 0)
	var s_old: Image = await shot()
	s_old.save_png("res://renders/48_floor_clip_old.png")
	quit(1 if fails > 0 else 0)
