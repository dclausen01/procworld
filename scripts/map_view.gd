class_name MapView
extends Control

## T71: Kartenansicht (Taste M), nur mit der Verwitterten Karte. T172: zoombar und verschiebbar.
## Rahmen VIEW x VIEW Pixel. Zoom 1x zeigt die ganze Welt plus EDGE_FRAC Rand ringsum (so liegt auch ein Spieler am Weltrand nie naeher als EDGE_FRAC am
## Bildrand); 2x/4x/8x halbieren jeweils den Ausschnitt. Mausrad zoomt um den Punkt unter dem Mauszeiger, Ziehen und Pfeiltasten verschieben, C / Pos1
## zentriert auf den Spieler. Der Spielerpunkt bleibt immer mindestens EDGE_FRAC der Bildbreite vom Rand entfernt (der Ausschnitt rueckt nach).
## T374: zweite Ansicht "Weltkarte" (Taste G, W gehoert dem Laufen; die Karte ist nicht modal): das Segmentraster (-MAX_IJ..+MAX_IJ) als Felder von `spacing`
## Seitenlaenge. Besuchte Segmente (Segments.visited: auf dem Land gestanden) mit Silhouette aus dem Seed (Silhouette.land_mask im Thread, nichts wird geladen),
## Name, Modulzahl und POI-Symbol; unbesuchte als leere gestrichelte Felder (kein Spoilern der Form); das aktuelle hervorgehoben. Zoom, Ziehen, C, Pfeile
## wirken in beiden Ansichten gleich; Massstab in km. Norden ist immer oben (N gehoert dem Ton).
## Ausserhalb der Welt: offenes Wasser mit Schraffur, Randlinie und "Rand der Welt". Massstabsbalken unten links.
const VIEW := 512             ## Rahmen (Pixel je Seite)
const RES := 256              ## Rechenaufloesung des Ausschnitts (gezeigt 2x)
const EDGE_FRAC := 0.08
const ZOOMS := [1, 2, 4, 8]
const PAN_SPEED := 320.0      ## Pfeiltasten: Pixel je Sekunde
const RERENDER_S := 0.15

var map: ExploreMap
var field: HeightField
var ruins: Ruins
var pois: Pois
var villagers: Villagers   ## T324: Kartentipps und bekannte Inselnamen
var builder: Builder
var player: PlayerController
var is_open := false
var marker_count := 0
var zoom := 1.0               ## T174 Etappe 3: Gleitkomma - unter 1x liegt die Archipel-Uebersicht (3 x 3 Segmente)
var segments: Segments        ## T174 Etappe 3: Nachbar-Umrisse (blass, ohne Aufdeckung)
const OUTLINE_COL := Color(0.80, 0.83, 0.88)   ## blass, deckend (keine Gelaendefarbe: Nachbarn sind nicht aufgedeckt)
var center := Vector2.ZERO    ## Weltpunkt (x, z) in der Bildmitte
var _tex: TextureRect
var _dim: ColorRect
var _title: Label
var _bg: ColorRect            ## T374: Wasserflaeche der Weltkarte (ersetzt das Gelaendebild)
var world_mode := false       ## T374: Weltkarte statt Inselkarte
var _mode_zoom := 1.0         ## Zoom und Mitte der gerade NICHT gezeigten Ansicht
var _mode_center := Vector2.ZERO
## T390: Inseln der Weltkarte werden ueberzeichnet (gemeinsamer Faktor, damit die Groessenverhaeltnisse bleiben): die laengste Seite der kleinsten sichtbaren
## Silhouette soll WORLD_MIN_PX haben, der Faktor ist hoechstens WORLD_MAX_F und so, dass die Insel in ihr Feld passt (WORLD_FIT). Unter der Karte steht dann
## "Inseln vergroessert dargestellt". Marker im aktuellen Feld (Spieler, Mitspieler) werden mit demselben Faktor um die Feldmitte gerechnet.
const WORLD_MIN_PX := 90.0
const WORLD_MAX_F := 2.5
const WORLD_FIT := 0.9
const WORLD_START_ZOOM := 2.0   ## die Weltkarte oeffnet bei 2x auf dem Spieler: bei 1x (ganzes Raster) ist ein Feld nur ~86 px breit
const NOTE_TEXT := "Inseln vergroessert dargestellt"
var enlarge := true             ## false: massstabsgetreu (Pruefstand: Bildzeit-Vergleich)
var world_f := 1.0              ## Faktor im letzten Bild
var _note: Label
var _cur_seen := Vector2i.ZERO   ## T374: Segment beim letzten Bild (der Ausschnitt der Weltkarte folgt einem Wechsel)
var world_cells: Array[Dictionary] = []   ## im letzten Bild: {ij, key, rect, visited, current, name, modules, poi, land_cells} (Pruefstand)
const WORLD_WATER := Color(0.12 * 0.85, 0.30 * 0.85, 0.52 * 0.85)   ## T375: wie das offene Meer der Inselkarte (ExploreMap.SEA_COAST x 85 %)
const WORLD_LAND := Color(0.78, 0.86, 0.60)       ## Inselfarbe (Silhouette)
const WORLD_COAST := Color(0.97, 0.98, 0.80)      ## Kuestenlinie der Silhouette
const WORLD_FIELD := Color(0.14, 0.34, 0.58)      ## besuchtes Feld (etwas heller als das Wasser)
const WORLD_DASH := Color(0.55, 0.64, 0.74)       ## unbesuchtes Feld, gestrichelt
const WORLD_CUR := Color(1.0, 0.88, 0.25)         ## aktuelles Segment
var _edge_label: Label
var _you: Control             ## T102: Spielerpunkt, Blickstrich, Randlinie, Massstab - jedes Bild neu gezeichnet
var _frame_pos := Vector2.ZERO
var _rendered_center := Vector2.INF
var _rendered_zoom := -1.0
var _revealed_seen := -1
var _since_render := 0.0
var _dirty := true
var _drag := false
var _prev_mouse_mode := Input.MOUSE_MODE_CAPTURED
var _marks: Array[Dictionary] = []
## T238: Mitspieler (Punkt in Spielerfarbe mit Namen, gedrosselt auf 10 Hz). `remote` setzt die Welt im Mehrspieler.
var remote: RemotePlayers:
	set(v):
		remote = v
		feed.remote = v
var feed := RemotePlayers.MapFeed.new()
## T367: eigene Markierungen (Symbol, Kurzname, Entfernung; ausserhalb des Ausschnitts am Rand mit Pfeil), geteilte der Mitspieler und die Liste daneben.
signal mark_edit(i: int)
const MARK_COL := Color(0.35, 0.92, 1.0)
const MARK_INSET := 14.0
const MARK_FONT := 13
var marks: MapMarks:
	set(v):
		marks = v
		if marks != null:
			marks.changed.connect(_rebuild_list)
