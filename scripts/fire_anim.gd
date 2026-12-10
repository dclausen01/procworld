class_name FireAnim
extends Node3D

## T385: bewegte Flamme fuer Kamin und Lagerfeuer. 3-4 Lappen (Kegel) aendern Hoehe und Breite mit eigener Periode (0,8-1,6 s), das Licht flackert,
## die Flamme neigt sich mit dem Wind. Alles folgt allein aus Standort und Uhrzeit (Unix-Zeit): gleiche Stelle + gleiche Zeit = gleiche Form,
## im Koop sehen alle dasselbe, ohne dass etwas uebertragen wird. Erloschen (Kamin im Regen): keine Flamme, kein Licht.
const FADE_FRAC := 0.2          ## letzte 20 % der Brennzeit: die Flamme schrumpft
const FADE_FROM := 0.6          ## Groesse beim Beginn des Schrumpfens ...
const FADE_TO := 0.3            ## ... und kurz vor dem Erloeschen
const MAX_TILT_DEG := 10.5      ## Neigung bei Wind 1,0
const FLICK_A := 0.08           ## Flackern: zwei Schwingungen (Streuung zusammen 7 %)
const FLICK_B := 0.06
const FLICK_PA := 0.37          ## s
const FLICK_PB := 0.61
const SPECS := {
	&"campfire": {"base": Vector3(0, 0.43, 0), "lobes": [[Vector2(0, 0), 0.50, 0.15], [Vector2(0.11, 0.07), 0.36, 0.11], [Vector2(-0.12, -0.04), 0.31, 0.10]]},
	&"fireplace": {"base": Vector3(0, 0.40, 0.02), "lobes": [[Vector2(0, 0), 0.74, 0.19], [Vector2(0.24, 0.03), 0.52, 0.14], [Vector2(-0.23, -0.02), 0.58, 0.14], [Vector2(0.07, 0.10), 0.40, 0.11]]},
}

var builder: Builder
var piece: Dictionary
var light_base := 1.6
var time_override := -1.0       ## >= 0: feste Zeit (Pruefstaende)
var burning := true
var size := 1.0                 ## 1 = volle Flamme
var _lobes: Array = []          ## {node, h, w, period, phase}
var _tilt: Node3D
var _seed := 0.0

static func has_flame(id: StringName) -> bool:
	return SPECS.has(id)

func setup(b: Builder, pc: Dictionary, r: Dictionary) -> void:
	name = "Flame"
	builder = b
	piece = pc
	light_base = float(r["light"]["energy"])
	var spec: Dictionary = SPECS[StringName(pc["id"])]
	var at: Vector3 = pc["pos"]
	_seed = float(posmod(int(round(at.x * 10.0)) * 73856093 ^ int(round(at.z * 10.0)) * 19349663 ^ int(round(at.y * 10.0)) * 83492791, 100000)) / 100000.0
	_tilt = Node3D.new()
	_tilt.position = spec["base"]
	add_child(_tilt)
	var i := 0
	for l: Array in spec["lobes"]:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.0
		cm.bottom_radius = 1.0
		cm.height = 1.0
		cm.radial_segments = 6
		cm.rings = 1
		mi.mesh = cm
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(1.0, 0.50, 0.10) if i == 0 else (Color(1.0, 0.74, 0.22) if i % 2 == 1 else Color(1.0, 0.62, 0.14))
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tilt.add_child(mi)
		var k := fposmod(_seed * 7.31 + float(i) * 0.618034, 1.0)
		_lobes.append({"node": mi, "off": l[0], "h": l[1], "w": l[2], "period": 0.8 + 0.8 * k, "phase": fposmod(_seed * 13.7 + float(i) * 0.37, 1.0) * TAU})
		i += 1

func now() -> float:
	return time_override if time_override >= 0.0 else fmod(Time.get_unix_time_from_system(), 3600.0)

## Groesse aus der Restbrennzeit (nur Feuer mit Brennzeit).
func size_for() -> float:
	var r := Recipes.find(piece["id"])
	if not r.has("burns"):
		return 1.0
	var frac := float(piece.get("burn", r["burns"])) / float(r["burns"])
	if frac >= FADE_FRAC:
		return 1.0
	return lerpf(FADE_TO, FADE_FROM, clampf(frac / FADE_FRAC, 0.0, 1.0))

func flicker(t: float) -> float:
	return 1.0 + FLICK_A * sin(TAU * (t / FLICK_PA + _seed)) + FLICK_B * sin(TAU * (t / FLICK_PB + _seed * 3.0))

## Zustand zur Zeit t setzen.
func apply(t: float) -> void:
	var w: Weather = builder.weather
	burning = Cooking.is_burning(piece, builder, w)
	visible = burning
	var light := get_parent().get_node_or_null("Light") as OmniLight3D
	if light != null:
		light.light_energy = light_base * builder.night() * (flicker(t) if burning else 0.0)
	if not burning:
		return
	size = size_for()
	for l: Dictionary in _lobes:
		var a := TAU * t / float(l["period"]) + float(l["phase"])
		var h := float(l["h"]) * size * (0.78 + 0.22 * sin(a))
		var wd := float(l["w"]) * size * (1.0 + 0.18 * sin(a * 2.0 + 1.3))
		var mi: MeshInstance3D = l["node"]
		var off: Vector2 = l["off"]
		mi.scale = Vector3(wd, h, wd)
		mi.position = Vector3(off.x * size + 0.02 * sin(a * 1.7) * size, h * 0.5, off.y * size)
	var wind := w.wind if w != null else 0.0
	var dir := w.wind_dir if w != null else Vector2.RIGHT
	var deg := MAX_TILT_DEG * clampf(wind, 0.0, 1.0)
	var parent := get_parent() as Node3D
	var local := parent.global_transform.basis.inverse() * Vector3(dir.x, 0.0, dir.y) if parent.is_inside_tree() else Vector3(dir.x, 0.0, dir.y)
	local.y = 0.0
	var axis := Vector3.UP.cross(local.normalized())
	_tilt.basis = Basis(axis.normalized(), deg_to_rad(deg)) if axis.length() > 0.001 else Basis.IDENTITY

## Neigung der Flamme gegen die Senkrechte (Grad) und ihre Richtung in der Welt (x, z) - Pruefstaende.
func tilt_deg() -> float:
	return rad_to_deg(_tilt.global_transform.basis.y.normalized().angle_to(Vector3.UP))

func tilt_dir() -> Vector2:
	var up := _tilt.global_transform.basis.y.normalized()
	return Vector2(up.x, up.z)

func _process(_delta: float) -> void:
	apply(now())
