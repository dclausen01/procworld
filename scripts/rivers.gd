class_name Rivers
extends RefCounted

## T380: Fluesse, rein aus Gelaende und Seen abgeleitet (nichts im Spielstand, deterministisch).
## derive() findet die Verlaeufe, build() macht daraus die Rinne: HeightField.height_at/water_surface_at fragen carve()/water_at(),
## TerrainChunks verfeinert die Zellen aus `cells`, mesh_node() liefert die Wasserflaeche.
## Je See wird vom Seerand aus immer die niedrigste Randzelle zuerst betreten (so laeuft Wasser ueber), bis Meer, ein tieferer See oder ein
## schon vorhandener Fluss erreicht ist. Der Wasserspiegel entlang des Wegs faellt nie wieder an: er bleibt unter dem Gelaende bzw. beim
## bisherigen Wert (dann muss die Rinne tiefer einschneiden, "cut").
## Je Fluss: {lake, points: PackedVector2Array (x, z), levels: PackedFloat32Array, end: &"sea" | &"lake" | &"river", length (m), cut (m)}
const MAX_LENGTH := 1500.0
const MAX_CUT := 4.0          ## tiefer eingeschnitten waere eine Schlucht: dann kein Fluss aus diesem See
const BELOW := 0.1            ## Wasserspiegel so weit unter dem Gelaende
const MAX_VISITS := 20000     ## Abbruch der Suche je See (gefundene Wege brauchen wenige Tausend)

# Querschnitt (Abstand d von der Mittellinie): Sohle bis BED_HALF, dann Anstieg zum Wasserrand bei WET_HALF, darueber Boeschung mit BANK_SLOPE
const DEPTH := 0.6            ## Sohle so weit unter dem Wasserspiegel
const BED_HALF := 0.5
const WET_HALF := 1.1         ## Wasserbreite 2,2 m (T417: vorher 3,1 m; Quellbaeche 1,5-2,5 m, Fluesse 2-4 m)
const BANK_SLOPE := 0.75      ## 37 Grad
const REACH := 5.4            ## weiter weg bleibt das Gelaende unberuehrt
const BLEND := 1.0            ## auf den letzten Metern zurueck zum Gelaende
const CUT_LIMIT := 2.5        ## tiefer eingeschnitten (nach dem Glaetten): Fluss entfaellt
const STEP := 1.5             ## Stuetzpunkte der Mittellinie
const MIN_LENGTH := 40.0      ## kuerzere Rinnen wirken wie Pfuetzengraeben
const MAX_RIVERS := 15        ## je Segment, die laengsten (T417: vorher 8 - in der kleinen Welt der einzige Deckel, 27 Seen und nur 8 Fluesse)
const AVOID_R := 12.0         ## Abstand zu Ruinen und Startpunkt
const FALL_R := 7.5           ## Abstand zu Zufluss und Oberkante eines Wasserfalls (REACH + Rinnenbreite)
const BUCKET := 8.0
# T381: Becken am Fuss jedes Wasserfalls - eine ebene Stufe im Hang (bergseits ausgehoben, talseits aufgeschuettet), von dort ein Bach
const POOL_WET := 2.4         ## Wasserradius (T417: vorher 1,9; Tuempel 2-3 m)
const POOL_LIP := 0.5         ## Breite der Lippe um das Wasser
const POOL_LIP_H := 0.2       ## ihre Hoehe ueber dem Wasser
const POOL_SLOPE := 1.0       ## 45 Grad zurueck zum Gelaende
const POOL_REACH := 9.0
const POOL_RAISE_CELLS := 1.0 ## T475: hoechstens so viele Gitterzellen (3,7 m) schuettet ein Becken auf (vorher bis 27 m am Steilhang: Spiesse und Loecher)
const FALL_DROP_MAX := 7.9   ## T475: so weit unter der Oberkante darf ein abgesenktes Becken hoechstens liegen
const OUTLET_CUT := 6.0       ## der Bach vom Becken muss sein: er darf tiefer einschneiden
const SUB := 4                ## Unterteilung einer Gelaendezelle an der Rinne (3,7 m -> 0,92 m)

## T417: Zaehler, warum Flussversuche verworfen wurden (Pruefung/Messung); wird je build() nicht geleert
static var rejected := {}

static func _no(reason: String) -> bool:
	rejected[reason] = int(rejected.get(reason, 0)) + 1
	return false

