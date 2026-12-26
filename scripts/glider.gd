class_name Glider
extends Node
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## T140: Flugdrachen. Gepaeckstueck `drachen` (Rezept `glider`). E startet nur, wenn es in Flugrichtung abwaerts geht (T212, can_start); sonst TOO_FLAT.
## Der Flug selbst ist PlayerController._step_glide. Hier: Start, Windabdrift aus dem Wettersystem, Gleitzahl mit Windstein (T139), Landung / Wasser / Absturz,
## liegengebliebene Drachen (Pois.glider_drops, im Spielstand) und E zum Wiederaufnehmen.

signal crashed
signal notice(text: String)

const ITEM := &"drachen"
const MIN_HEIGHT := 8.0        ## Hoehe ueber der Umgebung (Messgroesse der Pruefungen; seit T212 KEINE Startfreigabe mehr - es zaehlt nur das Gefaelle in Flugrichtung)
const RING_R := 30.0
const WIND_DRIFT := 3.0        ## m/s Abdrift bei Windstaerke 1,0 (Stufe 3)
const PICK_R := 3.0             ## T173: Shift+E nimmt einen liegenden Drachen bis 3 m auf
const PLACE_AHEAD := 1.5        ## T173: Auslegen aus dem Gepaeck: so weit vor dem Spieler
const START_RUN := 25.0        ## T212: Gefaelle in Flugrichtung ueber so viele Meter ...
const START_DROP := 4.0        ## T212: ... mindestens so tief, sonst "Hang zu flach in Flugrichtung"
const START_LIFT := 1.5        ## T212: Start so hoch ueber dem Gelaende (vorher 0: der erste Flugschritt landete schon)
const WATER_SINK := 0.10        ## T414: ein im Wasser liegender Drachen sitzt so tief unter der Wasserflaeche
const START_GRACE := 0.6       ## T212: so lange (s) nach dem Start keine Landung, damit der Flug in Fahrt kommt
const TOO_FLAT := "Hang zu flach in Flugrichtung"

var player: PlayerController
var inventory: Inventory
var weather: Weather
var terrain: HeightField
var pois: Pois
var aim_blocked := false        ## von aussen: E gehoert gerade etwas anderem
var blocked := false
var _drops: Array[Node3D] = []
var _label: Label

func setup(layer: CanvasLayer) -> void:
	player.glide_ended.connect(_on_ended)
	_label = Label.new()
	_label.name = "GlideInfo"
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(20, 560)
	_label.visible = false
	layer.add_child(_label)
	for g in pois.glider_drops:
		_spawn_drop(g)

## Hoehe des Gelaendes unter p ueber dem niedrigsten Gelaende im Ring RING_R (12 Proben): "ueber der Umgebung".
func height_over_surroundings(p: Vector3) -> float:
	var here := terrain.height_at(p.x, p.z)
	var low := here
	for k in 12:
		var a := TAU * k / 12.0
		low = minf(low, terrain.height_at(p.x + cos(a) * RING_R, p.z + sin(a) * RING_R))
	return here - low

## T212: Gefaelle (m) von p ueber START_RUN m in Flugrichtung `heading` (wie yaw: 0 = -Z): Gelaende hier minus Gelaende dort.
func drop_ahead(p: Vector3, heading: float) -> float:
	var fwd := Vector2(-sin(heading), -cos(heading)) * START_RUN
	return terrain.height_at(p.x, p.z) - terrain.height_at(p.x + fwd.x, p.z + fwd.y)

## T212: Start nur, wenn es in Flugrichtung abwaerts geht (>= START_DROP m auf START_RUN m). Die Hoehe ueber der Umgebung zaehlt NICHT: auf einer Kuppe
## (23 m ueber der Umgebung) startete man sonst auch bergauf und lag nach der Startphase wieder am Boden (4 von 8 Richtungen, 0,617 s).
func can_start(p: Vector3, heading: float) -> bool:
	return drop_ahead(p, heading) >= START_DROP

