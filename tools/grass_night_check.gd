extends SceneTree

## T251: Gras im Gegenlicht der Nacht. Seed 1337 (Standardwelt), dichteste flache Wiese, Hochsommer (Jahrestag 4,5: laengster Tag, der Mond steht
## um 22 Uhr am tiefsten), Kamera auf Augenhoehe 6 m vor der Wiese mit Blick in die Mondrichtung (Gegenlicht), leicht nach unten. Wind steht (time_override 0).
## Halmmaske: derselbe Grasshader, nur das Fragment unbeleuchtet magenta (gleiche Geometrie, gleicher Wind); nur Halme in <= 25 m zaehlen (die fernen
## Halme am Ufer sind 1 px breit und mischen sich mit der Brandung). Untergrund = dasselbe Bild mit ausgeblendetem Gras.
## 20 Messpunkte: Fenster 24 x 24 px mit 25..75 % Halmanteil, deren vier Ecken per Strahl auf Gelaende in <= 45 m treffen (kein Wasser, kein Himmel).
## Helligkeit = Rec. 709 aus den sRGB-Werten des Bildes (0..1).
## T398: Das Verhaeltnis Halm/Untergrund braucht GLEICHES LICHT und echten Boden dahinter. Mit Baeumen und Mondschatten verglich die Zeile
## ein beschienenes Bueschel mit dem verschatteten Boden weiter hinten (5,95) oder mit einem Baumstamm (1,75-2,11). Dafuer eigene Aufnahme ohne
## Baeume/Buesche/Felsen und ohne Mondschatten, mit eigenen 20 Punkten; ausserdem ohne Mondlicht (Mondphasen gibt es im Spiel nicht).
## Die Helligkeitszeilen darunter messen weiter die echte Szene.
## Abnahme: 22 Uhr hellster Halmwert <= 0,40, 0 Halmpixel > 0,55, Halm/Untergrund <= 1,18 an allen 20 Punkten; 12 Uhr je Punkt <= 3 Stufen gegen die
## T348-Referenz und Gras im Schatten >= 8 % anders als mit dem alten Shader (Stand 2921, hier eingebettet); Daemmerung (15-min-Raster abends 17:30-22:00, morgens 02:00-06:30): kein Sprung > 0,10, jeder Wert
## <= Tageswert + 0,02, Zusatzsprung der Daempfung <= 0,10; Winter mit snow_cover = 1: hellster Halmwert >= 0,70 (12 Uhr) und nachts p99 >= 90 % des
## alten Shaders (Schnee nicht gedaempft; nachts erreicht auch der alte Shader nur ~0,53).
## Grenzfall (nicht aus der Formel): die Szene muss den Fehler zeigen koennen - der alte Shader in derselben Szene liegt nachts ueber 0,40.
## Render: renders/t251_nacht.png, t251_nacht_alt.png, t251_mittag.png, t251_winter_nacht.png.
var fails := 0
var w: Node
var p: PlayerController
var mat: ShaderMaterial
var new_code: String

