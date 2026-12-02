extends SceneTree

## T205: Insel-Silhouetten folgen der Tageszeit (Seed 1337, archipel_gross). Standort im Meer 3,5 km vor dem Nachbarland (1, 0), Blick waagerecht.
## Silhouettenflaeche per Maske (Material kurz magenta); Himmel daneben = 6..30 Zeilen ueber der Oberkante der Maske in denselben Spalten.
## Nacht (0 Uhr): mittlere Helligkeit (Rec. 709, sRGB-Werte) der Silhouette <= 0,25 und 0,06..0,20 ueber dem Himmel; sichtbar (Bilddifferenz mit/ohne) >= 200 Pixel.
## Tag (11 Uhr): gegen den alten Shader (vor T205, hier eingebettet) +-3 %. 700 m: echte Kueste, Silhouette 0 Pixel. Renders 153_silhouette_nacht, 154_silhouette_tag.
var fails := 0
var w: Node
var sg: Segments

const OLD_SHADER := """shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
uniform vec3 far_col : source_color = vec3(0.40, 0.46, 0.55);
uniform vec3 haze_col : source_color = vec3(0.66, 0.73, 0.81);
uniform float haze = 0.0;
void fragment() {
	vec3 c = mix(far_col, far_col * 0.86, COLOR.r);
	ALBEDO = mix(c, haze_col, haze);
}
"""

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

static func lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func at(x: float, z: float, yaw: float) -> void:
	var p: PlayerController = w.player
	p.position = Vector3(x, maxf(w.terrain.height_at(x, z), w.terrain.water_level) + 0.2, z)
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = 0.0
	p.rotation.y = yaw
	p.camera.rotation.x = 0.0

func sil_node(key: String) -> MeshInstance3D:
	return sg.sil[key]["node"] if sg.sil.has(key) else null

func shot_without(hide: Array) -> Image:
	sg.enabled = false
	var was := []
	for n in hide:
		was.append((n as Node3D).visible)
		(n as Node3D).visible = false
	var img := await shot()
	for k in hide.size():
		(hide[k] as Node3D).visible = was[k]
	sg.enabled = true
	return img

func all_silhouettes() -> Array:
	var out := []
	for k in sg.sil:
		if sg.sil[k]["node"] != null:
			out.append(sg.sil[k]["node"])
	return out

static func diff_band(a: Image, b: Image, thr := 0.03) -> int:
	var hz := a.get_height() / 2
	var n := 0
	for y in range(hz - 150, hz - 3):
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr:
				n += 1
	return n

func x_at_dist(d: float, z: float) -> float:
	var dz := maxf(absf(z) - sg.land_m * 0.5, 0.0)
	return sg.spacing - sg.land_m * 0.5 - sqrt(maxf(d * d - dz * dz, 0.0))

func clear_spot(d: float) -> Dictionary:
	var c := Vector2(sg.spacing, 0.0)
	var best := {}
	var best_a := INF
	for k in 144:
		var a := PI + (k / 2 + 1) * deg_to_rad(2.5) * (1 if k % 2 == 0 else -1)
		var dir := Vector2(cos(a), sin(a))
		var lo := 0.0
		var hi := sg.spacing * 2.0
		for it in 40:
			var m := (lo + hi) * 0.5
			if sg.land_dist(c + dir * m, Vector2i(1, 0)) < d:
				lo = m
			else:
				hi = m
		var p := c + dir * lo
		var ok: bool = w.terrain.height_at(p.x, p.y) < w.terrain.water_level - 1.0
		var q := p
		while ok and sg.land_dist(q, Vector2i(1, 0)) > 0.0:
			if w.terrain.height_at(q.x, q.y) > w.terrain.water_level - 1.0 and absf(q.x) <= sg.land_m * 0.5 + 200.0 and absf(q.y) <= sg.land_m * 0.5 + 200.0:
				ok = false
			q += (c - p).normalized() * 25.0
		if ok and absf(a - PI) < best_a:
			best_a = absf(a - PI)
			var v := (c - p).normalized()
			best = {"pos": p, "yaw": atan2(-v.x, -v.y)}
	return best

