class_name BodyWindow
extends CanvasLayer

## T412: Koerperfenster (Taste K): die drei Koerperplaetze fuer Ausruestung (Items.Kat.AUSRUESTUNG). In dieser Runde LEER vorbereitet - T411 (Kleidung) fuellt die
## Plaetze, ohne an Fenster oder Taste etwas zu aendern: `slots` bildet Platz-id -> Item-id (&"" = leer). Modal wie der Spickzettel (Modals, Maus frei).

const SLOT_NAMES := {&"kopf": "Kopf", &"koerper": "Oberkoerper", &"haende": "Haende"}
const SLOT_ORDER: Array[StringName] = [&"kopf", &"koerper", &"haende"]

var ui: GameUi
var is_open := false
var slots := {&"kopf": &"", &"koerper": &"", &"haende": &""}
var _root: Control
var _boxes := {}

func _init() -> void:
	name = "BodyWindow"
	layer = 45
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.name = "Root"
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_STOP
	_root.visible = false
	add_child(_root)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.45)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(dim)
	var panel := PanelContainer.new()
	panel.name = "Panel"
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.custom_minimum_size = Vector2(420, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.14, 0.96)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var title := Label.new()
	title.name = "Title"
	title.text = "Koerper"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.30))
	col.add_child(title)
	for id in SLOT_ORDER:
		var row := PanelContainer.new()
		row.name = "Slot_%s" % id
		row.custom_minimum_size = Vector2(0, 44)
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(1, 1, 1, 0.06)
		rs.set_corner_radius_all(4)
		rs.set_content_margin_all(8)
		row.add_theme_stylebox_override("panel", rs)
		var l := Label.new()
		l.name = "Text"
		l.add_theme_font_size_override("font_size", 17)
		row.add_child(l)
		col.add_child(row)
		_boxes[id] = l
	var hint := Label.new()
	hint.name = "Hint"
	hint.text = "Hier kommt Kleidung hin (Mantel, Muetze, Handschuhe). Noch ist nichts da, was man anziehen kann."
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.70, 0.72, 0.74))
	col.add_child(hint)
	var close := Label.new()
	close.text = "K oder Esc schliesst"
	close.add_theme_font_size_override("font_size", 13)
	close.add_theme_color_override("font_color", Color(0.70, 0.72, 0.74))
	col.add_child(close)
	_refresh()

func _refresh() -> void:
	for id in SLOT_ORDER:
		var item: StringName = slots[id]
		(_boxes[id] as Label).text = "%s:  %s" % [SLOT_NAMES[id], "leer" if item == &"" else Items.name_of(item)]

func toggle() -> void:
	set_open(not is_open)

func set_open(open: bool) -> void:
	if open == is_open:
		return
	if open and ((ui != null and ui.panel_open) or (Modals.any_open() and not Modals.is_open(&"body_window"))):
		return
	is_open = open
	_root.visible = open
	if open:
		_refresh()
		Modals.open(&"body_window")
	else:
		Modals.close(&"body_window")
	if ui != null:
		ui._set_blocked(open)
		ui._set_mouse(not open)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.physical_keycode
	if k == KEY_K:
		toggle()
		get_viewport().set_input_as_handled()
	elif k == KEY_ESCAPE and is_open and Modals.top() == &"body_window":
		set_open(false)
		get_viewport().set_input_as_handled()
