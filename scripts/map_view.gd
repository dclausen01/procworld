class_name MapView
extends Control

## T71: Kartenansicht (Taste M). Zeigt ExploreMap.render als Bild ueber der Welt; nur mit der Verwitterten Karte.

var map: ExploreMap
var field: HeightField
var ruins: Ruins
var pois: Pois
var builder: Builder
var player: PlayerController
var is_open := false
var marker_count := 0
var _tex: TextureRect
var _dim: ColorRect
var _title: Label
var _you: Control            ## T102: Spielerpunkt + Blickstrich, jedes Bild neu gezeichnet (nicht im Kartenbild)
var _revealed_seen := -1
var _since_refresh := 0.0
const REFRESH_S := 1.0       ## Kartenbild (Aufdeckung, Bauten) hoechstens so oft neu

func _ready() -> void:
	name = "MapView"
	mouse_filter = Control.MOUSE_FILTER_STOP
	_dim = ColorRect.new()
	_dim.color = Color(0, 0, 0, 0.6)
	_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_dim)
	_tex = TextureRect.new()
	_tex.size = Vector2(ExploreMap.IMG, ExploreMap.IMG)
	_tex.stretch_mode = TextureRect.STRETCH_KEEP
	_tex.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_tex.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_tex)
	_you = Control.new()
	_you.name = "You"
	_you.size = Vector2(ExploreMap.IMG, ExploreMap.IMG)
	_you.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_you.draw.connect(_draw_you)
	add_child(_you)
	_title = Label.new()
	_title.text = "Karte   (M schliesst)   N oben"
	_title.add_theme_font_size_override("font_size", 18)
	_title.add_theme_color_override("font_color", Color(1, 1, 1))
	add_child(_title)
	_fit()
	get_viewport().size_changed.connect(_fit)
	visible = false

## Unter einer CanvasLayer liefern Anker keine Flaeche (siehe GameUi._fit): alles von Hand nach der Viewport-Groesse.
func _fit() -> void:
	var vp := get_viewport_rect().size
	position = Vector2.ZERO
	size = vp
	_dim.size = vp
	_tex.position = (vp - _tex.size) * 0.5
	_you.position = _tex.position
	_title.position = Vector2((vp.x - 240.0) * 0.5, _tex.position.y - 30.0)

func open() -> void:
	refresh()
	_since_refresh = 0.0
	is_open = true
	visible = true

func close() -> void:
	is_open = false
	visible = false

func refresh() -> void:
	var marks := ExploreMap.markers(ruins, pois.discovered_ids if pois != null else {}, builder.pieces if builder != null else [], player.global_position if player != null else Vector3.ZERO, map)
	marker_count = marks.size()
	_revealed_seen = map.revealed_count()
	_tex.texture = ImageTexture.create_from_image(map.render(field, marks, player.yaw if player != null else 0.0, false))

## T102: Punkt folgt dem Spieler in Echtzeit; das Kartenbild selbst wird gedrosselt aufgefrischt, wenn sich die Aufdeckung aendert.
func _process(delta: float) -> void:
	if not is_open:
		return
	_since_refresh += delta
	if _since_refresh >= REFRESH_S and map != null and map.revealed_count() != _revealed_seen:
		refresh()
		_since_refresh = 0.0
	_you.queue_redraw()

## Pixelposition des Spielers im Kartenbild (0..IMG).
func player_px() -> Vector2:
	if player == null or map == null:
		return Vector2(-1, -1)
	return map.px_of(player.global_position.x, player.global_position.z)

func _draw_you() -> void:
	if player == null or map == null:
		return
	var p := player_px()
	var red := Color(0.95, 0.15, 0.15)
	var f := Vector2(-sin(player.yaw), -cos(player.yaw))
	_you.draw_line(p + f * 6.0, p + f * 16.0, red, 2.0)
	_you.draw_rect(Rect2(p - Vector2(6, 6), Vector2(12, 12)), Color.WHITE)
	_you.draw_rect(Rect2(p - Vector2(5, 5), Vector2(10, 10)), red)
