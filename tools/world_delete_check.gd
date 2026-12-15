extends SceneTree

## T404: Welten im Startmenue loeschen (Einzelspieler mit Papierkorb, Hub mit Anlege-Passwort). Alles ueber den echten Spielweg: Tasten und Eingaben
## ueber Input.parse_input_event, echte Bilder, nach jedem Ausloeser weiterlaufen lassen. Aufruf ueber tools/world_delete_check.sh (Wegwerf-Hub,
## eigene Ordner). Argumente: -- --hub 127.0.0.1:<port> --hubdata <ordner>
##  A Einzelspieler: Loeschen-Knopf je Zeile (Bild), falscher Name -> nichts, Entf + richtiger Name -> Papierkorb, Wiederherstellen (Stand byteweise gleich,
##    Seed und 3 Module), letzte Welt gesperrt (Meldung im Bild >= 100 Pixel), Papierkorb leeren mit eigener Rueckfrage.
##  B Hub: Liste, falsches Passwort (Welt-Passwort statt Anlege-Passwort) -> abgelehnt, 2 Mitspieler -> abgelehnt, danach loeschen, Beitritt auf die
##    geloeschte Welt -> klare Meldung unter 3 s, andere Hub-Welten unveraendert.
var fails := 0
var SW: GDScript
var hub_addr := ""
var hub_data := ""
var create_pw := "anlegen-darf-ich"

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

func key(code: Key, shift := false) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		e.shift_pressed = shift
		Input.parse_input_event(e)
		await process_frame
	await process_frame

func type_text(t: String) -> void:
	var f := focus() as LineEdit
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

## Knopf "druecken" wie ein Spieler: Fokus darauf, Enter.
func press(b: Control) -> void:
	b.grab_focus()
	await frames(2)
	await key(KEY_ENTER)
	await frames(4)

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

func px_rect(c: Control) -> Rect2i:
	var r := c.get_global_rect()
	var t := root.get_final_transform()
	return Rect2i(Vector2i(t * r.position), Vector2i(t * r.end - t * r.position))

func shot() -> Image:
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func diff_px(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, a.get_width())):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
				n += 1
	return n

## Sichtbare Schriftpixel eines Labels: Bild mit gegen Bild ohne Text (modulate.a = 0), Rauschen des Hintergrunds vorher gemessen.
func text_px(l: Label) -> Array:
	var r := px_rect(l)
	var a := await shot()
	var a2 := await shot()
	var noise := diff_px(a, a2, r)
	l.modulate.a = 0.0
	var b := await shot()
	l.modulate.a = 1.0
	await frames(2)
	return [diff_px(a, b, r), noise]

func sha(p: String) -> String:
	return FileAccess.get_sha256(p) if FileAccess.file_exists(p) else ""

func solo_rows(sc) -> int:
	return (sc.nodes["solo_list"] as VBoxContainer).get_child_count()

func ask_hub(msg: Dictionary, want: String) -> Dictionary:
	var ep := WorldJoin.hub_endpoint(hub_addr)
	msg["protocol"] = Updater.proto()
	return await HubQuery.ask(self, ep[0], ep[1], ep[2], msg, want)