var list: Array[Dictionary] = []   ## {lake, points, levels, end, length, cut} - Stuetzpunkte alle STEP m
var cells := {}                    ## Gitterzelle (j * n + i) -> true: im Netz verfeinern
var _blocks := {}                  ## grosse Welten: schon gerechnete Hoehenbloecke
var _falls: Array = []             ## Punkte, an denen die Wasserfaelle das Gelaende brauchen
var pools: Array[Dictionary] = []  ## T381: {pos: Vector2, level, edge: Vector2 (Oberkante des Falls), outlet: bool}
var ponds: Ponds                   ## T547: Tuempel des Inseltyps (IslandShapes) oder null
var _seg := PackedFloat32Array()   ## je Abschnitt: ax, az, bx, bz, Spiegel a, Spiegel b
var _buckets := {}                 ## Vector2i -> PackedInt32Array (Abschnitte in Reichweite)
var _cell := 0.0
var _n := 0

const BLOCK_BITS := 4   ## grosse Welten: Hoehen in Bloecken zu 16 x 16 Gitterpunkten
const BLOCK := 1 << BLOCK_BITS

## Gitterhoehe. Grosse Welten rechnen nur die Bloecke, die wirklich gefragt werden: eine ganze Hoehenkachel (65 x 65, rund 8 ms) je beruehrter
## Stelle kostete 90-160 ms, die Wegsuche braucht davon nur einen schmalen Streifen. Gleiche Werte wie in der Kachel (float32).
static func _h(f: HeightField, i: int, j: int, blocks: Dictionary) -> float:
	if not f.lazy:
		return f.heights[j * f.config.resolution + i]
	var key := ((j >> BLOCK_BITS) << 16) | (i >> BLOCK_BITS)
	var t: Variant = blocks.get(key)
	if t == null:
		var fresh := PackedFloat32Array()
		fresh.resize(BLOCK * BLOCK)
		var i0 := (i >> BLOCK_BITS) << BLOCK_BITS
		var j0 := (j >> BLOCK_BITS) << BLOCK_BITS
		for b in BLOCK:
			for a in BLOCK:
				fresh[(b << BLOCK_BITS) | a] = f._lazy_sample(i0 + a, j0 + b)
		blocks[key] = fresh
		t = fresh
	return (t as PackedFloat32Array)[((j & (BLOCK - 1)) << BLOCK_BITS) | (i & (BLOCK - 1))]

## Wie HeightField.base_height_at, in grossen Welten aber aus denselben Bloecken (sonst wuerden doch wieder ganze Kacheln gerechnet).
func _base(f: HeightField, x: float, z: float) -> float:
	if not f.lazy:
		return f.base_height_at(x, z)
	var n := f.config.resolution
	var fx := x / f.cell + n * 0.5
	var fz := z / f.cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	return lerp(lerp(_h(f, i, j, _blocks), _h(f, i + 1, j, _blocks), tx), lerp(_h(f, i, j + 1, _blocks), _h(f, i + 1, j + 1, _blocks), tx), tz)

static func _push(heap: Array, item: Array) -> void:
	heap.append(item)
	var k := heap.size() - 1
	while k > 0:
		var p := (k - 1) / 2
		if heap[p][0] <= heap[k][0]:
			break
		var t: Array = heap[p]
		heap[p] = heap[k]
		heap[k] = t
		k = p

static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	if heap.is_empty():
		return top
	heap[0] = last
	var k := 0
	while true:
		var a := 2 * k + 1
		if a >= heap.size():
			break
		if a + 1 < heap.size() and heap[a + 1][0] < heap[a][0]:
			a += 1
		if heap[k][0] <= heap[a][0]:
			break
		var t: Array = heap[a]
		heap[a] = heap[k]
		heap[k] = t
		k = a
	return top

