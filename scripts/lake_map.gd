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

func compute(heights: PackedFloat32Array, size: int, cell_m: float, water_level: float) -> void:
	n = size
	cell = cell_m
	_fill(heights, water_level)
	_label(heights, water_level)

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
	for c: int in lakes[id]["cells"]:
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
						continue
					var poly := _clip_below(tri, heights, level)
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

## Teil eines Gelaendedreiecks (Vertexindizes) mit Hoehe < level, als Polygon auf Hoehe level (Reihenfolge/Umlaufsinn des Dreiecks bleibt).
func _clip_below(tri: Array, heights: PackedFloat32Array, level: float) -> Array[Vector3]:
	var pts: Array[Vector3] = []
	for v: int in tri:
		pts.append(Vector3(((v % n) - n * 0.5) * cell, heights[v], ((v / n) - n * 0.5) * cell))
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
