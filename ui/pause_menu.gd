class_name PauseMenu
extends CanvasLayer

## T379: Pause-Menue auf Esc: Weiterspielen, Speichern, Optionen, Zum Startmenue, Beenden. Allein steht die Welt (get_tree().paused); im Hub laeuft sie
## weiter (die Verbindung und die anderen Spieler halten nicht an), nur die eigene Steuerung ist gesperrt.
## Esc oeffnet es erst, wenn nichts anderes Esc braucht: offener Dialog oder Rezeptpanel (die schliessen zuerst), Karte (schliesst zuerst), Modul in der
## Hand beim Verschieben (Esc bricht ab). Waehrend des Kochens wird das Menue vorgemerkt und kommt nach Abschluss oder Abbruch.
## Zum Startmenue und Beenden speichern vorher; scheitert das, bleibt das Spiel da und sagt warum.

const ITEMS := [["resume", "Weiterspielen"], ["save", "Speichern"], ["options", "Optionen"], ["menu", "Zum Startmenue"], ["quit", "Beenden"]]
const SETTINGS_TAB := 3        ## Reiter "Einstellungen" des Spickzettels
const COOP_NOTE := "Mehrspieler: die Welt laeuft weiter"

var world: Node
var is_open := false
var pending := false           ## Esc waehrend des Kochens: Menue folgt
var nodes := {}                ## Knoepfe und Texte (Pruefungen)
var _root: Control
var _list: VBoxContainer
var _confirm: VBoxContainer
var _in_options := false
var _leaving := false

func _init() -> void:
	name = "PauseMenu"
	layer = 40   # ueber HUD und Fund-Hinweis (10), unter dem Spickzettel (50)
	process_mode = Node.PROCESS_MODE_ALWAYS

func _ready() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.visible = false
	add_child(_root)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.add_child(center)
	var panel := PanelContainer.new()
	var box := StyleBoxFlat.new()
	box.bg_color = Color(0.10, 0.11, 0.14, 0.97)
	box.set_corner_radius_all(8)
	box.set_content_margin_all(22.0)
	panel.add_theme_stylebox_override("panel", box)
	center.add_child(panel)
	nodes["panel"] = panel
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	var title := _label("Pause", 24)
	v.add_child(title)
	var note := _label(COOP_NOTE, 14)
	v.add_child(note)
	nodes["note"] = note
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 8)
	v.add_child(_list)
	for it in ITEMS:
		_button(_list, it[0], it[1])
	_confirm = VBoxContainer.new()
	_confirm.add_theme_constant_override("separation", 8)
	v.add_child(_confirm)
	_confirm.add_child(_label("Spiel beenden? Fortschritt wird gespeichert.", 16))
	_button(_confirm, "quit_yes", "Ja, beenden")
	_button(_confirm, "quit_no", "Nein, weiterspielen")
	var info := _label("", 15)
	v.add_child(info)
	nodes["info"] = info

func _label(text: String, size: int) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_size_override("font_size", size)
	return l

func _button(parent: Control, id: String, text: String) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260.0, 38.0)
	b.pressed.connect(func(): choose(id))
	parent.add_child(b)
	nodes[id] = b

func _coop() -> bool:
	return world.hub != null

func _cooking() -> bool:
	return world.cooking != null and not world.cooking.active.is_empty()

## true, wenn Esc gerade jemand anderem gehoert.
func _esc_taken() -> bool:
	if Modals.any_open():
		return true
	if world.ui != null and world.ui.panel_open:
		return true
	return world.builder != null and world.builder.moving_uid >= 0

func open() -> void:
	if is_open or _leaving:
		return
	is_open = true
	pending = false
	Modals.open(&"pause")
	_root.visible = true
	_list.visible = true
	_confirm.visible = false
	(nodes["note"] as Label).visible = _coop()
	(nodes["info"] as Label).text = ""
	if world.ui != null:
		world.ui._set_blocked(true)
		world.ui._set_mouse(false)
	if not _coop():
		get_tree().paused = true
	(nodes["resume"] as Button).grab_focus()

func close() -> void:
	if not is_open:
		return
	is_open = false
	_root.visible = false
	Modals.close(&"pause")
	get_tree().paused = false
	if world.ui != null:
		world.ui._set_blocked(false)
		world.ui._set_mouse(true)

func choose(id: String) -> void:
	match id:
		"resume", "quit_no":
			close()
		"save":
			var ok: bool = world.save_game()
			(nodes["info"] as Label).text = "Gespeichert" if ok else _fail_text()
		"options":
			_open_options()
		"menu":
			if await _save_or_stay():
				_leaving = true
				close()
				world.back_to_menu()
		"quit":
			_list.visible = false
			_confirm.visible = true
			(nodes["quit_no"] as Button).grab_focus()
		"quit_yes":
			if await _save_or_stay():
				_leaving = true
				close()
				await world.quit_clean()
				world.menu_quit.call()
				_leaving = false

func _fail_text() -> String:
	return "Speichern fehlgeschlagen - Datei nicht schreibbar"

## Vor Startmenue und Beenden speichern. Scheitert es: zurueck ins Spiel mit Meldung, kein Wechsel.
func _save_or_stay() -> bool:
	await world.settle_trade()   # T507: kehrt ohne Tausch sofort zurueck
	if world.save_game():
		return true
	close()
	if world.ui != null:
		world.ui.flash("Speichern fehlgeschlagen - du bleibst im Spiel (Datei nicht schreibbar)")
	return false

## Optionen = Reiter "Einstellungen" des Spickzettels; nach dem Schliessen kommt das Pause-Menue wieder.
func _open_options() -> void:
	var cheat: Node = world.cheat
	if cheat == null:
		return
	_root.visible = false
	Modals.close(&"pause")
	cheat.process_mode = Node.PROCESS_MODE_ALWAYS
	if world.ui != null:
		world.ui._set_blocked(false)
	cheat.set_open(true)
	cheat._show_tab(SETTINGS_TAB)
	_in_options = true

func _process(_delta: float) -> void:
	if _in_options and not world.cheat.is_open:
		_in_options = false
		world.cheat.process_mode = Node.PROCESS_MODE_INHERIT
		Modals.open(&"pause")
		_root.visible = true
		if world.ui != null:
			world.ui._set_blocked(true)
			world.ui._set_mouse(false)
		(nodes["options"] as Button).grab_focus()
	if pending and not _cooking() and not _esc_taken():
		open()

func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE) or _leaving:
		return
	if is_open:
		if not _in_options:
			close()
			get_viewport().set_input_as_handled()
		return
	if _esc_taken():
		return
	get_viewport().set_input_as_handled()
	if world.map_view != null and world.map_view.is_open:
		world.map_view.close()
	elif _cooking():
		pending = true
		if world.ui != null:
			world.ui.flash("Menue kommt nach dem Kochen (weggehen bricht ab)")
	else:
		open()
