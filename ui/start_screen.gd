class_name StartScreen
extends CanvasLayer
## T350: Startbildschirm. Links Titel und eine runde Tafel mit einer Seite zur Zeit, rechts der gemalte Hintergrund (StartBackdrop).
##  haupt     Weiterspielen (letzter Stand), Welt waehlen, Neue Welt, Optionen, Beenden
##  waehlen   Einzelspieler (Welten auf diesem Rechner) | Im Hub (Liste vom Hub, Passwort, Beitreten)
##  neu       Einzelspieler (Name, Seed optional, Weltform) | Im Hub (dazu Passwort + Bestaetigung + Freigabe des Hubs; der HUB legt an)
##  optionen  Dein Name, Hub-Adresse, Formstufe, Grafik sparsam, Verbindung (Hub / Stufe 1 unter "Erweitert")
## T404: Welten loeschen: je Einzelspieler-Welt ein Knopf "Loeschen" (Taste Entf auf dem Weltknopf), im Hub "Welt loeschen ..." (oder Entf auf dem Hub-Knopf);
##  Rueckfrage mit Namen tippen (Hub zusaetzlich Anlege-Passwort); Einzelspieler-Welten gehen in den Papierkorb ("Papierkorb" unter der Liste).
## Tastatur: Pfeile/Tab bewegen den (sichtbaren) Fokus, Enter waehlt, Esc fuehrt eine Ebene zurueck (auf der Hauptseite: bleibt, kein toter Zustand).
## Die Tafel entscheidet nichts: ein Knopf setzt `action` ({"do": ...}); die Welt (world.gd _start_menu) fuehrt aus und meldet ueber show_info.

const ACCENT := Color(1.0, 0.86, 0.5)
const TEXT_COL := Color(0.94, 0.94, 0.96)
const MUTED := Color(0.70, 0.73, 0.78)
const BAD := Color(1.0, 0.62, 0.55)
const PANEL_BG := Color(0.06, 0.08, 0.12, 0.86)
const RADIUS := 14
const PAGES := ["haupt", "waehlen", "neu", "optionen"]
const PRESETS := [["Archipel gross (10 km)", &"archipel_gross"], ["Archipel (2,2 km, mehrere Inseln)", &"archipel"], ["Klein (1,1 km)", &"klein"]]

var nodes := {}          ## alle bedienbaren Teile (Pruefungen und world.gd)
var action := {}         ## letzte Wahl, world.gd holt ab und leert
var page := "haupt"
var solo_mode := {"waehlen": true, "neu": true}   ## Reiter je Seite: true = Einzelspieler, false = Im Hub
var _pages := {}
var _last_focus := {}    ## Seite -> Knopf, von dem aus sie geoeffnet wurde (Esc kehrt dorthin zurueck)
var _font_bold: FontVariation
var _scroll: ScrollContainer
var _fs := 18
var _del := {}           ## T404: offene Loeschfrage {mode: solo|hub|trash_empty, name}
var _hub_players := {}   ## T404: Hub-Liste: Name -> Zahl der Spieler

func _init() -> void:
	layer = 40
	name = "StartScreen"

func _ready() -> void:
	_build()
	show_page("haupt")

# ---------------------------------------------------------------- Aufbau

func _build() -> void:
	var vp := get_viewport().get_visible_rect().size
	_fs = maxi(15, int(round(16.0 * vp.y / 720.0)))
	_font_bold = FontVariation.new()
	_font_bold.base_font = ThemeDB.fallback_font
	_font_bold.variation_embolden = 0.8
	var root := Control.new()
	root.name = "Root"
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = _theme()
	add_child(root)
	var bd := StartBackdrop.new()
	bd.name = "Backdrop"
	root.add_child(bd)
	nodes["backdrop"] = bd
	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", int(vp.x * 0.06))
	margin.add_theme_constant_override("margin_top", int(vp.y * 0.045))
	margin.add_theme_constant_override("margin_bottom", int(vp.y * 0.05))
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(margin)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	col.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	col.custom_minimum_size = Vector2(maxf(460.0, vp.x * 0.38), 0)
	margin.add_child(col)
	col.add_child(_title_block())
	var card := PanelContainer.new()
	card.name = "Card"
	var sb := _box(PANEL_BG, RADIUS + 4)
	sb.border_color = Color(ACCENT, 0.30)
	sb.set_border_width_all(1)
	sb.shadow_color = Color(0, 0, 0, 0.45)
	sb.shadow_size = 14
	sb.set_content_margin_all(20)
	card.add_theme_stylebox_override("panel", sb)
	col.add_child(card)
	var scroll := ScrollContainer.new()   # kleine Fenster: die Seite rollt, der Fokus bleibt sichtbar
	scroll.name = "Scroll"
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	card.add_child(scroll)
	_scroll = scroll
	var stack := VBoxContainer.new()
	stack.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(stack)
	_pages["haupt"] = _page_main()
	_pages["waehlen"] = _page_choose()
	_pages["neu"] = _page_new()
	_pages["optionen"] = _page_options()
	for k in PAGES:
		_pages[k].name = "Page_" + k
		stack.add_child(_pages[k])
	var foot := _label("Pfeile/Tab waehlen  -  Enter bestaetigt  -  Esc zurueck", _fs - 3, Color(MUTED, 0.85))
	foot.name = "KeysHint"
	col.add_child(foot)