const FLY_HINT := "Flug: Maus oder A/D kurven, W/S Tempo, Maus hoch/runter schaut, rechte Maustaste schaut frei"   # T225

## T207: E am ausgelegten (liegenden) Drachen startet - wie beim Boot: erst aus dem Gepaeck auslegen, dann los. Kein Start mehr aus dem Gepaeck.
## Naechster liegender Drache in PICK_R; gibt true, wenn E verbraucht wurde.
func try_start() -> bool:
	if player == null or player.gliding or player.riding >= 0 or player.riding_pony >= 0 or bool(player.get("swimming")):
		return false
	var p := player.global_position
	for i in _drops.size():
		var d := _drops[i]
		if Vector2(d.position.x - p.x, d.position.z - p.z).length() <= PICK_R and absf(d.position.y - p.y) <= 3.0:
			return start_from(i)
	return false

## T207: vom liegenden Drachen i starten, in Blickrichtung des Spielers. Zu flach: TOO_FLAT, er bleibt liegen.
## T212: START_LIFT ueber dem Gelaende und START_GRACE ohne Landung - vorher stand der Spieler auf dem Boden und landete im ersten Flugschritt (0,017 s / 0,20 m).
func start_from(i: int) -> bool:
	if i < 0 or i >= _drops.size():
		return false
	var at := _drops[i].position
	if in_water(at):   # T414: kein Start aus dem Wasser (der Drachen bleibt liegen)
		notice.emit("Kein Start aus dem Wasser - Shift+E nimmt ihn auf")
		return true
	if not can_start(at, player.yaw):
		notice.emit(TOO_FLAT)
		return true
	_drops[i].queue_free()
	_drops.remove_at(i)
	pois.glider_drops.remove_at(i)
	player.position = Vector3(at.x, terrain.height_at(at.x, at.z) + START_LIFT, at.z)
	player.start_glide(START_GRACE)
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED   # T217: die Maus steuert sofort, ohne vorherigen Klick (nach Esc blieb sie sonst frei)
	notice.emit(FLY_HINT)
	return true

## E: einen liegengebliebenen Drachen in Reichweite aufnehmen.
func try_pick(p: Vector3) -> bool:
	if inventory.count(ITEM) > 0:
		return false
	for i in _drops.size():
		var d := _drops[i]
		if Vector2(d.position.x - p.x, d.position.z - p.z).length() <= PICK_R and absf(d.position.y - p.y) <= 3.0:
			inventory.items[ITEM] = 1
			d.queue_free()
			_drops.remove_at(i)
			pois.glider_drops.remove_at(i)
			notice.emit("Drachen aufgenommen")
			return true
	return false

func _on_ended(kind: StringName, pos: Vector3) -> void:
	pois.glider_drops.append(pos)
	_spawn_drop(pos)
	match kind:
		&"landed":
			notice.emit("Gelandet - Shift+E nimmt den Drachen auf")
		&"water":
			notice.emit("Im Wasser gelandet - Shift+E nimmt den Drachen auf")
		&"crashed":
			notice.emit("Absturz!")
			crashed.emit()

## T510: Spielstand im Flug: der Spieler steht am Boden unter sich, der Drachen liegt daneben. Der laufende Flug bleibt unberuehrt.
func ground_save(d: Dictionary) -> void:
	if not player.gliding:
		return
	var p := player.position
	var y := terrain.height_at(p.x, p.z)
	(d["poi"]["gliders"] as Array).append([snappedf(p.x, 0.01), snappedf(y, 0.01), snappedf(p.z, 0.01), snappedf(player.yaw, 0.001)])
	d["player"]["pos"] = [p.x, maxf(y, terrain.water_surface_at(p.x, p.z) - WATER_SINK), p.z]

