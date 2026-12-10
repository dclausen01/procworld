shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;   // wie StandardMaterial3D (Shader-Standard waere Lambert)
// T48: Baeume und Buesche mit Schneekappe. Entspricht bei snow_cover = 0 dem StandardMaterial3D der Vertex-Farben (Albedo = Vertexfarbe, Rauheit 0,9).
// Vertex-Alpha = Schneegewicht (0 = Stamm und Kronenfuss, 1 = Spitze jeder Stufe): Schnee liegt oben auf jeder Kronenstufe, unten bleibt das Gruen.

uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;   // T46: Schneedecke (Weather)
// T304: Laub im Jahreslauf. leaf_season = Gewichte (Fruehling, Sommer, Herbst, Winter) aus Seasons._blend_idx (Weather);
// leaf_kind je Baumart (MultiMesh, TreeSpecies.leaf): 0 immergruen, 1 gelb (Birke, Weide), 2 braun-orange (Eiche), 3 kupfer (Buche).
// Laub = Vertex-Alpha > 0,05 (Stamm und Aeste haben Alpha 0). Im Winter wird das Laub ausgeduennt bis kahl (Raster-Verwerfen, weich).
uniform vec4 leaf_season = vec4(1.0, 0.0, 0.0, 0.0);
instance uniform int leaf_kind = 0;
varying vec3 v_wpos;

varying float v_snow;

void vertex() {
	v_snow = COLOR.a;
	v_wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

float leaf_hash(vec3 p) {
	return fract(sin(dot(floor(p * 3.0), vec3(12.9898, 78.233, 37.719))) * 43758.5453);
}

void fragment() {
	vec3 col = COLOR.rgb;
	if (leaf_kind > 0 && v_snow > 0.05) {
		// T304/T397: Birke und Weide im Herbst deutlich gelber/orange (vorher 0.80/0.58/0.10 -> gemessener Kronenton 77 Grad,
		// gefordert <= 65). Der Ton wird beim Rendern um rund +36 Grad verschoben (Licht/Mittelung), daher hier basis-orange.
		vec3 autumn = leaf_kind == 1 ? vec3(0.90, 0.42, 0.06) : (leaf_kind == 2 ? vec3(0.58, 0.32, 0.10) : vec3(0.66, 0.34, 0.12));
		float lum = dot(col, vec3(0.3, 0.59, 0.11)) / 0.30;   // Helligkeitsverlauf der Krone behalten
		vec3 spring = col * vec3(1.12, 1.22, 0.88);
		vec3 fall = autumn * clamp(lum, 0.6, 1.4);
		vec3 dead = vec3(0.42, 0.30, 0.18) * clamp(lum, 0.6, 1.4);
		col = spring * leaf_season.x + col * leaf_season.y + fall * leaf_season.z + mix(fall, dead, 0.6) * leaf_season.w;
		float cut = smoothstep(0.70, 0.98, leaf_season.w);   // Spaetherbst duennt aus, Wintermitte kahl
		if (leaf_hash(v_wpos) < cut) {
			discard;
		}
	}
	if (snow_cover > 0.001) {
		// Mit der Deckung waechst die weisse Zone von der Spitze nach unten (bei voller Deckung die obere Haelfte jeder Stufe)
		float thr = 0.95 - 0.5 * snow_cover;
		float amt = smoothstep(thr, thr + 0.22, v_snow);
		col = mix(col, vec3(0.80, 0.84, 0.90), amt * 0.92);
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
	SPECULAR = 0.5;
}