static func derive(f: HeightField, tiles: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lm := f.lake_map
	if lm == null:
		return out
	var used := {}   # Zelle -> Wasserspiegel eines schon vorhandenen Flusses
	var order := range(lm.lakes.size())
	var ids: Array = Array(order)
	ids.sort_custom(func(a: int, b: int) -> bool: return lm.lakes[a]["level"] > lm.lakes[b]["level"] or (lm.lakes[a]["level"] == lm.lakes[b]["level"] and a < b))
	for id: int in ids:
		var r := _trace(f, PackedInt32Array(lm.lakes[id]["cells"]), float(lm.lakes[id]["level"]), id, used, tiles, MAX_CUT)
		if r.is_empty():
			continue
		var cells: PackedInt32Array = r["cells"]
		var lv: PackedFloat32Array = r["levels"]
		for k in cells.size():
			used[cells[k]] = lv[k]
		r.erase("cells")
		out.append(r)
	return out

static func _trace(f: HeightField, seeds: PackedInt32Array, level: float, id: int, used: Dictionary, tiles: Dictionary, max_cut: float) -> Dictionary:
	var lm := f.lake_map
	var n := f.config.resolution
	var parent := {}
	var dist := {}
	var heap: Array = []
	for c: int in seeds:
		parent[c] = -1
		dist[c] = 0.0
		_push(heap, [level, c])
	var goal := -1
	var kind: StringName = &""
	var end_level := 0.0
	var visits := 0
	while not heap.is_empty() and visits < MAX_VISITS:
		var c: int = _pop(heap)[1]
		visits += 1
		var i := c % n
		var j := c / n
		if parent[c] >= 0:
			if _h(f, i, j, tiles) <= f.water_level:
				goal = c
				kind = &"sea"
				end_level = f.water_level
				break
			var other := lm.id_at(i, j)
			if other >= 0 and other != id and float(lm.lakes[other]["level"]) < level - 0.05:
				goal = c
				kind = &"lake"
				end_level = float(lm.lakes[other]["level"])
				break
			if used.has(c) and float(used[c]) < level - 0.05:
				goal = c
				kind = &"river"
				end_level = float(used[c])
				break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var a := i + d.x
			var b := j + d.y
			if a < 1 or b < 1 or a >= n - 1 or b >= n - 1:
				continue
			var q := b * n + a
			if parent.has(q):
				continue
			var len: float = dist[c] + f.cell * Vector2(d).length()
			if len > MAX_LENGTH:
				continue
			parent[q] = c
			dist[q] = len
			_push(heap, [_h(f, a, b, tiles), q])
	if goal < 0:
		return {}
	var cells := PackedInt32Array()
	var c2 := goal
	while c2 >= 0:
		cells.append(c2)
		c2 = parent[c2]
	cells.reverse()
	var pts := PackedVector2Array()
	var levels := PackedFloat32Array()
	var w := level
	var cut := 0.0
	for k in cells.size():
		var c := cells[k]
		var h := _h(f, c % n, c / n, tiles)
		if k > 0:
			w = maxf(end_level, minf(w, h - BELOW))
		if k == cells.size() - 1:
			w = end_level
		if k > 0 and k < cells.size() - 1:
			cut = maxf(cut, h - w)
		pts.append(Vector2((c % n - n * 0.5) * f.cell, (c / n - n * 0.5) * f.cell))
		levels.append(w)
	if cut > max_cut or cells.size() < (3 if id >= 0 else 2):   # ein Bach vom Becken darf sehr kurz sein
		return {}
	return {"lake": id, "points": pts, "levels": levels, "end": kind, "length": dist[goal], "cut": cut, "cells": cells}

# ---------------------------------------------------------------- Rinne

## Fluesse eines Hoehenfelds (braucht die Seen). `avoid`: Punkte (x, z), die kein Fluss streifen darf. null: keiner.
static func build(f: HeightField, avoid: Array, pond_block := {}) -> Rivers:
	var net := Rivers.new()
	var raw := derive(f, net._blocks)
	raw.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["length"] > b["length"] or (a["length"] == b["length"] and a["lake"] < b["lake"]))
	var keep_off: Array = avoid.duplicate()
	keep_off.append(f.find_spawn())
	# Zufluss und Oberkante der Wasserfaelle (T351/T365) liegen auf dem Gelaende: dort wird nichts ausgehoben
	for fall: Dictionary in f.lake_map.falls:
		net._falls.append(fall["edge"])
		net._falls.append_array(Array(fall.get("inflow", PackedVector2Array())))
	net._cell = f.cell
	net._n = f.config.resolution
	net._add_pools(f)   # T381
	# Erst die Fluesse mit eigenem Ziel (Meer, See), dann Zuflusse: die muessen einen schon angelegten Fluss treffen.
	for pass_i in 2:
		for r: Dictionary in raw:
			if net.list.size() - net.outlets() >= MAX_RIVERS:
				_no("deckel_8")
				break
			if (r["end"] == &"river") != (pass_i == 1):
				continue
			if float(r["length"]) < MIN_LENGTH:
				_no("zu_kurz")
				continue
			net._add(f, r, keep_off)
	if net.list.size() == net.outlets():   # Segment mit Seen, aber nur kurzen Wegen: lieber ein kurzer Fluss als keiner
		for r: Dictionary in raw:
			if r["end"] != &"river" and net._add(f, r, keep_off):
				break
	var count: Vector2i = IslandShapes.of(f.config).get("ponds", Vector2i.ZERO)
	if count.y > 0:   # T547
		net.ponds = Ponds.make(f, net, avoid, count, pond_block)
		for p in net.ponds.list:
			net._mark(p["pos"] - Vector2.ONE * float(p["reach"]), p["pos"] + Vector2.ONE * float(p["reach"]))
	return net if not net.list.is_empty() or not net.pools.is_empty() or net.ponds != null else null

