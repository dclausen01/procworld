class_name WindowLakes
extends LakeMap

## T371: Binnenseen grosser Welten (Hoehenfeld kachelweise). Ein Priority-Flood ueber das ganze Segment (2711^2) ist nicht bezahlbar, deshalb:
## Senken auf dem groben Stichprobenraster der Normierung suchen und LakeMap.compute nur auf kleinen Ausschnitten (WINDOW^2 Zellen) des feinen
## Gitters rechnen, mehrere gleichzeitig. Der Ausschnittsrand zaehlt als Abfluss: ein See steht dort nie hoeher als beim Fluten des ganzen Segments.
## Alles aus Gelaende und Segment-Seed abgeleitet, nichts im Spielstand. Das Gelaende selbst bleibt unveraendert.
## Gitterindizes (cells, falls) zaehlen im ganzen Segment (j * n + i); Nachschlagen ueber id_at / filled_at.

const WINDOW := 44          ## Zellen je Ausschnitt (bei 3,69 m: 162 m)
const TARGET := 6           ## so viele Seen werden mindestens gesucht (Ticket: 3..12; es werden meist 6..10)
const MAX_LAKES := 12
const NEAR := 4             ## davon die ersten rund um den Startpunkt, der Rest nach Seed verstreut
const SPACING := 320.0      ## Mindestabstand der Ausschnittmitten (m)
const BATCH := 4            ## gleichzeitig gerechnete Ausschnitte
const MAX_BATCHES := 12
const AVOID_R := 30.0       ## kein See naeher als das an Ruinen/Fundstellen
const SPAWN_CLEAR := 40.0
const ABOVE_SEA := 0.6      ## Seespiegel mindestens so hoch ueber dem Meer
const RING := 2             ## Senkentest: Ring in groben Zellen
const RING_DEPTH := 0.5
const MAX_ABOVE := 90.0     ## Senken bis so hoch ueber dem Meer (erreichbar)

var windows: Array[Dictionary] = []   ## {lm, h, i0, j0, local, id}
var cell_id := {}                     ## Gitterindex -> See
var shore := {}                       ## Gitterindex (<= 3 Zellen um einen See) -> Seespiegel (Sandufer)

func id_at(i: int, j: int) -> int:
	return cell_id.get(j * n + i, -1)

func filled_at(i: int, j: int) -> float:
	for w in windows:
		var a: int = i - int(w["i0"])
		var b: int = j - int(w["j0"])
		if a >= 0 and b >= 0 and a < WINDOW and b < WINDOW:
			return (w["lm"] as LakeMap).filled[b * WINDOW + a]
	return -INF

## Versatz (x, z) eines Ausschnitts gegen das Segmentgitter (LakeMap rechnet um seine eigene Mitte).
func _offset(w: Dictionary) -> Vector2:
	return Vector2((float(w["i0"]) + WINDOW * 0.5 - n * 0.5) * cell, (float(w["j0"]) + WINDOW * 0.5 - n * 0.5) * cell)

func surface_arrays(id: int, _heights: PackedFloat32Array) -> Dictionary:
	var w: Dictionary = windows[id]
	var surf: Dictionary = (w["lm"] as LakeMap).surface_arrays(w["local"], w["h"])
	var off := _offset(w)
	var verts: PackedVector3Array = surf["verts"]
	for k in verts.size():
		verts[k] += Vector3(off.x, 0.0, off.y)
	surf["verts"] = verts
	return surf

## `avoid`: Punkte (x, z), an die kein See reichen darf.
static func make(field: HeightField, avoid: Array) -> WindowLakes:
	var out := WindowLakes.new()
	out.n = field.config.resolution
	out.cell = field.cell
	out.water_level = field.water_level
	if field._coarse_raw.is_empty():   # vorgegebene Normierung (Pruefschalter): keine Stichprobe
		return out
	var cands := out._candidates(field)
	var spawn := field.find_spawn()
	var seed_v := field.config.world_seed
	var near: Array = []   # [Schluessel, Punkt]: nativ sortiert (ohne Vergleichsfunktion viel schneller)
	var far: Array = []
	for p: Vector2 in cands:
		near.append([p.distance_squared_to(spawn), p])
		far.append([hash(Vector4(p.x, p.y, seed_v, 371.0)), p])
	near.sort()
	far.sort()
	var used: Array[Vector2] = []
	var cur := {near = 0, far = 0}
	for batch in MAX_BATCHES:
		if out.lakes.size() >= TARGET:
			break
		var pick: Array[Vector2] = []
		while pick.size() < BATCH:
			var key := "near" if out.lakes.size() + pick.size() < NEAR else "far"
			var src: Array = near if key == "near" else far
			if cur[key] >= src.size():
				break
			var p: Vector2 = src[cur[key]][1]
			cur[key] += 1
			if used.any(func(q): return q.distance_to(p) < SPACING):
				continue
			used.append(p)
			pick.append(p)
		if pick.is_empty():
			break
		var done: Array = []
		done.resize(pick.size())
		var task := func(k: int) -> void:
			done[k] = out._flood(field, pick[k])
		var gid := WorkerThreadPool.add_group_task(task, pick.size(), BgJobs.group_threads(), true, "Seen")
		WorkerThreadPool.wait_for_group_task_completion(gid)
		for w: Dictionary in done:   # in Reihenfolge der Auswahl: deterministisch
			if out.lakes.size() < MAX_LAKES:
				out._take(w, avoid, spawn)
	return out