var signals: SmokeSignal      ## T552
var mate_marks := {}          ## Spieler-id -> Array (MapMarks.unpack)
var mark_shown: Array[Dictionary] = []   ## im letzten Bild: {own, i, px, edge, dist, text} (Pruefstand)
var _list: PanelContainer
var _rows: VBoxContainer
var _head: Label
var _share: CheckBox
var _list_t := 0.0
const MATE_R := 5.0          ## Punktradius (px)
const MATE_FONT := 16        ## Namensschrift (px)
var mate_dots: Array[Dictionary] = []   ## im letzten Bild: [{id, name, px: Vector2, color, label: Rect2}] (Pruefstand)
var mate_hint := ""                     ## Hinweiszeile fuer Mitspieler in anderen Segmenten ("" = keiner)

func _ready() -> void:
	name = "MapView"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	var clip := Control.new()
	clip.name = "Frame"
	clip.clip_contents = true
	clip.size = Vector2(VIEW, VIEW)
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(clip)
	_tex = TextureRect.new()
	_tex.size = Vector2(VIEW, VIEW)
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(_tex)
	_bg = ColorRect.new()
	_bg.size = Vector2(VIEW, VIEW)
	_bg.color = WORLD_WATER
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bg.visible = false
	clip.add_child(_bg)
	_you = Control.new()
	_you.name = "You"
	_you.size = Vector2(VIEW, VIEW)
	_you.clip_contents = true
	_you.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_you.draw.connect(_draw_overlay)
	add_child(_you)
	_edge_label = Label.new()
	_edge_label.name = "EdgeLabel"
	_edge_label.text = "Rand der Welt"
	_edge_label.add_theme_font_size_override("font_size", 16)
	_edge_label.add_theme_color_override("font_color", Color(1, 1, 1))
	_edge_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_edge_label.add_theme_constant_override("outline_size", 5)
	_edge_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_edge_label.visible = false
	add_child(_edge_label)
	_title = Label.new()
	_title.add_theme_font_size_override("font_size", 16)
	_title.add_theme_color_override("font_color", Color(1, 1, 1))
	add_child(_title)
	_note = Label.new()
	_note.name = "ScaleNote"
	_note.text = NOTE_TEXT
	_note.add_theme_font_size_override("font_size", 18)
	_note.add_theme_color_override("font_color", Color(1.0, 0.95, 0.80))
	_note.add_theme_color_override("font_outline_color", Color(1.0, 0.95, 0.80))   # etwas kraeftiger: bleibt auch bei gedehnter Zeichenflaeche (kleineres Fenster) lesbar
	_note.add_theme_constant_override("outline_size", 3)
	var nb := StyleBoxFlat.new()   # T391: Hintergrundbalken, damit der Hinweis auf jeder Karte lesbar bleibt
	nb.bg_color = Color(0, 0, 0, 0.7)
	nb.content_margin_left = 6.0
	nb.content_margin_right = 6.0
	nb.content_margin_top = 2.0
	nb.content_margin_bottom = 2.0
	_note.add_theme_stylebox_override("normal", nb)
	_note.visible = false
	add_child(_note)
	_build_list()
	_set_title()
	_fit()
	get_viewport().size_changed.connect(_fit)
	if segments != null:
		_cur_seen = segments.cur
	visible = false

## Unter einer CanvasLayer liefern Anker keine Flaeche (siehe GameUi._fit): alles von Hand nach der Viewport-Groesse.
func _fit() -> void:
	var vp := get_viewport_rect().size
	position = Vector2.ZERO
	size = vp
	_dim.size = vp
	_frame_pos = ((vp - Vector2(VIEW, VIEW)) * 0.5).floor()
	(get_node("Frame") as Control).position = _frame_pos
	_you.position = _frame_pos
	_title.position = Vector2(_frame_pos.x, _frame_pos.y - 28.0)
	if _list != null:
		var w := clampf(vp.x - _frame_pos.x - VIEW - 16.0, 250.0, 330.0)
		_list.position = Vector2(minf(_frame_pos.x + VIEW + 10.0, vp.x - w - 6.0), _frame_pos.y)
		_list.size = Vector2(w, minf(VIEW, vp.y - _frame_pos.y - 6.0))
	_place_note()

## T391: Hinweis "Inseln vergroessert dargestellt" unter dem Rahmen; ist darunter kein Platz (Fensterhoehe <= Karte + NOTE_ROOM), INNEN am unteren Rand des
## Rahmens, rechts neben dem Massstab. Nie ausserhalb des Fensters.
const NOTE_ROOM := 30.0
func _place_note() -> void:
	if _note == null:
		return
	var vp := get_viewport_rect().size
	var sz := _note.get_combined_minimum_size()
	_note.size = sz
	var inside := vp.y <= VIEW + NOTE_ROOM
	var pos := Vector2(_frame_pos.x + VIEW - sz.x - 6.0, _frame_pos.y + VIEW - sz.y - 6.0) if inside else Vector2(_frame_pos.x, _frame_pos.y + VIEW + 4.0)
	_note.position = Vector2(clampf(pos.x, 0.0, maxf(vp.x - sz.x, 0.0)), clampf(pos.y, 0.0, maxf(vp.y - sz.y, 0.0)))

# ---------------------------------------------------------------- Umrechnung

## Seitenlaenge des Ausschnitts (m) bei der aktuellen Zoomstufe.
func extent() -> float:
	if world_mode and segments != null:
		return world_base() / float(zoom)
	return (map.size_m if map != null else 1100.0) / (1.0 - 2.0 * EDGE_FRAC) / float(zoom)

## T374: Seitenlaenge (m), die die Weltkarte bei 1x zeigt: das ganze Segmentgitter plus Rand.
func world_base() -> float:
	return (2.0 * Segments.MAX_IJ + 1.0) * segments.spacing / (1.0 - 2.0 * EDGE_FRAC)

## T374: Mitte des Segmentgitters in lokalen Koordinaten des aktuellen Segments.
func world_center() -> Vector2:
	return -Vector2(segments.cur) * segments.spacing

func _build_list() -> void:
	_list = PanelContainer.new()
	_list.name = "MarkList"
	add_child(_list)
	var box := VBoxContainer.new()
	_list.add_child(box)
	_head = Label.new()
	_head.name = "MarkHead"
	box.add_child(_head)
	_share = CheckBox.new()
	_share.name = "MarkShare"
	_share.text = "Fuer Mitspieler sichtbar"
	_share.focus_mode = Control.FOCUS_NONE
	_share.toggled.connect(func(on: bool):
		if marks != null:
			marks.shared = on
			marks.changed.emit())
	box.add_child(_share)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	box.add_child(scroll)
	_rows = VBoxContainer.new()
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_rows)

