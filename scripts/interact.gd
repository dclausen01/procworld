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
var reg := Interactions.new()   ## T424: das Register (Angebote, Reihenfolge, Zeilen)
var _label: Label
var winner := {}        ## Gewinner dieser Runde (fuer Pruefstaende und den Hinweis)
var winner_shift := {}  ## Shift+E-Angebot desselben Ziels oder bester Shift+E-Gewinner
var hint := ""
var info := ""          ## T370: schwacher Hinweis ohne Taste (nur, wenn kein Angebot da ist)
var lines: Array = []   ## T424: die Zeilen im HUD (hoechstens 3), aus dem Register
var ordered_offers: Array = []
var _info_label: Label
const HINT_MAX_W := 900.0   ## T544: laengere Hinweise brechen um statt aus dem Bild zu laufen

## T544: Text zentriert setzen; breiter als max_w bricht er um (nichts wird abgeschnitten).
static func set_centered(l: Label, text: String, max_w: float) -> void:
	if l.text == text and l.get_meta("max_w", 0.0) == max_w:
		return
	l.set_meta("max_w", max_w)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.text = text
	var w := minf(l.get_minimum_size().x, max_w)
	if l.get_minimum_size().x > max_w:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	w = maxf(w, 400.0)
	l.offset_left = -w * 0.5
	l.offset_right = w * 0.5
	l.offset_bottom = l.offset_top

func add_info(f: Callable) -> void:
	reg.add_info(f)

func _init() -> void:
	name = "Interact"

func add_provider(f: Callable) -> void:
	reg.add_provider(f)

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

## Alle Angebote dieser Runde mit Winkel (Grad) und Entfernung, schon gefiltert (Reichweite, Blickfeld) - aus dem Register (T424).
func candidates() -> Array:
	return reg.candidates(player, camera)

static func _better(a: Dictionary, b: Dictionary) -> bool:
	return Interactions.before(a, b)

## Gewinner berechnen (T424: Register sortiert nach Prioritaet, dann wie bisher): bester insgesamt; dazu das beste Angebot der anderen Taste, wenn es dasselbe Ziel ist.
func resolve() -> void:
	winner = {}
	winner_shift = {}
	info = ""
	lines = []
	ordered_offers = []
	if _blocked():
		hint = ""
		return
	ordered_offers = Interactions.ordered(candidates())
	if ordered_offers.is_empty():
		hint = ""
		info = reg.info()
		return
	var w := Interactions.winners(ordered_offers)
	winner = w["e"]
	winner_shift = w["shift"]
	lines = Interactions.lines(ordered_offers, w)
	hint = lines[0] if not lines.is_empty() else ""
	best_other = w.get("best", {})

var best_other := {}   ## Gewinner einer weiteren Taste (H ...), wenn er der beste Gesamte ist

func _process(_delta: float) -> void:
	resolve()
	if _label != null:
		var max_w := minf(HINT_MAX_W, _label.get_viewport_rect().size.x - 32.0)
		set_centered(_label, "\n".join(lines) if not lines.is_empty() else hint, max_w)   # T424: bis zu drei Zeilen aus dem Register
		_label.visible = hint != "" and PlayerSettings.get_bool("center_hint")   # T176: nur die Anzeige ist abschaltbar, E/Shift+E wirken weiter
		set_centered(_info_label, info, max_w)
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

## T424: weitere Tasten aus Interactions.KEYS (ausser E): fuehrt das beste Angebot dieser Taste aus, wenn es der Gesamtgewinner ist.
func press_key(key: StringName) -> bool:
	resolve()
	if best_other.is_empty() or best_other["key"] != key:
		return false
	(best_other["act"] as Callable).call()
	acted.emit(best_other)
	return true

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode != KEY_E and not _blocked():
		for k: StringName in Interactions.KEYS:
			var def: Array = Interactions.KEYS[k]
			if k != &"e" and k != &"shift_e" and int(def[1]) == event.physical_keycode and bool(def[2]) == event.shift_pressed and press_key(k):
				get_viewport().set_input_as_handled()
				return
	if not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E):
		return
	if _blocked():
		return
	press((event as InputEventKey).shift_pressed)
	get_viewport().set_input_as_handled()   # E gehoert dem Vermittler: keine Quelle bekommt sie zusaetzlich (auch nicht, wenn nichts da war)
