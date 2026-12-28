class_name BodyWindow
extends CanvasLayer

## T412: Koerperfenster (Taste K): die drei Koerperplaetze fuer Ausruestung (Items.Kat.AUSRUESTUNG). Modal wie der Spickzettel (Modals, Maus frei).
## T411: gefuellt aus `clothing` (Clothing): Auf/Ab (oder Mausklick) waehlt einen Platz, E zieht das Stueck dieses Platzes an/aus; rechts ein Abbild des
## Spielers mit den angezogenen Teilen, unten die Waerme (+K) und die Grenze, ab der "beissend" beginnt. `slots` bildet weiter Platz-id -> Item-id (&"" = leer).

const SLOT_NAMES := {&"kopf": "Kopf", &"koerper": "Oberkoerper", &"haende": "Haende"}
const SLOT_ORDER: Array[StringName] = [&"kopf", &"koerper", &"haende"]

var ui: GameUi
var clothing: Clothing   ## T411
var sel := 0             ## gewaehlter Platz (Index in SLOT_ORDER)
var is_open := false
var slots := {&"kopf": &"", &"koerper": &"", &"haende": &""}
var _root: Control
var _boxes := {}
var _rows := {}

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
	panel.custom_minimum_size = Vector2(560, 0)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.09, 0.11, 0.14, 0.96)
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(18)
	panel.add_theme_stylebox_override("panel", sb)
	_root.add_child(panel)
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	panel.add_child(hb)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(col)
	hb.add_child(_make_figure())
	var title := Label.new()
	title.name = "Title"
	title.text = "Koerper"
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", Color(1.0, 0.82, 0.30))
	col.add_child(title)
	for i in SLOT_ORDER.size():
		var id: StringName = SLOT_ORDER[i]
		var row := PanelContainer.new()
		row.name = "Slot_%s" % id
		row.custom_minimum_size = Vector2(0, 44)
		row.mouse_filter = Control.MOUSE_FILTER_STOP
		row.gui_input.connect(_on_row_input.bind(i))
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(1, 1, 1, 0.06)
		rs.set_corner_radius_all(4)
		rs.set_content_margin_all(8)
		row.add_theme_stylebox_override("panel", rs)
		var l := Label.new()
		l.name = "Text"
		l.add_theme_font_size_override("font_size", 17)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(l)
		col.add_child(row)
		_boxes[id] = l
		_rows[id] = rs
	var warm := Label.new()
	warm.name = "Warmth"
	warm.add_theme_font_size_override("font_size", 16)
	warm.add_theme_color_override("font_color", Color(0.62, 0.86, 1.0))
	col.add_child(warm)
	var hint := Label.new()
	hint.name = "Hint"
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(300, 0)
	hint.add_theme_font_size_override("font_size", 14)
	hint.add_theme_color_override("font_color", Color(0.70, 0.72, 0.74))
	col.add_child(hint)
	var close := Label.new()
	close.text = "Auf/Ab waehlt, E zieht an/aus, K oder Esc schliesst"
	close.add_theme_font_size_override("font_size", 13)
	close.add_theme_color_override("font_color", Color(0.70, 0.72, 0.74))
	col.add_child(close)
	_refresh()

## Abbild des Spielers (nur Rechtecke): Koerper und Kopf immer, Mantel/Muetze/Handschuhe nur angezogen. Knoten Fig_*.
func _make_figure() -> Control:
	var f := Control.new()
	f.name = "Figure"
	f.custom_minimum_size = Vector2(130, 210)
	f.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fig_part(f, "Fig_body", Rect2(35, 70, 60, 85), Color(0.35, 0.45, 0.62))
	_fig_part(f, "Fig_legs", Rect2(40, 155, 50, 50), Color(0.26, 0.28, 0.34))
	_fig_part(f, "Fig_head", Rect2(45, 25, 40, 40), Color(0.86, 0.70, 0.56))
	_fig_part(f, "Fig_arm_l", Rect2(15, 74, 18, 70), Color(0.35, 0.45, 0.62))
	_fig_part(f, "Fig_arm_r", Rect2(97, 74, 18, 70), Color(0.35, 0.45, 0.62))
	_fig_part(f, "Fig_coat", Rect2(31, 68, 68, 92), Clothing.PIECES[&"wool_coat"]["color"])
	_fig_part(f, "Fig_cap", Rect2(41, 14, 48, 22), Clothing.PIECES[&"fur_cap"]["color"])
	_fig_part(f, "Fig_glove_l", Rect2(13, 136, 22, 20), Clothing.PIECES[&"wool_gloves"]["color"])
	_fig_part(f, "Fig_glove_r", Rect2(95, 136, 22, 20), Clothing.PIECES[&"wool_gloves"]["color"])
	return f