## T506: Der Spieler verlaesst den Flug ohne Landung (Ohnmacht): der Drachen liegt danach unter der Stelle am Boden.
func abandon() -> void:
	player.gliding = false
	var p := Vector3(player.position.x, terrain.height_at(player.position.x, player.position.z), player.position.z)
	pois.glider_drops.append(p)
	_spawn_drop(p)

## T174: liegende Drachen neu aus pois.glider_drops (Segmentwechsel: die des alten Segments verschwinden, die des neuen erscheinen).
func respawn_drops() -> void:
	for d in _drops:
		d.queue_free()
	_drops.clear()
	for g in pois.glider_drops:
		_spawn_drop(g)

func _spawn_drop(pos: Vector3) -> void:
	var n := drop_node()
	n.name = "GliderDrop"
	n.position = pos
	if in_water(pos):   # T414: im Wasser schwimmt der Drachen oben (Wasserstand - 0,10 m): sinkt nicht, treibt nicht
		n.position.y = terrain.water_surface_at(pos.x, pos.z) - WATER_SINK
	n.rotation.y = pois.glider_yaw_of(pos) if pois != null else 0.0   # T226: gebaute Drachen liegen mit der Nase vom Spieler weg
	add_child(n)
	_drops.append(n)

## Liegender Drachen (T170: auf dem Steuerbuegel abgestellt). T226: derselbe Knoten ist der Bau-Geist (tint mit Alpha < 1: halbdurchsichtig einfarbig).
static func drop_node(tint := Color(0, 0, 0, 0)) -> Node3D:
	var n := Node3D.new()
	var m := build_model()
	m.position = Vector3(0, BAR_DROP + 0.04, 0)
	n.add_child(m)
	if tint.a > 0.0:
		var gm := StandardMaterial3D.new()
		gm.albedo_color = tint
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		gm.cull_mode = BaseMaterial3D.CULL_DISABLED
		gm.roughness = 0.9
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = gm
	return n

# ---------------------------------------------------------------- T226: nach dem Bau liegt der Drachen vor dem Spieler

const BUILD_AHEAD := 2.0   ## T226: so weit vor dem Spieler (<= 3 m) liegt der frisch gebaute Drachen
const BUILD_NEAR_R := 30.0   ## T226: liegt schon einer so nah, wird kein zweiter gebaut ("nur einer")
const BUILT_MSG := "Flugdrachen liegt vor dir — Shift+E nimmt ihn auf"

## Wohin ein gebauter Drachen kaeme: {pos, yaw} oder {msg} (Grund der Ablehnung). Nase vom Spieler weg (yaw = Blickrichtung).
func build_spot() -> Dictionary:
	if player == null or terrain == null:
		return {"msg": "Kein Platz"}
	var p := player.global_position
	if inventory != null and inventory.count(ITEM) > 0:
		return {"msg": "Du hast schon einen Flugdrachen"}
	for d in _drops:
		if Vector2(d.position.x - p.x, d.position.z - p.z).length() <= BUILD_NEAR_R:
			return {"msg": "Du hast schon einen Flugdrachen"}
	var fwd := Vector2(-sin(player.yaw), -cos(player.yaw))
	var x := p.x + fwd.x * BUILD_AHEAD
	var z := p.z + fwd.y * BUILD_AHEAD
	if terrain.above_water_at(x, z) < 0.05:
		return {"msg": "Hier nicht auslegbar"}
	return {"pos": Vector3(x, terrain.height_at(x, z), z), "yaw": player.yaw}

## Der Bau ist bezahlt: Drachen sichtbar ablegen (nicht ins Gepaeck), Meldung.
func place_built(pos: Vector3, yaw: float) -> void:
	pois.glider_drops.append(pos)
	if yaw != 0.0:
		pois.glider_yaw[pos] = yaw
	_spawn_drop(pos)
	notice.emit(BUILT_MSG)

# ---------------------------------------------------------------- T170: Deltafluegel

