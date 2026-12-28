class_name Trade
extends CanvasLayer

## T420: Koop-Handel. H neben einem Mitspieler (<= 4 m) fragt an, H beim Gegenueber nimmt an, Esc lehnt ab/bricht ab. Fenster mit zwei Spalten (Du bietest / X bietet),
## je ein Stapel: Links/Rechts waehlt die Ware, Hoch/Runter die Menge (Umschalt = 5), Enter bestaetigt ("Tauschen" erst aktiv, wenn beide etwas anbieten).
## Das Inventar bleibt lokal (Entscheidung "Inventar lokal"): der Hub ist Makler. Beim Bestaetigen legt der Client sein Angebot als PFAND beiseite (aus dem Bestand genommen);
## aendert sich ein Angebot (neue rev), endet die Sitzung oder bricht jemand ab, kommt das Pfand zurueck. Erst trade_done (beide auf demselben Stand bestaetigt) tauscht.
## Nur Inventarware (Rohstoff, Verbrauch, Platzierbares): kein Werkzeug (Handplatz), keine Kleidung, keine Fundstuecke - die gehoeren nicht ins Inventar.

signal send_msg(msg: Dictionary)
signal notice(text: String)

const REACH := 4.0
const KATS := [Items.Kat.ROHSTOFF, Items.Kat.VERBRAUCH, Items.Kat.PLATZIERBAR]

var inventory: Inventory
var remote: RemotePlayers
var player: Node3D
var my_id := -1

var phase := &"none"      ## none | wait (ich habe angefragt) | ask (ich werde gefragt) | open
var partner_id := 0
var partner_name := ""
var left := 0.0
var rev := 0
var offers := {}          ## str(id) -> {item, n} | null (Stand des Hubs)
var ok_ids: Array = []
var escrow := {}          ## {item, n, rev} oder leer: mein Pfand
var sel_item: StringName = &""
var sel_n := 0
var notes: Array[String] = []   ## Pruefstand: gezeigte Meldungen

var _panel: PanelContainer
var _title: Label
var _mine: Label
var _theirs: Label
var _st_mine: Label
var _st_theirs: Label
var _btn: Button
var _hint: Label

static func tradable(id: StringName) -> bool:
	return Items.has(id) and Items.kat(id) in KATS

static func item_name(id: StringName) -> String:
	return str(GameUi.MAT_NAMES.get(id, Items.get_item(id).get("name", str(id))))

func _ready() -> void:
	layer = 60
	_panel = PanelContainer.new()
	_panel.name = "TradePanel"
	add_child(_panel)
	_panel.set_anchors_preset(Control.PRESET_CENTER)
	_panel.custom_minimum_size = Vector2(560, 0)
	_panel.position = Vector2(360, 200)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)
	_title = Label.new()
	_title.name = "TradeTitle"
	_title.add_theme_font_size_override("font_size", 22)
	box.add_child(_title)
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 24)
	box.add_child(cols)
	for side in 2:
		var col := VBoxContainer.new()
		col.custom_minimum_size = Vector2(260, 0)
		cols.add_child(col)
		var head := Label.new()
		head.name = "TradeHead%d" % side
		head.add_theme_font_size_override("font_size", 18)
		col.add_child(head)
		var stack := Label.new()
		stack.name = "TradeMine" if side == 0 else "TradeTheirs"
		stack.add_theme_font_size_override("font_size", 26)
		col.add_child(stack)
		var st := Label.new()
		st.name = "TradeStateMine" if side == 0 else "TradeStateTheirs"
		st.add_theme_font_size_override("font_size", 18)
		col.add_child(st)
		if side == 0:
			_mine = stack
			_st_mine = st
		else:
			_theirs = stack
			_st_theirs = st
	_btn = Button.new()
	_btn.name = "TradeBtn"
	_btn.text = "Tauschen"
	_btn.add_theme_font_size_override("font_size", 28)
	_btn.pressed.connect(confirm)
	box.add_child(_btn)
	_hint = Label.new()
	_hint.name = "TradeHint"
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD
	_hint.custom_minimum_size = Vector2(520, 0)
	box.add_child(_hint)
	_panel.visible = false