func _fig_part(parent: Control, nm: String, r: Rect2, c: Color) -> void:
	var cr := ColorRect.new()
	cr.name = nm
	cr.position = r.position
	cr.size = r.size
	cr.color = c
	cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(cr)

func _on_row_input(ev: InputEvent, i: int) -> void:
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		sel = i
		_refresh()

## Welches Stueck gehoert auf den Platz? Das getragene, sonst das erste besessene, das hierher passt (&"" = keins).
func piece_for(slot: StringName) -> StringName:
	if clothing == null:
		return &""
	if clothing.worn[slot] != &"":
		return clothing.worn[slot]
	for id in Clothing.ORDER:
		if clothing.owned.has(id) and Clothing.PIECES[id]["slot"] == slot:
			return id
	return &""

func _refresh() -> void:
	for i in SLOT_ORDER.size():
		var id: StringName = SLOT_ORDER[i]
		var worn: StringName = clothing.worn[id] if clothing != null else &""
		slots[id] = worn
		var piece := piece_for(id)
		var txt := "leer"
		if worn != &"":
			txt = "%s  (+%.0f K)" % [Items.name_of(worn), float(Clothing.PIECES[worn]["warm"])]
		elif piece != &"":
			txt = "%s  (+%.0f K) - nicht angezogen" % [Items.name_of(piece), float(Clothing.PIECES[piece]["warm"])]
		(_boxes[id] as Label).text = "%s:  %s" % [SLOT_NAMES[id], txt]
		(_rows[id] as StyleBoxFlat).bg_color = Color(1.0, 0.82, 0.30, 0.22) if i == sel else Color(1, 1, 1, 0.06)
	var w := clothing.warmth() if clothing != null else 0.0
	(_root.find_child("Warmth", true, false) as Label).text = "Waerme: +%.0f K gefuehlt - Beissende Kaelte erst unter %.0f Grad" % [w, Frost.BELOW_BITING - w]
	var h := "Stuecke stellst du an der Werkbank im Gepaeck-Fenster (Tab) her."
	if clothing != null and not clothing.owned.is_empty():
		h = "E zieht das gewaehlte Stueck an oder aus."
	(_root.find_child("Hint", true, false) as Label).text = h
	var fig := _root.find_child("Figure", true, false)
	if fig != null:
		fig.get_node("Fig_coat").visible = slots[&"koerper"] != &""
		fig.get_node("Fig_cap").visible = slots[&"kopf"] != &""
		fig.get_node("Fig_glove_l").visible = slots[&"haende"] != &""
		fig.get_node("Fig_glove_r").visible = slots[&"haende"] != &""

## E auf dem gewaehlten Platz: anziehen oder ausziehen. Meldung (leer = nichts zu tun).
func press_e() -> String:
	if clothing == null:
		return ""
	var piece := piece_for(SLOT_ORDER[sel])
	if piece == &"":
		return "Dafuer hast du nichts - an der Werkbank herstellen"
	var was := clothing.is_worn(piece)
	clothing.toggle(piece)
	_refresh()
	return "%s %s" % [Items.name_of(piece), "ausgezogen" if was else "angezogen"]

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
	if Modals.typing(get_viewport()):
		return   # T511: "Kamin" im Chat, Brief, Markennamen oder Suchfeld
	var k: int = event.physical_keycode
	if k == KEY_K:
		toggle()
		get_viewport().set_input_as_handled()
	elif is_open and (k == KEY_DOWN or k == KEY_UP or k == KEY_S or k == KEY_W):
		sel = posmod(sel + (1 if k == KEY_DOWN or k == KEY_S else -1), SLOT_ORDER.size())
		_refresh()
		get_viewport().set_input_as_handled()
	elif is_open and k == KEY_E:
		var m := press_e()
		if m != "" and ui != null:
			ui.flash(m)
		get_viewport().set_input_as_handled()
	elif k == KEY_ESCAPE and is_open and Modals.top() == &"body_window":
		set_open(false)
		get_viewport().set_input_as_handled()
