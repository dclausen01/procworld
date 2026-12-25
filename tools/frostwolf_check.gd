extends SceneTree

## T331: Frostwolf-Rudel im Spiel. Welt Seed 1: Nordinsel (1,-1) mit vier Rudeln (T549; Leitwolf + 3-4). Heulen, Flanke, Flucht nach dem Tod des Leitwolfs
## (echter Mausklick), Sicht am Tag, Treffer je Sekunde, Beute mit E, Bild. Hub-Seite: procworld-server/tools/frostwolf_test.py.
## Gegenprobe: am Stand ohne T331 gibt es die Arten nicht (rot).
const HOME := Vector2i(0, 0)
const NORTH := Vector2i(1, -1)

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

func of_kind(k: StringName, pid := -1) -> Array:
	var out := []
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == k and (pid < 0 or int(cs.list[i].get("pid", -1)) == pid):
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

func only(keep: Array) -> void:
	for i in cs.list.size():
		if keep.has(i):
			fresh(i)
			cs.list[i]["pos"] = cs.list[i]["home"]
			cs.list[i].erase("called")
			cs.list[i].erase("howled")
		else:
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9
	cs._sync()

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Punkt `dist` m von `from`, auf Land (Richtungen durchprobiert).
func land(from: Vector3, dist: float) -> Vector3:
	for k in 32:
		var a := TAU * k / 32.0
		var x := from.x + cos(a) * dist
		var z := from.z + sin(a) * dist
		if w.terrain.above_water_at(x, z) >= 1.0:
			return ground(x, z)
	return ground(from.x + dist, from.z)

func run(secs: float, at: Vector3) -> void:
	for k in roundi(secs / 0.05):
		w.vitals.restore()
		cs.advance(0.05, at)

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
	check("T331 Heimatinsel: keine Frostwoelfe", of_kind(&"alpha").is_empty() and of_kind(&"frostwolf").is_empty())
	w.segments.force_switch(NORTH)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	cs = w.creatures
	p = w.player
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	cs.set_process(false)
	cs.night = 0.0
	spawn()
	if of_kind(&"alpha").size() < 1 or of_kind(&"frostwolf", 0).size() < 3:
		print("RUDEL-CHECK ROT")
		quit(1)
		return
	await howl()
	sight()
	bites()
	await alpha_falls()
	await picture()
	print("ZUSAMMENFASSUNG ", fails, " Fehler (", Time.get_ticks_msec() / 1000, " s)")
	quit(1 if fails > 0 else 0)

func spawn() -> void:
	var rows := []
	var ok := true
	var alphas := of_kind(&"alpha")
	for pid in 4:
		var wolves := of_kind(&"frostwolf", pid)
		var lead := of_kind(&"alpha", pid)
		var spread := 0.0
		if lead.size() == 1:
			for j in wolves:
				spread = maxf(spread, flat(cs.list[j]["home"], cs.list[lead[0]]["home"]))
		rows.append("Rudel %d: %d + %d Leitwolf, Radius %.1f m" % [pid, wolves.size(), lead.size(), spread])
		ok = ok and wolves.size() >= 3 and wolves.size() <= 4 and lead.size() == 1 and spread <= 8.5
	var gap := 1e9 if alphas.size() == 4 else 0.0   # kleinster Abstand zweier Rudel
	for a in alphas.size():
		for c in a:
			gap = minf(gap, flat(cs.list[alphas[a]]["home"], cs.list[alphas[c]]["home"]))
	print("METRIC nord: %s, Abstand der Rudel %.0f m, Leitwolf %.1f Leben, Wolf %.1f" % ["; ".join(rows), gap, Creatures.max_hp(cs.list[alphas[0]]) if alphas.size() > 0 else 0.0, Creatures.max_hp(cs.list[of_kind(&"frostwolf")[0]]) if of_kind(&"frostwolf").size() > 0 else 0.0])
	check("T331 Nordinsel (1,-1): vier Rudel (T549) aus 3-4 Frostwoelfen + 1 Leitwolf", w.segments.island_type(NORTH) == &"nord" and alphas.size() == 4 and ok and gap >= 150.0, "; ".join(rows))
	var kinds := {}
	for e: Dictionary in cs.export_for_hub():
		if str(e.get("kind", "")) in ["alpha", "frostwolf"]:
			kinds[str(e["kind"])] = int(e.get("pid", -1)) >= 0 and str(e["grid"]).length() == Creatures.GRID_NG * Creatures.GRID_NG
	check("T331 Hub-Liste: Art, Rudelnummer und grosses Raster", kinds.get("alpha", false) and kinds.get("frostwolf", false), str(kinds))

