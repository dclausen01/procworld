shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_back;
// T26: Wasser fuer Meer und Seen (eine Datei, zwei Materialinstanzen).
// Tiefenfarbe und -deckkraft aus der Tiefe unter der Flaeche (Depth-Textur), Uferschaum im
// flachen Band, Wellen als animierte Normalen + leichte Helligkeitsmodulation.
// Keine Vertex-Wellen: die Flaechen sind grobe Quads (Meer: 1 Quad), Vertex-Wellen brauchten
// ein dichtes Netz ueber 15 km.

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec3 shallow_color : source_color = vec3(0.16, 0.58, 0.56);
uniform vec3 deep_color : source_color = vec3(0.03, 0.14, 0.26);
uniform float depth_max = 8.0;           // ab dieser Tiefe (m) volle Tiefenfarbe
uniform float alpha_shallow = 0.30;
uniform float alpha_deep = 0.92;
uniform float foam_width = 1.0;          // Schaumband (m Tiefe)
uniform float wave_normal = 0.22;        // Staerke der Normalenstoerung
uniform float time_override = -1.0;      // >= 0: feste Zeit (Render/Tests)
uniform int debug_mode = 0;              // 1 Schaum, 2 Deckkraft, 3 Farbe (Emission, Abnahme-Render)

varying vec3 wpos;

// T64: Hash ohne grosse Multiplikatoren (Hoskins-Stil). Der alte Hash (fract(p*123.34)) fiel an
// Gitterpunkten, die Vielfache von 50 bzw. 25 sind, exakt auf 0 -> Gittermuster. Eingabe zusaetzlich
// auf 1024 Gitterzellen begrenzt, damit fract() auch weit von der Kartenmitte fein bleibt.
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

// Wellenhoehe 0..1: zwei gegenlaeufig wandernde Rauschlagen.
float wave_h(vec2 p, float t) {
	return 0.75 * vnoise(p * 0.40 + vec2(t * 0.35, t * 0.12))
		 + 0.25 * vnoise(p * 0.95 + vec2(-t * 0.5, t * 0.28) + 13.0);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = time_override >= 0.0 ? time_override : TIME;

	// Tiefe unter der Flaeche: Weltposition des Untergrunds aus der Depth-Textur.
	float d = texture(depth_tex, SCREEN_UV).r;
	vec4 sv = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, d, 1.0);
	sv.xyz /= sv.w;
	vec3 scene_w = (INV_VIEW_MATRIX * vec4(sv.xyz, 1.0)).xyz;
	float depth = max(wpos.y - scene_w.y, 0.0);

	// Wellen: Normale aus Hoehendifferenzen (Weltraum), in den Sichtraum zurueck.
	vec2 p = wpos.xz;
	float e = 0.25;
	float h0 = wave_h(p, t);
	float hx = wave_h(p + vec2(e, 0.0), t);
	float hz = wave_h(p + vec2(0.0, e), t);
	vec3 wn = normalize(vec3(-(hx - h0) / e * wave_normal, 1.0, -(hz - h0) / e * wave_normal));
	NORMAL = normalize((VIEW_MATRIX * vec4(wn, 0.0)).xyz);

	float k = clamp(depth / depth_max, 0.0, 1.0);
	vec3 col = mix(shallow_color, deep_color, pow(k, 0.55));
	col *= 1.0 + (h0 - 0.5) * 0.35;
	float alpha = mix(alpha_shallow, alpha_deep, pow(k, 0.7));

	// Uferschaum: Band mit unruhiger, pulsierender Kante.
	float fn = vnoise(p * 1.7 + vec2(t * 0.2, -t * 0.15));
	float edge = foam_width * (0.55 + 0.45 * sin(t * 0.9 + fn * 6.2831));
	float foam = (1.0 - smoothstep(edge * 0.55, edge, depth)) * smoothstep(0.25, 0.5, fn + 0.25 * (1.0 - depth / foam_width));
	foam = clamp(foam, 0.0, 1.0);

	// Fresnel: flacher Blick -> deckender.
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 4.0);
	alpha = clamp(alpha + fres * 0.5, 0.0, 1.0);

	ALBEDO = mix(col, vec3(0.93, 0.96, 0.97), foam);
	ALPHA = max(alpha, foam);
	ROUGHNESS = mix(0.16, 0.8, foam);
	SPECULAR = 0.5;
	METALLIC = 0.0;

	if (debug_mode > 0) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		ALPHA = 1.0;
		if (debug_mode == 1) { EMISSION = vec3(foam); }
		if (debug_mode == 2) { EMISSION = vec3(alpha); }
		if (debug_mode == 3) { EMISSION = col; }
	}
}