func _title_block() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 0)
	var t := Label.new()
	t.name = "Title"
	t.text = "ProcWorld"
	t.add_theme_font_override("font", _font_bold)
	t.add_theme_font_size_override("font_size", _fs * 3)
	t.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	t.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	t.add_theme_constant_override("shadow_offset_x", 0)
	t.add_theme_constant_override("shadow_offset_y", 3)
	t.add_theme_constant_override("shadow_outline_size", 8)
	v.add_child(t)
	var s := _label("Erkunden  -  Bauen  -  Zusammen spielen", _fs, ACCENT)
	s.name = "Subtitle"
	v.add_child(s)
	var ver := _label("Version %s  (Build %d)" % [Updater.version(), Updater.build()], _fs - 4, Color(MUTED, 0.8))
	v.add_child(ver)
	return v

## Thema: runde Knoepfe und Felder, Fokus mit goldenem Rand (gut sichtbar), Hover heller.
func _theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = _fs
	for cls in ["Button", "OptionButton", "CheckBox"]:
		th.set_stylebox("normal", cls, _box(Color(1, 1, 1, 0.07), RADIUS))
		th.set_stylebox("hover", cls, _box(Color(1, 1, 1, 0.14), RADIUS))
		th.set_stylebox("pressed", cls, _box(Color(ACCENT, 0.30), RADIUS))
		th.set_stylebox("hover_pressed", cls, _box(Color(ACCENT, 0.36), RADIUS))
		th.set_stylebox("disabled", cls, _box(Color(1, 1, 1, 0.03), RADIUS))
		var f := _box(Color(ACCENT, 0.10), RADIUS)
		f.border_color = ACCENT
		f.set_border_width_all(3)
		f.draw_center = true
		th.set_stylebox("focus", cls, f)
		th.set_color("font_color", cls, TEXT_COL)
		th.set_color("font_hover_color", cls, Color.WHITE)
		th.set_color("font_focus_color", cls, Color.WHITE)
		th.set_color("font_pressed_color", cls, ACCENT)
		th.set_color("font_hover_pressed_color", cls, ACCENT)
		th.set_color("font_disabled_color", cls, Color(MUTED, 0.5))
	for st in ["normal", "hover", "pressed", "hover_pressed"]:   # Kaestchen: ohne Hintergrund, der Fokusrahmen reicht
		th.set_stylebox(st, "CheckBox", _box(Color(1, 1, 1, 0.0), RADIUS))
	th.set_icon("unchecked", "CheckBox", _check_icon(false))   # helles, rundes Kaestchen (das dunkle Standardkaestchen verschwand auf der Tafel)
	th.set_icon("checked", "CheckBox", _check_icon(true))
	var le := _box(Color(0, 0, 0, 0.30), RADIUS - 4)
	le.border_color = Color(1, 1, 1, 0.16)
	le.set_border_width_all(1)
	th.set_stylebox("normal", "LineEdit", le)
	var lf := le.duplicate() as StyleBoxFlat
	lf.border_color = ACCENT
	lf.set_border_width_all(3)
	th.set_stylebox("focus", "LineEdit", lf)
	th.set_color("font_color", "LineEdit", TEXT_COL)
	th.set_color("font_placeholder_color", "LineEdit", Color(MUTED, 0.65))
	th.set_color("caret_color", "LineEdit", ACCENT)
	th.set_color("font_color", "Label", TEXT_COL)
	var sep := StyleBoxLine.new()
	sep.color = Color(1, 1, 1, 0.12)
	sep.thickness = 1
	th.set_stylebox("separator", "HSeparator", sep)
	return th

