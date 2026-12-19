extends SceneTree

## T367: eigene Markierungen. Allein: setzen (L), benennen, aendern, loeschen ueber echte Eingaben; 20 ja, 21. nein; Spielstand/Neustart; Entfernung
## 30/120/600 m; Randpfeil; Minikarte hoechstens 5 naechste; Fenster; Bildzeit. Koop (mit --hub): privat bleibt privat, Schalter teilt in Spielerfarbe.
## Gegenprobe: am Stand ohne T367 rot.

var fails := 0
var w: Node
var p: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(sec * 1000.0):
		await process_frame

func key(k: Key, uni := 0) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.unicode = uni if down else 0
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(1)
	await frames(1)

func type(text: String) -> void:
	for i in text.length():
		var u := text.unicode_at(i)
		var k := OS.find_keycode_from_string(text[i].to_upper())
		await key(k if k != KEY_NONE else KEY_SPACE, u)

func click(c: Control) -> void:
	var at: Vector2 = root.get_final_transform() * c.get_global_transform_with_canvas() * (c.size * 0.5)
	var mv := InputEventMouseMotion.new()
	mv.position = at
	Input.parse_input_event(mv)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func node(n: String) -> Control:
	return root.find_child(n, true, false) as Control

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Geaenderte Pixel im Fensterrechteck r.
func diff_px(a: Image, c: Image, r: Rect2) -> int:
	var n := 0
	var q := Rect2i(r).intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	for y in range(q.position.y, q.end.y):
		for x in range(q.position.x, q.end.x):
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

## Pixel nahe der Farbe col im Fensterrechteck r.
func col_px(a: Image, col: Color, r: Rect2) -> int:
	var n := 0
	var q := Rect2i(r).intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	for y in range(q.position.y, q.end.y):
		for x in range(q.position.x, q.end.x):
			var u := a.get_pixel(x, y)
			if absf(u.r - col.r) + absf(u.g - col.g) + absf(u.b - col.b) < 0.12:
				n += 1
	return n

func on_screen(c: Control, local: Vector2, half: float) -> Rect2:
	var xf := root.get_final_transform() * c.get_global_transform_with_canvas()
	return Rect2(xf * (local - Vector2(half, half)), Vector2(half, half) * 2.0 * xf.get_scale())

## Spieler genau auf (x, z) stellen und dort festhalten.
func stand(x: float, z: float) -> void:
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.position = Vector3(x, maxf(w.terrain.height_at(x, z), w.terrain.water_level) + 0.1, z)
	p.velocity = Vector3.ZERO
	await frames(3)

func load_world(saved: Dictionary) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	if not OS.get_cmdline_user_args().has("--hub"):
		w.cli_args = PackedStringArray(["--seed", "1337"])
	if not saved.is_empty():
		w.pending_save = saved
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	await frames(5)
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	w.creatures.set_process(false)
	return true

