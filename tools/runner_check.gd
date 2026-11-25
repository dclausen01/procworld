extends SceneTree

## T150: Steinlaeufer. Lebensraum (Felshang > 20 Grad, >= 100 m vom Start), Sprung (Weite, Dauer, 2 Schaden), Ausweichen des Spielers, Erholungsfenster
## (Hieb landet immer, sonst weicht er oft aus), Verlust des Spielers auf ebenem Boden nach 8 s samt Rueckkehr ins Revier, Render 101_steinlaeufer.
## Aufruf ueber tools/runner_check.sh.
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

var w: Node
var cs: Creatures
var f: HeightField

func put(cr: Dictionary, p: Vector3, state: StringName = &"chase") -> void:
	cr["pos"] = Vector3(p.x, f.height_at(p.x, p.z), p.z)
	cr["home"] = cr["pos"]
	cr["state"] = state
	cr["atk"] = &""
	cr["at"] = 0.0
	cr["cd"] = 0.0
	cr["hp"] = Creatures.R_HP
	cr["flat_t"] = 0.0
	cr["t"] = 5.0

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, f.height_at(x, z), z)

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	ToolGuard.watch(self, 500.0)
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 22.0
	w._hud_layer.visible = false
	w.wildlife.set_process(false)
	w.flowers.visible = false
	cs = w.creatures
	cs.set_process(false)
	cs.night = 1.0
	w.hand.set_process(false)
	f = w.terrain
	var start: Vector2 = f.find_spawn()

	# --- Lebensraum ---
	var runners: Array[int] = []
	for i in cs.list.size():
		if Creatures.is_runner(cs.list[i]):
			runners.append(i)
	check("T150 Steinlaeufer erzeugt (mindestens 2)", runners.size() >= 2, "%d Steinlaeufer, %d Kreaturen gesamt" % [runners.size(), cs.list.size()])
	var all_slope := true
	var all_far := true
	var in_band := 0
	var min_d := 1e9
	var min_slope := 1e9
	for i in runners:
		var h: Vector3 = cs.list[i]["home"]
		var sl := Creatures.slope_deg(f, h.x, h.z)
		var d := Vector2(h.x - start.x, h.z - start.y).length()
		min_slope = minf(min_slope, sl)
		min_d = minf(min_d, d)
		if sl <= Creatures.R_HABITAT_DEG:
			all_slope = false
		if d < Creatures.R_HOME_MIN:
			all_far = false
		if d >= Creatures.R_BAND_LO and d <= Creatures.R_BAND_HI:
			in_band += 1
		print("INFO Steinlaeufer %d: Heimat (%.0f, %.0f), Neigung %.1f Grad, %.0f m vom Start" % [i, h.x, h.z, sl, d])
	check("T150 Lebensraum: jeder Heimatpunkt am Felshang (> 20 Grad)", all_slope, "kleinste Neigung %.1f Grad" % min_slope)
	check("T150 mindestens 100 m vom Start", all_far, "kleinster Abstand %.0f m" % min_d)
	print("METRIC runner_im_ring_400_700 %d von %d" % [in_band, runners.size()])
	check("T150 Ring 400..700 m: Steinlaeufer liegen dort (Mehrheit)", in_band * 2 >= runners.size(), "%d von %d" % [in_band, runners.size()])

	var ri := runners[0]
	var cr: Dictionary = cs.list[ri]
	var h0: Vector3 = cr["home"]
	# freie Stelle: die Heimat des ersten Laeufers, Spieler 3,5 m ostlich
	var dt := 1.0 / 60.0

	# --- Sprung: Weite, Dauer, Schaden ---
	put(cr, h0)
	var pp := ground(h0.x + 3.5, h0.z)
	w.vitals.restore()
	var j_start := Vector3.ZERO
	var j_end := Vector3.ZERO
	var t_jump := 0.0
	var seen_jump := false
	var struck: Array = []
	cs.attack_struck.connect(func(i, hit): struck.append(hit))
	var t := 0.0
	var phase_log: Array[String] = []
	while t < 4.0:
		var before: StringName = cr["atk"]
		cs.advance(dt, pp, [])
		w.vitals.advance(dt)
		t += dt
		var after: StringName = cr["atk"]
		if after != before:
			phase_log.append("%s@%.2f" % [after, t])
		if before == &"windup" and after == &"jump":
			j_start = cr["pos"]
			t_jump = 0.0
			seen_jump = true
		if after == &"jump":
			t_jump += dt
		if before == &"jump" and after == &"recover":
			j_end = cr["pos"]
			break
	var jd := Vector2(j_end.x - j_start.x, j_end.z - j_start.z).length()
	print("METRIC sprung weite %.2f m dauer %.2f s phasen %s" % [jd, t_jump, str(phase_log)])
	check("T150 Sprung wurde ausgeloest (Ducken, Sprung, Erholung)", seen_jump and phase_log.size() >= 2, str(phase_log))
	check("T150 Sprungweite 3,5 m +-0,3", absf(jd - 3.5) <= 0.3, "%.2f m" % jd)
	check("T150 Sprungdauer 0,5 s +-0,1", absf(t_jump - 0.5) <= 0.1, "%.3f s" % t_jump)
	check("T150 Treffer im Sprung: 2 Schaden (Herzen 3 -> 1)", w.vitals.hearts == 1 and struck == [true], "%d Herzen, struck %s" % [w.vitals.hearts, str(struck)])

	# Gegenprobe: Spieler weicht seitlich aus (3 m), Landung geht ins Leere
	put(cr, h0)
	w.vitals.restore()
	struck.clear()
	pp = ground(h0.x + 3.5, h0.z)
	t = 0.0
	while t < 4.0 and struck.is_empty():
		if cr["atk"] == &"jump" and cr["at"] > 0.1:
			pp = ground(h0.x + 3.5, h0.z + 3.0)   # zur Seite gesprungen, ausserhalb von 1,6 m um den Landepunkt
		cs.advance(dt, pp, [])
		w.vitals.advance(dt)
		t += dt
	check("T150 Gegenprobe: seitlich ausgewichen -> kein Schaden", w.vitals.hearts == 3 and struck == [false], "%d Herzen, struck %s" % [w.vitals.hearts, str(struck)])
	# Gegenprobe Schild: frontal blockt auch den Sprung
	put(cr, h0)
	w.vitals.restore()
	struck.clear()
	pp = ground(h0.x + 3.5, h0.z)
	cs.shield_up = true
	cs.player_yaw = atan2(3.5, 0.0)   # Blick nach Westen zum Laeufer
	t = 0.0
	while t < 4.0 and struck.is_empty():
		cs.advance(dt, pp, [])
		w.vitals.advance(dt)
		t += dt
	check("T150 Schild frontal blockt den Sprung (0 Schaden)", w.vitals.hearts == 3 and struck == [false], "%d Herzen" % w.vitals.hearts)
	cs.shield_up = false

	# --- Erholungsfenster: Hieb landet immer; sonst weicht er aus ---
	var landed_rec := 0
	for k in 12:
		put(cr, h0)
		pp = ground(h0.x + 3.5, h0.z + 6.0)   # daneben: der Sprung geht ins Leere, Erholung folgt
		t = 0.0
		while t < 4.0 and cr["atk"] != &"recover":
			cs.advance(dt, pp, [])
			t += dt
		var hp_before: int = cr["hp"]
		cs.hit(ri, 1, ground(h0.x, h0.z + 2.0))
		if cr["hp"] == hp_before - 1:
			landed_rec += 1
	check("T150 Erholungsfenster: 12 von 12 Hieben landen (er weicht nicht aus)", landed_rec == 12, "%d von 12" % landed_rec)
	var landed := 0
	var ducked := 0
	for k in 60:
		put(cr, h0)
		var hp_before2: int = cr["hp"]
		cs.hit(ri, 1, ground(h0.x, h0.z + 2.0))
		if cr["hp"] == hp_before2 - 1:
			landed += 1
		else:
			ducked += 1
	print("METRIC hieb_gegen_verfolgenden landet %d ausgewichen %d (60 Hiebe)" % [landed, ducked])
	check("T150 Gegenprobe ausserhalb der Erholung: er weicht manchmal aus, manchmal trifft es (je >= 8 von 60)", landed >= 8 and ducked >= 8, "%d trafen, %d ausgewichen" % [landed, ducked])
	# Leben 10 und Axt 2: fuenf Treffer erlegen ihn (in Erholung)
	put(cr, h0)
	cr["state"] = &"stun"   # benommen: jeder Hieb landet
	var n_hits := 0
	while cr["state"] != &"dead" and n_hits < 20:
		cr["state"] = &"stun" if cr["state"] != &"dead" else &"dead"
		cs.hit(ri, 2, ground(h0.x, h0.z + 2.0))
		n_hits += 1
	check("T150 Leben 10: fuenf Axthiebe (2) erlegen ihn", cr["state"] == &"dead" and n_hits == 5, "%d Hiebe" % n_hits)

	# --- ebener Boden: Verfolgung endet nach 8 s, Rueckkehr ins Revier ---
	var flat := Vector2.ZERO
	var found := false
	var best_max := 1e9
	for oz in range(-500, 501, 10):
		for ox in range(-500, 501, 10):
			if f.above_water_at(ox, oz) < 1.5:
				continue
			var mx := 0.0
			for qx in range(-2, 35, 3):   # der Weg des Laeufers und des fliehenden Spielers (nach +x)
				for qz in range(-2, 3, 2):
					mx = maxf(mx, Creatures.slope_deg(f, ox + qx, oz + qz))
					if f.above_water_at(ox + qx, oz + qz) < 1.0:
						mx = 99.0
				if mx > best_max:
					break
			if mx < best_max:
				best_max = mx
				flat = Vector2(ox, oz)
	found = best_max < Creatures.R_FLAT_DEG + 1.0   # die Strecke ist gross; massgeblich ist die Neigung unter dem Laeufer (steht im Verlauf)
	print("INFO flachste Strecke: ab (%.0f, %.0f), groesste Neigung %.1f Grad" % [flat.x, flat.y, best_max])
	check("T150 ebenes Gelaende fuer die Verfolgung gefunden", found, str(flat))
	cs.vegetation = null   # freie Bahn: keine Baeume/Ruinen/Bauten, die den Laeufer in der Testgasse aufhalten
	cs.ruins = null
	cs.builder = null
	put(cr, ground(flat.x, flat.y))
	var home_flat: Vector3 = cr["home"]
	var runner_pos := Vector2(home_flat.x, home_flat.z)
	var pdir := Vector2(1, 0)
	var ppos2 := Vector2(home_flat.x + 7.0, home_flat.z)
	cs.night = 0.0   # tags: Laeufer 1,5 m/s, der Spieler geht gleich schnell weg (der Abstand bleibt, er springt nie an)
	t = 0.0
	var t_lost := -1.0
	var d_at_loss := 0.0
	var states_seen := {}
	while t < 14.0 and t_lost < 0.0:
		ppos2 += pdir * Creatures.R_SPEED_DAY * dt
		var pv := ground(ppos2.x, ppos2.y)
		cs.advance(dt, pv, [])
		t += dt
		states_seen[cr["state"]] = true
		if t_lost < 0.0 and cr["state"] == &"return":
			t_lost = t
			d_at_loss = Vector2(cr["pos"].x - home_flat.x, cr["pos"].z - home_flat.z).length()
	print("METRIC verfolgung_endet nach %.2f s, Abstand zum Revierzentrum dabei %.1f m" % [t_lost, d_at_loss])
	check("T150 Flachland: Verfolgung endet nach 8 s (7,8 .. 8,3 s)", t_lost > 7.8 and t_lost < 8.3, "%.2f s" % t_lost)
	# Rueckkehr: Abstand zum Revierzentrum nimmt ab
	var d1 := Vector2(cr["pos"].x - home_flat.x, cr["pos"].z - home_flat.z).length()
	var d_hist := [d1]
	for step in 3:
		var tt := 0.0
		var ppx := Vector3(INF, 0, INF)
		while tt < 2.0:
			cs.advance(dt, ppx, [])
			tt += dt
		d_hist.append(Vector2(cr["pos"].x - home_flat.x, cr["pos"].z - home_flat.z).length())
	check("T150 Rueckkehr ins Revier: Abstand zum Zentrum nimmt ab", d_hist[1] < d_hist[0] and d_hist[2] <= d_hist[1], "%s m" % str(d_hist.map(func(v): return snappedf(v, 0.1))))
	# Gegenprobe: derselbe Ablauf am Hang (home steil): die Verfolgung endet nicht
	put(cr, h0)
	var ppos3 := Vector2(h0.x + 7.0, h0.z)
	var lost_steep := false
	t = 0.0
	var steep_sl := Creatures.slope_deg(f, h0.x, h0.z)
	while t < 12.0:
		ppos3 += Vector2(0.0, 1.0) * 1.0 * dt   # Spieler bleibt am Hang (kaum Bewegung)
		cs.advance(dt, ground(ppos3.x, ppos3.y), [])
		t += dt
		if cr["state"] == &"return":
			lost_steep = true
	check("T150 Gegenprobe Felshang (%.0f Grad): Verfolgung endet nicht nach 8 s" % steep_sl, not lost_steep, "12 s ohne Rueckkehr")
	# Tempo der Verfolgung: tags 1,5 m/s, nachts 3,0 (ebene Gasse, Spieler 15 m voraus und laeuft mit, damit er nie anspringt; je 2 s gemessen)
	var speeds := []
	for nv in [0.0, 1.0]:
		cs.night = nv
		put(cr, ground(flat.x, flat.y))
		var pq := Vector2(flat.x + 15.0, flat.y)
		var p0 := Vector2(cr["pos"].x, cr["pos"].z)
		t = 0.0
		while t < 2.0:
			pq.x += 3.0 * dt
			cs.advance(dt, ground(pq.x, pq.y), [])
			t += dt
		speeds.append(Vector2(cr["pos"].x, cr["pos"].z).distance_to(p0) / t)
	print("METRIC runner_tempo tags %.2f m/s nachts %.2f m/s" % [speeds[0], speeds[1]])
	check("T150 Tempo tags 1,5 m/s (+-0,15)", absf(speeds[0] - 1.5) <= 0.15, "%.2f m/s" % speeds[0])
	check("T150 Tempo nachts 3,0 m/s (+-0,15)", absf(speeds[1] - 3.0) <= 0.15, "%.2f m/s" % speeds[1])
	cs.night = 1.0

	# --- Hub-Anzeige: Sprung aus Start-/Landepunkt des Hubs nachspielen, Ausweichen aendert nichts ---
	cs.vegetation = w.vegetation
	cs.ruins = w.ruins
	cs.builder = w.builder
	put(cr, ground(h0.x, h0.z), &"chase")
	cs.hub_mode = true
	var sx := h0.x
	var sz := h0.z
	cs.apply_hub([[ri, sx, sz, 0.0, "chase", "jump", 10, sx + 3.5, sz, sx, sz]], false)
	var mid_ok := false
	var tt2 := 0.0
	while tt2 < 0.25 - dt / 2.0:
		cs.advance(dt, Vector3(INF, 0, INF), [])
		tt2 += dt
	var mid_x: float = cr["pos"].x
	mid_ok = absf(mid_x - (sx + 1.75)) < 0.3
	while tt2 < 0.5:
		cs.advance(dt, Vector3(INF, 0, INF), [])
		tt2 += dt
	var end_dev := Vector2(cr["pos"].x - (sx + 3.5), cr["pos"].z - sz).length()
	check("T150 Hub-Anzeige: Sprung nachgespielt (Mitte bei 1,75 m, Ende am Landepunkt <= 0,3 m)", mid_ok and end_dev <= 0.3, "Mitte %.2f m, Ende %.3f m daneben" % [mid_x - sx, end_dev])
	var hp_before_d: int = cr["hp"]
	var got_dodged: Array = []
	cs.dodged.connect(func(i): got_dodged.append(i))
	cs.on_hub_hit(ri, hp_before_d, false, sx + 3.5, sz, true)
	check("T150 Hub-Anzeige: ausgewichen (dodged) aendert Leben und Zustand nicht", cr["hp"] == hp_before_d and cr["state"] != &"stun" and got_dodged == [ri], "hp %d, Zustand %s" % [cr["hp"], cr["state"]])
	cs.hub_mode = false

	# --- Render 101: Sprung im Bild ---
	put(cr, h0)
	cr["state"] = &"chase"
	cr["atk"] = &"jump"
	cr["jx"] = h0.x
	cr["jz"] = h0.z
	cr["lx"] = h0.x + 3.5
	cr["lz"] = h0.z
	cr["at"] = 0.25
	var cam: Camera3D = w.player.camera
	w.player.place_at(h0.x + 30.0, h0.z + 30.0)
	var cp := Vector3(h0.x + 1.75, f.height_at(h0.x + 1.75, h0.z) + 0.8, h0.z)
	cam.global_position = Vector3(cp.x, cp.y + 0.4, cp.z + 6.0)
	cam.look_at(cp)
	cs._sync()
	await frames(3)
	var jump_img: Image = await shot()
	jump_img.save_png("res://renders/101_steinlaeufer.png")
	cr["atk"] = &""
	cr["state"] = &"rest"
	cr["pos"] = Vector3(h0.x + 30.0, h0.y, h0.z)
	cs._sync()
	await frames(2)
	var empty: Image = await shot()
	var n := 0
	for y in range(100, 620, 2):
		for x in range(240, 1040, 2):
			var a := jump_img.get_pixel(x, y)
			var b := empty.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.08:
				n += 1
	check("T150 Render: Steinlaeufer im Sprung im Bild (Differenz zum leeren Bild)", n > 600, "%d Pixel" % n)
	quit(1 if fails > 0 else 0)
