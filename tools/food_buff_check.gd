extends SceneTree

## T384: Saettigung statt Hunger (kleine Welt, Seed 1337, eigener Hub). Erst Anna allein: 30 min ohne Essen, Eintopf und Brot ueber den echten
## Knopf "Essen" im Gepaeck, HUD-Zeichen im Bild, Spielstand. Dann kommt Ben dazu: geteiltes Brot in 4 m ja, in 9 m nein.
## Nicht geprueft, weil es die Systeme nicht gibt: Ausdauer +25/+30 %, Kaeltegrenze +10 m.
## Gegenprobe: ohne T384 gibt es keine Saettigung.
var fails := 0
var base_args: PackedStringArray
var hub_pid := -1

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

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
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._autosave_t = -1e12
	return w

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

## Echter Mausklick auf die Mitte eines Bedienelements.
func click(c: Control) -> void:
	var at: Vector2 = root.get_final_transform() * c.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	await frames(2)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

## Gepaeck oeffnen, "Essen" beim Gut `good` klicken, schliessen. false, wenn der Knopf fehlt.
func eat_by_click(w: Node, good: String) -> bool:
	await key(KEY_TAB)
	await frames(4)
	var btn: Control = w.ui.find_child("LuggageBtn_" + good, true, false)
	var scroll: Node = btn.get_parent() if btn != null else null
	while scroll != null and not scroll is ScrollContainer:
		scroll = scroll.get_parent()
	if scroll != null:
		(scroll as ScrollContainer).ensure_control_visible(btn)
		await frames(3)
		btn = w.ui.find_child("LuggageBtn_" + good, true, false)
	var found := btn != null   # nach dem Klick wird die Zeile neu gebaut, der alte Knopf ist dann frei
	if found:
		await click(btn)
	await key(KEY_TAB)
	await frames(3)
	return found

## Ebener Platz: von hier 9 m nach +x hoechstens 0,5 m Hoehenunterschied (sonst entscheidet die Hoehe ueber die 6 m).
func flat_site(w: Node, from: Vector2) -> Vector2:
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var h: float = w.terrain.height_at(p.x, p.y)
			var ok: bool = h > w.terrain.water_level + 1.5
			for gx in [-6.0, 0.0, 3.0, 4.0, 6.0, 9.0]:
				for gz in [-4.0, 0.0, 4.0]:
					ok = ok and absf(w.terrain.height_at(p.x + gx, p.y + gz) - h) <= 0.5
			if ok:
				return p
		r += 6.0
	return from

## Weg in 60 Schritten und Sprunghoehe, ueber den echten Bewegungsschritt.
func body(w: Node, at: Vector2) -> Array:
	var p = w.player
	p.set_physics_process(false)
	p.place_at(at.x, at.y)
	for i in 30:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var a: Vector3 = p.position
	for i in 60:
		p.step(1.0 / 60.0, Vector2(0, 1), false, false)
	var way := Vector2(p.position.x - a.x, p.position.z - a.z).length()
	p.place_at(at.x, at.y)
	for i in 30:
		p.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var y0: float = p.position.y
	var top := y0
	for i in 60:
		p.step(1.0 / 60.0, Vector2.ZERO, i == 0, false)
		top = maxf(top, p.position.y)
	return [way, top - y0]

func shot() -> Image:
	await frames(4)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Veraenderte Bildpunkte im Rechteck des Zeichens (Canvas -> Fenster).
func changed_in(a: Image, b: Image, r: Rect2) -> int:
	var n := 0
	for y in range(int(r.position.y), mini(int(r.end.y), a.get_height())):
		for x in range(int(r.position.x), mini(int(r.end.x), a.get_width())):
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.15:
				n += 1
	return n