func _rebuild_list() -> void:
	if _rows == null or marks == null:
		return
	for c in _rows.get_children():
		_rows.remove_child(c)
		c.queue_free()
	_head.text = "Markierungen %d/%d  (L setzt eine)" % [marks.list.size(), MapMarks.MAX]
	_share.visible = remote != null
	_share.set_pressed_no_signal(marks.shared)
	for i in marks.list.size():
		var row := HBoxContainer.new()
		var lab := Label.new()
		lab.name = "MarkRow%d" % i
		lab.clip_text = true
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		var ed := Button.new()
		ed.name = "MarkEdit%d" % i
		ed.text = "Aendern"
		ed.focus_mode = Control.FOCUS_NONE
		ed.pressed.connect(func(): mark_edit.emit(i))
		row.add_child(ed)
		var del := Button.new()
		del.name = "MarkDel%d" % i
		del.text = "X"
		del.focus_mode = Control.FOCUS_NONE
		del.pressed.connect(func(): marks.remove(i))
		row.add_child(del)
		_rows.add_child(row)
	_update_list()

## Entfernung (m) vom Spieler zur Markierung.
func mark_dist(m: Dictionary) -> float:
	var at := _mark_pos(m)
	return Vector2(player.global_position.x, player.global_position.z).distance_to(at)

func _mark_pos(m: Dictionary) -> Vector2:
	return MapMarks.local(m, segments.cur if segments != null else Vector2i.ZERO, segments.spacing if segments != null else 0.0)

func _update_list() -> void:
	if _rows == null or marks == null or player == null:
		return
	for i in mini(marks.list.size(), _rows.get_child_count()):
		var lab := _rows.get_child(i).get_child(0) as Label
		lab.text = "%s  %d m" % [MapMarks.title_of(marks.list[i]), roundi(mark_dist(marks.list[i]))]

func _draw_marks() -> void:
	mark_shown.clear()
	if marks != null:
		for i in marks.list.size():
			_draw_mark(marks.list[i], MARK_COL, true, i)
	for e in feed.list:
		for m: Dictionary in mate_marks.get(e["id"], []):
			_draw_mark(m, e["color"], false, -1)
	if signals != null:
		for m: Dictionary in signals.marks():
			_draw_mark(m, SmokeSignal.COL, false, -1)

func _draw_mark(m: Dictionary, col: Color, own: bool, i: int) -> void:
	var real := _mark_pos(m)
	var q := world_to_view(real.x, real.y)
	var at := q.clamp(Vector2(MARK_INSET, MARK_INSET), Vector2(VIEW, VIEW) - Vector2(MARK_INSET, MARK_INSET))
	var edge := at != q
	MapMarks.draw_symbol(_you, at, int(m["sym"]), col)
	if edge:   # Randpfeil zur wahren Lage
		var d := (q - at).normalized()
		var tip := at + d * 13.0
		var tri := PackedVector2Array([tip, at + d * 7.0 + d.orthogonal() * 5.0, at + d * 7.0 - d.orthogonal() * 5.0])
		_you.draw_colored_polygon(tri, col)
		_you.draw_polyline(PackedVector2Array([tri[0], tri[1], tri[2], tri[0]]), Color.BLACK, 1.2)
	var dist := mark_dist(m)
	var text := "%s %d m" % [MapMarks.title_of(m), roundi(dist)]
	var font := ThemeDB.fallback_font
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_FONT)
	var pos := Vector2(clampf(at.x - sz.x * 0.5, 2.0, VIEW - sz.x - 2.0), at.y + 12.0 + font.get_ascent(MARK_FONT))
	if pos.y > VIEW - 4.0:
		pos.y = at.y - 12.0
	_you.draw_string_outline(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_FONT, 4, Color(0, 0, 0, 0.9))
	_you.draw_string(font, pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, MARK_FONT, col.lightened(0.4))
	mark_shown.append({"own": own, "i": i, "px": at, "edge": edge, "dist": dist, "text": text, "color": col})

func _set_title() -> void:
	var head := "Weltkarte · G = Inselkarte" if world_mode else "Inselkarte · G = Weltkarte"
	_title.text = "%s  (M schliesst)" % head   # T546: die Bedienung steht unter F1

## T374: Ansicht wechseln (Inselkarte <-> Weltkarte); jede Ansicht behaelt ihren Zoom und Ausschnitt.
func set_world_mode(on: bool) -> void:
	if on == world_mode or segments == null:
		return
	if _list != null:
		_list.visible = not on   # T367: Markierungen gehoeren zur Inselkarte
	var z := zoom
	var c := center
	world_mode = on
	zoom = _mode_zoom
	center = _mode_center
	_mode_zoom = z
	_mode_center = c
	_bg.visible = on
	_note.visible = on
	_tex.visible = not on
	_set_title()
	keep_player_in_view()
	_dirty = true
	_rendered_center = Vector2.INF
	refresh()

func px_per_m() -> float:
	return VIEW / extent()

## Weltpunkt (x, z) -> Pixel im Rahmen (0..VIEW).
func world_to_view(x: float, z: float) -> Vector2:
	return Vector2((x - center.x) / extent() + 0.5, (z - center.y) / extent() + 0.5) * VIEW

func view_to_world(p: Vector2) -> Vector2:
	return center + (p / VIEW - Vector2(0.5, 0.5)) * extent()

## Pixelposition des Spielers im Rahmen (0..VIEW).
func player_px() -> Vector2:
	if player == null or map == null:
		return Vector2(-1, -1)
	return world_to_view(player.global_position.x, player.global_position.z) if not world_mode else world_marker_px(Vector2(player.global_position.x, player.global_position.z))

## T390: Marker im aktuellen Feld mit dem Ueberzeichnungsfaktor um die Feldmitte (lokaler Ursprung); bleibt im Feld.
func world_marker_px(p: Vector2) -> Vector2:
	if segments == null:
		return world_to_view(p.x, p.y)
	var lim := segments.spacing * 0.5
	return world_to_view(clampf(p.x * world_f, -lim, lim), clampf(p.y * world_f, -lim, lim))

## Spielerpunkt mindestens EDGE_FRAC * VIEW vom Rand: sonst rueckt der Ausschnitt nach.
func keep_player_in_view() -> void:
	if player == null:
		return
	var p := player_px()
	var lo := EDGE_FRAC * VIEW
	var hi := (1.0 - EDGE_FRAC) * VIEW
	var shift := Vector2(minf(p.x - lo, 0.0) + maxf(p.x - hi, 0.0), minf(p.y - lo, 0.0) + maxf(p.y - hi, 0.0))
	if shift != Vector2.ZERO:
		center += shift / px_per_m()
		_dirty = true

# ---------------------------------------------------------------- Bedienung