## Rundes Kaestchen als Bild (Rand hell, angehakt gold gefuellt mit dunklem Haken), Groesse nach der Schrift.
func _check_icon(on: bool) -> ImageTexture:
	var n := int(_fs * 1.25)
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var r := n * 0.28
	var c := Vector2(n, n) * 0.5
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5) - c
			var q := Vector2(maxf(absf(p.x) - (n * 0.5 - r - 1.0), 0.0), maxf(absf(p.y) - (n * 0.5 - r - 1.0), 0.0))
			var d := q.length() - r   # Abstand zur Kante des runden Quadrats (negativ = innen)
			var col := Color(0, 0, 0, 0)
			if on and d < 0.0:
				col = ACCENT
			elif d < 0.0 and d > -2.2:
				col = Color(TEXT_COL, 0.85)
			elif d < 0.0:
				col = Color(1, 1, 1, 0.06)
			if d >= 0.0 and d < 1.0:
				col = Color(ACCENT if on else Color(TEXT_COL, 0.85), 1.0 - d)
			img.set_pixel(x, y, col)
	if on:   # Haken
		var a := Vector2(n * 0.26, n * 0.52)
		var b := Vector2(n * 0.43, n * 0.70)
		var e := Vector2(n * 0.76, n * 0.32)
		for t in 40:
			for seg in [[a, b], [b, e]]:
				var pt: Vector2 = seg[0].lerp(seg[1], t / 39.0)
				for oy in range(-1, 2):
					for ox in range(-1, 2):
						var px := clampi(int(pt.x) + ox, 0, n - 1)
						var py := clampi(int(pt.y) + oy, 0, n - 1)
						img.set_pixel(px, py, Color(0.10, 0.10, 0.14))
	return ImageTexture.create_from_image(img)

func _box(c: Color, r: int) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = c
	b.set_corner_radius_all(r)
	b.corner_detail = 8
	b.content_margin_left = 16
	b.content_margin_right = 16
	b.content_margin_top = 8
	b.content_margin_bottom = 8
	b.anti_aliasing = true
	return b

func _label(t: String, fs: int, c: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	return l

func _heading(box: Control, t: String) -> Label:
	var l := _label(t, _fs + 6, ACCENT)
	l.add_theme_font_override("font", _font_bold)
	box.add_child(l)
	return l

func _edit(box: Control, key: String, hint: String, text := "", secret := false) -> LineEdit:
	var e := LineEdit.new()
	e.name = key
	e.placeholder_text = hint
	e.text = text
	e.secret = secret
	e.keep_editing_on_text_submit = true   # nach Enter und einer Meldung gleich weitertippen koennen
	e.custom_minimum_size = Vector2(0, _fs * 2.1)
	box.add_child(e)
	nodes[key] = e
	return e

func _field(box: Control, caption: String, key: String, hint: String, text := "", secret := false) -> LineEdit:
	box.add_child(_label(caption, _fs - 3, MUTED))
	return _edit(box, key, hint, text, secret)

func _button(box: Control, key: String, text: String, big := false) -> Button:
	var b := Button.new()
	b.name = key
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT if big else HORIZONTAL_ALIGNMENT_CENTER
	b.custom_minimum_size = Vector2(0, _fs * (2.9 if big else 2.2))
	if big:
		b.add_theme_font_size_override("font_size", _fs + 3)
	box.add_child(b)
	nodes[key] = b
	return b

func _info(box: Control, key: String) -> Label:
	var l := _label("", _fs - 2, MUTED)
	l.name = key
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.visible = false   # erst mit Text sichtbar (keine leere Luecke)
	box.add_child(l)
	nodes[key] = l
	return l

## Zwei Reiter (Einzelspieler | Im Hub) fuer die Seiten "waehlen" und "neu".
func _tabs(box: Control, pg: String) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	var group := ButtonGroup.new()
	for solo in [true, false]:
		var b := Button.new()
		b.name = "%s_tab_%s" % [pg, "solo" if solo else "hub"]
		b.text = "Einzelspieler" if solo else "Im Hub"
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = solo
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, _fs * 2.2)
		var s: bool = solo
		b.pressed.connect(func(): set_mode(pg, s))
		row.add_child(b)
		nodes[b.name] = b

func _back(box: Control, pg: String) -> void:
	var sp := Control.new()
	sp.custom_minimum_size = Vector2(0, 4)
	box.add_child(sp)
	var b := _button(box, pg + "_back", "Zurueck")
	b.pressed.connect(back)

# ---------------------------------------------------------------- Seiten

func _page_main() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var cont := _button(v, "continue", "", true)
	cont.custom_minimum_size.y = _fs * 3.6
	var lines := VBoxContainer.new()   # zwei Zeilen: "Weiterspielen" und was weitergeht
	lines.set_anchors_preset(Control.PRESET_FULL_RECT)
	lines.offset_left = 16
	lines.alignment = BoxContainer.ALIGNMENT_CENTER
	lines.add_theme_constant_override("separation", 0)
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cont.add_child(lines)
	var main := _label("Weiterspielen", _fs + 3, TEXT_COL)
	main.name = "continue_title"
	lines.add_child(main)
	var sub := _label("", _fs - 3, ACCENT)
	sub.name = "continue_sub"
	lines.add_child(sub)
	nodes["continue_sub"] = sub
	nodes["continue_title"] = main
	cont.pressed.connect(func(): action = {"do": "continue"})
	var ch := _button(v, "choose", "Welt waehlen", true)
	ch.pressed.connect(func(): open("waehlen", ch))
	var nw := _button(v, "new_world", "Neue Welt", true)
	nw.pressed.connect(func(): open("neu", nw))
	var op := _button(v, "options", "Optionen", true)
	op.pressed.connect(func(): open("optionen", op))
	var q := _button(v, "quit", "Beenden", true)
	q.pressed.connect(func(): action = {"do": "quit"})
	_info(v, "main_info")
	return v

