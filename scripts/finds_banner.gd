class_name FindsBanner
extends CanvasLayer

## T156: Hinweis-Band in der Bildschirmmitte ("Windstein gefunden!"). Grosse Schrift (48 px bei 1080 p, skaliert mit der Fensterhoehe), kein Kasten, weicher Schatten.
## Einblenden FADE_IN, halten HOLD, ausblenden FADE_OUT (zusammen 3 s). Bis zu MAX_PENDING Hinweise nacheinander (der laufende zaehlt mit, weitere werden verworfen).
## Faengt keine Eingabe ab (mouse_filter ignore) und liegt ueber dem HUD, unter Dialogen (Layer 10; Abstimmung 60).
## Einmal je Spielstand: `seen` (Schluessel -> true) wird gesichert (Spielstand "announced"). Gemeldet wird nur, was der eigene Spieler selbst ausloest: die Anbindung
## laeuft ausschliesslich ueber lokale Ereignisse, fremde Funde im Koop erreichen announce() nie. Abschaltbar ueber PlayerSettings "find_banner".
const FADE_IN := 0.2
const HOLD := 2.2
const FADE_OUT := 0.6
const MAX_PENDING := 3
const FONT_PX := 48.0

signal shown(key: String, text: String)

var seen := {}
var _queue: Array = []        ## [{key, text}], der erste laeuft gerade
var _t := 0.0                 ## Zeit des laufenden Hinweises
var _label: Label
var log: Array[String] = []   ## alle je gezeigten Texte (Tests)

## T498: laeuft gerade ein Hinweis? (die Fangmeldung rutscht dann darunter)
func is_running() -> bool:
	return not _queue.is_empty()

func _init() -> void:
	layer = 10
	name = "FindsBanner"

func _ready() -> void:
	_label = Label.new()
	_label.name = "Text"
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_label.add_theme_constant_override("outline_size", 8)
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_label.add_theme_constant_override("shadow_offset_x", 3)
	_label.add_theme_constant_override("shadow_offset_y", 4)
	_label.add_theme_constant_override("shadow_outline_size", 6)
	_label.modulate.a = 0.0
	_label.visible = false
	add_child(_label)
	_fit()

func _fit() -> void:
	if _label == null:
		return
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 1080.0
	_label.add_theme_font_size_override("font_size", int(round(FONT_PX * h / 1080.0)))

## Meldet `key` einmal: gibt true, wenn der Hinweis in die Warteschlange kam. Schon gemeldet, ausgeschaltet oder Warteschlange voll: false (ausgeschaltet und voll
## zaehlen trotzdem als gemeldet, damit ein spaeteres Einschalten nichts nachholt).
func announce(key: String, text: String) -> bool:
	if seen.has(key):
		return false
	seen[key] = true
	if not PlayerSettings.get_bool("find_banner"):
		return false
	if _queue.size() >= MAX_PENDING:
		return false
	_queue.append({"key": key, "text": text})
	if _queue.size() == 1:
		_start()
	return true

## T160: Hinweis ohne Vermerk im Spielstand (z. B. einmal je Sitzung, das zaehlt der Aufrufer). Gleiche Regeln: abschaltbar, Warteschlange bis 3.
func notify(text: String) -> bool:
	if not PlayerSettings.get_bool("find_banner") or _queue.size() >= MAX_PENDING:
		return false
	_queue.append({"key": "", "text": text})
	if _queue.size() == 1:
		_start()
	return true

func _start() -> void:
	_t = 0.0
	var e: Dictionary = _queue[0]
	_label.text = e["text"]
	_fit()
	log.append(e["text"])
	shown.emit(e["key"], e["text"])
	_apply()

func is_showing() -> bool:
	return not _queue.is_empty()

func pending() -> int:
	return _queue.size()

func current_text() -> String:
	return _queue[0]["text"] if not _queue.is_empty() else ""

## Deckkraft 0..1 zum Zeitpunkt t des laufenden Hinweises.
static func alpha_at(t: float) -> float:
	if t < FADE_IN:
		return t / FADE_IN
	if t < FADE_IN + HOLD:
		return 1.0
	return clampf(1.0 - (t - FADE_IN - HOLD) / FADE_OUT, 0.0, 1.0)

func _apply() -> void:
	if _label == null:
		return
	_label.visible = not _queue.is_empty()
	_label.modulate.a = alpha_at(_t) if not _queue.is_empty() else 0.0

func advance(dt: float) -> void:
	if _queue.is_empty():
		return
	if not PlayerSettings.get_bool("find_banner"):   # waehrend der Anzeige ausgeschaltet: sofort weg
		_queue.clear()
		_apply()
		return
	_t += dt
	if _t >= FADE_IN + HOLD + FADE_OUT:
		_queue.pop_front()
		if not _queue.is_empty():
			_start()
			return
	_apply()

func _process(delta: float) -> void:
	advance(delta)

func to_list() -> Array:
	return seen.keys()

func restore(keys: Array) -> void:
	seen.clear()
	for k in keys:
		seen[str(k)] = true
