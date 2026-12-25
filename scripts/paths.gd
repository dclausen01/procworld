class_name Paths
extends RefCounted

## T426 Etappe 3: sparsame Pfade (abgetretener Boden, 1-1,5 m breit) zwischen Orten, die zusammengehoeren. Nur Welten mit gen.world2.
## Regeln: nur Paare derselben Gruppe auf derselben Insel; jeder Ort hat hoechstens EINEN Pfad (kein Wegenetz); je Insel hoechstens die
## Haelfte der Orte angeschlossen; mindestens GAP m zwischen zwei Pfaden; Steigung <= SLOPE_MAX Grad, nie durch Wasser oder an Mauern.
## Rein abgeleitet (gleicher Seed = gleiche Pfade), nichts im Hub, kein Eingriff ins Hoehenfeld: ein flaches Band auf dem Boden, darauf waechst nichts.

const GAP := 1000.0              ## Mindestabstand zweier Pfade
const PAIR_MIN := 120.0          ## Laenge der Luftlinie eines Paares
const PAIR_MAX := 1500.0
const SLOPE_MAX := 30.0          ## Grad, Abnahme
const SLOPE_GRID := 28.0          ## Grad: groesste Steigung einer Kante der Wegsuche (entlang des Wegs)
const CROSS_MAX := 50.0           ## Grad: steilerer Boden traegt den Spieler nicht (Laufgrenze 45) - dort kein Pfad
const MAX_NODES := 4000          ## Abbruch einer Wegsuche
const MAX_TRIES := 16            ## Wegsuchen je Welt
const MAX_PATHS := 8
const STEP := 1.5                ## Abstand der Punkte im fertigen Pfad
const WATER_CLEAR := 0.8
const CLEAR_R := 1.8             ## so weit neben der Mitte waechst nichts
const CLEAR_CELL := 2.0
const WIDTH := 1.25
const LIFT := 0.07               ## Band liegt so weit ueber dem Gelaendenetz
const GROUPS := {&"fisher": 0, &"hermit": 0, &"signal": 0, &"wreck": 0, &"ruin": 1, &"workshop": 1, &"well_ruin": 1, &"tower": 1, &"plateau": 1}

## Sperrkreis um einen Ort: dort laeuft kein Pfad durch; der Pfad endet 1 m ausserhalb.
static func radius_of(s: Dictionary) -> float:
	match s.get("kind", &""):
		&"fisher":
			return 8.0
		&"hermit", &"signal", &"wreck":
			return 6.0
	var sz: Vector2 = s.get("size", Vector2(6.0, 6.0))
	return maxf(sz.x, sz.y) * 0.5 + 2.0

static func _xz(s: Dictionary) -> Vector2:
	return Vector2(s["pos"].x, s["pos"].z)

static var stats := {}
static func _count(k: String) -> void:
	stats[k] = int(stats.get(k, 0)) + 1

## Mittlere Steigung der Luftlinie (Stichprobe alle 20 m): flache Paare werden zuerst gesucht, Wasser zaehlt wie eine Steilwand.
static func _rough(t: HeightField, a: Vector2, b: Vector2) -> float:
	var n := maxi(int(a.distance_to(b) / 20.0), 2)
	var sum := 0.0
	var prev := t.plan_height_at(a.x, a.y)
	for i in range(1, n + 1):
		var p := a.lerp(b, float(i) / n)
		var h := t.plan_height_at(p.x, p.y)
		sum += absf(h - prev) / (a.distance_to(b) / n)
		if h - t.water_surface_at(p.x, p.y) < WATER_CLEAR:
			sum += 1.0
		prev = h
	return sum / n

