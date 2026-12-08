class_name PotView
extends Node3D

## T372: sichtbarer Topf: offenes Gefaess (nach oben weiter), Inhalt in drei Hoehen, Dampf, Fortschrittsring, Hinweis darueber. Steht er ueber einem
## Feuer, haengt er an einem Gestell (zwei Pfosten neben der Flamme, Querstange) - so schwebt er nicht und bleibt auch stehen, wenn das Feuer verlischt.
## Nur Optik: Kosten, Kollision und Hub-Daten kommen weiter aus den Quadern in data/recipes.gd. Ursprung = Unterkante des Topfes.

const R_BOTTOM := 0.165
const R_TOP := 0.235
const H := 0.36
const LEVEL_Y := [0.0, 0.20, 0.27, 0.33]   ## Oberflaeche bei 0..3 Eintopf (tiefer als 0,2 verdeckt die Topfwand den Inhalt)
const POST_X := 0.47                       ## neben Flamme und Holzscheiten (+-0,45), vor den Kaminpfeilern (ab 0,50)
const POST_FOOT := -0.60
const BAR_Y := 0.50
const STEAM_FULL := 0.55
const STEAM_COOK := 0.85

var level := 0
var boiling := false
var surface: MeshInstance3D
var steam: SmokePlume
var ring: MeshInstance3D
var hint: Label3D
var crane: Node3D
var _surface_mat: ShaderMaterial
var _ring_mat: ShaderMaterial
static var _surface_shader: Shader
static var _ring_shader: Shader

func build(color: Color, alpha: float) -> void:
	name = "PotView"
	var outer := _mat(color, alpha)
	_add(_vessel(R_TOP, R_BOTTOM, H), outer, Vector3(0, H * 0.5, 0), self)
	var inner := _mat(Color(0.20, 0.13, 0.09), alpha)
	inner.cull_mode = BaseMaterial3D.CULL_FRONT
	_add(_vessel(R_TOP - 0.012, R_BOTTOM - 0.012, H - 0.012), inner, Vector3(0, H * 0.5 + 0.006, 0), self, false)
	var rim := TorusMesh.new()
	rim.inner_radius = R_TOP - 0.016
	rim.outer_radius = R_TOP + 0.016
	rim.rings = 20
	rim.ring_segments = 6
	_add(rim, _mat(color.darkened(0.25), alpha), Vector3(0, H, 0), self, false)
	crane = Node3D.new()
	crane.name = "Crane"
	add_child(crane)
	_add(_crane_mesh(), _mat(Color(0.16, 0.15, 0.15), alpha), Vector3.ZERO, crane, false)
	if alpha < 1.0:
		return
	surface = MeshInstance3D.new()
	surface.name = "Stew"
	_surface_mat = ShaderMaterial.new()
	_surface_mat.shader = _stew_shader()
	surface.material_override = _surface_mat
	surface.visible = false
	surface.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(surface)
	steam = SmokePlume.new()
	steam.name = "Steam"
	steam.columns = 2
	steam.puffs = 4
	steam.height = 0.55
	steam.roof = 0.0
	steam.rise_s = 1.6
	steam.drift_min = 0.02
	steam.drift_wind = 0.10
	steam.vis_end = 32.0
	steam.fade_from = 25.0
	steam.size0 = 0.19
	steam.size_grow = 0.30
	steam.spread0 = 0.05
	steam.spread_grow = 0.08
	steam.far_k = 0.0
	steam.color = Color(0.97, 0.98, 1.0)
	steam.position = Vector3(0, H + 0.04, 0)
	steam.visible = false
	add_child(steam)
	ring = MeshInstance3D.new()
	ring.name = "Ring"
	var q := QuadMesh.new()
	q.size = Vector2(0.30, 0.30)
	ring.mesh = q
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = _make_ring_shader()
	_ring_mat.render_priority = 4   # nach dem Dampf zeichnen, sonst waescht er den Ring aus
	ring.material_override = _ring_mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = Vector3(0, 0.74, 0)
	ring.visible = false
	add_child(ring)
	hint = Label3D.new()
	hint.name = "PotHint"
	hint.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	hint.no_depth_test = true
	hint.fixed_size = true
	hint.pixel_size = 0.0012
	hint.font_size = 20
	hint.outline_size = 8
	hint.position = Vector3(0, 1.0, 0)
	hint.visible = false
	add_child(hint)

