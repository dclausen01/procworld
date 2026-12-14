extends SceneTree

## T63-Nachtrag: (1) Erntedauer klar gegen Schnee, je 3 Laeufe (mit verschiedenen Bildschritten), je Art und Werkzeug, gemessen am echten
## Erntevorgang (Gathering.advance_work) bei erzwungenem Wetter; (2) Rueckmeldung im Bild: Fortschrittsring am Kreuz, Zielobjekt wackelt,
## Ring faellt nach Loslassen zurueck. Schreibt renders/47_harvest_progress.png. Aufruf ueber tools/harvest_check.sh.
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

func diff_count(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n

## Gelbe Ringpixel (Fortschrittsring, Radius 17..23 px um die Bildmitte)
func ring_px(img: Image) -> int:
	var c := Vector2(img.get_width() * 0.5, img.get_height() * 0.5)
	var n := 0
	for y in range(int(c.y) - 24, int(c.y) + 25):
		for x in range(int(c.x) - 24, int(c.x) + 25):
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			if d >= 17.0 and d <= 23.0:
				var p := img.get_pixel(x, y)
				if p.r > 0.8 and p.g > 0.6 and p.b < 0.5:
					n += 1
	return n

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.flowers.visible = false
	w.wildlife.set_process(false)
	w.creatures.set_process(false)
	var g: Gathering = w.gathering
	g.set_process(false)
	var hand: HandTool = w.hand
	hand.set_process(false)
	hand.owned[&"axe"] = true
	var wt: Weather = w.weather
	wt.clock_running = false
	var player: PlayerController = w.player
	var cam: Camera3D = player.camera
	# --- (1) Dauer: 3 Laeufe je Fall (klar/Schnee), Bildschritt 1/30, 1/60, 1/144
	var cam_saved := g.camera
	g.camera = null   # kein Blickstrahl noetig: reiner Dauertest
	var rows := []
	var worst := 0.0
	hand.owned[&"pickaxe"] = true
	for tool in [&"", &"axe", &"pickaxe"]:
		hand.select(tool)
		for kd in [&"wood", &"stone", &"fiber"]:
			if not hand.can_harvest(kd):
				continue   # T444: Axt nicht an den Stein, Spitzhacke nur an den Stein
			var id := -1
			for k in g.kinds.size():
				if g.kinds[k] == kd:
					id = k
					break
			var res := {}
			for st in [&"clear", &"snow"]:
				wt.force(st, 1.0)
				wt.set_cover(1.0 if st == &"snow" else 0.0)
				var runs := []
				for dt in [1.0 / 30.0, 1.0 / 60.0, 1.0 / 144.0]:
					g.regrow_at[id] = 0.0
					g.begin_work(id)
					var el := 0.0
					while g.is_working() and el < 5.0:
						g.advance_work(dt)
						el += dt
					runs.append(el)
				res[st] = runs
			for i in 3:
				var rel: float = absf(res[&"snow"][i] - res[&"clear"][i]) / res[&"clear"][i]
				worst = maxf(worst, rel)
			rows.append("%s/%s klar %s Schnee %s" % [tool if tool != &"" else "leer", kd, str(res[&"clear"].map(func(v): return snappedf(v, 0.001))), str(res[&"snow"].map(func(v): return snappedf(v, 0.001)))])
	g.camera = cam_saved
	for r in rows:
		print("INFO T63n Dauer ", r)
	check("T63n Erntedauer klar gegen Schnee: Abweichung <= 5 %", worst <= 0.05, "groesste Abweichung %.2f %%" % (worst * 100.0))
	# --- (2) Bild: Ring und Wackeln. Baum nah, Blick darauf, leere Hand (1,2 s)
	wt.force(&"clear")
	wt.set_cover(0.0)
	hand.select(&"")
	w._hud_layer.visible = true
	var best := -1
	var bd := 1e9
	var sp: Vector2 = Vector2(w.terrain.find_spawn())
	for k in g.kinds.size():
		if g.kinds[k] == &"fiber":
			var d := Vector2(g.positions[k].x - sp.x, g.positions[k].z - sp.y).length()
			if d < bd:
				bd = d
				best = k
	var tp: Vector3 = g.positions[best]
	player.place_at(tp.x + 2.2, tp.z)
	player.yaw = PI * 0.5
	player.rotation.y = player.yaw
	cam.look_at(tp + Vector3(0, 0.5, 0))
	g.camera = cam
	var cross: Crosshair = w.crosshair
	await frames(3)
	var rest: Image = await shot()
	var e_down := InputEventKey.new()
	e_down.physical_keycode = KEY_E
	e_down.pressed = true
	w.interact.press(false)   # T171: E-Druck geht ueber den Vermittler (wie die echte Taste); das Loslassen behandelt weiter die Ernte
	check("T63n Ernten beginnt", g.is_working(), "Aim-Ziel %s" % str(Aim.resolve(cam.global_position, -cam.global_transform.basis.z, g, w.builder)))
	g.advance_work(0.5)
	cross._process(0.0)
	var prog: Image = await shot()
	prog.save_png("res://renders/47_harvest_progress.png")
	var pr := g.progress_display()
	var cs := cam.get_viewport().get_visible_rect().size * 0.5
	var ring := Rect2i(int(cs.x) - 28, int(cs.y) - 28, 56, 56)
	var d_ring := ring_px(prog)
	check("T63n Fortschrittsring im Bild", pr > 0.3 and d_ring > 100 and ring_px(rest) == 0, "Fortschritt %.2f, %d Ringpixel (Ruhe %d)" % [pr, d_ring, ring_px(rest)])
	var sc := cam.unproject_position(tp + Vector3(0, 0.5, 0))
	var obj := Rect2i(int(sc.x) - 70, int(sc.y) - 70, 140, 140).intersection(Rect2i(0, 0, 1280, 720))
	# Wackeln: T94 misst die Bewegung selbst (Neigung des Instanz-Transforms im MultiMesh), Pixel sind nur Zusatzbeleg.
	var slot: Array = w.vegetation.slot_of(&"fiber", g.indices[best])
	var rest_up: Vector3 = (slot[0].multimesh.get_instance_transform(slot[1]) as Transform3D).basis.y.normalized()
	var tilt := func() -> float:
		var up: Vector3 = (slot[0].multimesh.get_instance_transform(slot[1]) as Transform3D).basis.y.normalized()
		return acos(clampf(up.dot(rest_up), -1.0, 1.0))
	g.advance_work(0.03)
	var wob_a := g.wobble_angle
	var tilt_a: float = tilt.call()
	var w1: Image = await shot()
	g.advance_work(0.05)
	var wob_b := g.wobble_angle
	var tilt_b: float = tilt.call()
	var w2: Image = await shot()
	var d_obj := diff_count(w1, w2, obj)
	var swing := absf(tilt_a - tilt_b)
	check("T63n Zielobjekt wackelt (Neigung des Objekts)", absf(wob_a - wob_b) > 0.01 and swing > 0.01 and maxf(tilt_a, tilt_b) > 0.01, "Ausschlag %.3f -> %.3f rad (Eingabe), Neigung im Bild-Objekt %.4f -> %.4f rad, Schwingung %.4f rad; Zusatzbeleg %d Pixel am Objekt" % [wob_a, wob_b, tilt_a, tilt_b, swing, d_obj])
	# Gegenprobe: ist die Weitergabe des Wackelns an die Vegetation abgeschaltet, muss dieselbe Pruefung rot werden
	var veg_saved: Vegetation = g.vegetation
	g.vegetation = null
	g.advance_work(0.04)
	var off_a: float = tilt.call()
	g.advance_work(0.05)
	var off_b: float = tilt.call()
	g.vegetation = veg_saved
	check("T94 Gegenprobe: Pruefung erkennt abgeschaltetes Wackeln", absf(off_a - off_b) <= 0.01 and not (absf(off_a - off_b) > 0.01 and maxf(off_a, off_b) > 0.01), "Schwingung ohne Weitergabe %.5f rad (Grenze 0,01)" % absf(off_a - off_b))
	g._unhandled_input(InputEventKey.new())   # (kein Effekt: Taste unbestimmt)
	var e_up := InputEventKey.new()
	e_up.physical_keycode = KEY_E
	e_up.pressed = false
	g._unhandled_input(e_up)
	g.advance_work(0.15)
	cross._process(0.0)
	var pr_half := g.progress_display()
	var back: Image = await shot()
	g.advance_work(0.3)
	cross._process(0.0)
	var gone: Image = await shot()
	var d_back := ring_px(back)
	var d_gone := ring_px(gone)
	check("T63n Loslassen: Ring faellt zurueck und verschwindet", not g.is_working() and pr_half < pr * 0.8 and pr_half > 0.0 and g.progress_display() == 0.0 and d_back > 20 and d_back < d_ring and d_gone == 0 and g.is_ready(best), "Fortschritt %.2f -> %.2f -> 0, Ringpixel %d -> %d -> %d" % [pr, pr_half, d_ring, d_back, d_gone])
	print("T63n fertig, Fehler: ", fails)
	quit(1 if fails > 0 else 0)
