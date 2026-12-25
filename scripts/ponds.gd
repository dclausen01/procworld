class_name Ponds
extends RefCounted

## T547: kleine flache Tuempel (Moorloecher), rein aus Gelaende und Segment-Seed abgeleitet (nichts im Spielstand). Gehoert zu Rivers: carve/water_at/cells
## laufen dort mit, damit Gelaendenetz, Kollision, Wasserabfrage, Bauen und Pflanzen sie ohne eigenen Weg kennen.
## Je Tuempel: {pos: Vector2, r: mittlerer Radius, a: Phase, b: Phase, level, depth, reach, area}
## Wasser je Inseltyp (Parameter von shaders/water.gdshader), alles ohne Brandung und mit wenig Wellen: Moor braun und schon flach fast undurchsichtig,
## Karentuempel im Norden kalt und klar, Lagunen der Tropen tuerkis ueber hellem Sand.
const WATERS := {
	&"moor": {"shallow_color": Color(0.17, 0.13, 0.07), "deep_color": Color(0.05, 0.04, 0.03), "depth_max": 0.8,
		"alpha_shallow": 0.55, "alpha_deep": 0.95, "foam_width": 0.02, "wave_normal": 0.06},
	&"klar": {"shallow_color": Color(0.16, 0.30, 0.36), "deep_color": Color(0.05, 0.13, 0.20), "depth_max": 1.2,
		"alpha_shallow": 0.45, "alpha_deep": 0.88, "foam_width": 0.02, "wave_normal": 0.08},
	&"lagune": {"shallow_color": Color(0.24, 0.70, 0.64), "deep_color": Color(0.06, 0.42, 0.46), "depth_max": 1.0,
		"alpha_shallow": 0.45, "alpha_deep": 0.85, "foam_width": 0.02, "wave_normal": 0.10},
}
const SALT := 0x90D5
const R_MIN := 3.6            ## 40 m2; kleiner geht im 3,7-m-Gelaendegitter (an Tuempeln 0,9 m) unter
const R_MAX := 7.4            ## 190 m2 samt Ausbuchtungen
const DEPTH := Vector2(0.45, 1.0)
const BELOW := 0.12           ## Spiegel so weit unter dem tiefsten Uferpunkt
const BANK := 0.5             ## Boeschung (m je m)
const MAX_RISE := 1.5         ## groesster Hoehenunterschied am Ufer (sonst zu schraeg)
const MAX_ABOVE := 25.0       ## hoechstens so hoch ueber dem Meer
const MIN_ABOVE := 1.2
const MAX_SLOPE := 0.2          ## 11,3 Grad (Ticket: 12)
const NEAR := 0.5             ## Anteil im Umkreis des Startpunkts (sonst sieht man in 10 km kaum einen)
const NEAR_R := Vector2(70.0, 650.0)
const SPAWN_CLEAR := 45.0
const AVOID_R := 26.0         ## Abstand zu Ruinen und Fundstellen
const GAP := 6.0              ## Abstand zwischen zwei Tuempeln (Ufer zu Ufer): sie duerfen in Gruppen liegen
const TRIES := 6000

const BUCKET := 32.0          ## Nachschlageraster: die meisten Hoehenabfragen liegen weitab und kosten nur einen Blick ins Raster

var list: Array[Dictionary] = []
var _at := {}                 ## Vector2i -> Array der Tuempel, deren Reichweite das Rasterfeld beruehrt

func _index(p: Dictionary) -> void:
	var c: Vector2 = p["pos"]
	var e: float = float(p["reach"]) + 2.0
	for j in range(floori((c.y - e) / BUCKET), floori((c.y + e) / BUCKET) + 1):
		for i in range(floori((c.x - e) / BUCKET), floori((c.x + e) / BUCKET) + 1):
			var k := Vector2i(i, j)
			if not _at.has(k):
				_at[k] = []
			(_at[k] as Array).append(p)

