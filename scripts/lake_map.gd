class_name LakeMap
extends RefCounted

## Hydrologie Stufe 1: Senken füllen (Priority-Flood) und Seen ableiten.
## Meer (Zellen <= Wasserstand) und Kartenrand gelten als Abfluss; alles
## andere, das sich unter seiner Überlaufhöhe füllt, ist ein Binnensee.

## Mindesttiefe, ab der eine Senke als See zählt (m) — filtert Rauschpfützen.
const MIN_DEPTH := 0.4
## Seen kleiner als das (m²) werden verworfen.
const MIN_AREA_M2 := 150.0

var n := 0
var cell := 0.0
## Gefüllte Oberfläche je Gitterpunkt (>= heights).
var filled := PackedFloat32Array()
## See-ID je Gitterpunkt, -1 = kein See.
var lake_id := PackedInt32Array()
## Je See: {level: float, cells: PackedInt32Array, area: float}
var lakes: Array[Dictionary] = []

## T351: Wasserfaelle, rein aus dem Gelaende abgeleitet (nichts im Spielstand). Je Eintrag (Weltkoordinaten des Hoehenfelds, m):
##   lake: int        See, aus dem das Wasser faellt
##   cell: int        Ueberlaufzelle (Gitterindex j*n+i) am Rand der Fuellflaeche des Sees
##   dir: Vector2i    Richtung des Abflusses (Gitter)
##   top: float       Oberkante = Seespiegel (level)
##   bottom: float    Sohle = Wasser- oder Gelaendehoehe am Fuss (Gitterwert; das Netz nimmt die Hoehenfeld-Abfrage)
##   drop: float      top - bottom (m)
##   angle: float     steilste Neigung innerhalb von FALL_CELLS Zellen (Grad)
##   edge: Vector2    Oberkante (x, z): Mitte der Kante zwischen Ueberlaufzelle und tieferem Nachbarn
##   foot: Vector2    Fuss (x, z): Mitte der Zelle mit dem groessten Hoehenunterschied
##   inflow: PackedVector2Array  T365: Weg der Rinne (x, z) vom offenen Seewasser bis zur Ueberlaufzelle; leer = keine Rinne (Band wie T351)
##   inflow_len: float           T365: Strecke offenes Wasser -> Ueberlaufpunkt edge (m), -1 = keine Rinne
## Regel (Ticket T351, Korrektur 07.12.): Absturz >= 2,5 m und Neigung >= 40 Grad ODER Absturz >= 4 m und Neigung >= 25 Grad, gemessen innerhalb von
## FALL_CELLS Zellen hinter dem Ueberlauf. Hoechstens FALL_MAX je See (die tiefsten), mindestens FALL_SPACING Zellen voneinander entfernt.
const FALL_CELLS := 3
## T417: Schwelle gesenkt - frueher 2,5 m/40 Grad oder 4 m/25 Grad, jetzt ab 1,2 m Absturz UND 20 Grad (hoehere Faelle fallen dadurch nicht heraus)
const FALL_DROP := 2.5
const FALL_ANGLE := 40.0
const FALL_DROP_HIGH := 4.0
const FALL_ANGLE_HIGH := 25.0
## T417 (Entscheidung Dennis): Kaskade = kleiner Ueberlauf, kein Fall: 1,2 bis unter 2,5 m (oder ein Ueberlauf >= 2,5 m, der nicht steil genug fuer einen Fall ist) bei >= 20 Grad.
## Ohne Becken, ohne Gischt, ohne Zulaufrinne, ohne Bach; Ableitung wie die Faelle, eigene Liste.
const CASCADE_DROP := 1.2
const CASCADE_ANGLE := 20.0
const FALL_MAX := 2
const FALL_SPACING := 3
## T365: Rinne nur, wenn offenes Wasser (Seezelle, Tiefe >= MIN_DEPTH) hoechstens INFLOW_MAX_M vom Ueberlaufpunkt entfernt ist und dort mindestens
## INFLOW_MIN_CELLS Seezellen (3 x 3 um die Zielzelle) liegen.
const INFLOW_MAX_M := 12.0
const INFLOW_MIN_CELLS := 2
var falls: Array[Dictionary] = []
var cascades: Array[Dictionary] = []   ## T417
var water_level := 0.0

