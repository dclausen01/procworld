class_name SmokePlume
extends Node3D

## T177: duenne Rauchfahne ueber der Werkstatt-Ruine (Zimmermannsplan) - ein Hinweis aus der Ferne, kein Leuchtfeuer. COLUMNS Schwaden aus je PUFFS weichen,
## zur Kamera gedrehten Flocken; jede steigt in RISE_S Sekunden von der Dachhoehe bis HEIGHT m darueber, wird dabei breiter und blasser und treibt mit dem
## Wind (weather.wind_dir, Strecke mit weather.wind). Unbeleuchtet, ohne Nebel (sonst waere sie bei 600 m schon im Dunst verschwunden) mit eigener
## Entfernungs-Dunstung; kein Schatten, keine Kollision, kein Ton. Sichtbar bis VIS_END (bei 600 m sichtbar, bei 700 m nichts). Bleibt nach dem Nehmen des Plans.
## T197: duenner (Dennis: "viel zu massiv"): 9 statt 18 m hoch, 2 x 6 statt 3 x 9 Flocken, 1,1 -> 3,4 m statt 2,4 -> 8,4 m, Deckkraft hoechstens 0,38
## statt 0,8; nachts mit der Tageshelligkeit gedaempft (Faktor NIGHT_DIM bei voller Nacht) statt wie eine Lampe zu leuchten.
const COLUMNS := 2
const PUFFS := 6
const HEIGHT := 9.0
const ROOF := 3.5
const RISE_S := 7.0
const DRIFT_MIN := 1.0       ## seitliche Strecke oben (m) bei Windstille
const DRIFT_WIND := 4.5      ## ... zusaetzlich bei voller Windstaerke
const VIS_END := 650.0
const NIGHT_DIM := 0.35      ## T197: Rauchfarbe bei voller Nacht (1,0 am Tag)
## T197: duenn aus der Naehe, aber aus der Ferne weiter ein Hinweis (vorher 8,4 m grosse Flocken mit Deckkraft 0,8): ab FAR_FROM m waechst die
## Flocke mindestens auf FAR_K * Abstand (aus 600 m 12 m; die alte Fahne hatte 27 Flocken bis 8,4 m, die neue 12) und die Deckkraft bis FAR_FULL m auf FAR_ALPHA. In der Naehe gilt die Tabelle.
const FAR_K := 0.02
const FAR_ALPHA := 0.8
const FAR_FROM := 150.0
const FAR_FULL := 450.0

## T181: dieselbe Fahne in anderem Massstab (Raeucherwerk). Vorgaben = Werkstatt-Fahne (T177/T197).
var columns := COLUMNS
var puffs := PUFFS
var height := HEIGHT
var roof := ROOF
var rise_s := RISE_S
var drift_min := DRIFT_MIN
var drift_wind := DRIFT_WIND
var vis_end := VIS_END
var fade_from := INF           ## ab hier blendet die Fahne bis vis_end aus (Werkstatt: hart bei vis_end)
var size0 := 1.1               ## Flockengroesse unten (m) ...
var size_grow := 2.3           ## ... plus so viel oben
var spread0 := 0.3             ## Seitenversatz der Schwaden unten (m) ...
var spread_grow := 0.9         ## ... plus so viel oben
var alpha_max := 0.38
var night_dim := NIGHT_DIM     ## T197: Helligkeit bei voller Nacht; 1,0 = keine Daempfung (Raeucherwerk T181 bleibt wie es war)
var light := 1.0               ## aktueller Helligkeitsfaktor der Rauchfarbe (Pruefstand)
var far_k := FAR_K             ## T197: Mindestgroesse einer Flocke je Meter Kameraabstand (Werkstatt: bleibt aus 600 m ein Hinweis); 0 = aus
var far_alpha := FAR_ALPHA     ## T197: Deckkraft, auf die die Fahne in der Ferne (ab FAR_FROM bis FAR_FULL m) anwaechst
var color := Color(0.80, 0.80, 0.82)   ## Rauchfarbe am Tag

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
	sp.night_dim = 1.0
	sp.far_k = 0.0
	return sp

## T197: Kamin-Fahne eines Hauses (vorher 28 graue CPU-Partikel, Deckkraft 0,7, unbeleuchtet): eine Schwade aus 4 Flocken, 5 m hoch,
## 0,5 -> 1,4 m, Deckkraft hoechstens 0,26; nur aus der Naehe (blendet von 50 bis 60 m aus, ab 60 m nichts). Fuss = Kaminoeffnung (`roof` = 0).
static func chimney() -> SmokePlume:
	var sp := SmokePlume.new()
	sp.name = "Smoke"
	sp.columns = 1
	sp.puffs = 4
	sp.height = 5.0
	sp.roof = 0.0
	sp.rise_s = 5.0
	sp.drift_min = 0.3
	sp.drift_wind = 1.5
	sp.vis_end = 60.0
	sp.fade_from = 50.0
	sp.size0 = 0.5
	sp.size_grow = 0.9
	sp.spread0 = 0.0
	sp.spread_grow = 0.0
	sp.alpha_max = 0.26
	sp.far_k = 0.0
	sp.color = Color(0.40, 0.40, 0.41)   # dunkelgrau wie der alte Kaminrauch: hellgrau verschwindet vor dem Taghimmel
	return sp

