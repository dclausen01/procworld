class_name WindGauge
extends Control

## T139: Windanzeige oben rechts (nur mit dem Windstein im Gepaeck): Pfeil = Richtung, in die der Wind weht (relativ zum Blick, oben = vorwaerts), 1-3 Striche = Staerke.
## Der Windstein verlaengert ausserdem die Gleitstrecke (T140): `glide_factor`.

const GLIDE_FACTOR := 1.5   ## Gleitzahl mit Windstein gegenueber ohne (Messung in T140)

var inventory: Inventory
var weather: Weather
var player: Node3D
var strokes := 0            ## 0 = nicht angezeigt, sonst 1..3
var arrow_angle := 0.0      ## Bogenmass relativ zum Blick (0 = vorwaerts)

static func glide_factor(inv: Inventory) -> float:
	return GLIDE_FACTOR if inv != null and inv.count(SummitSecret.WIND_ITEM) > 0 else 1.0

## Strichzahl zur Windstaerke 0..1.
static func strokes_for(wind: float) -> int:
	return 1 if wind < 0.34 else (2 if wind < 0.67 else 3)

func _ready() -> void:
	name = "WindGauge"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(64, 64)
	size = Vector2(64, 64)
	visible = false

func _process(_delta: float) -> void:
	if inventory == null or weather == null or player == null:
		return
	visible = inventory.count(SummitSecret.WIND_ITEM) > 0
	if not visible:
		strokes = 0
		return
	strokes = strokes_for(weather.wind)
	# Weltrichtung des Windes (x, z) -> Winkel gegen "vorwaerts": Blick yaw 0 schaut nach -Z; positive Yaw dreht nach links
	var wd: Vector2 = weather.wind_dir   # T177: eine Quelle (Vorgabe CLOUD_DIR)
	var world_ang := atan2(wd.x, -wd.y)        # 0 = nach -Z, wachsend nach +X (rechts)
	arrow_angle = wrapf(world_ang + player.yaw, -PI, PI)
	queue_redraw()

func _draw() -> void:
	var c := Vector2(32, 26)
	var dirv := Vector2(sin(arrow_angle), -cos(arrow_angle))
	var tip := c + dirv * 20.0
	var tail := c - dirv * 14.0
	var side := Vector2(-dirv.y, dirv.x)
	draw_line(tail, tip, Color(1, 1, 1, 0.95), 3.0)
	draw_colored_polygon(PackedVector2Array([tip, tip - dirv * 10.0 + side * 6.0, tip - dirv * 10.0 - side * 6.0]), Color(1, 1, 1, 0.95))
	for k in strokes:
		draw_line(Vector2(14 + k * 12, 58), Vector2(14 + k * 12, 48), Color(1, 1, 1, 0.95), 3.0)
