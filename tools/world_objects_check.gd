extends SceneTree

## T421: Weltobjekt-Register. Teile (Argument): orte (Orte nur noch im Register), daten (Register allein, Erweiterbarkeit, Tempo) welt (echte Welt: Zaehlung gegen die Quellsysteme, Speichern/Laden) zeit (Bildzeit, export_for_hub)
var fails := 0
const SAVE := "user://t421_check.json"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func settle() -> void:
	await create_timer(1.2).timeout   # der Spiegel prueft alle 0,5 s (Spielzeit)
	await frames(3)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			daten()
		"welt":
			await welt()
		"orte":
			await orte()
		"zeit":
			await zeit()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

# >>> Testart (Zeilen zwischen den Marken werden gezaehlt)
func dummy_spec() -> Dictionary:
	return {"kind": &"dummy", "defaults": {"hp": 3, "name": "d"}, "owner": "client", "persist": true,
		"on_tick": func(o: Dictionary, dt: float) -> void:
			o["state"]["age"] = float(o["state"].get("age", 0.0)) + dt}
# <<< Testart

func daten() -> void:
	var reg := WorldObjects.new()
	check("Register kennt die fuenf bestehenden Arten (poi, place, find, module, creature)", WorldObjects.kinds.has(&"poi") and WorldObjects.kinds.has(&"place") and WorldObjects.kinds.has(&"find") and WorldObjects.kinds.has(&"module") and WorldObjects.kinds.has(&"creature"), str(WorldObjects.kinds.keys()))
	# --- Erweiterbarkeit: Testart ohne Aenderung an world_objects.gd
	var src := FileAccess.get_file_as_string("res://tools/world_objects_check.gd").split("\n")
	var a := 0
	var b := 0
	for i in src.size():
		if src[i].begins_with("# >>> Testart"):
			a = i
		if src[i].begins_with("# <<< Testart"):
			b = i
	var lines := b - a - 1
	print("METRIC Testart %d Zeilen" % lines)
	check("Testart <= 30 Zeilen", lines <= 30 and lines > 0, "%d" % lines)
	check("vorher: Art dummy unbekannt, spawn wird abgewiesen (Verstoss gezaehlt)", reg.spawn(&"dummy", "0_0", Vector3.ZERO) == &"" and reg.violations == 1, "violations %d" % reg.violations)
	WorldObjects.register_kind(dummy_spec())
	Authority.register_runtime(&"dummy", &"client")   # T422: eine neue Art braucht ihre Zeile in data/authority.gd (Pruefung: zur Laufzeit)
	var ids: Array[StringName] = []
	for i in 3:
		ids.append(reg.spawn(&"dummy", "0_0" if i < 2 else "1_0", Vector3(10.0 * i, 0, 5), {"hp": 3 + i}))
	check("3 Stueck gesetzt: Zahl 3, Segment 0_0 hat 2, 1_0 hat 1", reg.count(&"dummy") == 3 and reg.query("0_0", &"dummy").size() == 2 and reg.query("1_0", &"dummy").size() == 1, "%d" % reg.count(&"dummy"))
	check("Standard-State greift (name = d), uebergebener ueberschreibt (hp 3/4/5)", reg.get_obj(ids[0])["state"]["name"] == "d" and reg.get_obj(ids[2])["state"]["hp"] == 5, str(reg.get_obj(ids[2])["state"]))
	reg.set_state(ids[1], {"hp": 1})
	reg.tick(2.0)
	check("set_state und on_tick der Testart wirken (hp 1, Alter 2,0)", reg.get_obj(ids[1])["state"]["hp"] == 1 and is_equal_approx(float(reg.get_obj(ids[1])["state"]["age"]), 2.0), str(reg.get_obj(ids[1])["state"]))
	var text1 := reg.to_text()
	var reg2 := WorldObjects.new()
	var n := reg2.from_save(JSON.parse_string(text1))
	check("Speichern und Laden (JSON): 3 Stueck, Text identisch", n == 3 and reg2.to_text() == text1, "%d, %d Zeichen" % [n, text1.length()])
	check("at() findet nach dem Laden dasselbe (Umkreis 4 m um (10,5): genau 1)", reg2.at(Vector3(10, 0, 5), 4.0).size() == 1, "%d" % reg2.at(Vector3(10, 0, 5), 4.0).size())
	for id in ids:
		reg2.remove(id)
	check("alle entfernt: 0 Objekte, Raster leer, 0 Verstoesse", reg2.count() == 0 and reg2.integrity() == 0 and reg2._grid.is_empty(), "%d" % reg2.count())
	check("remove eines unbekannten: false, kein Absturz", not reg2.remove(&"gibt:es:nicht"), "")
	check("Grenzfall doppelte Kennung: zweites spawn mit gleichem Schluessel abgewiesen", reg.spawn(&"dummy", "0_0", Vector3.ZERO, {}, "k1") != &"" and reg.spawn(&"dummy", "0_0", Vector3.ZERO, {}, "k1") == &"" and reg.violations == 2, "violations %d" % reg.violations)
	check("Grenzfall ohne Segment: abgewiesen", reg.spawn(&"dummy", "", Vector3.ZERO) == &"", "")
	# --- Tempo: 500 Objekte, at(pos, 4 m)
	var big := WorldObjects.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 421
	for i in 500:
		big.spawn(&"dummy", "0_0", Vector3(rng.randf() * 400.0, 0, rng.randf() * 400.0))
	var t0 := Time.get_ticks_usec()
	var hits := 0
	for i in 200:
		hits += big.at(Vector3(rng.randf() * 400.0, 0, rng.randf() * 400.0), 4.0).size()
	var ms := (Time.get_ticks_usec() - t0) / 200.0 / 1000.0
	# Gegenwert linear: alle 500 durchsehen, Ergebnis muss gleich sein
	var p := Vector3(200, 0, 200)
	var lin := 0
	for id in big.objects:
		var o: Dictionary = big.objects[id]
		if Vector2(o["pos"].x - p.x, o["pos"].z - p.z).length() <= 4.0:
			lin += 1
	check("at(pos, 4 m) bei 500 Objekten <= 0,5 ms (%.4f ms), Treffer gleich einer Linearsuche (%d)" % [ms, lin], ms <= 0.5 and big.at(p, 4.0).size() == lin, "%d Treffer in 200 Abfragen" % hits)
	check("Kein Objekt doppelt, keines ohne Segment (0 Verstoesse bei 500)", big.integrity() == 0 and big.count() == 500, "")
	WorldObjects.kinds.erase(&"dummy")
	Authority.unregister_runtime(&"dummy")