func outlets() -> int:
	return list.filter(func(r): return int(r["lake"]) < 0).size()

## T381: je Wasserfall, der nicht schon in tiefes Wasser faellt, ein Becken am Fuss und ein Bach talwaerts.
func _add_pools(f: HeightField) -> void:
	var n := f.config.resolution
	for fall: Dictionary in f.lake_map.falls:
		var foot: Vector2 = fall["foot"]
		if f.standing_water_at(foot.x, foot.y) - _base(f, foot.x, foot.y) >= 0.35:
			continue
		var level := _base(f, foot.x, foot.y)
		var lowest := minf(level, float(fall["top"]) - FALL_DROP_MAX)   # tiefer nicht: der Fall (Quellen: 3-8 m) soll nicht laenger werden
		for k in 16:   # T475: am Steilhang liegt das Becken tiefer, statt talseits aufgetuermt zu werden
			var rp := foot + Vector2.from_angle(k * TAU / 16.0) * POOL_WET
			level = minf(level, _base(f, rp.x, rp.y) + POOL_RAISE_CELLS * _cell - POOL_LIP_H)
		level = maxf(level, lowest)
		var pool := {"pos": foot, "level": level, "edge": fall["edge"], "outlet": false}
		pools.append(pool)
		_mark(foot - Vector2.ONE * POOL_REACH, foot + Vector2.ONE * POOL_REACH)
		var cell := clampi(roundi(foot.y / f.cell + n * 0.5), 1, n - 2) * n + clampi(roundi(foot.x / f.cell + n * 0.5), 1, n - 2)
		var r := _trace(f, PackedInt32Array([cell]), level, -1, {}, _blocks, 1e9)
		if r.is_empty():
			continue
		var way: PackedVector2Array = r["points"]
		way[0] = foot
		r["points"] = way
		pool["outlet"] = _add(f, r, [])

## Gelaendezellen im Rechteck zum Verfeinern vormerken.
func _mark(lo: Vector2, hi: Vector2) -> void:
	for j in range(floori(lo.y / _cell + _n * 0.5), floori(hi.y / _cell + _n * 0.5) + 1):
		for i in range(floori(lo.x / _cell + _n * 0.5), floori(hi.x / _cell + _n * 0.5) + 1):
			if i >= 0 and j >= 0 and i < _n - 1 and j < _n - 1:
				cells[j * _n + i] = true

## T381: Gelaendehoehe `h` an (x, z) mit Becken.
func _carve_pools(x: float, z: float, h: float) -> float:
	var roof := h + POOL_RAISE_CELLS * _cell   # T475: bezogen auf den Grund - ueberlappende Becken stapeln sich nicht
	for pool: Dictionary in pools:
		var c: Vector2 = pool["pos"]
		var dx := x - c.x
		var dz := z - c.y
		var d2 := dx * dx + dz * dz
		if d2 >= POOL_REACH * POOL_REACH:
			continue
		var d := sqrt(d2)
		var level: float = pool["level"]
		if d <= POOL_WET:
			return minf(level - DEPTH * minf((POOL_WET - d) / 0.8, 1.0), roof)   # T475: auch die Sohle wird nicht aufgetuermt
		var rim := POOL_WET + POOL_LIP
		var lip := level + POOL_LIP_H * minf((d - POOL_WET) / POOL_LIP, 1.0)
		var spread := maxf(d - rim, 0.0) * POOL_SLOPE
		var out := clampf(h, lip - spread, lip + spread)
		if Vector2(x, z).distance_to(pool["edge"]) < 2.0:
			out = maxf(out, h)   # unter der Oberkante des Falls nichts wegnehmen (Seerand)
		if d > POOL_REACH - 1.0:
			out = lerpf(out, h, d - POOL_REACH + 1.0)
		h = minf(out, roof)
	return h

