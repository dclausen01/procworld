class_name WeatherVane
extends Node3D
## T482: Pfeil der Wetterfahne (Modul `weathervane`). Die Spitze (-Z) zeigt, wohin der Wind weht - dieselbe Richtung, in die er den Drachen treibt
## (weather.wind_dir). Unter CALM steht er still. Nur Optik: nichts wird gespeichert oder synchronisiert, Wind ist fuer alle gleich.

const NODE := "Vane"
const CALM := 0.2
const TURN := 2.0        ## rad/s
const HUB_Y := 0.95

var weather: Node
var _fresh := true

static func yaw_of(dir: Vector2) -> float:
	return atan2(-dir.x, -dir.y)

static func make(alpha: float) -> WeatherVane:
	var v := WeatherVane.new()
	v.name = NODE
	v.position.y = HUB_Y
	var iron := Color(0.18, 0.18, 0.20)
	var red := Color(0.85, 0.18, 0.10)
	var gold := Color(0.98, 0.80, 0.22)
	v._box(Vector3(0, 0, 0), Vector3(0.08, 0.08, 1.10), iron, alpha)              # Schaft
	v._box(Vector3(0, 0, 0.42), Vector3(0.05, 0.46, 0.44), red, alpha)            # Fahne am Heck
	v._box(Vector3(0, 0, -0.52), Vector3(0.06, 0.30, 0.14), gold, alpha)          # Spitze, gestuft
	v._box(Vector3(0, 0, -0.64), Vector3(0.06, 0.14, 0.12), gold, alpha)
	return v

func _box(c: Vector3, s: Vector3, col: Color, alpha: float) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.position = c
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col, alpha)
	m.roughness = 0.8
	m.set_meta("keep", true)
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	add_child(mi)

func _process(delta: float) -> void:
	if weather == null or float(weather.get("wind")) < CALM:
		return
	var parent := get_parent() as Node3D
	var want := yaw_of(weather.get("wind_dir")) - (parent.rotation.y if parent != null else 0.0)
	rotation.y = want if _fresh else rotate_toward(rotation.y, want, TURN * delta)
	_fresh = false
