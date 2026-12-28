class_name WorldVote
extends CanvasLayer

## T146: Rueckfrage "X moechte die Zeit auf 20:00 setzen - zustimmen?" mit Countdown. Tasten J = Ja, N = Nein (die Maus bleibt im Spiel gefangen),
## Knoepfe fuer den Fall freier Maus. Schliesst sich selbst bei Ablauf oder wenn der Hub das Ergebnis meldet.

signal answered(vid: String, yes: bool)

var vid := ""
var left := 0.0
var _panel: PanelContainer
var _label: Label
var _count: Label

func _ready() -> void:
	layer = 60
	_panel = PanelContainer.new()
	add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_panel.offset_top = 90.0
	_panel.offset_left = -220.0
	_panel.offset_right = 220.0
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	_panel.add_child(box)
	_label = Label.new()
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD
	_label.custom_minimum_size = Vector2(420, 0)
	box.add_child(_label)
	_count = Label.new()
	box.add_child(_count)
	var row := HBoxContainer.new()
	box.add_child(row)
	var yes := Button.new()
	yes.text = "Ja (J)"
	yes.pressed.connect(func(): _answer(true))
	row.add_child(yes)
	var no := Button.new()
	no.text = "Nein (N)"
	no.pressed.connect(func(): _answer(false))
	row.add_child(no)
	_panel.visible = false

func is_open() -> bool:
	return _panel != null and _panel.visible

func open(id: String, by: String, text: String, secs: float) -> void:
	vid = id
	left = secs
	_label.text = "%s moechte %s - zustimmen?" % [by, text]
	_panel.visible = true
	Modals.open(&"world_vote")
	_refresh()

func close() -> void:
	vid = ""
	Modals.close(&"world_vote")
	if _panel != null:
		_panel.visible = false

func _answer(yes: bool) -> void:
	if not is_open():
		return
	var id := vid
	close()
	answered.emit(id, yes)

func _refresh() -> void:
	_count.text = "J = Ja, N = Nein - noch %d s (keine Antwort zaehlt als Nein)" % ceili(maxf(left, 0.0))

func _process(delta: float) -> void:
	if not is_open():
		return
	left -= delta
	_refresh()
	if left <= -3.0:   # der Hub entscheidet; hier nur Notausgang, falls das Ergebnis nie kommt
		close()

func _input(event: InputEvent) -> void:
	if is_open() and event is InputEventKey and event.pressed and not event.echo and not Modals.typing(get_viewport()):   # T511
		if event.physical_keycode == KEY_J:
			_answer(true)
			get_viewport().set_input_as_handled()
		elif event.physical_keycode == KEY_N:
			_answer(false)
			get_viewport().set_input_as_handled()
