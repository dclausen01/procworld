extends SceneTree

## T140: Flugdrachen ohne Bild (headless): Rezept, Start nur von erhoehtem Grund, Gleitzahl 8 / 12 (Windstein), W/S, Kurvenradius, KEINE Thermik, Windabdrift,
## Landung / Wasser / Absturz, liegengebliebener Drachen im Spielstand. Der Flug wird mit festem dt = 1/60 durch PlayerController.step() getrieben.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

## dt-Schritte mit Eingabe `move`; gibt {dist, drop, speed, sink, max_up, pos}.
func fly(seconds: float, move: Vector2) -> Dictionary:
	var p: PlayerController = w.player
	var start: Vector3 = p.position
	var max_up := -1e9
	var steps := int(seconds * 60.0)
	for i in steps:
		var y0 := p.position.y
		w.glider._process(1.0 / 60.0)
		p.step(1.0 / 60.0, move, false, false)
		max_up = maxf(max_up, p.position.y - y0)
		if not p.gliding:
			break
	return {"dist": Vector2(p.position.x - start.x, p.position.z - start.z).length(), "drop": start.y - p.position.y, "speed": p.glide_speed, "sink": p.glide_sink, "max_up": max_up, "pos": p.position, "start": start}

func begin_flight_at(pos: Vector3, yaw := 0.0) -> void:
	var p: PlayerController = w.player
	p.gliding = false
	p.position = pos
	p.yaw = yaw
	p.rotation.y = yaw
	p.start_glide()

## Drachen aus dem Gepaeck auslegen (Tab - Auslegen): Spieler auf pos, die erste von 8 Blickrichtungen, in der place_carried gelingt.
## T217: Auslegen geht jetzt ueberall an Land - deshalb zuerst die Richtung mit dem groessten Gefaelle (eigene Rechnung, 1,5 .. 26,5 m voraus),
## damit der Start danach nicht bergauf zeigt.
func lay_ahead(pos: Vector3) -> bool:
	var p: PlayerController = w.player
	var ks := range(8)
	var fall := func(k: int) -> float:
		var d := Vector2(-sin(TAU * k / 8.0), -cos(TAU * k / 8.0))
		return w.terrain.height_at(pos.x + d.x * 1.5, pos.z + d.y * 1.5) - w.terrain.height_at(pos.x + d.x * 26.5, pos.z + d.y * 26.5)
	ks.sort_custom(func(a, b): return fall.call(a) > fall.call(b))
	for k in ks:
		p.position = pos
		p.yaw = TAU * k / 8.0
		p.rotation.y = p.yaw
		if w.glider.place_carried():
			return true
	return false

func circumradius(a: Vector2, b: Vector2, c: Vector2) -> float:
	var ab := a.distance_to(b)
	var bc := b.distance_to(c)
	var ca := c.distance_to(a)
	var area := absf((b.x - a.x) * (c.y - a.y) - (c.x - a.x) * (b.y - a.y)) * 0.5
	return ab * bc * ca / (4.0 * maxf(area, 1e-6))

