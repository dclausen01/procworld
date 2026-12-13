extends SceneTree

## T434: Baumodule im Weltobjekt-Register. Teile (Argument): daten (Bestand, Schreibweg, Speichern/Laden 3x, Verschieben/Abbau) zeit (Bildzeit, Zugriffszeit, export_for_hub)
var fails := 0
const SAVE := "user://t434_check.json"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			await daten()
		"zeit":
			await zeit()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func open_world(pending := {}) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.pending_save = pending
	w.solo_path = SAVE
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	return w

func close_world(w: Node) -> void:
	root.remove_child(w)
	w.queue_free()
	await frames(10)

func module_text(w: Node) -> String:
	w.builder._reg_check()
	return JSON.stringify(w.objects.to_save_kind(&"module"))

func records_text(w: Node) -> String:
	var rows := []
	for p in w.builder.pieces:
		rows.append("%d|%s|%.2f,%.2f,%.2f|%d" % [int(p["uid"]), p["id"], p["pos"].x, p["pos"].y, p["pos"].z, int(p["rot"])])
	return "\n".join(rows)

func daten() -> void:
	# --- Schreibweg: der Builder haengt nirgends mehr selbst an `pieces`
	var src := FileAccess.get_file_as_string("res://scripts/builder.gd").split("\n")
	var bad := []
	for i in src.size():
		var l: String = src[i]
		if ("pieces.append(" in l or "pieces.remove_at(" in l or "pieces.erase(" in l or "pieces = " in l or "pieces.clear(" in l) and not l.strip_edges().begins_with("#"):
			bad.append(i + 1)
	# erlaubt: die Helfer _reg_add/_reg_del/_reg_set selbst (je eine Zeile)
	check("builder.gd schreibt Module nur ueber das Register: direkte Schreibstellen an `pieces` = 3 (nur in _reg_add/_reg_del/_reg_set), gefunden %d" % bad.size(), bad.size() == 3 and FileAccess.get_file_as_string("res://scripts/builder.gd").contains("func module_records"), str(bad))
	var w := await open_world()
	if w == null:
		return
	var b: Builder = w.builder
	var reg: WorldObjects = w.objects
	check("Start: 0 Module, Register 0 (Stand 2965: leere Welt)", b.pieces.size() == 0 and reg.count(&"module") == 0, "")
	for k: StringName in [&"wood", &"stone", &"fiber"]:
		w.inventory.items[k] = 999
	var far: Vector2 = w.terrain.find_spawn() + Vector2(30, 12)
	var uids := []
	for i in 6:
		var q := far + Vector2(5.0 * (i % 3), 5.0 * (i / 3))
		uids.append(b.place(&"floor", Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y), 0))
	var placed := uids.filter(func(u): return u >= 0).size()
	var seg: String = w.segments.cur_key()
	check("Bestand: %d Module gesetzt -> Register %d = Sicht %d = Spielstand-Zeilen %d" % [placed, reg.count(&"module", seg), b.pieces.size(), b.module_records().size()], placed == 6 and reg.count(&"module", seg) == 6 and b.pieces.size() == 6 and b.module_records().size() == 6 and (Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, b, w.gathering, w.pois)["builder"]["pieces"] as Array).size() == 6, "")
	var same := 0
	for p in b.pieces:
		var o := reg.get_obj(StringName("module:%s:%d" % [seg, int(p["uid"])]))
		if not o.is_empty() and o["state"] == p and o["pos"] == p["pos"]:
			same += 1
	check("Ein Datensatz je Modul: Register-State ist derselbe Dictionary wie in der Sicht (%d von 6)" % same, same == 6, "")
	check("0 Verstoesse (keine doppelten Kennungen, nichts ohne Segment)", reg.integrity() == 0 and reg.violations == 0, "")
	check("piece_by_uid liest ueber das Register: uid %d gefunden, unbekannte uid 424242 leer" % int(uids[0]), not b.piece_by_uid(int(uids[0])).is_empty() and b.piece_by_uid(424242).is_empty(), "")
	var p0: Vector3 = b.piece_by_uid(int(uids[0]))["pos"]
	check("at(Modulposition, 0,5 m, module) findet genau das eine", reg.at(p0, 0.5, &"module").size() == 1, "%d" % reg.at(p0, 0.5, &"module").size())
	# --- Verschieben (Hub-Weg apply_net_move): Raster folgt
	var mp := b.piece_by_uid(int(uids[0])).duplicate()
	var np0 := p0 + Vector3(0, 0, 40.0)
	mp["pos"] = np0
	b.apply_net_move(mp)
	check("Verschoben um 40 m: at() findet es an der neuen Stelle (1), an der alten nicht mehr (0)", reg.at(np0, 0.5, &"module").size() == 1 and reg.at(p0, 0.5, &"module").size() == 0, "")
	mp["pos"] = p0
	b.apply_net_move(mp)   # zurueck an den gueltigen Platz (ein 40 m entferntes Modul wuerde beim Laden vom Heilen entfernt)
	check("Zurueck verschoben: at() findet es wieder an der alten Stelle", reg.at(p0, 0.5, &"module").size() == 1 and reg.at(np0, 0.5, &"module").size() == 0, "")
	# --- Abbau ueber den echten Weg
	var gone := int(uids[5])
	check("Abbau (Builder.remove): true, Register 5, Sicht 5, Modul weg", b.remove(gone) and reg.count(&"module", seg) == 5 and b.pieces.size() == 5 and b.piece_by_uid(gone).is_empty(), "")
	# --- Gegenprobe im Kleinen: Werkzeuge, die noch direkt an pieces haengen, bleiben lesbar
	b.pieces.append({"uid": 9001, "id": &"floor", "pos": Vector3(far.x, 60.0, far.y + 60.0), "rot": 0, "supported": true})
	check("Direkt angehaengtes Modul (Werkzeug-Weg): piece_by_uid findet es, Register 6 danach", not b.piece_by_uid(9001).is_empty() and reg.count(&"module", seg) == 6, "%d" % reg.count(&"module", seg))
	b.pieces.pop_back()
	b._reg_check()
	var t_before := module_text(w)
	var rec_before := records_text(w)
	var js_text := JSON.stringify(reg.to_save_kind(&"module"))
	var back := WorldObjects.new()
	var n := back.from_save(JSON.parse_string(js_text))
	check("Register -> JSON -> neues Register (from_save): %d Module, Text identisch (%d Zeichen)" % [n, js_text.length()], n == 5 and JSON.stringify(back.to_save_kind(&"module")) == js_text, "")
	b.pieces[0]["rot"] = (int(b.pieces[0]["rot"]) + 1) % 4
	check("Gegenprobe: Aenderung eines Moduls veraendert den Registertext (State ist geteilt)", module_text(w) != js_text, "")
	b.pieces[0]["rot"] = (int(b.pieces[0]["rot"]) + 3) % 4
	check("... und zurueck: wieder gleich", module_text(w) == js_text, "")
	# --- Speichern/Laden 3x: bitgleich
	w.save_game(false)
	await close_world(w)
	var ok3 := true
	var ok3r := true
	var info := []
	for round in 3:
		var data := Savegame.read(SAVE)
		if not data["ok"]:
			check("Spielstand lesbar", false, str(data))
			return
		var w2 := await open_world(data["data"])
		if w2 == null:
			return
		await frames(10)
		var mt := module_text(w2)
		var rt := records_text(w2)
		ok3 = ok3 and mt == t_before
		ok3r = ok3r and rt == rec_before
		info.append("%d Zeichen, %d Module" % [mt.length(), w2.builder.pieces.size()])
		if mt != t_before:
			print("DIFF ", mt.substr(0, 300), "\n  <>\n", t_before.substr(0, 300))
		w2.save_game(false)
		await close_world(w2)
	check("Speichern/Laden 3x: Modulliste im Register bitgleich (%s)" % ", ".join(info), ok3, "")
	check("Speichern/Laden 3x: Reihenfolge und Werte der Sicht bitgleich", ok3r, "")

