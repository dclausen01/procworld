class_name RoofGroups
extends RefCounted

## T427: Ein geschlossenes Dach aus einzelnen Schraegen wird als EIN Walmdach (Rechteck) bzw. als zwei Satteldaecher mit Kehle (L-Form) gezeichnet.
## Die Gruppe ist abgeleitet: reine Funktion der gesetzten Module. Spielstand und Hub kennen weiter nur die Einzelteile; jeder Client kommt aus
## denselben Teilen zur selben Gruppe, ein Wandstueck weniger laesst sie wieder zerfallen.
##
## Geschlossen heisst: Schraegen gleicher Art auf gleicher Hoehe, Umriss Rechteck oder L (Huellrechteck minus eine Ecke), mindestens 3 x 3 Felder,
## unter jeder Umrisskante eine Wand, jede Randschraege vorhanden und mit der Traufe nach aussen. Felder im Inneren duerfen leer sein.

const CELL := 4.0
const PITCH := 0.375          ## Steigung der heutigen Schraege (1,5 m Hoehe auf 4 m, 20,6 Grad)
const WALL_HALF := 0.125      ## halbe Wandstaerke: die Wand steht mittig auf der Umrisslinie
const OVERHANG := 0.30        ## Ueberstand ueber die Aussenflaeche der Wand
const THICK := 0.06           ## Staerke der Dachhaut
const MIN_CELLS := 3
const MIN_WALL_H := 2.5

## Liefert die Gruppen: {kind: &"hip"|&"gable", id, y, rect (Wandmittellinien, xz), along_x, planes, comp, uids}.
static func detect(pieces: Array, skip_uid := -1) -> Array[Dictionary]:
	var slopes := {}   # Hoehe (auf 5 cm) -> {Vector2i(x, z) -> Modul}
	var walls := {}    # Vector3i(x, z, Achse) -> [Oberkanten]
	for p: Dictionary in pieces:
		if int(p["uid"]) == skip_uid:
			continue
		var r := Recipes.find(p["id"])
		if r.is_empty():
			continue
		var at: Vector3 = p["pos"]
		if r["place"] == &"floor" and r["shape"] == &"slope":
			var level := roundi(at.y * 20.0)
			if not slopes.has(level):
				slopes[level] = {}
			slopes[level][Vector2i(roundi(at.x), roundi(at.z))] = p
		elif r["place"] == &"wall" and r["shape"] == &"box" and Recipes.height(r) >= MIN_WALL_H:
			var k := Vector3i(roundi(at.x), roundi(at.z), int(p["rot"]) % 2)
			if not walls.has(k):
				walls[k] = []
			walls[k].append(at.y + Recipes.height(r))
	var out: Array[Dictionary] = []
	var comp := 0
	var levels := slopes.keys()
	levels.sort()
	for level: int in levels:
		var cells: Dictionary = slopes[level]
		var seen := {}
		var starts := cells.keys()
		starts.sort()
		for start: Vector2i in starts:
			if seen.has(start):
				continue
			var part: Array[Vector2i] = [start]
			seen[start] = true
			var i := 0
			while i < part.size():
				for d: Vector2i in [Vector2i(4, 0), Vector2i(-4, 0), Vector2i(0, 4), Vector2i(0, -4)]:
					var n: Vector2i = part[i] + d
					if cells.has(n) and not seen.has(n):
						seen[n] = true
						part.append(n)
				i += 1
			comp += 1
			out.append_array(_groups_of(part, cells, walls, comp))
	return out