func _page_choose() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_heading(v, "Welt waehlen")
	_tabs(v, "waehlen")
	_delete_box(v)
	# Einzelspieler: Liste der Welten auf diesem Rechner
	var solo := VBoxContainer.new()
	solo.name = "SoloBox"
	solo.add_theme_constant_override("separation", 6)
	v.add_child(solo)
	nodes["choose_solo_box"] = solo
	var sc := ScrollContainer.new()
	sc.name = "SoloScroll"
	nodes["solo_scroll"] = sc
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	solo.add_child(sc)
	var list := VBoxContainer.new()
	list.name = "SoloList"
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	sc.add_child(list)
	nodes["solo_list"] = list
	_info(solo, "solo_info")
	var tr := _button(solo, "trash_open", "Papierkorb")
	tr.pressed.connect(func(): action = {"do": "trash_open"})
	_trash_box(v)
	# Hub: Liste vom Hub, Weltname, Passwort, Beitreten
	var hub := VBoxContainer.new()
	hub.name = "HubBox"
	hub.add_theme_constant_override("separation", 6)
	v.add_child(hub)
	nodes["choose_hub_box"] = hub
	var hrow := HBoxContainer.new()
	hub.add_child(hrow)
	var hl := _label("", _fs - 3, MUTED)
	hl.name = "hub_addr"
	hl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hl.clip_text = true
	hrow.add_child(hl)
	nodes["hub_addr"] = hl
	var rf := _button(hrow, "hub_refresh", "Aktualisieren")
	rf.pressed.connect(func(): action = {"do": "hub_list"})
	_info(hub, "info")   # T404: oben statt unten - eine Meldung (Loeschen abgelehnt, Beitritt) lag sonst unterhalb des sichtbaren Kartenrands
	var hlist := HFlowContainer.new()
	hlist.name = "HubList"
	hlist.add_theme_constant_override("h_separation", 6)
	hlist.add_theme_constant_override("v_separation", 6)
	hub.add_child(hlist)
	nodes["hub_list"] = hlist
	_field(hub, "Welt", "welt", "Weltname")
	var pw := _field(hub, "Passwort der Welt", "pw", "Passwort", "", true)
	var keep := CheckBox.new()
	keep.name = "pw_keep"
	keep.text = "Passwort merken (Klartext im Spielordner)"
	keep.tooltip_text = "Wird im Klartext im Spielordner gespeichert (join.cfg), nicht verschluesselt."
	keep.focus_mode = Control.FOCUS_ALL
	keep.add_theme_font_size_override("font_size", _fs - 2)
	hub.add_child(keep)
	nodes["pw_keep"] = keep
	var jb := _button(hub, "join", "Beitreten")
	jb.pressed.connect(func(): action = {"do": "join"})
	var hd := _button(hub, "hub_delete", "Welt loeschen ...")   # T404: die Welt aus dem Feld "Welt" (Anlege-Passwort noetig)
	hd.pressed.connect(func(): action = {"do": "delete_ask", "mode": "hub", "name": (nodes["welt"] as LineEdit).text.strip_edges()})
	pw.text_submitted.connect(func(_t): action = {"do": "join"})
	_back(v, "waehlen")
	return v

## T404: Rueckfrage zum Loeschen: Name tippen (Hub: dazu das Anlege-Passwort); Papierkorb leeren fragt ohne Namen.
func _delete_box(v: Control) -> void:
	var b := VBoxContainer.new()
	b.name = "DeleteBox"
	b.add_theme_constant_override("separation", 6)
	b.visible = false
	v.add_child(b)
	nodes["del_box"] = b
	var t := _label("", _fs, TEXT_COL)
	t.name = "del_title"
	t.autowrap_mode = TextServer.AUTOWRAP_WORD
	b.add_child(t)
	nodes["del_title"] = t
	var e := _edit(b, "del_text", "Name der Welt")
	var p := _edit(b, "del_pw", "Anlege-Passwort des Hubs", "", true)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	b.add_child(row)
	var ok := _button(row, "del_ok", "Loeschen")
	ok.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var no := _button(row, "del_cancel", "Abbrechen")
	no.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var send := func(): action = {"do": "delete_do", "mode": _del.get("mode", ""), "name": _del.get("name", ""), "typed": e.text, "pw": p.text}
	ok.pressed.connect(send)
	e.text_submitted.connect(func(_t): send.call())
	p.text_submitted.connect(func(_t): send.call())
	no.pressed.connect(close_delete)
	_info(b, "del_info")

