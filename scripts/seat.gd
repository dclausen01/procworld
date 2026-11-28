class_name Seat
extends Node

## T203: Auf dem Stuhl sitzen. E am Stuhl (bis REACH m, Blick auf den Stuhl) setzt den Spieler: Augenhoehe PlayerController.SIT_EYE (1,15 m statt 1,70),
## Blick nach vorn (weg von der Lehne), Position fest, Drehen hoechstens +-60 Grad um die Sitzrichtung. Aufstehen mit E (dieses Angebot gewinnt, andere
## schweigen), Leertaste oder W (PlayerController.step) - dann steht er neben dem Stuhl an der ersten freien Stelle (vorn, seitlich, hinten; nicht im Tisch,
## nicht in der Wand). Bauen, Ernten, Schlagen und Springen sind im Sitzen gesperrt; Essen und Trinken (Tab - Gepaeck) gehen. Wird der Stuhl abgerissen oder
## verschoben, steht der Spieler auf. Im Koop meldet die Welt den Zustand "sit" (die anderen sehen die sitzende Figur).

signal notice(text: String)

const CHAIRS: Array[StringName] = [&"chair"]   ## spaeter auch Baenke
const REACH := 2.5
const STAND_D := 0.6          ## Aufstehpunkt so weit vom Stuhl
var player: PlayerController
var builder: Builder
var mediated := false
var seat_pos := Vector3.ZERO  ## Fusspunkt beim Sitzen (Stuhlposition)

## Blickrichtung (yaw) beim Sitzen auf dem Stuhl `pc`: weg von der Lehne (Lehne lokal -z, man schaut nach +z).
static func facing_yaw(pc: Dictionary) -> float:
	return int(pc["rot"]) * PI * 0.5 + PI

func chair_near(p: Vector3) -> int:
	if builder == null:
		return -1
	var best := -1
	var bd := REACH
	for pc in builder.pieces:
		if not CHAIRS.has(pc["id"]):
			continue
		var d := Vector2(pc["pos"].x - p.x, pc["pos"].z - p.z).length()
		if d <= bd and absf(pc["pos"].y - p.y) <= 1.0:
			bd = d
			best = int(pc["uid"])
	return best

func offers() -> Array:
	if player == null or builder == null:
		return []
	if player.sitting_on >= 0:
		return [{"text": "Aufstehen", "key": &"e", "force": true, "target": "seat", "act": func(): stand_up()}]
	if player.riding >= 0 or player.riding_pony >= 0 or player.gliding or player.swimming or builder.active:
		return []
	var uid := chair_near(player.global_position)
	if uid < 0:
		return []
	var pc := builder.piece_by_uid(uid)
	return [{"text": "Hinsetzen", "key": &"e", "pos": (pc["pos"] as Vector3) + Vector3(0, 0.5, 0), "reach": REACH + 0.3, "target": "seat%d" % uid, "act": func(): sit(uid)}]

func sit(uid: int) -> bool:
	var pc := builder.piece_by_uid(uid)
	if pc.is_empty() or not CHAIRS.has(pc["id"]):
		return false
	seat_pos = pc["pos"]
	player.sit_down(uid, seat_pos, facing_yaw(pc))
	notice.emit("Du sitzt (E, Leertaste oder W: aufstehen)")
	return true

## Aufstehen: erste freie Stelle STAND_D neben dem Stuhl (vorn, links, rechts, hinten). Gibt die Stelle.
func stand_up() -> Vector3:
	if player.sitting_on < 0:
		return player.position
	var pc := builder.piece_by_uid(player.sitting_on)
	var rot := int(pc.get("rot", 0)) if not pc.is_empty() else 0
	var basis := Basis(Vector3.UP, rot * PI * 0.5)
	var at := seat_pos
	for d: Vector3 in [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, -1)]:
		var q: Vector3 = seat_pos + basis * d * STAND_D
		var pushed: Vector2 = builder.push_out(Vector2(q.x, q.z), seat_pos.y, PlayerController.BODY_RADIUS * 0.6, PlayerController.EYE_HEIGHT - 0.2, PlayerController.STEP_UP)
		if pushed.distance_to(Vector2(q.x, q.z)) < 0.01:
			at = q
			break
	player.stand_at(Vector3(at.x, player._ground(at.x, at.z), at.z))
	return player.position

func _process(_delta: float) -> void:
	if player == null or player.sitting_on < 0:
		return
	var pc := builder.piece_by_uid(player.sitting_on) if builder != null else {}
	if pc.is_empty() or (pc["pos"] as Vector3).distance_to(seat_pos) > 0.01:
		stand_up()   # Stuhl abgerissen oder verschoben
		notice.emit("Der Stuhl ist weg - du stehst")
	elif player.stand_wish:
		stand_up()
