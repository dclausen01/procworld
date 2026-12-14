class_name CaveWorld
extends Node3D

## T418 Teil A: Hoehlen als eigener Innenraum. Die Hoehenkarte bleibt unveraendert: der Gang liegt UNTER dem Gelaende (Terrain-Shader: cull_back, von innen
## unsichtbar), sichtbar ist von aussen nur der Vorbau mit schwarzer Tuer an der Felswand und Geroell davor (`Portal`). Das Innere (`Interior`, Ebene 2) bekommt
## nur Fackellicht (shaders/cave.gdshader; Sonne und Mond schliessen Ebene 2 aus). Begehen: wer die Ebene an der Tuer (t = 0) von aussen ueberschreitet, ist
## "drinnen" - dann ersetzt `floor_at` das Gelaende, `resolve` haelt ihn im Gang (Rechtecke je Strecke), Decke bremst Spruenge. Der Spieler ruft tick/resolve.

const LAYER_INTERIOR := 2           ## Visual-Ebene 2 (Wert 2)
const NEAR := 90.0                  ## so nah am Eingang ist der Innenraum sichtbar/aktiv
const R := 0.3                      ## Koerperradius gegen die Waende
const ROCK := Color(0.30, 0.27, 0.24)
const SCREE := Color(0.36, 0.33, 0.30)

var caves: Array[Dictionary] = []
var terrain: HeightField
var inside := false
var active := -1                    ## Index der Hoehle, in der man steht
var _prev := Vector2(INF, INF)
var _interior: Array[MeshInstance3D] = []
var _portal: Array[MeshInstance3D] = []

func _init() -> void:
	name = "Caves"

func setup(f: HeightField, list: Array[Dictionary], sun: Light3D = null, moon: Light3D = null) -> void:
	terrain = f
	caves = list
	for c in caves:
		_build_cave(c)
	for l in [sun, moon]:
		if l != null:
			(l as Light3D).light_cull_mask = 0xFFFFF & ~LAYER_INTERIOR   # Innenraum bekommt kein Sonnen-/Mondlicht

# ---------------------------------------------------------------- Geometrie

static func _pt(s: Dictionary, t: float, lat: float, up: float) -> Vector3:
	var a: Vector3 = s["a"]
	var d: Vector2 = s["d"]
	return Vector3(a.x + d.x * t - d.y * lat, a.y + float(s["g"]) * t + up, a.z + d.y * t + d.x * lat)

static func _quad(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color) -> void:
	var nrm := (p1 - p0).cross(p3 - p0).normalized()
	var base := v.size()
	for p in [p0, p1, p2, p3]:
		v.append(p)
		n.append(nrm)
		c.append(col)
	for o in [0, 2, 1, 0, 3, 2]:   # Godot: im Uhrzeigersinn = Vorderseite; cull_disabled sieht ohnehin beide
		ix.append(base + o)

## Normale zeigt (per Vorzeichen) zu `toward`.
static func _quad_to(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, col: Color, toward: Vector3) -> void:
	var nrm := (p1 - p0).cross(p3 - p0)
	if nrm.dot(toward - p0) >= 0.0:
		_quad(v, n, c, ix, p0, p1, p2, p3, col)
	else:
		_quad(v, n, c, ix, p0, p3, p2, p1, col)

static func _mesh_of(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, into: ArrayMesh) -> void:
	if v.is_empty():
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	into.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)

