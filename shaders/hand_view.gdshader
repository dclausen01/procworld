shader_type spatial;
render_mode cull_back;

// T101: Ansichtsmodell in der Hand. Die Tiefe wird in eine sehr duenne Schicht direkt an der Kamera gedrueckt (Reihenfolge der Modellteile
// untereinander bleibt), damit nahes Gelaende (steile Wand vor der Nase) das Modell nie verdeckt. Beleuchtung und Nebel bleiben unveraendert,
// sie rechnen mit der echten Position (VERTEX).
uniform vec4 albedo_color : source_color = vec4(1.0);
uniform vec3 emission_color : source_color = vec3(0.0);
uniform float emission_energy = 0.0;
uniform float roughness = 0.9;
uniform float depth_squash = 0.001;

void vertex() {
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	// umgekehrte Z-Achse (Forward+): Tiefe 1 = nah. Auf [1 - depth_squash, 1] abbilden.
	float d = clamp(clip.z / clip.w, 0.0, 1.0);
	clip.z = clip.w * (1.0 - depth_squash * (1.0 - d));
	POSITION = clip;
}

void fragment() {
	ALBEDO = albedo_color.rgb;
	ROUGHNESS = roughness;
	EMISSION = emission_color * emission_energy;
}