const OLD_SHADER := """shader_type spatial;
render_mode cull_back;
uniform float wind_strength = 0.22;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 1.6;
uniform float blade_height = 0.95;
uniform float time_override = -1.0;
uniform vec3 season_tint = vec3(1.0);
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
varying float v_h;
void vertex() {
	v_h = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	float t = time_override >= 0.0 ? time_override : TIME;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float w = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	w *= w;
	vec2 d = normalize(wind_dir);
	float phase = dot(origin.xz, d) * 0.12;
	float gust = 0.6 + 0.4 * sin(t * 0.37 + origin.x * 0.013 + origin.z * 0.009);
	float sway = 0.5 + 0.6 * sin(t * wind_speed + phase) + 0.25 * sin(t * wind_speed * 2.3 + phase * 1.9 + origin.x * 0.7);
	vec2 off = d * sway * gust * wind_strength * w;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(off.x, 0.0, off.y);
}
void fragment() {
	vec3 col = COLOR.rgb * season_tint;
	if (snow_cover > 0.001) {
		float frost = clamp(snow_cover * mix(0.55, 1.05, v_h), 0.0, 1.0);
		col = mix(col, vec3(0.84, 0.89, 0.96), frost * 0.9);
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
}
"""
## T348-Referenz: Stand von shaders/grass.gdshader nach T348 (ohne Kommentare). Wer das Tagbild absichtlich aendert, zieht sie nach.
const T348_SHADER := """shader_type spatial;
render_mode cull_back;
uniform float wind_strength = 0.22;
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 1.6;
uniform float blade_height = 0.95;
uniform float time_override = -1.0;
uniform vec3 season_tint = vec3(1.0);
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;
uniform float day_light : hint_range(0.0, 1.0) = 1.0;
const float NIGHT_ALBEDO = 0.22;
const float NIGHT_SPECULAR = 0.1;
uniform float blade_scatter : hint_range(0.0, 0.3) = 0.10;
uniform float sun_shadow_opacity : hint_range(0.01, 1.0) = 0.82;
varying float v_h;
varying flat float v_blade;
varying float v_spec;
void vertex() {
	v_h = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	float t = time_override >= 0.0 ? time_override : TIME;
	vec3 origin = MODEL_MATRIX[3].xyz;
	v_blade = step(0.5, fract(sin(dot(origin.xz, vec2(12.9898, 78.233)) + float(VERTEX_ID / 6) * 37.719) * 43758.5453)) * 2.0 - 1.0;
	float w = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	w *= w;
	vec2 d = normalize(wind_dir);
	float phase = dot(origin.xz, d) * 0.12;
	float gust = 0.6 + 0.4 * sin(t * 0.37 + origin.x * 0.013 + origin.z * 0.009);
	float sway = 0.5 + 0.6 * sin(t * wind_speed + phase) + 0.25 * sin(t * wind_speed * 2.3 + phase * 1.9 + origin.x * 0.7);
	vec2 off = d * sway * gust * wind_strength * w;
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(off.x, 0.0, off.y);
}
float schlick5(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}
void light() {
	float att = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		float full = clamp((ATTENUATION - (1.0 - sun_shadow_opacity)) / sun_shadow_opacity, 0.0, 1.0);
		att = mix(ATTENUATION, full, day_light);
	}
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float ndv = max(dot(NORMAL, VIEW), 1e-4);
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float ldh = clamp(dot(LIGHT, h), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ndl / PI) * att;
	float a = ROUGHNESS * ROUGHNESS;
	float k = a / (1.0 - ndh * ndh + ndh * ndh * a * a);
	float d = k * k / PI;
	float g = 0.5 / max(mix(2.0 * ndl * ndv, ndl + ndv, a), 1e-5);
	float f0 = 0.16 * v_spec * v_spec;
	float f90 = clamp(f0 * 16.5, 0.0, 1.0);
	float f = f0 + (f90 - f0) * schlick5(ldh);
	SPECULAR_LIGHT += LIGHT_COLOR * (ndl * d * f * g) * SPECULAR_AMOUNT * att;
}
void fragment() {
	vec3 col = COLOR.rgb * season_tint * mix(NIGHT_ALBEDO, 1.0, day_light) * (1.0 + v_blade * blade_scatter * day_light);
	float spec = 0.5 * mix(NIGHT_SPECULAR, 1.0, day_light);
	if (snow_cover > 0.001) {
		float frost = clamp(snow_cover * mix(0.55, 1.05, v_h), 0.0, 1.0);
		col = mix(col, vec3(0.84, 0.89, 0.96), frost * 0.9);
		spec = mix(spec, 0.5, frost * 0.9);
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
	SPECULAR = spec;
	v_spec = spec;
}
"""
const SUMMER := 4.5
const WINTER := 0.0
const NEAR_M := 25.0
const WIN := 24

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

static func lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func grass_nodes() -> Array:
	return w.vegetation.find_children("Grass*", "MultiMeshInstance3D", true, false)

