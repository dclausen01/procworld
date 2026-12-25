class_name TerrainChunks
extends Node3D

## T87: Das Gelaende als Kacheln (CHUNK_CELLS Zellen je Kante, bei 1100 m / 300 Vertices = 64 Zellen = 235 m) mit drei LOD-Stufen
## (Schrittweite 1, 2, 4 Zellen). Die Hoehenkarte bleibt unveraendert die einzige Wahrheit (Laufen, Vegetation, Bauen lesen sie, nicht das Mesh);
## die Kacheln sind nur Ansicht. Vertexdaten (Normalen, Farbe, UV) kommen aus den globalen Feldern des HeightField: gleiche Werte wie der
## Einzelmesh vor T87, deshalb gleiche Beleuchtung und gleiche Textur, nur die Dreiecksdichte aendert sich mit dem Abstand.
## Naehte zwischen Kacheln verschiedener Stufe schliesst ein Rock (senkrechte Flaeche unter dem Kachelrand, beidseitig sichtbar). Seine Tiefe
## ist aus den Daten gemessen: 2 * groesster Sehnenfehler der Stufe + 1 m (zwei Kanten weichen hoechstens um die Summe ihrer Fehler voneinander ab).

const CHUNK_CELLS := 64
const LOD_STEPS: Array[int] = [1, 2, 4]
const LOD_DIST: Array[float] = [450.0, 900.0]   ## Kachel bis hierhin (naechster Punkt) -> Stufe 0 / 1, darueber Stufe 2
const HYSTERESIS := 0.1                          ## Umschalten erst bei 10 % jenseits der Schwelle (kein Flackern an der Grenze)
const UPDATE_S := 0.25

var field: HeightField
var material: ShaderMaterial
var tiles: Array[Dictionary] = []   ## {name, i0, j0, i1, j1, node, lod, meshes: {lod: ArrayMesh}, rect: Rect2}
var tiles_x := 0
var tiles_z := 0
var force_lod := -1                  ## >= 0: alle Kacheln erzwingen diese Stufe (Tests/Renders)
## T93: Lazy-Modus (Hoehenfeld ohne Gesamtarray): Kacheln entstehen nach Kameraabstand und verschwinden wieder.
var load_r := 2400.0     ## Lazy: Kacheln bis zu diesem Kameraabstand (Nebelende 700 m; weiter sieht man nur Dunst)
var unload_r := 2700.0
const LAZY_BUDGET := 6               ## neue Kacheln je Aktualisierung (Aufbau im Hauptthread)
var lazy := false
var _lazy_tiles := {}                ## Vector2i -> Kachel (wie in `tiles`)
var focus := Vector3.ZERO            ## Mittelpunkt fuer das Laden, wenn keine Kamera da ist (Tests/kopflos)
## T174 Etappe 2: Bau-Budget je Aktualisierung in ms (< 0: wie bisher LAZY_BUDGET Kacheln) und "grob zuerst": neue Kacheln entstehen in Stufe 2 und werden
## erst in spaeteren Aktualisierungen verfeinert. Gesetzt fuer ein Segment, das waehrend der Ueberfahrt aufgebaut wird.
var budget_ms := -1.0
var coarse_first := false
var built_ms_max := 0.0             ## laengste Bauzeit einer Aktualisierung (Pruefstand)
var tiles_built := 0
var lod_switches := 0
var _edge_err := {}                  ## Stufe -> groesster Sehnenfehler an Kachelkanten (m)
## T475: Heilung direkt nach dem Erzeugen - eine kaputte Kachel darf das Bild nicht zerreissen. Zaehler fuer Pruefungen; jede Heilung steht als
## GELAENDE-WARN im Log. Gitterpunkte muessen den Hoehendaten entsprechen (nicht den Vertex-Kopien, die koennten selbst kaputt sein).
var healed := {"vertices": 0, "normals": 0}
const HEAL_EPS := 0.01               ## Abweichung Gitterpunkt - Hoehendaten (m), ab der er ersetzt wird
var _acc := 0.0
var _verts := PackedVector3Array()
var _norms := PackedVector3Array()
var _cols := PackedColorArray()
var _uvs := PackedVector2Array()
var _uv2s := PackedVector2Array()