## `sites` = alle Orte (Ruins.all_sites()), `isl` = Places.island_grid. Ergebnis: [{a, b, island, points: PackedVector2Array}].
static func generate(t: HeightField, sites: Array, isl: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var island_of := {}
	var per_island := {}
	var list: Array = []
	for s: Dictionary in sites:
		if not GROUPS.has(s.get("kind", &"")):
			continue
		var k := Places.island_at(isl, _xz(s))
		island_of[s["id"]] = k
		per_island[k] = int(per_island.get(k, 0)) + 1
		list.append(s)
	var pairs: Array = []
	for i in list.size():
		for j in range(i + 1, list.size()):
			var a: Dictionary = list[i]
			var b: Dictionary = list[j]
			var d := _xz(a).distance_to(_xz(b))
			if d < PAIR_MIN or d > PAIR_MAX or GROUPS[a["kind"]] != GROUPS[b["kind"]] or island_of[a["id"]] != island_of[b["id"]] or island_of[a["id"]] == 0:
				continue
			pairs.append([snappedf(_rough(t, _xz(a), _xz(b)), 0.0001), str(a["id"]), str(b["id"]), a, b])
	pairs.sort_custom(func(x, y): return x[0] < y[0] if x[0] != y[0] else (x[1] < y[1] if x[1] != y[1] else x[2] < y[2]))
	stats = {"paare": pairs.size(), "orte": list.size()}
	var used := {}        # Orts-ID -> true
	var joined := {}      # Insel -> Zahl angeschlossener Orte
	var tries := 0
	var cache := {}
	for e: Array in pairs:
		if out.size() >= MAX_PATHS or tries >= MAX_TRIES:
			break
		var a: Dictionary = e[3]
		var b: Dictionary = e[4]
		var k: int = island_of[a["id"]]
		if used.has(a["id"]) or used.has(b["id"]) or int(joined.get(k, 0)) + 2 > int(per_island[k]) / 2:
			continue
		if not _far_enough(PackedVector2Array([_xz(a), (_xz(a) + _xz(b)) * 0.5, _xz(b)]), out):
			continue
		tries += 1
		var pts := _route(t, a, b, sites, cache)
		if pts.is_empty() or not _far_enough(pts, out):
			continue
		used[a["id"]] = true
		used[b["id"]] = true
		joined[k] = int(joined.get(k, 0)) + 2
		out.append({"a": a["id"], "b": b["id"], "island": k, "points": pts})
	return out

static func _far_enough(pts: PackedVector2Array, others: Array[Dictionary]) -> bool:
	var limit := (GAP + STEP) * (GAP + STEP)
	for o in others:
		var q: PackedVector2Array = o["points"]
		for p in pts:
			for i in range(0, q.size(), 4):
				if p.distance_squared_to(q[i]) < (GAP + 4.0 * STEP) * (GAP + 4.0 * STEP):
					for j in range(maxi(i - 4, 0), mini(i + 4, q.size())):
						if p.distance_squared_to(q[j]) < limit:
							return false
	return true

## Die Wegsuche laeuft auf den Ecken des Gelaendenetzes: eine Kante dort hat genau die Steigung, die man sieht.
static func _pos(t: HeightField, c: Vector2i) -> Vector2:
	var n := t.config.resolution
	return Vector2((c.x - n * 0.5) * t.cell, (c.y - n * 0.5) * t.cell)

static func _node(t: HeightField, p: Vector2) -> Vector2i:
	var n := t.config.resolution
	return Vector2i(roundi(p.x / t.cell + n * 0.5), roundi(p.y / t.cell + n * 0.5))

## Gelaendehoehe am Rasterpunkt, fuer alle Wegsuchen eines Aufrufs gemerkt.
static func _h(t: HeightField, cache: Dictionary, c: Vector2i) -> float:
	var v: Variant = cache.get(c)
	if v == null:
		var q := _pos(t, c)
		v = t.plan_height_at(q.x, q.y)
		cache[c] = v
	return v

## Darf der Pfad ueber diesen Rasterpunkt? (ueber Wasser, nicht zu steil zum Stehen, nicht in einem Sperrkreis)
static func _free(t: HeightField, cache: Dictionary, open: Dictionary, c: Vector2i, blocks: Array) -> bool:
	var v: Variant = open.get(c)
	if v != null:
		return v
	var p := _pos(t, c)
	var half := t.config.size_m * 0.5 - 20.0
	var ok := absf(p.x) < half and absf(p.y) < half
	if ok:
		for b: Vector3 in blocks:
			if (p.x - b.x) * (p.x - b.x) + (p.y - b.z) * (p.y - b.z) < b.y * b.y:
				ok = false
				break
	if ok:
		ok = _h(t, cache, c) - t.water_surface_at(p.x, p.y) >= WATER_CLEAR
	if ok:
		var gx := _h(t, cache, c + Vector2i(1, 0)) - _h(t, cache, c - Vector2i(1, 0))
		var gz := _h(t, cache, c + Vector2i(0, 1)) - _h(t, cache, c - Vector2i(0, 1))
		ok = Vector2(gx, gz).length() <= tan(deg_to_rad(CROSS_MAX)) * 2.0 * t.cell
	open[c] = ok
	return ok

## Freier Rasterpunkt am Ort: ausserhalb des Sperrkreises, hoechstens 8 m davon, moeglichst nah an `want`.
static func _end_cell(t: HeightField, cache: Dictionary, open: Dictionary, blocks: Array, c: Vector2, r: float, want: Vector2) -> Variant:
	var best: Variant = null
	var best_d := 1e18
	var reach := int(ceil((r + 8.0) / t.cell))
	var mid := _node(t, c)
	for dy in range(-reach, reach + 1):
		for dx in range(-reach, reach + 1):
			var id := mid + Vector2i(dx, dy)
			var q := _pos(t, id)
			var dc := q.distance_to(c)
			if dc < r or dc > r + 8.0 or not _free(t, cache, open, id, blocks):
				continue
			var d := q.distance_squared_to(want)
			if d < best_d:
				best_d = d
				best = id
	return best

static func _push(heap: Array, f: float, c: Vector2i) -> void:
	heap.append([f, c])
	var i := heap.size() - 1
	while i > 0:
		var up := (i - 1) / 2
		if heap[up][0] <= heap[i][0]:
			break
		var tmp: Array = heap[up]
		heap[up] = heap[i]
		heap[i] = tmp
		i = up

static func _pop(heap: Array) -> Vector2i:
	var top: Vector2i = heap[0][1]
	var last: Array = heap.pop_back()
	if not heap.is_empty():
		heap[0] = last
		var i := 0
		while true:
			var m := i
			for k in [2 * i + 1, 2 * i + 2]:
				if k < heap.size() and heap[k][0] < heap[m][0]:
					m = k
			if m == i:
				break
			var tmp: Array = heap[m]
			heap[m] = heap[i]
			heap[i] = tmp
			i = m
	return top

const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]

