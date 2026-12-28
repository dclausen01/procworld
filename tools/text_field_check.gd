extends SceneTree

## T511: allein: Bambus-Rezepte im Tab-Fenster (gesperrt, nach dem ersten Bambus per Mausklick waehlbar, Linksklick baut) und Bambus mit E bei vollem
## Holz (Gegenfall: Fichte bleibt bei vollem Holz gesperrt). hub: "kamin" in Chat, Brief, Markenname und Rezeptsuche; Abstimmung und
## Handelsanfrage, waehrend man im Chat schreibt (Antworten zaehlen erst nach dem Chat). Tasten und Klicks gehen ueber die echte Eingabe.

var fails := 0
var w: Node
const WORD := "kamin"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	if down and k >= KEY_A and k <= KEY_Z:
		ev.unicode = k + 32
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key) -> void:
	key(k, true)
	await frames(2)
	key(k, false)
	await frames(2)

func type(word: String) -> void:
	for c in word.to_upper():
		await tap(OS.find_keycode_from_string(c))

func click(at: Vector2) -> void:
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

func inv(m: StringName) -> int:
	return w.inventory.count(m)

func look_at_point(t: Vector3) -> void:
	var d: Vector3 = t - (w.player.position + Vector3(0, 1.6, 0))
	w.player.yaw = atan2(-d.x, -d.z)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	w.player.camera.rotation.x = w.player.pitch

