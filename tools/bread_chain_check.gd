extends SceneTree

## T383: Korn -> Muehle -> Backofen -> Brot. Welt "klein", Seed 1337, mit Fenster. Module werden ueber Builder.place gesetzt (mit Standortregel und
## Freischaltung), bedient wird ueber die echte Taste E. Muehlen- und Ofenzeit laeuft ueber Farm.advance in 0,1-s-Schritten; die Feldzeit ueber die
## Spieluhr. Die Wassermuehle wird mit einem nachgestellten Fluss geprueft (T380 gibt es noch nicht). Gegenprobe: ohne T383 gibt es kein Feld.
var fails := 0
var w: Node
var farm: Node
var b: Builder
var t: HeightField
var p: Node3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func secs(s: float) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func stock() -> void:
	for m: StringName in [&"wood", &"stone", &"fiber", &"clay"]:
		w.inventory.items[m] = 60

func level(n: int) -> void:
	var list := []
	for i in n * 6:
		list.append("probe:%d" % i)
	w.knowledge.restore(list)

## Ersten Platz in Ringen um `c` suchen, an dem sich `id` wirklich setzen laesst. Gibt uid oder -1.
func put(id: StringName, c: Vector3, from_r := 6, to_r := 400) -> int:
	for r in range(from_r, to_r, 5):
		for k in 24:
			var q := Vector2.from_angle(TAU * k / 24.0) * float(r)
			var at := Vector3(c.x + q.x, 0.0, c.z + q.y)
			at.y = t.height_at(at.x, at.z)
			if at.y <= t.water_level + 0.5:
				continue
			stock()
			var uid: int = b.place(id, at, 0)
			if uid > 0:
				return uid
	return -1

## Spieler 1,6 m vor das Modul stellen und hinsehen.
func face(uid: int) -> void:
	var q: Vector3 = b.piece_by_uid(uid)["pos"]
	p.position = Vector3(q.x, q.y + 0.15, q.z + 1.7)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.camera.rotation.x = -0.5
	p.reset_fall()
	await frames(4)

## Muehle/Ofen laufen lassen, bis `n` Stueck fertig sind; Dauer in Sekunden (-1: nie).
func run_until(uid: int, n: int, limit: float) -> float:
	var s := 0.0
	while s < limit:
		farm.advance(0.1, 0.0)
		s += 0.1
		if int(b.piece_by_uid(uid).get("out", 0)) >= n:
			return s
	return -1.0

