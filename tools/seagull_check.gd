extends SceneTree

## T485: Briefmoewe. Ein Spiel-Client (Anna) am echten Hub, der zweite Spieler (Ben) ist eine TCP-Verbindung im Test. Tasten und Zeichen sind echt.
## Kein Verweis auf Mail/SeaGull als Klasse, damit der alte Stand rot wird statt nicht zu starten.

const TEXT := "Komm zum Hafen, das Boot liegt bereit! Bring Holz und Faser."   # 60 Zeichen

var fails := 0
var w: Node
var said: Array[String] = []
var bot: StreamPeerTCP
var bot_in: Array[Dictionary] = []
var _rest := ""
var ben_id := -2
var sent_ms := 0   ## Zeitpunkt des letzten Enter

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func bot_poll() -> void:
	if bot == null:
		return
	bot.poll()
	var n := bot.get_available_bytes()
	if n <= 0:
		return
	_rest += (bot.get_data(n)[1] as PackedByteArray).get_string_from_utf8()
	var parts := _rest.split("\n")
	_rest = parts[parts.size() - 1]
	for i in parts.size() - 1:
		var d: Variant = JSON.parse_string(parts[i])
		if d is Dictionary:
			bot_in.append(d)

func bot_send(d: Dictionary) -> void:
	bot.put_data((JSON.stringify(d) + "\n").to_utf8_buffer())

## Hoechstens `s` Sekunden echte Zeit warten, bis `until` wahr ist.
func wait(s: float, until := Callable()) -> bool:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end:
		bot_poll()
		if until.is_valid() and until.call():
			return true
		await process_frame
	return false

func bot_got(t: String) -> Dictionary:
	for d in bot_in:
		if d.get("t", "") == t:
			return d
	return {}

func bot_join() -> void:
	bot = StreamPeerTCP.new()
	bot.connect_to_host("127.0.0.1", int(OS.get_environment("PW_PORT")))
	await wait(5.0, func():
		bot.poll()
		return bot.get_status() == StreamPeerTCP.STATUS_CONNECTED)
	bot_send({"t": "join", "name": "Ben", "pid": "bbbb2222", "welt": "testwelt", "passwort": "test", "protocol": Updater.proto(), "save_version": SaveMigration.CURRENT})
	await wait(10.0, func(): return not bot_got("welcome").is_empty())
	ben_id = int(bot_got("welcome").get("id", -2))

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
	await frames(2)

func gulls() -> Array:
	return w.get_children().filter(func(n: Node): return n.has_method("at") and "dur" in n and not n.is_queued_for_deletion())

func box() -> Dictionary:
	for p: Dictionary in w.builder.pieces:
		if p["id"] == &"mailbox":
			return p
	return {}

## E am Kasten, Text tippen, Enter.
func write(text: String) -> bool:
	await tap(KEY_E, "e".unicode_at(0))
	await wait(5.0, func(): return root.gui_get_focus_owner() is LineEdit)
	var edit := root.gui_get_focus_owner() as LineEdit
	if edit == null:
		return false
	var empty := edit.text == ""
	await type(text)
	var same := edit.text == text.substr(0, 60)
	sent_ms = Time.get_ticks_msec()
	await tap(KEY_ENTER)
	await frames(3)
	return empty and same

func heard(part: String) -> bool:
	return said.any(func(s: String): return s.contains(part))

