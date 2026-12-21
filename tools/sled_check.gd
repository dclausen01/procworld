extends SceneTree

## T456: Schlitten. Teil A: Fahrphysik auf Rampen (echte PlayerController-Schritte 60 Hz, Sleds, Boats, Wetter mit Schneedecke).
## Teil B: echte Welt - bauen (Werkbank, Holz + Eisenbarren), Tab-Gepaeck-Auslegen, E/W/S/A/D/Shift+E ueber Input.parse_input_event, Spielstand,
## Mitspieler-Figur auf dem Schlitten im gerenderten Bild. Aufruf ueber tools/sled_check.sh.
const DT := 1.0 / 60.0
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

# ---------------------------------------------------------------- Teil A

## Rampe: faellt mit `slope` (tan) in +z ab Kartenmitte (Fahrtrichtung yaw = PI). wall_z: ab da 3 m hoeher (Klippe). water: Wasserstand.
func ramp(slope: float, water := -1000.0, wall_z := 1e9) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.resolution = 64
	cfg.size_m = 126.0
	var f := HeightField.new()
	f.generate(cfg)
	var n := cfg.resolution
	for j in n:
		for i in n:
			var z := (j - n * 0.5) * f.cell
			var h := 150.0 - slope * z
			if z >= wall_z:
				h += 3.0
			f.heights[j * n + i] = h
	f.water_level = water
	f.lake_map.lake_id.fill(-1)
	return f

class Rig:
	var pl: PlayerController
	var sleds: Sleds
	var boats: Boats
	var weather: Weather
	var f: HeightField
	var notes: Array = []
	var uid := 1000

func rig(deg: float, snow := 0.8, water := -1000.0, wall_z := 1e9, stamina := false, z0 := -40.0) -> Rig:
	var r := Rig.new()
	r.f = ramp(tan(deg_to_rad(deg)), water, wall_z)
	r.weather = Weather.new()
	r.weather.snow_cover = snow
	r.pl = PlayerController.new()
	r.pl.setup(r.f, null)
	if stamina:
		r.pl.stamina = Stamina.new()
	r.boats = Boats.new()
	r.boats.setup(r.f)
	root.add_child(r.boats)
	r.sleds = Sleds.new()
	r.sleds.boats = r.boats
	r.sleds.player = r.pl
	r.sleds.terrain = r.f
	r.sleds.weather = r.weather
	r.sleds.inventory = Inventory.new()
	root.add_child(r.sleds)
	r.pl.sleds = r.sleds
	r.sleds.notice.connect(func(s: String): r.notes.append(s))
	r.pl.place_at(0.0, z0)
	r.pl.yaw = PI
	r.sleds.add(r.uid, Vector3(0.0, r.f.height_at(0.0, z0) + 0.04, z0), PI)
	return r

func drop(r: Rig) -> void:
	r.boats.queue_free()
	r.sleds.queue_free()
	r.pl.free()

func speed(r: Rig) -> float:
	return r.sleds.speed_of(r.uid)

func set_vel(r: Rig, v: Vector2) -> void:
	r.boats.by_uid(r.uid)["vel"] = v

func pos2(r: Rig) -> Vector2:
	var p := r.boats.by_uid(r.uid)["pos"] as Vector3
	return Vector2(p.x, p.z)

func hold(r: Rig, seconds: float, mv: Vector2) -> void:
	for i in int(seconds / DT):
		r.pl.step(DT, mv, false, false)
		if r.pl.sledding < 0:
			return