## Grobe Senken: kein Nachbar tiefer und der Ring in RING Zellen Abstand ueberall hoeher. Gerechnet auf den Rohwerten (spart das Umrechnen).
func _candidates(field: HeightField) -> Array[Vector2]:
	var g := field._coarse_raw
	var scale: float = field._norm_span / field.config.max_height_m   # Meter -> Rohwert
	var out: Array[Vector2] = []
	var m := HeightField.LAZY_COARSE
	var step := field.config.size_m / float(m - 1)
	var half := field.config.size_m * 0.5
	var margin := ceili(450.0 / step)   # Randkuestenstreifen (T98) auslassen
	var lo: float = field._norm_lo + (water_level + 1.0) * scale
	var hi: float = field._norm_lo + (water_level + MAX_ABOVE) * scale
	var depth := RING_DEPTH * scale
	for j in range(margin, m - margin):
		for i in range(margin, m - margin):
			var k := j * m + i
			var h := g[k]
			if h < lo or h > hi or h > g[k - 1] or h > g[k + 1] or h > g[k - m] or h > g[k + m]:
				continue
			var rim := INF
			for t in range(-RING, RING + 1):
				rim = minf(rim, minf(minf(g[k - RING * m + t], g[k + RING * m + t]), minf(g[k + t * m - RING], g[k + t * m + RING])))
			if rim - h >= depth:
				out.append(Vector2(i * step - half, j * step - half))
	return out

func _flood(field: HeightField, p: Vector2) -> Dictionary:
	var i0 := clampi(roundi(p.x / cell + n * 0.5) - WINDOW / 2, 0, n - WINDOW)
	var j0 := clampi(roundi(p.y / cell + n * 0.5) - WINDOW / 2, 0, n - WINDOW)
	var h := PackedFloat32Array()
	h.resize(WINDOW * WINDOW)
	for b in WINDOW:
		for a in WINDOW:
			h[b * WINDOW + a] = field._lazy_sample(i0 + a, j0 + b)
	var lm := LakeMap.new()
	lm.compute(h, WINDOW, cell, water_level)
	return {"lm": lm, "h": h, "i0": i0, "j0": j0}

## Den besten brauchbaren See eines Ausschnitts uebernehmen: einer mit Ueberlaufkante (Wasserfall) geht vor, sonst der groesste (ganz im Ausschnitt, ueber dem Meer, nicht an Ruinen oder am Start).
func _take(w: Dictionary, avoid: Array, spawn: Vector2) -> void:
	var lm: LakeMap = w["lm"]
	var falling := {}
	for f: Dictionary in lm.falls:
		falling[int(f["lake"])] = true
	for f: Dictionary in lm.cascades:   # T417: auch ein See mit Kaskade geht vor
		falling[int(f["lake"])] = true
	var best := -1
	var best_score := 0.0
	for local in lm.lakes.size():
		var lake: Dictionary = lm.lakes[local]
		var score: float = float(lake["area"]) + (1e6 if falling.has(local) else 0.0)
		if float(lake["level"]) < water_level + ABOVE_SEA or score <= best_score:
			continue
		var ok := true
		for c: int in lake["cells"]:
			var a := c % WINDOW
			var b := c / WINDOW
			if a < 2 or b < 2 or a >= WINDOW - 2 or b >= WINDOW - 2:
				ok = false
				break
			var q := Vector2((int(w["i0"]) + a - n * 0.5) * cell, (int(w["j0"]) + b - n * 0.5) * cell)
			if q.distance_to(spawn) < SPAWN_CLEAR or avoid.any(func(s): return q.distance_to(s) < AVOID_R):
				ok = false
				break
		if ok:
			best = local
			best_score = score
	if best < 0:
		return
	var id := lakes.size()
	var i0: int = w["i0"]
	var j0: int = w["j0"]
	var level: float = lm.lakes[best]["level"]
	var global := func(c: int) -> int: return (j0 + c / WINDOW) * n + i0 + c % WINDOW
	var cells := PackedInt32Array()
	for c: int in lm.lakes[best]["cells"]:
		var gc: int = global.call(c)
		cells.append(gc)
		cell_id[gc] = id
		for dj in range(-3, 4):
			for di in range(-3, 4):
				shore[gc + dj * n + di] = level
	lakes.append({"level": level, "cells": cells, "area": float(lm.lakes[best]["area"])})
	w["local"] = best
	windows.append(w)
	var off := _offset(w)
	for f: Dictionary in lm.falls:
		if int(f["lake"]) != best:
			continue
		var g := f.duplicate()
		g["lake"] = id
		g["cell"] = global.call(f["cell"])
		g["edge"] = (f["edge"] as Vector2) + off
		g["foot"] = (f["foot"] as Vector2) + off
		var way := PackedVector2Array()
		for q: Vector2 in f["inflow"]:
			way.append(q + off)
		g["inflow"] = way
		falls.append(g)
	for f: Dictionary in lm.cascades:   # T417
		if int(f["lake"]) != best:
			continue
		var g := f.duplicate()
		g["lake"] = id
		g["cell"] = global.call(f["cell"])
		g["edge"] = (f["edge"] as Vector2) + off
		g["foot"] = (f["foot"] as Vector2) + off
		cascades.append(g)