func hub_modules(wname: String) -> int:
	var p := hub_data.path_join(wname).path_join("save.json")
	if not FileAccess.file_exists(p):
		return -1
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(p))
	return ((d.get("builder", {}) as Dictionary).get("pieces", []) as Array).size() if typeof(d) == TYPE_DICTIONARY else -1

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	hub_addr = a[a.find("--hub") + 1] if a.has("--hub") else ""
	hub_data = a[a.find("--hubdata") + 1] if a.has("--hubdata") else ""
	if a.has("--createpw"):
		create_pw = a[a.find("--createpw") + 1]
	SW = load("res://scripts/solo_worlds.gd")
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
	print("WELT-LOESCHEN %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func _run() -> void:
	# ---------------------------------------------------------------- Aufbau: drei Welten mit Spielstand (3 Module je Welt)
	var w = await new_world()
	var n: Dictionary = w.menu_nodes
	var sc = w.start_screen
	if not sc.nodes.has("trash_open"):
		check("A Loeschen im Startmenue vorhanden (Papierkorb-Knopf)", false, "alter Stand")
		return
	for nm in ["Alpha", "Beta", "Gamma"]:
		SW.add(nm, 4000 + nm.length() * 7 + nm.unicode_at(0), &"klein")
	var base := Savegame.parse(Savegame.to_text(_template(w)))
	if not base["ok"]:
		check("Aufbau: Vorlage fuer Spielstaende", false, str(base["error"]))
		return
	for nm in ["Alpha", "Beta", "Gamma"]:
		var e: Dictionary = SW.find(nm)
		var d: Dictionary = (base["data"] as Dictionary).duplicate(true)
		d["seed"] = int(e["seed"])
		d["builder"] = {"pieces": [_piece(0, 4.0), _piece(1, 7.0), _piece(2, 10.0)], "next_uid": 3}
		Savegame.write(d, str(e["file"]))
	sc.fill_solo(SW.list())
	await frames(4)
	var beta: Dictionary = SW.find("Beta")
	var beta_file := str(beta["file"])
	var beta_sha := sha(beta_file)
	var beta_seed := int(beta["seed"])
	check("Aufbau: drei Welten mit Spielstand (3 Module je Welt)", solo_rows(sc) == 3 and beta_sha != "" and Savegame.read(beta_file)["ok"], "%d Zeilen" % solo_rows(sc))

	# ---------------------------------------------------------------- A Einzelspieler
	await press(n["choose"])
	check("A Seite 'Welt waehlen', Einzelspieler-Liste", sc.page == "waehlen" and sc.solo_mode["waehlen"], sc.page)
	await frames(6)
	var img := await shot()
	var seen := 0
	var ink := 0
	for i in 3:
		var db: Button = n.get("SoloDel_%d" % i) if n.has("SoloDel_%d" % i) else sc.find_child("SoloDel_%d" % i, true, false)
		var r := px_rect(db)
		if r.size.x > 20 and r.end.x <= img.get_width() and r.end.y <= img.get_height():
			seen += 1
			db.modulate.a = 0.0
			var ref := await shot()
			db.modulate.a = 1.0
			ink += diff_px(img, ref, r)
	await frames(2)
	check("A je Welt ein Loeschen-Knopf im Bild (3 von 3, Schriftpixel >= 300)", seen == 3 and ink >= 300, "%d Knoepfe im Bild, %d Pixel" % [seen, ink])
	# falscher Name
	var del1: Button = sc.find_child("SoloDel_%d" % _idx(sc, "Beta"), true, false)
	await press(del1)
	check("A Loeschen fragt: 'Welt 'Beta' loeschen? Tippe den Namen'", sc.delete_open() and "Beta" in (n["del_title"] as Label).text and "Tippe den Namen" in (n["del_title"] as Label).text, (n["del_title"] as Label).text)
	check("A Fokus im Namensfeld", focus() == n["del_text"], str(focus().name if focus() else "-"))
	await type_text("beta")   # falsch: Gross-/Kleinschreibung
	await key(KEY_ENTER)
	await physics(0.6)
	check("A falscher Name: nichts passiert (Welt in der Liste, Datei unveraendert, kein Papierkorb)", SW.find("Beta") != {} and sha(beta_file) == beta_sha and SW.trash_list().is_empty() and sc.delete_open(), "Datei %s" % ("gleich" if sha(beta_file) == beta_sha else "anders"))
	var tp := await text_px(n["del_info"])
	check("A falscher Name: Meldung im Bild lesbar (>= 100 Schriftpixel)", tp[0] >= 100 and tp[1] <= 20, "%d px (Rauschen %d)" % [tp[0], tp[1]])
	await key(KEY_ESCAPE)
	await frames(3)
	check("A Esc schliesst die Rueckfrage, Liste wieder da, nichts verloren", not sc.delete_open() and solo_rows(sc) == 3 and sc.page == "waehlen", "%d Zeilen" % solo_rows(sc))
	# richtiger Name mit Entf
	var wb: Button = sc.find_child("Solo_%d" % _idx(sc, "Beta"), true, false)
	wb.grab_focus()
	await frames(2)
	await key(KEY_DELETE)
	await frames(4)
	check("A Entf auf dem Weltknopf oeffnet dieselbe Rueckfrage", sc.delete_open() and "Beta" in (n["del_title"] as Label).text, (n["del_title"] as Label).text)
	await type_text("Beta")
	await key(KEY_ENTER)
	await physics(1.0)
	var trash: Array = SW.trash_list()
	var tdir := str(trash[0]["path"]) if trash.size() == 1 else ""
	check("A Papierkorb: Ordner Geloescht/Beta-<Datum>/ mit Spielstand und meta.json", trash.size() == 1 and tdir.get_file().begins_with("Beta-") and FileAccess.file_exists(tdir.path_join(beta_file.get_file())) and FileAccess.file_exists(tdir.path_join("meta.json")), tdir)
	check("A Original weg, Eintrag weg, Liste hat 2 Zeilen", not FileAccess.file_exists(beta_file) and SW.find("Beta").is_empty() and solo_rows(sc) == 2, "%d Zeilen" % solo_rows(sc))
	check("A Spielstand im Papierkorb byteweise unveraendert", sha(tdir.path_join(beta_file.get_file())) == beta_sha, "")
	var msg: String = (n["solo_info"] as Label).text
	check("A Rueckmeldung nennt Welt und Ziel: 'Welt 'Beta' geloescht (im Papierkorb: Geloescht/...)'", "Welt 'Beta' geloescht" in msg and "Papierkorb" in msg and "Geloescht/Beta-" in msg, msg)
	var tpx := await text_px(n["solo_info"])
	check("A Rueckmeldung im Bild (>= 100 Schriftpixel)", tpx[0] >= 100, "%d px (Rauschen %d)" % [tpx[0], tpx[1]])
	check("A die anderen Welten unberuehrt (Alpha, Gamma: Datei da)", FileAccess.file_exists(str(SW.find("Alpha")["file"])) and FileAccess.file_exists(str(SW.find("Gamma")["file"])), "")
	# Wiederherstellen
	await press(n["trash_open"])
	check("A Papierkorb zeigt 1 Eintrag", sc.trash_open_now() and (n["trash_list"] as VBoxContainer).get_child_count() == 1, str((n["trash_list"] as VBoxContainer).get_child_count()))
	await press(sc.find_child("Trash_0", true, false))
	await physics(1.0)
	var back: Dictionary = SW.find("Beta")
	var rd := Savegame.read(beta_file)
	var mods: int = ((rd["data"]["builder"]["pieces"] as Array).size()) if rd["ok"] else -1
	check("A Wiederherstellen: Welt mit Seed %d und 3 Modulen zurueck" % beta_seed, not back.is_empty() and int(back["seed"]) == beta_seed and mods == 3, "Seed %s, %d Module" % [str(back.get("seed", "-")), mods])
	check("A wiederhergestellter Spielstand byteweise gleich, Papierkorb leer", sha(beta_file) == beta_sha and SW.trash_list().is_empty(), "")
	await press(n["trash_close"])
	check("A Zurueck zur Liste: 3 Zeilen", not sc.trash_open_now() and solo_rows(sc) == 3, "%d" % solo_rows(sc))
	# Papierkorb leeren: zwei Welten loeschen, leeren (erst Abbrechen, dann ok)
	for nm in ["Alpha", "Gamma"]:
		await press(sc.find_child("SoloDel_%d" % _idx(sc, nm), true, false))
		await type_text(nm)
		await key(KEY_ENTER)
		await physics(0.6)
	check("A zwei weitere Welten im Papierkorb, eine Welt uebrig", SW.trash_list().size() == 2 and SW.list().size() == 1, "%d im Papierkorb" % SW.trash_list().size())
	# letzte Welt
	var last_sha := sha(beta_file)
	await press(sc.find_child("SoloDel_0", true, false))
	var lm: String = (n["solo_info"] as Label).text
	check("A letzte Welt: Loeschen gesperrt, keine Rueckfrage, Meldung 'Das ist die letzte Welt'", not sc.delete_open() and "letzte Welt" in lm and SW.find("Beta") != {} and sha(beta_file) == last_sha, lm)
	var lp := await text_px(n["solo_info"])
	check("A letzte Welt: Meldung im Bild lesbar (>= 100 Schriftpixel)", lp[0] >= 100, "%d px (Rauschen %d)" % [lp[0], lp[1]])
	await press(n["trash_open"])
	check("A Papierkorb zeigt 2 Eintraege", (n["trash_list"] as VBoxContainer).get_child_count() == 2, str((n["trash_list"] as VBoxContainer).get_child_count()))
	await press(n["trash_empty"])
	check("A 'Papierkorb leeren' fragt eigens (ohne Namensfeld)", sc.delete_open() and not (n["del_text"] as LineEdit).visible and "endgueltig" in (n["del_title"] as Label).text, (n["del_title"] as Label).text)
	await press(n["del_cancel"])
	check("A Abbrechen: Papierkorb noch voll (2)", SW.trash_list().size() == 2 and sc.trash_open_now(), "%d" % SW.trash_list().size())
	await press(n["trash_empty"])
	await press(n["del_ok"])
	await physics(0.8)
	var left := 0
	var td := DirAccess.open(ProjectSettings.globalize_path(SW.trash_dir()))
	if td != null:
		left = td.get_directories().size()
	check("A Papierkorb geleert: Ordner wirklich weg, 0 Eintraege", SW.trash_list().is_empty() and left == 0, "%d Ordner" % left)
	check("A uebrige Welt Beta unberuehrt", sha(beta_file) == last_sha and not SW.find("Beta").is_empty(), "")
	await drop(w)

	if hub_addr == "":
		check("B Hub-Teil (Aufruf mit --hub)", false, "kein Hub angegeben")
		return
	# ---------------------------------------------------------------- B Hub
	for nm in ["Neuland", "Zweitwelt"]:
		var r := await ask_hub({"t": "world_create", "welt": nm, "passwort": "geheim1", "anlege_pw": create_pw, "seed": 4242, "gen": Savegame.gen_of(WorldConfig.new()), "name": "Lehrer"}, "world_create")
		check("B Aufbau: Hub-Welt %s angelegt" % nm, r["ok"] and r["data"].get("ok", false), str(r.get("error", r["data"].get("reason", ""))))
	var mods_before := {"hauptwelt": hub_modules("hauptwelt"), "testwelt": hub_modules("testwelt"), "Zweitwelt": hub_modules("Zweitwelt")}
	w = await new_world()
	n = w.menu_nodes
	sc = w.start_screen
	w.menu_show("hub_waehlen")
	var t := 0
	while sc.hub_names().size() < 4 and t < 400:
		await process_frame
		t += 1
	await physics(0.5)
	check("B Hub-Liste: hauptwelt, testwelt, Neuland, Zweitwelt", sc.hub_names().has("Neuland") and sc.hub_names().size() == 4, str(sc.hub_names()))
	# zwei Mitspieler in Neuland
	var raw := []
	for k in 2:
		var tcp := StreamPeerTCP.new()
		var ep := WorldJoin.hub_endpoint(hub_addr)
		tcp.connect_to_host(ep[0], ep[1])
		for i in 60:
			tcp.poll()
			if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
				break
			await process_frame
		tcp.put_data((JSON.stringify({"t": "join", "welt": "Neuland", "passwort": "geheim1", "name": "Gast%d" % k, "pid": "gast%04d" % k, "protocol": Updater.proto()}) + "\n").to_utf8_buffer())
		raw.append(tcp)
	await physics(1.5)
	await press(n["hub_refresh"])
	t = 0
	while sc.hub_players("Neuland") < 2 and t < 300:
		await process_frame
		t += 1
	check("B Hub-Liste zaehlt 2 Spieler in Neuland", sc.hub_players("Neuland") == 2, str(sc.hub_players("Neuland")))
	(n["welt"] as LineEdit).text = "Neuland"
	await press(n["hub_delete"])
	var hm: String = (n["info"] as Label).text
	check("B Welt mit 2 Mitspielern: 'Es spielen noch 2 Mitspieler - erst rausgehen lassen', keine Rueckfrage", not sc.delete_open() and "Es spielen noch 2 Mitspieler" in hm and hub_modules("Neuland") >= 0, hm)
	var hp := await text_px(n["info"])
	check("B Meldung im Bild lesbar (>= 100 Schriftpixel)", hp[0] >= 100, "%d px (Rauschen %d)" % [hp[0], hp[1]])
	for c in raw:
		(c as StreamPeerTCP).disconnect_from_host()
	await physics(2.0)
	await press(n["hub_refresh"])
	t = 0
	while sc.hub_players("Neuland") > 0 and t < 300:
		await process_frame
		t += 1
	check("B nach dem Verlassen: 0 Spieler in der Liste", sc.hub_players("Neuland") == 0, str(sc.hub_players("Neuland")))
	await press(n["hub_delete"])
	check("B jetzt erlaubt: Rueckfrage mit Namens- und Passwortfeld", sc.delete_open() and (n["del_pw"] as LineEdit).visible and "Neuland" in (n["del_title"] as Label).text, (n["del_title"] as Label).text)
	await type_text("Neuland")
	(n["del_pw"] as LineEdit).grab_focus()
	await type_text("geheim1")   # Welt-Passwort statt Anlege-Passwort
	await key(KEY_ENTER)
	t = 0
	while "Rechte fehlen" not in (n["del_info"] as Label).text and t < 400:
		await process_frame
		t += 1
	var rej: String = (n["del_info"] as Label).text
	check("B Welt-Passwort statt Anlege-Passwort: abgelehnt, Welt bleibt (Ordner, Eintrag)", "Rechte fehlen" in rej and FileAccess.file_exists(hub_data.path_join("Neuland/save.json")) and FileAccess.get_file_as_string(hub_data.path_join("hub_worlds.json")).contains("Neuland"), rej)
	var rp := await text_px(n["del_info"])
	var rr := px_rect(n["del_info"])
	check("B Ablehnung im Bild lesbar und innerhalb der Karte (>= 100 Schriftpixel)", rp[0] >= 100 and rr.end.y <= px_rect(sc._scroll).end.y, "%d px, Unterkante %d von %d" % [rp[0], rr.end.y, px_rect(sc._scroll).end.y])
	(n["del_pw"] as LineEdit).grab_focus()
	await type_text(create_pw)
	await key(KEY_ENTER)
	t = 0
	while sc.delete_open() and t < 400:
		await process_frame
		t += 1
	await physics(1.0)
	check("B mit Anlege-Passwort: Welt auf dem Hub geloescht (Ordner weg, Eintrag weg)", not DirAccess.dir_exists_absolute(hub_data.path_join("Neuland")) and not FileAccess.get_file_as_string(hub_data.path_join("hub_worlds.json")).contains("Neuland"), (n["info"] as Label).text)
	check("B Liste ohne Neuland, Rueckmeldung", not sc.hub_names().has("Neuland") and sc.hub_names().size() == 3 and "Neuland" in (n["info"] as Label).text and "geloescht" in (n["info"] as Label).text, str(sc.hub_names()))
	var mods_after := {"hauptwelt": hub_modules("hauptwelt"), "testwelt": hub_modules("testwelt"), "Zweitwelt": hub_modules("Zweitwelt")}
	check("B andere Hub-Welten unveraendert (Module vorher/nachher)", mods_after == mods_before and mods_before["hauptwelt"] >= 1, "%s -> %s" % [str(mods_before), str(mods_after)])
	# Beitritt auf die geloeschte Welt
	(n["welt"] as LineEdit).text = "Neuland"
	(n["pw"] as LineEdit).text = "geheim1"
	var t0 := Time.get_ticks_msec()
	await press(n["join"])
	t = 0
	while "Hub:" not in (n["info"] as Label).text and t < 600:
		await process_frame
		t += 1
	var dt := (Time.get_ticks_msec() - t0) / 1000.0
	check("B Beitritt auf die geloeschte Welt: 'Diese Welt gibt es nicht mehr' in <= 3 s", "Diese Welt gibt es nicht mehr" in (n["info"] as Label).text and dt <= 3.0 and w.player == null, "%.2f s, %s" % [dt, (n["info"] as Label).text])
	await drop(w)

func _idx(sc, nm: String) -> int:
	var i := 0
	for e in SW.list():
		if str(e["name"]) == nm:
			return i
		i += 1
	return -1

func _piece(uid: int, x: float) -> Dictionary:
	return {"uid": uid, "seg": "0_0", "id": "floor", "pos": [x, 3.0, 4.0], "rot": 0, "by": "Alt#alt00000"}

## Gueltiger Spielstand als Vorlage: die Welt im Startbildschirm hat noch keinen Spieler, daher ein Minimal-Dictionary aus den Pflichtfeldern von Savegame.parse.
func _template(w) -> Dictionary:
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"klein")
	return {"version": Savegame.SAVE_VERSION, "seed": 1, "gen": Savegame.gen_of(cfg), "player": {"pos": [0, 40, 0], "yaw": 0.0, "pitch": 0.0}, "hour": 9.0, "day": 0,
		"inventory": {}, "builder": {"pieces": [], "next_uid": 0}, "gathering": {}, "poi": {}, "funde": {}, "quest": {}}
