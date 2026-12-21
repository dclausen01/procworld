extends SceneTree

## T486: Packesel. Echte Welt, echte Tasten und Klicks, echte Physikschritte. Zugriff nur ueber w.get("donkey"), damit der alte Stand rot wird.

var fails := 0
var w: Node
var d: Node3D
var said: Array[String] = []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await process_frame
	key(code, false)
	await process_frame

func run(s: float, until := Callable()) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()
		if until.is_valid() and until.call():
			return

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func dry(q: Vector2, over := 0.15) -> bool:
	return w.terrain.height_at(q.x, q.y) > w.terrain.water_surface_at(q.x, q.y) + over

func ground(q: Vector2) -> Vector3:
	return Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y)

func face_to(t: Vector3) -> void:
	var v: Vector3 = t - w.player.position
	w.player.yaw = atan2(-v.x, -v.z)

## Ebene, trockene Gerade der Laenge `len` moeglichst nah am Hafen: [Start, Richtung].
func lane(length: float) -> Array:
	var h: Vector2 = w.terrain.find_spawn()
	var best := []
	var best_s := 1e9
	for r in range(0, 200, 10):
		for i in 16:
			var from := h + Vector2.from_angle(float(i) * TAU / 16.0) * r
			for k in 16:
				var dir := Vector2.from_angle(float(k) * TAU / 16.0)
				var worst := 0.0
				var prev: float = w.terrain.height_at(from.x, from.y)
				var m := -6.0
				while m <= length and worst < 1e8:
					var q := from + dir * m
					var y: float = w.terrain.height_at(q.x, q.y)
					if not dry(q, 0.8) or slope(q) > 0.45:
						worst = 1e9
					if m > -6.0:
						worst = maxf(worst, absf(y - prev))
					prev = y
					m += 1.0
				if worst < best_s:
					best_s = worst
					best = [from, dir]
		if best_s < 0.35:
			break
	print("INFO Laufstrecke: groesste Stufe je Meter %.2f" % best_s)
	return best