func part_a() -> void:
	# 1. 15 Grad Gefaelle, aus dem Stand, ohne Eingabe
	var r := rig(15.0)
	r.sleds.board(r.uid)
	var ok_state := r.pl.sledding == r.uid
	var dist := -1.0
	var p0 := pos2(r)
	var steps := 0
	while steps < 60 * 30 and dist < 0.0:
		r.pl.step(DT, Vector2.ZERO, false, false)
		steps += 1
		if speed(r) >= 8.0:
			dist = pos2(r).distance_to(p0)
	check("15 Grad Hang: aus dem Stand >= 8 m/s nach <= 40 m (ohne Eingabe)", ok_state and dist > 0.0 and dist <= 40.0, "%.1f m nach %.1f s" % [dist, steps * DT])
	hold(r, 2.0, Vector2.ZERO)
	check("... und er faehrt weiter (Zustand lief durch, schneller als 8 m/s)", r.pl.sledding == r.uid and speed(r) >= 8.0, "%.1f m/s" % speed(r))
	var lowest := r.f.height_at(pos2(r).x, pos2(r).y)
	check("... folgt dem Gelaende (Hoehe Spieler - Boden <= 0,1 m, kein Abheben)", absf(r.pl.position.y - lowest) <= 0.1, "%.3f m" % (r.pl.position.y - lowest))
	drop(r)
	# 2. 3 Grad: Reibung haelt (Grenzfall unter der Haftgrenze tan = 0,07)
	r = rig(3.0)
	r.sleds.board(r.uid)
	var q0 := pos2(r)
	hold(r, 10.0, Vector2.ZERO)
	check("Grenzfall 3 Grad Hang (unter der Reibung): bleibt stehen (<= 0,5 m in 10 s)", pos2(r).distance_to(q0) <= 0.5, "%.3f m" % pos2(r).distance_to(q0))
	drop(r)
	# 3. Ebene: anschieben bis 3 m/s, loslassen, ausrollen
	r = rig(0.0)
	r.sleds.board(r.uid)
	var guard := 0
	while speed(r) < Sleds.PUSH_MAX - 0.05 and guard < 600:
		r.pl.step(DT, Vector2(0, 1), false, false)
		guard += 1
	var v_rel := speed(r)
	var rel := pos2(r)
	var tstop := 0.0
	while speed(r) > 0.05 and tstop < 30.0:
		r.pl.step(DT, Vector2.ZERO, false, false)
		tstop += DT
	var coast := pos2(r).distance_to(rel)
	check("Ebene: aus %.1f m/s (angeschoben) rollt er <= 10 m aus und steht" % v_rel, v_rel >= 2.9 and coast <= 10.0 and speed(r) <= 0.05, "%.1f m in %.1f s" % [coast, tstop])
	drop(r)
	# 4. Grenzfall: aus 8 m/s in der Ebene ist der Bremsweg endlich (ohne Bremse) und bergauf kuerzer
	r = rig(0.0)
	r.sleds.board(r.uid)
	set_vel(r, Vector2(0, 8))
	var s0 := pos2(r)
	var tt := 0.0
	while speed(r) > 0.05 and tt < 60.0:
		r.pl.step(DT, Vector2.ZERO, false, false)
		tt += DT
	var free_roll := pos2(r).distance_to(s0)
	check("Grenzfall 8 m/s in der Ebene ohne Bremse: Bremsweg endlich (steht nach <= 30 s)", speed(r) <= 0.05 and tt <= 30.0, "%.0f m in %.1f s" % [free_roll, tt])
	drop(r)
	# 5. bergauf (10 Grad, Fahrtrichtung +z steigt: Rampe negativ)
	r = rig(-10.0)
	r.sleds.board(r.uid)
	set_vel(r, Vector2(0, 3))
	var u0 := pos2(r)
	var apex := 0.0
	var t_apex := -1.0
	var t := 0.0
	while t < 3.0:
		r.pl.step(DT, Vector2.ZERO, false, false)
		t += DT
		apex = maxf(apex, pos2(r).y - u0.y)
		var vv := r.boats.by_uid(r.uid)["vel"] as Vector2
		if vv.y <= 0.0 and t_apex < 0.0:
			t_apex = t
	check("Bergauf (10 Grad): aus 3 m/s kommt er nach <= 3 s zum Stehen (Umkehr), hoechstens 3 m hinauf", t_apex > 0.0 and apex <= 3.0, "Umkehr nach %.2f s, %.2f m hoch" % [t_apex, apex])
	drop(r)
	# 6. Bremsen (S): aus 8 m/s halbiert in <= 1 s; ohne S nicht
	r = rig(0.0)
	r.sleds.board(r.uid)
	set_vel(r, Vector2(0, 8))
	var tb := 0.0
	while speed(r) > 4.0 and tb < 10.0:
		r.pl.step(DT, Vector2(0, -1), false, false)
		tb += DT
	var rb := rig(0.0)
	rb.sleds.board(rb.uid)
	set_vel(rb, Vector2(0, 8))
	var tn := 0.0
	while speed(rb) > 4.0 and tn < 20.0:
		rb.pl.step(DT, Vector2.ZERO, false, false)
		tn += DT
	check("Bremsen (S): 8 -> 4 m/s in <= 1 s (ohne S dauert es mehr als 3 s)", tb <= 1.0 and tn > 3.0, "mit S %.2f s, ohne %.2f s" % [tb, tn])
	drop(r)
	drop(rb)
	# 7. Lenken: A/D aendern den Kurs
	var res := []
	for side in [1.0, -1.0]:
		var rs := rig(0.0)
		rs.sleds.board(rs.uid)
		set_vel(rs, Vector2(0, 8))
		var v_start := rs.boats.by_uid(rs.uid)["vel"] as Vector2
		hold(rs, 2.0, Vector2(side, 0))
		var v_end := rs.boats.by_uid(rs.uid)["vel"] as Vector2
		res.append(snappedf(rad_to_deg(v_start.angle_to(v_end)), 0.1))
		drop(rs)
	check("Lenken: D und A drehen den Kurs je >= 15 Grad in 2 s, in entgegengesetzte Richtungen", absf(res[0]) >= 15.0 and absf(res[1]) >= 15.0 and signf(res[0]) != signf(res[1]), "D %s, A %s Grad" % [str(res[0]), str(res[1])])
	# 8. kein Schnee / Grenzwert 0,5
	for sc in [0.0, 0.49, 0.5]:
		var rn := rig(0.0, sc)
		var before := rn.pl.position
		rn.sleds.board(rn.uid)
		var want: bool = sc >= 0.5
		check("Schneedecke %.2f: %s" % [sc, "Aufsteigen geht" if want else "kein Fahren, Ansage 'Hier kein Schnee', Position unveraendert"], (rn.pl.sledding == rn.uid) == want and (want or (rn.notes == [Sleds.NO_SNOW_NOTE] and rn.pl.position == before)), "sledding %d, Meldungen %s" % [rn.pl.sledding, str(rn.notes)])
		drop(rn)
	# 9. zu steil: 35 Grad steht, 28 Grad rutscht
	var rt := rig(35.0)
	var steep_before := rt.pl.position
	rt.sleds.board(rt.uid)
	hold(rt, 3.0, Vector2.ZERO)
	check("Hang 35 Grad: Hinweis, kein Rutschen, kein Absturz (Weg <= 0,1 m in 3 s)", rt.notes.has(Sleds.SLOPE_NOTE) and rt.pl.position.distance_to(steep_before) <= 0.1 and rt.pl.sledding == rt.uid, "Meldungen %s, Weg %.3f m" % [str(rt.notes), rt.pl.position.distance_to(steep_before)])
	drop(rt)
	var rg := rig(28.0)
	rg.sleds.board(rg.uid)
	var g0 := pos2(rg)
	hold(rg, 3.0, Vector2.ZERO)
	check("Grenzfall 28 Grad (unter 30): er rutscht (> 5 m in 3 s), keine Steil-Meldung", pos2(rg).distance_to(g0) > 5.0 and not rg.notes.has(Sleds.SLOPE_NOTE), "%.1f m, %s" % [pos2(rg).distance_to(g0), str(rg.notes)])
	drop(rg)
	# 10. Wasser am Hangende
	var rw := rig(15.0, 0.8, 140.0, 1e9, false, -40.0)
	rw.sleds.board(rw.uid)
	hold(rw, 12.0, Vector2.ZERO)
	var pw := pos2(rw)
	var surf := rw.f.water_surface_at(pw.x, pw.y)
	check("Wasser am Hangende: Schlitten stoppt vor dem Wasser mit Ansage, nie im Wasser", rw.f.height_at(pw.x, pw.y) >= surf - 0.3 and speed(rw) < 0.05 and rw.notes.size() >= 1, "Boden %.2f Wasser %.2f, Meldungen %s" % [rw.f.height_at(pw.x, pw.y), surf, str(rw.notes)])
	drop(rw)
	# 11. Klippe quer zur Fahrt
	var rc := rig(15.0, 0.8, -1000.0, 20.0)
	rc.sleds.board(rc.uid)
	hold(rc, 10.0, Vector2.ZERO)
	check("Klippe (3 m Stufe bei z = 20): bleibt davor stehen, Ansage (Steil- oder Aufprall-Meldung), nicht hindurch", pos2(rc).y < 20.0 and speed(rc) < 0.05 and (rc.notes.has(Sleds.HIT_NOTE) or rc.notes.has(Sleds.SLOPE_NOTE)), "z %.1f, Meldungen %s" % [pos2(rc).y, str(rc.notes)])
	drop(rc)
	# 12. Ausdauer beim Anschieben
	var rs2 := rig(0.0, 0.8, -1000.0, 1e9, true)
	rs2.sleds.board(rs2.uid)
	hold(rs2, 3.0, Vector2(0, 1))
	var spent := Stamina.MAX - rs2.pl.stamina.value
	var rs3 := rig(0.0, 0.8, -1000.0, 1e9, true)
	rs3.pl.stamina.value = 0.0
	rs3.sleds.board(rs3.uid)
	hold(rs3, 2.0, Vector2(0, 1))
	check("Anschieben (W) kostet Ausdauer; mit leerer Ausdauer schiebt nichts an", spent >= 5.0 and speed(rs3) <= 0.05 and speed(rs2) > 1.0, "verbraucht %.1f, leer: %.2f m/s" % [spent, speed(rs3)])
	drop(rs2)
	drop(rs3)
	# 13. Spielstand-Form: Marke, Lage, Tempo bleiben; Boot-Angebote ignorieren den Schlitten
	var ra := rig(0.0)
	set_vel(ra, Vector2(0, 2.5))
	var arr := ra.boats.to_array()
	var carried := -1
	ra.boats.restore(arr, carried)
	check("Spielstand: Schlitten bleibt Schlitten (Marke, Lage, Tempo), Boot-Einsteigen/Aufnehmen sieht ihn nicht", arr.size() == 1 and bool(arr[0].get("sled", false)) and ra.boats.sleds.has(ra.uid) and ra.sleds.all().size() == 1 and absf(speed(ra) - 2.5) < 0.01 and ra.boats.nearest(ra.pl.position) == -1 and ra.boats.offers().is_empty(), str(arr))
	var old := arr.duplicate(true)
	old[0].erase("sled")
	ra.boats.restore(old, -1)
	check("Alter Spielstand ohne Feld 'sled': geladen wird ein Boot, kein Schlitten, kein Fehler", ra.sleds.all().is_empty() and ra.boats.boats.size() == 1, "%d Schlitten, %d Boote" % [ra.sleds.all().size(), ra.boats.boats.size()])
	drop(ra)