func _initialize() -> void:
	ToolGuard.watch(self, 450.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	farm = w.get_node_or_null("Farm")
	if farm == null or Recipes.find(&"field").is_empty():
		check("Feld, Muehle und Backofen vorhanden (Gegenprobe: alter Stand hat sie nicht)", false)
		quit(1)
		return
	b = w.builder
	t = w.terrain
	p = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.weather.force_wind(0.5)
	var home: Vector3 = p.position
	await frames(5)

	# ---- Freischaltung
	var gate := []
	for e: Array in [[&"field", 0, 1], [&"windmill", 1, 2], [&"bakeoven", 2, 3]]:
		level(e[1])
		stock()
		var r: int = b.place(e[0], home + Vector3(8, 0, 8), 0)
		gate.append(r < 0 and b.message.contains("fehlt: Stufe %d (Wissen)" % e[2]))
	check("Freischaltung: Feld Stufe 1, Windmuehle Stufe 2, Backofen Stufe 3 - vorher gesperrt mit Grund", gate == [true, true, true], str(gate))
	check("Wassermuehle ist nicht im Baumenue (wartet auf T380)", Recipes.menu().filter(func(r): return r["id"] == &"watermill").is_empty())
	level(3)

	# ---- Saatgut
	var g: Gathering = w.gathering
	var tufts := []
	for i in g.kinds.size():
		if g.kinds[i] == &"fiber" and tufts.size() < 2:
			tufts.append(i)
	w.inventory.items = {}
	for i in tufts:
		g.harvest_id(i)
	check("Faser ernten gibt Saatgut", w.inventory.count(&"seed") == 2, str(w.inventory.items))
	level(0)
	w.inventory.items = {}
	w._seed_drop(0, &"fiber", 2, Vector3.ZERO)
	check("Ohne Wissensstufe 1 faellt noch kein Saatgut ab", w.inventory.count(&"seed") == 0)
	level(3)

	# ---- Standortregeln
	var field := put(&"field", home)
	check("Feld laesst sich auf flachem Boden setzen", field > 0, b.message)
	var fp: Vector3 = b.piece_by_uid(field)["pos"] if field > 0 else Vector3.ZERO
	var over := -INF
	var rise := -INF
	for dx in 9:
		for dz in 9:
			var h9 := t.height_at(fp.x - 1.0 + 0.25 * dx, fp.z - 1.0 + 0.25 * dz)
			over = maxf(over, h9 - (fp.y + 0.12))
			rise = maxf(rise, h9 - t.height_at(fp.x, fp.z))
	check("Feld am Hang liegt ganz frei (Gelaende nirgends ueber der Erdoberkante) und gilt als gestuetzt (nicht rot)", field > 0 and over <= 0.02 and b.is_supported(field), "hoechster Punkt %.2f m ueber der Oberkante; Hang steigt im Feld %.2f m ueber die Mitte" % [over, rise])
	var steep := Vector3.INF
	var low := Vector3.INF
	for x in range(-500, 500, 7):
		for z in range(-500, 500, 7):
			var h := t.height_at(x, z)
			if h <= t.water_level + 1.0:
				continue
			var gx := (t.height_at(x + 1.0, z) - t.height_at(x - 1.0, z)) * 0.5
			var gz := (t.height_at(x, z + 1.0) - t.height_at(x, z - 1.0)) * 0.5
			var deg := rad_to_deg(atan(Vector2(gx, gz).length()))
			if steep == Vector3.INF and deg > 28.0:
				steep = Vector3(x, h, z)
			if low == Vector3.INF and deg < 5.0 and farm.site_problem(&"hill", Vector3(x, h, z), t) != "":
				low = Vector3(x, h, z)
	stock()
	var rs: int = b.place(&"field", steep, 0)
	check("Feld am Steilhang abgelehnt mit Grund", steep != Vector3.INF and rs < 0 and b.message.contains("Zu steil"), b.message)
	stock()
	var rl: int = b.place(&"windmill", low, 0)
	check("Windmuehle in der Ebene abgelehnt mit Grund", low != Vector3.INF and rl < 0 and b.message.contains("Huegel"), b.message)
	var mill := put(&"windmill", home)
	check("Windmuehle laesst sich auf einem Huegel setzen", mill > 0, b.message)
	if field <= 0 or mill <= 0:
		quit(1)
		return

	# ---- Feld (echte Taste E)
	await face(field)
	w.inventory.items = {&"seed": 1}
	await key(KEY_E)
	check("E am Feld saet (Saatgut verbraucht)", float(b.piece_by_uid(field).get("grow", -1.0)) == 0.0 and w.inventory.count(&"seed") == 0, "%s / %s" % [str(b.piece_by_uid(field)), w.interact.hint])
	await secs(0.6)
	w.time_of_day.set_hour(w.time_of_day.hour)
	var tod: TimeOfDay = w.time_of_day
	var th0 := tod.total_hours()
	tod.day = int((th0 + 47.0) / 24.0)
	tod.hour = fposmod(th0 + 47.0, 24.0)
	await secs(0.6)
	await key(KEY_E)
	var g47 := float(b.piece_by_uid(field).get("grow", -1.0))
	check("Nach 47 Spielstunden noch nicht reif", absf(g47 - 47.0) < 0.2 and w.inventory.count(&"grain") == 0, "grow %.2f" % g47)
	tod.day = int((th0 + 48.2) / 24.0)
	tod.hour = fposmod(th0 + 48.2, 24.0)
	await secs(0.6)
	await frames(3)
	await key(KEY_E)
	var got: int = w.inventory.count(&"grain")
	check("Nach 2 Spieltagen reif: E erntet 3-5 Korn", got >= 3 and got <= 5, "%d Korn" % got)
	var yields := {}
	for i in 60:
		w.inventory.items = {&"seed": 1}
		farm.use(field)
		farm.advance(0.0, 48.0)
		farm.use(field)
		yields[w.inventory.count(&"grain")] = true
	var ys: Array = yields.keys()
	ys.sort()
	check("60 Ernten: Ertrag immer 3, 4 oder 5, alle drei kommen vor", ys == [3, 4, 5], str(ys))
	var winter_day := 0
	while Seasons.index(Seasons.season_day(winter_day * 24.0 + 12.0)) != 3:
		winter_day += 1
	tod.day = winter_day
	tod.hour = 12.0
	w.inventory.items = {&"seed": 1}
	farm.use(field)
	farm.advance(0.0, 100.0)
	var gw := float(b.piece_by_uid(field)["grow"])
	b.piece_by_uid(field)["grow"] = 48.0
	var msg: String = farm.use(field)
	check("Winter: kein Wachstum und kein Ertrag, mit Meldung", gw == 0.0 and w.inventory.count(&"grain") == 0 and msg.contains("Winter"), "grow %.1f, %s" % [gw, msg])
	tod.day = 0
	tod.hour = 12.0

	# ---- Windmuehle
	await face(mill)
	w.inventory.items = {&"grain": 1}
	await key(KEY_E)
	check("E an der Muehle fuellt das Korn ein", int(b.piece_by_uid(mill).get("in", 0)) + int(b.piece_by_uid(mill).get("out", 0)) == 1 and w.inventory.count(&"grain") == 0, str(b.piece_by_uid(mill)))
	b.piece_by_uid(mill)["work"] = 0.0
	var s1 := run_until(mill, 1, 40.0)
	check("Wind 0,5: 1 Korn -> 1 Mehl in 20 s (+-2)", absf(s1 - 20.0) <= 2.0, "%.1f s" % s1)
	farm.use(mill)
	check("Mehl abholen", w.inventory.count(&"flour") == 1, str(w.inventory.items))
	w.weather.force_wind(0.1)
	w.inventory.items = {&"grain": 1}
	var m2: String = farm.use(mill)
	var s2 := run_until(mill, 1, 60.0)
	check("Wind 0,1: Muehle steht, keine Ausgabe, Meldung", s2 < 0.0 and m2.contains("zu wenig Wind"), m2)
	w.weather.force_wind(0.5)
	# Spielzeit zaehlen, nicht Wanduhr: bei langen Bildern (llvmpipe) kappt Godot das delta
	var w0 := float(b.piece_by_uid(mill).get("work", 0.0))
	var played := 0.0
	while played < 2.0:
		await process_frame
		played += root.get_process_delta_time()
	var grown := float(b.piece_by_uid(mill).get("work", 0.0)) - w0
	check("Die Muehle laeuft im Spiel von selbst weiter (2 s Spielzeit)", grown >= 1.5 and grown <= 2.5, "%.2f s Fortschritt in %.2f s Spielzeit" % [grown, played])
	run_until(mill, 1, 30.0)
	farm.use(mill)

	# ---- Wassermuehle (Fluss nachgestellt)
	var script: GDScript = farm.get_script()
	var dist := [3.0]
	script.river_distance = func(_q: Vector3) -> float: return dist[0]
	var water := put(&"watermill", home, 12)
	w.inventory.items = {&"grain": 1}
	if water > 0:
		farm.use(water)
	var s3 := run_until(water, 1, 40.0) if water > 0 else -1.0
	check("Wassermuehle 3 m am (nachgestellten) Fluss mahlt in 20 s (+-2)", water > 0 and absf(s3 - 20.0) <= 2.0, "%.1f s, %s" % [s3, b.message])
	dist[0] = 30.0
	if water > 0:
		w.inventory.items = {&"grain": 1}
		farm.use(water)
		b.piece_by_uid(water)["out"] = 0
	var s4 := run_until(water, 1, 60.0) if water > 0 else 0.0
	stock()
	var far: int = b.place(&"watermill", home + Vector3(30, 0, 30), 0)
	check("Ohne Wasser steht sie und laesst sich nicht setzen", s4 < 0.0 and far < 0 and b.message.contains("Fluss"), b.message)
	script.river_distance = Callable()

	# ---- Backofen
	var oven := put(&"bakeoven", home, 20)
	check("Backofen setzbar", oven > 0, b.message)
	await face(oven)
	w.inventory.items = {&"flour": 2, &"water": 1}
	await key(KEY_E)
	var s5 := run_until(oven, 2, 60.0)
	check("Ohne Feuer keine Ausgabe, Meldung", s5 < 0.0 and int(b.piece_by_uid(oven).get("in", 0)) == 1 and str(farm.message).contains("Feuer"), str(farm.message))
	var oq: Vector3 = b.piece_by_uid(oven)["pos"]
	var fire := {"uid": 9901, "id": &"campfire", "pos": oq + Vector3(1.8, 0, 0), "rot": 0, "supported": true, "burn": 6000.0}
	b.pieces.append(fire)
	b._spawn_node(fire)
	b.piece_by_uid(oven)["work"] = 0.0
	var s6 := run_until(oven, 2, 60.0)
	check("Mit Feuer: Mehl 2 + Wasser 1 -> Brot 2 in 30 s (+-3)", absf(s6 - 30.0) <= 3.0, "%.1f s" % s6)
	farm.use(oven)
	check("Brot abholen", w.inventory.count(&"bread") == 2, str(w.inventory.items))

	# ---- ganze Kette
	w.inventory.items = {&"grain": 10}
	farm.use(mill)
	run_until(mill, 10, 260.0)
	farm.use(mill)
	var flour: int = w.inventory.count(&"flour")
	var rounds := 0
	while w.inventory.count(&"flour") >= 2 and rounds < 10:
		w.inventory.items[&"water"] = 3
		farm.use(oven)
		run_until(oven, 2 * int(b.piece_by_uid(oven).get("in", 0)), 200.0)
		farm.use(oven)
		rounds += 1
	check("Kette ohne Verlust: 10 Korn -> 10 Mehl -> 10 Brot", flour == 10 and w.inventory.count(&"bread") == 10 and w.inventory.count(&"grain") == 0 and w.inventory.count(&"flour") == 0, "Mehl %d, Brot %d" % [flour, w.inventory.count(&"bread")])

	# ---- Speichern und Abbauen
	w.inventory.items = {&"grain": 4}
	w.weather.force_wind(0.1)
	farm.use(mill)
	w.inventory.items = {&"seed": 1}
	b.piece_by_uid(field)["grow"] = -1.0
	farm.use(field)
	farm.advance(0.0, 12.0)
	var back := Savegame.pieces_of(JSON.parse_string(JSON.stringify([Savegame.record_of(b.piece_by_uid(mill), "0_0"), Savegame.record_of(b.piece_by_uid(field), "0_0")])))
	check("Spielstand: Korn in der Muehle und Wachstum bleiben", int(back[0].get("in", 0)) == 4 and absf(float(back[1].get("grow", -9.0)) - 12.0) < 0.1, str(back))
	w.inventory.items = {}
	b.remove(mill)
	check("Muehle abbauen gibt das eingelegte Korn zurueck", w.inventory.count(&"grain") == 4, str(w.inventory.items))

	# ---- Bild: leeres gegen reifes Feld
	w.set_process(false)
	w._hud_layer.visible = false
	(w.vegetation as Node3D).visible = false   # eine Baumkrone neben dem Feld verdeckt sonst das Bild
	var q: Vector3 = b.piece_by_uid(field)["pos"]
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = q + Vector3(0, 3.4, 1.1)   # steil von oben, unter den Baumkronen
	cam.look_at(q + Vector3(0, 0.3, 0))
	cam.current = true
	var counts := []
	for share: float in [-1.0, 48.0]:
		b.piece_by_uid(field)["grow"] = share
		farm.refresh_crops()
		await frames(6)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		img.save_png("res://renders/t383_feld_%s.png" % ("leer" if share < 0.0 else "reif"))
		var gold := 0
		for y in range(0, img.get_height(), 1):
			for x in range(0, img.get_width(), 1):
				var c := img.get_pixel(x, y)
				if c.r > 0.5 and c.g > 0.38 and c.b < 0.35 and c.r > c.g and c.r - c.b > 0.3:
					gold += 1
		counts.append(gold)
	check("Im Bild: reifes Korn ist goldgelb zu sehen (>= 2000 Pixel mehr als leer)", counts[1] - counts[0] >= 2000, "leer %d, reif %d" % [counts[0], counts[1]])

	# ---- Kosten je Bild
	var t0 := Time.get_ticks_usec()
	for i in 500:
		farm.advance(0.0, 0.0)
		farm.refresh_crops()
		farm.offers()
	var us := float(Time.get_ticks_usec() - t0) / 500.0
	check("Mehraufwand je Bild <= 5 % von 16,7 ms (833 us)", us <= 833.0, "%.1f us bei %d Modulen" % [us, b.pieces.size()])
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