## Masse (Aufsicht, Spitze vorn = -Z): Laenge LEN von der Nase bis zum Kielende, Spannweite SPAN an den Fluegelspitzen. Die Spitzen liegen TIP_BACK der Laenge
## vor dem Kielende, dazwischen die gerade Hinterkante; dahinter traegt der Kiel die Seitenflosse. Je Seite drei Segelflaechen (zwei Knicklinien, nach oben
## gewoelbt), Vorderkante dunkler als der Saum. Steuerbuegel als Trapez unter dem Segel (Grundstange BAR_DROP tiefer), Haltegriff.
const SPAN := 3.2
const LEN := 2.4
const TIP_BACK := 0.2
const BAR_DROP := 1.3
const ROLL_MAX_DEG := 12.0
const FLUTTER_DEG := 2.0
const SAIL_A := Color(0.93, 0.89, 0.78)   ## Saum (hell)
const SAIL_B := Color(0.86, 0.80, 0.66)   ## Mitte
const SAIL_C := Color(0.78, 0.70, 0.55)   ## an der Vorderkante (etwas dunkler)
const WOOD := Color(0.32, 0.22, 0.13)

static func nose() -> Vector3:
	return Vector3(0, 0, -LEN * 0.5)

static func tip(side: float) -> Vector3:
	return Vector3(side * SPAN * 0.5, 0.03, LEN * 0.5 - TIP_BACK * LEN)

## Segelflaechen einer Seite: Dreiecke von der Nase zu Punkten der Hinterkante (Kiel, Knick 1, Knick 2, Spitze), Knicke angehoben (Woelbung).
static func sail_points(side: float) -> Array:
	var te_z := LEN * 0.5 - TIP_BACK * LEN
	return [Vector3(0, 0, te_z), Vector3(side * SPAN / 6.0, 0.22, te_z), Vector3(side * SPAN / 3.0, 0.20, te_z), tip(side)]

static func build_model() -> Node3D:
	var root := Node3D.new()
	root.name = "DeltaWing"
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cols := [SAIL_A, SAIL_B, SAIL_C]
	for side in [-1.0, 1.0]:
		var pts: Array = sail_points(side)
		for k in 3:
			var a: Vector3 = nose()
			var b: Vector3 = pts[k]
			var c: Vector3 = pts[k + 1]
			var n: Vector3 = (c - a).cross(b - a).normalized()
			if n.y < 0.0:   # Vorderseite nach oben (Godot: (c - a) x (b - a) zeigt nach aussen), sonst beleuchtet es die Rueckseite
				var t := b
				b = c
				c = t
				n = -n
			st.set_color(cols[k] if side > 0.0 else cols[k])
			st.set_normal(n)
			st.add_vertex(a)
			st.add_vertex(b)
			st.add_vertex(c)
	# Seitenflosse (kleines Dreieck hinten oben)
	st.set_color(SAIL_C)
	st.set_normal(Vector3.RIGHT)
	st.add_vertex(Vector3(0, 0.02, LEN * 0.5 - 0.42))
	st.add_vertex(Vector3(0, 0.46, LEN * 0.5 - 0.05))
	st.add_vertex(Vector3(0, 0.02, LEN * 0.5))
	var sail := MeshInstance3D.new()
	sail.name = "Sail"
	sail.mesh = st.commit()
	var sm := StandardMaterial3D.new()
	sm.vertex_color_use_as_albedo = true
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED   # von unten sichtbar, kein Loch
	sm.roughness = 0.9
	sail.material_override = sm
	root.add_child(sail)
	# Kiel, Holme an der Vorderkante, Querholm
	_stick(root, nose() + Vector3(0, -0.02, -0.04), Vector3(0, -0.02, LEN * 0.5), 0.05, WOOD)
	for side in [-1.0, 1.0]:
		_stick(root, nose() + Vector3(0, 0.01, 0), tip(side) + Vector3(0, 0.01, 0), 0.045, WOOD)
	var cz := -0.05
	_stick(root, Vector3(-SPAN * 0.32, 0.06, cz + 0.3), Vector3(SPAN * 0.32, 0.06, cz + 0.3), 0.035, WOOD)
	# Steuerbuegel (Trapez) unter dem Segel, mit Griff
	var apex := Vector3(0, -0.04, cz)
	var bl := Vector3(-0.62, -BAR_DROP, cz - 0.35)
	var br := Vector3(0.62, -BAR_DROP, cz - 0.35)
	_stick(root, apex, bl, 0.035, WOOD.lightened(0.15))
	_stick(root, apex, br, 0.035, WOOD.lightened(0.15))
	_stick(root, bl, br, 0.04, WOOD.lightened(0.15))
	_stick(root, Vector3(-0.18, -BAR_DROP, cz - 0.35), Vector3(0.18, -BAR_DROP, cz - 0.35), 0.06, Color(0.15, 0.15, 0.17))   # Haltegriff
	return root

