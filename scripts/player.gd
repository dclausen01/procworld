class_name PlayerController
extends CharacterBody3D

## Lauf-Controller. Der Boden ist die Höhenkarte (HeightField.height_at),
## nicht ein Mesh-Collider. Die Physik steckt in step(), damit Tests sie ohne
## Eingabegeräte treiben können; _physics_process liest nur Tastatur/Maus.
## Der Node-Ursprung ist der Fußpunkt, die Kamera sitzt EYE_HEIGHT darüber.

const EYE_HEIGHT := 1.7
const SHIELD_SPEED := 2.0   ## T149: Gehtempo mit erhobenem Schild (Rennen nicht moeglich)
const WALK_SPEED := 5.0
const SPRINT_SPEED := 9.0
const WADE_FACTOR := 0.45
const JUMP_SPEED := 7.0
const GRAVITY := 20.0
const MOUSE_SENS := 0.0025
## Maximal begehbare Steigung (Höhe pro Meter), 1.0 = 45°. Steilere Flanken sperren.
const MAX_SLOPE := 1.0
## T78: Kletterausruestung (Steigeisen + Seil): Flanken bis 65 Grad, dort nur mit CLIMB_FACTOR des Tempos. Steiler bleibt gesperrt.
const CLIMB_MAX_SLOPE := 2.1445069   # tan(65 Grad)
const CLIMB_FACTOR := 0.35
## Ab dieser Wassertiefe schwimmt man, darunter watet man am Grund.
const SWIM_DEPTH := 1.1
const SWIM_SPEED := 2.0
const SWIM_SPRINT_SPEED := 2.6
const SWIM_RISE := 3.0
## Schrittrhythmus: Vorwärtsgeschwindigkeit schwankt als 1 + A*sin(Phase); der
## Mittelwert bleibt die Grundgeschwindigkeit, A < 1 hält die Bewegung vorwärts.
const STEP_HZ := 1.9
const STEP_SPRINT_HZ := 2.6
const STEP_AMP := 0.30
## Schwimmzug: langsamer Zyklus, deutlich grösserer Ausschlag.
const STROKE_HZ := 0.65
const STROKE_AMP := 0.80
## Standard für die Augenhöhe über der Wasseroberfläche beim Schwimmen (m).
## Einstellbar über WorldConfig.swim_eye_above_water; nie <= 0, sonst sieht die
## Kamera die flache Wasserebene von unten.
const SWIM_EYE_ABOVE_WATER := 0.08
const EYE_BLEND := 6.0
## Körperradius gegen Baumstämme.
const BODY_RADIUS := 0.3
## Höhe, bis zu der man auf selbstgebaute Böden steigt (ohne Sprung).
const STEP_UP := 0.6
const STAIR_DESCENT := 1.5    ## T184: hoechste Sinkgeschwindigkeit ueber einer Treppe (m/s)
const STAIR_STEP_MAX := 0.4   ## T184: ... und hoechstens so viel je Bild
const STAIR_GAP := 0.45       ## T184: Luft zwischen Treppe und Lochrand (0,4 m, ceiling_hole) zaehlt mit - sonst faellt man neben der Treppe durch
const STAIR_WALK := 1.6       ## T184: waagerecht hoechstens so schnell, solange man ueber der Treppe noch absinkt (Neigung 3 m auf 3,6 m)
var _stair_lag := 0.0         ## T184: so weit schwebt man gerade ueber der Treppe (Absinken laeuft)

var terrain: HeightField
var camera: Camera3D
var yaw := 0.0
var pitch := 0.0
var on_ground := false
var in_water := false
var swimming := false
var vegetation: Vegetation
## Selbstgebautes: Böden sind Standfläche, Wände Hindernisse (optional).
var builder: Builder
var ruins: Ruins
## UI offen (Panel): keine Bewegungseingabe, Schwerkraft laeuft weiter.
var ui_blocked := false
var eye_height := EYE_HEIGHT
var swim_eye_above_water := SWIM_EYE_ABOVE_WATER
var _gait_phase := 0.0
## T74: Ruderboot. `riding` = uid des Boots, in dem der Spieler sitzt (-1 = keins); Bewegung ersetzt dann step().
var boats: Boats
var riding := -1
## T203: Sitzen (Seat). uid des Stuhls oder -1; im Sitzen steht die Position, Augenhoehe SIT_EYE, Drehen hoechstens SIT_TURN um sit_yaw.
## W oder Leertaste setzen stand_wish (Seat laesst aufstehen).
const SIT_EYE := 1.15
const SIT_TURN := PI / 3.0
var sitting_on := -1
var sit_yaw := 0.0
var stand_wish := false