func open_world(pending := {}) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.pending_save = pending
	w.solo_path = SAVE
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.time_of_day.hours_per_second = 0.0
	return w

func sources(w: Node) -> Dictionary:
	var r: Ruins = w.ruins
	var fin := 0
	for s: Dictionary in r.all_sites():
		if s.get("fund", &"") != &"":
			fin += 1
	return {"poi": r.sites.size() + r.landmarks.size() + r.extras.size(), "place": r.places.size(), "find": fin, "module": w.builder.pieces.size(), "creature": w.creatures.list.size()}

func welt() -> void:
	var w := await open_world()
	if w == null:
		return
	await settle()   # Spiegel fuellt sich im Bild (alle 0,5 s)
	var reg: WorldObjects = w.objects
	var src := sources(w)
	var line := []
	var all_ok := true
	for k in src:
		var got := reg.count(StringName(k))
		line.append("%s %d/%d" % [k, got, src[k]])
		all_ok = all_ok and got == int(src[k])
	check("Zaehlung je Art gleich den Quellsystemen (Stand 2964: gleiche Listen, +-0): " + ", ".join(line), all_ok and int(src["poi"]) > 0 and int(src["creature"]) > 0 and int(src["place"]) > 0, "")
	check("jede Art im Segment 0_0 (nichts ohne Segment)", reg.integrity() == 0 and reg.count() == reg.query("0_0").size(), "%d von %d" % [reg.query("0_0").size(), reg.count()])
	var viol := reg.violations
	check("0 Verstoesse beim Spiegeln (keine doppelten Kennungen)", viol == 0, "%d" % viol)
	# jedes Quellobjekt einzeln im Register (nicht nur die Anzahl)
	var miss := 0
	for s: Dictionary in w.ruins.all_sites():
		var kk: StringName = &"place" if (w.ruins.places as Array).has(s) else &"poi"
		if reg.get_obj(StringName("%s:0_0:%s" % [kk, s["id"]])).is_empty():
			miss += 1
	check("jede Ruine/Landmarke/jeder Ort einzeln im Register (0 fehlend)", miss == 0, "%d" % miss)
	# Module: bauen ueber den echten Weg
	for k: StringName in [&"wood", &"stone", &"fiber"]:
		w.inventory.items[k] = 999
	var base_mod := reg.count(&"module")
	var p: Vector3 = w.player.global_position
	var placed := 0
	var far: Vector2 = w.terrain.find_spawn() + Vector2(30, 12)
	for i in 3:
		var q := far + Vector2(6.0 * i, 0)
		if w.builder.place(&"floor", Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y), 0) >= 0:
			placed += 1
	await settle()
	check("Module: %d gesetzt -> Register +%d, gleich Builder (%d)" % [placed, placed, w.builder.pieces.size()], placed > 0 and reg.count(&"module") == base_mod + placed and reg.count(&"module") == w.builder.pieces.size(), "Register %d, Builder %d, vorher %d" % [reg.count(&"module"), w.builder.pieces.size(), base_mod])
	var mods := reg.query("0_0", &"module")
	var near := reg.at((mods[0]["pos"] as Vector3), 1.0, &"module")
	check("at(Modulposition, 1 m, module) findet es", near.size() >= 1, "%d" % near.size())
	# Speichern/Laden ueber den echten Spielstand: persistente Arten vorher/nachher als Text gleich
	var before := reg.to_text()
	var pers: int = reg.to_save().size()
	var js: Array = JSON.parse_string(before)
	var back := WorldObjects.new()
	back.from_save(js)
	check("Spiegel -> JSON -> neues Register: Text identisch (%d persistente Objekte)" % pers, back.to_text() == before and pers > 0, "%d Zeichen" % before.length())
	# Gegenprobe im Kleinen: eine Aenderung im Register macht den Textvergleich rot
	var id0: StringName = StringName(js[0]["id"])
	back.set_state(id0, {"zusatz": 1})
	check("Gegenprobe: veraenderter State -> Textvergleich unterscheidet", back.to_text() != before, "")
	var q2 := far + Vector2(0, 8)
	w.builder.place(&"floor", Vector3(q2.x, w.terrain.height_at(q2.x, q2.y), q2.y), 0)
	await settle()
	check("Spiegel folgt dem Bau: nach weiterem Modul wieder gleiche Zahl wie Builder", reg.count(&"module") == w.builder.pieces.size(), "%d/%d" % [reg.count(&"module"), w.builder.pieces.size()])
	# Echter Spielstand: speichern, Welt zu, neu laden -> persistente Objektliste als Text gleich, ebenso die Zaehlung je Art
	var persist_before := reg.to_text()
	var counts_before := {}
	for k in src:
		counts_before[k] = reg.count(StringName(k))
	counts_before["module"] = w.builder.pieces.size()
	w.save_game(false)
	root.remove_child(w)
	w.queue_free()
	await frames(10)
	var data := Savegame.read(SAVE)
	if not data["ok"]:
		check("Spielstand lesbar", false, str(data))
		return
	var w2 := await open_world(data["data"])
	if w2 == null:
		return
	await settle()
	var reg2: WorldObjects = w2.objects
	var same := true
	var cl := []
	for k in counts_before:
		var g := reg2.count(StringName(k))
		cl.append("%s %d/%d" % [k, g, counts_before[k]])
		same = same and g == int(counts_before[k])
	check("Neu laden: Zahl je Art wie vorher: " + ", ".join(cl), same, "")
	check("Neu laden: persistente Objektliste (Module, Fundstellen) als Text identisch (%d Zeichen)" % persist_before.length(), reg2.to_text() == persist_before, "")
	root.remove_child(w2)
	w2.queue_free()
	await frames(10)

