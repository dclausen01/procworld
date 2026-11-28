extends SceneTree

## T193: Das Boot ist kein Gatekeeper mehr. ZWEI getrennte Clients (zwei Godot-Prozesse, je eigenes Bild und user://) an einem echten Hub, den Rolle A
## startet und neu startet (Startskript vom .sh). Abstimmung ueber Dateien in PW_SYNC. Kleine Welt, Seed 1337.
## A (Anna) segelt ALLEIN nach (1,0), B (Ben) bleibt in (0,0) stehen: beide sehen ihre eigene Insel (Seed des Segments), Ben bekommt die Meldung
## "Anna ist nach Osten gesegelt". Kreaturen-Pixelprobe je Client: Kamera (Sichtweite 30 m) auf die Stelle einer Kreatur des ANDEREN, nur die
## Kreaturen-Ebene vor Schwarz - 0 Pixel (eigene Kreaturen liegen dort >= 40 m weg). Hub-Neustart: Annas Modul in (1,0) und Bens Modul in (0,0) bleiben,
## jeder sieht nur seins. Anna segelt zurueck und findet Ben an seiner Stelle (Figur < 1 m von Bens Position).
const MARK := 1 << 19
var fails := 0
var w: Node
var role := ""
var sync_dir := ""
var start_sh := ""
var hub_pid := -1

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", role, ": ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func put(what: String, data: Variant = 1) -> void:
	var f := FileAccess.open(sync_dir.path_join("%s_%s" % [role, what]), FileAccess.WRITE)
	f.store_string(JSON.stringify(data))
	f.close()

func take(who_what: String, timeout_s := 240.0) -> Variant:
	var t0 := Time.get_ticks_msec()
	var p := sync_dir.path_join(who_what)
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(p):
			await process_frame
			return JSON.parse_string(FileAccess.get_file_as_string(p))
		await process_frame
	return null

