shader_type spatial;
// T25: Gelaende ohne Texturen. Basisfarbe kommt aus den Vertex-Farben (Biome, grob je Gitterzelle);
// hier kommen dazu: Farbrauschen (3 Oktaven), Felsfarbe an Steilhaengen mit unruhiger Kante und
// Schichtung, Sand am Wasser mit ungleichmaessiger Grenze.

uniform float water_level = 0.0;
uniform float detail_strength : hint_range(0.0, 1.5) = 0.9;
uniform float sand_height = 2.4;       // mittlere Sandobergrenze ueber dem Wasser (m)
uniform float sand_jitter = 2.0;       // +- Streuung der Grenze (m)
uniform vec3 sand_color = vec3(0.74, 0.68, 0.50);
uniform vec3 rock_color = vec3(0.40, 0.37, 0.34);
uniform float rock_start = 0.30;       // 1 - Normale.y, ab dem Fels beginnt
uniform float snow_cover : hint_range(0.0, 1.0) = 0.0;   // T46: Schneedecke (Weather)
uniform vec3 season_tint = vec3(1.0);                    // T47: Toenung gruener Flaechen (Seasons.veg_tint)
uniform float season_snow_line = 1000.0;                 // T47: Schneegrenze (m); >= 164 = Gelaende wie bisher
uniform float variety = 1.0;           // T85: grobe Farbvariation des Gruens (0 = Vergleichsrender vor T85)
uniform bool snow_legacy = false;      // T80: Schneeformeln vor T80 (Vergleichsrender)
uniform float detail_on = 1.0;         // 0 = nur Vertex-Farbe (Vergleichsrender)

uniform int debug_mode = 0;            // 1 = Felsanteil, 2 = Sandanteil, 3 (T80) = Schnee/Normale.y/Hoehe ueber Wasser (/100) als RGB-Emission (Abnahme-Render)

// T66: gebaute Bodenplatten blenden das Gelaende darueber aus (Grundflaeche xz in clip_rect = (minx, minz, maxx, maxz),
// Oberseite in clip_top). Nur Anzeige; die Hoehenkarte bleibt unveraendert, Abriss stellt das Gelaende wieder her.
const int CLIP_MAX = 128;
uniform int clip_count = 0;
uniform vec4 clip_bounds = vec4(0.0);   // Umriss aller Platten (minx, minz, maxx, maxz): die meisten Fragmente ueberspringen die Schleife
uniform vec4 clip_rect[CLIP_MAX];
uniform float clip_top[CLIP_MAX];

varying vec3 wpos;
varying float above_water;  // Hoehe ueber dem Bezugswasser (Meer oder naher See), aus UV2.x
varying vec3 wnormal;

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
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

vec3 srgb_to_linear(vec3 c) {
	return mix(pow((c + 0.055) / 1.055, vec3(2.4)), c / 12.92, step(c, vec3(0.04045)));
}

void vertex() {
	above_water = UV2.x;
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnormal = normalize((MODEL_NORMAL_MATRIX * NORMAL));
}