func sit_down(uid: int, at: Vector3, facing: float) -> void:
	sitting_on = uid
	stand_wish = false
	position = at
	velocity = Vector3.ZERO
	sit_yaw = facing
	yaw = facing
	rotation.y = yaw
	eye_height = SIT_EYE
	if camera != null:
		camera.position.y = SIT_EYE

func stand_at(at: Vector3) -> void:
	sitting_on = -1
	stand_wish = false
	position = at
	velocity = Vector3.ZERO
	on_ground = true

## Drehgrenze im Sitzen: yaw hoechstens SIT_TURN um sit_yaw.
func clamp_sit_yaw() -> void:
	if sitting_on >= 0:
		yaw = sit_yaw + clampf(wrapf(yaw - sit_yaw, -PI, PI), -SIT_TURN, SIT_TURN)
		rotation.y = yaw
## T78: Kletterausruestung im Besitz (von der Welt gesetzt) und: kletterte der letzte Schritt?
var can_climb := false
var climbing := false

## Einsteigen: Boot in Reichweite und im Wasser. true bei Erfolg.
func board_boat(uid: int) -> bool:
	if boats == null or riding >= 0 or boats.nearest(position) != uid or not boats.afloat(uid):
		return false
	riding = uid
	var b := boats.by_uid(uid)
	position = Vector3(b["pos"].x, b["pos"].y, b["pos"].z)
	velocity = Vector3.ZERO
	return true

## Aussteigen an Land oder ins seichte Wasser (nie in die Tiefe). false, wenn kein Ufer in Reichweite liegt.
func leave_boat() -> bool:
	if riding < 0 or boats == null:
		return false
	var b := boats.by_uid(riding)
	var sp := boats.exit_spot(b["pos"])
	if sp.is_empty():
		return false
	riding = -1
	place_at(sp["x"], sp["z"])
	return true

func _step_boat(delta: float, move: Vector2) -> void:
	var b := boats.by_uid(riding)
	if b.is_empty():
		riding = -1
		return
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, -move.y)
	boats.row(riding, Vector2(wish.x, wish.z), delta)
	b = boats.by_uid(riding)
	position = Vector3(b["pos"].x, b["pos"].y + boats.sway_offset(riding), b["pos"].z)   # T90: Wiegen
	velocity = Vector3.ZERO
	on_ground = false
	swimming = false
	in_water = false
	eye_height = lerpf(eye_height, EYE_HEIGHT - 0.4, minf(1.0, EYE_BLEND * delta))
	if camera != null:
		camera.position.y = eye_height
	rotation.y = yaw

func setup(field: HeightField, veg: Vegetation = null) -> void:
	terrain = field
	vegetation = veg
	camera = Camera3D.new()
	camera.name = "Eyes"
	camera.position = Vector3(0, EYE_HEIGHT, 0)
	camera.far = 8000.0
	camera.fov = 70.0
	add_child(camera)

## Setzt den Spieler auf den Boden an (x, z).
func place_at(x: float, z: float) -> void:
	position = Vector3(x, terrain.height_at(x, z), z)
	velocity = Vector3.ZERO
	on_ground = true

## Kopfhöhe über dem Gelände unter dem Spieler.
func head_clearance() -> float:
	return position.y + eye_height - terrain.height_at(position.x, position.z)

## T140: Gleitflug. Vorwaerts GLIDE_SPEED m/s (W bis GLIDE_FAST, S bis GLIDE_SLOW), Sinkrate je Tempo (Gleitzahl 8; mit Windstein 12), A/D kurvt mit Radius GLIDE_TURN_R,
## Wind verschiebt die Bahn seitlich. KEINE Thermik: die Hoehe sinkt immer. Landung/Wasser/Absturz beenden den Flug (Signal glide_ended).
signal glide_ended(kind: StringName, pos: Vector3)   ## kind: landed | water | crashed
signal notice(text: String)   ## T175: Meldung an das HUD (Pony vor dem Eis)

