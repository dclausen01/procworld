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
const GROUND_SNAP_MAX := 0.35 ## T220: Bodenhaftung (bergab am Boden bleiben) hoechstens so tief je Bild; tiefer ist eine Kante - man faellt
const STAIR_GAP := 0.45       ## T184: Luft zwischen Treppe und Lochrand (0,4 m, ceiling_hole) zaehlt mit - sonst faellt man neben der Treppe durch
const STAIR_WALK := 1.6       ## T184: waagerecht hoechstens so schnell, solange man ueber der Treppe noch absinkt (Neigung 3 m auf 3,6 m)
var _stair_lag := 0.0         ## T184: so weit schwebt man gerade ueber der Treppe (Absinken laeuft)
## T216: Leiter. W klettert hinauf, S hinab (LADDER_SPEED), Leertaste laesst los. Einsteigen nur vom Boden aus (nicht in der Luft, nicht im Wasser,
## nicht mit gespanntem Bogen); oben steigt man auf den Boden daneben, unten ab. Von oben: auf dem Obergeschoss an der Leiter S druecken.
const LADDER_SPEED := 1.5
const LADDER_REACH := 0.15    ## so weit (zusaetzlich zum Koerperradius) greift man nach der Leiter
const LADDER_TOP_REACH := 0.9 ## von oben: so weit (zusaetzlich zum Koerperradius) darf man von der Leiter weg stehen
const LADDER_GAP := 0.35      ## Abstand Koerpermitte - Leiterebene beim Klettern
var on_ladder := -1           ## uid der Leiter, an der man haengt (-1 = keine)
var _ladder_side := 1.0       ## Seite der Leiter (lokal +z = 1), auf der man klettert
var _ladder_note_t := 0.0
var _ladder_note_last := ""
var _steep_note_t := 0.0   ## T366: Rest (s) bis der Hinweis "Zu steil" wieder erscheinen darf
const STEEP_NOTE_S := 10.0
var bow: Object               ## T216: Bogen (world.gd), gespannt = kein Einsteigen

var terrain: HeightField
var caves: CaveWorld   ## T418: Hoehlen (Innenraum ersetzt das Gelaende, solange man drin ist)
var camera: Camera3D
var ego_body: EgoBody   ## T447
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
## T456: Schlitten. `sledding` = uid des Schlittens, auf dem der Spieler sitzt (-1 = keiner); Bewegung ersetzt dann step() (Sleds.ride).
var sleds: Sleds
var sledding := -1
const SLED_BUMP := 0.05   ## Baum-Abschub in einem Schritt, ab dem der Schlitten gegen einen Stamm geprallt ist (m)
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
var stamina: Stamina          ## T400; null = unbegrenzt wie vor T400 (Pruefstaende)
var _jumped := false          ## T400: Absprung im letzten Schritt
var cold_x := 1.0             ## T401: Faktor auf das Sprinttempo in der Kaelte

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

func _step_sled(delta: float, move: Vector2) -> void:
	var b := sleds.boats.by_uid(sledding)
	if b.is_empty() or sleds.boats.sleds.get(sledding, false) == false:
		sledding = -1
		return
	var push_ok := stamina == null or stamina.value > Stamina.LOW
	var r := sleds.ride(sledding, move, delta, push_ok)
	b = sleds.boats.by_uid(sledding)
	yaw += float(r["dyaw"])
	position = Vector3(b["pos"].x, b["pos"].y, b["pos"].z)
	var before := position
	_push_out_of_trees()
	if position.distance_to(before) > SLED_BUMP:   # Stamm im Weg: der Schlitten steht
		sleds.hit_obstacle(sledding)
		b["pos"] = Vector3(position.x, b["pos"].y, position.z)
		sleds.boats._sync(b)
	if stamina != null:
		stamina.advance(delta, Sleds.PUSH_COST if bool(r["push"]) else 0.0, false, false, false)
	velocity = Vector3.ZERO
	on_ground = true
	swimming = false
	in_water = false
	eye_height = lerpf(eye_height, Sleds.SIT_EYE, minf(1.0, EYE_BLEND * delta))
	if camera != null:
		camera.position.y = eye_height
	rotation.y = yaw
	reset_fall()

func _step_boat(delta: float, move: Vector2) -> void:
	var b := boats.by_uid(riding)
	if b.is_empty():
		riding = -1
		return
	var wish := Basis(Vector3.UP, yaw) * Vector3(move.x, 0.0, -move.y)
	var w2 := Vector2(wish.x, wish.z)
	if boats.auto_active():   # T229: Autopilot faehrt, A/D/W/S uebernimmt sofort (in diesem Schritt)
		var aw := boats.autopilot_wish(riding, move, delta)
		if boats.auto_active() or move.length() <= 0.1:
			w2 = aw
	boats.row(riding, w2, delta)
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
	ego_body = EgoBody.attach(self)   # T447: eigener Koerper (Rumpf, Beine, Fuesse), sichtbar beim Blick nach unten

