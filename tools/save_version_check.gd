extends SceneTree

## T423: Spielstand versionieren und migrieren. Argument: (keins) alles. Eigener Solo-Ordner je Lauf (PW_SOLO_DIR, vom Skript gesetzt).
## Fixture tools/fixtures/save_2965.json: ein echter Spielstand, geschrieben vom Stand 2965 (Version 3, ohne gen_version).
var fails := 0
const SAVE := "user://t423_check.json"
const FIXTURE := "res://tools/fixtures/save_2965.json"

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
	await daten()
	await welt()
	await bild()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func fixture() -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))

func open_world(pending := {}, args := ["--world", "klein", "--seed", "1337"]) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(args)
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

func daten() -> void:
	var fx := fixture()
	check("Fixture ist ein echter Spielstand von 2965: Version %d, kein gen_version, %d Module" % [int(fx["version"]), (fx["builder"]["pieces"] as Array).size()], int(fx["version"]) == 3 and not fx.has("gen_version") and (fx["builder"]["pieces"] as Array).size() == 3, "")
	check("Programm kennt Version %d, Welterzeugung %d (getrennt)" % [SaveMigration.CURRENT, SaveMigration.GEN_VERSION], SaveMigration.CURRENT == 4 and SaveMigration.GEN_VERSION == SaveMigration.GEN_KEYS.size() and Savegame.SAVE_VERSION == SaveMigration.CURRENT, "")
	check("MIGRATIONS hat fuer jede Version eine Zeile (0..%d)" % (SaveMigration.CURRENT - 1), SaveMigration.MIGRATIONS.size() == SaveMigration.CURRENT and range(SaveMigration.CURRENT).all(func(v): return SaveMigration.MIGRATIONS.has(v)), "")
	var r := Savegame.parse(JSON.stringify(fx))
	var d: Dictionary = r["data"]
	check("Stand von 2965 laedt: 0 Fehler (%s), Version danach %d, gen_version %d" % [r["error"], int(d.get("version", -1)), int(d.get("gen_version", -1))], r["ok"] and int(d["version"]) == 4 and int(d["gen_version"]) == 4, "")
	check("... Module, Inventar, Spielerposition unveraendert uebernommen", JSON.stringify(d["builder"]) == JSON.stringify(fx["builder"]) and JSON.stringify(d["inventory"]) == JSON.stringify(fx["inventory"]) and JSON.stringify(d["player"]) == JSON.stringify(fx["player"]), "")
	# --- einzeln entfernte Felder -> Standardwert, kein Absturz (3 Faelle + gen_version + altes "orte")
	var cases := {"day": 0, "hand": {"owned": [], "current": ""}, "objekte": [], "wissen": [], "map": "", "spawn_bed": -1}
	var bad := []
	for k in cases:
		var f := fixture()
		f.erase(k)
		var rr := Savegame.parse(JSON.stringify(f))
		var got: Variant = rr["data"].get(k) if rr["ok"] else null
		if not rr["ok"] or JSON.stringify(got) != JSON.stringify(cases[k]) or int(rr["data"]["version"]) != 4:
			bad.append("%s -> %s" % [k, str(got)])
	check("Feld einzeln entfernt (%s): jeweils Standardwert, ok, Version 4" % ", ".join(cases.keys()), bad.is_empty(), str(bad))
	var f2 := fixture()
	f2.erase("gen_version")
	check("gen_version entfernt: aus gen abgeleitet (4 Schluessel -> %d)" % int(Savegame.parse(JSON.stringify(f2))["data"]["gen_version"]), int(Savegame.parse(JSON.stringify(f2))["data"]["gen_version"]) == 4, "")
	var f3 := fixture()
	f3["gen"] = {"ridge_soft": 1.0, "peak_round": 0.0}
	check("Grenzfall alte Welt (gen nur mit 2 von 4 Schluesseln): gen_version 2", int(Savegame.parse(JSON.stringify(f3))["data"]["gen_version"]) == 2, "")
	var f4 := fixture()
	f4["objekte"] = []
	f4["orte"] = {"got": ["0_0:hermit_p0"], "regrow": {"0_0:fisher_p0": 3.25}}
	var d4: Dictionary = Savegame.parse(JSON.stringify(f4))["data"]
	check("Altes 'orte' (vor T421) wandert in 'objekte': 2 Eintraege, 'orte' weg", (d4["objekte"] as Array).size() == 2 and not d4.has("orte"), str((d4["objekte"] as Array).size()))
	var f5 := fixture()
	f5.erase("gegner_alt")
	check("... gegner_alt entfernt: bleibt weg (Fehlen heisst: alle bekannten Segmente alt)", not Savegame.parse(JSON.stringify(f5))["data"].has("gegner_alt"), "")
	# --- neuer als das Programm
	var n1 := fixture()
	n1["version"] = SaveMigration.CURRENT + 1
	var rn := Savegame.parse(JSON.stringify(n1))
	check("Spielstand NEUER (Version %d): abgelehnt mit Meldung '%s'" % [n1["version"], rn["error"]], not rn["ok"] and rn["error"].begins_with("Dieser Spielstand stammt aus einer neueren Version") and rn.get("newer", false), "")
	check("... Meldung nennt beide Zahlen (5 und 4)", rn["error"].contains("5") and rn["error"].contains("4"), "")
	var n2 := fixture()
	n2["gen_version"] = SaveMigration.GEN_VERSION + 1
	check("Welterzeugung neuer (gen_version 5): ebenfalls abgelehnt", not Savegame.parse(JSON.stringify(n2))["ok"], "")
	var n3 := fixture()
	n3["version"] = SaveMigration.CURRENT
	check("Grenzfall genau die Programmversion: ok", Savegame.parse(JSON.stringify(n3))["ok"], "")