func build(f: HeightField, mat: ShaderMaterial, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, uv2s: PackedVector2Array) -> void:
	name = "Chunks"
	field = f
	material = mat
	_verts = verts
	_norms = norms
	_cols = cols
	_uvs = uvs
	_uv2s = uv2s
	var cells := f.config.resolution - 1
	tiles_x = ceili(float(cells) / float(CHUNK_CELLS))
	tiles_z = tiles_x
	for tz in tiles_z:
		for tx in tiles_x:
			var t := {"name": "Tile_%d_%d" % [tx, tz], "i0": tx * CHUNK_CELLS, "j0": tz * CHUNK_CELLS,
				"i1": mini((tx + 1) * CHUNK_CELLS, cells), "j1": mini((tz + 1) * CHUNK_CELLS, cells), "lod": -1, "meshes": {}}
			var n := f.config.resolution
			var x0: float = (int(t["i0"]) - n * 0.5) * f.cell
			var z0: float = (int(t["j0"]) - n * 0.5) * f.cell
			t["rect"] = Rect2(x0, z0, (int(t["i1"]) - int(t["i0"])) * f.cell, (int(t["j1"]) - int(t["j0"])) * f.cell)
			var mi := MeshInstance3D.new()
			mi.name = t["name"]
			mi.material_override = mat
			add_child(mi)
			t["node"] = mi
			tiles.append(t)
			set_tile_lod(tiles.size() - 1, 0)

func build_lazy(f: HeightField, mat: ShaderMaterial) -> void:
	name = "Chunks"
	field = f
	material = mat
	lazy = true
	tiles_x = ceili(float(f.config.resolution - 1) / float(CHUNK_CELLS))
	tiles_z = tiles_x

func _lazy_tile_info(key: Vector2i) -> Dictionary:
	var cells := field.config.resolution - 1
	var n := field.config.resolution
	var t := {"name": "Tile_%d_%d" % [key.x, key.y], "i0": key.x * CHUNK_CELLS, "j0": key.y * CHUNK_CELLS,
		"i1": mini((key.x + 1) * CHUNK_CELLS, cells), "j1": mini((key.y + 1) * CHUNK_CELLS, cells), "lod": -1, "meshes": {}}
	var x0: float = (int(t["i0"]) - n * 0.5) * field.cell
	var z0: float = (int(t["j0"]) - n * 0.5) * field.cell
	t["rect"] = Rect2(x0, z0, (int(t["i1"]) - int(t["i0"])) * field.cell, (int(t["j1"]) - int(t["j0"])) * field.cell)
	return t