func howl() -> void:
	var lead: int = of_kind(&"alpha", 0)[0]
	var wolves := of_kind(&"frostwolf", 0)
	only([lead] + wolves)
	var a: Dictionary = cs.list[lead]
	var at := land(a["home"], 12.0)
	var away := Vector2(a["home"].x - at.x, a["home"].z - at.z).normalized()
	# zwei Woelfe weit nach hinten: 59 m und 61 m vom Leitwolf (ausser Sicht, nur das Heulen erreicht sie)
	for pair in [[wolves[0], 59.0], [wolves[1], 61.0]]:
		var q: Vector3 = a["home"] + Vector3(away.x, 0, away.y) * float(pair[1])
		cs.list[pair[0]]["pos"] = ground(q.x, q.z)
		cs.list[pair[0]]["home"] = ground(q.x, q.z)
	var heard := []
	cs.howled.connect(func(i): heard.append(i))
	w.ui._flash_t = 0.0
	run(1.0, at)
	var st: Array = [cs.list[wolves[0]]["state"], cs.list[wolves[1]]["state"], cs.list[wolves[2]]["state"]]
	var d0 := flat(cs.list[wolves[0]]["pos"], at)
	run(2.0, at)
	var d1 := flat(cs.list[wolves[0]]["pos"], at)
	print("METRIC heulen: 59 m %s, 61 m %s, nah %s; der 59-m-Wolf %.0f -> %.0f m" % [st[0], st[1], st[2], d0, d1])
	check("T331 Heulen: 59 m und das nahe Rudel jagen in <= 1 s, 61 m nicht", heard == [lead] and st[0] == &"chase" and st[2] == &"chase" and st[1] != &"chase" and d1 < d0 - 3.0, "%s, Heuler %s" % [str(st), str(heard)])
	p.position = at + Vector3(0, 0.05, 0)
	look(a["pos"] + Vector3(0, 0.8, 0))
	var with_msg: Image = await still()
	var msg: String = w.ui._flash
	w.ui._flash_t = 0.0
	w.ui.queue_redraw()
	var without: Image = await still()
	var n := 0
	for y in with_msg.get_height():
		for x in range(with_msg.get_width() / 4, with_msg.get_width() * 3 / 4):
			var c1 := with_msg.get_pixel(x, y)
			var c2 := without.get_pixel(x, y)
			if absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b) > 0.5:
				n += 1
	check("T331 Heulen: Meldung steht im Bild", msg == Creatures.HOWL_MSG and n > 300, "'%s', %d Pixel" % [msg, n])
	for i in [wolves[0], wolves[1]]:
		cs.list[i]["home"] = cs.list[lead]["home"]

func sight() -> void:
	var lead: int = of_kind(&"alpha", 0)[0]
	var i: int = of_kind(&"frostwolf", 0)[0]
	var got := []
	for case in [[14.0, 0.0], [16.0, 0.0], [21.0, 1.0], [23.0, 1.0]]:
		only([i])
		for key in ["ch", "last_seen", "scent"]:   # T312: kein Nachsuchen aus dem vorigen Fall
			cs.list[i].erase(key)
		cs.list[i]["scent"] = -1.0
		cs.night = case[1]
		var c: Vector3 = cs.list[i]["home"]
		run(0.3, land(c, case[0]))
		got.append(cs.list[i]["state"] == &"chase")
	cs.night = 0.0
	check("T331 Sicht: tags 14 m ja, 16 m nein; nachts 21 ja, 23 nein", got == [true, false, true, false], str(got))

