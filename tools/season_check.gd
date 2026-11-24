extends SceneTree

## T47: Jahreszeiten in der echten Szene (Xvfb/Vulkan). Je eine Ansicht pro Jahreszeit (Zeit steht, 12:00, klar), Messwerte aus den
## Bildern (Vegetationsfarbe auf der Wiese, Schneeanteil (blaeulich-hell) an der Bergflanke, Blumen), Sonnenbahn je Jahreszeit und Lebendtest
## mit laufender Zeit. Aufruf ueber tools/season_check.sh. Schreibt renders/33_season_*.png.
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

func mean_rgb(img: Image, r: Rect2i) -> Color:
	var s := Vector3.ZERO
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			s += Vector3(c.r, c.g, c.b)
			n += 1
	s /= float(maxi(n, 1))
	return Color(s.x, s.y, s.z)

func white_frac(img: Image, r: Rect2i) -> float:
	var n := 0
	var tot := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			tot += 1
			# Schnee: hell-bläulich (im Schatten blaugrau, in der Sonne weiss); Fels ist grau-braun (b nicht ueber r), Himmel ist in allen Jahreszeiten gleich
			if c.b > 0.40 and c.b - c.r > 0.05 and c.b >= c.g:
				n += 1
	return float(n) / float(tot)

## Anteil gelb-orange Vegetationspixel (Rot deutlich ueber Gruen, Blau darunter) in r; Himmel/Schnee/Wasser (Blau vorn) zaehlen nicht.
func orange_frac(img: Image, r: Rect2i) -> float:
	var n := 0
	var tot := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			if c.b > c.g:
				continue
			tot += 1
			if c.r > c.g + 0.04 and c.r > c.b + 0.08:
				n += 1
	return float(n) / float(maxi(tot, 1))