## Maske der Silhouette (Material kurz magenta) -> {mask: PackedByteArray, n, w, h}
func mask_of(sn: MeshInstance3D) -> Dictionary:
	sg.enabled = false
	var keep := sn.material_override
	var mag := StandardMaterial3D.new()
	mag.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mag.disable_fog = true
	mag.cull_mode = BaseMaterial3D.CULL_DISABLED
	mag.albedo_color = Color(1, 0, 1)
	sn.material_override = mag
	var img := await shot()
	sn.material_override = keep
	sg.enabled = true
	var m := PackedByteArray()
	m.resize(img.get_width() * img.get_height())
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r > 0.8 and c.b > 0.8 and c.g < 0.25:
				m[y * img.get_width() + x] = 1
				n += 1
	return {"mask": m, "n": n, "w": img.get_width(), "h": img.get_height()}

## Mittlere Helligkeit der Silhouette (innerhalb der Maske, 2 px Rand weg) und des Himmels 6..30 Zeilen ueber ihrer Oberkante (je Spalte).
func measure(img: Image, mk: Dictionary) -> Dictionary:
	var m: PackedByteArray = mk["mask"]
	var W: int = mk["w"]
	var H: int = mk["h"]
	var s_sum := 0.0
	var s_n := 0
	var k_sum := 0.0
	var k_n := 0
	var k_all := PackedFloat32Array()   # T233: alle Himmelswerte fuer den Median (Mond, Sterne und Wolken sind Ausreisser nach oben)
	for x in range(2, W - 2):
		var top := -1
		for y in H:
			if m[y * W + x] == 1:
				top = y
				break
		if top < 0:
			continue
		for y in range(top + 2, H):
			if m[y * W + x] == 1 and m[(y - 2) * W + x] == 1 and m[mini(y + 2, H - 1) * W + x] == 1 and m[y * W + x - 2] == 1 and m[y * W + x + 2] == 1:
				s_sum += lum(img.get_pixel(x, y))
				s_n += 1
		for y in range(maxi(top - 30, 0), maxi(top - 6, 0)):
			if m[y * W + x] == 0:
				var lv := lum(img.get_pixel(x, y))
				k_sum += lv
				k_n += 1
				k_all.append(lv)
	k_all.sort()
	# T233: Himmel breit: Band 6..60 Zeilen ueber der hoechsten Maskenzeile, ALLE Spalten (ein ortsgebundener Halo, z. B. um den Mond, bestimmt den Median nicht)
	var top_min := H
	for yy in H:
		var hit := false
		for xx in range(0, W, 4):
			if m[yy * W + xx] == 1:
				hit = true
				break
		if hit:
			top_min = yy
			break
	var wide := PackedFloat32Array()
	for yy in range(maxi(top_min - 60, 0), maxi(top_min - 6, 0)):
		for xx in range(0, W, 2):
			if m[yy * W + xx] == 0:
				wide.append(lum(img.get_pixel(xx, yy)))
	wide.sort()
	return {"sky_wide": wide[wide.size() / 2] if wide.size() > 0 else 0.0, "sil": s_sum / maxf(s_n, 1), "sky": k_sum / maxf(k_n, 1), "sky_med": k_all[k_all.size() / 2] if k_all.size() > 0 else 0.0, "n_sil": s_n, "n_sky": k_n}

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	var preset := OS.get_environment("SEG_WORLD") if OS.get_environment("SEG_WORLD") != "" else "archipel_gross"
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", preset])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.hand.visible = false
	w._hud_layer.visible = false
	w.finds.visible = false
	sg = w.segments
	var spot := clear_spot(3499.0)
	var zl: float = spot["pos"].y
	var yaw: float = spot["yaw"]
	var x: float = spot["pos"].x
	at(x, zl, yaw)
	var t0 := Time.get_ticks_msec()
	while sil_node("1_0") == null and Time.get_ticks_msec() - t0 < 180000:
		await frames(1)
	var sn := sil_node("1_0")
	if sn == null:
		check("Silhouette geladen", false, "")
		quit(1)
		return
	await frames(4)
	# ---------------- Tag: neu gegen alt
	var mk := await mask_of(sn)
	var day_new := await shot()
	var dn := measure(day_new, mk)
	sg.enabled = false
	var keep := sn.material_override
	var old := ShaderMaterial.new()
	old.shader = Shader.new()
	old.shader.code = OLD_SHADER
	old.set_shader_parameter("haze", (keep as ShaderMaterial).get_shader_parameter("haze"))
	sn.material_override = old
	var day_old := await shot()
	sn.material_override = keep
	sg.enabled = true
	var do_ := measure(day_old, mk)
	var day_rel: float = dn["sil"] / maxf(do_["sil"], 1e-6) - 1.0
	day_new.save_png(ProjectSettings.globalize_path("res://renders/154_silhouette_tag.png"))
	print("METRIC Tag 11 Uhr: Silhouette %.3f (alter Shader %.3f, %+.2f %%), Himmel %.3f; Maske %d Pixel" % [dn["sil"], do_["sil"], day_rel * 100.0, dn["sky"], mk["n"]])
	check("Tag unveraendert (+-3 % gegen den alten Shader)", absf(day_rel) <= 0.03, "%+.2f %%" % (day_rel * 100.0))
	# ---------------- Nacht
	w.time_of_day.hour = 0.0
	await frames(6)
	var nmk := await mask_of(sn)
	var night_on := await shot_without([])
	var night_off := await shot_without([sn])
	var vis := diff_band(night_on, night_off)
	var noise := diff_band(night_off, await shot_without([sn]))   # Gegenprobe: zwei Bilder ohne Silhouette (Sterne/Wolken bewegen sich)
	var nm := measure(night_on, nmk)
	sg.enabled = false
	sn.material_override = old
	var night_old := await shot()
	sn.material_override = keep
	sg.enabled = true
	var no_ := measure(night_old, nmk)
	night_on.save_png(ProjectSettings.globalize_path("res://renders/153_silhouette_nacht.png"))
	var over: float = nm["sil"] - nm["sky"]
	var col := Color(0, 0, 0)
	var cn := 0
	var m: PackedByteArray = nmk["mask"]
	for i in m.size():
		if m[i] == 1:
			col += night_on.get_pixel(i % int(nmk["w"]), i / int(nmk["w"]))
			cn += 1
	col /= maxf(cn, 1)
	print("METRIC Nacht 0 Uhr: Silhouette %.3f (vorher %.3f), Himmel daneben %.3f, Abstand %+.3f; Farbe Mittel (%.3f, %.3f, %.3f); Bilddifferenz mit/ohne %d Pixel (Gegenprobe ohne/ohne %d), sichtbare Silhouette (Maske) %d Pixel" % [nm["sil"], no_["sil"], nm["sky"], over, col.r, col.g, col.b, vis, noise, nmk["n"]])
	check("Nacht: mittlere Helligkeit der Silhouette <= 0,25", nm["sil"] <= 0.25, "%.3f" % nm["sil"])
	check("Nacht: 0,06 bis 0,20 ueber dem Himmel daneben", over >= 0.06 and over <= 0.20, "%+.3f" % over)
	check("Nacht: kuehler Blaustich (Blau > Rot)", col.b > col.r + 0.02, "(%.3f, %.3f, %.3f)" % [col.r, col.g, col.b])
	check("Nacht: bei 3,5 km sichtbar (>= 200 Pixel Silhouette in der Maske, Bilddifferenz mit/ohne >= 200 ueber der Gegenprobe)", nmk["n"] >= 200 and vis - noise >= 200, "%d / %d" % [nmk["n"], vis - noise])
	# ---------------- T233: Zielband HERGELEITET statt gesetzt (drei Nachtzeiten)
	# Das feste Band 0,06..0,20 stammte aus dem Ergebnis bei 0 Uhr. Hier wird je Nachtzeit aus dem Himmel daneben abgeleitet:
	# Untergrenze (lesbar) = grosser als die Unterschiedsschwelle: Weber-Anteil 8 % der Himmelshelligkeit, mindestens 4/255 (Quantisierung der 8-Bit-Anzeige);
	# Obergrenze (keine Schneewand) = Himmel + 0,20 und absolut <= 0,25 (Forderung des Tickets). 20 Uhr = Daemmerungsglut am Himmel, 22 Uhr und 0 Uhr = Nachthimmel.
	var rows := []
	for hh in [20.0, 22.0, 0.0]:
		w.time_of_day.hour = hh
		await frames(6)
		var im := await shot_without([])
		var mm := measure(im, nmk)
		sg.enabled = false
		sn.material_override = old
		await frames(1)
		var im_old := await shot()
		sn.material_override = keep
		sg.enabled = true
		var mo := measure(im_old, nmk)
		var sky: float = mm["sky_wide"]
		var lower := maxf(0.08 * sky, 4.0 / 255.0)
		rows.append({"h": hh, "sky": sky, "sky_mean": mm["sky"], "sil": mm["sil"], "over": float(mm["sil"]) - sky, "lower": lower, "old_over": float(mo["sil"]) - sky, "daylight": w.time_of_day.daylight()})
		print("METRIC Nachtzeit %.0f Uhr: Tageslicht %.3f, Himmel breit (Median) %.3f, neben der Silhouette Mittel %.3f / Median %.3f, Silhouette %.3f (+%.3f), abgeleitete Untergrenze +%.3f, Obergrenze +0,200; alter Shader %.3f (+%.3f)" % [hh, rows[-1]["daylight"], sky, mm["sky"], mm["sky_med"], mm["sil"], rows[-1]["over"], lower, mo["sil"], rows[-1]["old_over"]])
	var sky_min := 1e9
	var sky_max := -1e9
	var band_ok := true
	var old_red := true
	for r in rows:
		sky_min = minf(sky_min, r["sky"])
		sky_max = maxf(sky_max, r["sky"])
		band_ok = band_ok and r["over"] >= r["lower"] and r["over"] <= 0.20 and r["sil"] <= 0.25 and r["daylight"] < 0.01
		old_red = old_red and r["old_over"] > 0.20
	check("Grenzfall kommt vor: der Himmel aendert sich ueber die drei Nachtzeiten um >= 0,05 (Daemmerung gegen tiefe Nacht)", sky_max - sky_min >= 0.05, "%.3f .. %.3f" % [sky_min, sky_max])
	check("Abgeleitetes Zielband haelt bei 20, 22 und 0 Uhr: Silhouette ueber dem Himmel um mindestens die Unterschiedsschwelle (8 % bzw. 4/255) und hoechstens 0,20", band_ok, str(rows.map(func(r): return "%.0f Uhr %+.3f (>= %.3f)" % [r["h"], r["over"], r["lower"]])))
	check("Gegenprobe: der alte Shader (weisse Wand) verletzt die Obergrenze zu jeder der drei Nachtzeiten", old_red, str(rows.map(func(r): return "%+.3f" % r["old_over"])))
	w.time_of_day.hour = 0.0
	await frames(4)
	# ---------------- 700 m: echte Kueste, keine Silhouette
	w.time_of_day.hour = 11.0
	var x7 := x_at_dist(699.0, zl)
	var xx := x
	var x12 := x_at_dist(1199.0, zl)
	while xx < x12:   # wie silhouette_check: bis 1,2 km fahren und dort auf die echte Kueste warten, dann weiter bis 700 m
		xx = minf(xx + 25.0, x12)
		at(xx, zl, yaw)
		await frames(1)
	var tw := Time.get_ticks_msec()
	while not sg.pre.get("attached", false) and Time.get_ticks_msec() - tw < 400000:
		await frames(1)
	print("INFO Vorbau bei 1,2 km: %s nach %.1f s" % [sg.prebuild_state(), (Time.get_ticks_msec() - tw) / 1000.0])
	while xx < x7:
		xx = minf(xx + 25.0, x7)
		at(xx, zl, yaw)
		await frames(1)
	await frames(30)
	var vis_sil := []
	for k in sg.sil:
		if sg.sil[k]["node"] != null and (sg.sil[k]["node"] as Node3D).visible:
			vis_sil.append(k)
	print("INFO 700 m: sichtbare Silhouetten %s" % str(vis_sil))
	var on7 := await shot_without([])
	var off7 := await shot_without([sn])   # nur die Silhouette der angesteuerten Insel (1, 0); die naechste (2, 0) darf dahinter stehen
	var px7 := diff_band(on7, off7)
	var n7 := diff_band(off7, await shot_without([sn]))
	print("INFO 700 m Gegenprobe ohne/ohne: %d Pixel" % n7)
	print("METRIC 700 m: Segment %s (echte Insel geladen), Silhouette (1, 0) sichtbar %s, Differenz mit/ohne diese Silhouette %d Pixel" % [sg.key_of(sg.cur), str(sn.visible), px7])
	check("700 m: 0 Pixel Silhouette der Insel (echte Kueste steht)", px7 == 0 and not sn.visible and (sg.cur == Vector2i(1, 0) or sg.pre.get("attached", false)), "%d" % px7)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
