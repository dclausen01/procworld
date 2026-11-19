shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx, cull_back;   // wie StandardMaterial3D (Shader-Standard waere Lambert)
// T48: Baeume und Buesche mit Schneekappe. Entspricht bei snow_cover = 0 dem StandardMaterial3D der Vertex-Farben (Albedo = Vertexfarbe, Rauheit 0,9).
// Vertex-Alpha = Schneegewicht (0 = Stamm und Kronenfuss, 1 = Spitze jeder Stufe): Schnee liegt oben auf jeder Kronenstufe, unten bleibt das Gruen.

uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;   // T46: Schneedecke (Weather)

varying float v_snow;

void vertex() {
	v_snow = COLOR.a;
}

void fragment() {
	vec3 col = COLOR.rgb;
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