## T175: Eis traegt; die Reibung ist niedrig: Tempo aendert sich nur mit ICE_ACCEL (m/s^2). Aus vollem Gehtempo (5 m/s) rutscht man v^2 / 2a = 2,5 m aus.
const ICE_ACCEL := 5.0
var on_ice := false
var _ice_note_t := 0.0
const GLIDE_SPEED := 12.0
const GLIDE_FAST := 15.0
const GLIDE_SLOW := 8.0
const GLIDE_ACCEL := 3.0         ## m/s^2 zum Zieltempo
const GLIDE_TURN_R := 40.0       ## Kurvenradius (m): Drehrate = Tempo / Radius
const GLIDE_CRASH_SLOPE := 0.84  ## tan(40 Grad): steiler beim Aufsetzen = Absturz
var gliding := false
var glide_heading := 0.0         ## Flugrichtung (rad, wie yaw: 0 = -Z, positiv nach links)
var glide_speed := GLIDE_SPEED
var glide_sink_factor := 1.0     ## 1 / Gleitzahlfaktor (Windstein: 1/1,5)
var glide_wind := Vector2.ZERO   ## Abdrift (m/s, Welt x/z), vom Wetter gesetzt
var glide_sink := 0.0            ## aktuelle Sinkrate (m/s), zur Anzeige
## T207: Maus steuert mit, solange eine Maustaste gedrueckt ist: GLIDE_MOUSE_FULL px/s seitlich = volle Drehrate wie A/D (Kurvenradius bleibt),
## nach unten = schneller wie W, nach oben = bremsen wie S. Ohne Maustaste dreht die Maus nur den Blick (freies Umschauen, Flug unveraendert).
const GLIDE_MOUSE_FULL := 200.0
var glide_mouse := Vector2.ZERO  ## seit dem letzten Flugschritt gesammelte Steuer-Mausbewegung (px)

## T207: Steuer-Mausbewegung sammeln (die Eingabe ruft das bei gedrueckter Maustaste im Flug).
func glide_steer_mouse(rel: Vector2) -> void:
	glide_mouse += rel

## Sinkrate (m/s) bei Tempo v ohne Windstein: 12 -> 1,5 (Gleitzahl 8), 15 -> 1,8, 8 -> 1,2.
static func glide_sink_rate(v: float) -> float:
	return 1.5 + (v - GLIDE_SPEED) * 0.1 if v >= GLIDE_SPEED else 1.5 - (GLIDE_SPEED - v) * 0.075

var glide_grace := 0.0           ## T212: verbleibende Startphase (s): keine Landung, nicht unter das Gelaende

## grace: Startphase ohne Landung (T212, nur der Start vom liegenden Drachen); Fluege aus der Hoehe (Pruefungen) starten ohne.
func start_glide(grace := 0.0) -> void:
	gliding = true
	glide_grace = grace
	glide_heading = yaw
	glide_speed = GLIDE_SPEED
	velocity = Vector3.ZERO
	on_ground = false
	swimming = false

func _step_glide(delta: float, move: Vector2) -> void:
	var steering := glide_mouse != Vector2.ZERO
	if steering:   # T207: Maus wie A/D und W/S (200 px/s = voll), zusammen hoechstens voll
		var m := glide_mouse / (GLIDE_MOUSE_FULL * maxf(delta, 1e-6))
		move = Vector2(clampf(move.x + m.x, -1.0, 1.0), clampf(move.y + m.y, -1.0, 1.0))
		glide_mouse = Vector2.ZERO
	var target := GLIDE_FAST if move.y > 0.1 else (GLIDE_SLOW if move.y < -0.1 else GLIDE_SPEED)
	glide_speed = move_toward(glide_speed, target, GLIDE_ACCEL * delta)
	glide_heading -= move.x * (glide_speed / GLIDE_TURN_R) * delta   # D = rechts = Yaw kleiner
	if steering:   # die Kamera folgt der Flugrichtung, solange die Maus steuert
		yaw = glide_heading
		rotation.y = yaw
	var fwd := Vector2(-sin(glide_heading), -cos(glide_heading))
	var step := fwd * glide_speed * delta + glide_wind * delta
	glide_sink = glide_sink_rate(glide_speed) * glide_sink_factor
	position.x += step.x
	position.z += step.y
	position.y -= glide_sink * delta
	velocity = Vector3(step.x, -glide_sink * delta, step.y) / maxf(delta, 1e-6)
	var ground := terrain.height_at(position.x, position.z)
	if glide_grace > 0.0:   # T212: Startphase - nicht landen, aber auch nicht durch das Gelaende tauchen
		glide_grace -= delta
		position.y = maxf(position.y, ground + 0.05)
		return
	if position.y <= ground + 0.05:
		var slope := Vector2(terrain.height_at(position.x + 2.0, position.z) - terrain.height_at(position.x - 2.0, position.z), terrain.height_at(position.x, position.z + 2.0) - terrain.height_at(position.x, position.z - 2.0)).length() / 4.0
		var kind := &"landed"
		if terrain.water_surface_at(position.x, position.z) > ground + 0.3:
			kind = &"water"
		elif slope > GLIDE_CRASH_SLOPE:
			kind = &"crashed"
		gliding = false
		position.y = ground if kind != &"water" else terrain.water_surface_at(position.x, position.z)
		velocity = Vector3.ZERO
		on_ground = true
		glide_ended.emit(kind, position)

