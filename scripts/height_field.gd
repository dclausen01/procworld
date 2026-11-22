class_name HeightField
extends Node3D

## Baut aus Noise eine Höhenkarte und daraus ein Mesh.
## Godot hat kein eingebautes Terrain-System — die Landschaft ist ein
## ArrayMesh mit Vertex-Farben (Biome), keine Splatmap-Textur.

signal generated

var config: WorldConfig
var heights := PackedFloat32Array()
var cell := 0.0
var peak := Vector3.ZERO
## Höhe der Wasseroberfläche in Metern über dem tiefsten Punkt.
var water_level := 0.0
## Binnenseen aus der Senkenfüllung (Hydrologie Stufe 1).
var lake_map: LakeMap

var _base: FastNoiseLite
var _warp: FastNoiseLite
var _ridge: FastNoiseLite
var _crag: FastNoiseLite
var _moist: FastNoiseLite

func generate(cfg: WorldConfig) -> void:
	config = cfg
	cell = cfg.size_m / float(cfg.resolution - 1)
	_make_noise()
	_sample_heights()
	_normalize_heights()
	lake_map = LakeMap.new()
	lake_map.compute(heights, config.resolution, cell, water_level)
	_build_mesh()
	generated.emit()

## T77: Schwellen der Schroffheits-Zonen (Rauschen 0..1); die Gratstaerke ausserhalb liefert WorldConfig.ridge_soft
const CRAG_LO := 0.62
const CRAG_HI := 0.72

func _make_noise() -> void:
	var s := config.world_seed
	_base = _noise(s, 0.0016, FastNoiseLite.FRACTAL_FBM, 4)
	_warp = _noise(s + 7, 0.0011, FastNoiseLite.FRACTAL_FBM, 2)
	_ridge = _noise(s + 91, 0.0026, FastNoiseLite.FRACTAL_RIDGED, 4)
	_crag = _noise(s + 313, 0.0030, FastNoiseLite.FRACTAL_FBM, 2)
	_moist = _noise(s + 4242, config.moisture_frequency, FastNoiseLite.FRACTAL_FBM, 3)