## Setzt den Spieler auf den Boden an (x, z).
func place_at(x: float, z: float) -> void:
	position = Vector3(x, builder.ground_at(x, z) if builder != null else terrain.height_at(x, z), z)   # T538
	velocity = Vector3.ZERO
	on_ground = true
	reset_fall()   # T218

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
var glide_hit_t := 0.0           ## T333: vom Adler getroffen - so lange noch doppelte Sinkrate

func glide_hit(secs: float) -> void:
	if gliding:
		glide_hit_t = secs
## T207/T217: im Flug steuert die Maus OHNE Taste: GLIDE_MOUSE_FULL px/s seitlich = volle Drehrate wie A/D (Kurvenradius bleibt),
## (T225: senkrecht neigt die Maus nur den Blick, Tempo nur noch W/S). Rechte Maustaste halten = nur schauen (glide_look, Flug unveraendert); ohne sie folgt
## der Blick der Flugrichtung. (T207 verlangte eine gedrueckte Taste zum Steuern - im Spiel steuerte die Maus deshalb nicht, Dennis 29.11.)
const GLIDE_MOUSE_FULL := 200.0
var glide_mouse := 0.0          ## seit dem letzten Flugschritt gesammelte waagerechte Steuer-Mausbewegung (px; T228: nur noch x, Tempo allein W/S)
var glide_look := false          ## T217: rechte Maustaste gehalten - Maus dreht nur den Blick

## T207: Steuer-Mausbewegung sammeln (die Eingabe ruft das im Flug, solange die rechte Taste nicht gehalten wird).
## T228: nur noch die waagerechte Bewegung (Kurve) - die senkrechte schaut seit T225, ein Tempo-Weg ueber die Maus existiert nicht mehr.
func glide_steer_mouse(dx: float) -> void:
	glide_mouse += dx

## Sinkrate (m/s) bei Tempo v ohne Windstein: 12 -> 1,5 (Gleitzahl 8), 15 -> 1,8, 8 -> 1,2.
static func glide_sink_rate(v: float) -> float:
	return 1.5 + (v - GLIDE_SPEED) * 0.1 if v >= GLIDE_SPEED else 1.5 - (GLIDE_SPEED - v) * 0.075

var glide_grace := 0.0           ## T212: verbleibende Startphase (s): keine Landung, nicht unter das Gelaende

## grace: Startphase ohne Landung (T212, nur der Start vom liegenden Drachen); Fluege aus der Hoehe (Pruefungen) starten ohne.
func start_glide(grace := 0.0) -> void:
	gliding = true
	glide_hit_t = 0.0
	glide_grace = grace
	glide_heading = yaw
	glide_speed = GLIDE_SPEED
	velocity = Vector3.ZERO
	on_ground = false
	swimming = false

func _step_glide(delta: float, move: Vector2) -> void:
	if glide_mouse != 0.0:   # T207: Maus seitlich wie A/D (200 px/s = voll), zusammen hoechstens voll; Tempo nur W/S (T225/T228)
		var m := glide_mouse / (GLIDE_MOUSE_FULL * maxf(delta, 1e-6))
		move.x = clampf(move.x + m, -1.0, 1.0)
		glide_mouse = 0.0
	var target := GLIDE_FAST if move.y > 0.1 else (GLIDE_SLOW if move.y < -0.1 else GLIDE_SPEED)
	glide_speed = move_toward(glide_speed, target, GLIDE_ACCEL * delta)
	glide_heading -= move.x * (glide_speed / GLIDE_TURN_R) * delta   # D = rechts = Yaw kleiner
	if not glide_look:   # T217: der Blick folgt der Flugrichtung (Maus wie A/D), ausser beim Umschauen mit der rechten Taste
		yaw = glide_heading
	rotation.y = yaw   # auch beim Umschauen: die Maus dreht yaw, gezeigt wird es hier
	var fwd := Vector2(-sin(glide_heading), -cos(glide_heading))
	var step := fwd * glide_speed * delta + glide_wind * delta
	glide_sink = glide_sink_rate(glide_speed) * glide_sink_factor * (2.0 if glide_hit_t > 0.0 else 1.0)
	glide_hit_t = maxf(glide_hit_t - delta, 0.0)   # T333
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
const PONY_SLIDE := 2.5           ## T355: Tempo beim seitlichen Ausweichen und beim Abrutschen (m/s)
const DISMOUNT_MAX_SLOPE := 0.8391   ## T355: tan(40 Grad) - dort darf der Reiter abgesetzt werden
const DISMOUNT_REACH := 3.0       ## T355: ... hoechstens so weit vom Pony (waagerecht und in der Hoehe)
var _slide_side := 0.0            ## T355: Seite, nach der gerade ausgewichen wird (-1/1; 0 = noch keine)
var dismount_note := ""           ## T355: Meldung zum letzten Absteigen ("" = gewoehnlich neben dem Pony)
var ponies: Ponies
var riding_pony := -1
var ride_speed := 0.0
var ride_heading := 0.0