## Vergleichsshader als eigenes Material (material_override auf allen Grasknoten), je Text einmal angelegt; alle Uniforms des Spielmaterials
## werden vor jedem Bild uebernommen (Wind steht, Jahreszeit, Schnee). new_code = das Spielmaterial selbst (kein Override).
## Gemessen: ein Shadertausch am Spielmaterial (mat.shader = ...) wirkte erst Bilder spaeter, die Mittagsabweichung kam dann als 0,00 heraus.
var _mats := {}
func use_code(code: String) -> void:
	var m: ShaderMaterial = null
	if code != new_code:
		if not _mats.has(code):
			var sh := Shader.new()
			sh.code = code
			var nm := ShaderMaterial.new()
			nm.shader = sh
			_mats[code] = nm
		m = _mats[code]
		for u in mat.shader.get_shader_uniform_list():
			m.set_shader_parameter(u["name"], mat.get_shader_parameter(u["name"]))
	for n in grass_nodes():
		n.material_override = m
	await settle()

## Nach einem Material- oder Zeitwechsel Bilder holen, bis zwei aufeinanderfolgende gleich sind (Godot uebersetzt Pipelines im Hintergrund und
## zeichnet bis dahin mit Ersatz; gemessen: erstes Bild nach dem Wechsel p99 0,684 bzw. 0,325, danach 0,723 = alter Shader). Hoechstens 40 Versuche.
var settle_max := 0
func settle() -> void:
	# Vergleich nur im unteren Bildstreifen (Wiese): Wasser und Wolken bewegen sich immer
	var prev := (await shot()).get_region(Rect2i(0, 520, 1280, 200)).get_data()
	for k in 40:
		var cur := (await shot()).get_region(Rect2i(0, 520, 1280, 200)).get_data()
		if cur == prev:
			settle_max = maxi(settle_max, k + 1)
			return
		prev = cur
	print("INFO Bild nach 40 Versuchen nicht ruhig")

## Zeit setzen und die Welt einen Schritt rechnen lassen (Weather._apply setzt Licht und Shader-Uniforms wie im Spiel).
func at_time(h: float) -> void:
	w.time_of_day.hour = h
	await frames(3)
	await settle()

## Halmmaske (1 = Halm in <= NEAR_M) aus dem aktuellen Shader: Fragment unbeleuchtet magenta, ferne Halme gruen.
func grass_mask(code: String) -> PackedByteArray:
	var mc := code.replace("render_mode cull_back;", "render_mode cull_back, unshaded, fog_disabled;")
	var cut := mc.rfind("}")
	await use_code(mc.substr(0, cut) + "\tALBEDO = length(VERTEX) <= %.1f ? vec3(1.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);\n}\n" % NEAR_M)
	var img := await shot()
	await use_code(code)
	var m := PackedByteArray()
	m.resize(img.get_width() * img.get_height())
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			m[y * img.get_width() + x] = 1 if (c.r > 0.8 and c.b > 0.8 and c.g < 0.25) else 0
	return m

## Halminneres: Halmpixel, deren Nachbarn 2 px links/rechts/oben/unten auch Halm sind. Am Halmrand vor dem Meer zeichnet der Wasser-Shader einen
## hellen Schaumsaum (Tiefe aus dem MSAA-Tiefenpuffer = Halm ueber dem Wasser -> Schaumtiefe 0); das ist kein Halmlicht und bleibt fuer "hellster Halm" aussen vor.
static func inner(m: PackedByteArray, W: int, H: int) -> PackedByteArray:
	var o := PackedByteArray()
	o.resize(m.size())
	for y in range(2, H - 2):
		for x in range(2, W - 2):
			var i := y * W + x
			if m[i] == 1 and m[i - 2] == 1 and m[i + 2] == 1 and m[i - 2 * W] == 1 and m[i + 2 * W] == 1:
				o[i] = 1
	return o

func ground_shot() -> Image:
	for n in grass_nodes():
		n.visible = false
	var img := await shot()
	for n in grass_nodes():
		n.visible = true
	await settle()   # gemessen: das erste Bild nach dem Wiedereinblenden war noch unfertig (Mittag -9,8 Stufen gegen alt, gleiche Szene sonst 0,00)
	return img

