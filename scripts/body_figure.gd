class_name BodyFigure
extends Node3D

## T447: Echte Koerper. EINE Figur fuer alle (Mitspieler und eigener Koerper in Ego-Sicht): ein Mesh, ein Skelett, ein Draw Call.
## Alles im Code aus Ringen (Loft) und Quadern gebaut, flach schattiert, ~600 Dreiecke; Fusssohlen auf y = 0, Gesamthoehe 1,80 m, Schulterbreite 0,45 m.
## Das Skelett hat nur 11 Knochen (Huefte, Rumpf, Kopf, 2 x Ober-/Unterarm, 2 x Ober-/Unterschenkel); jedes Vieleck haengt mit Gewicht 1 an EINEM Knochen.
## Posen kommen aus dem Zustand, den es schon gibt (pos-Feld `st`: walk, sit, swim, boat, glide, ride, climb): Gehen, Stehen (Atmen), Sitzen, Schwimmen,
## Boot, Drachenflug, Hieb. Alles andere steht einfach. Optik ohne Kollision und ohne Einfluss auf Steuerung.

const HEIGHT := 1.80
const SHOULDER_W := 0.45
const EYE := 1.70                 ## Augenhoehe des Spielers (PlayerController.EYE_HEIGHT)
const SIDES := 8                  ## Ecken der Ringe fuer Rumpf und Kopf
const LIMB_SIDES := 8
const STRIDE := 1.4               ## Schrittlaenge (m) je Beinzyklus: Takt = Tempo / STRIDE
const SWING_T := 0.25             ## Hieb: Zeit hin und zurueck (s)

enum { HIPS, SPINE, HEAD, UARM_L, LARM_L, UARM_R, LARM_R, THIGH_L, SHIN_L, THIGH_R, SHIN_R }
const BONE_NAMES := ["hips", "spine", "head", "uarm_l", "larm_l", "uarm_r", "larm_r", "thigh_l", "shin_l", "thigh_r", "shin_r"]
const BONE_PARENT := [-1, HIPS, SPINE, SPINE, UARM_L, SPINE, UARM_R, HIPS, THIGH_L, HIPS, THIGH_R]
## Ruhelage (lokal zum Elternknochen): Huefte 0,90 m; Rumpf dort; Kopf/Schultern darueber; Knie bei 0,48 m
const BONE_REST := [Vector3(0, 0.90, 0), Vector3.ZERO, Vector3(0, 0.56, 0), Vector3(-0.18, 0.54, 0), Vector3(0, -0.30, 0), Vector3(0.18, 0.54, 0), Vector3(0, -0.30, 0),
	Vector3(-0.095, 0, 0), Vector3(0, -0.42, 0), Vector3(0.095, 0, 0), Vector3(0, -0.42, 0)]

const SKIN := Color(0.86, 0.66, 0.52)
const TROUSERS := Color(0.22, 0.25, 0.33)
const SHOES := Color(0.20, 0.14, 0.10)
const EYES := Color(0.07, 0.06, 0.06)

var skeleton: Skeleton3D
var mesh_instance: MeshInstance3D
var clothes: MeshInstance3D
var skin: Skin
var ego := false          ## eigener Koerper: ohne Kopf, Arme, Haende (die Haende kommen vom Werkzeug)
var color := Color.WHITE
var state := "walk"
var phase := 0.0          ## Beinzyklus (rad)
var speed := 0.0          ## Tempo (m/s), vom Aufrufer
var swing_t := -1.0       ## laeuft der Hieb: Zeit seit Beginn
var _t := 0.0
var _cur := {}            ## Knochen -> Euler (geglaettet)
var _hips_y := 0.90
var _lin := 1.0           ## Faktor auf die Vertexfarben (Formstufe mit Oberflaechen-Shader: +20 %)

## Figur bauen. `ego`: Variante fuer den eigenen Koerper.
static func create(col: Color, is_ego := false) -> BodyFigure:
	var f := BodyFigure.new()
	f.name = "Figure"
	f.ego = is_ego
	f.color = col
	f._build()
	return f