func mount_pony(i: int) -> void:
	riding_pony = i
	ponies.list[i].erase("slide")   # T355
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
	ponies.settle(i)   # T509: wieder ein freies Pony, der Abstellort ist seine Heimat
	var pp: Vector3 = ponies.list[i]["pos"]
	var left := Vector2(-cos(ride_heading), sin(ride_heading))   # links von der Laufrichtung (x, z)
	var spot := _dismount_spot(pp, left)
	position = Vector3(spot.x, _ground(spot.x, spot.y), spot.y)
	velocity = Vector3.ZERO
	on_ground = true
	ride_speed = 0.0

## T355: Absteigen geht immer. Erst links, dann rechts neben dem Pony (wie bisher); ist dort kein fester Grund, die naechste begehbare
## Stelle im Kreis (bis DISMOUNT_REACH, feste Reihenfolge: gleicher Ort, gleiches Ergebnis). Gibt es keine, steht der Reiter beim Pony.
func _dismount_spot(pp: Vector3, left: Vector2) -> Vector2:
	dismount_note = ""
	var at := Vector2(pp.x, pp.z)
	for side: Vector2 in [left, -left]:
		if _stand_ok(pp, at + side * PONY_DISMOUNT_SIDE):
			return at + side * PONY_DISMOUNT_SIDE
	for k in range(1, int(DISMOUNT_REACH / 0.25) + 1):
		for a in 48:
			var q := at + left.rotated(a / 48.0 * TAU) * (k * 0.25)
			if _stand_ok(pp, q):
				dismount_note = "Zu steil - du stehst %.1f m neben dem Pony" % (k * 0.25)
				return q
	dismount_note = "Kein fester Grund in der Naehe - bergab gehen"
	return at

## Begehbar (<= 40 Grad oder gebauter Boden), trocken genug, frei, und ohne Wand oder Abgrund dazwischen.
func _stand_ok(pp: Vector3, q: Vector2) -> bool:
	if terrain.water_surface_at(q.x, q.y) - terrain.height_at(q.x, q.y) > PONY_MAX_DEPTH:
		return false
	for k in range(1, 5):
		var m := Vector2(pp.x, pp.z).lerp(q, k / 4.0)
		if absf(terrain.height_at(m.x, m.y) - pp.y) > DISMOUNT_REACH:
			return false
	var floored := builder != null and builder.surface_at(q.x, q.y, pp.y + STEP_UP) > terrain.height_at(q.x, q.y) + 0.01
	if not floored and slope_of(terrain, q.x, q.y) > DISMOUNT_MAX_SLOPE:
		return false
	var h := _ground(q.x, q.y)
	if vegetation != null and vegetation.push_out(q, BODY_RADIUS).distance_to(q) > 0.01:
		return false
	if builder != null and not builder.pieces.is_empty() and builder.push_out(q, h, BODY_RADIUS, EYE_HEIGHT - 0.2, STEP_UP).distance_to(q) > 0.01:
		return false
	return ruins == null or ruins.sites.is_empty() or ruins.push_out(q, h, BODY_RADIUS, EYE_HEIGHT - 0.2, STEP_UP).distance_to(q) <= 0.01

## Gelaendeneigung (Steigungsmass tan) ueber 2 m gemittelt - dieselbe Groesse fuer Sperre, Absteigen und Anstupsen.
static func slope_of(t: HeightField, x: float, z: float) -> float:
	var gx := (t.height_at(x + 1.0, z) - t.height_at(x - 1.0, z)) * 0.5
	var gz := (t.height_at(x, z + 1.0) - t.height_at(x, z - 1.0)) * 0.5
	return Vector2(gx, gz).length()

## T355: Das Pony steht selbst auf zu steilem Grund (Neigung ueber 2 m gemittelt; dann ist jeder Nachbarpunkt gesperrt). Erlaubt ist ein Schritt,
## der wirklich bergab geht (Wunschrichtung zuerst, dann die Falllinie), oder - auf schmalen Stufen und Kanten, wo es direkt unter dem Pony fast
## eben ist - einer mit hoechstens 35 Grad echtem Anstieg, nach dem es flacher wird. An einer gleichmaessig steilen Flanke geht es nur hinunter.
func _pony_slide_off(want: Vector2, delta: float) -> bool:
	var gx := terrain.height_at(position.x + 1.0, position.z) - terrain.height_at(position.x - 1.0, position.z)
	var gz := terrain.height_at(position.x, position.z + 1.0) - terrain.height_at(position.x, position.z - 1.0)
	var fall := -Vector2(gx, gz).normalized()
	var here := terrain.height_at(position.x, position.z)
	var steep := slope_of(terrain, position.x, position.z)
	var step := PONY_SLIDE * delta
	var dirs: Array[Vector2] = [want]
	for ang: float in [0.0, 30.0, -30.0, 60.0, -60.0, 90.0, -90.0, 135.0, -135.0, 180.0]:
		dirs.append(fall.rotated(deg_to_rad(ang)))
	for flatter: bool in [false, true]:
		for dir in dirs:
			var q := Vector2(position.x, position.z) + dir * step
			var dh := terrain.height_at(q.x, q.y) - here
			var ok := dh < -1e-4 if not flatter else dh <= PONY_MAX_SLOPE * step and slope_of(terrain, q.x, q.y) < steep - 1e-4
			if ok and not _pony_wet(q.x, q.y):
				position.x = q.x
				position.z = q.y
				return true
	return false