func open() -> void:
	if segments != null:
		_cur_seen = segments.cur
	if world_mode:   # jede Ansicht beginnt beim Oeffnen mit ihrem Startzoom
		_mode_zoom = 1.0
		_mode_center = Vector2.ZERO
		zoom = WORLD_START_ZOOM
		center = Vector2.ZERO
	else:
		zoom = 1
		center = Vector2.ZERO
		_mode_zoom = WORLD_START_ZOOM
		_mode_center = Vector2.ZERO
	keep_player_in_view()
	refresh()
	is_open = true
	visible = true
	_rebuild_list()
	_prev_mouse_mode = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE   # Ziehen und Mausrad brauchen den Zeiger

func close() -> void:
	is_open = false
	visible = false
	_drag = false
	if Input.mouse_mode == Input.MOUSE_MODE_VISIBLE:
		Input.mouse_mode = _prev_mouse_mode

## Zoomstufen: [Uebersicht, 1, 2, 4, 8]. Die Uebersicht zeigt das 3 x 3-Feld der Archipele um den Spieler (nur mit Segmenten).
func zooms() -> Array:
	var z: Array = []
	if segments != null and map != null and not world_mode:
		z.append(overview_zoom())
	z.append_array(ZOOMS.map(func(v): return float(v)))
	return z

func overview_zoom() -> float:
	return (map.size_m / (1.0 - 2.0 * EDGE_FRAC)) / (3.2 * segments.spacing)

## Zoomstufe setzen; `anchor` (Pixel im Rahmen) bleibt am selben Weltpunkt (Mauszeiger oder Bildmitte).
func set_zoom(z: float, anchor := Vector2(VIEW, VIEW) * 0.5) -> void:
	var zs := zooms()
	z = clampf(z, zs[0], zs[-1])
	if is_equal_approx(z, zoom):
		return
	var wp := view_to_world(anchor)
	zoom = z
	center = wp - (anchor / VIEW - Vector2(0.5, 0.5)) * extent()
	keep_player_in_view()
	_dirty = true

func zoom_step(dir: int, anchor := Vector2(VIEW, VIEW) * 0.5) -> void:
	var zs := zooms()
	var i := 0
	for k in zs.size():
		if absf(float(zs[k]) - zoom) < absf(float(zs[i]) - zoom):
			i = k
	set_zoom(zs[clampi(i + dir, 0, zs.size() - 1)], anchor)

## Bild um `d` Pixel verschieben (der Inhalt folgt dem Zeiger: nach rechts ziehen zeigt mehr vom Westen).
func pan_px(d: Vector2) -> void:
	center -= d / px_per_m()
	keep_player_in_view()
	_dirty = true

func center_on_player() -> void:
	if player != null:
		center = Vector2(player.global_position.x, player.global_position.z)
		_dirty = true

func _gui_input(event: InputEvent) -> void:
	if not is_open:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		var local := mb.position - _frame_pos
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_step(1, local)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_step(-1, local)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			_drag = mb.pressed
		accept_event()
	elif event is InputEventMouseMotion and _drag:
		pan_px((event as InputEventMouseMotion).relative)
		accept_event()

func _unhandled_key_input(event: InputEvent) -> void:
	if not is_open or not (event is InputEventKey and event.pressed and not event.echo):
		return
	if event.physical_keycode == KEY_C or event.physical_keycode == KEY_HOME:
		center_on_player()
		get_viewport().set_input_as_handled()
	elif event.physical_keycode == KEY_G and segments != null:   # T374
		set_world_mode(not world_mode)
		get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- Zeichnen

func refresh() -> void:
	if map == null or field == null:
		return
	if world_mode:   # T374: die Weltkarte wird nur im Overlay gezeichnet (kein Gelaendebild, nichts geladen)
		_rendered_center = center
		_rendered_zoom = zoom
		_dirty = false
		_since_render = 0.0
		return
	_marks = ExploreMap.markers(ruins, pois.discovered_ids if pois != null else {}, builder.pieces if builder != null else [], player.global_position if player != null else Vector3.ZERO, map)
	if villagers != null:
		_marks.append_array(villagers.marks())
	marker_count = _marks.size()
	_revealed_seen = map.revealed_count()
	_tex.texture = ImageTexture.create_from_image(map.render_region(field, center, extent(), RES, _marks, limits()))
	_rendered_center = center
	_rendered_zoom = zoom
	_tex.position = Vector2.ZERO
	_dirty = false
	_since_render = 0.0

## T102: Punkt folgt dem Spieler in Echtzeit. T172: Ausschnitt rueckt nach, Pfeiltasten verschieben; das Bild wird gedrosselt neu gerechnet, dazwischen wird
## das alte Bild um den Versatz verschoben (sofortige Rueckmeldung beim Ziehen).
func _process(delta: float) -> void:
	if not is_open:
		return
	var pan := Vector2(float(Input.is_physical_key_pressed(KEY_LEFT)) - float(Input.is_physical_key_pressed(KEY_RIGHT)),
		float(Input.is_physical_key_pressed(KEY_UP)) - float(Input.is_physical_key_pressed(KEY_DOWN)))
	if pan != Vector2.ZERO:
		pan_px(pan * PAN_SPEED * delta)
	if segments != null and segments.cur != _cur_seen:   # Wechsel: lokale Koordinaten verschieben sich um das Raster, der Ausschnitt bleibt am selben Ort der Welt
		var d := Vector2(segments.cur - _cur_seen) * segments.spacing
		if world_mode:
			center -= d
		_cur_seen = segments.cur
		_dirty = true
	keep_player_in_view()
	feed.tick(delta)
	_list_t += delta
	if _list_t >= 0.5:
		_list_t = 0.0
		_update_list()
	_since_render += delta
	if world_mode:
		pass
	elif (_dirty and _since_render >= RERENDER_S) or (map != null and map.revealed_count() != _revealed_seen and _since_render >= 1.0):
		refresh()
	elif _rendered_zoom == zoom and _rendered_center != Vector2.INF:
		_tex.position = (_rendered_center - center) * px_per_m()
	_you.queue_redraw()
	_place_edge_label()

## Bildversatz des gezeigten Kartenbilds gegen den aktuellen Ausschnitt (Pixel), fuer Pruefstaende.
func image_offset() -> Vector2:
	return _tex.position

## Laenge (m) und Pixel des Massstabsbalkens: 1 km bei 1x/2x, 250 m bei 4x/8x (kleinere Welten: 250 m / 100 m).
func scale_bar() -> Dictionary:
	if world_mode:   # T374: ganze km, Balken zwischen 60 und 200 px
		var wm := 1000.0
		for cand: float in [1000.0, 2000.0, 5000.0, 10000.0, 20000.0, 50000.0]:
			wm = cand
			if cand * px_per_m() >= 60.0:
				break
		return {"m": wm, "px": wm * px_per_m(), "text": "%d km" % roundi(wm / 1000.0)}
	var m := 1000.0 if zoom <= 2 else 250.0
	if map != null and map.size_m < 3000.0:
		m = 250.0 if zoom <= 2 else 100.0
	if zoom < 0.99:   # Archipel-Uebersicht
		m = 5000.0 if map != null and map.size_m >= 3000.0 else 1000.0
	return {"m": m, "px": m * px_per_m(), "text": ("%d km" % int(m / 1000.0)) if m >= 1000.0 else ("%d m" % int(m))}

