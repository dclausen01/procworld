class_name Herbs
extends Node3D

## T321: Kraeuter in den Blumenflaechen. Wie WildGrain: aus Weltseed und Zelle abgeleitet (kein Hub), nur der Umkreis WINDOW_R wird erzeugt,
## lokal geerntet, nach REGROW_DAYS Spieltagen wieder da. Sommer Rosmarin und Thymian, Herbst Salbei und Beifuss, Fruehling nur Blumen,
## Winter nur Salbei ueber HIGH_M (dort bluehen keine Blumen mehr - dieselben Flecken ohne Hoehendeckel). Der passende Inseltyp traegt 3x so viel.

signal harvested(herb: StringName, pos: Vector3)

const CELL := 7.0
const WINDOW_R := 90.0
const REBUILD_M := 20.0
const REGROW_DAYS := 2.0
const REACH := 2.4
const HIGH_M := 120.0
const HIGH_SLOPE := 0.45
const BASE_P := 0.22          ## Anteil der Zellen im Blumenfleck, die ein Kraut tragen (je Art)
const FAVOR := 3.0
const SALT := 3211
const KINDS: Array[StringName] = [&"rosemary", &"thyme", &"sage", &"mugwort"]
const NAMES := {&"rosemary": "Rosmarin", &"thyme": "Thymian", &"sage": "Salbei", &"mugwort": "Beifuss"}
const HOME := {&"rosemary": [&"fels", &"vulkan"], &"thyme": [&"mischwald"], &"sage": [&"nord"], &"mugwort": [&"moor"]}

var terrain: HeightField
var tod: TimeOfDay
var player: Node3D
var seg_key := "0_0"
var season_day := Seasons.START_OFFSET
var taken: Dictionary = {}
var avoid: Array[Vector3] = []
var blocked_fn := Callable()
var _mm := {}                 ## Art -> MultiMeshInstance3D
var _members: Array = []      ## [{key, pos, yaw, sc, roll, high}]
var _center := Vector2(1e9, 1e9)
var _dirty := true
var _t := 0.0
var _last_season := -1

static func patch_noise(seed_v: int) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.seed = seed_v + 91   # dieselben Flecken wie die Blumen
	n.frequency = Flowers.PATCH_FREQ
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	return n

## Der Platz der Zelle (ci, cj): {key, pos, yaw, sc, roll, high} oder leer. `high` = Bergplatz ueber HIGH_M (nur Winter-Salbei).
static func cell_member(t: HeightField, patch: FastNoiseLite, seg: String, ci: int, cj: int, avoid_list: Array[Vector3] = []) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([t.config.world_seed, ci, cj, SALT])
	var x := (float(ci) + rng.randf()) * CELL
	var z := (float(cj) + rng.randf()) * CELL
	var roll := rng.randf()
	var yaw := rng.randf() * TAU
	var sc := rng.randf_range(0.9, 1.25)
	var half := t.config.size_m * 0.5 - 8.0
	if absf(x) > half or absf(z) > half or patch.get_noise_2d(x, z) * 0.5 + 0.5 <= Flowers.PATCH_LO:
		return {}
	var h := t.plan_height_at(x, z)
	var high := h > HIGH_M
	if high:
		if Flowers.slope(t, x, z) > HIGH_SLOPE:
			return {}
	elif not Flowers.site_ok(t, x, z):
		return {}
	for a in avoid_list:
		if Vector2(x - a.x, z - a.z).length() < a.y:
			return {}
	return {"key": "%s:%d:%d" % [seg, ci, cj], "pos": Vector3(x, t.height_at(x, z), z), "yaw": yaw, "sc": sc, "roll": roll, "high": high}

## Welches Kraut der Platz in Jahreszeit `season` (0 Fruehling .. 3 Winter) auf Inseltyp `isle` traegt; &"" = keines.
static func species(m: Dictionary, season: int, isle: StringName) -> StringName:
	var kinds: Array = []
	match season:
		1: kinds = [&"rosemary", &"thyme"]
		2: kinds = [&"sage", &"mugwort"]
		3: kinds = [&"sage"] if m["high"] else []
	var acc := 0.0
	for k: StringName in kinds:
		acc += BASE_P * (FAVOR if isle in HOME[k] else 1.0)
		if float(m["roll"]) < acc:
			return k
	return &""

func now_days() -> float:
	return float(tod.day) + tod.hour / 24.0 if tod != null else 0.0

func is_grown(key: String) -> bool:
	return not taken.has(key) or now_days() - float(taken[key]) >= REGROW_DAYS

## Art, die jetzt an diesem Platz steht (&"" = nichts, auch abgeerntet).
func herb_at(m: Dictionary) -> StringName:
	if not is_grown(m["key"]):
		return &""
	return species(m, Seasons.index(season_day), terrain.config.island_type)

func setup(field: HeightField, key: String) -> void:
	terrain = field
	seg_key = key
	name = "Herbs"
	for k in KINDS:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh(k)
		mm.instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.name = str(k)
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		_mm[k] = mi

