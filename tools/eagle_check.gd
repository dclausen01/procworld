extends SceneTree

## T333: Klippenadler im Spiel (Welt Seed 1, Felsinsel): Vorkommen ueber Klippen, Flughoehe 60 s, Sturz (Schrei-Meldung im Bild, 1,0 s, 2 Schaden, 1,5 s am
## Boden), Fluegel angelegt (Bild), Axt per Maustaste (Luft nie, Boden ja), Bogen in der Luft, Dach schuetzt, Gleitflug (Sinkrate x2 fuer 3 s), Beute mit E.
## Hub-Seite: procworld-server/tools/eagle_test.py. Gegenprobe: am Stand ohne T333 gibt es die Art nicht (rot).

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

const DT := 1.0 / 60.0

func eagles() -> Array:
	var out := []
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"eagle":
			out.append(i)
	return out

func over(cr: Dictionary) -> float:
	var at: Vector3 = cr["pos"]
	return at.y - w.terrain.height_at(at.x, at.z)

func slope(x: float, z: float) -> float:
	return Vector2(w.terrain.height_at(x + 3.0, z) - w.terrain.height_at(x - 3.0, z), w.terrain.height_at(x, z + 3.0) - w.terrain.height_at(x, z - 3.0)).length() / 6.0

## Nur Adler i lebt, kreist in der Hoehe, darf sofort stuerzen.
func only(i: int) -> Dictionary:
	for j in cs.list.size():
		if j != i:
			cs.list[j]["state"] = &"dead"
			cs.list[j]["respawn"] = 1e9
	var cr: Dictionary = cs.list[i]
	cr["state"] = &"patrol"
	cr["atk"] = &""
	cr["dcd"] = 0.0
	cr["hp"] = Creatures.max_hp(cr)
	var h: Vector3 = cr["home"]
	cr["orb"] = 0.0
	var at := Vector2(h.x + Creatures.EA_ORBIT, h.z)
	cr["alt"] = 32.0
	cr["pos"] = Vector3(at.x, cs.eagle_y(cr, at.x, at.y, 32.0), at.y)
	cs._sync()
	return cr

func safe() -> void:
	w.vitals.restore()
	w.vitals.invuln = 0.0

