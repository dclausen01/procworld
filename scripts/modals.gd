class_name Modals
extends RefCounted

## T155: Zentraler Modal-Zustand. Jeder Dialog (Pony-Auswahl, Chat-Eingabe, Debug-Menue, Weltregie-Abstimmung, Spickzettel ...) meldet sich beim Oeffnen
## mit open(id) und beim Schliessen mit close(id) an. Solange any_open(), gibt GameUi Ziffern, Tab und Esc NICHT an sich (Hotbar, Rezeptpanel), und der Bauer
## wechselt keine Modulplaetze. Esc gilt nur dem obersten Modal (top()). Reihenfolge = Oeffnungsreihenfolge; doppeltes open() zaehlt einmal.

static var _stack: Array[StringName] = []

static func open(id: StringName) -> void:
	if not _stack.has(id):
		_stack.append(id)

static func close(id: StringName) -> void:
	_stack.erase(id)

static func any_open() -> bool:
	return not _stack.is_empty()

static func is_open(id: StringName) -> bool:
	return _stack.has(id)

## Das zuletzt geoeffnete Modal, oder &"".
static func top() -> StringName:
	return _stack.back() if not _stack.is_empty() else &""

## T511: Schreibt der Spieler gerade in ein Textfeld? Dann gehoeren Buchstaben und Esc dem Feld, auch wenn ein `_input` sie vorher sieht.
static func typing(vp: Viewport) -> bool:
	var f := vp.gui_get_focus_owner() if vp != null else null
	if f == null or not f.is_visible_in_tree():
		return false
	return (f is LineEdit and (f as LineEdit).editable) or (f is TextEdit and (f as TextEdit).editable)

## Neue Welt / Tests: nichts ist offen.
static func clear() -> void:
	_stack.clear()