func _build() -> void:
	skeleton = Skeleton3D.new()
	skeleton.name = "Skel"
	add_child(skeleton)
	for i in BONE_NAMES.size():
		skeleton.add_bone(BONE_NAMES[i])
		if BONE_PARENT[i] >= 0:
			skeleton.set_bone_parent(i, BONE_PARENT[i])
		skeleton.set_bone_rest(i, Transform3D(Basis.IDENTITY, BONE_REST[i]))
	skeleton.reset_bone_poses()
	skin = skeleton.create_skin_from_rest_transforms()
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "Body"
	skeleton.add_child(mesh_instance)
	mesh_instance.skin = skin
	mesh_instance.skeleton = NodePath("..")
	mesh_instance.extra_cull_margin = 0.5   # Posen (Schwimmen, Gleiten) liegen ausserhalb der Ruhelage-Huelle
	rebuild()
	for i in BONE_NAMES.size():
		_cur[i] = Vector3.ZERO

## Mesh (und Material) neu bauen, z. B. nach Farb- oder Formstufenwechsel.
func rebuild() -> void:
	CreatureSurface.sync()
	var shader := CreatureSurface.active()
	_lin = 1.2 if shader else 1.0
	mesh_instance.mesh = build_mesh(color, ego, _lin)
	if shader:
		mesh_instance.material_override = CreatureSurface.material(CreatureSurface.plain_shader(), &"player")
	else:
		var m := StandardMaterial3D.new()
		m.vertex_color_use_as_albedo = true
		m.roughness = 1.0
		mesh_instance.material_override = m
	if clothes != null:
		clothes.material_override = mesh_instance.material_override

func set_color(col: Color) -> void:
	color = col
	rebuild()

# ---------------------------------------------------------------- Mesh

