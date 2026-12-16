extends SceneTree
## T455: Treiber fuer tools/updater_pause_check.py. Welt laden, Esc, "Optionen", dann die Knoepfe der Update-Zeile mit echten Mausklicks.
## Ausgabe "R <schluessel>=<wert>", die Urteile faellt das Python-Skript. Argument nach "--": suche | laden | bild | stall (T460).

var w: Node
var u: Updater
var sheet: CheatSheet

func out(k: String, v: Variant) -> void:
	print("R %s=%s" % [k, str(v)])

func mode(m: String) -> void:
	var f := FileAccess.open(OS.get_environment("PW455_MODE_FILE"), FileAccess.WRITE)
	f.store_string(m)
	f.close()

func wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame
	await process_frame

func click(b: Button) -> void:
	var at: Node = b.get_parent()
	while at != null and not (at is ScrollContainer):
		at = at.get_parent()
	if at != null:
		(at as ScrollContainer).ensure_control_visible(b)
	await process_frame
	await process_frame
	var pos: Vector2 = root.get_final_transform() * b.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	Input.parse_input_event(mv)
	Input.flush_buffered_events()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		e.global_position = pos
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await process_frame

func btn(n: String) -> Button:
	return sheet.find_child(n, true, false) as Button

func label() -> Label:
	return sheet.find_child("UpdateText", true, false) as Label

## Wartet, bis der Zustand nicht mehr `from` ist (hoechstens `limit` s); liefert die Sekunden.
func leave(from: String, limit: float) -> String:
	var t0 := Time.get_ticks_msec()
	while u.state == from and Time.get_ticks_msec() - t0 < int(limit * 1000.0):
		await process_frame
	return "%.2f" % (float(Time.get_ticks_msec() - t0) / 1000.0)

func files_left() -> int:
	var d := DirAccess.open("user://updates")
	return 0 if d == null else d.get_files().size()

func options() -> void:
	await key(KEY_ESCAPE)
	await click(w.pause_menu.nodes["options"] as Button)
	sheet = w.cheat
	out("paused", paused)
	await wait(0.5)   # Einstellungsseite aufgebaut (sonst trifft der erste Klick die alte Stelle)

## Schriftpixel der Zeile: Bild mit und ohne Label.
func text_shot() -> Dictionary:
	var lab := label()
	var at: Node = lab.get_parent()
	while at != null and not (at is ScrollContainer):
		at = at.get_parent()
	if at != null:
		(at as ScrollContainer).ensure_control_visible(lab)
	for i in 3:
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var rect := Rect2i(root.get_final_transform() * lab.get_global_rect()).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	lab.self_modulate.a = 0.0
	for i in 3:
		await RenderingServer.frame_post_draw
	var bare := root.get_texture().get_image()
	lab.self_modulate.a = 1.0
	return {"img": img, "rect": rect, "px": diff(img, bare, rect)}

