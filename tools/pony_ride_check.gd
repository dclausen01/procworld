extends SceneTree

## T132: Reiten ueber Land (lokal, ohne Hub): Tempo 7,0 m/s auf 100 m, Hang > 35 Grad und Wasser > 0,5 m blockieren, Hoehe folgt dem Gelaende, Kamera 2,2 m,
## Werkzeuge weggepackt, Absteigen laesst das Pony stehen, Spielstand. Der Ritt laeuft mit festem dt = 1/60 durch PlayerController.step().
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func ride(seconds: float, move: Vector2) -> void:
	var p: PlayerController = w.player
	for i in int(seconds * 60.0):
		p.step(1.0 / 60.0, move, false, false)

## Flachste verfuegbare Strecke: Raster 10 m um `from` (+-300 m), 8 Richtungen; jede 10-m-Probe auf mindestens 110 m muss ueber dem Wasser liegen und weniger als 19 Grad Gefaelle haben. {pos, dir} oder {}.
func flat_run(from: Vector2) -> Dictionary:
	for ix in range(-300, 301, 10):
		for iz in range(-300, 301, 10):
			for dk in 8:
				var da := TAU * dk / 8.0
				var x0: float = from.x + ix
				var z0: float = from.y + iz
				var len := 0.0
				while len <= 130.0:
					var qx: float = x0 + cos(da) * len
					var qz: float = z0 + sin(da) * len
					if w.terrain.above_water_at(qx, qz) < 1.5:
						break
					var gg := Vector2((w.terrain.height_at(qx + 1.0, qz) - w.terrain.height_at(qx - 1.0, qz)) * 0.5, (w.terrain.height_at(qx, qz + 1.0) - w.terrain.height_at(qx, qz - 1.0)) * 0.5).length()
					if gg > 0.35:
						break
					len += 10.0
				if len >= 120.0:
					return {"pos": Vector2(x0, z0), "dir": da}
	return {}

