extends SceneTree

## T48: Schnee auf Vegetation in der echten Szene (Xvfb/Vulkan). Gleiche Ansicht ohne/mit Schneedecke, Messwerte aus den Bildern:
## Weissanteil der Grasflaeche, Helligkeit oben/unten an der Baumkrone, Kronenform, Bildzeit. Schreibt renders/33_snow_vegetation.png.
## Aufruf ueber tools/snowveg_check.sh. `--save-base <png>` schreibt das Bild bei snow_cover = 0, `--cmp-base <png>` vergleicht bitgleich dazu.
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

func frame_ms() -> float:
	var v := []
	for r in 3:
		var t := Time.get_ticks_usec()
		await frames(8)
		v.append(float(Time.get_ticks_usec() - t) / 8000.0)
	v.sort()
	return v[1]

func lum(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b

func patch(img: Image, p: Vector2, r := 2) -> Color:
	var s := Vector3.ZERO
	var n := 0
	for y in range(int(p.y) - r, int(p.y) + r + 1):
		for x in range(int(p.x) - r, int(p.x) + r + 1):
			if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
				var c := img.get_pixel(x, y)
				s += Vector3(c.r, c.g, c.b)
				n += 1
	s /= float(maxi(n, 1))
	return Color(s.x, s.y, s.z)

func bright_frac(img: Image, r: Rect2i) -> float:
	var n := 0
	var tot := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			tot += 1
			if lum(img.get_pixel(x, y)) > 0.55:
				n += 1
	return float(n) / float(maxi(tot, 1))

func arg_after(flag: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(flag)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else ""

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
	var wt: Weather = w.weather
	var f: HeightField = w.terrain
	var veg: Vegetation = w.vegetation
	var player: PlayerController = w.player
	# Standort: Fichte (Variante 0) auf flachem Grund, 60 m ueber dem Wasser nicht, nicht im Schnee-Bereich der Hoehe, Gras ringsum
	var best_k := -1
	var best_free := -1.0
	for k in veg.tree_xf.size():
		var o := veg.tree_xf[k].origin
		if veg._var[&"wood"][k] != 0 or o.y < f.water_level + 6.0 or o.y > 70.0 or veg.slope_at(o.x, o.z) > 0.12:
			continue
		if absf(f.height_at(o.x, o.z + 15.0) - o.y) > 1.2 or absf(f.height_at(o.x, o.z + 8.0) - o.y) > 0.8 or f.height_at(o.x, o.z - 25.0) > o.y + 6.0:
			continue   # Kamera auf gleicher Hoehe, dahinter keine Bergwand
		# freie Sicht: Abstand zum naechsten anderen Baum (Kamera liegt 15 m im Sueden; Baeume davor zaehlen doppelt)
		var free := 1e9
		for j in veg.tree_xf.size():
			if j == k:
				continue
			var q := veg.tree_xf[j].origin
			var dd := Vector2(q.x - o.x, q.z - o.z).length()
			if q.z > o.z and q.z < o.z + 16.0 and absf(q.x - o.x) < 4.0:
				dd *= 0.4
			free = minf(free, dd)
		if free > best_free:
			best_free = free
			best_k = k
	check("T48 Standort mit Fichte gefunden", best_k >= 0 and best_free > 4.0, "Baum %d, freier Abstand %.1f m" % [best_k, best_free])
	var xf: Transform3D = veg.tree_xf[best_k]
	var dist_m := 15.0
	var cam_p := Vector2(xf.origin.x, xf.origin.z) + Vector2(0.0, dist_m)
	player.place_at(cam_p.x, cam_p.y)
	player.yaw = 0.0
	player.pitch = 0.18
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	veg.update_near_grass(player.global_position)
	wt.force(&"clear")
	wt.force_season(3.0)
	var t0 := Time.get_ticks_usec()
	wt.set_cover(0.0)
	await frames(3)
	var img0: Image = await shot()
	var save_base := arg_after("--save-base")
	if save_base != "":
		img0.save_png(save_base)
	var cmp_base := arg_after("--cmp-base")
	if cmp_base != "":
		var base := Image.load_from_file(cmp_base)
		var same := base != null and base.get_size() == img0.get_size() and base.get_data() == img0.get_data()
		var diff := 0
		var maxd := 0.0
		var big := 0
		if base != null and base.get_size() == img0.get_size():
			for y in range(0, img0.get_height(), 2):
				for x in range(0, img0.get_width(), 2):
					var pa := base.get_pixel(x, y)
					var pb := img0.get_pixel(x, y)
					if pa != pb:
						diff += 1
						var m := maxf(absf(pa.r - pb.r), maxf(absf(pa.g - pb.g), absf(pa.b - pb.b)))
						maxd = maxf(maxd, m)
						if m > 3.0 / 255.0:
							big += 1
		check("T48 snow_cover = 0: Bild bitgleich zum Stand vor dem Ticket", same, "abweichende Pixel (Stichprobe) %d, davon > 3/255: %d, groesste Abweichung %.1f/255" % [diff, big, maxd * 255.0])
	# Bildzeit ohne/mit Schnee (llvmpipe, je 12 Bilder)
	var ms0 := await frame_ms()
	wt.set_cover(1.0)
	await frames(3)
	var img1: Image = await shot()
	img1.save_png("res://renders/33_snow_vegetation.png")
	var ms1 := await frame_ms()
	# Gras: untere Bildhaelfte (nur Boden und Gras, kein Baum), Anteil heller Pixel ohne/mit Schnee
	var grass_r := Rect2i(0, 640, 1280, 80)
	var g0 := bright_frac(img0, grass_r)
	var g1 := bright_frac(img1, grass_r)
	check("T48 Gras: Anteil heller Pixel steigt mit voller Deckung um > 0,25", g1 - g0 > 0.25, "ohne %.3f, mit %.3f" % [g0, g1])
	# Gras gegen blanken Schneeboden: Halme sind sichtbar frostig (nicht reinweiss, nicht unveraendert gruen)
	veg.grass.visible = false
	veg.grass_near.visible = false
	await frames(2)
	var img_bare: Image = await shot()
	veg.grass.visible = true
	veg.grass_near.visible = true
	var dsum := 0.0
	var nn := 0
	for y in range(300, 560, 4):
		for x in range(0, 1280, 4):
			dsum += absf(lum(img1.get_pixel(x, y)) - lum(img_bare.get_pixel(x, y)))
			nn += 1
	dsum /= nn
	check("T48 Gras mit Schnee sichtbar vom blanken Schneeboden verschieden (frostige Halme)", dsum > 0.004, "mittlere Helligkeitsdifferenz %.4f" % dsum)
	# Baum: Oberseite der Krone gegen Unterseite (Oberflaechenpunkte zur Kamera hin projiziert)
	var cam: Camera3D = player.camera
	var pts := {"oben": [7.6, 0.35], "mitte": [3.6, 1.55], "unten": [2.3, 1.9]}
	var l0 := {}
	var l1 := {}
	for key in pts:
		var yy: float = pts[key][0]
		var rr: float = pts[key][1]
		var wp := xf * Vector3(0.0, yy, rr)
		var sp := cam.unproject_position(wp)
		l0[key] = lum(patch(img0, sp))
		l1[key] = lum(patch(img1, sp))
	var ratio: float = l1["oben"] / maxf(l1["unten"], 1e-4)
	check("T48 Baum: Krone oben heller als unten (Verhaeltnis im Render)", ratio > 1.5 and l1["oben"] > l0["oben"] + 0.15, "oben %.3f, mitte %.3f, unten %.3f (ohne Schnee oben %.3f unten %.3f), Verhaeltnis %.2f" % [l1["oben"], l1["mitte"], l1["unten"], l0["oben"], l0["unten"], ratio])
	check("T48 Baum: Kronenform bleibt erkennbar, kein voll weisser Baum", l1["unten"] < 0.45 and l1["unten"] < l1["oben"] - 0.2, "unten %.3f" % l1["unten"])
	check("T48 Kosten: Bildzeit mit Schnee hoechstens +10 %% (llvmpipe)", ms1 <= ms0 * 1.10 + 1.0, "ohne %.1f ms, mit %.1f ms" % [ms0, ms1])
	print("INFO T48 Bildzeit ohne %.1f ms, mit %.1f ms; Gesamtdauer %.1f s" % [ms0, ms1, float(Time.get_ticks_usec() - t0) / 1e6])
	quit(1 if fails > 0 else 0)