## T132: Reiten ueber Land (wie das Boot: einsteigen, reiten, aussteigen). `riding_pony` = Index in Ponies.list (-1 = zu Fuss). Tempo PONY_SPEED auf ebenem Grund,
## traege Kurven (Blickrichtung dreht hoechstens PONY_HEADING_RATE), Neigung ueber PONY_MAX_SLOPE und Wasser tiefer als PONY_MAX_DEPTH werden nicht betreten,
## Baeume, Module und Ruinen blockieren wie zu Fuss; die Hoehe folgt dem Gelaende. Kamera auf PONY_EYE.
const PONY_SPEED := 7.0
const PONY_ACCEL := 16.0
const PONY_BRAKE := 24.0
const PONY_BACK := 2.0           ## Rueckwaerts (m/s)
const PONY_TURN := 1.6           ## A/D: Drehrate des Blicks (rad/s)
const PONY_HEADING_RATE := 1.8   ## die Laufrichtung folgt dem Blick hoechstens so schnell (rad/s): Kurven sind traeger als zu Fuss
const PONY_MAX_SLOPE := 0.7002   ## tan(35 Grad)
const PONY_MAX_DEPTH := 0.5
const PONY_EYE := 2.0             ## T148: Ruecken 1,05 m + 0,95 m Augenhoehe des Reiters (vorher Ruecken 1,26 + 0,94)
const PONY_DISMOUNT_SIDE := 1.6
var ponies: Ponies
var riding_pony := -1
var ride_speed := 0.0
var ride_heading := 0.0

func mount_pony(i: int) -> void:
	riding_pony = i
	ride_heading = yaw
	ride_speed = 0.0
	var pp: Vector3 = ponies.list[i]["pos"]
	position = Vector3(pp.x, _ground(pp.x, pp.z), pp.z)
	velocity = Vector3.ZERO
	on_ground = true
	swimming = false

## Absteigen: das Pony bleibt stehen, wo es steht; der Reiter steht daneben (links), auf begehbarem Grund.
func dismount_pony() -> void:
	if riding_pony < 0:
		return
	var i := riding_pony
	riding_pony = -1
	var pp: Vector3 = ponies.list[i]["pos"]
	var left := Vector2(-cos(ride_heading), sin(ride_heading))   # links von der Laufrichtung (x, z)
	var spot := Vector2(pp.x, pp.z) + left * PONY_DISMOUNT_SIDE
	if terrain.water_surface_at(spot.x, spot.y) - terrain.height_at(spot.x, spot.y) > PONY_MAX_DEPTH:
		spot = Vector2(pp.x, pp.z) - left * PONY_DISMOUNT_SIDE
	position = Vector3(spot.x, _ground(spot.x, spot.y), spot.y)
	velocity = Vector3.ZERO
	on_ground = true
	ride_speed = 0.0