func toast_text() -> String:
	var found := ""
	for l in root.find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree() and (l as Label).text.contains("Markierungen voll"):
			found = (l as Label).text
	return found

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	if not await load_world({}):
		return
	if w.get("map_marks") == null:
		check("Markierungen vorhanden", false, "alter Stand: Taste L setzt nichts")
		print("MAP-MARKS-CHECK ROT (%d Fehler)" % fails)
		quit(1)
		return
	if OS.get_cmdline_user_args().has("--hub"):
		await coop()
	elif OS.get_cmdline_user_args().has("--zeit"):
		await timing()
	else:
		await solo()
	print("MAP-MARKS-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)

func solo() -> void:
	var marks = w.map_marks
	var start: Vector3 = p.position
	await wait(1.0)
	# setzen: L, Name tippen, Symbol anklicken, Enter
	var at: Vector3 = p.position
	await key(KEY_L)
	var dlg = w.mark_dialog
	check("L oeffnet das Eingabefenster, Figur ruht", dlg.is_open and p.ui_blocked)
	await type("Lager am Meer und noch viel mehr")
	await click(node("MarkSym2"))
	await key(KEY_ENTER)
	check("Enter setzt: 1 Markierung, Haus, Name auf 16 Zeichen", not dlg.is_open and marks.list.size() == 1 and marks.list[0]["sym"] == 2 and marks.list[0]["name"] == "Lager am Meer un", str(marks.list))
	var here := Vector2(at.x, at.z)
	check("Position = Standort (+-0,5 m)", marks.list.size() == 1 and Vector2(marks.list[0]["x"], marks.list[0]["z"]).distance_to(here) <= 0.5)
	await wait(0.5)
	var y0: float = p.position.x + p.position.z
	Input.action_press("move_forward") if InputMap.has_action("move_forward") else null
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	await wait(2.0)
	ev = ev.duplicate()
	ev.pressed = false
	Input.parse_input_event(ev)
	Input.action_release("move_forward") if InputMap.has_action("move_forward") else null
	check("danach laesst sich wieder laufen", not p.ui_blocked and Vector2(p.position.x, p.position.z).distance_to(here) > 0.5, "%.1f m" % Vector2(p.position.x, p.position.z).distance_to(here))
	await key(KEY_L)
	await key(KEY_ESCAPE)
	check("Esc verwirft, kein Pausenmenue davor noetig", not dlg.is_open and marks.list.size() == 1 and not p.ui_blocked)

	# Entfernung 30 / 120 / 600 m und Randpfeil
	var mx: float = marks.list[0]["x"]
	var mz: float = marks.list[0]["z"]
	var mv = w.map_view
	for d in [30.0, 120.0, 600.0]:
		var dir := -1.0 if mx > 0.0 else 1.0
		await stand(mx + dir * d, mz)
		await key(KEY_M)
		await wait(1.0)
		var e: Dictionary = mv.mark_shown[0] if mv.mark_shown.size() == 1 else {}
		var shown: int = int(str(e.get("text", "x 0 m")).split(" ")[-2])
		var lab := node("MarkRow0") as Label
		check("Entfernung %d m: Karte und Liste +-1 m" % int(d), not e.is_empty() and absf(float(e["dist"]) - d) <= 1.0 and absi(shown - int(d)) <= 1 and lab != null and lab.text.ends_with("  %d m" % shown), "%s / %s" % [e.get("text", "-"), lab.text if lab != null else "-"])
		await key(KEY_M)
	# Zoom 8, 600 m: ausserhalb -> am Rand mit Pfeil, im Bild gemessen
	await key(KEY_M)
	mv.zoom = 8.0
	mv.center = Vector2(p.position.x, p.position.z)
	mv.refresh()
	await wait(1.0)
	var e: Dictionary = mv.mark_shown[0]
	var px: Vector2 = e["px"]
	check("ausserhalb: am Rand mit Pfeil", e["edge"] and (px.x <= 15.0 or px.x >= mv.VIEW - 15.0 or px.y <= 15.0 or px.y >= mv.VIEW - 15.0), str(px))
	var with_img := await shot()
	var keep: Array = marks.list.duplicate()
	marks.list.clear()
	await frames(3)
	var without := await shot()
	marks.list.assign(keep)
	var box := on_screen(mv._you, px, 22.0)
	var cyan := Color(0.35, 0.92, 1.0)
	check("Randmarke im Bild (cyan)", col_px(with_img, cyan, box) - col_px(without, cyan, box) >= 40, "%d Pixel" % (col_px(with_img, cyan, box) - col_px(without, cyan, box)))
	await key(KEY_M)

	# aendern und loeschen ueber die Liste
	await key(KEY_M)
	await frames(4)
	await click(node("MarkEdit0"))
	check("Aendern oeffnet das Fenster mit dem Namen", dlg.is_open and dlg._edit.text == "Lager am Meer un", dlg._edit.text)
	dlg._edit.select_all()
	await type("Quelle")
	await click(node("MarkSym1"))
	await click(node("MarkSave"))
	check("umbenannt, Fahne, Position gleich", marks.list.size() == 1 and marks.list[0]["name"] == "quelle".capitalize() and marks.list[0]["sym"] == 1 and is_equal_approx(marks.list[0]["x"], mx), str(marks.list))
	await frames(4)
	await click(node("MarkDel0"))
	check("X loescht", marks.list.is_empty(), str(marks.list.size()))
	await key(KEY_M)

	# 20 ja, 21. nein
	for i in 20:
		await stand(start.x + i * 3.0, start.z)
		await key(KEY_L)
		await key(KEY_ENTER)
	check("20 Markierungen angenommen", marks.list.size() == 20, str(marks.list.size()))
	check("vor der 21. keine Voll-Meldung", toast_text() == "", toast_text())
	await key(KEY_L)
	check("21. abgelehnt mit Meldung, kein Fenster", not dlg.is_open and marks.list.size() == 20 and toast_text().contains("20/20"), toast_text())

	# Fenster: Liste liegt im Bild (1280x720 und 1024x768)
	for size: Vector2i in [Vector2i(1024, 768), Vector2i(1280, 720)]:
		root.size = size
		await wait(1.0)
		await key(KEY_M)
		await wait(0.5)
		var a := await shot()
		var list := node("MarkList")
		var xf := root.get_final_transform() * list.get_global_transform_with_canvas()
		var r := Rect2(xf.origin, list.size * xf.get_scale())
		var mxf: Transform2D = root.get_final_transform() * mv._you.get_global_transform_with_canvas()
		var mr := Rect2(mxf.origin, Vector2(mv.VIEW, mv.VIEW) * mxf.get_scale())
		list.visible = false
		var c := await shot()
		list.visible = true
		var del := node("MarkDel0")
		var dr: Vector2 = root.get_final_transform() * del.get_global_transform_with_canvas() * del.size
		check("Liste bei %dx%d im Fenster, neben der Karte, sichtbar" % [size.x, size.y], a.get_size() == size and Rect2(Vector2.ZERO, Vector2(a.get_size())).encloses(r) and not r.intersects(mr.grow(-2)) and diff_px(a, c, r) > 2000 and dr.x <= a.get_width(), "Liste %s Karte %s, %d Pixel" % [r, mr, diff_px(a, c, r)])
		await key(KEY_M)

	# Minikarte: hoechstens 5, die naechsten, ohne Namen
	await stand(start.x, start.z)
	marks.list.clear()
	for d in [140.0, 20.0, 100.0, 40.0, 120.0, 60.0, 80.0]:
		marks.add(w.segments.cur, start.x + d, start.z, 0, "")
	await wait(1.5)
	var mm = w.minimap
	var ds: Array = mm.mark_dots.map(func(e): return roundi(e["dist"]))
	check("Minikarte zeigt 5: die naechsten", ds == [20, 40, 60, 80, 100], str(ds))
	var a := await shot()
	var seen := 0
	for e2 in mm.mark_dots:
		if col_px(a, Color(0.35, 0.92, 1.0), on_screen(mm._dot, e2["px"], 6.0)) >= 8:
			seen += 1
	check("alle 5 im Bild", seen == 5, str(seen))

	# Neustart: speichern, Welt neu, gleiche Stellen
	marks.list.clear()
	await stand(start.x + 17.3, start.z - 4.6)
	await key(KEY_L)
	await type("Heim")
	await key(KEY_ENTER)
	var was: Dictionary = marks.list[0].duplicate()
	check("speichern", w.save_game())
	var path: String = w._local_save_path()
	w.queue_free()
	await frames(10)
	Modals.clear()
	var loc: Dictionary = Savegame.read(path)
	if not await load_world(loc["data"] if loc["ok"] else {}):
		return
	var now: Array = w.map_marks.list
	check("nach Neustart da: Name, Stelle +-0,5 m", now.size() == 1 and now[0]["name"] == "Heim" and now[0]["seg"] == was["seg"] and Vector2(now[0]["x"], now[0]["z"]).distance_to(Vector2(was["x"], was["z"])) <= 0.5, str(now))
	w.vitals.damage(1000)
	await wait(2.0)
	check("nach dem Tod noch da", w.map_marks.list.size() == 1)

func timing() -> void:
	# Bildzeit (eigener Lauf, --zeit): 20 Markierungen gegen keine, abwechselnd (Spiel ohne Karte, Minikarte an)
	await wait(2.0)
	p.process_mode = Node.PROCESS_MODE_DISABLED
	var full: Array = []
	for i in 20:
		full.append({"seg": w.segments.cur, "x": p.position.x + 5.0 * i, "z": p.position.z + 7.0, "sym": i % 4, "name": "Punkt %d" % i})
	var t := [[], []]
	for round_i in 16:
		var on := (round_i + round_i / 2) % 2   # 0 1 1 0: Drift hebt sich auf
		w.map_marks.list.assign(full if on == 1 else [])
		await frames(2)
		for k in 4:
			var u := Time.get_ticks_usec()
			await RenderingServer.frame_post_draw
			await process_frame
			t[on].append((Time.get_ticks_usec() - u) / 1000.0)
	for s in t:
		s.sort()
	var a0: float = t[0][t[0].size() / 2]
	var a1: float = t[1][t[1].size() / 2]
	check("Bildzeit mit 20 Markierungen +-2 %", absf(a1 / a0 - 1.0) <= 0.02, "%.1f -> %.1f ms (%+.1f %%)" % [a0, a1, (a1 / a0 - 1.0) * 100.0])

func coop() -> void:
	var marks = w.map_marks
	var mv = w.map_view
	var log := OS.get_environment("PW_BOT_LOG")
	await wait(1.0)
	var at: Vector3 = p.position
	await key(KEY_L)
	await type("Geheim")
	await key(KEY_ENTER)
	var pid := OS.create_process("python3", [ProjectSettings.globalize_path("res://tools/map_marks_bot.py"), OS.get_environment("PW_PORT"), log, str(at.x + 30.0), str(at.z), OS.get_environment("SRV")])
	await wait(5.0)
	var lines := func() -> Array:
		return Array(FileAccess.get_file_as_string(log).strip_edges().split("\n", false)).map(func(s): return JSON.parse_string(s))
	var got: Array = lines.call()
	check("privat: Mitspieler bekommt nichts (weder beim Beitritt noch danach)", got.size() == 1 and got[0]["welcome"] and (got[0]["marks"] as Array).is_empty(), str(got))
	await key(KEY_M)
	await wait(1.0)
	var theirs: Array = mv.mark_shown.filter(func(e): return not e["own"])
	check("Mitspieler-Marke mit Name und Entfernung", theirs.size() == 1 and str(theirs[0]["text"]).begins_with("Bens Stern ") and absf(float(theirs[0]["dist"]) - 50.0) <= 1.0, str(theirs))
	if theirs.size() == 1:
		var col: Color = theirs[0]["color"]
		var a := await shot()
		var keep: Dictionary = mv.mate_marks.duplicate()
		mv.mate_marks.clear()
		await frames(3)
		var c := await shot()
		mv.mate_marks.merge(keep)
		var box := on_screen(mv._you, theirs[0]["px"], 10.0)
		check("in Spielerfarbe im Bild", col_px(a, col, box) - col_px(c, col, box) >= 20 and not col.is_equal_approx(Color(0.35, 0.92, 1.0)), "%s %d Pixel" % [col, col_px(a, col, box) - col_px(c, col, box)])
	await click(node("MarkShare"))
	await wait(2.0)
	got = lines.call()
	var last: Array = got[-1].get("list", []) if got.size() > 1 else []
	check("Schalter an: Mitspieler bekommt die Marke", marks.shared and last.size() == 1 and last[0][5] == "Geheim" and absf(float(last[0][2]) - at.x) <= 0.5, str(got))
	await click(node("MarkShare"))
	await wait(2.0)
	got = lines.call()
	check("Schalter aus: zurueckgenommen", not marks.shared and got.size() == 3 and (got[-1]["list"] as Array).is_empty(), str(got))
	OS.kill(pid)
