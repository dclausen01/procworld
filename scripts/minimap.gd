class_name Minimap
extends Control

## T172: Minimap am HUD (nur mit der Verwitterten Karte, ausgeblendet bei offener Karte). Immer um den Spieler zentriert, fester Radius RADIUS m (Ausschnitt
## 2 x RADIUS), Norden oben. Ausserhalb der Welt offenes Wasser mit Schraffur - der Spielerpunkt bleibt in der Mitte, er verlaesst den Rahmen nie.
## Unaufgedecktes bleibt dunkel. Das Bild wird gedrosselt neu gerechnet (REFRESH_S oder nach MOVE_M Weg).
const RADIUS := 180.0
const SIZE := 150
const RES := 90
const REFRESH_S := 0.5
const MOVE_M := 8.0

var segments: Segments   ## T185: Rand der Welt erst am Ende des Segmentgitters
var map: ExploreMap
var field: HeightField
var player: Node3D
var ruins: Ruins
var pois: Pois
var villagers: Villagers   ## T324
var builder: Builder
var _tex: TextureRect
var _dot: Control
var _center := Vector2.INF
var _t := 0.0
## T238: Mitspieler als kleiner Punkt in ihrer Farbe (ohne Namen), nur im Rahmen (am Rand angeschnitten), gedrosselt auf 10 Hz.
var remote: RemotePlayers:
	set(v):
		remote = v
		feed.remote = v
var feed := RemotePlayers.MapFeed.new()
const MATE_R := 3.0
var mate_dots: Array[Dictionary] = []   ## im letzten Bild: [{id, px}] (Pruefstand)

func _ready() -> void:
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(SIZE, SIZE)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.55)
	bg.position = Vector2(-3, -3)
	bg.size = Vector2(SIZE + 6, SIZE + 6)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	_tex = TextureRect.new()
	_tex.size = Vector2(SIZE, SIZE)
	_tex.stretch_mode = TextureRect.STRETCH_SCALE
	_tex.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex)
	_dot = Control.new()
	_dot.size = Vector2(SIZE, SIZE)
	_dot.clip_contents = true   # T238: Mitspielerpunkte am Rand angeschnitten
	_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dot.draw.connect(_draw_dot)
	add_child(_dot)

## Ausschnitt (Seitenlaenge in m), aus der Laufzeit.
func extent() -> float:
	return RADIUS * 2.0

## Weltpunkt der Bildmitte (= Spieler).
func view_center() -> Vector2:
	return _center

## Spielerpunkt im Rahmen (Pixel), zwischen zwei Neuberechnungen um den gelaufenen Weg versetzt.
func player_px() -> Vector2:
	if player == null or _center == Vector2.INF:
		return Vector2(SIZE, SIZE) * 0.5
	var d := Vector2(player.global_position.x, player.global_position.z) - _center
	return Vector2(SIZE, SIZE) * 0.5 + d * (SIZE / extent())

func refresh() -> void:
	if map == null or field == null or player == null:
		return
	_center = Vector2(player.global_position.x, player.global_position.z)
	var marks := ExploreMap.markers(ruins, pois.discovered_ids if pois != null else {}, builder.pieces if builder != null else [], player.global_position, map)
	if villagers != null:
		marks.append_array(villagers.marks())
	_tex.texture = ImageTexture.create_from_image(map.render_region(field, _center, extent(), RES, marks, segments.local_limits() if segments != null else Rect2()))   # T185
	_t = 0.0

## T476: Neuaufbau in Zeilenscheiben statt auf einmal (17-46 ms am Stueck gaben alle 0,5 s eine Bildzeit-Spitze). Das alte Bild und `_center` bleiben stehen, bis das
## neue fertig ist (Spielerpunkt und Markierungen rechnen gegen `_center`, bleiben also zum alten Bild stimmig). refresh() bleibt der Weg "alles sofort" (erstes Bild, Pruefungen).
const SLICE_MS := 2.0   ## Rechenzeit je Bild fuer den Neuaufbau
var _job := {}
var _job_center := Vector2.ZERO

func _begin_refresh() -> void:
	if map == null or field == null or player == null:
		return
	_job_center = Vector2(player.global_position.x, player.global_position.z)
	var mk := ExploreMap.markers(ruins, pois.discovered_ids if pois != null else {}, builder.pieces if builder != null else [], player.global_position, map)
	_job = map.render_region_begin(field, _job_center, extent(), RES, mk, segments.local_limits() if segments != null else Rect2())   # T185
	_t = 0.0