# ---------------------------------------------------------------- Teil B

func key(code: Key, pressed: bool, shift := false) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	ev.shift_pressed = shift
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key, shift := false) -> void:
	key(code, true, shift)
	await process_frame
	key(code, false, shift)
	await process_frame

func flat_spot(f: HeightField) -> Vector2:
	var best := Vector2.ZERO
	var best_v := 1e9
	for gx in range(-300, 301, 20):
		for gz in range(-300, 301, 20):
			var x := float(gx)
			var z := float(gz)
			if f.height_at(x, z) < f.water_level + 6.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for dx in [-12.0, 0.0, 12.0]:
				for dz in [-12.0, 0.0, 12.0]:
					var h := f.height_at(x + dx, z + dz)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < best_v and f.height_at(x, z) < 150.0:
				best_v = hi - lo
				best = Vector2(x, z)
	return best

func look_at_sled(pl: PlayerController, at: Vector3) -> void:
	pl.yaw = atan2(-(at.x - pl.position.x), -(at.z - pl.position.z))
	pl.rotation.y = pl.yaw
	pl.pitch = 0.0
	pl.camera.rotation.x = 0.0

func part_b() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 5:
		await process_frame
	var f: HeightField = w.terrain
	var pl: PlayerController = w.player
	var b: Builder = w.builder
	w.time_of_day.hours_per_second = 0.0
	w.weather.force(&"clear")
	w.weather.set_process(false)
	w.weather.snow_cover = 0.9
	var spot := flat_spot(f)
	pl.place_at(spot.x, spot.y)
	pl.yaw = 0.0
	pl.rotation.y = 0.0
	await process_frame
	var sled_notes := []
	w.sleds.notice.connect(func(s: String): sled_notes.append(s))
	# Bau
	b.pieces.append({"uid": 8801, "id": &"workbench", "pos": Vector3(spot.x + 3.0, f.height_at(spot.x + 3.0, spot.y), spot.y), "rot": 0, "supported": true})
	b._spawn_node(b.piece_by_uid(8801))
	var inv: Inventory = w.inventory
	inv.items[&"wood"] = 6
	inv.items[&"barren"] = 2
	inv.items[&"schlitten"] = 0
	var res := b.place(&"sled", pl.position + Vector3(0, 0, -2.0), 0)
	check("Bau (Werkbank in der Naehe, 6 Holz + 2 Eisenbarren): Schlitten im Gepaeck, Material weg", res == 0 and inv.count(&"schlitten") == 1 and inv.count(&"wood") == 0 and inv.count(&"barren") == 0, "Antwort %d, Meldung '%s'" % [res, b.message])
	inv.items[&"wood"] = 5
	inv.items[&"barren"] = 2
	var res2 := b.place(&"sled", pl.position + Vector3(0, 0, -2.0), 0)
	check("Grenzfall: 5 statt 6 Holz (und schon einen im Gepaeck): nicht baubar, nichts abgezogen", res2 == -1 and inv.count(&"wood") == 5 and inv.count(&"schlitten") == 1, "Meldung '%s'" % b.message)
	# Tab - Gepaeck - Auslegen
	w.ui._on_place_sled()
	await process_frame
	var lying: Array = w.sleds.all()
	check("Auslegen (Tab - Gepaeck): Schlitten liegt vor dem Spieler (<= 3 m), Gepaeck leer", lying.size() == 1 and inv.count(&"schlitten") == 0 and Vector2((lying[0]["pos"] as Vector3).x - pl.position.x, (lying[0]["pos"] as Vector3).z - pl.position.z).length() <= 3.0, "%d liegen" % lying.size())
	var uid: int = int(lying[0]["uid"])
	# E: aufsteigen (echte Taste, Vermittler)
	await frames(2)
	await tap(KEY_E)
	await frames(2)
	check("E am Schlitten: Spieler sitzt drauf (echte Taste)", pl.sledding == uid, "sledding %d (erwartet %d), Meldungen %s" % [pl.sledding, uid, str(sled_notes)])
	# W gehalten: anschieben, Zustand durchgehend
	Engine.max_physics_steps_per_frame = 1
	var p_start := pl.position
	key(KEY_W, true)
	var through := true
	for i in 150:
		await process_frame
		through = through and pl.sledding == uid
	var v_push: float = w.sleds.speed_of(uid)
	key(KEY_W, false)
	check("W gehalten (echte Taste) ~2,5 s: schiebt an, Weg >= 3 m, Zustand lief durch", through and v_push >= 1.0 and pl.position.distance_to(p_start) >= 3.0, "%.1f m/s, %.1f m" % [v_push, pl.position.distance_to(p_start)])
	# S: bremsen
	var v_before: float = w.sleds.speed_of(uid)
	key(KEY_S, true)
	for i in 30:
		await process_frame
	key(KEY_S, false)
	check("S gehalten: das Tempo faellt (echte Taste, ca. 0,5 s)", w.sleds.speed_of(uid) < v_before * 0.5 + 0.05 and pl.sledding == uid, "%.2f -> %.2f m/s" % [v_before, w.sleds.speed_of(uid)])
	# A/D lenken
	var yaw0: float = pl.yaw
	key(KEY_W, true)
	for i in 90:
		await process_frame
	key(KEY_W, false)
	key(KEY_D, true)
	for i in 60:
		await process_frame
	key(KEY_D, false)
	check("D gehalten (echte Taste): Blickrichtung dreht mit (yaw sinkt >= 0,15 rad in 1 s)", yaw0 - pl.yaw >= 0.15, "%.3f rad" % (yaw0 - pl.yaw))
	# Absteigen
	var sled_pos := (w.boats.by_uid(uid)["pos"] as Vector3)
	await tap(KEY_E)
	await frames(2)
	for i in 60:
		await process_frame
	var after := (w.boats.by_uid(uid)["pos"] as Vector3)
	check("E: Absteigen, der Schlitten bleibt stehen (1 s spaeter an derselben Stelle), Spieler zu Fuss daneben", pl.sledding < 0 and after.distance_to(sled_pos) <= 0.05 and Vector2(pl.position.x - after.x, pl.position.z - after.z).length() <= 3.0, "Versatz %.3f m" % after.distance_to(sled_pos))
	# Spielstand: sichern, laden
	var cap := Savegame.capture(w.config, pl, w.time_of_day, inv, b, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies, w.clothing)
	var saved := (cap["boats"] as Array).filter(func(e): return bool(e.get("sled", false)))
	var pos_saved := after
	w.boats.restore([], -1)
	check("Spielstand: Schlitten steht im Speicherstand (Marke 'sled')", saved.size() == 1, str(saved))
	w.boats.restore(cap["boats"], -1)
	await process_frame
	var back: Array = w.sleds.all()
	check("Neuladen: Schlitten an alter Stelle (<= 0,01 m)", back.size() == 1 and (back[0]["pos"] as Vector3).distance_to(pos_saved) <= 0.01, "%d, Abstand %.4f" % [back.size(), (back[0]["pos"] as Vector3).distance_to(pos_saved) if back.size() == 1 else -1.0])
	# Shift+E: aufnehmen (der Schlitten muss im Blickfeld liegen)
	look_at_sled(pl, w.sleds.all()[0]["pos"])
	await frames(3)
	await tap(KEY_E, true)
	await frames(2)
	check("Shift+E am Schlitten: im Gepaeck, nicht mehr in der Welt", inv.count(&"schlitten") == 1 and w.sleds.all().is_empty(), "Gepaeck %d, liegen %d" % [inv.count(&"schlitten"), w.sleds.all().size()])
	# Kein Schnee: Aufsteigen verweigert
	w.ui._on_place_sled()
	w.weather.snow_cover = 0.0
	look_at_sled(pl, w.sleds.all()[0]["pos"])
	await frames(3)
	var pp := pl.position
	await tap(KEY_E)
	await frames(2)
	check("Ohne Schnee (Welt, echte Taste E): kein Fahren, Ansage 'Hier kein Schnee', Position unveraendert", pl.sledding < 0 and sled_notes.has(Sleds.NO_SNOW_NOTE) and pl.position.distance_to(pp) <= 0.05, "Meldungen %s" % str(sled_notes.slice(-2)))
	w.weather.snow_cover = 0.9
	Engine.max_physics_steps_per_frame = 8
	await part_remote(f)