## Lazy: Kacheln um `p` laden (hoechstens `budget`), ferne entladen, Stufen nach Abstand. budget < 0: alles Faellige sofort.
func update_lazy(p: Vector3, budget := LAZY_BUDGET) -> void:
	var built := 0
	var t0 := Time.get_ticks_usec()
	var timed := budget_ms >= 0.0 and budget >= 0
	var tiles_per_axis := tiles_x
	var cx := floori((p.x / field.cell + field.config.resolution * 0.5) / CHUNK_CELLS)
	var cz := floori((p.z / field.cell + field.config.resolution * 0.5) / CHUNK_CELLS)
	var reach := int(ceil(load_r / (CHUNK_CELLS * field.cell))) + 1
	var wanted: Array = []
	for tz in range(maxi(cz - reach, 0), mini(cz + reach, tiles_per_axis - 1) + 1):
		for tx in range(maxi(cx - reach, 0), mini(cx + reach, tiles_per_axis - 1) + 1):
			var key := Vector2i(tx, tz)
			var info: Dictionary = _lazy_tiles[key] if _lazy_tiles.has(key) else _lazy_tile_info(key)
			var d := _rect_distance(info["rect"], p)
			if d <= load_r:
				wanted.append([d, key, info])
	wanted.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for w: Array in wanted:
		var key: Vector2i = w[1]
		var info: Dictionary = w[2]
		var lod := force_lod if force_lod >= 0 else lod_for(w[0], int(info["lod"]))
		if timed and (Time.get_ticks_usec() - t0) / 1000.0 >= budget_ms:
			break   # Budget erschoepft: der Rest folgt in der naechsten Aktualisierung (Entladen unten laeuft trotzdem)
		if coarse_first and timed and int(info["lod"]) == -1 and lod < 2:
			lod = 2   # neue Kachel zuerst grob; die naechste Aktualisierung verfeinert sie
		if not _lazy_tiles.has(key):
			if budget >= 0 and not timed and built >= budget:
				continue
			var mi := MeshInstance3D.new()
			mi.name = info["name"]
			mi.material_override = material
			add_child(mi)
			info["node"] = mi
			_lazy_tiles[key] = info
			built += 1
		var t: Dictionary = _lazy_tiles[key]
		if int(t["lod"]) != lod:
			if int(t["lod"]) != -1:
				lod_switches += 1
			t["lod"] = lod
			var meshes: Dictionary = t["meshes"]
			if not meshes.has(lod):
				meshes.clear()   # nur die aktuelle Stufe halten (Speicher)
				meshes[lod] = _build_tile(int(t["i0"]), int(t["j0"]), int(t["i1"]), int(t["j1"]), LOD_STEPS[lod])
				tiles_built += 1
			(t["node"] as MeshInstance3D).mesh = meshes[lod]
	built_ms_max = maxf(built_ms_max, (Time.get_ticks_usec() - t0) / 1000.0)
	for key: Vector2i in _lazy_tiles.keys():
		var t: Dictionary = _lazy_tiles[key]
		if _rect_distance(t["rect"], p) > unload_r:
			(t["node"] as Node).queue_free()
			_lazy_tiles.erase(key)

static func _rect_distance(r: Rect2, p: Vector3) -> float:
	var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - p.z, p.z - r.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)

func _process(delta: float) -> void:
	_acc += delta
	if _acc < UPDATE_S and not (lazy and budget_ms >= 0.0):   # mit Bau-Budget jedes Bild ein kleines Stueck statt alle 0,25 s ein grosses
		return
	_acc = 0.0
	if lazy:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		update_lazy(cam_local(cam) if cam != null else focus)
		return
	update_lods()

## T174: Kameraposition im Koordinatensystem des Hoehenfelds (ein Nachbarsegment haengt waehrend der Ueberfahrt verschoben in der Welt).
func cam_local(cam: Camera3D) -> Vector3:
	return field.to_local(cam.global_position) if field != null and field.is_inside_tree() else cam.global_position

## Stufe je Kachel nach Abstand der Kamera (oder erzwungen). Ohne Kamera (kopflos) bleibt es bei Stufe 0.
func update_lods() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for k in tiles.size():
		var want := force_lod
		if want < 0:
			if cam == null:
				want = 0
			else:
				want = lod_for(near_distance(k, cam_local(cam)), int(tiles[k]["lod"]))
		if want != int(tiles[k]["lod"]):
			set_tile_lod(k, want)

## Kleinster waagerechter Abstand von p zur Kachel (0 darueber).
func near_distance(k: int, p: Vector3) -> float:
	var r: Rect2 = tiles[k]["rect"]
	var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - p.z, p.z - r.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)

## Reine Stufenwahl mit Hysterese: die aktuelle Stufe bleibt, bis die Schwelle um HYSTERESIS ueberschritten ist.
static func lod_for(dist: float, current: int = -1) -> int:
	var want := 2
	for s in LOD_DIST.size():
		if dist < LOD_DIST[s] * Graphics.view_scale():
			want = s
			break
	if current >= 0 and current != want:
		# innerhalb des Hysteresebandes um die Grenze zwischen current und want die alte Stufe behalten
		var edge: float = LOD_DIST[mini(current, want)] * Graphics.view_scale()
		if absf(dist - edge) < edge * HYSTERESIS:
			return current
	return want

func set_tile_lod(k: int, lod: int) -> void:
	var t: Dictionary = tiles[k]
	if int(t["lod"]) != -1:
		lod_switches += 1
	t["lod"] = lod
	(t["node"] as MeshInstance3D).mesh = mesh_for(k, lod)

