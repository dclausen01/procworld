extends SceneTree

## T425: Kreaturen als Datentabelle (data/creatures.gd). Argument --golden: schreibt nur tools/fixtures/creature_golden.txt (am ALTEN Stand zu erzeugen:
## Leben, Pfeil-Ausweichen und Beute je Art aus den alten Code-Pfaden). Sonst:
##   daten: Gleichheit zu 2965 (gedruckt), Konstanten = Tabelle, Marker = alte Listen, Inseltypen, Ausweichen-Bereich (Info)
##   welt:  Testart dummy als reine Tabellenzeile (laeuft, greift nach Tabellenwerten an), Boss-Zeile mit 750 Leben (Datenprobe, im Bild), export_for_hub <= 400 ms
const GOLDEN := "res://tools/fixtures/creature_golden.txt"
const KINDS := [&"", &"runner", &"guard", &"wolf", &"giant"]
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

## Leben, Ausweichen, Beute je Art aus dem Code (alter und neuer Stand gleich zu lesen: Creatures.base_hp, dodge_chance, Loot.TABLE)
func code_values() -> Array:
	var out := []
	Creatures.test_dodge = -1.0
	for k in KINDS:
		var cr := {"kind": k, "isle": &"heimat"}
		var tb: Array = (Loot.TABLE[k] as Array)
		out.append("%s leben=%d ausweichen=%.2f beute=%s x%d" % [str(k) if str(k) != "" else "nacht", Creatures.base_hp(k), Creatures.dodge_chance(cr), str(tb[0]), int(tb[1])])
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var now := code_values()
	if "--golden" in OS.get_cmdline_user_args() or "--golden" in OS.get_cmdline_args():
		var f := FileAccess.open(GOLDEN, FileAccess.WRITE)
		f.store_string("\n".join(now) + "\n")
		f.close()
		print("GOLDEN ", now.size(), " Zeilen")
		quit(0)
		return
	daten(now)
	await welt()
	print("ZUSAMMENFASSUNG ", fails, " Fehler (", Time.get_ticks_msec() / 1000, " s)")
	quit(1 if fails > 0 else 0)

## Beschlossene Aenderungen seit 2965 (je Art: Zeile des alten Stands -> Zeile jetzt). Alles andere muss identisch bleiben.
const DECIDED := {"giant": ["giant leben=40 ausweichen=0.00 beute=rock_heart x1", "giant leben=40 ausweichen=0.05 beute=rock_heart x1"]}   # T437 (Dennis 13.12.2026): Riese 0 -> 5 %