## T381: Wasserspiegel eines Beckens an (x, z) oder -INF.
func pool_at(x: float, z: float) -> float:
	for pool: Dictionary in pools:
		if Vector2(x, z).distance_squared_to(pool["pos"]) <= POOL_WET * POOL_WET:
			return pool["level"]
	return -INF

## Liegt (x, z) im Wasserbett (Fluss oder Becken)? Dort wird nicht gebaut.
func wet(x: float, z: float) -> bool:
	return water_at(x, z) > -INF

## T417 A: seitliche Schwingung der Mittellinie (Schlangenlinien). Amplitude 1,5-3,0 m, Wellenlaenge 40-80 m, beides mit der Steilheit (Gefaelle der Strecke):
## flach = weit (3,0 m / 80 m), steil >= 25 % = eng (1,5 m / 40 m). Anfang und Ende bleiben fest (Taper ueber MEANDER_TAPER m): der Fluss beginnt am See und
## muendet unveraendert. Die Wasserspiegel werden danach aus dem Gelaende unter der verschobenen Linie gelegt und fallen nie (siehe _add): bergab bleibt Pflicht.
const MEANDER_TAPER := 14.0
const MEANDER_A := Vector2(1.5, 3.0)    ## Amplitude steil / flach
const MEANDER_L := Vector2(40.0, 80.0)  ## Wellenlaenge steil / flach
const MEANDER_STEEP := 0.25             ## Gefaelle (Hoehe je Meter), ab dem es "steil" ist

static func meander(pts: PackedVector2Array, drop: float) -> PackedVector2Array:
	if pts.size() < 4:
		return pts
	var total := 0.0
	for k in range(1, pts.size()):
		total += pts[k - 1].distance_to(pts[k])
	if total < 2.0 * MEANDER_TAPER + 10.0:
		return pts
	var t := clampf((drop / total) / MEANDER_STEEP, 0.0, 1.0)
	var amp := lerpf(MEANDER_A.y, MEANDER_A.x, t)
	var lam := lerpf(MEANDER_L.y, MEANDER_L.x, t)
	# feste Phase aus dem Anfangspunkt (deterministisch, je Fluss anders)
	var ph := fposmod(sin(pts[0].x * 12.9898 + pts[0].y * 78.233) * 43758.5453, 1.0) * TAU
	var out := PackedVector2Array()
	var s := 0.0
	for k in pts.size():
		if k > 0:
			s += pts[k - 1].distance_to(pts[k])
		var tang := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var side := Vector2(-tang.y, tang.x)
		var env := clampf(minf(s, total - s) / MEANDER_TAPER, 0.0, 1.0)
		env = env * env * (3.0 - 2.0 * env)
		out.append(pts[k] + side * (amp * env * sin(TAU * s / lam + ph)))
	return out

