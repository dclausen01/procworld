class_name CatchBanner
extends CanvasLayer

## T498: grosse Meldung in der Bildmitte, wenn ein Fisch im Netz war ("Fisch gefangen!"). Einblenden 0,2 s, sichtbar bis 2,3 s, Ausblenden 0,4 s (zusammen 2,5 s).
## Schrift 80 px bei 1080 p (53 px bei 720 p, rund 398 px breit), fett, helle Farbe mit dunklem Rand und Schatten. Faengt keine Eingabe ab. Laeuft gerade ein Fundstueck-Hinweis
## (FindsBanner), steht diese Meldung darunter statt darueber. Unabhaengig von der Einstellung "Funde melden".
const FADE_IN := 0.2
const HOLD := 1.9
const FADE_OUT := 0.4
const TOTAL := FADE_IN + HOLD + FADE_OUT   # 2,5 s
const FONT_PX := 80.0
const LIFT_PX := 20.0            ## etwas ueber der Mitte, darunter liegt die Hinweiszeile am Fadenkreuz
const BELOW_FINDS_PX := 104.0    ## unter dem Fundstueck-Hinweis (dessen Schrift: 48 px)
const TEXT := "Fisch gefangen!"

var finds: FindsBanner         ## laeuft dort etwas, rutscht die Meldung nach unten
var log: Array[String] = []    ## alle gezeigten Texte (Tests)
var _t := -1.0
var _label: Label

func _init() -> void:
	layer = 9                   ## unter dem Fundstueck-Hinweis (10), ueber dem HUD
	name = "CatchBanner"

func _ready() -> void:
	_label = Label.new()
	_label.name = "Text"
	_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.add_theme_font_override("font", _bold())
	_label.add_theme_color_override("font_color", Color(1.0, 0.95, 0.70))
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_label.add_theme_constant_override("outline_size", 10)
	_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	_label.add_theme_constant_override("shadow_offset_x", 3)
	_label.add_theme_constant_override("shadow_offset_y", 4)
	_label.modulate.a = 0.0
	_label.visible = false
	add_child(_label)

static func _bold() -> Font:
	var f := SystemFont.new()
	f.font_weight = 700
	return f

func show_catch() -> void:
	log.append(TEXT)
	_t = 0.0
	_label.text = TEXT
	_label.visible = true
	var h := get_viewport().get_visible_rect().size.y if is_inside_tree() else 1080.0
	_label.add_theme_font_size_override("font_size", int(round(FONT_PX * h / 1080.0)))
	_place()

func _place() -> void:
	var px := BELOW_FINDS_PX if finds != null and finds.is_running() else -LIFT_PX
	var down := px * get_viewport().get_visible_rect().size.y / 1080.0
	_label.offset_top = down
	_label.offset_bottom = down

func shown_now() -> bool:
	return _t >= 0.0

func _process(delta: float) -> void:
	if _t < 0.0:
		return
	_t += delta
	var a := 1.0
	if _t < FADE_IN:
		a = _t / FADE_IN
	elif _t > TOTAL - FADE_OUT:
		a = clampf((TOTAL - _t) / FADE_OUT, 0.0, 1.0)
	_label.modulate.a = a
	_place()
	if _t >= TOTAL:
		_t = -1.0
		_label.visible = false