## A*: Kosten = Strecke, steile Kanten teurer; Kanten ueber SLOPE_GRID sind gesperrt.
static func _search(t: HeightField, cache: Dictionary, open: Dictionary, blocks: Array, from: Vector2i, to: Vector2i) -> Array[Vector2i]:
	var steep := tan(deg_to_rad(SLOPE_GRID))
	var cost := {from: 0.0}
	var prev := {}
	var done := {}
	var heap: Array = []
	_push(heap, 0.0, from)
	while not heap.is_empty() and done.size() < MAX_NODES:
		var u := _pop(heap)
		if done.has(u):
			continue
		done[u] = true
		if u == to:
			var out: Array[Vector2i] = [u]
			while prev.has(out[-1]):
				out.append(prev[out[-1]])
			out.reverse()
			return out
		var hu := _h(t, cache, u)
		for d in DIRS:
			var v: Vector2i = u + d
			if done.has(v) or not _free(t, cache, open, v, blocks):
				continue
			var run := t.cell * (1.0 if d.x == 0 or d.y == 0 else 1.41421)
			var hv := _h(t, cache, v)
			var g := absf(hv - hu) / run
			if d.x != 0 and d.y != 0:   # schraeg durch die Zelle: die Haelften einzeln (bilineares Gelaende)
				var m := (_pos(t, u) + _pos(t, v)) * 0.5
				var hm := t.plan_height_at(m.x, m.y)
				g = maxf(absf(hm - hu), absf(hv - hm)) / (run * 0.5)
			if g > steep:
				continue
			var c: float = cost[u] + run * (1.0 + 2.0 * g)
			if c < float(cost.get(v, 1e18)):
				cost[v] = c
				prev[v] = u
				_push(heap, c + Vector2(v - to).length() * t.cell * 1.3, v)
	return []

## Weg von `a` nach `b` (Punkte alle STEP m) oder leer.
static func _route(t: HeightField, a: Dictionary, b: Dictionary, sites: Array, cache: Dictionary) -> PackedVector2Array:
	var pa := _xz(a)
	var pb := _xz(b)
	var dir := (pb - pa).normalized()
	var blocks: Array = []
	for s: Dictionary in sites:
		var c := _xz(s)
		if Geometry2D.get_closest_point_to_segment(c, pa, pb).distance_to(c) < 900.0:
			blocks.append(Vector3(c.x, radius_of(s), c.y))
	var open := {}
	var ia: Variant = _end_cell(t, cache, open, blocks, pa, radius_of(a), pa + dir * (radius_of(a) + 1.0))
	var ib: Variant = _end_cell(t, cache, open, blocks, pb, radius_of(b), pb - dir * (radius_of(b) + 1.0))
	if ia == null or ib == null:
		_count("ende_gesperrt")
		return PackedVector2Array()
	var ids := _search(t, cache, open, blocks, ia, ib)
	if ids.size() < 3 or ids.size() * t.cell > pa.distance_to(pb) * 3.0:   # kein Pfad oder ein zu grosser Umweg
		_count("kein_weg" if ids.size() < 3 else "umweg")
		return PackedVector2Array()
	var raw := PackedVector2Array()
	for id in ids:
		raw.append(_pos(t, id))
	var pts := PackedVector2Array([raw[0]])
	for i in range(1, raw.size()):   # Ecken bleiben erhalten: jeder Schritt liegt auf genau einer Kante
		var m := maxi(int(ceil(raw[i - 1].distance_to(raw[i]) / STEP)), 1)
		for k in range(1, m + 1):
			pts.append(raw[i - 1].lerp(raw[i], float(k) / m))
	# Nachpruefung am echten Gelaende: Steigung, Wasser, Mauern
	var limit := tan(deg_to_rad(SLOPE_MAX - 1.0))
	var prev := t.plan_height_at(pts[0].x, pts[0].y)
	for i in range(1, pts.size()):
		var y := t.plan_height_at(pts[i].x, pts[i].y)
		if absf(y - prev) > limit * pts[i].distance_to(pts[i - 1]) or y - t.water_surface_at(pts[i].x, pts[i].y) < 0.3:
			_count("steil_fein")
			return PackedVector2Array()
		prev = y
		for s: Dictionary in sites:
			if pts[i].distance_squared_to(_xz(s)) < (radius_of(s) - 1.5) * (radius_of(s) - 1.5):
				_count("mauer")
				return PackedVector2Array()
	return pts