## Weg glaetten, Wasserspiegel legen, pruefen, uebernehmen.
func _add(f: HeightField, r: Dictionary, keep_off: Array) -> bool:
	var way: PackedVector2Array = r["points"]
	var pts := PackedVector2Array([way[0]])
	for k in range(1, way.size()):
		var steps := maxi(1, ceili(way[k - 1].distance_to(way[k]) / STEP))
		for q in range(1, steps + 1):
			pts.append(way[k - 1].lerp(way[k], float(q) / steps))
	for pass_i in 8:   # Ecken des Gitterwegs runden, Enden fest
		var sm := pts.duplicate()
		for k in range(1, pts.size() - 1):
			sm[k] = (pts[k - 1] + pts[k] * 2.0 + pts[k + 1]) * 0.25
		pts = sm
	var lake: int = r["lake"]
	var outlet := lake < 0   # T381: Bach aus einem Becken
	if not outlet:
		pts = meander(pts, float((r["levels"] as PackedFloat32Array)[0]) - float((r["levels"] as PackedFloat32Array)[(r["levels"] as PackedFloat32Array).size() - 1]))   # T417 A
	var start: float = (r["levels"] as PackedFloat32Array)[0] if outlet else float(f.lake_map.lakes[lake]["level"])
	var last: Vector2 = pts[pts.size() - 1]
	var end_level: float = (r["levels"] as PackedFloat32Array)[(r["levels"] as PackedFloat32Array).size() - 1]
	if r["end"] == &"river":
		end_level = water_at(last.x, last.y)   # Spiegel des Flusses, in den er muendet
		if end_level == -INF:
			return _no("muendung")
	if end_level > start - 0.02:
		return _no("kein_gefaelle")
	var dist := PackedFloat32Array()
	var s := 0.0
	for k in pts.size():
		if k > 0:
			s += pts[k - 1].distance_to(pts[k])
		dist.append(s)
	var levels := PackedFloat32Array()
	var w := start
	var in_source := true
	for k in pts.size():
		var p := pts[k]
		for a: Vector2 in keep_off:
			if p.distance_to(a) < AVOID_R:
				return _no("naehe_ruine_start")
		if not outlet:
			for a: Vector2 in _falls:
				if p.distance_to(a) < FALL_R:
					return _no("naehe_wasserfall")
		if in_source and (p.distance_to(pts[0]) > POOL_WET if outlet else f.lake_id_at(p.x, p.y) != lake):
			in_source = false
		if not in_source:
			var tang := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
			var side := Vector2(-tang.y, tang.x) * (WET_HALF + 0.4)
			var ground := minf(_base(f, p.x, p.y), minf(_base(f, p.x + side.x, p.y + side.y), _base(f, p.x - side.x, p.y - side.y)))
			w = minf(w, ground - BELOW)
		w = maxf(w, end_level)
		# auf den letzten Metern gleichmaessig zum Zielspiegel (keine Kante an der Muendung); s ist hier die Gesamtlaenge
		var rest := s - dist[k]
		levels.append(minf(w, end_level + rest * 0.35) if rest < 3.0 else w)
	var cut := 0.0
	for k in pts.size():
		var p := pts[k]
		if f.lake_id_at(p.x, p.y) < 0:
			cut = maxf(cut, _base(f, p.x, p.y) - levels[k])
	if not outlet and cut > CUT_LIMIT:
		return _no("einschnitt")
	if not outlet and _too_steep(f, pts, levels):
		return _no("zu_steil")
	list.append({"lake": lake, "points": pts, "levels": levels, "end": r["end"], "length": s, "cut": cut})
	for k in pts.size() - 1:
		_add_segment(pts[k], pts[k + 1], levels[k], levels[k + 1])
	return true

## Wird irgendwo die ausgehobene Boeschung steiler als 45 Grad? (Enge Kurve in einer Stromschnelle: dort springt der Spiegel quer.)
func _too_steep(f: HeightField, pts: PackedVector2Array, levels: PackedFloat32Array) -> bool:
	var probe := Rivers.new()
	probe._cell = _cell
	probe._n = _n
	for k in pts.size() - 1:
		probe._add_segment(pts[k], pts[k + 1], levels[k], levels[k + 1], false)
	var last_k := pts.size() - 1
	for k in range(1, last_k):
		if levels[maxi(k - 3, 0)] - levels[mini(k + 3, last_k)] < 0.6:
			continue   # flache Strecke: quer kann der Spiegel nicht springen
		var before := (pts[k] - pts[maxi(k - 3, 0)]).normalized()
		if before.dot((pts[mini(k + 3, last_k)] - pts[k]).normalized()) > 0.999:
			continue   # schnurgerade Strecke (unter 2,5 Grad Richtungswechsel): ebenso
		if _base(f, pts[k].x, pts[k].y) <= levels[k] + 0.05 or f.lake_id_at(pts[k].x, pts[k].y) >= 0:
			continue
		var tang := (pts[k + 1] - pts[k - 1]).normalized()
		for sg: float in [-1.0, 1.0]:
			var side := Vector2(-tang.y, tang.x) * sg
			var last := INF
			for q in 8:   # vom Wasserrand 1,75 m nach aussen
				var at := pts[k] + side * (WET_HALF + q * 0.25)
				var base := _base(f, at.x, at.y)
				var h := probe.carve(at.x, at.y, base)
				if h < base - 0.01 and h - last > 0.25:
					return true
				last = h
	return false