func is_open() -> bool:
	return _panel != null and _panel.visible

# ---------------------------------------------------------------- Angebot im Spiel (H neben dem Mitspieler)

## Interaktionsangebote: H am Mitspieler in <= REACH m (gleiches Segment).
func offers_for_hud() -> Array:
	var out := []
	if phase != &"none" or remote == null or player == null:
		return out
	var pp := player.global_position
	for id in remote.figures:
		if not remote.same_seg(id):
			continue
		var q := remote.position_of(id)
		if Vector2(q.x - pp.x, q.z - pp.z).length() > REACH or absf(q.y - pp.y) > 3.0:
			continue
		var pname := str(remote.figures[id]["name"])
		var pid: int = id
		out.append({"text": "Tauschen mit %s" % pname, "key": &"h", "pos": q + Vector3(0, 1.0, 0), "reach": REACH, "target": "trade_%d" % pid, "act": func(): request(pid, pname)})
	return out

func request(id: int, pname: String) -> void:
	if phase != &"none":
		return
	partner_id = id
	partner_name = pname
	send_msg.emit({"t": "trade_req", "to": id})

# ---------------------------------------------------------------- Nachrichten des Hubs

func on_message(d: Dictionary) -> void:
	match str(d.get("t", "")):
		"trade_wait":
			phase = &"wait"
			partner_id = int(d.get("to", 0))
			partner_name = str(d.get("name", ""))
			left = float(d.get("secs", 15.0))
			_show()
		"trade_ask":
			phase = &"ask"
			partner_id = int(d.get("from", 0))
			partner_name = str(d.get("name", ""))
			left = float(d.get("secs", 15.0))
			_show()
		"trade_open":
			phase = &"open"
			partner_id = int(d.get("with", 0))
			partner_name = str(d.get("name", partner_name))
			rev = 0
			offers = {}
			ok_ids = []
			sel_item = &""
			sel_n = 0
			_show()
		"trade_state":
			_on_state(d)
		"trade_nak":
			_return_escrow()
			_say(str(d.get("reason", "Tausch abgelehnt")))
			_refresh()
		"trade_done":
			_on_done(d)
		"trade_end":
			_on_end(d)

func _on_state(d: Dictionary) -> void:
	rev = int(d.get("rev", rev))
	offers = d.get("offers", {})
	ok_ids = []
	for i in d.get("ok", []):
		ok_ids.append(int(i))   # JSON-Zahlen kommen als Fliesskomma an: fuer Array.has als Ganzzahl
	if not escrow.is_empty() and rev > int(escrow["rev"]):
		_return_escrow()   # das Angebot hat sich geaendert: Pfand zurueck, neu bestaetigen
	_refresh()

func _on_done(d: Dictionary) -> void:
	var give: Dictionary = d["give"]
	var get_: Dictionary = d["get"]
	escrow = {}   # das Pfand ist weg: es ist beim Gegenueber
	var item := StringName(str(get_["item"]))
	inventory.add(item, int(get_["n"]))
	_say("Getauscht: %d %s gegen %d %s" % [int(give["n"]), item_name(StringName(str(give["item"]))), int(get_["n"]), item_name(item)])
	_close()

func _on_end(d: Dictionary) -> void:
	var was := phase
	_return_escrow()
	if not bool(d.get("ok", false)) and was != &"none":
		_say(str(d.get("reason", "Tausch beendet")))
	_close()

## Verbindung zum Hub weg: Pfand zurueck, Fenster zu.
func abort_local(reason: String) -> void:
	if phase == &"none" and escrow.is_empty():
		return
	_return_escrow()
	_say(reason)
	_close()

