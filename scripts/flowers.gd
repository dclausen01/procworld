class_name Flowers
extends Node3D

## T34: Dekorative Blumen als ein MultiMesh (ein Draw-Call), rein optisch, ohne Ernte und ohne Kollision.
## Verteilung deterministisch aus world_seed (eigener Zufallsstrom, Baeume/Gras bleiben unveraendert):
## Jitter-Raster, nur auf feuchter Wiese, ueber dem Sandstreifen, unter der Alpin-Toenung, auf flachem Grund;
## Flecken aus Cluster-Rauschen, je Fleck ueberwiegend eine Farbe.

const SPACING := 1.5
const MIN_MOISTURE := 0.5
const MAX_H := 100.0              ## unter der Alpin-Toenung (ab 110 m) und weit unter der Schneegrenze (165 m)
const MAX_SLOPE := 0.28           ## flacher als Fels (ROCK_MIN_SLOPE 0.3)
const MIN_ABOVE_WATER := 5.0      ## Sandgrenze im Gelaende-Shader: 2,4 m +- 2 m (max. ~4,4 m)
const PATCH_FREQ := 0.035         ## Fleckengroesse ~ 30 m
const PATCH_LO := 0.60            ## T73: vorher 0,5 / 0,64: engere Schwelle = kleinere, klar abgegrenzte Flecken mit kahlen Flaechen dazwischen
const PATCH_HI := 0.68
const FILL := 1.0                 ## Dichte im Fleck (Anteil der Rasterpunkte)
const MIXED := 0.2                ## Anteil abweichender Farben im Fleck
const STEM_H := 0.5
## Bluetenfarben (sRGB): weiss, gelb, rosa-rot, blau-violett
const PALETTE: Array[Color] = [Color(0.96, 0.96, 0.92), Color(1.0, 0.84, 0.18), Color(0.93, 0.28, 0.42), Color(0.45, 0.48, 0.97)]

var terrain: HeightField
## Sperrzonen wie bei Vegetation.avoid (x = Mitte x, y = Radius, z = Mitte z); vor build() setzen.
var avoid: Array[Vector3] = []
var path_cells := {}   ## T426: wie Vegetation.path_cells
var xf: Array[Transform3D] = []
var color_idx := PackedInt32Array()
## Rasterpunkte, die alle Standortfilter bestanden haben (vor dem Fleckenfilter): Bezug fuer die Dichte.
var eligible := 0
## T43: Grundflaechen gebauter Boeden; Blumen darin sind ausgeblendet (Nullskala), nach Abriss wieder da.
var blocked: Array[Rect2] = []
var _hidden := {}
var mmi: MultiMeshInstance3D
var material: ShaderMaterial

## T88: ab dieser Weltkantenlaenge (m) erzeugt die Welt die Blumen im Hintergrund (build_async), damit der Start nicht auf rein Dekoratives wartet.
const ASYNC_MIN_SIZE := 1500.0

var _task := -1
var done := false   ## Streuung und MultiMesh fertig

func build(field: HeightField) -> void:
	terrain = field
	_scatter()
	_make_material()
	_make_multimesh()

## T93: Kachelmodus: nur Material und Gelaende; die Blumen kommen kachelweise (gen_rect / make_tile_mmi) von Vegetation.
func build_tiled(field: HeightField) -> void:
	terrain = field
	_make_material()
	done = true

## T88: Streuung auf einem Arbeits-Thread (nur Lesezugriffe auf die Hoehenkarte, eigener Zufallsstrom -> gleiches Ergebnis wie build()),
## MultiMesh danach im Hauptthread (_process). Das Material steht sofort (Wetter/Jahreszeit setzen Parameter darauf).
func build_async(field: HeightField) -> void:
	terrain = field
	_make_material()
	_task = WorkerThreadPool.add_task(_scatter, false, "Flowers")

func _process(_delta: float) -> void:
	if _task >= 0 and WorkerThreadPool.is_task_completed(_task):
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1
		_make_multimesh()
		if not blocked.is_empty():
			apply_blocked(blocked, Rect2(-1.0e9, -1.0e9, 2.0e9, 2.0e9))