func bites() -> void:
	var lead: int = of_kind(&"alpha", 0)[0]
	var ids: Array = [lead] + of_kind(&"frostwolf", 0)
	only(ids)
	var at := land(cs.list[lead]["home"], 8.0)
	var hits: Array = []
	var clock := [0.0]
	var cb := func(_i, hurt: bool): if hurt: hits.append(clock[0])
	cs.attack_struck.connect(cb)
	var angles := []
	for k in 600:
		w.vitals.restore()
		w.vitals.invuln = 0.0   # die Unverwundbarkeit soll die Gruppenregel nicht verdecken
		clock[0] += 0.05
		cs.advance(0.05, at)
		var act := []
		for j in ids:
			if cs.list[j].get("role", &"") in [&"atk", &"flank"] and flat(cs.list[j]["pos"], at) < 8.0:
				var q: Vector3 = cs.list[j]["pos"]
				act.append(atan2(q.z - at.z, q.x - at.x))
		if act.size() >= 2 and k > 120:
			var m := 360.0
			for x in act.size():
				for y in range(x + 1, act.size()):
					m = minf(m, rad_to_deg(absf(angle_difference(act[x], act[y]))))
			angles.append(m)
	cs.attack_struck.disconnect(cb)
	var worst := 0
	for t: float in hits:
		worst = maxi(worst, hits.filter(func(u): return u >= t and u < t + 1.0).size())
	angles.sort()
	var med: float = angles[angles.size() / 2] if not angles.is_empty() else 0.0
	print("METRIC rudel %d Tiere, 30 s: %d Treffer, hoechstens %d je s; Winkelabstand Median %.0f Grad (%d Schritte)" % [ids.size(), hits.size(), worst, med, angles.size()])
	check("T331 Rudel gegen 1 Spieler: nie mehr als 2 Treffer je Sekunde", hits.size() >= 5 and worst <= 2, "%d, %d/s" % [hits.size(), worst])
	check("T331 Flanke: Winkelabstand im Rudel >= 90 Grad (Median)", med >= 90.0, "%.0f" % med)
	w.vitals.restore()

func alpha_falls() -> void:
	var lead: int = of_kind(&"alpha", 0)[0]
	var wolves := of_kind(&"frostwolf", 0)
	only([lead] + wolves)
	var a: Dictionary = cs.list[lead]
	w.hand.owned[&"axe"] = true
	w.hand.force_captured = true   # xvfb haelt keinen Mausmodus
	w.hand.select(&"axe")
	await frames(3)
	a["hp"] = 1.0
	var at := land(a["home"], 1.8)
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	look(a["pos"] + Vector3(0, 0.6, 0))
	await frames(3)
	await click()
	var t0 := Time.get_ticks_msec()
	while a["state"] != &"dead" and Time.get_ticks_msec() - t0 < 3000:
		await process_frame
	var st: Array = wolves.map(func(j): return cs.list[j]["state"])
	var d0: Array = wolves.map(func(j): return flat(cs.list[j]["pos"], at))
	var track := [d0]
	for s in 9:
		run(1.0, at)
		track.append(wolves.map(func(j): return flat(cs.list[j]["pos"], at)))
	var grow := true
	var gain := 1e9
	for j in wolves.size():
		for s in 9:
			grow = grow and track[s + 1][j] > track[s][j] - 0.01
		gain = minf(gain, track[9][j] - track[0][j])
	print("METRIC leitwolf tot: %s, Zustaende %s, Zuwachs in 9 s mindestens %.0f m" % [str(a["state"]), str(st), gain])
	check("T331 Leitwolf besiegt (Mausklick): die uebrigen fliehen, der Abstand waechst", a["state"] == &"dead" and st.all(func(s): return s == &"flee") and grow and gain > 15.0, "%.0f m" % gain)
	var inv0: int = w.inventory.count(&"frost_pelt")
	var t1 := Time.get_ticks_msec()
	while w.loot.visible_drops().is_empty() and Time.get_ticks_msec() - t1 < 20000:
		await process_frame
	var drops: Array = w.loot.visible_drops()
	if not drops.is_empty():
		var l: Vector3 = drops[-1]["pos"]
		p.position = ground(l.x + 1.0, l.z) + Vector3(0, 0.05, 0)
		p.velocity = Vector3.ZERO
		look(l)
		await frames(5)
		await key_e()
		await frames(5)
	check("T331 Beute Frostfell mit E", w.inventory.count(&"frost_pelt") - inv0 == 1, "%d" % (w.inventory.count(&"frost_pelt") - inv0))