func _draw_overlay() -> void:
	if player == null or map == null:
		return
	if world_mode:
		_draw_world()
		_draw_mates()
		_draw_player_and_scale()
		return
	_draw_outlines()
	# Randlinie der Welt (T185: am Ende des Segmentgitters, nicht an jeder Segmentkante)
	var lim := limits()
	var a := world_to_view(lim.position.x, lim.position.y)
	var b := world_to_view(lim.end.x, lim.end.y)
	_you.draw_rect(Rect2(a, b - a), Color(1.0, 0.95, 0.70), false, 2.0)
	_draw_pois()
	_draw_marks()
	_draw_mates()
	_draw_player_and_scale()

func _draw_player_and_scale() -> void:
	# Spieler (eigener Standort: Quadrat mit Blickstrich, ueber den Mitspielern)
	var p := player_px()
	var red := Color(0.95, 0.15, 0.15)
	var f := Vector2(-sin(player.yaw), -cos(player.yaw))
	_you.draw_line(p + f * 6.0, p + f * 16.0, red, 2.0)
	_you.draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), Color.WHITE)
	_you.draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), red)
	# Massstab unten links
	var sb := scale_bar()
	var o := Vector2(14, VIEW - 18)
	_you.draw_rect(Rect2(o + Vector2(-4, -20), Vector2(float(sb["px"]) + 8.0, 26)), Color(0, 0, 0, 0.55))
	_you.draw_line(o, o + Vector2(float(sb["px"]), 0), Color.WHITE, 3.0)
	_you.draw_line(o + Vector2(0, -5), o + Vector2(0, 3), Color.WHITE, 2.0)
	_you.draw_line(o + Vector2(float(sb["px"]), -5), o + Vector2(float(sb["px"]), 3), Color.WHITE, 2.0)
	_you.draw_string(ThemeDB.fallback_font, o + Vector2(4, -6), str(sb["text"]), HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color.WHITE)

## T363: jeder entdeckte Punkt im Ausschnitt mit Symbol je Art und Namen. Der Name bleibt am Symbol und im Rahmen: von acht Plaetzen ringsum der
## erste freie; ist keiner frei, der mit der kleinsten Ueberdeckung.
var poi_labels: Array[Dictionary] = []   ## zuletzt gezeichnet: {id, name, px, label} (Pruefstand)
const POI_FONT := 12
func _draw_pois() -> void:
	poi_labels.clear()
	var font := ThemeDB.fallback_font
	var h := font.get_height(POI_FONT)
	var frame := Rect2(0, 0, VIEW, VIEW)
	var shown: Array[Dictionary] = []
	var taken: Array[Rect2] = []
	for m in _marks:
		if m["kind"] != &"poi" or str(m.get("name", "")) == "":
			continue
		var q := world_to_view(m["pos"].x, m["pos"].y)
		if frame.has_point(q):
			shown.append({"m": m, "px": q})
			taken.append(Rect2(q - Vector2(7, 7), Vector2(14, 14)))
	for e in shown:
		_poi_symbol(e["px"], e["m"]["poi"])
	for e in shown:
		var q: Vector2 = e["px"]
		var text := str(e["m"]["name"])
		var w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, POI_FONT).x
		var best := Rect2()
		var best_a := INF
		for off: Vector2 in [Vector2(9, -h * 0.5), Vector2(-9 - w, -h * 0.5), Vector2(-w * 0.5, 8), Vector2(-w * 0.5, -8 - h), Vector2(7, -3 - h), Vector2(7, 3), Vector2(-7 - w, -3 - h), Vector2(-7 - w, 3)]:
			var r := Rect2(q + off, Vector2(w, h))
			r.position = r.position.clamp(Vector2.ZERO, frame.size - r.size)
			var area := 0.0
			for o in taken:
				area += o.intersection(r).get_area()
			if area < best_a:
				best_a = area
				best = r
			if area <= 0.0:
				break
		taken.append(best)
		var base := best.position + Vector2(0, font.get_ascent(POI_FONT))
		_you.draw_string_outline(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, POI_FONT, 4, Color(0, 0, 0, 0.9))
		_you.draw_string(font, base, text, HORIZONTAL_ALIGNMENT_LEFT, -1, POI_FONT, Color(1.0, 0.90, 0.55))
		poi_labels.append({"id": e["m"]["id"], "name": text, "px": q, "label": best})

## T403: Farbe je neuer Ortsart (auf Karte und Minikarte unterscheidbar von dem Gold der alten Punkte und untereinander).
const PLACE_COLORS := {&"fisher": Color(0.25, 0.85, 0.85), &"hermit": Color(0.50, 0.90, 0.35), &"signal": Color(1.0, 0.42, 0.12), &"wreck": Color(0.78, 0.82, 1.0)}

func _named(key: String) -> bool:
	return villagers != null and villagers.named.has(key)

