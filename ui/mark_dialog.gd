class_name MarkDialog
extends CanvasLayer

## T367: Markierung setzen oder aendern: Kurzname und eines von vier Symbolen. Modal; Enter oder "Speichern" nimmt, Esc verwirft.

signal saved(index: int, sym: int, title: String)   ## index -1 = neu

var world: Node
var is_open := false
var _panel: PanelContainer
var _edit: LineEdit
var _buttons: Array[Button] = []
var _index := -1
var _sym := 0

func _init() -> void:
	name = "MarkDialog"
	layer = 30

func _ready() -> void:
	_panel = PanelContainer.new()
	_panel.name = "MarkPanel"
	_panel.visible = false
	add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	_panel.add_child(box)
	var head := Label.new()
	head.text = "Markierung"
	box.add_child(head)
	_edit = LineEdit.new()
	_edit.name = "MarkName"
	_edit.max_length = MapMarks.NAME_MAX
	_edit.placeholder_text = "Kurzname (frei)"
	_edit.custom_minimum_size = Vector2(340, 0)
	_edit.text_submitted.connect(func(_t): _commit())
	box.add_child(_edit)
	var row := HBoxContainer.new()
	box.add_child(row)
	for i in MapMarks.SYMBOLS.size():
		var btn := Button.new()
		btn.name = "MarkSym%d" % i
		btn.text = MapMarks.SYMBOLS[i]
		btn.toggle_mode = true
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(func(): _choose(i))
		row.add_child(btn)
		_buttons.append(btn)
	var end := HBoxContainer.new()
	end.alignment = BoxContainer.ALIGNMENT_END
	box.add_child(end)
	for pair in [["MarkSave", "Speichern", _commit], ["MarkCancel", "Abbrechen", close]]:
		var btn := Button.new()
		btn.name = pair[0]
		btn.text = pair[1]
		btn.focus_mode = Control.FOCUS_NONE
		btn.pressed.connect(pair[2])
		end.add_child(btn)

func _choose(i: int) -> void:
	_sym = i
	for k in _buttons.size():
		_buttons[k].set_pressed_no_signal(k == i)

func open(index: int = -1, sym: int = 0, title: String = "") -> void:
	if is_open:
		return
	is_open = true
	_index = index
	_choose(sym)
	_edit.text = title
	_panel.visible = true
	_panel.reset_size()
	_panel.position = (get_viewport().get_visible_rect().size - _panel.size) * 0.5
	_edit.grab_focus()
	_edit.caret_column = _edit.text.length()
	Modals.open(&"mark")
	if world != null and world.ui != null:
		world.ui._set_blocked(true)
		world.ui._set_mouse(false)

func close() -> void:
	if not is_open:
		return
	is_open = false
	_panel.visible = false
	_edit.release_focus()
	Modals.close(&"mark")
	if world != null and world.ui != null:
		var map_open: bool = world.map_view != null and world.map_view.is_open
		world.ui._set_blocked(false)
		world.ui._set_mouse(not map_open)

func _commit() -> void:
	if not is_open:
		return
	var i := _index
	var sym := _sym
	var title := _edit.text
	close()
	saved.emit(i, sym, title)

func _input(event: InputEvent) -> void:
	if is_open and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_ESCAPE and Modals.top() == &"mark":
		close()
		get_viewport().set_input_as_handled()
