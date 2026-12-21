extends SceneTree

## T241: Explosivpfeile. Welt Seed 1337, echte Tasten und Maustasten: Rohstoffe aus dem Stein, Rezept ueber den Knopf im Panel, F schaltet um,
## Explosion (3 m, 4 Schaden) auf Boden und Wand, kein Schaden am Schuetzen, Blitz/Rauch im Bild. Hub und Mitspieler: tools/explosive_test.py.
## Gegenprobe: am Stand ohne T241 rot.

var fails := 0
var w: Node
var b: Node
var p: Node
var farm: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff_px(a: Image, c: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

## n Sekunden Ofenzeit in 0,1-s-Schritten ueber dieselbe Funktion, die _process aufruft.
func run(sec: float) -> void:
	var s := 0.0
	while s < sec - 0.0001:
		farm.advance(0.1, 0.0)
		s += 0.1

func st(uid: int) -> Dictionary:
	return b.piece_by_uid(uid)

func inv(m: StringName) -> int:
	return w.inventory.count(m)

## Ersten Platz in Ringen um c, an dem sich id setzen laesst: uid oder -1.
func put(id: StringName, c: Vector3) -> int:
	for r in range(3, 150, 4):
		for k in 24:
			var q := Vector2.from_angle(TAU * k / 24.0) * float(r)
			var pt := Vector3(c.x + q.x, 0.0, c.z + q.y)
			pt.y = w.terrain.height_at(pt.x, pt.z)
			if pt.y <= w.terrain.water_level + 0.5:
				continue
			if absf(w.terrain.height_at(pt.x, pt.z + 1.7) - pt.y) > 0.35 or absf(w.terrain.height_at(pt.x + 1.5, pt.z) - pt.y) > 0.5:
				continue   # ebener Platz: der Spieler soll 1,7 m davor auf gleicher Hoehe stehen
			var uid: int = b.place(id, pt, 0)
			if uid > 0:
				return uid
	return -1

func key(k: Key, shift := false) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.shift_pressed = shift
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(3)

func mouse(btn: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = down
	ev.position = root.get_visible_rect().size * 0.5
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func look(target: Vector3) -> void:
	var d: Vector3 = (target - (p.position + Vector3(0, p.eye_height, 0))).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, w.terrain.height_at(x, z), z)

func click_at(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = root.get_final_transform() * at
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func n_of(m: StringName) -> int:
	return int(w.inventory.count(m))

## Schuss mit vollem Zug auf den Bodenpunkt `aim` (mit Vorhalt fuer den Fall); liefert den Einschlag (oder INF).
func shoot(aim: Vector3, fly := true) -> Vector3:
	var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
	var d := Vector2(aim.x - eye.x, aim.z - eye.z).length()
	look(aim + Vector3(0, 0.5 * Bow.ARROW_G * pow(maxf(d - 0.4, 0.0) / Bow.SPEED, 2.0), 0))
	await frames(2)
	var before: int = w.hand.bow.log.size()
	mouse(MOUSE_BUTTON_LEFT, true)
	w.hand.bow.advance(1.5)
	mouse(MOUSE_BUTTON_LEFT, false)
	if fly:
		for s in 120:
			w.hand.bow.advance(1.0 / 60.0)
			if w.hand.bow.log.size() > before:
				break
	for e in w.hand.bow.log.slice(before):
		if e["what"] != "dodged":
			return e["pos"]
	return Vector3(INF, INF, INF)

func stand(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.reset_fall()

func wolf(i: int, at: Vector3) -> Dictionary:
	var cr: Dictionary = w.creatures.list[i]
	cr["isle"] = &"heimat"
	cr["var"] = 1
	cr["state"] = &"rest"
	cr["atk"] = &""
	cr["pos"] = at
	cr["home"] = at
	cr["hp"] = Creatures.max_hp(cr)
	cr.erase("prov")
	cr.erase("crowd")
	return cr

func flat_spot() -> Vector2:
	var t = w.terrain
	var best := Vector2.ZERO
	var rough := 1e9
	for k in 1500:
		var q := Vector2.from_angle(k * 2.399) * (10.0 + k * 0.4) + Vector2(p.position.x, p.position.z)
		var h: float = t.height_at(q.x, q.y)
		if h < t.water_level + 2.0:
			continue
		var r := 0.0
		for dz in [-8.0, -4.0, 0.0, 4.0, 8.0, 12.0]:
			for dx in [-6.0, 0.0, 6.0]:
				r = maxf(r, absf(t.height_at(q.x + dx, q.y + dz) - h))
		if r < rough:
			rough = r
			best = q
		if rough < 0.5:
			break
	return best

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	b = w.builder
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.wildlife.process_mode = Node.PROCESS_MODE_DISABLED
	var hand = w.hand
	var bow: Bow = hand.bow
	hand.force_captured = true
	hand.owned[&"bow"] = true
	if bow.get("explosive") == null:
		check("Explosivpfeile vorhanden", false, "alter Stand")

	# ---- Rohstoffe: echte Ernte aller Steine
	var g = w.gathering
	var stones := 0
	var got := {&"sulfur": 0, &"coal": 0}
	var seq := []
	for id in g.kinds.size():
		if g.kinds[id] != &"stone" or stones >= 2500:
			continue
		w.inventory.items = {}
		if g.harvest_id(id) < 0:
			continue
		stones += 1
		for m in got:
			got[m] += n_of(m)
		seq.append(g.mineral_for(id))
	var ps: float = 100.0 * got[&"sulfur"] / maxf(stones, 1)
	var pc: float = 100.0 * got[&"coal"] / maxf(stones, 1)
	# T469: 10 000 Steine mit festem Seed durch dieselbe Funktion (mineral_for) - die Welt hat nur ~2500 Steine
	var n_fake := 10000
	var base: int = g.kinds.size()
	var sd := 0x9e3779b97f4a7c15
	for i in n_fake:
		sd = (sd * 6364136223846793005 + 1442695040888963407) & 0x7fffffffffffffff
		g.kinds.append(&"stone")
		g.keys.append(sd >> 8)
	var f_s := 0
	var f_c := 0
	var f_o := 0
	for i in n_fake:
		var mm: StringName = g.mineral_for(base + i)
		if mm == &"sulfur":
			f_s += 1
		elif mm == &"coal":
			f_c += 1
		else:
			f_o += 1
	var fs: float = 100.0 * f_s / n_fake
	var fc: float = 100.0 * f_c / n_fake
	check("10 000 Steine (fester Seed): Schwefel 12 +- 1 %, Kohle 16 +- 1 %, Rest gleich 72 +- 1 %", absf(fs - 12.0) <= 1.0 and absf(fc - 16.0) <= 1.0 and absf(100.0 * f_o / n_fake - 72.0) <= 1.0, "Schwefel %.2f %%, Kohle %.2f %%, nichts %.2f %%" % [fs, fc, 100.0 * f_o / n_fake])
	for i in n_fake:
		g.kinds.remove_at(g.kinds.size() - 1)
		g.keys.remove_at(g.keys.size() - 1)
	check("Ernte der echten Welt: >= 2000 Steine, Schwefel 12 +- 1,5 %, Kohle 16 +- 1,5 %", stones >= 2000 and absf(ps - 12.0) <= 1.5 and absf(pc - 16.0) <= 1.5, "%d Steine: Schwefel %.2f %%, Kohle %.2f %%" % [stones, ps, pc])

	# ---- Rezept ueber den Knopf im Panel
	var spot := flat_spot()
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	stand(ground(spot.x, spot.y))
	await frames(3)
	var bench := -1
	for k in 24:
		var q := Vector2.from_angle(TAU * k / 24.0) * 7.0 + spot + Vector2(0, -10.0)
		bench = b.place(&"workbench", ground(q.x, q.y), 0)
		if bench > 0:
			break
	var bpos: Vector3 = b.piece_by_uid(bench)["pos"] if bench > 0 else ground(spot.x, spot.y)
	stand(bpos + Vector3(0, 0.3, 1.5))
	await frames(5)
	var craft := func() -> Button:
		w.ui.open_panel()
		await frames(6)
		return w.ui.find_child("ToolBtn_explosive", true, false) as Button
	var press := func(btn: Button) -> void:
		var sc: Node = btn.get_parent()
		while sc != null and not sc is ScrollContainer:
			sc = sc.get_parent()
		if sc != null:
			(sc as ScrollContainer).ensure_control_visible(btn)
			await frames(3)
		await click_at(btn.get_global_rect().get_center())
		await frames(4)
	w.inventory.items = {&"coal": 1, &"fiber": 2}
	var btn: Button = await craft.call()
	var reason: Label = w.ui.find_child("ToolReason_explosive", true, false) as Label
	var why := reason.text if reason != null else ""
	if btn != null:
		await press.call(btn)
	check("Rezept: ohne Schwefel Meldung, nichts verbraucht", btn != null and why.contains("Fehlt: Schwefel") and n_of(&"coal") == 1 and n_of(&"fiber") == 2 and n_of(&"explosive_arrow") == 0, "'%s'" % why)
	w.ui.close_panel()
	await frames(4)
	w.inventory.items = {&"sulfur": 1, &"coal": 1, &"fiber": 2}
	btn = await craft.call()
	if btn != null:
		await press.call(btn)
	check("Rezept (Klick auf den Knopf, Werkbank): 1 Schwefel + 1 Kohle + 2 Faser -> 4 Explosivpfeile", n_of(&"explosive_arrow") == 4 and n_of(&"sulfur") == 0 and n_of(&"coal") == 0 and n_of(&"fiber") == 0, "Pfeile %d" % n_of(&"explosive_arrow"))
	w.ui.close_panel()
	await frames(4)

	if bow.get("explosive") == null:   # alter Stand: ab hier fehlt alles
		print("EXPLOSIVE-CHECK ROT (%d Fehler)" % fails)
		quit(1)
		return
	# ---- F und HUD
	hand.select(&"bow")
	w.inventory.items = {&"arrow": 5, &"explosive_arrow": 2}
	await frames(8)
	var lab: Label = w.ui.get("_hand_label")
	var t0 := lab.text
	await key(KEY_F)
	await frames(8)
	var t1 := lab.text
	var a := await shot()
	lab.visible = false
	var c := await shot()
	lab.visible = true
	var lpx := diff_px(a, c)
	check("HUD: 'Normal', F -> 'Explosiv (2)' (im Bild)", t0.contains("F: Normal") and t1.contains("F: Explosiv (2)") and lpx >= 300, "'%s' -> '%s', %d Pixel" % [t0, t1, lpx])
	bow.set_process(false)
	var south := ground(spot.x, spot.y + 8.0)
	stand(south)
	var aim := ground(spot.x, spot.y - 2.0)
	var first := await shoot(aim)
	await frames(8)
	check("je Schuss 1 weniger, Anzeige 'Explosiv (1)'", n_of(&"explosive_arrow") == 1 and n_of(&"arrow") == 5 and lab.text.contains("Explosiv (1)"), "%d, '%s'" % [n_of(&"explosive_arrow"), lab.text])

	# ---- drei Woelfe neben dem Einschlag
	var cs = w.creatures
	var ids := []
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"wolf" and ids.size() < 3:
			ids.append(i)
		else:
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9
	check("drei Woelfe vorhanden, Einschlag gefunden", ids.size() == 3 and first.is_finite(), "%d, %s (Ziel %s)" % [ids.size(), str(first), str(aim)])
	if ids.size() == 3 and first.is_finite():
		var at := [ground(first.x - 1.5, first.z), ground(first.x + 2.8, first.z), ground(first.x, first.z - 5.0)]
		var wolves := []
		for k in 3:
			wolves.append(wolf(ids[k], at[k]))
		cs._sync()
		stand(south)
		var hp0 := Creatures.max_hp(wolves[0])
		var second := await shoot(aim)
		var lost := []
		var prov := []
		for k in 3:
			lost.append(snappedf(hp0 - float(wolves[k]["hp"]), 0.1))
			prov.append(wolves[k].has("prov") and (wolves[k]["prov"] as Vector2).distance_to(Vector2(second.x, second.z)) < 0.2)
		check("Einschlag neben drei Woelfen (1,5 / 2,8 / 5,0 m): Schaden 4 / 4 / 0", second.distance_to(first) < 0.2 and lost == [4.0, 4.0, 0.0], "%s, Einschlag %.2f m vom Probeschuss" % [str(lost), second.distance_to(first)])
		check("die Getroffenen sind gereizt und suchen an der Einschlagstelle (der dritte nicht)", prov == [true, true, false], str(prov))
		await frames(8)
		check("leer: zurueck auf 'Normal', der naechste Schuss nimmt einen normalen Pfeil", n_of(&"explosive_arrow") == 0 and not bow.get("explosive") and lab.text.contains("F: Normal"), "'%s'" % lab.text)
		await key(KEY_F)
		check("F ohne Explosivpfeile bleibt Normal", not bow.get("explosive"), "")
		var boom0 := bow.log.size()
		await shoot(aim)
		check("... und schiesst normal (keine Explosion, Pfeile 5 -> 4)", n_of(&"arrow") == 4 and bow.log.slice(boom0).all(func(e): return e["what"] != "blast"), "Pfeile %d" % n_of(&"arrow"))

		# ---- Wand: Explosion davor, dahinter nichts
		for k in 3:
			wolf(ids[k], ground(first.x + 40.0 + k, first.z))
		var wpos := ground(spot.x, spot.y)
		w.inventory.items = {&"wood": 60, &"arrow": 4, &"explosive_arrow": 2}
		var wall: int = b.place(&"wall", wpos, 0)
		if wall > 0:
			wpos = b.piece_by_uid(wall)["pos"]   # die Wand rastet ins Raster
		south = ground(wpos.x, wpos.z + 8.0)
		var behind := wolf(ids[0], ground(wpos.x, wpos.z - 1.2))
		var front := wolf(ids[1], ground(wpos.x + 1.5, wpos.z + 1.2))
		cs._sync()
		stand(south)
		await key(KEY_F)
		var pieces: int = b.pieces.size()
		var hit := await shoot(wpos + Vector3(0, 1.0, 0))
		var dz: float = hit.z - wpos.z
		check("Wand: Explosion an der Vorderseite, dahinter (1,2 m) 0 Schaden, davor 4", wall > 0 and dz > 0.05 and dz < 0.4 and snappedf(hp0 - float(behind["hp"]), 0.1) == 0.0 and snappedf(hp0 - float(front["hp"]), 0.1) == 4.0, "Einschlag %.2f m vor der Wandmitte, dahinter -%.1f, davor -%.1f" % [dz, hp0 - float(behind["hp"]), hp0 - float(front["hp"])])
		check("Modul unveraendert (keine Luecke)", b.pieces.size() == pieces and not b.piece_by_uid(wall).is_empty(), "%d -> %d" % [pieces, b.pieces.size()])
		b.remove(wall) if b.has_method("remove") else null

		# ---- Schuetze 2 m daneben, Bild
		cs.visible = false
		stand(south)
		var near := ground(south.x, south.z - 2.0)
		w.vitals.restore()
		w.vitals.invuln = 0.0
		var q0: int = w.vitals.quarters
		for e in bow.fx:
			(e["node"] as Node).queue_free()
		bow.fx.clear()
		w._hud_layer.visible = false
		look(near)
		var own := await shoot(near)
		look(near)
		# Pixel des Effekts = Bild mit und ohne die Explosionsknoten (unabhaengig von Wolkenschatten und Wetter)
		var fx_px := func() -> int:
			var nodes := bow.get_children().filter(func(n): return n.name.begins_with("Blast") or n.name.begins_with("@Node3D@Blast"))
			for e in bow.fx:
				if not nodes.has(e["node"]):
					nodes.append(e["node"])
			var x := await shot()
			for n in nodes:
				n.visible = false
			var y := await shot()
			for n in nodes:
				n.visible = true
			return diff_px(x, y)
		bow._fx_step(0.1)
		var pf: int = await fx_px.call()
		(await shot()).save_png("res://renders/t241_blitz.png")
		bow._fx_step(0.9)
		var psm: int = await fx_px.call()
		(await shot()).save_png("res://renders/t241_rauch.png")
		bow._fx_step(1.2)
		await frames(3)
		var pg: int = await fx_px.call()
		var left := bow.get_children().filter(func(n): return n is Node3D and n.find_child("Smoke", false, false) != null).size()
		var dist := Vector2(own.x - south.x, own.z - south.z).length()
		check("Schuetze %.1f m vom Einschlag: 0 Herzen Schaden" % dist, dist < 2.6 and w.vitals.quarters == q0, "Viertel %d -> %d" % [q0, w.vitals.quarters])
		check("Blitz im Bild, nach 1 s Rauch, nach 2,2 s weg", pf >= 20000 and psm >= 5000 and pg < psm / 10 and left == 0 and bow.fx.is_empty(), "Blitz %d, Rauch %d, danach %d Pixel, %d Effektknoten" % [pf, psm, pg, left])
	print("EXPLOSIVE-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