func _initialize() -> void:
	ToolGuard.watch(self, 2400.0)
	await process_frame
	await make_world({})
	if w != null:
		await body()
	print("DONKEY %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func make_world(save: Dictionary) -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		w.pending_save = save
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		w = null

## Spieler laeuft mit W (und ggf. Shift) `s` Sekunden; nach `warm` Sekunden wird der Abstand gemessen: [min, max, gelaufen, Hund nass].
func walk(s: float, warm: float, sprint: bool) -> Array:
	var pl: PlayerController = w.player
	var from := pl.position
	var lo := 1e9
	var hi := 0.0
	var wet := 0
	var t := 0.0
	Engine.max_physics_steps_per_frame = 1
	if sprint:
		key(KEY_SHIFT, true)
	key(KEY_W, true)
	while t < s:
		await physics_frame
		await process_frame
		t += 1.0 / 60.0
		if not dry(Vector2(d.position.x, d.position.z), 0.1):
			wet += 1
		if t > warm:
			var x := flat(d.position, pl.position)
			lo = minf(lo, x)
			hi = maxf(hi, x)
	key(KEY_W, false)
	key(KEY_SHIFT, false)
	Engine.max_physics_steps_per_frame = 8
	return [lo, hi, flat(pl.position, from), wet]

func slope(q: Vector2) -> float:
	var t: HeightField = w.terrain
	return Vector2(t.height_at(q.x + 0.5, q.y) - t.height_at(q.x - 0.5, q.y), t.height_at(q.x, q.y + 0.5) - t.height_at(q.x, q.y - 0.5)).length()

## Echter Mausklick auf den Knopf `id` im Beutel-Fenster.
func click(id: String) -> bool:
	await frames(3)
	var b: Button = null
	for n in d.find_children(id, "Button", true, false):
		if n.is_visible_in_tree():
			b = n
	if b == null:
		return false
	var at: Vector2 = root.get_final_transform() * b.get_global_rect().get_center()
	for pressed in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame
	await frames(3)
	return true

func total(id: StringName) -> int:
	return w.inventory.count(id) + d.amount(id)

func body() -> void:
	await frames(5)
	d = w.get("donkey")
	check("Welt hat einen Packesel (Stand b3019: keinen)", d != null)
	if d == null:
		return
	var pl: PlayerController = w.player
	var inv: Inventory = w.inventory
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	w.creatures.set_process(false)
	w.creatures.set_physics_process(false)
	w.creatures.list.clear()
	d.notice.connect(func(s: String): said.append(s))
	var harbor: Vector2 = w.terrain.find_spawn()
	await run(1.0)
	var home := d.position
	check("Esel auf der Heimatinsel sichtbar, trocken, flach, beim Hafen; Anfang: Bleib", d.visible and not d.follow and dry(Vector2(home.x, home.z)) and slope(Vector2(home.x, home.z)) < 0.58 and Vector2(home.x, home.z).distance_to(harbor) <= 60.0, "%.1f m, Neigung %.2f" % [Vector2(home.x, home.z).distance_to(harbor), slope(Vector2(home.x, home.z))])
	var out := Vector2.RIGHT
	for i in 16:
		out = Vector2.from_angle(float(i) * TAU / 16.0)
		if dry(Vector2(home.x, home.z) + out * 2.6, 0.5) and absf(w.terrain.height_at(home.x + out.x * 2.6, home.z + out.y * 2.6) - home.y) < 0.5:
			break
	var kinds: Array[StringName] = [&"wood", &"stone", &"fiber", &"berries", &"salt", &"wax", &"honey", &"resin", &"flax"]
	inv.items.clear()
	for id in kinds:
		inv.items[id] = 45
	pl.place_at(home.x + out.x * 2.6, home.z + out.y * 2.6)
	face_to(home + Vector3(0, 0.5, 0))
	await run(0.7)
	await tap(KEY_E)
	check("E aus 2,6 m: nichts", not d.open)
	pl.place_at(home.x + out.x * 1.4, home.z + out.y * 1.4)
	face_to(home)
	await run(0.7)
	check("Hinweis unter dem Fadenkreuz", str(w.interact.hint).contains("Beutel"), "'%s'" % w.interact.hint)
	await tap(KEY_E)
	await run(0.5)
	check("E in 2 m: Beutel offen, Maus frei", d.open and Input.mouse_mode == Input.MOUSE_MODE_VISIBLE)
	for i in 8:
		await click("Put_%s" % kinds[i])
	var ok: bool = d.bag.size() == 8
	for i in 8:
		ok = ok and d.amount(kinds[i]) == 30 and inv.count(kinds[i]) == 15
	check("8 Arten per Klick, je bis 30 (halbe Kapazitaet 60), Rest bleibt im Gepaeck", ok, str(d.bag))
	await click("Put_%s" % kinds[0])
	check("volles Fach nimmt nichts mehr", d.amount(&"wood") == 30 and inv.count(&"wood") == 15 and d.status != "", d.status)
	await click("Put_%s" % kinds[8])
	check("neunte Art abgelehnt", d.bag.size() == 8 and d.amount(&"flax") == 0 and inv.count(&"flax") == 45, d.status)
	await click("Slot0")
	check("Klick aufs Fach: zurueck ins Gepaeck (Limit 60)", d.amount(&"wood") == 0 and inv.count(&"wood") == 45 and d.bag.size() == 7, "Holz %d" % inv.count(&"wood"))
	inv.items[&"stone"] = 50
	await click("Slot0")
	check("Gepaeck fast voll: nur 10 gehen zurueck, 20 bleiben", inv.count(&"stone") == 60 and d.amount(&"stone") == 20, "%d / %d" % [inv.count(&"stone"), d.amount(&"stone")])
	check("nichts erzeugt, nichts verloren", total(&"wood") == 45 and total(&"stone") == 80 and total(&"flax") == 45 and total(&"salt") == 45, "%d %d %d %d" % [total(&"wood"), total(&"stone"), total(&"flax"), total(&"salt")])
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	a.save_png("res://renders/t486_beutel.png")
	var panel: Control = d.find_child("DonkeyPanel", true, false)
	var rect := Rect2(root.get_final_transform() * panel.global_position, panel.size * root.get_final_transform().get_scale())
	check("Fenster ganz im Bild", Rect2(Vector2.ZERO, Vector2(a.get_size())).encloses(rect), "%s in %s" % [rect, a.get_size()])
	said.clear()
	await tap(KEY_1)
	check("1: Folge mir", d.follow and said == (["Der Esel folgt dir."] as Array[String]), str(said))
	await tap(KEY_1)
	check("1: Bleib", not d.follow)
	await tap(KEY_E)
	await run(0.5)
	check("E schliesst, oeffnet nicht gleich wieder", not d.open and not Modals.any_open())
	await tap(KEY_E)
	await run(0.3)
	await tap(KEY_ESCAPE)
	await run(0.3)
	check("Esc schliesst", not d.open and not Modals.any_open())
	await tap(KEY_E)
	await run(0.3)
	pl.place_at(home.x + out.x * 6.0, home.z + out.y * 6.0)
	await run(0.3)
	check("weggehen schliesst", not d.open)
	# Folgen (ohne Zeichnen: unter llvmpipe sonst ueber 40 min)
	RenderingServer.render_loop_enabled = false
	var l := lane(70.0)
	var from: Vector2 = l[0]
	var dir: Vector2 = l[1]
	d.follow = true
	pl.place_at(from.x, from.y)
	d.position = ground(from - dir * 4.0)
	face_to(ground(from + dir * 30.0))
	await run(1.5)
	var res: Array = await walk(10.0, 2.0, false)
	check("Gehen 8 s: Abstand 3-5 m", res[0] >= 3.0 and res[1] <= 5.0 and res[2] > 30.0, "%.2f..%.2f m, %.0f m gelaufen, %d nass" % [res[0], res[1], res[2], res[3]])
	# Wasser
	var shore := Vector2.INF
	var sea := Vector2.INF
	for i in 64:
		var v := Vector2.from_angle(float(i) * TAU / 64.0)
		var m := 0.0
		while m < 600.0 and dry(harbor + v * m):
			m += 1.0
		if m > 10.0 and m < 600.0 and not dry(harbor + v * (m + 10.0)) and slope(harbor + v * (m - 6.0)) < 0.5:
			shore = harbor + v * (m - 6.0)
			sea = harbor + v * (m + 9.0)
			break
	check("Ufer fuer die Wasserprobe gefunden", shore != Vector2.INF)
	pl.set_physics_process(false)
	pl.position = ground(sea)
	d.position = ground(shore)
	var wet := 0
	var moved := 0.0
	for i in 360:
		await process_frame
		moved = maxf(moved, flat(d.position, ground(shore)))
		if not dry(Vector2(d.position.x, d.position.z), 0.1):
			wet += 1
	check("Spieler im Wasser: der Esel stoppt am Ufer", wet == 0 and moved > 1.0 and flat(d.position, pl.position) > 5.0, "%.1f m gelaufen, %d Bilder nass, Rest %.1f m" % [moved, wet, flat(d.position, pl.position)])
	# Steilhang: Fuss flach, oben der Spieler
	var foot := Vector2.INF
	var top := Vector2.INF
	for r in range(10, 500, 3):
		for i in 48:
			var q := harbor + Vector2.from_angle(float(i) * TAU / 48.0) * r
			if not dry(q, 1.0) or slope(q) > 0.3:
				continue
			for k in 16:
				var v := Vector2.from_angle(float(k) * TAU / 16.0)
				var steep := 0
				for m in range(4, 15):
					if slope(q + v * m) > 0.85 and w.terrain.height_at(q.x + v.x * m, q.y + v.y * m) > w.terrain.height_at(q.x, q.y):
						steep += 1
				if steep >= 8:
					foot = q
					top = q + v * 16.0
					break
			if foot != Vector2.INF:
				break
		if foot != Vector2.INF:
			break
	check("Steilhang fuer die Probe gefunden", foot != Vector2.INF)
	pl.position = ground(top)
	d.position = ground(foot)
	var worst := 0.0
	for i in 360:
		await process_frame
		worst = maxf(worst, slope(Vector2(d.position.x, d.position.z)))
	check("er geht keinen Hang ueber 30 Grad hinauf", rad_to_deg(atan(worst)) <= 30.05, "steilster Fleck %.1f Grad, Rest %.1f m" % [rad_to_deg(atan(worst)), flat(d.position, pl.position)])
	# Ruf
	said.clear()
	d.follow = true
	d.position = ground(harbor)
	pl.position = ground(harbor + Vector2(39.0, 0.0))
	await frames(2)
	check("39 m: er folgt noch", d.follow)
	d.position = ground(harbor)
	pl.position = ground(harbor + Vector2(41.0, 0.0))
	await frames(2)
	check("41 m: zurueck an seinen Platz, bleibt", not d.follow and flat(d.position, home) < 0.1 and said == (["Der Esel ist an seinen Platz zurueckgelaufen."] as Array[String]), str(said))
	pl.set_physics_process(true)
	# Bild
	RenderingServer.render_loop_enabled = true
	pl.visible = false
	w._hud_layer.visible = false
	var cam := Camera3D.new()
	cam.fov = 45.0
	w.add_child(cam)
	var side := d.global_transform.basis.x
	cam.look_at_from_position(d.position + side * 3.2 - d.global_transform.basis.z * 1.2 + Vector3(0, 1.8, 0), d.position + Vector3(0, 0.8, 0))
	cam.current = true
	Engine.time_scale = 0.0
	await frames(3)
	await RenderingServer.frame_post_draw
	var x := root.get_texture().get_image()
	d.visible = false
	await frames(3)
	await RenderingServer.frame_post_draw
	var y := root.get_texture().get_image()
	d.visible = true
	Engine.time_scale = 1.0
	var n := 0
	for j in x.get_height():
		for i in x.get_width():
			var ca := x.get_pixel(i, j)
			var cb := y.get_pixel(i, j)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	x.save_png("res://renders/t486_esel.png")
	check("Esel im Bild (Pixel aus 3,4 m)", n > 8000, "%d px" % n)
	var box: AABB = (d.get_node("Body") as MeshInstance3D).mesh.get_aabb()
	check("lange Ohren (bis 1,68 m)", absf(box.end.y - 1.68) < 0.03, "%.2f m" % box.end.y)
	d.follow = true
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		d._process(1.0 / 60.0)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	check("Bildzeit: Code-Anteil je Bild unter 0,33 ms", us < 330.0, "%.1f us" % us)
	d.follow = false
	w.segments.force_switch(Vector2i(1, 0))
	await frames(10)
	check("auf einer anderen Insel kein Esel", not w.donkey.visible and w.donkey.offers().is_empty())
	var away: Dictionary = w.save_dict().get("esel", {})
	w.segments.force_switch(Vector2i.ZERO)
	await frames(10)
	check("zurueck: Beutel unveraendert", w.donkey.visible and w.donkey.amount(&"stone") == 20 and w.donkey.bag.size() == 7, str(w.donkey.bag))
	# Speichern und Laden in eine neue Welt
	d.position = ground(harbor + Vector2(3.0, 0.0))
	var before: Array = d.bag.duplicate(true)
	var at := d.position
	var save: Dictionary = JSON.parse_string(JSON.stringify(w.save_dict()))
	check("Spielstand von der Nachbarinsel fuehrt den Beutel", (away.get("bag", []) as Array).size() == 7)
	w.queue_free()
	await frames(10)
	Modals.clear()
	await make_world(save)
	if w == null:
		check("Laden", false)
		return
	await frames(5)
	d = w.donkey
	check("nach dem Laden: Inhalt erhalten", d.bag == before, str(d.bag))
	check("nach dem Laden: Platz erhalten", flat(d.position, at) < 0.1, "%.2f m" % flat(d.position, at))
