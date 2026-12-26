class_name Sleds
extends Node

## T456: Schlitten. Baubar (Holz + Eisenbarren, Werkbank), als Gepaeckstueck getragen und ausgelegt wie Boot/Drache (Tab - Gepaeck - Auslegen, Shift+E nimmt auf).
## Liegende Schlitten sind Eintraege in Boats.boats mit Marke `sleds[uid]` (wie das Floss T320): Spielstand, Segmentwechsel und Hub-Ablage laufen unveraendert mit.
## Fahren: nur auf Schnee (Schneedecke >= SNOW_MIN) und nicht im Wasser. Schwerkraft entlang des Hangs, Reibung (Eis weniger), Kufen halten die Spur
## (Querkraft klingt ab), A/D lenkt, S bremst, W schiebt an (langsam, kostet Ausdauer). Steiler als MAX_SLOPE_DEG rutscht nichts: Hinweis, der Schlitten steht.
## Baum, Klippe und Wasser bremsen auf null mit Ansage. Ego-Kamera bleibt (T447): man sitzt tief, A/D dreht Schlitten und Blick mit.
const ITEM := &"schlitten"
const REACH := 3.0
const PLACE_AHEAD := 1.8
const SNOW_MIN := 0.5
const G := 9.81
const MU_SNOW := 0.07           ## Reibungszahl auf Schnee: aus 3 m/s (Anschieben) rollt er in der Ebene 6,4 m aus
const MU_ICE := 0.02
const BRAKE := 12.0             ## m/s^2 bei S
const PUSH_ACC := 2.5
const PUSH_MAX := 3.0           ## Anschieben hoechstens bis dahin
const PUSH_COST := 10.0         ## Ausdauer je s
const TURN := 0.9               ## rad/s bei voller Lenkung ab 3 m/s (langsamer darunter)
const GRIP := 4.0               ## Abklingen der Querbewegung (1/s)
const MAX_SPEED := 22.0
const MAX_SLOPE_DEG := 30.0
const SIT_EYE := 0.9
const SLOPE_NOTE := "Zu steil zum Rutschen"
const NO_SNOW_NOTE := "Hier kein Schnee"
const HIT_NOTE := "Aufgeprallt - der Schlitten steht"
const NOTE_GAP := 4.0

signal notice(text: String)

var boats: Boats
var player: PlayerController
var terrain: HeightField
var weather: Weather
var inventory: Inventory
var mediated := false
var aim_blocked := false
var _note_t := 0.0

func _process(delta: float) -> void:
	_note_t = maxf(_note_t - delta, 0.0)

func _note(text: String) -> void:
	if _note_t <= 0.0:
		_note_t = NOTE_GAP
		notice.emit(text)

# ---------------------------------------------------------------- Boden

func snow_ok() -> bool:
	return weather != null and weather.snow_cover >= SNOW_MIN

func wet(x: float, z: float) -> bool:
	return terrain.ice_at(x, z) == -INF and terrain.water_surface_at(x, z) > terrain.height_at(x, z) + 0.3

func on_ice(x: float, z: float) -> bool:
	return terrain.ice_at(x, z) != -INF

## Hangneigung (Gefaelle als Vektor der Hoehenaenderung je m, Welt x/z) und Winkel in Grad.
func gradient(x: float, z: float) -> Vector2:
	var e := 0.5
	return Vector2((terrain.height_at(x + e, z) - terrain.height_at(x - e, z)) / (2.0 * e), (terrain.height_at(x, z + e) - terrain.height_at(x, z - e)) / (2.0 * e))

func slope_deg(x: float, z: float) -> float:
	return rad_to_deg(atan(gradient(x, z).length()))

# ---------------------------------------------------------------- Liegende Schlitten

func add(uid: int, pos: Vector3, yaw: float) -> void:
	boats.sleds[uid] = true
	boats.add(uid, pos, yaw)
	var b := boats.by_uid(uid)
	b["vel"] = Vector2.ZERO

func all() -> Array:
	var out := []
	for b in boats.boats:
		if boats.sleds.has(int(b["uid"])):
			out.append(b)
	return out

func nearest(p: Vector3) -> int:
	var best := -1
	var best_d := REACH * REACH
	for b in all():
		var d := Vector2(b["pos"].x - p.x, b["pos"].z - p.z).length_squared()
		if d <= best_d:
			best_d = d
			best = int(b["uid"])
	return best