## T404: Papierkorb: gelöschte Einzelspieler-Welten, je Zeile "Wiederherstellen"; "Papierkorb leeren" fragt noch einmal.
func _trash_box(v: Control) -> void:
	var b := VBoxContainer.new()
	b.name = "TrashBox"
	b.add_theme_constant_override("separation", 6)
	b.visible = false
	v.add_child(b)
	nodes["trash_box"] = b
	var h := _label("Papierkorb", _fs + 2, ACCENT)
	h.add_theme_font_override("font", _font_bold)
	b.add_child(h)
	var l := VBoxContainer.new()
	l.name = "TrashList"
	l.add_theme_constant_override("separation", 6)
	b.add_child(l)
	nodes["trash_list"] = l
	var em := _button(b, "trash_empty", "Papierkorb leeren")
	em.pressed.connect(func(): action = {"do": "trash_empty_ask"})
	_info(b, "trash_info")
	var back_b := _button(b, "trash_close", "Zurueck zur Liste")
	back_b.pressed.connect(close_trash)

## Papierkorb-Zeilen neu fuellen.
func fill_trash(items: Array) -> void:
	var l: VBoxContainer = nodes["trash_list"]
	for c in l.get_children():
		l.remove_child(c)
		c.queue_free()
	var i := 0
	for it in items:
		var rb := Button.new()
		rb.name = "Trash_%d" % i
		var when := Time.get_datetime_string_from_unix_time(int(it.get("deleted_at", 0))).replace("T", " ")
		rb.text = "%s   (geloescht %s)  -  Wiederherstellen" % [str(it["name"]), when]
		rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		rb.focus_mode = Control.FOCUS_ALL
		rb.custom_minimum_size = Vector2(0, _fs * 2.3)
		rb.clip_text = true
		var f := str(it["folder"])
		rb.pressed.connect(func(): action = {"do": "trash_restore", "folder": f})
		l.add_child(rb)
		i += 1
	(nodes["trash_empty"] as Button).disabled = items.is_empty()
	show_info("trash_info", "Der Papierkorb ist leer." if items.is_empty() else "%d Welt(en) im Papierkorb. Ein Klick holt sie zurueck." % items.size())

func open_trash(items: Array) -> void:
	fill_trash(items)
	nodes["choose_solo_box"].visible = false
	nodes["trash_box"].visible = true
	(nodes["trash_empty"] as Button).grab_focus() if not (nodes["trash_empty"] as Button).disabled else (nodes["trash_close"] as Button).grab_focus()

func close_trash() -> void:
	nodes["trash_box"].visible = false
	nodes["choose_solo_box"].visible = solo_mode["waehlen"]
	(nodes["trash_open"] as Button).grab_focus()

func trash_open_now() -> bool:
	return nodes.has("trash_box") and (nodes["trash_box"] as Control).visible

## Rueckfrage zeigen. mode: "solo" | "hub" | "trash_empty"; `count` nur fuer trash_empty.
func ask_delete(mode: String, wname: String, count := 0) -> void:
	_del = {"mode": mode, "name": wname}
	var t: Label = nodes["del_title"]
	var e: LineEdit = nodes["del_text"]
	var p: LineEdit = nodes["del_pw"]
	e.text = ""
	p.text = ""
	e.visible = mode != "trash_empty"
	p.visible = mode == "hub"
	(nodes["del_ok"] as Button).text = "Endgueltig leeren" if mode == "trash_empty" else "Loeschen"
	if mode == "trash_empty":
		t.text = "Papierkorb leeren? %d Welt(en) werden endgueltig geloescht - das geht nicht zurueck." % count
	else:
		t.text = "Welt '%s' loeschen? Tippe den Namen%s" % [wname, " und das Anlege-Passwort des Hubs" if mode == "hub" else ""]
		e.placeholder_text = wname
	show_info("del_info", "")
	nodes["choose_solo_box"].visible = false
	nodes["choose_hub_box"].visible = false
	nodes["trash_box"].visible = false
	nodes["del_box"].visible = true
	(e if e.visible else nodes["del_cancel"] as Control).grab_focus()

func close_delete() -> void:
	if not delete_open():
		return
	var mode: String = _del.get("mode", "")
	_del = {}
	nodes["del_box"].visible = false
	var solo: bool = solo_mode["waehlen"]
	nodes["choose_solo_box"].visible = solo and mode != "trash_empty"
	nodes["choose_hub_box"].visible = not solo
	nodes["trash_box"].visible = mode == "trash_empty"
	if mode == "trash_empty":
		(nodes["trash_empty"] as Button).grab_focus()
	elif solo:
		(nodes["trash_open"] as Button).grab_focus()
	else:
		(nodes["hub_delete"] as Button).grab_focus()

