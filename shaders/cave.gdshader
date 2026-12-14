shader_type spatial;
// T418: Hoehleninnenraum. Nur Lichter mit Ebene 2 in der Maske wirken (Sonne und Mond schliessen sie aus, CaveWorld setzt das), Umgebungslicht und Nebel
// gibt es hier nicht: ohne Fackel ist es schwarz, mit Fackel hell im Umkreis des Lichts.
render_mode ambient_light_disabled, fog_disabled, specular_disabled, cull_disabled, diffuse_lambert;

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 1.0;
	SPECULAR = 0.0;
}
