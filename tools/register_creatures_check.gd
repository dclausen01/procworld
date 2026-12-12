extends SceneTree

## T433: Kreaturen im Weltobjekt-Register. Teile (Argument): daten (Zaehlung, Speichern/Laden 3x, Tod bleibt, Hub-Zaehlung) zeit (Bildzeit)
var fails := 0
const SAVE := "user://t433_check.json"
const COUNT_2965 := 48   ## Kreaturen der Welt klein/1337 am Stand 2965 (gemessen vor der Umstellung: Creatures.list.size())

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

## Die ganze Kreaturenliste als Text: Kennung, Art, Heimat, Leben, Zustand (aus dem Register gelesen)
func list_text(w: Node) -> String:
	var rows := []
	var reg: WorldObjects = w.objects
	for o in reg.query(w.segments.cur_key(), &"creature"):
		var cr: Dictionary = o["state"]
		var h: Vector3 = o["pos"]
		rows.append("%s|%s|%.1f,%.1f|%.2f|%s" % [o["id"], Creatures.kind_of(cr), h.x, h.z, float(cr["hp"]), "tot" if cr["state"] == &"dead" else "lebt"])   # Zustand rest/stun ist fluechtig (Kampfhaltung), nur tot/lebt zaehlt
	rows.sort()
	return "\n".join(rows)

func kinds_of(list: Array) -> Dictionary:
	var d := {}
	for cr in list:
		var k := str(Creatures.kind_of(cr))
		d[k] = int(d.get(k, 0)) + 1
	return d