## Strahl durch Bildpunkt: trifft er Gelaende (ueber dem Wasser) innerhalb `maxd` Meter?
func ray_ground(px: Vector2, maxd: float) -> bool:
	var cam: Camera3D = root.get_viewport().get_camera_3d()
	var o := cam.project_ray_origin(px)
	var d := cam.project_ray_normal(px)
	var t := 0.5
	while t < maxd:
		var q := o + d * t
		var hh: float = w.terrain.height_at(q.x, q.z)
		if q.y <= hh:
			return hh > w.terrain.water_level + 0.3
		t += 0.25
	return false

## Halmwerte im Halminneren: max = 99,9-%-Quantil ("hellster Halmwert"; das absolute Maximum `top` haengt an Einzelpixeln, deren Farbe das Wasser
## dahinter ist - Brandung und Schaumsaum bewegen sich, gemessen schwankte es bei gleicher Szene 0,28..0,36), p99, n55 = Pixel ueber 0,55.
## n55_rand = Pixel ueber 0,55 am Halmrand (nur Auskunft, dort mischt sich der Schaumsaum des Wassers ein).
var m_in: PackedByteArray
func stats(img: Image, m: PackedByteArray) -> Dictionary:
	var W := img.get_width()
	var n55 := 0
	var n55r := 0
	var na := 0
	var vals := PackedFloat32Array()
	for i in m.size():
		if m[i] == 1:
			var l := lum(img.get_pixel(i % W, i / W))
			na += 1
			if m_in[i] == 1:
				vals.append(l)
				if l > 0.55:
					n55 += 1
			elif l > 0.55:
				n55r += 1
	vals.sort()
	if vals.is_empty():
		return {"max": 0.0, "top": 0.0, "p99": 0.0, "n55": 0, "n55_rand": n55r, "n": 0, "n_all": na}
	return {"max": vals[int(vals.size() * 0.999)], "top": vals[-1], "p99": vals[int(vals.size() * 0.99)], "n55": n55, "n55_rand": n55r, "n": vals.size(), "n_all": na}

func pick_points(m: PackedByteArray, W: int, H: int) -> Array:
	var cand := []
	for y0 in range(H / 2, H - WIN, WIN / 2):
		for x0 in range(0, W - WIN, WIN / 2):
			var g := 0
			for y in range(y0, y0 + WIN):
				for x in range(x0, x0 + WIN):
					g += m[y * W + x]
			var f := float(g) / float(WIN * WIN)
			if f < 0.25 or f > 0.75:
				continue
			var ok := true
			for c in [Vector2(x0, y0), Vector2(x0 + WIN - 1, y0), Vector2(x0, y0 + WIN - 1), Vector2(x0 + WIN - 1, y0 + WIN - 1)]:
				if not ray_ground(c, 45.0):
					ok = false
					break
			if ok:
				cand.append(Vector2i(x0, y0))
	var out := []
	if cand.size() < 20:
		return cand
	for k in 20:
		out.append(cand[int(float(k) * cand.size() / 20.0)])
	return out

## Mittel der Halmpixel im Fenster (Bild `img`) und Mittel des Fensters im Bild ohne Gras.
func window(img: Image, ground: Image, m: PackedByteArray, pt: Vector2i) -> Dictionary:
	var W := img.get_width()
	var gs := 0.0
	var gn := 0
	var us := 0.0
	for y in range(pt.y, pt.y + WIN):
		for x in range(pt.x, pt.x + WIN):
			us += lum(ground.get_pixel(x, y))
			if m[y * W + x] == 1:
				gs += lum(img.get_pixel(x, y))
				gn += 1
	return {"grass": gs / maxf(gn, 1), "ground": us / float(WIN * WIN)}

