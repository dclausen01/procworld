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
// (T205) blendet `day_light` stetig in den Nachtwert: Gruen-Albedo und Glanz werden gedaempft, die Schneefarbe NICHT (sie wird danach gemischt).
uniform float day_light : hint_range(0.0, 1.0) = 1.0;   // T348: hiess `light` (kollidiert mit der Funktion light())
const float NIGHT_ALBEDO = 0.22;    // Anteil der Gruen-Albedo bei day_light = 0 (gemessen: Halm/Untergrund im Gegenlicht bis 3,4 alt)
const float NIGHT_SPECULAR = 0.1;   // Anteil des Glanzes (Standard 0,5) bei day_light = 0

// T348: Zeichnung bei Tag. (1) Jeder Halm bekommt eine feste Helligkeit 1 +- blade_scatter (Seed: Bueschelposition + Halmnummer).
// (2) T256 hat den Sonnenschatten fuer alles aufgehellt (shadow_opacity 0,82); auf dem Gras blieb Sonne/Schatten nur 1,77 statt 2,85.
// Nur die Halme nehmen den Sonnenschatten wieder voll (light() unten). Beides blendet mit `day_light` aus: nachts wie vorher.
uniform float blade_scatter : hint_range(0.0, 0.3) = 0.10;
uniform float sun_shadow_opacity : hint_range(0.01, 1.0) = 0.82;   // Wert der Sonne (Graphics.SHADOW_OPACITY), gesetzt in Weather._apply

varying float v_h;   // T48: Halmhoehe 0 (Fuss) .. 1 (Spitze)
varying flat float v_blade;   // T348: -1 oder +1 je Halm
varying float v_spec;         // T348: SPECULAR fuer light()

void vertex() {
	v_h = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	float t = time_override >= 0.0 ? time_override : TIME;
	vec3 origin = MODEL_MATRIX[3].xyz;
	// T348: 6 Eckpunkte je Halm (Vorder- und Rueckseite, Vegetation._grass_mesh)
	// genau -1 oder +1: gleichverteilt (-1..1) kam im Bild nur auf 6,6 % Streuung (Ziel 8 %), weil Glanz und Umgebung verduennen
	v_blade = step(0.5, fract(sin(dot(origin.xz, vec2(12.9898, 78.233)) + float(VERTEX_ID / 6) * 37.719) * 43758.5453)) * 2.0 - 1.0;
	float w = clamp(VERTEX.y / blade_height, 0.0, 1.0);
	w *= w;
	vec2 d = normalize(wind_dir);
	float phase = dot(origin.xz, d) * 0.12;                      // ~52 m Wellenlaenge, 1,2 rad je 10 m
	float gust = 0.6 + 0.4 * sin(t * 0.37 + origin.x * 0.013 + origin.z * 0.009);
	float sway = 0.5 + 0.6 * sin(t * wind_speed + phase) + 0.25 * sin(t * wind_speed * 2.3 + phase * 1.9 + origin.x * 0.7);
	vec2 off = d * sway * gust * wind_strength * w;              // Weltraum-Versatz (m)
	VERTEX += inverse(mat3(MODEL_MATRIX)) * vec3(off.x, 0.0, off.y);
}

float schlick5(float u) {
	float m = 1.0 - u;
	float m2 = m * m;
	return m2 * m2 * m;
}

// T348: Godots Standardlicht (Lambert + Schlick-GGX) nachgebaut, einzige Aenderung: der Schatten der gerichteten Lichter am Tag.
// tools/grass_day_check.sh vergleicht besonnt und nachts pixelweise gegen den Shader ohne light().
void light() {
	float att = ATTENUATION;
	if (LIGHT_IS_DIRECTIONAL) {
		float full = clamp((ATTENUATION - (1.0 - sun_shadow_opacity)) / sun_shadow_opacity, 0.0, 1.0);   // shadow_opacity herausgerechnet
		att = mix(ATTENUATION, full, day_light);
	}
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	float ndv = max(dot(NORMAL, VIEW), 1e-4);
	vec3 h = normalize(VIEW + LIGHT);
	float ndh = clamp(dot(NORMAL, h), 0.0, 1.0);
	float ldh = clamp(dot(LIGHT, h), 0.0, 1.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * (ndl / PI) * att;   // Lambert: so rechnet ein Shader ohne diffuse_-Angabe (Burley war 11 % zu hell)
	float a = ROUGHNESS * ROUGHNESS;
	float k = a / (1.0 - ndh * ndh + ndh * ndh * a * a);
	float d = k * k / PI;
	float g = 0.5 / max(mix(2.0 * ndl * ndv, ndl + ndv, a), 1e-5);
	float f0 = 0.16 * v_spec * v_spec;
	float f90 = clamp(f0 * 16.5, 0.0, 1.0);
	float f = f0 + (f90 - f0) * schlick5(ldh);
	SPECULAR_LIGHT += LIGHT_COLOR * (ndl * d * f * g) * SPECULAR_AMOUNT * att;
}

void fragment() {
	vec3 col = COLOR.rgb * season_tint * mix(NIGHT_ALBEDO, 1.0, day_light) * (1.0 + v_blade * blade_scatter * day_light);
	float spec = 0.5 * mix(NIGHT_SPECULAR, 1.0, day_light);
	if (snow_cover > 0.001) {
		// T48: Frost: Spitzen weiss mit blauem Hauch, am Fuss bleibt Gruen durchscheinen
		float frost = clamp(snow_cover * mix(0.55, 1.05, v_h), 0.0, 1.0);
		col = mix(col, vec3(0.84, 0.89, 0.96), frost * 0.9);
		spec = mix(spec, 0.5, frost * 0.9);   // T251: Schnee behaelt seinen Glanz
	}
	ALBEDO = col;
	ROUGHNESS = 0.9;
	SPECULAR = spec;
	v_spec = spec;
}