## Wand einer Seite von t0 bis t1 in Stuecken ohne die Oeffnungen (cuts: {t, half, side, h}); darueber ein Sturz bis zur Decke.
static func _wall(v, n, c, ix, s: Dictionary, side: float, col: Color) -> void:
	var w: float = s["w"]
	var h: float = s["h"]
	var len: float = s["len"]
	var lat := side * w * 0.5
	var cuts: Array = (s["cuts"] as Array).filter(func(k): return float(k["side"]) == side)
	cuts.sort_custom(func(a, b): return a["t"] < b["t"])
	var t := 0.0
	var mid := _pt(s, len * 0.5, 0.0, h * 0.5)
	for k in cuts:
		var a: float = float(k["t"]) - float(k["half"])
		var b: float = float(k["t"]) + float(k["half"])
		if a > t:
			_quad_to(v, n, c, ix, _pt(s, t, lat, 0.0), _pt(s, a, lat, 0.0), _pt(s, a, lat, h), _pt(s, t, lat, h), col, mid)
		if float(k["h"]) < h:
			_quad_to(v, n, c, ix, _pt(s, a, lat, float(k["h"])), _pt(s, b, lat, float(k["h"])), _pt(s, b, lat, h), _pt(s, a, lat, h), col, mid)
		t = b
	if t < len:
		_quad_to(v, n, c, ix, _pt(s, t, lat, 0.0), _pt(s, len, lat, 0.0), _pt(s, len, lat, h), _pt(s, t, lat, h), col, mid)

func _build_cave(c: Dictionary) -> void:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	for s: Dictionary in c["segs"]:
		var w: float = s["w"]
		var h: float = s["h"]
		var len: float = s["len"]
		var inner := _pt(s, len * 0.5, 0.0, h * 0.5)
		_quad_to(v, n, col, ix, _pt(s, 0, -w * 0.5, 0), _pt(s, len, -w * 0.5, 0), _pt(s, len, w * 0.5, 0), _pt(s, 0, w * 0.5, 0), ROCK.darkened(0.15), inner)
		_quad_to(v, n, col, ix, _pt(s, 0, -w * 0.5, h), _pt(s, len, -w * 0.5, h), _pt(s, len, w * 0.5, h), _pt(s, 0, w * 0.5, h), ROCK, inner)
		_wall(v, n, col, ix, s, 1.0, ROCK)
		_wall(v, n, col, ix, s, -1.0, ROCK)
		_quad_to(v, n, col, ix, _pt(s, len, -w * 0.5, 0), _pt(s, len, w * 0.5, 0), _pt(s, len, w * 0.5, h), _pt(s, len, -w * 0.5, h), ROCK.darkened(0.1), inner)   # Ende (nur Sackgassen haben eins)
	var im := ArrayMesh.new()
	_mesh_of(v, n, col, ix, im)
	var mi := MeshInstance3D.new()
	mi.name = "Interior_%d" % int(c["id"])
	mi.mesh = im
	mi.layers = LAYER_INTERIOR
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/cave.gdshader")
	mi.material_override = mat
	mi.visible = false
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_interior.append(mi)
	_portal.append(_build_portal(c))