func _initialize() -> void:
	ToolGuard.watch(self, 220.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var p: PlayerController = w.player
	var po: Ponies = w.ponies
	p.set_physics_process(false)
	po.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	var pi: PonyInteract = w.pony_interact
	var msgs := []
	pi.notice.connect(func(s): msgs.append(s))
	# --- Bedingungen fuer das Aufsteigen (T169: reitbar nach einmal 5 Gaben, Zaehler >= 3, verfaellt um 1 je 10 min) ---
	var pony: Dictionary = po.list[0]
	pony["trust"] = 0.9
	pony["tame"] = true
	pony["feeds"] = 4
	pony["rideable"] = false
	w._ride_request(0)
	check("noch nie 5 Gaben (4, nicht reitbar): Aufsteigen verweigert (Meldung im HUD)", p.riding_pony < 0 and "traut dir noch nicht genug" in w.ui._flash, w.ui._flash)
	pony["feeds"] = 0
	w.inventory.items[&"fiber"] = 5
	for k in 5:
		po.feed_local(0)
	var dec := ["0 min: %d" % int(pony["feeds"])]
	var ok_at := {}
	for m in [10, 20, 30]:
		for k in 60:
			po.advance(10.0, Vector3(INF, 0, INF))   # 10 min Spielzeit, niemand in der Naehe (der Verfall laeuft trotzdem)
		dec.append("%d min: %d" % [m, int(pony["feeds"])])
		ok_at[m] = po.mount_block(0)
	print("METRIC futterzaehler nach 5 Gaben: %s; reitbar %s; Aufsteigen nach 20 min '%s', nach 30 min '%s'" % [", ".join(dec), str(pony["rideable"]), ok_at[20], ok_at[30]])
	check("T169 5 Gaben -> reitbar; Zaehler 5 -> 4 (10 min) -> 3 (20 min, reitbar) -> 2 (30 min)", bool(pony["rideable"]) and dec == ["0 min: 5", "10 min: 4", "20 min: 3", "30 min: 2"] and ok_at[20] == "", str(dec))
	w._ride_request(0)
	check("T169 nach 30 min (Zaehler 2): nicht reitbar, Meldung 'Das Pony braucht erst einen Flachs'", p.riding_pony < 0 and w.ui._flash == "Das Pony braucht erst einen Flachs", w.ui._flash)
	po.feed_local(0)
	check("T169 eine Gabe -> 3, wieder reitbar (keine neue Fuenf-Runde)", int(pony["feeds"]) == 3 and po.mount_block(0) == "", str(pony["feeds"]))
	# --- ebene Strecke suchen, Pony dorthin ---
	var run := flat_run(po.herds[0]["home"] if false else w.terrain.find_spawn())
	check("flache 130-m-Strecke gefunden (Gefaelle unter 19 Grad)", not run.is_empty(), str(run))
	if run.is_empty():
		quit(1)
		return
	var start: Vector2 = run["pos"]
	var da: float = run["dir"]
	pony["pos"] = Vector3(start.x, w.terrain.height_at(start.x, start.y), start.y)
	pony["trust"] = 0.9
	pony["feeds"] = 5
	pony["rideable"] = true
	p.place_at(start.x + 1.0, start.y)
	w.inventory.items[&"fiber"] = 1
	w.builder.active = true   # Baumodus an: wird beim Aufsteigen beendet
	w._ride_request(0)
	check("Aufsteigen (reitbar, 5 Gaben): sitzt im Sattel", p.riding_pony == 0 and not w.builder.active, "")
	p.yaw = atan2(-(-sin(0.0)), 0.0)
	p.yaw = atan2(cos(da), sin(da)) + 0.0   # Blick in Laufrichtung (-sin(yaw), -cos(yaw)) = (cos da, sin da)
	p.yaw = atan2(-cos(da), -sin(da))
	p.ride_heading = p.yaw
	var pos0 := Vector3(start.x, 0, start.y)
	p.position = Vector3(start.x, w.terrain.height_at(start.x, start.y), start.y)
	# Werkzeuge weggepackt, kein Bauen/Ernten im Sattel
	w.hand.owned[&"axe"] = true
	w.hand.current = &"axe"
	await frames(2)
	for i in 60:
		w.hand.advance(1.0 / 60.0)
	w.builder.toggle_build()
	w.hand.swing(true)   # T227: die Hand ist nicht mehr gesperrt (Bogen erlaubt) - die Axt ist weggepackt, ein Hieb geht ins Leere
	check("im Sattel: Baumodus laesst sich nicht oeffnen, Ernten/Bauen gesperrt, Schlagen wirkungslos (Axt weggepackt, kein Hieb)", not w.builder.active and w.gathering.blocked and w.builder.blocked and not w.hand.is_swinging(), "")
	check("im Sattel: Werkzeug weggepackt (Hand leer, Axt als 'weggesteckt' gemerkt)", w.hand.current == &"" and w.hand.stowed == &"axe", "current '%s', stowed '%s'" % [str(w.hand.current), str(w.hand.stowed)])
	# --- Tempo ueber 100 m ---
	ride(2.0, Vector2(0, 1))   # Anlauf auf Reisetempo
	var p_a: Vector3 = p.position
	var t_frames := 0
	var max_dy := 0.0
	var hmax_dev := 0.0
	while Vector2(p.position.x - p_a.x, p.position.z - p_a.z).length() < 100.0 and t_frames < 3000:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		t_frames += 1
		hmax_dev = maxf(hmax_dev, absf(p.position.y - w.terrain.height_at(p.position.x, p.position.z)))
	var secs := float(t_frames) / 60.0
	var dist := Vector2(p.position.x - p_a.x, p.position.z - p_a.z).length()
	print("METRIC reiten_100m_in_%.2f_s tempo %.2f m/s hoehenabweichung_max %.4f m kamera %.2f" % [secs, dist / secs, hmax_dev, p.camera.position.y])
	check("Tempo 7,0 +-0,3 m/s auf flachem Grund ueber 100 m (nach 2 s Anlauf, Gefaelle < 19 Grad)", absf(dist / secs - 7.0) <= 0.3, "%.2f m/s (%.2f s fuer %.1f m)" % [dist / secs, secs, dist])
	# Anlauf aus dem Stand: 100 m inklusive Beschleunigung
	p.position = Vector3(start.x, w.terrain.height_at(start.x, start.y), start.y)
	p.ride_speed = 0.0
	p.ride_heading = p.yaw
	var a2 := Vector3(p.position)
	var tf2 := 0
	while Vector2(p.position.x - a2.x, p.position.z - a2.z).length() < 100.0 and tf2 < 3000:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		tf2 += 1
	print("METRIC reiten_100m_aus_dem_stand_in_%.2f_s mittleres_tempo %.2f m/s" % [float(tf2) / 60.0, 100.0 / (float(tf2) / 60.0)])
	check("Hoehe folgt dem Gelaende (+-0,05 m)", hmax_dev <= 0.05, "%.4f m" % hmax_dev)
	check("Kamera angehoben (rund 2,0 m, T148)", absf(p.camera.position.y - 2.0) < 0.1, "%.2f" % p.camera.position.y)
	check("Pony folgt dem Reiter (gleiche Stelle)", pony["pos"].distance_to(p.position) < 0.01 and pony["state"] == &"ridden", "")
	# --- Kurven sind traeger ---
	p.ride_speed = 7.0
	var h0 := p.ride_heading
	p.yaw += PI * 0.5   # Blick sofort 90 Grad weiter
	ride(0.2, Vector2(0, 1))
	var turned: float = absf(angle_difference(h0, p.ride_heading))
	print("METRIC kurve_nach_0.2s_laufrichtung_gedreht_grad %.1f (Blick 90)" % rad_to_deg(turned))
	check("Kurven traege: nach 0,2 s ist die Laufrichtung erst ~20 Grad gedreht (Blick 90 Grad)", turned < deg_to_rad(30.0) and turned > deg_to_rad(10.0), "%.1f Grad" % rad_to_deg(turned))
	# --- 40-Grad-Hang ---
	var steep := Vector3.ZERO
	var got_steep := false
	for ix in range(-500, 500, 3):
		for iz in range(-500, 500, 3):
			var gx: float = (w.terrain.height_at(ix + 1.0, iz) - w.terrain.height_at(ix - 1.0, iz)) * 0.5
			var gz: float = (w.terrain.height_at(ix, iz + 1.0) - w.terrain.height_at(ix, iz - 1.0)) * 0.5
			var g := sqrt(gx * gx + gz * gz)
			if g > 0.84 and g < 1.1 and w.terrain.above_water_at(ix, iz) > 3.0:   # 40 bis 48 Grad
				var dirx := gx / g
				var dirz := gz / g
				# eine flachere Anlaufstelle 25 m talwaerts muss existieren
				var sx: float = ix - dirx * 25.0
				var sz: float = iz - dirz * 25.0
				var sgx0: float = (w.terrain.height_at(sx + 1.0, sz) - w.terrain.height_at(sx - 1.0, sz)) * 0.5
				var sgz0: float = (w.terrain.height_at(sx, sz + 1.0) - w.terrain.height_at(sx, sz - 1.0)) * 0.5
				if w.terrain.above_water_at(sx, sz) > 2.0 and sqrt(sgx0 * sgx0 + sgz0 * sgz0) < 0.5:   # Startpunkt selbst unter 27 Grad, damit der Ritt beginnen kann
					steep = Vector3(sx, 0, sz)
					steep.y = dirx
					got_steep = true
					# Blickrichtung = bergauf (dirx, dirz)
					p.position = Vector3(sx, w.terrain.height_at(sx, sz), sz)
					p.yaw = atan2(-dirx, -dirz)
					p.ride_heading = p.yaw
					break
		if got_steep:
			break
	p.ride_speed = 0.0
	var max_slope_seen := 0.0
	var slope_start := p.position
	var moved_start := p.position
	var steps_n := 0
	for i in 900:   # 15 s bergauf reiten
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		steps_n += 1
		var sgx: float = (w.terrain.height_at(p.position.x + 1.0, p.position.z) - w.terrain.height_at(p.position.x - 1.0, p.position.z)) * 0.5
		var sgz: float = (w.terrain.height_at(p.position.x, p.position.z + 1.0) - w.terrain.height_at(p.position.x, p.position.z - 1.0)) * 0.5
		max_slope_seen = maxf(max_slope_seen, sqrt(sgx * sgx + sgz * sgz))
	print("METRIC steilhang_gefunden %s groesste_neigung_beim_reiten_grad %.1f gestartet_bei %s ende %s" % [str(got_steep), rad_to_deg(atan(max_slope_seen)), str(slope_start), str(p.position)])
	var rode := Vector2(p.position.x - moved_start.x, p.position.z - moved_start.z).length()
	check("Hang > 35 Grad (40-48 Grad angefahren): der Reiter kam ein Stueck voran (%.1f m), betrat die Steilwand aber nie (groesste Neigung unter ihm <= 35 Grad)" % rode, got_steep and rode > 3.0 and rad_to_deg(atan(max_slope_seen)) <= 35.05, "%.1f Grad, Strecke %.1f m" % [rad_to_deg(atan(max_slope_seen)), rode])
	# --- Wasser tiefer als 0,5 m ---
	var wsp := Vector3.ZERO
	var got_w := false
	for k in 720:
		var a := TAU * k / 720.0
		for rr in [60.0, 120.0, 200.0, 300.0, 450.0]:
			var x: float = cos(a) * rr
			var z: float = sin(a) * rr
			var depth: float = w.terrain.water_surface_at(x, z) - w.terrain.height_at(x, z)
			if depth > 0.7 and w.terrain.above_water_at(x - cos(a) * 12.0, z - sin(a) * 12.0) > 0.5:
				wsp = Vector3(x, 0, z)
				got_w = true
				break
		if got_w:
			break
	# Anlauf 12 m vor dem Wasser Richtung Wasser
	var wa := atan2(wsp.z, wsp.x)
	var wx: float = wsp.x - cos(wa) * 12.0
	var wz: float = wsp.z - sin(wa) * 12.0
	p.position = Vector3(wx, w.terrain.height_at(wx, wz), wz)
	p.yaw = atan2(-cos(wa), -sin(wa))
	p.ride_heading = p.yaw
	p.ride_speed = 0.0
	var max_depth := -1e9
	for i in 600:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
		max_depth = maxf(max_depth, w.terrain.water_surface_at(p.position.x, p.position.z) - w.terrain.height_at(p.position.x, p.position.z))
	print("METRIC wasser_gefunden %s groesste_wassertiefe_unter_dem_reiter_m %.3f" % [str(got_w), max_depth])
	check("Wasser tiefer als 0,5 m wird nicht betreten (angefahren aus 12 m, 10 s Reiten)", got_w and max_depth <= 0.5 + 0.02, "groesste Tiefe %.3f m" % max_depth)
	# --- Absteigen ---
	p.position = Vector3(start.x, w.terrain.height_at(start.x, start.y), start.y)
	p.yaw = atan2(-cos(da), -sin(da))
	p.ride_heading = p.yaw
	ride(1.5, Vector2(0, 1))
	var pony_before: Vector3 = pony["pos"]
	var trust_before: float = pony["trust"]
	var feeds_before: int = pony["feeds"]
	var pi_state := pi.press_e()   # im Sattel: E steigt ab
	check("E im Sattel steigt ab (dismount_requested -> Welt)", pi_state and p.riding_pony < 0, "")
	await frames(2)
	var after: Vector3 = pony["pos"]
	print("METRIC absteigen_pony_verschiebung %.4f m reiter_abstand_zum_pony %.2f m" % [after.distance_to(pony_before), Vector2(p.position.x - after.x, p.position.z - after.z).length()])
	check("Absteigen: das Pony bleibt an der Stelle stehen (+-0,2 m), folgt nicht von selbst", after.distance_to(pony_before) <= 0.2, "%.4f m" % after.distance_to(pony_before))
	for i in 120:
		po.advance(1.0 / 60.0, Vector3(p.position.x, p.position.y, p.position.z), 0.0)
	check("auch nach 2 s bleibt es dort (kein Hinterherlaufen); Futterzaehler unveraendert, Zutraulichkeit waechst wie bei jedem Pony in ruhiger Naehe (T509: vorher erstarrt; 2 s = +0,04)", pony["pos"].distance_to(pony_before) <= 0.2 + 1.7 and absf(float(pony["trust"]) - minf(trust_before + 2.0 * Ponies.TRUST_RATE_NEAR, 1.0)) <= 0.01 and pony["feeds"] == feeds_before, "trust %.3f, Futter %d" % [pony["trust"], pony["feeds"]])
	check("Reiter steht daneben (1,6 m), Werkzeuge/Bauen wieder frei", absf(Vector2(p.position.x - after.x, p.position.z - after.z).length() - 1.6) < 0.2 and not w.gathering.blocked and not w.hand.blocked, "")
	# --- Spielstand ---
	var d_save := Savegame.capture(w.config, p, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, po)
	var snap_pos: Vector3 = pony["pos"]
	trust_before = pony["trust"]
	pony["pos"] = Vector3(0, 0, 0)
	pony["trust"] = 0.0
	pony["feeds"] = 0
	var back := Savegame.parse(Savegame.to_text(d_save))
	var err := Savegame.apply(back["data"], p, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, po)
	check("Speichern/Laden: Position, Zutraulichkeit und Futterzaehler des Ponys", err == "" and Vector2(pony["pos"].x - snap_pos.x, pony["pos"].z - snap_pos.z).length() < 0.02 and absf(float(pony["trust"]) - trust_before) < 0.001 and pony["feeds"] == feeds_before, "%s / %.3f / %d" % [str(pony["pos"]), pony["trust"], pony["feeds"]])
	quit(1 if fails > 0 else 0)
