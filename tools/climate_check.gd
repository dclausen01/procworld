extends SceneTree

## T301: Klima je Inseltyp. Aufruf ueber tools/climate_check.sh.
## Teil 1 (rein): Schneegrenzen ueber das Jahr, Schneestunden ueber 12 Spieltage (echtes Wettermodell Weather.at), Farbton-Versatz.
## Teil 2 (xvfb): dieselbe Welt, derselbe Blick, Inseltyp umgeschaltet ueber den Spielweg (Weather.set_island nach dem Segmentaufbau):
## Bildfarbe je Typ, Heimat unveraendert, Sand-/Felsfarbe im Shader, Silhouetten-Grundton der echten Nachbar-Silhouetten.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func line_range(t: StringName) -> Vector2:
	var lo := 1e9
	var hi := -1e9
	for k in 1200:
		var sd := float(k) / 100.0   # 12 Tage in 0,01-Tag-Schritten
		var l := IslandClimate.snow_line(t, sd)
		lo = minf(lo, l)
		hi = maxf(hi, l)
	return Vector2(lo, hi)

func snow_hours(t: StringName, seed_v: int, height: float) -> float:
	var ip := IslandClimate.params(t)
	var n := 0
	for k in 12 * 24 * 4:   # 12 Spieltage, Viertelstunden
		var w := Weather.at(seed_v, float(k) * 0.25, height, float(ip["temp"]), float(ip["wet"]))
		if w["snow"] > 0.1:
			n += 1
	return n * 0.25

func precip_hours(t: StringName, seed_v: int) -> float:
	var ip := IslandClimate.params(t)
	var n := 0
	for k in 12 * 24 * 4:
		var w := Weather.at(seed_v, float(k) * 0.25, 0.0, float(ip["temp"]), float(ip["wet"]))
		if w["snow"] + w["rain"] > 0.1:
			n += 1
	return n * 0.25

func pure() -> void:
	var nord := line_range(&"nord")
	var heim := line_range(&"heimat")
	print("METRIC t301 Schneegrenze nord %.1f..%.1f, heimat %.1f..%.1f, fels %s" % [nord.x, nord.y, heim.x, heim.y, str(line_range(&"fels"))])
	check("T301 Nord: Sommer 120 m, Wintertiefpunkt 20 m (+-1)", absf(nord.y - 120.0) <= 1.0 and absf(nord.x - 20.0) <= 1.0, str(nord))
	check("T301 Heimat unveraendert 165 / 65 m", absf(heim.y - 165.0) <= 0.01 and absf(heim.x - 65.0) <= 1.0, str(heim))
	var same := true
	for k in 120:
		same = same and is_equal_approx(IslandClimate.snow_line(&"mischwald", k * 0.1), Seasons.snow_line(k * 0.1))
	check("T301 Mischwald = Seasons.snow_line (gleiche Formel wie vorher)", same)
	check("T301 Tropen und Vulkan: nie Jahreszeitschnee", line_range(&"tropen").x >= 164.0 and line_range(&"vulkan").x >= 164.0, str(line_range(&"tropen")))
	var tot_h := 0.0
	var tot_n := 0.0
	var tot_t := 0.0
	for s in [1337, 42, 7]:
		tot_h += snow_hours(&"heimat", s, 40.0)
		tot_n += snow_hours(&"nord", s, 40.0)
		tot_t += snow_hours(&"tropen", s, 40.0)
	var ratio := tot_n / maxf(tot_h, 0.25)
	print("METRIC t301 Schneestunden in 40 m (3 Seeds x 12 Tage): heimat %.1f, nord %.1f (x%.2f), tropen %.1f" % [tot_h, tot_n, ratio, tot_t])
	check("T301 Nord schneit >= 1,8x so lange wie Heimat", tot_h > 0.0 and ratio >= 1.8, "x%.2f" % ratio)
	check("T301 Tropen: 0 Schneestunden", tot_t == 0.0, "%.1f" % tot_t)
	var ph := precip_hours(&"heimat", 1337)
	var pv := precip_hours(&"vulkan", 1337)
	var pt := precip_hours(&"tropen", 1337)
	print("METRIC t301 Niederschlagsstunden Seed 1337: heimat %.1f, tropen %.1f, vulkan %.1f" % [ph, pt, pv])
	check("T301 Vulkan trockener (< 0,6x Heimat), Tropen feuchter (> 1,1x)", pv < 0.6 * ph and pt > 1.1 * ph, "%.1f / %.1f / %.1f" % [ph, pt, pv])
	check("T301 Heimat-Toenung neutral (1,1,1)", IslandClimate.veg_tint(&"heimat", 1234) == Color(1, 1, 1) and IslandClimate.veg_tint(&"mischwald", 99) == Color(1, 1, 1))
	# Farbton-Versatz: ueber 200 Segment-Seeds hoechstens +-8 Grad, und er streut wirklich (nicht immer 0)
	var g := IslandClimate.BASE_GREEN
	var maxd := 0.0
	var spread := 0.0
	var base_t: Color = IslandClimate.params(&"moor")["tint"]
	for s in range(1, 201):
		var t := IslandClimate.veg_tint(&"moor", s)
		var c := Color(g.r * t.r / base_t.r, g.g * t.g / base_t.g, g.b * t.b / base_t.b)
		var d := absf(fposmod(c.h - g.h + 0.5, 1.0) - 0.5) * 360.0
		maxd = maxf(maxd, d)
		spread += d
	print("METRIC t301 Farbton-Versatz je Segment: max %.2f Grad, Mittel %.2f Grad" % [maxd, spread / 200.0])
	check("T301 Farbton-Versatz <= 8 Grad und vorhanden (Mittel >= 2)", maxd <= 8.01 and spread / 200.0 >= 2.0, "max %.2f" % maxd)