func delete_open() -> bool:
	return nodes.has("del_box") and (nodes["del_box"] as Control).visible

func hub_players(wname: String) -> int:
	return int(_hub_players.get(wname, 0))

func _page_new() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_heading(v, "Neue Welt")
	_tabs(v, "neu")
	_field(v, "Name der Welt (3-24 Zeichen)", "new_name", "z. B. Sonneninsel", SoloWorlds.suggest())
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	var c1 := VBoxContainer.new()
	c1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(c1)
	_field(c1, "Seed (optional)", "seed", "zufaellig")
	var c2 := VBoxContainer.new()
	c2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	c2.size_flags_stretch_ratio = 1.4
	row.add_child(c2)
	c2.add_child(_label("Weltform", _fs - 3, MUTED))
	var preset := OptionButton.new()   # T88/T127: Zuordnung ueber die Metadaten, nie ueber die Position
	preset.name = "preset"
	preset.focus_mode = Control.FOCUS_ALL
	for entry: Array in PRESETS:
		preset.add_item(entry[0])
		preset.set_item_metadata(preset.item_count - 1, entry[1])
	preset.select(0)
	preset.custom_minimum_size = Vector2(0, _fs * 2.1)
	preset.clip_text = true
	c2.add_child(preset)
	nodes["preset"] = preset
	var hub := VBoxContainer.new()   # nur im Reiter "Im Hub"
	hub.name = "NewHubBox"
	hub.add_theme_constant_override("separation", 6)
	v.add_child(hub)
	nodes["new_hub_box"] = hub
	hub.add_child(_label("Passwort fuer Mitspieler (mindestens 6 Zeichen)", _fs - 3, MUTED))
	var prow := HBoxContainer.new()
	prow.add_theme_constant_override("separation", 10)
	hub.add_child(prow)
	for k in [["new_pw", "Passwort"], ["new_pw2", "wiederholen"]]:
		var e := _edit(prow, k[0], k[1], "", true)
		e.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_field(hub, "Freigabe des Hubs (Anlege-Passwort vom Betreiber)", "create_pw", "Anlege-Passwort", "", true)
	var nb := _button(v, "new", "Welt anlegen und losspielen")
	nb.pressed.connect(func(): action = {"do": "new"})
	for k in ["new_name", "seed", "new_pw", "new_pw2", "create_pw"]:
		(nodes[k] as LineEdit).text_submitted.connect(func(_t): action = {"do": "new"})
	_info(v, "new_info")
	_back(v, "neu")
	return v

func _page_options() -> Control:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	_heading(v, "Optionen")
	var cfg := WorldJoin.load_cfg()
	_field(v, "Dein Name (sehen die Mitspieler)", "name", "Dein Name", cfg["name"])
	_field(v, "Hub-Adresse", "url", "tls://...", cfg["url"])
	v.add_child(_label("Formen der Welt", _fs - 3, MUTED))
	var form := OptionButton.new()   # T341: gleiche Einstellung wie F1 > Einstellungen
	form.name = "form"
	form.focus_mode = Control.FOCUS_ALL
	for i in FormStyle.NAMES.size():
		form.add_item(str(FormStyle.NAMES[i]))
	form.select(clampi(PlayerSettings.get_int(FormStyle.KEY), 0, FormStyle.NAMES.size() - 1))
	form.item_selected.connect(func(i: int):
		PlayerSettings.set_int(FormStyle.KEY, i)
		FormStyle.load_from_settings())
	v.add_child(form)
	nodes["form"] = form
	var gfx := CheckBox.new()   # T235
	gfx.name = "gfx"
	gfx.text = "Grafik sparsam (fuer schwache Rechner)"
	gfx.focus_mode = Control.FOCUS_ALL
	gfx.button_pressed = PlayerSettings.get_bool("gfx_low")
	gfx.toggled.connect(func(on: bool): PlayerSettings.set_bool("gfx_low", on))
	v.add_child(gfx)
	nodes["gfx"] = gfx
	var hubc := CheckBox.new()   # T110; T145: Vorgabe an
	hubc.name = "hub"
	hubc.text = "Mit anderen spielen (Hub)"
	hubc.focus_mode = Control.FOCUS_ALL
	hubc.button_pressed = true
	v.add_child(hubc)
	nodes["hub"] = hubc
	var adv := Button.new()   # T145: Stufe 1 (Welt-Server mit Sperre) nur hier
	adv.name = "advanced"
	adv.text = "Erweitert >"
	adv.flat = true
	adv.focus_mode = Control.FOCUS_ALL
	adv.alignment = HORIZONTAL_ALIGNMENT_LEFT
	v.add_child(adv)
	nodes["advanced"] = adv
	var adv_box := VBoxContainer.new()
	adv_box.visible = false
	v.add_child(adv_box)
	nodes["adv_box"] = adv_box
	var s1 := CheckBox.new()
	s1.name = "stage1"
	s1.text = "Nur Welt-Server (Stufe 1: Sperre, Hochladen; Adresse http://...)"
	s1.focus_mode = Control.FOCUS_ALL
	s1.add_theme_font_size_override("font_size", _fs - 2)
	adv_box.add_child(s1)
	nodes["stage1"] = s1
	adv.pressed.connect(func():
		adv_box.visible = not adv_box.visible
		adv.text = "Erweitert v" if adv_box.visible else "Erweitert >")
	s1.toggled.connect(func(on: bool):
		if on:
			hubc.button_pressed = false)
	hubc.toggled.connect(func(on: bool):
		if on:
			s1.button_pressed = false
		elif not adv_box.visible:
			adv_box.visible = true   # ohne Hub fuehrt der Weg ueber Erweitert
			adv.text = "Erweitert v")
	_back(v, "optionen")
	return v

