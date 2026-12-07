class_name PonyInteract
extends Node
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## T131: Fuettern mit Flachs. E an einem Pony in 2,5 m mit Zutraulichkeit >= 0,55 fuettert (1 `fiber`, Zutraulichkeit +0,10, Futterzaehler +1). Ab der fuenften Gabe oeffnet E
## stattdessen eine Wahl: [1] Fuettern (1 Flachs) / [2] Aufsteigen (T132), Esc schliesst. HUD-Zeile "Pony: 3/5 gefuettert" nur, solange man auf ein Pony zielt.
## Im Hub-Betrieb ist Fuettern eine Hub-Operation (pfeed): das Flachs wird erst bei der Bestaetigung (mit eigener by_id) abgezogen, bei Ablehnung nichts.

signal notice(text: String)
signal mount_requested(i: int)
signal dismount_requested

const FIBER := &"fiber"
const AIM_SHOW_R := 8.0          ## HUD-Zeile: Pony in diesem Abstand unter dem Fadenkreuz

var ponies: Ponies
var player: PlayerController
var inventory: Inventory
var blocked := false
var menu_open := false : set = _set_menu_open   ## T155: meldet sich bei Modals an
var menu_pony := -1
var menu_items: Array[String] = []
var hud_text := ""
var action_text := ""
var _label: Label
var _menu_label: Label

func setup(layer: CanvasLayer) -> void:
	_label = Label.new()
	_label.name = "PonyHud"
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.position += Vector2(30, 40)
	_label.visible = false
	layer.add_child(_label)
	_menu_label = Label.new()
	_menu_label.name = "PonyMenu"
	_menu_label.add_theme_font_size_override("font_size", 22)
	_menu_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_menu_label.add_theme_constant_override("outline_size", 6)
	_menu_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_menu_label.set_anchors_preset(Control.PRESET_CENTER)
	_menu_label.position += Vector2(-120, 80)
	_menu_label.visible = false
	layer.add_child(_menu_label)

func _view() -> Dictionary:
	var cam := player.camera
	return {"o": cam.global_position, "d": -cam.global_transform.basis.z}

## Das Pony, auf das gezielt wird (HUD-Reichweite), sonst -1.
func aimed_pony() -> int:
	var v := _view()
	return ponies.aimed(v["o"], v["d"], AIM_SHOW_R)

func _refresh_text() -> void:
	hud_text = ""
	action_text = ""
	if player.riding_pony >= 0:
		action_text = "E: Absteigen"
		return
	var i := aimed_pony()
	if i < 0:
		return
	var p := ponies.list[i]
	hud_text = "Pony: %d/%d gefuettert" % [mini(int(p["feeds"]), Ponies.CHOICE_FEEDS), Ponies.CHOICE_FEEDS]
	var v := _view()
	if ponies.aimed(v["o"], v["d"], Ponies.FEED_REACH) == i and not menu_open:
		if ponies.is_steep(i):
			action_text = "E: Pony anstupsen"
		elif ponies.feed_block(i) != "":
			action_text = ponies.feed_block(i)
		elif bool(p.get("rideable", false)):   # T169: reitbar (einmal 5 Gaben): immer die Wahl
			action_text = "E: Fuettern oder Aufsteigen"
		else:
			action_text = "E: Pony fuettern (1 Flachs)"

func _process(_delta: float) -> void:
	if player == null or ponies == null:
		return
	_refresh_text()
	var parts := []
	if hud_text != "":
		parts.append(hud_text)
	# T171: die Aktion ("E: ...") steht nur noch im einen Hinweis des Vermittlers; hier bleibt der Stand (Gaben)
	var txt := "\n".join(parts)
	_label.text = txt
	_label.visible = txt != "" and not menu_open
	_menu_label.visible = menu_open
	if menu_open:
		_menu_label.text = "Pony %d/%d gefuettert\n[1] %s\n[2] %s\n[Esc] zurueck" % [mini(int(ponies.list[menu_pony]["feeds"]), Ponies.CHOICE_FEEDS), Ponies.CHOICE_FEEDS, menu_items[0], menu_items[1]]
		if not is_instance_valid(player) or Vector2(ponies.list[menu_pony]["pos"].x - player.position.x, ponies.list[menu_pony]["pos"].z - player.position.z).length() > Ponies.FEED_REACH + 1.5:
			close_menu()

func _set_menu_open(v: bool) -> void:
	menu_open = v
	if v:
		Modals.open(&"pony_menu")
	else:
		Modals.close(&"pony_menu")

func close_menu() -> void:
	menu_open = false
	menu_pony = -1