func mesh_for(k: int, lod: int) -> ArrayMesh:
	var t: Dictionary = tiles[k]
	var meshes: Dictionary = t["meshes"]
	if not meshes.has(lod):
		meshes[lod] = _build_tile(int(t["i0"]), int(t["j0"]), int(t["i1"]), int(t["j1"]), LOD_STEPS[lod])
	return meshes[lod]

static func _samples(c0: int, c1: int, step: int) -> Array[int]:
	var out: Array[int] = []
	var c := c0
	while c < c1:
		out.append(c)
		c += step
	out.append(c1)
	return out

func _build_tile(i0: int, j0: int, i1: int, j1: int, step: int) -> ArrayMesh:
	var n := field.config.resolution
	var xs := _samples(i0, i1, step)
	var zs := _samples(j0, j1, step)
	var nx := xs.size()
	var nz := zs.size()
	var skirt_d := skirt_depth(LOD_STEPS.find(step)) if not lazy else 4.0 * float(step) * field.cell + 1.0
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var uv2s := PackedVector2Array()
	var idxs := PackedInt32Array()
	for b in nz:
		for a in nx:
			if lazy:
				_lazy_vertex(xs[a], zs[b], verts, norms, cols, uvs, uv2s)
				continue
			var g := zs[b] * n + xs[a]
			verts.append(_verts[g])
			norms.append(_norms[g])
			cols.append(_cols[g])
			uvs.append(_uvs[g])
			uv2s.append(_uv2s[g])
	var before: Array[int] = [healed["vertices"], healed["normals"]]
	for b in nz:
		var wz := (zs[b] - n * 0.5) * field.cell
		for a in nx:
			var v := b * nx + a
			var p := verts[v]
			var len := norms[v].length_squared()
			var c := cols[v]
			# schneller Pfad: passt der Punkt zu den Daten, ist nichts zu tun (jeder Vergleich mit NaN ist falsch)
			if absf(p.z - wz) <= HEAL_EPS and absf(p.x - (xs[a] - n * 0.5) * field.cell) <= HEAL_EPS and len > 0.25 and len < 4.0 \
					and is_finite(p.y + c.r + c.g + c.b + uvs[v].x + uvs[v].y + uv2s[v].x) and (lazy or absf(p.y - field.heights[zs[b] * n + xs[a]]) <= HEAL_EPS):
				continue
			_heal_vertex(v, xs[a], zs[b], verts, norms, cols, uvs, uv2s)
	var fine: Array[Vector2i] = []   # T380: Zellen an einem Fluss (nur in der nahen Stufe)
	for b in nz - 1:
		for a in nx - 1:
			var p := b * nx + a
			var q := p + 1
			var r := p + nx
			var s := r + 1
			if step == 1 and field.rivers != null and field.rivers.cells.has(zs[b] * n + xs[a]):
				fine.append(Vector2i(a, b))
				continue
			idxs.append_array([p, q, r, q, s, r])   # Winkel wie der Einzelmesh vor T87
	# Rock: je Kachelseite eine Reihe um skirt_d nach unten versetzter Kopien, beide Windungen
	var sides: Array = []
	var north: Array[int] = []
	var south: Array[int] = []
	for a in nx:
		north.append(a)
		south.append((nz - 1) * nx + a)
	var west: Array[int] = []
	var east: Array[int] = []
	for b in nz:
		west.append(b * nx)
		east.append(b * nx + nx - 1)
	sides = [north, south, west, east]
	for side: Array in sides:
		var base := verts.size()
		for v: int in side:
			verts.append(verts[v] - Vector3(0.0, skirt_d, 0.0))
			norms.append(norms[v])
			cols.append(cols[v])
			uvs.append(uvs[v])
			uv2s.append(uv2s[v])
		for m in side.size() - 1:
			var t0: int = side[m]
			var t1: int = side[m + 1]
			var b0 := base + m
			var b1 := base + m + 1
			idxs.append_array([t0, t1, b0, t1, b1, b0, t0, b0, t1, t1, b0, b1])
	for c: Vector2i in fine:
		_fine_cell(c.y * nx + c.x, nx, xs[c.x], zs[c.y], verts, norms, cols, uvs, uv2s, idxs)
	if healed["vertices"] != before[0] or healed["normals"] != before[1]:
		print("GELAENDE-WARN Kachel %d,%d Stufe %d: %d Vertices geheilt, %d Normalen" % [i0 / CHUNK_CELLS, j0 / CHUNK_CELLS, LOD_STEPS.find(step),
			healed["vertices"] - before[0], healed["normals"] - before[1]])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_TEX_UV2] = uv2s
	arrays[Mesh.ARRAY_INDEX] = idxs
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh

# ---------------------------------------------------------------- T475: Pruefen und heilen

## Hoehe eines Gitterpunkts aus den Daten; ist sie selbst nicht endlich, der Mittelwert der endlichen Nachbarn.
func _data_height(i: int, j: int) -> float:
	var n := field.config.resolution
	var h := field.grid_height(i, j) if lazy else field.heights[clampi(j, 0, n - 1) * n + clampi(i, 0, n - 1)]
	if is_finite(h):
		return h
	var sum := 0.0
	var cnt := 0
	for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var a := clampi(i + d.x, 0, n - 1)
		var b := clampi(j + d.y, 0, n - 1)
		var v := field.grid_height(a, b) if lazy else field.heights[b * n + a]
		if is_finite(v):
			sum += v
			cnt += 1
	return sum / cnt if cnt > 0 else field.water_level

func _heal_vertex(v: int, i: int, j: int, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, uv2s: PackedVector2Array) -> void:
	var n := field.config.resolution
	var want := Vector3((i - n * 0.5) * field.cell, _data_height(i, j), (j - n * 0.5) * field.cell)
	var p := verts[v]
	if not (p.is_finite() and absf(p.x - want.x) <= HEAL_EPS and absf(p.y - want.y) <= HEAL_EPS and absf(p.z - want.z) <= HEAL_EPS):
		verts[v] = want
		healed["vertices"] += 1
	var nr := norms[v]
	if not (nr.is_finite() and nr.length_squared() > 0.25):
		var near := norms[v - 1] if v > 0 else Vector3.UP
		norms[v] = near if near.is_finite() and near.length_squared() > 0.25 else Vector3.UP
		healed["normals"] += 1
	if not (is_finite(cols[v].r) and is_finite(cols[v].g) and is_finite(cols[v].b)):
		cols[v] = Color(0.45, 0.45, 0.42)
		healed["vertices"] += 1
	if not uvs[v].is_finite() or not uv2s[v].is_finite():
		uvs[v] = Vector2.ZERO
		uv2s[v] = Vector2(want.y - field.water_level, 0.0)
		healed["vertices"] += 1

## Wasserflaechen (Seen, Fluesse, Becken): nicht endliche Vertices ersetzen, Dreiecke mit ihnen oder mit ungueltigem Index weglassen. Aendert `arrays`.
static func clean_surface(arrays: Array, label: String) -> void:
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var idxs: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
	var bad := {}
	var fill := Vector3.ZERO
	for v in verts.size():
		if not verts[v].is_finite():
			bad[v] = true
			verts[v] = fill
		else:
			fill = verts[v]
		if v < norms.size() and not (norms[v].is_finite() and norms[v].length_squared() > 0.25):
			norms[v] = Vector3.UP
	var lo := 0
	var hi := -1
	for i in idxs:
		lo = mini(lo, i)
		hi = maxi(hi, i)
	if bad.is_empty() and lo >= 0 and hi < verts.size() and idxs.size() % 3 == 0:
		arrays[Mesh.ARRAY_NORMAL] = norms
		return
	var out := PackedInt32Array()
	for k in range(0, idxs.size() - idxs.size() % 3, 3):
		var ok := true
		for o in 3:
			var i := idxs[k + o]
			ok = ok and i >= 0 and i < verts.size() and not bad.has(i)
		if ok:
			out.append_array([idxs[k], idxs[k + 1], idxs[k + 2]])
	print("GELAENDE-WARN %s: %d Vertices nicht endlich, %d Dreiecke verworfen" % [label, bad.size(), (idxs.size() - out.size()) / 3])
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = out

