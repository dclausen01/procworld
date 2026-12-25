extends SceneTree

## T332: Sumpfechse im Spiel. Welt Seed 1: Moorinsel (2,0 der types-Welt wird gesucht) - Vorkommen im Flachwasser, lauert getaucht (Bild), Angriff nach
## Uferabstand, Verfolgung an Land, Tempo, Boot schuetzt, Maul auf, Beute mit E. Hub-Seite: procworld-server/tools/swamp_lizard_test.py.
## Gegenprobe: am Stand ohne T332 gibt es die Art nicht (rot).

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

func lizards() -> Array:
	var out := []
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"lizard":
			out.append(i)
	return out

func only(i: int) -> Dictionary:
	for j in cs.list.size():
		if j != i:
			cs.list[j]["state"] = &"dead"
			cs.list[j]["respawn"] = 1e9
	var cr: Dictionary = cs.list[i]
	fresh(i)
	cr["pos"] = cr["home"]
	cr["away"] = 0.0
	cs._sync()
	return cr

## Richtung vom Echsenplatz zum naechsten Ufer und der Uferpunkt.
func shore_dir(cr: Dictionary) -> Array:
	var h: Vector3 = cr["home"]
	for step in range(1, 60):
		for k in 32:
			var d := Vector2.from_angle(TAU * k / 32.0)
			var q := Vector2(h.x, h.z) + d * (step * 0.25)
			if cs.water_depth(q.x, q.y) <= 0.05 and cs.water_depth(q.x + d.x * 9.0, q.y + d.y * 9.0) <= 0.05:
				return [d, q]
	return []

func inland(sd: Array, m: float) -> Vector3:
	var q: Vector2 = sd[1] + sd[0] * m
	return ground(q.x, q.y)

## true, wenn die Echse in `secs` s einen Treffer landet (Spieler an `at`).
func bitten(i: int, at: Vector3, secs := 14.0) -> bool:
	var cr := only(i)
	for k in roundi(secs / 0.05):
		w.vitals.restore()
		w.vitals.invuln = 0.0
		var q0: int = w.vitals.quarters
		cs.advance(0.05, at)
		if w.vitals.quarters < q0:
			w.vitals.restore()
			return true
	return false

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
	check("T332 Heimatinsel: keine Sumpfechsen", lizards().is_empty())
	var seg := Vector2i(99, 99)
	for i in range(-3, 4):
		for j in range(-3, 4):
			if seg.x == 99 and w.segments.island_type(Vector2i(i, j)) == &"moor":
				seg = Vector2i(i, j)
	w.segments.force_switch(seg)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	cs = w.creatures
	p = w.player
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	cs.set_process(false)
	var ids := lizards()
	var depths: Array = ids.map(func(j): var h: Vector3 = cs.list[j]["home"]; return snappedf(cs.water_depth(h.x, h.z), 0.01))
	print("METRIC moor %s: %d Echsen, Wassertiefe an der Heimat %s" % [str(seg), ids.size(), str(depths)])
	check("T332 Moorinsel: 7-8 Echsen (T549) im Flachwasser 0,4-1,5 m", ids.size() >= 7 and ids.size() <= 8 and depths.all(func(d): return d >= 0.4 and d <= 1.5), "%d %s" % [ids.size(), str(depths)])
	var i := -1
	var sd: Array = []
	for j in ids:   # eine mit freiem Ufer: 10 m Land dahinter, hoechstens 6 m von der Heimat bis zum Ufer
		var s := shore_dir(cs.list[j])
		if i < 0 and not s.is_empty() and (s[1] as Vector2).distance_to(Vector2(cs.list[j]["home"].x, cs.list[j]["home"].z)) <= 6.0:
			i = j
			sd = s
	if i < 0:
		print("ECHSEN-CHECK ROT (kein Ufer)")
		quit(1)
		return
	attack(i, sd)
	await mouth(i, sd)
	await lurk(i, sd)
	await loot(i, sd)
	print("ZUSAMMENFASSUNG ", fails, " Fehler (", Time.get_ticks_msec() / 1000, " s)")
	quit(1 if fails > 0 else 0)

