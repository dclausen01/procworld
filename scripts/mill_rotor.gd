class_name MillRotor
extends Node3D
## T429: Fluegelrad der Windmuehle und Schaufelrad der Wassermuehle. Nur Optik und nur beim eigenen Spieler (T422):
## der Winkel wird weder gespeichert noch synchronisiert. Farm.spin() gibt die Solldrehzahl vor, drive() dreht den Knoten.

const NODE := "Rotor"
const WIND_GAIN := 0.5      ## Umdrehungen/s je Einheit Windstaerke (0,1 -> 0,05; 0,5 -> 0,25; 0,9 -> 0,45)
const WIND_MAX := 0.45      ## gekappt
const WATER_SPEED := 0.2
const UP_S := 1.5           ## so lange dauert das Anfahren auf eine neue, hoehere Drehzahl
const DOWN_S := 3.0         ## und das Auslaufen
const WIND_HUB := Vector3(0, 3.0, 1.0)     ## vor Turm und Dachkappe
const WATER_HUB := Vector3(1.35, 0.9, 0)   ## Unterkante 0,2 m unter dem Fuss des Hauses

var axis := Vector3.BACK
var speed := -1.0   ## Umdrehungen/s; -1 = noch nie angetrieben (neuer Knoten: sofort mit der Solldrehzahl, ohne Anlauf)
var angle := 0.0
var _goal := 0.0
var _rate := 0.0

## Drehzahl der Windmuehle. Hinweis: gemahlen wird erst ab Farm.WIND_MIN, das Rad dreht schon bei jedem Wind (Zahlen aus T429).
static func wind_speed(wind: float) -> float:
	return clampf(wind * WIND_GAIN, 0.0, WIND_MAX)

func drive(target: float, delta: float) -> void:
	if speed < 0.0:
		speed = target
		_goal = target
	if absf(target - _goal) > 0.01:
		_goal = target
		_rate = absf(_goal - speed) / (UP_S if _goal > speed else DOWN_S)
	speed = move_toward(speed, target, maxf(_rate, 0.02) * delta)
	if speed > 0.0:
		angle = fmod(angle + TAU * speed * delta, TAU)
		basis = Basis(axis, angle)

## Rad zum Rezept `id` (null: das Rezept hat keins). `alpha` < 1 = Bauvorschau.
static func make(id: StringName, alpha: float) -> MillRotor:
	if id == &"windmill":
		var r := _new(WIND_HUB, Vector3.BACK)
		var wood := []
		var sail := []
		wood.append([Transform3D(Basis.IDENTITY, Vector3(0, 0, -0.1)), Vector3(0.3, 0.3, 0.55)])   # Nabe, reicht in den Turm
		for k in 4:
			var turn := Basis(Vector3.BACK, k * PI * 0.5)
			wood.append([Transform3D(turn, turn * Vector3(0, 0.9, 0)), Vector3(0.1, 1.8, 0.06)])     # Rute bis 1,8 m: Durchmesser 3,6 m
			sail.append([Transform3D(turn, turn * Vector3(0.25, 1.11, 0)), Vector3(0.4, 1.3, 0.03)])  # Segel daneben
		r._add(wood, Color(0.45, 0.30, 0.17), &"wood", alpha)
		r._add(sail, Color(0.90, 0.86, 0.74), &"", alpha)
		return r
	if id == &"watermill":
		var r := _new(WATER_HUB, Vector3.RIGHT)
		var parts := [[Transform3D(Basis.IDENTITY, Vector3(-0.1, 0, 0)), Vector3(0.5, 0.22, 0.22)]]   # Welle zum Haus
		for k in 8:
			var turn := Basis(Vector3.RIGHT, k * PI * 0.25)
			parts.append([Transform3D(turn, turn * Vector3(0, 0.95, 0)), Vector3(0.36, 0.3, 0.06)])      # Schaufel bis 1,1 m
			for side: float in [-0.13, 0.13]:
				parts.append([Transform3D(turn, turn * Vector3(side, 0.8, 0)), Vector3(0.07, 0.08, 0.64)])   # Kranz
			if k < 4:
				parts.append([Transform3D(turn, Vector3.ZERO), Vector3(0.08, 1.6, 0.08)])                     # Speiche
		r._add(parts, Color(0.36, 0.26, 0.16), &"wood", alpha)
		return r
	return null

static func _new(at: Vector3, ax: Vector3) -> MillRotor:
	var r := MillRotor.new()
	r.name = NODE
	r.position = at
	r.axis = ax
	return r

## Alle Quader eines Materials in ein Mesh (ein Zeichenaufruf).
func _add(parts: Array, color: Color, kind: StringName, alpha: float) -> void:
	var st := SurfaceTool.new()
	for p: Array in parts:
		var bm := BoxMesh.new()
		bm.size = p[1]
		st.append_from(bm, 0, p[0])
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color.r, color.g, color.b, alpha)
	mat.roughness = 0.9
	mat.set_meta("keep", true)
	if alpha < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	elif kind != &"":
		PieceMaterial.apply(mat, kind)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = mat
	add_child(mi)
