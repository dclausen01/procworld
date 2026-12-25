extends SceneTree

## T330: Krabbenpanzer im Spiel. Welt Seed 1: Heimat (0,0) hat keine, die Tropeninsel (0,1) Gruppen zu 2-3 am Strand (hoechstens 3 m ueber dem Wasser).
## Echter Mausklick mit der Axt (vorn 0, seitlich 2, hinten 4), Drehrate, Umlaufen, Zange, Beute mit E, Bild: die Panzerplatte ist vorn zu sehen.
## Die Hub-Seite prueft procworld-server/tools/crab_test.py. Gegenprobe: am Stand ohne T330 gibt es die Art nicht (rot).
const HOME := Vector2i(0, 0)
const TROPICS := Vector2i(0, 1)

var w
var cs: Creatures
var p
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = root.get_visible_rect().size * 0.5
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func key_e() -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_E
		ev.physical_keycode = KEY_E
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func still(n := 3) -> Image:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func crabs() -> Array:
	var out := []
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"crab":
			out.append(i)
	return out

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, w.terrain.height_at(x, z), z)

## Spieler `dist` m von der Krabbe, um `deg` Grad gegen ihre Blickrichtung, und sie ansehen (Kreuz auf den Koerper).
func stand(i: int, deg: float, dist: float) -> void:
	var cr: Dictionary = cs.list[i]
	var c: Vector3 = cr["pos"]
	var a: float = float(cr["yaw"]) + deg_to_rad(deg)
	var q := Vector2(c.x + cos(a) * dist, c.z + sin(a) * dist)
	p.position = ground(q.x, q.y) + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.reset_fall()
	look(c + Vector3(0, 0.4, 0))

func look(target: Vector3) -> void:
	var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
	var d: Vector3 = (target - eye).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

func fresh(i: int) -> void:
	var cr: Dictionary = cs.list[i]
	cr["hp"] = Creatures.max_hp(cr)
	cr["state"] = &"rest"
	cr["atk"] = &""
	cr["t"] = 100.0
	cr["cd"] = 0.0
	cr["pause"] = 0.0
	cr.erase("prov")
	cr.erase("crowd")

## Hieb ueber den echten Spielweg (Maustaste); Ergebnis: Schaden an der Krabbe.
func axe(i: int, deg: float) -> float:
	var cr: Dictionary = cs.list[i]
	var home: Vector3 = cr["home"]
	cr["pos"] = home
	cr["yaw"] = 0.0
	fresh(i)
	stand(i, deg, 1.8)
	await frames(3)
	var hp0: float = cr["hp"]
	await click()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 1500:
		await process_frame
	var lost: float = hp0 - float(cr["hp"])
	cr["pos"] = home   # Rueckstoss zurueck
	return snappedf(lost, 0.01)

func only(keep: Array) -> void:
	for i in cs.list.size():
		if not keep.has(i):
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9
	cs._sync()

func _initialize() -> void:
	ToolGuard.watch(self, 540.0)
	await process_frame
	Creatures.test_variant = 1
	Creatures.test_dodge = 0.0
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	cs = w.creatures
	check("T330 Heimatinsel: keine Krabben", w.segments.island_type(HOME) == &"heimat" and crabs().is_empty(), "%d" % crabs().size())
	w.segments.force_switch(TROPICS)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	cs = w.creatures
	p = w.player
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	spawn()
	var ids := crabs()
	if ids.size() < 2:
		print("KRABBEN-CHECK ROT")
		quit(1)
		return
	cs.set_process(false)   # ab hier schreitet die Pruefung selbst fort (llvmpipe: ein Bild dauert laenger als eine Drehung von 45 Grad)
	await strikes(ids[0])
	turning(ids[0])
	pincer(ids[0])
	await pictures(ids)
	await loot(ids[0])
	print("ZUSAMMENFASSUNG ", fails, " Fehler (", Time.get_ticks_msec() / 1000, " s)")
	quit(1 if fails > 0 else 0)