## Tab - Gepaeck - Auslegen: Schlitten vor dem Spieler auf den Boden (nicht ins Wasser).
func place_carried() -> bool:
	if player == null or inventory == null or inventory.count(ITEM) <= 0 or player.sledding >= 0 or player.gliding or player.riding >= 0:
		return false
	var fwd := Vector2(-sin(player.yaw), -cos(player.yaw))
	var x := player.global_position.x + fwd.x * PLACE_AHEAD
	var z := player.global_position.z + fwd.y * PLACE_AHEAD
	if terrain.above_water_at(x, z) < 0.05 or wet(x, z):
		notice.emit("Hier nicht auslegbar")
		return false
	inventory.items[ITEM] = inventory.count(ITEM) - 1   # T510: genau einen
	var uid := _fresh_uid()
	add(uid, Vector3(x, terrain.height_at(x, z) + 0.04, z), player.yaw)
	notice.emit("Schlitten ausgelegt - E aufsitzen, Shift+E aufnehmen")
	return true

func _fresh_uid() -> int:
	var u := 90000
	for b in boats.boats:
		u = maxi(u, int(b["uid"]) + 1)
	return u

func pick_up(uid: int) -> void:
	if inventory.count(ITEM) > 0:
		notice.emit("Du hast schon einen Schlitten")
		return
	boats.remove(uid)
	boats.sleds.erase(uid)
	inventory.items[ITEM] = 1
	notice.emit("Schlitten aufgenommen (Tab: Gepaeck - Auslegen)")

# ---------------------------------------------------------------- Aufsteigen / Fahren

func board(uid: int) -> void:
	var b := boats.by_uid(uid)
	if b.is_empty() or player.sledding >= 0:
		return
	if wet(b["pos"].x, b["pos"].z):
		notice.emit("Kein Schnee auf dem Wasser")
		return
	if not snow_ok():
		notice.emit(NO_SNOW_NOTE)
		return
	player.sledding = uid
	player.yaw = float(b["yaw"])
	b["vel"] = Vector2.ZERO
	player.position = Vector3(b["pos"].x, b["pos"].y, b["pos"].z)
	player.velocity = Vector3.ZERO
	notice.emit("Schlitten: A/D lenkt, S bremst, W schiebt, E steigt ab")

func dismount() -> void:
	var b := boats.by_uid(player.sledding)
	player.sledding = -1
	if not b.is_empty():
		b["vel"] = Vector2.ZERO
		var side := Vector2(cos(player.yaw), -sin(player.yaw))
		var x: float = b["pos"].x + side.x * 1.1
		var z: float = b["pos"].z + side.y * 1.1
		if wet(x, z) or terrain.above_water_at(x, z) < 0.05:
			x = b["pos"].x
			z = b["pos"].z
		player.place_at(x, z)
	player.eye_height = PlayerController.EYE_HEIGHT
	notice.emit("Abgestiegen - der Schlitten bleibt stehen")

func speed_of(uid: int) -> float:
	var b := boats.by_uid(uid)
	return (b["vel"] as Vector2).length() if not b.is_empty() and b.has("vel") else 0.0

