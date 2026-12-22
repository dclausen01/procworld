extends SceneTree

## T322: Inselaufgaben. Welt Seed 1337: Nordinsel betreten (Angebot einmal), Abschuesse per Klick, Herz nur einmal je Spieler, zweite Nordinsel
## gibt die Frostsehne, gebaute Veredelung gibt Material, Kochen/Angeln, Koop-Meldung, Spielstand. Gegenprobe: am Stand ohne T322 rot.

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

func stand(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.reset_fall()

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
		for dz in range(-60, 13, 6):
			for dx in [-4.0, 0.0, 4.0]:
				r = maxf(r, absf(t.height_at(q.x + dx, q.y + dz) - h))
		if r < rough:
			rough = r
			best = q
		if rough < 1.0:
			break
	return best

func open_panel() -> void:
	w.ui.close_panel()
	await frames(2)
	w.ui.open_panel()
	await frames(6)

func press_button(name: String) -> bool:
	var btn: Button = w.ui.find_child(name, true, false) as Button
	if btn == null:
		return false
	var sc: Node = btn.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc != null:
		(sc as ScrollContainer).ensure_control_visible(btn)
		await frames(3)
	await click_at(btn.get_global_rect().get_center())
	await frames(4)
	return true

func text_of(name: String) -> String:
	var l: Label = w.ui.find_child(name, true, false) as Label
	return l.text if l != null else ""

var said: Array[String] = []

func go(ij: Vector2i) -> void:
	w.segments.force_switch(ij)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	for k in 60:   # die Welt prueft die Insel zweimal je Sekunde
		await frames(1)
		if w.island_quests.here == w.segments.cur_key():
			break
	await frames(3)
	print("INFO Insel %s %s nach %d s" % [w.segments.cur_key(), w.segments.island_type(ij), int(Time.get_ticks_msec() / 1000)])
	w.creatures.set_process(false)

func islands(isle: StringName, n: int) -> Array:
	var out := []
	for r in range(1, Segments.MAX_IJ + 1):
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				if maxi(absi(i), absi(j)) == r and w.segments.island_type(Vector2i(i, j)) == isle and out.size() < n:
					out.append(Vector2i(i, j))
	return out

## T505: Ueberfahrt wie im Spiel: der Nachbar wird im Hintergrund vorgebaut, der Wechsel uebernimmt ihn (cross_ahead, der Weg des Autopiloten).
## Dann drei Abschuesse; am Stand b3029 bleibt der Zaehler auf 0. Danach ueber einen zweiten Vorbau wieder weg.
func crossing() -> void:
	var sg = w.segments
	var to := Vector2i(99, 99)
	var from := Vector2i.ZERO
	for t: Vector2i in islands(&"nord", 99):
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if sg._in_grid(t - d) and to.x == 99:
				to = t
				from = t - d
	check("Vorbau: Nordinsel mit Nachbar gefunden", to.x != 99, "%s -> %s" % [from, to])
	if to.x == 99:
		return
	await go(from)
	var built := await cross(to)
	check("Vorbau: gewechselt, die Tiere stammen aus dem Vorbau", sg.cur == to and built, "%s" % sg.cur)
	var h0: int = w.vitals.max_hearts
	var seen := []
	for k in 3:
		kill(&"frostwolf")
		seen.append(count())
	check("Vorbau: Frostwoelfe zaehlen 1/3, 2/3, 3/3 (keiner doppelt)", seen == [1, 2, 3], str(seen))
	check("Vorbau: die Belohnung kommt, genau ein Herz", w.island_quests.current() != null and w.island_quests.current().done and w.vitals.max_hearts == h0 + 1, "%d -> %d" % [h0, w.vitals.max_hearts])
	await cross(from)
	await cross(to)
	kill(&"frostwolf")
	check("Vorbau: nach Hin- und Rueckfahrt bleibt die Aufgabe erledigt, kein zweites Herz", w.island_quests.current().done and w.vitals.max_hearts == h0 + 1, "%d" % w.vitals.max_hearts)

## Eine Ueberfahrt ueber den Vorbau; wahr, wenn die vorgebauten Tiere uebernommen wurden.
func cross(to: Vector2i) -> bool:
	var sg = w.segments
	var ahead: Vector2 = Vector2(to - sg.cur) * (sg.spacing * 0.5 + 600.0)
	var pre_cr: Object = null
	var t0 := Time.get_ticks_msec()
	var state := ""
	while state != "switched" and Time.get_ticks_msec() - t0 < 180000:
		sg.prepare_ahead(ahead)   # wie der Autopilot: der bestellte Vorbau bleibt, auch weit vor der Grenze
		if sg.pre.get("ij") == to and sg.pre.has("parts") and (sg.pre["parts"] as Dictionary).has("creatures") and sg._pre_ready():
			pre_cr = sg.pre["parts"]["creatures"]
		state = sg.cross_ahead(ahead)
		if state != "switched":
			await process_frame
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	for k in 90:
		await frames(1)
		if w.island_quests.here == sg.cur_key():
			break
	print("INFO Ueberfahrt nach %s: '%s' nach %.1f s" % [to, state, (Time.get_ticks_msec() - t0) / 1000.0])
	w.creatures.set_process(false)
	return pre_cr != null and pre_cr == w.creatures

## Toter Feind ohne Klick: ueber den echten Schadensweg (hit), damit hit_landed die Aufgabe speist.
func kill(kind: StringName) -> void:
	var cs = w.creatures
	cs.list.append({"kind": kind, "state": &"rest", "atk": &"", "pos": ground(p.position.x, p.position.z - 30.0), "home": Vector3.ZERO, "hp": 1.0, "isle": &"heimat", "var": 1, "yaw": 0.0, "respawn": 0.0, "flash": 0.0, "at": 0.0, "cd": 0.0})
	var i: int = cs.list.size() - 1
	cs._rebuild()
	cs.hit(i, 50.0, Vector3(INF, 0, INF), false, false)

func count() -> int:
	var lg = w.island_quests.current()
	return -1 if lg == null else (lg.steps()[0].get("amount", 1) if lg.done else lg.progress)

func _initialize() -> void:
	ToolGuard.watch(self, 1400.0)
	await process_frame
	Creatures.test_variant = 1
	Creatures.test_dodge = 0.0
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
	w._autosave_t = -1e12
	w.wildlife.process_mode = Node.PROCESS_MODE_DISABLED
	var iq = w.get("island_quests")
	if iq == null:
		check("Inselaufgaben vorhanden", false, "alter Stand: Herzen +0")
		print("ISLAND-QUEST-CHECK ROT (%d Fehler)" % fails)
		quit(1)
		return
	var hand = w.hand
	hand.force_captured = true
	for t: StringName in [&"axe", &"bow", &"shield"]:
		hand.owned[t] = true
	var offers := []
	iq.offered.connect(func(q): offers.append(q["id"]))
	await frames(40)
	if OS.get_cmdline_user_args().has("vorbau"):
		await crossing()
		print("ISLAND-QUEST-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
		return
	check("Heimat bietet keine Aufgabe", iq.current() == null and offers.is_empty(), str(offers))
	var nords := islands(&"nord", 2)
	check("Zwei Nordinseln in der Welt gefunden", nords.size() == 2, str(nords))
	var quest_label: Label = w.ui._quest_label

	# ---- Betreten: Angebot einmal, Karte im Bild
	await go(nords[0])
	check("Betreten der Nordinsel: Angebot 'insel_nord'", offers == [&"insel_nord"], str(offers))
	var with := await shot()
	var keep := quest_label.text
	w.ui.island_quests = null
	w.ui._sig = ""
	await frames(6)
	var without := await shot()
	w.ui.island_quests = iq
	await frames(6)
	with.save_png(OS.get_environment("TMPDIR") + "/quest.png")
	var r := Rect2i((root.get_final_transform() * quest_label.get_global_transform_with_canvas() * Rect2(0, 0, 420, 190)).abs()).intersection(Rect2i(Vector2i.ZERO, with.get_size()))
	var px := diff_px(with.get_region(r), without.get_region(r))
	check("... Aufgabenkarte zeigt sie im Bild", keep.contains("Inselaufgabe: Jagd im Eis") and keep.contains("Belohnung: ein Herz") and px >= 600, "%d Pixel" % px)
	# ---- kill: nur die richtige Art, erster Abschuss per Klick mit der Axt
	kill(&"wolf")
	check("Wolf zaehlt nicht fuer Frostwolf", count() == 0, str(count()))
	var cs = w.creatures
	for c in cs.list:
		c["state"] = &"dead"
		c["respawn"] = 1e9
	var spot := flat_spot()
	stand(ground(spot.x, spot.y))
	await frames(5)
	cs.list.append({"kind": &"frostwolf", "state": &"rest", "atk": &"", "pos": ground(spot.x, spot.y - 1.8), "home": ground(spot.x, spot.y - 1.8), "hp": 1.0, "isle": &"nord", "var": 1, "yaw": 0.0, "respawn": 0.0, "flash": 0.0, "at": 0.0, "cd": 0.0, "pid": 1})
	cs._rebuild()
	hand.select(&"axe")
	await frames(8)
	look(ground(spot.x, spot.y - 1.8) + Vector3(0, 0.5, 0))
	await click_at(root.get_visible_rect().size / 2.0)
	await frames(40)
	check("Frostwolf per Axthieb erlegt: 1/3", count() == 1, str(count()))
	var h0: int = w.vitals.max_hearts
	kill(&"alpha")
	check("Alphatier zaehlt zum Rudel: 2/3, noch kein Herz", count() == 2 and w.vitals.max_hearts == h0, str(count()))
	kill(&"frostwolf")
	check("3/3: genau ein Herz mehr", iq.current().done and w.vitals.max_hearts == h0 + 1, "%d -> %d" % [h0, w.vitals.max_hearts])
	kill(&"frostwolf")
	check("... weitere Abschuesse geben nichts", w.vitals.max_hearts == h0 + 1, str(w.vitals.max_hearts))

	# ---- zweite Nordinsel: eigene Aufgabe, Frostsehne statt Herz
	await go(nords[1])
	check("Zweite Nordinsel: eigene Aufgabe (0/3), Karte nennt die Frostsehne", offers.size() == 2 and count() == 0 and iq.text().contains("Frostsehne"), "%s '%s'" % [str(offers), iq.text()])
	for k in 3:
		kill(&"frostwolf")
	check("... Abschluss: Frostsehne gebaut und eingesetzt, kein zweites Herz", hand.built.has(&"frost_string") and hand.mod(&"frost_string") and hand.bow.frost and w.vitals.max_hearts == h0 + 1, str(hand.fitted.keys()))

	await go(nords[0])
	check("Zweites Betreten der ersten Nordinsel: kein neues Angebot, bleibt erledigt", offers.size() == 2 and iq.current().done, str(offers))

	# ---- gebaute Veredelung -> Material; craft und catch ueber die echten Wege
	hand.built[&"fletching"] = true
	var wald: Vector2i = islands(&"mischwald", 1)[0]
	await go(wald)
	w.inventory.items = {}
	for k in 2:
		var s2 := flat_spot()
		stand(ground(s2.x, s2.y))
		await frames(3)
		var fire := -1
		for t2 in 40:
			var q := s2 + Vector2.from_angle(t2 * 2.4) * (2.0 + t2 * 0.5)
			w.inventory.items.merge({&"wood": 9, &"gunpowder": 2, &"pot": 1}, true)
			fire = b.place(&"campfire", ground(q.x, q.y), 0)
			if fire > 0:
				var fp: Vector3 = b.piece_by_uid(fire)["pos"]
				b.place(&"pot", ground(fp.x, fp.z + 1.2), 0)
				stand(ground(fp.x, fp.z + 2.0))
				break
		w.weather.rain = 0.0
		await frames(5)
		w.inventory.items[&"water"] = 1
		w.inventory.items[&"mushroom"] = 1
		w.inventory.items[&"thyme"] = 2
		w.water_skin.craft(&"stew_thyme")
		w.cooking.advance(8.1)
		await frames(3)
	check("2 Kraeuter-Eintoepfe gekocht (schon gebaute Befiederung -> 4 Federn)", iq.current().done and n_of(&"feather") == 4, "%d, Federn %d" % [count(), n_of(&"feather")])
	var tropen: Vector2i = islands(&"tropen", 1)[0]
	await go(tropen)
	var fi = w.fishing
	hand.owned[&"fishnet"] = true
	hand.select(&"fishnet")
	await frames(3)
	for k in 5:
		fi.state = Fishing.S.FLOP
		fi.t = Fishing.FLOP_S
		fi.target = p.position + Vector3(0, 0, -3)
		fi.advance(0.02)
	check("5 Fische gefangen -> Echsengriff", iq.current().done and hand.built.has(&"lizard_grip"), "%d, %s" % [count(), str(hand.built.keys())])

	# ---- Koop: die Todesmeldung des Hubs zaehlt je Beteiligtem
	var fels: Vector2i = islands(&"fels", 1)[0]
	await go(fels)
	cs = w.creatures
	cs.list.append({"kind": &"eagle", "state": &"rest", "atk": &"", "pos": p.position + Vector3(0, 0, -40), "home": Vector3.ZERO, "hp": 5.0, "isle": &"fels", "var": 1, "yaw": 0.0, "respawn": 0.0, "flash": 0.0, "at": 0.0, "cd": 0.0})
	cs._rebuild()
	var ei: int = cs.list.size() - 1
	var keep_hub = w.hub
	w.hub = HubLink.new()
	w.hub.my_id = 5
	cs.hub_mode = true
	var msg := {"t": "chit", "ok": true, "i": cs.hub_of(ei), "hp": 0.0, "killed": true, "x": p.position.x, "z": p.position.z - 40.0, "by_id": 7, "loot": "h1", "loot_for": {"7": "h1"}}
	w._on_hub_message(msg)
	var ben := count()
	msg["loot_for"] = {"7": "h2", "5": "h3"}
	w._on_hub_message(msg)
	check("Koop: nur wer getroffen hat, dem zaehlt der Abschuss", ben == 0 and count() == 1, "ohne Treffer %d, mit %d" % [ben, count()])
	cs.hub_mode = false
	w.hub = keep_hub

	# ---- Spielstand
	var d: Dictionary = w.save_dict()
	var saved: Dictionary = JSON.parse_string(JSON.stringify(d["inselquests"]))
	var other = load("res://scripts/island_quests.gd").new()
	other.restore(saved)
	check("Spielstand-Rundlauf: Herz, fertige und offene Aufgaben", other.heart and other.logs.size() == iq.logs.size() and other.logs[w.segments.cur_key()].progress == 1 and other.logs.values().filter(func(l): return l.done).size() == 4, str(saved["segs"].keys()))
	var old = load("res://scripts/island_quests.gd").new()
	old.restore({})
	check("Alter Spielstand ohne Aufgaben laedt leer", not old.heart and old.logs.is_empty(), "")

	# ---- Herzleiste voll ausgereizt: Bernsteinherz + Aufgaben-Herz + Rosmarin
	w.pois.funde[&"bernsteinherz"] = true
	w._apply_heart_fund()
	w.vitals.set_buff(&"rosemary", 100.0)
	w.satiety.meal(&"stew")
	await frames(10)
	var six := await shot()
	six.save_png(OS.get_environment("TMPDIR") + "/hearts6.png")
	var badge: Control = w.ui.get_node("Satiety")
	var badge_on := await shot()
	badge.visible = false
	var badge_off := await shot()
	badge.visible = true
	var hb: Control = w.ui._hearts
	var first := Rect2i((root.get_final_transform() * hb.get_global_transform_with_canvas() * Rect2(hb.size.x - 6 * 34.0 + 4, 3, 26, 24)).abs())
	var red := func(img: Image) -> int:   # Herzfarbe zaehlen: der Hintergrund in den Ecken bewegt sich
		var n := 0
		for y in range(first.position.y, first.end.y):
			for x in range(first.position.x, first.end.x):
				var c := img.get_pixel(x, y)
				if c.r > 0.6 and c.g < 0.35 and c.b < 0.35:
					n += 1
		return n
	var r_on: int = red.call(badge_on)
	var r_off: int = red.call(badge_off)
	check("Sechs Herzen: das erste ist ganz zu sehen, das Saettigungszeichen verdeckt nichts", w.vitals.heart_slots() == 6 and r_on >= 150 and absi(r_on - r_off) <= 3, "%d Herzen, rot %d mit / %d ohne Zeichen" % [w.vitals.heart_slots(), r_on, r_off])
	print("ISLAND-QUEST-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