func zeit() -> void:
	var w := await open_world()
	if w == null:
		return
	var b: Builder = w.builder
	for k: StringName in [&"wood", &"stone", &"fiber"]:
		w.inventory.items[k] = 9999
	var far: Vector2 = w.terrain.find_spawn() + Vector2(30, 12)
	var n := 0
	for i in 200:
		var q := far + Vector2(4.0 * (i % 20), 4.0 * (i / 20))
		if b.place(&"floor", Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y), 0) >= 0:
			n += 1
	await frames(30)
	var uid_last := int(b.pieces.back()["uid"])
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		b.piece_by_uid(uid_last)
	var us_reg := (Time.get_ticks_usec() - t0) / 2000.0
	t0 = Time.get_ticks_usec()
	for i in 2000:
		for p in b.pieces:
			if p["uid"] == uid_last:
				break
	var us_lin := (Time.get_ticks_usec() - t0) / 2000.0
	print("METRIC %d Module: piece_by_uid ueber Register %.2f us, Linearsuche %.2f us" % [n, us_reg, us_lin])
	check("piece_by_uid ueber das Register nicht langsamer als die Linearsuche (%.2f vs %.2f us)" % [us_reg, us_lin], us_reg <= us_lin * 1.2 + 0.5, "")
	var diffs := []
	var offs := []
	var prev := 0.0
	for cyc in 26:
		w.objects.enabled = false
		var a := Time.get_ticks_usec()
		await frames(6)
		var off_t := (Time.get_ticks_usec() - a) / 6000.0
		w.objects.enabled = true
		a = Time.get_ticks_usec()
		await frames(6)
		var on_t := (Time.get_ticks_usec() - a) / 6000.0
		offs.append(off_t)
		if cyc > 0:
			diffs.append(on_t - (off_t + prev) * 0.5)
		prev = off_t
	offs.sort()
	diffs.sort()
	var pct: float = float(diffs[diffs.size() / 2]) / float(offs[offs.size() / 2]) * 100.0
	check("Bildzeit mit %d Modulen, Register aktiv an/aus <= +2 %% (Median %.0f ms, Paardifferenz %+.1f ms, %+.2f %%)" % [n, offs[offs.size() / 2], diffs[diffs.size() / 2], pct], pct <= 2.0, "")
	var t1 := Time.get_ticks_usec()
	var ce: Array = w.creatures.export_for_hub()
	var ms := (Time.get_ticks_usec() - t1) / 1000.0
	check("export_for_hub <= 400 ms (%.0f ms, %d Kreaturen)" % [ms, ce.size()], ms <= 400.0, "")
	t1 = Time.get_ticks_usec()
	var rec := b.module_records()
	print("METRIC module_records %.2f ms (%d)" % [(Time.get_ticks_usec() - t1) / 1000.0, rec.size()])