## Echte Welt: Fixture laden, speichern, 5x hin und her
func welt() -> void:
	var fx := fixture()
	var w := await open_world(Savegame.parse(JSON.stringify(fx))["data"])
	if w == null:
		check("Welt mit dem Stand von 2965 startet", false, "")
		return
	await frames(40)
	check("Stand von 2965 in der echten Welt: %d Module, Inventar Holz %d, Kreatur tot, Ort genommen" % [w.builder.pieces.size(), w.inventory.count(&"wood")], w.builder.pieces.size() == 3 and w.inventory.count(&"wood") == int(fx["inventory"]["wood"]) and w.objects.count(&"place") > 0, "")
	var dead := 0
	for o in w.objects.query(w.segments.cur_key(), &"creature"):
		if o["state"]["state"] == &"dead":
			dead += 1
	check("... die tote Kreatur aus dem Stand ist tot (%d)" % dead, dead == 1, "")
	var got_places := 0
	for o in w.objects.query(w.segments.cur_key(), &"place"):
		if o["state"]["got"] == true:
			got_places += 1
	check("... der genommene Ort ist genommen (%d)" % got_places, got_places == 1, "")
	w.save_game(false)
	await close_world(w)
	var saved := Savegame.read(SAVE)
	check("Naechstes Speichern schreibt Version %d und gen_version %d" % [int(saved["data"].get("version", -1)), int(saved["data"].get("gen_version", -1))], saved["ok"] and int(saved["data"]["version"]) == 4 and int(saved["data"]["gen_version"]) == SaveMigration.GEN_VERSION, "")
	# --- 5x hin und her: Objekte, Inventar, Module bitgleich
	var base := ""
	var all_same := true
	var infos := []
	var resp := []
	for round in 5:
		var data := Savegame.read(SAVE)
		var w2 := await open_world(data["data"])
		if w2 == null:
			return
		await frames(30)
		var objs: Array = w2.objects.to_save_kinds([&"place", &"creature"])
		for e in objs:
			if e["state"].has("respawn"):   # der Wiederkehr-Zaehler der Toten laeuft mit der Spielzeit weiter: nur ihr Wert faellt (unten geprueft), er gehoert nicht in den Textvergleich
				resp.append(float(e["state"]["respawn"]))
				e["state"]["respawn"] = 0
		var txt := JSON.stringify([objs, w2.inventory.items, w2.builder.module_records(), w2.builder._next_uid])
		if round == 0:
			base = txt
		all_same = all_same and txt == base
		if txt != base:
			for k in mini(txt.length(), base.length()):
				if txt[k] != base[k]:
					print("DIFF ab ", k, ": ", base.substr(maxi(k - 60, 0), 140), "  <>  ", txt.substr(maxi(k - 60, 0), 140))
					break
		infos.append("%d" % txt.length())
		w2.save_game(false)
		await close_world(w2)
	check("5x speichern/laden: Objekte, Inventar, Module als Text bitgleich (%s Zeichen)" % "/".join(infos), all_same, "")
	var falling := true
	for i in range(1, resp.size()):
		falling = falling and float(resp[i]) < float(resp[i - 1]) and float(resp[i]) <= Creatures.RESPAWN_S
	check("... der Wiederkehr-Zaehler der toten Kreatur faellt von Runde zu Runde, wird nie zurueckgesetzt (%s)" % str(resp.map(func(x): return snappedf(x, 0.1))), resp.size() == 5 and falling, "")