void fragment() {
	bool in_clip_area = clip_count > 0 && wpos.x > clip_bounds.x && wpos.x < clip_bounds.z && wpos.z > clip_bounds.y && wpos.z < clip_bounds.w;
	for (int i = 0; in_clip_area && i < clip_count; i++) {
		vec4 r = clip_rect[i];
		if (wpos.x > r.x && wpos.x < r.z && wpos.z > r.y && wpos.z < r.w && wpos.y > clip_top[i]) {
			discard;
		}
	}
	vec3 base = srgb_to_linear(COLOR.rgb);
	vec3 col = base;
	float debug_val = -1.0;
	if (detail_on > 0.5) {
		vec2 p = wpos.xz;
		float n1 = vnoise(p * 1.3);                 // ~0,8 m
		float n2 = vnoise(p * 0.31 + 17.0);         // ~3 m
		float n3 = vnoise(p * 0.07 + 41.0);         // ~14 m
		float n = n1 * 0.4 + n2 * 0.35 + n3 * 0.25;
		float ny = clamp(wnormal.y, -1.0, 1.0);
		float steep = 1.0 - ny;

		// Farbrauschen: Helligkeit +-, leichte Verschiebung ins Gelbliche bei hellen Flecken.
		col = base * (1.0 + (n - 0.5) * detail_strength * 2.4);
		col += vec3(0.020, 0.012, -0.008) * (n2 - 0.5) * detail_strength * 2.0;
		// Feinkorn (20 cm und 7 cm), mit der Entfernung ausgeblendet (sonst Flimmern).
		float fine_fade = 1.0 - smoothstep(25.0, 80.0, length(VERTEX));
		float n0 = vnoise(p * 5.0 + 91.0);
		float sp = vnoise(p * 11.0 + 7.0);  // ~9 cm, weich (harte Zellen sehen nach Bloecken aus)
		col *= 1.0 + ((n0 - 0.5) * 0.55 + (sp - 0.5) * 0.35) * detail_strength * fine_fade;

		// Fels: Schwelle wird vom Rauschen verschoben -> unruhige Kante; Schichtung nach Hoehe.
		float edge = rock_start + (n1 - 0.5) * 0.14 + (n3 - 0.5) * 0.10;
		float rock = smoothstep(edge, edge + 0.12, steep);
		float strata_fade = 1.0 - smoothstep(60.0, 220.0, length(VERTEX));  // in der Ferne Moire
		float strata = 1.0 + 0.14 * sin(wpos.y * 2.4 + n2 * 6.0) * (0.5 + 0.5 * n3) * strata_fade;
		vec3 rc = srgb_to_linear(rock_color) * strata * (0.8 + 0.4 * n1);
		col = mix(col, rc, rock * 0.85);

		// Sand: Obergrenze schwankt mit dem Rauschen; am Wasser nass-dunkel.
		float above = above_water;
		float sand_edge = sand_height + (n1 - 0.5) * sand_jitter + (n3 - 0.5) * sand_jitter;
		float sand = (1.0 - smoothstep(sand_edge - 0.12, sand_edge + 0.12, above)) * (1.0 - rock);
		vec3 sc = srgb_to_linear(sand_color) * (0.9 + 0.2 * n1);
		sc *= mix(0.6, 1.0, smoothstep(-0.2, 0.9, above));
		col = mix(col, sc, sand);
		if (debug_mode == 1) { debug_val = rock; }
		if (debug_mode == 2) { debug_val = sand; }
	}
	else {
		// Altes Verhalten (Vergleichsrender): weicher Strandverlauf, vorher in den Vertex-Farben.
		float beach = clamp((3.0 - above_water) / 4.0, 0.0, 1.0);
		col = mix(base, srgb_to_linear(vec3(0.74, 0.68, 0.50)), beach);
	}
	// T47: gruene Flaechen (Gruen vor Rot/Blau) nehmen die Jahreszeit-Toenung an; Fels und Sand bleiben.
	// T49: im Herbst (Rot-Toenung > 1) greift die Toenung auch auf schwaecher gruene Flaechen; bei Fruehling/Sommer/Winter bleibt der Faktor 10
	float mask_gain = 10.0 + 60.0 * clamp(season_tint.r - 1.0, 0.0, 1.0);
	float veg_mask = clamp((col.g - max(col.r, col.b)) * mask_gain, 0.0, 1.0);
	col *= mix(vec3(1.0), season_tint, veg_mask);
	// T85: grobe Farbvariation ueber 90-200 m: Flecken von etwas waermerem oder kuehlerem Gruen (Mittel ~1, Helligkeit bleibt)
	float cv = vnoise(wpos.xz * 0.008 + 5.0);   // ~125 m; ein Rauschzugriff (Kosten)
	col *= mix(vec3(1.0), mix(vec3(0.89, 0.99, 1.10), vec3(1.11, 1.03, 0.86), smoothstep(0.30, 0.70, cv)), veg_mask * variety);
	// T80: Schnee haftet bis ~54 Grad (Normale.y >= 0,58) zusammenhaengend; nur darueber bleibt Fels frei, mit unruhiger Kante. Uebergaenge breit (Rauschen
	// mit 3-10 m Zellen, weite smoothsteps) statt harter Kanten. `snow_legacy` schaltet die Formeln vor T80 fuer den Vergleichsrender ein.
	float sn_lo = vnoise(wpos.xz * 0.22 + 311.0) * 0.6 + vnoise(wpos.xz * 0.09 + 71.0) * 0.4;   // 4-11 m
	float ny_s = clamp(wnormal.y, 0.0, 1.0);
	float adhere = smoothstep(0.28 + (sn_lo - 0.5) * 0.16, 0.50 + (sn_lo - 0.5) * 0.16, ny_s);   // voll bis ~54 Grad (ny >= 0,58), danach unruhige Kante bis ~78 Grad
	float snow_a = 0.0;
	float snow_b = 0.0;
	if (season_snow_line < 164.0) {
		// Winter: Schnee reicht bis zur gesenkten Schneegrenze (weiche Kante, Rauschen, nicht im Wasser)
		float sn2 = vnoise(wpos.xz * 0.15 + 311.0);
		float lined = smoothstep(season_snow_line - 8.0, season_snow_line + 14.0, wpos.y + (sn2 - 0.5) * 18.0);
		float flat_ = snow_legacy ? smoothstep(0.08, 0.32, ny_s + (sn2 - 0.5) * 0.3) : adhere;
		snow_a = lined * flat_ * 0.92 * smoothstep(0.15, 0.6, above_water);
		col = mix(col, vec3(0.80, 0.84, 0.90), snow_a);
	}
	if (snow_cover > 0.001) {
		// T46: Schnee auf flachem Grund zuerst, hoehere Lagen frueher, Rauschkante; nicht im Wasser/Nassbereich.
		float amt;
		if (snow_legacy) {
			float sn = vnoise(wpos.xz * 0.9 + 133.0) * 0.6 + vnoise(wpos.xz * 0.18 + 71.0) * 0.4;
			float f = clamp(wnormal.y, 0.0, 1.0) * 0.75 + sn * 0.25 + clamp(wpos.y / 400.0, 0.0, 0.1);
			float thr = mix(1.04, 0.35, snow_cover);
			amt = smoothstep(thr, thr + 0.08, f) * smoothstep(0.15, 0.6, above_water);
		} else {
			float f2 = adhere * 0.70 + sn_lo * 0.30 + clamp(wpos.y / 400.0, 0.0, 0.1);
			float thr2 = mix(1.04, 0.35, snow_cover);
			amt = smoothstep(thr2, thr2 + 0.30, f2) * smoothstep(0.15, 0.6, above_water);
		}
		snow_b = amt * 0.96;
		col = mix(col, vec3(0.80, 0.84, 0.90), snow_b);
	}
	ALBEDO = col;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
	if (debug_val >= 0.0) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = vec3(debug_val);
	}
	if (debug_mode == 3) {
		ALBEDO = vec3(0.0);
		SPECULAR = 0.0;
		EMISSION = vec3(1.0 - (1.0 - snow_a) * (1.0 - snow_b), ny_s, clamp(above_water / 100.0, 0.0, 1.0));
	}
}
