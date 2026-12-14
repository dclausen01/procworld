extends SceneTree

## T419: Tierzucht - Huhn, Ziege, Schaf (Teil 1: Client solo). Welt "klein", Seed 1337, mit Fenster, echte Taste E.
## Zaehmen (Korn, folgt >= 8 m, im Gehege bleibt es 5 Minuten, 0 Ausbrueche), Ertrag (3 Tage = 3 Stueck, Maximum 3), Futter (ohne Futter nach 4 Tagen 0 Ertrag, sichtbar duenner),
## Jahreszeit (Wolle im Winter weniger), kein Schlachten (alle Tiere nach 6 Tagen noch da, kein Fleisch/Fell). Zugriffe untypisiert: im alten Stand laeuft die Pruefung rot bis zum Ende.
## Hinweis (Hermes): Bildzeit ist nur Hinweis.

var fails := 0
var w: Node
var b: Node
var p: Node
var lv: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff_px(a: Image, c: Image, roi := Rect2i(0, 0, 100000, 100000)) -> int:
	var n := 0
	var r := roi.intersection(Rect2i(0, 0, a.get_width(), a.get_height()))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

## Zahl der fast weissen Pixel im Messfeld (das Fell des Schafs): unabhaengig von Gras- und Baumbewegung im Hintergrund.
static func white_px(a: Image, roi: Rect2i) -> int:
	var n := 0
	var r := roi.intersection(Rect2i(0, 0, a.get_width(), a.get_height()))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := a.get_pixel(x, y)
			var mx := maxf(c.r, maxf(c.g, c.b))
			var mn := minf(c.r, minf(c.g, c.b))
			if mn > 0.70 and mx - mn < 0.14:
				n += 1
	return n

func inv(m: StringName) -> int:
	return w.inventory.count(m)

func tp(x: float, z: float) -> void:
	p.position = Vector3(x, w.terrain.height_at(x, z) + 0.15, z)
	p.velocity = Vector3.ZERO
	p.reset_fall()

func face(target: Vector3, from_dist := 0.0) -> void:
	var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
	var d: Vector3 = (target - eye).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

## n Sekunden Tierzeit in 0,1-s-Schritten ueber dieselbe Funktion, die die Engine jedes Bild ruft (Livestock._process).
func run(sec: float) -> void:
	var s := 0.0
	while s < sec - 0.0001:
		lv._process(0.1)
		s += 0.1

func wild(k: StringName, near: Vector3) -> Dictionary:
	for i in range(lv.animals.size() - 1, -1, -1):
		if lv.animals[i]["mode"] == &"wild":
			lv._free(i)
	lv.refresh(near)
	var best := {}
	var bd := 1e9
	for a in lv.animals:
		if a["k"] == k and a["mode"] == &"wild":
			var d := Vector2(a["pos"].x - near.x, a["pos"].z - near.z).length()
			if d < bd:
				bd = d
				best = a
	return best

## Gehege 6 x 6 m um (cx, cz) aus 12 Zaeunen im 2-m-Takt; `gate`: der mittlere Zaun der Suedseite (+z) fehlt (Tor). Gibt {uids, gate_pos}.
func build_pen(cx: float, cz: float, gate: bool) -> Dictionary:
	var uids := []
	var sides := []
	for dx in [-2.0, 0.0, 2.0]:
		sides.append([cx + dx, cz - 3.0, 0])
		if not (gate and dx == 0.0):
			sides.append([cx + dx, cz + 3.0, 0])
	for dz in [-2.0, 0.0, 2.0]:
		sides.append([cx + 3.0, cz + dz, 1])
		sides.append([cx - 3.0, cz + dz, 1])
	w.inventory.items[&"wood"] = 200
	for s in sides:
		var u: int = b.place(&"fence", Vector3(s[0], w.terrain.height_at(s[0], s[1]), s[1]), s[2])
		if u <= 0:
			print("INFO Zaun abgelehnt bei (%.1f, %.1f) rot %d: %s" % [s[0], s[1], s[2], b.message])
		uids.append(u)
	return {"uids": uids, "cx": cx, "cz": cz}

func gate_fence(cx: float, cz: float) -> int:
	return b.place(&"fence", Vector3(cx, w.terrain.height_at(cx, cz + 3.0), cz + 3.0), 0)