func attack(i: int, sd: Array) -> void:
	var near := bitten(i, inland(sd, 3.0))
	var far := bitten(i, inland(sd, 6.5))
	check("T332 Angriff: 3 m vom Ufer ja, 6,5 m nein", near and not far, "%s / %s" % [near, far])
	# Verfolgung an Land: Spieler weicht landeinwaerts zurueck
	var cr := only(i)
	var far_land := 0.0
	var wet_v := 0.0
	var dry_v := 0.0
	var m := 3.0
	for k in 500:
		w.vitals.restore()
		if k > 60:
			m = minf(m + 1.5 * 0.05, 20.0)
		var before: Vector3 = cr["pos"]
		var s0 := Creatures.shore_at(cr, before.x, before.z)
		cs.advance(0.05, inland(sd, m))
		var after: Vector3 = cr["pos"]
		var s1 := Creatures.shore_at(cr, after.x, after.z)
		var v := Vector2(after.x - before.x, after.z - before.z).length() / 0.05
		if cr["state"] == &"chase":
			far_land = maxf(far_land, s1)
			if s0 <= 0.25:
				wet_v = maxf(wet_v, v)
			elif s0 > 0.3:
				dry_v = maxf(dry_v, v)
	print("METRIC verfolgung: bis %.2f m vom Wasser, Tempo Wasser %.2f, Land %.2f, danach %s" % [far_land, wet_v, dry_v, cr["state"]])
	check("T332 Verfolgung an Land endet nach 6 +- 0,5 m, dann heim", far_land >= 5.5 and far_land <= 6.5 and cr["state"] in [&"return", &"rest"], "%.2f %s" % [far_land, cr["state"]])
	check("T332 Tempo: Wasser 4,0 +- 0,2, Land 1,0 +- 0,1 (Moor)", absf(wet_v - 4.0) <= 0.2 and absf(dry_v - 1.0) <= 0.1, "%.2f / %.2f" % [wet_v, dry_v])
	var h: Vector3 = cr["home"]
	var swim := bitten(i, Vector3(h.x + 0.5, h.y, h.z))
	p.riding = 999
	var boat := bitten(i, Vector3(h.x + 0.5, h.y, h.z))
	p.riding = -1
	check("T332 Boot ueber der Echse: kein Treffer; schwimmend: Treffer", swim and not boat, "schwimmend %s, Boot %s" % [swim, boat])

## Bild mit gegen ohne Kreaturen: Zahl der Pixel und davon die roten (Rachen).
func pixels(name := "") -> Array:
	cs.visible = true
	cs._sync()
	for b in cs._bars:
		b.visible = false
	var a: Image = await still()
	cs.visible = false
	var o: Image = await still()
	cs.visible = true
	if name != "":
		a.save_png(ProjectSettings.globalize_path("res://renders/%s.png" % name))
	var n := 0
	var red := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := o.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
				if u.r > u.g * 1.7 and u.r > 0.25:
					red += 1
	return [n, red]

func stage(i: int, sd: Array, dist: float, high: float, turn := PI / 2) -> void:
	var cr := only(i)
	for a in [w.wildlife, w.livestock, w.ponies]:
		if a != null:
			a.visible = false
	w.hand.select(&"")
	w.vitals.restore()
	var h: Vector3 = cr["home"]
	var d: Vector2 = sd[0]
	cr["yaw"] = d.angle() + turn   # PI/2: Flanke zum Betrachter, 0: Kopf zum Betrachter
	var q := Vector2(h.x, h.z) + d * dist
	p.position = Vector3(q.x, maxf(w.terrain.height_at(q.x, q.y), w.terrain.water_surface_at(h.x, h.z)) + high, q.y)
	p.velocity = Vector3.ZERO
	look(Vector3(h.x, w.terrain.water_surface_at(h.x, h.z), h.z))
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000:
		p.position.y = maxf(w.terrain.height_at(q.x, q.y), w.terrain.water_surface_at(h.x, h.z)) + high
		p.velocity = Vector3.ZERO
		await process_frame
	w.ui._flash_t = 0.0
	w.ui.visible = false
	w.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0

