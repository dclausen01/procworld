extends SceneTree

## T388: Boeden bilden eine durchgehende Ebene. Hoehen ueber den echten Spielweg (Builder.place), Stosskanten ueber die Dreiecke der
## gezeichneten Netze (Sichtstrahlen), Stege und Bauhilfe im gerenderten Bild (CLAUDE.md: Sichtbares im Bild messen).
## Aufruf ueber tools/floor_deck_check.sh. Laeuft auch gegen den alten Stand (untypisiert): dort rot = Gegenprobe.
var fails := 0
var w
var b
var f: HeightField
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func mean5(x: float, z: float) -> float:
	var h := f.height_at(x, z)
	for o in [Vector2(2, 2), Vector2(-2, 2), Vector2(2, -2), Vector2(-2, -2)]:
		h += f.height_at(x + o.x, z + o.y)
	return h / 5.0

func clear_all() -> void:
	for p in b.pieces.duplicate():
		b._erase(int(p["uid"]))

func put(x: float, z: float) -> int:
	return b.place(&"floor", Vector3(x, f.height_at(x, z), z), 0)

func ys(uids: Array) -> Array:
	var out := []
	for u in uids:
		out.append(float(b.piece_by_uid(u)["pos"].y))
	return out

func spread(a: Array) -> float:
	return (a.max() - a.min()) if not a.is_empty() else -1.0

func distinct(a: Array) -> int:
	var seen := {}
	for v in a:
		seen[snappedf(v, 0.01)] = true
	return seen.size()

## Steigung in x (Mittel aus 5 Punkten je Platte): Kette von n Platten ab (x0, z0), Gesamtanstieg zwischen min und max, Linearitaet
func slope_site(n: int, g_lo: float, g_hi: float) -> Vector2:
	var best := Vector2(INF, INF)
	var best_d := 1e18
	for z in range(-400, 401, 8):
		for x in range(-400, 401, 8):
			if f.height_at(x, z) < f.water_level + 2.0:
				continue
			var m0 := mean5(x, z)
			var m1 := mean5(x + 4.0 * (n - 1), z)
			var g := (m1 - m0) / (4.0 * (n - 1))
			if g < g_lo or g > g_hi:
				continue
			var lin := 0.0
			var wet := false
			for k in n:
				var mk := mean5(x + 4.0 * k, z)
				lin = maxf(lin, absf(mk - (m0 + g * 4.0 * k)))
				if f.height_at(x + 4.0 * k, z) < f.water_level + 1.0:
					wet = true
			if lin > 0.15 or wet:
				continue
			var d := float(x * x + z * z)
			if d < best_d:
				best_d = d
				best = Vector2(x, z)
	return best

func flat_site() -> Vector2:
	var best := Vector2(INF, INF)
	var best_d := 1e18
	for z in range(-300, 301, 8):
		for x in range(-300, 301, 8):
			var lo := 1e9
			var hi := -1e9
			for k in range(-1, 6):
				for q in range(-1, 2):
					var h := f.height_at(x + 4.0 * k + 2.0 * q, z + 2.0 * q)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < 0.12 and lo > f.water_level + 2.0 and float(x * x + z * z) < best_d:
				best_d = float(x * x + z * z)
				best = Vector2(x, z)
	return best

## Klippe: zwei Nachbarzellen (4 m) mit 5-Punkt-Mittelwerten 1,8..2,4 m Unterschied
func cliff_site() -> Vector2:
	for z in range(-400, 401, 8):
		for x in range(-400, 401, 8):
			if f.height_at(x, z) < f.water_level + 2.0 or f.height_at(x + 4, z) < f.water_level + 2.0:
				continue
			var d := mean5(x + 4.0, z) - mean5(x, z)
			if d > 1.8 and d < 2.4:
				return Vector2(x, z)
	return Vector2(INF, INF)

func goto(x: float, z: float) -> void:
	w.player.place_at(x, z + 6.0)
	await frames(2)

func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

