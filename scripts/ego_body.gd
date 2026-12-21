class_name EgoBody
extends Node3D

## T447: eigener Koerper in der Ego-Sicht. Haengt am Spieler (Ursprung = Fusspunkt, dreht mit dem Blick), zeichnet Rumpf, Beine und Fuesse - KEIN Kopf und keine Arme
## (die Haende samt Werkzeug kommen weiter von HandTool). Sichtbar, wenn man nach unten sieht; die Kamera aendert sich nicht. Nur Optik: keine Kollision, kein Einfluss
## auf Steuerung. Die Pose kommt aus dem Zustand des Spielers (wie bei den Mitspielern aus `st`).

## Der Koerper steht etwas hinter der Kamera (der Kopf sitzt vor dem Rumpf): beim Blick nach unten sieht man Brust, Beine und Fuesse statt der Schulterkappe.
const EGO_BACK := 0.22
## T451: Am Hang neigt sich die Figur nach der Bodennormale (hoechstens MAX_TILT), damit beide Fuesse auf dem Hang stehen statt im Berg;
## LIFT hebt die Sohle minimal ueber die Oberflaeche (kein Flimmern im Raster). Im Sitzen, Schwimmen, Boot, Gleiten und Sattel keine Neigung.
const MAX_TILT := deg_to_rad(25.0)
const LIFT := 0.01
const TILT_RATE := 14.0
const NORMAL_D := 0.3   ## Abstand (m) der Hoehenproben fuer die Normale (Fussabstand)
## T464: sichtbar nur beim Blick nach unten (Kamera mindestens so weit geneigt).
const SHOW_PITCH := deg_to_rad(-20.0)
const HIP := Vector3(0, 0.90, EGO_BACK)   ## Drehpunkt der Neigung in der Waagerechten
var tilt := 0.0         ## aktuelle Neigung (rad), fuer Pruefungen
var hand: HandTool      ## T464: wird mit ausgeblendet, solange Menue oder Spickzettel offen sind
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
	e.process_mode = Node.PROCESS_MODE_ALWAYS   # T464: das Pausenmenue haelt den Baum an - ausblenden muss trotzdem gehen
	p.add_child(e)
	return e

## T464: Ansicht ohne Figur - Pausenmenue oder Spickzettel (F1) offen.
static func menu_open() -> bool:
	return Modals.is_open(&"pause") or Modals.is_open(&"cheat_sheet")

static func shows(pitch: float) -> bool:
	return pitch <= SHOW_PITCH + 0.0001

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
	var hidden := menu_open()
	# T479: beim Schwimmen liegt die Figur waagerecht um die Kamera herum (nur noch riesige Dreiecke) - dann weg, wie die Haende (T471)
	visible = not hidden and not player.swimming and player.camera != null and shows(player.camera.rotation.x)
	if hand != null:
		hand.set_view_hidden(hidden)
	if get_tree() != null and get_tree().paused:
		return
	var spd := 0.0
	if player.on_ground and not player.swimming:
		spd = Vector2(player.velocity.x, player.velocity.z).length()
	var st := state_of(player)
	figure.update(delta, st, spd)
	_tilt_to_ground(delta, st == "walk" and player.on_ground and player.terrain != null)

## Kleidung wie bei den Mitspielern (Mantel am Rumpf sichtbar).
func set_wear(code: String) -> void:
	if code == wear_code:
		return
	wear_code = code
	figure.set_wear(code)

func set_color(col: Color) -> void:
	figure.set_color(col)

## T451: Bodennormale unter dem Spieler (Welt), aus der Hoehenkarte.
static func ground_normal(t: HeightField, x: float, z: float) -> Vector3:
	var gx := (t.height_at(x + NORMAL_D, z) - t.height_at(x - NORMAL_D, z)) / (2.0 * NORMAL_D)
	var gz := (t.height_at(x, z + NORMAL_D) - t.height_at(x, z - NORMAL_D)) / (2.0 * NORMAL_D)
	return Vector3(-gx, 1.0, -gz).normalized()

## Zielneigung: Drehung von "oben" zur Normale (im Spielerrahmen), auf MAX_TILT begrenzt.
static func tilt_basis(n_local: Vector3) -> Basis:
	var q := Quaternion(Vector3.UP, n_local.normalized())
	var ang := q.get_angle()
	if ang > MAX_TILT:
		q = Quaternion.IDENTITY.slerp(q, MAX_TILT / ang)
	return Basis(q)

func _tilt_to_ground(delta: float, on: bool) -> void:
	var target := Basis.IDENTITY
	if on:
		var n := ground_normal(player.terrain, player.position.x, player.position.z)
		target = tilt_basis(player.global_transform.basis.inverse() * n)
	basis = basis.slerp(target, clampf(TILT_RATE * delta, 0.0, 1.0)) if delta > 0.0 else target
	tilt = Quaternion(basis).get_angle()
	position = Vector3(0, LIFT if on else 0.0, 0)
	if on:
		# T464: um die Huefte statt um die Sohlen neigen - sonst schwingt der Rumpf am Hang bis 0,4 m nach vorn in den Blick. Die Sohlen wandern dafuer
		# hangaufwaerts/-abwaerts; die Hoehe folgt dem Gelaende an der verschobenen Stelle.
		var shift := HIP - basis * HIP
		shift.y = 0.0
		var at := player.global_transform * shift
		position += shift + Vector3(0, player.terrain.height_at(at.x, at.z) - player.terrain.height_at(player.position.x, player.position.z), 0)
	_upright_torso()

## T464: der Rumpf bleibt aufrecht, die Neigung wirkt nur auf Huefte und Beine.
func _upright_torso() -> void:
	var sk := figure.skeleton
	sk.set_bone_pose_rotation(BodyFigure.SPINE, basis.get_rotation_quaternion().inverse() * sk.get_bone_pose_rotation(BodyFigure.SPINE))