## Stab von a nach b (Kaestchen, Kantenlaenge w) als Kind von parent.
static func _stick(parent: Node3D, a: Vector3, b: Vector3, w: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w, w, (b - a).length())
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.85
	mi.material_override = m
	parent.add_child(mi)
	mi.position = (a + b) * 0.5
	var d := (b - a).normalized()
	mi.basis = Basis.looking_at(d, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)

var _flight: Node3D   ## T170: Drachen ueber dem Spieler im Flug
var _last_heading := 0.0
var _roll := 0.0
var _t := 0.0

## T170: Flugmodell nachfuehren: ueber dem Spieler, Kiel in Flugrichtung, Rollen mit der Kurve (bis ROLL_MAX_DEG), Spitzen federn (FLUTTER_DEG).
func _update_flight_model(delta: float) -> void:
	if _flight == null:
		_flight = build_model()
		_flight.name = "FlightWing"
		add_child(_flight)
	_flight.visible = player.gliding
	if not player.gliding:
		_last_heading = player.glide_heading
		_roll = 0.0
		return
	_t += delta
	var rate := angle_difference(_last_heading, player.glide_heading) / maxf(delta, 1e-4)
	_last_heading = player.glide_heading
	var max_rate := GLIDE_TURN_RATE_REF
	var target := clampf(rate / max_rate, -1.0, 1.0) * deg_to_rad(ROLL_MAX_DEG)
	_roll = move_toward(_roll, target, deg_to_rad(40.0) * delta)
	var flutter := sin(_t * 5.0) * deg_to_rad(FLUTTER_DEG)
	_flight.global_position = player.global_position + Vector3(0, BAR_DROP + 1.0, 0)
	_flight.rotation = Vector3(flutter * 0.5, player.glide_heading, _roll + flutter)

## Kurvenrate (rad/s), bei der der Drachen voll rollt: Tempo / Kurvenradius des Spielers.
const GLIDE_TURN_RATE_REF := PlayerController.GLIDE_SPEED / PlayerController.GLIDE_TURN_R   ## volle Kurve (12 m/s auf 40 m Radius = 0,3 rad/s) = volles Rollen

func _process(_delta: float) -> void:
	if player == null:
		return
	_update_flight_model(_delta)
	if player.gliding:
		# Windabdrift und Gleitzahl (Windstein 1,5x) laufend setzen
		var drift := (weather.wind_dir if weather != null else Weather.CLOUD_DIR.normalized()) * WIND_DRIFT * (weather.wind if weather != null else 0.0)   # T177: eine Quelle
		player.glide_wind = drift
		player.glide_sink_factor = 1.0 / WindGauge.glide_factor(inventory)
		_label.visible = true
		_label.text = "Drachen  %.0f m/s   sinkt %.1f m/s   Hoehe %.0f m" % [player.glide_speed, player.glide_sink, player.position.y - terrain.height_at(player.position.x, player.position.z)]
	else:
		player.glide_wind = Vector2.ZERO
		_label.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if mediated or player == null or blocked or player.ui_blocked:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		# eigenstaendig (ohne Vermittler): T173 Shift+E nimmt auf, E startet am liegenden Drachen (T207)
		var done := try_pick(player.global_position) if (event as InputEventKey).shift_pressed else (not aim_blocked and try_start())
		if done:
			get_viewport().set_input_as_handled()

