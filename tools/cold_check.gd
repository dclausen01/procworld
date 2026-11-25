extends SceneTree

## T160: Kaltes Wasser. Winter 30 s im Wasser -> 6 Viertel (+-1), Sommer 0, Winter an Land 0; Band "Eiskaltes Wasser!" genau einmal je Sitzung (auch nach
## Wiedereintauchen), Herzen pulsieren; Schonzeit greift nicht (in den ersten 2 s Schaden, auch direkt nach einem Treffer), Nachwachsen zurueckgesetzt;
## Ohnmacht im Wasser -> an Land am Startpunkt; echte Physik: Schwimmzustand greift. Render 112.
var fails := 0
var w: Node
const DT := 1.0 / 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func run(cw: ColdWater, secs: float, swim: bool, season: int) -> void:
	var t := 0.0
	while t < secs - 1e-9:
		w.weather.season_day = DebugPanel.SEASON_MID[season]
		w.player.swimming = swim
		cw.advance(DT)
		w.vitals.advance(DT)
		t += DT

func _initialize() -> void:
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
	w.weather.set_process(false)
	w.creatures.set_process(false)
	w.wildlife.set_process(false)
	var cw: ColdWater = w.cold
	cw.set_process(false)
	var vit: Vitals = w.vitals
	var fb: FindsBanner = w.finds
	fb.set_process(false)
	check("T160 Baustein angelegt (Winter = Jahreszeit 3)", cw != null and Seasons.index(DebugPanel.SEASON_MID[3]) == 3, "")

	# --- Sommer 30 s im Wasser: nichts ---
	run(cw, 30.0, true, 1)
	var summer := 12 - vit.quarters
	# --- Winter an Land 30 s: nichts ---
	run(cw, 30.0, false, 3)
	var land := 12 - vit.quarters
	check("Gegenprobe: Sommer 30 s im Wasser 0 Viertel, Winter 30 s an Land 0", summer == 0 and land == 0 and fb.log.is_empty(), "Sommer %d, Land %d" % [summer, land])
	# --- Winter 30 s im Wasser ---
	var tl := []
	var t := 0.0
	var first_at := -1.0
	while t < 30.0 - 1e-9:
		run(cw, 0.5, true, 3)
		t += 0.5
		if first_at < 0.0 and vit.quarters < 12:
			first_at = t
		if absf(fmod(t, 5.0)) < 0.01:
			tl.append("%.0fs:%d" % [t, vit.quarters])
	var lost := 12 - vit.quarters
	print("METRIC winterwasser 30 s: %d Viertel weg (%s), erstes nach %.1f s, Band %d mal, Nachwachsen zurueckgesetzt (%.1f s seit Schaden)" % [lost, ", ".join(tl), first_at, cw.announce_count, vit.since_hit])
	check("T160 Winter, 30 s im Wasser: 6 Viertel Schaden (+-1)", absf(lost - 6) <= 1, "%d" % lost)
	check("T160 Band 'Eiskaltes Wasser!' beim ersten Eintauchen, Herzen pulsieren", cw.announce_count == 1 and fb.log.has("Eiskaltes Wasser!") and float(w.ui._hearts.pulse) > 0.0, "%d, Puls %.2f" % [cw.announce_count, float(w.ui._hearts.pulse)])
	check("T160 Nachwachsen zurueckgesetzt (seit dem letzten Viertel < 5 s)", vit.since_hit < 5.0, "%.1f s" % vit.since_hit)
	# auftauchen, wieder eintauchen: kein zweites Band
	run(cw, 3.0, false, 3)
	run(cw, 3.0, true, 3)
	var bands := fb.log.filter(func(x): return x == "Eiskaltes Wasser!").size() + fb._queue.filter(func(e): return e["text"] == "Eiskaltes Wasser!").size() - (1 if not fb._queue.is_empty() and fb._queue[0]["text"] == "Eiskaltes Wasser!" and fb.log.has("Eiskaltes Wasser!") else 0)
	check("T160 Wiedereintauchen: kein zweites Band (Zaehler 1 je Sitzung)", cw.announce_count == 1 and fb.log.count("Eiskaltes Wasser!") == 1, "Zaehler %d, gezeigt %d" % [cw.announce_count, fb.log.count("Eiskaltes Wasser!")])
	# --- Schonzeit greift nicht ---
	vit.restore()
	run(cw, 3.0, false, 3)
	vit.damage(4)   # Treffer: 1 s Schonzeit
	var q0 := vit.quarters
	run(cw, 1.9, true, 3)
	print("METRIC schonzeit nach Treffer %d -> %d Viertel in 1,9 s Wasser (Schonzeit noch %.2f s beim Eintauchen)" % [q0, vit.quarters, Vitals.INVULN_S])
	check("T160 Schonzeit greift nicht: in den ersten 2 s im Wasser geht schon ein Viertel ab (direkt nach einem Treffer)", vit.quarters == q0 - 1, "%d -> %d" % [q0, vit.quarters])

	# --- Ohnmacht im Wasser -> an Land am Startpunkt ---
	var deep := Vector2.INF
	var f: HeightField = w.terrain
	for r in range(30, 400, 10):
		for a in 24:
			var c := Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * float(r)
			if f.water_surface_at(c.x, c.y) - f.height_at(c.x, c.y) > 3.0:
				deep = c
				break
		if deep != Vector2.INF:
			break
	run(cw, 0.5, false, 3)   # kurz an Land: die Frist beginnt beim naechsten Eintauchen neu
	w.player.place_at(deep.x, deep.y)
	vit.quarters = 1
	vit.invuln = 0.0
	var fainted := [false]
	vit.fainted.connect(func(): fainted[0] = true, CONNECT_ONE_SHOT)
	var tf := 0.0
	while not fainted[0] and tf < 3.0:   # bis zur Ohnmacht (danach steht er an Land und schwimmt nicht mehr)
		run(cw, DT, true, 3)
		tf += DT
	var pp: Vector3 = w.player.position
	var sp: Vector2 = f.find_spawn()
	print("METRIC ohnmacht im wasser: danach bei (%.1f, %.1f), %.1f m ueber dem Wasser, %d Viertel, Startpunkt (%.1f, %.1f)" % [pp.x, pp.z, f.above_water_at(pp.x, pp.z), vit.quarters, sp.x, sp.y])
	check("T160 Ohnmacht im Wasser: danach an Land am Startpunkt (nicht im Wasser), aufgefuellt", f.above_water_at(pp.x, pp.z) > 0.5 and Vector2(pp.x, pp.z).distance_to(sp) < 3.0 and vit.quarters == 12, "")

	# --- echte Physik: Schwimmzustand greift, Render 112 ---
	run(cw, 0.5, false, 3)   # nach der Ohnmacht an Land (die Frist beginnt neu)
	w.weather.season_day = DebugPanel.SEASON_MID[3]
	w.weather.force_season(DebugPanel.SEASON_MID[3])
	w.weather.set_process(true)
	w.player.place_at(deep.x, deep.y)
	w.player.position.y = f.water_surface_at(deep.x, deep.y) - 0.5
	w.player.set_physics_process(true)
	cw.announced = false
	var q1 := vit.quarters
	cw.set_process(true)
	fb.set_process(true)
	fb.log.clear()
	var d0 := cw.dealt
	var t0 := Time.get_ticks_msec()
	var nfr := 0
	while Time.get_ticks_msec() - t0 < 10000 and cw.dealt == d0:   # bis zum ersten Abzug (wenige Bilder je Sekunde auf dieser Maschine)
		await process_frame
		nfr += 1
	print("INFO physik: %d Bilder in %.1f s Echtzeit" % [nfr, (Time.get_ticks_msec() - t0) / 1000.0])
	cw.set_process(false)
	print("METRIC physik: schwimmt %s, Viertel %d -> %d" % [str(w.player.swimming), q1, vit.quarters])
	check("T160 echte Physik: im tiefen Wasser schwimmt der Spieler, im Winter gehen Viertel ab", w.player.swimming and vit.quarters < q1, "")
	w.time_of_day.hour = 11.0
	w._hud_layer.visible = true
	fb.set_process(false)
	fb.advance(0.5)
	await frames(8)
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/112_winterwasser.png"))
	print("INFO Render renders/112_winterwasser.png")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
