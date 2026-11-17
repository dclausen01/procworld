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

var terrain: HeightField
var tree_xf: Array[Transform3D] = []
var grass_xf: Array[Transform3D] = []
var trees: MultiMeshInstance3D
var grass: MultiMeshInstance3D

func build(field: HeightField) -> void:
	terrain = field
	_scatter()
	trees = _make_instance("Trees", _tree_mesh(), tree_xf, 0.0)
	grass = _make_instance("Grass", _grass_mesh(), grass_xf, 160.0)

func slope_at(x: float, z: float) -> float:
	var e := 1.5
	var dx := terrain.height_at(x + e, z) - terrain.height_at(x - e, z)
	var dz := terrain.height_at(x, z + e) - terrain.height_at(x, z - e)
	return Vector2(dx, dz).length() / (2.0 * e)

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
				var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * rng_height(roll), sc))
				tree_xf.append(Transform3D(b, Vector3(x, h - 0.2, z)))
			else:
				if h > GRASS_MAX_H or sl > GRASS_MAX_SLOPE or m < 0.3:
					continue
				if roll > smoothstep(0.3, 0.6, m) * 0.85:
					continue
				var b := Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc))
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
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

## Stamm + zwei Kronenstufen in einem Mesh (Vertex-Farben), ca. 9 m hoch.
func _tree_mesh() -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	_cone(d, 0.0, 2.6, 0.35, 0.28, 6, Color(0.30, 0.20, 0.12))
	_cone(d, 2.0, 4.6, 2.2, 0.0, 8, Color(0.12, 0.30, 0.13))
	_cone(d, 4.4, 4.6, 1.6, 0.0, 8, Color(0.15, 0.36, 0.15))
	return _commit(d)

## Grasbüschel: drei gekreuzte Halm-Dreiecke.
func _grass_mesh() -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	for k in 3:
		var a := float(k) / 3.0 * PI
		var dx := cos(a) * 0.25
		var dz := sin(a) * 0.25
		var b: int = d["v"].size()
		d["v"].append_array([Vector3(-dx, 0, -dz), Vector3(dx, 0, dz), Vector3(0, 0.7, 0)])
		for q in 3:
			d["n"].append(Vector3.UP)
		d["c"].append_array([Color(0.22, 0.34, 0.12), Color(0.22, 0.34, 0.12), Color(0.46, 0.58, 0.22)])
		d["i"].append_array([b, b + 1, b + 2])
	return _commit(d)

func _cone(d: Dictionary, y0: float, h: float, r0: float, r1: float, sides: int, col: Color) -> void:
	var b: int = d["v"].size()
	for s in sides:
		var a := float(s) / float(sides) * TAU
		var dir := Vector3(cos(a), 0, sin(a))
		d["v"].append(dir * r0 + Vector3(0, y0, 0))
		d["v"].append(dir * r1 + Vector3(0, y0 + h, 0))
		d["n"].append(dir)
		d["n"].append(dir)
		d["c"].append(col.darkened(0.25))
		d["c"].append(col)
	for s in sides:
		var n := (s + 1) % sides
		var a0 := b + s * 2
		var a1 := b + n * 2
		d["i"].append_array([a0, a1, a0 + 1, a1, a1 + 1, a0 + 1])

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
