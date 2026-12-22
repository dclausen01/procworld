class_name Mail
extends Node

## T485/T500: Briefmoewe. E am eigenen Briefkasten (Modul `mailbox`, auf jeder Insel) oeffnet das Brieffenster: oben die Empfaenger (Spieler mit
## Briefkasten, Liste vom Hub), darunter der Text (hoechstens MAX_LEN Zeichen). Der Hub haelt den Brief vor, bis der Empfaenger ihn gezeigt bekam
## (mail_got) - auch ueber dessen Abwesenheit. Ankommende Briefe stehen nacheinander in einem eigenen Feld, lange laenger als kurze.

signal notice(text: String)
signal received(text: String)   ## ein Brief steht jetzt im Bild (Wortlaut der Zeile)

const ID := &"mailbox"
const REACH := 2.0
const MAX_LEN := 250
const MODAL := &"mail"
const ALONE := "Kein Mitspieler mit Briefkasten in Sicht."
const TOO_LONG := "Der Brief ist zu lang (hoechstens %d Zeichen)." % MAX_LEN
const OFFLINE := "Der Hub ist nicht erreichbar - der Brief wartet hier."
const HELP_LIST := "An wen? Pfeile oder Ziffer waehlen, Enter oder Tab zum Text, Esc schliesst"
const HELP_TEXT := "Enter schickt die Moewe, Tab zurueck zur Liste, Esc schliesst"
const SHOW_MIN_S := 6.0
const SHOW_PER_CHAR_S := 0.06    ## 250 Zeichen stehen 21 s
const SETTLE_S := 3.0            ## nach dem Beitritt erst ankommen lassen, dann der erste Brief

var player: PlayerController
var builder: Builder
var hub: Object              ## HubLink (online, send) oder null
var remote: Object           ## RemotePlayers (figures) oder null
var gull_parent: Node3D
var is_open := false
var boxes: Array = []        ## [{by, name}] aller Spieler mit Briefkasten (welcome und "mailboxes")
var reply_to := ""           ## Erbauer-Kennung des letzten Absenders: in der Liste vorausgewaehlt
var _to: Array = []          ## Empfaenger in der Reihenfolge der Liste
var _box_uid := -1           ## Kasten, an dem geschrieben wird
var _panel: PanelContainer
var _list: ItemList
var _edit: TextEdit
var _count: Label
var _help: Label
var _blocked := false
var _draft := ""             ## abgeschickter Text, bis der Hub ihn annimmt (abgelehnt: steht beim naechsten Oeffnen wieder da)
var _draft_to := ""
var _queue: Array = []       ## Briefe, die noch gezeigt werden
var _seen := {}              ## Briefnummern dieser Sitzung (nach einem Wiederverbinden schickt der Hub Unbestaetigtes noch einmal)
var _letter: PanelContainer
var _letter_label: Label
var _letter_end := 0         ## Uhrzeit (ms) bis zu der der Brief steht; echte Zeit, damit langsame Bilder ihn nicht dehnen
var _awake := 0.0            ## gespielte Zeit in der Welt; nicht die Uhr: ein langes Aufbaubild zaehlt nur 0,13 s

func _mine(pc: Dictionary) -> bool:
	var by := str(pc.get("by", ""))
	return by == "" or str(builder.my_by) == "" or by == str(builder.my_by)

func offers() -> Array:
	if is_open or player == null or builder == null:
		return []
	var p := player.global_position
	for i in range(builder.pieces.size() - 1, -1, -1):   # der zuletzt gesetzte zuerst
		var pc: Dictionary = builder.pieces[i]
		if pc["id"] != ID or not _mine(pc):
			continue
		var q: Vector3 = pc["pos"]
		if Vector2(q.x - p.x, q.z - p.z).length() <= REACH and absf(q.y - p.y) < 2.0:
			var uid := int(pc["uid"])
			return [{"text": "Brief schreiben", "key": &"e", "pos": q + Vector3(0, 1.1, 0), "reach": REACH + 1.8, "target": "mail%d" % uid, "act": func(): open(uid)}]
	return []

## Wem ich schreiben kann: jeder mit Briefkasten ausser mir.
func recipients() -> Array:
	if hub == null or not bool(hub.get("online")) or builder == null:
		return []
	return boxes.filter(func(b: Dictionary) -> bool: return str(b.get("by", "")) != str(builder.my_by))

func _box_style() -> StyleBoxFlat:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.07, 0.06, 0.92)
	bg.set_content_margin_all(14)
	bg.set_corner_radius_all(6)
	return bg