func _add_segment(a: Vector2, b: Vector2, la: float, lb: float, mark_cells := true) -> void:
	var id := _seg.size() / 6
	_seg.append_array([a.x, a.y, b.x, b.y, la, lb])
	var lo := Vector2(minf(a.x, b.x) - REACH, minf(a.y, b.y) - REACH)
	var hi := Vector2(maxf(a.x, b.x) + REACH, maxf(a.y, b.y) + REACH)
	for bz in range(floori(lo.y / BUCKET), floori(hi.y / BUCKET) + 1):
		for bx in range(floori(lo.x / BUCKET), floori(hi.x / BUCKET) + 1):
			var key := Vector2i(bx, bz)
			var ids: PackedInt32Array = _buckets.get(key, PackedInt32Array())
			ids.append(id)
			_buckets[key] = ids
	if not mark_cells:
		return
	# Gelaendezellen, die die Rinne beruehren koennte
	for j in range(floori(lo.y / _cell + _n * 0.5), floori(hi.y / _cell + _n * 0.5) + 1):
		for i in range(floori(lo.x / _cell + _n * 0.5), floori(hi.x / _cell + _n * 0.5) + 1):
			if i < 0 or j < 0 or i >= _n - 1 or j >= _n - 1:
				continue
			var mid := Vector2((i + 0.5 - _n * 0.5) * _cell, (j + 0.5 - _n * 0.5) * _cell)
			if Geometry2D.get_closest_point_to_segment(mid, a, b).distance_to(mid) <= REACH + _cell * 0.75:
				cells[j * _n + i] = true

## Profilhoehe im Abstand d bei Wasserspiegel `level`.
static func profile(d: float, level: float) -> float:
	if d <= BED_HALF:
		return level - DEPTH
	if d <= WET_HALF:
		return level - DEPTH * (WET_HALF - d) / (WET_HALF - BED_HALF)
	return level + (d - WET_HALF) * BANK_SLOPE

## Gelaendehoehe `h` an (x, z) mit Rinne (nur absenken). Massgeblich ist der naechste Abschnitt: sonst hoehlt ein tiefer liegender
## Abschnitt weiter flussabwaerts den oberen mit aus.
func carve(x: float, z: float, h: float) -> float:
	if not pools.is_empty():
		h = _carve_pools(x, z, h)
	if ponds != null:
		h = ponds.carve(x, z, h)
	var q := nearest(x, z)
	if q.x >= REACH:
		return h
	var p := profile(q.x, q.y)
	if p >= h:
		return h
	return lerpf(p, h, (q.x - REACH + BLEND) / BLEND) if q.x > REACH - BLEND else p

## [Abstand zur naechsten Mittellinie, Wasserspiegel dort]; [INF, -INF] ausser Reichweite.
func nearest(x: float, z: float) -> Vector2:
	var best := Vector2(INF, -INF)
	var ids: Variant = _buckets.get(Vector2i(floori(x / BUCKET), floori(z / BUCKET)))
	if ids == null:
		return best
	for id: int in ids:
		var o := id * 6
		var ax := _seg[o]
		var az := _seg[o + 1]
		var dx := _seg[o + 2] - ax
		var dz := _seg[o + 3] - az
		var t := clampf(((x - ax) * dx + (z - az) * dz) / maxf(dx * dx + dz * dz, 1e-6), 0.0, 1.0)
		var d := Vector2(x - ax - dx * t, z - az - dz * t).length()
		if d < best.x:
			best = Vector2(d, lerpf(_seg[o + 4], _seg[o + 5], t))
	return best

## Wasserspiegel des Flusses an (x, z) oder -INF.
func water_at(x: float, z: float) -> float:
	var q := nearest(x, z)
	var river := q.y if q.x <= WET_HALF else -INF
	if ponds != null:
		river = maxf(river, ponds.water_at(x, z))
	if pools.is_empty():
		return river
	var pool := pool_at(x, z)
	return pool if pool > -INF else river

# ---------------------------------------------------------------- Wasserflaeche

const NODE_NAME := "Rivers"
const COLS := 5