## Pixel, die sich gegen dasselbe Bild ohne Kreaturen aendern.
func mask(a: Image, b: Image) -> Array:
	var n := 0
	var bright := 0.0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
				bright += (u.r + u.g + u.b) / 3.0
	return [n, bright / maxf(n, 1.0)]

func shoot(name: String) -> Array:
	cs.visible = true
	cs._sync()
	for b in cs._bars:
		b.visible = false
	var a: Image = await still()
	cs.visible = false
	var b2: Image = await still()
	cs.visible = true
	if name != "":
		a.save_png(ProjectSettings.globalize_path("res://renders/%s.png" % name))
	return mask(a, b2)

func picture() -> void:
	w.hand.select(&"")
	var lead: int = of_kind(&"alpha", 1)[0]
	var wolves := of_kind(&"frostwolf", 1)
	only([lead] + wolves)
	for anim in [w.water, w.wildlife, w.livestock, w.ponies]:
		if anim != null:
			anim.visible = false
	w.vitals.restore()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000:
		await process_frame
	w.ui._flash_t = 0.0
	w.ui.visible = false
	var c: Vector3 = cs.list[lead]["home"]
	var at := land(c, 9.0)
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	var fwd := Vector2(c.x - at.x, c.z - at.z).normalized()
	var side := Vector2(-fwd.y, fwd.x)
	var yaw := atan2(-fwd.y, -fwd.x)
	var all := [lead] + wolves
	for k in all.size():
		var off := (float(k) - (all.size() - 1) * 0.5) * 2.0
		var q := Vector2(c.x, c.z) + side * off
		cs.list[all[k]]["pos"] = ground(q.x, q.y)
		cs.list[all[k]]["yaw"] = yaw + 0.9   # schraeg: Koerperlaenge sichtbar
	look(c + Vector3(0, 0.6, 0))
	w.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0
	var pack: Array = await shoot("131_rudel")
	var one := []
	for k in [lead, wolves[0]]:
		for j in all:
			cs.list[j]["state"] = &"rest" if j == k else &"hidden"
		cs.list[k]["pos"] = ground(c.x, c.z)
		one.append(await shoot(""))
	print("METRIC bild: Rudel %d Pixel; allein aus 9 m Leitwolf %d, Frostwolf %d, Helligkeit %.2f" % [pack[0], one[0][0], one[1][0], one[1][1]])
	check("T331 Bild: Rudel sichtbar, Frostwolf hell (Frostweiss statt Schattenwolf-Dunkel)", pack[0] >= 4000 and one[1][0] >= 500 and one[1][1] > 0.4, "%d, Helligkeit %.2f" % [pack[0], one[1][1]])
	check("T331 Bild: der Leitwolf ist sichtbar groesser (>= 1,3 x Flaeche)", one[0][0] >= 1.3 * one[1][0], "%d gegen %d" % [one[0][0], one[1][0]])
	w.process_mode = Node.PROCESS_MODE_INHERIT
	Engine.time_scale = 1.0