func key_e() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await frames(2)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await frames(4)

func stand_at(w: Node, r: Vector3) -> void:
	var pl: PlayerController = w.player
	pl.global_position = Vector3(r.x, w.terrain.height_at(r.x, r.z) + 0.2, r.z)
	pl.velocity = Vector3.ZERO
	await frames(3)
	await physics_frame

func place_of(w: Node, pk: StringName) -> Dictionary:
	for s: Dictionary in w.ruins.places:
		if s["kind"] == pk:
			return s
	return {}

## Die Orte leben nur noch im Register: Zustand (got/regrow), Speichern/Laden ueber to_save/from_save, kein alter Schluessel "orte" mehr.
func orte() -> void:
	var w := await open_world()
	if w == null:
		return
	var reg: WorldObjects = w.objects
	var n_src: int = w.ruins.places.size()
	check("Orte je Segment: Register %d = Ruins.places %d (wie vorher, +-0)" % [reg.count(&"place", "0_0"), n_src], reg.count(&"place", "0_0") == n_src and n_src >= 4 and reg.count(&"place") == n_src, "")
	check("Ort-Objekte tragen id und Ortsart, 0 Verstoesse", reg.integrity() == 0 and reg.violations == 0 and not reg.query("0_0", &"place").any(func(o): return str(o["state"]["pk"]) == ""), "")
	check("vor jeder Entnahme: nichts zu speichern (sparse), Spielstand ohne Schluessel orte", reg.to_save_kind(&"place").is_empty() and not w.save_dict().has("orte"), str(reg.to_save_kind(&"place").size()))
	var h := place_of(w, &"hermit")
	var f := place_of(w, &"fisher")
	for s in [h, f]:
		w.pois.poll_discovery(s["pos"])
		await stand_at(w, s["relic"])
		await key_e()
	var hid := StringName("place:0_0:%s" % h["id"])
	var fid := StringName("place:0_0:%s" % f["id"])
	var hs: Dictionary = reg.get_obj(hid)["state"]
	var fs: Dictionary = reg.get_obj(fid)["state"]
	check("Einsiedlerhuette genommen: Register got=true, nichts mehr zu holen", hs["got"] == true and w.pois.goods_available(h["id"]).is_empty(), str(hs))
	check("Fischerhuette genommen: Register regrow = Spieltag %.3f (>= 0), got=true (einmaliges Netz)" % float(fs["regrow"]), float(fs["regrow"]) >= 0.0 and fs["got"] == true, str(fs))
	var saved := reg.to_save_kind(&"place")
	check("to_save: genau die zwei geaenderten Orte (nicht alle %d)" % n_src, saved.size() == 2, "%d" % saved.size())
	var sd: Dictionary = w.save_dict()
	check("Spielstand enthaelt objekte (2 Orte) und keinen alten Schluessel orte", sd.has("objekte") and (sd["objekte"] as Array).size() == 2 and not sd.has("orte"), str(sd.keys().size()))
	var text_before := JSON.stringify(saved)
	var regrow_before := float(fs["regrow"])
	w.save_game(false)
	root.remove_child(w)
	w.queue_free()
	await frames(10)
	var data := Savegame.read(SAVE)
	check("Spielstand lesbar", data["ok"], "")
	var w2 := await open_world(data["data"])
	if w2 == null:
		return
	var reg2: WorldObjects = w2.objects
	check("Neu laden: Zustand der Orte aus dem Register identisch (Text %d Zeichen)" % text_before.length(), JSON.stringify(reg2.to_save_kind(&"place")) == text_before, "")
	check("Neu laden: Einsiedlerhuette weiter genommen (kein zweites Mal), Regrow-Tag gleich", w2.pois.goods_available(h["id"]).is_empty() and absf(float(reg2.get_obj(fid)["state"]["regrow"]) - regrow_before) < 0.001, "")
	var untouched := 0
	for o in reg2.query("0_0", &"place"):
		if o["id"] != hid and o["id"] != fid and o["state"]["got"] == false and float(o["state"]["regrow"]) < 0.0:
			untouched += 1
	check("Neu laden: die anderen %d Orte unberuehrt" % (n_src - 2), untouched == n_src - 2, "%d" % untouched)
	# Gegenprobe im Kleinen: Zustand zuruecksetzen -> Vorrat wieder da (die Pruefung kann also rot werden)
	reg2.set_state(hid, {"got": false})
	check("Gegenprobe: got=false im Register -> Vorrat wieder verfuegbar", not w2.pois.goods_available(h["id"]).is_empty(), "")
	# Ort weicht Modulen: Objekt verschwindet mit
	w2.inventory.items[&"wood"] = 999
	w2.inventory.items[&"stone"] = 999
	var site := place_of(w2, &"signal")
	var placed := -1
	for off: Vector2 in [Vector2.ZERO, Vector2(2, 0), Vector2(0, 2), Vector2(-2, 0), Vector2(0, -2)]:
		var q := Vector2(site["pos"].x, site["pos"].z) + off + Vector2(1, 1)
		placed = w2.builder.place(&"floor", Vector3(q.x, w2.terrain.height_at(q.x, q.y), q.y), 0)
		if placed >= 0:
			break
	w2.pois.yield_to(w2.builder.pieces)
	check("Ort ueberbaut: Objekt aus dem Register entfernt (%d -> %d)" % [n_src, reg2.count(&"place")], placed >= 0 and reg2.count(&"place") == n_src - 1 and reg2.get_obj(StringName("place:0_0:%s" % site["id"])).is_empty(), "uid %d" % placed)
	root.remove_child(w2)
	w2.queue_free()
	await frames(10)
	# Alter Spielstand (vor T421, Schluessel orte): wandert ins Register
	var old := (data["data"] as Dictionary).duplicate(true)
	old.erase("objekte")
	old["orte"] = {"got": ["0_0:%s" % h["id"]], "regrow": {"0_0:%s" % f["id"]: 3.25}}
	var w3 := await open_world(old)
	if w3 == null:
		return
	check("Alter Spielstand (orte): Einsiedlerhuette got, Fischerhuette regrow 3,25 im Register", w3.objects.get_obj(hid)["state"]["got"] == true and absf(float(w3.objects.get_obj(fid)["state"]["regrow"]) - 3.25) < 0.001, "")
	root.remove_child(w3)
	w3.queue_free()
	await frames(10)

