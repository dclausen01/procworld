// T175: Eis auf zugefrorenen Binnenseen. Matt, blaeulich-weiss, keine Wellen, keine Spiegelung; leichte Wolkung und feine Risse aus Rauschen (Weltkoordinaten).
shader_type spatial;
render_mode specular_disabled;

uniform vec3 ice_col : source_color = vec3(0.80, 0.88, 0.95);
uniform vec3 crack_col : source_color = vec3(0.52, 0.64, 0.76);

varying vec2 wxz;

void vertex() {
	wxz = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xz;
}

float h2(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vn(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h2(i), h2(i + vec2(1.0, 0.0)), f.x), mix(h2(i + vec2(0.0, 1.0)), h2(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float cloud = vn(wxz * 0.06) * 0.6 + vn(wxz * 0.31) * 0.4;
	float c1 = 1.0 - smoothstep(0.0, 0.018, abs(vn(wxz * 0.11) - 0.5));
	float c2 = 1.0 - smoothstep(0.0, 0.012, abs(vn(wxz * 0.27 + 17.0) - 0.5));
	float crack = max(c1 * 0.75, c2 * 0.45);
	ALBEDO = mix(ice_col * (0.93 + 0.10 * cloud), crack_col, crack);
	ROUGHNESS = 0.9;
	METALLIC = 0.0;
}