func compute(heights: PackedFloat32Array, size: int, cell_m: float, water_level_m: float) -> void:
	n = size
	cell = cell_m
	water_level = water_level_m
	_fill(heights, water_level_m)
	_label(heights, water_level_m)
	_find_falls(heights)
	_find_springs(heights)

## T371: Nachschlagen je Gitterpunkt (WindowLakes haelt nur Ausschnitte und ueberschreibt beides).
func id_at(i: int, j: int) -> int:
	return lake_id[j * n + i]

func filled_at(i: int, j: int) -> float:
	return filled[j * n + i]

## T442 (Nachtrag): Ein Fall (Ueberlauf, Kaskade, Quelle) beginnt nur an einer Kante, die TRAEGT: links, rechts und hinten (SUPPORT_REACH vom Mittelpunkt der Kante) steht
## Gelaende (im See: Seespiegel) mindestens SUPPORT_TOL unter der Wasserkante oder hoeher; nach vorn darf es fallen. Sonst gibt es dort keinen Fall (lieber weniger
## Faelle als einer, der frei im Himmel haengt). Ausschalten nur fuer die Gegenprobe der Pruefung.
static var require_support := true
const SUPPORT_TOL := 0.15
const SUPPORT_REACH := 1.0

## Tragende Hoehe an (x, z): Gelaende bilinear (wie HeightField.base_height_at), im See (naechster Gitterpunkt gehoert zu einem See) mindestens der Seespiegel.
func carry_at(heights: PackedFloat32Array, x: float, z: float) -> float:
	var fx := x / cell + n * 0.5
	var fz := z / cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	var g := lerpf(lerpf(heights[j * n + i], heights[j * n + i + 1], tx), lerpf(heights[(j + 1) * n + i], heights[(j + 1) * n + i + 1], tx), tz)
	var ni := clampi(roundi(fx), 0, n - 1)
	var nj := clampi(roundi(fz), 0, n - 1)
	var id := lake_id[nj * n + ni]
	if id >= 0:
		g = maxf(g, float(lakes[id]["level"]))
	return g

## Kante des Kandidaten o (dir, cell, top): links/rechts/hinten tragend? Kandidat ohne Kantenpunkt wird aus Zelle und Richtung abgeleitet.
func carried(o: Dictionary, heights: PackedFloat32Array) -> bool:
	if not require_support:
		return true
	var d := Vector2(o["dir"])
	var ci: int = o["cell"]
	var e := Vector2(((ci % n) + d.x * 0.5 - n * 0.5) * cell, ((ci / n) + d.y * 0.5 - n * 0.5) * cell)
	var perp := Vector2(-d.y, d.x)
	var top: float = o["top"]
	for q: Vector2 in [e + perp * SUPPORT_REACH, e - perp * SUPPORT_REACH, e - d * SUPPORT_REACH]:
		if carry_at(heights, q.x, q.y) < top - SUPPORT_TOL:
			return false
	return true

## Wasser- oder Gelaendehoehe einer Zelle: Seespiegel in Seen, sonst Gelaende, mindestens der Meeresspiegel.
func surface_of(idx: int, heights: PackedFloat32Array) -> float:
	var id := lake_id[idx]
	if id >= 0:
		return float(lakes[id]["level"])
	return maxf(heights[idx], water_level)

static func is_fall(drop: float, angle: float) -> bool:
	return (drop >= FALL_DROP and angle >= FALL_ANGLE) or (drop >= FALL_DROP_HIGH and angle >= FALL_ANGLE_HIGH)