## T426 Etappe 2: Rauchsaeule als Landmarke (bewohnte Huette, Signalfeuer): hoch genug, um ueber den Wald zu ragen, sichtbar bis 900 m.
## Fuss = Kaminoeffnung bzw. Feuerschale (`roof` = 0).
static func beacon() -> SmokePlume:
	var sp := SmokePlume.new()
	sp.name = "Rauchsaeule"
	sp.columns = 1
	sp.puffs = 20
	sp.height = 24.0
	sp.roof = 0.0
	sp.rise_s = 16.0
	sp.drift_min = 1.0
	sp.drift_wind = 5.0
	sp.vis_end = 900.0
	sp.fade_from = 750.0
	sp.size0 = 1.8
	sp.size_grow = 4.2
	sp.spread0 = 0.0
	sp.spread_grow = 0.0
	sp.alpha_max = 0.8
	sp.far_alpha = 0.8
	sp.color = Color(0.52, 0.51, 0.52)   # Mittelgrau: hebt sich vom Himmel wie vom gruenen Hang ab (dunkel und hell verschwinden je vor einem)
	return sp

## T552: Rauchzeichen: dichte, dunkle Saeule, hoeher und dunkler als jede andere, bis 1200 m zu sehen. Fuss = Feuer (`roof` = 0).
static func signal_column() -> SmokePlume:
	var sp := beacon()
	sp.name = "Rauchzeichen"
	sp.puffs = 32
	sp.height = 65.0
	sp.rise_s = 20.0
	sp.vis_end = 1200.0
	sp.fade_from = 1000.0
	sp.size0 = 4.0
	sp.size_grow = 13.0
	sp.alpha_max = 0.95
	sp.far_alpha = 0.95
	sp.night_dim = 0.08   # nachts fast schwarz: dunkler als der Nachthimmel
	sp.color = Color(0.13, 0.12, 0.12)
	return sp

var _mat: ShaderMaterial

func _ready() -> void:
	var mat := ShaderMaterial.new()
	_mat = mat
	mat.shader = _plume_shader()
	mat.set_shader_parameter("tex", _soft_disc())
	mat.set_meta("keep", true)
	mat.set_shader_parameter("smoke_col", color)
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
	_dim()
	_cull()   # T181: erst Sichtweite/Ausblendung, dann die Flocken (sonst stand die Saeule nach einem Sprung in die Naehe ein Bild lang mit Deckkraft 0)
	_layout()

## T197: Rauchfarbe mit der Tageshelligkeit daempfen (unbeleuchteter Shader: sonst leuchtet die Fahne nachts mit Tagesfarbe).
func _dim() -> void:
	var dl := 1.0
	if weather != null and weather.tod != null:
		dl = weather.tod.daylight()
	light = lerpf(night_dim, 1.0, dl)
	if _mat != null:
		_mat.set_shader_parameter("light", light)

## Sichtweite: jenseits VIS_END (Abstand der aktiven Kamera zum Fuss der Fahne) ist sie aus - eindeutig statt der Sichtbereich-Regel der Engine
## (die liess bei 700 m noch 346 Pixel stehen).
var in_range := true
var cam_dist := 0.0
var _fade := 1.0
func _cull() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var d := cam.global_position.distance_to(global_position) if cam != null else 0.0
	cam_dist = d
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
			var a := alpha_max
			if far_k > 0.0 and cam_dist > FAR_FROM:
				var fk := clampf((cam_dist - FAR_FROM) / (FAR_FULL - FAR_FROM), 0.0, 1.0)
				s = maxf(s, lerpf(s, far_k * cam_dist, fk))
				a = lerpf(alpha_max, far_alpha, fk)
			mi.scale = Vector3(s, s, s)
			mi.set_instance_shader_parameter("alpha", a * _fade * smoothstep(0.0, 0.08, ph) * (1.0 - pow(ph, 1.6)))   # oben langsamer ausblenden

static func _plume_shader() -> Shader:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
uniform sampler2D tex : source_color, filter_linear;
uniform vec3 smoke_col : source_color = vec3(0.80, 0.80, 0.82);
uniform vec3 haze_col : source_color = vec3(0.70, 0.76, 0.84);
instance uniform float alpha = 0.5;
uniform float light = 1.0;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(VERTEX);
	float haze = smoothstep(150.0, 700.0, d) * 0.3;
	ALBEDO = mix(smoke_col, haze_col, haze) * light;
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