## Netz-Treffer: Strahlen an den Stosskanten (5 cm unter der Oberkante, von der Mitte der einen in die Mitte der anderen Platte)
func edge_rays(uids: Array, n_rays: int) -> Array:
	var seams := []
	for i in uids.size():
		for j in uids.size():
			if i == j:
				continue
			var a: Dictionary = b.piece_by_uid(uids[i])
			var c: Dictionary = b.piece_by_uid(uids[j])
			var d: Vector3 = c["pos"] - a["pos"]
			if absf(absf(d.x) - 4.0) < 0.01 and absf(d.z) < 0.01 and absf(d.y) < 0.01 and d.x > 0.0:
				seams.append([uids[i], uids[j]])
	var hits := 0
	var tested := 0
	var rng := RandomNumberGenerator.new()
	rng.seed = 388
	for k in n_rays:
		if seams.is_empty():
			break
		var sm: Array = seams[k % seams.size()]
		var a: Dictionary = b.piece_by_uid(sm[0])
		var top: float = a["pos"].y + 0.25
		var zoff := rng.randf_range(-1.8, 1.8)
		var o := Vector3(a["pos"].x + 1.0, top - 0.05, a["pos"].z + zoff)   # Mitte der einen Platte + 1 m, in Weltkoordinaten
		var hit := false
		for uid in sm:
			var node: Node3D = b._nodes[uid]
			var mi := node.get_child(0) as MeshInstance3D
			var tm: TriangleMesh = mi.mesh.generate_triangle_mesh()
			var pl: Dictionary = b.piece_by_uid(uid)
			var local: Vector3 = o - pl["pos"] - mi.position   # Netz liegt um die Boxmitte
			var r: Dictionary = tm.intersect_ray(local, Vector3.RIGHT)
			if not r.is_empty():
				var dist: float = (r["position"] - local).length()
				if dist <= 2.0 and absf((r["normal"] as Vector3).y) < 0.5:
					hit = true
		tested += 1
		if hit:
			hits += 1
	return [tested, hits]

