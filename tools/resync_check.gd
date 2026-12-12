extends SceneTree

## T408: Nachzug nach dem Wiederverbinden. ECHTER Hub, gesteuert von tools/hub_resync_check.py (Hub aus/an, Zaehlung am Hub).
## Drei Runden: (A) 20 Module offline (5 Boeden, 5 Waende auf den Boeden, 5 Decken VOR ihren Waenden im Journal, 5 Grenzfaelle),
## (B) nichts Neues offline: zweiter Nachzug schickt 0, (C) 48 Module offline: Dauer <= 3 s, Anzeige "Module werden abgeglichen (x/48)".
## Grenzfaelle (der lokale Planer verweigert sie, ein anderer/aelterer Client oder ein geaendertes Gelaende kann sie trotzdem ins Journal bringen):
##   E1 Decke ohne Wand (Hub: Statik -> "ohne Halt"), E2 Boden unter Wasser ("im Wasser"), E3 doppelt an derselben Stelle ("Platz belegt"),
##   E4 unbekannte id ("unbekannte id"), E5 Boden auf einem anderen Boden (wird uebernommen).
var fails := 0
var sync := ""
var w: Node
var report := {}

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func touch(name: String, text := "1") -> void:
	var f := FileAccess.open(sync.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()

func wait_file(name: String, timeout_s := 90.0) -> String:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(sync.path_join(name)):
			await process_frame
			return FileAccess.get_file_as_string(sync.path_join(name))
		await process_frame
	return ""

func wait_until(cond: Callable, timeout_s := 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func flat_site(from: Vector2) -> Vector3:
	var r := 0.0
	while r <= 400.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var ang := TAU * k / steps
			var x := from.x + cos(ang) * r
			var z := from.y + sin(ang) * r
			var ok: bool = w.terrain.height_at(x, z) > w.terrain.water_level + 1.5
			for gx in [0.0, 8.0, 16.0, 24.0, 32.0, 40.0]:
				for gz in [-4.0, 0.0, 6.0]:
					var dx: float = (w.terrain.height_at(x + gx + 1.0, z + gz) - w.terrain.height_at(x + gx - 1.0, z + gz)) * 0.5
					var dz: float = (w.terrain.height_at(x + gx, z + gz + 1.0) - w.terrain.height_at(x + gx, z + gz - 1.0)) * 0.5
					if rad_to_deg(atan(sqrt(dx * dx + dz * dz))) > 6.0 or w.terrain.height_at(x + gx, z + gz) < w.terrain.water_level + 1.5:
						ok = false
			if ok:
				return Vector3(x, 0.0, z)
		r += 6.0
	return Vector3(from.x, 0.0, from.y)

func entry(id: String, pos: Vector3, rot: int, uid: int) -> Dictionary:
	return {"op": "place", "seg": w.builder.seg, "local_uid": uid, "id": id, "pos": [pos.x, pos.y, pos.z], "rot": rot, "cell": Builder.cell_key(StringName(id), pos, rot)}

func is_resynced() -> bool:
	var rs: Variant = w.get("_rs")
	return w.builder.journal.is_empty() and w._replay_pending.is_empty() and (rs == null or (rs as Dictionary).is_empty())

func rejected_lines() -> int:
	return 0

func lit_pixels(img: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.8 and c.b > 0.35 and c.b < 0.8:   # Schriftfarbe (1, 0.95, 0.6)
				n += 1
	return n

func offline_round(tag: String) -> void:
	await wait_file("hub_down_" + tag, 40.0)
	w.hub.port = 18999   # Wiederverbinden sperren, bis der Test es freigibt
	check("%s: Hub offline erkannt" % tag, await wait_until(func(): return not w.hub.online and not w.builder.net_active, 12.0), "")

func reconnect(tag: String) -> int:
	await wait_file("hub_back_" + tag, 40.0)
	var t0 := Time.get_ticks_msec()
	w.hub.port = int(report["port"])
	check("%s: wieder verbunden" % tag, await wait_until(func(): return w.hub.online and w.builder.net_active, 15.0), "")
	await wait_until(func(): return is_resynced(), 20.0)
	return Time.get_ticks_msec() - t0

## Bildteil (unter Xvfb, ohne Hub): Fortschrittszeile und Abschlussmeldung im gerenderten Frame, Schriftpixel mit und ohne Zeile.
func picture_part(a: PackedStringArray) -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(10)
	var final_txt := "16 abgeglichen, 4 Module nicht uebernommen - 1 ohne Halt, 1 im Wasser, 1 Platz belegt, 1 unbekannte id (Positionen im Log)"
	if w.get("_resync_label") == null and not w.has_method("_resync_show"):
		check("Anzeige im Bild: Fortschrittszeile vorhanden", false, "keine Anzeige (alter Stand)")
		print("FEHLER 1")
		quit(1)
		return
	var tr := root.get_final_transform()
	var rect := Rect2i(Vector2i(0, int(100.0 * tr.get_scale().y)), Vector2i(root.get_visible_rect().size.x * tr.get_scale().x, int(70.0 * tr.get_scale().y)))
	w._resync_show("Module werden abgeglichen (42/48)", 0.0)
	await frames(4)
	var img: Image = root.get_texture().get_image()
	var with_p := lit_pixels(img, rect)
	w._resync_label.visible = false
	await frames(4)
	var without_p := lit_pixels(root.get_texture().get_image(), rect)
	print("METRIC Fortschrittszeile im Bild: ", with_p, " Schriftpixel (ohne Zeile ", without_p, ")")
	check("Anzeige im Bild: Fortschrittszeile \"Module werden abgeglichen (42/48)\" >= 100 Schriftpixel, ohne Zeile < 20", with_p >= 100 and without_p < 20, "%dx%d: %d / %d" % [get_root().size.x, get_root().size.y, with_p, without_p])
	var out := OS.get_environment("T408_BILDER")
	if out != "":
		img.save_png(out.path_join("t408_fortschritt.png"))
	w._resync_show(final_txt, 0.0)
	await frames(4)
	var img3: Image = root.get_texture().get_image()
	var with_b := lit_pixels(img3, rect)
	if out != "":
		img3.save_png(out.path_join("t408_bilanz.png"))
	w._resync_label.visible = false
	await frames(4)
	var without_b := lit_pixels(root.get_texture().get_image(), rect)
	print("METRIC Abschlussmeldung im Bild: ", with_b, " Schriftpixel (ohne Zeile ", without_b, ")")
	check("Anzeige im Bild: Abschlussmeldung mit Gruenden >= 100 Schriftpixel, ohne Zeile < 20", with_b >= 100 and without_b < 20, "%d / %d" % [with_b, without_b])
	# nichts abgeschnitten: kein Schriftpixel in den aeussersten 6 Spalten, Rahmen der Zeile innerhalb des Fensters und rechts der Aufgabenliste (x >= 250 px)
	var edge := lit_pixels(img3, Rect2i(0, 0, 6, img3.get_height())) + lit_pixels(img3, Rect2i(img3.get_width() - 6, 0, 6, img3.get_height()))
	var gr: Rect2 = w._resync_label.get_global_rect()
	var wr: Rect2 = Rect2(tr * gr.position, gr.size * tr.get_scale())
	var cw: float = root.get_visible_rect().size.x   # Zeichenflaeche (Dehnung canvas_items): Aufgabenliste endet bei x = 250
	var in_win := gr.position.x >= 250.0 and gr.end.x <= cw - 250.0 and gr.end.y <= 300.0 and wr.end.x <= img3.get_width() and wr.position.x >= 0.0
	var text_w: float = w._resync_label.get_minimum_size().x
	print("METRIC Abschlussmeldung: Rahmen ", wr, ", Pixel am Fensterrand ", edge)
	check("Anzeige im Bild: Abschlussmeldung nicht abgeschnitten (0 Schriftpixel am Fensterrand, Rahmen im Fenster rechts der Aufgabenliste)", edge == 0 and in_win, "Rand %d, Rahmen %s" % [edge, str(wr)])
	print("ALLES OK" if fails == 0 else "FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	if "--bild" in a:
		await picture_part(a)
		return
	sync = a[a.find("--sync") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	check("mit Hub verbunden", w.hub != null and w.hub.online, w._join_note)
	if w.hub == null:
		quit(1)
		return
	report["port"] = w.hub.port
	var site := flat_site(w.terrain.find_spawn())
	w.player.place_at(site.x, site.z)
	await frames(20)
	w.inventory.items.clear()
	w.inventory.add(&"wood", 400)
	w.inventory.add(&"stone", 400)
	w.inventory.add(&"fiber", 400)
	touch("a_ready")

	# ================= Runde A: 20 Module offline
	await offline_round("a")
	var floors := []
	var walls := []
	for i in 5:
		var x := site.x + 8.0 * i
		var u: int = w.builder.place(&"floor", Vector3(x, w.terrain.height_at(x, site.z), site.z), 0)
		floors.append(u)
	for i in 5:
		var x := site.x + 8.0 * i
		var fp: Dictionary = w.builder.piece_by_uid(floors[i])
		var aim_pt: Vector3 = fp["pos"] + Vector3(0.0, 0.3, 1.9)
		var u: int = w.builder.place(&"wall", aim_pt, 0)
		walls.append(u)
		if u < 0:
			print("INFO Wand ", i, " nicht gesetzt: ", w.builder.message)
	check("offline lokal gebaut: 5 Boeden und 5 Waende auf den Boeden", floors.all(func(u): return u >= 0) and walls.all(func(u): return u >= 0) and w.builder.journal.size() == 10, "Boeden %s, Waende %s, Journal %d" % [str(floors), str(walls), w.builder.journal.size()])
	# 5 Decken auf den Waenden - VOR ihren Traegern im Journal (Reihenfolge, in der ein Hub sie ablehnen wuerde)
	var ceil_entries := []
	for i in 5:
		var wp: Dictionary = w.builder.piece_by_uid(walls[i]) if walls[i] >= 0 else {}
		if wp.is_empty():
			continue
		ceil_entries.append(entry("ceiling", wp["pos"] + Vector3(0.0, 3.0, 0.0), int(wp["rot"]), 6000 + i))
	for i in ceil_entries.size():
		w.builder.journal.insert(i, ceil_entries[i])
	# Grenzfaelle am Ende des Journals
	var f0: Dictionary = w.builder.piece_by_uid(floors[0])
	var far := Vector3(site.x + 120.0, w.terrain.height_at(site.x + 120.0, site.z), site.z + 40.0)
	var edge := [
		entry("ceiling", far + Vector3(0, 3.0, 0), 0, 7001),                                                       # E1: Decke ohne Wand
		entry("floor", Vector3(site.x - 60.0, w.terrain.water_level - 1.0, site.z), 0, 7002),                      # E2: unter Wasser
		entry("floor", f0["pos"], int(f0["rot"]), 7003),                                                           # E3: doppelt an derselben Stelle
		entry("t408_gibtsnicht", far + Vector3(10, 0, 0), 0, 7004),                                                # E4: unbekannte id
		entry("floor", f0["pos"] + Vector3(0.0, 3.25, 0.0), int(f0["rot"]), 7005)]                                 # E5: auf einem anderen Modul
	for e in edge:
		w.builder.journal.append(e)
	w._journal_save()
	var total_off: int = w.builder.journal.size()
	check("Journal: 20 Offline-Module (5 davon Grenzfaelle)", total_off == 20, str(total_off))
	report["offline_total"] = total_off
	report["floors"] = floors.size()
	touch("a_offline", JSON.stringify(report))
	var ms_a := await reconnect("a")
	var sent_a := int(w.get("replay_sent") if w.get("replay_sent") != null else 0)
	report["ms_a"] = ms_a
	print("METRIC Nachzug A: 20 Module in ", ms_a, " ms, gesendet ", sent_a)
	check("Nachzug A fertig (Journal leer, keine offene Antwort)", is_resynced(), "%d offen" % w._replay_pending.size())
	var local_only: int = w.builder.pieces.filter(func(p): return p.get("local_only", false)).size()
	var kept: Variant = w.get("_local_only")
	check("Abgelehnte Module bleiben lokal: 4 abgelehnt, davon 3 sichtbar (E4 ohne bekannte id nur vermerkt)", kept != null and (kept as Array).size() == 4 and local_only == 3, "vermerkt %s, sichtbar %d" % [str((kept as Array).size() if kept != null else -1), local_only])
	var texts: Variant = w.get("resync_texts")
	var final_txt := ""
	if texts != null and (texts as Array).size() > 0:
		final_txt = str((texts as Array)[(texts as Array).size() - 1])
	check("Bilanz einmal gemeldet: 4 Module nicht uebernommen mit Gruenden", final_txt.begins_with("16 abgeglichen, 4 Module nicht uebernommen") and "1 im Wasser" in final_txt and "1 ohne Halt" in final_txt and "1 Platz belegt" in final_txt and "1 unbekannte id" in final_txt, final_txt)
	touch("a_done", JSON.stringify(report))

	# ================= Runde B: nichts Neues offline, zweiter Nachzug
	await offline_round("b")
	touch("b_offline")
	var sent_b0 := int(w.get("replay_sent") if w.get("replay_sent") != null else 0)
	var ms_b := await reconnect("b")
	var tf := Time.get_ticks_msec()
	await frames(30)
	print("METRIC Bildzeit im Leerlauf (headless): ", (Time.get_ticks_msec() - tf) / 30.0, " ms")
	var sent_b := int(w.get("replay_sent") if w.get("replay_sent") != null else 0) - sent_b0
	print("METRIC Nachzug B: ", sent_b, " Module gesendet, ", ms_b, " ms")
	check("zweiter Nachzug schickt 0 Module (keine Doppelten)", sent_b == 0 and is_resynced(), "%d gesendet" % sent_b)
	touch("b_done")

	# ================= Runde C: 48 Module offline, Dauer und Anzeige
	await offline_round("c")
	var c_entries := []
	for i in 48:
		var cx := site.x - 300.0 + 8.0 * float(i % 8)
		var cz := site.z + 300.0 + 8.0 * float(i / 8)
		c_entries.append(entry("floor", Vector3(cx, 40.0, cz), 0, 8000 + i))
	for e in c_entries:
		w.builder.journal.append(e)
	w._journal_save()
	check("Journal: 48 Offline-Module", w.builder.journal.size() == 48, str(w.builder.journal.size()))
	var texts_before := (w.get("resync_texts") as Array).size() if w.get("resync_texts") != null else 0
	touch("c_offline")
	var ms_c := await reconnect("c")
	var sync_ms := int(w.get("resync_ms") if w.get("resync_ms") != null else ms_c)
	print("METRIC Nachzug C: 48 Module in ", sync_ms, " ms (Welcome bis Bilanz), mit dem Wiederverbinden ", ms_c, " ms")
	check("48 Module: Nachzug (Welcome bis Bilanz) in <= 3 s", sync_ms <= 3000, "%d ms (Wiederverbinden eingerechnet %d ms)" % [sync_ms, ms_c])
	var seen: Array = (w.get("resync_texts") as Array).slice(texts_before) if w.get("resync_texts") != null else []
	var has_prog := seen.any(func(t): return str(t).begins_with("Module werden abgeglichen (") and str(t).ends_with("/48)"))
	var has_end := seen.any(func(t): return str(t) == "48 Module abgeglichen")
	check("Anzeige: Fortschritt \"Module werden abgeglichen (x/48)\" und am Ende \"48 Module abgeglichen\"", has_prog and has_end, "%d Zeilen, letzte %s" % [seen.size(), str(seen[seen.size() - 1]) if not seen.is_empty() else "-"])
	var tb := Time.get_ticks_usec()
	for i in 20:
		w.builder.apply_net_place({"uid": 9000 + i, "id": "floor", "pos": Vector3(900.0 + 8.0 * i, 40.0, 900.0), "rot": 0, "by": "x"}, false)
	print("METRIC apply_net_place je Modul: ", (Time.get_ticks_usec() - tb) / 20000.0, " ms (bei ", w.builder.pieces.size(), " Modulen)")
	touch("c_done", JSON.stringify({"ms_c": ms_c}))
	await wait_file("all_done", 60.0)
	print("ALLES OK" if fails == 0 else "FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)
