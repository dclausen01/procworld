extends SceneTree

## T555: Torf-Erde. Kopflos, Welt "klein", Seed 1337. Zwei Felder nebeneinander, eines geduengt; Taste E, Reife ueber die Spieluhr (beide zugleich),
## Ertrag mit gleichem Zufall, Spielstand, Winter, Abbau. Gegenprobe alter Stand: E duengt nicht, 48 h, 3 bis 5 Korn.

var fails := 0
var w: Node
var p: Node
var farm: Node
var b: Builder

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func n(m: StringName) -> int:
	return w.inventory.count(m)

## Vor das Feld stellen, hinsehen, E druecken. Rueckgabe: [Hinweis vorher, Meldung].
func press(uid: int) -> Array:
	var q: Vector3 = b.piece_by_uid(uid)["pos"]
	p.position = Vector3(q.x, w.terrain.height_at(q.x, q.z + 1.7) + 0.1, q.z + 1.7)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.camera.rotation.x = -0.5
	await frames(8)
	var h: String = farm.hint(b.piece_by_uid(uid))
	farm.message = ""
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_E
		ev.physical_keycode = KEY_E
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(3)
	return [h, farm.message]

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	farm = w.farm
	b = w.builder
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.time_of_day.hours_per_second = 0.0
	w.weather.force_season(0.5)
	await frames(5)
	var list := []
	for i in 12:
		list.append("probe:%d" % i)
	w.knowledge.restore(list)
	w.inventory.items = {&"fiber": 6}
	var uids: Array[int] = []
	var sp: Vector2 = w.terrain.find_spawn()
	for r in range(4, 200, 5):
		for k in 16:
			var q := sp + Vector2.from_angle(TAU * k / 16.0) * float(r)
			if uids.size() < 2 and w.terrain.height_at(q.x, q.y) > w.terrain.water_level + 1.0:
				if uids.is_empty() or Vector2(b.pieces[0]["pos"].x, b.pieces[0]["pos"].z).distance_to(q) > 7.0:
					var u: int = b.place(&"field", Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y), 0)
					if u > 0:
						uids.append(u)
	check("zwei Felder stehen", uids.size() == 2, b.message)
	if uids.size() < 2:
		return done()
	var a: Dictionary = b.piece_by_uid(uids[0])
	var o: Dictionary = b.piece_by_uid(uids[1])

	# ---- Duengen
	w.inventory.items = {&"peat": 2}
	var r1 := await press(uids[0])
	check("E duengt: 1 Torf weg, Meldung, noch nicht gesaet", n(&"peat") == 1 and r1[1].begins_with("Feld geduengt") and float(a.get("grow", -1.0)) < 0.0, "%s, Torf %d" % [r1, n(&"peat")])
	var r2 := await press(uids[0])
	check("zweites Duengen abgelehnt, Torf bleibt", n(&"peat") == 1 and r2[1].begins_with("Feld ist schon geduengt"), "%s, Torf %d" % [r2, n(&"peat")])
	w.inventory.items = {&"peat": 1, &"seed": 2}
	var r3 := await press(uids[0])
	check("naechstes E saet, der zweite Torf bleibt", n(&"seed") == 1 and n(&"peat") == 1 and float(a.get("grow", -1.0)) >= 0.0, str(r3))
	w.inventory.items[&"peat"] = 0
	var r4 := await press(uids[1])
	check("ohne Torf saet E sofort wie bisher", n(&"seed") == 0 and float(o.get("grow", -1.0)) >= 0.0 and not o.get("fert", false), str(r4))
	w.inventory.items[&"peat"] = 1
	var r5 := await press(uids[0])
	check("waehrend des Wachsens kein Duengen, Anzeige 'geduengt'", n(&"peat") == 1 and r5[0].begins_with("Korn waechst geduengt (") and r5[1].contains("noch nicht reif"), str(r5))

	# ---- Spielstand
	var d: Dictionary = JSON.parse_string(JSON.stringify(w.save_dict()))
	var ferts := Savegame.pieces_of(d["builder"]["pieces"]).filter(func(x): return x["id"] == &"field").map(func(x): return x.get("fert", false))
	check("Spielstand: genau das geduengte Feld bleibt geduengt", ferts == [true, false], str(ferts))

	# ---- Winter: kein Wachstum, auch geduengt
	a["grow"] = 0.0
	o["grow"] = 0.0
	var day0: int = w.time_of_day.day
	while Seasons.index(Seasons.season_day(w.time_of_day.total_hours())) != 3:
		w.time_of_day.day += 1
	farm._last_h = w.time_of_day.total_hours()
	farm.advance(0.0, 10.0)
	check("Winter: auch geduengt kein Wachstum", float(a["grow"]) == 0.0 and float(o["grow"]) == 0.0, "%s / %s" % [a["grow"], o["grow"]])
	w.time_of_day.day = day0
	await create_timer(0.6).timeout
	a["grow"] = 0.0
	o["grow"] = 0.0

	# ---- Reife ueber die Spieluhr, beide zugleich
	var tod: TimeOfDay = w.time_of_day
	var h0 := tod.total_hours()
	var ripe := {}
	tod.hours_per_second = 2.0
	var t0 := Time.get_ticks_msec()
	while ripe.size() < 2 and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		for f: Dictionary in [a, o]:
			if float(f["grow"]) >= 48.0 and not ripe.has(f["uid"]):
				ripe[f["uid"]] = tod.total_hours() - h0
	tod.hours_per_second = 0.0
	var ha: float = ripe.get(a["uid"], INF)
	var ho: float = ripe.get(o["uid"], INF)
	check("geduengt nach 37 Spielstunden reif (+-1)", absf(ha - 37.0) <= 1.0, "%.1f h" % ha)
	check("ungeduengt nach 48 Spielstunden reif (+-1)", absf(ho - 48.0) <= 1.0, "%.1f h" % ho)

	# ---- Ernte
	w.inventory.items = {}
	var r6 := await press(uids[0])
	check("Ernte per E: 4 bis 6 Korn, danach ungeduengt und leer", n(&"grain") >= 4 and n(&"grain") <= 6 and not a.get("fert", false) and float(a["grow"]) < 0.0, "%s, Korn %d" % [r6, n(&"grain")])
	var got := {true: {}, false: {}}
	var plus := 0
	for s in 40:
		var y := {}
		for fert: bool in [true, false]:
			a["grow"] = 48.0
			if fert:
				a["fert"] = true
			w.inventory.items = {}
			seed(1000 + s)
			farm.use(uids[0])
			y[fert] = n(&"grain")
			got[fert][y[fert]] = true
		plus += int(y[true] == y[false] + 1)
	var ka: Array = got[true].keys()
	var ko: Array = got[false].keys()
	ka.sort()
	ko.sort()
	check("Ertrag 4 bis 6 statt 3 bis 5, bei gleichem Zufall immer genau +1", ka == [4, 5, 6] and ko == [3, 4, 5] and plus == 40, "%s gegen %s, +1 in %d von 40" % [ka, ko, plus])

	# ---- Abbau eines geduengten, unbesaeten Felds
	w.inventory.items = {&"peat": 1}
	await press(uids[0])
	var mid := n(&"peat")
	b.remove(uids[0])
	check("Abbau vor der Aussaat gibt den Torf zurueck", mid == 0 and n(&"peat") == 1, "Torf %d -> %d" % [mid, n(&"peat")])
	done()

func done() -> void:
	print("TORF-ERDE %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)
