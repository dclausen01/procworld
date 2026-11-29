extends SceneTree

## T213: Modul-Identitaet (Segment, uid). Ein Client (kleine Welt, Seed 1337) gegen einen eigenen Hub, den dieser Pruefstand selbst anhaelt und neu startet
## (Startskript vom .sh). Alle Wechsel ueber den echten Weg (Spieler auf See jenseits der Wechselgrenze; online entscheidet der Hub, offline wechselt der
## Client allein), Bauen und Abreissen ueber Builder.place / Builder.remove wie der Klick.
## (A) online: 2 Boeden in (0,0) (uids 0, 1), 4 Boeden in (1,0) (uids 0..3) -> uid je Segment.
## (B) Offline bauen waehrend des Wechsels + gemischtes Journal: Hub weg; 3 Boeden in (0,0) offline; offline nach (1,0); dort (1,0, uid 2) abreissen
##     (uid 2 ist zugleich die lokale uid des ersten Offline-Bodens aus (0,0)); Hub zurueck, Wiederverbinden IN (1,0) -> Journal geht an den Hub.
##     In (1,0): 0 Module an den drei Stellen (Zaehlung + Pixelprobe), (1,0, uid 2) weg. Zurueck in (0,0): die drei Boeden je genau einmal da (Pixelprobe).
## (C) Offline reissen waehrend des Wechsels: in (1,0) Hub weg, (1,0, uid 3) abreissen, offline nach (0,0), Wiederverbinden IN (0,0). (0,0) unveraendert
##     (dort gibt es auch eine uid 3), in (1,0) ist uid 3 weg.
## (D) save.json des Hubs: je Segment die erwartete Menge, uid 0 und 1 in beiden Segmenten; seg_modules.py --check meldet 0 falsch einsortierte.
const MARK := 1 << 19
var fails := 0
var w: Node
var start_sh := ""
var data_dir := ""
var srv := ""
var hub_pid := -1
var vp: SubViewport
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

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

func stop_hub() -> bool:
	OS.execute("kill", ["-TERM", str(hub_pid)])
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(hub_pid) and Time.get_ticks_msec() - t0 < 10000:
		await create_timer(0.1).timeout
	return await wait_until(func(): return not w.hub.online and not w.builder.net_active, 15.0)

func reconnect() -> bool:
	await start_hub()
	var ok: bool = await wait_until(func(): return w.hub.online and w.builder.net_active, 40.0)
	ok = ok and await wait_until(func(): return w.builder.journal.is_empty(), 30.0)   # Journal nachgespielt (alle Antworten da)
	await create_timer(1.5).timeout
	return ok

func flat_site(from: Vector2) -> Vector2:
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var ok := true
			for gx in [-4.0, 0.0, 4.0, 8.0, 12.0]:
				for gz in [-4.0, 0.0, 4.0]:
					var h: float = w.terrain.height_at(p.x + gx, p.y + gz)
					if h < w.terrain.water_level + 1.5 or absf(h - w.terrain.height_at(p.x, p.y)) > 0.6:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
		r += 6.0
	return from

## Ueber den echten Weg wechseln: auf See jenseits der Wechselgrenze (online entscheidet der Hub, offline der Client allein), danach an Land.
func go(ij: Vector2i) -> bool:
	var sg: Segments = w.segments
	var dir := ij - sg.cur
	w.player.riding = -1
	w.player.position = Vector3(float(dir.x) * (sg.spacing * 0.5 + 450.0), w.terrain.water_level - 0.6, float(dir.y) * (sg.spacing * 0.5 + 450.0))
	w.player.velocity = Vector3.ZERO
	var ok: bool = await wait_until(func(): return sg.cur == ij, 240.0)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	if w.hub.online:
		ok = ok and await wait_until(func(): return w.creatures.hub_mode, 30.0)   # Stand des Segments vom Hub da
	await create_timer(1.5).timeout
	return ok

func place_floor(at: Vector2) -> void:
	w.player.place_at(at.x + 3.0, at.y + 3.0)
	var n0: int = w.builder.pieces.size()
	w.builder.place(&"floor", Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y), 0)
	if w.builder.net_active:
		await wait_until(func(): return w.builder.pieces.size() != n0, 10.0)
	await frames(2)

func at(p: Vector2) -> Array:
	return w.builder.pieces.filter(func(q): return Vector2(q["pos"].x, q["pos"].z).distance_to(p) < 0.6)

func uids() -> Array:
	var out: Array = w.builder.pieces.map(func(q): return int(q["uid"]))
	out.sort()
	return out

func mark_builder() -> void:
	for n in w.builder.find_children("*", "VisualInstance3D", true, false):
		(n as VisualInstance3D).layers = MARK