func diff(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				n += 1
	return n

## T460: check() starten und den Haupt-Thread blockieren (`n` Stocker zu je `ms`, dazwischen ein Bild).
func stalled_check(n: int, ms: int) -> void:
	u.check()
	for i in n:
		OS.delay_msec(ms)
		await process_frame

func stalls() -> void:
	await stalled_check(1, 3000)
	await leave("checking", 8.0)
	out("s_one", u.state)
	await stalled_check(4, 900)
	await leave("checking", 8.0)
	out("s_many", u.state)
	mode("silent")
	await stalled_check(1, 3000)
	await process_frame
	out("s_silent_after", u.state)
	out("s_silent_free", await leave("checking", 8.0))
	out("s_silent_end", u.state)

func _initialize() -> void:
	var scenario: String = OS.get_cmdline_user_args()[0]
	ToolGuard.watch(self, 140.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])   # direkt ins Spiel, ohne Startmenue
	root.add_child(w)
	current_scene = w
	if not await ToolGuard.await_world(self, w):
		return
	for i in 10:
		await process_frame
	u = w.get_node("Updater") as Updater
	await leave("checking", 30.0)   # Abfrage beim Start (Server antwortet)
	out("state0", u.state)
	if scenario == "stall":   # T460: Frame-Stocker waehrend der Abfrage (wie beim Weltaufbau), ohne Menue
		await stalls()
		out("done", true)
		quit(0)
		return
	await options()
	match scenario:
		"suche":
			mode("silent")
			var t0 := Time.get_ticks_msec()
			await click(btn("UpdateCheck"))
			out("p_off_s", await leave("checking", 3.0))
			await wait(maxf(0.0, 3.0 - float(Time.get_ticks_msec() - t0) / 1000.0))
			await process_frame
			out("p_state3", u.state)
			out("p_text3", label().text.replace("\n", " | "))
			out("p_disabled3", btn("UpdateCheck").disabled)
			await wait(1.0)
			out("p_state4", u.state)
			mode("ok")
			if u.state != "checking":
				await click(btn("UpdateCheck"))
				out("p_ok_s", await leave("checking", 3.0))
				out("p_ok_state", u.state)
			await key(KEY_ESCAPE)   # Tafel zu, das Pause-Menue kommt wieder
			await key(KEY_ESCAPE)   # weiterspielen
			u.state = "idle" if u.state == "checking" else u.state   # nur alter Stand: sonst koennte (2) nicht neu fragen
			await key(KEY_F1)
			out("u_paused", paused)
			mode("silent")
			var t1 := Time.get_ticks_msec()
			await click(btn("UpdateCheck"))
			out("u_off_s", await leave("checking", 3.0))
			await wait(maxf(0.0, 3.0 - float(Time.get_ticks_msec() - t1) / 1000.0))
			out("u_state3", u.state)
		"laden":
			if u.state != "available":   # Abfrage beim Start lief ins Leere (langes erstes Bild beim Weltaufbau): wie der Spieler neu suchen
				await click(btn("UpdateCheck"))
				await leave("checking", 4.0)
				await wait(0.5)
			out("search_state", u.state)
			await click(btn("UpdateDownload"))
			out("start_state", u.state)
			var steps := []
			for i in 4:
				await wait(0.8)
				steps.append("%.3f" % u.progress)
			out("steps", ",".join(steps))
			if btn("UpdateCancel").visible:
				await click(btn("UpdateCancel"))
			await wait(0.5)
			out("cancel_state", u.state)
			out("cancel_left", files_left())
			if u.state == "available":
				await click(btn("UpdateDownload"))
			out("end_s", await leave("downloading", 45.0))
			out("end_state", u.state)
			out("end_msg", u.message)
		"bild":
			mode("silent")
			# Die Aufnahmen dauern unter Software-Rendering Sekunden: die 2-s-Grenze darf nicht schon waehrend Bild a ablaufen. Darum haelt die
			# Pruefung den Updater beim Klick an (gleich nach check()) und gibt ihn mit seinem eigenen process_mode wieder frei.
			var own := u.process_mode
			btn("UpdateCheck").pressed.connect(func(): u.process_mode = Node.PROCESS_MODE_DISABLED, CONNECT_ONE_SHOT)
			await click(btn("UpdateCheck"))
			var t0 := Time.get_ticks_msec()
			while not label().text.contains("Suche nach Update") and Time.get_ticks_msec() - t0 < 1000:
				await process_frame
			out("before_text", label().text.replace("\n", " | "))
			var a := await text_shot()
			u.process_mode = own
			out("px_checking", a["px"])
			await wait(3.0)
			var b := await text_shot()
			out("px_after", b["px"])
			out("px_changed", diff(a["img"], b["img"], (a["rect"] as Rect2i).merge(b["rect"])))
			out("after_text", label().text.replace("\n", " | "))
	out("done", true)
	quit(0)
