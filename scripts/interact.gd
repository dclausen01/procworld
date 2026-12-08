class_name Interact
extends Node

## T171: Vermittler fuer "benutzen" (E / Shift+E). Jede Quelle meldet ihre Angebote ueber eine Funktion (`add_provider`), die eine Liste liefert:
##   {text, key: &"e" | &"shift_e", pos: Vector3 (Ort des Angebots; fehlt = Angebot ohne Ort), reach: float, act: Callable,
##    target: Variant (gleiches Ziel = ein Hinweis fuer E und Shift+E), force: bool (gewinnt immer, z. B. Absteigen im Sattel),
##    weak: bool (T191: verliert gegen jedes nicht schwache Angebot, z. B. Wasser am See gegen Boot/Ernten am Ufer)}
## Auswahl: nur Angebote in Reichweite (waagerecht vom Spieler) und im Blickfeld (waagerechter Winkel zur Blickrichtung der Kamera <= MAX_DEG; was weniger als
## UNDERFOOT m entfernt liegt, zaehlt als "steht davor" mit Winkel 0). Gewinner = kleinster Winkel, bei Gleichstand die kuerzere Entfernung. Angebote ohne Ort
## (Losfliegen) zaehlen nur, wenn sonst nichts da ist. Ein Hinweis am Fadenkreuz (Text des Gewinners). E fuehrt den Gewinner aus, wenn er ein E-Angebot ist,
## Shift+E entsprechend - sonst tut die Taste nichts (keine Meldung). Die Taste ist danach erledigt: keine Quelle bekommt sie zusaetzlich.
const MAX_DEG := 35.0
const UNDERFOOT := 1.0
const TIE_DEG := 0.5   ## Winkelgleichstand (dann zaehlt die Entfernung)

signal acted(offer: Dictionary)

var player: Node3D
var camera: Camera3D
var blocked := false
var _providers: Array[Callable] = []
var _label: Label
var winner := {}        ## Gewinner dieser Runde (fuer Pruefstaende und den Hinweis)
var winner_shift := {}  ## Shift+E-Angebot desselben Ziels oder bester Shift+E-Gewinner
var hint := ""
var info := ""          ## T370: schwacher Hinweis ohne Taste (nur, wenn kein Angebot da ist)
var _info_providers: Array[Callable] = []
var _info_label: Label

func add_info(f: Callable) -> void:
	_info_providers.append(f)

func _init() -> void:
	name = "Interact"

func add_provider(f: Callable) -> void:
	_providers.append(f)

func setup(layer: CanvasLayer) -> void:
	_label = Label.new()
	_label.name = "InteractHint"
	_label.add_theme_font_size_override("font_size", 18)
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.position = Vector2(-200, 26)
	_label.size = Vector2(400, 26)
	_label.visible = false
	layer.add_child(_label)
	_info_label = _label.duplicate()   # T370: eigene, breitere und blassere Zeile
	_info_label.name = "InteractInfo"
	_info_label.add_theme_font_size_override("font_size", 16)
	_info_label.add_theme_color_override("font_color", Color(1, 1, 1, 0.75))
	_info_label.position = Vector2(-400, 26)
	_info_label.size = Vector2(800, 26)
	layer.add_child(_info_label)

func _blocked() -> bool:
	return blocked or player == null or bool(player.get("ui_blocked")) or Modals.any_open()

## Alle Angebote dieser Runde mit Winkel (Grad) und Entfernung, schon gefiltert (Reichweite, Blickfeld).
func candidates() -> Array:
	var out := []
	if player == null:
		return out
	var pp := player.global_position
	var fwd := Vector2(-sin(float(player.get("yaw"))), -cos(float(player.get("yaw"))))
	if camera != null and camera.is_inside_tree():   # das Fadenkreuz sitzt in der Kamera: deren Blickrichtung (waagerecht) zaehlt
		var cf := -camera.global_transform.basis.z
		if Vector2(cf.x, cf.z).length() > 0.05:
			fwd = Vector2(cf.x, cf.z).normalized()
	for f in _providers:
		var offers: Array = f.call()
		for o: Dictionary in offers:
			if int(player.get("sitting_on")) >= 0 and str(o.get("target", "")) != "seat":
				continue   # T203: im Sitzen gibt es nur "Aufstehen" (kein Ernten, keine Tuer, kein Fundstueck)
			var c := o.duplicate()
			if bool(o.get("force", false)):
				c["deg"] = -1.0
				c["dist"] = 0.0
			elif not o.has("pos"):
				c["deg"] = MAX_DEG + 1.0   # ohne Ort: nur, wenn sonst nichts da ist
				c["dist"] = 0.0
			else:
				var p: Vector3 = o["pos"]
				var to := Vector2(p.x - pp.x, p.z - pp.z)
				var d := to.length()
				if d > float(o.get("reach", 3.0)):
					continue
				var deg := 0.0 if d < UNDERFOOT else rad_to_deg(absf(fwd.angle_to(to)))
				if deg > MAX_DEG:
					continue
				c["deg"] = deg
				c["dist"] = d
			out.append(c)
	return out

static func _better(a: Dictionary, b: Dictionary) -> bool:
	var aw := bool(a.get("weak", false))
	if aw != bool(b.get("weak", false)) and float((b if aw else a)["deg"]) <= MAX_DEG:   # T191: schwache Angebote (Wasser am See) verlieren gegen jedes Angebot mit Ort
		return not aw
	if absf(float(a["deg"]) - float(b["deg"])) > TIE_DEG:
		return float(a["deg"]) < float(b["deg"])
	return float(a["dist"]) < float(b["dist"])

## Gewinner berechnen: bester insgesamt; dazu das beste Angebot der jeweils anderen Taste, wenn es dasselbe Ziel ist.
func resolve() -> void:
	winner = {}
	winner_shift = {}
	info = ""
	if _blocked():
		hint = ""
		return
	var cs := candidates()
	var best := {}
	for c in cs:
		if best.is_empty() or _better(c, best):
			best = c
	if best.is_empty():
		hint = ""
		for f in _info_providers:
			if info == "":
				info = f.call()
		return
	var other := {}   # dasselbe Ziel mit der anderen Taste
	for c in cs:
		if c["key"] != best["key"] and best.has("target") and c.get("target") == best["target"]:
			other = c
	if best["key"] == &"e":
		winner = best
		winner_shift = other
	else:
		winner_shift = best
		winner = other
	var parts := []
	if not winner.is_empty():
		parts.append("E — %s" % winner["text"])
	if not winner_shift.is_empty():
		parts.append("Shift+E — %s" % winner_shift["text"])
	hint = "     ".join(parts)

func _process(_delta: float) -> void:
	resolve()
	if _label != null:
		_label.text = hint
		_label.visible = hint != "" and PlayerSettings.get_bool("center_hint")   # T176: nur die Anzeige ist abschaltbar, E/Shift+E wirken weiter
		_info_label.text = info
		_info_label.visible = info != "" and PlayerSettings.get_bool("center_hint")

## Taste ausloesen (auch aus Pruefstaenden): fuehrt den Gewinner der Taste aus. true, wenn etwas geschah.
func press(shift: bool) -> bool:
	resolve()
	var o: Dictionary = winner_shift if shift else winner
	if o.is_empty():
		return false
	(o["act"] as Callable).call()
	acted.emit(o)
	return true

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E):
		return
	if _blocked():
		return
	press((event as InputEventKey).shift_pressed)
	get_viewport().set_input_as_handled()   # E gehoert dem Vermittler: keine Quelle bekommt sie zusaetzlich (auch nicht, wenn nichts da war)
