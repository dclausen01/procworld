class_name CreatureSurface
extends RefCounted

## T342: Oberflaeche der Kreaturen (Wolf, Riese, Wachter, Laeufer, Schatten, Pony, Spielerfigur) in drei Lagen, nur in Formstufe 1 (Mittel):
##  1. Facettenraster: Kasten statt gerundeter Huelle, je Seite 3x3 Flaechen am Rumpf, 2x2 am Kopf, 1x3 an Beinen (`grid_box`), flach schattiert.
##  2. Prozedurale Oberflaeche: ein FastNoiseLite-Rauschen (128x128, nahtlos, ein gemeinsames Bild fuer alle Arten, nie auf Platte), im Shader
##     triplanar im Koerperraum gelesen (haengt am Koerper, nicht am Bild), je Art mit festem Versatz (`seed_of`). Dunkelt die Farbe um 0 .. 12 % der Anzeige-Helligkeit (AMP 0,24 im linearen Licht des Shaders),
##     ohne Zeit, ohne Bewegung.
##  3. Rand: Fresnel-Dunkelrand, hoechstens EDGE (8 %), damit die Silhouette gegen Gras und Wasser steht.
## Die Staerken sind globale Shader-Parameter (cs_amp, cs_edge): Stufe 0 und 2 setzen beide auf 0, dann ist der Shader-Anteil bit-neutral.

const AMP := 0.24
const EDGE_DISPLAY := 0.08   ## Dunkelrand im Bild (Helligkeit der Anzeige, sRGB): hoechstens 8 %
const EDGE := 0.1667         ## dasselbe als Faktor im linearen Licht des Shaders: 1 - (1 - 0.08)^2,2 (Anzeige-Helligkeit = Licht^(1/2,2))
const NOISE_SIZE := 128
const NOISE_SEED := 4242
const SCALE := 1.7          ## Rauschperioden je Meter Koerperraum (Gliedmasse ~0,6 m = eine Periode)
const JITTER := 0.06        ## Streuung je Flaeche (nur nach unten: Farbe <= Grundfarbe)
const BUMP := 0.09          ## Gitterpunkte um bis zu BUMP * kleinste Kante nach INNEN verschoben (macht die Facetten unterscheidbar; die Huelle des Kastens waechst nie)
const GAIN := 1.03          ## Grundfarbe leicht angehoben: die Streuung dunkelt nur ab (Mittel -3 %), so bleibt die Tierfarbe im Mittel gleich
## Fester Versatz je Art (das "Seed"): gleiche Art = gleiches Muster, jede Art ein eigenes.
const SEEDS := {&"wolf": Vector3(0.13, 0.57, 0.31), &"giant": Vector3(0.71, 0.19, 0.83), &"guard": Vector3(0.42, 0.88, 0.05),
	&"runner": Vector3(0.64, 0.26, 0.49), &"base": Vector3(0.90, 0.35, 0.72), &"crab": Vector3(0.33, 0.71, 0.12), &"frostwolf": Vector3(0.21, 0.83, 0.47), &"alpha": Vector3(0.77, 0.09, 0.58), &"lizard": Vector3(0.05, 0.44, 0.67), &"lizard_open": Vector3(0.05, 0.44, 0.67), &"lizard_lurk": Vector3(0.05, 0.44, 0.67), &"eagle": Vector3(0.58, 0.95, 0.30), &"eagle_fold": Vector3(0.58, 0.95, 0.30), &"ember": Vector3(0.44, 0.19, 0.87), &"ember_hot": Vector3(0.44, 0.19, 0.87), &"pony": Vector3(0.28, 0.66, 0.94), &"player": Vector3(0.52, 0.04, 0.61)}

static var _tex: ImageTexture

static func seed_of(kind: StringName) -> Vector3:
	return SEEDS.get(kind, SEEDS[&"base"])

## Die globalen Parameter cs_amp und cs_edge stehen in project.godot ([shader_globals]); hier nur zur Lesbarkeit der Aufrufer.
static func ensure_globals() -> void:
	pass

## Staerke nach der Formstufe: nur Stufe 1 hat Oberflaeche und Rand.
static var cur_amp := AMP     ## zuletzt gesetzte Staerken (der kopflose Server liefert die globalen Parameter nicht zurueck)
static var cur_edge := EDGE
static func sync() -> void:
	ensure_globals()
	var on := FormStyle.of(FormStyle.CREATURES) == FormStyle.MID
	cur_amp = AMP if on else 0.0
	cur_edge = EDGE if on else 0.0
	RenderingServer.global_shader_parameter_set("cs_amp", cur_amp)
	RenderingServer.global_shader_parameter_set("cs_edge", cur_edge)