func _pony_blocked(x: float, z: float) -> bool:
	if terrain.ice_at(x, z) > -INF:   # T175: das Pony geht nicht aufs Eis
		var now := Time.get_ticks_msec() / 1000.0
		if now - _ice_note_t > 3.0:
			_ice_note_t = now
			notice.emit("Das Pony traut dem Eis nicht")
		return true
	if terrain.water_surface_at(x, z) - terrain.height_at(x, z) > PONY_MAX_DEPTH:
		return true
	var gx := (terrain.height_at(x + 1.0, z) - terrain.height_at(x - 1.0, z)) * 0.5
	var gz := (terrain.height_at(x, z + 1.0) - terrain.height_at(x, z - 1.0)) * 0.5
	return Vector2(gx, gz).length() > PONY_MAX_SLOPE

func _step_pony(delta: float, move: Vector2) -> void:
	var p := ponies.list[riding_pony]
	yaw -= move.x * PONY_TURN * delta   # A/D lenkt (D = rechts = Yaw kleiner)
	ride_heading += clampf(angle_difference(ride_heading, yaw), -PONY_HEADING_RATE * delta, PONY_HEADING_RATE * delta)
	var target := PONY_SPEED if move.y > 0.1 else (-PONY_BACK if move.y < -0.1 else 0.0)
	var rate := PONY_ACCEL if absf(target) > absf(ride_speed) else PONY_BRAKE
	ride_speed = move_toward(ride_speed, target, rate * delta)
	var fwd := Vector2(-sin(ride_heading), -cos(ride_heading))
	var d := fwd * ride_speed * delta
	if d.length() > 1e-6:
		var moved := false
		for cand: Vector2 in [d, Vector2(d.x, 0.0), Vector2(0.0, d.y)]:
			if cand.length() < 1e-6:
				continue
			var nx := position.x + cand.x
			var nz := position.z + cand.y
			if not _pony_blocked(nx, nz):
				position.x = nx
				position.z = nz
				moved = true
				break
		if not moved:
			ride_speed = 0.0
	_push_out_of_trees()
	_push_out_of_pieces()
	_push_out_of_ruins()
	position.y = _ground(position.x, position.z)
	on_ground = true
	velocity = Vector3.ZERO
	swimming = false
	in_water = false
	eye_height = lerpf(eye_height, PONY_EYE, minf(1.0, EYE_BLEND * delta))
	if camera != null:
		camera.position.y = eye_height
	rotation.y = yaw
	p["pos"] = position
	p["yaw"] = atan2(fwd.y, fwd.x)   # Ponies: yaw = xz-Winkel der Blickrichtung (von +x zu +z)
	p["state"] = &"ridden"
	p["tx"] = position.x
	p["tz"] = position.z

var shielding := false   ## T149: Schild oben (setzt HandTool)
var scoping := false   ## T138: Fernrohr vor dem Auge: Gehtempo, Maus langsamer