## T355: Vorwaerts gesperrt, seitlich begehbar: am Hindernis entlang (30/60/90 Grad zur Laufrichtung), zuerst auf der Seite, die tiefer liegt.
## Die Seite bleibt, bis die Taste losgelassen wird (kein Zittern links/rechts). Die Steigungsgrenze gilt unveraendert.
func _pony_sidestep(fwd: Vector2, delta: float) -> bool:
	var at := Vector2(position.x, position.z)
	if _slide_side == 0.0:
		var best := INF
		_slide_side = 1.0
		for s: float in [1.0, -1.0]:
			var q := at + fwd.rotated(s * PI * 0.5) * 1.5
			var h := terrain.height_at(q.x, q.y) + (1000.0 if _pony_blocked(q.x, q.y) else 0.0)
			if h < best - 0.01:
				best = h
				_slide_side = s
	for s: float in [_slide_side, -_slide_side]:
		for ang: float in [PI / 6.0, PI / 3.0, PI * 0.5]:
			var q := at + fwd.rotated(s * ang) * PONY_SLIDE * delta
			if not _pony_blocked(q.x, q.y):
				position.x = q.x
				position.z = q.y
				_slide_side = s
				return true
	return false

func _pony_wet(x: float, z: float) -> bool:
	return terrain.ice_at(x, z) > -INF or terrain.water_surface_at(x, z) - terrain.height_at(x, z) > PONY_MAX_DEPTH

func _pony_blocked(x: float, z: float) -> bool:
	if terrain.ice_at(x, z) > -INF:   # T175: das Pony geht nicht aufs Eis
		var now := Time.get_ticks_msec() / 1000.0
		if now - _ice_note_t > 3.0:
			_ice_note_t = now
			notice.emit("Das Pony traut dem Eis nicht")
		return true
	if terrain.water_surface_at(x, z) - terrain.height_at(x, z) > PONY_MAX_DEPTH:
		return true
	return slope_of(terrain, x, z) > PONY_MAX_SLOPE

func _step_pony(delta: float, move: Vector2) -> void:
	var p := ponies.list[riding_pony]
	yaw -= move.x * PONY_TURN * delta   # A/D lenkt (D = rechts = Yaw kleiner)
	ride_heading += clampf(angle_difference(ride_heading, yaw), -PONY_HEADING_RATE * delta, PONY_HEADING_RATE * delta)
	var target := PONY_SPEED if move.y > 0.1 else (-PONY_BACK if move.y < -0.1 else 0.0)
	var rate := PONY_ACCEL if absf(target) > absf(ride_speed) else PONY_BRAKE
	ride_speed = move_toward(ride_speed, target, rate * delta)
	var fwd := Vector2(-sin(ride_heading), -cos(ride_heading))
	var d := fwd * ride_speed * delta
	if absf(move.y) <= 0.1:
		_slide_side = 0.0
	if d.length() > 1e-6:
		var moved := false
		for cand: Vector2 in [d, Vector2(d.x, 0.0), Vector2(0.0, d.y)]:
			# T355: ein fast verschwindender Achsenanteil zaehlt nicht als Bewegung (sonst kriecht das Pony statt auszuweichen)
			if cand.length() < maxf(1e-6, 0.7 * minf(d.length(), PONY_SLIDE * delta)):
				continue
			var nx := position.x + cand.x
			var nz := position.z + cand.y
			if not _pony_blocked(nx, nz):
				position.x = nx
				position.z = nz
				moved = true
				break
		if not moved and absf(move.y) > 0.1:   # T355
			if slope_of(terrain, position.x, position.z) > PONY_MAX_SLOPE:
				moved = _pony_slide_off(fwd * signf(move.y), delta)
			elif move.y > 0.1:
				moved = _pony_sidestep(fwd, delta)
		if not moved:
			ride_speed = 0.0
	_push_out_of_trees()
	_push_out_of_pieces()
	_push_out_of_ruins()
	_push_out_of_caves()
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
var shield_half := 15.0   ## T239: halber Winkel des geblockten Kegels (Stufe des Schilds, setzt HandTool.sync_levels)
var chill_t := 0.0     ## T306: Frost (Nord-Gegner) - verbleibende Zeit (s) ...
var chill_x := 1.0     ## ... und Tempo-Faktor solange
var scoping := false   ## T138: Fernrohr vor dem Auge: Gehtempo, Maus langsamer