func _build_portal(c: Dictionary) -> MeshInstance3D:
	var m: Dictionary = c["segs"][0]
	var w: float = m["w"]
	var h: float = m["h"]
	var A: float = c["approach"]
	var d: Vector2 = m["d"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 41800 + int(c["id"])
	# Geroell: flache Brocken vor und neben dem Eingang, auf dem Gelaende
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	for k in 14:
		var t := rng.randf_range(-5.0, A * 0.6)
		var lat := rng.randf_range(-w * 0.5 - 2.0, w * 0.5 + 2.0)
		if t > -0.2 and absf(lat) < w * 0.5 + 0.4:
			lat = signf(lat + 0.001) * (w * 0.5 + 0.4 + rng.randf() * 1.5)
		var p := _pt(m, t, lat, 0.0)
		var gy := terrain.height_at(p.x, p.z) if terrain != null else p.y
		var sz := Vector3(rng.randf_range(0.35, 0.9), rng.randf_range(0.25, 0.6), rng.randf_range(0.35, 0.9))
		var ctr := Vector3(p.x, gy + sz.y * 0.35, p.z)
		var yaw := rng.randf() * TAU
		var bx := Basis(Vector3.UP, yaw)
		for ax in 3:
			for sg in [-1.0, 1.0]:
				var nrm := Vector3.ZERO
				nrm[ax] = sg
				var u := Vector3.ZERO
				u[(ax + 1) % 3] = sz[(ax + 1) % 3] * 0.5
				var ww := Vector3.ZERO
				ww[(ax + 2) % 3] = sz[(ax + 2) % 3] * 0.5
				var f0 := nrm * sz[ax] * 0.5
				var q0 := ctr + bx * (f0 - u - ww)
				var q1 := ctr + bx * (f0 + u - ww)
				var q2 := ctr + bx * (f0 + u + ww)
				var q3 := ctr + bx * (f0 - u + ww)
				_quad_to(v, n, col, ix, q0, q1, q2, q3, SCREE.lerp(ROCK, rng.randf() * 0.5), ctr + bx * nrm * 5.0)
	# Tuer: schwarze Flaeche an der Felswand (Vorderseite nach aussen, von innen unsichtbar)
	var tv := PackedVector3Array()
	var tn := PackedVector3Array()
	var tc := PackedColorArray()
	var ti := PackedInt32Array()
	var out_dir := Vector3(-d.x, 0.0, -d.y)
	_quad_to(tv, tn, tc, ti, _pt(m, A, -w * 0.5, 0.0), _pt(m, A, w * 0.5, 0.0), _pt(m, A, w * 0.5, h), _pt(m, A, -w * 0.5, h), Color(0.02, 0.02, 0.02), _pt(m, A, 0.0, h * 0.5) + out_dir * 5.0)
	var mesh := ArrayMesh.new()
	_mesh_of(v, n, col, ix, mesh)
	_mesh_of(tv, tn, tc, ti, mesh)
	var mi := MeshInstance3D.new()
	mi.name = "Portal_%d" % int(c["id"])
	mi.mesh = mesh
	var rock_mat := StandardMaterial3D.new()
	rock_mat.vertex_color_use_as_albedo = true
	rock_mat.roughness = 1.0
	mesh.surface_set_material(0, rock_mat)
	var door_mat := StandardMaterial3D.new()
	door_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	door_mat.albedo_color = Color(0.02, 0.02, 0.02)
	door_mat.cull_mode = BaseMaterial3D.CULL_BACK
	mesh.surface_set_material(1, door_mat)
	add_child(mi)
	return mi

# ---------------------------------------------------------------- Abfragen (Gelaende + Innenraum)

## (t, lat) von q in der Achse der Strecke s.
static func _tl(s: Dictionary, q: Vector2) -> Vector2:
	var a: Vector3 = s["a"]
	var d: Vector2 = s["d"]
	var r := Vector2(q.x - a.x, q.y - a.z)
	return Vector2(r.dot(d), r.dot(Vector2(-d.y, d.x)))

## Punkt der Strecke s bei (t, lat).
static func _xz(s: Dictionary, t: float, lat: float) -> Vector2:
	var a: Vector3 = s["a"]
	var d: Vector2 = s["d"]
	return Vector2(a.x + d.x * t - d.y * lat, a.z + d.y * t + d.x * lat)

static func floor_of(s: Dictionary, t: float) -> float:
	return (s["a"] as Vector3).y + float(s["g"]) * t

## Auf den erlaubten Bereich der Strecke begrenzt (Koerperradius abgezogen). Gibt [Abstand, Punkt].
static func _clamp_seg(s: Dictionary, q: Vector2, r: float, main_open: bool) -> Array:
	var tl := _tl(s, q)
	var lo: float = float(s["t0"]) if not main_open else -1e9
	var t := clampf(tl.x, lo, float(s["len"]) - r)
	var hl: float = maxf(float(s["w"]) * 0.5 - r, 0.0)
	var lat := clampf(tl.y, -hl, hl)
	var p := _xz(s, t, lat)
	return [p.distance_to(q), p, t]

## Auf welcher Strecke steht man, nach dem Muster "innen am liebsten": Index, oder -1.
func _seg_at(c: Dictionary, q: Vector2) -> int:
	var best := -1
	var score := 1e9
	for i in (c["segs"] as Array).size():
		var s: Dictionary = c["segs"][i]
		var tl := _tl(s, q)
		var hw: float = float(s["w"]) * 0.5
		if tl.x >= float(s["t0"]) and tl.x <= float(s["len"]) and absf(tl.y) <= hw:
			var sc := absf(tl.y) / hw
			if sc < score:
				score = sc
				best = i
	return best

## Boden unter q im Gang (nur sinnvoll, wenn `inside`).
func floor_at(x: float, z: float) -> float:
	if active < 0:
		return -INF
	var c: Dictionary = caves[active]
	var q := Vector2(x, z)
	var i := _seg_at(c, q)
	if i < 0:
		var bd := 1e9
		for k in (c["segs"] as Array).size():
			var r := _clamp_seg(c["segs"][k], q, 0.0, k == 0)
			if r[0] < bd:
				bd = r[0]
				i = k
	var s: Dictionary = c["segs"][i]
	return floor_of(s, clampf(_tl(s, q).x, 0.0, float(s["len"])))   # unter dem Hauptgang gilt dessen Boden (t < 0 des Abzweigs)

func ceiling_at(x: float, z: float) -> float:
	if active < 0:
		return INF
	var c: Dictionary = caves[active]
	var i := _seg_at(c, Vector2(x, z))
	if i < 0:
		return INF
	var s: Dictionary = c["segs"][i]
	return floor_of(s, maxf(_tl(s, Vector2(x, z)).x, 0.0)) + float(s["h"])

## Unterwegs: sichtbar machen, was nah ist. Billig (einmal je Bild).
func tick(pos: Vector3) -> void:
	for i in caves.size():
		var m: Dictionary = caves[i]["segs"][0]
		var a: Vector3 = m["a"]
		_interior[i].visible = Vector2(pos.x - a.x, pos.z - a.z).length() < NEAR + float(caves[i]["depth"])

## Nach der Bewegung: Zustand (drinnen/draussen) nachfuehren und die Position begrenzen. Gibt die korrigierte Position zurueck.
func resolve(pos: Vector3) -> Vector3:
	var q := Vector2(pos.x, pos.z)
	if caves.is_empty():
		return pos
	if not inside:
		for i in caves.size():
			var c: Dictionary = caves[i]
			var m: Dictionary = c["segs"][0]
			var a: Vector3 = m["a"]
			if Vector2(q.x - a.x, q.y - a.z).length() > float(c["depth"]) + 10.0:
				continue
			var tl := _tl(m, q)
			var hw: float = float(m["w"]) * 0.5
			if _prev.x != INF:
				var pt := _tl(m, _prev)
				if pt.x < 0.0 and tl.x >= 0.0 and absf(tl.y) <= hw and absf(pos.y - floor_of(m, tl.x)) <= 1.6:
					inside = true
					active = i
					break
			if tl.x >= 0.0 and tl.x <= float(c["approach"]) + 0.3 and absf(tl.y) < hw + R:   # Vorbau von aussen: Wand
				var side := signf(tl.y) if absf(tl.y) > 0.001 else 1.0
				var p := _xz(m, tl.x, side * (hw + R))
				_prev = q
				return Vector3(p.x, pos.y, p.y)
	if inside:
		var c2: Dictionary = caves[active]
		var m2: Dictionary = c2["segs"][0]
		var tl2 := _tl(m2, q)
		if tl2.x < 0.0 and absf(tl2.y) <= float(m2["w"]) * 0.5 + R:
			inside = false   # zur Tuer hinaus
			active = -1
			_prev = q
			return pos
		var best := 1e9
		var bp := q
		for k in (c2["segs"] as Array).size():
			var r := _clamp_seg(c2["segs"][k], q, R, k == 0)
			if r[0] < best:
				best = r[0]
				bp = r[1]
		_prev = bp
		return Vector3(bp.x, pos.y, bp.y)
	_prev = q
	return pos

func leave() -> void:
	inside = false
	active = -1