func _return_escrow() -> void:
	if escrow.is_empty():
		return
	var it := StringName(str(escrow["item"]))
	inventory.items[it] = inventory.count(it) + int(escrow["n"])   # direkt zurueck (kein Limit: es war schon unser)
	escrow = {}

func _say(t: String) -> void:
	notes.append(t)
	notice.emit(t)

# ---------------------------------------------------------------- Bedienung

func my_offer() -> Dictionary:
	var o: Variant = offers.get(str(my_id))
	return o if o is Dictionary else {}

func their_offer() -> Dictionary:
	var o: Variant = offers.get(str(partner_id))
	return o if o is Dictionary else {}

## Waren im Gepaeck, die sich tauschen lassen (inklusive des Pfands: es liegt nicht mehr im Bestand).
func my_goods() -> Array[StringName]:
	var out: Array[StringName] = []
	var ids := inventory.items.keys()
	ids.sort_custom(func(a, b): return str(a) < str(b))   # feste Reihenfolge (Brot vor Holz), nicht die der Woerterbuch-Einfuegung
	for id in ids:
		if tradable(id) and inventory.count(id) > 0:
			out.append(id)
	return out

func _push_offer() -> void:
	if phase != &"open":
		return
	if sel_n <= 0 or sel_item == &"":
		send_msg.emit({"t": "trade_offer", "item": "", "n": 0})
	else:
		send_msg.emit({"t": "trade_offer", "item": str(sel_item), "n": sel_n})

func choose_item(step: int) -> void:
	var goods := my_goods()
	if goods.is_empty():
		_say("Nichts zum Tauschen im Gepaeck")
		return
	var i := goods.find(sel_item)
	i = (i + step + goods.size()) % goods.size() if i >= 0 else 0
	sel_item = goods[i]
	sel_n = clampi(maxi(sel_n, 1), 1, inventory.count(sel_item))
	_push_offer()
	_refresh()

func change_n(step: int) -> void:
	var goods := my_goods()
	if goods.is_empty():
		_say("Nichts zum Tauschen im Gepaeck")
		return
	if sel_item == &"" or not goods.has(sel_item):
		sel_item = goods[0]
	sel_n = clampi(sel_n + step, 0, inventory.count(sel_item))
	_push_offer()
	_refresh()

func both_offer() -> bool:
	return not my_offer().is_empty() and not their_offer().is_empty()

## Kann ich die Gegenware aufnehmen (Grundlimit Holz/Stein/Faser; mein eigenes Angebot derselben Ware wird frei)?
func can_hold() -> bool:
	var th := their_offer()
	if th.is_empty():
		return false
	var item := StringName(str(th["item"]))
	if inventory.capacity() < 0 or not item in Inventory.CAPPED:
		return true
	var mine := my_offer()
	var freed := int(mine["n"]) if not mine.is_empty() and StringName(str(mine["item"])) == item else 0
	return inventory.count(item) - freed + int(th["n"]) <= inventory.capacity_for(item)

func confirm() -> void:
	if phase != &"open" or not both_offer() or not escrow.is_empty():
		return
	var mine := my_offer()
	var item := StringName(str(mine["item"]))
	var n := int(mine["n"])
	var can := inventory.count(item) >= n and can_hold()
	if can:
		inventory.items[item] = inventory.count(item) - n   # Pfand
		escrow = {"item": str(item), "n": n, "rev": rev}
	else:
		_say("Tausch abgebrochen: Bestand stimmt nicht" if inventory.count(item) < n else "Kein Platz fuer %s im Gepaeck" % item_name(StringName(str(their_offer()["item"]))))
	send_msg.emit({"t": "trade_confirm", "item": str(item), "n": n, "rev": rev, "can": can})
	_refresh()

func cancel() -> void:
	match phase:
		&"ask":
			send_msg.emit({"t": "trade_answer", "yes": false})
		&"wait", &"open":
			send_msg.emit({"t": "trade_cancel"})