## T218: Fallschaden. Hoehe = hoechster Punkt in der Luft minus Landepunkt. Unter FALL_MIN_M nichts, sonst ein Viertel je volle FALL_MIN_M,
## hoechstens FALL_MAX_Q. Kein Fall: Gleiten (Absturz regelt die Welt: 1 Herz), Pony, Boot, Sitzen, Leiter, Wasser (Landung im Wasser zaehlt nicht),
## Treppe (bleibt am Boden). Jeder Versatz ueber FALL_TELEPORT_M zwischen zwei Schritten (Heimstein, Segmentwechsel, place_at, Pruefstand) setzt neu an.
const FALL_MIN_M := 10.0
const FALL_MAX_Q := 8
const FALL_TELEPORT_M := 5.0     ## so weit kommt man in einem Schritt nie (Fall aus 100 m: 1,1 m je Bild)
signal fall_damage(quarters: int, height: float)
var _fall_top := -INF            ## hoechster Punkt seit dem Verlassen des Bodens
var _fall_last := Vector3.INF    ## Position nach dem letzten Schritt
var fall_last_h := 0.0           ## Hoehe des letzten Sturzes (Pruefstand)

static func fall_damage_of(h: float) -> int:
	if h < FALL_MIN_M:
		return 0
	return mini(int(floor(h / FALL_MIN_M)), FALL_MAX_Q)

func _fall_free() -> bool:
	return not gliding and riding_pony < 0 and riding < 0 and sitting_on < 0 and on_ladder < 0

## T218: Messlatte neu ansetzen (Teleport, Ohnmacht, Wiedereinstieg).
func reset_fall() -> void:
	_fall_top = position.y
	_fall_last = position
	dive_t = -1.0

# ---------------------------------------------------------------- T394: Sprung ins Wasser

const DIVE_DIP_M := 1.5          ## ab dieser Fallhoehe ueber dem Wasser kurz eintauchen ...
const DIVE_UNDER_M := 3.0        ## ... ab dieser ganz untertauchen
const DIVE_PER_M := 0.25         ## Tauchtiefe (Auge) je Meter Fall
const DIVE_MAX := 2.5
const DIP_DEPTH := 0.4           ## kurzes Eintauchen: Koerper sinkt so weit, das Auge bleibt oben
const SHALLOW_M := 1.2           ## Wassertiefe darunter: der Aufprall tut weh
const SHALLOW_HARD_M := 6.0      ## darueber zwei Herzen, ab DIVE_UNDER_M eines
signal dived(pos: Vector3, height: float)     ## Aufschlag auf dem Wasser (Platschen, Spritzer)
signal surfaced(pos: Vector3)                 ## wieder oben
signal dive_damage(quarters: int, height: float)
var dive_t := -1.0               ## laufendes Eintauchen: Zeit seit dem Aufschlag (< 0: keins)
var dive_dur := 0.0
var dive_depth := 0.0            ## Auge so weit unter der Flaeche (0: nur Koerper, kurzes Eintauchen)
var _dive_eye0 := 0.0            ## Augenhoehe ueber der Flaeche beim Aufschlag
var _dive_y0 := 0.0              ## Fusspunkt beim Aufschlag (von dort weich in die Schwimmlage)

## Nach dem Schritt: hat der Fall gerade die Wasserflaeche durchstossen?
func _check_water_entry(y_before: float) -> void:
	var surface := terrain.water_surface_at(position.x, position.z)
	var ground := terrain.height_at(position.x, position.z)
	if terrain.ice_at(position.x, position.z) > -INF or ground >= surface or y_before < surface or position.y >= surface:
		return
	var h := _fall_top - surface
	if h < DIVE_DIP_M:
		return
	_fall_top = position.y   # Wasser faengt den Sturz: kein Landschaden
	dived.emit(Vector3(position.x, surface, position.z), h)
	if surface - ground < SHALLOW_M:
		if h >= DIVE_UNDER_M:
			dive_damage.emit(8 if h > SHALLOW_HARD_M else 4, h)
		return
	dive_depth = minf(DIVE_PER_M * h, DIVE_MAX) if h >= DIVE_UNDER_M else 0.0
	dive_dur = 0.6 + 0.4 * clampf((dive_depth - 0.75) / (DIVE_MAX - 0.75), 0.0, 1.0) if dive_depth > 0.0 else 0.4
	dive_t = 0.0
	_dive_eye0 = position.y + eye_height - surface
	_dive_y0 = position.y

