extends SceneTree

## T504: Gezaehmte Tiere und abgebaute Erzadern im Einzelspieler-Spielstand. Welt klein, Seed 1337: Tier zaehmen, drei Tage Ertrag, eine Ader mit echten
## Hieben leeren, eine zweite anbrechen; save_dict -> JSON -> neue Welt. Danach laeuft die neue Welt weiter, wird erneut gespeichert und noch einmal geladen.
## Grenzfaelle: das Tier steht nicht doppelt (wilder Doppelgaenger), ein alter Spielstand ohne diese Eintraege laedt weiter.

var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func world(save: Dictionary) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	w.pending_save = save
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	await frames(5)
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	return w

func drop(w: Node) -> void:
	root.remove_child(w)
	w.free()
	await frames(3)

## Alle Tiere mit dieser Kennung (muss genau eines sein).
func with_key(w: Node, key: String) -> Array:
	return w.livestock.animals.filter(func(a): return a["key"] == key)

func stock_of(w: Node, a: Dictionary) -> int:
	return int(w.livestock.tame_state(a).get("stock", -1))

func _initialize() -> void:
	ToolGuard.watch(self, 500.0)
	await process_frame
	var w := await world({})
	if w == null:
		return
	var lv = w.livestock
	# ---- Tier: aufstellen, zaehmen, drei Tage
	var a := {}
	for r in range(0, 900, 60):
		for k in 8:
			var q := Vector2.from_angle(k * TAU / 8.0) * r
			lv.refresh(Vector3(q.x, 0, q.y))
			if not lv.animals.is_empty():
				a = lv.animals[0]
				break
		if not a.is_empty():
			break
	check("ein wildes Tier gefunden", not a.is_empty())
	if a.is_empty():
		quit(1)
		return
	var key: String = a["key"]
	var ap: Vector3 = a["pos"]
	w.player.place_at(ap.x + 3.0, ap.z)   # dort wird auch gespeichert: das Suchfenster der wilden Tiere liegt beim Laden wieder ueber ihm
	lv.tame(a)
	w.time_of_day.day += 2
	lv.advance_state(a, w.time_of_day.total_hours(), false)
	var stock := stock_of(w, a)
	check("gezaehmt, Ertrag nach zwei Tagen", a["mode"] == &"tame" and stock > 0, "%s %s, %d Stueck" % [a["k"], key, stock])
	# ---- Erz: echte Hiebe (Hiebzeit laeuft ueber advance)
	var ore = w.ore
	var veins := []
	for c: Dictionary in w.caves.caves:
		for v: Dictionary in c["veins"]:
			veins.append([int(c["id"]), int(v["vein"])])
	check("Hoehle mit mindestens zwei Adern", veins.size() >= 2, "%d Adern" % veins.size())
	w.hand.owned[&"pickaxe"] = true
	w.hand.current = &"pickaxe"
	for hit in [0, 0, 0, 1]:
		ore.mine(veins[hit][0], veins[hit][1])
		ore.advance(HandTool.MINE_S + 0.01)
	var e0: int = ore.left_of(veins[0][0], veins[0][1])
	var e1: int = ore.left_of(veins[1][0], veins[1][1])
	check("Ader 1 leer, Ader 2 noch 2", e0 == 0 and e1 == 2, "%d, %d" % [e0, e1])
	var text := JSON.stringify(w.save_dict())
	var names := {}
	for e: Dictionary in JSON.parse_string(text)["objekte"]:
		names[e["kind"]] = int(names.get(e["kind"], 0)) + 1
	check("Spielstand enthaelt Tier und beide Adern", int(names.get("tame_animal", 0)) == 1 and int(names.get("ore", 0)) == 2, str(names))
	await drop(w)
	# ---- laden
	for run in ["nach dem Laden", "nach Weiterspielen, Speichern und zweitem Laden"]:
		w = await world(JSON.parse_string(text))
		var same := with_key(w, key)
		check("%s: das Tier steht genau einmal da und ist zahm" % run, same.size() == 1 and same[0]["mode"] == &"tame", "%d mal, %s" % [same.size(), str(same.map(func(x): return x["mode"]))])
		if same.size() == 1:
			check("%s: derselbe Ertrag, Tier an seinem Platz" % run, stock_of(w, same[0]) == stock and Vector2(same[0]["pos"].x - ap.x, same[0]["pos"].z - ap.z).length() < 12.0, "%d Stueck" % stock_of(w, same[0]))
		check("%s: Adern 0 und 2 uebrig" % run, w.ore.left_of(veins[0][0], veins[0][1]) == 0 and w.ore.left_of(veins[1][0], veins[1][1]) == 2, "%d, %d" % [w.ore.left_of(veins[0][0], veins[0][1]), w.ore.left_of(veins[1][0], veins[1][1])])
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 2000:
			await process_frame
		check("%s: nach 2 s Spiel weiter genau einmal und zahm" % run, with_key(w, key).size() == 1 and with_key(w, key)[0]["mode"] == &"tame")
		if same.size() == 1 and same[0]["mode"] == &"tame":
			var item: StringName = LivestockTable.row(same[0]["k"])["ertrag"]["item"]
			var had: int = w.inventory.count(item)
			text = JSON.stringify(w.save_dict())
			w.livestock.collect(same[0])
			check("%s: der Ertrag laesst sich einsammeln" % run, w.inventory.count(item) == had + stock, "+%d %s" % [w.inventory.count(item) - had, item])
		await drop(w)
	# ---- alter Spielstand ohne diese Eintraege
	var old: Dictionary = JSON.parse_string(text)
	old["objekte"] = (old["objekte"] as Array).filter(func(e): return e["kind"] != "tame_animal" and e["kind"] != "ore")
	w = await world(old)
	check("alter Spielstand laedt: Tier wild, Ader voll", with_key(w, key).size() == 1 and with_key(w, key)[0]["mode"] == &"wild" and w.ore.left_of(veins[0][0], veins[0][1]) == Caves.HARVESTS, "%d Tier(e), Ader %d" % [with_key(w, key).size(), w.ore.left_of(veins[0][0], veins[0][1])])
	print("SOLO-SAVE %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
