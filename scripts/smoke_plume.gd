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

var weather: Weather
var t := 0.0
var _puffs: Array[MeshInstance3D] = []
static var _shader: Shader
static var _tex: ImageTexture

func _init() -> void:
	name = "SmokePlume"

func _ready() -> void:
	var mat := ShaderMaterial.new()
	mat.shader = _plume_shader()
	mat.set_shader_parameter("tex", _soft_disc())
	var quad := QuadMesh.new()
	quad.size = Vector2(1, 1)
	for c in COLUMNS:
		for k in PUFFS:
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
	_layout()
	_cull()

## Sichtweite: jenseits VIS_END (Abstand der aktiven Kamera zum Fuss der Fahne) ist sie aus - eindeutig statt der Sichtbereich-Regel der Engine
## (die liess bei 700 m noch 346 Pixel stehen).
var in_range := true
func _cull() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	in_range = cam == null or cam.global_position.distance_to(global_position) <= VIS_END
	for mi in _puffs:
		mi.visible = in_range

## Flocken setzen: Phase 0..1 (unten -> oben) je Flocke, Schwaden gegeneinander versetzt.
func _layout() -> void:
	var wd: Vector2 = weather.wind_dir if weather != null else Weather.CLOUD_DIR.normalized()
	var wv := weather.wind if weather != null else 0.3
	var reach := DRIFT_MIN + DRIFT_WIND * wv
	var side := Vector2(-wd.y, wd.x)
	for c in COLUMNS:
		for k in PUFFS:
			var mi := _puffs[c * PUFFS + k]
			var ph := fposmod(t / RISE_S + float(k) / PUFFS + float(c) * 0.37, 1.0)
			var lat := wd * reach * pow(ph, 1.4) + side * (float(c) - 1.0) * (0.5 + 1.5 * ph)
			mi.position = Vector3(lat.x, ROOF + ph * HEIGHT, lat.y)
			var s := 2.4 + 6.0 * ph
			mi.scale = Vector3(s, s, s)
			mi.set_instance_shader_parameter("alpha", 0.8 * smoothstep(0.0, 0.08, ph) * (1.0 - pow(ph, 1.6)))   # oben langsamer ausblenden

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