# ---------------------------------------------------------------- Bedienung

func open(pg: String, from: Control = null) -> void:
	if from != null:
		_last_focus[pg] = from
	show_page(pg)

func show_page(pg: String) -> void:
	if not _pages.has(pg):
		return
	if page == "optionen" and pg != "optionen":
		WorldJoin.save_cfg((nodes["url"] as LineEdit).text.strip_edges(), (nodes["welt"] as LineEdit).text.strip_edges(), (nodes["name"] as LineEdit).text.strip_edges())
	page = pg
	for k in _pages:
		_pages[k].visible = k == pg
	if pg in solo_mode:
		set_mode(pg, solo_mode[pg])
	if pg == "waehlen":
		(nodes["hub_addr"] as Label).text = "Hub: %s   -   du spielst als %s" % [(nodes["url"] as LineEdit).text, (nodes["name"] as LineEdit).text]
	_focus_first()

## Hoehe der Karte = Hoehe der Seite, hoechstens bis kurz vor den Tastenhinweis (darueber rollt sie).
func _fit_card() -> void:
	if _scroll == null:
		return
	var need := (_pages[page] as Control).get_combined_minimum_size().y
	var vp := get_viewport().get_visible_rect().size
	var avail := vp.y - _scroll.get_global_rect().position.y - vp.y * 0.05 - _fs * 3.2
	_scroll.custom_minimum_size.y = clampf(need, 60.0, maxf(avail, 120.0))

## Reiter Einzelspieler/Hub einer Seite umschalten.
func set_mode(pg: String, solo: bool) -> void:
	solo_mode[pg] = solo
	(nodes["%s_tab_solo" % pg] as Button).set_pressed_no_signal(solo)
	(nodes["%s_tab_hub" % pg] as Button).set_pressed_no_signal(not solo)
	if pg == "waehlen":
		if delete_open():
			close_delete()
		nodes["trash_box"].visible = false
		nodes["choose_solo_box"].visible = solo
		nodes["choose_hub_box"].visible = not solo
		if not solo and page == "waehlen":
			action = {"do": "hub_list"}   # Liste beim Oeffnen holen
	else:
		nodes["new_hub_box"].visible = not solo
		(nodes["new"] as Button).text = "Welt anlegen und losspielen" if solo else "Welt im Hub anlegen und beitreten"

## Esc: eine Ebene zurueck. Auf der Hauptseite bleibt alles, wie es ist.
func back() -> void:
	if delete_open():   # T404: erst die Rueckfrage, dann der Papierkorb, dann die Seite
		close_delete()
		return
	if trash_open_now():
		close_trash()
		return
	if page == "haupt":
		_focus_first()
		return
	var from: Control = _last_focus.get(page)
	show_page("haupt")
	if from != null and is_instance_valid(from):
		from.grab_focus()

func _focus_first() -> void:
	var first: Control = null
	match page:
		"haupt":
			first = nodes["continue"] if not (nodes["continue"] as Button).disabled else nodes["choose"]
		"waehlen":
			first = nodes["waehlen_tab_solo"] if solo_mode["waehlen"] else nodes["waehlen_tab_hub"]
		"neu":
			first = nodes["new_name"]
		"optionen":
			first = nodes["name"]
	if first != null and first.is_inside_tree():
		first.grab_focus()

func _process(_d: float) -> void:
	_fit_card()   # Seitenhoehe aendert sich mit Reitern, Meldungen, Listen

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_DELETE and page == "waehlen":   # T404: Entf auf einem Weltknopf
		var f := get_viewport().gui_get_focus_owner()
		if f != null and f.has_meta("del_mode") and not delete_open():
			action = {"do": "delete_ask", "mode": str(f.get_meta("del_mode")), "name": str(f.get_meta("del_name"))}
			get_viewport().set_input_as_handled()
			return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		back()
		get_viewport().set_input_as_handled()