## Alle Ueberlaeufe aller Seen (auch die zu flachen): [{lake, cell, dir, k, top, bottom, drop, angle}]. Fuellflaeche = Seezellen plus angrenzende
## Zellen mit filled == level (flacher Uferrand bis zur Schwelle); Ueberlauf = Zelle der Fuellflaeche mit einem tieferen Nachbarn.
func overflows(heights: PackedFloat32Array) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in lakes.size():
		var level: float = lakes[id]["level"]
		var seen := {}
		var stack: Array = Array(lakes[id]["cells"])
		for c in stack:
			seen[c] = true
		while not stack.is_empty():
			var c: int = stack.pop_back()
			var i := c % n
			var j := c / n
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ni := i + d.x
				var nj := j + d.y
				if ni < 0 or nj < 0 or ni >= n or nj >= n:
					continue
				var q := nj * n + ni
				if seen.has(q):
					continue
				if absf(filled[q] - level) < 0.001:
					seen[q] = true
					stack.append(q)
					continue
				if filled[q] > level:
					continue
				var drop := 0.0
				var ang := 0.0
				var kmax := 1
				var bottom := level
				for k in range(1, FALL_CELLS + 1):
					var qi := i + d.x * k
					var qj := j + d.y * k
					if qi < 0 or qj < 0 or qi >= n or qj >= n:
						break
					var dd := level - surface_of(qj * n + qi, heights)
					if dd > drop:
						drop = dd
						kmax = k
						bottom = level - dd
					ang = maxf(ang, rad_to_deg(atan2(dd, k * cell)))
				out.append({"lake": id, "cell": c, "dir": d, "k": kmax, "top": level, "bottom": bottom, "drop": drop, "angle": ang})
	return out

func _find_falls(heights: PackedFloat32Array) -> void:
	falls.clear()
	var by_lake := {}
	var ov := overflows(heights)   # einmal rechnen: Faelle und Kaskaden (T417)
	for o in ov:
		if is_fall(o["drop"], o["angle"]):
			if not by_lake.has(o["lake"]):
				by_lake[o["lake"]] = []
			(by_lake[o["lake"]] as Array).append(o)
	var ids := by_lake.keys()
	ids.sort()
	for id: int in ids:
		var cands: Array = by_lake[id]
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["drop"] > b["drop"] or (a["drop"] == b["drop"] and a["cell"] < b["cell"]))
		var chosen: Array[Dictionary] = []
		for o: Dictionary in cands:
			if chosen.size() >= FALL_MAX:
				break
			var ci: int = o["cell"]
			var far := true
			for c2: Dictionary in chosen:
				var cj: int = c2["cell"]
				if absi(ci % n - cj % n) + absi(ci / n - cj / n) < FALL_SPACING:
					far = false
			if not far or not carried(o, heights):   # T442: nur an tragender Kante
				continue
			var d: Vector2i = o["dir"]
			var k: int = o["k"]
			var i := ci % n
			var j := ci / n
			o["edge"] = Vector2((i + d.x * 0.5 - n * 0.5) * cell, (j + d.y * 0.5 - n * 0.5) * cell)
			o["foot"] = Vector2((i + d.x * k - n * 0.5) * cell, (j + d.y * k - n * 0.5) * cell)
			_find_inflow(o)
			chosen.append(o)
			falls.append(o)
	_find_cascades(heights, ov)

static func is_cascade(drop: float, angle: float) -> bool:
	return drop >= CASCADE_DROP and angle >= CASCADE_ANGLE and not is_fall(drop, angle)

## T417: Kaskaden - Ueberlaeufe, die fuer einen Fall zu klein oder zu flach sind. Hoechstens FALL_MAX je See, Abstand FALL_SPACING Zellen zu Faellen und
## zueinander; Fuss ueber dem Meer (mindestens 1 m Gelaende ueber dem Meeresspiegel).
func _find_cascades(heights: PackedFloat32Array, ov: Array[Dictionary]) -> void:
	cascades.clear()
	var by_lake := {}
	for o in ov:
		if is_cascade(o["drop"], o["angle"]):
			if not by_lake.has(o["lake"]):
				by_lake[o["lake"]] = []
			(by_lake[o["lake"]] as Array).append(o)
	var ids := by_lake.keys()
	ids.sort()
	for id: int in ids:
		var cands: Array = by_lake[id]
		cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["drop"] > b["drop"] or (a["drop"] == b["drop"] and a["cell"] < b["cell"]))
		var chosen: Array[Dictionary] = []
		for f: Dictionary in falls:
			if int(f["lake"]) == id:
				chosen.append(f)
		var mine := 0
		for o: Dictionary in cands:
			if mine >= FALL_MAX:
				break
			var ci: int = o["cell"]
			var far := true
			for c2: Dictionary in chosen:
				var cj: int = c2["cell"]
				if absi(ci % n - cj % n) + absi(ci / n - cj / n) < FALL_SPACING:
					far = false
			if not far or not carried(o, heights):   # T442: nur an tragender Kante
				continue
			var d: Vector2i = o["dir"]
			var k: int = o["k"]
			var i := ci % n
			var j := ci / n
			var fi := clampi(i + d.x * k, 0, n - 1)
			var fj := clampi(j + d.y * k, 0, n - 1)
			if heights[fj * n + fi] < water_level + 1.0:
				continue
			o["edge"] = Vector2((i + d.x * 0.5 - n * 0.5) * cell, (j + d.y * 0.5 - n * 0.5) * cell)
			o["foot"] = Vector2((i + d.x * k - n * 0.5) * cell, (j + d.y * k - n * 0.5) * cell)
			o["cascade"] = true
			chosen.append(o)
			cascades.append(o)
			mine += 1

