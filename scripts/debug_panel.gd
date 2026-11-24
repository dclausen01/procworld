class_name DebugPanel
extends CanvasLayer

## T50: Debug-Menue (F3), reines Testwerkzeug. Uhrzeit (Schieber, +/- 1 h), Jahreszeit, Wetter, Schalter "freies Wetter".
## Aenderungen wirken sofort. Das Menue schreibt nichts in den Spielstand ausser der ohnehin gesicherten Zeit
## (TimeOfDay.hour/day). Geschlossen ist es unsichtbar und verbraucht keine Eingabe ausser F3.

const SEASON_MID := [1.5, 4.5, 7.5, 10.5]   ## Jahrestag der Jahreszeitmitten (Fruehling, Sommer, Herbst, Winter)
const WEATHERS := [&"clear", &"overcast", &"rain", &"snow"]
const WEATHER_NAMES := ["Klar", "Bedeckt", "Regen", "Schnee"]

var tod: TimeOfDay
var weather: Weather
var player: PlayerController
var gathering: Gathering
var builder: Builder
var pois: Pois
var ui: GameUi
var is_open := false
var free_weather := true
## T146: im Hub ist jede Aenderung ein Antrag (world_request). Gesetzt = Hub online; Aufruf mit einem Dictionary {what, ...}.
var net_request := Callable()
var _dragging := false

var _root: Control
var _hour_slider: HSlider
var _hour_label: Label
var _season_label: Label
var _weather_label: Label
var _free_check: CheckBox
var _guard := false

func setup(time_node: TimeOfDay, weather_node: Weather, ui_node: GameUi = null) -> void:
	tod = time_node
	weather = weather_node
	ui = ui_node
	layer = 50
	_build()
	_root.visible = false

func _build() -> void:
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(360, 0)
	_root.add_child(panel)
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)   # rechts, damit Rohstoffleiste und Aufgabenkarte frei bleiben
	panel.offset_left = -360.0
	panel.offset_right = 0.0
	panel.offset_top = 60.0
	panel.offset_right = -16.0
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var title := Label.new()
	title.text = "Debug (F3)"
	title.add_theme_font_size_override("font_size", 20)
	box.add_child(title)
	_hour_label = Label.new()
	box.add_child(_hour_label)
	_hour_slider = HSlider.new()
	_hour_slider.min_value = 0.0
	_hour_slider.max_value = 24.0
	_hour_slider.step = 0.25
	_hour_slider.custom_minimum_size = Vector2(320, 24)
	_hour_slider.value_changed.connect(func(v): if not _guard and not _net(): set_hour(v))
	_hour_slider.drag_started.connect(func(): _dragging = true)
	_hour_slider.drag_ended.connect(func(_c):
		_dragging = false
		if _net():
			set_hour(_hour_slider.value))   # im Hub erst beim Loslassen EIN Antrag
	box.add_child(_hour_slider)
	var hrow := HBoxContainer.new()
	box.add_child(hrow)
	for spec in [["-1 h", -1.0], ["+1 h", 1.0], ["02:00", 2.0], ["12:00", 12.0], ["22:00", 22.0]]:
		var b := Button.new()
		b.text = spec[0]
		var v: float = spec[1]
		if spec[0].begins_with("-") or spec[0].begins_with("+"):
			b.pressed.connect(func(): set_hour(tod.hour + v))
		else:
			b.pressed.connect(func(): set_hour(v))
		hrow.add_child(b)
	_season_label = Label.new()
	box.add_child(_season_label)
	var srow := HBoxContainer.new()
	box.add_child(srow)
	for i in 4:
		var b := Button.new()
		b.text = Seasons.NAMES[i]
		b.pressed.connect(func(): set_season(i))
		srow.add_child(b)
	_weather_label = Label.new()
	box.add_child(_weather_label)
	var wrow := HBoxContainer.new()
	box.add_child(wrow)
	for i in 4:
		var b := Button.new()
		b.text = WEATHER_NAMES[i]
		var kind: StringName = WEATHERS[i]
		b.pressed.connect(func(): set_weather(kind))
		wrow.add_child(b)
	_free_check = CheckBox.new()
	_free_check.text = "Freies Wetter (folgt der Zeit)"
	_free_check.button_pressed = true
	_free_check.toggled.connect(func(on): if not _guard: set_free_weather(on))
	box.add_child(_free_check)
	_refresh()