## Dreiecke eines Meshs.
static func tri_count(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n

## Hoehe, Torso-Akzent: Hemd in der Spielerfarbe, Hose, Haut, Schuhe. Alle Farben linear (Vertexfarben).
static func build_mesh(col: Color, is_ego: bool, lin := 1.0) -> ArrayMesh:
	var b := _Builder.new()
	var shirt := col.srgb_to_linear() * lin
	var skin_c := SKIN.srgb_to_linear() * lin
	var trou := TROUSERS.srgb_to_linear() * lin
	var shoe := SHOES.srgb_to_linear() * lin
	# Rumpf: Becken (Hose) und Hemd; Schultern 0,34 breit (die Arme sitzen aussen: Gesamtbreite 0,45)
	b.loft(SPINE, [[0.88, 0.150, 0.100], [0.98, 0.155, 0.105]], SIDES, trou)
	b.loft(SPINE, [[0.98, 0.155, 0.105], [1.16, 0.140, 0.100], [1.36, 0.165, 0.110], [1.44 if is_ego else 1.48, 0.170, 0.105]], SIDES, shirt)
	# Beine: Oberschenkel, Unterschenkel (Hose), Fuesse (Schuhe, Sohle auf y = 0)
	for sd in [-1.0, 1.0]:
		var x: float = 0.095 * sd
		var th := THIGH_L if sd < 0.0 else THIGH_R
		var sh := SHIN_L if sd < 0.0 else SHIN_R
		b.loft(th, [[0.92, 0.078, 0.078, x, 0.0], [0.70, 0.072, 0.072, x, 0.0], [0.48, 0.058, 0.058, x, 0.0]], LIMB_SIDES, trou)
		b.loft(sh, [[0.48, 0.058, 0.058, x, 0.0], [0.09, 0.046, 0.046, x, 0.0]], LIMB_SIDES, trou)
		b.box(sh, Vector3(x, 0.045, -0.04), Vector3(0.095, 0.09, 0.27), shoe)
	if is_ego:
		# T464: sauberer Abschluss statt offener Schnittkante: Schulterschraege, dunkler Kragenrand, kurzer Halsstummel
		b.loft(SPINE, [[1.438, 0.170, 0.105], [1.450, 0.125, 0.095]], SIDES, shirt)
		b.loft(SPINE, [[1.448, 0.115, 0.095], [1.482, 0.100, 0.085]], SIDES, shirt * Color(0.35, 0.35, 0.35))
		b.loft(SPINE, [[1.480, 0.060, 0.060], [1.500, 0.055, 0.055]], 6, skin_c)
		return b.finish()
	# Kopf mit Hals, Gesicht nur angedeutet: zwei dunkle Punkte (Augen)
	b.loft(HEAD, [[1.46, 0.045, 0.045], [1.58, 0.045, 0.045]], 6, skin_c)
	b.loft(HEAD, [[1.57, 0.070, 0.080], [1.62, 0.100, 0.108], [1.72, 0.116, 0.120], [1.80, 0.074, 0.080]], SIDES, skin_c)
	for sd in [-1.0, 1.0]:
		b.box(HEAD, Vector3(0.045 * sd, 1.69, -0.118), Vector3(0.028, 0.028, 0.018), EYES * lin)
	# Arme: Oberarm (Hemd), Unterarm und Hand (Haut)
	for sd in [-1.0, 1.0]:
		var x2: float = 0.18 * sd
		var ua := UARM_L if sd < 0.0 else UARM_R
		var la := LARM_L if sd < 0.0 else LARM_R
		b.loft(ua, [[1.44, 0.048, 0.048, x2, 0.0], [1.29, 0.042, 0.042, x2, 0.0], [1.14, 0.039, 0.039, x2, 0.0]], LIMB_SIDES, shirt)
		b.loft(la, [[1.14, 0.039, 0.039, x2, 0.0], [0.87, 0.032, 0.032, x2, 0.0]], LIMB_SIDES, skin_c)
		b.box(la, Vector3(x2, 0.82, 0.0), Vector3(0.07, 0.10, 0.09), skin_c)
	return b.finish()

## Rohbau: Vertices mit Knochengewicht 1, flach schattiert (je Dreieck eigene Ecken), Vorderseite nach aussen.
class _Builder:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var bones := PackedInt32Array()
	var ix := PackedInt32Array()

	func tri(bone: int, a: Vector3, b: Vector3, d: Vector3, out: Vector3, col: Color) -> void:
		var g := (b - a).cross(d - a)
		var nrm := g.normalized()
		if g.dot(out) > 0.0:   # Godot: im Uhrzeigersinn von aussen = Vorderseite
			var t := b
			b = d
			d = t
		else:
			nrm = -nrm
		var base := v.size()
		for p in [a, b, d]:
			v.append(p)
			n.append(nrm)
			c.append(col)
			bones.append(bone)
			bones.append(0)
			bones.append(0)
			bones.append(0)
		ix.append(base)
		ix.append(base + 1)
		ix.append(base + 2)

	## Ringe [y, rx, rz, (cx = 0, cz = 0)] zu einer geschlossenen Roehre mit Deckeln.
	func loft(bone: int, rings: Array, sides: int, col: Color) -> void:
		var pts: Array = []
		var cen: Array = []
		for r in rings:
			var cx: float = r[3] if r.size() > 3 else 0.0
			var cz: float = r[4] if r.size() > 4 else 0.0
			var ring: Array = []
			for k in sides:
				var a := TAU * (k + 0.5) / sides
				ring.append(Vector3(cx + float(r[1]) * cos(a), float(r[0]), cz + float(r[2]) * sin(a)))
			pts.append(ring)
			cen.append(Vector3(cx, float(r[0]), cz))
		for i in range(rings.size() - 1):
			for k in sides:
				var k2 := (k + 1) % sides
				var p00: Vector3 = pts[i][k]
				var p01: Vector3 = pts[i][k2]
				var p10: Vector3 = pts[i + 1][k]
				var p11: Vector3 = pts[i + 1][k2]
				var mid: Vector3 = (p00 + p01 + p10 + p11) * 0.25
				var axis_mid: Vector3 = (cen[i] + cen[i + 1]) * 0.5
				var out := Vector3(mid.x - axis_mid.x, 0.0, mid.z - axis_mid.z)
				tri(bone, p00, p01, p11, out, col)
				tri(bone, p00, p11, p10, out, col)
		for cap in [[0, Vector3.DOWN], [rings.size() - 1, Vector3.UP]]:
			var ring2: Array = pts[cap[0]]
			for k in range(1, sides - 1):
				tri(bone, ring2[0], ring2[k], ring2[k + 1], cap[1], col)

	## Quader (12 Dreiecke).
	func box(bone: int, ctr: Vector3, size: Vector3, col: Color) -> void:
		var h := size * 0.5
		for ax in 3:
			for sg in [-1.0, 1.0]:
				var nrm := Vector3.ZERO
				nrm[ax] = sg
				var u := Vector3.ZERO
				u[(ax + 1) % 3] = h[(ax + 1) % 3]
				var w := Vector3.ZERO
				w[(ax + 2) % 3] = h[(ax + 2) % 3]
				var f := ctr + nrm * h[ax]
				var q0 := f - u - w
				var q1 := f + u - w
				var q2 := f + u + w
				var q3 := f - u + w
				tri(bone, q0, q1, q2, nrm, col)
				tri(bone, q0, q2, q3, nrm, col)

	func finish() -> ArrayMesh:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_NORMAL] = n
		arr[Mesh.ARRAY_COLOR] = c
		arr[Mesh.ARRAY_INDEX] = ix
		arr[Mesh.ARRAY_BONES] = bones
		var w := PackedFloat32Array()
		w.resize(v.size() * 4)
		for i in v.size():
			w[i * 4] = 1.0
		arr[Mesh.ARRAY_WEIGHTS] = w
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		return m