## Mittlere Farbe der unteren Bildhaelfte (Gelaende und Gras im Blick).
func mean_low(img: Image) -> Color:
	var acc := Color(0, 0, 0)
	var n := 0
	for y in range(img.get_height() / 2 + 40, img.get_height() - 130, 3):
		for x in range(0, img.get_width(), 3):
			acc += img.get_pixel(x, y)
			n += 1
	return Color(acc.r / n, acc.g / n, acc.b / n)

func rel_diff(a: Color, b: Color) -> float:
	return (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / maxf(a.r + a.g + a.b, 0.01) * 100.0

func scene() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	w.config = WorldConfig.new()
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.season_day = 7.5   # Sommer-Mitte
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.finds.visible = false
	w.ui.visible = false
	var p: PlayerController = w.player
	var c: Vector3 = w._coast_point()
	p.place_at(c.x + 30.0, c.z + 30.0)
	p.yaw = atan2(30.0, 30.0)
	await physics_frame
	await frames(20)
	var base := mean_low(root.get_viewport().get_texture().get_image())
	var seed_v: int = w.seg_seed
	w.weather.set_island(&"heimat", seed_v)
	await frames(6)
	var heim := mean_low(root.get_viewport().get_texture().get_image())
	check("T301 Heimat nach set_island unveraendert (< 0,5 %)", rel_diff(base, heim) < 0.5, "%.2f %%" % rel_diff(base, heim))
	var tm: ShaderMaterial = w.terrain.terrain_material
	for t in [&"nord", &"tropen", &"vulkan", &"moor", &"fels"]:
		w.weather.set_island(t, seed_v)
		await frames(6)
		var img := root.get_viewport().get_texture().get_image()
		img.save_png("res://renders/t301_klima_%s.png" % t)
		var m := mean_low(img)
		var d := rel_diff(heim, m)
		print("METRIC t301 Bildfarbe %s: %s, Abstand zur Heimat %.1f %%" % [t, str(m), d])
		if t in [&"nord", &"tropen", &"vulkan"]:
			check("T301 %s sichtbar anders (8..35 %% Farbabstand)" % t, d >= 8.0 and d <= 35.0, "%.1f %%" % d)
		else:
			check("T301 %s erkennbar anders (>= 3 %%)" % t, d >= 3.0, "%.1f %%" % d)
		var sc: Vector3 = tm.get_shader_parameter("sand_color")
		var want: Color = IslandClimate.params(t)["sand"]
		check("T301 %s: Sandfarbe im Gelaende-Shader" % t, sc.is_equal_approx(Vector3(want.r, want.g, want.b)), str(sc))
	w.weather.set_island(&"heimat", seed_v)
	# Silhouetten: die echten Nachbar-Silhouetten (Thread) tragen den Grundton ihres Typs
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		var ready := 0
		for k in w.segments.sil:
			if w.segments.sil[k]["node"] != null:
				ready += 1
		if ready >= 3:
			break
		await frames(5)
	var good := 0
	var total := 0
	var seen := {}
	for k in w.segments.sil:
		var nd = w.segments.sil[k]["node"]
		if nd == null:
			continue
		total += 1
		var parts: PackedStringArray = k.split("_")
		var typ: StringName = w.segments.island_type(Vector2i(int(parts[0]), int(parts[1])))
		var fc: Color = (nd.material_override as ShaderMaterial).get_shader_parameter("far_col")
		seen[typ] = fc
		var want: Color = IslandClimate.params(typ)["sil"]
		if absf(fposmod(fc.h - want.h + 0.5, 1.0) - 0.5) * 360.0 <= 10.0 and absf(fc.v - want.v) < 0.02:
			good += 1
	print("METRIC t301 Silhouetten: %d gebaut, %d mit dem Grundton ihres Typs, Typen %s" % [total, good, str(seen.keys())])
	check("T301 Silhouetten im Grundton ihres Inseltyps (+-10 Grad)", total >= 3 and good == total, "%d/%d" % [good, total])
	var distinct := {}
	for typ in seen:
		distinct[str(seen[typ])] = true
	check("T301 verschiedene Typen haben verschiedene Silhouettentoene", distinct.size() == seen.size() and seen.size() >= 2, str(seen))

func _initialize() -> void:
	pure()
	if not "--pure" in OS.get_cmdline_user_args():
		await scene()
	print("RESULT ", "OK" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)
