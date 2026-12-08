extends SceneTree

## T370: Hinweise rund ums Trinkwasser, in der kleinen und der grossen Welt (Seed 1337).
## See: Angebot, wenn das naechste Wasser in Blickrichtung 2/4/6 m entfernt ist, nicht bei 8 und 40 m. Voller Schlauch: eine Meldung beim Betreten der
## Reichweite. Meer: schwacher Hinweis ohne E-Aktion, nicht auf hoher See, nicht hoch ueber dem Wasser. F1-Eintrag Wort fuer Wort.
const SEA_TEXT := "Meerwasser ist salzig — trinkbares Wasser gibt es an Seen und Brunnen."
const FULL_TEXT := "Wasserschlauch voll (3/3)"
const F1_TEXT := "Wasser: Seen, Brunnen, Zisternen — Meerwasser nicht trinkbar"
var fails := 0
var w: Node = null
var notes: Array[String] = []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var found := false
	for e: Dictionary in CheatSheet.SCREEN:
		found = found or str(e["text"]) == F1_TEXT
	check("F1-Hilfe nennt Wasserstellen (Wort fuer Wort)", found)
	for preset in ["klein", "archipel_gross"]:
		await world_part(preset)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

## Angezeigter schwacher Hinweis (ohne Taste); am alten Stand gibt es die Zeile nicht.
func info() -> String:
	var v: Variant = w.interact.get("info")
	return "" if v == null else str(v)

## Kuerzeste Entfernung zu Seewasser im Faecher der Suche (+-40 Grad um die Blickrichtung).
func first_water(ws: WaterSkin, p: Vector2, dir: Vector2, upto: float) -> float:
	var d := 0.2
	while d <= upto:
		for k in range(-8, 9):
			var q := p + dir.rotated(deg_to_rad(k * 5.0)) * d
			if ws.is_lake(q.x, q.y):
				return d
		d += 0.1
	return INF

## Trockener Standplatz, von dem das naechste Seewasser in Blickrichtung `want` m entfernt ist: [Position, yaw, Entfernung] oder [].
func spot(ws: WaterSkin, f: HeightField, want: float) -> Array:
	var sp := f.find_spawn()
	var order := []
	for k in f.lake_map.lakes.size():
		var c: int = f.lake_map.lakes[k]["cells"][0]
		var n := f.config.resolution
		order.append([Vector2((c % n - n * 0.5) * f.cell, (c / n - n * 0.5) * f.cell).distance_to(sp), k])
	order.sort()
	for o in order:
		var cells: PackedInt32Array = f.lake_map.lakes[o[1]]["cells"]
		var n := f.config.resolution
		for ci in range(0, cells.size(), 3):
			var c: int = cells[ci]
			var water := Vector2((c % n - n * 0.5) * f.cell, (c / n - n * 0.5) * f.cell)
			for a in 24:
				var dir := Vector2.from_angle(a * TAU / 24.0)
				var back := 0.0
				while back < 14.0 and ws.is_lake(water.x - dir.x * back, water.y - dir.y * back):
					back += 0.1
				var p := water - dir * (back + want - 0.1)
				if f.water_surface_at(p.x, p.y) > f.height_at(p.x, p.y) - 0.02:
					continue
				var d := first_water(ws, p, dir, want + 0.5)
				if d <= want and d >= want - 0.35 and ws.is_lake(p.x + dir.x * (want + 0.05), p.y + dir.y * (want + 0.05)):
					return [Vector3(p.x, f.height_at(p.x, p.y), p.y), atan2(-dir.x, -dir.y), d]
	return []

func stand(p: Vector3, yaw: float) -> void:
	var pl: PlayerController = w.player
	pl.set_physics_process(false)
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	for i in 3:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	await frames(20)

func key_e() -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = KEY_E
		e.keycode = KEY_E
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(2)

## Kueste nahe dem Start: [Landpunkt mit Meer in `dist` m, yaw zum Meer] oder [].
func coast(f: HeightField, dist: float, high: float) -> Array:
	var sp := f.find_spawn()
	for r in range(0, 2500, 12):
		for a in maxi(1, r / 8):
			var c := sp + Vector2.from_angle(a * TAU / maxi(1, r / 8)) * r
			var h := f.height_at(c.x, c.y) - f.water_level
			if h < 0.2 or (high <= 3.0 and h > 2.5) or (high > 3.0 and h < high):
				continue
			for k in 16:
				var dir := Vector2.from_angle(k * TAU / 16.0)
				var q := c + dir * dist
				if f.lake_id_at(q.x, q.y) < 0 and f.height_at(q.x, q.y) < f.water_level - 0.3:
					return [Vector3(c.x, f.height_at(c.x, c.y), c.y), atan2(-dir.x, -dir.y)]
	return []

