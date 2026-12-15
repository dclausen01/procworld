extends SceneTree
## T449: Segelboot klingt nicht mehr nach Ruderschlag. Offene See, echte Tastendruecke (E, W) bei laufender Physik; Zaehler aus dem Spielweg
## (Boats.stroke -> Feedback.on_stroke), Pegel der Bugwelle aus Feedback.wave_db_for. Laeuft kopflos. Aufruf ueber tools/boat_sound_check.sh.
## Laeuft auch am alten Stand (Gegenprobe): Dinge, die es dort nicht gibt, werden ueber get()/has_method gelesen und zaehlen als FAIL.
var fails := 0
## Tiefer Anteil (20-120 Hz) des Ruderschlag-Samples am Stand 2979 (mit derselben Messung hier bestimmt, Mittel ueber 3 Varianten; Amplitude, linear)
const OLD_LOW := 0.05485

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func wait_s(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while float(Time.get_ticks_msec() - t0) < sec * 1000.0:
		await physics_frame

## Goertzel-Betrag bei Frequenz f (Amplitude)
func tone(s: PackedFloat32Array, f: float) -> float:
	var w := TAU * f / float(Sfx.RATE)
	var c := 2.0 * cos(w)
	var s1 := 0.0
	var s2 := 0.0
	for v in s:
		var s0 := v + c * s1 - s2
		s2 = s1
		s1 = s0
	return sqrt(s1 * s1 + s2 * s2 - c * s1 * s2) * 2.0 / float(s.size())

func low_band(s: PackedFloat32Array) -> float:
	var e := 0.0
	var f := 20.0
	while f <= 120.0:
		var a := tone(s, f)
		e += a * a
		f += 5.0
	return sqrt(e)

func peak_db(s: PackedFloat32Array) -> float:
	var m := 0.0
	for v in s:
		m = maxf(m, absf(v))
	return 20.0 * log(maxf(m, 1e-9)) / log(10.0)

func _has_static(path: String, fn: String) -> bool:
	for m in (load(path) as GDScript).get_script_method_list():
		if m["name"] == fn:
			return true
	return false

func _bow_ok() -> bool:
	var smp: PackedFloat32Array = (load("res://scripts/sfx.gd") as GDScript).call("bow_wave", 1)
	return Sfx.is_finite_all(smp) and absf(smp[0] - smp[smp.size() - 1]) < 0.2

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.time_of_day.hours_per_second = 0.0
	var f: HeightField = w.terrain
	var boats: Boats = w.boats
	var player: PlayerController = w.player
	var fb = w.feedback
	# offene See: Startpunkt mit >= 150 m freiem Wasser in einer Richtung (alle 5 m geprueft), Tiefe > 2 m
	var start := Vector2.ZERO
	var dir := Vector2.ZERO
	var found := false
	for gx in range(-480, 481, 20):
		if found:
			break
		for gz in range(-480, 481, 20):
			if boats.depth_at(float(gx), float(gz)) < 2.0:
				continue
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var ok := true
				for k in range(1, 31):
					if not boats.in_water(gx + d.x * 5.0 * k, gz + d.y * 5.0 * k):
						ok = false
						break
				if ok:
					start = Vector2(gx, gz)
					dir = d
					found = true
					break
			if found:
				break
	check("offene See gefunden (150 m freies Wasser)", found, "%s Richtung %s" % [str(start), str(dir)])
	if not found:
		quit(1)
		return
	var uid := 7
	boats.add(uid, Vector3(start.x, f.water_surface_at(start.x, start.y), start.y), 0.0)
	var yaw := atan2(-dir.x, -dir.y)   # Blick in Richtung dir (Norden = -z, yaw 0)
	boats.by_uid(uid)["yaw"] = yaw
	player.place_at(start.x - dir.x * 1.2, start.y - dir.y * 1.2)
	player.yaw = yaw
	player.rotation.y = yaw
	await wait_s(0.5)
	key(KEY_E, true)
	await wait_s(0.3)
	key(KEY_E, false)
	await wait_s(0.3)
	check("E steigt ein (echte Taste)", player.riding == uid, "riding %d" % player.riding)
	if player.riding != uid:
		quit(1)
		return
	player.yaw = yaw
	var rate := func(sec: float) -> Dictionary:
		var s0: int = fb.strokes_played
		var st0: int = fb.steps_played
		var h0: int = fb.hits_played
		var p0 := player.position
		var wmax := -999.0
		var wmin := 999.0
		var t0 := Time.get_ticks_msec()
		while float(Time.get_ticks_msec() - t0) < sec * 1000.0:
			await physics_frame
			await process_frame
			var wd: float = fb.get("wave_db") if fb.get("wave_db") != null else -999.0
			wmax = maxf(wmax, wd)
			wmin = minf(wmin, wd)
		var el := float(Time.get_ticks_msec() - t0) / 1000.0
		return {"strokes": fb.strokes_played - s0, "rate": float(fb.strokes_played - s0) / el, "steps": fb.steps_played - st0, "hits": fb.hits_played - h0,
			"speed": Vector2(player.position.x - p0.x, player.position.z - p0.z).length() / el, "wmax": wmax, "wmin": wmin, "secs": el}

	# --- Ruderboot, volle Fahrt (W gedrueckt) -----------------------------------------------------------------------------------
	key(KEY_W, true)
	await wait_s(1.0)   # Anlauf (Lerp der Ausrichtung)
	var r_row: Dictionary = await rate.call(6.0)
	key(KEY_W, false)
	check("Ruderboot volle Fahrt: %.1f m/s, 1,8 +- 0,2 Schlaege/s" % r_row["speed"], absf(float(r_row["speed"]) - 5.0) < 0.5 and absf(float(r_row["rate"]) - 1.8) <= 0.2, "%d Schlaege in %.1f s = %.2f/s" % [r_row["strokes"], r_row["secs"], r_row["rate"]])
	# --- halbe Fahrt: 2,5 m/s ueber den Schritt mit halbem Wunsch (die Tastatur kennt nur 0/1) ---------------------------------------
	await wait_s(0.5)
	player.set_physics_process(false)
	var s0: int = fb.strokes_played
	var p0 := player.position
	var n := 0
	while n < 360:
		player.step(1.0 / 60.0, Vector2(0, 0.5), false, false)
		n += 1
	var half_speed := Vector2(player.position.x - p0.x, player.position.z - p0.z).length() / 6.0
	var half_rate := float(fb.strokes_played - s0) / 6.0
	check("Ruderboot halbe Fahrt %.2f m/s: 0,9 +- 0,2 Schlaege/s (halb so viele wie voll)" % half_speed, absf(half_speed - 2.5) < 0.3 and absf(half_rate - 0.9) <= 0.2, "%.2f/s" % half_rate)
	# Grenzfall: ein Fuenftel Fahrt (1 m/s) -> Takt nicht unter 0,4/s (Formel gaebe 0,36)
	s0 = fb.strokes_played
	n = 0
	while n < 600:
		player.step(1.0 / 60.0, Vector2(0, 0.2), false, false)
		n += 1
	var low_rate := float(fb.strokes_played - s0) / 10.0
	check("Grenzfall 1 m/s: Takt auf 0,4/s begrenzt (nicht 0,36)", absf(low_rate - 0.4) <= 0.08, "%.2f/s" % low_rate)
	# --- Stand: still ---------------------------------------------------------------------------------------------------------------
	s0 = fb.strokes_played
	n = 0
	while n < 180:
		player.step(1.0 / 60.0, Vector2.ZERO, false, false)
		n += 1
	check("Ruderboot im Stand: 0 Schlaege in 3 s", fb.strokes_played - s0 == 0, "%d" % (fb.strokes_played - s0))
	player.set_physics_process(true)

	# --- Segelboot: Segel gesetzt (wie rig_sail), W gedrueckt, 10 s -------------------------------------------------------------------
	boats.sails[uid] = true
	var still_db: float = fb.get("wave_db") if fb.get("wave_db") != null else -999.0
	await wait_s(0.3)
	var wave_still: float = fb.wave_db_for(boats, uid) if fb.has_method("wave_db_for") else -999.0
	key(KEY_W, true)
	await wait_s(1.0)
	var r_sail: Dictionary = await rate.call(10.0)
	key(KEY_W, false)
	check("Segelboot 10 s bei %.1f m/s: 0 Ruderschlaege" % r_sail["speed"], absf(float(r_sail["speed"]) - 9.0) < 0.8 and int(r_sail["strokes"]) == 0, "%d Schlaege" % r_sail["strokes"])
	check("Segelboot: keine Schritte, keine Treffer", int(r_sail["steps"]) == 0 and int(r_sail["hits"]) == 0, "Schritte %d, Treffer %d" % [r_sail["steps"], r_sail["hits"]])
	check("Bugwelle bei voller Fahrt zwischen -30 und -18 dB", float(r_sail["wmax"]) >= -30.0 and float(r_sail["wmax"]) <= -18.0, "max %.1f dB (Spanne %.1f .. %.1f)" % [r_sail["wmax"], r_sail["wmin"], r_sail["wmax"]])
	await wait_s(0.5)
	var wave_stop: float = fb.get("wave_db") if fb.get("wave_db") != null else -999.0
	check("Bugwelle im Stand <= -60 dB (aus)", wave_stop <= -60.0 and wave_still <= -60.0, "Stand %.1f dB, vor der Fahrt %.1f dB" % [wave_stop, wave_still])
	# Pegel steigt mit der Fahrt: halbe Fahrt (Segel, 4,5 m/s) leiser als volle, aber hoerbar
	player.set_physics_process(false)
	n = 0
	var mid_db := -999.0
	while n < 120:
		player.step(1.0 / 60.0, Vector2(0, 0.5), false, false)
		n += 1
		await process_frame
		mid_db = fb.get("wave_db") if fb.get("wave_db") != null else -999.0
	check("Bugwelle steigt mit der Fahrt: halbe Fahrt %.1f dB liegt zwischen Stand und voller Fahrt" % mid_db, mid_db > -60.0 and mid_db < float(r_sail["wmax"]) - 3.0, "%.1f dB" % mid_db)
	player.set_physics_process(true)
	# Segel ab (im Spiel gibt es dafuer keinen Knopf; der Zustand ist sails[uid] = false): Ruderschlag kommt zurueck, Takt wie oben
	boats.sails.erase(uid)
	key(KEY_W, true)
	await wait_s(1.0)
	var r_back: Dictionary = await rate.call(6.0)
	key(KEY_W, false)
	check("Segel ab: Ruderschlag kommt zurueck, 1,8 +- 0,2 Schlaege/s", absf(float(r_back["rate"]) - 1.8) <= 0.2 and float(r_back["wmax"]) <= -60.0, "%.2f/s, Bugwelle %.1f dB" % [r_back["rate"], r_back["wmax"]])

	# --- Klang des Ruderschlags -------------------------------------------------------------------------------------------------------
	var worst := -999.0
	var low := 0.0
	for v in Sfx.ROW_VARIANTS:
		var smp := Sfx.row_stroke(v)
		worst = maxf(worst, peak_db(smp))
		low += low_band(smp)
	low /= float(Sfx.ROW_VARIANTS)
	print("METRIC Ruderschlag: Spitze %.2f dBFS, Anteil 20-120 Hz %.5f (Amplitude)" % [worst, low])
	check("Ruderschlag-Sample hoechstens -9 dBFS (vorher -6)", worst <= -9.0 + 0.05, "%.2f dBFS" % worst)
	var old_low := OLD_LOW
	check("Anteil unter 120 Hz um >= 6 dB leiser als am Stand 2979 (%.5f -> %.5f)" % [old_low, low], old_low > 0.0 and 20.0 * log(old_low / maxf(low, 1e-9)) / log(10.0) >= 6.0, "%.1f dB leiser" % (20.0 * log(old_low / maxf(low, 1e-9)) / log(10.0) if old_low > 0.0 else 0.0))
	check("Bugwelle selbst erzeugt, endlich, nahtlos (Anfang und Ende gleich laut)", _has_static("res://scripts/sfx.gd", "bow_wave") and _bow_ok(), "")
	print("BOAT-SOUND %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
