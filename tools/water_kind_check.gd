extends SceneTree

## T377: Meer oder Binnengewaesser - nach der VERBINDUNG zum offenen Meer, nicht nach der Hoehe (Seed 1337, kleine Welt).
## Echter Fall (Dennis): eingeschlossene Mulde auf Meeresspiegel -> "Wasser schoepfen", kein Meerwasser-Text. Dieselbe Mulde, mit einer Rinne ans Meer
## angeschlossen (verbundene Bucht) -> Meer-Text, kein Angebot. Dazu: Tuempel auf 60 m (40 m2, als kleiner See eingetragen), trockene Mulde auf +0,4 m
## (kein Wasser gezeichnet: stumm), Pfuetze 0,05 m vs. 0,15 m Tiefe, Kueste, hohe See. Eingaben ueber den echten Weg (E per parse_input_event).
const SEA_TEXT := "Meerwasser ist salzig — trinkbares Wasser gibt es an Seen und Brunnen."
var fails := 0
var w: Node = null
var f: HeightField
var ws: WaterSkin
var inv: Inventory

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func info() -> String:
	var v: Variant = w.interact.get("info")
	return "" if v == null else str(v)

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

func offer_text() -> String:
	return str(w.interact.winner.get("text", ""))

## Stand an einem Punkt und Blick: Angebot, Hinweis, E -> Wasser (Schlauch vorher leer)
func probe(label: String, p: Vector3, yaw: float, want_offer: bool, want_sea: bool) -> void:
	inv.items = {}
	await stand(p, yaw)
	var t := info()
	var o := offer_text()
	await key_e()
	var got := inv.count(&"water")
	var offered := o == "Wasser schoepfen (0/3)"
	check("%s: %s, %s" % [label, "Angebot, E fuellt auf 3" if want_offer else "kein Angebot", "Meer-Hinweis" if want_sea else "kein Meer-Hinweis"],
		offered == want_offer and got == (3 if want_offer else 0) and (t == SEA_TEXT) == want_sea and (t == "" or t == SEA_TEXT), "Angebot '%s', Hinweis '%s', Wasser %d" % [o, t.left(12), got])

func idx(c: Vector2i) -> int:
	return c.y * f.config.resolution + c.x

func cell_xz(c: Vector2i) -> Vector2:
	var n := f.config.resolution
	return Vector2((c.x - n * 0.5) * f.cell, (c.y - n * 0.5) * f.cell)

func cell_of(x: float, z: float) -> Vector2i:
	var n := f.config.resolution
	return Vector2i(roundi(x / f.cell + n * 0.5), roundi(z / f.cell + n * 0.5))

## Meer vom Kartenrand aus (4er-Nachbarn, Gelaende <= Meeresspiegel + 0.05): Maske je Zelle
func sea_mask() -> PackedByteArray:
	var n := f.config.resolution
	var lim := f.water_level + 0.05
	var m := PackedByteArray()
	m.resize(n * n)
	var st: Array[int] = []
	for i in n:
		for k: int in [i, (n - 1) * n + i, i * n, i * n + n - 1]:
			if f.heights[k] <= lim and m[k] == 0:
				m[k] = 1
				st.append(k)
	while not st.is_empty():
		var c: int = st.pop_back()
		var ci := c % n
		var cj := c / n
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var a := ci + d.x
			var b := cj + d.y
			if a < 0 or b < 0 or a >= n or b >= n:
				continue
			var k := b * n + a
			if m[k] == 0 and f.heights[k] <= lim:
				m[k] = 1
				st.append(k)
	return m

## Eingeschlossene Mulden (Zellen unter dem Meeresspiegel, nicht im Meer): Liste von PackedInt32Array, kleinste zuerst
func hollows(mask: PackedByteArray) -> Array:
	var n := f.config.resolution
	var seen := PackedByteArray()
	seen.resize(n * n)
	var out := []
	for s in n * n:
		if seen[s] == 1 or mask[s] == 1 or f.heights[s] >= f.water_level - 0.05:
			continue
		var comp := PackedInt32Array()
		var st := [s]
		seen[s] = 1
		while not st.is_empty():
			var c: int = st.pop_back()
			comp.append(c)
			for d: int in [1, -1, n, -n]:
				var q := c + d
				if q < 0 or q >= n * n or (absi(d) == 1 and q / n != c / n):
					continue
				if seen[q] == 0 and mask[q] == 0 and f.heights[q] < f.water_level - 0.05:
					seen[q] = 1
					st.append(q)
		out.append(comp)
	out.sort_custom(func(a, b): return a.size() < b.size())
	return out