## move: x = rechts/links, y = vor/zurück (−1..1), Blick nach yaw.
func step(delta: float, move: Vector2, jump: bool, sprint: bool) -> void:
	_pos_before_step = position
	if gliding:
		_step_glide(delta, move)   # T140
		return
	sprint = sprint and not scoping and not shielding
	if riding_pony >= 0 and ponies != null:
		_step_pony(delta, move)   # T132
		return
	if riding >= 0 and boats != null:
		_step_boat(delta, move)   # T74
		return
	if sitting_on >= 0:   # T203: Position steht, Augenhoehe 1,15 m; W oder Leertaste wollen aufstehen
		velocity = Vector3.ZERO
		eye_height = SIT_EYE
		if camera != null:
			camera.position.y = SIT_EYE
		clamp_sit_yaw()
		if move.y > 0.5 or jump:
			stand_wish = true
		return
	var surface := terrain.water_surface_at(position.x, position.z)
	var ground := terrain.height_at(position.x, position.z)
	var ice := terrain.ice_at(position.x, position.z)
	if ice > -INF:
		surface = -INF   # T175: zugefrorener See - kein Wasser, das Eis ist der Boden (_ground)
	on_ice = ice > -INF and position.y <= ice + 0.05
	in_water = ground < surface and position.y < surface
	var depth := surface - ground
	swimming = in_water and depth > SWIM_DEPTH
	var speed := SPRINT_SPEED if sprint else WALK_SPEED
	if swimming:
		speed = SWIM_SPRINT_SPEED if sprint else SWIM_SPEED
	elif in_water:
		speed = WALK_SPEED * WADE_FACTOR
	if shielding and not swimming:
		speed = minf(speed, SHIELD_SPEED)   # T149: gleichmaessig 2,0 m/s, kein Schrittrhythmus
	elif not on_ice:   # T175: auf dem Eis gleitet man, kein Schrittrhythmus
		speed *= _gait_factor(delta, move, sprint)
	# Augenhöhe: an Land 1,7 m, beim Schwimmen knapp über der Oberfläche; weicher Übergang.
	var eye_target := EYE_HEIGHT
	if swimming:
		eye_target = SWIM_DEPTH + swim_eye_above_water
	eye_height = lerpf(eye_height, eye_target, minf(1.0, EYE_BLEND * delta))
	if camera != null:
		camera.position.y = eye_height
	var basis_y := Basis(Vector3.UP, yaw)
	var wish := basis_y * Vector3(move.x, 0.0, -move.y)
	if wish.length() > 1.0:
		wish = wish.normalized()
	if on_ice:   # T175: niedrige Reibung - Anfahren, Bremsen und Drehen nur mit ICE_ACCEL
		var hv := Vector2(velocity.x, velocity.z).move_toward(Vector2(wish.x, wish.z) * speed, ICE_ACCEL * delta)
		velocity.x = hv.x
		velocity.z = hv.y
	else:
		velocity.x = wish.x * speed
		velocity.z = wish.z * speed
	var was_grounded := on_ground
	var jumped := jump and on_ground and not in_water
	if swimming:
		# Auftrieb: Fußpunkt strebt zur Schwimmlage (Kopf knapp über Wasser);
		# Leertaste taucht auf, Schwimmer sinkt nie unter den Grund.
		on_ground = false
		var float_y := surface - SWIM_DEPTH
		velocity.y = clampf((float_y - position.y) * 4.0, -SWIM_RISE, SWIM_RISE)
	else:
		if jumped and not in_water:
			velocity.y = JUMP_SPEED
		velocity.y -= GRAVITY * delta
	var hv := Vector2(velocity.x, velocity.z)
	if _stair_lag > 0.02 and hv.length() > STAIR_WALK:
		hv = hv.normalized() * STAIR_WALK   # T184: beim Hinuntergehen der Treppe folgen (sonst laeuft man ueber das Loch hinweg auf die Decke gegenueber)
	_move_horizontal(hv * delta)
	_push_out_of_trees()
	_push_out_of_pieces()
	_push_out_of_ruins()
	var y_before := position.y
	position.y += velocity.y * delta
	# Boden = Höhenkarte: nie darunter, Aufprall nullt die Fallgeschwindigkeit.
	var floor_y := _ground(position.x, position.z)
	if not swimming:
		on_ground = position.y <= floor_y + 0.001
		# Bergab am Boden bleiben (Bodenhaftung), sonst hebt man an steilen Flanken ab.
		if was_grounded and not jumped:
			position.y = floor_y
			on_ground = true
			# T184: ueber einer Treppe (auch durch ein Treppenloch) nicht abrasten/fallen, sondern hinuntergehen: hoechstens STAIR_DESCENT m/s und
			# STAIR_STEP_MAX m je Bild; man bleibt "am Boden" (keine Fallgeschwindigkeit). Ohne Treppe darunter wie bisher.
			_stair_lag = 0.0
			if y_before - floor_y > 0.02 and builder != null and builder.stairs_under(position.x, position.z, y_before, BODY_RADIUS + STAIR_GAP):
				position.y = maxf(floor_y, y_before - minf(STAIR_DESCENT * delta, STAIR_STEP_MAX))
				_stair_lag = position.y - floor_y
	if position.y < floor_y:
		position.y = floor_y
	if on_ground and velocity.y < 0.0:
		velocity.y = 0.0
	rotation.y = yaw

## Rhythmus nur beim Vorwärtslaufen; Stillstand und Rückwärts bleiben gleichmässig.
## Die Phase läuft nur dann weiter, daher kein Sprung beim Anhalten/Losgehen.
func _gait_factor(delta: float, move: Vector2, sprint: bool) -> float:
	if move.y <= 0.0:
		return 1.0
	var hz := STEP_HZ
	var amp := STEP_AMP
	if swimming:
		hz = STROKE_HZ
		amp = STROKE_AMP
	elif sprint:
		hz = STEP_SPRINT_HZ
	_gait_phase = fposmod(_gait_phase + TAU * hz * delta, TAU)
	return 1.0 + amp * sin(_gait_phase) * minf(move.y, 1.0)