func dist(a: Color, b: Color) -> float:
	return sqrt((a.r - b.r) * (a.r - b.r) + (a.g - b.g) * (a.g - b.g) + (a.b - b.b) * (a.b - b.b))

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
	var player: PlayerController = w.player
	# Wiese: feuchte, flache Stelle abseits von Wasser (Hoehe 12..60 m), Blick zu einer Bergflanke mit Hoehen zwischen Winter- und Sommerschneegrenze
	var best := Vector2.ZERO
	var best_score := -1e9
	var best_yaw := 0.0
	for oz in range(-400, 401, 20):
		for ox in range(-400, 401, 20):
			var h0 := f.height_at(ox, oz)
			if h0 < f.water_level + 6.0 or h0 > 80.0 or f.moisture_at(ox, oz) < 0.40:
				continue
			var lo := 1e9
			var hi := -1e9
			for qz in range(-6, 7, 3):
				for qx in range(-6, 7, 3):
					var hh := f.height_at(ox + qx, oz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo > 4.0:
				continue
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(s["pos"].x - ox, s["pos"].z - oz).length() < 30.0:
					near_ruin = true
			if near_ruin:
				continue
			for yi in 8:
				var yaw := float(yi) * TAU / 8.0
				var dirv := Vector2(-sin(yaw), -cos(yaw))
				var slope_pts := 0
				for dd in range(150, 501, 25):
					var p := Vector2(ox, oz) + dirv * float(dd)
					var hp := f.height_at(p.x, p.y)
					if hp > 75.0 and hp < 160.0:
						slope_pts += 1
				var sc := float(slope_pts) - (hi - lo)
				if sc > best_score:
					best_score = sc
					best = Vector2(ox, oz)
					best_yaw = yaw
	check("T47 Standort mit Wiese und Bergflanke gefunden", best_score > 3.0, "Standort %s, Blickrichtung %.0f Grad, Bergpunkte %.0f" % [str(best), rad_to_deg(best_yaw), best_score])
	player.place_at(best.x, best.y)
	player.yaw = best_yaw
	player.pitch = 0.22
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	var meadow := Rect2i(0, 520, 1280, 200)
	var slope := Rect2i(0, 80, 1280, 300)
	var res := {}
	var seasons := {&"spring": Seasons.mid(0), &"summer": Seasons.mid(1), &"autumn": Seasons.mid(2), &"winter": Seasons.mid(3)}
	for name in seasons:
		wt.force_season(seasons[name])
		await frames(3)
		var img: Image = await shot()
		img.save_png("res://renders/33_season_%s.png" % name)
		var col := mean_rgb(img, meadow)
		var ts: TimeOfDay = w.time_of_day
		res[name] = {
			"meadow": col,
			"rg": col.r / maxf(col.g, 1e-4),
			"white": white_frac(img, slope),
			"orange": orange_frac(img, meadow),
			"bloom": float(w.flowers.material.get_shader_parameter("bloom")),
			"temp": Seasons.temperature(seasons[name]),
			"snow_line": Seasons.snow_line(seasons[name]),
			"len": Seasons.day_length_h(seasons[name]),
			"shift": ts.day_shift,
			"tint": w.terrain.terrain_material.get_shader_parameter("season_tint"),
		}
		print("INFO T47 %s: Wiese RGB (%.3f %.3f %.3f) R/G %.3f, Schneeanteil Bergflanke %.3f, Bluete %.2f, Temperatur %.1f Grad, Schneegrenze %.0f m, Tageslaenge %.2f h" % [name, col.r, col.g, col.b, res[name]["rg"], res[name]["white"], res[name]["bloom"], res[name]["temp"], res[name]["snow_line"], res[name]["len"]])
	var rs: Dictionary = res[&"spring"]
	var ru: Dictionary = res[&"summer"]
	var ra: Dictionary = res[&"autumn"]
	var rw: Dictionary = res[&"winter"]
	check("T47 Vegetationsfarbe Sommer gegen Winter deutlich verschieden (Abstand > 0,08)", dist(ru["meadow"], rw["meadow"]) > 0.08, "Abstand %.3f" % dist(ru["meadow"], rw["meadow"]))
	check("T47 Herbst hat das hoechste Rot/Gruen-Verhaeltnis", ra["rg"] > rs["rg"] and ra["rg"] > ru["rg"] and ra["rg"] > rw["rg"], "Fruehling %.3f, Sommer %.3f, Herbst %.3f, Winter %.3f" % [rs["rg"], ru["rg"], ra["rg"], rw["rg"]])
	check("T49 Herbst: Rot/Gruen mindestens 1,35-mal so hoch wie im Sommer", ra["rg"] >= 1.35 * ru["rg"], "Herbst %.3f, Sommer %.3f, Faktor %.2f" % [ra["rg"], ru["rg"], ra["rg"] / ru["rg"]])
	check("T49 Herbst: mindestens 15 % der Vegetationspixel gelb-orange", ra["orange"] >= 0.15 and ru["orange"] < 0.05 and rs["orange"] < 0.05 and rw["orange"] < 0.05, "Herbst %.3f, Fruehling %.3f, Sommer %.3f, Winter %.3f" % [ra["orange"], rs["orange"], ru["orange"], rw["orange"]])
	check("T47 Schneegrenze: Schneeanteil (blaeulich-hell) an der Bergflanke steigt im Winter um mindestens 10 Punkte", rw["white"] >= ru["white"] + 0.10, "Sommer %.3f, Winter %.3f (Grenze 165 m gegen 65 m)" % [ru["white"], rw["white"]])
	check("T47 Blumen: Fruehling/Sommer voll, Herbst weniger, Winter keine", rs["bloom"] == 1.0 and ru["bloom"] == 1.0 and ra["bloom"] < 1.0 and ra["bloom"] > 0.0 and rw["bloom"] == 0.0, "%.2f / %.2f / %.2f / %.2f" % [rs["bloom"], ru["bloom"], ra["bloom"], rw["bloom"]])
	check("T47 Sonnenbahn: Tageslaenge Winter < 9 h, Sommer > 15 h", rw["len"] < 9.0 and ru["len"] > 15.0 and absf(rs["len"] - 12.0) < 0.01, "Winter %.2f, Sommer %.2f, Fruehling %.2f h" % [rw["len"], ru["len"], rs["len"]])
	check("T47 neutraler Fruehling: Toenung weiss, Sonnenbahn unveraendert", rs["tint"] == Vector3(1, 1, 1) and rs["shift"] == 0.0, "%s, day_shift %.3f" % [str(rs["tint"]), rs["shift"]])
	# Sonne im Bild: Mittagshoehe Winter niedriger (aus der Szene, nicht nur der Formel)
	wt.force_season(Seasons.mid(1))
	await frames(2)
	var elev_summer: float = w.time_of_day.elevation(12.0)
	wt.force_season(Seasons.mid(3))
	await frames(2)
	var elev_winter: float = w.time_of_day.elevation(12.0)
	check("T47 Mittagssonne im Winter niedriger (Szene)", elev_winter < elev_summer - 0.1, "Hoehe %.3f gegen %.3f" % [elev_winter, elev_summer])
	# Lebendtest: Zeit laeuft, Jahreszeit folgt der Spielzeit (Tag 20 = Winter), Niederschlag bei Frost = Schnee
	wt.force_season(3.0)
	w.time_of_day.day = 20
	w.time_of_day.hour = 8.0
	wt.follow_time = true
	w.time_of_day.hours_per_second = 0.5
	await frames(4)
	var th: float = w.time_of_day.total_hours()
	w.time_of_day.hours_per_second = 0.0
	var expect_sd := Seasons.season_day(th)
	check("T47 laufende Zeit: Jahreszeit folgt der Spielzeit (Winter)", Seasons.season_name(wt.season_day) == "Winter" and absf(wt.season_day - expect_sd) < 0.5, "Jahrestag %.2f (Modell %.2f), %s, %.1f Grad" % [wt.season_day, expect_sd, Seasons.season_name(wt.season_day), wt.temperature])
	check("T47 Winter: Terrain-Shader hat die gesenkte Schneegrenze", float(w.terrain.terrain_material.get_shader_parameter("season_snow_line")) < 100.0, "%.0f m" % float(w.terrain.terrain_material.get_shader_parameter("season_snow_line")))
	quit(1 if fails > 0 else 0)