func set_content(n: int, cooking: bool) -> void:
	if surface == null:
		return
	var show := n if not cooking else maxi(1, n)   # beim ersten Kochen steht schon Fluessigkeit im Topf
	if show != level or (show > 0) != surface.visible:
		level = show
		surface.visible = show > 0
		if show > 0:
			var y: float = LEVEL_Y[mini(show, 3)]
			var c := CylinderMesh.new()
			c.top_radius = lerpf(R_BOTTOM, R_TOP, y / H) - 0.016
			c.bottom_radius = c.top_radius
			c.height = 0.004
			c.radial_segments = 24
			surface.mesh = c
			surface.position = Vector3(0, y, 0)
	boiling = cooking
	_surface_mat.set_shader_parameter("boil", 1.0 if cooking else 0.0)
	var dense := STEAM_COOK if cooking else (STEAM_FULL if n >= 3 else 0.0)
	steam.visible = dense > 0.0
	steam.set_process(dense > 0.0)
	if dense > 0.0:
		steam.alpha_max = dense

## Fortschritt 0..1; < 0 = kein Ring.
func set_ring(p: float) -> void:
	if ring == null:
		return
	ring.visible = p >= 0.0
	if p >= 0.0:
		_ring_mat.set_shader_parameter("progress", p)

func set_hint(t: String) -> void:
	if hint == null:
		return
	if hint.text != t:
		hint.text = t
	hint.visible = t != ""

static func _vessel(top: float, bottom: float, h: float) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = top
	c.bottom_radius = bottom
	c.height = h
	c.radial_segments = 24
	c.rings = 0
	c.cap_top = false
	return c

static var _crane: ArrayMesh

## Gestell als EIN Netz (ein Zeichenaufruf): zwei Pfosten, Querstange, zwei Haenger.
static func _crane_mesh() -> ArrayMesh:
	if _crane == null:
		var st := SurfaceTool.new()
		var part := func(size: Vector3, at: Vector3) -> void:
			var b := BoxMesh.new()
			b.size = size
			st.append_from(b, 0, Transform3D(Basis(), at))
		for x: float in [-POST_X, POST_X]:
			part.call(Vector3(0.035, BAR_Y - POST_FOOT, 0.035), Vector3(x, (BAR_Y + POST_FOOT) * 0.5, 0))
		part.call(Vector3(POST_X * 2.0 + 0.04, 0.025, 0.025), Vector3(0, BAR_Y, 0))
		for x: float in [-R_TOP, R_TOP]:
			part.call(Vector3(0.012, BAR_Y - H, 0.012), Vector3(x, (BAR_Y + H) * 0.5, 0))
		_crane = st.commit()
	return _crane

static func _mat(c: Color, alpha: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(c.r, c.g, c.b, alpha)
	m.roughness = 0.85
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

static func _add(mesh: Mesh, mat: Material, pos: Vector3, to: Node3D, shadow := true) -> void:
	var mi := MeshInstance3D.new()
	if not shadow:
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	to.add_child(mi)

static func _stew_shader() -> Shader:
	if _surface_shader == null:
		_surface_shader = Shader.new()
		_surface_shader.code = """shader_type spatial;
render_mode cull_back;
uniform vec3 col : source_color = vec3(0.86, 0.50, 0.14);
uniform float boil = 0.0;
varying vec3 mp;
void vertex() { mp = VERTEX; }
void fragment() {
	float wave = sin(mp.x * 55.0 + TIME * 5.0 * boil) * sin(mp.z * 48.0 - TIME * 4.0 * boil);
	float bubble = boil * step(0.45, sin(mp.x * 80.0 + TIME * 7.0) * sin(mp.z * 74.0 + TIME * 5.5));
	vec3 c = col * (1.0 + 0.10 * wave + 0.25 * boil * wave);
	c = mix(c, vec3(1.0, 0.82, 0.50), bubble);
	ALBEDO = c;
	EMISSION = c * 0.18;
	ROUGHNESS = 0.4;
}
"""
	return _surface_shader

static func _make_ring_shader() -> Shader:
	if _ring_shader == null:
		_ring_shader = Shader.new()
		_ring_shader.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;
uniform float progress = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	if (r < 0.68 || r > 1.0) { discard; }
	float a = fract(atan(p.x, -p.y) / 6.2831853 + 1.0);
	ALBEDO = a <= progress ? vec3(1.0, 0.80, 0.05) : vec3(0.05, 0.05, 0.07);
	ALPHA = 1.0;
}
"""
	return _ring_shader