## T417 C: Quellen. Ab SPRING_MIN_H (absolut, wie die Hoehenanzeige) an Hangstufen von SPRING_DROP.x .. .y m Absturz auf hoechstens 2 Zellen. Anzahl:
## eine je SPRING_KM2 Quadratkilometer Flaeche ueber SPRING_MIN_H, mindestens eine, wenn ein Hang passt (gemessen: alle Probewelten haben nur 0,006-0,12 km2
## dort, nach der Dichteregel allein gaebe es keine einzige Quelle). Eintrag wie ein Wasserfall (lake -1, "spring": true): Band, Gischt, Becken und Bach
## kommen aus Waterfalls/Rivers. Grosse Welten (kein Hoehenfeld im Speicher) haben keine.
const SPRING_MIN_H := 150.0
const SPRING_DROP := Vector2(3.0, 8.0)
const SPRING_KM2 := 4.0
const SPRING_SPACING := 80.0

var with_springs := false

func _find_springs(heights: PackedFloat32Array) -> void:
	if not with_springs or heights.size() != n * n:
		return
	var area := 0.0
	var cands: Array[Dictionary] = []
	for j in range(2, n - 2):
		for i in range(2, n - 2):
			var c := j * n + i
			var h := heights[c]
			if h < SPRING_MIN_H or lake_id[c] >= 0:
				continue
			area += cell * cell
			for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var wet := false
				for k in range(1, 4):
					if lake_id[(j + d.y * k) * n + i + d.x * k] >= 0 or heights[(j + d.y * k) * n + i + d.x * k] <= water_level:
						wet = true
				if wet:
					continue
				for k in range(1, 3):
					var drop := h - heights[(j + d.y * k) * n + i + d.x * k]
					if drop >= SPRING_DROP.x and drop <= SPRING_DROP.y:
						cands.append({"lake": -1, "cell": c, "dir": d, "k": k, "top": h, "bottom": h - drop, "drop": drop, "angle": rad_to_deg(atan2(drop, k * cell)), "spring": true})
						break
				if cands.size() > 0 and cands[cands.size() - 1]["cell"] == c:
					break
	if cands.is_empty():
		return
	var want := maxi(1, int(floor(area / 1e6 / SPRING_KM2)))
	cands.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["top"] > b["top"] or (a["top"] == b["top"] and a["cell"] < b["cell"]))
	var chosen: Array[Dictionary] = []
	for o: Dictionary in cands:
		if chosen.size() >= want:
			break
		var far := true
		for q: Dictionary in chosen:
			if Vector2(int(o["cell"]) % n - int(q["cell"]) % n, int(o["cell"]) / n - int(q["cell"]) / n).length() * cell < SPRING_SPACING:
				far = false
		if not far or not carried(o, heights):   # T442: nur an tragender Kante - sonst naechster Kandidat
			continue
		chosen.append(o)
		var d: Vector2i = o["dir"]
		var k: int = o["k"]
		var ci: int = o["cell"]
		var i := ci % n
		var j := ci / n
		o["edge"] = Vector2((i + d.x * 0.5 - n * 0.5) * cell, (j + d.y * 0.5 - n * 0.5) * cell)
		o["foot"] = Vector2((i + d.x * k - n * 0.5) * cell, (j + d.y * k - n * 0.5) * cell)
		falls.append(o)