## Bauteile (nur Ebene 20, schwarzer Hintergrund, eigener Viewport) senkrecht von oben auf p, Orthokamera aus 500 m Hoehe, Ausschnitt 3,2 m: nur die
## 4-m-Platte an p, Nachbarn 8 m weiter liegen ausserhalb; ein Bauteil wird in jeder Hoehe gesehen (auch ein fremdes auf der Hoehe eines anderen Archipels).
func lit_at(p: Vector2) -> int:
	mark_builder()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.2
	cam.far = 1000.0
	cam.global_position = Vector3(p.x, 500.0, p.y)
	cam.look_at(Vector3(p.x, 0.0, p.y), Vector3.FORWARD)
	await frames(4)
	var img := vp.get_texture().get_image()
	var n := 0
	for yy in img.get_height():
		for xx in img.get_width():
			var c := img.get_pixel(xx, yy)
			if c.r + c.g + c.b > 0.03:
				n += 1
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 2300.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	var args := PackedStringArray()
	var skip := {}
	for key in ["--start-hub", "--data", "--srv"]:
		var k := ua.find(key)
		if k >= 0:
			skip[k] = true
			skip[k + 1] = true
	start_sh = ua[ua.find("--start-hub") + 1]
	data_dir = ua[ua.find("--data") + 1]
	srv = ua[ua.find("--srv") + 1]
	for i in ua.size():
		if not skip.has(i):
			args.append(ua[i])
	await start_hub()
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = args + PackedStringArray(["--join-name", "Dennis", "--join-pid", "dddd4444"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._autosave_t = -1e12
	var on: bool = await wait_until(func(): return w.hub.online and w.builder.net_active, 20.0)
	check("mit dem Hub verbunden", on, "")
	vp = SubViewport.new()
	vp.size = Vector2i(320, 180)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	cam = Camera3D.new()
	cam.cull_mask = MARK
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	cam.environment = env
	vp.add_child(cam)
	cam.make_current()
	w.inventory.base_cap = 900
	w.inventory.items = {&"wood": 400, &"stone": 400, &"fiber": 100}
	# ---------------- (A) online
	var c0 := flat_site(w.terrain.find_spawn())
	await place_floor(c0)
	await place_floor(c0 + Vector2(0, -8))
	var u00 := uids()
	check("(A) Heimat (0,0): 2 Boeden vom Hub", u00.size() == 2, str(u00))
	var to1: bool = await go(Vector2i(1, 0))
	var c1 := flat_site(w.terrain.find_spawn())
	if c1.distance_to(c0) < 60.0:
		c1 = flat_site(c0 + Vector2(80, 80))
	var h1: Array[Vector2] = [c1, c1 + Vector2(4, 0), c1 + Vector2(8, 0), c1 + Vector2(12, 0)]
	for p in h1:
		await place_floor(p)
	var u10 := uids()
	print("METRIC (A) uids (0,0) %s, (1,0) %s; Stellen (0,0) %s, (1,0) %s" % [str(u00), str(u10), str(c0), str(c1)])
	check("(A) uid je Segment: (1,0) vergibt wieder ab 0 (dieselben uids 0, 1 wie in (0,0))", to1 and u10.size() == 4 and u00 == [0, 1] and u10 == [0, 1, 2, 3], str(u10))
	var back0: bool = await go(Vector2i(0, 0))
	check("(A) zurueck in (0,0), Stand vom Hub", back0 and uids() == u00, str(uids()))
	# ---------------- (B) offline bauen waehrend des Wechsels, gemischtes Journal
	var off1: bool = await stop_hub()
	var bp: Array[Vector2] = [c0 + Vector2(8, 0), c0 + Vector2(8, -8), c0 + Vector2(-8, 0)]
	for p in bp:
		await place_floor(p)
	var local_b: Array = bp.map(func(p): return int(at(p)[0]["uid"]) if at(p).size() == 1 else -1)
	var to1b: bool = await go(Vector2i(1, 0))
	var ug := -1
	for q in w.builder.pieces:
		if Vector2(q["pos"].x, q["pos"].z).distance_to(h1[2]) < 0.6:
			ug = int(q["uid"])
	w.player.place_at(h1[2].x + 3.0, h1[2].y + 3.0)
	var rm_ok: bool = w.builder.remove(ug)
	var jb: Array = w.builder.journal.map(func(e): return "%s %s %s" % [e["op"], str(e.get("seg", "-")), str(e.get("local_uid", e.get("uid", -1)))])
	print("METRIC (B) offline %s; Offline-Boeden in (0,0) lokale uids %s; offline nach (1,0) %s; Abriss (1,0, uid %d) %s; Journal %s" % [str(off1), str(local_b), str(to1b), ug, str(rm_ok), str(jb)])
	check("(B) offline: 3 Boeden in (0,0), offline nach (1,0), dort (1,0, uid 2) abgerissen; das Journal fuehrt 4 Eintraege", off1 and to1b and ug == 2 and rm_ok and w.builder.journal.size() == 4, str(jb))
	var rc1: bool = await reconnect()
	var in1: Array = bp.map(func(p): return at(p).size())
	var lit1: Array = []
	for p in bp:
		lit1.append(await lit_at(p))
	var lit_h1 := await lit_at(h1[0])
	print("METRIC (B) wieder verbunden in (1,0) %s, Journal leer %s; (1,0): uids %s, Module an den drei Stellen %s, Pixel dort %s (Gegenprobe Boden (1,0) bei %s: %d Pixel)" % [str(rc1), str(w.builder.journal.is_empty()), str(uids()), str(in1), str(lit1), str(h1[0]), lit_h1])
	check("(B) Offline-Bau aus (0,0) landet NICHT in (1,0): 0 Module an den drei Stellen", rc1 and in1 == [0, 0, 0], str(in1))
	check("(B) Pixelprobe in (1,0) an den drei Stellen: 0 Pixel (Gegenprobe eigener Boden > 0)", lit1 == [0, 0, 0] and lit_h1 > 0, "%s / %d" % [str(lit1), lit_h1])
	check("(B) Offline-Riss in (1,0) gilt in (1,0): uid 2 weg, 0, 1, 3 bleiben", uids() == [0, 1, 3], str(uids()))
	var to0: bool = await go(Vector2i(0, 0))
	var in0: Array = bp.map(func(p): return at(p).size())
	var lit0: Array = []
	for p in bp:
		lit0.append(await lit_at(p))
	var u0b := uids()
	print("METRIC (B) zurueck in (0,0) %s: uids %s, Module an den drei Stellen %s, Pixel dort %s" % [str(to0), str(u0b), str(in0), str(lit0)])
	check("(B) nach der Rueckkehr steht der Offline-Bau in (0,0): je Stelle genau 1 Modul (kein Eintrag doppelt), (0,0) hat 5 Module", to0 and in0 == [1, 1, 1] and u0b.size() == 5, "%s %s" % [str(in0), str(u0b)])
	check("(B) Pixelprobe in (0,0) an den drei Stellen: Bauteile sichtbar", lit0.all(func(n): return n > 0), str(lit0))
	# ---------------- (C) offline reissen waehrend des Wechsels, Wiederverbinden im anderen Segment
	var to1c: bool = await go(Vector2i(1, 0))
	var off2: bool = await stop_hub()
	var u3 := -1
	for q in w.builder.pieces:
		if Vector2(q["pos"].x, q["pos"].z).distance_to(h1[3]) < 0.6:
			u3 = int(q["uid"])
	w.player.place_at(h1[3].x + 3.0, h1[3].y + 3.0)
	var rm3: bool = w.builder.remove(u3)
	var to0c: bool = await go(Vector2i(0, 0))
	var same := -1   # Modul mit derselben uid in (0,0)
	for q in w.builder.pieces:
		if int(q["uid"]) == u3:
			same = u3
	var rc2: bool = await reconnect()
	var u0c := uids()
	var in0c: Array = bp.map(func(p): return at(p).size())
	var lit0c: Array = []
	for p in bp:
		lit0c.append(await lit_at(p))
	print("METRIC (C) in (1,0) %s, offline %s, Abriss (1,0, uid %d) %s, offline nach (0,0) %s (dort gibt es uid %d: %s), wieder verbunden in (0,0) %s; (0,0) uids %s (vorher %s), Stellen %s, Pixel %s" % [str(to1c), str(off2), u3, str(rm3), str(to0c), u3, str(same == u3), str(rc2), str(u0c), str(u0b), str(in0c), str(lit0c)])
	check("(C) Offline-Riss aus (1,0), Wiederverbinden in (0,0): (0,0) unveraendert (auch das Modul mit derselben uid %d)" % u3, to1c and off2 and rm3 and to0c and rc2 and same == u3 and u0c == u0b and in0c == [1, 1, 1] and lit0c.all(func(n): return n > 0), "%s / %s" % [str(u0c), str(u0b)])
	var to1d: bool = await go(Vector2i(1, 0))
	var u1d := uids()
	print("METRIC (C) in (1,0): uids %s" % str(u1d))
	check("(C) in (1,0) ist uid %d weg (uids 0, 1 bleiben)" % u3, to1d and u1d == [0, 1], str(u1d))
	# ---------------- (D) Hub-Stand
	await stop_hub()
	var saved := JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/testwelt/save.json")) as Dictionary
	var s00: Array = saved.get("builder", {}).get("pieces", [])
	var s10: Array = saved.get("hub_segments", {}).get("1_0", {}).get("builder", {}).get("pieces", [])
	var su00: Array = s00.map(func(q): return int(q["uid"]))
	var su10: Array = s10.map(func(q): return int(q["uid"]))
	su00.sort()
	su10.sort()
	var out := []
	var rc := OS.execute("python3", [srv + "/tools/seg_modules.py", data_dir + "/testwelt/save.json", "--check"], out, true)
	var last: String = str(out[0]).strip_edges().split("\n")[-1] if not out.is_empty() else ""
	print("METRIC (D) save.json: (0,0) uids %s, (1,0) uids %s; seg_modules.py --check rc %d: %s" % [str(su00), str(su10), rc, last])
	check("(D) Hub-Stand: (0,0) 5 Module, (1,0) 2 Module; uid 0 und 1 in beiden Segmenten ohne Kollision", su00.size() == 5 and su10 == [0, 1] and su00.has(0) and su00.has(1), "%s %s" % [str(su00), str(su10)])
	check("(D) seg_modules.py --check: 0 falsch einsortierte Module", rc == 0 and last.begins_with("T213: 0 falsch einsortierte Module, 0 doppelte"), last)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