func _noise(seed_value: int, freq: float, fractal: int, octaves: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_value
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX
	n.frequency = freq
	n.fractal_type = fractal
	n.fractal_octaves = octaves
	n.fractal_gain = 0.5
	return n

## Rohhöhe in Metern: Kontinent + geridgte Berge, davor Domain Warping.
func h_at(x: float, z: float) -> float:
	var ox := _warp.get_noise_2d(x, z) * 45.0
	var oz := _warp.get_noise_2d(x + 731.0, z - 407.0) * 45.0
	var wx := x + ox
	var wz := z + oz
	var cont := _base.get_noise_2d(wx, wz)
	var rg := 1.0 - absf(_ridge.get_noise_2d(wx, wz))
	rg = rg * rg
	# T77: Berge sind ueberwiegend sanfter (Grat-Anteil SOFT_RIDGE); nur in `crag`-Zonen bleibt der volle, schroffe Grat
	var crag := smoothstep(CRAG_LO, CRAG_HI, _crag.get_noise_2d(wx, wz) * 0.5 + 0.5)
	rg = rg * lerpf(config.ridge_soft, 1.0, crag)
	var mask := smoothstep(-0.15, 0.50, cont)
	return cont * 70.0 + 30.0 + rg * 200.0 * mask

func _sample_heights() -> void:
	var n := config.resolution
	heights.resize(n * n)
	for j in n:
		for i in n:
			heights[j * n + i] = h_at((i - n * 0.5) * cell, (j - n * 0.5) * cell)

## FBM ist nicht gleichmässig verteilt. Ohne Perzentil-Normalisierung liegt
## die halbe Welt unter Wasser und das Bild zeigt eine Insel.
## Auf den echten Wertebereich normieren (nicht auf ein Perzentil), damit die
## Spitze exakt max_height_m erreicht; der Wasserstand ist das sea_fraction-
## Perzentil und wird mitverschoben.
func _normalize_heights() -> void:
	var sorted := heights.duplicate()
	sorted.sort()
	var lo: float = sorted[0]
	var hi: float = sorted[sorted.size() - 1]
	if hi - lo < 1.0:
		return
	var sea_raw: float = sorted[int(sorted.size() * config.sea_fraction)]
	var span := hi - lo
	for k in heights.size():
		heights[k] = (heights[k] - lo) / span * config.max_height_m
	water_level = (sea_raw - lo) / span * config.max_height_m

func moisture_at(x: float, z: float) -> float:
	return clampf(_moist.get_noise_2d(x, z) * 0.5 + 0.5, 0.0, 1.0)

## Bilineare Höhe an einer Weltposition — Basis für Lauf-Controller u.ä.
func height_at(x: float, z: float) -> float:
	var n := config.resolution
	var fx := x / cell + n * 0.5
	var fz := z / cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	var h00 := heights[j * n + i]
	var h10 := heights[j * n + i + 1]
	var h01 := heights[(j + 1) * n + i]
	var h11 := heights[(j + 1) * n + i + 1]
	return lerp(lerp(h00, h10, tx), lerp(h01, h11, tx), tz)

## T77: Steigungskennzahlen ueber alle Landzellen (Hoehe > Wasserstand), Gefaelle aus zentralen Differenzen:
## {land_cells, over45 (Anteil mit Gefaelle > 1,0), over60 (> tan 60 Grad), max_h}
func slope_stats() -> Dictionary:
	var n := config.resolution
	var land := 0
	var s45 := 0
	var s60 := 0
	var mx := 0.0
	for j in range(1, n - 1):
		for i in range(1, n - 1):
			var h := heights[j * n + i]
			mx = maxf(mx, h)
			if h <= water_level:
				continue
			land += 1
			var gx := (heights[j * n + i + 1] - heights[j * n + i - 1]) / (2.0 * cell)
			var gz := (heights[(j + 1) * n + i] - heights[(j - 1) * n + i]) / (2.0 * cell)
			var g := sqrt(gx * gx + gz * gz)
			if g > 1.0:
				s45 += 1
			if g > 1.7320508:
				s60 += 1
	return {"land_cells": land, "over45": float(s45) / maxf(float(land), 1.0), "over60": float(s60) / maxf(float(land), 1.0), "max_h": mx}

## Spawn-Punkt (x, z): Land nahe der Kartenmitte, 4-60 m ueber dem Meer. Gemeinsame Quelle fuer Spieler und POI-Platzierung.
func find_spawn() -> Vector2:
	var best := Vector2.ZERO
	var best_d := 1e18
	var n := config.resolution
	for j in range(4, n - 4, 2):
		for i in range(4, n - 4, 2):
			var h := heights[j * n + i]
			if h < water_level + 4.0 or h > water_level + 60.0:
				continue
			var p := Vector2((i - n * 0.5) * cell, (j - n * 0.5) * cell)
			if p.length_squared() < best_d:
				best_d = p.length_squared()
				best = p
	return best

## Höhe der Wasseroberfläche an einer Position: Seespiegel, sonst Meeresspiegel.
func water_surface_at(x: float, z: float) -> float:
	var n := config.resolution
	var i := clampi(roundi(x / cell + n * 0.5), 0, n - 1)
	var j := clampi(roundi(z / cell + n * 0.5), 0, n - 1)
	var id := lake_map.lake_id[j * n + i]
	if id >= 0:
		return lake_map.lakes[id]["level"]
	return water_level

## T25: Hoehe ueber dem Bezugswasser je Vertex (== UV2.x im Mesh) und bilineare Abfrage.
var shore_above := PackedFloat32Array()

func above_water_at(x: float, z: float) -> float:
	var n := config.resolution
	var fx := x / cell + n * 0.5
	var fz := z / cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	return lerpf(lerpf(shore_above[j * n + i], shore_above[j * n + i + 1], tx), lerpf(shore_above[(j + 1) * n + i], shore_above[(j + 1) * n + i + 1], tx), tz)

## T25: Gelaende-Shader-Material (Uniforms: water_level, detail_on, ...).
var terrain_material: ShaderMaterial
## T87: Gelaende als Kacheln mit LOD (true) oder wie vor T87 ein Einzelmesh (false, Vergleichsmessung).
static var chunked := true
var chunks: TerrainChunks

func _build_mesh() -> void:
	var n := config.resolution
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	# T25: Bezugswasserhoehe je Vertex (Meer oder naher See, <= 3 Zellen Abstand) -> Sand-Shader.
	var ref := PackedFloat32Array()
	ref.resize(n * n)
	ref.fill(water_level)
	for lake in lake_map.lakes:
		for c: int in lake["cells"]:
			var ci := c % n
			var cj := c / n
			for dj in range(maxi(cj - 3, 0), mini(cj + 4, n)):
				for di in range(maxi(ci - 3, 0), mini(ci + 4, n)):
					ref[dj * n + di] = lake["level"]
	verts.resize(n * n)
	norms.resize(n * n)
	cols.resize(n * n)
	uvs.resize(n * n)
	uv2s.resize(n * n)

	for j in n:
		for i in n:
			var idx := j * n + i
			var x := (i - n * 0.5) * cell
			var z := (j - n * 0.5) * cell
			var h := heights[idx]
			verts[idx] = Vector3(x, h, z)
			if h > peak.y:
				peak = verts[idx]

			var hl := heights[j * n + maxi(i - 1, 0)]
			var hr := heights[j * n + mini(i + 1, n - 1)]
			var hd := heights[maxi(j - 1, 0) * n + i]
			var hu := heights[mini(j + 1, n - 1) * n + i]
			var nr := Vector3(hl - hr, 2.0 * cell, hd - hu).normalized()
			norms[idx] = nr
			uvs[idx] = Vector2(float(i) / float(n - 1), float(j) / float(n - 1)) * 40.0
			uv2s[idx] = Vector2(h - ref[idx], 0.0)
			cols[idx] = _biome_color(h, 1.0 - nr.y, moisture_at(x, z))

	var idxs := PackedInt32Array()
	if not chunked:
		idxs.resize((n - 1) * (n - 1) * 6)
		var k := 0
		for j in n - 1:
			for i in n - 1:
				var a := j * n + i
				var b := a + 1
				var c := a + n
				var d := c + 1
				# Godot: Vorderseite = Uhrzeigersinn (von oben, +y). Sonst wird die
				# Oberseite weggeschnitten und man sieht das Gelände von innen.
				idxs[k] = a
				idxs[k + 1] = b
				idxs[k + 2] = c
				idxs[k + 3] = b
				idxs[k + 4] = d
				idxs[k + 5] = c
				k += 6

	if edge_apron:
		_add_edge_apron(verts, norms, cols, uvs, uv2s, idxs)

	shore_above.resize(n * n)
	for q in n * n:
		shore_above[q] = uv2s[q].x
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idxs

	var mesh := ArrayMesh.new()
	if chunked:
		if edge_apron:
			mesh = _compact_mesh(arrays)
	else:
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	terrain_material = ShaderMaterial.new()
	terrain_material.shader = load("res://shaders/terrain.gdshader")
	terrain_material.set_shader_parameter("water_level", water_level)

	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = terrain_material
	if chunked:
		# T87: Kacheln mit LOD; die Randschuerze (Gitterrand voller Aufloesung) ist ein eigenes Mesh im selben Material
		mi.name = "EdgeApron"
		add_child(mi)
		chunks = TerrainChunks.new()
		add_child(chunks)
		chunks.build(self, terrain_material, verts, norms, cols, uvs, uv2s)
	else:
		mi.name = "TerrainMesh"
		add_child(mi)

## T87: Mesh nur aus den vom Index benutzten Vertices (der Randstreifen braucht nicht das ganze Gitter im Puffer).
func _compact_mesh(arrays: Array) -> ArrayMesh:
	var old_idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var remap := {}
	var order: Array[int] = []
	for v in old_idx:
		if not remap.has(v):
			remap[v] = order.size()
			order.append(v)
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	var nv := PackedVector3Array()
	var nn := PackedVector3Array()
	var nc := PackedColorArray()
	var nu := PackedVector2Array()
	var nu2 := PackedVector2Array()
	for v in order:
		nv.append(arrays[Mesh.ARRAY_VERTEX][v])
		nn.append(arrays[Mesh.ARRAY_NORMAL][v])
		nc.append(arrays[Mesh.ARRAY_COLOR][v])
		nu.append(arrays[Mesh.ARRAY_TEX_UV][v])
		nu2.append(arrays[Mesh.ARRAY_TEX_UV2][v])
	var ni := PackedInt32Array()
	for v in old_idx:
		ni.append(remap[v])
	out[Mesh.ARRAY_VERTEX] = nv
	out[Mesh.ARRAY_NORMAL] = nn
	out[Mesh.ARRAY_COLOR] = nc
	out[Mesh.ARRAY_TEX_UV] = nu
	out[Mesh.ARRAY_TEX_UV2] = nu2
	out[Mesh.ARRAY_INDEX] = ni
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m

## T84: Randschuerze. Das Gelaendequadrat endet sonst abrupt (je nach Randhoehe mit einer Schnittkante ueber dem Wasser). Ein Ring ausserhalb des Gitters laeuft vom Rand
## nach aussen unter Wasser aus (bis EDGE_DEPTH m unter den Wasserstand, EDGE_LEN m breit), im selben Mesh
## und Material (kein zusaetzlicher Draw-Call). Die Hoehenkarte bleibt unveraendert (Kueste, Seen, Meeresanteil, Vegetation wie vorher).
const EDGE_DEPTH := 14.0
const EDGE_LEN := 160.0   ## konstante Auslaufbreite (gleichmaessiger Streifen; auch ein 220-m-Berg am Rand faellt so mit ~55 Grad ins Meer)
static var edge_apron := true   ## false: Vergleichsrender ohne Randschuerze (vor T84)

func _add_edge_apron(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, uv2s: PackedVector2Array, idxs: PackedInt32Array) -> void:
	var n := config.resolution
	var ring: Array[Vector2i] = []
	for i in n:
		ring.append(Vector2i(i, 0))
	for j in range(1, n):
		ring.append(Vector2i(n - 1, j))
	for i in range(n - 2, -1, -1):
		ring.append(Vector2i(i, n - 1))
	for j in range(n - 2, 0, -1):
		ring.append(Vector2i(0, j))
	var m := ring.size()
	var outer_base := verts.size()   # die Aussenvertices werden hier angehaengt
	var inner_idx: Array[int] = []
	for q in m:
		var c: Vector2i = ring[q]
		var idx := c.y * n + c.x
		var h := heights[idx]
		var dir := Vector2(-1.0 if c.x == 0 else (1.0 if c.x == n - 1 else 0.0), -1.0 if c.y == 0 else (1.0 if c.y == n - 1 else 0.0)).normalized()
		var target := minf(h, water_level - EDGE_DEPTH)
		var length := EDGE_LEN
		var p0 := verts[idx]
		inner_idx.append(idx)
		verts.append(Vector3(p0.x + dir.x * length, target, p0.z + dir.y * length))
		norms.append(Vector3.UP)
		cols.append(_biome_color(target, 0.2, 0.5))
		uvs.append(uvs[idx])
		uv2s.append(Vector2(target - water_level, 0.0))
	for q in m:
		var q2 := (q + 1) % m
		var a := inner_idx[q]
		var b := inner_idx[q2]
		var c2 := outer_base + q
		var d := outer_base + q2
		idxs.append_array([a, c2, b, b, c2, d])

## Fels an der Steilheit festmachen, nicht an der Höhe — sonst wird das
## ganze Gebirge grau.
func _biome_color(h: float, slope: float, m: float) -> Color:
	var c := Color(0.50, 0.48, 0.26).lerp(Color(0.20, 0.38, 0.16), m)
	if m < 0.36:
		c = c.lerp(Color(0.74, 0.63, 0.40), clampf((0.36 - m) * 4.0, 0.0, 1.0))
	if h > 110.0 and m > 0.45:
		c = c.lerp(Color(0.42, 0.46, 0.36), smoothstep(110.0, 165.0, h))
	if slope > 0.34:
		c = c.lerp(Color(0.40, 0.37, 0.34), clampf((slope - 0.34) * 1.8, 0.0, 1.0))
	if h > 165.0:
		c = c.lerp(Color(0.93, 0.95, 0.98), smoothstep(165.0, 195.0, h))
	# Sand am Wasser macht seit T25 der Gelaende-Shader (shaders/terrain.gdshader).
	return c