func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1

## T200: Schnee-Angaben des Gelaendes am Fusspunkt fuer den Blumen-Shader: floor = Wasserabstand-Faktor (wie terrain.gdshader smoothstep(0,15..0,6) der
## Hoehe ueber dem Bezugswasser) in 15 Stufen (+1, damit 0 "keine Angabe" bleibt), fract = Normale.y (Gelaendeneigung, 1 m Differenzen).
func snow_pack(o: Vector3) -> float:
	if terrain == null:
		return 0.0
	var dx := terrain.height_at(o.x + 0.5, o.z) - terrain.height_at(o.x - 0.5, o.z)
	var dz := terrain.height_at(o.x, o.z + 0.5) - terrain.height_at(o.x, o.z - 0.5)
	var ny := Vector3(-dx, 1.0, -dz).normalized().y
	var k := smoothstep(0.15, 0.6, terrain.above_water_at(o.x, o.z))
	return 1.0 + floor(k * 14.0 + 0.5) + minf(ny, 0.999)

func _make_material() -> void:
	material = ShaderMaterial.new()
	material.shader = load("res://shaders/flower.gdshader")

func _make_multimesh() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _mesh()
	mm.instance_count = xf.size()
	for k in xf.size():
		mm.set_instance_transform(k, xf[k])
		var petal := PALETTE[color_idx[k]].srgb_to_linear()
		if Vegetation.variety:
			petal = petal * flower_tint(xf[k].origin)   # T85: leichte Helligkeits-/Farbtonabweichung je Blume
		petal.a = snow_pack(xf[k].origin)   # T200
		mm.set_instance_custom_data(k, petal)
	mmi = MultiMeshInstance3D.new()
	mmi.name = "Flowers"
	mmi.multimesh = mm
	mmi.material_override = material
	# Keine visibility_range: sie misst zur Mitte des MultiMesh (hier: ganze Karte), nicht zum einzelnen Blumenbeet;
	# ausserhalb von ~140 m um den Ursprung waeren sonst ALLE Blumen weg (im Render gemessen: 0 Draw-Calls).
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	done = true

## T85: Tonung einer Blume (Helligkeit +-8 %, warm/kalt +-3,5 %), deterministisch aus Seed und Position.
func flower_tint(origin: Vector3) -> Color:
	var ci := floori(origin.x * 8.0)
	var cj := floori(origin.z * 8.0)
	var sd := terrain.config.world_seed
	var b := 1.0 + (Vegetation._cell_rand(ci, cj, 53, sd) * 2.0 - 1.0) * Vegetation.TINT_BRIGHT
	var w := (Vegetation._cell_rand(ci, cj, 154, sd) * 2.0 - 1.0) * Vegetation.TINT_WARM
	return Color(b * (1.0 + w), b, b * (1.0 - w), 1.0)

func apply_blocked(rects: Array[Rect2], dirty: Rect2) -> void:
	blocked = rects
	if mmi == null:   # T88: noch im Hintergrund; _process wendet `blocked` nach dem Bau an
		return
	var mm := mmi.multimesh
	for k in xf.size():
		var o := xf[k].origin
		if not dirty.has_point(Vector2(o.x, o.z)):
			continue
		var hide := Builder.covered(rects, o.x, o.z)
		if hide == _hidden.has(k):
			continue
		if hide:
			_hidden[k] = true
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), o))
		else:
			_hidden.erase(k)
			mm.set_instance_transform(k, xf[k])

func hidden_count() -> int:
	return _hidden.size()

func _avoided(x: float, z: float) -> bool:
	if not path_cells.is_empty() and path_cells.has(Vector2i(floori(x / Paths.CLEAR_CELL), floori(z / Paths.CLEAR_CELL))):
		return true
	for a in avoid:
		if (x - a.x) * (x - a.x) + (z - a.z) * (z - a.z) < a.y * a.y:
			return true
	return false

