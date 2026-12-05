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
uniform float time_override = -1.0;                       // >= 0: feste Zeit (Render/Tests)
uniform vec3 season_tint = vec3(1.0);                    // T47: Jahreszeit-Toenung der Halme
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;   // T46/T48: Halme werden frostig (Spitzen zuerst, Fuss bleibt etwas gruen)
// T251: Tageshelligkeit (TimeOfDay.daylight, gesetzt in Weather._apply), 1 = Tag wie bisher. Nachts faengt der duenne, nach oben
// weisende Halm Himmelslicht und Mond ungefiltert und glaenzt im Gegenlicht (Spiegelanteil zum tiefen Mond). Wie bei den Silhouetten
// (T205) blendet `light` stetig in den Nachtwert: Gruen-Albedo und Glanz werden gedaempft, die Schneefarbe NICHT (sie wird danach gemischt).
uniform float light : hint_range(0.0, 1.0) = 1.0;
const float NIGHT_ALBEDO = 0.22;    // Anteil der Gruen-Albedo bei light = 0 (gemessen: Halm/Untergrund im Gegenlicht bis 3,4 alt)
const float NIGHT_SPECULAR = 0.1;   // Anteil des Glanzes (Standard 0,5) bei light = 0

varying float v_h;   // T48: Halmhoehe 0 (Fuss) .. 1 (Spitze)

void vertex() {
	v_h = clamp(VERTEX.y / blade_height, 0.0, 1.0);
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
	vec3 col = COLOR.rgb * season_tint * mix(NIGHT_ALBEDO, 1.0, light);
	float spec = 0.5 * mix(NIGHT_SPECULAR, 1.0, light);
	if (snow_cover > 0.001) {
		// T48: Frost: Spitzen weiss mit blauem Hauch, am Fuss bleibt Gruen durchscheinen
		float frost = clamp(snow_cover * mix(0.55, 1.05, v_h), 0.0, 1.0);
		col = mix(col, vec3(0.84, 0.89, 0.96), frost * 0.9);
		spec = mix(spec, 0.5, frost * 0.9);   // T251: Schnee behaelt seinen Glanz
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
	SPECULAR = spec;
}