## T365: kuerzester Weg (4er-Nachbarn, also entlang der Gelaendekanten) von der Ueberlaufzelle durch die Fuellflaeche (filled == Spiegel, dort steht
## das Wasser des Sees) zur naechsten offenen Seezelle.
func _find_inflow(o: Dictionary) -> void:
	var path := PackedVector2Array()
	o["inflow"] = path
	o["inflow_len"] = -1.0
	var level: float = o["top"]
	var start: int = o["cell"]
	var from := {start: -1}
	var front: Array[int] = [start]
	var steps := 0
	while not front.is_empty() and steps * cell + cell * 0.5 <= INFLOW_MAX_M:
		var next: Array[int] = []
		for c in front:
			if lake_id[c] == int(o["lake"]) and _lake_cells_around(c, int(o["lake"])) >= INFLOW_MIN_CELLS:
				var q := c
				while q >= 0:
					path.append(Vector2((q % n - n * 0.5) * cell, (q / n - n * 0.5) * cell))
					q = from[q]
				if path.size() == 1:   # Ueberlaufzelle selbst ist offenes Wasser: kurzes Stueck gegen die Abflussrichtung
					path.insert(0, path[0] - Vector2(o["dir"]) * minf(cell, 2.0))
				o["inflow"] = path
				o["inflow_len"] = steps * cell + cell * 0.5
				return
			for d: int in [1, -1, n, -n]:
				var q := c + d
				if q < 0 or q >= n * n or (absi(d) == 1 and q / n != c / n):
					continue
				if not from.has(q) and absf(filled[q] - level) < 0.001:
					from[q] = c
					next.append(q)
		front = next
		steps += 1

func _lake_cells_around(c: int, id: int) -> int:
	var k := 0
	for dj in range(-1, 2):
		for di in range(-1, 2):
			var i := c % n + di
			var j := c / n + dj
			if i >= 0 and j >= 0 and i < n and j < n and lake_id[j * n + i] == id:
				k += 1
	return k

## Priority-Flood mit Binär-Heap über (Höhe, Index).
func _fill(heights: PackedFloat32Array, water_level: float) -> void:
	var total := n * n
	filled = heights.duplicate()
	var done := PackedByteArray()
	done.resize(total)
	var heap_h := PackedFloat32Array()
	var heap_i := PackedInt32Array()
	# T88: Startzellen sind Rand und Meer. Eine Startzelle, deren vier Nachbarn ebenfalls Startzellen sind (offenes Meer), loest nie etwas aus:
	# nur die Kuestenfront kommt in den Heap. Die gefuellte Oberflaeche ist eindeutig, das Ergebnis bleibt bitgleich, der Heap deutlich kleiner.
	for j in n:
		for i in n:
			var idx := j * n + i
			if i == 0 or j == 0 or i == n - 1 or j == n - 1 or heights[idx] <= water_level:
				done[idx] = 1
	for j in n:
		for i in n:
			var idx := j * n + i
			if done[idx] == 0:
				continue
			if i == 0 or j == 0 or i == n - 1 or j == n - 1 or done[idx - 1] == 0 or done[idx + 1] == 0 or done[idx - n] == 0 or done[idx + n] == 0:
				_push(heap_h, heap_i, heights[idx], idx)
	while heap_i.size() > 0:
		var top_i := heap_i[0]
		var top_h := heap_h[0]
		_pop(heap_h, heap_i)
		var ci := top_i % n
		var cj := top_i / n
		for d in 4:
			var ni := ci + (1 if d == 0 else -1 if d == 1 else 0)
			var nj := cj + (1 if d == 2 else -1 if d == 3 else 0)
			if ni < 0 or nj < 0 or ni >= n or nj >= n:
				continue
			var nidx := nj * n + ni
			if done[nidx] == 1:
				continue
			done[nidx] = 1
			filled[nidx] = maxf(heights[nidx], top_h)
			_push(heap_h, heap_i, filled[nidx], nidx)