func daten(now: Array) -> void:
	var gold := FileAccess.get_file_as_string(GOLDEN).strip_edges().split("\n")
	var dev := 0
	var decided := 0
	for i in now.size():
		var same: bool = i < gold.size() and gold[i] == now[i]
		var kind: String = (now[i] as String).split(" ")[0]
		var is_decided: bool = not same and DECIDED.has(kind) and gold[i] == DECIDED[kind][0] and now[i] == DECIDED[kind][1]
		print("VERGLEICH 2965: ", gold[i] if i < gold.size() else "-", "  |  neu: ", now[i], "  ", "gleich" if same else ("BESCHLOSSEN (T437)" if is_decided else "ABWEICHUNG"))
		if is_decided:
			decided += 1
		elif not same:
			dev += 1
	check("Leben/Ausweichen/Beute je Art identisch zu 2965: %d Abweichungen in %d Arten (%d beschlossene Aenderung: Riese Ausweichen 0 -> 0,05)" % [dev, now.size(), decided], dev == 0 and decided == 1 and now.size() == 5 and gold.size() == 5, "")
	# direkt aus der Tabelle (nicht ueber den Code): dieselben Zahlen
	var direct := true
	for k in KINDS:
		var r := CreatureTable.row(k)
		var kn: String = str(k) if str(k) != "" else "nacht"
		var g: String = DECIDED[kn][1] if DECIDED.has(kn) else gold[KINDS.find(k)]
		direct = direct and g.contains("leben=%d " % int(r["leben"])) and g.contains("ausweichen=%.2f" % float(r["ausweichen"])) and g.contains(str(r["beute"][0][0])) and g.ends_with("x%d" % int(r["beute"][0][1]))
	check("Tabellenzeilen selbst (nicht der Code) tragen dieselben Zahlen wie 2965", direct, "")
	# abgeleitete Konstanten = Tabelle
	var c := Creatures
	var consts_ok := c.HP == CreatureTable.ROWS[&""]["leben"] and c.R_DAMAGE == CreatureTable.ROWS[&"runner"]["angriff"]["schaden"] and c.W_BITE_R == CreatureTable.ROWS[&"wolf"]["angriff"]["reichweite"] \
		and c.GI_CD == CreatureTable.ROWS[&"giant"]["angriff"]["pause"] and c.G_PERIOD == CreatureTable.ROWS[&"guard"]["angriff"]["pause"] and c.ATTACK_R == CreatureTable.ROWS[&""]["angriff"]["reichweite"]
	for k in KINDS:
		consts_ok = consts_ok and c.ARROW_DODGE[k] == CreatureTable.dodge(k) and c.BODY_H[k] == CreatureTable.row(k)["groesse"] and c.BODY_COLOR[k] == CreatureTable.row(k)["farbe"]
	check("Konstanten in creatures.gd sind aus der Tabelle abgeleitet (Stichprobe + ARROW_DODGE/BODY_H/BODY_COLOR je Art)", consts_ok, "")
	# Marker = alte Listen
	var mk := true
	for k in KINDS:
		mk = mk and CreatureTable.marker(k, "rudel") == (k in Creatures.PACK_KINDS) and CreatureTable.marker(k, "flucht") == (k in Creatures.FLEE_KINDS) and CreatureTable.marker(k, "sucht") == (k in Creatures.SEEK_KINDS)
	check("Verhaltensmarker rudel/flucht/sucht je Art gleich den alten Listen PACK/FLEE/SEEK_KINDS", mk, "")
	# Ausweich-Regel (T437): Korridor 0,25-0,33 oder benannte Ausnahme mit genau diesem Wert
	var viol := CreatureTable.dodge_violations()
	print("INFO Ausweichen je Art: ", ", ".join(KINDS.map(func(k): return "%s %.2f" % [str(k) if str(k) != "" else "nacht", CreatureTable.dodge(k)])), " | Korridor ", str(CreatureTable.DODGE_CORRIDOR), " | Ausnahmen ", str(CreatureTable.DODGE_EXCEPTIONS.keys().map(func(k): return "%s %.2f" % [str(k), CreatureTable.DODGE_EXCEPTIONS[k][0]])))
	check("Ausweich-Regel: jede Art im Korridor 0,25-0,33 ODER in der Ausnahmeliste (Verstoesse: %d %s), Ausnahmen genau Wolf 0,45, Riese 0,05 und Drache 0" % [viol.size(), str(viol)], viol.is_empty() and CreatureTable.DODGE_EXCEPTIONS.size() == 3 and CreatureTable.dodge(&"dragon") == 0.0 and CreatureTable.dodge(&"wolf") == 0.45 and CreatureTable.dodge(&"giant") == 0.05, "")
	# Gegenprobe der Regel: eine neue Art mit 0,40 ohne Eintrag macht sie rot; mit 0,30 bleibt sie gruen; die Ausnahme mit falschem Wert wird auch gefunden
	CreatureTable.add_row(&"neu_040", {"name": "Neu", "ausweichen": 0.40})
	var v40 := CreatureTable.dodge_violations()
	CreatureTable.remove_row(&"neu_040")
	CreatureTable.add_row(&"neu_030", {"name": "Neu", "ausweichen": 0.30})
	var v30 := CreatureTable.dodge_violations()
	CreatureTable.remove_row(&"neu_030")
	CreatureTable.add_row(&"wolf", {"name": "Wolf falsch", "ausweichen": 0.50})   # Ausnahme mit anderem Wert
	var vwolf := CreatureTable.dodge_violations()
	CreatureTable.remove_row(&"wolf")
	check("Regel-Gegenprobe: neue Art 0,40 ohne Eintrag -> Verstoss %s; 0,30 -> keiner (%d); Wolf mit 0,50 statt 0,45 -> Verstoss %s" % [str(v40), v30.size(), str(vwolf)], v40.size() == 1 and "0.40" in v40[0] and v30.is_empty() and vwolf.size() == 1, "")
	# Riese weicht jetzt aus: Beutel aus 100 Losen -> genau 5 von 100, ueber 200 Pfeile 10
	var gcs := Creatures.new()
	var gcr := {"kind": &"giant", "isle": &"heimat", "rng": RandomNumberGenerator.new()}
	gcr["rng"].seed = 437
	Creatures.test_dodge = -1.0
	var gd := 0
	for i in 200:
		if gcs._dodge_roll(gcr):
			gd += 1
	var wcr := {"kind": &"wolf", "isle": &"heimat", "rng": RandomNumberGenerator.new()}
	wcr["rng"].seed = 437
	var wd := 0
	for i in 200:
		if gcs._dodge_roll(wcr):
			wd += 1
	gcs.free()
	check("Riese weicht aus: %d von 200 Pfeilen (5 %% = 10, vorher 0); Wolf unveraendert %d von 200 (45 %% = 90)" % [gd, wd], gd == 10 and wd == 90, "")
	# Inseltypen
	var iso_ok := true
	var iso_info := []
	for k in KINDS:
		var il: Array = CreatureTable.row(k)["inseln"]
		iso_info.append("%s:%d" % [str(k) if str(k) != "" else "nacht", il.size()])
		iso_ok = iso_ok and il.size() >= 1 and il.all(func(t): return IslandEnemies.ORDER.has(t))
	var cnt_key := {&"": "night", &"runner": "runner", &"wolf": "wolf", &"giant": "giant"}
	var cnt_ok := true
	for k in cnt_key:
		for t in IslandEnemies.ORDER:
			var has_n: bool = float(IslandEnemies.counts(t)[cnt_key[k]]) > 0.0
			cnt_ok = cnt_ok and has_n == (t in CreatureTable.row(k)["inseln"])
	check("Inseltypen: jede Art >= 1 Heimattyp (%s), alle gueltig; Bestand nach IslandEnemies.COUNTS stimmt mit der Tabelle ueberein" % " ".join(iso_info), iso_ok and cnt_ok, "")