func calm() -> void:
	w.segments.process_mode = Node.PROCESS_MODE_DISABLED
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w._autosave_t = -1e12

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	var hub := OS.get_cmdline_user_args().has("--hub")
	w = load("res://scenes/world.tscn").instantiate()
	if not hub:
		w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	calm()
	if hub:
		await fields()
	else:
		await bamboo()
	print("TEXTFELD %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)

# ---------------------------------------------------------------- Bambus

## Tab auf, Rezeptkarte in Sicht, echter Klick. Zeilentext der Detailzeile.
func pick(id: StringName) -> String:
	w.ui._flash = ""
	await tap(KEY_TAB)
	await frames(4)
	var b: Button = w.ui._row_buttons.get(id)
	if b == null:
		await tap(KEY_TAB)
		return "keine Karte"
	var sc: Node = b.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc != null:
		(sc as ScrollContainer).ensure_control_visible(b)
		await frames(3)
		b = w.ui._row_buttons.get(id)
	await click(root.get_final_transform() * b.get_global_rect().get_center())
	var t: String = w.ui._flash
	if w.ui.panel_open:
		await tap(KEY_TAB)
	return t

## Naechster bereiter Baum: bambus oder einer mit Holz. Stellt den Spieler davor, haelt E. {id, got: {Material: Zuwachs}, said}
func cut(bamboo_tree: bool) -> Dictionary:
	var g: Gathering = w.gathering
	var said: Array[String] = []
	var note := func(k: StringName): said.append(str(k))
	g.inventory_full.connect(note)
	var tried := 0
	var res := {"id": -1, "bamboo": 0, "wood": 0, "said": said}
	for x in range(-500, 501, 50):
		for z in range(-500, 501, 50):
			if int(res["id"]) >= 0 or tried >= 25 or w.terrain.height_at(x, z) < w.terrain.water_level + 1.0:
				continue
			w.player.place_at(x, z)
			w.vegetation.update_tiles(w.player.position, true)
			await frames(2)
			for id in g.kinds.size():
				if int(res["id"]) >= 0 or tried >= 25 or g.kinds[id] != &"wood" or not g.is_ready(id):
					continue
				var sp: int = w.vegetation.species_of(g.indices[id])
				if (sp == TreeSpecies.BAMBUS) != bamboo_tree or (not bamboo_tree and int(TreeSpecies.info(sp)["wood"]) <= 0):
					continue
				var t: Vector3 = g.positions[id]
				if t.y < w.terrain.water_level + 0.3 or Vector2(t.x - x, t.z - z).length() > 80.0:
					continue
				tried += 1
				w.player.place_at(t.x + 1.6, t.z)
				look_at_point(t + Vector3(0, 1.2, 0))
				await frames(10)
				var b0 := inv(&"bamboo")
				var w0 := inv(&"wood")
				key(KEY_E, true)
				for i in 240:
					await process_frame
					if inv(&"bamboo") > b0 or not said.is_empty():
						break
				key(KEY_E, false)
				await frames(4)
				if inv(&"bamboo") > b0 or not said.is_empty():
					res = {"id": id, "bamboo": inv(&"bamboo") - b0, "wood": inv(&"wood") - w0, "said": said, "gone": not g.is_ready(id)}
	g.inventory_full.disconnect(note)
	return res

func bamboo() -> void:
	for i in range(-2, 3):
		for j in range(-2, 3):
			if w.segments.island_type(Vector2i(i, j)) == &"tropen" and w.segments.cur == Vector2i.ZERO:
				w.segments.force_switch(Vector2i(i, j))
	await frames(20)
	calm()
	check("auf der Tropeninsel", w.terrain.config.island_type == &"tropen")
	var cap: int = w.inventory.capacity()
	w.inventory.items = {&"wood": cap, &"stone": 40, &"fiber": 40}
	w.inventory.seen = {}
	w.inventory.add(&"axe", 1)
	w.hand.select(&"axe")
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(10)
	var t := await pick(&"bamboofloor")
	check("(a) ohne Bambus gesperrt", w.builder.selected != &"bamboofloor" and not w.builder.active and t.contains("Bambus"), t)
	var r := await cut(true)
	check("(c) Holz voll (%d): Bambus mit E gibt 3 Bambus, keine Voll-Meldung" % cap, int(r["bamboo"]) == 3 and int(r["wood"]) == 0 and (r["said"] as Array).is_empty() and bool(r.get("gone", false)), str(r))
	r = await cut(false)
	check("(c) Holz voll: Holzbaum bleibt stehen, Meldung kommt", (r["said"] as Array) == ["wood"] and int(r["wood"]) == 0 and not bool(r.get("gone", true)), str(r))
	w.inventory.add(&"bamboo", 1)   # falls (c) rot ist, prueft (a) trotzdem fuer sich
	w.inventory.items[&"bamboo"] = 4
	w.player.place_at(sp.x, sp.y)
	await frames(10)
	t = await pick(&"bamboofloor")
	check("(a) nach dem ersten Bambus: Klick im Tab-Fenster waehlt den Bambusboden", w.builder.selected == &"bamboofloor" and w.builder.active, t)
	w.builder.force_captured = true   # kopflos gibt es keinen Mausfang
	var n: int = w.builder.pieces.size()
	for k in 24:   # Linksklick rundum, bis ein ebener Platz getroffen ist
		if w.builder.pieces.size() > n or not w.builder.active:
			break
		w.player.yaw = TAU * k / 24.0
		w.player.rotation.y = w.player.yaw
		w.player.pitch = -0.5
		w.player.camera.rotation.x = -0.5
		await frames(4)
		await click(root.get_visible_rect().size * 0.5)
	check("(a) und Linksklick baut ihn: 4 Bambus weg", w.builder.pieces.size() == n + 1 and inv(&"bamboo") == 0, "%d Module, %d Bambus, %s" % [w.builder.pieces.size() - n, inv(&"bamboo"), w.builder.message])

# ---------------------------------------------------------------- Textfelder

func fields() -> void:
	var t0 := Time.get_ticks_msec()
	while (w.hub == null or not w.hub.online) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	check("am Hub", w.hub != null and w.hub.online)
	await frames(10)
	var body: Node = w.find_children("*", "BodyWindow", true, false)[0]
	# ohne Textfeld wirkt K wie bisher
	await tap(KEY_K)
	var opened: bool = body.is_open
	await tap(KEY_K)
	check("K ohne Textfeld oeffnet und schliesst das Koerperfenster", opened and not body.is_open)
	# Chat
	await tap(KEY_T)
	await type(WORD)
	check("(b) Chat", w.chat._edit.text == WORD and not body.is_open, "'%s', Koerper %s" % [w.chat._edit.text, body.is_open])
	if body.is_open:
		body.toggle()
	# Abstimmung waehrend des Tippens
	var votes := []
	w.world_vote.answered.connect(func(_id, yes): votes.append(yes))
	w._on_hub_message({"t": "world_vote", "vid": "v1", "by": "Ben", "text": "es Nacht machen", "secs": 30.0})
	w.chat._edit.text = ""
	await type("janein")
	check("(b) Abstimmung offen, 'janein' im Chat: keine Stimme", votes.is_empty() and w.world_vote.is_open() and w.chat._edit.text == "janein", "Stimmen %s, '%s'" % [str(votes), w.chat._edit.text])
	await tap(KEY_ESCAPE)
	check("Esc schliesst nur den Chat", not w.chat.is_typing and w.world_vote.is_open())
	await tap(KEY_J)
	check("danach zaehlt J als Ja", votes == [true] and not w.world_vote.is_open(), str(votes))
	# Handel waehrend des Tippens
	if w.chat.is_typing:
		w.chat.close()
	var sent := []
	w.trade.send_msg.connect(func(m): sent.append(m))
	await tap(KEY_T)
	w._on_hub_message({"t": "trade_ask", "from": 77, "name": "Ben", "secs": 15.0})
	await type("hallo")
	check("(b) Handelsanfrage, 'hallo' im Chat: kein Handel", sent.is_empty() and w.trade.phase == &"ask" and w.chat._edit.text == "hallo", "%s, '%s'" % [str(sent), w.chat._edit.text])
	await tap(KEY_ESCAPE)
	check("Esc im Chat lehnt die Anfrage nicht ab", sent.is_empty() and not w.chat.is_typing, str(sent))
	await tap(KEY_H)
	check("danach nimmt H an", sent.size() == 1 and sent[0].get("yes", false) == true, str(sent))
	w.trade.abort_local("Test")
	if w.chat.is_typing:
		w.chat.close()
	await frames(3)
	# Markenname
	w.set_mark()
	await frames(3)
	w.mark_dialog._edit.text = ""
	await type(WORD)
	check("(b) Markenname", w.mark_dialog._edit.text == WORD and not body.is_open, "'%s'" % w.mark_dialog._edit.text)
	if body.is_open:
		body.toggle()
	w.mark_dialog.close()
	# Brief
	w.mail.boxes = [{"by": "jemand", "name": "Ben"}]
	w.mail.open(1)
	await frames(4)
	await type(WORD)
	check("(b) Brief", w.mail._edit.text == WORD and not body.is_open, "'%s'" % w.mail._edit.text)
	if body.is_open:
		body.toggle()
	w.mail.close()
	await frames(3)
	# Rezeptsuche: Feld angeklickt
	await tap(KEY_TAB)
	await frames(3)
	await click(root.get_final_transform() * (w.ui._search as Control).get_global_rect().get_center())
	await type(WORD)
	check("(b) Rezeptsuche", w.ui._search.text == WORD and not body.is_open, "'%s'" % w.ui._search.text)
