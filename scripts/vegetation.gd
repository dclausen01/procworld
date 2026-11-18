class_name Vegetation
extends Node3D

## Bäume und Gras als je ein MultiMesh (ein Draw-Call pro Typ).
## Verteilung deterministisch aus world_seed: Jitter-Raster, dann Filter nach
## Höhe (Schneegrenze), Neigung, Wassernähe und Feuchte; Baumgruppen entstehen
## über ein niederfrequentes Cluster-Rauschen.

const TREE_SPACING := 7.0
const GRASS_SPACING := 3.5
const TREE_MAX_H := 140.0
const GRASS_MAX_H := 120.0
const TREE_MAX_SLOPE := 0.35
const GRASS_MAX_SLOPE := 0.5
const SHORE_MARGIN := 1.5
## Stammradius am Boden im Baum-Mesh (vor Skalierung); Kollision nutzt ihn.
const TRUNK_RADIUS := 0.35
const GRID_CELL := 8.0
## Nah-Gras: dichtes Raster um den Spieler, deterministisch aus Weltkoordinaten.
const NEAR_RADIUS := 40.0
const NEAR_SPACING := 1.1
const NEAR_SNAP := 8.0
const NEAR_MAX := 6000
const ROCK_SPACING := 10.0
const ROCK_MIN_SLOPE := 0.3
const ROCK_MAX_H := 170.0
const BUSH_SPACING := 8.0
## T17: Ausrichtung an der Geländenormal. Anteil der Hangneigung, dem die Instanz
## folgt, und harte Obergrenze der Kippung (Grad) je Typ.
const TREE_ALIGN := 0.4
const GRASS_ALIGN := 0.5
const BUSH_ALIGN := 1.0
const ROCK_ALIGN := 1.0
const ROCK_MAX_TILT_DEG := 65.0
## Radius des Felsfußes im Mesh (vor Skalierung); das Eingraben prüft diesen Ring.
const ROCK_BASE_R := 0.9
const ROCK_SINK := 0.1

var terrain: HeightField
var tree_xf: Array[Transform3D] = []
var grass_xf: Array[Transform3D] = []
var trees: MultiMeshInstance3D
var grass: MultiMeshInstance3D
var grass_near: MultiMeshInstance3D
var near_xf: Array[Transform3D] = []
## Sammelbare Knoten: Felsbrocken (Hang) und Büsche (feuchtes Flachland).
var rock_xf: Array[Transform3D] = []
var bush_xf: Array[Transform3D] = []
var rocks: MultiMeshInstance3D
var bushes: MultiMeshInstance3D
var near_enabled := true
## Wird dieser Node gesetzt, folgt das Nah-Gras ihm (Spieler).
var follow: Node3D
var _near_key := Vector2i(1 << 30, 1 << 30)
var _tree_grid := {}
var _tree_radius := PackedFloat32Array()

func build(field: HeightField) -> void:
	terrain = field
	_scatter()
	trees = _make_instance("Trees", _tree_mesh(), tree_xf, 0.0)
	grass = _make_instance("Grass", _grass_mesh(), grass_xf, 160.0)
	grass_near = _make_instance("GrassNear", _grass_mesh(), near_xf, 70.0)
	rocks = _make_instance("Rocks", _rock_mesh(), rock_xf, 400.0)
	bushes = _make_instance("Bushes", _bush_mesh(), bush_xf, 300.0)
	_build_tree_grid()

func _process(_delta: float) -> void:
	if follow != null:
		update_near_grass(follow.global_position)

## Stammkreise in ein Raster (Zelle -> Baumindizes): billige Kollision ohne Physik-Nodes.
func _build_tree_grid() -> void:
	_tree_grid.clear()
	_tree_radius.resize(tree_xf.size())
	for k in tree_xf.size():
		var o := tree_xf[k].origin
		_tree_radius[k] = TRUNK_RADIUS * tree_xf[k].basis.x.length()
		var key := Vector2i(floori(o.x / GRID_CELL), floori(o.z / GRID_CELL))
		if not _tree_grid.has(key):
			_tree_grid[key] = PackedInt32Array()
		_tree_grid[key].append(k)