# ---------------------------------------------------------------- Aktionen (auch fuer Tests)

func _net() -> bool:
	return net_request.is_valid()

func set_hour(h: float) -> void:
	if _net():
		net_request.call({"what": "time", "day": tod.day, "hour": fposmod(h, 24.0) if h < 24.0 else 23.99})
		return
	tod.hour = h   # setzt fposmod und wendet Licht an
	_refresh()

## Vom Hub bestaetigte Aenderung des Wetters (Zeit/Jahreszeit kommen ueber die Hub-Uhr).
func apply_weather(kind: String) -> void:
	if kind == "free":
		free_weather = true
		if weather != null:
			weather.follow_time = true
	else:
		free_weather = false
		if weather != null:
			weather.force(StringName(kind))
	_refresh()

## Setzt die Spielzeit auf die Mitte der Jahreszeit `i` (0 Fruehling .. 3 Winter) im aktuellen Jahr.
func set_season(i: int) -> void:
	var sd := tod.total_hours() / 24.0 + Seasons.START_OFFSET
	var year := floorf(sd / Seasons.YEAR_DAYS)
	var target_day := year * Seasons.YEAR_DAYS + float(SEASON_MID[i]) - Seasons.START_OFFSET
	if _net():
		net_request.call({"what": "season", "i": i, "day": maxi(0, int(round(target_day))), "hour": tod.hour})
		return
	tod.day = maxi(0, int(round(target_day)))
	if weather != null:
		weather.force_season(float(SEASON_MID[i]))   # gilt, falls die Zeit steht
		weather._update_season()
		weather._apply()
	_refresh()

func set_weather(kind: StringName) -> void:
	if _net():
		net_request.call({"what": "weather", "kind": str(kind)})
		return
	free_weather = false
	if weather != null:
		weather.force(kind)
	_refresh()

func set_free_weather(on: bool) -> void:
	if _net():
		net_request.call({"what": "weather", "kind": "free" if on else "clear"})
		_refresh()
		return
	free_weather = on
	if weather != null:
		weather.follow_time = on
	_refresh()

# ---------------------------------------------------------------- Oeffnen

func toggle() -> void:
	set_open(not is_open)

func set_open(open: bool) -> void:
	if open == is_open:
		return
	if open and ui != null and ui.panel_open:
		return   # Rezeptpanel hat Vorrang
	is_open = open
	if open:
		Modals.open(&"debug")
	else:
		Modals.close(&"debug")
	_root.visible = open
	_refresh()
	_set_blocked(open)
	if ui != null:
		ui._set_mouse(not open)
	else:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED

func _set_blocked(b: bool) -> void:
	if player != null:
		player.ui_blocked = b
	if gathering != null:
		gathering.blocked = b
	if builder != null:
		builder.blocked = b
	if pois != null:
		pois.blocked = b

func _input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode
		if k == KEY_F3:
			toggle()
			_handled()
		elif k == KEY_ESCAPE and is_open and Modals.top() == &"debug":
			set_open(false)
			_handled()

func _refresh() -> void:
	if _hour_label == null or tod == null:
		return
	_guard = true
	var h := tod.hour
	_hour_label.text = "Uhrzeit %02d:%02d" % [int(h), int((h - floorf(h)) * 60.0)]
	if not _dragging:
		_hour_slider.value = h
	var sd := Seasons.season_day(tod.total_hours())
	_season_label.text = "Jahreszeit: %s (Tag %.1f)" % [Seasons.season_name(sd), Seasons.year_day(sd)]
	if weather != null:
		_weather_label.text = "Wetter: %s (Wolken %.2f, Regen %.2f, Schnee %.2f)" % [("frei" if free_weather else "erzwungen"), weather.cloud, weather.rain, weather.snow]
	_free_check.button_pressed = free_weather
	_guard = false

func _process(_delta: float) -> void:
	if is_open:
		_refresh()

func _handled() -> void:
	var vp := get_viewport() if is_inside_tree() else null
	if vp != null:
		vp.set_input_as_handled()