func _build() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	_panel = PanelContainer.new()
	_panel.name = "MailPanel"
	_panel.add_theme_stylebox_override("panel", _box_style())
	center.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	var l := Label.new()
	l.text = "Brief mit der Moewe"
	l.add_theme_color_override("font_color", GameUi.COL_SELECT)
	v.add_child(l)
	_list = ItemList.new()
	_list.name = "MailList"
	_list.custom_minimum_size = Vector2(600, 120)
	_list.allow_search = false
	_list.gui_input.connect(_on_list_key)
	_list.item_clicked.connect(func(_i: int, _at: Vector2, _b: int): _to_text())
	_list.focus_entered.connect(func(): _help.text = HELP_LIST)
	v.add_child(_list)
	_edit = TextEdit.new()
	_edit.name = "MailInput"
	_edit.custom_minimum_size = Vector2(600, 92)   # drei Zeilen, danach rollt der Text
	_edit.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	_edit.placeholder_text = "Text"
	_edit.text_changed.connect(_update_count)
	_edit.gui_input.connect(_on_text_key)
	_edit.focus_entered.connect(func(): _help.text = HELP_TEXT)
	v.add_child(_edit)
	_count = Label.new()
	_count.name = "MailCount"
	_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	v.add_child(_count)
	_help = Label.new()
	_help.name = "MailHelp"
	v.add_child(_help)

func open(uid: int) -> void:
	if is_open:
		return
	_to = recipients()
	if _to.is_empty():
		notice.emit(ALONE)
		return
	if _panel == null:
		_build()
	is_open = true
	_box_uid = uid
	Modals.open(MODAL)
	if not player.ui_blocked:
		player.ui_blocked = true
		_blocked = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_panel.visible = true
	_list.clear()
	var pick := 0
	var want := _draft_to if _draft != "" else reply_to
	for i in _to.size():
		_list.add_item("%s%s" % ["%d  " % (i + 1) if i < 9 else "", str(_to[i].get("name", "?"))])
		if str(_to[i].get("by", "")) == want:
			pick = i
	_choose(pick)
	_edit.text = _draft
	_edit.set_caret_column(_draft.length())
	_update_count()
	# erst nach dem Tastendruck, der das Fenster oeffnet (sonst steht "e" im Text); bei nur einem Empfaenger gleich in den Text
	(_edit if _to.size() == 1 else _list).grab_focus.call_deferred()

func close() -> void:
	if not is_open:
		return
	is_open = false
	Modals.close(MODAL)
	_edit.release_focus()
	_list.release_focus()
	_panel.visible = false
	if _blocked and player != null:
		player.ui_blocked = false
	_blocked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _choose(i: int) -> void:
	i = clampi(i, 0, _to.size() - 1)
	_list.select(i)
	_list.ensure_current_is_visible()

func chosen() -> Dictionary:
	var sel := _list.get_selected_items() if _list != null else PackedInt32Array()
	return _to[sel[0]] if sel.size() > 0 and sel[0] < _to.size() else {}

func _to_text() -> void:
	_edit.grab_focus.call_deferred()

func _on_list_key(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed):
		return
	var k: Key = ev.keycode
	var digit := k - KEY_1 if k >= KEY_1 and k <= KEY_9 else (k - KEY_KP_1 if k >= KEY_KP_1 and k <= KEY_KP_9 else -1)
	if k == KEY_ESCAPE:
		_list.accept_event()
		close()
	elif k == KEY_UP or k == KEY_DOWN:
		_list.accept_event()
		_choose(_list.get_selected_items()[0] + (1 if k == KEY_DOWN else -1))
	elif k in [KEY_ENTER, KEY_KP_ENTER, KEY_TAB]:
		_list.accept_event()
		if not ev.echo:
			_to_text()
	elif digit >= 0:
		_list.accept_event()
		if digit < _to.size():
			_choose(digit)
			_to_text()

func _on_text_key(ev: InputEvent) -> void:
	if not (ev is InputEventKey and ev.pressed):
		return
	match ev.keycode:
		KEY_ESCAPE:
			_edit.accept_event()
			close()
		KEY_TAB:
			_edit.accept_event()
			_list.grab_focus.call_deferred()
		KEY_ENTER, KEY_KP_ENTER:
			_edit.accept_event()
			if not ev.echo:
				_submit()

## Umbrueche (eingefuegter Text) werden Leerzeichen - so zaehlt und schickt der Hub sie auch.
func text_now() -> String:
	return _edit.text.replace("\r", "").replace("\n", " ").replace("\t", " ")

func _update_count() -> void:
	var n := text_now().length()
	_count.text = "%d/%d" % [n, MAX_LEN]
	_count.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if n > MAX_LEN else Color(0.85, 0.85, 0.85))

func _submit() -> void:
	var t := text_now().strip_edges()
	var to := chosen()
	if t == "" or to.is_empty():
		return
	if t.length() > MAX_LEN:   # das Fenster bleibt offen, der Text geht nicht verloren
		notice.emit(TOO_LONG)
		return
	if hub == null or not bool(hub.get("online")):
		notice.emit(OFFLINE)
		return
	_draft = t
	_draft_to = str(to["by"])
	close()
	hub.send({"t": "mail", "text": t, "to": _draft_to})