## T380: eine Zelle an der Rinne in SUB x SUB Felder teilen, Hoehen aus height_at (mit Rinne). Am Rand zu einer ungeteilten Zelle liegt die
## Hoehe linear zwischen den Gitterpunkten (die Rinne reicht nie bis dorthin): keine Spalte. Farbe und UV aus den vier Ecken gemischt,
## nahe am Wasser Sandufer wie an den Seen (UV2.x = Hoehe ueber dem Wasser).
func _fine_cell(p: int, nx: int, i: int, j: int, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, uv2s: PackedVector2Array, idxs: PackedInt32Array) -> void:
	var sub := Rivers.SUB
	var n := field.config.resolution
	var d := field.cell / sub
	var x0 := (i - n * 0.5) * field.cell
	var z0 := (j - n * 0.5) * field.cell
	var w := sub + 3   # Hoehen mit einem Rand ringsum (Normalen)
	var hs := PackedFloat32Array()
	hs.resize(w * w)
	# T475: Rinne und Becken senken ab (Fluss hoechstens bis knapp unter den Meeresspiegel) und heben hoechstens eine Gitterzelle ueber den Grund
	var lo := field.water_level
	for c: Vector2i in [Vector2i(i, j), Vector2i(i + 1, j), Vector2i(i, j + 1), Vector2i(i + 1, j + 1)]:
		lo = minf(lo, _data_height(c.x, c.y))
	lo -= field.cell
	for b in w:
		for a in w:
			var hv := field.plan_height_at(x0 + (a - 1) * d, z0 + (b - 1) * d)
			if a >= 1 and a <= sub + 1 and b >= 1 and b <= sub + 1:
				var hi := field.base_height_at(x0 + (a - 1) * d, z0 + (b - 1) * d) + Rivers.POOL_RAISE_CELLS * field.cell + HEAL_EPS
				if not is_finite(hv) or hv < lo or hv > hi:
					healed["vertices"] += 1
					hv = clampf(hv, lo, hi) if is_finite(hv) else lo
			elif not is_finite(hv):
				hv = lo
			hs[b * w + a] = hv
	var base := verts.size()
	for b in sub + 1:
		for a in sub + 1:
			var o := (b + 1) * w + a + 1
			var x := x0 + a * d
			var z := z0 + b * d
			var h := hs[o]
			var u := float(a) / sub
			var v := float(b) / sub
			verts.append(Vector3(x, h, z))
			norms.append(Vector3(hs[o - 1] - hs[o + 1], 2.0 * d, hs[o - w] - hs[o + w]).normalized())
			cols.append(cols[p].lerp(cols[p + 1], u).lerp(cols[p + nx].lerp(cols[p + nx + 1], u), v))
			uvs.append(uvs[p].lerp(uvs[p + 1], u).lerp(uvs[p + nx].lerp(uvs[p + nx + 1], u), v))
			var above := lerpf(lerpf(uv2s[p].x, uv2s[p + 1].x, u), lerpf(uv2s[p + nx].x, uv2s[p + nx + 1].x, u), v)
			var q := field.rivers.nearest(x, z)
			if q.x < Rivers.WET_HALF + 1.2:
				above = minf(above, h - q.y)
			if field.rivers.ponds != null:   # T547: torfiger Rand um die Tuempel
				var pl := field.rivers.ponds.shore_at(x, z, 1.6)
				if pl > -INF:
					above = minf(above, h - pl)
			uv2s.append(Vector2(above, 0.0))
	for b in sub:
		for a in sub:
			var k := base + b * (sub + 1) + a
			idxs.append_array([k, k + 1, k + sub + 1, k + 1, k + sub + 2, k + sub + 1])

## T380: Kacheln neu bauen, in denen eine dieser Gitterzellen liegt (die Fluesse entstehen erst nach dem Gelaendenetz).
func rebuild_cells(cells: Dictionary) -> void:
	var n := field.config.resolution
	var hit := {}
	for c: int in cells:
		hit[Vector2i((c % n) / CHUNK_CELLS, (c / n) / CHUNK_CELLS)] = true
	if lazy:
		for key: Vector2i in _lazy_tiles.keys():
			if hit.has(key):
				(_lazy_tiles[key]["node"] as Node).queue_free()
				_lazy_tiles.erase(key)
		return
	for k in tiles.size():
		if hit.has(Vector2i(int(tiles[k]["i0"]) / CHUNK_CELLS, int(tiles[k]["j0"]) / CHUNK_CELLS)):
			var lod := int(tiles[k]["lod"])
			(tiles[k]["meshes"] as Dictionary).clear()
			(tiles[k]["node"] as MeshInstance3D).mesh = mesh_for(k, lod)