## Waehrend des Eintauchens: Lage und Augenhoehe folgen der Kurve (hin und zurueck), die Waagerechte bleibt bei der normalen Bewegung.
func _step_dive(delta: float) -> void:
	dive_t += delta
	var surface := terrain.water_surface_at(position.x, position.z)
	var ground := terrain.height_at(position.x, position.z)
	var s := clampf(dive_t / dive_dur, 0.0, 1.0)
	var float_eye := swim_eye_above_water
	var base := lerpf(_dive_eye0, float_eye, minf(s / 0.15, 1.0))
	var wave := sin(PI * s)
	var eye := base - (dive_depth + float_eye) * wave if dive_depth > 0.0 else maxf(base, 0.02)
	var feet := lerpf(_dive_y0, surface - SWIM_DEPTH, minf(s / 0.25, 1.0)) - (DIP_DEPTH if dive_depth <= 0.0 else dive_depth) * wave
	position.y = maxf(ground, minf(feet, surface + eye - 0.2))
	eye_height = surface + eye - position.y
	if camera != null:
		camera.position.y = eye_height
	velocity.y = 0.0
	on_ground = false
	if s >= 1.0:
		dive_t = -1.0
		eye_height = SWIM_DEPTH + swim_eye_above_water
		position.y = maxf(ground, surface - SWIM_DEPTH)
		surfaced.emit(Vector3(position.x, surface, position.z))

## move: x = rechts/links, y = vor/zurück (−1..1), Blick nach yaw.
var leash   ## T432: Fishing (untypisiert), von der Welt gesetzt; haelt den Spieler im Wartezustand bei hold_r

func step(delta: float, move: Vector2, jump: bool, sprint: bool) -> void:
	if sledding >= 0 and sleds != null:   # T456: auf dem Schlitten ersetzt der Fahrschritt alles (kein Fallschaden, kein Sprint)
		_step_sled(delta, move)
		return
	if _fall_top == -INF or (_fall_last != Vector3.INF and position.distance_to(_fall_last) > FALL_TELEPORT_M):
		_fall_top = position.y
	if caves != null:
		caves.tick(position)
	var air_before := _fall_free() and not on_ground and not swimming
	var y_before := position.y
	# T400: nur zu Fuss und schwimmend wird gerannt; im Sattel, Boot, Flug und im Sitzen ruht man.
	var on_foot := not gliding and riding_pony < 0 and riding < 0 and sitting_on < 0
	if stamina != null:
		sprint = stamina.gate(sprint, on_foot and move != Vector2.ZERO and on_ladder < 0 and not scoping and not shielding and (swimming or not in_water))
	var from := position
	_jumped = false
	_step_move(delta, move, jump, sprint)
	if leash != null and leash.hold(self):   # T432: Fischernetz im Wasser haelt an der Leine (weich gestoppt)
		velocity.x = 0.0
		velocity.z = 0.0
	if stamina != null:
		_spend_stamina(delta, from, on_foot, move, sprint)
	if dive_t >= 0.0:
		if _fall_free():
			_step_dive(delta)
		else:
			dive_t = -1.0
	elif air_before and _fall_free():
		_check_water_entry(y_before)
		if dive_t >= 0.0:
			_step_dive(0.0)
	if not _fall_free() or swimming or in_water or dive_t >= 0.0:
		_fall_top = position.y
	elif on_ground:
		if air_before:
			fall_last_h = _fall_top - position.y
			var q := fall_damage_of(fall_last_h)
			if q > 0:
				fall_damage.emit(q, fall_last_h)
		_fall_top = position.y
	else:
		_fall_top = maxf(_fall_top, position.y)
	_fall_last = position

## T400: Verbrauch aus dem, was der Schritt wirklich bewegt hat - gegen die Wand rennen kostet nichts.
func _spend_stamina(delta: float, from: Vector3, on_foot: bool, move: Vector2, sprint: bool) -> void:
	var moved := Vector2(position.x - from.x, position.z - from.z).length() > 0.001
	var cost := 0.0
	if on_ladder >= 0:
		if absf(position.y - from.y) > 0.001:
			cost = Stamina.CLIMB_COST
	elif on_foot and moved:
		if climbing:
			cost = Stamina.CLIMB_COST
		elif sprint:
			cost = Stamina.SWIM_COST if swimming else Stamina.SPRINT_COST
	stamina.advance(delta, cost, _jumped, on_foot and on_ladder < 0 and move != Vector2.ZERO, in_water)