## Antworten des Hubs: "mailboxes" (wer einen Kasten hat), "mail" (Empfang), "mail_sent", "mail_no".
func on_hub(d: Dictionary) -> void:
	match str(d.get("t", "")):
		"mailboxes":
			boxes = d.get("list", []) if d.get("list") is Array else []
		"mail":
			var id := str(d.get("id", ""))
			if _seen.has(id):
				if _seen[id]:
					_ack(id)
				return
			_seen[id] = false   # erst gezeigt gilt er als angekommen
			_queue.append(d)
		"mail_sent":
			_draft = ""
			_draft_to = ""
			var start := builder.piece_by_uid(_box_uid)
			var from: Vector3 = start["pos"] if not start.is_empty() else player.global_position
			notice.emit("Die Moewe fliegt zu %s." % str(d.get("name", "?")))
			_fly(from, _other_end(str(d.get("to", "")), str(d.get("name", "?")), from))
		"mail_no":
			match str(d.get("reason", "")):
				"none": notice.emit(ALONE)
				"self": notice.emit("Die Moewe bringt keine Briefe an dich selbst.")
				"full": notice.emit("Der Briefkasten von %s ist voll." % str(d.get("name", "?")))
				"wait": notice.emit("Die Moewe ruht noch (%d s)." % int(d.get("secs", 60)))
				_: notice.emit(TOO_LONG)

func _ack(id: String) -> void:
	if hub != null and bool(hub.get("online")):
		hub.send({"t": "mail_got", "id": id})

func _process(delta: float) -> void:
	if player == null or builder == null:
		_awake = 0.0
		return
	var now := Time.get_ticks_msec()
	_awake += delta
	if _letter != null and _letter.visible:
		if now >= _letter_end:
			_letter.visible = false
	elif not _queue.is_empty() and _awake >= SETTLE_S:
		_show_letter(_queue.pop_front())

func _show_letter(d: Dictionary) -> void:
	if _letter == null:
		var layer := CanvasLayer.new()
		layer.layer = 2
		add_child(layer)
		_letter = PanelContainer.new()
		_letter.name = "MailLetter"
		_letter.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_letter.add_theme_stylebox_override("panel", _box_style())
		var top := HBoxContainer.new()   # mittig, unter dem Kompass
		top.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		top.offset_top = 96.0
		top.alignment = BoxContainer.ALIGNMENT_CENTER
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(top)
		_letter.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		top.add_child(_letter)
		_letter_label = Label.new()
		_letter_label.name = "Text"
		_letter_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_letter_label.custom_minimum_size = Vector2(480, 0)
		_letter_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_letter_label.add_theme_font_size_override("font_size", 18)
		_letter.add_child(_letter_label)
	var by := str(d.get("by", ""))
	var who := str(d.get("name", "?"))
	var line := "Möwe von %s: %s" % [who, str(d.get("text", "")).substr(0, MAX_LEN)]
	_letter_label.text = line
	_letter.visible = true
	_letter_end = Time.get_ticks_msec() + int(1000.0 * (SHOW_MIN_S + SHOW_PER_CHAR_S * line.length()))
	reply_to = by
	_seen[str(d.get("id", ""))] = true
	_ack(str(d.get("id", "")))
	received.emit(line)
	var home := _own_box(player.global_position)
	_fly(_other_end(by, who, home), home)

## Der zuletzt gesetzte eigene Kasten auf dieser Insel, sonst `fallback`.
func _own_box(fallback: Vector3) -> Vector3:
	for i in range(builder.pieces.size() - 1, -1, -1):
		var pc: Dictionary = builder.pieces[i]
		if pc["id"] == ID and _mine(pc):
			return pc["pos"]
	return fallback

## Das andere Ende des Flugs: Kasten des Mitspielers, sonst seine Figur, sonst weit draussen am Himmel.
func _other_end(by: String, pname: String, near: Vector3) -> Vector3:
	for i in range(builder.pieces.size() - 1, -1, -1):
		var pc: Dictionary = builder.pieces[i]
		if pc["id"] == ID and by != "" and str(pc.get("by", "")) == by:
			return pc["pos"]
	var figs: Dictionary = remote.get("figures") if remote != null else {}
	for f: Dictionary in figs.values():
		if str(f.get("name", "")) == pname and (f["node"] as Node3D).visible:
			return (f["node"] as Node3D).global_position
	return near + Vector3(60.0, 18.0, 0.0)

func _fly(a: Vector3, b: Vector3) -> void:
	if gull_parent != null:
		gull_parent.add_child(SeaGull.make(a + Vector3(0, 1.3, 0), b + Vector3(0, 1.3, 0)))