## Kamera 6 m vor der Wiese, Blick in die Mondrichtung zur Stunde h (Gegenlicht). Misst neuen und alten Shader.
func look_at_moon(h: float, best: Vector3) -> Vector3:
	await at_time(h)
	var md: Vector3 = w.time_of_day.moon_direction()
	var yaw := atan2(-md.x, -md.z)
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var cp := best - fwd * 6.0
	p.position = Vector3(cp.x, w.terrain.height_at(cp.x, cp.z) + 0.2, cp.z)
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.rotation.y = yaw
	p.pitch = -0.15
	p.camera.rotation.x = -0.15
	await frames(20)
	return md

func night_scene(h: float, best: Vector3, bn: int, png: String) -> Dictionary:
	var md: Vector3 = await look_at_moon(h, best)
	var tag := "Nacht %02d:%02d" % [int(h), int(round(fmod(h, 1.0) * 60.0))]
	print("INFO %s: Wiese %s (%d Halmbueschel in 6 m), Jahrestag %.1f, Mond Hoehe %.1f Grad, Mondenergie %.3f, Tageslicht %.3f, Grasuniform day_light %s" % [tag, best, bn, SUMMER, rad_to_deg(asin(md.y)), w.time_of_day.moon_energy(), w.time_of_day.daylight(), str(mat.get_shader_parameter("day_light"))])
	var m := await grass_mask(new_code)
	var W := root.get_viewport().get_texture().get_width()
	var H := root.get_viewport().get_texture().get_height()
	m_in = inner(m, W, H)
	var pts := pick_points(m, W, H)
	var mcount := 0
	for v in m:
		mcount += v
	var icount := 0
	for v in m_in:
		icount += v
	print("INFO %s: Halmmaske %d px (<= %.0f m), davon Halminneres %d px, Messpunkte %d: %s" % [tag, mcount, NEAR_M, icount, pts.size(), str(pts)])
	var ground := await ground_shot()
	var img := await shot()
	var sn := stats(img, m)
	await use_code(OLD_SHADER)
	var img_old := await shot()
	var so := stats(img_old, m)
	await use_code(new_code)
	img.save_png(ProjectSettings.globalize_path("res://renders/%s.png" % png))
	img_old.save_png(ProjectSettings.globalize_path("res://renders/%s_alt.png" % png))
	if OS.get_environment("T251_DEBUG") != "":
		ground.save_png(ProjectSettings.globalize_path("res://renders/%s_boden.png" % png))
		var mi := Image.create(W, H, false, Image.FORMAT_L8)
		for i in m.size():
			mi.set_pixel(i % W, i / W, Color(m[i], m[i], m[i]))
		mi.save_png(ProjectSettings.globalize_path("res://renders/%s_maske.png" % png))
	print("METRIC %s: hellster Halm (99,9 %%) %.3f, p99 %.3f, Einzelmaximum %.3f, > 0,55: %d von %d (Rand %d); alter Shader hellster %.3f, p99 %.3f, Einzelmaximum %.3f, > 0,55: %d (Rand %d)" % [tag, sn["max"], sn["p99"], sn["top"], sn["n55"], sn["n"], sn["n55_rand"], so["max"], so["p99"], so["top"], so["n55"], so["n55_rand"]])
	var even := await even_light_ratio(tag, true)
	return {"tag": tag, "m": m, "m_in": m_in.duplicate(), "pts": pts, "new": sn, "old": so, "rmax": even["rmax"], "rmax_old": even["rmax_old"], "n_even": even["n"]}

