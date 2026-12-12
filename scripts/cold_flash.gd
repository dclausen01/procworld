class_name ColdFlash
extends CanvasLayer

## T410: blauer Rand-Flash als Kaeltewarnung. Frost.flash_due meldet ihn alle 120 s in der Stufe "beissend"; hier wird er gezeichnet:
## 0,35 s, Blau mit Alpha 0,35 am Bildrand, nach innen weich auslaufend, Bildmitte unveraendert. Abschaltbar ueber PlayerSettings "cold_flash".
## Laeuft auch bei angehaltenem Spiel weiter, damit nichts stehen bleibt (wie HitFeedback).
const FLASH_S := 0.35
const FLASH_S_REL := FLASH_S / 120.0   ## Anteil der Zeit, in der der Flash zu sehen ist (fuer die gewichtete Bildzeit)
const ALPHA := 0.35
const INK := Color(0.10, 0.35, 1.0)   ## Farbton ca. 224 Grad

const SHADER := "shader_type canvas_item;
uniform vec4 ink : source_color = vec4(0.1, 0.35, 1.0, 1.0);
uniform float strength = 0.35;
void fragment() {
	vec2 d = abs(UV - vec2(0.5)) * 2.0;   // 0 in der Mitte, 1 am Rand
	float e = max(d.x, d.y * 1.0);
	float a = smoothstep(0.55, 1.0, e);
	COLOR = vec4(ink.rgb, strength * a);
}"

var rect: ColorRect
var t := INF            ## Sekunden seit dem Start des Flashs (INF: ruhig)
var flashes := 0        ## gezeigte Flashes (Pruefstand)
var requested := 0      ## gemeldete Flashes, auch die bei ausgeschalteter Option
var _mat: ShaderMaterial

func _init() -> void:
	name = "ColdFlash"
	layer = 7
	process_mode = Node.PROCESS_MODE_ALWAYS
	rect = ColorRect.new()
	rect.name = "Edge"
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_mat.set_shader_parameter("ink", INK)
	rect.material = _mat
	rect.visible = false
	add_child(rect)

func fire() -> void:
	requested += 1
	if not PlayerSettings.get_bool("cold_flash"):
		return
	flashes += 1
	t = 0.0
	_set_strength(0.0)
	rect.visible = true

## Weich ein und aus: Dreieck mit Gipfel bei 0,35 s * 0,3.
static func level_at(s: float) -> float:
	if s < 0.0 or s >= FLASH_S:
		return 0.0
	var peak := FLASH_S * 0.3
	return s / peak if s < peak else 1.0 - (s - peak) / (FLASH_S - peak)

func _set_strength(k: float) -> void:
	_mat.set_shader_parameter("strength", ALPHA * k)

func advance(dt: float) -> void:
	if t == INF:
		return
	t += dt
	if t >= FLASH_S:
		t = INF
		rect.visible = false
		return
	_set_strength(level_at(t))

func _process(delta: float) -> void:
	advance(delta)