func _near(x: float, z: float) -> Array:
	return _at.get(Vector2i(floori(x / BUCKET), floori(z / BUCKET)), NONE)
const NONE := []

static func radius(p: Dictionary, ang: float) -> float:
	return float(p["r"]) * (1.0 + 0.16 * sin(2.0 * ang + float(p["a"])) + 0.10 * sin(3.0 * ang + float(p["b"])))

## Tuempel eines Hoehenfelds (Seen und Fluesse stehen schon). `avoid`: Punkte (x, z), die frei bleiben.
static func make(f: HeightField, net: Rivers, avoid: Array, count: Vector2i, block := {}) -> Ponds:
	var out := Ponds.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = Segments.splitmix64(f.config.world_seed + SALT)
	var want := rng.randi_range(count.x, count.y)
	var near := ceili(want * NEAR)
	var spawn := f.find_spawn()
	var half := f.config.size_m * 0.5 - minf(450.0, f.config.size_m * 0.15)   # Randkuestenstreifen auslassen
	for t in TRIES:
		if out.list.size() >= want:
			break
		# immer gleich viele Ziehungen je Versuch
		var u := rng.randf()
		var v := rng.randf()
		var p := {"r": lerpf(R_MIN, R_MAX, rng.randf()), "a": rng.randf() * TAU, "b": rng.randf() * TAU, "depth": lerpf(DEPTH.x, DEPTH.y, rng.randf())}
		if out.list.size() < near and t < TRIES / 2:
			p["pos"] = spawn + Vector2.from_angle(u * TAU) * lerpf(NEAR_R.x, NEAR_R.y, v)
		else:
			p["pos"] = Vector2(lerpf(-half, half, u), lerpf(-half, half, v))
		if out._fits(f, net, avoid, spawn, p) and not out._blocked(p, block):
			out.list.append(p)
			out._index(p)
	return out

## Beruehrt der Tuempel samt Boeschung eine gesperrte Zelle (Pfad, Kleinkram)?
func _blocked(p: Dictionary, block: Dictionary) -> bool:
	if block.is_empty():
		return false
	var c: Vector2 = p["pos"]
	var e: float = p["reach"]
	var m := Paths.CLEAR_CELL
	for j in range(floori((c.y - e) / m), floori((c.y + e) / m) + 1):
		for i in range(floori((c.x - e) / m), floori((c.x + e) / m) + 1):
			if block.has(Vector2i(i, j)):
				return true
	return false

## Hoehen aus Rivers._base (Gitterwerte wie in der Kachel): base_height_at rundet anders, je nachdem ob die Kachel schon gerechnet ist.
func _fits(f: HeightField, net: Rivers, avoid: Array, spawn: Vector2, p: Dictionary) -> bool:
	var c: Vector2 = p["pos"]
	var lim := f.config.size_m * 0.5 - 60.0
	if absf(c.x) > lim or absf(c.y) > lim or c.distance_to(spawn) < SPAWN_CLEAR:
		return false
	var above := net._base(f, c.x, c.y) - f.water_level
	if above < MIN_ABOVE or above > MAX_ABOVE:
		return false
	for o: Vector2 in avoid:
		if c.distance_to(o) < AVOID_R:
			return false
	var g := Vector2(net._base(f, c.x + 8.0, c.y) - net._base(f, c.x - 8.0, c.y), net._base(f, c.x, c.y + 8.0) - net._base(f, c.x, c.y - 8.0)) / 16.0
	if g.length() > MAX_SLOPE:
		return false
	var lo := INF
	var hi := -INF
	var area := 0.0
	for k in 16:
		var a := k * TAU / 16.0
		var r := radius(p, a)
		area += r * r * PI / 16.0
		var q := c + Vector2.from_angle(a) * r
		var h := net._base(f, q.x, q.y)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	if hi - lo > MAX_RISE or (hi - lo) / (2.0 * float(p["r"])) > MAX_SLOPE:
		return false
	p["level"] = minf(lo, net._base(f, c.x, c.y)) - BELOW
	for k in 24:   # keine Mulde darin, die tiefer waere als der Tuempel
		var q := c + Vector2.from_angle(k * TAU / 8.0) * radius(p, k * TAU / 8.0) * (0.3 + 0.25 * (k / 8))
		if net._base(f, q.x, q.y) < float(p["level"]) - float(p["depth"]) + 0.1:
			return false
	p["area"] = area
	p["reach"] = float(p["r"]) * 1.26 + (hi - float(p["level"])) / BANK + 1.5
	if float(p["level"]) < f.water_level + 0.8:
		return false
	for o in list:
		if c.distance_to(o["pos"]) < float(p["reach"]) + float(o["reach"]) + GAP:
			return false
	for k in 12:   # weder See noch Flussbett oder Becken in Reichweite
		for s: float in [0.0, 0.5, 1.0]:
			var q := c + Vector2.from_angle(k * TAU / 12.0) * (float(p["reach"]) + 4.0) * s
			if f.lake_id_at(q.x, q.y) >= 0 or net._base(f, q.x, q.y) < f.water_level + 0.5 or net.nearest(q.x, q.y).x < Rivers.REACH:
				return false
	for pool: Dictionary in net.pools:
		if c.distance_to(pool["pos"]) < float(p["reach"]) + Rivers.POOL_REACH:
			return false
	return true