func accept() -> void:
	if phase == &"ask":
		send_msg.emit({"t": "trade_answer", "yes": true})

func _input(event: InputEvent) -> void:
	if phase == &"none" or not (event is InputEventKey and event.pressed and not event.echo) or Modals.typing(get_viewport()):   # T511
		return
	var k: Key = event.physical_keycode
	var handled := true
	if k == KEY_ESCAPE:
		cancel()
	elif phase == &"ask" and k == KEY_H:
		accept()
	elif phase == &"open" and k == KEY_LEFT:
		choose_item(-1)
	elif phase == &"open" and k == KEY_RIGHT:
		choose_item(1)
	elif phase == &"open" and k == KEY_UP:
		change_n(5 if event.shift_pressed else 1)
	elif phase == &"open" and k == KEY_DOWN:
		change_n(-5 if event.shift_pressed else -1)
	elif phase == &"open" and (k == KEY_ENTER or k == KEY_KP_ENTER):
		confirm()
	else:
		handled = false
	if handled:
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	if phase == &"wait" or phase == &"ask":
		left -= delta
		_refresh()
		if left <= -3.0:   # der Hub entscheidet; hier nur Notausgang
			abort_local("keine Antwort")

# ---------------------------------------------------------------- Anzeige

func _show() -> void:
	_panel.visible = true
	Modals.open(&"trade")
	_refresh()

func _close() -> void:
	phase = &"none"
	offers = {}
	ok_ids = []
	sel_item = &""
	sel_n = 0
	Modals.close(&"trade")
	if _panel != null:
		_panel.visible = false

func _stack_text(o: Dictionary) -> String:
	if o.is_empty():
		return "(nichts)"
	return "%d %s" % [int(o["n"]), item_name(StringName(str(o["item"])))]

func _refresh() -> void:
	if _panel == null or not _panel.visible:
		return
	var heads := [_panel.find_child("TradeHead0", true, false), _panel.find_child("TradeHead1", true, false)]
	match phase:
		&"wait":
			_title.text = "Warte auf %s - noch %d s" % [partner_name, ceili(maxf(left, 0.0))]
			_set_cols(false)
			_hint.text = "Esc bricht ab."
		&"ask":
			_title.text = "%s moechte tauschen - H nimmt an, Esc lehnt ab (%d s)" % [partner_name, ceili(maxf(left, 0.0))]
			_set_cols(false)
			_hint.text = "H annehmen - Esc ablehnen."
		&"open":
			_set_cols(true)
			_title.text = "Tausch mit %s" % partner_name
			(heads[0] as Label).text = "Du bietest"
			(heads[1] as Label).text = "%s bietet" % partner_name
			var mine := my_offer()
			var sel_txt := _stack_text(mine) if not mine.is_empty() else ("%d %s" % [sel_n, item_name(sel_item)] if sel_n > 0 and sel_item != &"" else "(nichts)")
			_mine.text = sel_txt
			_theirs.text = _stack_text(their_offer())
			_st_mine.text = "bereit" if ok_ids.has(my_id) else "wartet"
			_st_theirs.text = "bereit" if ok_ids.has(partner_id) else "wartet"
			_btn.disabled = not both_offer() or not escrow.is_empty()
			_btn.text = "Tauschen" if escrow.is_empty() else "Warte auf %s" % partner_name
			_hint.text = "Links/Rechts: Ware - Hoch/Runter: Menge (Umschalt = 5) - Enter: tauschen - Esc: abbrechen"

func _set_cols(show_cols: bool) -> void:
	for nm in ["TradeHead0", "TradeHead1", "TradeMine", "TradeTheirs", "TradeStateMine", "TradeStateTheirs"]:
		var n := _panel.find_child(nm, true, false) as Control
		if n != null:
			n.visible = show_cols
	_btn.visible = show_cols
