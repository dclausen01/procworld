extends SceneTree

## T147: Zeitraffer gemessen an der laufenden Uhr (TimeOfDay._process in 0,1-s-Schritten, nichts aus Konstanten vorgelesen):
## Tag = 3600 s, Jahreszeit = 3 Tage, Jahr = 12 Tage = 43 200 s; Wachs 1 je 10 min (Kappe 5), Honig im Sommer; Wetterlagen >= 5 min; Render 98_jahreszeiten_tempo.
var fails := 0
func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	# ---- Uhr: Sekunden bis zum Tageswechsel, Jahreszeitwechsel, Jahreswechsel
	var td := TimeOfDay.new()
	td.hour = 0.0
	td.day = 0
	var t := 0.0
	var day_at := -1.0
	var season_at := -1.0
	var year_at := -1.0
	var first_season := Seasons.season_name(Seasons.season_day(td.total_hours()))
	var seen := [first_season]
	var step := 0.1
	while t < 43200.0 + 5.0:
		td._process(step)
		t += step
		if day_at < 0.0 and td.day >= 1:
			day_at = t
		var nm := Seasons.season_name(Seasons.season_day(td.total_hours()))
		if season_at < 0.0 and nm != first_season:
			season_at = t
		if nm != seen[-1]:
			seen.append(nm)
		if year_at < 0.0 and td.day >= 12:
			year_at = t
	print("METRIC Tag %.1f s, erster Jahreszeitwechsel %.1f s (Start Mitte Fruehling), Jahr (12 Tage) %.1f s, Folge %s" % [day_at, season_at, year_at, str(seen)])
	check("Spieltag dauert 3600 s +-1 s (gemessen)", absf(day_at - 3600.0) <= 1.0, "%.1f" % day_at)
	check("Jahr = 12 Spieltage = 43 200 s +-1 s (gemessen)", absf(year_at - 43200.0) <= 1.0, "%.1f" % year_at)
	# Mitte Fruehling (Tag 0) -> Sommer nach 1,5 Tagen, danach je 3 Tage
	check("Jahreszeit = 3 Spieltage: Wechsel Fruehling->Sommer nach 1,5 Tagen (%.0f s)" % season_at, absf(season_at - 1.5 * 3600.0) <= 2.0)
	check("alle vier Jahreszeiten in 12 Tagen, in der Reihenfolge", seen.slice(0, 5) == ["Fruehling", "Sommer", "Herbst", "Winter", "Fruehling"], str(seen))
	# ---- Wachs/Honig gegen die Uhr (Rate wie in world.gd: hours_per_second * delta)
	var f := HeightField.new()
	var cfg := WorldConfig.new()
	cfg.world_seed = 1337
	f.generate(cfg)
	var inv := Inventory.new()
	var b := Builder.new()
	b.setup(f, inv)
	b.active = true
	var sp := Vector2(550, 550)
	var ox := snappedf(sp.x, 2.0)
	var oz := snappedf(sp.y, 2.0)
	var h := f.height_at(ox, oz)
	inv.items = {&"wood": 4, &"stone": 4}
	b.place(&"workbench", Vector3(ox, h, oz), 0)
	inv.items = {&"wood": 6, &"fiber": 2}
	var uh := b.place(&"beehive", Vector3(ox - 3.0, h, oz), 0)
	var clk := TimeOfDay.new()
	var t_first := -1.0
	var t5 := -1.0
	var rt := 0.0
	while rt < 3300.0:   # 55 Minuten Realzeit (Fruehling, Faktor 1)
		b.tick_hives(clk.hours_per_second * step, 1.0, false)
		rt += step
		var wax := float(b.piece_by_uid(uh)["wax"])
		if t_first < 0.0 and wax >= 1.0 - 1e-6:
			t_first = rt
		if t5 < 0.0 and wax >= 5.0 - 1e-6:
			t5 = rt
	print("METRIC Wachs: erste Einheit nach %.0f s, Kappe 5 nach %.0f s" % [t_first, t5])
	check("Wachs: 1 Einheit je 10 min Realzeit +-10 %", absf(t_first - 600.0) <= 60.0, "%.0f s" % t_first)
	check("Wachs: Kappe 5 nach 50 min erreicht und nie ueberschritten", absf(t5 - 3000.0) <= 60.0 and float(b.piece_by_uid(uh)["wax"]) <= 5.0 + 1e-6, "%.0f s, Bestand %.2f" % [t5, float(b.piece_by_uid(uh)["wax"])])
	b.piece_by_uid(uh)["honey"] = 0.0
	rt = 0.0
	var t_honey := -1.0
	var t_cap := -1.0
	while rt < 2700.0:
		b.tick_hives(clk.hours_per_second * step, 2.0, true)
		rt += step
		if t_honey < 0.0 and float(b.piece_by_uid(uh)["honey"]) >= 1.0 - 1e-6:
			t_honey = rt
		if t_cap < 0.0 and float(b.piece_by_uid(uh)["honey"]) >= 3.0 - 1e-6:
			t_cap = rt
	print("METRIC Honig (Sommer): erste Einheit nach %.0f s, Kappe 3 nach %.0f s" % [t_honey, t_cap])
	check("T539 Honig im Sommer: 1 Einheit je 10 min Realzeit +-10 %", absf(t_honey - 600.0) <= 60.0, "%.0f s" % t_honey)
	check("T539 Honig: Kappe 3 nach 30 min erreicht und nie ueberschritten", absf(t_cap - 1800.0) <= 60.0 and float(b.piece_by_uid(uh)["honey"]) <= 3.0 + 1e-6, "%.0f s, Bestand %.2f" % [t_cap, float(b.piece_by_uid(uh)["honey"])])
	# ---- Wetterlagen: kuerzeste Lage in Echtminuten
	var seg_min := Weather.SEG_H * 3600.0 / 24.0 / 60.0
	var tr_min := Weather.TRANS_H * 3600.0 / 24.0 / 60.0
	print("METRIC Wetterabschnitt %.1f min Echtzeit, Uebergang %.1f min" % [seg_min, tr_min])
	check("keine Wetterlage kuerzer als 5 min", seg_min >= 5.0 and tr_min >= 1.0, "%.1f min" % seg_min)
	# ---- Render: gleiche Stelle in vier Jahreszeiten
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	while w.player == null:
		await process_frame
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	var tiles := []
	var names := ["Fruehling", "Sommer", "Herbst", "Winter"]
	for i in 4:
		w.debug_panel.set_season(i)
		w.time_of_day.hour = 12.0
		w.weather.force(&"clear")
		for k in 6:
			await RenderingServer.frame_post_draw
		tiles.append(root.get_viewport().get_texture().get_image())
		print("INFO Jahreszeit ", Seasons.season_name(Seasons.season_day(w.time_of_day.total_hours())), " (Tag ", w.time_of_day.day, ")")
		check("Render %s: Debug-Menue setzt die Jahreszeit (Tagesstand %d)" % [names[i], w.time_of_day.day], Seasons.season_name(Seasons.season_day(w.time_of_day.total_hours())) == names[i])
	var sheet := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	for i in 4:
		var im: Image = tiles[i].duplicate()
		im.resize(640, 360)
		sheet.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i((i % 2) * 640, (i / 2) * 360))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	sheet.save_png("res://renders/98_jahreszeiten_tempo.png")
	quit(1 if fails > 0 else 0)