func _scatter() -> void:
	xf.clear()
	color_idx.clear()
	eligible = 0
	var seed_v := terrain.config.world_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 15485863 + 977
	var patch := FastNoiseLite.new()
	patch.seed = seed_v + 91
	patch.frequency = PATCH_FREQ
	patch.fractal_type = FastNoiseLite.FRACTAL_FBM
	var tone := FastNoiseLite.new()
	tone.seed = seed_v + 173
	tone.frequency = 0.018
	var half := terrain.config.size_m * 0.5 - 8.0
	var steps := int(half * 2.0 / SPACING)
	# T88: Zeilenbaender auf mehreren Kernen (ParScatter): 7 Ziehungen = 13 RNG-Schritte je Zelle; Ergebnis bitgleich zur sequentiellen Version
	var res := ParScatter.run(rng, steps, steps, 13, func(r: RandomNumberGenerator, j0: int, j1: int, out: Dictionary) -> void:
		_band(r, patch, tone, half, steps, j0, j1, out))
	for out: Dictionary in res:
		eligible += int(out.get("eligible", 0))
		for t: Transform3D in out.get("xf", []):
			xf.append(t)
		color_idx.append_array(out.get("ci", PackedInt32Array()))

func _band(rng: RandomNumberGenerator, patch: FastNoiseLite, tone: FastNoiseLite, half: float, steps: int, j0: int, j1: int, out: Dictionary) -> void:
	var xfs: Array[Transform3D] = []
	var cis := PackedInt32Array()
	var counts := [0]
	for j in range(j0, j1):
		for i in steps:
			_cell(rng, patch, tone, half, i, j, xfs, cis, counts)
	out["xf"] = xfs
	out["ci"] = cis
	out["eligible"] = counts[0]

## Eine Rasterzelle: 7 Ziehungen (13 RNG-Schritte). counts[0] zaehlt die geeigneten Standorte.
func _cell(rng: RandomNumberGenerator, patch: FastNoiseLite, tone: FastNoiseLite, half: float, i: int, j: int, xfs: Array[Transform3D], cis: PackedInt32Array, counts: Array) -> void:
	# Zufallszahlen immer in gleicher Reihenfolge ziehen -> deterministisch.
	var x := -half + (i + rng.randf()) * SPACING
	var z := -half + (j + rng.randf()) * SPACING
	var roll := rng.randf()
	var mix_roll := rng.randf()
	var alt := rng.randi() % PALETTE.size()
	var yaw := rng.randf() * TAU
	var sc := rng.randf_range(0.8, 1.35)
	if _avoided(x, z) or not site_ok(terrain, x, z):
		return
	counts[0] += 1
	var c := patch.get_noise_2d(x, z) * 0.5 + 0.5
	if roll > smoothstep(PATCH_LO, PATCH_HI, c) * FILL:
		return
	var t := tone.get_noise_2d(x, z) * 0.5 + 0.5
	# Rauschwert periodisch auf die Palette abbilden: gleichmaessige Farbanteile unabhaengig von der Rauschverteilung
	var ci := int(floorf(fposmod(t * 3.0, 1.0) * float(PALETTE.size()))) % PALETTE.size()
	if mix_roll < MIXED:
		ci = alt
	var h := terrain.height_at(x, z)
	xfs.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc, sc)), Vector3(x, h - 0.03, z)))
	cis.append(ci)

