extends SceneTree

## T203: auf dem Stuhl sitzen (kleine Welt, Seed 1337). Zwei Clients Anna und Ben in einem Prozess an einem eigenen Hub (Startskript vom .sh);
## Anna baut Werkbank, Tisch und Stuhl (Stuhl blickt zum Tisch) und setzt sich.
## - E-Angebot "Hinsetzen"; Kamera 1,15 m (+-0,02, vorher 1,70); Drift 0,000 m in 3 s (auch mit A/D/S gedrueckt); Drehgrenze 60 Grad (+-3).
## - Im Sitzen: Bauen gesperrt (Meldung), nur "Aufstehen" angeboten (kein Ernten); Eintopf heilt 4 Viertel in 20 s.
## - Ben sieht die sitzende Figur: Pixelprobe nur der Figur (Ebene 20, eigener Viewport): Oberkante sitzend tiefer als stehend.
## - Aufstehen mit E, Leertaste, W: jedes Mal neben dem Stuhl (<= 0,6 m), nicht im Tisch (keine Kollision am Aufstehpunkt).
## - Stuhl entfernt -> Anna steht. Render 151_sitzen (Bens Blick).
const MARK := 1 << 19
var fails := 0
var base_args: PackedStringArray
var start_sh := ""
var hub_pid := -1

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func wait_until(cond: Callable, timeout_s := 10.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func new_world(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return w
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._autosave_t = -1e12
	return w

func flat_site(w: Node, from: Vector2) -> Vector2:
	var r := 0.0
	while r <= 400.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var h: float = w.terrain.height_at(p.x, p.y)
			var ok: bool = h > w.terrain.water_level + 1.5
			for gx in [-4.0, 0.0, 4.0]:
				for gz in [-4.0, 0.0, 4.0]:
					if absf(w.terrain.height_at(p.x + gx, p.y + gz) - h) > 0.4:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 1.0), snappedf(p.y, 1.0))
		r += 6.0
	return from

func mark(n: Node) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = MARK
	for c in n.get_children():
		mark(c)

