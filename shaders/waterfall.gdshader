shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
// T351: Wasserfall-Band und Gischtring (COLOR.r: 0 Band, 1 Gischt). Keine glatte Flaeche: senkrechte Streifen aus
// Wertrauschen (feste Struktur wie die Kreaturen-Oberflaeche aus T342), die Bewegung steckt nur in der Textur
// (Scroll entlang des Bandes, UV.y = Meter von der Oberkante). Keine Vertex-Animation, keine Physik.

uniform vec3 water_color : source_color = vec3(0.55, 0.74, 0.86);
uniform vec3 foam_color : source_color = vec3(0.93, 0.96, 0.98);
uniform float scroll_speed = 1.6;        // m/s entlang des Bandes
uniform float time_override = -1.0;      // >= 0: feste Zeit (Render/Tests)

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
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float t = time_override >= 0.0 ? time_override : TIME;
	float spray = COLOR.r;
	// Band: Streifen quer (u) fein, entlang (v) gestreckt und gescrollt
	vec2 p = vec2(UV.x * 14.0, (UV.y - t * scroll_speed) * 0.8);
	float streak = vnoise(p) * 0.65 + vnoise(p * vec2(2.3, 3.1) + 7.0) * 0.35;
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	vec3 band = mix(water_color, foam_color, smoothstep(0.45, 0.85, streak));
	float band_a = (0.55 + 0.35 * streak) * edge;
	// Gischt: Ring, aussen ausgeblendet, kraeuselt im Kreis
	float ring = vnoise(vec2(UV.x * 24.0 + t * 0.7, UV.y * 3.0 - t * 1.3));
	vec3 foam = mix(foam_color, water_color, 0.25 * ring);
	float foam_a = (0.75 - 0.6 * UV.y) * (0.6 + 0.4 * ring);
	ALBEDO = mix(band, foam, spray);
	ALPHA = clamp(mix(band_a, foam_a, spray), 0.0, 1.0) * COLOR.a;   // T365: Rinne blendet am See ein
	ROUGHNESS = 0.35;
	SPECULAR = 0.4;
}
