class_name TimeOfDay
extends Node

## Tag/Nacht: dreht die Sonne über die Uhrzeit und färbt Licht, Himmel, Nebel
## und Umgebungslicht nach Sonnenhöhe. Reine Funktion der Uhrzeit (`hour`),
## damit Tests und Renders jede Tageszeit direkt setzen können.

## Echtsekunden je 24-h-Spieltag (T41: 2 Stunden; vorher 240 s).
const DAY_SECONDS := 3600.0   # T147: Tag = 60 min Realzeit

## Spielstunden pro Echtsekunde (Normalmodus). 0 = Zeit steht.
@export var hours_per_second := 24.0 / DAY_SECONDS
@export var hour := 9.0 : set = set_hour
## Ganze Spieltage seit Spielbeginn (T46, Wetter und spaeter Jahreszeiten); im Spielstand gesichert.
var day := 0
## Bewoelkung 0..1 (T46, setzt Weather): daempft Sonne, ergraut Himmel und Nebel. 0 = unveraendertes Verhalten.
var overcast := 0.0 : set = set_overcast
## Verschiebung der Sonnenbahn (T47, Seasons.day_shift): >0 laengerer Tag, <0 kuerzerer. 0 = Bahn wie bisher.
var day_shift := 0.0 : set = set_day_shift

const SUN_TILT := 0.35  ## Bahnneigung Richtung Süden (z), damit die Sonne nie genau im Zenit steht

var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial

func setup(sun_node: DirectionalLight3D, environment: Environment, sky: ProceduralSkyMaterial, moon_node: DirectionalLight3D = null) -> void:
	sun = sun_node
	moon = moon_node
	env = environment
	sky_mat = sky
	_apply()

func set_hour(h: float) -> void:
	hour = fposmod(h, 24.0)
	_apply()

func _process(delta: float) -> void:
	if hours_per_second > 0.0:
		var h := hour + hours_per_second * delta
		if h >= 24.0:
			day += int(floor(h / 24.0))
		set_hour(h)

## Spielstunden seit Spielbeginn (Eingabe des Wettermodells).
func total_hours() -> float:
	return float(day) * 24.0 + hour

func set_day_shift(k: float) -> void:
	day_shift = clampf(k, -0.9, 0.9)
	_apply()

func set_overcast(c: float) -> void:
	overcast = clampf(c, 0.0, 1.0)
	_apply()

## Einheitsvektor zur Sonne. 06:00 Osten am Horizont, 12:00 höchster Stand, 18:00 Westen.
func sun_direction(h: float = hour) -> Vector3:
	var a := (h - 6.0) / 24.0 * TAU
	return Vector3(cos(a), sin(a) + day_shift, SUN_TILT).normalized()

## Sonnenhöhe als sin(Elevation): 1 = Zenit, 0 = Horizont, <0 = Nacht.
func elevation(h: float = hour) -> float:
	return sun_direction(h).y

## Tageslichtanteil 0 (Nacht) .. 1 (Tag).
func daylight(h: float = hour) -> float:
	return smoothstep(-0.08, 0.30, elevation(h))

func sun_color(h: float = hour) -> Color:
	var warm := smoothstep(0.0, 0.85, elevation(h))
	return Color(1.0, 0.50, 0.28).lerp(Color(1.0, 0.96, 0.88), warm)

func sun_energy(h: float = hour) -> float:
	return 1.3 * daylight(h) * (0.55 + 0.45 * smoothstep(0.0, 0.9, elevation(h)))

## Mond steht der Sonne gegenüber. Leuchtet nur, wenn er über dem Horizont und die Sonne weg ist.
func moon_direction(h: float = hour) -> Vector3:
	return -sun_direction(h)

func moon_energy(h: float = hour) -> float:
	var up := smoothstep(0.0, 0.35, moon_direction(h).y)
	return 0.45 * up * (1.0 - daylight(h))

## Ausrichtung eines Richtungslichts für einen Körper in Richtung `to_body`.
## Unter dem Horizont zeigt das Licht senkrecht nach unten. Ursache von T16: Blick
## genau nach unten (oder mittags fast senkrecht) ist colinear zu Vector3.UP, dann
## scheitert looking_at; in diesem Fall dient FORWARD als Hochvektor.
static func light_basis(to_body: Vector3) -> Basis:
	var look := -to_body if to_body.y > 0.0 else Vector3.DOWN
	var up := Vector3.UP if absf(look.normalized().y) < 0.999 else Vector3.FORWARD
	return Basis.looking_at(look, up)

func _apply() -> void:
	if sun == null:
		return
	var d := daylight()
	var dir := sun_direction()
	if moon != null:
		var mdir := moon_direction()
		moon.basis = light_basis(mdir)
		moon.light_color = Color(0.55, 0.68, 1.0)
		moon.light_energy = moon_energy()
		moon.shadow_enabled = mdir.y > 0.05 and moon_energy() > 0.01 and Graphics.shadows()
	# Unter dem Horizont leuchtet die Sonne nicht; Licht zeigt trotzdem sauber nach unten.
	sun.basis = light_basis(dir)
	sun.light_color = sun_color()
	sun.light_energy = sun_energy() * (1.0 - 0.65 * overcast)
	sun.shadow_enabled = dir.y > 0.02 and overcast < 0.9 and Graphics.shadows()
	# Dämmerung färbt Horizont und Nebel orange, Nacht ist dunkelblau.
	var dusk := (1.0 - smoothstep(0.1, 0.5, absf(dir.y))) * d
	var day_top := Color(0.25, 0.45, 0.75)
	var night_top := Color(0.03, 0.05, 0.14)
	var day_hor := Color(0.70, 0.78, 0.86)
	var night_hor := Color(0.07, 0.10, 0.20)
	var hor := night_hor.lerp(day_hor, d).lerp(Color(0.95, 0.55, 0.35), dusk * 0.7)
	# Bewoelkung: Himmel und Horizont ergrauen (Grau skaliert mit dem Tageslicht, nachts bleibt es dunkel)
	var grey_lum := lerpf(0.05, 0.55, d)
	var grey := Color(grey_lum * 0.95, grey_lum, grey_lum * 1.05)
	var top := night_top.lerp(day_top, d).lerp(grey * 0.8, overcast * 0.85)
	hor = hor.lerp(grey, overcast * 0.8)
	if sky_mat != null:
		sky_mat.sky_top_color = top
		sky_mat.sky_horizon_color = hor
		sky_mat.ground_horizon_color = hor.darkened(0.1)
	if env != null:
		env.ambient_light_energy = lerpf(0.30, 0.55, d) * (1.0 - 0.15 * overcast) * Graphics.ambient_k()   # T256: weicheres Licht
		env.fog_light_color = hor