## T398: Halm/Untergrund bei gleichem Licht (siehe oben). `moon_on` false = nur Umgebungslicht. Stellt danach alles wieder her.
func even_light_ratio(tag: String, moon_on: bool) -> Dictionary:
	var grass := grass_nodes()
	var hidden: Array = []
	for n in w.vegetation.find_children("*", "GeometryInstance3D", true, false):
		if not grass.has(n) and (n as Node3D).visible:
			(n as Node3D).visible = false
			hidden.append(n)
	var opacity: float = w.moon.shadow_opacity
	w.moon.shadow_opacity = 0.0
	w.moon.visible = moon_on
	await frames(4)
	await settle()
	var m := await grass_mask(new_code)
	var W := root.get_viewport().get_texture().get_width()
	var H := root.get_viewport().get_texture().get_height()
	var pts := pick_points(m, W, H)
	var ground := await ground_shot()
	var img := await shot()
	await use_code(OLD_SHADER)
	var img_old := await shot()
	await use_code(new_code)
	img.save_png(ProjectSettings.globalize_path("res://renders/t398_%s.png" % tag.validate_filename().replace(" ", "_")))
	var ratios := []
	var rmax := 0.0
	var rmax_old := 0.0
	for pt in pts:
		var a := window(img, ground, m, pt)
		var r: float = a["grass"] / maxf(a["ground"], 1e-4)
		ratios.append(snappedf(r, 0.001))
		rmax = maxf(rmax, r)
		rmax_old = maxf(rmax_old, window(img_old, ground, m, pt)["grass"] / maxf(a["ground"], 1e-4))
	for n in hidden:
		(n as Node3D).visible = true
	w.moon.shadow_opacity = opacity
	w.moon.visible = true
	await frames(4)
	await settle()
	print("METRIC %s Halm/Untergrund bei gleichem Licht: max %.3f %s; alter Shader max %.3f" % [tag, rmax, str(ratios), rmax_old])
	return {"n": pts.size(), "rmax": rmax, "rmax_old": rmax_old}

