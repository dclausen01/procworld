class_name Trinkets
extends RefCounted

## T426 Etappe 1: Kleinkram am Wegrand - Findlinge, Steinhaufen, Baumstuempfe, Tonscherben, ein umgestuerzter Karren (nutzlos, nur Schoenheit)
## und drei Dinge, die etwas hergeben: altes Lagerfeuer (2 Schiesspulver), Vogelnest (1 Feder), Rastplatz (1 Brot oder 1 Wasser).
## Dichte 1 je 0,15 km2 Land, in Gruppen zu 3 bis 6 Stueck. Rein abgeleitet (gleicher Seed = gleicher Kleinkram), nichts im Hub, kein Eingriff ins Gelaende.
## Jedes Stueck mit Fund ist einmal aufsammelbar (Zustand je Spieler lokal im Weltobjekt-Register, Art `place`, wie die Vorraete der Orte aus T403);
## danach bleibt die Form stehen (kein Nachwachsen). Nur in Welten mit gen.world2. Kleinkram steht ausserhalb von Ruins.all_sites(): keine Entdeckung, kein Kartenpunkt.

const KM2 := 0.15                 ## ein Stueck je so viel Land
const GROUP_MIN := 3
const GROUP_MAX := 6
const GROUP_R := 9.0              ## Streuung einer Gruppe
const PIECE_GAP := 1.6            ## Abstand zweier Stuecke
const OTHER_MIN := 14.0           ## zu Ruinen, Orten und Fundstellen
const SPAWN_MIN := 12.0
const MIN_ABOVE_WATER := 1.5
const MAX_SPAN := 1.1             ## Hoehenspanne unter einem Stueck (1,4 m Kante)
const TRIES := 60                 ## Versuche je Stueck
## Art -> Gewicht (Summe 100): nutzlos 60, mit Fund 40
const WEIGHTS := [[&"boulder", 20], [&"cairn", 15], [&"stump", 12], [&"shards", 8], [&"cart", 5], [&"camp", 15], [&"nest", 15], [&"rest", 10]]
const NAMES := {&"boulder": "Findling", &"cairn": "Steinhaufen", &"stump": "Baumstumpf", &"shards": "Tonscherben", &"cart": "Umgestuerzter Karren",
	&"camp": "Altes Lagerfeuer", &"nest": "Vogelnest", &"rest": "Rastplatz"}
const FOUND_TEXT := {&"camp": "Genommen: Schiesspulver", &"nest": "Genommen: Feder", &"rest": "Genommen: Brot oder Wasser"}
const CELL := 200.0               ## Kantenlaenge der Bildkacheln (je eine MeshInstance3D)

static func target_count(km2: float) -> int:
	return maxi(roundi(km2 / KM2), GROUP_MIN)

static func has_goods(kind: StringName) -> bool:
	return kind in [&"camp", &"nest", &"rest"]

static func _kind_of(r: int) -> StringName:
	for w: Array in WEIGHTS:
		if r < int(w[1]):
			return w[0]
		r -= int(w[1])
	return &"boulder"

## Fund einer Art (Rastplatz: abwechselnd Brot und Wasser nach der laufenden Nummer).
static func goods_of(kind: StringName, n: int) -> Array:
	match kind:
		&"camp":
			return [{"item": &"gunpowder", "n": 2}]
		&"nest":
			return [{"item": &"feather", "n": 1}]
		&"rest":
			return [{"item": &"bread" if n % 2 == 0 else &"water", "n": 1}]
	return []