func spawn() -> void:
	var ids := crabs()
	var groups: Array = []   # Verkettung: Heimat <= 10 m = dieselbe Gruppe
	var hmin := 1e9
	var hmax := -1e9
	for i in ids:
		var h: Vector3 = cs.list[i]["home"]
		var above: float = w.terrain.above_water_at(h.x, h.z)
		hmin = minf(hmin, above)
		hmax = maxf(hmax, above)
		var mine: Array = [i]
		for g in groups.duplicate():
			if g.any(func(j): return (cs.list[j]["home"] as Vector3).distance_to(h) <= 10.0):
				mine.append_array(g)
				groups.erase(g)
		groups.append(mine)
	var sizes := groups.map(func(g): return g.size())
	print("METRIC tropen: %d Krabben, Gruppen %s, Heimat %.2f..%.2f m ueber Wasser, Kreaturen gesamt %d" % [ids.size(), str(sizes), hmin, hmax, cs.list.size()])
	check("T330 Tropen (0,1): Krabben in 7-8 Gruppen (T549) zu 2-3", w.segments.island_type(TROPICS) == &"tropen" and groups.size() >= 7 and groups.size() <= 8 and sizes.all(func(n): return n >= 2 and n <= 3), str(sizes))
	check("T330 Vorkommen am Strand: jede Heimat 0,5..3 m ueber dem Wasser", hmin >= 0.5 and hmax <= 3.0, "%.2f..%.2f" % [hmin, hmax])
	var bad := 0
	var cells := 0
	for e: Dictionary in cs.export_for_hub():
		if str(e.get("kind", "")) != "crab":
			continue
		for k in Creatures.GRID_N * Creatures.GRID_N:
			if str(e["grid"])[k] == "0":
				continue
			cells += 1
			var x: float = float(e["hx"]) + (float(k % Creatures.GRID_N) + 0.5 - Creatures.GRID_N / 2.0) * Creatures.GRID_CELL
			var z: float = float(e["hz"]) + (float(k / Creatures.GRID_N) + 0.5 - Creatures.GRID_N / 2.0) * Creatures.GRID_CELL
			if w.terrain.above_water_at(x, z) > 3.05:
				bad += 1
	check("T330 Hub-Raster: keine begehbare Zelle hoeher als 3 m ueber dem Wasser", cells > 20 and bad == 0, "%d von %d" % [bad, cells])
	var other := []
	for isle in IslandEnemies.ORDER:
		if isle == &"tropen":
			continue
		var c2 := Creatures.new()
		c2.setup(w.terrain)
		c2.isle = isle   # derselbe Strand, anderer Inseltyp
		var n := c2.generate_crabs(1, sp_of())
		if n != 0:
			other.append("%s %d" % [isle, n])
		c2.free()
	check("T330 nur Tropen: derselbe Strand als anderer Inseltyp bekommt 0 Krabben (6 Typen)", other.is_empty(), str(other))

func sp_of() -> Vector2:
	return w.terrain.find_spawn()

func strikes(i: int) -> void:
	only([i])
	w.hand.owned[&"axe"] = true
	w.hand.force_captured = true   # xvfb haelt keinen Mausmodus
	w.hand.select(&"axe")
	await frames(3)
	var front: float = await axe(i, 0.0)
	var msg: String = w.ui._flash
	var side: float = await axe(i, 60.0)
	var back: float = await axe(i, 180.0)
	print("METRIC axt per Maustaste: vorn %.2f, seitlich %.2f, hinten %.2f, Meldung '%s'" % [front, side, back, msg])
	check("T330 Axt: vorn 0, seitlich 60 Grad 2, hinten 4", front == 0.0 and side == 2.0 and back == 4.0, "%.2f / %.2f / %.2f" % [front, side, back])
	# Meldung im Bild
	w.ui._flash_t = 0.0
	w.ui.flash("")
	await axe(i, 0.0)
	w.ui.flash(Creatures.ARMOR_MSG, true)
	var with_msg: Image = await still()
	w.ui._flash_t = 0.0
	w.ui.queue_redraw()
	var without: Image = await still()
	var h := with_msg.get_height()
	var n := 0
	for y in range(0, h, 1):
		for x in range(with_msg.get_width() / 4, with_msg.get_width() * 3 / 4):
			var a := with_msg.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.5:
				n += 1
	check("T330 abgeprallt: Meldung steht im Bild (vorn)", msg == Creatures.ARMOR_MSG and n > 300, "'%s', %d Pixel" % [msg, n])

func turning(i: int) -> void:
	var cr: Dictionary = cs.list[i]
	var home: Vector3 = cr["home"]
	cr["pos"] = home
	cr["yaw"] = 0.0
	fresh(i)
	var at := ground(home.x + cos(deg_to_rad(170.0)) * 8.0, home.z + sin(deg_to_rad(170.0)) * 8.0)
	cs.advance(0.05, at)
	var lo := 1e9
	var hi := 0.0
	for k in 20:
		var y0: float = cr["yaw"]
		cs.advance(0.05, at)
		var rate := rad_to_deg(absf(angle_difference(y0, cr["yaw"]))) / 0.05
		lo = minf(lo, rate)
		hi = maxf(hi, rate)
	check("T330 Drehrate 90 +- 5 Grad/s (Spieler 170 Grad hinten, 8 m)", lo >= 85.0 and hi <= 95.0, "%.1f..%.1f" % [lo, hi])
	var times := []
	for radius: float in [1.5, 2.0]:
		cr["pos"] = home
		cr["yaw"] = 0.0
		fresh(i)
		var ang := 0.0
		var t := 0.0
		var reached := -1.0
		while t < 8.0 and reached < 0.0:
			ang += 5.0 / radius * 0.05
			var c: Vector3 = cr["pos"]
			var q := ground(c.x + cos(ang) * radius, c.z + sin(ang) * radius)
			cs.advance(0.05, q)
			w.vitals.restore()
			t += 0.05
			if Creatures.face_angle(cr, q) >= 135.0:
				reached = t
		times.append(snappedf(reached, 0.01))
	check("T330 Umlaufen mit 5 m/s (1,5 und 2,0 m): in <= 3 s im Ruecken", times.all(func(t): return t > 0.0 and t <= 3.0), str(times))