func welt() -> void:
	var dummy := &"dummy"
	var boss := &"boss_probe"
	check("Vor der Zeile: Art dummy unbekannt (Tabelle kennt sie nicht)", not CreatureTable.has(dummy), "")
	Creatures.test_variant = 1
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.solo_path = "user://t425_check.json"
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		check("Welt startet", false, "")
		return
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 22.0
	w._hud_layer.visible = false
	w.wildlife.set_process(false)
	w.flowers.visible = false
	var cs: Creatures = w.creatures
	cs.set_process(false)
	cs.night = 1.0
	w.hand.set_process(false)
	var f: HeightField = w.terrain
	var home: Vector3 = cs.list[0]["home"]
	# --- reine Tabellenzeile: nichts ausser add_row
	CreatureTable.add_row(dummy, {"name": "Testart", "leben": 12, "groesse": 1.2, "farbe": Color(0.8, 0.1, 0.8),
		"tempo": {"jagd_nacht": 3.0, "jagd_tag": 3.0, "streifen_tag": 0.7, "streifen_nacht": 1.8}, "sicht": {"tag": 30.0, "nacht": 30.0},
		"angriff": {"art": &"schlag", "schaden": 2, "reichweite": 2.0, "pause": 0.9}, "ausweichen": 0.3, "inseln": [&"heimat"], "verhalten": &"jagend"})
	var base := cs.list.size()
	var spot := Vector3(home.x + 9.0, 0, home.z)
	var di := cs.spawn_kind(dummy, spot)
	var d: Dictionary = cs.list[di]
	check("Testart dummy (nur CreatureTable.add_row) steht in der Welt: Leben %.1f (Tabelle 12), Art %s, Liste %d -> %d" % [float(d["hp"]), str(Creatures.kind_of(d)), base, cs.list.size()], cs.list.size() == base + 1 and float(d["hp"]) == 12.0 and Creatures.kind_of(d) == dummy, "")
	# Kontrolle: eine Nachtkreatur aus dem Bestand mit den alten Zahlen im selben Aufbau
	var ni := cs.spawn_kind(&"", Vector3(home.x - 9.0, 0, home.z + 40.0))
	for c in cs.list:
		c["state"] = &"dead" if c != d and c != cs.list[ni] else c["state"]   # alle anderen stumm (tot), nur dummy und Kontrolle laufen
	var pp := Vector3(spot.x + 8.0, f.height_at(spot.x + 8.0, spot.z), spot.z)
	w.player.place_at(pp.x, pp.z)
	var d0 := Vector2(pp.x - d["pos"].x, pp.z - d["pos"].z).length()
	var strikes := []
	var cd_at_strike := []
	cs.attack_struck.connect(func(i, hit):
		strikes.append([i, hit])
		cd_at_strike.append(float(cs.list[i]["cd"])))
	var q0: int = w.vitals.quarters
	d["state"] = &"chase"
	var t := 0.0
	while t < 12.0 and strikes.is_empty():
		cs.advance(1.0 / 60.0, pp, [])
		w.vitals.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	var d1 := Vector2(pp.x - d["pos"].x, pp.z - d["pos"].z).length()
	check("dummy laeuft und greift an: Abstand %.1f -> %.1f m, Schlag nach %.1f s" % [d0, d1, t], not strikes.is_empty() and strikes[0][0] == di and d1 < d0 - 3.0, "")
	var lost: int = q0 - w.vitals.quarters
	check("... nach Tabellenwerten: Pause nach dem Schlag %.2f s (Tabelle 0,9; Nachtkreatur 1,3), Schaden %d Viertel (Tabelle 2 Herzen = 8; Nachtkreatur 4)" % [cd_at_strike[0] if not cd_at_strike.is_empty() else -1.0, lost], not cd_at_strike.is_empty() and absf(cd_at_strike[0] - 0.9) < 0.02 and lost == 8, "")
	check("... Reichweite aus der Tabelle: Schlag aus %.2f m (Tabelle 2,0 -> hoechstens %.2f m, Nachtkreatur 1,7 -> %.2f m)" % [d1, 2.0 * Creatures.STRIKE_REACH, 1.7 * Creatures.STRIKE_REACH], d1 <= 2.0 * Creatures.STRIKE_REACH + 0.1 and d1 > 1.7 * 0.9 - 0.2, "")
	# Beute und Ausweichen der Zeile (kein Code)
	check("... Ausweichen aus der Zeile: %.2f (Pfeil); Tabelle sagt 0,30" % Creatures.dodge_chance(d), absf(Creatures.dodge_chance(d) - 0.3) < 1e-6, "")
	# --- Boss-Zeile (Datenprobe)
	CreatureTable.add_row(boss, {"name": "Bossprobe", "leben": 750, "groesse": 4.0, "farbe": Color(0.9, 0.3, 0.05), "boss": true,
		"angriff": {"art": &"stampfen", "schaden": 3, "reichweite": 3.0, "pause": 2.0}, "inseln": [&"vulkan"], "verhalten": &"wehrhaft"})
	var bi := cs.spawn_kind(boss, Vector3(home.x, 0, home.z - 14.0))
	var b: Dictionary = cs.list[bi]
	b["state"] = &"rest"
	b["t"] = 99.0
	var bp := Vector3(b["pos"].x, b["pos"].y, b["pos"].z)
	var seen_t := 0.0
	var ok_run := true
	while seen_t < 2.0:
		cs.advance(1.0 / 60.0, Vector3(bp.x + 30.0, bp.y, bp.z), [])
		seen_t += 1.0 / 60.0
	ok_run = ok_run and b["state"] != &"dead" and float(b["hp"]) == 750.0
	check("Boss-Zeile (boss: true, Leben 750) laedt und laeuft 2 s: Leben %.0f, Marker boss=%s, Art ausser Bestand %s" % [float(b["hp"]), str(CreatureTable.marker(boss, "boss")), str(not (boss in Creatures.PACK_KINDS))], ok_run and CreatureTable.marker(boss, "boss"), "")
	# im Bild: Kamera auf die Bosskreatur, Differenz zu "Boss weg"
	w.player.place_at(bp.x + 30.0, bp.z)
	var cam: Camera3D = w.player.camera
	cam.global_position = Vector3(bp.x + 7.0, bp.y + 2.5, bp.z + 7.0)
	cam.look_at(bp + Vector3(0, 2.0, 0))
	cs._sync()
	await frames(4)
	await RenderingServer.frame_post_draw
	var with_b := root.get_viewport().get_texture().get_image()
	var keep_state: StringName = b["state"]
	b["state"] = &"dead"
	b["respawn"] = 999.0
	cs._sync()
	await frames(4)
	await RenderingServer.frame_post_draw
	var no_b := root.get_viewport().get_texture().get_image()
	var sp := cam.unproject_position(bp + Vector3(0, 2.0, 0))
	var win := Rect2i(int(sp.x) - 160, int(sp.y) - 200, 320, 400).intersection(Rect2i(0, 0, no_b.get_width(), no_b.get_height()))
	var n := 0
	for y in range(win.position.y, win.end.y):
		for x in range(win.position.x, win.end.x):
			var a := with_b.get_pixel(x, y)
			var c2 := no_b.get_pixel(x, y)
			if absf(a.r - c2.r) + absf(a.g - c2.g) + absf(a.b - c2.b) > 0.05:
				n += 1
	check("Boss-Zeile im Bild: %d Pixel Unterschied mit/ohne (Fenster %dx%d)" % [n, no_b.get_width(), no_b.get_height()], n > 1500, "")
	b["state"] = keep_state
	# export_for_hub
	var t0 := Time.get_ticks_usec()
	var ex: Array = []
	for i in 5:
		ex = cs.export_for_hub()
	var ms := float(Time.get_ticks_usec() - t0) / 5000.0
	check("export_for_hub: %.1f ms mit %d Kreaturen (<= 400 ms)" % [ms, ex.size()], ms <= 400.0, "")
	CreatureTable.remove_row(dummy)
	CreatureTable.remove_row(boss)
	print("INFO welt fertig nach ", Time.get_ticks_msec() / 1000, " s")
