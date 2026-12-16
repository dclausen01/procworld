extends SceneTree
## T429: Fluegelrad und Wasserrad. Die Drehung wird am Knoten "Rotor" abgelesen (Richtungsvektor je Bild, Zeit per Wanduhr), nicht an einer
## Drehzahl-Variablen. Die Muehlen werden gewaltsam gesetzt (restore), der Fluss ueber Farm.river_distance nachgestellt.
## Argument nach "--": logik (kopflos) | bild (xvfb: Pixel zwischen zwei Aufnahmen).

var w: Node
var b: Builder
var dist := [INF]
var fails := 0

func check(name: String, ok: bool, val: String = "") -> void:
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", val])
	if not ok:
		fails += 1

func wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await process_frame

func rotor(uid: int) -> Node3D:
	return (b._nodes[uid] as Node3D).get_node_or_null("Rotor") as Node3D if b._nodes.has(uid) else null

## Zeiger des Rads im Raum der Muehle.
func hand(uid: int) -> Vector3:
	var r := rotor(uid)
	return r.basis * Vector3.UP if r != null else Vector3.UP

## Ueber `s` Sekunden: mittlere Drehzahl (U/s), Zahl verschiedener Stellungen, groesste Aenderung eines Bildes (rad).
func watch(uid: int, s: float) -> Dictionary:
	await process_frame
	var last := hand(uid)
	var t0 := Time.get_ticks_usec()
	var total := 0.0
	var big := 0.0
	var seen := {}
	while Time.get_ticks_usec() - t0 < int(s * 1e6):
		await process_frame
		var now := hand(uid)
		var d := last.angle_to(now)
		total += d
		big = maxf(big, d)
		seen[int(round(rad_to_deg(Vector3.UP.angle_to(now))))] = true
		last = now
	return {"ups": total / TAU / (float(Time.get_ticks_usec() - t0) / 1e6), "n": seen.size(), "big": big}

func piece(uid: int, id: StringName, pos: Vector3) -> Dictionary:
	return {"uid": uid, "id": id, "pos": pos, "rot": 0, "supported": true}

func setup() -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	current_scene = w
	if not await ToolGuard.await_world(self, w):
		return false
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.weather.force_wind(0.5)
	b = w.builder
	var script: GDScript = w.farm.get_script()
	script.river_distance = func(_q: Vector3) -> float: return dist[0]
	var p: Vector3 = w.player.position
	var f: HeightField = w.terrain
	var a := Vector3(p.x + 8.0, 0, p.z + 8.0)
	var c := Vector3(p.x - 8.0, 0, p.z + 8.0)
	a.y = f.height_at(a.x, a.z)
	c.y = f.height_at(c.x, c.z)
	var all := b.pieces.duplicate()
	all.append(piece(900, &"windmill", a))
	all.append(piece(901, &"watermill", c))
	b.restore(all, 1000)
	await process_frame
	return true