func put(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO

## Schritte, bis cr in Phase `atk` ist (hoechstens `secs`); true = erreicht.
func until(cr: Dictionary, atk: StringName, at: Vector3, secs := 8.0) -> bool:
	for k in roundi(secs / DT):
		if cr["atk"] == atk:
			return true
		safe()
		cs.advance(DT, at)
	return cr["atk"] == atk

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
	check("T333 Heimatinsel: keine Adler", eagles().is_empty())
	var seg := Vector2i(99, 99)
	for i in range(-3, 4):
		for j in range(-3, 4):
			if seg.x == 99 and w.segments.island_type(Vector2i(i, j)) == &"fels":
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
	for a in [w.wildlife, w.livestock, w.ponies]:
		if a != null:
			a.visible = false
			a.set_process(false)
	var ids := eagles()
	var homes: Array = ids.map(func(j): return Vector2(cs.list[j]["home"].x, cs.list[j]["home"].z))
	var steep: Array = homes.map(func(h):
		var m := 0.0
		for k in 32:
			var d := Vector2.from_angle(TAU * k / 32.0)
			m = maxf(m, slope(h.x + d.x * 21.0, h.y + d.y * 21.0))
		return snappedf(m, 0.01))
	var all: Array = []
	for k in 400:
		var q := Vector2.from_angle(k * 2.4) * sqrt(k / 400.0) * 500.0
		if w.terrain.above_water_at(q.x, q.y) > 2.0:
			all.append(slope(q.x, q.y))
	all.sort()
	var near_min := 1e9
	for x in homes.size():
		for y in range(x + 1, homes.size()):
			near_min = minf(near_min, homes[x].distance_to(homes[y]))
	print("METRIC fels %s: %d Adler, Steigung an der Klippe %s (Insel-Median %.2f), Abstand >= %.0f m" % [str(seg), ids.size(), str(steep), all[all.size() / 2], near_min])
	check("T333 Felsinsel: 7-8 Adler (T549) ueber Klippen, >= 45 m auseinander", ids.size() >= 7 and ids.size() <= 8 and near_min >= 45.0 and steep.all(func(s): return s > all[all.size() * 3 / 4]), str(steep))
	var i: int = ids[0]
	band(i)
	await dive(i)
	await wings(i)
	await axe(i)
	await shoot(i)
	roof(i)
	await glide(i)
	await loot(i)
	print("ZUSAMMENFASSUNG ", fails, " Fehler (", Time.get_ticks_msec() / 1000, " s)")
	quit(1 if fails > 0 else 0)

## Flachster Standplatz 4-18 m um die Klippe (auf der Felswand selbst steht niemand).
func spot(cr: Dictionary) -> Vector3:
	var h: Vector3 = cr["home"]
	var best := Vector2(h.x + 6.0, h.z)
	var flat := 1e9
	for r in [4.0, 6.0, 9.0, 12.0, 15.0, 18.0]:
		for k in 24:
			var q := Vector2(h.x, h.z) + Vector2.from_angle(TAU * k / 24.0) * float(r)
			if slope(q.x, q.y) < flat and w.terrain.above_water_at(q.x, q.y) > 0.5:
				flat = slope(q.x, q.y)
				best = q
	return ground(best.x, best.y)

func band(i: int) -> void:
	var cr := only(i)
	var h: Vector3 = cr["home"]
	var far := ground(h.x + 60.0, h.z)
	var lo := 1e9
	var hi := -1e9
	var path := 0.0
	var dived := false
	for k in 3600:
		var before: Vector3 = cr["pos"]
		cs.advance(DT, far)
		var after: Vector3 = cr["pos"]
		path += Vector2(after.x - before.x, after.z - before.z).length()
		lo = minf(lo, over(cr))
		hi = maxf(hi, over(cr))
		dived = dived or cr["atk"] != &""
	print("METRIC kreisen 60 s: Hoehe %.2f..%.2f m ueber Grund, Tempo %.2f m/s" % [lo, hi, path / 60.0])
	check("T333 60 s: 25-40 m ueber Grund, 9 m/s, ohne Sturz bei 48 m Abstand", lo >= 25.0 and hi <= 40.0 and absf(path / 60.0 - 9.0) <= 0.3 and not dived, "%.2f..%.2f %.2f" % [lo, hi, path / 60.0])

func dive(i: int) -> void:
	var cr := only(i)
	var at := spot(cr)
	put(at)
	look(cr["pos"])
	w.ui._flash_t = 0.0
	await frames(2)
	safe()
	var t_warn := -1.0
	var t_dive := -1.0
	var t_hit := -1.0
	var t_ground := -1.0
	var t_rise := -1.0
	var lost := 0
	var msg := ""
	var n := 0
	for k in 600:
		var t := k * DT
		var q0: int = w.vitals.quarters
		cs.advance(DT, p.position)
		if w.vitals.quarters < q0:
			lost += q0 - w.vitals.quarters
			t_hit = t
		var atk: StringName = cr["atk"]
		if atk == &"windup" and t_warn < 0.0:
			t_warn = t
			msg = w.ui._flash
			w.ui._flash_t = 30.0   # llvmpipe: die Meldung liefe sonst vor dem Bild ab
			w.ui.queue_redraw()
			var with_msg: Image = await still(4)
			with_msg.save_png(ProjectSettings.globalize_path("res://renders/133_adler_schrei.png"))
			w.ui._flash_t = 0.0
			w.ui.queue_redraw()
			var without: Image = await still(4)
			n = diff_count(with_msg, without, Rect2i(8, 50, 420, 30))   # important-Meldungen stehen oben links
		elif atk == &"dive" and t_dive < 0.0:
			t_dive = t
		elif atk == &"ground" and t_ground < 0.0:
			t_ground = t
		elif atk == &"rise" and t_rise < 0.0:
			t_rise = t
			break
	print("METRIC sturz: Schrei %.2f s vor dem Sturz, Treffer %.2f s nach Sturzbeginn, %d Viertel verloren, am Boden %.2f s; Meldung %d Pixel" % [t_dive - t_warn, t_hit - t_dive, lost, t_rise - t_ground, n])
	check("T333 Schrei: Meldung steht im Bild", msg == Creatures.SCREECH_MSG and n > 300, "'%s', %d" % [msg, n])
	check("T333 Vorwarnung 1,0 +- 0,1 s, dann Treffer mit 2 Herzen Schaden", absf(t_dive - t_warn - 1.0) <= 0.1 and t_hit > t_dive and lost == 8, "%.2f s, %d" % [t_dive - t_warn, lost])
	check("T333 am Boden 1,5 +- 0,1 s, dann steigt er wieder", absf(t_rise - t_ground - 1.5) <= 0.1 and until(cr, &"", ground(at.x + 60.0, at.z)) and over(cr) >= 25.0, "%.2f s, %.1f m" % [t_rise - t_ground, over(cr)])

func diff_count(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, mini(r.end.y, a.get_height())):
		for x in range(r.position.x, mini(r.end.x, a.get_width())):
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

## Breite (Pixel) des Adlers im Bild: mit gegen ohne Kreaturen.
func width(name: String) -> Array:
	cs._sync()
	for b in cs._bars:
		b.visible = false
	var a: Image = await still()
	cs.visible = false
	var o: Image = await still()
	cs.visible = true
	a.save_png(ProjectSettings.globalize_path("res://renders/%s.png" % name))
	var x0 := 99999
	var x1 := -1
	var n := 0
	for y in range(100, 620):
		for x in range(100, 1000):
			var u := a.get_pixel(x, y)
			var v := o.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
	return [maxi(x1 - x0 + 1, 0), n]

func wings(i: int) -> void:
	var cr := only(i)
	var at := spot(cr) + Vector3(0, 80, 0)   # freier Himmel (kein Baum im Bild); die Welt steht, niemand faellt
	put(at)
	var eye: Vector3 = at + Vector3(0, p.eye_height, 0)
	cr["pos"] = eye + Vector3(-5.0, 3.0, 0)   # 6 m vor dem Spieler, Kopf zu ihm
	cr["yaw"] = 0.0
	look(cr["pos"])
	w.hand.select(&"")
	w.ui.visible = false
	w.process_mode = Node.PROCESS_MODE_DISABLED
	var spread: Array = await width("133_adler_kreist")
	cr["atk"] = &"dive"
	var fold: Array = await width("133_adler_sturz")
	cr["atk"] = &""
	w.process_mode = Node.PROCESS_MODE_INHERIT
	w.ui.visible = true
	print("METRIC fluegel: ausgebreitet %d Pixel breit (%d Pixel), angelegt %d (%d)" % [spread[0], spread[1], fold[0], fold[1]])
	check("T333 Vorwarnung im Bild: im Sturz sind die Fluegel angelegt (Breite hoechstens 1/2)", spread[0] >= 150 and fold[1] >= 500 and fold[0] * 2 <= spread[0], "%d -> %d" % [spread[0], fold[0]])

func axe(i: int) -> void:
	w.hand.owned[&"axe"] = true
	w.hand.force_captured = true
	w.hand.select(&"axe")
	await frames(3)
	var cr := only(i)
	var h: Vector3 = cr["pos"]
	put(ground(h.x, h.z))   # senkrecht darunter
	look(cr["pos"])
	var hp0: float = cr["hp"]
	for k in 3:
		await click()
		for f in 45:
			await process_frame
	var air: float = hp0 - float(cr["hp"])
	var at := spot(cr)
	put(at)
	var down := until(cr, &"ground", p.position)
	look(cr["pos"] + Vector3(0, 0.3, 0))
	await frames(2)
	await click()
	await frames(5)
	var on: float = hp0 - float(cr["hp"])
	check("T333 Axt: in der Luft nie, am Boden zaehlt der Hieb", air == 0.0 and down and on >= 1.0, "Luft %.1f, Boden %.1f" % [air, on])

func shoot(i: int) -> void:
	w.hand.owned[&"bow"] = true
	w.inventory.items[&"arrow"] = 30
	w.hand.select(&"bow")
	await frames(3)
	var cr := only(i)
	var at := spot(cr)
	put(at)
	var side := Vector3.ZERO
	var lowest := 1e9
	for k in 16:   # Schussrichtung ohne Fels im Weg
		var d := Vector3(cos(TAU * k / 16.0), 0, sin(TAU * k / 16.0))
		var rise := -1e9
		for m in range(2, 17, 2):
			rise = maxf(rise, w.terrain.height_at(at.x + d.x * m, at.z + d.z * m) - at.y - m * 1.9)
		if rise < lowest:
			lowest = rise
			side = d
	cr["pos"] = at + side * 14.0 + Vector3(0, 27.0, 0)   # steht in der Luft (kein Schritt): echter Schuss schraeg hinauf
	cr["alt"] = over(cr)
	cs._sync()
	var hp0: float = cr["hp"]
	var shots := 0
	var eye: Vector3 = at + Vector3(0, p.eye_height + 0.05, 0)
	var aim: Vector3 = cr["pos"] + Vector3(0, 0.3, 0)
	var drop := 0.0   # Vorhalt: Fallweg bei voller Spannung
	for k in 8:
		var secs := (aim + Vector3(0, drop, 0) - eye).length() / Bow.SPEED
		drop = 0.5 * Bow.ARROW_G * secs * secs
	for lift in [drop, drop - 0.5, drop + 0.5, drop - 1.0, drop + 1.0]:
		put(at)
		look(aim + Vector3(0, lift, 0))
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = true
		ev.position = root.get_visible_rect().size * 0.5
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		var t0 := Time.get_ticks_msec()
		while w.bow.draw_frac() < 1.0 and Time.get_ticks_msec() - t0 < 15000:   # halten, bis voll gespannt
			await process_frame
		var up := ev.duplicate()
		up.pressed = false
		Input.parse_input_event(up)
		Input.flush_buffered_events()
		shots += 1
		t0 = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 8000 and float(cr["hp"]) >= hp0:
			await process_frame
		if float(cr["hp"]) < hp0:
			break
	print("METRIC bogen: nach %d Schuss aus %.0f m Leben %.1f -> %.1f, Hoehe %.1f m, Pfeile uebrig %d, zuletzt %s" % [shots, p.position.distance_to(cr["pos"]), hp0, cr["hp"], over(cr), w.inventory.count(&"arrow"), str(w.bow.log.slice(-2))])
	check("T333 Bogen trifft den Adler in der Luft", float(cr["hp"]) < hp0 and cr["pos"].y - p.position.y >= 25.0, "%.1f -> %.1f" % [hp0, cr["hp"]])

func roof(i: int) -> void:
	var cr := only(i)
	var at := spot(cr)
	put(at)
	var pieces: Array[Dictionary] = [{"uid": 901, "id": &"ceiling", "pos": Vector3(at.x, at.y + 3.0, at.z), "rot": 0, "supported": true}]
	w.builder.restore(pieces, 902)
	var seen := false
	for k in 1800:
		safe()
		cs.advance(DT, p.position)
		seen = seen or cr["atk"] != &""
	var roofed := cs.player_roofed(p.position)
	var none: Array[Dictionary] = []
	w.builder.restore(none, 903)
	var free := until(cr, &"windup", p.position, 30.0)
	only(i)
	until(cr, &"windup", p.position, 30.0)
	w.builder.restore(pieces, 904)   # Dach kommt waehrend des Schreis
	var late := not until(cr, &"dive", p.position, 4.0)
	w.builder.restore(none, 905)
	check("T333 unter einer Decke 30 s kein Sturz (ohne Decke schon); Decke beim Schrei bricht ab", roofed and not seen and free and late, "%s %s %s %s" % [roofed, seen, free, late])

func glide(i: int) -> void:
	w.hand.select(&"")
	var cr := only(i)
	var h: Vector3 = cr["home"]
	var best_yaw := 0.0
	var low := 1e9
	for k in 16:   # Richtung mit dem tiefsten Gelaende voraus
		var y := TAU * k / 16.0
		var top := -1e9
		for m in range(0, 110, 10):
			top = maxf(top, w.terrain.height_at(h.x - sin(y) * m, h.z - cos(y) * m))
		if top < low:
			low = top
			best_yaw = y
	p.position = Vector3(h.x, maxf(maxf(low, w.terrain.height_at(h.x, h.z)) + 25.0, cr["pos"].y - 4.0), h.z)
	p.yaw = best_yaw
	p.pitch = 0.0
	p.start_glide()
	var t := 0.0
	var t_hit := -1.0
	var hist: Array = []
	var last := &"x"
	w.vitals.restore()
	while t < 9.0 and p.gliding:
		await physics_frame
		var dt := 1.0 / Engine.physics_ticks_per_second
		t += dt
		w.vitals.invuln = 0.0
		var q0: int = w.vitals.quarters
		cs.advance(dt, p.position)
		if cr["atk"] != last:
			last = cr["atk"]
			print("METRIC gleiten t=%.2f Phase '%s' Abstand %.1f Hoehe Adler %.1f Spieler %.1f" % [t, last, Vector2(cr["pos"].x - p.position.x, cr["pos"].z - p.position.z).length(), cr["pos"].y, p.position.y])
		if w.vitals.quarters < q0 and t_hit < 0.0:
			t_hit = t
			cr["dcd"] = 100.0
		hist.append([t, p.position.y, p.glide_sink])
	var rate := func(a: float, b: float) -> float:
		var sel := hist.filter(func(e): return e[0] >= a and e[0] <= b)
		return (sel[0][1] - sel[-1][1]) / (sel[-1][0] - sel[0][0]) if sel.size() > 10 else -1.0
	var before: float = rate.call(0.2, t_hit - 0.05)
	var hurt: float = rate.call(t_hit + 0.2, t_hit + 2.8)
	var after: float = rate.call(t_hit + 3.2, t_hit + 4.4)
	print("METRIC gleiten: Treffer nach %.2f s, Sinkrate vorher %.2f, danach %.2f, ab 3 s wieder %.2f m/s; fliegt noch %s" % [t_hit, before, hurt, after, p.gliding])
	check("T333 Gleitflieger: Treffer, Flug geht weiter, Sinkrate 3,0 fuer 3 s, dann 1,5", t_hit > 0.0 and absf(before - 1.5) <= 0.1 and absf(hurt - 3.0) <= 0.15 and absf(after - 1.5) <= 0.1, "%.2f / %.2f / %.2f" % [before, hurt, after])
	p.gliding = false

func loot(i: int) -> void:
	w.hand.select(&"axe")
	await frames(3)
	var cr := only(i)
	var at := spot(cr)
	put(at)
	cr["hp"] = 1.0
	until(cr, &"ground", p.position)
	look(cr["pos"] + Vector3(0, 0.3, 0))
	await frames(2)
	await click()
	await frames(5)
	var inv0: int = w.inventory.count(&"feather")
	var t0 := Time.get_ticks_msec()
	while w.loot.visible_drops().is_empty() and Time.get_ticks_msec() - t0 < 20000:
		await process_frame
	var drops: Array = w.loot.visible_drops()
	if not drops.is_empty():
		var l: Vector3 = drops[-1]["pos"]
		put(Vector3(l.x + 0.8, l.y, l.z))
		look(l)
		await frames(3)
		await key_e()
		await frames(3)
	check("T333 erlegt (Mausklick am Boden), Feder mit E", cr["state"] == &"dead" and w.inventory.count(&"feather") - inv0 == 1, "%s, %d" % [cr["state"], w.inventory.count(&"feather") - inv0])
