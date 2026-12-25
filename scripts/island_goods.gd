class_name IslandGoods
extends Node3D

## T320: Ortsgebundene Ressourcen je Inseltyp, als sichtbare Fundstellen in der Welt: Frostkristall (Nord, Fels ab FROST_MIN_H, ganzjaehrig),
## Torf (Moor, am Seeufer), Obsidian (Vulkan, Gipfelzone ab OBSIDIAN_MIN_H - einen Krater gibt es im Gelaende nicht). Andere Inseltypen: nichts.
## Wie WildGrain: deterministisch aus Seed und Zelle abgeleitet (kein Vorrat, auch grosse Welten kosten nur den Umkreis WINDOW_R), lokal geerntet
## (je Spieler), nach REGROW_DAYS Spieltagen wieder da; abgeerntet bleibt ein flacher Rest sichtbar.

signal harvested(item: StringName, pos: Vector3)

const CELL := 36.0
const TRIES := 8                 ## Kandidaten je Zelle, der erste passende zaehlt
const WINDOW_R := 150.0
const REBUILD_M := 30.0
const REGROW_DAYS := 2.0
const REACH := 2.6
const SALT := 3200
const FROST_MIN_H := 80.0        ## wie das Eis im Winter (Gathering.ICE_MIN_H)
const OBSIDIAN_MIN_H := 130.0
const MAX_SLOPE := 0.8           ## Gefaelle (m je m): begehbar
const SHORE_UP := 1.2            ## Torf hoechstens so hoch ueber dem Seespiegel
const SHORE_R := 4.0             ## und hoechstens so weit vom Wasser

## Inseltyp -> Fundgut. chance = Anteil der Zellen mit einer Stelle (soweit das Gelaende passt).
const BY_ISLAND := {
	&"nord": {"item": &"frost_crystal", "name": "Frostkristall", "verb": "brechen", "chance": 0.4},
	&"moor": {"item": &"peat", "name": "Torf", "verb": "stechen", "chance": 0.7},
	&"vulkan": {"item": &"obsidian", "name": "Obsidian", "verb": "brechen", "chance": 0.5},
}

var terrain: HeightField
var tod: TimeOfDay
var player: Node3D
var seg_key := "0_0"
var taken: Dictionary = {}       ## Schluessel -> Spieltag der Ernte (gemeinsam fuer alle Segmente; der Schluessel traegt das Segment)
var blocked_fn := Callable()     ## (x, z) -> true, wenn dort gebaut ist
var _full: MultiMeshInstance3D
var _rest: MultiMeshInstance3D
var _members: Array = []         ## [{key, pos, yaw, sc}] im Fenster
var _center := Vector2(1e9, 1e9)
var _t := 0.0

static func spec_of(island: StringName) -> Dictionary:
	return BY_ISLAND.get(island, {})

static func _slope(t: HeightField, x: float, z: float) -> float:
	var dx := t.plan_height_at(x + 1.0, z) - t.plan_height_at(x - 1.0, z)
	var dz := t.plan_height_at(x, z + 1.0) - t.plan_height_at(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5

## Passt (x, z) fuer das Gut `item`? Trocken, begehbar und je Gut an seinem Ort.
static func eligible(t: HeightField, item: StringName, x: float, z: float) -> bool:
	var half := t.config.size_m * 0.5 - 8.0
	if absf(x) > half or absf(z) > half:
		return false
	var h := t.plan_height_at(x, z)
	if h <= t.water_surface_at(x, z) + 0.1:
		return false
	match item:
		&"frost_crystal":
			return h >= FROST_MIN_H and _slope(t, x, z) <= MAX_SLOPE
		&"obsidian":
			return h >= OBSIDIAN_MIN_H and _slope(t, x, z) <= MAX_SLOPE
		&"peat":
			return near_lake(t, x, z, h) and _slope(t, x, z) <= MAX_SLOPE
	return false

## Liegt in SHORE_R ein Binnensee, dessen Spiegel hoechstens SHORE_UP unter h steht?
static func near_lake(t: HeightField, x: float, z: float, h: float) -> bool:
	for k in 8:
		var a := float(k) * TAU / 8.0
		for r in [SHORE_R * 0.5, SHORE_R]:
			var px := x + cos(a) * float(r)
			var pz := z + sin(a) * float(r)
			if t.lake_id_at(px, pz) < 0:
				continue
			var level := t.standing_water_at(px, pz)
			if level > t.plan_height_at(px, pz) and h - level <= SHORE_UP:
				return true
	return false

## Die Stelle der Zelle (ci, cj): {key, pos, yaw, sc} oder leer.
static func cell_site(t: HeightField, island: StringName, seed_v: int, seg: String, ci: int, cj: int) -> Dictionary:
	var spec := spec_of(island)
	if spec.is_empty():
		return {}
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, ci, cj, SALT])
	if rng.randf() > float(spec["chance"]):
		return {}
	for k in TRIES:
		var x := (float(ci) + rng.randf()) * CELL
		var z := (float(cj) + rng.randf()) * CELL
		if eligible(t, spec["item"], x, z):
			return {"key": "%s:%d:%d" % [seg, ci, cj], "pos": Vector3(x, t.height_at(x, z), z), "yaw": rng.randf() * TAU, "sc": rng.randf_range(0.85, 1.2)}
	return {}

