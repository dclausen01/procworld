extends SceneTree

## T379: Pause-Menue und Rueckweg ins Startmenue. Eingaben ueber Input.parse_input_event; Knoepfe per Fokus + Eingabetaste.
## Allein (mit Fenster): Welt "Pausetest" ueber das echte Startmenue starten. (1) Esc oeffnet (5 Punkte, im Bild), Weltzeit steht 5 s, Esc schliesst,
## Weltzeit laeuft. (2) Rezeptpanel offen: Esc schliesst erst das. (3) Kochen laeuft: Menue erst nach Abbruch (Kochzustand von Hand gesetzt).
## (4) Beenden nur mit Rueckfrage. (5) Speichern scheitert: Meldung, kein Wechsel. (6) Zum Startmenue: Datei wie nach F5, Startmenue sichtbar,
## erneutes Laden liefert denselben Stand. "coop" (kopflos, eigener Hub): ein Beobachter sieht den Spieler gehen. Gegenprobe Stand 2941: Esc oeffnet nichts.
var fails := 0
var w: Node
var quits := [0]
var seen := []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func frames(n: int) -> void:
	for i in n:
		await process_frame

func seconds(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await process_frame

func menu() -> Node:
	return w.get_node_or_null("PauseMenu")

func is_menu() -> bool:
	return menu() != null and menu().is_open

func press(id: String) -> void:
	if menu() == null:
		return
	(menu().nodes[id] as Button).grab_focus()
	key(KEY_ENTER)
	await frames(4)

func world_in_root(except: Node) -> Node:
	for c in root.get_children():
		if c != except and c.has_method("back_to_menu") and not c.is_queued_for_deletion():
			return c
	return null

## Startmenue -> "Weiterspielen" -> Welt steht.
func continue_game() -> bool:
	for i in 600:
		await process_frame
		if w.start_screen != null:
			break
	if w.start_screen == null:
		return false
	await frames(5)
	(w.start_screen.nodes["continue"] as Button).pressed.emit()
	return await ToolGuard.await_world(self, w)

func state() -> Dictionary:
	return {"pos": w.player.position.snapped(Vector3.ONE * 0.1), "inv": str(w.inventory.items), "seed": w.config.world_seed}

func read_save(path: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	return d if typeof(d) == TYPE_DICTIONARY else {}

func differing(a: Dictionary, b: Dictionary) -> Array:
	var out := []
	for k in a:
		if not b.has(k) or str(a[k]) != str(b[k]):
			out.append(k)
	for k in b:
		if not a.has(k):
			out.append(k)
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	if "coop" in OS.get_cmdline_user_args():
		await coop()
	else:
		await solo()
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)

func solo() -> void:
	var r: Dictionary = SoloWorlds.add("Pausetest", 1337, &"klein")
	WorldJoin.save_last("solo", "Pausetest")
	var path := str(r["entry"]["file"])
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--nichts"])   # keine --seed: das Startmenue erscheint
	root.add_child(w)
	if not await continue_game():
		check("Welt ueber das Startmenue gestartet", false)
		return
	await seconds(1.0)
	w.inventory.items[&"wood"] = 7
	# (1) Esc
	var before: Image = null
	await RenderingServer.frame_post_draw
	before = root.get_texture().get_image()
	key(KEY_ESCAPE)
	await frames(6)
	check("Esc oeffnet das Pause-Menue (Gegenprobe: alter Stand nichts)", is_menu())
	if not is_menu():
		return
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://renders")
	img.save_png("res://renders/t379_pause.png")
	var texts := []
	var bright := []
	for it in ["resume", "save", "options", "menu", "quit"]:
		var b: Button = menu().nodes[it]
		var xf: Transform2D = root.get_final_transform() * b.get_global_transform_with_canvas()
		var rect := Rect2i(Vector2i(xf * Vector2.ZERO), Vector2i(xf.basis_xform(b.size)))
		var n := 0
		for y in range(maxi(rect.position.y + 4, 0), mini(rect.end.y - 4, img.get_height())):
			for x in range(maxi(rect.position.x + 6, 0), mini(rect.end.x - 6, img.get_width())):
				if img.get_pixel(x, y).get_luminance() > 0.7:
					n += 1
		texts.append(b.text)
		bright.append(n)
	check("5 Punkte im Bild lesbar (je >= 30 helle Schriftpixel im Knopf)", bright.min() >= 30 and texts == ["Weiterspielen", "Speichern", "Optionen", "Zum Startmenue", "Beenden"], "%s %s" % [str(texts), str(bright)])
	var h0: float = w.time_of_day.hour
	var p0: Vector3 = w.player.position
	await seconds(5.0)
	check("Pause: Weltzeit nach 5 s unveraendert", w.time_of_day.hour == h0 and w.player.position == p0 and paused, "%.5f -> %.5f" % [h0, w.time_of_day.hour])
	key(KEY_ESCAPE)
	await frames(4)
	await seconds(1.0)
	check("Esc schliesst, die Welt laeuft weiter", not is_menu() and not paused and w.time_of_day.hour != h0, "%.5f" % w.time_of_day.hour)
	# Optionen
	key(KEY_ESCAPE)
	await frames(4)
	await press("options")
	var opt: bool = w.cheat.is_open
	key(KEY_ESCAPE)
	await frames(6)
	check("Optionen oeffnet die Einstellungen, Esc fuehrt ins Pause-Menue zurueck", opt and not w.cheat.is_open and is_menu())
	await press("resume")
	check("Weiterspielen schliesst", not is_menu() and not paused)
	# (2) Panel
	key(KEY_TAB)
	await frames(4)
	var had: bool = w.ui.panel_open
	key(KEY_ESCAPE)
	await frames(4)
	check("Rezeptpanel offen: Esc schliesst erst das Panel", had and not w.ui.panel_open and not is_menu())
	# (3) Kochen
	w.cooking.set_process(false)
	w.cooking.active = {"fire": -1, "pot": -1, "left": 5.0, "cost": {}}
	key(KEY_ESCAPE)
	await frames(10)
	var held: bool = not is_menu() and not paused
	w.cooking.abort("weggegangen")
	await frames(6)
	check("Kochen laeuft: Menue erst nach Abschluss/Abbruch", held and is_menu() and w.cooking.active.is_empty(), "vorher zu=%s" % str(held))
	w.cooking.set_process(true)
	await press("resume")
	# (4) Beenden
	w.menu_quit = func(): quits[0] += 1
	key(KEY_ESCAPE)
	await frames(4)
	await press("quit")
	var asked: bool = (menu().nodes["quit_no"] as Button).is_visible_in_tree() and quits[0] == 0
	await press("quit_no")
	check("Beenden fragt nach; Nein kehrt ins Spiel zurueck", asked and quits[0] == 0 and not is_menu() and not paused)
	key(KEY_ESCAPE)
	await frames(4)
	await press("quit")
	await press("quit_yes")
	await frames(10)
	check("Beenden mit Ja: gespeichert und beendet", quits[0] == 1 and FileAccess.file_exists(path), str(quits[0]))
	# (5) Speichern scheitert: Pfad unterhalb einer Datei
	var f := FileAccess.open("user://t379_sperre", FileAccess.WRITE)
	f.store_string("x")
	f.close()
	var good: String = w.solo_path
	w.solo_path = "user://t379_sperre/stand.json"
	key(KEY_ESCAPE)
	await frames(4)
	await press("menu")
	await seconds(1.0)
	var h1: float = w.time_of_day.hour
	await seconds(0.5)
	check("Speichern scheitert: kein Wechsel, Spiel laeuft weiter", is_instance_valid(w) and w.is_inside_tree() and w.player != null and w.start_screen == null and not paused and not is_menu() and w.time_of_day.hour != h1)
	w.solo_path = good
	# (6) Zum Startmenue
	w.time_of_day.hours_per_second = 0.0
	w.player.set_physics_process(false)
	await frames(3)
	key(KEY_F5)
	await frames(3)
	var f5 := read_save(path)
	var want := state()
	key(KEY_ESCAPE)
	await frames(4)
	await press("menu")
	var old := w
	var nw: Node = null
	for i in 900:
		await process_frame
		nw = world_in_root(old if is_instance_valid(old) else null)
		if nw != null and nw.start_screen != null:
			break
	var at_menu: bool = nw != null and nw.start_screen != null and nw.player == null
	check("Zum Startmenue: Startbildschirm sichtbar, alte Welt weg, nicht pausiert", at_menu and not is_instance_valid(old) and not paused)
	if not at_menu:
		return
	var diff := differing(f5, read_save(path))
	check("Spielstand geschrieben und gleich dem F5-Stand", not f5.is_empty() and diff.is_empty(), "abweichend: %s" % str(diff))
	w = nw
	await frames(10)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://renders/t379_startmenue.png")
	check("Welt in der Liste waehlbar", not SoloWorlds.find("Pausetest").is_empty() and not (w.start_screen.nodes["continue"] as Button).disabled)
	if await continue_game():
		await frames(5)
		var got := state()
		check("Erneutes Laden: Ort, Inventar und Seed wie vorher", got["inv"] == want["inv"] and got["seed"] == want["seed"] and (got["pos"] as Vector3).distance_to(want["pos"]) < 0.5, "%s / %s" % [str(want["pos"]), str(got["pos"])])
		key(KEY_ESCAPE)
		await frames(4)
		check("Auch in der neu geladenen Welt oeffnet Esc das Menue", is_menu())
	else:
		check("Erneutes Laden", false)

func coop() -> void:
	var args := OS.get_cmdline_user_args()
	var ep := args[args.find("--hub") + 1].split(":")
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var other := HubLink.new()
	other.message.connect(func(d): seen.append(d))
	root.add_child(other)
	other.open(ep[0], int(ep[1]), "Beobachter", "testwelt", "test", {})
	await seconds(4.0)
	key(KEY_ESCAPE)
	await frames(4)
	check("Koop: Menue offen, Welt wird nicht angehalten", is_menu() and not paused)
	if not is_menu():
		return
	seen.clear()
	await press("menu")
	await seconds(5.0)
	var leave := []
	for d in seen:
		if d.get("t") == "players" and d.get("event") == "leave":
			leave.append(d)
	var left: int = (leave[0]["players"] as Array).size() if leave.size() > 0 else -1
	check("Koop: der andere sieht den Abgang, danach 1 Spieler", leave.size() == 1 and left == 1, "leave %d, Spieler %d" % [leave.size(), left])
	var nw := world_in_root(null)
	check("Koop: eigener Client steht im Startmenue", nw != null and nw.start_screen != null and nw.hub == null)
	other.close()
