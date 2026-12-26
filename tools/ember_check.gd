extends SceneTree

## T334: Glutgeist im Spiel (Welt Seed 1, Vulkaninsel): Vorkommen, Anflug, Aufgluehen (Meldung und Bild), Feuerflaeche, 4-m-Radius, Schild per Maustaste
## hilft nicht, Wasser 0,7 / 0,5 m, Leuchten bei Nacht, Regen loescht nach 20 s, Beute mit E, Schmelzofen (1 Glutstein = 20 Barren, T551). Hub: tools/ember_test.py.
## Gegenprobe: am Stand ohne T334 gibt es die Art nicht (rot).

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

func embers() -> Array:
	var out := []
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"ember":
			out.append(i)
	return out

func safe() -> void:
	w.vitals.restore()
	w.vitals.invuln = 0.0

func put(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO

## Nur Geist i lebt, ruht an `at`.
func only(i: int, at: Vector3) -> Dictionary:
	for j in cs.list.size():
		if j != i:
			cs.list[j]["state"] = &"dead"
			cs.list[j]["respawn"] = 1e9
	var cr: Dictionary = cs.list[i]
	cr["state"] = &"rest"
	cr["atk"] = &""
	cr["cd"] = 0.0
	cr["rain_t"] = 0.0
	cr["hp"] = Creatures.max_hp(cr)
	cr["home"] = at
	cr["pos"] = at
	cs._hover(cr)
	cr["home"] = cr["pos"]
	cs._sync()
	return cr

## Freie, flache, trockene Stelle: 9 m ringsum eben und ohne Wasser.
func open_spot() -> Vector2:
	var best := Vector2.ZERO
	var rough := 1e9
	for k in 900:
		var q := Vector2.from_angle(k * 2.4) * sqrt(k / 900.0) * 450.0
		var lo: float = w.terrain.height_at(q.x, q.y)
		var hi := lo
		if w.terrain.above_water_at(q.x, q.y) < 2.0:
			continue
		for m in 16:
			var o := q + Vector2.from_angle(TAU * m / 16.0) * 9.0
			var h: float = w.terrain.height_at(o.x, o.y)
			lo = minf(lo, h)
			hi = maxf(hi, h)
		if hi - lo < rough:
			rough = hi - lo
			best = q
	return best

## Ein Feuerstoss: Geist bei `at_ember`, Spieler bei `at_player`; gibt die verlorenen Viertel.
func stoss(i: int, at_ember: Vector3, at_player: Vector3) -> int:
	var cr := only(i, at_ember)
	put(at_player)
	cr["state"] = &"chase"
	cr["atk"] = &"windup"
	cr["at"] = 0.0
	safe()
	var q0: int = w.vitals.quarters
	for k in 90:
		cs.advance(DT, p.position)
	var lost: int = q0 - w.vitals.quarters
	safe()
	return lost

func mouse(button: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = down
	ev.position = root.get_visible_rect().size * 0.5
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func pix(a: Image, b: Image, r := Rect2i(0, 0, 1280, 720)) -> int:
	var n := 0
	for y in range(r.position.y, mini(r.end.y, a.get_height())):
		for x in range(r.position.x, mini(r.end.x, a.get_width())):
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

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
	check("T334 Heimatinsel: keine Glutgeister", embers().is_empty())
	var seg := Vector2i(99, 99)
	for i in range(-3, 4):
		for j in range(-3, 4):
			if seg.x == 99 and w.segments.island_type(Vector2i(i, j)) == &"vulkan":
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
	w.weather.force(&"clear")
	w.hand.force_captured = true
	var ids := embers()
	var near_min := 1e9
	for x in ids.size():
		for y in range(x + 1, ids.size()):
			near_min = minf(near_min, (cs.list[ids[x]]["pos"] as Vector3).distance_to(cs.list[ids[y]]["pos"]))
	print("METRIC vulkan %s: %d Glutgeister, Abstand >= %.0f m, Leben %.1f" % [str(seg), ids.size(), near_min, cs.list[ids[0]]["hp"] if not ids.is_empty() else 0.0])
	check("T334 Vulkaninsel: 13-14 Glutgeister (T549) mit 10 Leben, 0,5 m ueber Grund", ids.size() >= 13 and ids.size() <= 14 and ids.all(func(j): var c: Dictionary = cs.list[j]; return absf(float(c["hp"]) - 10.0) < 0.01 and absf(c["pos"].y - w.terrain.height_at(c["pos"].x, c["pos"].z) - 0.5) < 0.05), "%d" % ids.size())
	var i: int = ids[0]
	var s := open_spot()
	await approach(i, s)
	radius(i, s)
	await shield(i, s)
	water(i)
	await look_at_it(i, s)
	await rain(i, s)
	await furnace(s)
	print("ZUSAMMENFASSUNG ", fails, " Fehler (", Time.get_ticks_msec() / 1000, " s)")
	quit(1 if fails > 0 else 0)

func approach(i: int, s: Vector2) -> void:
	var at := ground(s.x, s.y)
	var cr := only(i, ground(s.x + 8.0, s.y))
	put(at)
	look(cr["pos"] + Vector3(0, 0.6, 0))
	await frames(2)
	safe()
	var x0: Vector3 = cr["pos"]
	for k in 60:
		cs.advance(DT, p.position)
	var speed := Vector2(cr["pos"].x - x0.x, cr["pos"].z - x0.z).length()
	var t_wind := -1.0
	var t_hit := -1.0
	var lost := 0
	var msg := ""
	var n_msg := 0
	for k in 600:
		var q0: int = w.vitals.quarters
		cs.advance(DT, p.position)
		if cr["atk"] == &"windup" and t_wind < 0.0:
			t_wind = k * DT
			msg = w.ui._flash
			w.ui._flash_t = 30.0
			w.ui.queue_redraw()
			var with_msg: Image = await still(4)
			w.ui._flash_t = 0.0
			w.ui.queue_redraw()
			var without: Image = await still(4)
			n_msg = pix(with_msg, without, Rect2i(8, 50, 520, 30))
		if w.vitals.quarters < q0:
			lost = q0 - w.vitals.quarters
			t_hit = k * DT
			break
	safe()
	print("METRIC anflug: %.2f m/s, Aufgluehen %.2f s, %d Viertel; Meldung %d Pixel" % [speed, t_hit - t_wind, lost, n_msg])
	check("T334 schwebt mit 2,0 m/s heran (ohne Vulkanfaktor)", absf(speed - 2.0) <= 0.1, "%.2f" % speed)
	check("T334 Vorwarnung 1,2 +- 0,1 s, dann 2 Herzen Schaden", absf(t_hit - t_wind - 1.2) <= 0.1 and lost == 8, "%.2f s, %d" % [t_hit - t_wind, lost])
	check("T334 Aufgluehen: Meldung steht im Bild", msg == Creatures.EM_HOT_MSG and n_msg > 300, "'%s', %d" % [msg, n_msg])

func radius(i: int, s: Vector2) -> void:
	var e := ground(s.x, s.y)
	var near := stoss(i, e, ground(s.x + 3.9, s.y))
	var far := stoss(i, e, ground(s.x + 4.2, s.y))
	check("T334 Radius 4 m: 3,9 m getroffen (2 Herzen), 4,2 m nicht", near == 8 and far == 0, "%d / %d" % [near, far])

func shield(i: int, s: Vector2) -> void:
	w.hand.owned[&"shield"] = true
	w.hand.select(&"shield")
	await frames(3)
	var e := ground(s.x + 2.0, s.y)
	var cr := only(i, e)
	put(ground(s.x, s.y))
	look(cr["pos"] + Vector3(0, 0.6, 0))
	mouse(MOUSE_BUTTON_RIGHT, true)
	var t0 := Time.get_ticks_msec()
	while not (w.hand.shield_up and cs.shield_up) and Time.get_ticks_msec() - t0 < 15000:
		await process_frame
	var up: bool = w.hand.shield_up and cs.shield_up
	var would: bool = Creatures.shield_blocks(true, p.yaw, p.position, cr["pos"])
	var lost := stoss(i, e, ground(s.x, s.y))
	mouse(MOUSE_BUTTON_RIGHT, false)
	await frames(3)
	check("T334 Schild oben (rechte Maustaste), frontal: trotzdem 2 Herzen", up and would and lost == 8, "oben %s, frontal %s, %d Viertel" % [up, would, lost])

## Stellen mit genau `depth` m Wasser (+-3 cm).
func water_spot(depth: float) -> Vector2:
	for k in 60000:
		var q := Vector2.from_angle(k * 2.4) * sqrt(k / 60000.0) * 530.0
		if absf(cs.water_depth(q.x, q.y) - depth) <= 0.03:
			return q
	return Vector2(INF, INF)

func water(i: int) -> void:
	var lost := []
	var deep := []
	for d in [0.7, 0.5]:
		var q := water_spot(d)
		if not q.is_finite():
			lost.append(-1)
			continue
		var at := ground(q.x, q.y)
		var e := Vector3(q.x + 3.0, at.y, q.y)
		var cr := only(i, e)
		cr["pos"] = Vector3(e.x, at.y + d + 0.5, e.z)   # ueber der Wasserlinie
		put(at)
		cr["state"] = &"chase"
		cr["atk"] = &"windup"
		cr["at"] = 0.0
		safe()
		var q0: int = w.vitals.quarters
		var here: Vector3 = p.position - Vector3(0, 0.05, 0)
		deep.append(snappedf(cs.wet_depth(here), 0.01))
		for k in 90:
			cs.advance(DT, here)
		lost.append(q0 - w.vitals.quarters)
		safe()
	print("METRIC wasser: Tiefe %s m -> verlorene Viertel %s" % [str(deep), str(lost)])
	check("T334 Wasser 0,7 m tief: 0; 0,5 m tief: 2 Herzen", lost == [0, 8], str(lost))

## Bild 134: Geist beim Aufgluehen, Feuerflaeche, Leuchten bei Nacht.
func look_at_it(i: int, s: Vector2) -> void:
	w.hand.select(&"")
	var cr := only(i, ground(s.x + 5.0, s.y))
	put(ground(s.x, s.y))
	look(cr["pos"] + Vector3(0, 0.2, 0))
	for b in cs._bars:
		b.visible = false
	w.ui.visible = false
	w.time_of_day.hour = 12.0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 4000:
		await process_frame
	w.process_mode = Node.PROCESS_MODE_DISABLED
	var calm: Image = await still()
	calm.save_png(ProjectSettings.globalize_path("res://renders/134_glutgeist_ruhig.png"))
	cr["atk"] = &"windup"
	cr["at"] = Creatures.EM_WINDUP_S
	cs._sync()
	var hot: Image = await still()
	hot.save_png(ProjectSettings.globalize_path("res://renders/134_glutgeist.png"))
	cr["atk"] = &""
	cs._sync()
	cs.burst_fire(cr["pos"])
	var fire: Image = await still()
	fire.save_png(ProjectSettings.globalize_path("res://renders/134_glutgeist_stoss.png"))
	cs.fx_step(0.0)
	cs.advance(Creatures.EM_FLASH_S + 0.1, Vector3(1e5, 0, 1e5))
	only(i, ground(s.x + 5.0, s.y))
	cs.visible = false
	var none: Image = await still()
	cs.visible = true
	var bright := func(img: Image) -> int:   # Pixel des Geistes (gegen das Bild ohne Kreaturen), die gelb-weiss statt orange sind
		var n := 0
		for yy in range(100, 620):
			for xx in range(340, 940):
				var c := img.get_pixel(xx, yy)
				var o := none.get_pixel(xx, yy)
				if absf(c.r - o.r) + absf(c.g - o.g) + absf(c.b - o.b) > 0.12 and c.r > 0.8 and c.g > 0.72:
					n += 1
		return n
	var b0: int = bright.call(calm)
	var b1: int = bright.call(hot)
	var disc := pix(fire, calm)
	print("METRIC bild: gluehend helle Pixel %d -> %d; Feuerflaeche %d Pixel" % [b0, b1, disc])
	check("T334 Aufgluehen im Bild: deutlich mehr helle Pixel", b1 >= b0 + 400 and b1 >= b0 * 3, "%d -> %d" % [b0, b1])
	check("T334 Feuerstoss im Bild: Flaeche sichtbar", disc >= 20000, "%d Pixel" % disc)
	# Leuchten bei Nacht: Boden unter dem Geist mit und ohne Lampe
	w.process_mode = Node.PROCESS_MODE_INHERIT
	w.time_of_day.hour = 0.5
	t0 = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000:
		await process_frame
	w.process_mode = Node.PROCESS_MODE_DISABLED
	cs._sync()
	var lit: Image = await still()
	lit.save_png(ProjectSettings.globalize_path("res://renders/134_glutgeist_nacht.png"))
	for l in cs._em_lights:
		l.visible = false
	var dark: Image = await still()
	var glow := pix(lit, dark)
	print("METRIC nacht: Lampe veraendert %d Pixel" % glow)
	check("T334 leuchtet: die Lampe erhellt bei Nacht den Boden", glow >= 20000, "%d" % glow)
	w.process_mode = Node.PROCESS_MODE_INHERIT
	w.time_of_day.hour = 12.0
	w.ui.visible = true

func rain(i: int, s: Vector2) -> void:
	var cr := only(i, ground(s.x + 6.0, s.y))
	put(ground(s.x - 40.0, s.y))
	w.weather.force(&"rain")
	await frames(3)
	var seen := cs.raining
	var t_dead := -1.0
	for k in 1500:
		cs.advance(DT, p.position)
		if cr["state"] == &"dead":
			t_dead = (k + 1) * DT
			break
	w.weather.force(&"clear")
	await frames(3)
	check("T334 im Regen nach 20 +- 1 s erloschen", seen and absf(t_dead - 20.0) <= 1.0, "%.2f s" % t_dead)
	var inv0: int = w.inventory.count(&"ember_stone")
	var t0 := Time.get_ticks_msec()
	while w.loot.visible_drops().is_empty() and Time.get_ticks_msec() - t0 < 20000:
		put(Vector3(cr["pos"].x + 1.0, w.terrain.height_at(cr["pos"].x + 1.0, cr["pos"].z), cr["pos"].z))
		await process_frame
	var drops: Array = w.loot.visible_drops()
	if not drops.is_empty():
		var l: Vector3 = drops[-1]["pos"]
		put(Vector3(l.x + 0.8, l.y, l.z))
		look(l)
		await frames(3)
		await key_e()
		await frames(3)
	check("T334 Beute Glutstein mit E", w.inventory.count(&"ember_stone") - inv0 == 1, "%d" % (w.inventory.count(&"ember_stone") - inv0))

func furnace(s: Vector2) -> void:
	var at := ground(s.x, s.y)
	var pieces: Array[Dictionary] = [{"uid": 801, "id": &"smelter", "pos": at + Vector3(0, 0, -1.6), "rot": 0, "supported": true}]
	w.builder.restore(pieces, 802)
	w.inventory.items[&"iron_ore"] = 15
	w.inventory.items[&"wood"] = 0
	w.inventory.items[&"peat"] = 0
	w.inventory.items[&"ember_stone"] = 1
	put(at)
	look(at + Vector3(0, 0.6, -1.6))
	await frames(4)
	await key_e()
	await frames(3)
	var pc: Dictionary = w.builder.piece_by_uid(801)
	var put_in := int(pc.get("in", 0))
	var ore: int = w.inventory.count(&"iron_ore")
	var stones: int = w.inventory.count(&"ember_stone")
	w.farm.on_taken(pc)
	print("METRIC ofen: %d Barren eingelegt mit 1 Glutstein (Erz 15 -> %d, Glutstein -> %d); beim Abbauen zurueck: Glutstein %d, Torf %d, Holz %d" % [put_in, ore, stones, w.inventory.count(&"ember_stone"), w.inventory.count(&"peat"), w.inventory.count(&"wood")])
	check("T334/T551 Ofen: 1 Glutstein fuellt den Ofen (5 Barren), 15 Restwaerme (zusammen 20); Abbau gibt Glutstein (nicht Torf) zurueck", put_in == 5 and int(pc.get("heat", 0)) == 15 and ore == 0 and stones == 0 and w.inventory.count(&"ember_stone") == 1 and w.inventory.count(&"peat") == 0 and w.inventory.count(&"wood") == 0, "%d" % put_in)
