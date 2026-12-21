class_name Mail
extends Node

## T485: Briefmoewe. E am Briefkasten (Modul `mailbox`) oeffnet eine Zeile; Enter schickt den Brief ueber den Hub an den naechsten Mitspieler
## (Antwort: an den letzten Absender). Der Hub entscheidet Empfaenger und Sperre (ein Brief je 60 s).

signal notice(text: String)

const ID := &"mailbox"
const REACH := 2.0
const MAX_LEN := 60
const MODAL := &"mail"
const ALONE := "Kein Mitspieler in Sicht."

var player: PlayerController
var builder: Builder
var hub: Object              ## HubLink (online, send) oder null
var remote: Object           ## RemotePlayers (figures) oder null
var gull_parent: Node3D
var is_open := false
var reply_to := -1           ## Spieler-ID des letzten Absenders
var _box_uid := -1           ## Kasten, an dem geschrieben wird
var _panel: PanelContainer
var _edit: LineEdit
var _blocked := false

func offers() -> Array:
	if is_open or player == null or builder == null:
		return []
	var p := player.global_position
	for pc: Dictionary in builder.pieces:
		if pc["id"] != ID:
			continue
		var q: Vector3 = pc["pos"]
		if Vector2(q.x - p.x, q.z - p.z).length() <= REACH and absf(q.y - p.y) < 2.0:
			var uid := int(pc["uid"])
			return [{"text": "Brief schreiben", "key": &"e", "pos": q + Vector3(0, 1.1, 0), "reach": REACH + 1.8, "target": "mail%d" % uid, "act": func(): open(uid)}]
	return []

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
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.07, 0.06, 0.92)
	bg.set_content_margin_all(14)
	bg.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", bg)
	center.add_child(_panel)
	var v := VBoxContainer.new()
	_panel.add_child(v)
	var l := Label.new()
	l.text = "Brief (Enter schickt die Moewe, Esc schliesst)"
	l.add_theme_color_override("font_color", GameUi.COL_SELECT)
	v.add_child(l)
	_edit = LineEdit.new()
	_edit.name = "MailInput"
	_edit.max_length = MAX_LEN
	_edit.custom_minimum_size = Vector2(560, 0)
	_edit.text_submitted.connect(_on_submit)
	_edit.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventKey and ev.pressed and ev.keycode == KEY_ESCAPE:
			_edit.accept_event()
			close())
	v.add_child(_edit)

func open(uid: int) -> void:
	if is_open:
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
	_edit.text = ""
	_edit.grab_focus.call_deferred()   # erst nach dem Tastendruck, der das Fenster oeffnet (sonst steht "e" in der Zeile)

func close() -> void:
	if not is_open:
		return
	is_open = false
	Modals.close(MODAL)
	_edit.release_focus()
	_panel.visible = false
	if _blocked and player != null:
		player.ui_blocked = false
	_blocked = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _on_submit(text: String) -> void:
	var t := text.strip_edges().substr(0, MAX_LEN)
	close()
	if t == "":
		return
	if hub == null or not bool(hub.get("online")) or remote == null or (remote.get("figures") as Dictionary).is_empty():
		notice.emit(ALONE)
		return
	hub.send({"t": "mail", "text": t, "to": reply_to})

## Antworten des Hubs: "mail" (Empfang), "mail_sent", "mail_no".
func on_hub(d: Dictionary) -> void:
	match str(d.get("t", "")):
		"mail":
			reply_to = int(d.get("from", -1))
			var who := str(d.get("name", "?"))
			notice.emit("Möwe von %s: %s" % [who, str(d.get("text", "")).substr(0, MAX_LEN)])
			var home := _box_of(str(builder.my_by), player.global_position)
			_fly(_other_end(reply_to, who, home), home)
		"mail_sent":
			var id := int(d.get("to", -1))
			var start := builder.piece_by_uid(_box_uid)
			var from: Vector3 = start["pos"] if not start.is_empty() else player.global_position
			reply_to = -1
			notice.emit("Die Moewe fliegt zu %s." % str(d.get("name", "?")))
			_fly(from, _other_end(id, str(d.get("name", "?")), from))
		"mail_no":
			match str(d.get("reason", "")):
				"alone": notice.emit(ALONE)
				"wait": notice.emit("Die Moewe ruht noch (%d s)." % int(d.get("secs", 60)))
				_: notice.emit("Der Brief ist zu lang (hoechstens %d Zeichen)." % MAX_LEN)

## Kasten des Erbauers `by` (sonst irgendein Kasten, sonst `fallback`).
func _box_of(by: String, fallback: Vector3) -> Vector3:
	var other := fallback
	for pc: Dictionary in builder.pieces:
		if pc["id"] == ID:
			if str(pc.get("by", "")) == by:
				return pc["pos"]
			other = pc["pos"]
	return other

## Das andere Ende des Flugs: Kasten des Mitspielers, sonst seine Figur, sonst weit draussen am Himmel.
func _other_end(id: int, pname: String, near: Vector3) -> Vector3:
	for pc: Dictionary in builder.pieces:
		if pc["id"] == ID and str(pc.get("by", "")).begins_with(pname + "#"):
			return pc["pos"]
	var figs: Dictionary = remote.get("figures") if remote != null else {}
	if figs.has(id) and (figs[id]["node"] as Node3D).visible:
		return (figs[id]["node"] as Node3D).global_position
	return near + Vector3(60.0, 18.0, 0.0)

func _fly(a: Vector3, b: Vector3) -> void:
	if gull_parent != null:
		gull_parent.add_child(SeaGull.make(a + Vector3(0, 1.3, 0), b + Vector3(0, 1.3, 0)))