## Standhöhe: Gelände oder (höher) ein selbstgebauter Boden in Steighöhe.
func _ground(x: float, z: float) -> float:
	var t := maxf(terrain.height_at(x, z), terrain.ice_at(x, z))   # T175: Eis traegt
	if builder == null:
		return t
	return maxf(t, builder.surface_at(x, z, position.y + STEP_UP))

## T143: Position vor dem Schritt; eine Aufloesung, die weiter schiebt als eine echte Beruehrung (Radius + Schritt), wird verworfen.
var _pos_before_step := Vector3.ZERO
const MAX_PUSH := 0.6

func _push_out_of_pieces() -> void:
	if builder == null or builder.pieces.is_empty():
		return
	var q := builder.push_out(Vector2(position.x, position.z), position.y, BODY_RADIUS, EYE_HEIGHT - 0.2, STEP_UP)
	if q.distance_to(Vector2(position.x, position.z)) > MAX_PUSH:
		# Ketten-Aufloesung (mehrere Koerper hintereinander) wuerde den Spieler durch eine Wand auf die Aussenseite schieben: Schritt zuruecknehmen.
		position.x = _pos_before_step.x
		position.z = _pos_before_step.z
		return
	position.x = q.x
	position.z = q.y

func _push_out_of_ruins() -> void:
	if ruins == null or ruins.sites.is_empty():
		return
	var q := ruins.push_out(Vector2(position.x, position.z), position.y, BODY_RADIUS, EYE_HEIGHT - 0.2, STEP_UP)
	position.x = q.x
	position.z = q.y

## Baumstämme als Kreise (Raster-Lookup in Vegetation, keine Physik-Nodes).
func _push_out_of_trees() -> void:
	if vegetation == null:
		return
	var p := vegetation.push_out(Vector2(position.x, position.z), BODY_RADIUS)
	position.x = p.x
	position.z = p.y

## Horizontale Bewegung mit Steigungslimit: ein Schritt, dessen Zielgelände mehr
## als MAX_SLOPE über dem Fußpunkt liegt, wird gesperrt. Dann wird an der Wand
## entlang gerutscht (nur x oder nur z), sonst bleibt man stehen.
func _move_horizontal(d: Vector2) -> void:
	climbing = false
	for cand: Vector2 in [d, Vector2(d.x, 0.0), Vector2(0.0, d.y)]:
		var len := cand.length()
		if len < 1e-6:
			continue
		var nx := position.x + cand.x
		var nz := position.z + cand.y
		var on_floor := builder != null and builder.surface_at(nx, nz, position.y + STEP_UP) >= terrain.height_at(nx, nz)
		var rise := terrain.height_at(nx, nz) - position.y
		if on_floor or rise <= MAX_SLOPE * len + 0.001:
			position.x = nx
			position.z = nz
			return
		# T78: mit Ausruestung steile Flanken (bis 65 Grad) langsam erklettern; nicht im Wasser, an Bauten aendert sich nichts (on_floor oben)
		if can_climb and not in_water and not swimming and rise <= CLIMB_MAX_SLOPE * len + 0.001:
			position.x += cand.x * CLIMB_FACTOR
			position.z += cand.y * CLIMB_FACTOR
			climbing = true
			return

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * camera.fov / 70.0   # T138: gezoomt dreht die Maus entsprechend weniger
		if gliding and (Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) or Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT)):
			glide_steer_mouse(event.relative)   # T207: mit gedrueckter Maustaste steuert die Maus den Drachen
			return
		yaw -= event.relative.x * sens
		clamp_sit_yaw()   # T203
		pitch = clampf(pitch - event.relative.y * sens, -1.5, 1.5)
		camera.rotation.x = pitch

## Bewegungseingabe (WASD); bei offener UI immer Null.
func read_move() -> Vector2:
	if ui_blocked:
		return Vector2.ZERO
	return Vector2(
		float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
		float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))

func _physics_process(delta: float) -> void:
	step(delta, read_move(), Input.is_physical_key_pressed(KEY_SPACE) and not ui_blocked,
		Input.is_physical_key_pressed(KEY_SHIFT) and not ui_blocked)