## T93: Blumen einer Kachel [x0,x1) x [z0,z1) (Zellen, deren Ursprung darin liegt) aus dem RNG-Sprung: gleiche Instanzen wie _scatter().
func gen_rect(x0: float, z0: float, x1: float, z1: float) -> Dictionary:
	var seed_v := terrain.config.world_seed
	var base := RandomNumberGenerator.new()
	base.seed = seed_v * 15485863 + 977
	var patch := FastNoiseLite.new()
	patch.seed = seed_v + 91
	patch.frequency = PATCH_FREQ
	patch.fractal_type = FastNoiseLite.FRACTAL_FBM
	var tone := FastNoiseLite.new()
	tone.seed = seed_v + 173
	tone.frequency = 0.018
	var half := terrain.config.size_m * 0.5 - 8.0
	var steps := int(half * 2.0 / SPACING)
	var r := Vegetation.cell_range(x0, x1, half, SPACING, steps)
	var q := Vegetation.cell_range(z0, z1, half, SPACING, steps)
	var xfs: Array[Transform3D] = []
	var cis := PackedInt32Array()
	var counts := [0]
	var rng := RandomNumberGenerator.new()
	for j in range(q.x, q.y):
		rng.state = ParScatter.jump(base.state, (j * steps + r.x) * 13)
		for i in range(r.x, r.y):
			_cell(rng, patch, tone, half, i, j, xfs, cis, counts)
	return {"xf": xfs, "ci": cis, "eligible": counts[0]}

## T93: MultiMeshInstance fuer eine Kachel (haengt an dieses Node); `blocked` blendet Blumen unter Boeden aus.
func make_tile_mmi(xfs: Array[Transform3D], cis: PackedInt32Array, rects: Array[Rect2]) -> MultiMeshInstance3D:
	if material == null:
		_make_material()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = _flower_mesh_cached()
	mm.instance_count = xfs.size()
	for k in xfs.size():
		var o := xfs[k].origin
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), o) if Builder.covered(rects, o.x, o.z) else xfs[k])
		var petal := PALETTE[cis[k]].srgb_to_linear()
		if Vegetation.variety:
			petal = petal * flower_tint(xfs[k].origin)
		petal.a = snow_pack(o)   # T200
		mm.set_instance_custom_data(k, petal)
	var inst := MultiMeshInstance3D.new()
	inst.name = "FlowersTile"
	inst.multimesh = mm
	inst.material_override = material
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst

var _mesh_cache: ArrayMesh
func _flower_mesh_cached() -> ArrayMesh:
	if _mesh_cache == null:
		_mesh_cache = _mesh()
	return _mesh_cache

## T73: Verteilungskennzahlen auf 10x10-m-Zellen ueber den geeigneten Standorten (Zellmitte erfuellt site_ok):
## {cells (geeignete Zellen), bare (davon ohne Blume), bare_share, clusters (4-zusammenhaengende bluehende Zellen), mean_cluster (Zellen je Cluster),
## max_cluster, mean_diam_m (Durchmesser eines flaechengleichen Kreises)}
func patch_stats() -> Dictionary:
	var cs := 10.0
	var half := terrain.config.size_m * 0.5
	var n := int(half * 2.0 / cs)
	var count := {}
	for t in xf:
		var key := Vector2i(int(floor((t.origin.x + half) / cs)), int(floor((t.origin.z + half) / cs)))
		count[key] = int(count.get(key, 0)) + 1
	var cells := 0
	var bare := 0
	for j in n:
		for i in n:
			var x := -half + (float(i) + 0.5) * cs
			var z := -half + (float(j) + 0.5) * cs
			if not site_ok(terrain, x, z):
				continue
			cells += 1
			if not count.has(Vector2i(i, j)):
				bare += 1
	var seen := {}
	var sizes: Array[int] = []
	for key in count:
		if seen.has(key):
			continue
		var stack: Array[Vector2i] = [key]
		seen[key] = true
		var sz := 0
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			sz += 1
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var q: Vector2i = c + d
				if count.has(q) and not seen.has(q):
					seen[q] = true
					stack.append(q)
		sizes.append(sz)
	var total := 0
	var mx := 0
	for z in sizes:
		total += z
		mx = maxi(mx, z)
	var mean_cells := float(total) / maxf(float(sizes.size()), 1.0)
	return {"cells": cells, "bare": bare, "bare_share": float(bare) / maxf(float(cells), 1.0), "clusters": sizes.size(), "mean_cluster": mean_cells,
		"max_cluster": mx, "mean_diam_m": 2.0 * sqrt(mean_cells * cs * cs / PI)}