## Ruine = Quadrat, Turm = Dreieck, Steinkreis = Ring, Brunnen = Kreis mit Punkt, Werkstatt = Raute.
## T403: Fischerhuette = Netz (Raster im Kreis), Einsiedlerhuette = Huette (Haus), Signalstein = Stein mit Flamme, Wrack = Rumpf mit Mast.
func _poi_symbol(q: Vector2, kind: StringName) -> void:
	var fill := Color(0.98, 0.80, 0.25)
	var edge := Color(0.15, 0.10, 0.0)
	match kind:
		&"herbspot":   # T324
			_you.draw_circle(q, 5.5, edge)
			_you.draw_circle(q, 4.0, Color(0.45, 0.90, 0.35))
		&"cave":   # T324
			_you.draw_circle(q, 7.0, fill)
			_you.draw_rect(Rect2(q + Vector2(-3.5, -2.0), Vector2(7.0, 7.0)), edge)
			_you.draw_circle(q + Vector2(0, -2.0), 3.5, edge)
		&"tower":
			var t := PackedVector2Array([q + Vector2(0, -7), q + Vector2(6, 5), q + Vector2(-6, 5)])
			_you.draw_colored_polygon(t, fill)
			_you.draw_polyline(PackedVector2Array([t[0], t[1], t[2], t[0]]), edge, 1.5)
		&"workshop":
			var t := PackedVector2Array([q + Vector2(0, -7), q + Vector2(7, 0), q + Vector2(0, 7), q + Vector2(-7, 0)])
			_you.draw_colored_polygon(t, fill)
			_you.draw_polyline(PackedVector2Array([t[0], t[1], t[2], t[3], t[0]]), edge, 1.5)
		&"plateau":
			_you.draw_circle(q, 6.5, edge)
			_you.draw_arc(q, 4.5, 0.0, TAU, 20, fill, 2.5)
		&"well_ruin":
			_you.draw_circle(q, 6.5, edge)
			_you.draw_circle(q, 5.0, fill)
			_you.draw_circle(q, 2.0, Color(0.15, 0.40, 0.65))
		&"fisher":
			var col: Color = PLACE_COLORS[&"fisher"]
			_you.draw_circle(q, 7.0, edge)
			_you.draw_circle(q, 5.5, col)
			for k in [-3.0, 0.0, 3.0]:   # Netzmaschen
				_you.draw_line(q + Vector2(k, -5.0), q + Vector2(k, 5.0), edge, 1.2)
				_you.draw_line(q + Vector2(-5.0, k), q + Vector2(5.0, k), edge, 1.2)
		&"hermit":
			var col: Color = PLACE_COLORS[&"hermit"]
			var roof := PackedVector2Array([q + Vector2(0, -8), q + Vector2(8, -1), q + Vector2(-8, -1)])
			_you.draw_rect(Rect2(q + Vector2(-5.5, -1.5), Vector2(11, 8.5)), edge)
			_you.draw_rect(Rect2(q + Vector2(-4.5, -0.5), Vector2(9, 6.5)), col)
			_you.draw_colored_polygon(roof, edge)
			_you.draw_colored_polygon(PackedVector2Array([q + Vector2(0, -6.5), q + Vector2(5.5, -1.8), q + Vector2(-5.5, -1.8)]), col)
			_you.draw_rect(Rect2(q + Vector2(-1.2, 2.0), Vector2(2.4, 4.0)), edge)
		&"signal":
			var col: Color = PLACE_COLORS[&"signal"]
			var stone := PackedVector2Array([q + Vector2(-4, 8), q + Vector2(-3, -1), q + Vector2(3, -1), q + Vector2(4, 8)])
			_you.draw_colored_polygon(stone, Color(0.55, 0.56, 0.60))
			_you.draw_polyline(PackedVector2Array([stone[0], stone[1], stone[2], stone[3], stone[0]]), edge, 1.4)
			var flame := PackedVector2Array([q + Vector2(0, -11), q + Vector2(5.5, -4.5), q + Vector2(4, -0.5), q + Vector2(-4, -0.5), q + Vector2(-5.5, -4.5)])
			_you.draw_colored_polygon(flame, col)
			_you.draw_polyline(PackedVector2Array([flame[0], flame[1], flame[2], flame[3], flame[4], flame[0]]), edge, 1.2)
		&"wreck":
			var col: Color = PLACE_COLORS[&"wreck"]
			var hull := PackedVector2Array([q + Vector2(-8, 0), q + Vector2(8, 0), q + Vector2(5, 6), q + Vector2(-5, 6)])
			_you.draw_colored_polygon(hull, col)
			_you.draw_polyline(PackedVector2Array([hull[0], hull[1], hull[2], hull[3], hull[0]]), edge, 1.4)
			_you.draw_line(q + Vector2(-1, 0), q + Vector2(-1, -9), edge, 2.0)   # Mast
			_you.draw_line(q + Vector2(-5, -6), q + Vector2(3, -6), edge, 1.4)   # Rah
		_:
			_you.draw_rect(Rect2(q - Vector2(6, 6), Vector2(12, 12)), edge)
			_you.draw_rect(Rect2(q - Vector2(4.5, 4.5), Vector2(9, 9)), fill)

## T238: Mitspieler im eigenen Segment als Punkt in ihrer Farbe (dunkler Rand) mit Namen rechts daneben; ueberlappt ein Name einen schon gesetzten,
## rueckt er um eine Zeile nach unten. Mitspieler in anderen Segmenten: Hinweiszeile oben im Rahmen.
func _draw_mates() -> void:
	mate_dots.clear()
	var font := ThemeDB.fallback_font
	var placed: Array[Rect2] = []
	for e in feed.list:
		if not e["same"]:
			continue
		var wp: Vector2 = e["pos"]
		var q := world_to_view(wp.x, wp.y) if not world_mode else world_marker_px(wp)
		if q.x < -MATE_R or q.y < -MATE_R or q.x > VIEW + MATE_R or q.y > VIEW + MATE_R:
			continue
		var col: Color = e["color"]
		_you.draw_circle(q, MATE_R + 1.5, Color(0.05, 0.05, 0.05))
		_you.draw_circle(q, MATE_R, col)
		var name_s := str(e["name"])
		var sz := font.get_string_size(name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, MATE_FONT)
		var line := font.get_height(MATE_FONT)
		var r := Rect2(q + Vector2(MATE_R + 4.0, -line * 0.5), Vector2(sz.x, line))
		var guard := 0
		while guard < 20 and placed.any(func(o: Rect2): return o.intersects(r)):
			r.position.y += line
			guard += 1
		placed.append(r)
		_you.draw_string_outline(font, r.position + Vector2(0, font.get_ascent(MATE_FONT)), name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, MATE_FONT, 4, Color(0, 0, 0, 0.9))
		_you.draw_string(font, r.position + Vector2(0, font.get_ascent(MATE_FONT)), name_s, HORIZONTAL_ALIGNMENT_LEFT, -1, MATE_FONT, Color.WHITE)
		mate_dots.append({"id": e["id"], "name": name_s, "px": q, "color": col, "label": r})
	var n := feed.others()
	mate_hint = "" if n == 0 else ("1 Mitspieler auf einer anderen Insel" if n == 1 else "%d Mitspieler auf anderen Inseln" % n)
	if mate_hint != "":
		var hs := font.get_string_size(mate_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, MATE_FONT)
		var o := Vector2(VIEW - hs.x - 18.0, 10.0)
		_you.draw_rect(Rect2(o - Vector2(6, 2), Vector2(hs.x + 12.0, font.get_height(MATE_FONT) + 4.0)), Color(0, 0, 0, 0.6))
		_you.draw_string(font, o + Vector2(0, font.get_ascent(MATE_FONT)), mate_hint, HORIZONTAL_ALIGNMENT_LEFT, -1, MATE_FONT, Color.WHITE)

