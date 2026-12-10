class_name Rivers
extends RefCounted

## T380, Stufe 1: Flussverlaeufe, rein aus Gelaende und Seen abgeleitet (nichts im Spielstand, deterministisch). Noch ohne Wirkung auf das Spiel:
## Einkerbung, Wasserflaeche, Schwimmen, Eis, Bauverbot und Karte sind die naechsten Stufen.
## Je See wird vom Seerand aus immer die niedrigste Randzelle zuerst betreten (so laeuft Wasser ueber), bis Meer, ein tieferer See oder ein
## schon vorhandener Fluss erreicht ist. Der Wasserspiegel entlang des Wegs faellt nie wieder an: er bleibt unter dem Gelaende bzw. beim
## bisherigen Wert (dann muss die Rinne tiefer einschneiden, "cut").
## Je Fluss: {lake, points: PackedVector2Array (x, z), levels: PackedFloat32Array, end: &"sea" | &"lake" | &"river", length (m), cut (m)}
const MAX_LENGTH := 1500.0
const MAX_CUT := 4.0          ## tiefer eingeschnitten waere eine Schlucht: dann kein Fluss aus diesem See
const BELOW := 0.1            ## Wasserspiegel so weit unter dem Gelaende
const MAX_VISITS := 60000     ## Abbruch der Suche je See

static func _h(f: HeightField, i: int, j: int) -> float:
	return f.grid_height(i, j) if f.lazy else f.heights[j * f.config.resolution + i]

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

static func derive(f: HeightField) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var lm := f.lake_map
	if lm == null:
		return out
	var used := {}   # Zelle -> Wasserspiegel eines schon vorhandenen Flusses
	var order := range(lm.lakes.size())
	var ids: Array = Array(order)
	ids.sort_custom(func(a: int, b: int) -> bool: return lm.lakes[a]["level"] > lm.lakes[b]["level"] or (lm.lakes[a]["level"] == lm.lakes[b]["level"] and a < b))
	for id: int in ids:
		var r := _trace(f, id, used)
		if r.is_empty():
			continue
		var cells: PackedInt32Array = r["cells"]
		var lv: PackedFloat32Array = r["levels"]
		for k in cells.size():
			used[cells[k]] = lv[k]
		r.erase("cells")
		out.append(r)
	return out

static func _trace(f: HeightField, id: int, used: Dictionary) -> Dictionary:
	var lm := f.lake_map
	var n := f.config.resolution
	var level: float = lm.lakes[id]["level"]
	var parent := {}
	var dist := {}
	var heap: Array = []
	for c: int in lm.lakes[id]["cells"]:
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
			if _h(f, i, j) <= f.water_level:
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
			_push(heap, [_h(f, a, b), q])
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
		var h := _h(f, c % n, c / n)
		if k > 0:
			w = maxf(end_level, minf(w, h - BELOW))
		if k == cells.size() - 1:
			w = end_level
		if k > 0 and k < cells.size() - 1:
			cut = maxf(cut, h - w)
		pts.append(Vector2((c % n - n * 0.5) * f.cell, (c / n - n * 0.5) * f.cell))
		levels.append(w)
	if cut > MAX_CUT or cells.size() < 3:
		return {}
	return {"lake": id, "points": pts, "levels": levels, "end": kind, "length": dist[goal], "cut": cut, "cells": cells}