static func active() -> bool:
	return FormStyle.of(FormStyle.CREATURES) == FormStyle.MID

## Das gemeinsame Rauschbild: nahtlos, Kontrast gespreizt (Mittel 0,5, volle Spanne), mit Mip-Stufen (Ferne mittelt statt zu flimmern).
static func noise_tex() -> ImageTexture:
	if _tex != null:
		return _tex
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.seed = NOISE_SEED
	fn.frequency = 0.018
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 3
	var img := fn.get_seamless_image(NOISE_SIZE, NOISE_SIZE, false, false, 0.1, true)
	img.convert(Image.FORMAT_L8)
	for y in NOISE_SIZE:
		for x in NOISE_SIZE:
			var v := img.get_pixel(x, y).r
			img.set_pixel(x, y, Color(clampf((v - 0.5) * 4.0 + 0.5, 0.0, 1.0), 0, 0))
	img.generate_mipmaps()
	_tex = ImageTexture.create_from_image(img)
	return _tex

## Shader-Bausteine: vor `void fragment()` einfuegen; in vertex() `CS_VERTEX`, in fragment() `ALBEDO = cs_apply(ALBEDO, COLOR.a);`.
## COLOR.a = Randgewicht der Ecke (1 an Kanten und Ecken der Kaesten, 0 in der Flaechenmitte; `grid_box`). Eine Fresnel-Rechnung mit der Flaechennormale
## taugt hier nicht: Kaesten zeigen am Silhouettenrand oft frontal zur Kamera (gemessen: nur 1-3 % Randabfall statt 5-8 %).
const GLSL := """
global uniform float cs_amp;
global uniform float cs_edge;
uniform sampler2D cs_noise : repeat_enable, filter_linear_mipmap;
uniform vec3 cs_off = vec3(0.0);
uniform float cs_scale = 1.7;
varying vec3 cs_p;
varying vec3 cs_n;
#define CS_VERTEX cs_p = VERTEX; cs_n = NORMAL;
vec3 cs_apply(vec3 albedo, float edge_w) {
	vec3 w = pow(abs(normalize(cs_n)), vec3(4.0));
	w /= (w.x + w.y + w.z + 1e-5);
	vec3 p = cs_p * cs_scale + cs_off;
	float k = texture(cs_noise, p.yz).r * w.x + texture(cs_noise, p.xz + vec2(0.37, 0.11)).r * w.y + texture(cs_noise, p.xy + vec2(0.71, 0.53)).r * w.z;
	return albedo * (1.0 - cs_amp * (1.0 - k)) * (1.0 - cs_edge * pow(clamp(edge_w, 0.0, 1.0), 3.0));
}
"""

## Material fuer eine Art: gleicher Shader fuer alle, Versatz und Rauschbild je Material. `code` = kompletter Shader (muss GLSL einbinden).
static func material(shader: Shader, kind: StringName) -> ShaderMaterial:
	ensure_globals()
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("cs_noise", noise_tex())
	m.set_shader_parameter("cs_off", seed_of(kind))
	m.set_shader_parameter("cs_scale", SCALE)
	return m

## Shader fuer Pony und Spielerfigur: Vertexfarbe (mal Instanzfarbe, falls MultiMesh `use_colors`), Rauheit wie das alte Material.
static var _plain_sh: Shader
static func plain_shader() -> Shader:
	ensure_globals()
	if _plain_sh == null:
		_plain_sh = Shader.new()
		_plain_sh.code = "shader_type spatial;\n" + GLSL + """
void vertex() { CS_VERTEX }
void fragment() {
	ALBEDO = cs_apply(COLOR.rgb, COLOR.a);
	ROUGHNESS = 0.9;
}
"""
	return _plain_sh

# ---------------------------------------------------------------- Facettenraster