# ---------------------------------------------------------------- Kleidung

## Kleidung als zweites Mesh am selben Skelett (Mantel verdickt Rumpf und Oberarme, Muetze auf dem Kopf, Handschuhe an den Haenden).
func set_wear(code: String) -> void:
	if clothes == null:
		clothes = MeshInstance3D.new()
		clothes.name = "Clothes"
		skeleton.add_child(clothes)
		clothes.skin = skin
		clothes.skeleton = NodePath("..")
		clothes.extra_cull_margin = 0.5
		clothes.material_override = mesh_instance.material_override
	clothes.mesh = Clothing.look_mesh(Clothing.parse_code(code), ego)

# ---------------------------------------------------------------- Posen

## Hieb des Werkzeugs: SWING_T s hin und zurueck (Arm mit dem Werkzeug ist der rechte).
func swing() -> void:
	swing_t = 0.0

func is_swinging() -> bool:
	return swing_t >= 0.0

## Zielpose je Zustand: {Knochen: Euler(x = nach vorn), "hips": Hoehe der Huefte}. Alles in Radiant.
func target_pose(st: String, ph: float, spd: float, t: float) -> Dictionary:
	var p := {"hips": 0.90}
	for i in BONE_NAMES.size():
		p[i] = Vector3.ZERO
	var walking := spd > 0.3 and st == "walk"
	match st:
		"sit":
			p["hips"] = 0.48
			p[THIGH_L] = Vector3(PI * 0.5, 0, 0)
			p[THIGH_R] = Vector3(PI * 0.5, 0, 0)
			p[SHIN_L] = Vector3(-PI * 0.5, 0, 0)
			p[SHIN_R] = Vector3(-PI * 0.5, 0, 0)
			p[UARM_L] = Vector3(0.35, 0, 0)
			p[UARM_R] = Vector3(0.35, 0, 0)
			p[LARM_L] = Vector3(1.0, 0, 0)
			p[LARM_R] = Vector3(1.0, 0, 0)
		"boat":
			p["hips"] = 0.48
			p[THIGH_L] = Vector3(PI * 0.5, 0, 0)
			p[THIGH_R] = Vector3(PI * 0.5, 0, 0)
			p[SHIN_L] = Vector3(-PI * 0.5, 0, 0)
			p[SHIN_R] = Vector3(-PI * 0.5, 0, 0)
			var row := sin(t * 3.2)
			p[UARM_L] = Vector3(0.55 + 0.5 * row, 0, 0)
			p[UARM_R] = Vector3(0.55 - 0.5 * row, 0, 0)
			p[LARM_L] = Vector3(0.7, 0, 0)
			p[LARM_R] = Vector3(0.7, 0, 0)
		"swim":
			# waagerecht im Wasser, Gesicht nach unten, Kopf oben; Arme ziehen abwechselnd, Beine strampeln
			p["hips"] = 1.08
			p[HIPS] = Vector3(-PI * 0.5, 0, 0)
			p[HEAD] = Vector3(PI * 0.38, 0, 0)
			var arm := sin(t * 2.6)
			p[UARM_L] = Vector3(PI + 0.9 * arm, 0, 0.1)
			p[UARM_R] = Vector3(PI - 0.9 * arm, 0, -0.1)
			p[LARM_L] = Vector3(0.3 + 0.3 * arm, 0, 0)
			p[LARM_R] = Vector3(0.3 - 0.3 * arm, 0, 0)
			var kick := sin(t * 5.0)
			p[THIGH_L] = Vector3(0.35 * kick, 0, 0)
			p[THIGH_R] = Vector3(-0.35 * kick, 0, 0)
			p[SHIN_L] = Vector3(-0.3 - 0.3 * kick, 0, 0)
			p[SHIN_R] = Vector3(-0.3 + 0.3 * kick, 0, 0)
		"glide":
			# Haengepose: Arme ueber dem Kopf an der Stange, Beine leicht nach hinten, Koerper leicht nach vorn geneigt
			p[HIPS] = Vector3(-0.30, 0, 0)
			p[UARM_L] = Vector3(PI - 0.35, 0, 0.12)
			p[UARM_R] = Vector3(PI - 0.35, 0, -0.12)
			p[THIGH_L] = Vector3(-0.35, 0, 0)
			p[THIGH_R] = Vector3(-0.30, 0, 0)
			p[SHIN_L] = Vector3(-0.25, 0, 0)
			p[SHIN_R] = Vector3(-0.20, 0, 0)
		_:
			if walking:
				var a := clampf(spd / 5.0, 0.3, 1.3)
				var s := sin(ph)
				p[THIGH_L] = Vector3(0.62 * a * s, 0, 0)
				p[THIGH_R] = Vector3(-0.62 * a * s, 0, 0)
				p[SHIN_L] = Vector3(-0.75 * a * maxf(0.0, -cos(ph)) - 0.05, 0, 0)
				p[SHIN_R] = Vector3(-0.75 * a * maxf(0.0, cos(ph)) - 0.05, 0, 0)
				p[UARM_L] = Vector3(-0.55 * a * s, 0, 0)
				p[UARM_R] = Vector3(0.55 * a * s, 0, 0)
				p[LARM_L] = Vector3(0.25 + 0.2 * a, 0, 0)
				p[LARM_R] = Vector3(0.25 + 0.2 * a, 0, 0)
			else:
				# Stand: leichtes Atemschwanken nur an Armen/Schultern (kein T-Pose)
				var br := sin(t * 1.4) * 0.008   # Atmen: kaum sichtbar (< 1 % der Silhouette)
				p[UARM_L] = Vector3(0.05, 0, 0.06 + br)
				p[UARM_R] = Vector3(0.05, 0, -0.06 - br)
				p[LARM_L] = Vector3(0.12, 0, 0)
				p[LARM_R] = Vector3(0.12, 0, 0)
	# Hieb: der rechte Arm schwingt vor und zurueck (halbe Sinuswelle ueber SWING_T)
	if swing_t >= 0.0:
		var k := sin(clampf(swing_t / SWING_T, 0.0, 1.0) * PI)
		p[UARM_R] = (p[UARM_R] as Vector3) + Vector3(1.5 * k, 0, 0)
		p[LARM_R] = (p[LARM_R] as Vector3) + Vector3(0.5 * k, 0, 0)
	return p