func daten() -> void:
	var w := await open_world()
	if w == null:
		return
	var reg: WorldObjects = w.objects
	var cs: Creatures = w.creatures
	var seg: String = w.segments.cur_key()
	var by_list := kinds_of(cs.list)
	var by_reg := {}
	for o in reg.query(seg, &"creature"):
		var k := str(Creatures.kind_of(o["state"]))
		by_reg[k] = int(by_reg.get(k, 0)) + 1
	check("Zaehlung je Segment: Register %d = Liste %d = Stand 2965 (%d), je Art gleich %s" % [reg.count(&"creature", seg), cs.list.size(), COUNT_2965, str(by_reg)], reg.count(&"creature", seg) == COUNT_2965 and cs.list.size() == COUNT_2965 and by_reg == by_list, "")
	var same := 0
	for cr in cs.list:
		var found := false
		for o in reg.at(cr["home"], 0.5, &"creature"):
			if o["state"] == cr:   # derselbe Dictionary (kein zweiter Datensatz)
				found = true
		if found:
			same += 1
	check("Ein Datensatz je Kreatur: Register-State ist derselbe Dictionary wie in der Liste (%d von %d)" % [same, cs.list.size()], same == cs.list.size(), "")
	check("0 Verstoesse, Hub-Export zaehlt gleich (%d)" % cs.export_for_hub().size(), reg.integrity() == 0 and reg.violations == 0 and cs.export_for_hub().size() == cs.list.size(), "")
	check("Vor jedem Treffer: nichts zu speichern (Kreaturen aus dem Seed)", reg.to_save_kind(&"creature").is_empty() and (w.save_dict()["objekte"] as Array).filter(func(e): return e["kind"] == "creature").is_empty(), "")
	var text0 := list_text(w)
	# zwei Kreaturen toeten (echter Trefferweg Creatures.hit), eine verletzen
	var idx := [0, 1, 2]
	check("Kreatur 0 stirbt", cs.hit(idx[0], 999.0, Vector3(INF, 0, INF), false, false), "")
	check("Kreatur 1 stirbt", cs.hit(idx[1], 999.0, Vector3(INF, 0, INF), false, false), "")
	var hp2_before := float(cs.list[2]["hp"])
	cs.hit(idx[2], 0.5, Vector3(INF, 0, INF), false, false)
	var hp2 := float(cs.list[2]["hp"])
	check("Kreatur 2 verletzt (%.2f -> %.2f)" % [hp2_before, hp2], hp2 < hp2_before and cs.list[2]["state"] != &"dead", "")
	var text1 := list_text(w)
	check("Gegenprobe: Listentext aendert sich durch Tod und Treffer (die Pruefung kann rot werden)", text0 != text1, "")
	var saved := reg.to_save_kind(&"creature")
	check("to_save: genau 3 Kreaturen (2 tot, 1 verletzt), nicht alle %d" % cs.list.size(), saved.size() == 3, "%d" % saved.size())
	var ids_dead := []
	for i in 2:
		var cr: Dictionary = cs.list[i]
		for o in reg.at(cr["home"], 0.5, &"creature"):
			if o["state"] == cr:
				ids_dead.append(str(o["id"]))
	w.save_game(false)
	await close_world(w)
	# 3x laden, jedes Mal speichern: Text bitgleich
	var ok3 := true
	var dead_ok := true
	var hub_ok := true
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
		var t := list_text(w2)
		ok3 = ok3 and t == text1
		if t != text1:
			var a := text1.split("\n")
			var b := t.split("\n")
			for k in mini(a.size(), b.size()):
				if a[k] != b[k]:
					print("DIFF ", a[k], "  <>  ", b[k])
		for id in ids_dead:
			var o: Dictionary = w2.objects.get_obj(StringName(id))
			dead_ok = dead_ok and not o.is_empty() and o["state"]["state"] == &"dead" and float(o["state"]["hp"]) <= 0.0 and float(o["state"]["respawn"]) > Creatures.RESPAWN_S - 5.0 and float(o["state"]["respawn"]) <= Creatures.RESPAWN_S
		var alive := 0
		for cr in w2.creatures.list:
			if cr["state"] != &"dead":
				alive += 1
		hub_ok = hub_ok and alive == COUNT_2965 - 2 and w2.creatures.export_for_hub().size() == COUNT_2965
		info.append("%d Zeichen, lebend %d" % [t.length(), alive])
		w2.save_game(false)
		await close_world(w2)
	check("Speichern/Laden 3x: Kreaturenliste bitgleich (Text, %s)" % ", ".join(info), ok3, "")
	check("Tod wirkt nach dem Laden weiter: beide bleiben tot, Wiederkehr-Rest in %.0f..%.0f s (3 Ladevorgaenge)" % [Creatures.RESPAWN_S - 5.0, Creatures.RESPAWN_S] + "", dead_ok, "")
	check("Hub-Zaehlung stimmt: Export %d Kreaturen, lebend %d" % [COUNT_2965, COUNT_2965 - 2], hub_ok, "")
	# Grenzfall: verletzte Kreatur behaelt ihr Leben (nicht auf voll zurueck), nach 3 Laeufen
	var data2 := Savegame.read(SAVE)
	var w4 := await open_world(data2["data"])
	if w4 == null:
		return
	await frames(10)
	check("Grenzfall verletzt: Leben nach 3x Laden %.2f (vorher %.2f), nicht voll (%.2f)" % [float(w4.creatures.list[2]["hp"]), hp2, hp2_before], absf(float(w4.creatures.list[2]["hp"]) - hp2) < 0.02 and float(w4.creatures.list[2]["hp"]) < hp2_before, "")
	await close_world(w4)

func zeit() -> void:
	var w := await open_world()
	if w == null:
		return
	await frames(40)
	var cs: Creatures = w.creatures
	var reg: WorldObjects = w.objects
	var t0 := Time.get_ticks_usec()
	for i in 50:
		cs.register_all()
	print("METRIC register_all %.2f ms (%d Kreaturen)" % [(Time.get_ticks_usec() - t0) / 50000.0, cs.list.size()])
	var diffs := []
	var offs := []
	var prev := 0.0
	for cyc in 26:
		cs.objects = null
		var a := Time.get_ticks_usec()
		await frames(6)
		var off_t := (Time.get_ticks_usec() - a) / 6000.0
		cs.objects = reg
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
	check("Bildzeit Kreaturen mit Register <= +2 %% (Median %.0f ms ohne, Paardifferenz %+.1f ms, %+.2f %%)" % [offs[offs.size() / 2], diffs[diffs.size() / 2], pct], pct <= 2.0, "")
	await frames(2)