## 2-m-Zellen, auf denen nichts waechst (Gras, Baeume, Felsen, Buesche, Blumen): Vector2i -> true.
static func clear_cells(paths: Array) -> Dictionary:
	var out := {}
	var reach := int(ceil(CLEAR_R / CLEAR_CELL))
	for p: Dictionary in paths:
		for q: Vector2 in p["points"]:
			var c := Vector2i(floori(q.x / CLEAR_CELL), floori(q.y / CLEAR_CELL))
			for dy in range(-reach, reach + 1):
				for dx in range(-reach, reach + 1):
					var k := c + Vector2i(dx, dy)
					if (Vector2(k) + Vector2(0.5, 0.5)).distance_to(q / CLEAR_CELL) * CLEAR_CELL <= CLEAR_R:
						out[k] = true
	return out

## Hoehe des gezeichneten Gelaendenetzes (Stufe 0: Dreiecke p-q-r und q-s-r je Zelle).
static func mesh_height(t: HeightField, x: float, z: float) -> float:
	var n := t.config.resolution
	var fx := x / t.cell + n * 0.5
	var fz := z / t.cell + n * 0.5
	var i := floori(fx)
	var j := floori(fz)
	var tx := fx - i
	var tz := fz - j
	var x0 := (i - n * 0.5) * t.cell
	var z0 := (j - n * 0.5) * t.cell
	var q := t.plan_height_at(x0 + t.cell, z0)
	var r := t.plan_height_at(x0, z0 + t.cell)
	if tx + tz <= 1.0:
		var p := t.plan_height_at(x0, z0)
		return p + (q - p) * tx + (r - p) * tz
	var s := t.plan_height_at(x0 + t.cell, z0 + t.cell)
	return s + (r - s) * (1.0 - tx) + (q - s) * (1.0 - tz)

## Ein Band je Stueck Punktfolge (mindestens 2 Punkte), Vertexfarben braun; Ursprung `origin`.
static func build_mesh(chunks: Array, t: HeightField, origin: Vector3) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for pts: PackedVector2Array in chunks:
		var base := verts.size()
		for i in pts.size():
			var fw := (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var side := Vector2(-fw.y, fw.x)
			var rnd := float(absi(hash(Vector2i((pts[i] * 4.0).round()))) % 1000) / 1000.0   # Rand und Ton unregelmaessig, aber gleich bei jedem Aufbau
			var w := WIDTH * 0.5 * (0.85 + 0.3 * rnd)
			for k in 3:
				var p := pts[i] + side * w * float(k - 1)
				verts.append(Vector3(p.x, mesh_height(t, p.x, p.y) + LIFT, p.y) - origin)
				norms.append(Vector3.UP)
				var tone := 0.7 + 0.6 * float(absi(hash(Vector3i(k, roundi(pts[i].x * 3.0), roundi(pts[i].y * 3.0)))) % 1000) / 1000.0   # gefleckt
				cols.append(Color(0.095, 0.062, 0.030) * tone if k == 1 else Color(0.070, 0.062, 0.022) * tone)   # linear: festgetretene Erde, Rand dunkler
		for i in pts.size() - 1:
			var a := base + i * 3
			for k in 2:
				idx.append_array([a + k, a + k + 3, a + k + 1, a + k + 1, a + k + 3, a + k + 4])   # von oben im Uhrzeigersinn = Vorderseite
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	if not idx.is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