## Alle Stellen der Insel (Pruefungen und Zaehlungen; im Spiel wird nur das Fenster abgeleitet).
static func all_sites(t: HeightField, island: StringName, seg: String = "0_0") -> Array:
	var out := []
	var n := ceili(t.config.size_m * 0.5 / CELL)
	for j in range(-n, n):
		for i in range(-n, n):
			var s := cell_site(t, island, t.config.world_seed, seg, i, j)
			if not s.is_empty():
				out.append(s)
	return out

func island() -> StringName:
	return terrain.config.island_type if terrain != null else &"heimat"

func spec() -> Dictionary:
	return spec_of(island())

func now_days() -> float:
	return float(tod.day) + tod.hour / 24.0 if tod != null else 0.0

func is_ripe(key: String) -> bool:
	return not taken.has(key) or now_days() - float(taken[key]) >= REGROW_DAYS

func setup(field: HeightField, key: String) -> void:
	terrain = field
	seg_key = key
	name = "IslandGoods"
	var item: StringName = spec().get("item", &"")
	if item == &"":
		return
	_full = _make_mmi("Full", _mesh(item, false))
	_rest = _make_mmi("Rest", _mesh(item, true))

func _make_mmi(n: String, mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	add_child(mi)
	return mi

## Teile je Gut: [Mitte, Groesse, Neigung (rad), Farbe]. rest = der flache Stumpf nach der Ernte.
static func _parts(item: StringName, rest: bool) -> Array:
	match item:
		&"frost_crystal":
			var ice := Color(0.55, 0.92, 1.0)
			if rest:
				return [[Vector3(0, 0.05, 0), Vector3(0.5, 0.1, 0.5), 0.0, Color(0.36, 0.44, 0.52)]]
			return [[Vector3(0, 0.42, 0), Vector3(0.2, 0.85, 0.2), 0.0, ice], [Vector3(0.26, 0.27, 0.05), Vector3(0.15, 0.55, 0.15), -0.45, ice],
				[Vector3(-0.24, 0.3, -0.08), Vector3(0.16, 0.6, 0.16), 0.4, Color(0.8, 0.97, 1.0)], [Vector3(0, 0.07, 0), Vector3(0.65, 0.14, 0.55), 0.0, Color(0.36, 0.44, 0.52)]]
		&"obsidian":
			var glass := Color(0.07, 0.03, 0.12)
			if rest:
				return [[Vector3(0, 0.05, 0), Vector3(0.55, 0.1, 0.45), 0.0, glass]]
			return [[Vector3(0, 0.3, 0), Vector3(0.42, 0.62, 0.3), 0.25, glass], [Vector3(0.34, 0.2, 0.1), Vector3(0.28, 0.42, 0.24), -0.5, glass],
				[Vector3(-0.3, 0.17, -0.12), Vector3(0.3, 0.34, 0.26), 0.55, Color(0.22, 0.10, 0.30)]]
	var earth := Color(0.20, 0.11, 0.05)   # Torf: gestochene Soden
	if rest:
		return [[Vector3(0, 0.03, 0), Vector3(0.9, 0.06, 0.7), 0.0, Color(0.12, 0.07, 0.04)]]
	return [[Vector3(-0.2, 0.11, 0), Vector3(0.38, 0.22, 0.62), 0.0, earth], [Vector3(0.22, 0.11, 0.02), Vector3(0.38, 0.22, 0.62), 0.0, Color(0.28, 0.16, 0.07)],
		[Vector3(0.02, 0.33, -0.01), Vector3(0.4, 0.22, 0.6), 0.0, earth]]

static func _mesh(item: StringName, rest: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for part: Array in _parts(item, rest):
		var from := verts.size()
		WildGrain._box(verts, norms, cols, idx, Vector3.ZERO, part[1], part[3])
		var b := Basis(Vector3(0, 0, 1), float(part[2]))
		for i in range(from, verts.size()):
			verts[i] = b * verts[i] + (part[0] as Vector3)
			norms[i] = b * norms[i]
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.25 if item != &"peat" else 0.95
	if item == &"frost_crystal" and not rest:   # leuchtet schwach: auf Schnee und Fels erkennbar
		mat.emission_enabled = true
		mat.emission = Color(0.2, 0.7, 1.0)
		mat.emission_energy_multiplier = 0.45
	m.surface_set_material(0, mat)
	return m

func update(center: Vector3, force := false) -> void:
	if _full == null:
		return
	var c := Vector2(center.x, center.z)
	if force or c.distance_to(_center) > REBUILD_M:
		_center = c
		_collect()
		_refresh()

func _process(delta: float) -> void:
	_t += delta
	if _t < 0.5 or player == null or _full == null:
		return
	_t = 0.0
	update(player.global_position)
	if not taken.is_empty():
		_refresh()   # Nachwachsen ohne Zutun des Spielers

func _collect() -> void:
	_members.clear()
	var i0 := floori((_center.x - WINDOW_R) / CELL)
	var i1 := floori((_center.x + WINDOW_R) / CELL)
	var j0 := floori((_center.y - WINDOW_R) / CELL)
	var j1 := floori((_center.y + WINDOW_R) / CELL)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			var m := cell_site(terrain, island(), terrain.config.world_seed, seg_key, i, j)
			if m.is_empty():
				continue
			var p: Vector3 = m["pos"]
			if blocked_fn.is_valid() and blocked_fn.call(p.x, p.z):
				continue
			_members.append(m)

func _refresh() -> void:
	if _full == null:
		return
	var full: Array[Transform3D] = []
	var rest: Array[Transform3D] = []
	for m: Dictionary in _members:
		var xf := Transform3D(Basis(Vector3.UP, float(m["yaw"])).scaled(Vector3.ONE * float(m["sc"])), m["pos"])
		if is_ripe(m["key"]):
			full.append(xf)
		else:
			rest.append(xf)
	for pair in [[_full, full], [_rest, rest]]:
		var mm: MultiMesh = (pair[0] as MultiMeshInstance3D).multimesh
		var l: Array[Transform3D] = pair[1]
		if mm.instance_count != l.size():
			mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i])