func _step_refresh() -> void:
	var t0 := Time.get_ticks_usec()
	var done := false
	while not done:
		done = map.render_region_rows(_job, 1)
		if (Time.get_ticks_usec() - t0) / 1000.0 >= SLICE_MS:
			break
	if done:
		_tex.texture = ImageTexture.create_from_image(_job["img"])
		_center = _job_center
		_job = {}

func _process(delta: float) -> void:
	if not visible or player == null:
		return
	_t += delta
	feed.tick(delta)
	if not _job.is_empty() and (not is_instance_valid(_job["field"]) or _job["field"] != field or map == null):
		_job = {}   # Segmentwechsel: das Gelaende, auf dem der Job rechnete, ist ersetzt oder freigegeben - neu beginnen statt auf Freigegebenes zu schreiben
	if not _job.is_empty():
		_step_refresh()
	else:
		var here := Vector2(player.global_position.x, player.global_position.z)
		if _center == Vector2.INF:
			refresh()   # erstes Bild sofort
		elif _t >= REFRESH_S or here.distance_to(_center) >= MOVE_M:
			_begin_refresh()
	_dot.queue_redraw()

## T367: hoechstens so viele Markierungen (die naechsten, eigene und geteilte), ohne Namen.
const MARK_MAX := 5
var marks: MapMarks
var mate_marks := {}
var signals: SmokeSignal   ## T552: Rauchzeichen, zusaetzlich zu MARK_MAX
var segments_cur := Callable()   ## () -> [Segment, Abstand]
var mark_dots: Array[Dictionary] = []   ## im letzten Bild: {px, dist} (Pruefstand)

func _draw_marks() -> void:
	mark_dots.clear()
	if marks == null or player == null or _center == Vector2.INF:
		return
	var cur: Vector2i = segments.cur if segments != null else Vector2i.ZERO
	var step: float = segments.spacing if segments != null else 0.0
	var all := []
	var me := Vector2(player.global_position.x, player.global_position.z)
	for m: Dictionary in marks.list:
		all.append([me.distance_to(MapMarks.local(m, cur, step)), m, MapView.MARK_COL])
	for e in feed.list:
		for m: Dictionary in mate_marks.get(e["id"], []):
			all.append([me.distance_to(MapMarks.local(m, cur, step)), m, e["color"]])
	all.sort_custom(func(a, b): return a[0] < b[0])
	for k in mini(all.size(), MARK_MAX):
		var q: Vector2 = Vector2(SIZE, SIZE) * 0.5 + (MapMarks.local(all[k][1], cur, step) - _center) * (SIZE / extent())
		q = q.clamp(Vector2(7, 7), Vector2(SIZE - 7, SIZE - 7))
		MapMarks.draw_symbol(_dot, q, int(all[k][1]["sym"]), all[k][2], 0.7)
		mark_dots.append({"px": q, "dist": all[k][0]})
	if signals != null:
		for m: Dictionary in signals.marks():
			var at := MapMarks.local(m, cur, step)
			var q := (Vector2(SIZE, SIZE) * 0.5 + (at - _center) * (SIZE / extent())).clamp(Vector2(8, 8), Vector2(SIZE - 8, SIZE - 8))
			MapMarks.draw_symbol(_dot, q, MapMarks.SMOKE, SmokeSignal.COL, 0.8)
			mark_dots.append({"px": q, "dist": me.distance_to(at)})

func _draw_dot() -> void:
	mate_dots.clear()
	_draw_marks()
	if _center != Vector2.INF:
		for e in feed.list:
			if not e["same"]:
				continue
			var wp: Vector2 = e["pos"]
			var q: Vector2 = Vector2(SIZE, SIZE) * 0.5 + (wp - _center) * (SIZE / extent())
			if q.x < -MATE_R or q.y < -MATE_R or q.x > SIZE + MATE_R or q.y > SIZE + MATE_R:
				continue
			_dot.draw_circle(q, MATE_R + 1.0, Color(0.05, 0.05, 0.05))
			_dot.draw_circle(q, MATE_R, e["color"])
			mate_dots.append({"id": e["id"], "px": q})
	var p := player_px()
	var red := Color(0.95, 0.15, 0.15)
	var yaw := float(player.get("yaw")) if player != null else 0.0
	var f := Vector2(-sin(yaw), -cos(yaw))
	_dot.draw_line(p + f * 4.0, p + f * 11.0, red, 2.0)
	_dot.draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), Color.WHITE)
	_dot.draw_rect(Rect2(p - Vector2(3, 3), Vector2(6, 6)), red)
