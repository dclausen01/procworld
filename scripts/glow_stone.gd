class_name GlowStone
extends Node3D

## T470: ein leuchtender Stein in der Start-Hoehle des Heimatsegments. E in 2 m -> Rueckfrage; "Beruehren" schreibt das Mini-Spiel aus dem Paket
## nach user:// und oeffnet es im Browser. Der Platz folgt nur aus der Hoehle, es gibt nichts zu speichern.

const PAGE := "res://extras/minigame/dungeon_des_grauens.html"
const TARGET := "user://dungeon_des_grauens.html"
const QUESTION := "Hier ist etwas Seltsames … ein leuchtender Stein. Beruehren?"
const RUNNING := "Das Mini-Spiel laeuft im Browser - hier weiter mit einem Klick"
const REACH := 2.0
const PULSE_S := 1.6
const PULSE := 0.03
const GLOW := Color(1.0, 0.86, 0.55)

## Pruefstaende fangen den Aufruf ab; Rueckgabe wie OS.shell_open.
static var opener := Callable()

var world: Node
var cave_i := -1
var _mat: StandardMaterial3D
var _light: OmniLight3D
var _layer: CanvasLayer
var _panel: PanelContainer
var _text: Label
var _row: HBoxContainer
var _buttons: Array[Button] = []
var _sel := 0
var mode := ""          ## "", "frage" oder "laeuft"
var _paused_by_me := false
var _t := 0.0

## Platz auf dem Hoehlenboden: am Ende des Abzweigs (sonst des Hauptgangs), seitlich an der Wand. [Index, Punkt] oder leer.
static func place(caves: Array[Dictionary]) -> Array:
	for i in caves.size():
		if caves[i].get("home", false):
			var segs: Array = caves[i]["segs"]
			var s: Dictionary = segs[segs.size() - 1]
			return [i, CaveWorld._pt(s, float(s["len"]) - 1.2, float(s["w"]) * 0.5 - 0.45, 0.2)]
	return []

func _init() -> void:
	name = "GlowStone"
	process_mode = Node.PROCESS_MODE_ALWAYS

func setup(w: Node, index: int, at: Vector3) -> void:
	world = w
	cave_i = index
	position = at
	var shape := SphereMesh.new()   # sechs Ecken rundum, zwei Ringe: ein Kristall
	shape.radius = 0.12
	shape.height = 0.35
	shape.radial_segments = 6
	shape.rings = 1
	_mat = StandardMaterial3D.new()
	_mat.albedo_color = GLOW
	_mat.emission_enabled = true
	_mat.emission = GLOW
	var mi := MeshInstance3D.new()
	mi.name = "Stone"
	mi.mesh = shape
	mi.material_override = _mat
	mi.layers = CaveWorld.LAYER_INTERIOR
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_light = OmniLight3D.new()
	_light.position = Vector3(0, 0.25, 0)
	_light.omni_range = 4.0
	_light.light_color = GLOW
	add_child(_light)
	_build_dialog()

func _build_dialog() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 30
	add_child(_layer)
	_panel = PanelContainer.new()
	_panel.name = "StonePanel"
	_panel.visible = false
	_layer.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	_panel.add_child(box)
	_text = Label.new()
	_text.name = "StoneText"
	box.add_child(_text)
	_row = HBoxContainer.new()
	_row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(_row)
	for pair in [["StoneYes", "Beruehren", _touch], ["StoneNo", "Lieber nicht", close]]:
		var b := Button.new()
		b.name = pair[0]
		b.text = pair[1]
		b.pressed.connect(pair[2])
		_row.add_child(b)
		_buttons.append(b)

func offers() -> Array:
	if mode != "" or not visible:
		return []
	return [{"text": "Stein beruehren", "key": &"e", "pos": global_position, "reach": REACH, "target": "glow_stone", "act": ask}]

func ask() -> void:
	if mode != "":
		return
	Modals.open(&"stone")
	if world.ui != null:
		world.ui._set_blocked(true)
		world.ui._set_mouse(false)
	_show("frage", QUESTION)
	_select(0)

func _show(m: String, t: String) -> void:
	mode = m
	_text.text = t
	_row.visible = m == "frage"
	_panel.visible = true
	_panel.reset_size()
	_panel.position = (get_viewport().get_visible_rect().size - _panel.size) * 0.5

func _select(i: int) -> void:
	_sel = i
	_buttons[i].grab_focus()

func close() -> void:
	if mode == "":
		return
	mode = ""
	_panel.visible = false
	if _paused_by_me:
		get_tree().paused = false
		_paused_by_me = false
	Modals.close(&"stone")
	if world.ui != null:
		world.ui._set_blocked(false)
		world.ui._set_mouse(true)

func _touch() -> void:
	if mode != "frage":
		return
	if not _open_page():
		close()
		world._toast("Kein Browser gefunden")
		return
	_show("laeuft", RUNNING)
	if world.hub == null:   # wie das Pausenmenue: allein steht die Welt
		get_tree().paused = true
		_paused_by_me = true

func _open_page() -> bool:
	var html := FileAccess.get_file_as_string(PAGE)
	if html.is_empty():
		return false
	var f := FileAccess.open(TARGET, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(html)
	f.close()
	var path := ProjectSettings.globalize_path(TARGET)
	var rc: int = opener.call(path) if opener.is_valid() else OS.shell_open(path)
	return rc == OK

func _input(event: InputEvent) -> void:
	if mode == "":
		return
	if mode == "laeuft":
		if (event is InputEventMouseButton and event.pressed) or (event is InputEventKey and event.pressed and event.physical_keycode == KEY_ESCAPE):
			close()
			get_viewport().set_input_as_handled()
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	match event.physical_keycode:
		KEY_ESCAPE:
			close()
		KEY_LEFT, KEY_A:
			_select(0)
		KEY_RIGHT, KEY_D:
			_select(1)
		KEY_ENTER, KEY_KP_ENTER:
			_buttons[_sel].pressed.emit()
		_:
			return
	get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	_t = fmod(_t + delta, PULSE_S)
	visible = world.caves != null and world.caves.shows(cave_i)
	var night: bool = world.time_of_day != null and (world.time_of_day.hour < 6.0 or world.time_of_day.hour >= 19.0)
	var beat := 1.0 + PULSE * sin(TAU * _t / PULSE_S)
	_mat.emission_energy_multiplier = (1.5 if night else 0.9) * beat
	_light.light_energy = (1.0 if night else 0.7) * beat