## Ebenen Bauplatz suchen: 32 x 18 m (vier Gehege + Werkbank), Hoehenunterschied <= 0,6 m, mindestens 5 m ueber dem Wasser.
func flat_site() -> Vector2:
	var c0 := Vector2(p.position.x, p.position.z)
	for r in range(10, 700, 6):
		for k in 24:
			var c := c0 + Vector2.from_angle(TAU * k / 24.0) * float(r)
			var ok := true
			var lo := 1e9
			var hi := -1e9
			for dx in range(-16, 17, 4):
				for dz in range(-6, 13, 4):
					var hh: float = w.terrain.height_at(c.x + dx, c.y + dz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
					if w.terrain.above_water_at(c.x + dx, c.y + dz) < 2.0:
						ok = false
			if ok and hi - lo <= 2.5:
				return c
	return Vector2.INF

func region_closed(cx: float, cz: float) -> bool:
	return bool(Pens.region(b, cx, cz)["closed"])

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	b = w.builder
	p = w.player
	lv = w.get("livestock")
	w.time_of_day.hours_per_second = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.weather.force(&"clear", 1.0)
	var T = load("res://data/livestock.gd") if ResourceLoader.exists("res://data/livestock.gd") else null
	check("Tierzucht vorhanden (Gegenprobe: der alte Stand hat keine)", T != null and lv != null and Recipes.find(&"fence").size() > 0)
	if T == null or lv == null:
		print("INFO fails ", fails)
		quit(1)
		return
	# ---------------------------------------------------------------- Tabelle
	var kinds: Array = T.kinds()
	var items_ok := true
	var no_meat := true
	var isles_ok := true
	for k in kinds:
		var row: Dictionary = T.row(k)
		items_ok = items_ok and [&"egg", &"milk", &"wool"].has(row["ertrag"]["item"]) and float(row["ertrag"]["je_tag"]) == 1.0 and int(row["ertrag"]["max"]) == 3
		no_meat = no_meat and not row.has("beute") and not row.has("fleisch") and not row.has("fell")
		isles_ok = isles_ok and (row["inseln"] as Array).size() >= 1
	check("Tabelle: Huhn, Ziege, Schaf; Ertrag Ei/Milch/Wolle je 1 pro Spieltag, Maximum 3; Heimat >= 1 Inseltyp; keine Beute (kein Fleisch, kein Fell)", kinds.size() == 3 and items_ok and no_meat and isles_ok, str(kinds))
	check("Futter: 1 Korn je 2 Spieltage, kein Ertrag nach 4 Spieltagen ohne Futter, Trog fasst 8", T.FUTTER_TAGE == 2.0 and T.HUNGER_TAGE == 4.0 and T.TROUGH_CAP == 8 and T.FOLLOW_M == 12.0, "%s %s %s %s" % [str(T.FUTTER_TAGE), str(T.HUNGER_TAGE), str(T.TROUGH_CAP), str(T.FOLLOW_M)])
	var rf: Dictionary = Recipes.find(&"fence")
	var rt: Dictionary = Recipes.find(&"trough")
	check("Rezepte: Zaun 1 Holz, Trog 2 Holz (Werkbank)", rf.get("cost", {}) == {&"wood": 1} and rt.get("cost", {}) == {&"wood": 2} and rt["unlock"]["art"] == &"werkbank", "%s %s" % [str(rf.get("cost")), str(rt.get("cost"))])
	# ---------------------------------------------------------------- Bauplatz
	var site := flat_site()
	check("ebener Bauplatz fuer vier Gehege gefunden", site != Vector2.INF, str(site))
	if site == Vector2.INF:
		quit(1)
		return
	w.inventory.items = {&"wood": 400, &"stone": 40, &"fiber": 20}
	tp(site.x, site.y + 9.0)
	await frames(3)
	var bench: int = b.place(&"workbench", Vector3(site.x, w.terrain.height_at(site.x, site.y + 9.0), site.y + 9.0), 0)
	check("Werkbank am Bauplatz", bench > 0, b.message)
	tp(site.x + 1.5, site.y + 9.0)
	await frames(3)
	# Vier Gehege (6 x 6 m, Tor im Sueden) mit 8 m Mittenabstand: A Huhn, B Ziege, C Schaf (mit Futter), D Schaf (Trog leer)
	var pens := {}
	var gates := {}
	var troughs := {}
	var xs := {"A": -12.0, "B": -4.0, "C": 4.0, "D": 12.0}
	var kind_of := {"A": &"hen", "B": &"goat", "C": &"sheep", "D": &"sheep"}
	var isle_of := {&"hen": &"heimat", &"goat": &"fels", &"sheep": &"moor"}
	for nm in xs:
		pens[nm] = build_pen(site.x + float(xs[nm]), site.y, true)
		var bu: int = b.place(&"workbench", Vector3(site.x + float(xs[nm]), w.terrain.height_at(site.x + float(xs[nm]), site.y - 5.5), site.y - 5.5), 0)   # Werkbank 5,5 m nordlich der Mitte: das Tor laesst sich vom Gehege aus setzen
		if bu <= 0:
			print("INFO Werkbank abgelehnt: ", b.message)
		var tu: int = b.place(&"trough", Vector3(site.x + float(xs[nm]) + 1.5, w.terrain.height_at(site.x + float(xs[nm]) + 1.5, site.y - 1.5), site.y - 1.5), 0)
		troughs[nm] = tu
	var fence_n := 0
	for nm in pens:
		for u in pens[nm]["uids"]:
			if int(u) > 0:
				fence_n += 1
	check("Zaeune gesetzt: 4 Gehege x 11 Zaeune (Tor offen: 11 je Gehege), 4 Troege, Kosten abgezogen", fence_n == 44 and troughs.values().all(func(u): return int(u) > 0), "%d Zaeune, Troege %s" % [fence_n, str(troughs.values())])
	var A: Dictionary = pens["A"]
	var acx: float = site.x + float(xs["A"])
	var open_a := region_closed(acx, site.y)
	gates["A"] = gate_fence(acx, site.y)
	var closed_a := region_closed(acx, site.y)
	var outside := region_closed(acx, site.y + 9.0)
	b.remove(gates["A"])
	var open_again := region_closed(acx, site.y)
	var reg_a := Pens.region(b, acx, site.y)
	check("Gehege-Erkennung: mit Tor offen (kein Gehege), Tor zu = geschlossen (36 m2), Tor wieder auf = offen; draussen nie geschlossen", (not open_a) and closed_a and (not outside) and (not open_again), "offen %s, zu %s, draussen %s, wieder offen %s" % [str(open_a), str(closed_a), str(outside), str(open_again)])
	gates["A"] = gate_fence(acx, site.y)
	var area_a: float = Pens.region(b, acx, site.y)["area"]
	check("Gehegeflaeche stimmt: 6 x 6 m abzueglich Zaunstreifen = 25-36 m2", area_a >= 25.0 and area_a <= 36.0, "%.1f m2" % area_a)
	b.remove(gates["A"])
	gates["A"] = 0
	for nm in ["B", "C", "D"]:
		gates[nm] = 0
	# Zeit: acht Tage ohne Winter am Stueck
	var d0 := 0
	for d in 400:
		var okd := true
		for kk in 9:   # ein Jahr hat 12 Tage, der Winter 3: hoechstens 9 Sommertage am Stueck
			okd = okd and Seasons.index(Seasons.season_day(float((d + kk) * 24) + 9.0)) != 3
		if okd:
			d0 = d
			break
	w.time_of_day.day = d0
	w.time_of_day.hour = 9.0
	lv._rng.seed = 7
	var tamed := {}
	for nm in ["A", "B", "C", "D"]:
		var k: StringName = kind_of[nm]
		var cx: float = site.x + float(xs[nm])
		var cz: float = site.y
		lv.isle = isle_of[k]
		var a: Dictionary = wild(k, Vector3(cx, 0, cz))
		check("Gehege %s: wildes %s steht aus dem Seed (heimisch auf %s)" % [nm, T.row(k)["name"], str(isle_of[k])], not a.is_empty() and lv.isle == isle_of[k], "%d Tiere im Fenster" % lv.animals.size())
		if a.is_empty():
			continue
		# Aufbau von Hand: das Tier steht 2,5 m vor dem Spieler (Richtung Tor, Norden), 21 m suedlich der Gehegemitte, Heimat dort
		var start := Vector2(cx, cz + 21.0)
		tp(start.x, start.y)
		a["pos"] = Vector3(start.x, w.terrain.height_at(start.x, start.y - 2.5), start.y - 2.5)
		a["home"] = Vector2(start.x, start.y - 2.5)
		a["tgt"] = a["home"]
		a["go"] = false
		a["t"] = 100.0
		lv._place(a)
		await frames(3)
		face((a["pos"] as Vector3) + Vector3(0, 0.3, 0))
		if nm == "A":
			# ohne Korn: E lockt nicht, das Tier bleibt in seinem Revier, auch wenn man 14 m geht
			w.inventory.items[&"grain"] = 0
			a["t"] = 0.1   # das Tier darf frei umherlaufen: so zeigt die Zeile, dass es dem Spieler nicht folgt
			await tap(KEY_E)
			var p0: Vector3 = a["pos"]
			for i in 70:
				tp(start.x, start.y - 0.2 * float(i + 1))
				run(0.1)
			var moved0 := Vector2(a["pos"].x - p0.x, a["pos"].z - p0.z).length()
			check("Zaehmen ohne Korn: E lockt nicht, das Tier folgt nicht (Tier laeuft frei im Revier, geht bei 14 m Spielerweg <= 7 m, weit weniger als mit Korn)", a["mode"] == &"wild" and moved0 <= 7.0, "Modus %s, Tier ging %.1f m" % [str(a["mode"]), moved0])
			tp(start.x, start.y)
			a["pos"] = Vector3(start.x, w.terrain.height_at(start.x, start.y - 2.5), start.y - 2.5)
			a["home"] = Vector2(start.x, start.y - 2.5)
			a["go"] = false
			a["t"] = 100.0
			lv._place(a)
			await frames(3)
			face((a["pos"] as Vector3) + Vector3(0, 0.3, 0))
		w.inventory.items[&"grain"] = 10
		await tap(KEY_E)
		check("Gehege %s: E mit Korn: das Tier folgt (Korn -1)" % nm, a["mode"] == &"follow" and inv(&"grain") == 9, "Modus %s, Korn %d" % [str(a["mode"]), inv(&"grain")])
		var p1: Vector3 = a["pos"]
		for i in 70:   # 14 m nach Norden, auf das Tor zu
			tp(start.x, start.y - 0.2 * float(i + 1))
			run(0.1)
		var follow_d := Vector2(a["pos"].x - p1.x, a["pos"].z - p1.z).length()
		if nm == "A":
			check("Zaehmen mit Korn: das Tier folgt >= 8 m (Spieler 14 m gegangen, Grenze 12 m Abstand)", a["mode"] == &"follow" and follow_d >= 8.0, "folgte %.1f m, Modus %s" % [follow_d, str(a["mode"])])
		# durchs Tor (cz + 3) ins Gehege (Mitte), Tor noch offen: kein Gehege, nicht gezaehmt
		for i in 20:
			tp(start.x, start.y - 14.0 - 0.2 * float(i + 1))
			run(0.1)
		tp(cx, cz)
		run(5.0)
		var in_pen_open: bool = a["mode"] != &"tame" and (a["pos"].z > cz - 3.0 and a["pos"].z < cz + 3.0 and absf(a["pos"].x - cx) < 3.0)
		var before_close := str(a["mode"])
		check("Gehege %s: im Gehege mit offenem Tor bleibt das Tier ungezaehmt (kein geschlossener Bereich)" % nm, a["mode"] == &"follow" and in_pen_open, "Modus %s bei (%.1f, %.1f), Gehege z %.1f..%.1f" % [before_close, a["pos"].x, a["pos"].z, cz - 3.0, cz + 3.0])
		gates[nm] = gate_fence(cx, cz)
		run(4.0)
		check("Gehege %s: Tor zu -> %s gilt als gezaehmt (Register: tame_animal %d)" % [nm, T.row(k)["name"], w.objects.count(&"tame_animal")], a["mode"] == &"tame" and a["oid"] != &"" and w.objects.count(&"tame_animal") == tamed.size() + 1, "Modus %s, Register %d" % [str(a["mode"]), w.objects.count(&"tame_animal")])
		tamed[nm] = a
	if tamed.size() < 4:
		print("INFO fails ", fails)
		quit(1)
		return
	# D einfrieren (fuer den Bildvergleich), Aufnahme sattes Tier
	var D: Dictionary = tamed["D"]
	D["go"] = false
	D["t"] = 1.0e9   # D steht still (Bildvergleich)
	await frames(2)
	# ---------------------------------------------------------------- 5 Minuten im Gehege (A)
	var Aa: Dictionary = tamed["A"]
	var outs := 0
	var maxd := 0.0
	var reg_cells: Dictionary = Pens.region(b, Aa["pos"].x, Aa["pos"].z)["cells"]
	var esc0: int = lv.escapes
	for i in 300:
		run(1.0)
		if not reg_cells.has(Pens.cell_of(Aa["pos"].x, Aa["pos"].z)):
			outs += 1
		maxd = maxf(maxd, Vector2(Aa["pos"].x - acx, Aa["pos"].z - site.y).length())
	check("Gehege: nach 5 Minuten (300 s Tierzeit) ist das Huhn noch drin, 0 Ausbrueche (Proben ausserhalb, Schritte ueber Zaun)", outs == 0 and lv.escapes - esc0 == 0, "ausserhalb %d von 300, Zaunschritte %d, weitester Abstand zur Mitte %.1f m" % [outs, lv.escapes - esc0, maxd])
	# Zaunprobe: das Ziel liegt 8 m hinter dem Ostzaun - das Huhn drueckt 60 s dagegen und darf nicht hindurch (ohne Zaunpruefung kaeme es in 10 s hinaus)
	var outs2 := 0
	var press_min := 1e9
	for i in 60:
		Aa["go"] = true
		Aa["t"] = 10.0
		Aa["tgt"] = Vector2(acx + 8.0, Aa["pos"].z)
		run(1.0)
		if not reg_cells.has(Pens.cell_of(Aa["pos"].x, Aa["pos"].z)):
			outs2 += 1
		press_min = minf(press_min, acx + 8.0 - float(Aa["pos"].x))
	check("Zaunprobe: Ziel 8 m hinter dem Ostzaun, 60 s Druck: das Huhn bleibt drin (0 Proben ausserhalb), steht aber am Zaun (Abstand zum Ziel < 6 m)", outs2 == 0 and press_min < 6.0, "ausserhalb %d von 60, naechster Abstand zum Ziel %.1f m" % [outs2, press_min])
	Aa["go"] = false
	Aa["t"] = 1.0
	# ---------------------------------------------------------------- Ertrag, Futter
	for nm in ["A", "B", "C"]:
		w.inventory.items[&"grain"] = 20
		lv.fill_trough(troughs[nm])
	var korn0 := {}
	for nm in ["A", "B", "C", "D"]:
		korn0[nm] = int(b.piece_by_uid(troughs[nm]).get("korn", 0))
	check("Troege gefuellt: A, B, C je 8 Korn, D leer", korn0["A"] == 8 and korn0["B"] == 8 and korn0["C"] == 8 and korn0["D"] == 0, str(korn0))
	var base_day: int = w.time_of_day.day
	var stock := {"A": [], "B": [], "C": [], "D": []}
	for day in range(1, 6):   # 5 Tage ohne einzusammeln: Maximum 3
		w.time_of_day.day = base_day + day
		lv._process(0.1)
		for nm in stock:
			stock[nm].append(int(lv.tame_state(tamed[nm]).get("stock", -1)))
	check("Ertrag: je Spieltag 1 Stueck (Tag 1-3: 1, 2, 3), Maximum 3: Tag 4 und 5 bleiben 3 (A Ei, B Milch, C Wolle)", stock["A"] == [1, 2, 3, 3, 3] and stock["B"] == [1, 2, 3, 3, 3] and stock["C"] == [1, 2, 3, 3, 3], "A %s, B %s, C %s" % [str(stock["A"]), str(stock["B"]), str(stock["C"])])
	# Einsammeln: A mit echter Taste E am Tier, B und C ueber dieselbe Funktion
	w.inventory.items = {}
	Aa["pos"] = Vector3(acx - 1.5, w.terrain.height_at(acx - 1.5, site.y + 1.5), site.y + 1.5)   # weit vom Trog: dessen Angebot soll E nicht streiten
	var apos: Vector3 = Aa["pos"]
	Aa["go"] = false
	Aa["t"] = 1.0e9
	lv._place(Aa)
	tp(apos.x - 1.2, apos.z)
	face(apos + Vector3(0, 0.25, 0))
	await frames(3)
	await tap(KEY_E)
	lv.collect(tamed["B"])
	lv.collect(tamed["C"])
	check("Einsammeln: A 3 Eier (E am Tier), B 3 Milch, C 3 Wolle; im Tier 0", inv(&"egg") == 3 and inv(&"milk") == 3 and inv(&"wool") == 3 and int(lv.tame_state(Aa).get("stock", -1)) == 0, "Ei %d, Milch %d, Wolle %d" % [inv(&"egg"), inv(&"milk"), inv(&"wool")])
	# D (Trog leer): 5 Tage vergangen -> nach 4 Tagen ohne Futter kein Ertrag mehr: stock steht bei 3 (vor Tag 4 gesammelt), jetzt sammeln und 3 Tage weiter
	lv.collect(tamed["D"])
	var d_day := {}
	var d_list := []
	var c_list := []
	for day in range(1, 4):
		w.time_of_day.day = base_day + 5 + day
		lv._process(0.1)
		d_list.append(int(lv.tame_state(tamed["D"]).get("stock", -1)))
		c_list.append(int(lv.tame_state(tamed["C"]).get("stock", -1)))
	check("Futter: ohne Futter nach 4 Spieltagen 0 Ertrag (D: 0, 0, 0 in den Tagen 6-8); mit Futter weiter 1 je Tag (C: 1, 2, 3)", d_list == [0, 0, 0] and c_list == [1, 2, 3], "D %s, C %s" % [str(d_list), str(c_list)])
	# Bild: dasselbe Tier, dieselbe Zeit, dieselbe Ansicht - nur der Hunger unterscheidet sich (sonst aendert sich auch Licht/Jahreszeit und die Zahl sagt nichts)
	var thin_d: float = lv.thin_of(D)
	var starve_keep: float = float(lv.tame_state(D)["starve_h"])
	var dpos: Vector3 = D["pos"]
	tp(dpos.x + 2.2, dpos.z)
	face(dpos + Vector3(0, 0.45, 0))
	await frames(4)
	var hidden := []
	for nname in ["terrain", "vegetation", "flowers", "lakes_node", "wildlife", "wildgrain", "ponies"]:
		var nd = w.get(nname)
		if nd != null and nd is Node3D and (nd as Node3D).visible:
			(nd as Node3D).visible = false
			hidden.append(nd)
	var env_keep: Environment = w.env
	var bg_mode: int = env_keep.background_mode
	var bg_col: Color = env_keep.background_color
	env_keep.background_mode = Environment.BG_COLOR   # Himmel und Wolken bewegen sich: einfarbiger Hintergrund, damit nur das Tier im Messfeld steht
	env_keep.background_color = Color(0.25, 0.45, 0.25)
	await frames(3)
	var img_thin := await shot()
	w.objects.set_state(D["oid"], {"starve_h": 0.0}, &"solo")
	var thin_fed: float = lv.thin_of(D)
	var img_fed := await shot()
	var img_fed2 := await shot()
	w.objects.set_state(D["oid"], {"starve_h": starve_keep}, &"solo")
	for nd in hidden:
		(nd as Node3D).visible = true
	env_keep.background_mode = bg_mode
	env_keep.background_color = bg_col
	var sp: Vector2 = p.camera.unproject_position(dpos + Vector3(0, 0.45, 0))   # Fenster- = Bildpixel (kein Stretch bei 1280x720)
	var roi := Rect2i(int(sp.x) - 200, int(sp.y) - 150, 400, 300)
	var px := diff_px(img_thin, img_fed, roi)
	var px_ctrl := diff_px(img_fed, img_fed2, roi)
	check("Futter: das hungrige Schaf ist sichtbar duenner (Magerkeit 1,0 gegen 0,0; Bildunterschied >= 150 Pixel bei gleicher Zeit und Ansicht, Gelaende und Pflanzen ausgeblendet; Kontrolle satt gegen satt (Kantenrauschen) mindestens 10-fach kleiner; Messfeld 400 x 300 Pixel um das Tier)", thin_d >= 0.99 and thin_fed <= 0.01 and px >= 150 and px >= 10 * maxi(px_ctrl, 1), "Magerkeit %.2f/%.2f, %d Pixel, Kontrolle %d Pixel" % [thin_d, thin_fed, px, px_ctrl])
	var korn_end := {}
	for nm in ["A", "B", "C"]:
		korn_end[nm] = int(b.piece_by_uid(troughs[nm]).get("korn", 0))
	check("Futter: 8 Spieltage = 4 Korn je Tier aus dem Trog (8 -> 4); D ohne Korn bleibt 0", korn_end["A"] == 4 and korn_end["B"] == 4 and korn_end["C"] == 4 and int(b.piece_by_uid(troughs["D"]).get("korn", 0)) == 0, str(korn_end))
	# ---------------------------------------------------------------- Jahreszeit: Wolle im Winter weniger
	var dw := 0
	var ds := 0
	for d in 400:
		var win := true
		var sum := true
		for kk in 3:
			win = win and Seasons.index(Seasons.season_day(float((d + kk) * 24) + 9.0)) == 3
			sum = sum and Seasons.index(Seasons.season_day(float((d + kk) * 24) + 9.0)) == 1
		if win and dw == 0:
			dw = d
		if sum and ds == 0:
			ds = d
	var wool := {}
	for pair in [["Sommer", ds], ["Winter", dw]]:
		w.time_of_day.day = int(pair[1])
		w.time_of_day.hour = 9.0
		var Cc: Dictionary = tamed["C"]
		w.objects.set_state(Cc["oid"], {"last": lv.now_h(), "acc": 0.0, "stock": 0, "fed_h": 90.0, "starve_h": 0.0}, &"solo")
		w.time_of_day.day = int(pair[1]) + 2
		lv._process(0.1)
		wool[pair[0]] = int(lv.tame_state(Cc).get("stock", -1))
	check("Jahreszeit: Wolle im Winter weniger (2 Tage: Sommer 2, Winter 1)", wool["Sommer"] == 2 and wool["Winter"] == 1, str(wool))
	# ---------------------------------------------------------------- Kein Schlachten
	var all_there: bool = lv.animals.filter(func(a): return a["mode"] == &"tame").size() == 4 and w.objects.count(&"tame_animal") == 4
	var no_meat2 := true
	for m in [&"meat", &"pelt", &"wolf_pelt", &"leather", &"jerky"]:
		no_meat2 = no_meat2 and inv(m) == 0
	var texts := ""
	for o in lv.offers():
		texts += str(o["text"]).to_lower() + "|"
	check("Kein Schlachten: nach 8 Spieltagen mit Ernten sind alle 4 Tiere noch da, Gehege nicht leer, kein Fleisch/Fell im Gepaeck, kein Angebot zum Toeten", all_there and no_meat2 and not texts.contains("toet") and not texts.contains("schlacht"), "Tiere %d, Register %d" % [lv.animals.filter(func(a): return a["mode"] == &"tame").size(), w.objects.count(&"tame_animal")])
	# ---------------------------------------------------------------- Koop (T419): der Hub ist massgeblich, der Client fragt nur (der Hub-Teil: procworld-server/tools/t419_test.py, zwei echte Clients)
	# Der Hub-Weg des Spiels: ein unverbundener HubLink als Gegenstelle, die Verdrahtung der Welt (_connect_livestock_hub) sammelt die Anfragen in seiner Ausgangsschlange
	var hub_keep = w.hub
	w.hub = HubLink.new()
	w._connect_livestock_hub()
	var sent := func(t: String) -> Array:
		var out := []
		for ln in (w.hub._out as Array):
			var d: Variant = JSON.parse_string((ln as PackedByteArray).get_string_from_utf8())
			if d is Dictionary and d.get("t", "") == t:
				out.append(d)
		return out
	var msgs_tame: Array = []
	var msgs_collect: Array = []
	var msgs_feed: Array = []
	var msgs_sync: Array = []
	var entry_of := func(a: Dictionary, over: Dictionary) -> Dictionary:
		var s2: Dictionary = lv.tame_state(a)
		var e := {"key": a["key"], "k": str(a["k"]), "own": 7, "x": float(s2["x"]), "z": float(s2["z"]), "pen": str(s2["pen"]), "born": float(s2["born"]), "last": float(s2["last"]), "acc": float(s2["acc"]),
			"stock": int(s2["stock"]), "fed_h": float(s2["fed_h"]), "starve_h": float(s2["starve_h"])}
		e.merge(over, true)
		return e
	w.creatures.hub_mode = true   # der echte Weg: die Welt reicht den Hub-Betrieb jedes Bild an die Tiere weiter
	await frames(3)
	check("Koop: die Welt schaltet die Tiere in den Hub-Betrieb (hub_mode)", lv.hub_mode == true)
	w.objects.set_state(Aa["oid"], {"stock": 1, "last": lv.now_h()}, &"hub")
	var day_keep: int = w.time_of_day.day
	w.time_of_day.day = day_keep + 2
	lv._process(0.1)
	var local_stock := int(lv.tame_state(Aa).get("stock", -1))
	w.time_of_day.day = day_keep
	check("Koop: der Client schreibt Ertrag NICHT selbst fort (2 Spieltage vergangen, Bestand bleibt 1 - das macht der Hub)", local_stock == 1, "Bestand %d" % local_stock)
	lv.on_hub_state(entry_of.call(Aa, {"stock": 3}))   # der Hub meldet 3 Eier
	w.inventory.items = {}
	tp(apos.x - 1.2, apos.z)
	face(apos + Vector3(0, 0.25, 0))
	await frames(3)
	await tap(KEY_E)
	await frames(2)
	msgs_collect = sent.call("lv_collect")
	check("Koop: E am Huhn schickt nur die Anfrage lv_collect (nichts gebucht: 0 Eier im Gepaeck, Bestand im Tier weiter 3)", msgs_collect.size() == 1 and msgs_collect[0]["key"] == Aa["key"] and inv(&"egg") == 0 and int(lv.tame_state(Aa).get("stock", -1)) == 3, "Anfragen %d, Ei %d" % [msgs_collect.size(), inv(&"egg")])
	w._on_hub_message({"t": "lv_collected", "ok": true, "key": Aa["key"], "n": 3, "item": "egg", "st": entry_of.call(Aa, {"stock": 0})})   # Antwort des Hubs fuer UNS
	w._on_hub_message({"t": "lv_collected", "ok": false, "key": Aa["key"], "n": 0, "reason": "noch nichts zu holen", "st": entry_of.call(Aa, {"stock": 0})})   # der Hub hat dem zweiten Spieler nichts mehr gegeben
	check("Koop: zwei Spieler am selben Huhn - der Hub gibt 3 Eier genau einmal heraus: 3 im Gepaeck (nicht 6), Bestand 0", inv(&"egg") == 3 and int(lv.tame_state(Aa).get("stock", -1)) == 0, "Ei %d" % inv(&"egg"))
	w._on_hub_message({"t": "lv_state", "seg": w._seg_arr(), "st": entry_of.call(Aa, {"stock": 2})})   # ein anderer Spieler / der Hub schreibt fort
	check("Koop: fremder Stand (lv_state) wird uebernommen (Bestand 2, kein Ei dazu)", int(lv.tame_state(Aa).get("stock", -1)) == 2 and inv(&"egg") == 3)
	# Trog: Anfrage, Buchung erst mit der Antwort
	var utr: int = troughs["D"]
	w.inventory.items = {&"grain": 5}
	b.piece_by_uid(utr)["korn"] = 0
	lv.fill_trough(utr)
	var grain_wait: int = inv(&"grain")
	w._on_hub_message({"t": "lv_trough", "ok": true, "uid": utr, "taken": 5, "korn": 5, "reason": ""})
	msgs_feed = sent.call("lv_feed")
	check("Koop: Trog fuellen schickt lv_feed (Korn bleibt bis zur Antwort 5), Antwort bucht: Korn 0, Trog 5", msgs_feed.size() == 1 and int(msgs_feed[0]["uid"]) == utr and int(msgs_feed[0]["n"]) == 5 and grain_wait == 5 and inv(&"grain") == 0 and int(b.piece_by_uid(utr)["korn"]) == 5, "Anfragen %s, vorher %d, nachher %d, Trog %d" % [str(msgs_feed), grain_wait, inv(&"grain"), int(b.piece_by_uid(utr)["korn"])])
	w._on_hub_message({"t": "lv_trough_state", "seg": w._seg_arr(), "uid": utr, "korn": 2})
	check("Koop: ein anderer Spieler fuellt/der Hub leert den Trog (lv_trough_state): Trog zeigt 2", int(b.piece_by_uid(utr)["korn"]) == 2)
	# Zaehmen: im geschlossenen Gehege nur die Anfrage, das Register bekommt das Tier erst mit der Antwort
	var reg_before: int = w.objects.count(&"tame_animal")
	var np := Vector3(acx + 1.5, w.terrain.height_at(acx + 1.5, site.y - 1.0), site.y - 1.0)
	lv._add("koop_hen", &"hen", np, Vector2(np.x, np.z), &"follow", &"")
	var Na := {}
	for a in lv.animals:
		if a["key"] == "koop_hen":
			Na = a
	Na["follow_t"] = 100.0
	Na["go"] = false
	Na["t"] = 1.0e9
	run(4.0)
	var after_req: int = w.objects.count(&"tame_animal")
	msgs_tame = sent.call("lv_tame")
	check("Koop: Huhn im geschlossenen Gehege -> nur die Anfrage lv_tame (genau 1, Gehege-Kennung gesetzt), Register unveraendert (%d)" % reg_before, msgs_tame.size() == 1 and msgs_tame[0]["key"] == "koop_hen" and str(msgs_tame[0]["pen"]) != "" and after_req == reg_before and Na["mode"] != &"tame", "Anfragen %d, Register %d, Modus %s" % [msgs_tame.size(), after_req, str(Na.get("mode"))])
	var st_new := {"key": "koop_hen", "k": "hen", "own": 7, "x": np.x, "z": np.z, "pen": "p", "born": lv.now_h(), "last": lv.now_h(), "acc": 0.0, "stock": 0, "fed_h": 0.0, "starve_h": 0.0}
	w._on_hub_message({"t": "lv_tamed", "ok": true, "key": "koop_hen", "st": st_new})
	check("Koop: Antwort lv_tamed legt das Tier im Register an und es wird gezaehmt (Register +1, Modus tame)", w.objects.count(&"tame_animal") == reg_before + 1 and Na["mode"] == &"tame", "Register %d, Modus %s" % [w.objects.count(&"tame_animal"), str(Na["mode"])])
	# Hub-Stand ohne das Tier: es verschwindet (der Hub ist massgeblich)
	var list := []
	for nm in ["A", "B", "C", "D"]:
		list.append(entry_of.call(tamed[nm], {}))
	w._on_hub_message({"t": "lv_list", "seg": w._seg_arr(), "animals": list, "trough": {str(utr): 2}})
	var still: int = lv.animals.filter(func(a): return a["mode"] == &"tame").size()
	check("Koop: Hub-Stand (lv_list) ohne das neue Huhn -> es verschwindet aus Szene und Register (4 Tiere, Register 4)", still == 4 and w.objects.count(&"tame_animal") == reg_before, "Tiere %d, Register %d" % [still, w.objects.count(&"tame_animal")])
	var sync0: int = sent.call("lv_sync").size()
	for i in 20:
		lv._process(1.0)
	msgs_sync = sent.call("lv_sync")
	check("Koop: der Client fragt den Stand regelmaessig beim Hub (lv_sync nach 20 s mindestens einmal mehr)", msgs_sync.size() > sync0, "%d -> %d Anfragen" % [sync0, msgs_sync.size()])
	w.hub.free()
	w.hub = hub_keep
	w.creatures.hub_mode = false
	await frames(3)
	# ---------------------------------------------------------------- Gegenprobe der Pruefung: ohne geschlossenes Gehege verlaesst das Tier das Revier
	b.remove(gates["A"])
	lv._rng.seed = 11
	Aa["go"] = false
	Aa["t"] = 0.0
	var maxd2 := 0.0
	for i in 300:
		run(1.0)
		maxd2 = maxf(maxd2, Vector2(Aa["pos"].x - acx, Aa["pos"].z - site.y).length())
	check("Gegenprobe: bei offenem Tor verlaesst das Huhn das Gehege (weitester Abstand > 3,6 m; sonst waere die 5-Minuten-Zeile aussagelos)", maxd2 > 3.6, "%.1f m (mit Tor zu: %.1f m)" % [maxd2, maxd])
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