func _input(event: InputEvent) -> void:
	# Esc auch dann, wenn ein Eingabefeld den Fokus hat (LineEdit schluckt Esc sonst nicht, OptionButton-Liste schon selbst)
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		var f := get_viewport().gui_get_focus_owner()
		if f is LineEdit:
			back()
			get_viewport().set_input_as_handled()

func take_action() -> Dictionary:
	var a := action
	action = {}
	return a

func show_info(key: String, text: String, bad := false) -> void:
	var l: Label = nodes[key]
	l.text = text
	l.visible = text != ""
	l.add_theme_color_override("font_color", BAD if bad else MUTED)

## Weiterspielen: Untertitel und ob es geht.
func set_continue(text: String, enabled: bool) -> void:
	var b: Button = nodes["continue"]
	b.disabled = not enabled
	(nodes["continue_sub"] as Label).text = text
	(nodes["continue_sub"] as Label).add_theme_color_override("font_color", ACCENT if enabled else Color(MUTED, 0.7))
	(nodes["continue_title"] as Label).add_theme_color_override("font_color", TEXT_COL if enabled else Color(MUTED, 0.55))
	if page == "haupt":
		_focus_first()

## Einzelspieler-Liste neu fuellen: ein Knopf je Welt (Name, Weltform, Seed). Ein Klick startet sie.
func fill_solo(entries: Array) -> void:
	var list: VBoxContainer = nodes["solo_list"]
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	var i := 0
	for e in entries:
		var row := HBoxContainer.new()   # T404: Weltknopf + Loeschen
		row.name = "SoloRow_%d" % i
		row.add_theme_constant_override("separation", 6)
		list.add_child(row)
		var b := Button.new()
		b.name = "Solo_%d" % i
		var form := ""
		for p in PRESETS:
			if str(p[1]) == str(e.get("preset", "")):
				form = str(p[0]).get_slice(" (", 0)
		var what := "(bisheriger Spielstand)"
		if form != "":
			what = "(%s, Seed %d)" % [form, int(e.get("seed", 0))]
		b.text = "%s   %s" % [str(e["name"]), what]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_ALL
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.clip_text = true
		b.custom_minimum_size = Vector2(0, _fs * 2.3)
		b.set_meta("del_mode", "solo")
		b.set_meta("del_name", str(e["name"]))
		var en: Dictionary = e
		b.pressed.connect(func(): action = {"do": "solo", "entry": en})
		row.add_child(b)
		var d := Button.new()
		d.name = "SoloDel_%d" % i
		d.text = "Loeschen"
		d.focus_mode = Control.FOCUS_ALL
		d.custom_minimum_size = Vector2(_fs * 6.0, _fs * 2.3)
		d.set_meta("del_mode", "solo")
		d.set_meta("del_name", str(e["name"]))
		var nm := str(e["name"])
		d.pressed.connect(func(): action = {"do": "delete_ask", "mode": "solo", "name": nm})
		row.add_child(d)
		i += 1
	(nodes["solo_scroll"] as ScrollContainer).custom_minimum_size.y = minf(entries.size(), 6) * (_fs * 2.3 + 6)
	show_info("solo_info", "Noch keine Welt auf diesem Rechner - unter 'Neue Welt' anlegen." if entries.is_empty() else "Klick oder Enter startet die Welt.")

## Hub-Liste neu fuellen (Namen mit Spielerzahl). Ein Klick setzt den Weltnamen und springt ins Passwortfeld.
func fill_hub(worlds: Array) -> void:
	var list: HFlowContainer = nodes["hub_list"]
	for c in list.get_children():
		list.remove_child(c)
		c.queue_free()
	_hub_players = {}
	for w in worlds:
		var b := Button.new()
		var n := str(w.get("name", ""))
		_hub_players[n] = int(w.get("players", 0))
		b.set_meta("del_mode", "hub")
		b.set_meta("del_name", n)
		b.name = "Hub_" + n.validate_node_name()
		b.text = n + ("  (%d)" % int(w.get("players", 0)) if int(w.get("players", 0)) > 0 else "")
		b.focus_mode = Control.FOCUS_ALL
		b.pressed.connect(func():
			(nodes["welt"] as LineEdit).text = n
			(nodes["pw"] as LineEdit).grab_focus())
		list.add_child(b)

func hub_names() -> Array:
	var out := []
	for c in (nodes["hub_list"] as HFlowContainer).get_children():
		if not c.is_queued_for_deletion():
			out.append(str((c as Button).text).get_slice("  (", 0))
	return out

func preset_id() -> StringName:
	var opt: OptionButton = nodes["preset"]
	return StringName(opt.get_item_metadata(opt.selected))