## T171: Angebote fuer den Vermittler: im Sattel "Absteigen" (gewinnt immer), sonst je Pony in Reichweite "Pony fuettern" / "Fuettern oder Aufsteigen".
func offers() -> Array:
	if player == null or ponies == null:
		return []
	if player.riding_pony >= 0:
		return [{"text": "Absteigen", "key": &"e", "force": true, "act": func(): dismount_requested.emit()}]
	if menu_open:
		return []
	var out := []
	for i in ponies.list.size():
		var p: Dictionary = ponies.list[i]
		var txt := "Pony fuettern (1 Flachs)"
		if ponies.is_steep(i):
			txt = "Pony anstupsen (rutscht bergab)"   # T355
		elif ponies.feed_block(i) != "":
			txt = "Pony (%s)" % ponies.feed_block(i).trim_prefix("Das Pony ").trim_prefix("Das ")
		elif bool(p.get("rideable", false)):
			txt = "Pony: Fuettern oder Aufsteigen"
		out.append({"text": txt, "key": &"e", "pos": (p["pos"] as Vector3) + Vector3(0, Ponies.MID_H, 0), "reach": Ponies.FEED_REACH + 0.6, "target": "pony%d" % i, "act": use.bind(i)})
	return out

## T171: E auf Pony i (vom Vermittler gewaehlt): Grund melden, Auswahl oeffnen oder fuettern.
func use(i: int) -> void:
	if ponies.is_steep(i):
		nudge(i)
		return
	var reason := ponies.feed_block(i)
	if reason != "":
		notice.emit(reason)
		return
	if bool(ponies.list[i].get("rideable", false)):
		menu_open = true
		menu_pony = i
		menu_items = ["Fuettern (1 Flachs)", "Aufsteigen"]
		return
	feed(i)

## T355: ein Pony auf zu steilem Grund bergab schieben.
func nudge(i: int) -> void:
	notice.emit("Du stupst das Pony an" if ponies.nudge(i) else "Das Pony kann hier nirgends hin")

## E: gibt true, wenn E verbraucht wurde.
func press_e() -> bool:
	if player.riding_pony >= 0:   # T132: im Sattel gehoert E dem Absteigen
		dismount_requested.emit()
		return true
	if menu_open:
		return true
	var v := _view()
	var i := ponies.aimed(v["o"], v["d"], Ponies.FEED_REACH)
	if i < 0:
		return false
	if ponies.is_steep(i):   # T355
		nudge(i)
		return true
	var reason := ponies.feed_block(i)
	if reason != "":
		notice.emit(reason)
		return true
	if bool(ponies.list[i].get("rideable", false)):   # T169: ab der fuenften Gabe dauerhaft die Wahl
		menu_open = true
		menu_pony = i
		menu_items = ["Fuettern (1 Flachs)", "Aufsteigen"]
		return true
	feed(i)
	return true

## Eine Gabe: ohne Flachs gesperrt ("Kein Flachs"), sonst lokal oder beim Hub.
func feed(i: int) -> void:
	if inventory.count(FIBER) < 1:
		notice.emit("Kein Flachs")
		return
	if ponies.hub_mode:
		ponies.feed_request.emit(i)   # das Flachs zieht erst die Bestaetigung ab
		return
	var reason := ponies.feed_block(i)
	if reason != "":
		notice.emit(reason)
		return
	inventory.items[FIBER] = inventory.count(FIBER) - 1
	ponies.feed_local(i)
	notice.emit("Pony gefuettert (%d/%d)" % [mini(int(ponies.list[i]["feeds"]), Ponies.CHOICE_FEEDS), Ponies.CHOICE_FEEDS])

## Bestaetigung des Hubs fuer MEINE Gabe: Flachs abziehen.
func on_my_feed_confirmed(i: int, feeds: int) -> void:
	inventory.items[FIBER] = maxi(inventory.count(FIBER) - 1, 0)
	notice.emit("Pony gefuettert (%d/%d)" % [mini(feeds, Ponies.CHOICE_FEEDS), Ponies.CHOICE_FEEDS])

func choose(k: int) -> void:
	if not menu_open:
		return
	var i := menu_pony
	if k == 1:
		close_menu()
		feed(i)
	elif k == 2:
		close_menu()
		mount_requested.emit(i)

## T155: Die Auswahl liest ihre Tasten in _input (vor GUI und Hotbar). Ziffern 3..9 werden verbraucht (nichts tun), Esc schliesst nur, wenn sie das oberste Modal ist.
func _input(event: InputEvent) -> void:
	if not menu_open or player == null or blocked or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.physical_keycode
	if k == KEY_1:
		choose(1)
	elif k == KEY_2:
		choose(2)
	elif k == KEY_ESCAPE:
		if Modals.top() != &"pony_menu":
			return
		close_menu()
	elif k >= KEY_3 and k <= KEY_9:
		pass
	else:
		return
	get_viewport().set_input_as_handled()

func _unhandled_input(event: InputEvent) -> void:
	if player == null or blocked or player.ui_blocked or not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k: int = event.physical_keycode
	if k == KEY_E:
		if not mediated and press_e():   # T171: mit Vermittler vergibt E Interact (offers)
			get_viewport().set_input_as_handled()
		return
