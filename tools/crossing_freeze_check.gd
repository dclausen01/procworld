extends SceneTree
## T557: Einfrieren beim Inselwechsel. Echte Fahrt mit dem Segelboot (Taste W, Physik der Welt) von der Heimat ueber die Segmentgrenze nach Osten und
## weiter, bis das Spiel die alte Insel wieder vorgebaut hat; jedes gezeichnete Bild wird gemessen. Kein force_switch, kein Setzen des Spielers unterwegs.
## Ein Waechter-Thread meldet ein Standbild (kein neues Bild seit STILL_S) und beendet das Programm, denn der Hauptthread kommt dann nie zurueck.
const UID := 9557
const STILL_S := 25.0
var fails := 0
var w: Node
var last_frame := 0
var pre_draw := 0
var frames: Array = []   ## [ms, Abschnitt, Boot-x, davon Zeichnen ms]
var part := "Start"
var over := false

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func watchdog() -> void:
	while not over:
		OS.delay_msec(500)
		if last_frame > 0 and Time.get_ticks_usec() - last_frame > STILL_S * 1e6:
			print("CHECK Bild laeuft weiter FAIL Standbild: seit %.0f s kein Bild (%s, nach %d Bildern)" % [STILL_S, part, frames.size()])
			OS.kill(OS.get_process_id())

func tick() -> void:
	await RenderingServer.frame_post_draw
	var now := Time.get_ticks_usec()
	if last_frame > 0:
		frames.append([(now - last_frame) / 1000.0, part, w.player.position.x, (now - pre_draw) / 1000.0])
	last_frame = now
	await process_frame

func med(a: Array) -> float:
	var b := a.duplicate()
	b.sort()
	return b[b.size() / 2] if not b.is_empty() else 0.0

