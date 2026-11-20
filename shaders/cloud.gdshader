shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
// T46: Wolkenebene (ein Quad weit ueber der Kamera). Rauschen (4 Oktaven), Deckung `coverage` verschiebt die Schwelle,
// Rand zum Horizont blendet aus. Kein Licht: Farbe aus `brightness` (Tageslicht, im Regen dunkler).

uniform float coverage : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.0, 1.0) = 1.0;
uniform vec2 offset = vec2(0.0);   // Verschiebung des Musters in m (T51: Echtzeit-Zug mit dem Wind, Weather.advance_clouds)

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (wpos.xz + offset) * 0.0011;
	float n = 0.55 * vnoise(p) + 0.28 * vnoise(p * 2.3 + 7.0) + 0.12 * vnoise(p * 5.1 + 19.0) + 0.05 * vnoise(p * 11.0 + 3.0);
	float thr = mix(1.0, 0.25, coverage);
	float a = smoothstep(thr, thr + 0.22, n);
	// Draufsicht-Tiefe: dichtere Stellen dunkler (Unterseite)
	float dens = smoothstep(thr, thr + 0.5, n);
	vec3 base = mix(vec3(0.92, 0.94, 0.97), vec3(0.50, 0.53, 0.58), dens * (0.4 + 0.6 * coverage));
	// zum Horizont ausblenden (flacher Blick): Weite relativ zur Kamera
	float dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	a *= 1.0 - smoothstep(4500.0, 7000.0, dist);
	ALBEDO = base * brightness;
	// T51: duenne Bewoelkung (Schoenwetter) durchscheinender, dichte undurchsichtig
	ALPHA = a * 0.96 * mix(0.45, 1.0, smoothstep(0.0, 0.6, coverage));
}
