class_name Silhouette
extends RefCounted

## T174 Etappe 2: Umriss eines Nachbarsegments ohne es zu laden. Hoehenfeld des Nachbarn (nur Daten, im Hintergrund-Thread) auf GRID x GRID abgetastet:
## (GRID-1)^2 x 2 = 1922 Dreiecke (Grenze 2048). Punkte unter dem Meer sinken SINK m unter den Wasserspiegel (die Meeresflaeche deckt sie zu), so bleibt nur die
## Kuestenlinie mit den Bergen stehen. Kein Schatten, keine Kollision (nur ein MeshInstance3D), keine Vegetation.
## Farben als source_color (sRGB): ein nacktes vec3 an ALBEDO gilt als linear und erschien fast himmelhell.
## Material: unbeleuchtet und ohne Tiefennebel (der Nebel endet bei 700 m und wuerde eine Insel in 3,5 km ganz schlucken); ein blasser Dunstton, der mit `haze`
## zur Uebergabe an die echte Kueste (1,2 km, dort ~95 % Nebel) in den Nebelton uebergeht.
## T205: Unbeleuchtet wusste sie nichts von der Tageszeit und stand nachts fast weiss vor dem dunklen Himmel. `light` (Tageshelligkeit, wie der Rauch T197)
## blendet zum kuehlen Nachtton `night_col`; am Tag (light = 1) rechnet der Shader genau wie vorher.
const GRID := 32
const SINK := 6.0

## Im Thread: Mesh-Arrays des Umrisses in den Koordinaten des Nachbarsegments (Mitte = Ursprung).
static func arrays(cfg: WorldConfig) -> Array:
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg)
	var half := cfg.size_m * 0.5
	var wl := f.water_level
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(GRID * GRID)
	cols.resize(GRID * GRID)
	var top := wl
	for j in GRID:
		for i in GRID:
			var x := -half + float(i) / (GRID - 1) * cfg.size_m
			var z := -half + float(j) / (GRID - 1) * cfg.size_m
			var h := f.plan_height_at(x, z)
			top = maxf(top, h)
			verts[j * GRID + i] = Vector3(x, h if h > wl + 0.5 else wl - SINK, z)
	for k in verts.size():
		var t := clampf((verts[k].y - wl) / maxf(top - wl, 1.0), 0.0, 1.0)
		cols[k] = Color(t, t, t)   # Hoehe 0..1: Gipfel einen Hauch dunkler (Form lesbar), Kueste heller
	var idx := PackedInt32Array()
	for j in GRID - 1:
		for i in GRID - 1:
			var a := j * GRID + i
			idx.append_array([a, a + 1, a + GRID, a + 1, a + GRID + 1, a + GRID])
	f.free()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr

## T174 Etappe 3: Landmaske des Nachbarn fuer die Karte (GRID x GRID, 1 = Land ueber dem Meer), ebenfalls im Thread.
static func land_mask(cfg: WorldConfig) -> PackedByteArray:
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg)
	var half := cfg.size_m * 0.5
	var out := PackedByteArray()
	out.resize(GRID * GRID)
	for j in GRID:
		for i in GRID:
			var h := f.plan_height_at(-half + float(i) / (GRID - 1) * cfg.size_m, -half + float(j) / (GRID - 1) * cfg.size_m)
			out[j * GRID + i] = 1 if h > f.water_level + 0.5 else 0
	f.free()
	return out

static func triangles(arr: Array) -> int:
	return (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3

static var _shader: Shader

static func material() -> ShaderMaterial:
	if _shader == null:
		_shader = Shader.new()
		_shader.code = """shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, shadows_disabled;
uniform vec3 far_col : source_color = vec3(0.40, 0.46, 0.55);
uniform vec3 haze_col : source_color = vec3(0.66, 0.73, 0.81);
uniform float haze = 0.0;
uniform float light = 1.0;   // T205: Tageshelligkeit (TimeOfDay.daylight); 1 = Tag wie bisher
uniform vec3 night_col : source_color = vec3(0.13, 0.17, 0.27);   // T205: kuehler Nachtton (Luftperspektive), knapp ueber dem Nachthimmel
void fragment() {
	vec3 c = mix(far_col, far_col * 0.86, COLOR.r);
	vec3 day = mix(c, haze_col, haze);
	vec3 night = night_col * mix(1.0, 0.86, COLOR.r);
	ALBEDO = mix(night, day, light);
}
"""
	var m := ShaderMaterial.new()
	m.shader = _shader
	return m

static func make_node(arr: Array) -> MeshInstance3D:
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	mi.extra_cull_margin = 0.0
	return mi
