class_name FpsMeter
extends Label

## FPS und Bildzeit im Spiel, rechts unter der Minikarte. An/aus mit F4 oder dem Haken in der F1-Tafel (PlayerSettings "fps_anzeige", Vorgabe aus).
## Gemessen wird mit der Wanduhr (nicht mit `delta`, das folgt Engine.time_scale): alle UPDATE_S Mittelwert und laengstes Bild des Fensters.
## Solange ein Fenster den Bildschirm fuellt (`covered`), ist die Anzeige wie Kompass und Minikarte ausgeblendet.
const SETTING := "fps_anzeige"
const UPDATE_S := 0.5
const TOP := 298.0      ## unter der Minikarte (y 140 bis 290)
const RIGHT := 24.0     ## wie der Rand der Minikarte
const BOX := Vector2(200, 48)

var covered := Callable()
var _last_us := 0
var _frames := 0
var _sum_us := 0
var _max_us := 0

func _init() -> void:
	name = "FpsMeter"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	size = BOX
	add_theme_font_size_override("font_size", 16)
	add_theme_color_override("font_color", Color(1, 1, 1))
	add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	add_theme_constant_override("outline_size", 5)
	visible = false

static func toggle() -> void:
	PlayerSettings.set_bool(SETTING, not PlayerSettings.get_bool(SETTING))

func _process(_delta: float) -> void:
	var now := Time.get_ticks_usec()
	var dt := now - _last_us
	_last_us = now
	var on: bool = PlayerSettings.get_bool(SETTING) and not (covered.is_valid() and bool(covered.call()))
	if not on:
		visible = false
		return
	position = Vector2(get_viewport_rect().size.x - BOX.x - RIGHT, TOP)
	if not visible:   # gerade eingeschaltet oder wieder frei: Fenster neu beginnen
		visible = true
		text = "FPS ..."
		_frames = 0
		_sum_us = 0
		_max_us = 0
		return
	_frames += 1
	_sum_us += dt
	_max_us = maxi(_max_us, dt)
	if _sum_us >= int(UPDATE_S * 1000000.0):
		var mean_ms := _sum_us / 1000.0 / _frames
		text = "%.0f FPS\n%.1f ms (max %.0f)" % [1000.0 / maxf(mean_ms, 0.001), mean_ms, _max_us / 1000.0]
		_frames = 0
		_sum_us = 0
		_max_us = 0