## Ein Fahrschritt. move.x: D = +1 (rechts), move.y: W = +1, S = -1. Schreibt Lage und Tempo in den Boats-Eintrag. Gibt die Kursaenderung (rad) zurueck.
func ride(uid: int, move: Vector2, dt: float, push_ok: bool = true) -> Dictionary:
	var b := boats.by_uid(uid)
	var out := {"dyaw": 0.0, "push": false, "hit": false}
	if b.is_empty():
		return out
	var pos: Vector3 = b["pos"]
	var v: Vector2 = b.get("vel", Vector2.ZERO)
	var yaw: float = b["yaw"]
	var speed := v.length()
	var dy := -move.x * TURN * clampf(speed / 3.0, 0.25, 1.0) * dt   # D lenkt rechts = yaw kleiner
	yaw += dy
	out["dyaw"] = dy
	var h := Vector2(-sin(yaw), -cos(yaw))
	var grad := gradient(pos.x, pos.z)
	var ang := rad_to_deg(atan(grad.length()))
	if ang > MAX_SLOPE_DEG:
		v = Vector2.ZERO
		_note(SLOPE_NOTE)
	else:
		v += -grad * G / (1.0 + grad.length_squared()) * dt                       # Hangabtrieb
		var mu := MU_ICE if on_ice(pos.x, pos.z) else MU_SNOW
		v = v.move_toward(Vector2.ZERO, mu * G * cos(deg_to_rad(ang)) * dt)       # Reibung
		if move.y < -0.1:
			v = v.move_toward(Vector2.ZERO, BRAKE * dt)                           # S
		elif move.y > 0.1 and push_ok and v.dot(h) < PUSH_MAX:
			v += h * PUSH_ACC * dt                                                # W: anschieben
			out["push"] = true
		var along := v.dot(h)
		var lat := v - h * along
		lat *= exp(-GRIP * dt)                                                    # Kufen halten die Spur
		v = h * along + lat
		if v.length() > MAX_SPEED:
			v = v.normalized() * MAX_SPEED
	var np := Vector2(pos.x, pos.z) + v * dt
	if v.length() > 0.001:
		var ny := terrain.height_at(np.x, np.y)
		var wet_next := wet(np.x, np.y)
		var snow_next := snow_ok()
		var rise := ny - terrain.height_at(pos.x, pos.z)
		if wet_next or not snow_next or rise > 1.0 * v.length() * dt + 0.05:
			v = Vector2.ZERO
			np = Vector2(pos.x, pos.z)
			out["hit"] = true
			_note(NO_SNOW_NOTE if not snow_next else ("Kein Schnee auf dem Wasser" if wet_next else HIT_NOTE))
	b["vel"] = v
	b["yaw"] = yaw
	b["pos"] = Vector3(np.x, terrain.height_at(np.x, np.y) + 0.04, np.y)
	boats._sync(b)
	return out

func hit_obstacle(uid: int) -> void:
	var b := boats.by_uid(uid)
	if not b.is_empty():
		b["vel"] = Vector2.ZERO
	_note(HIT_NOTE)

# ---------------------------------------------------------------- Eingabe, Angebote

func _unhandled_input(event: InputEvent) -> void:
	if mediated or player == null or player.ui_blocked:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E and player.sledding >= 0:
		dismount()
		get_viewport().set_input_as_handled()

func offers() -> Array:
	if player == null:
		return []
	if player.sledding >= 0:
		return [{"text": "Absteigen", "key": &"e", "force": true, "act": dismount}, {"text": "Absteigen", "key": &"shift_e", "force": true, "act": dismount}]
	if player.gliding or player.riding >= 0 or player.riding_pony >= 0:
		return []
	var out := []
	for b in all():
		var pos: Vector3 = b["pos"]
		out.append({"text": "Schlitten fahren", "key": &"e", "pos": pos, "reach": REACH, "target": "sled%d" % b["uid"], "act": board.bind(int(b["uid"]))})
		out.append({"text": "Schlitten aufnehmen", "key": &"shift_e", "pos": pos, "reach": REACH, "target": "sled%d" % b["uid"], "act": pick_up.bind(int(b["uid"]))})
	return out

# ---------------------------------------------------------------- Aussehen

const WOOD := Color(0.50, 0.34, 0.18)
const IRON := Color(0.52, 0.54, 0.58)

## Schlitten: Sitzbrett, zwei Kufen aus Eisen mit aufgebogener Spitze, zwei Querstreben. Nase = -Z. Auch fuer Mitspieler und den Bau-Geist.
static func model() -> Node3D:
	var n := Node3D.new()
	n.name = "SledModel"
	_box(n, Vector3(0.0, 0.26, 0.0), Vector3(0.62, 0.07, 1.3), WOOD)
	for s in [-1.0, 1.0]:
		_box(n, Vector3(0.28 * s, 0.07, 0.0), Vector3(0.06, 0.10, 1.5), IRON)
		_box(n, Vector3(0.28 * s, 0.14, -0.80), Vector3(0.06, 0.12, 0.22), IRON).rotation.x = deg_to_rad(-35.0)
		_box(n, Vector3(0.28 * s, 0.17, 0.0), Vector3(0.05, 0.20, 0.08), WOOD)
	_box(n, Vector3(0.0, 0.45, 0.62), Vector3(0.62, 0.30, 0.06), WOOD)   # Lehne
	return n

static func _box(parent: Node3D, c: Vector3, s: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	mi.material_override = m
	mi.position = c
	parent.add_child(mi)
	return mi