static func _groups_of(part: Array[Vector2i], cells: Dictionary, walls: Dictionary, comp: int) -> Array[Dictionary]:
	var lo := part[0]
	var hi := part[0]
	for c in part:
		lo = Vector2i(mini(lo.x, c.x), mini(lo.y, c.y))
		hi = Vector2i(maxi(hi.x, c.x), maxi(hi.y, c.y))
	var w := (hi.x - lo.x) / 4 + 1
	var d := (hi.y - lo.y) / 4 + 1
	if w < MIN_CELLS or d < MIN_CELLS:
		return []
	var slope := {}   # Feld (i, j) -> Modul
	for c in part:
		slope[Vector2i((c.x - lo.x) / 4, (c.y - lo.y) / 4)] = cells[c]
	var id: StringName = cells[part[0]]["id"]
	var y := 0.0
	for c in part:
		if cells[c]["id"] != id:
			return []
		y = maxf(y, (cells[c]["pos"] as Vector3).y)
	# Aussenraum: von ausserhalb des Huellrechtecks ueber freie Felder erreichbar; der Rest (Schraegen und Innenhof) ist der Grundriss
	var outside := {Vector2i(-1, -1): true}
	var queue: Array[Vector2i] = [Vector2i(-1, -1)]
	var k := 0
	while k < queue.size():
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = queue[k] + s
			if n.x >= -1 and n.y >= -1 and n.x <= w and n.y <= d and not outside.has(n) and not slope.has(n):
				outside[n] = true
				queue.append(n)
		k += 1
	var inside := {}
	var missing: Array[Vector2i] = []
	for i in w:
		for j in d:
			if outside.has(Vector2i(i, j)):
				missing.append(Vector2i(i, j))
			else:
				inside[Vector2i(i, j)] = true
	var mlo := Vector2i.ZERO
	var mhi := Vector2i.ZERO
	if not missing.is_empty():
		mlo = missing[0]
		mhi = missing[0]
		for c in missing:
			mlo = Vector2i(mini(mlo.x, c.x), mini(mlo.y, c.y))
			mhi = Vector2i(maxi(mhi.x, c.x), maxi(mhi.y, c.y))
		if (mhi.x - mlo.x + 1) * (mhi.y - mlo.y + 1) != missing.size() or (mlo.x != 0 and mhi.x != w - 1) or (mlo.y != 0 and mhi.y != d - 1):
			return []   # weder Rechteck noch L
	for c: Vector2i in inside:
		var open: Array[Vector2] = []
		for s: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			if inside.has(c + s):
				continue
			open.append(Vector2(s))
			var edge := Vector2i(lo.x + c.x * 4 + s.x * 2, lo.y + c.y * 4 + s.y * 2)
			if not _wall_at(walls, Vector3i(edge.x, edge.y, 0 if s.x == 0 else 1), y):
				return []
		var rim := not open.is_empty()
		for s: Vector2i in [Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			rim = rim or not inside.has(c + s)
		if not rim:
			continue
		if not slope.has(c):
			return []
		if not open.is_empty() and not open.any(func(o: Vector2) -> bool: return o.distance_to(Builder.roof_outward_dir(int(slope[c]["rot"]))) < 0.1):
			return []
	var origin := Vector2(lo.x - 2.0, lo.y - 2.0)   # Ecke des Huellrechtecks
	if missing.is_empty():
		var uids: Array[int] = []
		for c: Vector2i in slope:
			uids.append(int(slope[c]["uid"]))
		return [_group(&"hip", id, y, Rect2(origin, Vector2(w, d) * CELL), w >= d, comp, uids)]
	# L: durchgehender Fluegel in x (Zeilen ohne Ausschnitt) und durchgehender Fluegel in z (Spalten ohne Ausschnitt)
	var row0 := mhi.y + 1 if mlo.y == 0 else 0
	var rows := d - (mhi.y - mlo.y + 1)
	var col0 := mhi.x + 1 if mlo.x == 0 else 0
	var cols := w - (mhi.x - mlo.x + 1)
	var a: Array[int] = []
	var b: Array[int] = []
	for c: Vector2i in slope:
		(a if c.y >= row0 and c.y < row0 + rows else b).append(int(slope[c]["uid"]))
	return [
		_group(&"gable", id, y, Rect2(origin + Vector2(0, row0) * CELL, Vector2(w, rows) * CELL), true, comp, a),
		_group(&"gable", id, y, Rect2(origin + Vector2(col0, 0) * CELL, Vector2(cols, d) * CELL), false, comp, b),
	]

static func _wall_at(walls: Dictionary, k: Vector3i, top: float) -> bool:
	return walls.has(k) and (walls[k] as Array).any(func(t: float) -> bool: return absf(t - top) <= 0.1)

## Dachebenen als (a, b, c) mit Hoehe = a x + b z + c. Die Ebene erreicht an der Aussenflaeche der Wand die Wandoberkante.
static func _group(kind: StringName, id: StringName, y: float, rect: Rect2, along_x: bool, comp: int, uids: Array[int]) -> Dictionary:
	var planes: Array[Vector3] = []
	var from_x := [Vector3(PITCH, 0, y + PITCH * (WALL_HALF - rect.position.x)), Vector3(-PITCH, 0, y + PITCH * (WALL_HALF + rect.end.x))]
	var from_z := [Vector3(0, PITCH, y + PITCH * (WALL_HALF - rect.position.y)), Vector3(0, -PITCH, y + PITCH * (WALL_HALF + rect.end.y))]
	if kind == &"hip" or not along_x:
		planes.append_array(from_x)
	if kind == &"hip" or along_x:
		planes.append_array(from_z)
	uids.sort()
	return {"kind": kind, "id": id, "y": y, "rect": rect, "along_x": along_x, "planes": planes, "comp": comp, "uids": uids}

static func eaves(g: Dictionary) -> Rect2:
	return (g["rect"] as Rect2).grow(WALL_HALF + OVERHANG)

## Hoehe der Dachhaut dieser Gruppe ueber (x, z); -INF ausserhalb der Traufe.
static func height(g: Dictionary, x: float, z: float) -> float:
	var e := eaves(g)
	if x < e.position.x or x > e.end.x or z < e.position.y or z > e.end.y:
		return -INF
	var h := INF
	for p: Vector3 in g["planes"]:
		h = minf(h, p.x * x + p.y * z + p.z)
	return h

# ---------------------------------------------------------------- Flaechen

## Halbebene (a, b, c): innen ist a x + b z + c >= 0.
static func _clip(poly: PackedVector2Array, hp: Vector3) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var fa := hp.x * a.x + hp.y * a.y + hp.z
		var fb := hp.x * b.x + hp.y * b.y + hp.z
		if fa >= 0.0:
			out.append(a)
		if (fa > 0.0 and fb < 0.0) or (fa < 0.0 and fb > 0.0):
			out.append(a.lerp(b, fa / (fa - fb)))
	return out

static func _area(poly: PackedVector2Array) -> float:
	var s := 0.0
	for i in poly.size():
		s += poly[i].cross(poly[(i + 1) % poly.size()])
	return absf(s) * 0.5

## Sichtbare Dachflaechen der Gruppe `g` als [{poly (xz), plane}]: je Ebene der Teil, auf dem sie die niedrigste ist, abzueglich dessen, was der
## andere Fluegel desselben Daches hoeher ueberdeckt (so entsteht die Kehle ohne doppelte Flaeche).
static func faces(g: Dictionary, groups: Array) -> Array:
	var out := []
	var e := eaves(g)
	for i in g["planes"].size():
		var own: Vector3 = g["planes"][i]
		var poly := PackedVector2Array([e.position, Vector2(e.end.x, e.position.y), e.end, Vector2(e.position.x, e.end.y)])
		for j in g["planes"].size():
			if j != i:
				poly = _clip(poly, (g["planes"][j] as Vector3) - own)
		var polys: Array[PackedVector2Array] = [poly]
		for other: Dictionary in groups:
			if other == g or other["comp"] != g["comp"]:
				continue
			var f := eaves(other)
			var cut: Array[Vector3] = [Vector3(1, 0, -f.position.x), Vector3(-1, 0, f.end.x), Vector3(0, 1, -f.position.y), Vector3(0, -1, f.end.y)]
			for q: Vector3 in other["planes"]:
				cut.append(q - own)
			var rest: Array[PackedVector2Array] = []
			for piece in polys:
				var rem := piece
				for hp in cut:
					var away := _clip(rem, -hp)
					if away.size() >= 3 and _area(away) > 1e-4:
						rest.append(away)
					rem = _clip(rem, hp)
					if rem.size() < 3:
						break
			polys = rest
		for piece in polys:
			var clean := PackedVector2Array()   # wo drei Ebenen sich treffen, liefert das Schneiden fast gleiche Ecken (Splitterdreiecke mit falscher Normale)
			for q in piece:
				if clean.is_empty() or (clean[clean.size() - 1].distance_to(q) > 1e-3 and clean[0].distance_to(q) > 1e-3):
					clean.append(q)
			if clean.size() >= 3 and _area(clean) > 1e-4:
				out.append({"poly": clean, "plane": own})
	return out

## Dreieck mit Sichtseite in Richtung `n` (Godot: Vorderseite im Uhrzeigersinn).
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	if (c - a).cross(b - a).dot(n) < 0.0:
		var t := b
		b = c
		c = t
	for v: Vector3 in [a, b, c]:
		st.add_vertex(v)

## Netz der Gruppe in Weltkoordinaten relativ zu `origin`.
static func mesh(g: Dictionary, groups: Array, origin: Vector3) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)   # jede Flaeche flach schattiert: First und Grate bleiben als Kanten sichtbar
	var e := eaves(g)
	var drop := Vector3(0, THICK, 0)
	for f: Dictionary in faces(g, groups):
		var poly: PackedVector2Array = f["poly"]
		var pl: Vector3 = f["plane"]
		var v: Array[Vector3] = []
		for q in poly:
			v.append(Vector3(q.x, pl.x * q.x + pl.y * q.y + pl.z, q.y) - origin)
		var up := Vector3(-pl.x, 1.0, -pl.y).normalized()
		for i in range(1, v.size() - 1):
			_tri(st, v[0], v[i], v[i + 1], up)
			_tri(st, v[0] - drop, v[i] - drop, v[i + 1] - drop, -up)
		for i in v.size():   # Stirnbrett an Traufe und Ortgang
			var a := poly[i]
			var b := poly[(i + 1) % poly.size()]
			var out := Vector3.ZERO
			if absf(a.x - e.position.x) < 1e-3 and absf(b.x - e.position.x) < 1e-3:
				out = Vector3.LEFT
			elif absf(a.x - e.end.x) < 1e-3 and absf(b.x - e.end.x) < 1e-3:
				out = Vector3.RIGHT
			elif absf(a.y - e.position.y) < 1e-3 and absf(b.y - e.position.y) < 1e-3:
				out = Vector3.FORWARD
			elif absf(a.y - e.end.y) < 1e-3 and absf(b.y - e.end.y) < 1e-3:
				out = Vector3.BACK
			if out != Vector3.ZERO:
				var p := v[i]
				var q := v[(i + 1) % v.size()]
				_tri(st, p, q, q - drop, out)
				_tri(st, p, q - drop, p - drop, out)
	if g["kind"] == &"gable":   # Giebeldreiecke ueber den Stirnwaenden (aussen buendig mit der Wand, von beiden Seiten sichtbar)
		var rect: Rect2 = (g["rect"] as Rect2).grow(WALL_HALF)
		var ax: bool = g["along_x"]
		var w := rect.size.y if ax else rect.size.x
		for end in 2:
			var at: float = ((rect.position.x if end == 0 else rect.end.x) if ax else (rect.position.y if end == 0 else rect.end.y))
			var from: float = rect.position.y if ax else rect.position.x
			var pts: Array[Vector3] = []
			for s: Vector2 in [Vector2(0.0, 0.0), Vector2(w * 0.5, w * 0.5 * PITCH), Vector2(w, 0.0)]:
				pts.append((Vector3(at, g["y"] + s.y, from + s.x) if ax else Vector3(from + s.x, g["y"] + s.y, at)) - origin)
			var n := (Vector3.RIGHT if ax else Vector3.BACK) * (-1.0 if end == 0 else 1.0)
			_tri(st, pts[0], pts[1], pts[2], n)
			_tri(st, pts[0], pts[1], pts[2], -n)
	st.generate_normals()
	return st.commit()