## Der ewige Stillstand ohne Gluecksfaktor (kopflos): Godots Pipeline-Uebersetzungen sind nachrangige Pool-Auftraege, auf die der Hauptthread unter einer
## Sperre wartet. Solange der Vorbau laeuft, muss so ein Auftrag deshalb sofort drankommen. Alter Stand: erst nach dem Vorbau.
func platz() -> void:
	var sg: Segments = w.segments
	while w.remote_finds_task >= 0 and w.pois.remote.is_empty() and Time.get_ticks_msec() < 60000:
		await process_frame
	sg.enabled = false
	sg._start_prebuild(Vector2i(1, 0))
	for i in 5:
		await process_frame
	var worst := 0.0
	var n := 0
	while not sg._pre_ready():
		var t := Time.get_ticks_usec()
		var id := WorkerThreadPool.add_task(func() -> void: pass, false, "wie eine Uebersetzung")
		while not WorkerThreadPool.is_task_completed(id):
			OS.delay_msec(1)
		WorkerThreadPool.wait_for_task_completion(id)
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		n += 1
		await process_frame
	check("nachrangiger Auftrag kommt waehrend des Vorbaus dran (<= 1 s; der Vorbau dauert %d ms)" % sg.prep_ms, n >= 5 and worst <= 1000.0, "laengstes Warten %.0f ms bei %d Versuchen" % [worst, n])
	# Grenzfall: Spielende, waehrend ein Vorbau noch in der Schlange steht (sein Auftrag wird gestrichen, Teile gibt es keine)
	if ResourceLoader.exists("res://scripts/bg_jobs.gd"):
		var jobs = load("res://scripts/bg_jobs.gd")
		sg._drop_prebuild()
		var block := []
		for i in jobs.limit():
			block.append(jobs.add(func() -> void: OS.delay_msec(1500)))
		sg._start_prebuild(Vector2i(1, 0))
		var queued: bool = not sg.pre.is_empty() and jobs._queue.has(int(sg.pre["task"]))
		var id: int = sg.pre["task"]
		w.free()
		check("Spielende mit wartendem Vorbau: Auftrag gestrichen, aufgeraeumt", queued and not jobs._jobs.has(id) and Creatures._body_sh == null, "")
		for b in block:
			jobs.finish(b)

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	var world := OS.get_environment("SEG_WORLD") if OS.get_environment("SEG_WORLD") != "" else "klein"
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", world])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	if "platz" in OS.get_cmdline_user_args():
		await platz()
		quit(1 if fails > 0 else 0)
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	var sg: Segments = w.segments
	var lim: float = sg.spacing * 0.5 + Segments.HYST_M
	# Fahrlinie: offenes Wasser von 200 m vor der Grenze bis 300 m dahinter
	var x0 := lim - 60.0
	var z := 0.0
	for k in 60:
		z = (k / 2) * 80.0 * (1 if k % 2 == 0 else -1)
		var open := true
		for q in 30:
			open = open and w.terrain.height_at(x0 - 40.0 + q * 10.0, z) < w.terrain.water_level - 1.0
		if open:
			break
	var y: float = w.terrain.water_level
	var yaw := -PI * 0.5
	w.boats.sails[UID] = true   # vor add(): sonst entsteht das Segel erst beim Wechsel
	w.boats.add(UID, Vector3(x0, y, z), yaw)
	w.player.position = Vector3(x0, y, z)
	w.player.yaw = yaw
	w.player.rotation.y = yaw
	check("Boot bestiegen (%s: Abstand der Inseln %.0f m, Wechsel bei x = %.0f, Start %.0f, Linie z = %.0f)" % [world, sg.spacing, lim, x0, z], w.player.board_boat(UID))
	RenderingServer.frame_pre_draw.connect(func() -> void: pre_draw = Time.get_ticks_usec())
	var th := Thread.new()
	th.start(watchdog)
	part = "einschwingen"
	key(KEY_W, true)
	for i in 12:
		await tick()
	var t0 := Time.get_ticks_msec()
	part = "Anfahrt"
	var saw := false
	while sg.switches == 0 and Time.get_ticks_msec() - t0 < 200000:
		saw = saw or (not sg.pre.is_empty() and not sg.pre.has("done"))
		await tick()
	check("mit dem Boot ueber die Grenze nach (1, 0)", sg.cur == Vector2i(1, 0), "%s nach %.0f s, x = %.0f" % [sg.key_of(sg.cur), (Time.get_ticks_msec() - t0) / 1000.0, w.player.position.x])
	part = "nach dem Wechsel"
	var x1: float = w.player.position.x
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 15000:
		await tick()
	key(KEY_W, false)
	over = true
	th.wait_to_finish()
	check("Boot faehrt nach dem Wechsel weiter (Steuerung reagiert)", w.player.position.x - x1 > 10.0, "%.0f m" % (w.player.position.x - x1))
	check("der Vorbau lief waehrend der gemessenen Fahrt", saw)
	check("Land der neuen Insel da", w.terrain.is_visible_in_tree() and w.terrain.config.world_seed == sg.cur_seed() and sg._diag_terrain_drawn(w.terrain))
	var all: Array = frames.filter(func(f): return f[1] != "einschwingen")
	for a in ["Anfahrt", "nach dem Wechsel"]:
		var ms: Array = all.filter(func(f): return f[1] == a).map(func(f): return f[0])
		print("METRIC %s: %d Bilder, Median %.0f ms, laengstes %.0f ms" % [a, ms.size(), med(ms), ms.max() if not ms.is_empty() else 0.0])
	var m := med(all.map(func(f): return f[0]))
	all.sort_custom(func(a, b): return a[0] > b[0])
	print("METRIC laengste Bilder: ", ", ".join(all.slice(0, 8).map(func(f): return "%.0f ms (%s, x %.0f, davon Zeichnen %.0f)" % f)))
	print("METRIC Wechsel im Hauptthread %.0f ms: %s" % [sg.last_switch_us / 1000.0, str(w.seg_prof)])
	check("Bild laeuft weiter (kein Standbild)", true, "%d Bilder" % all.size())
	check("laengstes Einzelbild <= 2x normale Bildzeit", all[0][0] <= 2.0 * m, "%.0f ms bei Median %.0f ms = %.2fx" % [all[0][0], m, all[0][0] / m])
	check("kein Bild ueber 1 s", all[0][0] <= 1000.0, "%.0f ms" % all[0][0])
	quit(1 if fails > 0 else 0)
