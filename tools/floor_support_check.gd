extends SceneTree

## T82: Bodenplatte am Hang: (a) von unten undurchsichtig (Pixelvergleich mit/ohne Platte in der Plattenflaeche), (b) Unterbau schliesst die Luecke zum Gelaende
## (hoechstens 0,05 m an der tiefsten Stelle). Schreibt renders/63_floor_underside.png (Blick von unten) und 64_floor_support.png (von der Seite).
## Aufruf ueber tools/floor_support_check.sh.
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
	w.wildlife.visible = false
	w.creatures.visible = false
	w.flowers.visible = false
	w.vegetation.visible = false   # Felsen/Baeume wuerden die Messflaeche verdecken
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var pl: PlayerController = w.player
	w.inventory.add(&"wood", 100)
	# Hangstelle: Hoehenunterschied 1,5-3 m ueber die 4-m-Platte, trocken
	var spot := Vector2.ZERO
	var found := false
	for gx in range(-300, 301, 4):
		if found:
			break
		for gz in range(-300, 301, 4):
			var r := hrange(f, float(gx), float(gz), 2.0)
			var wet := f.water_surface_at(float(gx), float(gz))
			if r.x > wet + 4.0 and r.y - r.x > 1.5 and r.y - r.x < 3.0:
				var near_ruin := false
				for s in w.ruins.all_sites():
					if Vector2(s["pos"].x - gx, s["pos"].z - gz).length() < 40.0:
						near_ruin = true
				if not near_ruin:
					spot = Vector2(gx, gz)
					found = true
					break
	check("T82 Hangstelle gefunden", found, str(spot))
	var uid := b.place(&"floor", Vector3(snappedf(spot.x, 2.0), f.height_at(spot.x, spot.y), snappedf(spot.y, 2.0)), 0)
	check("T82 Platte gesetzt", uid > 0, b.message)
	var piece: Dictionary = b.piece_by_uid(uid)
	var P: Vector3 = piece["pos"]
	var sup := b.support_of(piece)
	# (b) Luecke: ohne Unterbau tiefste Stelle, mit Unterbau: Unterseite des Unterbaus ueber dem Gelaende
	var tmin := 1e9
	var tmax := -1e9
	var worst_with := -1e9
	var sup_bottom: float = P.y + float(sup["c"].y) - float(sup["s"].y) * 0.5 if not sup.is_empty() else P.y
	for iz in 9:
		for ix in 9:
			var x := P.x - 1.9 + 3.8 * float(ix) / 8.0
			var z := P.z - 1.9 + 3.8 * float(iz) / 8.0
			var th := f.height_at(x, z)
			tmin = minf(tmin, th)
			tmax = maxf(tmax, th)
			worst_with = maxf(worst_with, sup_bottom - th)   # > 0: Unterbau endet ueber dem Gelaende
	var gap_without := P.y - tmin
	check("T82 ohne Unterbau schwebt die Platte (Luecke an der tiefsten Stelle)", gap_without > 0.5, "%.2f m (Gelaendespanne %.2f m)" % [gap_without, tmax - tmin])
	check("T82 Unterbau vorhanden", not sup.is_empty(), "%s" % str(sup))
	check("T82 mit Unterbau keine Luecke > 0,05 m", worst_with <= 0.05, "tiefste Stelle: Unterbau endet %.2f m ueber/unter dem Gelaende (negativ = im Boden)" % worst_with)
	# Kamera: unten am Hang (talseitig), Blick schraeg nach oben auf Plattenunterseite
	var tgt := Vector3(P.x, P.y + 0.0, P.z)
	var cam: Camera3D = pl.camera
	var best_cam := Vector3.ZERO
	var best_score := -1e9
	for k in 16:
		var a := float(k) / 16.0 * TAU
		var cp := Vector3(P.x + cos(a) * 7.0, 0.0, P.z + sin(a) * 7.0)
		var gy := f.height_at(cp.x, cp.z)
		cp.y = gy + 1.4
		if cp.y > P.y - 0.2:
			continue   # Kamera muss unter der Plattenunterseite liegen
		var free := 0
		for i in range(1, 30):
			var q := cp.lerp(tgt, float(i) / 30.0)
			if f.height_at(q.x, q.z) < q.y - 0.3:
				free += 1
		var score := float(free) - (cp.y - P.y) * -1.0
		if score > best_score:
			best_score = score
			best_cam = cp
	check("T82 Kameraplatz unter der Platte", best_score > -1e8, str(best_cam))
	pl.place_at(best_cam.x, best_cam.z)
	cam.global_position = best_cam
	cam.look_at(tgt + Vector3(0, 0.1, 0))
	await frames(3)
	var with_img: Image = await shot()
	with_img.save_png("res://renders/63_floor_underside.png")
	var node: Node3D = b._nodes[uid]
	node.visible = false
	var without_img: Image = await shot()
	node.visible = true
	# Plattenflaeche im Bild: Unterseite (4 Ecken bei y = P.y) und Oberseite (y + 0,25); Rechteck um die Projektion, 15 % eingerueckt
	var pts := []
	for c in [Vector2(-2, -2), Vector2(2, -2), Vector2(2, 2), Vector2(-2, 2)]:
		pts.append(cam.unproject_position(Vector3(P.x + c.x, P.y, P.z + c.y)))
		pts.append(cam.unproject_position(Vector3(P.x + c.x, P.y + 0.25, P.z + c.y)))
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	var rect := Rect2i(Vector2i(lo + (hi - lo) * 0.15), Vector2i((hi - lo) * 0.7)).intersection(Rect2i(0, 0, 1280, 720))
	var diff := 0
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var ca := with_img.get_pixel(x, y)
			var cb := without_img.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.15:
				diff += 1
	var share := float(diff) / maxf(float(rect.get_area()), 1.0)
	check("T82 Plattenflaeche von unten undurchsichtig (Pixel anders als ohne Platte)", rect.get_area() > 1500 and share >= 0.9, "%.1f %% von %d Pixeln in %s" % [share * 100.0, rect.get_area(), str(rect)])
	# Seitenansicht
	var side := Vector3(-1, 0, 0)
	var scp := Vector3(P.x + 8.0, 0.0, P.z)
	scp.y = f.height_at(scp.x, scp.z) + 2.0
	pl.place_at(scp.x, scp.z)
	cam.global_position = scp
	cam.look_at(Vector3(P.x, P.y - 0.5, P.z))
	await frames(3)
	var side_img: Image = await shot()
	side_img.save_png("res://renders/64_floor_support.png")
	node.get_node("Support").visible = false
	var nosup_img: Image = await shot()
	nosup_img.save_png("res://renders/64_floor_support_old.png")
	node.get_node("Support").visible = true
	quit(1 if fails > 0 else 0)