## Zusammenhängende Senkenzellen mit gleichem Füllstand = ein See.
func _label(heights: PackedFloat32Array, water_level: float) -> void:
	lake_id.resize(n * n)
	lake_id.fill(-1)
	lakes.clear()
	var cell_area := cell * cell
	for start in n * n:
		if lake_id[start] != -1 or not _is_lake_cell(heights, start, water_level):
			continue
		var level := filled[start]
		var members := PackedInt32Array()
		var stack := PackedInt32Array([start])
		lake_id[start] = -2 # vorläufig besucht
		while stack.size() > 0:
			var cur: int = stack[stack.size() - 1]
			stack.resize(stack.size() - 1)
			members.append(cur)
			var ci := cur % n
			var cj := cur / n
			for d in 4:
				var ni := ci + (1 if d == 0 else -1 if d == 1 else 0)
				var nj := cj + (1 if d == 2 else -1 if d == 3 else 0)
				if ni < 0 or nj < 0 or ni >= n or nj >= n:
					continue
				var nidx := nj * n + ni
				if lake_id[nidx] != -1 or not _is_lake_cell(heights, nidx, water_level):
					continue
				if absf(filled[nidx] - level) > 0.01:
					continue
				lake_id[nidx] = -2
				stack.append(nidx)
		var area := members.size() * cell_area
		if area < MIN_AREA_M2:
			for m in members:
				lake_id[m] = -3 # verworfen, nicht erneut besuchen
			continue
		var id := lakes.size()
		for m in members:
			lake_id[m] = id
		lakes.append({"level": level, "cells": members, "area": area})
	for k in lake_id.size():
		if lake_id[k] < 0:
			lake_id[k] = -1

func _is_lake_cell(heights: PackedFloat32Array, idx: int, water_level: float) -> bool:
	return filled[idx] - heights[idx] >= MIN_DEPTH and filled[idx] > water_level

## T99: Seeoberflaeche als an die Uferlinie geschnittene Gelaendedreiecke (gleiche Triangulierung wie das Gelaendemesh: (a,b,c), (b,d,c) je Zelle).
## Ein Dreieck zaehlt, wenn es einen Seevertex hat; dessen Teil unter dem Seespiegel wird ausgegeben. Das Wasser endet damit genau dort, wo das Gelaende
## den Spiegel schneidet (kein Quad ueber dem Hang). Liefert {verts, norms, idxs, area}.
func surface_arrays(id: int, heights: PackedFloat32Array) -> Dictionary:
	var level: float = lakes[id]["level"]
	var seen := {}
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idxs := PackedInt32Array()
	var area := 0.0
	var shallow := _shallow_set(id, heights, level) if fit_edges else {}
	var starts: Array = lakes[id]["cells"].duplicate()
	starts.append_array(shallow.keys())   # T442: auch die flachen Randpunkte liefern Dreiecke
	for c: int in starts:
		var ci := c % n
		var cj := c / n
		for dj in range(cj - 1, cj + 1):
			for di in range(ci - 1, ci + 1):
				if di < 0 or dj < 0 or di >= n - 1 or dj >= n - 1:
					continue
				var key := dj * n + di
				if seen.has(key):
					continue
				seen[key] = true
				var a := dj * n + di
				var b := a + 1
				var cc := a + n
				var d := cc + 1
				for tri in [[a, b, cc], [b, d, cc]]:
					var any_lake := false
					for v: int in tri:
						if lake_id[v] == id:
							any_lake = true
					if not any_lake:
						if not fit_edges or not _shallow_tri(tri, shallow, id):
							continue
					var poly := _clip_below(tri, heights, level, id if fit_edges else -2, shallow)
					if poly.size() < 3:
						continue
					var base := verts.size()
					for q in poly:
						verts.append(q)
						norms.append(Vector3.UP)
					for q in range(1, poly.size() - 1):
						idxs.append_array([base, base + q, base + q + 1])
						area += absf((poly[q].x - poly[0].x) * (poly[q + 1].z - poly[0].z) - (poly[q + 1].x - poly[0].x) * (poly[q].z - poly[0].z)) * 0.5
	return {"verts": verts, "norms": norms, "idxs": idxs, "area": area}