## Mitspieler auf dem Schlitten im Bild: Figur + Schlitten gegen Schlitten allein (>= 300 px), Kurvenneigung.
func part_remote(f: HeightField) -> void:
	var rp := RemotePlayers.new()
	rp.terrain = f
	w.add_child(rp)
	rp.set_process(false)
	rp._make(77, "Mia", "#cc4040")
	var node: Node3D = rp.figures[77]["node"]
	var fig: Node3D = rp.figures[77]["fig"]
	var floor_mi := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(40.0, 0.2, 40.0)
	floor_mi.mesh = fm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.9, 0.92, 0.95)
	floor_mi.material_override = mat
	var base: Vector3 = w.player.position + Vector3(0.0, 14.0, 0.0)
	floor_mi.position = base + Vector3(0.0, -0.1, 0.0)
	w.add_child(floor_mi)
	w.player.set_physics_process(false)
	var cam := Camera3D.new()
	cam.fov = 45.0
	w.add_child(cam)
	cam.current = true
	cam.global_position = base + Vector3(0.0, 1.6, 4.0)
	cam.look_at(base + Vector3(0.0, 0.6, 0.0))
	w._hud_layer.visible = false
	var at := base
	rp.figures[77]["seen"] = false
	rp.apply_pos({"id": 77, "x": at.x, "y": at.y, "z": at.z, "yaw": 0.0, "st": "sled", "seg": [0, 0]})
	for i in 30:
		rp._process(DT)
	await frames(3)
	var both: Image = root.get_texture().get_image()
	fig.visible = false
	await frames(3)
	var only_sled: Image = root.get_texture().get_image()
	var sm0 := node.get_node("SledModel") as Node3D
	sm0.visible = false
	await frames(3)
	var nothing: Image = root.get_texture().get_image()
	sm0.visible = true
	fig.visible = true
	var d := 0
	var sled_px := 0
	for y in range(100, 620):
		for x in range(340, 940):
			var a := both.get_pixel(x, y)
			var c := only_sled.get_pixel(x, y)
			if absf(a.r - c.r) + absf(a.g - c.g) + absf(a.b - c.b) > 0.1:
				d += 1
			var n0 := nothing.get_pixel(x, y)
			if absf(c.r - n0.r) + absf(c.g - n0.g) + absf(c.b - n0.b) > 0.1:
				sled_px += 1
	check("Mitspieler (Zustand sled) 4 m vor der Kamera: Figur sitzt auf dem Schlitten (>= 300 px Unterschied zu 'Schlitten allein', Schlitten sichtbar)", d >= 300 and sled_px >= 300 and node.get_node_or_null("SledModel") != null, "Figur %d px, Schlitten %d px" % [d, sled_px])
	both.save_png("res://renders/t456_mitspieler.png")
	# zu Fuss: kein Schlitten unter ihm
	rp.apply_pos({"id": 77, "x": at.x, "y": at.y, "z": at.z, "yaw": 0.0, "st": "walk", "seg": [0, 0]})
	for i in 10:
		rp._process(DT)
	var sm := node.get_node("SledModel") as Node3D
	check("Grenzfall: Zustand walk -> Schlitten unter dem Mitspieler weg", not sm.visible, "visible %s" % str(sm.visible))
	# Kurvenneigung: 1,5 s bei 8 m/s mit Gierrate 0,9 rad/s
	var yaw := 0.0
	var pos := at
	var rolls := []
	for i in 90:
		if i % 6 == 0:
			yaw += 0.9 * DT * 6.0
			pos += Vector3(-sin(yaw), 0.0, -cos(yaw)) * 8.0 * DT * 6.0
			rp.apply_pos({"id": 77, "x": pos.x, "y": pos.y, "z": pos.z, "yaw": yaw, "st": "sled", "seg": [0, 0]})
		rp._process(DT)
		rolls.append(sm.rotation.z)
	var straight := []
	var pos2v := at
	rp.figures[77]["seen"] = false
	rp.apply_pos({"id": 77, "x": pos2v.x, "y": pos2v.y, "z": pos2v.z, "yaw": 0.0, "st": "sled", "seg": [0, 0]})
	for i in 60:
		if i % 6 == 0:
			pos2v += Vector3(0.0, 0.0, -1.0) * 8.0 * DT * 6.0
			rp.apply_pos({"id": 77, "x": pos2v.x, "y": pos2v.y, "z": pos2v.z, "yaw": 0.0, "st": "sled", "seg": [0, 0]})
		rp._process(DT)
		straight.append(sm.rotation.z)
	var rmax := 0.0
	for r_ in rolls:
		rmax = maxf(rmax, absf(r_))
	var smax := 0.0
	for r_ in straight.slice(20):
		smax = maxf(smax, absf(r_))
	check("Neigung in der Kurve: Schlitten rollt >= 0,05 rad, geradeaus <= 0,02 rad", rmax >= 0.05 and smax <= 0.02, "Kurve %.3f, geradeaus %.3f rad" % [rmax, smax])

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	part_a()
	await part_b()
	print("SLED %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