## Bild mit und ohne Mahlzeit: [Bildpunkte im Zeichen, ueberdeckt es die Herzen?]
func badge_pixels(w: Node, file: String) -> Array:
	var badge: Control = w.ui.get_node("Satiety")
	var left: float = w.satiety.left
	var food: StringName = w.satiety.food
	var with_img := await shot()
	var r: Rect2 = root.get_final_transform() * badge.get_global_rect()
	var hearts: Rect2 = root.get_final_transform() * (w.ui.get_node("Hearts") as Control).get_global_rect()
	with_img.save_png(file)
	w.satiety.left = 0.0
	var without := await shot()
	w.satiety.left = left
	w.satiety.food = food
	return [changed_in(with_img, without, r), r.intersects(hearts), Rect2(Vector2.ZERO, with_img.get_size()).encloses(r)]

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	var k := ua.find("--start-hub")
	base_args = PackedStringArray()
	for i in ua.size():
		if i != k and i != k + 1:
			base_args.append(ua[i])
	hub_pid = OS.create_process("bash", [ua[k + 1]])
	await create_timer(1.0).timeout
	var a = await new_world("Anna", "aaaa1111")
	if a.get("satiety") == null:
		check("Saettigung vorhanden (Gegenprobe: alter Stand hat keine)", false)
		OS.execute("kill", ["-TERM", str(hub_pid)])
		quit(1)
		return
	await wait_until(func(): return a.hub.online, 20.0)
	var p = a.player
	var ws = a.water_skin
	var spot: Vector2 = flat_site(a, a.terrain.find_spawn())

	# ---- Kein Hunger
	body(a, spot)   # Aufwaermlauf: der erste Durchgang weicht um einige Zentimeter ab
	var before: Array = body(a, spot)
	var q0: int = a.vitals.quarters
	ws.message = ""
	for i in 1800:
		a.satiety.advance(1.0)
		a.vitals.advance(1.0)
	var after: Array = body(a, spot)
	check("30 min ohne Essen: Herzen, Tempo, Sprunghoehe unveraendert, keine Meldung", a.vitals.quarters == q0 and absf(after[0] - before[0]) < 0.02 and absf(after[1] - before[1]) < 0.02 and ws.message == "" and not a.satiety.full(), "Herzen %d -> %d, Weg %.2f -> %.2f m, Sprung %.2f -> %.2f m, Meldung '%s'" % [q0, a.vitals.quarters, before[0], after[0], before[1], after[1], ws.message])
	p.set_physics_process(true)

	# ---- Eintopf ueber den Knopf
	a.inventory.items = {&"stew": 2, &"bread": 5}
	a.vitals.quarters = 4
	a.vitals.since_hit = 0.0
	var pressed := await eat_by_click(a, "stew")
	var left: float = a.satiety.left
	check("Eintopf (Klick auf Essen): 10 min satt (+-10 s)", pressed and a.inventory.count(&"stew") == 1 and absf(left - 600.0) <= 10.0, "%.1f s, Meldung '%s'" % [left, ws.message])
	var q1: int = a.vitals.quarters
	var ctrl := Vitals.new()
	ctrl.quarters = q1
	ctrl.since_hit = a.vitals.since_hit
	for i in 200:
		a.vitals.advance(0.1)
		ctrl.advance(0.1)
	check("Eintopf heilt wie bisher: 1 Herz in 20 s", a.vitals.quarters - ctrl.quarters == 4, "+%d gegen ohne Essen" % (a.vitals.quarters - ctrl.quarters))
	a.satiety.left = 600.0
	for i in 5900:
		a.satiety.advance(0.1)
	var at590: bool = a.satiety.full()
	for i in 200:
		a.satiety.advance(0.1)
	check("Eintopf: nach 590 s noch satt, nach 610 s nicht mehr", at590 and not a.satiety.full())
	var t_sum := 0.0
	a.satiety.meal(&"stew")
	var l0: float = a.satiety.left
	while t_sum < 2.0:
		await process_frame
		t_sum += root.get_process_delta_time()
	check("Die Restzeit laeuft im Spiel von selbst", absf((l0 - a.satiety.left) - t_sum) < 0.6, "%.2f s in %.2f s Spielzeit" % [l0 - a.satiety.left, t_sum])

	# ---- Brot ueber den Knopf
	a.satiety.left = 0.0
	a.vitals.heal_left = 0
	a.vitals.quarters = 4
	a.vitals.since_hit = 0.0
	pressed = await eat_by_click(a, "bread")
	left = a.satiety.left
	check("Brot (Klick auf Essen): 20 min satt (+-20 s)", pressed and a.inventory.count(&"bread") == 4 and absf(left - 1200.0) <= 20.0, "%.1f s, Meldung '%s'" % [left, ws.message])
	check("Brot heilt 1 Viertel", a.vitals.heal_left <= 1 and a.vitals.heal_left + a.vitals.quarters >= 5, "Viertel %d, noch offen %d" % [a.vitals.quarters, a.vitals.heal_left])
	a.vitals.quarters = a.vitals.max_quarters()
	a.vitals.heal_left = 0
	var full_msg: String = ws.eat_bread()
	check("Satt und volle Herzen: nichts verbraucht", full_msg == "Du bist noch satt" and a.inventory.count(&"bread") == 4, full_msg)
	a.satiety.left = 0.0
	var again: String = ws.eat_bread()
	check("Hungrig-Zeit vorbei: auch mit vollen Herzen essbar", a.satiety.left > 1190.0 and a.inventory.count(&"bread") == 3, again)
	a.satiety.meal(&"stew")
	check("Eintopf verkuerzt die Brot-Saettigung nicht", a.satiety.left > 1190.0, "%.0f s" % a.satiety.left)

	# ---- HUD im Bild, zwei Fenstergroessen
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/bilder/t384"))
	a.satiety.left = 754.0
	var px: Array = await badge_pixels(a, "res://docs/bilder/t384/t384_1280.png")
	check("1280x720: Zeichen mit Restzeit im Bild, verschwindet ohne Mahlzeit, nicht ueber den Herzen", px[0] >= 150 and not px[1] and px[2], "%d Bildpunkte, ueber Herzen %s" % [px[0], str(px[1])])
	root.size = Vector2i(1024, 768)
	await frames(6)
	px = await badge_pixels(a, "res://docs/bilder/t384/t384_1024.png")
	check("1024x768: ebenso", px[0] >= 100 and not px[1] and px[2], "%d Bildpunkte, ueber Herzen %s" % [px[0], str(px[1])])
	root.size = Vector2i(1280, 720)
	await frames(6)
	check("Restzeit als m:ss", a.satiety.text() == "%d:%02d" % [ceili(a.satiety.left) / 60, ceili(a.satiety.left) % 60], a.satiety.text())

	# ---- Spielstand
	a.satiety.left = 321.0
	a.satiety.food = &"bread"
	var saved: Dictionary = JSON.parse_string(JSON.stringify(a.save_dict()))
	var other = load("res://scripts/satiety.gd").new()
	other.restore(saved.get("satt", {}))
	check("Spielstand merkt sich die Restzeit", absf(other.left - 321.0) < 1.0 and other.food == &"bread", str(saved.get("satt", {})))
	other.free()

	# ---- Koop
	var b = await new_world("Ben", "bbbb2222")
	var on: bool = await wait_until(func(): return a.hub.online and b.hub.online, 20.0)
	check("Zwei Clients am Hub", on)
	for dist: float in [4.0, 9.0]:
		p.set_physics_process(false)
		b.player.set_physics_process(false)
		p.place_at(spot.x, spot.y)
		b.player.place_at(spot.x + dist, spot.y)
		await create_timer(2.0).timeout   # Positionen beim Hub; dazu die Sperre von 5 s zwischen zwei Mahlzeiten
		await create_timer(4.0).timeout
		a.satiety.left = 0.0
		b.satiety.left = 0.0
		a.vitals.heal_left = 0
		b.water_skin.message = ""
		a.inventory.items[&"bread"] = 2
		var apart: float = p.position.distance_to(b.player.position)
		check("Aufbau: Abstand wirklich %.0f m" % dist, absf(apart - dist) < 0.3, "%.2f m" % apart)
		var said: String = ws.eat_bread()
		if dist < 6.0:
			var got: bool = await wait_until(func(): return b.satiety.full(), 8.0)
			check("Brot geteilt: Ben in %.0f m wird satt, Anna auch" % dist, got and a.satiety.left > 1180.0 and b.satiety.left > 1180.0 and b.water_skin.message.contains("Anna teilt Brot"), "Anna %.0f s, Ben %.0f s, Ben liest '%s' (%s)" % [a.satiety.left, b.satiety.left, b.water_skin.message, said])
		else:
			await create_timer(3.0).timeout
			check("Ben in %.0f m bekommt nichts" % dist, a.satiety.left > 1180.0 and not b.satiety.full() and b.water_skin.message == "", "Anna %.0f s, Ben %.0f s" % [a.satiety.left, b.satiety.left])
	p.place_at(spot.x, spot.y)
	b.player.place_at(spot.x + 3.0, spot.y)
	await create_timer(6.0).timeout
	a.satiety.left = 0.0
	b.satiety.left = 0.0
	a.vitals.heal_left = 0
	a.vitals.quarters = 4
	a.inventory.items[&"stew"] = 1
	ws.eat_stew()
	await create_timer(3.0).timeout
	check("Eintopf wird nicht geteilt", a.satiety.full() and not b.satiety.full())

	# ---- Aufwand
	var badge: Node = a.ui.get_node("Satiety")
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		a.satiety._process(0.001)
		badge._process(0.001)
	var us := (Time.get_ticks_usec() - t0) / 2000.0
	check("Aufwand je Bild unter 50 us (2 % von 16,7 ms waeren 333 us)", us < 50.0, "%.1f us" % us)

	OS.execute("kill", ["-TERM", str(hub_pid)])
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
