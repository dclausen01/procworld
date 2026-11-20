extends SceneTree

## T51: Wolken in der echten Szene (Xvfb/Vulkan). Zug (Verschiebung zwischen zwei Bildern, bei dreifachem Wind mindestens doppelt so weit),
## Deckung je Wetter (Himmelsbereich), Kosten (Bildzeit). Schreibt renders/35_clouds_clear.png und 35_clouds_rain.png.
## Aufruf ueber tools/cloud_check.sh.
var fails := 0

## Wolken-Shader vor T51 (Kostenvergleich)
const OLD_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled;
// T46: Wolkenebene (ein Quad weit ueber der Kamera). Rauschen (4 Oktaven), Deckung `coverage` verschiebt die Schwelle,
// Rand zum Horizont blendet aus. Kein Licht: Farbe aus `brightness` (Tageslicht, im Regen dunkler).

uniform float coverage : hint_range(0.0, 1.0) = 0.0;
uniform float brightness : hint_range(0.0, 1.0) = 1.0;
uniform float drift = 0.0;   // Verschiebung in m (aus der Spielzeit, damit stehende Zeit = stehende Wolken)

varying vec3 wpos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1, 0)), f.x), mix(hash21(i + vec2(0, 1)), hash21(i + vec2(1, 1)), f.x), f.y);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = (wpos.xz + vec2(drift, drift * 0.3)) * 0.0011;
	float n = 0.55 * vnoise(p) + 0.28 * vnoise(p * 2.3 + 7.0) + 0.12 * vnoise(p * 5.1 + 19.0) + 0.05 * vnoise(p * 11.0 + 3.0);
	float thr = mix(1.0, 0.25, coverage);
	float a = smoothstep(thr, thr + 0.22, n);
	// Draufsicht-Tiefe: dichtere Stellen dunkler (Unterseite)
	float dens = smoothstep(thr, thr + 0.5, n);
	vec3 base = mix(vec3(0.92, 0.94, 0.97), vec3(0.50, 0.53, 0.58), dens * (0.4 + 0.6 * coverage));
	// zum Horizont ausblenden (flacher Blick): Weite relativ zur Kamera
	float dist = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
	a *= 1.0 - smoothstep(4500.0, 7000.0, dist);
	ALBEDO = base * brightness;
	ALPHA = a * 0.96;
}
"""

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func median_frame_ms(n: int) -> float:
	var ts := []
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		ts.append(float(now - last) / 1000.0)
		last = now
	ts.sort()
	return ts[n / 2]

## Anteil Pixel in r, die sich zwischen Bild mit und ohne Wolken unterscheiden (Himmel: dort liegt nur die Wolkenebene dazwischen).
func cloud_frac(on: Image, off: Image, r: Rect2i) -> float:
	var n := 0
	var tot := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			tot += 1
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
				n += 1
	return float(n) / float(tot)

## Kleinbild (Grauwerte, 160 x 90) fuer die Verschiebungssuche.
func small(img: Image) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for y in 90:
		for x in 160:
			var c := img.get_pixel(x * 8 + 4, y * 8 + 4)
			out.append(0.3 * c.r + 0.59 * c.g + 0.11 * c.b)
	return out

## Verschiebung in Pixeln (Betrag, Grundraster 8 px) mit kleinster mittlerer Abweichung zwischen a und b, Suche nur horizontal.
func shift_px(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var best := 1e9
	var best_s := 0
	for s in range(-70, 71):
		var sum := 0.0
		var n := 0
		for y in range(0, 90, 2):
			for x in range(maxi(0, -s), mini(160, 160 - s)):
				sum += absf(a[y * 160 + x] - b[y * 160 + x + s])
				n += 1
		var m := sum / float(maxi(n, 1))
		if m < best:
			best = m
			best_s = s
	return absf(float(best_s)) * 8.0

## Nur die Wolkenschicht als Kleinbild: Bild mit minus Bild ohne Wolkenebene (Sonne, Himmel und Gelaende heben sich auf).
func layer(wt: Weather) -> PackedFloat32Array:
	wt._cloud_mi.visible = true
	var on := await shot()
	wt._cloud_mi.visible = false
	var off := await shot()
	wt._cloud_mi.visible = true
	var out := PackedFloat32Array()
	for y in 90:
		for x in 160:
			var a := on.get_pixel(x * 8 + 4, y * 8 + 4)
			var b := off.get_pixel(x * 8 + 4, y * 8 + 4)
			out.append(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b))
	return out

func set_cloud(wt: Weather, c: float) -> void:
	wt.force(&"clear")
	wt.forced["cloud"] = c
	wt._set_state(wt.forced)
	wt._apply()

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	var wt: Weather = w.weather
	var player: PlayerController = w.player
	wt.set_process(false)   # Zustand setzen wir selbst (force + _apply), sonst ueberschreibt _process jede Sichtbarkeitsumschaltung
	# offene Wiese: Zenitblick ohne nahe Felswand
	var f: HeightField = w.terrain
	var best := Vector2.ZERO
	var best_rel := 1e9
	for oz in range(-300, 301, 30):
		for ox in range(-300, 301, 30):
			var h0 := f.height_at(ox, oz)
			if h0 < f.water_level + 4.0 or h0 > 70.0:
				continue
			var hi := -1e9
			for qz in range(-150, 151, 30):
				for qx in range(-150, 151, 30):
					hi = maxf(hi, f.height_at(ox + qx, oz + qz))
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(s["pos"].x - ox, s["pos"].z - oz).length() < 30.0:
					near_ruin = true
			if hi - h0 < best_rel and not near_ruin:
				best_rel = hi - h0
				best = Vector2(ox, oz)
	player.place_at(best.x, best.y)
	check("T51 offener Standort", best_rel < 60.0, "Standort %s, hoechstes Gelaende im Umkreis +%.0f m" % [str(best), best_rel])
	w.builder.active = false
	print("INFO T51 Kamera ", player.camera.global_position, " aktiv ", player.camera.current, " Pitch ", player.camera.rotation)
	var yaw := -atan2(Weather.CLOUD_DIR.y, Weather.CLOUD_DIR.x)   # Bildrichtung rechts = Zugrichtung
	# Zug: Blick zum Zenit, Wolkenebene fuellt das Bild (ca. 1,4 m je Pixel)
	player.yaw = yaw
	player.pitch = 1.5
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	set_cloud(wt, 0.55)
	var shifts := {}
	for wv in [0.1, 0.3]:
		wt.force_wind(wv)
		wt.cloud_offset = Vector2.ZERO
		wt._apply()
		var a := await layer(wt)
		wt.advance_clouds(6.0)
		wt._apply()
		var b := await layer(wt)
		shifts[wv] = shift_px(a, b)
	var meters_per_px := 998.0 / 720.0
	check("T51 Zug messbar (Wind 0,1, 6 s)", shifts[0.1] >= 16.0, "%.0f px = %.0f m" % [shifts[0.1], shifts[0.1] * meters_per_px])
	check("T51 dreifacher Wind mindestens doppelt so weit", shifts[0.3] >= 2.0 * shifts[0.1] and shifts[0.3] > 0.0, "%.0f px gegen %.0f px (Faktor %.2f)" % [shifts[0.3], shifts[0.1], shifts[0.3] / maxf(shifts[0.1], 1.0)])
	wt.force_wind(0.3)
	wt.cloud_offset = Vector2.ZERO
	wt._apply()
	var a20 := await layer(wt)
	wt.advance_clouds(20.0)
	wt._apply()
	var b20 := await layer(wt)
	var s20 := shift_px(a20, b20)
	check("T51 Zug in 20 s (Wind 0,3)", s20 >= 100.0, "%.0f px = %.0f m (Soll %.0f m)" % [s20, s20 * meters_per_px, (Weather.CLOUD_SPEED_MIN + Weather.CLOUD_SPEED_WIND * 0.3) * 20.0])
	# Deckung im Himmelsbereich (oberes Bilddrittel), Wolken an gegen aus
	player.pitch = 0.9
	player.camera.rotation.x = player.pitch
	var sky := Rect2i(0, 0, 1280, 260)
	var cov := {}
	for st in [&"clear", &"overcast", &"rain", &"snow"]:
		wt.force(st, 1.0)
		wt.force_wind(0.3)
		wt.show_precip = false
		wt._apply()
		await frames(8)
		wt._cloud_mi.visible = true
		var on := await shot()
		wt._cloud_mi.visible = false
		var off := await shot()
		wt._cloud_mi.visible = wt.cloud > 0.02
		await frames(2)
		cov[st] = cloud_frac(on, off, sky)
		if st == &"clear" or st == &"rain":
			wt.show_precip = true
			wt._apply()
			await frames(4)
			on = await shot()
			on.save_png("res://renders/35_clouds_%s.png" % st)
	check("T51 klar: Deckung unter 25 %", cov[&"clear"] < 0.25, "%.1f %%" % (cov[&"clear"] * 100.0))
	check("T51 Regen: Deckung ueber 60 %", cov[&"rain"] > 0.60, "%.1f %%" % (cov[&"rain"] * 100.0))
	check("T51 Schnee: Deckung ueber 60 %", cov[&"snow"] > 0.60, "%.1f %%" % (cov[&"snow"] * 100.0))
	print("INFO T51 Deckung klar %.1f / bedeckt %.1f / Regen %.1f / Schnee %.1f %%" % [cov[&"clear"] * 100.0, cov[&"overcast"] * 100.0, cov[&"rain"] * 100.0, cov[&"snow"] * 100.0])
	# Kosten: Bildzeit mit dem neuen Wolken-Shader gegen den Shader vor T51 (gleiche Ebene, gleicher Zustand), abwechselnd, 3 Laeufe
	wt.force(&"rain", 1.0)
	wt.show_precip = false
	wt._apply()
	var old_shader := Shader.new()
	old_shader.code = OLD_SHADER
	var old_mat := ShaderMaterial.new()
	old_mat.shader = old_shader
	old_mat.set_shader_parameter("coverage", wt.cloud)
	old_mat.set_shader_parameter("brightness", 0.8)
	var new_mat: ShaderMaterial = wt._cloud_mat
	var ms := {"neu": [], "alt": []}
	for run in 3:
		for which in ["neu", "alt"]:
			wt._cloud_mi.material_override = new_mat if which == "neu" else old_mat
			await frames(4)
			(ms[which] as Array).append(await median_frame_ms(15))
	var m_new: float = (ms["neu"] as Array).min()
	var m_old: float = (ms["alt"] as Array).min()
	check("T51 Kosten: hoechstens +5 % Bildzeit gegen vorher", m_new <= m_old * 1.05, "%.2f ms neu, %.2f ms alt (%+.1f %%)" % [m_new, m_old, (m_new / m_old - 1.0) * 100.0])
	print("CLOUD-CHECK ", "ROT" if fails > 0 else "GRUEN")
	quit(1 if fails > 0 else 0)