## Alle Kleinkram-Stuecke einer Welt: [{id, kind, pos (Vector3), yaw, goods}]. `others` = XZ aller Ruinen, Orte, Fundstellen; km2 = Land.
static func generate(t: HeightField, seed_v: int, others: Array[Vector2], spawn: Vector2, km2: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var want := target_count(km2)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 426])
	var half := t.config.size_m * 0.5 - 60.0
	var grid := {}   # Vector2i -> Array[Vector2] (Zellen zu OTHER_MIN) fuer den Abstand zu allem Vorhandenen
	for q in others:
		var key := Vector2i(floori(q.x / OTHER_MIN), floori(q.y / OTHER_MIN))
		if not grid.has(key):
			grid[key] = []
		(grid[key] as Array).append(q)
	var mine := {}   # eigene Stuecke, Zellen zu PIECE_GAP
	var n_id := 0
	var groups_failed := 0
	while out.size() < want and groups_failed < 400:
		# Gruppenmitte: Land, flach genug
		var c := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if t.above_water_at(c.x, c.y) < MIN_ABOVE_WATER + 1.0:
			groups_failed += 1
			continue
		var size := rng.randi_range(GROUP_MIN, GROUP_MAX)
		var members: Array[Dictionary] = []
		var tries := 0
		while members.size() < size and tries < size * TRIES:
			tries += 1
			var p := c + Vector2.from_angle(rng.randf() * TAU) * (GROUP_R * sqrt(rng.randf()))
			if absf(p.x) > half or absf(p.y) > half or p.distance_to(spawn) < SPAWN_MIN:
				continue
			if t.above_water_at(p.x, p.y) < MIN_ABOVE_WATER or _near(grid, p, OTHER_MIN) or _near(mine, p, PIECE_GAP):
				continue
			if Places.span(t, p, 0.7, 0.7) > MAX_SPAN:
				continue
			var kind := _kind_of(rng.randi() % 100)
			var yaw := rng.randf() * TAU
			var id := StringName("trinket_%d" % n_id)
			n_id += 1
			var e := {"id": id, "kind": kind, "pos": Vector3(p.x, t.height_at(p.x, p.y), p.y), "yaw": yaw, "goods": goods_of(kind, n_id)}
			members.append(e)
			_put(mine, p)
		if members.size() < mini(size, GROUP_MIN):
			groups_failed += 1
			for e in members:   # zu kleine Gruppe: verwerfen
				_unput(mine, Vector2((e["pos"] as Vector3).x, (e["pos"] as Vector3).z))
			continue
		out.append_array(members)
	return out

static func _cell(p: Vector2, s: float) -> Vector2i:
	return Vector2i(floori(p.x / s), floori(p.y / s))

static func _put(d: Dictionary, p: Vector2) -> void:
	var k := _cell(p, PIECE_GAP)
	if not d.has(k):
		d[k] = []
	(d[k] as Array).append(p)

static func _unput(d: Dictionary, p: Vector2) -> void:
	var k := _cell(p, PIECE_GAP)
	if d.has(k):
		(d[k] as Array).erase(p)

## Liegt ein Punkt der Menge naeher als r an p? `d` ist in Zellen der Kantenlaenge r (others) bzw. PIECE_GAP (mine) abgelegt.
static func _near(d: Dictionary, p: Vector2, r: float) -> bool:
	var k := _cell(p, r)
	for dx in range(-1, 2):
		for dy in range(-1, 2):
			var list: Array = d.get(Vector2i(k.x + dx, k.y + dy), [])
			for q: Vector2 in list:
				if q.distance_to(p) < r:
					return true
	return false

# ---------------------------------------------------------------- Form: achsparallele Kaestchen (wie die Orte), je Art 1 bis 8 Stueck

const STONE := Color(0.27, 0.26, 0.24)
const WOOD := Color(0.22, 0.12, 0.05)
const CLAY := Color(0.36, 0.17, 0.09)
const ASH := Color(0.10, 0.09, 0.09)
const NEST := Color(0.30, 0.20, 0.07)

