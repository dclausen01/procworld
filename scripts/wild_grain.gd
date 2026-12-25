class_name WildGrain
extends Node3D

## T407: Wildkorn - seltene goldene Aehrenbueschel im Gras. Reine Flora: abgeleitet aus dem Weltseed (kein Hub, keine Karte), lokal abgeerntet.
## Gruppen von 2-5 Bueschel, je Zelle von CELL m ein Gruppenmittelpunkt (-> 1 Buschel je ~260 m2 Grasland). Erzeugt wird nur der Umkreis um den Spieler
## (WINDOW_R), deterministisch je Zelle (kein globaler Vorrat, auch 10-km-Welten kosten nichts).
## Jahreszeit: Fruehling gruene Halme ohne Ertrag, Sommer und Herbst reif (E: 1 Korn + 1 Saatgut), Winter nichts. Abgeerntet: Stoppeln, nach REGROW_DAYS Spieltagen reif.

signal harvested(pos: Vector3)

const CELL := 30.0
const GROUP_R := 1.8
const WINDOW_R := 130.0
const REBUILD_M := 25.0
const REGROW_DAYS := 2.0
const MIN_ABOVE_WATER := 5.0     ## wie die Blumen: jenseits des Sandstreifens
const MAX_ABOVE_WATER := 100.0   ## unter der Alpin-Toenung und weit unter der Schneegrenze
const MAX_SLOPE := 0.45          ## Gefaelle (m je m), steiler als das Gras (0,5) kaum noch; Fels im Gelaende-Shader beginnt erst bei ~1,0
const MIN_MOISTURE := 0.35       ## Grasland (das Nah-Gras waechst ab 0,3 und wird mit der Feuchte dichter)
const REACH := 2.4
const SALT := 4071
const STALK_H := 0.62
const EAR_H := 0.34

var terrain: HeightField
var tod: TimeOfDay
var player: Node3D
var seg_key := "0_0"
var season_day := Seasons.START_OFFSET
var taken: Dictionary = {}        ## Schluessel -> Spieltag der Ernte (gemeinsam fuer alle Segmente; der Schluessel traegt das Segment)
var avoid: Array[Vector3] = []     ## Sperrzonen wie bei den Blumen (x = Mitte x, y = Radius, z = Mitte z)
var blocked_fn := Callable()       ## (x, z) -> true, wenn dort gebaut ist
var _ripe: MultiMeshInstance3D
var _green: MultiMeshInstance3D
var _stub: MultiMeshInstance3D
var _members: Array = []           ## [{key, pos, yaw, sc}] im Fenster
var _center := Vector2(1e9, 1e9)
var _dirty := true
var _t := 0.0
var _last_state := -1

## Jahreszeit 0 Fruehling .. 3 Winter -> 0 nichts, 1 gruene Halme, 2 reif.
static func stage_of(sd: float) -> int:
	match Seasons.index(sd):
		0: return 1
		1, 2: return 2
		_: return 0

static func _hash(ci: int, cj: int, k: int, seed_v: int) -> int:
	return hash([seed_v, ci, cj, k, SALT])

## Gruen genug, flach, ueber dem Sand, unter der Alpin-Toenung, innerhalb der Welt.
static func eligible(t: HeightField, x: float, z: float, avoid_list: Array[Vector3] = []) -> bool:
	var half := t.config.size_m * 0.5 - 8.0
	if absf(x) > half or absf(z) > half:
		return false
	var aw := t.above_water_at(x, z)
	if aw < MIN_ABOVE_WATER or aw > MAX_ABOVE_WATER:
		return false
	if t.moisture_at(x, z) < MIN_MOISTURE:
		return false
	var dx := t.plan_height_at(x + 0.5, z) - t.plan_height_at(x - 0.5, z)
	var dz := t.plan_height_at(x, z + 0.5) - t.plan_height_at(x, z - 0.5)
	if sqrt(dx * dx + dz * dz) > MAX_SLOPE:
		return false
	for a in avoid_list:
		if Vector2(x - a.x, z - a.z).length() < a.y:
			return false
	return true

## Die Bueschel der Zelle (ci, cj): [{key, pos}]; leer, wenn der Gruppenmittelpunkt nicht im Gras liegt oder weniger als 2 Bueschel passen.
static func cell_members(t: HeightField, seed_v: int, seg: String, ci: int, cj: int, avoid_list: Array[Vector3] = []) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = _hash(ci, cj, 0, seed_v)
	var cx := (float(ci) + 0.15 + 0.7 * rng.randf()) * CELL
	var cz := (float(cj) + 0.15 + 0.7 * rng.randf()) * CELL
	var n := rng.randi_range(2, 5)
	var out := []
	if not eligible(t, cx, cz, avoid_list):
		return out
	for k in n:
		var a := rng.randf() * TAU
		var r := rng.randf_range(0.35, GROUP_R)
		var x := cx + cos(a) * r
		var z := cz + sin(a) * r
		if eligible(t, x, z, avoid_list):
			out.append({"key": "%s:%d:%d:%d" % [seg, ci, cj, k], "pos": Vector3(x, t.height_at(x, z), z), "yaw": rng.randf() * TAU, "sc": rng.randf_range(0.9, 1.2)})
	return out if out.size() >= 2 else []

func now_days() -> float:
	return float(tod.day) + tod.hour / 24.0 if tod != null else 0.0

func is_ripe(key: String) -> bool:
	return not taken.has(key) or now_days() - float(taken[key]) >= REGROW_DAYS

## Zustand eines Buschels jetzt: 0 nicht da (Winter), 1 gruen (Fruehling), 2 reif, 3 Stoppeln (abgeerntet).
func state_of(key: String) -> int:
	var st := stage_of(season_day)
	if st == 0:
		return 0
	if not is_ripe(key):
		return 3
	return st