## T442: Seerand ohne ueberstehendes Wasser. Ein flacher Punkt (unter dem Spiegel, aber weniger als MIN_DEPTH tief, deshalb kein Seepunkt) neben dem See wird mitgezeichnet,
## sonst endete das Wasser ueber ihm in der Luft. Nur fuer die Pruefung abschaltbar (Gegenprobe).
static var fit_edges := true

## Flache Punkte, die zusammenhaengend an den See grenzen (4er-Nachbarn, unter dem Spiegel, ueber dem Meer, selbst kein Seepunkt).
func _shallow_set(id: int, heights: PackedFloat32Array, level: float) -> Dictionary:
	var out := {}
	var front: Array[int] = []
	for c: int in lakes[id]["cells"]:
		front.append(c)
	while not front.is_empty():
		var c: int = front.pop_back()
		var i := c % n
		var j := c / n
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var ni := i + d.x
			var nj := j + d.y
			if ni < 0 or nj < 0 or ni >= n or nj >= n:
				continue
			var q := nj * n + ni
			if out.has(q) or lake_id[q] >= 0 or heights[q] >= level or heights[q] <= water_level:
				continue
			out[q] = true
			front.append(q)
	return out

func _shallow_tri(tri: Array, shallow: Dictionary, id: int) -> bool:
	var any := false
	for v: int in tri:
		if lake_id[v] >= 0 and lake_id[v] != id:
			return false
		if shallow.has(v):
			any = true
	return any

## Teil eines Gelaendedreiecks (Vertexindizes) mit Hoehe < level, als Polygon auf Hoehe level (Reihenfolge/Umlaufsinn des Dreiecks bleibt).
func _clip_below(tri: Array, heights: PackedFloat32Array, level: float, own: int = -2, shallow: Dictionary = {}) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for v: int in tri:
		var hv := heights[v]
		if own != -2 and lake_id[v] != own and not shallow.has(v) and hv < level:
			hv = level + 1000.0   # T442: tiefer Punkt, der nicht zu diesem See gehoert (anderer See oder nur ueber die Diagonale des Dreiecks verbunden): gilt hier als Land, das Wasser endet am eigenen Punkt
		pts.append(Vector3(((v % n) - n * 0.5) * cell, hv, ((v / n) - n * 0.5) * cell))
	var out: Array[Vector3] = []
	for k in 3:
		var p := pts[k]
		var q := pts[(k + 1) % 3]
		var p_in := p.y < level
		var q_in := q.y < level
		if p_in:
			out.append(Vector3(p.x, level, p.z))
		if p_in != q_in:
			var t := (level - p.y) / (q.y - p.y)
			out.append(Vector3(lerpf(p.x, q.x, t), level, lerpf(p.z, q.z, t)))
	return out

func total_area() -> float:
	var a := 0.0
	for l in lakes:
		a += l["area"]
	return a

## Seen mit mindestens min_area m².
func count_larger_than(min_area: float) -> int:
	var c := 0
	for l in lakes:
		if l["area"] > min_area:
			c += 1
	return c

func _push(hh: PackedFloat32Array, hi: PackedInt32Array, h: float, idx: int) -> void:
	hh.append(h)
	hi.append(idx)
	var k := hh.size() - 1
	while k > 0:
		var p := (k - 1) / 2
		if hh[p] <= hh[k]:
			break
		_swap(hh, hi, p, k)
		k = p

func _pop(hh: PackedFloat32Array, hi: PackedInt32Array) -> void:
	var last := hh.size() - 1
	_swap(hh, hi, 0, last)
	hh.resize(last)
	hi.resize(last)
	var k := 0
	while true:
		var l := 2 * k + 1
		var r := l + 1
		var m := k
		if l < last and hh[l] < hh[m]:
			m = l
		if r < last and hh[r] < hh[m]:
			m = r
		if m == k:
			break
		_swap(hh, hi, k, m)
		k = m

func _swap(hh: PackedFloat32Array, hi: PackedInt32Array, a: int, b: int) -> void:
	var th := hh[a]
	hh[a] = hh[b]
	hh[b] = th
	var ti := hi[a]
	hi[a] = hi[b]
	hi[b] = ti
