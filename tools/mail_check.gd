extends SceneTree

## T500: Briefe am echten Hub. Teil 1: Anna (dieses Spiel) waehlt Empfaenger und schreibt; Ben, Cara (mit Kasten) und Dora (ohne) sind TCP-Verbindungen im Test.
## Danach startet mail_check.sh den Hub neu und laesst sieben Spieler an Anna schreiben. Teil 2: Anna tritt bei und bekommt fuenf davon, Ben seinen Brief.
## Tasten sind echt, Zusagen fuers Auge werden im Bild gemessen. Kein Verweis auf neue Klassenteile, damit der alte Stand rot wird statt nicht zu starten.

const ALONE := "Kein Mitspieler mit Briefkasten in Sicht."

class Bot:
	var tcp := StreamPeerTCP.new()
	var got: Array[Dictionary] = []
	var rest := PackedByteArray()
	var ping_ms := 0
	func poll() -> void:
		tcp.poll()
		if not all("welcome").is_empty() and Time.get_ticks_msec() - ping_ms > 5000:   # wie ein echtes Spiel: wer 60 s schweigt (IDLE_S), fliegt am Hub hinaus
			ping_ms = Time.get_ticks_msec()
			send({"t": "ping"})
		var n := tcp.get_available_bytes()
		if n > 0:
			rest.append_array(tcp.get_data(n)[1])
		var at := rest.find(10)
		while at >= 0:
			var d: Variant = JSON.parse_string(rest.slice(0, at).get_string_from_utf8())
			if d is Dictionary:
				got.append(d)
			rest = rest.slice(at + 1)
			at = rest.find(10)
	func send(d: Dictionary) -> void:
		tcp.put_data((JSON.stringify(d) + "\n").to_utf8_buffer())
	func all(t: String) -> Array:
		return got.filter(func(d: Dictionary) -> bool: return d.get("t", "") == t)

var fails := 0
var w: Node
var said: Array[String] = []
var bots: Array[Bot] = []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func wait(s: float, until := Callable()) -> bool:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end:
		for b in bots:
			b.poll()
		if until.is_valid() and until.call():
			return true
		await process_frame
	return false

## Auf eine Zustellung warten (bis 40 s: unter llvmpipe stehen einzelne Bilder sekundenlang) und zeigen, wie lange sie und das laengste Bild dauerten.
func arrive(what: String, until: Callable) -> void:
	var t0 := Time.get_ticks_msec()
	var longest := 0
	var n := 0
	while Time.get_ticks_msec() - t0 < 40000 and not until.call():
		var f0 := Time.get_ticks_msec()
		for b in bots:
			b.poll()
		await process_frame
		longest = maxi(longest, Time.get_ticks_msec() - f0)
		n += 1
	print("INFO %s: %.1f s, %d Bilder, laengstes %.1f s" % [what, (Time.get_ticks_msec() - t0) / 1000.0, n, longest / 1000.0])

func bot(who: String, pid: String, box: Array = []) -> Bot:
	var b := Bot.new()
	b.tcp.connect_to_host("127.0.0.1", int(OS.get_environment("PW_PORT")))
	bots.append(b)
	await wait(5.0, func(): return b.tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED)
	b.send({"t": "join", "name": who, "pid": pid, "welt": "testwelt", "passwort": "test", "protocol": Updater.proto(), "save_version": SaveMigration.CURRENT})
	await wait(10.0, func(): return not b.all("welcome").is_empty())
	if not box.is_empty():
		b.send({"t": "module", "op": "place", "id": "mailbox", "seg": box, "pos": [900.0 + bots.size() * 5.0, 5.0, 900.0], "rot": 0, "rid": 1})
		await wait(1.0)
	return b

func key(code: Key, pressed: bool, ch := 0) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.unicode = ch
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key, ch := 0) -> void:
	key(code, true, ch)
	await process_frame
	key(code, false)
	await process_frame

func type(s: String) -> void:
	for i in s.length():
		key(KEY_NONE, true, s.unicode_at(i))
		key(KEY_NONE, false)
		if i % 50 == 49:
			await process_frame
	await process_frame
	await process_frame

func heard(part: String) -> bool:
	return said.any(func(s: String): return s.contains(part))

func ui_node(nm: String) -> Node:
	return w.mail.find_child(nm, true, false)

func list_names() -> Array:
	var l := ui_node("MailList") as ItemList
	var out := []
	if l != null:
		for i in l.item_count:
			out.append(l.get_item_text(i).lstrip("0123456789 "))
	return out

