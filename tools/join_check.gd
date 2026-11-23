extends SceneTree

## T108: Mit Welt verbinden gegen den ECHTEN Server (Welt testwelt). Aufruf ueber tools/join_check.sh:
##   -- --seed 1337 --url <server>
## Prueft: Serverstand laden, F5 laedt hoch, Beenden gibt die Sperre frei, besetzt, Server weg, ungesicherter lokaler Stand.
var fails := 0
var url := ""
var welt := "testwelt"
var pw := "test"

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	await frames(3)

## join=true: mit den Join-Argumenten (Welt wird erst nach dem Server-Aufruf gebaut, also auf den Spieler warten).
func new_world(join := true) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"]) + (PackedStringArray(["--join", url, "--join-welt", welt, "--join-pw", pw, "--join-name", "Tester"]) if join else PackedStringArray())
	root.add_child(w)
	var t := 0
	while w.player == null and t < 3000:
		await process_frame
		t += 1
	for i in 5:
		await process_frame
	return w

func settle(w: Node) -> void:
	var t := 0
	while w._up_busy and t < 600:
		await process_frame
		t += 1
	await frames(3)

func pieces(w: Node) -> int:
	return (Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats)["builder"]["pieces"] as Array).size()

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	url = a[a.find("--url") + 1]
	var ctrl := WorldLink.new()
	root.add_child(ctrl)
	ctrl.configure(url, welt, pw, "Kontrolle")
	var user_save := Savegame.PATH
	var backup: PackedByteArray = FileAccess.get_file_as_bytes(user_save) if FileAccess.file_exists(user_save) else PackedByteArray()
	var had_save := FileAccess.file_exists(user_save)
	WorldJoin.mark_dirty(url, welt, false)

	var m: Dictionary = await ctrl.meta()
	check("Server erreichbar, Welt frei", m["ok"] and not m["data"]["gesperrt"], str(m["data"]) if m["ok"] else m["error"])
	if not m["ok"] or m["data"]["gesperrt"]:
		quit(1)
		return

	# 0. Der Server haelt evtl. nur einen Platzhalter (Test world_server_test.sh): gueltigen Stand der Basiswelt einspielen.
	var w0 = await new_world(false)
	var d0 := Savegame.capture(w0.config, w0.player, w0.time_of_day, w0.inventory, w0.builder, w0.gathering, w0.pois, w0.quest, w0.weather, w0.hand, w0.explore_map, w0.boats)
	w0.queue_free()
	await frames(3)
	var seeder := WorldLink.new()
	root.add_child(seeder)
	seeder.configure(url, welt, pw, "Vorbereitung")
	var sa: Dictionary = await seeder.acquire()
	var sm: Dictionary = await seeder.meta()
	seeder.rev = int(sm["data"].get("rev", 0)) if sm["ok"] else 0   # T116: Revision des vorhandenen Standes
	var su: Dictionary = await seeder.upload(d0)
	await seeder.release()
	check("Basisstand auf dem Server", sa["ok"] and su["ok"], str(su["error"]))

	# 1. Verbinden, bauen, F5
	var w1 = await new_world()
	check("verbunden, Sperre gehalten", w1.link != null and w1.link.has_lease(), w1._join_note)
	m = await ctrl.meta()
	check("Server meldet Sperre von Tester", m["data"]["gesperrt_von"] == "Tester", str(m["data"]["gesperrt_von"]))
	var before := pieces(w1)
	w1.player.set_physics_process(false)
	var sp: Vector2 = w1.terrain.find_spawn()
	w1.inventory.add(&"wood", 20)
	var uid: int = w1.builder.place(&"floor", Vector3(sp.x + 6.0, w1.terrain.height_at(sp.x + 6.0, sp.y), sp.y), 0)
	check("Modul gebaut", uid >= 0 and pieces(w1) == before + 1, "uid %d, Teile %d -> %d" % [uid, before, pieces(w1)])
	var n1 := pieces(w1)
	await key(KEY_F5)
	await settle(w1)
	var g: Dictionary = await ctrl.download()
	check("F5: Server-Datei enthaelt das Modul", g["ok"] and (g["data"]["builder"]["pieces"] as Array).size() == n1, "%d Teile auf dem Server" % ((g["data"]["builder"]["pieces"] as Array).size() if g["ok"] else -1))
	var local_txt := FileAccess.get_file_as_string(WorldJoin.cache_path(url, welt))
	check("Server-Datei == lokale Datei (Byte-Vergleich)", g["ok"] and (g["raw"] as PackedByteArray).get_string_from_utf8() == local_txt, "%d Bytes" % local_txt.length())
	check("Einzelspieler-Stand unberuehrt", (FileAccess.file_exists(user_save) == had_save) and (not had_save or FileAccess.get_file_as_bytes(user_save) == backup), "user://savegame.json")

	# 2. sauberes Beenden gibt die Sperre frei
	await w1.quit_clean()
	m = await ctrl.meta()
	check("Beenden: Server meldet frei", m["ok"] and not m["data"]["gesperrt"], str(m["data"]["gesperrt"]))
	w1.queue_free()
	await frames(3)

	# 3. neu verbinden: Serverstand wird geladen
	var w2 = await new_world()
	check("neu verbunden: Modul vom Server da", pieces(w2) == n1, "%d Teile (erwartet %d)" % [pieces(w2), n1])
	check("Weltform/Seed vom Server", w2.link != null and w2.link.has_lease(), "Seed %d" % w2.config.world_seed)

	# 4. besetzt: zweiter Spieler sieht Name und Restzeit, Spiel startet lokal weiter
	var argv_busy := PackedStringArray(["--join", url, "--join-welt", welt, "--join-pw", pw, "--join-name", "Zweiter"])
	var lk: Variant = w2.link
	var ok_busy: bool = await w2._join_cli(argv_busy, 0)
	check("besetzt: Verbinden abgelehnt", not ok_busy, w2._menu_msg)
	check("besetzt: Meldung nennt Tester und Restzeit", "Tester" in w2._menu_msg and "Min." in w2._menu_msg and "besetzt" in w2._menu_msg, w2._menu_msg)
	check("besetzt: eigene Verbindung bleibt", w2.link == lk and w2.link.has_lease(), "")

	# 5. Server weg
	var argv_off := PackedStringArray(["--join", "http://127.0.0.1:1", "--join-welt", welt, "--join-pw", pw])
	var ok_off: bool = await w2._join_cli(argv_off, 0)
	check("Server weg: kein Absturz, Hinweis", not ok_off and "nicht erreichbar" in w2._menu_msg, w2._menu_msg)
	await w2.quit_clean()
	w2.queue_free()
	await frames(3)

	# 6. ungesicherter lokaler Stand (T115): nur die Datei DIESER Welt, nur wenn Seed/Weltform zum Server passen
	var w3 = await new_world()
	await w3.link.release()
	var cpath := WorldJoin.cache_path(url, welt)
	var d := Savegame.capture(w3.config, w3.player, w3.time_of_day, w3.inventory, w3.builder, w3.gathering, w3.pois, w3.quest, w3.weather, w3.hand, w3.explore_map, w3.boats)
	d["inventory"] = {"wood": 4242}
	var asked := [0]
	var ask_yes := func() -> bool:
		asked[0] += 1
		return true
	var ask_no := func() -> bool:
		asked[0] += 1
		return false
	# a) Fremder Seed in der Welt-Datei: wird nicht angeboten
	var d42 := d.duplicate(true)
	d42["seed"] = 42
	Savegame.write(d42, cpath)
	WorldJoin.mark_dirty(url, welt, true)
	var r_seed: Dictionary = await w3._join_connect(url, welt, pw, "Tester", ask_yes)
	print("INFO Fremder Seed: ", r_seed["msg"])
	check("fremder Seed (42 gegen Server) wird NICHT angeboten", r_seed["ok"] and asked[0] == 0 and not w3._upload_on_start and "Seed 42" in str(r_seed.get("note", "")), str(r_seed.get("note", "")))
	check("danach: Server-Stand geladen, Marke weg", w3.pending_save.get("seed", 0) == w3.config.world_seed and not WorldJoin.is_dirty(url, welt), "Seed %d" % w3.config.world_seed)
	await w3.link.release()
	# b) Einzelspieler-Stand mit passendem Seed, aber keine Welt-Datei: nie savegame.json lesen
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cpath))
	var solo := d.duplicate(true)
	solo["inventory"] = {"wood": 9999}
	Savegame.write(solo, user_save)
	WorldJoin.mark_dirty(url, welt, true)
	asked[0] = 0
	var r_solo: Dictionary = await w3._join_connect(url, welt, pw, "Tester", ask_yes)
	check("Einzelspieler-Stand (savegame.json, passender Seed) wird nie angeboten", r_solo["ok"] and asked[0] == 0 and not w3._upload_on_start, "gefragt %d x" % asked[0])
	await w3.link.release()
	# c) passende Welt-Datei: Nachfrage; 'Serverstand' -> kein Upload, 'lokal' -> Upload beim Start
	Savegame.write(d, cpath)
	WorldJoin.mark_dirty(url, welt, true)
	var r_srv: Dictionary = await w3._join_connect(url, welt, pw, "Tester", ask_no)
	check("Nachfrage 'Serverstand laden' -> kein Upload noetig", r_srv["ok"] and asked[0] == 1 and not w3._upload_on_start and not WorldJoin.is_dirty(url, welt), r_srv["msg"])
	await w3.link.release()
	WorldJoin.mark_dirty(url, welt, true)
	var r_loc: Dictionary = await w3._join_connect(url, welt, pw, "Tester", ask_yes)
	check("Nachfrage 'lokal hochladen' -> Upload beim Start", r_loc["ok"] and w3._upload_on_start and WorldJoin.is_dirty(url, welt), r_loc["msg"])
	await w3.save_game()
	await settle(w3)
	check("Hochladen loescht die Marke", not WorldJoin.is_dirty(url, welt), "")
	# d) Marke bei jedem lokalen Speichern mit Verbindung (auch Autosave), erst nach geklapptem Upload weg
	w3.save_game(false)
	check("Autosave setzt die Marke (kein Upload)", WorldJoin.is_dirty(url, welt), "")
	await w3.save_game()
	await settle(w3)
	check("F5 mit Upload loescht sie wieder", not WorldJoin.is_dirty(url, welt), "")
	# e) Dateiname haengt an URL und Welt
	check("Welt-Datei je Server und Welt getrennt", WorldJoin.cache_path("http://a:1", "x") != WorldJoin.cache_path("http://b:1", "x") and WorldJoin.cache_path("http://a:1", "x") != WorldJoin.cache_path("http://a:1", "y"), WorldJoin.cache_path(url, welt))
	# f) T116: veraltete Revision -> 409, Verbindung gilt als verloren (Sperre frei, Token weg), Server-Stand bleibt
	var srv_before: Dictionary = await ctrl.download()
	w3.link.rev -= 1
	await w3.save_game()
	await settle(w3)
	var srv_after: Dictionary = await ctrl.download()
	check("veraltete Revision: Upload abgelehnt, HUD meldet es", not w3.link.has_lease() and "verloren" in w3.ui._flash and "veraltet" in w3.ui._flash, w3.ui._flash)
	check("Server-Stand unveraendert (Revision und Bytes)", srv_before["ok"] and srv_after["ok"] and ctrl.rev >= 1 and (srv_before["raw"] as PackedByteArray) == (srv_after["raw"] as PackedByteArray), "rev %d" % ctrl.rev)
	var rn: Dictionary = await w3.link.renew()
	check("renew ohne Token -> 410", int(rn["status"]) == 410, str(rn["error"]))
	check("Sperre ist frei (Client hat sie abgegeben)", not (await ctrl.meta())["data"]["gesperrt"], "")
	check("Dirty-Marke bleibt (lokaler Stand ungesichert)", WorldJoin.is_dirty(url, welt), "")
	# g) T122: die Marke kennt die Basisrevision; beim naechsten Verbinden sagt die Nachfrage die Wahrheit
	var srv_rev: int = ctrl.rev
	var base := WorldJoin.dirty_base(url, welt)
	check("Marke speichert die Basisrevision (aelter als der Server)", base >= 0 and base < srv_rev, "Basis %d, Server %d" % [base, srv_rev])
	var seen := {}
	var ask_probe := func() -> bool:
		seen["ctx"] = w3._ask_ctx.duplicate()
		return false
	var r_g: Dictionary = await w3._join_connect(url, welt, pw, "Tester", ask_probe)
	var ctx: Dictionary = seen.get("ctx", {})
	print("INFO Nachfrage bei fremder Revision: ", ctx)
	check("Nachfrage nennt die fremde Revision (rev %d)" % srv_rev, r_g["ok"] and ("rev %d" % srv_rev) in str(ctx.get("text", "")) and "inzwischen jemand gespielt" in str(ctx.get("text", "")), str(ctx.get("text", "")))
	check("Vorgabe ist 'Serverstand laden'", ctx.get("load_default", false) == true, str(ctx.get("load_default")))
	check("gleiche Revision: alter Wortlaut ('neuer'), Hochladen ist die Vorgabe", WorldJoin.ask_text(srv_rev, srv_rev)["load_default"] == false and "neuer" in WorldJoin.ask_text(srv_rev, srv_rev)["text"], WorldJoin.ask_text(srv_rev, srv_rev)["text"])
	check("alte Marke (true, Basis unbekannt) auf beschriebenem Server: Warnung", WorldJoin.ask_text(-1, srv_rev)["load_default"] == true, "")
	await w3.link.release()
	WorldJoin.mark_dirty(url, welt, false)
	await w3.quit_clean()
	m = await ctrl.meta()
	check("am Ende frei", m["ok"] and not m["data"]["gesperrt"], "")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cpath))

	# Aufraeumen
	if had_save:
		var f := FileAccess.open(user_save, FileAccess.WRITE)
		f.store_buffer(backup)
		f.close()
	else:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(user_save))
	WorldJoin.mark_dirty(url, welt, false)
	quit(1 if fails > 0 else 0)
