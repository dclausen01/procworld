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
	_title.position = Vector2((vp.x - 240.0) * 0.5, _tex.position.y - 30.0)

func open() -> void:
	refresh()
	is_open = true
	visible = true

func close() -> void:
	is_open = false
	visible = false

func refresh() -> void:
	var marks := ExploreMap.markers(ruins, pois.discovered_ids if pois != null else {}, builder.pieces if builder != null else [], player.global_position if player != null else Vector3.ZERO, map)
	marker_count = marks.size()
	_tex.texture = ImageTexture.create_from_image(map.render(field, marks, player.yaw if player != null else 0.0))
