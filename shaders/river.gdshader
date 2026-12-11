shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled;
// T380: fliessendes Wasser im Flussbett. UV.x quer (0..1), UV.y Meter in Fliessrichtung: alle Muster wandern mit UV.y
// flussabwaerts. Wellen liegen quer zur Stroemung (laenglich in u), dazu wenige helle Schlieren und ein Schaumsaum am Rand.

uniform vec3 water_color : source_color = vec3(0.13, 0.42, 0.50);
uniform vec3 crest_color : source_color = vec3(0.55, 0.78, 0.82);
uniform float flow_speed = 1.2;          // m/s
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
	float along = UV.y - t * flow_speed;
	float wave = vnoise(vec2(UV.x * 3.0, along * 1.7));                 // Wellen quer zur Stroemung
	float streak = vnoise(vec2(UV.x * 9.0 + 7.0, along * 0.55 + 3.0));  // Schlieren laengs
	float crest = smoothstep(0.62, 0.90, wave * 0.6 + streak * 0.4);
	float rim = smoothstep(0.30, 0.04, min(UV.x, 1.0 - UV.x));
	ALBEDO = mix(water_color * (0.85 + 0.3 * wave), crest_color, max(crest, rim * 0.5 * streak));
	ALPHA = 0.74 + 0.18 * crest;
	ROUGHNESS = 0.2;
	SPECULAR = 0.5;
}