func _initialize() -> void:
	var mode: String = OS.get_cmdline_user_args()[0]
	ToolGuard.watch(self, 390.0)
	await process_frame
	if not await setup():
		return
	if mode == "bild":
		await bild()
	else:
		await logik()
	(w.farm.get_script() as GDScript).river_distance = Callable()   # statisch: die Lambda darf das Skript nicht ueberleben
	print("METRIC fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func logik() -> void:
	var has := rotor(900) != null and rotor(901) != null
	check("Beide Muehlen haben ein Rad", has)
	if has:
		var box := AABB()
		var first := true
		for m in rotor(900).get_children():
			var bb: AABB = (m as MeshInstance3D).mesh.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
		var bw: AABB = (rotor(901).get_child(0) as MeshInstance3D).mesh.get_aabb()
		var hub_y := rotor(901).position.y
		check("Fluegelrad 3,6 m (+-0,15), Wasserrad 2,2 m (+-0,1), Unterkante des Wasserrads unter dem Fuss der Muehle", absf(box.size.y - 3.6) < 0.15 and absf(box.size.x - 3.6) < 0.15 and absf(bw.size.y - 2.2) < 0.1 and hub_y + bw.position.y < 0.0,
			"%.2f x %.2f m, Wasserrad %.2f m, Unterkante %.2f m" % [box.size.x, box.size.y, bw.size.y, hub_y + bw.position.y])
	for e: Array in [[0.5, 0.25, 0.03], [0.1, 0.05, 0.02], [0.9, 0.45, 0.03], [1.0, 0.45, 0.03], [0.3, 0.15, 0.03]]:
		w.weather.force_wind(e[0])
		await wait(3.3)
		var r := await watch(900, 4.0)
		check("Windmuehle bei Wind %.2f: %.2f U/s (+-%.2f)" % [e[0], e[1], e[2]], absf(r["ups"] - e[1]) <= e[2], "%.3f U/s, %d Stellungen" % [r["ups"], r["n"]])
		if e[0] == 0.5:
			check("Windmuehle bei Wind 0,5: mindestens 6 Stellungen in 4 s", r["n"] >= 6, "%d" % r["n"])
	# --- Auslaufen, Flaute, Anlaufen
	w.weather.force_wind(0.5)
	await wait(2.0)
	w.weather.force_wind(0.0)
	await wait(1.2)
	var mid := await watch(900, 0.4)
	check("Abflauen: nach 1,4 s dreht es noch, langsamer (Auslauf 3 s, kein Ruck)", mid["ups"] > 0.07 and mid["ups"] < 0.19, "%.3f U/s" % mid["ups"])
	await wait(1.8)
	var still := await watch(900, 5.0)
	check("Flaute: das Rad steht (0 Winkelaenderung ueber 5 s)", still["ups"] == 0.0 and still["big"] == 0.0, "%.5f U/s" % still["ups"])
	w.weather.force_wind(0.5)
	var at := hand(900)
	var t0 := Time.get_ticks_msec()
	while hand(900).angle_to(at) < 0.01 and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	var onset := float(Time.get_ticks_msec() - t0) / 1000.0
	var early := await watch(900, 0.3)
	await wait(1.6)
	var late := await watch(900, 1.0)
	check("Wind kommt: dreht innerhalb 2 s an und beschleunigt (1,5 s), statt zu springen", onset < 2.0 and early["ups"] < 0.14 and absf(late["ups"] - 0.25) <= 0.03, "an nach %.2f s, erst %.3f, dann %.3f U/s" % [onset, early["ups"], late["ups"]])
	# --- Wassermuehle
	dist[0] = 2.0
	await wait(2.0)
	var riv := await watch(901, 4.0)
	check("Wassermuehle am Fluss: 0,20 U/s (+-0,04), auch bei Flaute", absf(riv["ups"] - 0.2) <= 0.04, "%.3f U/s" % riv["ups"])
	w.weather.force_wind(0.0)
	riv = await watch(901, 1.0)
	check("Wassermuehle haengt nicht am Wind", absf(riv["ups"] - 0.2) <= 0.04, "%.3f U/s" % riv["ups"])
	dist[0] = 30.0
	await wait(3.4)
	var dry := await watch(901, 3.0)
	check("Wassermuehle ohne Fluss steht", dry["big"] == 0.0, "%.5f U/s" % dry["ups"])
	dist[0] = 2.0
	var day: int = w.time_of_day.day
	while Seasons.index(Seasons.season_day(w.time_of_day.total_hours())) != 3 and w.time_of_day.day < day + 24:
		w.time_of_day.day += 1
	await wait(3.4)
	var ice := await watch(901, 3.0)
	check("Wassermuehle im Winter (Eis) steht", Seasons.index(Seasons.season_day(w.time_of_day.total_hours())) == 3 and ice["big"] == 0.0, "%.5f U/s" % ice["ups"])
	w.time_of_day.day = day
	# --- nach dem Laden: Winkel 0 und sofort mit voller Drehzahl
	w.weather.force_wind(0.5)
	await wait(2.0)
	b.restore(b.pieces.duplicate(), b._next_uid)
	var zero := rad_to_deg(Vector3.UP.angle_to(hand(900)))
	var fresh := await watch(900, 0.5)
	check("Nach dem Neuaufbau (Laden): Winkel 0, dreht sofort mit 0,25 U/s", zero < 0.1 and absf(fresh["ups"] - 0.25) <= 0.04, "%.1f Grad, %.3f U/s" % [zero, fresh["ups"]])
	# --- Pause: das Rad steht wie das uebrige Spiel
	paused = true
	var held := await watch(900, 1.0)
	paused = false
	check("Pausiert steht das Rad", held["big"] == 0.0, "%.5f U/s" % held["ups"])
	# --- Kosten
	var n := 2000
	var t1 := Time.get_ticks_usec()
	for i in n:
		w.farm.spin(0.016)
	var two := float(Time.get_ticks_usec() - t1) / n
	print("METRIC spin: %.1f us je Bild bei 2 Muehlen und %d Modulen (1 %% von 16,7 ms = 167 us)" % [two, b.pieces.size()])
	check("Bildzeit: Weiterdrehen kostet unter 1 % eines 60-Hz-Bildes (< 167 us)", two < 167.0, "%.1f us" % two)

# ---------------------------------------------------------------- Bild

## Spielzeit abwarten: unter Software-Rendering kappt Godot die Zeit je Bild, die Wanduhr laeuft dem Spiel davon.
func game_wait(s: float) -> void:
	var sum := 0.0
	while sum < s:
		await process_frame
		sum += root.get_process_delta_time()

func shot() -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Bildausschnitt des Rads (Nabe, Halbmesser `r`): nur hier zaehlen - in der Ferne bewegt sich Wasser.
func wheel_rect(uid: int, r: float) -> Rect2i:
	var cam: Camera3D = root.get_camera_3d()
	var hub := rotor(uid).global_position
	var box := Rect2(cam.unproject_position(hub), Vector2.ZERO)
	for x: float in [-r, r]:
		for y: float in [-r, r]:
			for z: float in [-r, r]:
				var q := Vector3(x if uid == 900 else 0.0, y, z if uid == 901 else 0.0)
				box = box.expand(cam.unproject_position(hub + q))
	return Rect2i(box).intersection(Rect2i(0, 0, 1280, 720))

func differ(a: Image, c: Image, box: Rect2i) -> int:
	var n := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := a.get_pixel(x, y)
			var q := c.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				n += 1
	return n

## Wartet, bis das Rad um 20 bis 70 Grad (bezogen auf seine Teilung `step`) weitergedreht ist.
func turned(uid: int, from: Vector3, step: float) -> void:
	var total := 0.0
	var last := from
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		var now := hand(uid)
		total += last.angle_to(now)
		last = now
		var part := fmod(rad_to_deg(total), step) / step
		if total > 0.1 and part > 0.3 and part < 0.7:
			return
		await process_frame

func bild() -> void:
	w._hud_layer.visible = false
	w.hand.visible = false
	w.finds.visible = false
	w.vegetation.visible = false
	for n in [w.wildlife, w.livestock, w.ponies, w.creatures]:
		if n != null:
			(n as Node3D).visible = false
	var env: Environment = w.env
	env.background_mode = Environment.BG_COLOR   # ziehende Wolken wuerden zwischen den Aufnahmen als Aenderung zaehlen
	env.background_color = Color(0.5, 0.65, 0.85)
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	for q in w.find_children("Rivers*", "", true, false):
		(q as Node3D).visible = false
	var water: Node = w.get_node_or_null("Water")
	if water != null:
		(water as Node3D).visible = false
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.current = true
	for e: Array in [["Windmuehle", 900, Vector3(0, 4.0, 9.0), 3.0, 90.0], ["Wassermuehle", 901, Vector3(5.0, 1.8, 2.5), 0.9, 45.0]]:
		var uid: int = e[1]
		var at: Vector3 = b.piece_by_uid(uid)["pos"]
		cam.global_position = at + e[2]
		cam.look_at(at + Vector3(0, e[3], 0))
		w.weather.force_wind(0.1)
		dist[0] = 2.0
		await wait(3.3)
		var box := wheel_rect(uid, 1.9 if uid == 900 else 1.15)
		var from := hand(uid)
		var a := await shot()
		await turned(uid, from, e[4])
		var c := await shot()
		a.save_png("user://mill_%d.png" % uid)
		var moved := differ(a, c, box)
		check("Bild %s laeuft: zwei Aufnahmen unterscheiden sich (>= 1500 Pixel)" % e[0], moved >= 1500, "%d" % moved)
		if uid == 900:
			w.weather.force_wind(0.0)
		else:
			dist[0] = 30.0
		await game_wait(3.5)
		a = await shot()
		await wait(2.0)
		c = await shot()
		moved = differ(a, c, box)
		check("Bild %s steht: zwei Aufnahmen gleich (<= 50 Pixel)" % e[0], moved <= 50, "%d" % moved)
	print("METRIC bilder: %s" % ProjectSettings.globalize_path("user://"))