## Groesster Hoehenunterschied zwischen der Sehne der Stufe und den Kartenhoehen entlang aller Kachelkanten.
func edge_error(lod: int) -> float:
	if _edge_err.has(lod):
		return _edge_err[lod]
	var n := field.config.resolution
	var step: int = LOD_STEPS[lod]
	var worst := 0.0
	for t in tiles:
		for side in 4:
			var c0: int = int(t["i0"]) if side < 2 else int(t["j0"])
			var c1: int = int(t["i1"]) if side < 2 else int(t["j1"])
			var fixed: int = [int(t["j0"]), int(t["j1"]), int(t["i0"]), int(t["i1"])][side]
			for a in _samples(c0, c1, step).slice(0, -1):
				var b := mini(a + step, c1)
				var ga: int = (fixed * n + a) if side < 2 else (a * n + fixed)
				var gb: int = (fixed * n + b) if side < 2 else (b * n + fixed)
				for q in range(a, b + 1):
					var gq: int = (fixed * n + q) if side < 2 else (q * n + fixed)
					worst = maxf(worst, absf(lerpf(field.heights[ga], field.heights[gb], float(q - a) / float(maxi(b - a, 1))) - field.heights[gq]))
	_edge_err[lod] = worst
	return worst

func skirt_depth(lod: int) -> float:
	return 2.0 * edge_error(lod) + 1.0

## Lazy: Vertexdaten eines Gitterpunkts, gleiche Formeln wie HeightField._build_mesh (Bezugswasser = Meeresspiegel, keine Binnenseen).
func _lazy_vertex(i: int, j: int, verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, uvs: PackedVector2Array, uv2s: PackedVector2Array) -> void:
	var f := field
	var n := f.config.resolution
	var x := (i - n * 0.5) * f.cell
	var z := (j - n * 0.5) * f.cell
	var h := f.grid_height(i, j)
	var hl := f.grid_height(maxi(i - 1, 0), j)
	var hr := f.grid_height(mini(i + 1, n - 1), j)
	var hd := f.grid_height(i, maxi(j - 1, 0))
	var hu := f.grid_height(i, mini(j + 1, n - 1))
	var nr := Vector3(hl - hr, 2.0 * f.cell, hd - hu).normalized()
	verts.append(Vector3(x, h, z))
	norms.append(nr)
	cols.append(f._biome_color(h, 1.0 - nr.y, f.moisture_at(x, z)))
	uvs.append(Vector2(float(i) / float(n - 1), float(j) / float(n - 1)) * 40.0)
	var ref := f.water_level
	if f.lake_map is WindowLakes:   # T371: Sandufer an den Binnenseen
		ref = (f.lake_map as WindowLakes).shore.get(j * f.config.resolution + i, ref)
	uv2s.append(Vector2(h - ref, 0.0))

# ---------------------------------------------------------------- Kennzahlen

## Vertices einer Kachel bei Stufe `lod` (ohne Rock) und mit Rock.
func vertex_count(k: int, lod: int) -> int:
	return mesh_for(k, lod).surface_get_array_len(0)

## {lod: Anzahl Kacheln} des aktuellen Zustands.
func lod_counts() -> Dictionary:
	var out := {}
	for t in tiles:
		out[int(t["lod"])] = int(out.get(int(t["lod"]), 0)) + 1
	return out

## Vertices (mit Rock) und Dreiecke aller Kacheln im aktuellen Zustand.
func current_totals() -> Dictionary:
	var v := 0
	var tri := 0
	for t in tiles:
		var m := (t["node"] as MeshInstance3D).mesh as ArrayMesh
		v += m.surface_get_array_len(0)
		tri += m.surface_get_array_index_len(0) / 3
	return {"verts": v, "tris": tri}
