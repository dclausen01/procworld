class_name Pens
extends RefCounted

## T419: Gehege-Erkennung. Ein Gehege ist ein ringsum geschlossener Bereich aus Zaeunen (oder Waenden): ueberflutet man das 0,5-m-Raster von einem Punkt aus,
## ohne an eine Zaun-/Wandzelle zu kommen, und die Flaeche bleibt unter MAX_CELLS, ist der Bereich geschlossen. Eine Luecke (Tor) macht ihn offen: die Flaeche
## laeuft ueber MAX_CELLS hinaus. Gesperrt sind Zellen unter den Kisten der Bauteile aus BLOCKERS, die zwischen BLOCK_LO und BLOCK_HI m ueber dem Bauteilfuss liegen
## (Tiere laufen nicht durch Latten und Waende, kein Pathfinding-Wunder). Reine Rechnung, kein Knoten: die Pruefung ruft sie direkt.

const CELL := 0.5
const MARGIN := 0.25                 ## Kisten gelten um eine halbe Zelle dicker: so bleibt auch eine 0,1-m-Latte dicht
const MAX_CELLS := 3200              ## 800 m2: groesser ist kein Gehege mehr
const BLOCK_LO := 0.3
const BLOCK_HI := 0.9
const BLOCKERS: Array[StringName] = [&"fence", &"bamboofence", &"gate", &"wall", &"stonewall", &"timberwall", &"towerwall", &"slantwall", &"peatwall"]
const NEIGHBOURS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]

static var _sig := ""
static var _blocked := {}            ## Vector2i -> true

static func cell_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / CELL), floori(z / CELL))

static func center_of(c: Vector2i) -> Vector2:
	return Vector2((float(c.x) + 0.5) * CELL, (float(c.y) + 0.5) * CELL)

static func _signature(b: Builder) -> String:
	var n := 0
	var h := 0
	for p: Dictionary in b.pieces:
		if BLOCKERS.has(StringName(p["id"])):
			n += 1
			h = (h * 31 + int(p["uid"]) * 7 + (5 if p.get("open", false) else 0) + int((p["pos"] as Vector3).x * 4.0) * 3 + int((p["pos"] as Vector3).z * 4.0)) & 0x3FFFFFFF
	return "%d:%d" % [n, h]

## Gesperrte Zellen aus den Bauteilen (zwischengespeichert, solange sich die Sperrteile nicht aendern).
static func blocked(b: Builder) -> Dictionary:
	var sg := _signature(b)
	if sg == _sig:
		return _blocked
	_sig = sg
	_blocked = {}
	for p: Dictionary in b.pieces:
		if not BLOCKERS.has(StringName(p["id"])):
			continue
		var r: Dictionary = Recipes.find(p["id"])
		if r.is_empty():
			continue
		var basis := Basis(Vector3.UP, int(p["rot"]) * PI * 0.5)
		var pos: Vector3 = p["pos"]
		# T458: geschlossener Gatterfluegel sperrt wie ein Zaunstueck, offen nur noch die Pfosten
		var boxes: Array = (r.get("boxes", []) as Array).duplicate()
		if Recipes.has_leaf(r) and not p.get("open", false):
			boxes.append(r["leaf"]["closed"])
		for bx: Dictionary in boxes:
			var c: Vector3 = bx["c"]
			var s: Vector3 = bx["s"]
			if c.y + s.y * 0.5 < BLOCK_LO or c.y - s.y * 0.5 > BLOCK_HI:
				continue
			var wc := pos + basis * c
			var ex := Vector3(absf(basis.x.x) * s.x + absf(basis.y.x) * s.y + absf(basis.z.x) * s.z, 0.0, absf(basis.x.z) * s.x + absf(basis.y.z) * s.y + absf(basis.z.z) * s.z) * 0.5
			var c0 := cell_of(wc.x - ex.x - MARGIN, wc.z - ex.z - MARGIN)
			var c1 := cell_of(wc.x + ex.x + MARGIN, wc.z + ex.z + MARGIN)
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					var m := center_of(Vector2i(cx, cz))
					if absf(m.x - wc.x) <= ex.x + MARGIN and absf(m.y - wc.z) <= ex.z + MARGIN:
						_blocked[Vector2i(cx, cz)] = true
	return _blocked

## Bereich um (x, z): {closed: bool, cells: Dictionary (Zelle -> true, nur wenn geschlossen), n: Zahl der Zellen (bis MAX_CELLS+1), id: String, area: m2}.
## id = kleinste Zelle des Bereichs: gleich fuer jeden Punkt im selben Gehege.
static func region(b: Builder, x: float, z: float) -> Dictionary:
	var blk := blocked(b)
	var start := cell_of(x, z)
	if blk.has(start):
		return {"closed": false, "cells": {}, "n": 0, "id": "", "area": 0.0}
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var qi := 0
	var minc := start
	while qi < queue.size():
		var c := queue[qi]
		qi += 1
		if c.x < minc.x or (c.x == minc.x and c.y < minc.y):
			minc = c
		for d in NEIGHBOURS:
			var nb := c + d
			if seen.has(nb) or blk.has(nb):
				continue
			seen[nb] = true
			if seen.size() > MAX_CELLS:
				return {"closed": false, "cells": {}, "n": seen.size(), "id": "", "area": 0.0}
			queue.append(nb)
	return {"closed": true, "cells": seen, "n": seen.size(), "id": "%d_%d" % [minc.x, minc.y], "area": seen.size() * CELL * CELL}

## Kann man bei (x, z) stehen (keine Sperrzelle)?
static func free_at(b: Builder, x: float, z: float) -> bool:
	return not blocked(b).has(cell_of(x, z))