func grab() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Pixel, die die Moewe im Bild ausmacht (Kamera quer dazu, 12 m).
func gull_pixels(g: Node3D, shot: String) -> int:
	g.set_process(false)
	g.position = g.at(0.5)
	var cam := Camera3D.new()
	cam.fov = 40.0
	w.add_child(cam)
	cam.look_at_from_position(g.position + Vector3(6.0, 2.0, 8.0), g.position)
	var before := root.get_camera_3d()
	cam.current = true
	Engine.time_scale = 0.0
	var a := await grab()
	g.visible = false
	var b := await grab()
	g.visible = true
	Engine.time_scale = 1.0
	a.save_png("res://renders/t485_%s.png" % shot)
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	before.current = true
	cam.queue_free()
	g.set_process(true)
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	if await ToolGuard.await_world(self, w):
		await body()
	print("SEAGULL %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func body() -> void:
	await wait(20.0, func(): return w.hub != null and w.hub.online)
	check("am Hub", w.hub != null and w.hub.online)
	var r := Recipes.find(&"mailbox")
	check("Rezept Briefkasten bekannt (Stand b3019: nein)", not r.is_empty() and r.get("cost", {}) == {&"wood": 2, &"fiber": 1}, str(r.get("cost", {})))
	if r.is_empty():
		return
	var pl: PlayerController = w.player
	var b: Builder = w.builder
	var inv: Inventory = w.inventory
	w.mail.notice.connect(func(s: String): said.append(s))
	b.pieces.append({"uid": 8801, "id": &"workbench", "pos": pl.position + Vector3(8, 0, 0), "rot": 0, "supported": true})
	b._reg_check()
	inv.items[&"wood"] = 2
	inv.items[&"fiber"] = 1
	var at := pl.position + Vector3(0, 0, -1.6)
	at.y = w.terrain.height_at(at.x, at.z)
	var keep := b.seg
	b.seg = "1_0"
	var away: Dictionary = b._plan(&"mailbox", at, 0)
	b.seg = keep
	check("auf einer anderen Insel nicht baubar", not away["ok"] and str(away["message"]).contains("Heimatinsel"), str(away["message"]))
	b.place(&"mailbox", at, 0)
	await wait(10.0, func(): return not box().is_empty())
	check("Briefkasten steht (ueber den Hub)", not box().is_empty(), b.message)
	if box().is_empty():
		return
	var q: Vector3 = box()["pos"]
	pl.place_at(q.x, q.z + 1.4)
	pl.yaw = 0.0
	await wait(2.0)
	check("Hinweis am Kasten", str(w.interact.hint).contains("Brief"), "'%s'" % w.interact.hint)
	# allein
	said.clear()
	var typed := await write("Hallo?")
	await wait(3.0, func(): return heard("Mitspieler"))
	check("Zeile oeffnet leer und nimmt den Text", typed)
	check("ohne Mitspieler: Zeile, keine Moewe", said == (["Kein Mitspieler in Sicht."] as Array[String]) and gulls().is_empty(), str(said))
	await tap(KEY_E, "e".unicode_at(0))
	await wait(3.0, func(): return root.gui_get_focus_owner() is LineEdit)
	await tap(KEY_ESCAPE)
	check("Esc schliesst", not Modals.any_open() and not pl.ui_blocked)
	# mit Mitspieler
	await bot_join()
	check("Ben ist beigetreten", await wait(10.0, func(): return not w.remote.figures.is_empty()))
	said.clear()
	bot_in.clear()
	await write(TEXT + " und mehr")
	await wait(5.0, func(): return not bot_got("mail").is_empty())
	var ms := Time.get_ticks_msec() - sent_ms
	var got := bot_got("mail")
	check("Brief kommt an: auf 60 Zeichen begrenzt, woertlich, Absender", TEXT.length() == 60 and got.get("text", "") == TEXT and got.get("name", "") == "Anna", str(got))
	check("Brief in < 5 s nach Enter", not got.is_empty() and ms < 5000, "%d ms" % ms)
	await wait(5.0, func(): return not gulls().is_empty())
	check("Moewe fliegt beim Absender", gulls().size() == 1 and heard("fliegt zu Ben"), str(said))
	if not gulls().is_empty():
		var px := await gull_pixels(gulls()[0], "moewe_hin")
		check("Moewe im Bild (Pixel aus 10 m)", px > 300, "%d px" % px)
		var g: Node3D = gulls()[0]
		var start: Vector3 = g.from
		check("sie startet am eigenen Kasten", Vector2(start.x - q.x, start.z - q.z).length() < 0.1)
		check("und ist nach der Flugzeit weg", await wait(30.0, func(): return gulls().is_empty()))
	said.clear()
	bot_in.clear()
	await write("zweiter")
	await wait(3.0, func(): return heard("ruht"))
	await wait(1.0)
	check("zweiter Brief in 60 s: abgelehnt, nichts kommt an", heard("ruht noch") and bot_got("mail").is_empty() and gulls().is_empty(), str(said))
	# Empfang
	said.clear()
	bot_send({"t": "mail", "text": "Bin gleich da."})
	await wait(5.0, func(): return heard("Ben"))
	check("Empfang: Zeile", said == (["Möwe von Ben: Bin gleich da."] as Array[String]), str(said))
	check("Empfang: Moewe fliegt zum eigenen Kasten", gulls().size() == 1 and Vector2(gulls()[0].to.x - q.x, gulls()[0].to.z - q.z).length() < 0.1)
	if not gulls().is_empty():
		var px := await gull_pixels(gulls()[0], "moewe_her")
		check("Moewe im Bild beim Empfaenger", px > 300, "%d px" % px)
	check("Antwort geht an den Absender", w.mail.reply_to == ben_id, "%d, Ben %d" % [w.mail.reply_to, ben_id])
	var us0 := Time.get_ticks_usec()
	for i in 2000:
		w.mail.offers()
	var us := float(Time.get_ticks_usec() - us0) / 2000.0
	check("Bildzeit: Code-Anteil je Bild unter 0,33 ms", us < 330.0, "%.1f us" % us)
	# Ben geht
	bot.disconnect_from_host()
	bot = null
	await wait(10.0, func(): return w.remote.figures.is_empty())
	said.clear()
	await write("noch da?")
	await wait(3.0, func(): return heard("Mitspieler"))
	check("Ben weg: Kein Mitspieler", said == (["Kein Mitspieler in Sicht."] as Array[String]), str(said))
	# ganz ohne Hub
	await wait(30.0, func(): return gulls().is_empty())   # die Moewe des Empfangs ist erst gelandet
	OS.kill(int(OS.get_environment("PW_HUBPID")))
	await wait(20.0, func(): return not w.hub.online)
	said.clear()
	await write("ohne Hub")
	await wait(2.0, func(): return heard("Mitspieler"))
	check("ohne Hub-Prozess: Kein Mitspieler, keine Moewe", not w.hub.online and said == (["Kein Mitspieler in Sicht."] as Array[String]) and gulls().is_empty(), "%s, online %s, Moewen %d" % [said, w.hub.online, gulls().size()])