func zeit() -> void:
	var w := await open_world()
	if w == null:
		return
	await frames(40)
	var reg: WorldObjects = w.objects
	var u0 := Time.get_ticks_usec()
	for i in 20000:
		reg.poll(w, 0.0)   # Signatur wird nur alle 0,5 s geprueft; delta 0 = der billige Pfad
	var us_idle := (Time.get_ticks_usec() - u0) / 20000.0
	u0 = Time.get_ticks_usec()
	for i in 200:
		reg._tick_acc = 1.0
		reg.poll(w, 0.0)
	var us_sig := (Time.get_ticks_usec() - u0) / 200.0
	u0 = Time.get_ticks_usec()
	for i in 20:
		reg.sync(w)
	var ms_sync := (Time.get_ticks_usec() - u0) / 20.0 / 1000.0
	print("METRIC Register: poll im Bild %.2f us, Signaturpruefung %.1f us (alle 0,5 s), volle Spiegelung %.2f ms (%d Objekte)" % [us_idle, us_sig, ms_sync, reg.count()])
	# llvmpipe rauscht 1-4 %: 25 abwechselnde Paare, Median der Paardifferenzen (aus/an/aus gemittelt gegen Drift)
	var diffs := []
	var offs := []
	var prev_off := 0.0
	for cyc in 26:
		reg.enabled = false
		var a := Time.get_ticks_usec()
		await frames(6)
		var off_t := (Time.get_ticks_usec() - a) / 6000.0
		reg.enabled = true
		a = Time.get_ticks_usec()
		await frames(6)
		var on_t := (Time.get_ticks_usec() - a) / 6000.0
		offs.append(off_t)
		if cyc > 0:
			diffs.append(on_t - (off_t + prev_off) * 0.5)
		prev_off = off_t
	reg.enabled = true
	offs.sort()
	diffs.sort()
	var d_pct: float = float(diffs[diffs.size() / 2]) / float(offs[offs.size() / 2]) * 100.0
	check("Bildzeit Register an/aus <= +1 %% (Median %.0f ms ohne, Paardifferenz %+.1f ms, %+.2f %%)" % [offs[offs.size() / 2], diffs[diffs.size() / 2], d_pct], d_pct <= 1.0, "")
	var t0 := Time.get_ticks_usec()
	var ce: Array = w.creatures.export_for_hub()
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	check("export_for_hub <= 400 ms (%.0f ms, %d Kreaturen)" % [ms, ce.size()], ms <= 400.0, "")