func _step_move(delta: float, move: Vector2, jump: bool, sprint: bool) -> void:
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
	_ladder_note_t = maxf(0.0, _ladder_note_t - delta)
	_steep_note_t = maxf(0.0, _steep_note_t - delta)
	if _step_ladder(delta, move, jump):   # T216
		return
	var speed := SPRINT_SPEED if sprint else WALK_SPEED
	if swimming:
		speed = SWIM_SPRINT_SPEED if sprint else SWIM_SPEED
	elif in_water:
		speed = WALK_SPEED * WADE_FACTOR
	if sprint and (swimming or not in_water):
		speed *= cold_x   # T401
	if shielding and not swimming:
		speed = minf(speed, SHIELD_SPEED)   # T149: gleichmaessig 2,0 m/s, kein Schrittrhythmus
	elif not on_ice:   # T175: auf dem Eis gleitet man, kein Schrittrhythmus
		speed *= _gait_factor(delta, move, sprint)
	if chill_t > 0.0:
		chill_t = maxf(chill_t - delta, 0.0)
		speed *= chill_x   # T306: vom Nord-Gegner getroffen - langsamer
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
			_jumped = true
		velocity.y -= GRAVITY * delta
	var hv := Vector2(velocity.x, velocity.z)
	if _stair_lag > 0.02 and hv.length() > STAIR_WALK:
		hv = hv.normalized() * STAIR_WALK   # T184: beim Hinuntergehen der Treppe folgen (sonst laeuft man ueber das Loch hinweg auf die Decke gegenueber)
	_move_horizontal(hv * delta)
	_push_out_of_trees()
	_push_out_of_pieces()
	_push_out_of_ruins()
	_push_out_of_caves()
	var y_before := position.y
	position.y += velocity.y * delta
	# Boden = Höhenkarte: nie darunter, Aufprall nullt die Fallgeschwindigkeit.
	var floor_y := _ground(position.x, position.z)
	if not swimming:
		on_ground = position.y <= floor_y + 0.001
		# Bergab am Boden bleiben (Bodenhaftung), sonst hebt man an steilen Flanken ab.
		if was_grounded and not jumped:
			# T184: ueber einer Treppe (auch durch ein Treppenloch) nicht abrasten/fallen, sondern hinuntergehen: hoechstens STAIR_DESCENT m/s und
			# STAIR_STEP_MAX m je Bild; man bleibt "am Boden" (keine Fallgeschwindigkeit). Ohne Treppe darunter wie bisher.
			_stair_lag = 0.0
			var drop := y_before - floor_y
			var stairs := drop > 0.02 and builder != null and builder.stairs_under(position.x, position.z, y_before, BODY_RADIUS + STAIR_GAP)
			if drop > GROUND_SNAP_MAX and not stairs:
				on_ground = false   # T220: Kante (Decke, Dach, Vorsprung) - fallen mit der Schwerkraft statt in einem Bild aufs Gelaende gesetzt zu werden
			else:
				position.y = floor_y
				on_ground = true
				if stairs:
					position.y = maxf(floor_y, y_before - minf(STAIR_DESCENT * delta, STAIR_STEP_MAX))
					_stair_lag = position.y - floor_y
	if position.y < floor_y:
		position.y = floor_y
	if caves != null and caves.inside:   # T418: Decke des Gangs
		var ceil_y := caves.ceiling_at(position.x, position.z) - 0.1 - eye_height
		if position.y > ceil_y and ceil_y > floor_y:
			position.y = ceil_y
			velocity.y = minf(velocity.y, 0.0)
	if on_ground and velocity.y < 0.0:
		velocity.y = 0.0
	rotation.y = yaw

func _ladder_note(text: String) -> void:
	if _ladder_note_t <= 0.0 or text != _ladder_note_last:   # gedrosselt wird nur dieselbe Meldung
		notice.emit(text)
		_ladder_note_t = 1.5
		_ladder_note_last = text

## T216: Klettern. Gibt true zurueck, solange man an der Leiter haengt (dann laeuft keine normale Bewegung, keine Schwerkraft).
func _step_ladder(delta: float, move: Vector2, jump: bool) -> bool:
	if builder == null:
		return false
	var lad := {}
	if on_ladder < 0:
		if absf(move.y) < 0.5 or ui_blocked:
			return false
		var up := move.y > 0.0
		lad = builder.ladder_at(position, BODY_RADIUS + (LADDER_REACH if up else LADDER_TOP_REACH))
		if lad.is_empty():
			return false
		var at_top: bool = position.y >= float(lad["top"]) - 0.3
		if up == at_top:
			return false   # oben W / unten S: normal weitergehen
		if in_water or swimming:
			_ladder_note("Im Wasser kein Klettern")
			return false
		if not on_ground:
			_ladder_note("In der Luft kein Klettern")
			return false
		if bow != null and bool(bow.get("drawing")):
			_ladder_note("Erst den Bogen wegstecken")
			return false
		var n: Vector2 = lad["normal"]
		_ladder_side = float(lad["side"])
		if not up:   # von oben: auf der Seite einsteigen, auf der unter der Oberkante kein Boden ist (Deckenoeffnung)
			for sd in [_ladder_side, -_ladder_side]:
				var c: Vector2 = Vector2(lad["pos"].x, lad["pos"].z) + n * sd * LADDER_GAP
				if builder.surface_at(c.x, c.y, position.y + 0.1) < float(lad["top"]) - 0.5:
					_ladder_side = sd
					break
		var c2: Vector2 = Vector2(lad["pos"].x, lad["pos"].z) + n * _ladder_side * LADDER_GAP
		var along := Vector2(n.y, -n.x)
		var off := clampf((Vector2(position.x, position.z) - Vector2(lad["pos"].x, lad["pos"].z)).dot(along), -0.15, 0.15)
		c2 += along * off
		position.x = c2.x
		position.z = c2.y
		on_ladder = int(lad["uid"])
	else:
		lad = builder.ladder_by_uid(on_ladder)
		if lad.is_empty():
			on_ladder = -1
			return false
	velocity = Vector3.ZERO
	if jump:   # loslassen: ab hier faellt man wie sonst
		on_ladder = -1
		on_ground = false
		return false
	var dir := 0.0 if ui_blocked else signf(move.y) * float(absf(move.y) >= 0.5)
	position.y += dir * LADDER_SPEED * delta
	var top: float = lad["top"]
	if position.y >= top:
		position.y = top
		if dir > 0.0 and _ladder_exit_top(lad):
			return true
	var floor_y := _ground(position.x, position.z)
	if dir < 0.0 and position.y <= floor_y + 0.001:
		position.y = floor_y   # unten angekommen
		on_ladder = -1
		on_ground = true
		return true
	on_ground = false
	rotation.y = yaw
	return true