## Netz aller Fluesse (je Fluss ein Band "River<n>"; UV.x quer 0..1, UV.y Meter in Fliessrichtung). Im offenen See/Meer endet das Band.
func mesh_node(f: HeightField) -> Node3D:
	var node := Node3D.new()
	node.name = NODE_NAME
	node.add_to_group("river")
	for k in list.size():
		var r: Dictionary = list[k]
		var pts: PackedVector2Array = r["points"]
		var levels: PackedFloat32Array = r["levels"]
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var norms := PackedVector3Array()
		var idxs := PackedInt32Array()
		var s := 0.0
		var prev_ok := false
		for m in pts.size():
			if m > 0:
				s += pts[m - 1].distance_to(pts[m])
			var p := pts[m]
			var tang := (pts[mini(m + 1, pts.size() - 1)] - pts[maxi(m - 1, 0)]).normalized()
			var side := Vector2(-tang.y, tang.x) * (WET_HALF + 0.2)
			# unter einer stehenden Wasserflaeche gleicher Hoehe wird nichts gezeichnet (sonst flimmern beide)
			var ok := not (_base(f, p.x, p.y) < levels[m] - 0.15 and f.standing_water_at(p.x, p.y) >= levels[m] - 0.03)
			var base := verts.size()
			for c in COLS:
				var q := p + side * (2.0 * c / (COLS - 1) - 1.0)
				verts.append(Vector3(q.x, levels[m] - 0.01, q.y))
				uvs.append(Vector2(float(c) / (COLS - 1), s))
				norms.append(Vector3.UP)
			if m > 0 and (ok or prev_ok):
				for c in COLS - 1:
					var a := base - COLS + c
					var b := base + c
					idxs.append_array([a, b, a + 1, a + 1, b, b + 1])   # Vorderseite oben (Uhrzeigersinn)
			prev_ok = ok
		if idxs.is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = idxs
		TerrainChunks.clean_surface(arrays, "Fluss %d" % k)   # T475
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "River%d" % k
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
	for k in pools.size():
		node.add_child(_pool_mesh(k, f))
	return node


static var fit_pools := true   ## T442: nur fuer die Gegenprobe der Pruefung abschaltbar
const POOL_FIT := 0.10   ## T442: so weit darf der Beckenrand hoechstens ueber dem Tragenden liegen
## T442: Radius, bei dem das Ufer in Richtung `a` den Spiegel `y` erreicht (erster Punkt von innen mit Gelaende >= y - POOL_FIT), hoechstens POOL_WET + 0.1; 0 = kein Ufer.
func pool_edge_radius(f: HeightField, c: Vector2, a: float, y: float) -> float:
	var dir := Vector2(cos(a), sin(a))
	var r := 0.5
	while r <= POOL_WET + 0.1 + 0.001:
		var p := c + dir * r
		if f.plan_height_at(p.x, p.y) >= y - POOL_FIT:
			return r
		r += 0.05
	return 0.0

## T381: Wasserscheibe "Pool<n>"; UV.y waechst nach aussen, die Stroemung laeuft also vom Aufschlag zum Rand. Rand mit Schaumsaum aus dem Shader.
func _pool_mesh(k: int, f: HeightField = null) -> MeshInstance3D:
	var c: Vector2 = pools[k]["pos"]
	var y: float = pools[k]["level"] - 0.005
	var verts := PackedVector3Array([Vector3(c.x, y, c.y)])
	var uvs := PackedVector2Array([Vector2(0.5, 0.0)])
	var norms := PackedVector3Array([Vector3.UP])
	var idxs := PackedInt32Array()
	var segs := 28
	# T442: die Scheibe endet je Richtung dort, wo das Ufer die Oberflaeche erreicht (Gelaende >= Spiegel - POOL_FIT); wo kein Ufer steht (der Bach verlaesst das Becken,
	# oder der Hang faellt weg), wird nichts gezeichnet statt ueber den Hang zu ragen. Den Bach zeichnet sein eigenes Band.
	var edge_r := PackedFloat32Array()
	for q in segs:
		edge_r.append(POOL_WET + 0.1 if (f == null or not fit_pools) else pool_edge_radius(f, c, TAU * q / segs, y))
	for ring in range(1, 4):
		for q in segs:
			var a := TAU * q / segs
			var rr := edge_r[q] * ring / 3.0
			verts.append(Vector3(c.x + cos(a) * rr, y, c.y + sin(a) * rr))
			uvs.append(Vector2(0.5 if ring < 3 else 0.97, rr))
			norms.append(Vector3.UP)
	for q in segs:
		var q2 := (q + 1) % segs
		if edge_r[q] <= 0.0 or edge_r[q2] <= 0.0:
			continue   # kein Ufer in dieser Richtung: dort kein Wasser
		idxs.append_array([0, 1 + q, 1 + q2])
		for ring in 2:
			var i0 := 1 + ring * segs
			var o0 := i0 + segs
			idxs.append_array([i0 + q, o0 + q, i0 + q2, i0 + q2, o0 + q, o0 + q2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = idxs
	TerrainChunks.clean_surface(arrays, "Becken %d" % k)   # T475
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Pool%d" % k
	mi.mesh = mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