## Oberste Bildzeile der markierten Figur (Pixel von oben, -1 = keine) in Bens eigenem Viewport.
func figure_top(vp: SubViewport) -> int:
	await frames(4)
	var img := vp.get_texture().get_image()
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 0.06:
				return y
	return -1

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	var k := ua.find("--start-hub")
	start_sh = ua[k + 1]
	base_args = PackedStringArray()
	for i in ua.size():
		if i != k and i != k + 1:
			base_args.append(ua[i])
	hub_pid = OS.create_process("bash", [start_sh])
	await create_timer(1.0).timeout
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	var on: bool = await wait_until(func(): return a.hub.online and b.hub.online and a.builder.net_active, 20.0)
	check("zwei Clients am Hub", on, "")
	# ---------------- Werkbank, Tisch, Stuhl (Stuhl blickt nach +z zum Tisch)
	var sp: Vector2 = a.terrain.find_spawn()
	var c := flat_site(a, sp)
	var gy: float = a.terrain.height_at(c.x, c.y)
	a.player.place_at(c.x + 2.0, c.y - 2.0)
	b.player.place_at(c.x + 5.0, c.y + 4.0)
	a.inventory.base_cap = 200
	a.inventory.items = {&"wood": 60, &"stone": 20, &"fiber": 10, &"stew": 1}
	a.builder.place(&"workbench", Vector3(c.x + 3.0, a.terrain.height_at(c.x + 3.0, c.y - 3.0), c.y - 3.0), 0)
	await wait_until(func(): return a.builder.pieces.size() == 1, 10.0)
	a.builder.place(&"table", Vector3(c.x, gy, c.y + 1.0), 0)
	await wait_until(func(): return a.builder.pieces.size() == 2, 10.0)
	a.builder.place(&"chair", Vector3(c.x, gy, c.y), 0)
	var built: bool = await wait_until(func(): return a.builder.pieces.size() == 3 and b.builder.pieces.size() == 3, 10.0)
	var chair := {}
	for p in a.builder.pieces:
		if p["id"] == &"chair":
			chair = p
	check("Werkbank, Tisch, Stuhl gebaut (beide Clients sehen sie)", built and not chair.is_empty(), a.builder.message)
	var cpos: Vector3 = chair.get("pos", Vector3.ZERO)
	# ---------------- Bens Probe: nur Annas Figur
	var aid: int = b.remote.id_by_name("Anna")
	await wait_until(func(): return b.remote.figures.has(aid) and b.remote.figures[aid]["seen"], 10.0)
	var fig: Node3D = b.remote.figures[aid]["node"] if b.remote.figures.has(aid) else null
	if fig != null:
		mark(fig)
		(fig.get_node("Nametag") as Label3D).visible = false
	var vp := SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.cull_mask = MARK
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	cam.environment = env
	vp.add_child(cam)
	cam.global_position = cpos + Vector3(4.0, 1.0, -0.5)
	cam.look_at(cpos + Vector3(0, 0.9, 0), Vector3.UP)
	cam.make_current()
	# stehend am Stuhl (Probe)
	a.player.place_at(cpos.x + 0.6, cpos.z - 0.6)
	await wait_until(func(): return fig != null and fig.position.distance_to(a.player.position) < 0.05, 10.0)
	var top_stand := await figure_top(vp)
	# ---------------- Hinsetzen
	var eye0: float = a.player.camera.position.y
	var offs: Array = a.seat.offers()
	var txt: String = offs[0]["text"] if not offs.is_empty() else ""
	if not offs.is_empty():
		offs[0]["act"].call()
	a.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var eye1: float = a.player.camera.position.y
	print("METRIC Hinsetzen: Angebot '%s', sitzt auf %d, Kamera %.3f m (vorher %.3f)" % [txt, a.player.sitting_on, eye1, eye0])
	check("E am Stuhl: 'Hinsetzen', Kamera 1,15 m (+-0,02; vorher 1,70)", txt == "Hinsetzen" and a.player.sitting_on == int(chair.get("uid", -9)) and absf(eye1 - 1.15) <= 0.02 and absf(eye0 - 1.70) <= 0.02, "%.3f" % eye1)
	var p0: Vector3 = a.player.position
	for i in 180:
		a.player.step(1.0 / 60.0, Vector2(1.0, -1.0), false, true)   # D + S + Shift: bewegt nicht, steht nicht auf
	var drift: float = a.player.position.distance_to(p0)
	a.player.yaw = a.player.sit_yaw + 2.0
	a.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var turn_r: float = rad_to_deg(absf(wrapf(a.player.yaw - a.player.sit_yaw, -PI, PI)))
	a.player.yaw = a.player.sit_yaw - 2.0
	a.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var turn_l: float = rad_to_deg(absf(wrapf(a.player.yaw - a.player.sit_yaw, -PI, PI)))
	a.player.yaw = a.player.sit_yaw
	print("METRIC Sitzen: Drift %.4f m in 3 s, Drehung bis %.1f / %.1f Grad, noch sitzend %s" % [drift, turn_r, turn_l, str(a.player.sitting_on >= 0)])
	check("Position fest: Drift 0,000 m in 3 s", drift < 0.0005 and a.player.sitting_on >= 0, "%.4f m" % drift)
	check("Drehgrenze 60 Grad (+-3) nach beiden Seiten", absf(turn_r - 60.0) <= 3.0 and absf(turn_l - 60.0) <= 3.0, "%.1f / %.1f" % [turn_r, turn_l])
	# ---------------- gesperrt / erlaubt
	a.builder.toggle_build()
	var build_msg: String = a.builder.message
	var cands: Array = a.interact.candidates()
	print("METRIC gesperrt: Baumodus %s ('%s'), Angebote %s" % [str(a.builder.active), build_msg, str(cands.map(func(o): return o["text"]))])
	check("Bauen gesperrt mit Meldung, nur 'Aufstehen' angeboten (kein Ernten)", not a.builder.active and build_msg == "Im Sitzen wird nicht gebaut" and cands.size() == 1 and cands[0]["text"] == "Aufstehen", build_msg)
	a.vitals.quarters = a.vitals.max_quarters() - 4
	var q0: int = a.vitals.quarters
	var r_eat: String = a.water_skin.eat_stew()
	for i in 200:
		a.vitals.advance(0.1)
	var gained: int = a.vitals.quarters - q0
	print("METRIC Eintopf im Sitzen: '%s', Viertel %d -> %d (+%d) in 20 s, sitzt noch %s" % [r_eat, q0, a.vitals.quarters, gained, str(a.player.sitting_on >= 0)])
	check("Eintopf im Sitzen: 4 Viertel in 20 s", gained == 4 and a.player.sitting_on >= 0, "+%d" % gained)
	# ---------------- Ben sieht die sitzende Figur
	var seen_sit: bool = await wait_until(func(): return b.remote.figures[aid]["state"] == "sit" and fig.position.distance_to(a.player.position) < 0.05, 10.0)
	await create_timer(0.5).timeout
	var top_sit := await figure_top(vp)
	print("METRIC Ben sieht Anna: Zustand %s, Oberkante stehend Zeile %d, sitzend Zeile %d (tiefer = groessere Zahl)" % [b.remote.figures[aid]["state"], top_stand, top_sit])
	check("Zweiter Client sieht die sitzende Pose (Figur tiefer als stehend)", seen_sit and top_stand >= 0 and top_sit > top_stand + 20, "%d -> %d" % [top_stand, top_sit])
	# Render 151: Bens Blick
	var rc := Camera3D.new()
	b.add_child(rc)
	rc.global_position = cpos + Vector3(3.0, 1.8, -2.5)
	rc.look_at(cpos + Vector3(0, 0.8, 0.4), Vector3.UP)
	rc.make_current()
	a._hud_layer.visible = false
	b._hud_layer.visible = false
	a.player.camera.current = false
	await frames(5)
	root.get_viewport().get_texture().get_image().save_png("res://renders/151_sitzen.png")
	rc.current = false
	# ---------------- Aufstehen: E, Leertaste, W
	var table := {}
	for p in a.builder.pieces:
		if p["id"] == &"table":
			table = p
	var res := []
	for how in ["E", "Leertaste", "W"]:
		if a.player.sitting_on < 0:
			a.seat.sit(int(chair["uid"]))
		match how:
			"E":
				var o: Array = a.interact.candidates()
				if not o.is_empty():
					o[0]["act"].call()
			"Leertaste":
				a.player.step(1.0 / 60.0, Vector2.ZERO, true, false)
				a.seat._process(0.0)
			"W":
				a.player.step(1.0 / 60.0, Vector2(0, 1), false, false)
				a.seat._process(0.0)
		var pp: Vector3 = a.player.position
		var dist := Vector2(pp.x - cpos.x, pp.z - cpos.z).length()
		var push: Vector2 = a.builder.push_out(Vector2(pp.x, pp.z), pp.y, PlayerController.BODY_RADIUS * 0.6, 1.5, 0.6)
		var free := push.distance_to(Vector2(pp.x, pp.z)) < 0.01
		res.append([how, a.player.sitting_on < 0, snappedf(dist, 0.01), free])
	print("METRIC Aufstehen [Art, steht, Abstand zum Stuhl, frei]: %s (Tisch bei %s)" % [str(res), str(table.get("pos", "-"))])
	check("Aufstehen mit E, Leertaste und W: jedes Mal neben dem Stuhl (<= 0,6 m), nicht im Tisch", res.all(func(r): return r[1] and r[2] <= 0.6 + 0.001 and r[3]), str(res))
	# ---------------- Stuhl entfernt -> steht auf
	a.seat.sit(int(chair["uid"]))
	var sat: bool = a.player.sitting_on >= 0
	if a.builder.net_active:
		a.builder.net_remove.call(int(chair["uid"]))   # ueber den Hub (wie Rechtsklick im Koop)
	else:
		a.builder.remove(int(chair["uid"]))
	var stood: bool = await wait_until(func(): return a.player.sitting_on < 0, 10.0)
	print("METRIC Stuhl entfernt: sass %s, steht danach %s bei %s" % [str(sat), str(stood), str(a.player.position.snapped(Vector3.ONE * 0.01))])
	check("Stuhl entfernt -> steht auf", sat and stood, "")
	OS.execute("kill", ["-TERM", str(hub_pid)])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
