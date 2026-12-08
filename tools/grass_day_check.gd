extends SceneTree

## T348: Gras bei Tag. Seed 1337, dichteste flache Wiese, Hochsommer (Jahrestag 4,5), 12 Uhr klar, Wind steht (time_override 0).
## Kamera auf Augenhoehe 4 m vor der Wiese, Blick quer zur Sonne, leicht nach unten. Halme zaehlen bis 25 m.
## Drei Staende in EINEM Lauf: "neu" = Spielmaterial; "2924" = Grasshader vor T348 (hier eingebettet), heutiges Licht;
## "b2922" = derselbe alte Shader mit dem Licht vor T256 (Graphics.harden).
## Schattenkontrast (Definition wie T256: Helligkeit Sonne / Schatten, Rec. 709 aus den sRGB-Werten): dieselben Halmpixel einmal besonnt,
## einmal unter einem nur Schatten werfenden Dach (80 x 80 m, 20 m hoch, selbst unsichtbar).
## Halm-Streuung: je sichtbarem Halm (zusammenhaengende Pixel eines Halms, 40..80 % der Halmhoehe, >= 20 px) die mittlere LINEARE
## Helligkeit; Streuung = Standardabweichung / Mittel, Spreizung = (p90 - p10) / Median. Faktor je Halm = neu / alt an denselben Pixeln.
## Grasflaeche anders = Mittel |a - b| je Halmpixel / mittlere Helligkeit von b.
## Aufruf: tools/grass_day_check.sh [tag|rest]  (ohne Angabe beide nacheinander;T348_BILDER=Ordner fuer die drei Renderbilder, sonst renders/)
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
uniform float day_light : hint_range(0.0, 1.0) = 1.0;
const float NIGHT_ALBEDO = 0.22;
const float NIGHT_SPECULAR = 0.1;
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
	vec3 col = COLOR.rgb * season_tint * mix(NIGHT_ALBEDO, 1.0, day_light);
	float spec = 0.5 * mix(NIGHT_SPECULAR, 1.0, day_light);
	if (snow_cover > 0.001) {
		float frost = clamp(snow_cover * mix(0.55, 1.05, v_h), 0.0, 1.0);
		col = mix(col, vec3(0.84, 0.89, 0.96), frost * 0.9);
		spec = mix(spec, 0.5, frost * 0.9);
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
	SPECULAR = spec;
}
"""
const SUMMER := 4.5
const WINTER := 0.0
const NEAR_M := 25.0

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

## Bild ruhig = hoechstens 0,2 % der Bytes im unteren Streifen anders (ein einzelnes Tier oder ein Funkeln haelt sonst alles auf).
func settle() -> void:
	var prev := (await shot()).get_region(Rect2i(0, 520, 1280, 200)).get_data()
	var changed := 0
	for k in 15:
		var cur := (await shot()).get_region(Rect2i(0, 520, 1280, 200)).get_data()
		changed = 0
		for i in range(0, cur.size(), 7):
			if absi(cur[i] - prev[i]) > 2:
				changed += 1
		if changed <= cur.size() / 7 / 500:
			return
		prev = cur
	print("INFO Bild nicht ruhig: %.2f %% anders (t = %d s)" % [changed * 700.0 / prev.size(), Time.get_ticks_msec() / 1000])

func at_time(h: float) -> void:
	w.time_of_day.hour = h
	await frames(25)   # das Himmelslicht blendet nach einem Zeitsprung langsam nach (20:15 direkt nach 12:00: 0,106 statt 0,003)
	await settle()

## Licht: heute (T256) oder wie vor T256.
func light_state(soft: bool) -> void:
	if soft:
		Graphics.soft_light = true
		Graphics.soften_env(w.env)
		Graphics.soften_sun(w.sun)
	else:
		Graphics.harden(w.env, w.sun)
	await frames(3)
	await settle()

## Halmmaske: alter Shader (gleiche Geometrie), unbeleuchtet magenta; nur nahe Halme; Rand (2 px) fliegt raus.
func grass_mask() -> PackedByteArray:
	var mc := OLD_SHADER.replace("render_mode cull_back;", "render_mode cull_back, unshaded, fog_disabled;")
	var cut := mc.rfind("}")
	await use_code(mc.substr(0, cut) + "\tALBEDO = length(VERTEX) <= %.1f ? vec3(1.0, 0.0, 1.0) : vec3(0.0, 1.0, 0.0);\n}\n" % NEAR_M)
	var img := await shot()
	var W := img.get_width()
	var H := img.get_height()
	var m := PackedByteArray()
	m.resize(W * H)
	for y in H:
		for x in W:
			var c := img.get_pixel(x, y)
			m[y * W + x] = 1 if (c.r > 0.8 and c.b > 0.8 and c.g < 0.25) else 0
	var o := PackedByteArray()
	o.resize(m.size())
	for y in range(2, H - 2):
		for x in range(2, W - 2):
			var i := y * W + x
			if m[i] == 1 and m[i - 2] == 1 and m[i + 2] == 1 and m[i - 2 * W] == 1 and m[i + 2 * W] == 1:
				o[i] = 1
	return o

## Halme einzeln: Kennfarbe je Bueschel und Halm (6 Eckpunkte je Halm), nur 40..80 % der Halmhoehe; Rueckgabe: Pixellisten je Halm.
func blades(m: PackedByteArray) -> Array:
	var mc := OLD_SHADER.replace("render_mode cull_back;", "render_mode cull_back, unshaded, fog_disabled;")
	mc = mc.replace("void vertex() {", "varying flat vec3 v_id;\nvoid vertex() {\n\tfloat hv = fract(sin(dot(MODEL_MATRIX[3].xz, vec2(12.9898, 78.233))) * 43758.5453);\n\tint blade = VERTEX_ID / 6;\n\tv_id = vec3(0.2 + 0.16 * floor(hv * 6.0), 0.12 * float(blade), 0.2 + 0.16 * floor(fract(hv * 17.0) * 6.0));")
	var cut := mc.rfind("}")
	await use_code(mc.substr(0, cut) + "\tALBEDO = (v_h >= 0.4 && v_h <= 0.8) ? v_id : vec3(0.0, 1.0, 0.0);\n}\n")
	var img := await shot()
	var W := img.get_width()
	var H := img.get_height()
	var key := PackedInt32Array()
	key.resize(W * H)
	for i in m.size():
		if m[i] == 1:
			var c := img.get_pixel(i % W, i / W)
			if not (c.g > 0.9 and c.r < 0.1):
				key[i] = 1 + c.r8 * 65536 + c.g8 * 256 + c.b8
	var out := []
	var seen := PackedByteArray()
	seen.resize(W * H)
	for i in key.size():
		if key[i] == 0 or seen[i] == 1:
			continue
		var comp := PackedInt32Array([i])
		seen[i] = 1
		var k := 0
		while k < comp.size():
			var q: int = comp[k]
			k += 1
			for nb in [q - 1, q + 1, q - W, q + W]:
				if nb >= 0 and nb < key.size() and seen[nb] == 0 and key[nb] == key[i]:
					seen[nb] = 1
					comp.append(nb)
		if comp.size() >= 20:
			out.append(comp)
	return out

func spread(img: Image, groups: Array) -> Dictionary:
	var W := img.get_width()
	var vals := PackedFloat64Array()
	for g: PackedInt32Array in groups:
		var s := 0.0
		for i in g:
			s += lum(img.get_pixel(i % W, i / W).srgb_to_linear())
		vals.append(s / g.size())
	vals.sort()
	var n := vals.size()
	if n < 2:
		return {"n": n, "rel": 0.0, "range": 0.0, "low": 0.0}
	var mean := 0.0
	for v in vals:
		mean += v
	mean /= n
	var sq := 0.0
	for v in vals:
		sq += (v - mean) * (v - mean)
	var med: float = vals[n / 2]
	return {"n": n, "rel": sqrt(sq / n) / mean, "range": (vals[int(n * 0.9)] - vals[int(n * 0.1)]) / med, "low": vals[int(n * 0.01)] / med}

func mean_lum(img: Image, m: PackedByteArray) -> float:
	var W := img.get_width()
	var s := 0.0
	var n := 0
	for i in m.size():
		if m[i] == 1:
			s += lum(img.get_pixel(i % W, i / W))
			n += 1
	return s / maxf(n, 1)

func max_lum(img: Image, m: PackedByteArray) -> float:
	var W := img.get_width()
	var vals := PackedFloat32Array()
	for i in m.size():
		if m[i] == 1:
			vals.append(lum(img.get_pixel(i % W, i / W)))
	vals.sort()
	return vals[int(vals.size() * 0.999)] if vals.size() > 0 else 0.0

func diff(a: Image, b: Image, m: PackedByteArray) -> float:
	var W := a.get_width()
	var s := 0.0
	var sb := 0.0
	for i in m.size():
		if m[i] == 1:
			var lb := lum(b.get_pixel(i % W, i / W))
			s += absf(lum(a.get_pixel(i % W, i / W)) - lb)
			sb += lb
	return s / maxf(sb, 1e-6)

## Dach nur fuer den Schattenwurf: liegt in Sonnenrichtung ueber der Wiese.
func make_roof(center: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	mi.mesh = pm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
	w.add_child(mi)
	var sd: Vector3 = w.time_of_day.sun_direction()
	mi.global_position = center + sd * (20.0 / sd.y)
	mi.visible = false
	return mi

## Sonne/Schatten auf den Halmpixeln mit dem Shader `code`.
func contrast(code: String, roof: MeshInstance3D, m: PackedByteArray, png: String = "") -> Array:
	await use_code(code)
	var sun_img := await shot()
	roof.visible = true
	await frames(3)
	await settle()
	var sh := await shot()
	if png != "":
		sh.save_png(png)
	roof.visible = false
	await frames(3)
	await settle()
	var a := mean_lum(sun_img, m)
	var b := mean_lum(sh, m)
	return [a / maxf(b, 1e-4), a, b, sun_img, sh]

## Tagteil: Schattenkontrast, Halme, Flaeche.
func day_part(m: PackedByteArray, best: Vector3, out: String) -> void:
	var groups := await blades(m)
	var px := 0
	for v in m:
		px += v
	check("Szene: genug Halme (>= 20000 px, >= 100 Halme)", px >= 20000 and groups.size() >= 100, "%d px, %d Halme" % [px, groups.size()])
	var roof := make_roof(best)
	# ---------------- Schattenkontrast 12 Uhr
	await use_code(OLD_SHADER)
	var c_old := await contrast(OLD_SHADER, roof, m)
	var c_new := await contrast(new_code, roof, m, out.path_join("t348_schatten.png"))
	await light_state(false)
	var c_922 := await contrast(OLD_SHADER, roof, m)
	await light_state(true)
	print("METRIC Schattenkontrast Halme 12 Uhr: neu %.2f (Sonne %.3f / Schatten %.3f), 2924 %.2f (%.3f / %.3f), b2922 %.2f (%.3f / %.3f)" % [c_new[0], c_new[1], c_new[2], c_old[0], c_old[1], c_old[2], c_922[0], c_922[1], c_922[2]])
	check("Schattenkontrast tagsueber 2,55-2,85", c_new[0] >= 2.55 and c_new[0] <= 2.85, "%.2f" % c_new[0])
	# ---------------- Halme 12 Uhr: Helligkeit je Halm neu gegen alt (die Streuung der Wiese an sich kommt auch aus SSAO und Verlauf)
	var img_new: Image = c_new[3]
	var img_old: Image = c_old[3]
	var img_922: Image = c_922[3]
	var s_new := spread(img_new, groups)
	var s_old := spread(img_old, groups)
	var f := factors(img_new, img_old, groups)
	print("METRIC Halm-Helligkeit 12 Uhr (%d Halme), absolut: neu Streuung %.1f %%, Spreizung %.1f %%, p1/Median %.0f %%; 2924 Streuung %.1f %%, Spreizung %.1f %%, p1/Median %.0f %%" % [s_new["n"], s_new["rel"] * 100.0, s_new["range"] * 100.0, s_new["low"] * 100.0, s_old["rel"] * 100.0, s_old["range"] * 100.0, s_old["low"] * 100.0])
	print("METRIC Faktor je Halm neu/alt (linear): p10 %.3f, Mittel %.3f, p90 %.3f, min %.3f, max %.3f" % [f[1], f[2], f[3], f[0], f[4]])
	check("Halm-Streuung 12 Uhr (Standardabweichung / Mittel) >= 8 %", s_new["rel"] >= 0.08, "%.1f %% (2924: %.1f %%)" % [s_new["rel"] * 100.0, s_old["rel"] * 100.0])
	check("Halm-Faktor neu/alt in +-10 % (min/max in 0,88..1,12), im Mittel hell wie vorher (0,97..1,03)", f[0] >= 0.88 and f[4] <= 1.12 and f[2] >= 0.97 and f[2] <= 1.03, "%.3f..%.3f, Mittel %.3f" % [f[0], f[4], f[2]])
	check("Keine Flaeche unter 60 % (p1 der Halme gegen Median)", s_new["low"] >= 0.60, "%.0f %%" % (s_new["low"] * 100.0))
	await use_code(new_code)
	var again := await shot()
	check("Streuung deterministisch: zweites Bild gleich", diff(again, img_new, m) <= 0.001, "%.2f %%" % (diff(again, img_new, m) * 100.0))
	# ---------------- light()-Nachbau: ohne Streuung muss das besonnte Gras dem Shader ohne light() gleichen
	mat.set_shader_parameter("blade_scatter", 0.0)
	await frames(3)
	await settle()
	var plain := await shot()
	mat.set_shader_parameter("blade_scatter", 0.10)
	var d_plain := diff(plain, img_old, m)
	check("light()-Nachbau: besonnt ohne Streuung wie 2924 (<= 0,5 %)", d_plain <= 0.005, "%.2f %%" % (d_plain * 100.0))
	# ---------------- Flaeche anders: besonnt (nur Auskunft + Grenze) und im Schatten
	var sh_new: Image = c_new[4]
	var sh_old: Image = c_old[4]
	var sh_922: Image = c_922[4]
	var d_sun := diff(img_new, img_old, m)
	var d_old := diff(sh_new, sh_old, m)
	var d_922 := diff(sh_new, sh_922, m)
	print("METRIC Grasflaeche besonnt: gegen 2924 %.1f %% anders, gegen b2922 %.1f %% (2924 gegen b2922 %.1f %%)" % [d_sun * 100.0, diff(img_new, img_922, m) * 100.0, diff(img_old, img_922, m) * 100.0])
	print("METRIC Grasflaeche im Schatten: gegen 2924 %.1f %% anders, gegen b2922 %.1f %% (2924 gegen b2922 %.1f %%)" % [d_old * 100.0, d_922 * 100.0, diff(sh_old, sh_922, m) * 100.0])
	check("Grasflaeche im Schatten gegen 2924 >= 8 % anders", d_old >= 0.08, "%.1f %%" % (d_old * 100.0))
	check("Grasflaeche im Schatten und besonnt gegen b2922 <= 20 % anders", d_922 <= 0.20 and diff(img_new, img_922, m) <= 0.20, "%.1f / %.1f %%" % [d_922 * 100.0, diff(img_new, img_922, m) * 100.0])
	# ---------------- nur Vegetation: ohne Halme muss das Bild gleich bleiben (Maske invertiert, 6 px Abstand zum Gras)
	await use_code(new_code)
	for n in grass_nodes():
		n.visible = false
	await settle()
	var bare_new := await shot()
	await use_code(OLD_SHADER)
	for n in grass_nodes():
		n.visible = false
	await settle()
	var bare_old := await shot()
	for n in grass_nodes():
		n.visible = true
	var rest := PackedByteArray()
	rest.resize(m.size())
	var W := img_new.get_width()
	for i in m.size():
		rest[i] = 1 if i / W > img_new.get_height() / 2 else 0
	var d_rest := diff(bare_new, bare_old, rest)
	check("Nur Gras geaendert: Boden ohne Halme gleich (<= 0,5 %)", d_rest <= 0.005, "%.2f %%" % (d_rest * 100.0))

## Helligkeitsfaktor je Halm a/b (linear): [min, p10, Mittel, p90, max]. Mittel statt Median: die Streuung ist zweistufig.
func factors(a: Image, b: Image, groups: Array) -> Array:
	var W := a.get_width()
	var vals := PackedFloat64Array()
	for g: PackedInt32Array in groups:
		var sa := 0.0
		var sb := 0.0
		for i in g:
			sa += lum(a.get_pixel(i % W, i / W).srgb_to_linear())
			sb += lum(b.get_pixel(i % W, i / W).srgb_to_linear())
		vals.append(sa / maxf(sb, 1e-6))
	vals.sort()
	var n := vals.size()
	var mean := 0.0
	for v in vals:
		mean += v
	return [vals[0], vals[n / 10], mean / n, vals[n * 9 / 10], vals[n - 1]]

## Zweiter Teil: Bildzeit, Nacht, Winter, Renderbilder.
func rest_part(m: PackedByteArray, out: String) -> void:
	# ---------------- Bildzeit: alt/neu abwechselnd
	var t_new := PackedFloat32Array()
	var t_old := PackedFloat32Array()
	for round_i in 6:
		for which in [0, 1]:
			var is_new: bool = (which == 0) == (round_i % 2 == 0)
			await use_code(new_code if is_new else OLD_SHADER)
			var last := Time.get_ticks_usec()
			for i in 12:
				await process_frame
				var now := Time.get_ticks_usec()
				if i >= 2:
					(t_new if is_new else t_old).append((now - last) / 1000.0)
				last = now
	t_new.sort()
	t_old.sort()
	var tm_new: float = t_new[t_new.size() / 2]
	var tm_old: float = t_old[t_old.size() / 2]
	print("METRIC Bildzeit Median (%d Bilder je Shader): neu %.0f ms, alt %.0f ms, Verhaeltnis %.3f" % [t_new.size(), tm_new, tm_old, tm_new / tm_old])
	check("Bildzeit-Median + <= 5 %", tm_new / tm_old <= 1.05, "%.3f" % (tm_new / tm_old))
	# ---------------- Nacht und Winter-Schnee (selber Blick)
	for h in [20.25, 22.0]:
		await use_code(new_code)
		await at_time(h)
		var a := max_lum(await shot(), m)
		await use_code(OLD_SHADER)
		var b := max_lum(await shot(), m)
		print("METRIC %.2f Uhr hellster Halm: neu %.3f, alt %.3f" % [h, a, b])
		check("%.2f Uhr: hellster Halm <= 0,10 und wie vorher (+-0,005)" % h, a <= 0.10 and absf(a - b) <= 0.005, "%.3f / %.3f" % [a, b])
	await use_code(new_code)
	w.weather.force_season(WINTER)
	w.weather.set_cover(1.0)
	await at_time(12.0)
	var wa := max_lum(await shot(), m)
	await use_code(OLD_SHADER)
	var wb := max_lum(await shot(), m)
	print("METRIC Winter-Schnee 12 Uhr hellster Halm: neu %.3f, alt %.3f" % [wa, wb])
	check("Winter-Schnee 12 Uhr unveraendert (neu >= alt - 0,005)", wa >= wb - 0.005, "%.3f / %.3f" % [wa, wb])
	# ---------------- Renderbilder: 12 Uhr klar, 12 Uhr bewoelkt, 20 Uhr; je neu und 2924
	w.weather.force_season(SUMMER)
	w.weather.set_cover(0.0)
	for shot_def in [["1200_klar", &"clear", 12.0], ["1200_bewoelkt", &"overcast", 12.0], ["2000", &"clear", 20.0]]:
		w.weather.force(shot_def[1])
		await use_code(new_code)
		await at_time(shot_def[2])
		(await shot()).save_png(out.path_join("t348_%s.png" % shot_def[0]))
		await use_code(OLD_SHADER)
		(await shot()).save_png(out.path_join("t348_%s_alt.png" % shot_def[0]))
	print("INFO Bilder in ", out)

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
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
	for n in [w.creatures, w.ponies]:   # Tiere laufen sonst durchs Messbild
		if n != null:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	mat = w.vegetation.grass_material
	new_code = mat.shader.code
	mat.set_shader_parameter("time_override", 0.0)
	var out := OS.get_environment("T348_BILDER")
	if out == "":
		out = ProjectSettings.globalize_path("res://renders")
	DirAccess.make_dir_recursive_absolute(out)
	# ---------------- Wiese suchen (wie T251: dichteste flache Grasstelle ueber dem Wasser)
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
	w.time_of_day.hour = 12.0
	await frames(3)
	var sd: Vector3 = w.time_of_day.sun_direction()
	var yaw := atan2(-sd.x, -sd.z) + PI * 0.5
	var fwd := Vector3(-sin(yaw), 0, -cos(yaw))
	var cp := best - fwd * 4.0
	p.position = Vector3(cp.x, w.terrain.height_at(cp.x, cp.z) + 0.2, cp.z)
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.rotation.y = yaw
	p.pitch = -0.4
	p.camera.rotation.x = -0.4
	await frames(30)
	await at_time(12.0)
	print("INFO Welt und Kamera bereit (t = %d s)" % (Time.get_ticks_msec() / 1000))
	var m := await grass_mask()
	print("INFO Maske fertig (t = %d s)" % (Time.get_ticks_msec() / 1000))
	var px := 0
	for v in m:
		px += v
	print("INFO Wiese %s (%d Bueschel in 6 m), Sonnenhoehe %.1f Grad, %d Halmpixel" % [best, bn, rad_to_deg(asin(sd.y)), px])
	var mode: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "tag"
	if mode == "tag":
		await day_part(m, best, out)
	else:
		await rest_part(m, out)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
