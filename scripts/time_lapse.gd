class_name TimeLapse
extends Node

## T230: Zeitraffer auf offener See. X im Boot schaltet FACTOR (3x): kein Engine.time_scale, sondern FACTOR echte Schritte je Bild - der Spieler
## (Boot, auch mit Autopilot T229) bekommt in _physics_process FACTOR - 1 zusaetzliche Schritte, Tageszeit, Wetter, Kreaturen und Wasser (Zisternen)
## in _process ebenso; gerendert wird einmal. So springt nichts durch Wellen oder Gegner, alles laeuft dieselben kleinen Schritte.
## Nur allein (Hub verbunden: "Im Koop kein Zeitraffer") und nur auf offener See: kein Land naeher als LAND_R, kein Mitspieler naeher als PLAYER_R,
## keine (wache) Kreatur naeher als CREATURE_R, kein Schaden (Herzen sinken). Geprueft in JEDEM Physikschritt, vor den Zusatzschritten: Abbruch auf 1x
## in einem Schritt (1/60 s), Hinweis mit Grund. Jede Taste (ausser der Wiederholung einer gehaltenen) und jeder Mausklick bricht ebenfalls ab.
## Anzeige "3× — offene See" klein am Rand, verschwindet HIDE_AFTER s nach dem Abbruch.
const FACTOR := 3
const LAND_R := 80.0
const PLAYER_R := 100.0
const CREATURE_R := 40.0
const HIDE_AFTER := 1.0
const LABEL_TEXT := "3× — offene See"
const COOP_MSG := "Im Koop kein Zeitraffer"
const BOAT_MSG := "Zeitraffer nur im Boot auf offener See"

var world: Node
var factor := 1
var game_t := 0.0        ## Spielzeit seit dem Start (s, alle Schritte) - Pruefstand
var frame_t := 0.0       ## Bildzeit seit dem Start (s) - Pruefstand
var last_reason := ""
var _q0 := 0             ## Herzviertel beim Einschalten
var _hide_t := 0.0
var label: Label

func _init() -> void:
	name = "TimeLapse"
	process_priority = 100            # nach allen anderen: die Zusatzschritte folgen dem normalen Schritt
	process_physics_priority = 100

func setup(w: Node, hud: CanvasLayer) -> void:
	world = w
	label = Label.new()
	label.name = "TimeLapseLabel"
	label.text = LABEL_TEXT
	label.add_theme_font_size_override("font_size", 16)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 4)
	label.position = Vector2(24.0, w.get_viewport().get_visible_rect().size.y - 48.0)   # klein unten links
	label.visible = false
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if hud != null:
		hud.add_child(label)

func active() -> bool:
	return factor > 1

func _player() -> PlayerController:
	return world.player if world != null else null

func _flash(msg: String) -> void:
	if world != null and world.ui != null:
		world.ui.flash(msg)

func coop() -> bool:
	return world != null and world.hub != null and world.hub.online

## Grund, warum hier kein Zeitraffer laufen darf ("" = offene See).
func violation() -> String:
	var p := _player()
	if p == null or p.riding < 0 or world.boats == null:
		return "nicht im Boot"
	if coop():
		return COOP_MSG
	var b: Dictionary = world.boats.by_uid(p.riding)
	if b.is_empty():
		return "nicht im Boot"
	var c := Vector2(b["pos"].x, b["pos"].z)
	if not world.boats.open_sea(c.x, c.y):
		return "keine offene See"
	if _land_near(c):
		return "Land naeher als %d m" % int(LAND_R)
	if world.remote != null:
		for id in world.remote.figures:
			var n: Node3D = world.remote.figures[id]["node"]
			if n.visible and Vector2(n.global_position.x - c.x, n.global_position.z - c.y).length() < PLAYER_R:
				return "Mitspieler naeher als %d m" % int(PLAYER_R)
	if world.creatures != null:
		for cr in world.creatures.list:
			if cr["state"] == &"dead" or cr["state"] == &"hidden":
				continue
			var q: Vector3 = cr["pos"]
			if Vector2(q.x - c.x, q.z - c.y).length() < CREATURE_R:
				return "Kreatur naeher als %d m" % int(CREATURE_R)
	if world.vitals != null and world.vitals.quarters < _q0:
		return "Schaden"
	return ""

## Land (Boden ueber dem Meeresspiegel) im Kreis LAND_R: Ringe alle 8 m, Punkte hoechstens 8 m auseinander.
func _land_near(c: Vector2) -> bool:
	var t: HeightField = world.terrain
	if t.height_at(c.x, c.y) > t.water_level:
		return true
	var r := 8.0
	while r <= LAND_R + 0.01:
		var n := maxi(8, int(ceil(TAU * r / 8.0)))
		for k in n:
			var a := TAU * k / n
			var x := c.x + cos(a) * r
			var z := c.y + sin(a) * r
			if t.height_at(x, z) > t.water_level:
				return true
		r += 8.0
	return false

## X: einschalten (wenn erlaubt) bzw. ausschalten.
func toggle() -> void:
	if active():
		stop("Taste")
		return
	if coop():
		_flash(COOP_MSG)
		return
	var p := _player()
	if p == null or p.riding < 0:
		_flash(BOAT_MSG)
		return
	_q0 = world.vitals.quarters if world.vitals != null else 0
	var why := violation()
	if why != "":
		_flash("Kein Zeitraffer — " + why)
		return
	factor = FACTOR
	game_t = 0.0
	frame_t = 0.0
	last_reason = ""
	label.visible = true
	_flash("Zeitraffer 3× — jede Taste beendet ihn")

func stop(reason: String) -> void:
	if not active():
		return
	factor = 1
	last_reason = reason
	_hide_t = HIDE_AFTER
	_flash("Zeitraffer aus — " + reason)

func _input(event: InputEvent) -> void:
	var p := _player()
	if p == null or p.ui_blocked:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_X:
			toggle()
			get_viewport().set_input_as_handled()
		elif active():
			stop("Taste")   # die Taste wirkt trotzdem (nicht verbraucht)
	elif event is InputEventMouseButton and event.pressed and active():
		stop("Taste")

func _physics_process(delta: float) -> void:
	if not active():
		return
	var why := violation()
	if why != "":
		stop(why)
		return
	var p := _player()
	for i in factor - 1:
		p.step(delta, p.read_move(), false, false)
	game_t += delta * factor
	frame_t += delta

func _process(delta: float) -> void:
	if not active():
		if label != null and label.visible:
			_hide_t -= delta
			if _hide_t <= 0.0:
				label.visible = false
		return
	for i in factor - 1:
		if world.time_of_day != null:
			world.time_of_day._process(delta)
		if world.weather != null:
			world.weather._process(delta)
		if world.creatures != null:
			world.creatures._process(delta)
		if world.water_skin != null:
			world.water_skin.advance(delta)
