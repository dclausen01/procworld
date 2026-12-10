extends SceneTree

## T350: Startbildschirm. Alles ueber den echten Spielweg: Tasten mit Input.parse_input_event, echte Bilder und Physikschritte, nach jedem
## Ausloeser 1-2 s weiterlaufen lassen. Aufruf ueber tools/start_screen_check.sh (startet einen Wegwerf-Hub, eigene Ordner fuer Einstellungen
## und Einzelspieler-Welten). Argumente: -- --hub 127.0.0.1:<port> --hubdata <ordner>
##  A Bedienung: Hauptpunkte per Pfeiltaste erreichbar, Fokus sichtbar (goldener Rahmen), Enter oeffnet, Esc eine Ebene zurueck, Esc auf der
##    Hauptseite laesst einen fokussierten Knopf stehen (kein toter Zustand).
##  B Optionen: Formstufe, Grafik sparsam, Name ueber Tasten geaendert -> Spieler-Datei und join.cfg (nach Neuladen).
##  C Einzelspieler: Grenzfaelle ../boese, 2 und 25 Zeichen abgelehnt (Liste unveraendert); "Testinsel" (Klein) startet, F5 -> Stand im Ordner.
##  D Zweiter Start: "Weiterspielen" nennt Testinsel, "testinsel" ist Dublette, Weiterspielen laedt den Stand (gleicher Seed).
##  E Hub: Liste vom Hub, Welt "Klassenfahrt" im Hub anlegen -> Datei auf dem Hub, Beitritt, Welt laeuft.
##  F Hub: falsches Passwort -> Meldung, Menue bleibt; Hub offline -> Meldung, Hub-Liste unveraendert.

var fails := 0
var SW: GDScript   ## SoloWorlds, dynamisch geladen: im alten Stand (Gegenprobe) fehlt die Klasse, die Pruefung meldet dann FAIL statt Parse-Fehler
var hub_addr := ""
var hub_data := ""

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func physics(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	var n := 0
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0) or n < int(sec * 30):
		await physics_frame
		n += 1