func picked() -> String:
	var l := ui_node("MailList") as ItemList
	return str(list_names()[l.get_selected_items()[0]]) if l != null and l.get_selected_items().size() == 1 else "-"

func open_window() -> bool:
	await tap(KEY_E, "e".unicode_at(0))
	return await wait(4.0, func(): return Modals.any_open() and root.gui_get_focus_owner() != null)

func grab() -> Image:
	for i in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Pixel, die `c` im Bild ausmacht, und ihr Rechteck (Fensterpixel). Zweimal an/aus: Fremdes, das sich dabei bewegt, zaehlt nicht mit.
func pixels(c: CanvasItem, shot := "") -> Array:
	var ts := Engine.time_scale
	Engine.time_scale = 0.0
	var a := await grab()
	c.self_modulate.a = 1.0
	var was := c.modulate
	c.modulate.a = 0.0
	var b := await grab()
	c.modulate = was
	var a2 := await grab()
	c.modulate.a = 0.0
	var b2 := await grab()
	c.modulate = was
	Engine.time_scale = ts
	if shot != "":
		a.save_png("res://renders/t500_%s.png" % shot)
	var n := 0
	var lo := Vector2i(99999, 99999)
	var hi := Vector2i(-1, -1)
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if _far(p, q) and _far(a2.get_pixel(x, y), b2.get_pixel(x, y)) and not _far(p, a2.get_pixel(x, y)) and not _far(q, b2.get_pixel(x, y)):
				n += 1
				lo = Vector2i(mini(lo.x, x), mini(lo.y, y))
				hi = Vector2i(maxi(hi.x, x), maxi(hi.y, y))
	return [n, Rect2i(lo, hi - lo + Vector2i.ONE) if n > 0 else Rect2i(), a.get_size()]

