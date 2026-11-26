class_name SmokePlume
extends Node3D

## T177: duenne Rauchfahne ueber der Werkstatt-Ruine (Zimmermannsplan) - ein Hinweis aus der Ferne, kein Leuchtfeuer. COLUMNS Schwaden aus je PUFFS weichen,
## zur Kamera gedrehten Flocken; jede steigt in RISE_S Sekunden von der Dachhoehe bis HEIGHT m darueber, wird dabei breiter und blasser und treibt mit dem
## Wind (weather.wind_dir, Strecke mit weather.wind). Unbeleuchtet, ohne Nebel (sonst waere sie bei 600 m schon im Dunst verschwunden) mit eigener
## Entfernungs-Dunstung; kein Schatten, keine Kollision, kein Ton. Sichtbar bis VIS_END (bei 600 m sichtbar, bei 700 m nichts). Bleibt nach dem Nehmen des Plans.
const COLUMNS := 3
const PUFFS := 9
const HEIGHT := 18.0
const ROOF := 3.5
const RISE_S := 14.0
const DRIFT_MIN := 2.0       ## seitliche Strecke oben (m) bei Windstille
const DRIFT_WIND := 9.0      ## ... zusaetzlich bei voller Windstaerke
const VIS_END := 650.0

## T181: dieselbe Fahne in anderem Massstab (Raeucherwerk). Vorgaben = Werkstatt-Fahne (T177).
var columns := COLUMNS
var puffs := PUFFS
var height := HEIGHT
var roof := ROOF
var rise_s := RISE_S
var drift_min := DRIFT_MIN
var drift_wind := DRIFT_WIND
var vis_end := VIS_END
var fade_from := INF           ## ab hier blendet die Fahne bis vis_end aus (Werkstatt: hart bei vis_end)
var size0 := 2.4               ## Flockengroesse unten (m) ...
var size_grow := 6.0           ## ... plus so viel oben
var spread0 := 0.5             ## Seitenversatz der Schwaden unten (m) ...
var spread_grow := 1.5         ## ... plus so viel oben
var alpha_max := 0.8

var weather: Weather
var t := 0.0
var _puffs: Array[MeshInstance3D] = []
static var _shader: Shader
static var _tex: ImageTexture

func _init() -> void:
	name = "SmokePlume"

## T181: winzige Rauchsaeule ueber dem Raeucherwerk: 1,2 m hoch, unten 0,15 m breit, 3 hauchduenne Schwaden, zieht mit dem Wind; nur aus der Naehe
## sichtbar (blendet von 25 bis 32 m aus, ab 40 m sicher nichts). Fuss = Glutspitze des Moduls (lokal, `roof` = 0).
static func incense() -> SmokePlume:
	var sp := SmokePlume.new()
	sp.name = "IncenseSmoke"
	sp.columns = 3
	sp.puffs = 6
	sp.height = 1.2
	sp.roof = 0.0
	sp.rise_s = 4.5
	sp.drift_min = 0.05
	sp.drift_wind = 0.35
	sp.vis_end = 32.0
	sp.fade_from = 25.0
	sp.size0 = 0.15
	sp.size_grow = 0.35
	sp.spread0 = 0.015
	sp.spread_grow = 0.07
	sp.alpha_max = 0.32
	return sp

func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _plume_shader()
	mat.set_shader_parameter("tex", _soft_disc())
	mat.set_meta("keep", true)
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for c in columns:
		for k in puffs:
			var mi := MeshInstance3D.new()
			mi.mesh = quad
			mi.material_override = mat
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
			add_child(mi)
			_puffs.append(mi)
	_layout()

func _process(delta: float) -> void:
	t += delta
	_cull()   # T181: erst Sichtweite/Ausblendung, dann die Flocken (sonst stand die Saeule nach einem Sprung in die Naehe ein Bild lang mit Deckkraft 0)
	_layout()

## Sichtweite: jenseits VIS_END (Abstand der aktiven Kamera zum Fuss der Fahne) ist sie aus - eindeutig statt der Sichtbereich-Regel der Engine
## (die liess bei 700 m noch 346 Pixel stehen).
var in_range := true
var _fade := 1.0
func _cull() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var d := cam.global_position.distance_to(global_position) if cam != null else 0.0
	in_range = d <= vis_end
	_fade = 1.0 if d <= fade_from else clampf((vis_end - d) / (vis_end - fade_from), 0.0, 1.0)
	for mi in _puffs:
		mi.visible = in_range

## Flocken setzen: Phase 0..1 (unten -> oben) je Flocke, Schwaden gegeneinander versetzt.
func _layout() -> void:
	var wd: Vector2 = weather.wind_dir if weather != null else Weather.CLOUD_DIR.normalized()
	var wv := weather.wind if weather != null else 0.3
	var reach := drift_min + drift_wind * wv
	var side := Vector2(-wd.y, wd.x)
	for c in columns:
		for k in puffs:
			var mi := _puffs[c * puffs + k]
			var ph := fposmod(t / rise_s + float(k) / puffs + float(c) * 0.37, 1.0)
			var lat := wd * reach * pow(ph, 1.4) + side * (float(c) - float(columns - 1) * 0.5) * (spread0 + spread_grow * ph)
			mi.position = Vector3(lat.x, roof + ph * height, lat.y)
			var s := size0 + size_grow * ph
			mi.scale = Vector3(s, s, s)
			mi.set_instance_shader_parameter("alpha", alpha_max * _fade * smoothstep(0.0, 0.08, ph) * (1.0 - pow(ph, 1.6)))   # oben langsamer ausblenden

static func _plume_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D tex : source_color, filter_linear;
uniform vec3 smoke_col : source_color = vec3(0.80, 0.80, 0.82);
uniform vec3 haze_col : source_color = vec3(0.70, 0.76, 0.84);
instance uniform float alpha = 0.5;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(VERTEX);
	float haze = smoothstep(150.0, 700.0, d) * 0.3;
	ALBEDO = mix(smoke_col, haze_col, haze);
	ALPHA = texture(tex, UV).a * alpha;
}
"""
	return _shader

static func _soft_disc() -> ImageTexture:
	if _tex == null:
		var n := 64
		var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
		for y in n:
			for x in n:
				var r := Vector2((x + 0.5) / n * 2.0 - 1.0, (y + 0.5) / n * 2.0 - 1.0).length()
				img.set_pixel(x, y, Color(1, 1, 1, clampf(1.0 - r, 0.0, 1.0) ** 1.6))
		_tex = ImageTexture.create_from_image(img)
	return _tex

## Werkstatt-Ruine der Ruinen `ru` (Zimmermannsplan) oder {}.
static func workshop_of(ru: Ruins) -> Dictionary:
	if ru == null:
		return {}
	for s in ru.landmarks:
		if s.get("kind", &"") == &"workshop":
			return s
	return {}