func pincer(i: int) -> void:
	var cr: Dictionary = cs.list[i]
	var home: Vector3 = cr["home"]
	var first := []
	for deg: float in [0.0, 180.0]:
		cr["pos"] = home
		cr["yaw"] = 0.0
		fresh(i)
		var at := ground(home.x + cos(deg_to_rad(deg)) * 1.2, home.z + sin(deg_to_rad(deg)) * 1.2)
		var t := 0.0
		var hit_at := -1.0
		while t < 8.0 and hit_at < 0.0:
			w.vitals.restore()
			w.vitals.invuln = 0.0
			var q0: int = w.vitals.quarters
			cs.advance(0.05, at)
			t += 0.05
			if w.vitals.quarters < q0:
				hit_at = t
		first.append(snappedf(hit_at, 0.01))
	w.vitals.restore()
	check("T330 Zange: vorn Treffer <= 1 s, nach hinten erst nach der Drehung (>= 1 s)", first[0] > 0.0 and first[0] <= 1.0 and first[1] >= 1.0, str(first))

## Pixel der Krabbe (Bild mit gegen ohne Kreaturen) und davon die schiefergrauen (Panzerplatte: Blau ueber Rot).
func measure(name: String) -> Array:
	cs.visible = true
	var a: Image = await still()
	cs.visible = false
	var b: Image = await still()
	cs.visible = true
	a.save_png(ProjectSettings.globalize_path("res://renders/%s.png" % name))
	var n := 0
	var plate := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
				if u.b > u.r * 1.1:
					plate += 1
	return [n, plate]

func pictures(ids: Array) -> void:
	w.hand.select(&"")
	var i: int = ids[0]
	only([i])
	var cr: Dictionary = cs.list[i]
	cr["pos"] = cr["home"]
	cr["yaw"] = 0.0
	fresh(i)
	cr["flash"] = 0.0
	cs._sync()
	for a in [w.water, w.wildlife, w.livestock, w.ponies, w.vegetation]:   # T549: ohne Gras - es weht vor der Krabbe und verdeckt je nach Augenblick mal Panzer, mal Ruecken
		if a != null:
			a.visible = false
	w.vitals.restore()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000:   # Trefferrot der Zangenpruefung abklingen lassen
		await process_frame
	w.ui._flash_t = 0.0
	w.ui.queue_redraw()
	await frames(3)
	w.ui.visible = false
	w.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0
	var res := []
	for view in [["130_krabbe", 0.0], ["130_krabbe_hinten", 180.0]]:
		stand(i, view[1], 3.0)
		cs._bars[i].visible = false
		res.append(await measure(view[0]))
	print("METRIC bild vorn %d Pixel, davon Panzerfarbe %d; hinten %d, davon %d" % [res[0][0], res[0][1], res[1][0], res[1][1]])
	check("T330 Bild: Krabbe aus 3 m gut sichtbar (vorn und hinten >= 3000 Pixel)", res[0][0] >= 3000 and res[1][0] >= 3000, "%d / %d" % [res[0][0], res[1][0]])
	check("T330 Bild: die graue Panzerplatte zeigt nach vorn (>= 3x so viel wie von hinten)", res[0][1] >= 800 and res[0][1] >= 3 * res[1][1], "%d / %d" % [res[0][1], res[1][1]])
	w.process_mode = Node.PROCESS_MODE_INHERIT
	Engine.time_scale = 1.0
	w.ui.visible = true

func loot(i: int) -> void:
	w.hand.select(&"axe")
	var cr: Dictionary = cs.list[i]
	var home: Vector3 = cr["home"]
	cr["pos"] = home
	cr["yaw"] = 0.0
	fresh(i)
	var inv0: int = w.inventory.count(&"armor_plate")
	var hits := 0
	while cr["state"] != &"dead" and hits < 6:
		cr["pos"] = home
		cr["yaw"] = 0.0
		stand(i, 180.0, 1.8)
		await frames(3)
		await click()
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 900:
			await process_frame
		hits += 1
	var t1 := Time.get_ticks_msec()
	while w.loot.visible_drops().is_empty() and Time.get_ticks_msec() - t1 < 20000:
		await process_frame
	var drops: Array = w.loot.visible_drops()
	if not drops.is_empty():
		var at: Vector3 = drops[-1]["pos"]
		p.position = ground(at.x + 1.0, at.z) + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
		look(at)
		await frames(5)
		await key_e()
		await frames(5)
	var got: int = w.inventory.count(&"armor_plate") - inv0
	check("T330 von hinten erlegt (10,2 Leben: 3 Hiebe), Beute Panzerplatte mit E", cr["state"] == &"dead" and hits == 3 and got == 1, "Hiebe %d, Panzerplatte %d" % [hits, got])