func _far(p: Color, q: Color) -> bool:
	return absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.10

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	if await ToolGuard.await_world(self, w):
		w.mail.notice.connect(func(s: String): said.append(s))
		if w.mail.has_signal("received"):
			w.mail.connect("received", func(s: String): said.append(s))
		await wait(20.0, func(): return w.hub != null and w.hub.online)
		if OS.get_environment("PW_TEIL") == "2":
			await teil2()
		else:
			await teil1()
	print("MAIL-TEIL %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func own_boxes() -> Array:
	return w.builder.pieces.filter(func(p: Dictionary) -> bool: return p["id"] == &"mailbox" and str(p.get("by", "")) == str(w.builder.my_by))

func teil1() -> void:
	var pl: PlayerController = w.player
	var b: Builder = w.builder
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	b.pieces.append({"uid": 8801, "id": &"workbench", "pos": pl.position + Vector3(8, 0, 0), "rot": 0, "supported": true})
	b._reg_check()
	w.inventory.items[&"wood"] = 8
	w.inventory.items[&"fiber"] = 8
	var at := pl.position + Vector3(0, 0, -1.6)
	at.y = w.terrain.height_at(at.x, at.z)
	var keep := b.seg
	b.seg = "1_0"
	var away: Dictionary = b._plan(&"mailbox", at, 0)
	b.seg = keep
	check("Briefkasten auf einer anderen Insel baubar", away["ok"], str(away["message"]))
	b.place(&"mailbox", at, 0)
	await wait(10.0, func(): return own_boxes().size() == 1)
	var at2 := at + Vector3(1.5, 0, 0)
	at2.y = w.terrain.height_at(at2.x, at2.z)
	b.place(&"mailbox", at2, 0)
	await wait(10.0, func(): return own_boxes().size() == 2)
	check("zwei eigene Kaesten stehen", own_boxes().size() == 2, b.message)
	if own_boxes().is_empty():
		return
	pl.place_at(at.x + 0.75, at.z + 1.2)
	pl.yaw = 0.0
	await wait(1.5)
	said.clear()
	await tap(KEY_E, "e".unicode_at(0))
	await wait(3.0, func(): return not said.is_empty())
	check("niemand hat einen Kasten: Zeile, kein Fenster", said == ([ALONE] as Array[String]) and not Modals.any_open(), str(said))
	if Modals.any_open():
		await tap(KEY_ESCAPE)
	var ben := await bot("Ben", "bbbb2222", [1, 0])
	var cara := await bot("Cara", "cccc3333", [0, 0])
	var dora := await bot("Dora", "dddd4444")
	await wait(2.0)
	# ---- Liste
	var opened := await open_window()
	check("Liste: Ben (Kasten auf anderer Insel) und Cara, nicht Dora (ohne Kasten), nicht Anna selbst", opened and list_names() == ["Ben", "Cara"], str(list_names()))
	if ui_node("MailList") == null:
		return
	check("Fenster gehoert zum zuletzt gesetzten Kasten", w.mail._box_uid == int(own_boxes()[-1]["uid"]), str(w.mail._box_uid))
	var lp := await pixels(ui_node("MailList"), "liste")
	check("Liste im Bild (>= 3000 Pixel)", lp[0] >= 3000, "%d px, %s" % [lp[0], str(lp[1])])
	var p0 := picked()
	await tap(KEY_DOWN)
	var p1 := picked()
	await tap(KEY_DOWN)
	var p2 := picked()
	await tap(KEY_UP)
	check("Pfeiltasten waehlen, am Ende ist Schluss", [p0, p1, p2, picked()] == ["Ben", "Cara", "Cara", "Ben"], str([p0, p1, p2, picked()]))
	await tap(KEY_2, "2".unicode_at(0))
	await wait(2.0, func(): return root.gui_get_focus_owner() is TextEdit)
	var by_digit := picked()
	var edit := ui_node("MailInput") as TextEdit
	check("Ziffer 2 waehlt Cara und springt in den Text, der leer bleibt", by_digit == "Cara" and root.gui_get_focus_owner() == edit and edit.text == "", "%s, '%s'" % [by_digit, edit.text])
	await tap(KEY_TAB)
	await wait(2.0, func(): return root.gui_get_focus_owner() is ItemList)
	await tap(KEY_1, "1".unicode_at(0))
	await wait(2.0, func(): return root.gui_get_focus_owner() == edit)
	# ---- 250 Zeichen
	var text := ("Grüße vom Hügel, 12 Äpfel & Öl: \"komm\" um 8! " + "Tee mit Ingwer, " .repeat(20)).substr(0, 249) + "."
	await type(text)
	var count := ui_node("MailCount") as Label
	var full := count.text
	await type("x")
	var over := count.text
	check("Zaehler: 250/250, ein Zeichen mehr 251/250", text.length() == 250 and full == "250/250" and over == "251/250", "%s, %s" % [full, over])
	var cp := await pixels(count, "text")
	check("Zaehler im Bild", cp[0] >= 60, "%d px" % cp[0])
	said.clear()
	await tap(KEY_ENTER)
	await wait(1.5)
	check("251 Zeichen: Meldung, Fenster bleibt offen, nichts kommt an", heard("zu lang (hoechstens 250") and Modals.any_open() and ben.all("mail").is_empty(), str(said))
	await tap(KEY_BACKSPACE)
	await tap(KEY_ENTER)
	await arrive("Brief an Ben", func(): return not ben.all("mail").is_empty())
	await wait(1.0)
	var got: Dictionary = ben.all("mail")[0] if not ben.all("mail").is_empty() else {}
	check("Ben bekommt alle 250 Zeichen woertlich", got.get("text", "") == text and got.get("name", "") == "Anna", "%d Zeichen" % str(got.get("text", "")).length())
	check("Cara und Dora bekommen nichts", cara.all("mail").is_empty() and dora.all("mail").is_empty())
	check("Absender: 'Die Moewe fliegt zu Ben.', Fenster zu", heard("fliegt zu Ben.") and not Modals.any_open(), str(said))
	ben.send({"t": "mail_got", "id": got.get("id", "")})
	var t_sent := Time.get_ticks_msec()
	# ---- Sperre: der abgelehnte Text geht nicht verloren
	said.clear()
	await open_window()
	await tap(KEY_1, "1".unicode_at(0))
	await wait(2.0, func(): return root.gui_get_focus_owner() == edit)
	await type("Bis morgen, Ben")
	await tap(KEY_ENTER)
	await wait(3.0, func(): return heard("ruht"))
	check("zweiter Brief in 60 s abgelehnt", heard("ruht noch") and ben.all("mail").size() == 1, str(said))
	# ---- Empfang: 250 Zeichen lesbar
	said.clear()
	var long := "Ä".repeat(3) + " " + ("Der Weg zum Turm ist frei, nimm Seil und Fackel mit. ".repeat(6)).substr(0, 245) + "!"
	cara.send({"t": "mail", "text": long, "to": str(b.my_by)})
	await arrive("Brief von Cara", func(): return not said.is_empty())
	var t_letter := Time.get_ticks_msec()
	check("Empfang woertlich: 'Möwe von Cara: ...' (250 Zeichen)", long.length() == 250 and said == (["Möwe von Cara: " + long] as Array[String]), str(said).left(80))
	var panel := ui_node("MailLetter") as Control
	var px := await pixels(panel, "brief")
	var win := Rect2i(Vector2i.ZERO, px[2])
	var mid := (px[1] as Rect2i).get_center().x
	check("Brief waagerecht mittig (+- 8 px), Karte frei", absi(mid - win.size.x / 2) <= 8 and (px[1] as Rect2i).end.x < 1100, "Mitte %d von %d, rechts bis %d" % [mid, win.size.x, (px[1] as Rect2i).end.x])
	check("Brief ganz im Bild, nichts am Rand abgeschnitten, Bildmitte frei", px[0] > 5000 and win.grow(-4).encloses(px[1]) and not (px[1] as Rect2i).has_point(win.size / 2), "%d px, %s in %s" % [px[0], str(px[1]), str(win.size)])
	var stood := panel.is_visible_in_tree()   # gemessen wird ab der Ankunft: die Bilder davor dauern unter llvmpipe selbst schon Sekunden
	var stood_s := (Time.get_ticks_msec() - t_letter) / 1000.0
	while stood_s < 10.0:
		await wait(0.2)
		stood = panel.is_visible_in_tree()
		stood_s = (Time.get_ticks_msec() - t_letter) / 1000.0
	check("nach 10 s steht der lange Brief noch", stood or stood_s > 20.0, "%.1f s" % stood_s)
	# ---- Antwort: Absender vorgewaehlt. Und Ben geht; der abgelehnte Text steht noch da
	ben.tcp.disconnect_from_host()
	bots.erase(ben)
	await wait(1.0)
	await open_window()
	check("abgelehnter Text und Empfaenger stehen wieder da", edit.text == "Bis morgen, Ben" and picked() == "Ben", "'%s' an %s" % [edit.text, picked()])
	await tap(KEY_ESCAPE)
	await wait(maxf(0.0, 61.0 - (Time.get_ticks_msec() - t_sent) / 1000.0))
	said.clear()
	await open_window()
	await tap(KEY_ENTER)
	await wait(1.0)
	await tap(KEY_ENTER)
	await wait(4.0, func(): return heard("fliegt"))
	check("Ben ist offline: Brief trotzdem angenommen", said == (["Die Moewe fliegt zu Ben."] as Array[String]), str(said))
	await open_window()
	check("Antwort: Cara (letzte Absenderin) ist vorgewaehlt, Text leer", picked() == "Cara" and edit.text == "", "%s, '%s'" % [picked(), edit.text])
	await tap(KEY_ESCAPE)
	check("Esc schliesst", not Modals.any_open() and not pl.ui_blocked)
	await wait(3.0)

func teil2() -> void:
	if not w.mail.has_signal("received"):
		check("Briefe warten auf den Empfaenger (alter Stand: nein)", false)
		return
	await wait(75.0, func(): return said.size() >= 5)
	check("Beitritt nach dem Hub-Neustart: fuenf Briefe nacheinander, in Reihenfolge", said == (["Möwe von S1: Brief 1", "Möwe von S2: Brief 2", "Möwe von S3: Brief 3", "Möwe von S4: Brief 4", "Möwe von S5: Brief 5"] as Array[String]), str(said))
	var panel := ui_node("MailLetter") as Control
	if panel != null:
		w.mail._letter_end = Time.get_ticks_msec() + 60000   # der kurze Brief steht nur 7,4 s echte Zeit, vier llvmpipe-Bilder dauern manchmal laenger
		var px := await pixels(panel, "beitritt")
		check("Brief im Bild", px[0] > 2000 and Rect2i(Vector2i.ZERO, px[2]).grow(-4).encloses(px[1]), "%d px, %s in %s" % [px[0], str(px[1]), str(px[2])])
	var ben := await bot("Ben", "bbbb2222")
	await wait(3.0, func(): return not ben.all("mail").is_empty())
	var got: Dictionary = ben.all("mail")[0] if not ben.all("mail").is_empty() else {}
	check("Ben tritt bei und bekommt Annas Brief von vor dem Neustart", got.get("text", "") == "Bis morgen, Ben" and got.get("name", "") == "Anna", str(got))
	await wait(8.0)
	check("mehr als fuenf kommen nicht, der Rest wartet", said.size() == 5, "%d" % said.size())
	await wait(4.0)