## T73: Spiegel des Shader-Filters: wie viele Instanzen bluehen bei Bluetenanteil `bloom` (Hash je Instanz-ID wie in flower.gdshader).
static func visible_count(instances: int, bloom: float) -> int:
	var n := 0
	for k in instances:
		var v := sin(float(k) * 12.9898) * 43758.5453
		if v - floor(v) < bloom:
			n += 1
	return n

## Standortfilter (auch fuer Tests): feuchte Wiese ueber dem Sandstreifen, unter der Alpin-Toenung, flach.
static func site_ok(field: HeightField, x: float, z: float) -> bool:
	var h := field.height_at(x, z)
	if h - field.water_surface_at(x, z) < MIN_ABOVE_WATER or h > MAX_H:
		return false
	if field.moisture_at(x, z) < MIN_MOISTURE:
		return false
	return slope(field, x, z) <= MAX_SLOPE

static func slope(field: HeightField, x: float, z: float) -> float:
	var e := 1.5
	var dx := field.height_at(x + e, z) - field.height_at(x - e, z)
	var dz := field.height_at(x, z + e) - field.height_at(x, z - e)
	return Vector2(dx, dz).length() / (2.0 * e)

## Stiel (3-seitiges Prisma, gruen) + sechseckige Bluete (Mitte gelb, Rand = Instanzfarbe) + zwei Blaetter.
func _mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var stem_c := Color(0.20, 0.42, 0.14).srgb_to_linear()
	var stem_c2 := Color(0.28, 0.52, 0.18).srgb_to_linear()
	var r := 0.012
	for k in 3:
		var a0 := float(k) / 3.0 * TAU
		var a1 := float(k + 1) / 3.0 * TAU
		var b := verts.size()
		var n := Vector3(cos((a0 + a1) * 0.5), 0.0, sin((a0 + a1) * 0.5))
		for p in [Vector3(cos(a0) * r, 0.0, sin(a0) * r), Vector3(cos(a1) * r, 0.0, sin(a1) * r), Vector3(cos(a1) * r * 0.7, STEM_H, sin(a1) * r * 0.7), Vector3(cos(a0) * r * 0.7, STEM_H, sin(a0) * r * 0.7)]:
			verts.append(p)
			norms.append(n)
			cols.append(Color(stem_c.r, stem_c.g, stem_c.b, 0.0))
		idx.append_array([b, b + 1, b + 2, b, b + 2, b + 3])
	# Blaetter (zwei flache Dreiecke, schraeg nach aussen)
	for k in 2:
		var ang := float(k) * PI + 0.6
		var d := Vector3(cos(ang), 0.0, sin(ang))
		var side := Vector3(-d.z, 0.0, d.x)
		var b := verts.size()
		for p in [Vector3(0, 0.08, 0) + side * 0.02, Vector3(0, 0.08, 0) - side * 0.02, Vector3(0, 0.2, 0) + d * 0.13]:
			verts.append(p)
			norms.append(Vector3.UP)
			cols.append(Color(stem_c2.r, stem_c2.g, stem_c2.b, 0.0))
		idx.append_array([b, b + 1, b + 2])
	# Bluete: Faecher aus 6 Dreiecken, leicht nach oben gewoelbt
	var top := Vector3(0, STEM_H, 0)
	var rad := 0.1
	var cb := verts.size()
	verts.append(top + Vector3(0, 0.02, 0))
	norms.append(Vector3.UP)
	var heart := PALETTE[1].srgb_to_linear()
	cols.append(Color(heart.r, heart.g * 0.9, 0.02, 0.0))   # Herz: gelb, Maske 0
	for k in 6:
		var a := float(k) / 6.0 * TAU
		verts.append(top + Vector3(cos(a) * rad, -0.01, sin(a) * rad))
		norms.append(Vector3.UP)
		cols.append(Color(1, 1, 1, 1.0))
	for k in 6:
		idx.append_array([cb, cb + 1 + k, cb + 1 + (k + 1) % 6])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m
