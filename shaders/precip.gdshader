shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
// T46: Regen (senkrechte Striche) und Schnee (kleine Flocken), ohne Simulation. Jede Instanz hat eine feste Zufallsposition
// in einem Quader um die Kamera, die mit der Zeit nach unten laeuft und im Quader umbricht (Position in der Welt feststehend).
// Sichtbare Zahl steuert visible_instance_count. Transparenz per Alpha-Hash (opake Pipeline).

uniform bool rain = true;
uniform float t = 0.0;
uniform float light : hint_range(0.0, 1.0) = 1.0;
uniform float alpha_scale : hint_range(0.0, 1.0) = 1.0;   // Diagnose: 0 = Teilchen werden verarbeitet, aber nicht sichtbar
uniform vec3 box = vec3(36.0, 22.0, 36.0);
uniform float snow_fall = 0.9;        // m/s (T63; Weather.SNOW_FALL)
uniform vec2 wind = vec2(2.0, 1.0);   // m/s horizontale Abdrift

// T53: Abdeckungskarte (Hoehe der obersten Dach-/Fensterflaeche je Zelle); Teilchen darunter werden nicht gezeichnet.
uniform sampler2D cover : filter_nearest, repeat_disable;
uniform vec2 cover_origin = vec2(1e9);
uniform float cover_size = 40.0;

varying float vfade;

float h1(float n) { return fract(sin(n * 12.9898) * 43758.5453); }

void vertex() {
	float id = float(INSTANCE_ID);
	vec3 r = vec3(h1(id + 0.1), h1(id * 1.7 + 3.3), h1(id * 2.9 + 8.1));
	float fall = rain ? 14.0 : snow_fall;
	vec3 vel = vec3(wind.x * (rain ? 0.4 : 1.0), -fall, wind.y * (rain ? 0.4 : 1.0));
	if (!rain) {
		vel.x += sin(t * 0.8 + id) * 0.5;
		vel.z += cos(t * 0.7 + id * 1.3) * 0.5;
	}
	vec3 cam = CAMERA_POSITION_WORLD;
	vec3 p = mod(r * box + vel * t - cam, box) - box * 0.5 + cam;
	vec3 view = normalize(cam - p);
	vec3 wv;
	if (rain) {
		vec3 a = normalize(-vel);                           // Strichrichtung (entgegen der Fallrichtung)
		vec3 right = normalize(cross(a, view));
		wv = p + a * VERTEX.y * 0.7 + right * VERTEX.x * 0.014;
	} else {
		vec3 right = normalize(cross(vec3(0, 1, 0), view));
		vec3 up = cross(view, right);
		wv = p + (right * VERTEX.x + up * VERTEX.y) * (0.035 + 0.03 * r.x);
	}
	float edge = length(p - cam) / (box.x * 0.5);
	vfade = 1.0 - smoothstep(0.75, 1.0, edge);
	vfade *= smoothstep(0.4, 1.2, length(p - cam));          // nicht direkt vor der Linse
	vec2 cuv = (p.xz - cover_origin) / cover_size;
	if (cuv.x >= 0.0 && cuv.y >= 0.0 && cuv.x < 1.0 && cuv.y < 1.0 && p.y < textureLod(cover, cuv, 0.0).r) {
		vfade = 0.0;
	}
	POSITION = PROJECTION_MATRIX * VIEW_MATRIX * vec4(wv, 1.0);
}

void fragment() {
	vec3 c = rain ? vec3(0.72, 0.78, 0.88) : vec3(0.97, 0.98, 1.0);
	ALBEDO = c * (0.25 + 0.75 * light);
	ALPHA = (rain ? 0.45 : 0.85) * vfade * alpha_scale;
	ALPHA_HASH_SCALE = 1.0;   // gerasterte Transparenz in der opaken Pipeline (Alpha-Blending hellte im Test das ganze Bild auf)
}