func wait_until(cond: Callable, timeout_s := 15.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func start_hub() -> void:
	hub_pid = OS.create_process("bash", [start_sh])
	await create_timer(1.0).timeout

func stop_hub() -> void:
	OS.execute("kill", ["-TERM", str(hub_pid)])
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(hub_pid) and Time.get_ticks_msec() - t0 < 10000:
		await create_timer(0.1).timeout

func creature_positions() -> Array:
	return w.creatures.list.map(func(c): return [float(c["pos"].x), float(c["pos"].z)])

func mark_layer(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = MARK
	for c in n.get_children():
		mark_layer(c)

## Pixel der eigenen Kreaturen-Ebene in 30 m Sicht um die Stelle `at` (lokal) - eine Kreatur des anderen Segments duerfte hier nie stehen.
func creature_px_at(at: Vector2) -> int:
	mark_layer(w.creatures)
	var vp := SubViewport.new()   # eigene Bildflaeche ohne Spieloberflaeche (HUD), gleiche 3D-Welt
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.far = 30.0
	cam.cull_mask = MARK
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	cam.environment = env
	vp.add_child(cam)
	var gy: float = maxf(w.terrain.height_at(at.x, at.y), w.terrain.water_level)
	cam.global_position = Vector3(at.x + 6.0, gy + 3.0, at.y + 6.0)
	cam.look_at(Vector3(at.x, gy + 0.8, at.y))
	cam.make_current()
	await frames(4)
	var img := vp.get_texture().get_image()
	vp.queue_free()
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 0.06:
				n += 1
	return n

## Gegenprobe der Probe: eine EIGENE Kreatur an ihrer Stelle muss Pixel geben (sonst saehe die Probe nichts).
func own_px() -> int:
	var best := Vector2.INF
	var pp := Vector2(w.player.global_position.x, w.player.global_position.z)
	for c in w.creatures.list:   # die naechste lebende tagaktive (Steinlaeufer, Waechter; Nachtkreaturen sind tagsueber nicht gezeichnet)
		var q := Vector2(float(c["pos"].x), float(c["pos"].z))
		if Creatures.kind_of(c) in [&"runner", &"guard"] and not (str(c.get("state", "")) in ["dead", "hidden"]) and q.distance_to(pp) < best.distance_to(pp):
			best = q
	return await creature_px_at(best) if best != Vector2.INF else -1

## Kreatur des anderen, die >= 40 m von allen eigenen entfernt liegt (sonst zaehlte die eigene mit).
func far_target(other: Array) -> Vector2:
	var mine := creature_positions()
	for o in other:
		var q := Vector2(float(o[0]), float(o[1]))
		var ok := true
		for m in mine:
			if q.distance_to(Vector2(float(m[0]), float(m[1]))) < 40.0:
				ok = false
				break
		if ok:
			return q
	return Vector2.INF

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	role = ua[ua.find("--role") + 1]
	sync_dir = OS.get_environment("PW_SYNC")
	var args := PackedStringArray()
	var skip := {}
	for k in ["--role", "--start-hub"]:
		var i := ua.find(k)
		if i >= 0:
			skip[i] = true
			skip[i + 1] = true
	for i in ua.size():
		if not skip.has(i):
			args.append(ua[i])
	if role == "A":
		start_sh = ua[ua.find("--start-hub") + 1]
		await start_hub()
		put("hub")
	else:
		await take("A_hub")
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = args + PackedStringArray(["--join-name", "Anna" if role == "A" else "Ben", "--join-pid", "aaaa1111" if role == "A" else "bbbb2222"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	var on: bool = await wait_until(func(): return w.hub != null and w.hub.online and w.builder.net_active, 30.0)
	check("mit dem Hub verbunden", on, "")
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x + (0.0 if role == "A" else 12.0), sp.y)
	w.inventory.base_cap = 200
	w.inventory.items = {&"wood": 40}
	put("ready")
	await take("A_ready" if role == "B" else "B_ready")
	await create_timer(1.5).timeout
	if role == "A":
		await role_a()
	else:
		await role_b()
	print("ZUSAMMENFASSUNG ", role, " ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func role_a() -> void:
	var sg: Segments = w.segments
	# allein uebersetzen (Ben steht ~2 km entfernt an Land)
	w.player.position = Vector3(sg.spacing * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	var crossed: bool = await wait_until(func(): return sg.cur == Vector2i(1, 0), 240.0)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await wait_until(func(): return w.creatures.hub_mode, 30.0)
	var own_island: bool = w.terrain.config.world_seed == Segments.segment_seed(1337, 1, 0)
	print("METRIC A: Segment %s, Seed %d (Soll %d), abgelehnt %s" % [sg.cur_key(), w.terrain.config.world_seed, Segments.segment_seed(1337, 1, 0), str(w.seg_denied_log)])
	check("Anna segelt ALLEIN nach (1,0) (Ben bleibt an Land, keine Ablehnung), sieht ihre Insel", crossed and own_island and w.seg_denied_log.is_empty(), sg.cur_key())
	put("crossed", creature_positions())
	# Kreaturen-Probe: Bens Kreaturen an ihren Stellen in Annas Welt?
	var bpos: Variant = await take("B_creatures")
	var tgt := far_target(bpos as Array)
	var px := await creature_px_at(tgt)
	print("METRIC A: Pixelprobe an Bens Kreatur %s (eigene >= 40 m weg): %d Pixel" % [str(tgt.snapped(Vector2.ONE)), px])
	var own := await own_px()
	print("METRIC A: Gegenprobe eigene Kreatur: %d Pixel" % own)
	check("Bens Kreaturen sind fuer Anna nicht sichtbar (0 Pixel; eigene Kreatur gibt Pixel)", tgt != Vector2.INF and px == 0 and own > 0, "%d px (eigene %d)" % [px, own])
	# Modul in (1,0)
	var mp := Vector3(sp.x + 4.0, w.terrain.height_at(sp.x + 4.0, sp.y), sp.y)
	w.builder.place(&"floor", mp, 0)
	var built: bool = await wait_until(func(): return w.builder.pieces.size() == 1, 15.0)
	put("built")
	await take("B_built")
	await create_timer(2.0).timeout
	# Hub-Neustart
	await stop_hub()
	await wait_until(func(): return not w.hub.online, 20.0)
	put("hub_down")
	await start_hub()
	var back: bool = await wait_until(func(): return w.hub.online and w.creatures.hub_mode and w.builder.pieces.size() == 1, 60.0)
	await create_timer(2.0).timeout
	print("METRIC A nach Hub-Neustart: Segment %s, Module %d, online %s" % [sg.cur_key(), w.builder.pieces.size(), str(w.hub.online)])
	check("Hub-Neustart: Annas Stand in (1,0) bleibt (ihr Modul, nicht Bens)", built and back and sg.cur == Vector2i(1, 0) and w.builder.pieces.size() == 1, "")
	put("restarted")
	await take("B_restarted")
	# zuruecksegeln
	w.player.position = Vector3(-sg.spacing * 0.5 - 450.0, w.terrain.water_level - 0.6, 0.0)
	var home: bool = await wait_until(func(): return sg.cur == Vector2i.ZERO, 240.0)
	var hsp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(hsp.x - 6.0, hsp.y)
	var bp: Variant = await take("B_pos")
	var b_at := Vector3(float(bp[0]), float(bp[1]), float(bp[2]))
	var bid: int = w.remote.id_by_name("Ben")
	var seen: bool = await wait_until(func(): return w.remote.figures.has(bid) and (w.remote.figures[bid]["node"] as Node3D).visible and (w.remote.figures[bid]["node"] as Node3D).global_position.distance_to(b_at) < 1.0, 30.0)
	var fd := (w.remote.figures[bid]["node"] as Node3D).global_position.distance_to(b_at) if w.remote.figures.has(bid) else -1.0
	print("METRIC A zurueck in %s: Ben-Figur sichtbar %s, Abstand zu Bens Stelle %.2f m" % [sg.cur_key(), str(seen), fd])
	check("Anna segelt zurueck und findet Ben an seiner Stelle", home and seen, "%.2f m" % fd)
	put("done")
	await stop_hub()

func role_b() -> void:
	var sg: Segments = w.segments
	var p0: Vector3 = w.player.global_position
	var apos: Variant = await take("A_crossed")
	var note: bool = await wait_until(func(): return w.seg_left_log.size() > 0, 20.0)
	print("METRIC B: Segment %s, Meldungen %s, Position unveraendert %.2f m" % [sg.cur_key(), str(w.seg_left_log), w.player.global_position.distance_to(p0)])
	check("Ben bleibt in (0,0) an seiner Stelle und sieht seine Insel", sg.cur == Vector2i.ZERO and w.terrain.config.world_seed == 1337 and w.player.global_position.distance_to(p0) < 0.01, "")
	check("Ben bekommt die Meldung 'Anna ist nach Osten gesegelt'", note and w.seg_left_log[0] == "Anna ist nach Osten gesegelt", str(w.seg_left_log))
	put("creatures", creature_positions())
	var tgt := far_target(apos as Array)
	var px := await creature_px_at(tgt)
	print("METRIC B: Pixelprobe an Annas Kreatur %s (eigene >= 40 m weg): %d Pixel" % [str(tgt.snapped(Vector2.ONE)), px])
	var own := await own_px()
	print("METRIC B: Gegenprobe eigene Kreatur: %d Pixel" % own)
	check("Annas Kreaturen sind fuer Ben nicht sichtbar (0 Pixel; eigene Kreatur gibt Pixel)", tgt != Vector2.INF and px == 0 and own > 0, "%d px (eigene %d)" % [px, own])
	var aid: int = w.remote.id_by_name("Anna")
	check("Anna ist fuer Ben nicht mehr zu sehen (anderes Segment)", not w.remote.figures.has(aid) or not (w.remote.figures[aid]["node"] as Node3D).visible, "")
	await take("A_built")
	var sp: Vector2 = w.terrain.find_spawn()
	var mp := Vector3(sp.x - 8.0, w.terrain.height_at(sp.x - 8.0, sp.y), sp.y)
	w.builder.place(&"floor", mp, 0)
	var built: bool = await wait_until(func(): return w.builder.pieces.size() == 1, 15.0)
	put("built")
	await take("A_hub_down")
	var back: bool = await wait_until(func(): return w.hub.online and w.creatures.hub_mode, 90.0)
	await create_timer(3.0).timeout
	print("METRIC B nach Hub-Neustart: Segment %s, Module %d" % [sg.cur_key(), w.builder.pieces.size()])
	check("Hub-Neustart: Bens Stand in (0,0) bleibt (sein Modul, nicht Annas)", built and back and sg.cur == Vector2i.ZERO and w.builder.pieces.size() == 1, "")
	put("restarted")
	var gp: Vector3 = w.player.global_position
	put("pos", [gp.x, gp.y, gp.z])
	await take("A_done", 400.0)