## Standplatz am Wasser einer Mulde: trocken, Blick aufs Wasser, naechste Wasserzelle 1,5..4,5 m voraus: [Position, yaw] oder []
func shore_of(comp: PackedInt32Array) -> Array:
	var n := f.config.resolution
	for ci in range(0, comp.size(), maxi(1, comp.size() / 12)):
		var water := cell_xz(Vector2i(comp[ci] % n, comp[ci] / n))
		for a in 24:
			var dir := Vector2.from_angle(a * TAU / 24.0)
			var p := water - dir * 3.0
			var back := 0.0
			while back < 20.0 and f.height_at(p.x, p.y) < f.water_level + 0.15:
				back += 0.5
				p = water - dir * (3.0 + back)
			if back >= 20.0 or f.height_at(p.x, p.y) < f.water_level + 0.15:
				continue
			var d := 0.4
			var hit := INF
			while d <= 6.0 and hit == INF:
				var q := p + dir * d
				if f.water_surface_at(q.x, q.y) - f.height_at(q.x, q.y) >= 0.3:
					hit = d
				d += 0.1
			if hit >= 1.6 and hit <= 4.5:
				return [Vector3(p.x, f.height_at(p.x, p.y), p.y), atan2(-dir.x, -dir.y)]
	return []

## Plateau auf Hoehe `base` (Quadrat, Halbkante r Zellen) mit Grube pit x pit Zellen, Boden `base - depth`; Rueckgabe: Standplatz 2,5 m neben der Grube.
func plateau(c: Vector2i, base: float, r: int, pit: int, depth: float) -> Array:
	var n := f.config.resolution
	for dj in range(-r, r + 1):
		for di in range(-r, r + 1):
			f.heights[idx(c + Vector2i(di, dj))] = base
	var lo := -(pit / 2)
	for dj in range(lo, lo + pit):
		for di in range(lo, lo + pit):
			f.heights[idx(c + Vector2i(di, dj))] = base - depth
	var mid := cell_xz(c)
	var x := mid.x + (lo + pit) * f.cell + 2.5 - f.cell * 0.5
	return [Vector3(x, base, mid.y), PI * 0.5]

## kleiner See (LakeMap-Eintrag) in den Zellen des Plateaus; unterhalb MIN_AREA, daher nicht von selbst entstanden
func inject_lake(c: Vector2i, cells: int, level: float) -> int:
	var lm := f.lake_map
	var ids := PackedInt32Array()
	var id := lm.lakes.size()
	for k in cells:
		var cc := idx(c + Vector2i(k, 0))
		ids.append(cc)
		lm.lake_id[cc] = id
	lm.lakes.append({"level": level, "cells": ids, "area": cells * f.cell * f.cell})
	return id

func coast(dist: float) -> Array:
	var sp := f.find_spawn()
	for r in range(0, 2500, 12):
		for a in maxi(1, r / 8):
			var c := sp + Vector2.from_angle(a * TAU / maxi(1, r / 8)) * r
			var h := f.height_at(c.x, c.y) - f.water_level
			if h < 0.2 or h > 2.5:
				continue
			for k in 16:
				var dir := Vector2.from_angle(k * TAU / 16.0)
				var q := c + dir * dist
				if f.lake_id_at(q.x, q.y) < 0 and f.height_at(q.x, q.y) < f.water_level - 0.3:
					return [Vector3(c.x, f.height_at(c.x, c.y), c.y), atan2(-dir.x, -dir.y)]
	return []

func open_sea() -> Vector2:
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