func unstage() -> void:
	w.process_mode = Node.PROCESS_MODE_INHERIT
	Engine.time_scale = 1.0
	w.ui.visible = true

func lurk(i: int, sd: Array) -> void:
	await stage(i, sd, 4.0, 1.0)
	var cr: Dictionary = cs.list[i]
	var sunk: Array = await pixels("132_echse_lauert")
	var home: Vector3 = cr["pos"]
	cr["pos"] = Vector3(home.x, w.terrain.water_surface_at(home.x, home.z) + 0.15, home.z)   # aufgetaucht: ganz ueber dem Wasser (volles Netz)
	var out: Array = await pixels("132_echse_aufgetaucht")
	cr["pos"] = home
	var share := float(sunk[0]) / maxf(float(out[0]), 1.0)
	print("METRIC lauern: %d Pixel getaucht, %d aufgetaucht = %.0f %%" % [sunk[0], out[0], share * 100.0])
	check("T332 getaucht: sichtbar <= 15 % (und nicht unsichtbar)", out[0] >= 2000 and sunk[0] >= 20 and share <= 0.15, "%.1f %%" % (share * 100.0))
	unstage()

func mouth(i: int, sd: Array) -> void:
	await stage(i, sd, 3.0, 1.4, 0.45)
	var cr: Dictionary = cs.list[i]
	var home: Vector3 = cr["pos"]
	cr["pos"] = Vector3(home.x, w.terrain.water_surface_at(home.x, home.z) + 0.15, home.z)
	var shut: Array = await pixels()
	cr["state"] = &"chase"
	cr["atk"] = &"windup"
	var open: Array = await pixels("132_echse_maul")
	cr["atk"] = &""
	cr["state"] = &"rest"
	cr["pos"] = home
	check("T332 Vorwarnung im Bild: Maul auf zeigt den roten Rachen", open[1] >= 150 and open[1] >= 4 * shut[1] + 100, "rot %d -> %d" % [shut[1], open[1]])
	unstage()

func loot(i: int, sd: Array) -> void:
	var cr := only(i)
	w.hand.owned[&"axe"] = true
	w.hand.force_captured = true
	w.hand.select(&"axe")
	await frames(3)
	var h: Vector3 = cr["home"]
	var d: Vector2 = sd[0]
	cr["hp"] = 2.0
	var q := Vector2(h.x, h.z) + d * 1.8
	var t0 := Time.get_ticks_msec()
	while cr["state"] != &"dead" and Time.get_ticks_msec() - t0 < 20000:
		p.position = Vector3(q.x, maxf(w.terrain.height_at(q.x, q.y), w.terrain.water_surface_at(h.x, h.z) - 0.4), q.y)
		p.velocity = Vector3.ZERO
		look((cr["pos"] as Vector3) + Vector3(0, 0.3, 0))
		await frames(3)
		await click()
		for k in 20:
			await process_frame
	var inv0: int = w.inventory.count(&"lizard_skin")
	var t1 := Time.get_ticks_msec()
	while w.loot.visible_drops().is_empty() and Time.get_ticks_msec() - t1 < 20000:
		await process_frame
	var drops: Array = w.loot.visible_drops()
	if not drops.is_empty():
		var l: Vector3 = drops[-1]["pos"]
		p.position = Vector3(l.x + 0.8, l.y, l.z)
		p.velocity = Vector3.ZERO
		look(l)
		await frames(3)
		await key_e()
		await frames(3)
	check("T332 erlegt (Mausklick), Beute Echsenhaut mit E", cr["state"] == &"dead" and w.inventory.count(&"lizard_skin") - inv0 == 1, "%s, %d" % [cr["state"], w.inventory.count(&"lizard_skin") - inv0])