## T171/T173/T207: Angebote fuer den Vermittler, nur am liegenden Drachen in PICK_R: Shift+E "Drachen aufnehmen", E "Losfliegen" (zu flach: Meldung beim
## Druecken). Nicht im Sattel, nicht im Flug. Mit dem Drachen im Gepaeck gibt es KEIN Angebot (kein Dauerhinweis).
## T414: Aufnehmen geht auch schwimmend (ein im Wasser gelandeter Drachen ist nur schwimmend erreichbar); Losfliegen nie aus dem Wasser
## (Spieler schwimmt oder der Drachen liegt im Wasser): kein Start ohne Anlauf.
func offers() -> Array:
	if player == null or player.gliding or player.riding >= 0 or player.riding_pony >= 0:
		return []
	var swim := bool(player.get("swimming"))
	var out := []
	for i in _drops.size():
		out.append({"text": "Drachen aufnehmen", "key": &"shift_e", "pos": _drops[i].position, "reach": PICK_R, "target": "glider%d" % i, "act": pick_index.bind(i)})
		if not swim and not in_water(_drops[i].position):
			out.append({"text": "Losfliegen", "key": &"e", "pos": _drops[i].position, "reach": PICK_R, "target": "glider%d" % i, "act": start_from.bind(i)})
	return out

## T414: liegt (oder landet) etwas an dieser Stelle im Wasser? Gleiches Mass wie die Wasserlandung des Spielers (Wasserflaeche > Grund + 0,3 m).
func in_water(p: Vector3) -> bool:
	return terrain != null and terrain.water_surface_at(p.x, p.z) > terrain.height_at(p.x, p.z) + 0.3

## T173: liegenden Drachen i aufnehmen (Shift+E).
func pick_index(i: int) -> bool:
	if i < 0 or i >= _drops.size():
		return false
	if inventory.count(ITEM) > 0:
		notice.emit("Du hast schon einen Flugdrachen")
		return false
	inventory.items[ITEM] = 1
	_drops[i].queue_free()
	_drops.remove_at(i)
	pois.glider_drops.remove_at(i)
	notice.emit("Drachen aufgenommen (Tab: Gepaeck - Auslegen)")
	return true

## T173: Drachen aus dem Gepaeck 1,5 m vor dem Spieler auslegen (Tab-Menue). Nur nicht im Wasser.
## T217: keine Hanggrenze mehr (vorher 25 Grad) - gestartet wird gerade am Hang; ob es reicht, entscheidet can_start beim Start.
func place_carried() -> bool:
	if player == null or inventory.count(ITEM) <= 0 or player.gliding:
		return false
	var fwd := Vector2(-sin(player.yaw), -cos(player.yaw))
	var x := player.global_position.x + fwd.x * PLACE_AHEAD
	var z := player.global_position.z + fwd.y * PLACE_AHEAD
	if terrain.above_water_at(x, z) < 0.05:
		notice.emit("Hier nicht auslegbar")
		return false
	var pos := Vector3(x, terrain.height_at(x, z), z)
	inventory.items[ITEM] = inventory.count(ITEM) - 1   # T510: genau einen (Esel und Haendler koennen einen zweiten bringen)
	pois.glider_drops.append(pos)
	_spawn_drop(pos)
	notice.emit("Drachen ausgelegt (Shift+E nimmt ihn wieder auf)")
	return true