func key(code: Key, shift := false, ctrl := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		e.shift_pressed = shift
		e.ctrl_pressed = ctrl
		Input.parse_input_event(e)
		await process_frame

func type_text(t: String) -> void:
	var f := focus() as LineEdit   # alten Inhalt per Ende + Ruecktaste loeschen
	await key(KEY_END)
	for i in (f.text.length() if f != null else 0):
		await key(KEY_BACKSPACE)
	for ch in t:
		for down in [true, false]:
			var e := InputEventKey.new()
			e.unicode = ch.unicode_at(0)
			e.keycode = OS.find_keycode_from_string(ch.to_upper()) if ch != " " else KEY_SPACE
			e.pressed = down
			Input.parse_input_event(e)
		await process_frame

func focus() -> Control:
	return root.get_viewport().gui_get_focus_owner()

func fname() -> String:
	var f := focus()
	return str(f.name) if f != null else "<keiner>"

## Fokus per Pfeiltaste bis zum Knoten `target` bewegen (hoechstens n Schritte). true = erreicht.
## Erst in Richtung `code`, dann zurueck in die Gegenrichtung (der Fokus springt am Ende der Liste nicht um).
func walk_to(target: Control, code: Key = KEY_DOWN, n := 10) -> bool:
	for dir in [code, KEY_UP if code == KEY_DOWN else KEY_DOWN]:
		for i in n:
			if focus() == target:
				return true
			await key(dir)
	return focus() == target

func new_world() -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--start-screen"])
	if "menu_quit" in w:
		w.menu_quit = func(): print("INFO Beenden gewaehlt")
	root.add_child(w)
	var t := 0
	while w.menu_nodes.is_empty() and t < 600:
		await process_frame
		t += 1
	await frames(10)
	return w

func wait_player(w: Node, max_frames := 6000) -> bool:
	var t := 0
	while w.player == null and t < max_frames:
		await process_frame
		t += 1
	return w.player != null

func drop(w: Node) -> void:
	if w.has_method("quit_clean"):
		await w.quit_clean()
	w.queue_free()
	await frames(5)

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	hub_addr = a[a.find("--hub") + 1] if a.has("--hub") else ""
	SW = load("res://scripts/solo_worlds.gd") if ResourceLoader.exists("res://scripts/solo_worlds.gd") else null
	hub_data = a[a.find("--hubdata") + 1] if a.has("--hubdata") else ""
	var cfg_backup := FileAccess.get_file_as_string(WorldJoin.CFG_PATH) if FileAccess.file_exists(WorldJoin.CFG_PATH) else ""
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldJoin.CFG_PATH))
	WorldJoin.save_cfg(hub_addr, "testwelt", "Spieler")
	PlayerSettings.reload()
	await _run()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldJoin.CFG_PATH))
	if cfg_backup != "":
		var f := FileAccess.open(WorldJoin.CFG_PATH, FileAccess.WRITE)
		f.store_string(cfg_backup)
		f.close()
	print("START-SCREEN %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

## Rechteck eines Knopfes in Fensterpixeln (Dehnung canvas_items).
func px_rect(c: Control) -> Rect2i:
	var r := c.get_global_rect()
	var t := root.get_final_transform()
	return Rect2i(Vector2i(t * r.position), Vector2i(t * r.end - t * r.position))

## Schrifthelligkeit: Mittel der hellsten 3 % im Inneren des Knopfes.
func text_light(img: Image, r: Rect2i) -> float:
	var v := []
	for y in range(r.position.y + 6, r.end.y - 6):
		for x in range(r.position.x + 6, r.end.x - 6):
			v.append(img.get_pixel(x, y).get_luminance())
	v.sort()
	var n := maxi(1, v.size() * 3 / 100)
	var sum := 0.0
	for i in n:
		sum += v[v.size() - 1 - i]
	return sum / n

## Goldene Pixel im Randstreifen (5 px) des Knopfes.
func gold_ring(img: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y - 1, r.end.y + 1):
		for x in range(r.position.x - 1, r.end.x + 1):
			if x >= r.position.x + 5 and x < r.end.x - 5 and y >= r.position.y + 5 and y < r.end.y - 5:
				continue
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.6 and c.b < 0.55 and c.r - c.b > 0.35:
				n += 1
	return n

## T395: im Bild - gesperrter Knopf sichtbar blasser als ein aktiver, Fokusrahmen auf "Welt waehlen".
func measure_locked(n: Dictionary) -> void:
	for i in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://renders/t395_start.png")
	var off := text_light(img, px_rect(n["continue"]))
	var on := text_light(img, px_rect(n["new_world"]))
	check("A im Bild: gesperrtes Weiterspielen mindestens 10 % blasser als ein aktiver Knopf", on > 0.0 and (on - off) / on >= 0.10, "gesperrt %.3f, aktiv %.3f" % [off, on])
	var g_choose := gold_ring(img, px_rect(n["choose"]))
	var g_cont := gold_ring(img, px_rect(n["continue"]))
	check("A im Bild: goldener Rahmen auf Welt waehlen, nicht auf Weiterspielen", g_choose >= 300 and g_cont < 50, "waehlen %d, weiterspielen %d Pixel" % [g_choose, g_cont])

func _run() -> void:
	# ---------------------------------------------------------------- A Bedienung
	var w = await new_world()
	var n: Dictionary = w.menu_nodes
	if not n.has("continue") or SW == null:
		check("A Startbildschirm mit Weiterspielen/Welt waehlen/Neue Welt/Optionen/Beenden", false, "Knoten: %s" % str(n.keys()))
		return
	var sc = w.start_screen
	check("A ohne Spielstand: Weiterspielen gesperrt, Fokus auf Welt waehlen", (n["continue"] as Button).disabled and focus() == n["choose"], fname())
	await measure_locked(n)
	var reached := []
	for k in ["new_world", "options", "quit"]:
		if await walk_to(n[k]):
			reached.append(k)
	var up_ok: bool = await walk_to(n["choose"], KEY_UP)
	check("A jeder Hauptpunkt per Pfeiltaste erreichbar (runter und wieder hoch)", reached.size() == 3 and up_ok, str(reached))
	var fs := (n["quit"] as Button).get_theme_stylebox("focus") as StyleBoxFlat
	check("A Fokus sichtbar: goldener Rahmen >= 2 px", fs != null and fs.border_width_left >= 2 and fs.border_color.r > 0.9 and fs.border_color.b < 0.7, str(fs.border_width_left if fs else -1))
	await walk_to(n["new_world"])
	await key(KEY_ENTER)
	await physics(1.0)
	check("A Enter auf Neue Welt oeffnet die Seite, Fokus im Namensfeld", sc.page == "neu" and focus() == n["new_name"], "%s / %s" % [sc.page, fname()])
	await key(KEY_ESCAPE)
	await physics(1.0)
	check("A Esc fuehrt zurueck, Fokus wieder auf Neue Welt", sc.page == "haupt" and focus() == n["new_world"], "%s / %s" % [sc.page, fname()])
	await key(KEY_ESCAPE)
	await physics(1.0)
	check("A Esc auf der Hauptseite: bleibt, ein Knopf hat den Fokus (kein toter Zustand)", sc.page == "haupt" and focus() is Button and w.player == null, fname())

	# ---------------------------------------------------------------- B Optionen
	await walk_to(n["options"])
	await key(KEY_ENTER)
	await frames(5)
	check("B Optionen offen, Fokus im Namensfeld", sc.page == "optionen" and focus() == n["name"], fname())
	await type_text("Testerin")
	await key(KEY_TAB)   # Name -> Adresse
	await key(KEY_TAB)   # -> Formstufe
	var form_before: int = PlayerSettings.get_int(FormStyle.KEY)
	var form_target := 2 if form_before != 2 else 0
	print("INFO Fokus vor der Formstufe: ", fname())
	if focus() == n["form"]:
		await key(KEY_ENTER)   # Liste oeffnet sich
		await frames(5)
		print("INFO Fokus in der Liste: ", fname(), " Popup offen: ", (n["form"] as OptionButton).get_popup().visible)
		for i in absi(form_target - form_before):   # die Liste beginnt beim aktuellen Eintrag (und springt am Ende um)
			await key(KEY_UP if form_target < form_before else KEY_DOWN)
		await key(KEY_ENTER)
		await frames(5)
	await walk_to(n["gfx"])
	var gfx_before := PlayerSettings.get_bool("gfx_low")
	await key(KEY_ENTER)
	await physics(1.0)
	await walk_to(n["name"], KEY_UP)
	await key(KEY_ESCAPE)   # Esc aus dem Feld: zurueck, Name wird gesichert
	await physics(1.0)
	PlayerSettings.reload()
	check("B Formstufe ueber die Liste gewaehlt und gespeichert (Spieler-Datei)", PlayerSettings.get_int(FormStyle.KEY) == form_target and FormStyle.level == form_target, "%d -> %d" % [form_before, PlayerSettings.get_int(FormStyle.KEY)])
	check("B Grafik sparsam umgeschaltet und gespeichert", PlayerSettings.get_bool("gfx_low") == not gfx_before, str(PlayerSettings.get_bool("gfx_low")))
	check("B Name in join.cfg, Esc fuehrt zurueck", WorldJoin.load_cfg()["name"] == "Testerin" and sc.page == "haupt", WorldJoin.load_cfg()["name"])
	PlayerSettings.set_bool("gfx_low", gfx_before)   # Einstellung zurueck (eigene Datei je Pruefung, trotzdem sauber)

	# ---------------------------------------------------------------- C Einzelspieler
	await walk_to(n["new_world"])
	await key(KEY_ENTER)
	await frames(5)
	var list_before := JSON.stringify(SW.list())
	for bad: Array in [["../boese", "nur Buchstaben"], ["ab", "3 bis 24"], ["a".repeat(25), "3 bis 24"]]:
		(n["new_name"] as LineEdit).grab_focus()
		await type_text(bad[0])
		await key(KEY_ENTER)
		await physics(0.5)
		var info: String = (n["new_info"] as Label).text
		check("C '%s' abgelehnt (%s), Liste unveraendert, keine Welt gestartet" % [bad[0].substr(0, 10), bad[1]], bad[1] in info and JSON.stringify(SW.list()) == list_before and w.player == null and w.start_screen != null, "%s [Feld: %s]" % [info, (n["new_name"] as LineEdit).text])
	check("C '../boese' legt nirgends eine Datei an", not FileAccess.file_exists(SW.file_for("../boese")) and not FileAccess.file_exists(SW.dir().path_join("../solo_.._boese.json")), "")
	# Weltform "Klein" ueber die Liste waehlen (Tasten), dann Name eingeben und Enter
	(n["preset"] as OptionButton).grab_focus()
	await key(KEY_ENTER)
	await frames(5)
	for i in 2:
		await key(KEY_DOWN)
	await key(KEY_ENTER)
	await frames(5)
	check("C Weltform 'Klein' per Tasten gewaehlt", sc.preset_id() == &"klein", str(sc.preset_id()))
	(n["new_name"] as LineEdit).grab_focus()
	await type_text("Testinsel")
	await key(KEY_ENTER)
	var started: bool = await wait_player(w)
	await physics(2.0)
	check("C Testinsel startet (Welt Klein), Startbildschirm weg", started and absf(w.config.size_m - 1100.0) < 1.0 and w.start_screen == null, "%.0f m" % w.config.size_m)
	var seed_c: int = w.config.world_seed
	await key(KEY_F5)
	await physics(1.0)
	var path: String = SW.file_for("Testinsel")
	var rd := Savegame.read(path)
	check("C F5: Spielstand im ueblichen Ordner (%s), Seed passt" % path.get_file(), rd["ok"] and int(rd["data"]["seed"]) == seed_c, path)
	check("C Einzelspieler-Stand savegame.json nicht angefasst", not FileAccess.file_exists(SW.dir().path_join("savegame.json")), "")
	var pos_c: Vector3 = w.player.global_position
	await drop(w)

	# ---------------------------------------------------------------- D zweiter Start
	w = await new_world()
	n = w.menu_nodes
	sc = w.start_screen
	check("D zweiter Start: Weiterspielen nennt Testinsel und hat den Fokus", not (n["continue"] as Button).disabled and "Testinsel" in (n["continue_sub"] as Label).text and focus() == n["continue"], (n["continue_sub"] as Label).text)
	await walk_to(n["new_world"])
	await key(KEY_ENTER)
	await frames(5)
	var before_d := JSON.stringify(SW.list())
	await type_text("testinsel")
	await key(KEY_ENTER)
	await physics(0.5)
	check("D 'testinsel' als Dublette erkannt (gross/klein), nichts geaendert", "vergeben" in (n["new_info"] as Label).text and JSON.stringify(SW.list()) == before_d and w.player == null, (n["new_info"] as Label).text)
	await key(KEY_ESCAPE)
	await frames(3)
	await walk_to(n["continue"], KEY_UP)
	await key(KEY_ENTER)
	started = await wait_player(w)
	await physics(2.0)
	check("D Weiterspielen laedt Testinsel (gleicher Seed, Position aus dem Stand)", started and w.config.world_seed == seed_c and w.player.global_position.distance_to(pos_c) < 3.0, "Seed %d, %.1f m" % [w.config.world_seed, w.player.global_position.distance_to(pos_c) if started else -1.0])
	await drop(w)

	if hub_addr == "":
		check("E/F Hub-Teil (Aufruf mit --hub)", false, "kein Hub angegeben")
		return
	# ---------------------------------------------------------------- E Hub: Liste, anlegen, beitreten
	w = await new_world()
	n = w.menu_nodes
	sc = w.start_screen
	await walk_to(n["choose"], KEY_DOWN)
	await key(KEY_ENTER)
	await frames(3)
	await key(KEY_RIGHT)   # Reiter Einzelspieler -> Im Hub
	await key(KEY_ENTER)
	var t := 0
	while sc.hub_names().is_empty() and t < 400:
		await process_frame
		t += 1
	await physics(1.0)
	var hub_before: Array = sc.hub_names()
	check("E Liste vom Hub: hauptwelt, testwelt, klasse2, klasse3", hub_before.has("testwelt") and hub_before.has("klasse3") and hub_before.size() == 4, str(hub_before))
	await key(KEY_ESCAPE)
	await frames(3)
	await walk_to(n["new_world"])
	await key(KEY_ENTER)
	await frames(3)
	(n["neu_tab_solo"] as Button).grab_focus()
	await key(KEY_RIGHT)
	await key(KEY_ENTER)
	await frames(3)
	(n["new_name"] as LineEdit).grab_focus()
	await type_text("Klassenfahrt")
	for f: Array in [["new_pw", "geheim1"], ["new_pw2", "geheim1"], ["create_pw", "anlegen-darf-ich"]]:
		(n[f[0]] as LineEdit).grab_focus()
		await type_text(f[1])
	await key(KEY_ENTER)   # Enter im letzten Feld legt an
	started = await wait_player(w, 1500)
	await physics(2.0)
	print("INFO nach Anlegen: ", (n["new_info"] as Label).text if is_instance_valid(n["new_info"]) else "(Menue zu)", " / ", (n["info"] as Label).text if is_instance_valid(n["info"]) else "")
	var hub_file := hub_data.path_join("Klassenfahrt/save.json")
	check("E Klassenfahrt im Hub angelegt: Datei auf dem Hub", FileAccess.file_exists(hub_file), hub_file)
	check("E danach beigetreten, Welt laeuft mit dem Hub", started and w.hub != null and w.hub.online and w.hub.welt == "Klassenfahrt", (n["new_info"] as Label).text if is_instance_valid(n["new_info"]) else "")
	await drop(w)

	# ---------------------------------------------------------------- F falsches Passwort, Hub offline
	w = await new_world()
	n = w.menu_nodes
	sc = w.start_screen
	check("F dritter Start: Weiterspielen nennt die Hub-Welt", "Klassenfahrt" in (n["continue_sub"] as Label).text, (n["continue_sub"] as Label).text)
	w.menu_show("hub_waehlen")
	t = 0
	while sc.hub_names().size() < 5 and t < 400:
		await process_frame
		t += 1
	var hub_list: Array = sc.hub_names()
	check("F Liste nennt Klassenfahrt ohne Neustart des Hubs", hub_list.has("Klassenfahrt"), str(hub_list))
	(n["welt"] as LineEdit).grab_focus()
	await type_text("Klassenfahrt")
	(n["pw"] as LineEdit).grab_focus()
	await type_text("falsch99")
	await key(KEY_ENTER)
	t = 0
	while "Passwort falsch" not in (n["info"] as Label).text and t < 600:
		await process_frame
		t += 1
	await physics(1.0)
	check("F falsches Passwort: Meldung, Menue bleibt", "Passwort falsch" in (n["info"] as Label).text and w.player == null and w.start_screen != null, (n["info"] as Label).text)
	await key(KEY_ESCAPE)
	await walk_to(n["options"])
	await key(KEY_ENTER)
	await key(KEY_TAB)
	await type_text("127.0.0.1:1")
	await key(KEY_ESCAPE)
	await frames(3)
	w.menu_show("hub_waehlen")
	t = 0
	while "erreichbar" not in (n["info"] as Label).text and t < 900:
		await process_frame
		t += 1
	await physics(1.0)
	check("F Hub offline: Meldung, Liste unveraendert", "nicht erreichbar" in (n["info"] as Label).text and sc.hub_names() == hub_list, "%s / %s" % [(n["info"] as Label).text, str(sc.hub_names())])
	await drop(w)
