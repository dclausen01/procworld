shader_type spatial;
render_mode cull_back;
// T27: Wind im Gras. Nur Vertex-Verschiebung, kein Wettersystem: feste Windrichtung, Wellen wandern
// in Windrichtung ueber das Land (Phase aus der Instanzposition), langsame Boeen skalieren die Staerke.
// Auslenkung ~ (y/h)^2: Fuss bleibt stehen. Spitze maximal wind_strength * 1,35 (Summe der
// Teilwellen 0,6 + 0,25 + Grundneigung 0,5) bei voller Boe.

uniform float wind_strength = 0.22;     // m, Spitzenauslenkung = wind_strength * 1,35 (<= 0,3 m)
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float wind_speed = 1.6;         // rad/s der Hauptwelle
uniform float blade_height = 0.95;      // Meshhoehe (lokal, vor Instanzskalierung)
uniform float time_override = -1.0;
uniform vec3 season_tint = vec3(1.0);                    // T47: Jahreszeit-Toenung der Halme
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;   // T46: Halme bleichen unter Schnee     // >= 0: feste Zeit (Render/Tests)

void vertex() {
	float t = time_override >= 0.0 ? time_override : TIME;
	vec3 origin = MODEL_MATRIX[3].xyz;
	float w = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	w *= w;
	vec2 d = normalize(wind_dir);
	float phase = dot(origin.xz, d) * 0.12;                      // ~52 m Wellenlaenge, 1,2 rad je 10 m
	float gust = 0.6 + 0.4 * sin(t * 0.37 + origin.x * 0.013 + origin.z * 0.009);
	float sway = 0.5 + 0.6 * sin(t * wind_speed + phase) + 0.25 * sin(t * wind_speed * 2.3 + phase * 1.9 + origin.x * 0.7);
	vec2 off = d * sway * gust * wind_strength * w;              // Weltraum-Versatz (m)
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(off.x, 0.0, off.y);
}

void fragment() {
	ALBEDO = mix(COLOR.rgb * season_tint, vec3(0.80, 0.84, 0.90), snow_cover * 0.85);
	ROUGHNESS = 0.9;
}