## Alle Stellen im Fenster (Pruefungen).
func members() -> Array:
	return _members

## E: die naechste reife Stelle in Reichweite.
func offers() -> Array:
	if player == null or _full == null:
		return []
	var pp: Vector3 = player.global_position
	var best := {}
	var best_d := REACH + 1.0
	for m: Dictionary in _members:
		var p: Vector3 = m["pos"]
		if absf(p.y - pp.y) > 2.5 or not is_ripe(m["key"]):
			continue
		var d := Vector2(p.x - pp.x, p.z - pp.z).length()
		if d < best_d:
			best_d = d
			best = m
	if best.is_empty() or best_d > REACH:
		return []
	var key: String = best["key"]
	var pos: Vector3 = best["pos"]
	var s := spec()
	return [{"text": "%s %s" % [s["name"], s["verb"]], "key": &"e", "pos": pos + Vector3(0, 0.4, 0), "reach": REACH, "target": "inselgut" + key, "act": func(): harvest(key)}]

## Ernte: true, wenn reif war. Das Gut gibt der Aufrufer (Signal) ins Gepaeck.
func harvest(key: String) -> bool:
	if spec().is_empty() or not is_ripe(key):
		return false
	taken[key] = now_days()
	_refresh()
	var pos := Vector3.ZERO
	for m: Dictionary in _members:
		if m["key"] == key:
			pos = m["pos"]
	harvested.emit(spec()["item"], pos)
	return true

## Spielstand: nur Schluessel, deren Frist noch laeuft.
func state() -> Dictionary:
	var out := {}
	var now := now_days()
	for k in taken:
		if now - float(taken[k]) < REGROW_DAYS:
			out[k] = float(taken[k])
	return out

func restore(d: Dictionary) -> void:
	taken.clear()
	for k in d:
		taken[str(k)] = float(d[k])
	_refresh()