func setup(field: HeightField, key: String) -> void:
	terrain = field
	seg_key = key
	name = "WildGrain"
	_ripe = _make_mmi("Ripe", _tuft_mesh(Color(0.50, 0.38, 0.06), Color(1.0, 0.78, 0.06), true))
	_green = _make_mmi("Green", _tuft_mesh(Color(0.10, 0.30, 0.03), Color(0.14, 0.42, 0.04), true))
	_stub = _make_mmi("Stubble", _tuft_mesh(Color(0.28, 0.22, 0.06), Color(0, 0, 0), false))

func _make_mmi(n: String, mesh: Mesh) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = n
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi

static func _tuft_mesh(stalk: Color, ear: Color, with_ear: bool) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var h := STALK_H if with_ear else 0.14
	for k in 5:
		var a := float(k) * TAU / 5.0 + 0.4
		var o := Vector3(cos(a) * 0.13, 0.0, sin(a) * 0.13)
		var lean := Vector3(cos(a) * 0.05, 0.0, sin(a) * 0.05)
		_box(verts, norms, cols, idx, o + Vector3(0, h * 0.5, 0) + lean * 0.5, Vector3(0.035, h, 0.035), stalk)
		if with_ear:
			_box(verts, norms, cols, idx, o + Vector3(0, h + EAR_H * 0.5, 0) + lean, Vector3(0.15, EAR_H, 0.15), ear)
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
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	if with_ear and ear.r > 0.9:   # reifes Gold: leicht selbstleuchtend, damit es aus 8 m gegen das Gras steht
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.72, 0.1)
		mat.emission_energy_multiplier = 0.25
	m.surface_set_material(0, mat)
	return m

static func _box(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var faces := [[Vector3(0, 0, 1), Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)],
		[Vector3(0, 0, -1), Vector3(1, -1, -1), Vector3(-1, -1, -1), Vector3(-1, 1, -1), Vector3(1, 1, -1)],
		[Vector3(1, 0, 0), Vector3(1, -1, 1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(1, 1, 1)],
		[Vector3(-1, 0, 0), Vector3(-1, -1, -1), Vector3(-1, -1, 1), Vector3(-1, 1, 1), Vector3(-1, 1, -1)],
		[Vector3(0, 1, 0), Vector3(-1, 1, 1), Vector3(1, 1, 1), Vector3(1, 1, -1), Vector3(-1, 1, -1)],
		[Vector3(0, -1, 0), Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, -1, 1), Vector3(-1, -1, 1)]]
	for f in faces:
		var base := verts.size()
		for i in range(1, 5):
			verts.append(c + (f[i] as Vector3) * h)
			norms.append(f[0])
			cols.append(col)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])

## Spielerposition mitfuehren; bei Bewegung ueber REBUILD_M, Zustandswechsel (Jahreszeit, Ernte, Nachwachsen) neu fuellen.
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
	var st := stage_of(season_day)
	if st != _last_state:
		_last_state = st
		_dirty = true
	elif not taken.is_empty() and Engine.get_process_frames() % 8 == 0:
		_dirty = true   # Nachwachsen: ein Buschel wird wieder reif, ohne dass der Spieler etwas tut

func _collect() -> void:
	_members.clear()
	var seed_v := terrain.config.world_seed
	var i0 := floori((_center.x - WINDOW_R) / CELL)
	var i1 := floori((_center.x + WINDOW_R) / CELL)
	var j0 := floori((_center.y - WINDOW_R) / CELL)
	var j1 := floori((_center.y + WINDOW_R) / CELL)
	for j in range(j0, j1 + 1):
		for i in range(i0, i1 + 1):
			for m: Dictionary in cell_members(terrain, seed_v, seg_key, i, j, avoid):
				var p: Vector3 = m["pos"]
				if blocked_fn.is_valid() and blocked_fn.call(p.x, p.z):
					continue
				_members.append(m)

func _refresh() -> void:
	_dirty = false
	var lists := {2: [] as Array[Transform3D], 1: [] as Array[Transform3D], 3: [] as Array[Transform3D]}
	for m: Dictionary in _members:
		var st := state_of(m["key"])
		if st == 0:
			continue
		var b := Basis(Vector3.UP, float(m["yaw"])).scaled(Vector3.ONE * float(m["sc"]))
		(lists[st] as Array[Transform3D]).append(Transform3D(b, m["pos"]))
	for pair in [[_ripe, 2], [_green, 1], [_stub, 3]]:
		var mm: MultiMesh = (pair[0] as MultiMeshInstance3D).multimesh
		var l: Array[Transform3D] = lists[pair[1]]
		mm.instance_count = l.size()
		for i in l.size():
			mm.set_instance_transform(i, l[i])

## Alle Bueschel im Fenster (Pruefungen): [{key, pos}]
func members() -> Array:
	return _members

## E: das naechste reife Buschel in Reichweite.
func offers() -> Array:
	if player == null or terrain == null or stage_of(season_day) != 2:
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
	return [{"text": "Wildkorn ernten", "key": &"e", "pos": pos + Vector3(0, 0.4, 0), "reach": REACH, "target": "wildkorn" + key, "act": func(): harvest(key)}]

## Ernte: true, wenn reif war. Das Gut gibt der Aufrufer (Signal) ins Gepaeck.
func harvest(key: String) -> bool:
	if stage_of(season_day) != 2 or not is_ripe(key):
		return false
	taken[key] = now_days()
	_refresh()   # sofort sichtbar: Stoppeln
	var pos := Vector3.ZERO
	for m: Dictionary in _members:
		if m["key"] == key:
			pos = m["pos"]
	harvested.emit(pos)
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
	_dirty = true
