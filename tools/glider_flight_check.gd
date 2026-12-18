extends SceneTree

## T140: Nachladepruefung. 60 Spielsekunden (T466: feste Zahl Physikschritte, unter Last nicht kuerzer) Geradeausflug bei 15 m/s (W gehalten, echte Physik-Schritte) ueber die 10-km-Welt: in JEDEM Bild muss das Gelaende unter dem Spieler (und
## 30 m / 300 m voraus) als Kachel mit Mesh existieren und eine endliche, von 0 verschiedene Hoehe haben. Messung: Vorlauf (m) und Zeit (s) je neu geladener Kachel,
## Aufbauzeit einer Kachel (ms), groesste Bildzeit. Schlaegt es fehl, wird die Hoechstgeschwindigkeit (PlayerController.GLIDE_FAST) gesenkt - nicht die Kachelgroesse erhoeht.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)

func tile_loaded(chunks: TerrainChunks, field: HeightField, x: float, z: float) -> bool:
	var cx := floori((x / field.cell + field.config.resolution * 0.5) / TerrainChunks.CHUNK_CELLS)
	var cz := floori((z / field.cell + field.config.resolution * 0.5) / TerrainChunks.CHUNK_CELLS)
	var k := Vector2i(cx, cz)
	if not chunks._lazy_tiles.has(k):
		return false
	var node: Variant = chunks._lazy_tiles[k].get("node")
	return node != null and (node as MeshInstance3D).mesh != null

func _initialize() -> void:
	ToolGuard.watch(self, 570.0)
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 30:
		await process_frame
	var p: PlayerController = w.player
	var f: HeightField = w.terrain
	var ch: TerrainChunks = f.chunks
	check("grosse Welt (lazy), Kacheln aktiv", f.lazy and ch != null and ch.lazy, "%.0f m" % f.config.size_m)
	w.time_of_day.hours_per_second = 0.0
	w.weather.force_wind(0.0)
	# Aufbauzeit einer Kachel (LOD 0 = feinste Stufe, LOD 2 = gröbste)
	var sample := Vector2i(ch.tiles_x / 2 + 3, ch.tiles_x / 2 + 3)
	for lod in [0, 2]:
		var t0 := Time.get_ticks_usec()
		for n in 5:
			ch._build_tile((sample.x + n) * 64, sample.y * 64, (sample.x + n + 1) * 64, (sample.y + 1) * 64, TerrainChunks.LOD_STEPS[lod])
		print("METRIC kachel_aufbau_ms_lod%d %.2f" % [lod, float(Time.get_ticks_usec() - t0) / 5000.0])
	# Start hoch ueber dem Gelaende, damit 60 s Gleiten nie am Boden enden
	var sp: Vector2 = f.find_spawn()
	p.position = Vector3(sp.x, f.height_at(sp.x, sp.y) + 420.0, sp.y)
	p.yaw = PI * 0.25
	p.rotation.y = p.yaw
	p.start_glide()
	p.glide_speed = PlayerController.GLIDE_FAST
	key(KEY_W, true)
	var known := {}
	for k in ch._lazy_tiles.keys():
		known[k] = true
	var new_tiles := []   # [Vorlauf m, Zeit bis zur Ankunft s]
	var start_pos: Vector3 = p.position
	var holes := 0
	var zero_h := 0
	var frames_n := 0
	var worst_ms := 0.0
	var last_us := Time.get_ticks_usec()
	var min_ahead300 := true
	var t_start := Time.get_ticks_msec()
	var steps := 60 * Engine.physics_ticks_per_second   # T466: Spielzeit, nicht Wanduhr
	while frames_n < steps and p.gliding:
		await physics_frame
		frames_n += 1
		var now := Time.get_ticks_usec()
		worst_ms = maxf(worst_ms, float(now - last_us) / 1000.0)
		last_us = now
		var fwd := Vector2(-sin(p.glide_heading), -cos(p.glide_heading))
		var x := p.position.x
		var z := p.position.z
		if not tile_loaded(ch, f, x, z) or not tile_loaded(ch, f, x + fwd.x * 30.0, z + fwd.y * 30.0):
			holes += 1
		if not tile_loaded(ch, f, x + fwd.x * 300.0, z + fwd.y * 300.0):
			min_ahead300 = false
		var h := f.height_at(x, z)
		if is_nan(h) or h == 0.0:
			zero_h += 1
		for k in ch._lazy_tiles.keys():
			if not known.has(k):
				known[k] = true
				var info: Dictionary = ch._lazy_tiles[k]
				var d := TerrainChunks._rect_distance(info["rect"], p.position)
				new_tiles.append([d, d / maxf(p.glide_speed, 1.0)])
	key(KEY_W, false)
	var flown := Vector2(p.position.x - start_pos.x, p.position.z - start_pos.z).length()
	var min_lead := 1e9
	var min_t := 1e9
	for e in new_tiles:
		min_lead = minf(min_lead, e[0])
		min_t = minf(min_t, e[1])
	print("METRIC fluglaenge_m %.0f spielzeit_s %.1f wanduhr_s %.1f tempo %.1f schritte %d" % [flown, float(frames_n) / Engine.physics_ticks_per_second, float(Time.get_ticks_msec() - t_start) / 1000.0, p.glide_speed, frames_n])
	print("METRIC neue_kacheln %d kleinster_vorlauf_m %.0f entspricht_s %.1f groesste_bildzeit_ms %.1f" % [new_tiles.size(), min_lead if new_tiles.size() > 0 else -1.0, min_t if new_tiles.size() > 0 else -1.0, worst_ms])
	check("Flug 60 s bei 15 m/s (>= 850 m)", flown >= 850.0 and p.glide_speed >= 14.9, "%.0f m" % flown)
	check("in JEDEM Bild existiert der Boden unter dem Spieler und 30 m voraus (Kachel mit Mesh)", holes == 0, "%d Bilder mit Loch von %d" % [holes, frames_n])
	check("keine Nullhoehe / NaN unter dem Spieler", zero_h == 0, "%d Bilder" % zero_h)
	check("300 m voraus ist der Boden stets schon da", min_ahead300, "")
	check("neue Kacheln kommen mit Vorlauf (>= 3 s Flugzeit)", new_tiles.size() == 0 or min_t >= 3.0, "kleinster Vorlauf %.0f m = %.1f s" % [min_lead, min_t])
	quit(1 if fails > 0 else 0)