func _initialize() -> void:
	ToolGuard.watch(self, 800.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		check("Welt baut auf", false)
		quit(1)
		return
	w.creatures.set_process(false)
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	f = w.terrain
	ws = w.water_skin
	inv = w.inventory
	var mask := sea_mask()
	var hs := hollows(mask)
	print("METRIC eingeschlossene Mulden unter dem Meeresspiegel: ", hs.map(func(h): return "%d m2" % roundi(h.size() * f.cell * f.cell)))
	var lv := f.lake_map.lakes.map(func(l): return snappedf(float(l["level"]) - f.water_level, 0.1))
	print("METRIC Seen der Welt: %d, Spiegel ueber dem Meer: %s" % [lv.size(), str(lv)])
	# ---- 1. echter Fall: eingeschlossene Mulde auf Meeresspiegel (kleinste mit Standplatz)
	var comp := PackedInt32Array()
	var sh := []
	for h: PackedInt32Array in hs:
		if h.size() * f.cell * f.cell > 3000.0:
			continue
		sh = shore_of(h)
		if not sh.is_empty():
			comp = h
			break
	check("Mulde mit Standplatz gefunden", not sh.is_empty(), "%d m2" % roundi(comp.size() * f.cell * f.cell))
	if sh.is_empty():
		quit(1)
		return
	await probe("Mulde auf Meeresspiegel, eingeschlossen (%d m2)" % roundi(comp.size() * f.cell * f.cell), sh[0], sh[1], true, false)
	# ---- 2. verbundene Bucht: dieselbe Mulde, mit einer Rinne (L-foermig, 4er-Nachbarn) an das naechste Meer angeschlossen
	var n := f.config.resolution
	var from := Vector2i(comp[0] % n, comp[0] / n)
	var best := Vector2i(-1, -1)
	var bd := 1e9
	for k in n * n:
		if mask[k] == 1:
			var c := Vector2i(k % n, k / n)
			var d := float((c - from).length_squared())
			if d < bd:
				bd = d
				best = c
	var dist := sqrt(bd) * f.cell
	var sea_dist := dist
	var cc := from
	var carved := 0
	while cc != best:
		if cc.x != best.x:
			cc.x += signi(best.x - cc.x)
		else:
			cc.y += signi(best.y - cc.y)
		if f.heights[idx(cc)] > f.water_level - 0.5:
			f.heights[idx(cc)] = f.water_level - 0.5
			carved += 1
	reset_cache()
	print("METRIC Rinne von der Mulde zum Meer: %.0f m, %d Zellen abgesenkt" % [sea_dist, carved])
	await probe("verbundene Bucht auf Meeresspiegel (Rinne zum Meer)", sh[0], sh[1], false, true)
	# ---- 3. Tuempel auf 60 m, 40 m2 (3 Zellen), als kleiner See eingetragen (unter der LakeMap-Grenze von 150 m2)
	var sp := cell_of(f.find_spawn().x + 120.0, f.find_spawn().y + 120.0)
	var base := f.water_level + 60.0
	var st := plateau(sp, base, 8, 3, 0.6)
	var lake_id := inject_lake(sp + Vector2i(-1, 0), 3, base - 0.1)
	await probe("Tuempel auf 60 m (%.0f m2, kleiner als MIN_AREA 150)" % (3 * f.cell * f.cell), st[0], st[1], true, false)
	# ---- 4. trockene Mulde auf +0,4 m: kein Wasser gezeichnet -> stumm (weder Angebot noch Meerwasser)
	for k in 3:
		f.lake_map.lake_id[idx(sp + Vector2i(-1 + k, 0))] = -1   # Eintrag aus 3. wieder weg: hier ist nur noch eine Mulde ohne Wasser
	st = plateau(sp, f.water_level + 0.9, 8, 3, 0.5)
	await probe("Mulde ohne Wasser auf +0,4 m (Wasserlinie nicht gezeichnet)", st[0], st[1], false, false)
	# ---- 5. See mit Spiegel +0,6 m: Angebot
	st = plateau(sp, f.water_level + 1.2, 8, 3, 0.8)
	f.lake_map.lakes[lake_id]["level"] = f.water_level + 0.6
	for k in 3:
		f.lake_map.lake_id[idx(sp + Vector2i(-1 + k, 0))] = lake_id
	await probe("See-Eintrag mit Spiegel +0,6 m", st[0], st[1], true, false)
	for k in 3:
		f.lake_map.lake_id[idx(sp + Vector2i(-1 + k, 0))] = -1
	# ---- 6. Pfuetze 0,05 m vs. 0,15 m Tiefe, eingeschlossen auf Meeresspiegel
	st = plateau(sp, f.water_level + 1.0, 8, 3, 1.0 + 0.05)
	reset_cache()
	await probe("Pfuetze 0,05 m tief", st[0], st[1], false, false)
	st = plateau(sp, f.water_level + 1.0, 8, 3, 1.0 + 0.15)
	reset_cache()
	await probe("Mulde 0,15 m tief", st[0], st[1], true, false)
	# ---- 7. Kueste (+0,2 m .. 2,5 m): Meer-Hinweis, kein Angebot; hohe See: nichts
	inv.items = {&"water": 1}
	var cs := coast(3.0)
	check("Kuestenplatz gefunden", not cs.is_empty())
	if not cs.is_empty():
		await stand(cs[0], cs[1])
		var t := info()
		var offers := ws.offers().size()
		await key_e()
		check("Kueste 3 m: Meer-Hinweis, kein E-Angebot, Wasser unveraendert", t == SEA_TEXT and offers == 0 and inv.count(&"water") == 1, "'%s'" % t.left(12))
	var far := open_sea()
	check("Platz auf hoher See (100 m von jeder Kueste)", far != Vector2.INF)
	if far != Vector2.INF:
		await stand(Vector3(far.x, f.water_level, far.y), 0.0)
		check("hohe See: kein Hinweis, kein Angebot", info() == "" and ws.offers().is_empty(), "'%s'" % info())
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

## Der alte Stand kennt den Zwischenspeicher nicht (Gegenprobe laeuft dort mit derselben Pruefung).
func reset_cache() -> void:
	if ws.has_method("reset_sea_cache"):
		ws.call("reset_sea_cache")