## Eine Flaeche je Seite im Raster (gu x gv), Kasten mit Mass s (ganze Kantenlaengen), Mitte c, gedreht um rot. Wie `Ruins._add_rbox` (gleiche Parameter), aber eckig,
## ohne Rundung; jeder Gitterpunkt (auch die Ecken) wird deterministisch um bis zu BUMP * kleinste Kante nach innen verschoben, damit die Flaechen
## verschieden zum Licht stehen. Jede Flaeche flach (eigene Normale je Dreieck), Farbe = col * Seitenschatten * Streuung (nur dunkler).
static func grid_box(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color, rot: Basis = Basis.IDENTITY) -> void:
	if minf(s.x, minf(s.y, s.z)) < Ruins.ROUND_MIN:
		Ruins._add_box(verts, norms, cols, idx, c, s, col, rot)   # Augen, Zaehne: zu klein fuer ein Raster
		return
	var g := grid_of(s)
	var h := s * 0.5
	var amp := BUMP * minf(s.x, minf(s.y, s.z))
	var faces := [[1, 1.0, 0, 2], [1, -1.0, 2, 0], [0, 1.0, 2, 1], [0, -1.0, 1, 2], [2, 1.0, 1, 0], [2, -1.0, 0, 1]]
	for f in faces:
		var a: int = f[0]
		var sg: float = f[1]
		var ua: int = f[2]
		var va: int = f[3]
		var nu: int = g[ua] + 1
		var nv: int = g[va] + 1
		var pts: Array[Vector3] = []
		var edge_w: Array[float] = []
		for j in nv:
			for i in nu:
				var p := Vector3.ZERO
				p[a] = sg * h[a]
				p[ua] = -h[ua] + s[ua] * float(i) / float(nu - 1)
				p[va] = -h[va] + s[va] * float(j) / float(nv - 1)
				var ext := 0   # Zahl der Achsen, in denen der Punkt aussen liegt: >= 2 = Kante oder Ecke des Kastens
				for ax in 3:
					if absf(p[ax]) > h[ax] * 0.999:
						ext += 1
				edge_w.append(1.0 if ext >= 2 else 0.0)
				pts.append(p - p.normalized() * amp * FormStyle.h01(roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0)))
		var out_n := Vector3.ZERO
		out_n[a] = sg
		out_n = rot * out_n
		for j in nv - 1:
			for i in nu - 1:
				var k00 := j * nu + i
				for tri in [[k00, k00 + nu, k00 + 1], [k00 + 1, k00 + nu, k00 + nu + 1]]:
					var t0: Vector3 = c + rot * pts[tri[0]]
					var t1: Vector3 = c + rot * pts[tri[1]]
					var t2: Vector3 = c + rot * pts[tri[2]]
					var order := [0, 1, 2]
					if FormStyle.face_normal(t0, t1, t2).dot(out_n) < 0.0:   # Wicklung: von aussen im Uhrzeigersinn
						var tmp := t1
						t1 = t2
						t2 = tmp
						order = [0, 2, 1]
					var fn := FormStyle.face_normal(t0, t1, t2)
					if fn == Vector3.ZERO:
						continue
					var shade := lerpf(0.87, 1.0, fn.y) if fn.y >= 0.0 else lerpf(0.87, 0.6, -fn.y)
					shade *= 1.0 - JITTER * (FormStyle.jitter_amp / FormStyle.JITTER) * FormStyle.h01(roundi((t0.x + t1.x + t2.x) * 333.0), roundi((t0.y + t1.y + t2.y) * 333.0), roundi((t0.z + t1.z + t2.z) * 333.0))
					var base := verts.size()
					var tv := [t0, t1, t2]
					for q in 3:
						verts.append(tv[q])
						norms.append(fn)
						cols.append(Color(col.r * shade * GAIN, col.g * shade * GAIN, col.b * shade * GAIN, edge_w[tri[order[q]]]))   # Alpha = Randgewicht (Shader: Dunkelrand)
					idx.append_array([base, base + 1, base + 2])

## Unterteilung je Achse: Rumpf (laengste Kante >= 0,45 m) 3, Kopf (0,2 .. 0,45 m) 2, Beine (lang und duenn) nur laengs 3, sonst 1; Kanten < 0,1 m bleiben ungeteilt.
static func grid_of(s: Vector3) -> Array[int]:
	var mx := maxf(s.x, maxf(s.y, s.z))
	var out: Array[int] = [1, 1, 1]
	var thin := 0
	for k in 3:
		if s[k] < 0.2:
			thin += 1
	for k in 3:
		if s[k] < 0.1:
			continue
		if thin == 2 and mx >= 0.25:
			out[k] = 3 if s[k] == mx else 1   # Bein, Ohr, Schweifteil
		elif mx >= 0.45:
			out[k] = 3
		elif mx >= 0.2:
			out[k] = 2
	return out

## Kasten fuer Kreaturen: Raster in Stufe 1, sonst wie bisher (gerundet bzw. eckig).
static func part(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color, rot: Basis = Basis.IDENTITY) -> void:
	if active():
		grid_box(verts, norms, cols, idx, c, s, col, rot)
	else:
		Ruins._add_rbox(verts, norms, cols, idx, c, s, col, rot)