func open_sea(f: HeightField) -> Vector2:
	var sp := f.find_spawn()
	for r in range(100, 6000, 40):
		for a in 48:
			var c := sp + Vector2.from_angle(a * TAU / 48.0) * r
			var land := f.height_at(c.x, c.y) > f.water_level - 1.0
			for rr: float in [25.0, 50.0, 75.0, 100.0]:
				for k in 16:
					var q := c + Vector2.from_angle(k * TAU / 16.0) * rr
					land = land or f.height_at(q.x, q.y) > f.water_level - 0.3
			if not land:
				return c
	return Vector2.INF

func world_part(preset: String) -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", preset])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		check("%s: Welt baut auf" % preset, false)
		return
	w.creatures.set_process(false)
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	var f: HeightField = w.terrain
	var ws: WaterSkin = w.water_skin
	var inv: Inventory = w.inventory
	notes.clear()
	ws.notice.connect(func(t: String): notes.append(t))
	# ---- Entfernungen am See
	var spots := {}
	var row := []
	for want: float in [2.0, 4.0, 6.0, 8.0, 40.0]:
		var s := spot(ws, f, want)
		if s.is_empty():
			check("%s: Standplatz %.0f m vom Seewasser gefunden" % [preset, want], false)
			continue
		spots[want] = s
		inv.items = {}
		await stand(s[0], s[1])
		var offered := str(w.interact.winner.get("target", "")) == "lake"
		await key_e()
		var got := inv.count(&"water")
		row.append("%.0f m (Wasser ab %.2f m): %s, E -> %d" % [want, s[2], "Angebot" if offered else "nichts", got])
		var expect := want <= 6.0
		check("%s: See %.0f m -> %s" % [preset, want, "Angebot, E fuellt auf 3" if expect else "kein Angebot"], offered == expect and got == (3 if expect else 0), "ab %.2f m" % s[2])
	print("METRIC %s Seeabstaende: %s" % [preset, "; ".join(row)])
	if not spots.has(2.0):
		return
	# ---- am See kein Meer-Hinweis; voller Schlauch
	inv.items = {}
	await stand(spots[2.0][0], spots[2.0][1])
	check("%s: am See Angebot wie bisher, kein Meer-Hinweis" % preset, str(w.interact.winner.get("text", "")) == "Wasser schoepfen (0/3)" and info() == "", str(w.interact.winner.get("text", "-")))
	await stand(spots[40.0][0] if spots.has(40.0) else spots[8.0][0], 0.0)
	inv.items = {&"water": 3}
	notes.clear()
	await stand(spots[2.0][0], spots[2.0][1])
	await frames(120)
	var first := notes.count(FULL_TEXT)
	check("%s: voller Schlauch am See: genau eine Meldung 'voll (3/3)', kein Angebot" % preset, first == 1 and w.interact.winner.is_empty(), "%d Meldungen" % first)
	await stand(spots[8.0][0], spots[8.0][1])
	await stand(spots[2.0][0], spots[2.0][1])
	check("%s: raus und wieder hin: Meldung noch einmal" % preset, notes.count(FULL_TEXT) == 2, "%d" % notes.count(FULL_TEXT))
	inv.items[&"water"] = 2
	await frames(10)
	var before := notes.size()
	await key_e()
	await frames(60)
	check("%s: nach Verbrauch wieder fuellbar, ohne zusaetzliche 'voll'-Meldung" % preset, inv.count(&"water") == 3 and notes.count(FULL_TEXT) == 2, str(notes.slice(before)))
	# ---- Meer
	inv.items = {&"water": 1}
	var cs := coast(f, 3.0, 3.0)
	check("%s: Kuestenplatz gefunden" % preset, not cs.is_empty())
	if not cs.is_empty():
		await stand(cs[0], cs[1])
		var t := info()
		var offers := ws.offers().size()
		await key_e()
		var lab: Label = w.interact.get("_info_label")
		check("%s: Kueste 3 m: Hinweis sichtbar, kein E-Angebot, Wasser unveraendert" % preset, t == SEA_TEXT and offers == 0 and inv.count(&"water") == 1 and lab != null and lab.visible and lab.text == SEA_TEXT, "'%s'" % t)
		await stand(spots[2.0][0], spots[2.0][1])
		check("%s: Meer-Hinweis verschwindet ausser Reichweite" % preset, info() == "")
	var far := open_sea(f)
	check("%s: Platz auf hoher See (100 m von jeder Kueste)" % preset, far != Vector2.INF)
	if far != Vector2.INF:
		await stand(Vector3(far.x, f.water_level, far.y), 0.0)
		check("%s: hohe See: kein Hinweis" % preset, info() == "" and w.interact.get("info") != null, "'%s'" % info())
	var cliff := coast(f, 5.0, 4.5)
	if not cliff.is_empty():
		await stand(cliff[0], cliff[1])
		check("%s: 4,5 m ueber dem Meer (Klippe): kein Hinweis" % preset, info() == "" and w.interact.get("info") != null, "'%s'" % info())
	else:
		print("METRIC %s: keine Klippe am Meer gefunden" % preset)
	w.queue_free()
	await frames(10)
