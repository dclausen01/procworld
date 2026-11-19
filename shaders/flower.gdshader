shader_type spatial;
render_mode cull_disabled;
// T34: Blumen. Ein Mesh, ein Draw-Call: Stiel/Blattwerk aus Vertexfarbe, Bluetenblaetter aus der Instanzfarbe
// (MultiMesh-Custom-Data). Vertex-Alpha = Blueten-Maske (Mitte 0 = gelbes Herz, Rand 1 = Blattfarbe).

uniform float bloom : hint_range(0.0, 1.0) = 1.0;   // T47: Anteil bluehender Blumen (je Instanz per Hash), 0 = Winter

varying vec3 v_petal;
varying vec3 v_base;
varying float v_mask;

void vertex() {
	v_petal = INSTANCE_CUSTOM.rgb;
	v_base = COLOR.rgb;
	v_mask = COLOR.a;
	if (fract(sin(float(INSTANCE_ID) * 12.9898) * 43758.5453) >= bloom) {
		VERTEX = vec3(0.0);   // Instanz ausgeblendet (Nullflaeche)
	}
}

void fragment() {
	ALBEDO = mix(v_base, v_petal, v_mask);
	ROUGHNESS = 0.85;
}