## Neuerer Stand im Startmenue: abgelehnt, Meldung im Bild
func bild() -> void:
	var SW: GDScript = load("res://scripts/solo_worlds.gd")
	var ad: Dictionary = SW.add("Neuerstand", 1337, &"klein")
	var newer := fixture()
	newer["version"] = SaveMigration.CURRENT + 1
	var f := FileAccess.open(ad["entry"]["file"], FileAccess.WRITE)
	f.store_string(JSON.stringify(newer))
	f.close()
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--start-screen"])
	w.menu_quit = func(): pass
	root.add_child(w)
	var t := 0
	while w.menu_nodes.is_empty() and t < 600:
		await process_frame
		t += 1
	await frames(10)
	var sc = w.start_screen
	sc.open("waehlen")
	sc.set_mode("waehlen", true)
	await frames(5)
	var btn: Button = sc.find_child("Solo_0", true, false)
	check("Startmenue: Welt 'Neuerstand' in der Liste", btn != null and btn.text.begins_with("Neuerstand"), "")
	if btn == null:
		return
	btn.pressed.emit()
	await frames(10)
	var lab: Label = sc.nodes["solo_info"]
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://docs/bilder/t423_neuer.png")
	var tr := root.get_final_transform()
	var rr := lab.get_global_rect()
	var r := Rect2i(Vector2i(tr * rr.position), Vector2i(tr * rr.end - tr * rr.position))
	var bad := Color(1.0, 0.62, 0.55)
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, img.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, img.get_width())):
			var c := img.get_pixel(x, y)
			if absf(c.r - bad.r) < 0.15 and absf(c.g - bad.g) < 0.15 and absf(c.b - bad.b) < 0.15:
				n += 1
	check("Meldung im Bild: '%s' (%d Schriftpixel, Fenster %dx%d)" % [lab.text, n, img.get_width(), img.get_height()], lab.visible and lab.text.contains("neueren Version") and n >= 100, "")
	check("Welt nicht veraendert: kein Spieler gestartet, Menue noch offen, Datei unveraendert (Version %d)" % (SaveMigration.CURRENT + 1), w.player == null and w.start_screen != null and int(JSON.parse_string(FileAccess.get_file_as_string(ad["entry"]["file"]))["version"]) == SaveMigration.CURRENT + 1, "")
	# Gegenprobe: ein ladbarer Stand startet dagegen (Knopf waehlt die Welt)
	var good := fixture()
	var gf := FileAccess.open(ad["entry"]["file"], FileAccess.WRITE)
	gf.store_string(JSON.stringify(good))
	gf.close()
	check("Gegenprobe: derselbe Eintrag mit Stand von 2965 ist lesbar (parse ok)", Savegame.read(ad["entry"]["file"])["ok"], "")
	w.queue_free()