## Gelaendehoehe h an (x, z) mit Tuempeln (nur absenken).
func carve(x: float, z: float, h: float) -> float:
	for p: Dictionary in _near(x, z):
		var d := Vector2(x, z) - (p["pos"] as Vector2)
		var reach: float = p["reach"]
		if absf(d.x) >= reach or absf(d.y) >= reach:
			continue
		var l := d.length()
		if l >= reach:
			continue
		var r := radius(p, d.angle())
		var level: float = p["level"]
		var y := level + (l - r) * BANK if l > r else level - float(p["depth"]) * minf((1.0 - l / r) * 2.2, 1.0)
		if l > reach - 1.0:
			y = lerpf(y, h, l - reach + 1.0)
		h = minf(h, y)
	return h

## Spiegel des Tuempels an (x, z) oder -INF.
func water_at(x: float, z: float) -> float:
	for p: Dictionary in _near(x, z):
		var d := Vector2(x, z) - (p["pos"] as Vector2)
		if absf(d.x) < 10.0 and absf(d.y) < 10.0 and d.length() <= radius(p, d.angle()):
			return p["level"]
	return -INF

## Spiegel des Tuempels, in dessen Uferzone (bis `edge` m hinter dem Wasser) der Punkt liegt, sonst -INF: dort wird der Boden schlammig.
func shore_at(x: float, z: float, edge: float) -> float:
	for p: Dictionary in _near(x, z):
		var d := Vector2(x, z) - (p["pos"] as Vector2)
		if absf(d.x) < 10.0 + edge and absf(d.y) < 10.0 + edge and d.length() <= radius(p, d.angle()) + edge:
			return p["level"]
	return -INF

## Wasserflaeche je Tuempel ("Lake..." bekommt das ruhige Seematerial, World.segment_lake_material).
func add_meshes(node: Node3D) -> void:
	for k in list.size():
		var p: Dictionary = list[k]
		var c: Vector2 = p["pos"]
		var y: float = p["level"]
		var verts := PackedVector3Array([Vector3(c.x, y, c.y)])
		var norms := PackedVector3Array([Vector3.UP])
		var idxs := PackedInt32Array()
		var segs := 32
		for q in segs:
			var a := TAU * q / segs
			var r := radius(p, a) + 0.25   # knapp unter die Boeschung, sonst klafft ein Spalt
			verts.append(Vector3(c.x + cos(a) * r, y, c.y + sin(a) * r))
			norms.append(Vector3.UP)
			idxs.append_array([0, 1 + q, 1 + (q + 1) % segs])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_INDEX] = idxs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "LakePond%d" % k
		mi.mesh = mesh
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