## Kaestchen der Form: [Mitte relativ zum Fusspunkt, Masse, Farbe]; wird mit dem Fusspunkt und der Drehung `yaw` in den Netz gestellt.
static func boxes(kind: StringName, n: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = n * 7919 + 17
	var v := 0.9 + 0.2 * rng.randf()
	match kind:
		&"boulder":
			return [[Vector3(0, 0.40 * v, 0), Vector3(1.5, 0.9, 1.1) * v, STONE], [Vector3(0.5, 0.25, 0.8) * v, Vector3(0.7, 0.5, 0.6), STONE.darkened(0.1)]]
		&"cairn":
			return [[Vector3(0, 0.14, 0), Vector3(0.9, 0.28, 0.9), STONE], [Vector3(0.05, 0.40, 0.03), Vector3(0.6, 0.24, 0.6), STONE.lightened(0.05)], [Vector3(0, 0.62, 0), Vector3(0.34, 0.22, 0.34), STONE]]
		&"stump":
			return [[Vector3(0, 0.22, 0), Vector3(0.62, 0.44, 0.62), WOOD], [Vector3(0, 0.46, 0), Vector3(0.50, 0.04, 0.50), WOOD.lightened(0.35)]]
		&"shards":
			return [[Vector3(0, 0.03, 0), Vector3(0.45, 0.06, 0.3), CLAY], [Vector3(0.5, 0.025, 0.3), Vector3(0.3, 0.05, 0.38), CLAY.darkened(0.1)], [Vector3(-0.35, 0.025, 0.45), Vector3(0.26, 0.05, 0.2), CLAY]]
		&"cart":
			return [[Vector3(0, 0.45, 0), Vector3(2.0, 0.12, 1.1), WOOD], [Vector3(0.0, 0.7, 0.5), Vector3(2.0, 0.5, 0.1), WOOD.darkened(0.1)], [Vector3(-0.2, 0.3, -0.62), Vector3(0.12, 0.6, 0.6), WOOD.lightened(0.1)], [Vector3(1.2, 0.2, 0.3), Vector3(0.5, 0.4, 0.5), WOOD.darkened(0.2)]]
		&"camp":
			var out := [[Vector3(0, 0.03, 0), Vector3(0.6, 0.06, 0.6), ASH]]
			for k in 6:
				var a := float(k) * TAU / 6.0
				out.append([Vector3(cos(a) * 0.55, 0.11, sin(a) * 0.55), Vector3(0.28, 0.22, 0.28), STONE])
			out.append([Vector3(0.05, 0.12, 0), Vector3(0.7, 0.1, 0.1), ASH.lightened(0.15)])
			return out
		&"nest":
			return [[Vector3(0, 0.10, 0), Vector3(0.50, 0.2, 0.50), NEST], [Vector3(0, 0.22, 0), Vector3(0.28, 0.05, 0.28), NEST.lightened(0.5)], [Vector3(0.1, 0.3, 0.05), Vector3(0.1, 0.12, 0.06), Color(0.85, 0.85, 0.82)]]
		&"rest":
			return [[Vector3(0, 0.18, 0.9), Vector3(1.5, 0.3, 0.32), WOOD], [Vector3(0, 0.18, -0.9), Vector3(1.5, 0.3, 0.32), WOOD], [Vector3(0, 0.08, 0), Vector3(0.7, 0.16, 0.7), STONE], [Vector3(0, 0.2, 0), Vector3(0.4, 0.08, 0.4), ASH]]
	return []

## Netz einer Bildkachel (Ursprung `origin` = Mitte der Kachel: die Sichtweite misst vom Ursprung des Knotens): alle Stuecke, deren Fusspunkt in der Kachel liegt (Farben als Vertexfarben, Material der Ruinen). Der Fuss reicht 0,3 m in den Boden.
static func build_mesh(list: Array, t: HeightField, origin := Vector3.ZERO) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for s: Dictionary in list:
		var base: Vector3 = s["pos"]
		var rot := Basis(Vector3.UP, float(s["yaw"]))
		var n := int(str(s["id"]).get_slice("_", 1))
		for b: Array in boxes(s["kind"], n):
			var size: Vector3 = b[1]
			var c: Vector3 = base + rot * (b[0] as Vector3)
			var g := t.height_at(c.x, c.z)   # steht ein Stueck am Hang, reicht der Fuss bis zum tieferen Boden
			var lo := minf(g, base.y) - 0.3
			var top := c.y + size.y * 0.5
			var h := maxf(top - lo, 0.02)
			Ruins._add_box(verts, norms, cols, idx, Vector3(c.x, lo + h * 0.5, c.z) - origin, Vector3(size.x, h, size.z), b[2], rot)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	if verts.size() > 0:
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