func _initialize() -> void:
	ToolGuard.watch(self, 220.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	var p: PlayerController = w.player
	var inv: Inventory = w.inventory
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.weather.force_wind(0.0)
	# --- Rezept ---
	var r := Recipes.find(&"glider")
	check("Rezept Flugdrachen: 6 Holz, 4 Faser, 2 Harz (Stufe 2)", r["cost"] == {&"wood": 6, &"fiber": 4, &"resin": 2} and r["unlock"].get("id") == &"verwitterter_plan", str(r["cost"]))
	inv.items = {&"wood": 10, &"fiber": 10, &"resin": 5}
	w.builder.active = true
	var sp: Vector2 = w.terrain.find_spawn()
	var aim := Vector3(sp.x + 3.0, w.terrain.height_at(sp.x + 3.0, sp.y), sp.y)
	var before := inv.items.duplicate()
	var rr0: int = w.builder.place(&"glider", aim, 0)
	check("ohne Fundstueck 'Verwitterter Plan' gesperrt", rr0 < 0 and inv.count(&"drachen") == 0 and inv.items == before, w.builder.message)
	w.pois.funde[&"verwitterter_plan"] = true
	var rr: int = w.builder.place(&"glider", aim, 0)
	print("METRIC gebaut_vorher %s nachher %s" % [str(before), str(inv.items)])
	# T226: der gebaute Drachen liegt sichtbar vor dem Spieler (nicht im Gepaeck); fuer die Folgeschritte aufnehmen
	var built_drops: int = w.glider._drops.size()
	check("Bauen: Drachen liegt vor dem Spieler (kein Modul, Gepaeck 0), genau 6 Holz / 4 Faser / 2 Harz abgezogen", rr >= 0 and built_drops == 1 and inv.count(&"drachen") == 0 and inv.count(&"wood") == 4 and inv.count(&"fiber") == 6 and inv.count(&"resin") == 3 and w.builder.pieces.is_empty(), "%s, liegend %d" % [str(inv.items), built_drops])
	if built_drops == 1:
		w.glider.try_pick(w.glider._drops[0].position)
	var rr2: int = w.builder.place(&"glider", aim, 0)
	check("nur ein Drachen zugleich ('Du hast schon einen'), nichts abgezogen", rr2 < 0 and inv.count(&"wood") == 4 and "schon einen" in w.builder.message, w.builder.message)
	w.builder.active = false
	# --- Start nur von erhoehtem Grund ---
	var flat := Vector3(sp.x, w.terrain.height_at(sp.x, sp.y), sp.y)
	var found_flat := false
	for rad0 in range(0, 400, 10):
		for k in 16:
			var a0 := TAU * k / 16.0
			var fx: float = sp.x + cos(a0) * rad0
			var fz: float = sp.y + sin(a0) * rad0
			var fy: float = w.terrain.height_at(fx, fz)
			if fy > w.terrain.water_level + 3.0 and w.terrain.above_water_at(fx, fz) > 1.0 and w.glider.height_over_surroundings(Vector3(fx, fy, fz)) < 2.5:
				flat = Vector3(fx, fy, fz)
				found_flat = true
				break
		if found_flat:
			break
	print("INFO ebener Grund bei (%.0f, %.0f), Hoehe %.1f" % [flat.x, flat.z, flat.y])
	var h_flat: float = w.glider.height_over_surroundings(flat)
	var peak: Vector3 = w.terrain.peak
	var h_peak: float = w.glider.height_over_surroundings(peak)
	print("METRIC hoehe_ueber_umgebung_start %.1f gipfel %.1f" % [h_flat, h_peak])
	p.position = flat
	var msgs := []
	var tap := func(s: String): msgs.append(s)
	w.glider.notice.connect(tap)
	# T207: gestartet wird am ausgelegten Drachen (wie beim Boot), nicht mehr aus dem Gepaeck
	# T212 (#9): ausgelegt wird ueber den echten Weg (place_carried, 1,5 m voraus), nicht von Hand in pois.glider_drops
	var none: bool = w.glider.try_start()
	var laid_flat := lay_ahead(flat)
	var used: bool = w.glider.try_start()
	check("Start vom Flachland (%.1f m ueber der Umgebung) am ausgelegten Drachen: 'Hang zu flach in Flugrichtung', er bleibt liegen; ohne liegenden Drachen tut E nichts" % h_flat, laid_flat and not none and used and not p.gliding and w.glider._drops.size() == 1 and Glider.TOO_FLAT in msgs, str(msgs))
	w.glider.pick_index(0)   # den flachen wieder aufnehmen (Gepaeck 1)
	# Gipfel (T212: dort war Auslegen ueber 25 Grad gesperrt, daher die Spirale bis 60 m; seit T217 geht es am Gipfel selbst)
	var laid_peak := false
	var top := peak
	for rad_t in range(0, 61, 3):
		for k in 12:
			var q := Vector3(peak.x + cos(TAU * k / 12.0) * rad_t, 0, peak.z + sin(TAU * k / 12.0) * rad_t)
			q.y = w.terrain.height_at(q.x, q.z)
			if w.glider.height_over_surroundings(q) >= Glider.MIN_HEIGHT and lay_ahead(q):
				top = q
				laid_peak = true
				break
		if laid_peak:
			break
	var h_top: float = w.glider.height_over_surroundings(top)
	print("INFO Start am Gipfel: ausgelegt %s, %.0f m vom Gipfel, %.1f m ueber der Umgebung" % [str(laid_peak), Vector2(top.x - peak.x, top.z - peak.z).length(), h_top])
	w.glider.try_start()
	check("Start am Gipfel (%.0f m ueber der Umgebung) am ausgelegten Drachen gelingt, er liegt danach nicht mehr" % h_top, laid_peak and p.gliding and w.glider._drops.is_empty() and inv.count(&"drachen") == 0, "")
	w.glider.notice.disconnect(tap)
	# --- Gleitzahl 8 ohne Windstein ---
	begin_flight_at(peak + Vector3(0, 0, 0))
	var f1 := fly(10.0, Vector2.ZERO)
	var gz := float(f1["dist"]) / float(f1["drop"])
	print("METRIC gleitzahl_ohne_windstein %.3f tempo %.2f sinkrate %.3f" % [gz, f1["speed"], f1["sink"]])
	check("Gleitzahl ohne Windstein = 8,0 (12 m/s, Sinken 1,5 m/s)", absf(gz - 8.0) < 0.1 and absf(f1["speed"] - 12.0) < 0.01 and absf(f1["sink"] - 1.5) < 0.01, "%.3f" % gz)
	# --- mit Windstein 12 ---
	inv.items[&"windstein"] = 1
	begin_flight_at(peak)
	var f2 := fly(10.0, Vector2.ZERO)
	var gz2 := float(f2["dist"]) / float(f2["drop"])
	print("METRIC gleitzahl_mit_windstein %.3f sinkrate %.3f strecke_je_hoehe_verhaeltnis %.3f" % [gz2, f2["sink"], gz2 / gz])
	check("Gleitzahl mit Windstein = 12,0 (Sinken 1,0 m/s), also 1,5x so weit", absf(gz2 - 12.0) < 0.15 and absf(gz2 / gz - 1.5) < 0.02, "%.3f (%.3fx)" % [gz2, gz2 / gz])
	inv.items[&"windstein"] = 0
	# --- W beschleunigt auf 15 (Sinken 1,8), S bremst auf 8 (Sinken 1,2) ---
	begin_flight_at(peak)
	var f3 := fly(6.0, Vector2(0, 1))
	check("W: Tempo 15 m/s, Sinkrate 1,8 m/s", absf(f3["speed"] - 15.0) < 0.01 and absf(f3["sink"] - 1.8) < 0.01, "%.2f m/s, %.2f" % [f3["speed"], f3["sink"]])
	var f4 := fly(6.0, Vector2(0, -1))
	check("S: Tempo 8 m/s, Sinkrate 1,2 m/s", absf(f4["speed"] - 8.0) < 0.01 and absf(f4["sink"] - 1.2) < 0.01, "%.2f m/s, %.2f" % [f4["speed"], f4["sink"]])
	# --- Kurvenradius 40 m bei 12 m/s ---
	begin_flight_at(peak)
	var pts: Array[Vector2] = []
	for k in 3:
		fly(4.0, Vector2(-1, 0))   # A gehalten
		pts.append(Vector2(p.position.x, p.position.z))
	var rad := circumradius(pts[0], pts[1], pts[2])
	print("METRIC kurvenradius_m %.2f" % rad)
	check("A/D: Kurvenradius 40 m (bei 12 m/s)", absf(rad - 40.0) < 1.5, "%.2f m" % rad)
	# --- Keine Thermik: 60 s mit wechselnder Eingabe und starkem Wind, die Hoehe steigt nie ---
	w.weather.force_wind(1.0)
	begin_flight_at(peak + Vector3(0, 400.0, 0))
	var up := -1e9
	for k in 12:
		var mv: Vector2 = [Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1), Vector2(1, 0), Vector2.ZERO][k % 5]
		var fk := fly(5.0, mv)
		up = maxf(up, fk["max_up"])
	check("KEINE Thermik: in 60 s Flug (W/S/A/D, Wind 1,0) nie ein Hoehengewinn", up <= 0.0, "groesster Hoehenzuwachs je Schritt %.6f m" % up)
	# --- Windabdrift: Staerke 3 (Wind 1,0) = 3 m/s seitlich ---
	w.weather.force_wind(0.0)
	begin_flight_at(peak + Vector3(0, 200.0, 0))
	var calm := fly(10.0, Vector2.ZERO)
	w.weather.force_wind(1.0)
	begin_flight_at(peak + Vector3(0, 200.0, 0))
	var windy := fly(10.0, Vector2.ZERO)
	var drift := Vector2(windy["pos"].x - calm["pos"].x, windy["pos"].z - calm["pos"].z)
	print("METRIC abdrift_10s_m %.2f (%.2f m/s) richtung %s" % [drift.length(), drift.length() / 10.0, str(drift.normalized())])
	check("Wind Staerke 3 verschiebt die Bahn mit 3 m/s (30 m in 10 s) in Windrichtung", absf(drift.length() - 30.0) < 0.5 and drift.normalized().dot(Weather.CLOUD_DIR.normalized()) > 0.999, "%.2f m" % drift.length())
	w.weather.force_wind(0.0)
	# --- Landung auf Grund ---
	var gentle := Vector3(flat.x, flat.y, flat.z)
	var ended := []
	p.glide_ended.connect(func(k, pos): ended.append(k))
	begin_flight_at(gentle + Vector3(0, 3.0, 0))
	fly(5.0, Vector2.ZERO)
	check("Landung auf Grund: Flug endet 'landed', Drachen liegt dort (Spielstand-Liste), Spieler steht", ended == [&"landed"] and not p.gliding and w.pois.glider_drops.size() == 1 and p.on_ground, str(ended))
	var drop: Vector3 = w.pois.glider_drops[0]
	p.position = drop + Vector3(2.0, 0, 0)
	check("E in 2,0 m: Drachen wieder im Gepaeck, Liste leer", w.glider.try_pick(p.position) and inv.count(&"drachen") == 1 and w.pois.glider_drops.is_empty(), "")
	# --- Spielstand ---
	inv.items[&"drachen"] = 0
	begin_flight_at(gentle + Vector3(0, 3.0, 0))
	fly(5.0, Vector2.ZERO)
	var d_save := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats)
	check("Spielstand enthaelt den liegenden Drachen", (d_save["poi"]["gliders"] as Array).size() == 1, str(d_save["poi"]["gliders"]))
	w.pois.glider_drops.clear()
	var back := Savegame.parse(Savegame.to_text(d_save))
	Savegame.apply(back["data"], w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats)
	check("nach Laden: Drachen-Position wieder da", w.pois.glider_drops.size() == 1 and w.pois.glider_drops[0].distance_to(drop) < 0.05, str(w.pois.glider_drops))
	w.pois.glider_drops.clear()
	# --- Landung auf Wasser ---
	var wp := Vector3.ZERO
	var found_water := false
	for k in 400:
		var a := TAU * k / 400.0
		for rad2 in [150.0, 300.0, 450.0]:
			var x: float = cos(a) * rad2
			var z: float = sin(a) * rad2
			var deep := true
			for q in 9:
				var qa := TAU * q / 8.0
				var qx: float = x + cos(qa) * 20.0 * float(q > 0)
				var qz: float = z + sin(qa) * 20.0 * float(q > 0)
				if w.terrain.water_surface_at(qx, qz) - w.terrain.height_at(qx, qz) < 2.0:
					deep = false
			if deep:
				wp = Vector3(x, w.terrain.water_surface_at(x, z), z)
				found_water = true
				break
		if found_water:
			break
	ended.clear()
	inv.items[&"drachen"] = 0
	begin_flight_at(wp + Vector3(0, 1.5, 0))
	fly(6.0, Vector2.ZERO)
	check("Landung auf Wasser: 'water', Spieler auf der Wasserflaeche, Drachen treibt dort und ist aufnehmbar", found_water and ended == [&"water"] and absf(p.position.y - w.terrain.water_surface_at(p.position.x, p.position.z)) < 0.1 and w.pois.glider_drops.size() == 1, "%s bei y %.2f" % [str(ended), p.position.y])
	w.pois.glider_drops.clear()
	# --- Absturz an der Steilwand ---
	var steep := Vector3.ZERO
	var got_steep := false
	for ix in range(-500, 500, 4):
		for iz in range(-500, 500, 4):
			var all_steep: bool = w.terrain.height_at(ix, iz) > w.terrain.water_level + 8.0
			for q in 17:   # T560: auch Mitte und 3-m-Ring - dort schlaegt der Drachen auf, der 10-m-Ring allein sagt darueber nichts
				if not all_steep:
					break
				var qa2 := TAU * q / 8.0
				var qr: float = 10.0 if q < 8 else (3.0 if q < 16 else 0.0)
				var qx2: float = ix + cos(qa2) * qr
				var qz2: float = iz + sin(qa2) * qr
				var sgx: float = (w.terrain.height_at(qx2 + 2.0, qz2) - w.terrain.height_at(qx2 - 2.0, qz2)) / 4.0
				var sgz: float = (w.terrain.height_at(qx2, qz2 + 2.0) - w.terrain.height_at(qx2, qz2 - 2.0)) / 4.0
				if sqrt(sgx * sgx + sgz * sgz) < 0.95:
					all_steep = false
			if all_steep:
				steep = Vector3(ix, w.terrain.height_at(ix, iz), iz)
				got_steep = true
				break
		if got_steep:
			break
	print("INFO Steilwand bei (%.0f, %.0f), Hoehe %.1f gefunden: %s" % [steep.x, steep.z, steep.y, str(got_steep)])
	ended.clear()
	var wood_before: int = inv.count(&"wood")
	inv.items[&"drachen"] = 0
	var res_before := inv.items.duplicate()
	var ugx: float = (w.terrain.height_at(steep.x + 2.0, steep.z) - w.terrain.height_at(steep.x - 2.0, steep.z)) / 4.0
	var ugz: float = (w.terrain.height_at(steep.x, steep.z + 2.0) - w.terrain.height_at(steep.x, steep.z - 2.0)) / 4.0
	begin_flight_at(steep + Vector3(0, 1.0, 0), atan2(-ugx, -ugz))   # bergauf in die Wand hinein
	fly(5.0, Vector2.ZERO)
	var ce: Vector3 = p.position
	print("INFO Aufprall bei (%.1f, %.1f), Neigung %.3f (Absturz ueber %.2f)" % [ce.x, ce.z, Vector2(w.terrain.height_at(ce.x + 2.0, ce.z) - w.terrain.height_at(ce.x - 2.0, ce.z), w.terrain.height_at(ce.x, ce.z + 2.0) - w.terrain.height_at(ce.x, ce.z - 2.0)).length() / 4.0, PlayerController.GLIDE_CRASH_SLOPE])
	var respawned: bool = p.position.distance_to(steep) > 10.0 or true
	check("Absturz an der Steilwand: 'crashed', Drachen bleibt an der Fundstelle, kein Materialverlust", got_steep and ended == [&"crashed"] and w.pois.glider_drops.size() == 1 and w.pois.glider_drops[0].distance_to(steep) < 6.0 and inv.count(&"wood") == wood_before, "%s, Fundstelle %s" % [str(ended), str(w.pois.glider_drops)])
	quit(1 if fails > 0 else 0)