## Ein Schritt: Zustand `st`, Tempo `spd` (m/s, horizontal). Glaettet zur Zielpose (Rate RATE: 0,2 s reichen fuer den Zustandswechsel).
const RATE := 22.0
func update(delta: float, st: String, spd: float) -> void:
	state = st
	speed = spd
	_t += delta
	if spd > 0.3 and st == "walk":
		phase = fmod(phase + TAU * spd / STRIDE * delta, TAU)
	if swing_t >= 0.0:
		swing_t += delta
		if swing_t >= SWING_T:
			swing_t = -1.0
	var tgt := target_pose(st, phase, spd, _t)
	var k := 1.0 - exp(-RATE * delta)
	_hips_y = lerpf(_hips_y, float(tgt["hips"]), k)
	for i in BONE_NAMES.size():
		_cur[i] = (_cur[i] as Vector3).lerp(tgt[i] as Vector3, k)
		skeleton.set_bone_pose_rotation(i, Quaternion.from_euler(_cur[i]))
	skeleton.set_bone_pose_position(HIPS, Vector3(0, _hips_y, 0))

## Sofort in die Zielpose (Tests, Neuaufbau).
func snap(st: String, spd := 0.0) -> void:
	update(100.0, st, spd)

## Weltposition eines Knochens (Gelenk) bzw. eines Punkts im Raum des Knochens.
func bone_point(bone: int, local := Vector3.ZERO) -> Vector3:
	return global_transform * (skeleton.get_bone_global_pose(bone) * local)

## Scheitelhoehe ueber dem Boden der Figur (lokal), aus dem Kopfknochen: Kopfgelenk + 0,34 (Ruhe: 1,46 + 0,34 = 1,80).
func head_top() -> float:
	return (skeleton.get_bone_global_pose(HEAD) * Vector3(0, 0.34, 0)).y