## T174 Etappe 3: Nachbar-Archipele als blasse Landflaechen (aus dem berechneten Seed, Silhouette.GRID^2), ohne Aufdeckung. Nur was im Rahmen liegt.
var outline_px := 0   ## gezeichnete Umriss-Zellen im letzten Bild (Pruefstand)
var island_labels: Array[String] = []   ## T300: im letzten Bild gezeichnete Inselnamen (Pruefstand)
func _draw_outlines() -> void:
	outline_px = 0
	if segments == null:
		return
	var half := map.size_m * 0.5
	var g := Silhouette.GRID
	var step := map.size_m / float(g - 1)
	var cell := maxf(step * px_per_m(), 1.0)
	var frame := Rect2(Vector2.ZERO, Vector2(VIEW, VIEW))
	island_labels.clear()
	for di in range(-1, 2):
		for dj in range(-1, 2):
			var ijl := segments.cur + Vector2i(di, dj)
			if segments.islands != "" and (segments.visited.has("%d_%d" % [ijl.x, ijl.y]) or _named(Segments.key_of(ijl))):   # T300: Name der betretenen Insel in ihrer Mitte
				var cl := world_to_view(di * segments.spacing, dj * segments.spacing) + Vector2(0, 30)   # unter der Inselmitte, damit der Spielerpfeil frei bleibt
				if frame.has_point(cl):
					var nm := IslandTypes.display_name(segments.island_type(ijl))
					var font := ThemeDB.fallback_font
					var w := font.get_string_size(nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
					_you.draw_rect(Rect2(cl + Vector2(-w * 0.5 - 4, -16), Vector2(w + 8, 22)), Color(0, 0, 0, 0.5))
					_you.draw_string(font, cl + Vector2(-w * 0.5, 0), nm, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.95, 0.80))
					island_labels.append(nm)
			if di == 0 and dj == 0:
				continue
			var ij := segments.cur + Vector2i(di, dj)
			var c := Vector2(di, dj) * segments.spacing
			var r := Rect2(world_to_view(c.x - half, c.y - half), Vector2(map.size_m, map.size_m) * px_per_m())
			if not r.intersects(frame):
				continue
			var mask := segments.outline_mask(ij)
			if mask.is_empty():
				continue
			for j in g:
				for i in g:
					if mask[j * g + i] == 1:
						var p := world_to_view(c.x - half + i * step, c.y - half + j * step)
						_you.draw_rect(Rect2(p - Vector2(cell, cell) * 0.5, Vector2(cell, cell)), OUTLINE_COL)
						outline_px += 1

## T185: Rand der Welt (lokal): Ende des Segmentgitters; ohne Segmente das Landquadrat.
func limits() -> Rect2:
	if segments != null:
		return segments.local_limits()
	var half := map.size_m * 0.5 if map != null else 550.0
	return Rect2(-half, -half, 2.0 * half, 2.0 * half)

## "Rand der Welt" an die sichtbare Randlinie setzen (die dem Spieler naechste), ausgeblendet, wenn kein Rand im Bild ist.
func _place_edge_label() -> void:
	if world_mode:
		_edge_label.visible = false
		return
	var lim := limits()
	var a := world_to_view(lim.position.x, lim.position.y)
	var b := world_to_view(lim.end.x, lim.end.y)
	var p := player_px()
	var best := {}
	var bd := 1e9
	for e in [["x", a.x], ["x", b.x], ["y", a.y], ["y", b.y]]:
		var v: float = e[1]
		if v < 10.0 or v > VIEW - 10.0:
			continue
		if e[0] == "x" and (v < 136.0 if v == a.x else v > VIEW - 136.0):
			continue   # seitlich kein Platz fuer die Beschriftung neben der Linie (z. B. 1x): dann oben/unten
		var d := absf((p.x if e[0] == "x" else p.y) - v)
		if d < bd:
			bd = d
			best = {"axis": e[0], "v": v}
	_edge_label.visible = not best.is_empty()
	if best.is_empty():
		return
	var lw := 120.0
	if best["axis"] == "x":
		var outside_left: bool = float(best["v"]) == a.x
		var x: float = float(best["v"]) + (-lw - 6.0 if outside_left else 6.0)
		_edge_label.position = _frame_pos + Vector2(clampf(x, 4.0, VIEW - lw - 4.0), clampf(p.y - 10.0, 30.0, VIEW - 50.0))
	else:
		var outside_top: bool = float(best["v"]) == a.y
		var y: float = float(best["v"]) + (-26.0 if outside_top else 6.0)
		_edge_label.position = _frame_pos + Vector2(clampf(p.x - lw * 0.5, 4.0, VIEW - lw - 4.0), clampf(y, 4.0, VIEW - 50.0))


## T374: Modulzahl und POI-Entdeckung eines besuchten Segments aus dem Spielstand ({modules: int (-1 = unbekannt), poi: bool}).
func segment_facts(ij: Vector2i) -> Dictionary:
	if segments == null:
		return {"modules": -1, "poi": false}
	if ij == segments.cur:
		return {"modules": builder.pieces.size() if builder != null else -1, "poi": pois != null and not pois.discovered_ids.is_empty()}
	var st: Dictionary = segments.store.get(Segments.key_of(ij), {})
	if st.is_empty():
		return {"modules": -1, "poi": false}
	return {"modules": (st.get("pieces", []) as Array).size(), "poi": not (st.get("discovered", []) as Array).is_empty()}

## T390: Rechteck (Maskenzellen) der kleinsten umschliessenden Box einer Landmaske: [x0, y0, x1, y1] oder leer.
static func mask_bbox(mask: PackedByteArray, g: int) -> Array:
	var x0 := g
	var y0 := g
	var x1 := -1
	var y1 := -1
	for j in g:
		for i in g:
			if mask[j * g + i] == 1:
				x0 = mini(x0, i)
				y0 = mini(y0, j)
				x1 = maxi(x1, i)
				y1 = maxi(y1, j)
	return [] if x1 < 0 else [x0, y0, x1, y1]