## Dach nur fuer den Schattenwurf (80 x 80 m, in Sonnenrichtung ueber der Wiese), wie in grass_day_check.
func make_roof(center: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	w.add_child(mi)
	var sd: Vector3 = w.time_of_day.sun_direction()
	mi.global_position = center + sd * (20.0 / sd.y)
	return mi

## Mittel |a - b| je Halmpixel / mittlere Helligkeit von b.
func area_diff(a: Image, b: Image, m: PackedByteArray) -> float:
	var W := a.get_width()
	var sum := 0.0
	var sb := 0.0
	for i in m.size():
		if m[i] == 1:
			var lb := lum(b.get_pixel(i % W, i / W))
			sum += absf(lum(a.get_pixel(i % W, i / W)) - lb)
			sb += lb
	return sum / maxf(sb, 1e-6)

func _initialize() -> void:
	ToolGuard.watch(self, 2700.0)   # T398: die Aufnahmen bei gleichem Licht kosten zusaetzlich; unter llvmpipe rund 30 min
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.weather.force_season(SUMMER)
	w.weather.set_cover(0.0)
	w.hand.visible = false
	w._hud_layer.visible = false
	w.finds.visible = false
	mat = w.vegetation.grass_material
	new_code = mat.shader.code
	mat.set_shader_parameter("time_override", 0.0)
	# ---------------- Wiese suchen (dichteste flache Grasstelle, ueber dem Wasser)
	var xs: Array = w.vegetation.grass_xf
	var best := Vector3.ZERO
	var bn := -1
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 300:
		var o: Vector3 = xs[rng.randi_range(0, xs.size() - 1)].origin
		var hx: float = w.terrain.height_at(o.x + 3.0, o.z) - w.terrain.height_at(o.x - 3.0, o.z)
		var hz: float = w.terrain.height_at(o.x, o.z + 3.0) - w.terrain.height_at(o.x, o.z - 3.0)
		if absf(hx) > 0.6 or absf(hz) > 0.6 or o.y < w.terrain.water_level + 2.0:
			continue
		var n := 0
		for t in xs:
			if (t.origin as Vector3).distance_squared_to(o) < 36.0:
				n += 1
		if n > bn:
			bn = n
			best = o
	# Grenzfall zuerst: 20:15 Uhr steht der Mond im Hochsommer ganz tief (Tageslicht schon 0) - das Gegenlicht aus dem Ticketbild.
	# Danach 22 Uhr (Ticketzeit); dessen Kamera, Maske und Messpunkte gelten fuer Mittag und Daemmerung.
	var low := await night_scene(20.25, best, bn, "t251_nacht_mond_tief")
	var night := await night_scene(22.0, best, bn, "t251_nacht")
	if OS.get_environment("T251_DEBUG") != "":
		quit(0)
		return
	for sc in [night, low]:
		var tag: String = sc["tag"]
		check("%s: 20 Messpunkte gefunden" % tag, sc["pts"].size() == 20, str(sc["pts"].size()))
		check("%s: hellster Halmwert <= 0,40" % tag, sc["new"]["max"] <= 0.40, "%.3f" % sc["new"]["max"])
		check("%s: 0 Halmpixel ueber 0,55" % tag, sc["new"]["n55"] == 0, str(sc["new"]["n55"]))
		check("%s: Halm/Untergrund <= 1,18 an allen 20 Punkten (gleiches Licht)" % tag, sc["n_even"] == 20 and sc["rmax"] <= 1.18, "%.3f an %d Punkten" % [sc["rmax"], sc["n_even"]])
	check("Grenzfall: die Szenen zeigen den Fehler - alter Shader Halm/Untergrund > 1,18 um 22 Uhr und bei tiefem Mond", night["rmax_old"] > 1.18 and low["rmax_old"] > 1.18, "%.3f / %.3f" % [night["rmax_old"], low["rmax_old"]])
	await look_at_moon(22.0, best)
	var dark := await even_light_ratio("Nacht 22:00 ohne Mondlicht", false)
	check("Nacht 22:00 ohne Mondlicht: Halm/Untergrund <= 1,18 an allen 20 Punkten", dark["n"] == 20 and dark["rmax"] <= 1.18, "%.3f an %d Punkten" % [dark["rmax"], dark["n"]])
	var m: PackedByteArray = night["m"]
	m_in = night["m_in"]
	var pts: Array = night["pts"]
	# ---------------- Mittag 12 Uhr: Tag zeigt das Bild von T348 (Referenz), und das ist deutlich anders als vor T348
	await at_time(12.0)
	var noon_ground := await ground_shot()
	var noon := await shot()
	var noon_st := stats(noon, m)
	await use_code(T348_SHADER)
	var noon_ref := await shot()
	await use_code(new_code)
	noon.save_png(ProjectSettings.globalize_path("res://renders/t251_mittag.png"))
	var dmax := 0.0
	var diffs := []
	for pt in pts:
		var a := window(noon, noon_ground, m, pt)
		var b := window(noon_ref, noon_ground, m, pt)
		var d: float = (a["grass"] - b["grass"]) * 255.0
		diffs.append(snappedf(d, 0.01))
		dmax = maxf(dmax, absf(d))
	print("METRIC Mittag 12 Uhr: hellster Halm %.3f, Abweichung zur T348-Referenz je Punkt (Stufen) %s, max %.2f" % [noon_st["max"], str(diffs), dmax])
	check("Mittag 12 Uhr: <= 3 Stufen Abweichung gegen T348-Referenz an allen 20 Punkten", pts.size() == 20 and dmax <= 3.0, "%.2f" % dmax)
	# Gegenprobe wie in grass_day_check: Halme im Schatten (Dach nur fuer den Schattenwurf) neu gegen den alten Shader.
	await use_code(OLD_SHADER)
	var sun_old := await shot()
	var roof := make_roof(best)
	await frames(3)
	await settle()
	var sh_old := await shot()
	await use_code(new_code)
	var sh_new := await shot()
	roof.queue_free()
	await frames(3)
	await settle()
	var d_sh := area_diff(sh_new, sh_old, m)
	print("METRIC Mittag 12 Uhr gegen den alten Stand: Grasflaeche im Schatten %.1f %% anders, besonnt %.1f %%" % [d_sh * 100.0, area_diff(noon, sun_old, m) * 100.0])
	check("Mittag 12 Uhr: deutlich anders als der alte Stand (Grasflaeche im Schatten >= 8 %)", d_sh >= 0.08, "%.1f %%" % (d_sh * 100.0))
	# ---------------- Daemmerung: 15-Minuten-Raster
	var day_max: float = noon_st["max"]
	for leg in [[17.5, 22.0], [2.0, 6.5]]:
		var rows := []
		var h: float = leg[0]
		while h <= leg[1] + 0.001:
			await at_time(h)
			var st := stats(await shot(), m)
			await use_code(OLD_SHADER)
			var sto := stats(await shot(), m)
			await use_code(new_code)
			rows.append([h, st["max"], w.time_of_day.daylight(), sto["max"]])
			h += 0.25
		var jump := 0.0
		var jump_old := 0.0
		var jump_add := 0.0
		var over := 0.0
		var night_bad := 0.0
		for k in rows.size():
			if k > 0:
				jump = maxf(jump, absf(rows[k][1] - rows[k - 1][1]))
				jump_old = maxf(jump_old, absf(rows[k][3] - rows[k - 1][3]))
				jump_add = maxf(jump_add, absf(rows[k][1] - rows[k - 1][1]) - absf(rows[k][3] - rows[k - 1][3]))
			over = maxf(over, rows[k][1] - day_max)
			if rows[k][2] <= 0.0:
				night_bad = maxf(night_bad, rows[k][1])
		var txt := ", ".join(rows.map(func(r): return "%02d:%02d %.3f/alt %.3f (Licht %.2f)" % [int(r[0]), int(round(fmod(r[0], 1.0) * 60.0)), r[1], r[3], r[2]]))
		print("METRIC Daemmerung %s: %s" % ["abends" if leg[0] > 12.0 else "morgens", txt])
		# Der Sonnenaufgang selbst springt in dieser Blickrichtung schon mit dem alten Shader um bis zu 0,19 (gemessen); die Forderung "kein Sprung" gilt
		# deshalb fuer das, was die Daempfung hinzufuegt: je Schritt |Schritt neu| - |Schritt alt| <= 0,10 (ein Sprung, den die Daempfung kleiner macht,
		# zaehlt nicht dagegen). Den rohen Sprung nennt die Zeile mit.
		check("Daemmerung %s stetig: die Daempfung fuegt keinen Sprung > 0,10 hinzu (15-Minuten-Raster)" % ("abends" if leg[0] > 12.0 else "morgens"), jump_add <= 0.10, "Zusatzsprung %.3f; roh neu %.3f, alt %.3f" % [jump_add, jump, jump_old])
		check("Daemmerung %s: hoechstens Tageswert + 0,02, volle Nacht <= 0,40" % ("abends" if leg[0] > 12.0 else "morgens"), over <= 0.02 and night_bad <= 0.40, "ueber Tag %+.3f, Nacht max %.3f" % [over, night_bad])
	# ---------------- Winter mit Schnee
	w.weather.force_season(WINTER)
	w.weather.set_cover(1.0)
	await at_time(12.0)
	var wn := stats(await shot(), m)
	await at_time(22.0)
	var wnight := await shot()
	var wn_n := stats(wnight, m)
	await use_code(OLD_SHADER)
	var wn_old := stats(await shot(), m)
	await use_code(new_code)
	wnight.save_png(ProjectSettings.globalize_path("res://renders/t251_winter_nacht.png"))
	print("METRIC Winter, snow_cover 1: 12 Uhr hellster Halm %.3f (p99 %.3f); 22 Uhr hellster %.3f (p99 %.3f), alter Shader %.3f (p99 %.3f), Licht %.3f" % [wn["max"], wn["p99"], wn_n["max"], wn_n["p99"], wn_old["max"], wn_old["p99"], w.time_of_day.daylight()])
	check("Winter mit Schnee: Halme >= 0,70 hell (12 Uhr)", wn["max"] >= 0.70, "%.3f" % wn["max"])
	check("Winter mit Schnee nachts nicht mitgedaempft (p99 >= 90 % des alten Shaders)", wn_n["p99"] >= 0.9 * wn_old["p99"], "%.3f / %.3f" % [wn_n["p99"], wn_old["p99"]])
	print("INFO Bild ruhig nach hoechstens %d Versuchen" % settle_max)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
