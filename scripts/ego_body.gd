class_name EgoBody
extends Node3D

## T447: eigener Koerper in der Ego-Sicht. Haengt am Spieler (Ursprung = Fusspunkt, dreht mit dem Blick), zeichnet Rumpf, Beine und Fuesse - KEIN Kopf und keine Arme
## (die Haende samt Werkzeug kommen weiter von HandTool). Sichtbar, wenn man nach unten sieht; die Kamera aendert sich nicht. Nur Optik: keine Kollision, kein Einfluss
## auf Steuerung. Die Pose kommt aus dem Zustand des Spielers (wie bei den Mitspielern aus `st`).

## Der Koerper steht etwas hinter der Kamera (der Kopf sitzt vor dem Rumpf): beim Blick nach unten sieht man Brust, Beine und Fuesse statt der Schulterkappe.
const EGO_BACK := 0.22
var player: PlayerController
var figure: BodyFigure
var wear_code := ""

static func attach(p: PlayerController, col := Color(0.80, 0.30, 0.25)) -> EgoBody:
	var e := EgoBody.new()
	e.name = "EgoBody"
	e.player = p
	e.figure = BodyFigure.create(col, true)
	e.figure.position = Vector3(0, 0, EGO_BACK)
	e.add_child(e.figure)
	e.figure.mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.add_child(e)
	return e

## Zustand des Spielers im Wortschatz der pos-Nachricht (world.gd): sit, ride, glide, boat, swim, climb, walk.
static func state_of(p: PlayerController) -> String:
	if p.sitting_on >= 0:
		return "sit"
	if p.riding_pony >= 0:
		return "stand"
	if p.gliding:
		return "glide"
	if p.riding >= 0:
		return "boat"
	if p.swimming:
		return "swim"
	return "walk"

func _process(delta: float) -> void:
	if player == null or figure == null:
		return
	var spd := 0.0
	if player.on_ground and not player.swimming:
		spd = Vector2(player.velocity.x, player.velocity.z).length()
	figure.update(delta, state_of(player), spd)

## Kleidung wie bei den Mitspielern (Mantel am Rumpf sichtbar).
func set_wear(code: String) -> void:
	if code == wear_code:
		return
	wear_code = code
	figure.set_wear(code)

func set_color(col: Color) -> void:
	figure.set_color(col)
