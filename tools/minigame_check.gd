extends SceneTree

## T470: leuchtender Stein und Mini-Spiel. Aufruf ueber tools/minigame_check.sh.
var fails := 0
var w: Node
var calls: Array[String] = []
var answer := OK
var gs   ## scripts/glow_stone.gd, erst zur Laufzeit geladen: am alten Stand soll die Pruefung rot werden, nicht am Uebersetzen scheitern

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)

func click(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.position = at
		e.global_position = at
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)

## Summe der Helligkeit und Zahl heller Pixel im 40x40-Fenster um die Projektion des Steins.
func window(img: Image, at: Vector2) -> Vector2:
	var sum := 0.0
	var bright := 0
	for y in range(int(at.y) - 20, int(at.y) + 20):
		for x in range(int(at.x) - 20, int(at.x) + 20):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var c := img.get_pixel(x, y)
			var l := 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			sum += l
			if l > 0.5:
				bright += 1
	return Vector2(bright, sum)

func _initialize() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	var ok: bool = await ToolGuard.await_world(self, w)
	var stone = w.get("stone")
	if stone != null:
		gs = load("res://scripts/glow_stone.gd")
	check("Stein in der Start-Hoehle des Heimatsegments", ok and stone != null)
	if not ok or stone == null:
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w.creatures.visible = false
	w.creatures.set_process(false)
	w.creatures.set_physics_process(false)
	var pl: PlayerController = w.player
	var i: int = stone.cave_i
	var c: Dictionary = w.caves.caves[i]
	var d: Vector2 = c["dir"]
	var mouth: Vector3 = c["mouth"]
	var door := Vector2(mouth.x, mouth.z) + d * float(c["approach"])
	var at: Vector3 = stone.global_position
	var away := Vector2(at.x, at.z).distance_to(door)
	# in die Hoehle: am Eingang beginnen und die Gaenge entlang (wie beim Laufen)
	pl.set_physics_process(false)
	var segs: Array = c["segs"]
	var last: Dictionary = segs[segs.size() - 1]
	var first: Dictionary = segs[0]
	var turn: float = float(first["len"]) if segs.size() == 1 else clampf(CaveWorld._tl(first, Vector2((last["a"] as Vector3).x, (last["a"] as Vector3).z)).x, 0.0, float(first["len"]))
	var path: Array[Vector3] = [CaveWorld._pt(first, -1.0, 0.0, 0.0)]
	for k in 60:
		path.append(CaveWorld._pt(first, turn * k / 59.0, 0.0, 0.0))
	if segs.size() > 1:
		for k in 40:
			path.append(CaveWorld._pt(last, maxf(float(last["len"]) - 4.0, 0.0) * k / 39.0, 0.0, 0.0))
	for q in path:
		pl.position = w.caves.resolve(q)
		w.caves.tick(pl.position)
	var floor_y: float = w.caves.floor_at(at.x, at.z)
	check("Stein auf dem Boden (+0,2 m), > 10 m vom Eingang", w.caves.inside and absf(at.y - floor_y - 0.2) < 0.02 and away > 10.0, "Hoehe %.3f m, Abstand %.1f m, drinnen %s" % [at.y - floor_y, away, str(w.caves.inside)])
	if not w.caves.inside:
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return
	check("anderes Segment: kein Stein", gs.place(_derive(false)).is_empty() and not gs.place(_derive(true)).is_empty())

	# Sicht aus 3 m
	var back := Vector2(pl.position.x - at.x, pl.position.z - at.z).normalized()
	var stand := Vector2(at.x, at.z) + back * 3.0
	var aim := func(from: Vector2) -> void:
		pl.position = w.caves.resolve(Vector3(from.x, w.caves.floor_at(from.x, from.y), from.y))
		pl.yaw = atan2(-(at.x - pl.position.x), -(at.z - pl.position.z))
		pl.rotation.y = pl.yaw
		pl.pitch = atan2(at.y - (pl.position.y + pl.camera.position.y), Vector2(at.x - pl.position.x, at.z - pl.position.z).length())
		pl.camera.rotation.x = pl.pitch
		w.caves.tick(pl.position)
	aim.call(stand)
	await frames(10)
	var hud: Array = root.find_children("*", "CanvasLayer", true, false).filter(func(l): return l.visible and not stone.is_ancestor_of(l))
	for l in hud:
		l.visible = false   # Schrift in der Bildmitte zaehlte sonst als helle Pixel
	var seen := []
	for hour in [12.0, 23.0]:
		w.time_of_day.hour = hour
		var img := await shot()
		seen.append(window(img, pl.camera.unproject_position(at)))
		var dir := OS.get_environment("PW_STONE_SHOTS")
		if dir != "":
			img.save_png(dir + "/stein_%02d.png" % int(hour))
	stone.visible = false
	stone.set_process(false)
	var without := window(await shot(), pl.camera.unproject_position(at))
	stone.set_process(true)
	for l in hud:
		l.visible = true
	var dist := Vector2(pl.position.x - at.x, pl.position.z - at.z).length()
	check("aus 3 m im Bild: >= 40 helle Pixel im 40x40-Fenster, ohne Stein weniger", seen[0].x >= 40 and seen[1].x >= 40 and without.x < 20, "Abstand %.1f m, tags %d, nachts %d, ohne %d" % [dist, seen[0].x, seen[1].x, without.x])
	check("nachts staerker als tags", seen[1].y > seen[0].y * 1.02, "%.0f gegen %.0f" % [seen[1].y, seen[0].y])

	# Dialog
	gs.opener = func(path_: String) -> int:
		calls.append(path_)
		return answer
	aim.call(Vector2(at.x, at.z) + back * 3.0)
	await frames(5)
	await key(KEY_E)
	check("E aus 3 m: kein Dialog", stone.mode == "")
	aim.call(Vector2(at.x, at.z) + back * 1.6)
	await frames(5)
	await key(KEY_E)
	var panel: Control = stone.find_child("StonePanel", true, false)
	var yes: Button = stone.find_child("StoneYes", true, false)
	var no: Button = stone.find_child("StoneNo", true, false)
	var text: Label = stone.find_child("StoneText", true, false)
	await shot()
	var inside_view := root.get_visible_rect().encloses(panel.get_global_rect())
	check("E in 2 m: Frage woertlich mit beiden Knoepfen, im Bild", stone.mode == "frage" and panel.is_visible_in_tree() and inside_view and text.text == "Hier ist etwas Seltsames … ein leuchtender Stein. Beruehren?" and yes.text == "Beruehren" and no.text == "Lieber nicht", "'%s'" % text.text)
	var dir2 := OS.get_environment("PW_STONE_SHOTS")
	if dir2 != "":
		(await shot()).save_png(dir2 + "/stein_dialog.png")
	await key(KEY_ESCAPE)
	await frames(3)
	check("Esc: zu, kein Aufruf, kein Pausenmenue", stone.mode == "" and calls.is_empty() and not paused and not w.pause_menu.is_open)
	await key(KEY_E)
	await key(KEY_RIGHT)
	await key(KEY_ENTER)
	check("Rechts + Enter = Lieber nicht: zu, kein Aufruf", stone.mode == "" and calls.is_empty() and not pl.ui_blocked)
	await key(KEY_E)
	await click(no.get_global_rect().get_center())
	check("Klick auf Lieber nicht: zu, kein Aufruf", stone.mode == "" and calls.is_empty())
	await key(KEY_E)
	await key(KEY_RIGHT)
	await key(KEY_LEFT)
	await key(KEY_ENTER)
	var target := calls[0] if calls.size() == 1 else ""
	check("Links + Enter = Beruehren: shell_open mit .../dungeon_des_grauens.html, Spiel pausiert", target.ends_with("/dungeon_des_grauens.html") and target.begins_with("/") and FileAccess.get_file_as_string(target) == FileAccess.get_file_as_string(gs.PAGE) and paused and stone.mode == "laeuft", "%s, pausiert %s" % [target, str(paused)])
	check("Hinweis woertlich", text.text == "Das Mini-Spiel laeuft im Browser - hier weiter mit einem Klick")
	await click(Vector2(100, 100))
	var from := pl.position
	check("Klick: weiter, Steuerung wie vorher", stone.mode == "" and not paused and not pl.ui_blocked and not Modals.any_open(), "pausiert %s" % str(paused))
	answer = FAILED
	await key(KEY_E)
	await key(KEY_ENTER)
	check("kein Browser: Meldung, nicht pausiert", stone.mode == "" and not paused and calls.size() == 2 and not pl.ui_blocked and _has_text(root, "Kein Browser gefunden"))
	answer = OK
	await key(KEY_E)
	check("wiederholbar: Frage kommt erneut", stone.mode == "frage")
	stone.close()
	gs.opener = Callable()   # sonst haelt die statische Variable die Lambda ueber das Ende hinaus
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func _derive(home: bool) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	out.assign(load("res://scripts/caves.gd").callv("derive", [w.terrain, home]))
	return out

func _has_text(n: Node, t: String) -> bool:
	if n is Label and (n as Label).text.contains(t):
		return true
	return n.get_children().any(func(x): return _has_text(x, t))