## T216: oben angekommen - auf den Boden neben der Leiter (in Blickrichtung zuerst), dessen Oberkante hoechstens 0,1 m unter / 0,3 m ueber der Leiteroberkante liegt.
func _ladder_exit_top(lad: Dictionary) -> bool:
	var top: float = lad["top"]
	var base := Vector2(lad["pos"].x, lad["pos"].z)
	var n: Vector2 = lad["normal"]
	var look := Vector2(-sin(yaw), -cos(yaw))
	var dirs: Array[Vector2] = [n, -n, Vector2(n.y, -n.x), Vector2(-n.y, n.x)]
	dirs.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.dot(look) > b.dot(look))
	for d in dirs:
		for dist in [0.45, 0.65, 0.85]:
			var q: Vector2 = base + d * dist
			var s := builder.surface_at(q.x, q.y, top + 0.3)
			if s >= top - 0.1 and s <= top + 0.3 and builder.push_out(q, s, BODY_RADIUS, EYE_HEIGHT - 0.2, STEP_UP).distance_to(q) < 0.01:
				position = Vector3(q.x, s, q.y)
				on_ladder = -1
				on_ground = true
				velocity = Vector3.ZERO
				return true
	return false

## Rhythmus nur beim Vorwärtslaufen; Stillstand und Rückwärts bleiben gleichmässig.
## Die Phase läuft nur dann weiter, daher kein Sprung beim Anhalten/Losgehen.
## T306: Frost - fuer `s` Sekunden nur `x` des Tempos (ein neuer Treffer setzt die Zeit neu, stapelt nicht).
func chill(x: float, s: float) -> void:
	chill_x = x
	chill_t = s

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
	if caves != null and caves.inside:
		return caves.floor_at(x, z)   # T418: im Gang gilt der Gangboden, das Gelaende liegt darueber
	var t := maxf(_surf(x, z), terrain.ice_at(x, z))   # T175: Eis traegt; T538: ueber einer Bodenplatte ist das Gelaende weg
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

## T418: Hoehle: Zustand drinnen/draussen nachfuehren, im Gang an die Waende begrenzen.
func _push_out_of_caves() -> void:
	if caves == null or caves.caves.is_empty():
		return
	var q := caves.resolve(position)
	position.x = q.x
	position.z = q.z

## Begehbares Gelaende: Gangboden in der Hoehle, sonst Hoehenkarte ohne das, was Bodenplatten am Hang ausschneiden (T538).
func _surf(x: float, z: float) -> float:
	if caves != null and caves.inside:
		return caves.floor_at(x, z)
	return builder.ground_at(x, z) if builder != null else terrain.height_at(x, z)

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
	var gear_would_help := false   # T366: gesperrt, aber die Kletterausruestung (bis 65 Grad) kaeme hinauf
	for cand: Vector2 in [d, Vector2(d.x, 0.0), Vector2(0.0, d.y)]:
		var len := cand.length()
		if len < 1e-6:
			continue
		var nx := position.x + cand.x
		var nz := position.z + cand.y
		var on_floor := builder != null and builder.surface_at(nx, nz, position.y + STEP_UP) >= _surf(nx, nz)
		var rise := _surf(nx, nz) - position.y
		if not on_floor and rise > 0.0 and rise <= STEP_UP and builder != null and builder.cut_top(position.x, position.z) < INF:
			on_floor = true   # T538: aus dem Ausschnitt einer Platte eine Stufe hinauf aufs Gelaende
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
		gear_would_help = gear_would_help or (not can_climb and not in_water and not swimming and rise <= CLIMB_MAX_SLOPE * len + 0.001)
	if gear_would_help and _steep_note_t <= 0.0:
		_steep_note_t = STEEP_NOTE_S
		notice.emit("Zu steil - mit %s moeglich" % HandTool.TOOLS[&"climbing"]["name"])

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			glide_look = event.pressed   # T217: rechte Taste halten = im Flug nur schauen
		if event.pressed:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var sens := MOUSE_SENS * camera.fov / 70.0   # T138: gezoomt dreht die Maus entsprechend weniger
		if gliding and not glide_look:
			# T225: im Flug ohne Taste lenkt nur die waagerechte Bewegung (T217), die senkrechte neigt den Blick wie am Boden
			glide_steer_mouse(event.relative.x)
		else:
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
