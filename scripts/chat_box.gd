class_name ChatBox
extends Control
## T110: Chat unten links (letzte 6 Zeilen, ohne Verlauf). T oeffnet die Eingabe, Enter sendet, Esc schliesst.

signal submitted(text: String)

const MAX_LINES := 6
const SHOW_S := 14.0           # Zeilen blenden nach dieser Zeit aus (neue Zeile = wieder da)
const MAX_LEN := 200
var lines: Array[String] = []
var is_typing := false : set = _set_typing   ## T155: meldet sich bei Modals an
var player: PlayerController
var _label: Label
var _edit: LineEdit
var _hide_t := 0.0
var _blocked_by_us := false

func _init() -> void:
	name = "ChatBox"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_label = Label.new()
	_label.name = "Lines"
	_label.position = Vector2(16, 0)
	_label.size = Vector2(620, 150)
	_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_label)
	_edit = LineEdit.new()
	_edit.name = "Input"
	_edit.max_length = MAX_LEN
	_edit.placeholder_text = "Nachricht (Enter sendet, Esc schliesst)"
	_edit.visible = false
	add_child(_edit)
	_edit.text_submitted.connect(_on_submit)
	_edit.gui_input.connect(_on_edit_input)

func _ready() -> void:
	get_viewport().size_changed.connect(_layout)
	_layout()

func _layout() -> void:
	var h := get_viewport().get_visible_rect().size.y
	_label.position = Vector2(16, h - 110 - 150)   # ueber der Hotbar
	_edit.position = Vector2(16, h - 104)
	_edit.size = Vector2(560, 30)

func add_line(who: String, text: String) -> void:
	lines.append("%s: %s" % [who, text])
	while lines.size() > MAX_LINES:
		lines.pop_front()
	_hide_t = SHOW_S
	_refresh()

func add_note(text: String) -> void:
	lines.append(text)
	while lines.size() > MAX_LINES:
		lines.pop_front()
	_hide_t = SHOW_S
	_refresh()

func _refresh() -> void:
	_label.text = "\n".join(lines)
	_label.visible = not lines.is_empty() and (_hide_t > 0.0 or is_typing)

func _process(delta: float) -> void:
	if _hide_t > 0.0:
		_hide_t -= delta
		if _hide_t <= 0.0:
			_refresh()

func _set_typing(v: bool) -> void:
	is_typing = v
	if v:
		Modals.open(&"chat")
	else:
		Modals.close(&"chat")

func open() -> void:
	if is_typing:
		return
	is_typing = true
	_edit.text = ""
	_edit.visible = true
	if player != null and not player.ui_blocked:
		player.ui_blocked = true
		_blocked_by_us = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_edit.grab_focus()
	_refresh()

func close() -> void:
	if not is_typing:
		return
	is_typing = false
	_edit.visible = false
	_edit.release_focus()
	if _blocked_by_us and player != null:
		player.ui_blocked = false
	_blocked_by_us = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	_refresh()

func _on_submit(text: String) -> void:
	var t := text.strip_edges()
	close()
	if t != "":
		submitted.emit(t.substr(0, MAX_LEN))

func _on_edit_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T and not is_typing \
			and (player == null or (not player.ui_blocked and player.riding < 0)):   # T229: am Steuer gehoert T dem Autopiloten
		get_viewport().set_input_as_handled()
		open()
