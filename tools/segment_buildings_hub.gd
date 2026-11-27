extends SceneTree

## T196, Koop-Teil (Dennis spielt mit Hub): ein Client gegen einen eigenen Hub (Startskript vom .sh). Haus in (0, 0) ueber den Hub bauen, nach (1, 0)
## uebersetzen: 0 Module, 0 Modulknoten. Dann Hub-Neustart (Wiederverbinden, welcome) IN (1, 0): weiterhin 0 Heimat-Module - vor T188a setzte der
## Client hier den Heimat-Stand des Hubs ins fremde Segment (Dennis' Haus im Wasser). Zurueck in (0, 0): das Haus ist wieder da. Zweiter Besuch: 0.
var fails := 0
var start_sh := ""
var hub_pid := -1
var w: Node
var states := 0   ## Segmentstaende vom Hub (welcome, seg_state), aus den Nachrichten gezaehlt (laeuft auch gegen aeltere Clients)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func wait_until(cond: Callable, timeout_s := 8.0) -> bool:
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

func module_nodes() -> int:
	var n := 0
	for c in w.builder.get_children():
		if c != w.builder._ghost and c != w.builder._old_ghost and not c.is_queued_for_deletion():
			n += 1
	return n

func blocked(p: Vector3) -> bool:
	var q: Vector2 = w.builder.push_out(Vector2(p.x, p.z), p.y + 0.1, 0.35, 1.5, 0.4)
	return q.distance_to(Vector2(p.x, p.z)) > 0.05

func state() -> String:
	return "Segment %s, Module %d, Modulknoten %d, Segmentstaende %d" % [w.segments.cur_key(), w.builder.pieces.size(), module_nodes(), states]

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	var k := ua.find("--start-hub")
	start_sh = ua[k + 1]
	var args := PackedStringArray()
	for i in ua.size():
		if i != k and i != k + 1:
			args.append(ua[i])
	await start_hub()
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = args
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	await wait_until(func(): return w.hub != null, 15.0)
	w.hub.message.connect(func(d): if str(d.get("t", "")) == "seg_state": states += 1)
	w.hub.welcomed.connect(func(_d, _again): states += 1)
	var on: bool = await wait_until(func(): return w.hub.online and w.builder.net_active, 15.0)
	check("mit dem Hub verbunden, Stand der Heimat da", on, state())
	if not on:
		await stop_hub()
		quit(1)
		return
	# ---------------- (0, 0): Haus ueber den Hub
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	w.inventory.base_cap = 200
	w.inventory.items = {&"wood": 80, &"stone": 40, &"fiber": 20}
	var hp := Vector3(snappedf(sp.x + 6.0, 2.0), 0.0, snappedf(sp.y, 2.0))
	hp.y = w.terrain.height_at(hp.x, hp.z)
	w.builder.place(&"floor", hp, 0)
	await wait_until(func(): return w.builder.pieces.size() == 1, 10.0)
	var fy: float = (w.builder.pieces[0]["pos"] as Vector3).y if w.builder.pieces.size() > 0 else hp.y
	w.builder.place(&"wall", Vector3(hp.x, fy, hp.z - 2.0), 0)
	w.builder.place(&"wall", Vector3(hp.x - 2.0, fy, hp.z), 1)
	var built: bool = await wait_until(func(): return w.builder.pieces.size() == 3, 10.0)
	var wall_p := Vector3(hp.x, fy, hp.z - 2.0)
	for p in w.builder.pieces:
		if p["id"] == &"wall":
			wall_p = p["pos"]
			break
	var n_home: int = w.builder.pieces.size()
	print("METRIC (0,0) ueber den Hub gebaut: %s, Wand bei %s blockiert %s" % [state(), str(wall_p.snapped(Vector3.ONE * 0.1)), str(blocked(wall_p))])
	check("Ausgangslage: Haus (Boden, zwei Waende) in (0, 0) vom Hub bestaetigt", built and blocked(wall_p), state())
	# ---------------- nach (1, 0) uebersetzen (der Hub laesst zu)
	var st0: int = states
	w.player.position = Vector3(w.segments.spacing * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	var crossed: bool = await wait_until(func(): return w.segments.cur == Vector2i(1, 0) and states > st0, 180.0)
	var sb: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sb.x, sb.y)
	await create_timer(1.0).timeout
	print("METRIC (1,0) nach dem Uebersetzen: %s, Kollision an der Wandstelle %s" % [state(), str(blocked(wall_p))])
	check("(1, 0) nach dem Uebersetzen: 0 Module, 0 Modulknoten, 0 Kollision", crossed and w.builder.pieces.is_empty() and module_nodes() == 0 and not blocked(wall_p), state())
	# ---------------- Hub-Neustart in (1, 0): welcome beim Wiederverbinden
	await stop_hub()
	var off: bool = await wait_until(func(): return not w.hub.online, 15.0)
	var st1: int = states
	await start_hub()
	var back_on: bool = await wait_until(func(): return w.hub.online and states > st1, 40.0)
	await create_timer(1.0).timeout
	print("METRIC (1,0) nach Hub-Neustart (welcome): getrennt %s, wieder da %s, %s, Kollision %s" % [str(off), str(back_on), state(), str(blocked(wall_p))])
	check("(1, 0) nach Wiederverbinden: weiterhin 0 Heimat-Module (welcome setzt nicht den Heimat-Stand ein)", back_on and w.segments.cur == Vector2i(1, 0) and w.builder.pieces.is_empty() and module_nodes() == 0 and not blocked(wall_p), state())
	# ---------------- zurueck nach (0, 0)
	var st2: int = states
	w.segments.force_switch(Vector2i.ZERO)
	w.player.place_at(sp.x, sp.y)
	var home: bool = await wait_until(func(): return w.segments.cur == Vector2i.ZERO and states > st2, 60.0)
	await create_timer(1.0).timeout
	print("METRIC (0,0) zurueck: %s, Kollision %s" % [state(), str(blocked(wall_p))])
	check("Zurueck in (0, 0): das Haus ist wieder da (Module, Knoten, Kollision)", home and w.builder.pieces.size() == n_home and module_nodes() == n_home and blocked(wall_p), state())
	# ---------------- zweiter Besuch in (1, 0)
	var st3: int = states
	w.segments.force_switch(Vector2i(1, 0))
	w.player.place_at(sb.x, sb.y)
	var again: bool = await wait_until(func(): return w.segments.cur == Vector2i(1, 0) and states > st3, 60.0)
	await create_timer(1.0).timeout
	print("METRIC (1,0) zweiter Besuch: %s" % state())
	check("Zweiter Besuch in (1, 0): weiterhin 0 Fremdmodule", again and w.builder.pieces.is_empty() and module_nodes() == 0 and not blocked(wall_p), state())
	await stop_hub()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
