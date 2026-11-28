shader_type spatial;
render_mode cull_disabled;
// T34: Blumen. Ein Mesh, ein Draw-Call: Stiel/Blattwerk aus Vertexfarbe, Bluetenblaetter aus der Instanzfarbe
// (MultiMesh-Custom-Data). Vertex-Alpha = Blueten-Maske (Mitte 0 = gelbes Herz, Rand 1 = Blattfarbe).

uniform float bloom : hint_range(0.0, 1.0) = 1.0;   // T47: Anteil bluehender Blumen (je Instanz per Hash), 0 = Winter
// T200: Schnee wie im Gelaende-Shader (terrain.gdshader, gleiche Formeln): liegt an der Blume Schnee (> 0,5), steckt sie darunter. Je Instanz in
// INSTANCE_CUSTOM.a gepackt: (floor(a) - 1) / 14 = Wasserabstand-Faktor smoothstep(0,15..0,6 m), fract(a) = Normale.y des Gelaendes; a < 1: keine Angabe.
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;   // Schneedecke (Weather)
uniform float season_snow_line = 1000.0;                 // Schneegrenze der Jahreszeit (m); >= 164 = kein Jahreszeitschnee

float hash21(vec2 p) {
	p = mod(p, 1024.0);
	vec3 p3 = fract(vec3(p.xyx) * 0.1031 + 0.0137);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

// Schneemenge am Fuss der Blume (0..1), wie snow_a/snow_b im Gelaende.
float snow_at(vec3 wpos, float ny_s, float water_k) {
	float sn_lo = vnoise(wpos.xz * 0.22 + 311.0) * 0.6 + vnoise(wpos.xz * 0.09 + 71.0) * 0.4;
	float adhere = smoothstep(0.28 + (sn_lo - 0.5) * 0.16, 0.50 + (sn_lo - 0.5) * 0.16, ny_s);
	float s = 0.0;
	if (season_snow_line < 164.0) {
		float sn2 = vnoise(wpos.xz * 0.15 + 311.0);
		float lined = smoothstep(season_snow_line - 8.0, season_snow_line + 14.0, wpos.y + (sn2 - 0.5) * 18.0);
		s = lined * adhere * 0.92 * water_k;
	}
	if (snow_cover > 0.001) {
		float f2 = adhere * 0.70 + sn_lo * 0.30 + clamp(wpos.y / 400.0, 0.0, 0.1);
		float thr2 = mix(1.04, 0.35, snow_cover);
		s = max(s, smoothstep(thr2, thr2 + 0.30, f2) * water_k * 0.96);
	}
	return s;
}

varying vec3 v_petal;
varying vec3 v_base;
varying float v_mask;

void vertex() {
	v_petal = INSTANCE_CUSTOM.rgb;
	v_base = COLOR.rgb;
	v_mask = COLOR.a;
	if (fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453) >= bloom) {
		VERTEX = vec3(0.0);   // Instanz ausgeblendet (Nullflaeche)
	} else if (snow_cover > 0.001 || season_snow_line < 164.0) {
		vec3 foot = (MODEL_MATRIX * vec4(0.0, 0.0, 0.0, 1.0)).xyz;   // Fusspunkt der Instanz (Welt)
		float pk = INSTANCE_CUSTOM.a;
		if (pk >= 1.0 && snow_at(foot, fract(pk), (floor(pk) - 1.0) / 14.0) > 0.5) {
			VERTEX = vec3(0.0);   // T200: unter dem Schnee
		}
	}
}

void fragment() {
	ALBEDO = mix(v_base, v_petal, v_mask);
	ROUGHNESS = 0.85;
}