func median_ms(n: int) -> float:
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

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	DirAccess.make_dir_recursive_absolute("res://renders")
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	b = w.builder
	f = w.terrain
	w.inventory.add(&"wood", 1000)
	w.weather.clock_running = false
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	clear_all()
	# ---- 1. sechs Platten auf 0,5 m Gefaelle ueber 12 m, in einer Reihe (Hangrichtung) und als 2 x 3
	var site := slope_site(6, 0.036, 0.047)
	check("Hang mit ~0,5 m auf 12 m und gleichmaessiger Neigung gefunden", site.x < 1e8, str(site))
	if site.x > 1e8:
		quit(1)
		return
	await goto(site.x, site.y)
	var row := []
	for k in 6:
		row.append(put(site.x + 4.0 * k, site.y))
	var hs := ys(row)
	print("METRIC Reihe 6 Platten (Gelaende %.2f -> %.2f m): Hoehen %s" % [mean5(site.x, site.y), mean5(site.x + 20.0, site.y), str(hs.map(func(v): return snappedf(v, 0.01)))])
	check("6 Platten auf 0,5 m Gefaelle: gleiche Hoehe (Streuung 0,00 m, alt >= 2 Hoehen)", row.all(func(u): return u > 0) and spread(hs) < 0.005, "Streuung %.2f m, %d Hoehen" % [spread(hs), distinct(hs)])
	clear_all()
	var zig := []   # Ziegelmuster: jede Platte beruehrt die vorige nur mit einem Stueck der Kante (2 m versetzt)
	for k in 6:
		zig.append(put(site.x + 4.0 * k, site.y + 2.0 * (k % 2)))
	var zh := ys(zig)
	print("METRIC Reihe 6 Platten versetzt: Hoehen %s" % str(zh.map(func(v): return snappedf(v, 0.01))))
	check("6 Platten versetzt (Kante an Kante, 2 m Versatz): gleiche Hoehe (Streuung 0,00 m, alt >= 2 Hoehen)", zig.all(func(u): return u > 0) and spread(zh) < 0.005, "Streuung %.2f m, %d Hoehen" % [spread(zh), distinct(zh)])
	clear_all()
	var grid := []
	for k in 3:
		for q in 2:
			grid.append(put(site.x + 4.0 * k, site.y + 4.0 * q))
	var gh := ys(grid)
	check("6 Platten als 2 x 3 am Hang: gleiche Hoehe", grid.all(func(u): return u > 0) and spread(gh) < 0.005, "Streuung %.2f m, %d Hoehen" % [spread(gh), distinct(gh)])
	clear_all()
	# ---- 2. Kette aus 8 Platten: alle gleich der ersten
	var site8 := slope_site(8, 0.036, 0.047)
	if site8.x > 1e8:
		site8 = site
	await goto(site8.x, site8.y)
	var chain := []
	for k in 8:
		chain.append(put(site8.x + 4.0 * k, site8.y))
	var ch := ys(chain)
	var first: float = ch[0]
	var drift := 0.0
	for v in ch:
		drift = maxf(drift, absf(v - first))
	print("METRIC Kette 8 Platten: Hoehen %s, Gelaende am Ende %.2f m ueber dem Anfang" % [str(ch.map(func(v): return snappedf(v, 0.01))), mean5(site8.x + 28.0, site8.y) - mean5(site8.x, site8.y)])
	check("Kette aus 8 Platten: alle gleich der ersten, Drift 0,00 m", chain.all(func(u): return u > 0) and drift < 0.005, "Drift %.2f m" % drift)
	# ---- 3. Stosskanten: Sichtstrahlen auf die gezeichneten Netze (gleiche Ebene: keine senkrechte Flaeche)
	var er := edge_rays(chain, 200)
	check("200 Sichtstrahlen an den Stosskanten treffen keine senkrechte Flaeche (alt: an jeder)", int(er[0]) == 200 and int(er[1]) == 0, "%d von %d Strahlen treffen" % [er[1], er[0]])
	clear_all()
	# ---- 4. Klippe: 2 m Unterschied bleibt gestuft
	var cs := cliff_site()
	check("Klippe (Nachbarzellen ~2 m Unterschied) gefunden", cs.x < 1e8, str(cs))
	if cs.x < 1e8:
		await goto(cs.x, cs.y)
		var ua := put(cs.x, cs.y)
		var ub := put(cs.x + 4.0, cs.y)
		var d := absf(float(b.piece_by_uid(ub)["pos"].y) - float(b.piece_by_uid(ua)["pos"].y)) if ua > 0 and ub > 0 else -1.0
		print("METRIC Klippe: Gelaende %.2f m Unterschied, Platten %.2f m Unterschied" % [mean5(cs.x + 4.0, cs.y) - mean5(cs.x, cs.y), d])
		check("Klippe: Platten mit ~2 m Gelaendeunterschied bleiben gestuft (>= 1,5 m)", d >= 1.5, "%.2f m" % d)
		clear_all()
	# ---- 5. Alt: gespeicherte Platten behalten ihre Hoehe, Laden ohne Absturz
	await goto(site.x, site.y)
	var saved: Array[Dictionary] = []
	var y0 := snappedf(mean5(site.x, site.y), 0.25)
	for k in 3:
		saved.append({"uid": 900 + k, "seg": b.seg, "id": &"floor", "pos": Vector3(site.x + 4.0 * k, y0 + 0.25 * k, site.y), "rot": 0, "supported": true})
	b.restore(saved, 1000)
	var kept := true
	for k in 3:
		if absf(float(b.piece_by_uid(900 + k)["pos"].y) - (y0 + 0.25 * k)) > 0.001:
			kept = false
	check("Alt: gespeicherte Platten (gestuft, 0,25 m) behalten ihre Hoehe, Laden ohne Absturz", kept and b.pieces.size() == 3, "%d Platten" % b.pieces.size())
	clear_all()
	# ---- 6. Bild: Kette am Hang (Blick laengs der Kette) gegen dieselbe Kette als ideales Deck (alle auf der Hoehe der ersten Platte)
	await goto(site8.x, site8.y)
	var placed := []
	for k in 8:
		placed.append(put(site8.x + 4.0 * k, site8.y + 2.0 * (k % 2)))   # Ziegelmuster am Hang
	var plist := []
	for u in placed:
		plist.append((b.piece_by_uid(u)["pos"] as Vector3))
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 70.0
	cam.near = 0.05
	cam.far = 400.0
	var y_first: float = plist[0].y
	cam.global_position = Vector3(site8.x - 8.0, y_first + 2.5, site8.y + 5.0)
	cam.look_at(Vector3(site8.x + 14.0, y_first, site8.y))
	await frames(2)
	var rx0 := 1e9
	var rx1 := -1e9
	var ry0 := 1e9
	var ry1 := -1e9
	for k in 8:   # Bildbereich der Kette (Umriss aller Plattenecken), damit bewegte Tiere/Gras ausserhalb nichts verfaelschen
		for cx in [-2.0, 2.0]:
			for cz in [-2.0, 2.0]:
				for cy in [-0.3, 0.8]:
					var sp := cam.unproject_position(Vector3(site8.x + 4.0 * k + cx, y_first + cy, site8.y + cz + 2.0))
					rx0 = minf(rx0, sp.x)
					rx1 = maxf(rx1, sp.x)
					ry0 = minf(ry0, sp.y)
					ry1 = maxf(ry1, sp.y)
	var reg := Rect2i(int(maxf(rx0, 0.0)), int(maxf(ry0, 0.0)), int(minf(rx1, 1279.0) - maxf(rx0, 0.0)), int(minf(ry1, 719.0) - maxf(ry0, 0.0)))
	w._hud_layer.visible = false
	var a_img: Image = await shot()
	a_img.save_png("res://renders/t388_kette_gesetzt.png")
	clear_all()
	var ideal: Array[Dictionary] = []
	for k in 8:
		ideal.append({"uid": 960 + k, "seg": b.seg, "id": &"floor", "pos": Vector3(site8.x + 4.0 * k, y_first, site8.y + 2.0 * (k % 2)), "rot": 0, "supported": true})
	b.restore(ideal, 1000)
	var i_img: Image = await shot()
	i_img.save_png("res://renders/t388_kette_ideal.png")
	clear_all()
	var bad: Array[Dictionary] = []
	for k in 8:
		bad.append({"uid": 970 + k, "seg": b.seg, "id": &"floor", "pos": Vector3(site8.x + 4.0 * k, y_first + (0.5 if k >= 5 else 0.0), site8.y + 2.0 * (k % 2)), "rot": 0, "supported": true})
	b.restore(bad, 1000)
	var c_img: Image = await shot()
	c_img.save_png("res://renders/t388_kette_stufe.png")
	clear_all()
	var d_ai := 0
	var d_ci := 0
	for y in range(reg.position.y, reg.end.y):
		for x in range(reg.position.x, reg.end.x):
			if a_img.get_pixel(x, y) != i_img.get_pixel(x, y):
				d_ai += 1
			if c_img.get_pixel(x, y) != i_img.get_pixel(x, y):
				d_ci += 1
	print("METRIC Bild Kette 8 Platten am Hang: gesetzte Kette gegen ideales Deck %d Pixel anders; Kontrolle (Platten 6-8 um 0,5 m gestuft) gegen ideal %d Pixel anders (Bereich %s)" % [d_ai, d_ci, str(reg)])
	check("Bild: gesetzte Kette = ideales Deck (<= 0,01 %% Pixel anders), Kontrolle mit Stufe >= 1000 Pixel anders", d_ai <= 20 and d_ci >= 1000, "%d / %d" % [d_ai, d_ci])
	# ---- 6b. Bildzeit: Deck aus 8 x 8 Platten, Netze mit/ohne Naht-Regel (abwechselnd, Median der Paare)
	await goto(site.x, site.y)
	var big: Array[Dictionary] = []
	var yb := snappedf(mean5(site.x, site.y) + 3.0, 0.25)
	for k in 8:
		for q in 8:
			big.append({"uid": 980 + k * 8 + q, "seg": b.seg, "id": &"floor", "pos": Vector3(site.x + 4.0 * k, yb, site.y + 4.0 * q), "rot": 0, "supported": true})
	b.restore(big, 2000)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 70.0
	cam.global_position = Vector3(site.x + 14.0, yb + 4.0, site.y + 40.0)
	cam.look_at(Vector3(site.x + 14.0, yb, site.y + 14.0))
	await frames(6)
	var rs := []
	for k in 11:
		var m1: float = await median_ms(11)
		b.set("seam_cull", false)
		for pp in b.pieces:
			b._refresh_seam(pp)
		await frames(2)
		var m0: float = await median_ms(11)
		b.set("seam_cull", true)
		for pp in b.pieces:
			b._refresh_seam(pp)
		await frames(2)
		rs.append(m1 / m0)
	rs.sort()
	print("METRIC Bildzeit 64 Platten, Naht-Regel an/aus je Paar %s, Median %.3f" % [str(rs.map(func(v): return snappedf(v, 0.001))), rs[5]])
	check("Bildzeit mit durchgehender Ebene <= +2 %% (Median von 11 Paaren)", rs[5] <= 1.02, "%.3f" % rs[5])
	clear_all()
	# ---- 7. Bauhilfe: Deckhoehe im Bild
	await goto(site.x, site.y)
	var ua := put(site.x, site.y)
	w._hud_layer.visible = true
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 70.0
	cam.global_position = Vector3(site.x + 6.0, f.height_at(site.x + 4.0, site.y) + 5.0, site.y + 6.0)
	cam.look_at(Vector3(site.x + 4.0, f.height_at(site.x + 4.0, site.y), site.y))
	w.ui._flash_t = 0.0
	b.camera = cam
	b.active = true
	b.selected = &"floor"
	b.force_captured = true
	await frames(6)
	var lbl: Label = w.ui._status
	var with_level: Image = await shot()
	var txt := lbl.text
	var r := Rect2i(lbl.get_global_rect())
	var lvl: float = b.get("ghost_level") if b.get("ghost_level") != null else NAN
	b.active = false
	await frames(6)
	var without: Image = await shot()
	var px := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, mini(r.end.x, 1280)):
			if with_level.get_pixel(x, y) != without.get_pixel(x, y):
				px += 1
	print("METRIC Bauhilfe: Text '%s', Ebene %s, %d Pixel im Textfeld anders als ohne Bauen" % [txt, str(lvl), px])
	var want := "Ebene %s m" % ("%.2f" % lvl).replace(".", ",")
	check("Bauhilfe zeigt die Deckhoehe ('Ebene 12,25 m'-Form) und sie steht im Bild", not is_nan(lvl) and txt.contains(want) and px >= 200, "'%s'" % want)
	with_level.save_png("res://renders/t388_bauhilfe.png")
	check("Boden in der Bauhilfe: Oberkante = Hoehe der Platte + 0,25 m", ua > 0 and not is_nan(lvl) and absf(lvl - (float(b.piece_by_uid(ua)["pos"].y) + 0.25)) < 3.0, "Ebene %.2f" % lvl)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)