## T374/T390: die Weltkarte. Jedes Feld ist `spacing` gross (Land plus Meer ringsum); gezeichnet wird nur, was im Rahmen liegt. Silhouetten mit dem
## gemeinsamen Faktor `world_f` um die Feldmitte vergroessert; Name und Modulzahl im Kasten ausserhalb der Silhouette.
func _draw_world() -> void:
	world_cells.clear()
	island_labels.clear()
	outline_px = 0
	if segments == null:
		return
	var font := ThemeDB.fallback_font
	var frame := Rect2(Vector2.ZERO, Vector2(VIEW, VIEW))
	var sp := segments.spacing
	var ppm := px_per_m()
	var g := Silhouette.GRID
	var step := segments.land_m / float(g - 1)
	var cell := step * ppm   # exakt (ohne Mindestgroesse): Lage und Groesse der Silhouette muessen zum Faktor passen
	# 1. sichtbare besuchte Felder mit fertiger Maske sammeln, gemeinsamen Faktor bestimmen
	var vis: Array[Dictionary] = []
	var min_side := INF
	var max_side := 0.0
	for i in range(-Segments.MAX_IJ, Segments.MAX_IJ + 1):
		for j in range(-Segments.MAX_IJ, Segments.MAX_IJ + 1):
			var ij := Vector2i(i, j)
			var c := Vector2(ij - segments.cur) * sp
			var r := Rect2(world_to_view(c.x - sp * 0.5, c.y - sp * 0.5), Vector2(sp, sp) * ppm)
			if not r.intersects(frame):
				continue
			var key := Segments.key_of(ij)
			var e := {"ij": ij, "key": key, "rect": r, "c": c, "visited": segments.visited.has(key), "current": ij == segments.cur, "name": "", "modules": -1, "poi": false, "land_cells": 0,
				"mask": PackedByteArray(), "box": [], "sil": Rect2(), "label": Rect2()}
			if e["visited"]:
				e["mask"] = segments.outline_mask(ij)
				if not (e["mask"] as PackedByteArray).is_empty():
					e["box"] = mask_bbox(e["mask"], g)
					if not (e["box"] as Array).is_empty():
						var bx: Array = e["box"]
						var side := float(maxi(bx[2] - bx[0], bx[3] - bx[1]) + 1) * cell
						min_side = minf(min_side, side)
						max_side = maxf(max_side, side)
			vis.append(e)
	var f := 1.0
	if enlarge and min_side < INF and min_side > 0.0:
		f = clampf(WORLD_MIN_PX / min_side, 1.0, WORLD_MAX_F)
		f = maxf(1.0, minf(f, WORLD_FIT * sp * ppm / max_side))
	world_f = f
	_note.visible = f > 1.001
	_place_note()
	# 2. zeichnen
	for e in vis:
		var r: Rect2 = e["rect"]
		var c: Vector2 = e["c"]
		if e["visited"]:
			_you.draw_rect(r, WORLD_FIELD)
			var mask: PackedByteArray = e["mask"]
			var centre := r.get_center()
			if not mask.is_empty():
				var half := segments.land_m * 0.5
				var cs := maxf(cell * f, 1.0)
				var pos := func(ii: int, jj: int) -> Vector2:   # Mitte der Maskenzelle (ii, jj) im Bild, um die Feldmitte mit f gestreckt
					return centre + (world_to_view(c.x - half + ii * step, c.y - half + jj * step) - centre) * f
				for jj in g:
					var run := -1
					for ii in g + 1:
						var land := ii < g and mask[jj * g + ii] == 1
						if land and run < 0:
							run = ii
						elif not land and run >= 0:
							var p0: Vector2 = pos.call(run, jj)
							_you.draw_rect(Rect2(p0 - Vector2(cs, cs) * 0.5, Vector2((ii - run) * cs, cs)), WORLD_LAND)
							e["land_cells"] += ii - run
							run = -1
				for jj in g:   # Kuestenlinie: Landzellen mit einem Nicht-Land-Nachbarn
					for ii in g:
						if mask[jj * g + ii] != 1:
							continue
						var edge := ii == 0 or jj == 0 or ii == g - 1 or jj == g - 1 or mask[jj * g + ii - 1] != 1 or mask[jj * g + ii + 1] != 1 or mask[(jj - 1) * g + ii] != 1 or mask[(jj + 1) * g + ii] != 1
						if edge:
							var p1: Vector2 = pos.call(ii, jj)
							_you.draw_rect(Rect2(p1 - Vector2(cs, cs) * 0.5, Vector2(cs, cs)), WORLD_COAST)
				outline_px += int(e["land_cells"])
				if not (e["box"] as Array).is_empty():
					var bx: Array = e["box"]
					var a: Vector2 = pos.call(bx[0], bx[1])
					var z: Vector2 = pos.call(bx[2], bx[3])
					e["sil"] = Rect2(a - Vector2(cs, cs) * 0.5, (z - a) + Vector2(cs, cs))
			var facts := segment_facts(e["ij"])
			e["modules"] = facts["modules"]
			e["poi"] = facts["poi"]
			var nm := IslandTypes.display_name(segments.island_type(e["ij"]))
			e["name"] = nm
			island_labels.append(nm)
			e["label"] = _draw_world_label(r, e["sil"], nm, int(facts["modules"]))
			if facts["poi"] and r.size.x > 60.0:
				_poi_symbol(r.end - Vector2(14.0, 14.0), &"tower")
		else:
			_draw_dashed_rect(r, WORLD_DASH)
			if _named(e["key"]):   # T324: vom Leuchtturmwaerter genannt
				e["name"] = IslandTypes.display_name(segments.island_type(e["ij"]))
				island_labels.append(e["name"])
				e["label"] = _draw_world_label(r, e["sil"], e["name"], -1)
		if e["current"]:
			_you.draw_rect(r.grow(-1.0), WORLD_CUR, false, 3.0)
		e.erase("mask")
		world_cells.append(e)

## T390: Beschriftung im Kasten (60 % Hintergrund) im freien Streifen ueber, sonst unter der Silhouette, immer innerhalb des eigenen Feldes. Passt
## zweizeilig nichts hin, nur der Name; passt auch der nicht, entfaellt sie. Gibt den Kasten zurueck (leer = keine Beschriftung).
func _draw_world_label(r: Rect2, sil: Rect2, nm: String, modules: int) -> Rect2:
	var font := ThemeDB.fallback_font
	var lines: Array[String] = [nm]
	if modules >= 0:
		lines.append("%d Module" % modules)
	for variant in 2:
		var ls: Array = lines if variant == 0 else [nm]
		for fs in range(13, 7, -1):
			var w := 0.0
			for t in ls:
				w = maxf(w, font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
			var lh := font.get_height(fs)
			var box := Vector2(w + 8.0, lh * ls.size() + 4.0)
			if box.x > r.size.x - 4.0:
				continue
			var top_free := (sil.position.y - r.position.y) if sil.size != Vector2.ZERO else r.size.y
			var bot_free := (r.end.y - sil.end.y) if sil.size != Vector2.ZERO else r.size.y
			var y := INF
			if top_free >= box.y + 4.0:
				y = r.position.y + 3.0
			elif bot_free >= box.y + 4.0:
				y = r.end.y - box.y - 3.0
			if y == INF:
				continue
			var br := Rect2(Vector2(r.position.x + (r.size.x - box.x) * 0.5, y), box)
			_you.draw_rect(br, Color(0, 0, 0, 0.6))
			for k in ls.size():
				var q := br.position + Vector2(4.0 + (w - font.get_string_size(ls[k], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x) * 0.5, 2.0 + k * lh + font.get_ascent(fs))
				_you.draw_string(font, q, ls[k], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(1.0, 0.95, 0.80))
			return br
	return Rect2()

func _draw_dashed_rect(r: Rect2, col: Color) -> void:
	var a := r.position
	var b := r.end
	for seg in [[a, Vector2(b.x, a.y)], [Vector2(b.x, a.y), b], [b, Vector2(a.x, b.y)], [Vector2(a.x, b.y), a]]:
		_you.draw_dashed_line(seg[0], seg[1], col, 1.5, 6.0, true)