## Schiebt einen Kreis (Mittelpunkt p, Radius r) aus allen Stämmen heraus.
func push_out(p: Vector2, r: float) -> Vector2:
	var cx := floori(p.x / GRID_CELL)
	var cz := floori(p.y / GRID_CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not _tree_grid.has(key):
				continue
			for k: int in _tree_grid[key]:
				var o := tree_xf[k].origin
				var d := p - Vector2(o.x, o.z)
				var need := _tree_radius[k] + r
				var len2 := d.length_squared()
				if _tree_radius[k] <= 0.0:
					continue  # geerntet: kein Stamm mehr
				if len2 < need * need:
					var len := sqrt(len2)
					var dir := d / len if len > 1e-5 else Vector2(1, 0)
					p = Vector2(o.x, o.z) + dir * need
	return p

static func _cell_rand(i: int, j: int, salt: int, seed_v: int) -> float:
	var h := (i * 73856093) ^ (j * 19349663) ^ (salt * 83492791) ^ (seed_v * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0

## Baut das Nah-Gras um `center` neu, sobald sich der 8-m-Rasterpunkt ändert.
## Positionen hängen nur von Weltkoordinaten ab, nicht von der Bewegungshistorie.
func update_near_grass(center: Vector3) -> void:
	var key := Vector2i(roundi(center.x / NEAR_SNAP), roundi(center.z / NEAR_SNAP))
	if key == _near_key or not near_enabled:
		return
	_near_key = key
	near_xf.clear()
	var c := Vector2(key.x, key.y) * NEAR_SNAP
	var seed_v := terrain.config.world_seed
	var i0 := floori((c.x - NEAR_RADIUS) / NEAR_SPACING)
	var i1 := ceili((c.x + NEAR_RADIUS) / NEAR_SPACING)
	var j0 := floori((c.y - NEAR_RADIUS) / NEAR_SPACING)
	var j1 := ceili((c.y + NEAR_RADIUS) / NEAR_SPACING)
	var half := terrain.config.size_m * 0.5 - 8.0
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var x := (i + _cell_rand(i, j, 1, seed_v)) * NEAR_SPACING
			var z := (j + _cell_rand(i, j, 2, seed_v)) * NEAR_SPACING
			if absf(x) > half or absf(z) > half or Vector2(x, z).distance_squared_to(c) > NEAR_RADIUS * NEAR_RADIUS:
				continue
			var h := terrain.height_at(x, z)
			if h < terrain.water_surface_at(x, z) + SHORE_MARGIN or h > GRASS_MAX_H:
				continue
			var m := terrain.moisture_at(x, z)
			if m < 0.3 or _cell_rand(i, j, 3, seed_v) > smoothstep(0.3, 0.6, m) * 0.9:
				continue
			var g := _grad_at(x, z)
			if g.length() > GRASS_MAX_SLOPE:
				continue
			var sc := 1.0 + _cell_rand(i, j, 4, seed_v) * 0.8
			var yaw := _cell_rand(i, j, 5, seed_v) * TAU
			near_xf.append(Transform3D(aligned_basis(g, yaw, Vector3(sc, sc, sc), GRASS_ALIGN), Vector3(x, h - 0.05, z)))
			if near_xf.size() >= NEAR_MAX:
				break
		if near_xf.size() >= NEAR_MAX:
			break
	var mm := grass_near.multimesh
	mm.instance_count = near_xf.size()
	for k in near_xf.size():
		mm.set_instance_transform(k, near_xf[k])

func grass_total() -> int:
	return grass_xf.size() + near_xf.size()

func slope_at(x: float, z: float) -> float:
	return _grad_at(x, z).length()

func _grad_at(x: float, z: float) -> Vector2:
	var e := 1.5
	var dx := terrain.height_at(x + e, z) - terrain.height_at(x - e, z)
	var dz := terrain.height_at(x, z + e) - terrain.height_at(x, z - e)
	return Vector2(dx, dz) / (2.0 * e)

## Geländenormal aus demselben Gradienten wie slope_at.
func normal_at(x: float, z: float) -> Vector3:
	var g := _grad_at(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()

## Basis mit Gierung `yaw` und lokaler Skalierung `sc`, deren Hochachse dem
## Gelände folgt: `align` = Anteil der Hangneigung, begrenzt auf `max_tilt_deg`.
func aligned_basis(grad: Vector2, yaw: float, sc: Vector3, align: float, max_tilt_deg: float = 90.0) -> Basis:
	var n := Vector3(-grad.x, 1.0, -grad.y).normalized()
	var ang := minf(acos(clampf(n.y, -1.0, 1.0)) * align, deg_to_rad(max_tilt_deg))
	var axis := Vector3.UP.cross(n)
	var tilt := Basis()
	if axis.length_squared() > 1e-10 and ang > 1e-6:
		tilt = Basis(axis.normalized(), ang)
	return tilt * Basis(Vector3.UP, yaw) * Basis.from_scale(sc)

## Fels eingraben: Fußring (8 Punkte) darf nirgends über dem Gelände schweben.
func rock_origin(x: float, z: float, b: Basis) -> Vector3:
	var y0 := INF
	for k in 8:
		var a := float(k) / 8.0 * TAU
		var o := b * Vector3(cos(a) * ROCK_BASE_R, 0.0, sin(a) * ROCK_BASE_R)
		y0 = minf(y0, terrain.height_at(x + o.x, z + o.z) - o.y)
	return Vector3(x, y0 - ROCK_SINK, z)

func _scatter() -> void:
	tree_xf.clear()
	grass_xf.clear()
	var seed_v := terrain.config.world_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 17
	var clump := FastNoiseLite.new()
	clump.seed = seed_v + 4242
	clump.frequency = 0.012
	clump.fractal_type = FastNoiseLite.FRACTAL_FBM
	var half := terrain.config.size_m * 0.5 - 8.0
	_scatter_type(rng, clump, TREE_SPACING, true, half)
	_scatter_type(rng, clump, GRASS_SPACING, false, half)
	_scatter_nodes(seed_v, half)

## Felsen und Büsche aus eigenem Zufallsstrom: Baum- und Grasverteilung bleiben unverändert.
func _scatter_nodes(seed_v: int, half: float) -> void:
	rock_xf.clear()
	bush_xf.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 104729 + 31
	var steps := int(half * 2.0 / ROCK_SPACING)
	for j in steps:
		for i in steps:
			var x := -half + (i + rng.randf()) * ROCK_SPACING
			var z := -half + (j + rng.randf()) * ROCK_SPACING
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			var sc := rng.randf_range(0.8, 1.5)
			var h := terrain.height_at(x, z)
			if h < terrain.water_surface_at(x, z) + SHORE_MARGIN or h > ROCK_MAX_H:
				continue
			if slope_at(x, z) < ROCK_MIN_SLOPE or roll > 0.45:
				continue
			var rb := aligned_basis(_grad_at(x, z), yaw, Vector3(sc, sc * 0.8, sc), ROCK_ALIGN, ROCK_MAX_TILT_DEG)
			rock_xf.append(Transform3D(rb, rock_origin(x, z, rb)))
	steps = int(half * 2.0 / BUSH_SPACING)
	for j in steps:
		for i in steps:
			var x := -half + (i + rng.randf()) * BUSH_SPACING
			var z := -half + (j + rng.randf()) * BUSH_SPACING
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			var sc := rng.randf_range(0.8, 1.3)
			var h := terrain.height_at(x, z)
			if h < terrain.water_surface_at(x, z) + SHORE_MARGIN or h > TREE_MAX_H:
				continue
			var m := terrain.moisture_at(x, z)
			if m < 0.4 or slope_at(x, z) > 0.4:
				continue
			if roll > smoothstep(0.4, 0.6, m) * 0.5:
				continue
			bush_xf.append(Transform3D(aligned_basis(_grad_at(x, z), yaw, Vector3(sc, sc, sc), BUSH_ALIGN), Vector3(x, h - 0.05, z)))

## Knoten ein-/ausblenden (Ernte/Nachwachsen): Instanz auf Nullgröße schrumpfen
## bzw. Originaltransform zurücksetzen; geerntete Bäume haben keinen Stamm mehr.
func set_node_active(kind: StringName, idx: int, active: bool) -> void:
	var xf: Array[Transform3D]
	var inst: MultiMeshInstance3D
	match kind:
		&"wood":
			xf = tree_xf
			inst = trees
			_tree_radius[idx] = TRUNK_RADIUS * tree_xf[idx].basis.x.length() if active else 0.0
		&"stone":
			xf = rock_xf
			inst = rocks
		_:
			xf = bush_xf
			inst = bushes
	var t := xf[idx]
	if not active:
		t = Transform3D(Basis().scaled(Vector3.ZERO), t.origin)
	inst.multimesh.set_instance_transform(idx, t)

func _scatter_type(rng: RandomNumberGenerator, clump: FastNoiseLite, spacing: float, is_tree: bool, half: float) -> void:
	var steps := int(half * 2.0 / spacing)
	for j in steps:
		for i in steps:
			# Zufallszahlen immer in gleicher Reihenfolge ziehen -> deterministisch.
			var x := -half + (i + rng.randf()) * spacing
			var z := -half + (j + rng.randf()) * spacing
			var roll := rng.randf()
			var yaw := rng.randf() * TAU
			var sc := rng.randf_range(0.8, 1.4)
			var h := terrain.height_at(x, z)
			var surface := terrain.water_surface_at(x, z)
			if h < surface + SHORE_MARGIN:
				continue
			var m := terrain.moisture_at(x, z)
			var cl := clump.get_noise_2d(x, z) * 0.5 + 0.5
			var sl := slope_at(x, z)
			if is_tree:
				if h > TREE_MAX_H or sl > TREE_MAX_SLOPE or m < 0.42:
					continue
				# Gruppen: Cluster-Rauschen und Feuchte bestimmen die Dichte.
				if roll > smoothstep(0.50, 0.62, cl) * smoothstep(0.42, 0.6, m):
					continue
				var b := aligned_basis(_grad_at(x, z), yaw, Vector3(sc, sc * rng_height(roll), sc), TREE_ALIGN)
				tree_xf.append(Transform3D(b, Vector3(x, h - 0.2, z)))
			else:
				if h > GRASS_MAX_H or sl > GRASS_MAX_SLOPE or m < 0.3:
					continue
				if roll > smoothstep(0.3, 0.6, m) * 0.85:
					continue
				var b := aligned_basis(_grad_at(x, z), yaw, Vector3(sc, sc, sc), GRASS_ALIGN)
				grass_xf.append(Transform3D(b, Vector3(x, h - 0.05, z)))

func rng_height(roll: float) -> float:
	return 0.9 + 0.3 * fposmod(roll * 13.0, 1.0)

func _make_instance(node_name: String, mesh: Mesh, xforms: Array[Transform3D], vis_end: float) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	if vis_end > 0.0:
		inst.visibility_range_end = vis_end
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst

func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	return mat

## Stamm + zwei Kronenstufen in einem Mesh (Vertex-Farben), ca. 9 m hoch.
func _tree_mesh() -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	_cone(d, 0.0, 2.6, 0.35, 0.28, 6, Color(0.30, 0.20, 0.12))
	_cone(d, 2.0, 4.6, 2.2, 0.0, 8, Color(0.12, 0.30, 0.13))
	_cone(d, 4.4, 4.6, 1.6, 0.0, 8, Color(0.15, 0.36, 0.15))
	return _commit(d)

## Felsbrocken: flacher, geschlossener Stumpfkegel in zwei Graustufen.
func _rock_mesh() -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	_cone(d, 0.0, 0.7, 0.9, 0.55, 7, Color(0.42, 0.41, 0.40))
	_cone(d, 0.7, 0.35, 0.55, 0.0, 7, Color(0.50, 0.49, 0.47))
	return _commit(d)

## Busch: breiter, niedriger Kegel in dunklem Grün.
func _bush_mesh() -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	_cone(d, 0.0, 0.5, 0.7, 0.55, 8, Color(0.16, 0.28, 0.08))
	_cone(d, 0.5, 0.6, 0.55, 0.0, 8, Color(0.22, 0.38, 0.10))
	return _commit(d)

## Grasbüschel: fünf schmale Halm-Dreiecke, jeweils Vorder- und Rückseite mit
## gleicher Aufwärtsnormale (sonst wird die Rückseite schwarz); Backface-Culling bleibt an.
func _grass_mesh() -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	var base := Color(0.04, 0.12, 0.02)
	var tip := Color(0.12, 0.30, 0.03)
	for k in 5:
		var a := float(k) / 5.0 * PI
		var dx := cos(a) * 0.14
		var dz := sin(a) * 0.14
		var lean := Vector3(sin(a * 3.0) * 0.10, 0.0, cos(a * 3.0) * 0.10)
		var h := 0.65 + 0.15 * float(k % 3)
		var l := Vector3(-dx, 0, -dz)
		var r := Vector3(dx, 0, dz)
		var t := Vector3(0, h, 0) + lean
		_tri(d, [l, t, r], [Vector3.UP, Vector3.UP, Vector3.UP], [base, tip, base])
		_tri(d, [l, r, t], [Vector3.UP, Vector3.UP, Vector3.UP], [base, base, tip])
	return _commit(d)

## Geschlossener Kegel(stumpf): Mantel, Bodenkappe und (bei r1 > 0) Deckelkappe.
## Wicklung wie Godot sie erwartet (im Uhrzeigersinn von aussen).
func _cone(d: Dictionary, y0: float, h: float, r0: float, r1: float, sides: int, col: Color) -> void:
	var apex := r1 <= 0.0
	for s in sides:
		var n := (s + 1) % sides
		var a0 := float(s) / float(sides) * TAU
		var a1 := float(n) / float(sides) * TAU
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var bs := d0 * r0 + Vector3(0, y0, 0)
		var bn := d1 * r0 + Vector3(0, y0, 0)
		var ts := d0 * r1 + Vector3(0, y0 + h, 0)
		var tn := d1 * r1 + Vector3(0, y0 + h, 0)
		var dark := col.darkened(0.25)
		if apex:
			_tri(d, [bs, bn, ts], [d0, d1, (d0 + d1).normalized()], [dark, dark, col])
		else:
			_tri(d, [bs, bn, ts], [d0, d1, d0], [dark, dark, col])
			_tri(d, [bn, tn, ts], [d1, d1, d0], [dark, col, col])
			var top := Vector3(0, y0 + h, 0)
			_tri(d, [top, ts, tn], [Vector3.UP, Vector3.UP, Vector3.UP], [col, col, col])
		var bottom := Vector3(0, y0, 0)
		_tri(d, [bottom, bn, bs], [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN], [dark, dark, dark])

func _tri(d: Dictionary, p: Array, n: Array, c: Array) -> void:
	var b: int = d["v"].size()
	for q in 3:
		d["v"].append(p[q])
		d["n"].append(n[q])
		d["c"].append(c[q])
	d["i"].append_array([b, b + 1, b + 2])

func _commit(d: Dictionary) -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = d["v"]
	arrays[Mesh.ARRAY_NORMAL] = d["n"]
	arrays[Mesh.ARRAY_COLOR] = d["c"]
	arrays[Mesh.ARRAY_INDEX] = d["i"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material())
	return mesh