## Vier Wuchsformen aus Quadern: Rosmarin (steife dunkle Nadeln), Thymian (flaches Polster mit rosa Blueten), Salbei (graue Blaetter,
## violette Kerzen), Beifuss (hoch, gelbgruen).
static func _mesh(kind: StringName) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var box := func(c: Vector3, s: Vector3, col: Color): WildGrain._box(verts, norms, cols, idx, c, s, col)
	for k in 7:
		var a := float(k) * TAU / 7.0
		var r := 0.0 if k == 0 else 0.17
		var o := Vector3(cos(a) * r, 0.0, sin(a) * r)
		match kind:
			&"rosemary":
				box.call(o + Vector3(0, 0.24, 0), Vector3(0.07, 0.48, 0.07), Color(0.02, 0.16, 0.12))
				box.call(o + Vector3(0, 0.50, 0), Vector3(0.09, 0.07, 0.09), Color(0.28, 0.45, 0.85))
			&"thyme":
				box.call(o + Vector3(0, 0.07, 0), Vector3(0.18, 0.13, 0.18), Color(0.07, 0.22, 0.05))
				box.call(o + Vector3(0, 0.17, 0), Vector3(0.10, 0.07, 0.10), Color(0.85, 0.20, 0.55))
			&"sage":
				box.call(o + Vector3(0, 0.15, 0), Vector3(0.20, 0.10, 0.12), Color(0.30, 0.42, 0.34))
				box.call(o + Vector3(0, 0.36, 0), Vector3(0.05, 0.32, 0.05), Color(0.22, 0.05, 0.55))
			_:
				box.call(o + Vector3(0, 0.34, 0), Vector3(0.05, 0.68, 0.05), Color(0.30, 0.30, 0.04))
				box.call(o + Vector3(0, 0.55, 0), Vector3(0.14, 0.22, 0.14), Color(0.62, 0.55, 0.05))
	idx.reverse()   # sonst sieht man die Rueckseiten: gedrehte Normalen, alles duenkel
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
	mat.roughness = 0.9
	m.surface_set_material(0, mat)
	return m

func update(center: Vector3, force := false) -> void:
	if terrain == null:
		return
	var c := Vector2(center.x, center.z)
	if force or c.distance_to(_center) > REBUILD_M:
		_center = c
		_collect()
		_dirty = true
	if _dirty:
		_refresh()

func _process(delta: float) -> void:
	_t += delta
	if _t < 0.25 or player == null:
		return
	_t = 0.0
	update(player.global_position)
	var s := Seasons.index(season_day)
	if s != _last_season or (not taken.is_empty() and Engine.get_process_frames() % 8 == 0):
		_last_season = s
		_dirty = true

func _collect() -> void:
	_members.clear()
	var patch := patch_noise(terrain.config.world_seed)
	for j in range(floori((_center.y - WINDOW_R) / CELL), floori((_center.y + WINDOW_R) / CELL) + 1):
		for i in range(floori((_center.x - WINDOW_R) / CELL), floori((_center.x + WINDOW_R) / CELL) + 1):
			var m := cell_member(terrain, patch, seg_key, i, j, avoid)
			if m.is_empty() or (blocked_fn.is_valid() and blocked_fn.call((m["pos"] as Vector3).x, (m["pos"] as Vector3).z)):
				continue
			_members.append(m)

func _refresh() -> void:
	_dirty = false
	var lists := {}
	for k in KINDS:
		lists[k] = [] as Array[Transform3D]
	for m: Dictionary in _members:
		var k := herb_at(m)
		if k != &"":
			(lists[k] as Array[Transform3D]).append(Transform3D(Basis(Vector3.UP, float(m["yaw"])).scaled(Vector3.ONE * float(m["sc"])), m["pos"]))
	for k in KINDS:
		var mm: MultiMesh = (_mm[k] as MultiMeshInstance3D).multimesh
		var l: Array[Transform3D] = lists[k]
		mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i])

func members() -> Array:
	return _members

## E: die naechste Pflanze in Reichweite.
func offers() -> Array:
	if player == null or terrain == null:
		return []
	var pp: Vector3 = player.global_position
	var best := {}
	var best_d := REACH + 1.0
	for m: Dictionary in _members:
		var p: Vector3 = m["pos"]
		if absf(p.y - pp.y) > 2.5 or herb_at(m) == &"":
			continue
		var d := Vector2(p.x - pp.x, p.z - pp.z).length()
		if d < best_d:
			best_d = d
			best = m
	if best.is_empty() or best_d > REACH:
		return []
	var key: String = best["key"]
	var pos: Vector3 = best["pos"]
	return [{"text": "%s ernten" % NAMES[herb_at(best)], "key": &"e", "pos": pos + Vector3(0, 0.3, 0), "reach": REACH, "target": "kraut" + key, "act": func(): harvest(key)}]

## Ernte: die Art, die dort stand (&"" = nichts). Das Kraut gibt der Aufrufer (Signal) ins Gepaeck.
func harvest(key: String) -> StringName:
	for m: Dictionary in _members:
		if m["key"] != key:
			continue
		var k := herb_at(m)
		if k == &"":
			return k
		taken[key] = now_days()
		_refresh()
		harvested.emit(k, m["pos"])
		return k
	return &""

func state() -> Dictionary:
	var out := {}
	for k in taken:
		if now_days() - float(taken[k]) < REGROW_DAYS:
			out[k] = float(taken[k])
	return out

func restore(d: Dictionary) -> void:
	taken.clear()
	for k in d:
		taken[str(k)] = float(d[k])
	_dirty = true
