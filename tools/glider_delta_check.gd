extends SceneTree

## T170: Deltafluegel. Eigene Szene (einfarbiger Hintergrund): Masse aus der Laufzeit (Spannweite 3,2, Laenge 2,4), Aufsicht orthografisch senkrecht von oben:
## Breite bei 25 / 75 / 95 % der Fluegellaenge (vom Heck zur Spitze gemessen) gegen die groesste Spannweite; Woelbung: Helligkeitsstufen auf dem Segel mit
## EINER Segelfarbe (nur Licht und Flaechenneigung); Unterseite: Segelflaeche von unten gleich gross (kein Loch). Danach in der echten Welt: im Flug mit Kurve
## rollt der Drachen (12 Grad), Kiel in Flugrichtung, ohne Kurve gerade. Render 122 (Aufsicht, Schraegansicht, im Flug mit Kurve).
var fails := 0
const BG := Color(0.62, 0.78, 0.95)
const PPM := 150.0   ## Aufsicht: Pixel je Meter (orthografisch, 720 px = 4,8 m)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

static func is_bg(c: Color) -> bool:
	return absf(c.r - BG.r) + absf(c.g - BG.g) + absf(c.b - BG.b) < 0.06

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

## Breite (m) der Silhouette in der Bildzeile zu Welt-z (Aufsicht: Bildzeile = W/2-Zeile + z * PPM).
func width_at(img: Image, z: float) -> float:
	var y := int(img.get_height() / 2.0 + z * PPM)
	var x0 := -1
	var x1 := -1
	for x in img.get_width():
		if not is_bg(img.get_pixel(x, y)):
			if x0 < 0:
				x0 = x
			x1 = x
	return (x1 - x0 + 1) / PPM if x0 >= 0 else 0.0

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.35
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.0
	scene.add_child(sun)
	sun.look_at_from_position(Vector3(2.5, 3.0, 0.8), Vector3.ZERO)
	var model: Node3D = Glider.build_model()
	scene.add_child(model)
	var sail: MeshInstance3D = model.get_node("Sail")
	# --- Masse aus der Laufzeit ---
	var ab: AABB = sail.mesh.get_aabb()
	var span := ab.size.x
	var length := ab.size.z
	print("METRIC masse: Spannweite %.2f m, Laenge (Nase bis Kielende/Flosse) %.2f m" % [span, length])
	check("T170 Spannweite 3,2 m +-0,1, Fluegellaenge 2,4 m +-0,1 (aus der Laufzeit)", absf(span - 3.2) <= 0.1 and absf(length - 2.4) <= 0.1, "%.2f / %.2f" % [span, length])
	# --- Aufsicht ---
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 720.0 / PPM
	scene.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(0, 6, 0), Vector3.ZERO, Vector3.FORWARD)   # Bild oben = -Z (Nase), unten = Heck
	var top: Image = await shot()
	var z_nose := -length * 0.5
	var z_rear := length * 0.5
	var wmax := 0.0
	for k in 200:
		wmax = maxf(wmax, width_at(top, lerpf(z_nose, z_rear, k / 199.0)))
	var rows := {}
	for f in [0.25, 0.75, 0.95]:
		rows[f] = width_at(top, z_rear - f * length)
	print("METRIC aufsicht: groesste Spannweite %.2f m; Breite bei 25 %% %.2f m (%.0f %%), bei 75 %% %.2f m (%.0f %%), bei 95 %% %.2f m (%.0f %%) der Laenge vom Heck" % [wmax, rows[0.25], rows[0.25] / wmax * 100.0, rows[0.75], rows[0.75] / wmax * 100.0, rows[0.95], rows[0.95] / wmax * 100.0])
	check("T170 Dreieck in der Aufsicht: 25 %% >= 90 %%, 75 %% <= 55 %%, 95 %% <= 20 %% der groessten Spannweite", rows[0.25] / wmax >= 0.90 and rows[0.75] / wmax <= 0.55 and rows[0.95] / wmax <= 0.20,
		"%.0f / %.0f / %.0f %%" % [rows[0.25] / wmax * 100.0, rows[0.75] / wmax * 100.0, rows[0.95] / wmax * 100.0])
	# --- Woelbung: eine Segelfarbe, Helligkeitsstufen nur aus Licht und Neigung ---
	var mat: StandardMaterial3D = sail.material_override
	mat.vertex_color_use_as_albedo = false
	mat.albedo_color = Color(0.85, 0.80, 0.70)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 40.0
	cam.look_at_from_position(Vector3(1.2, 5.0, 2.5), Vector3(0, 0, 0))
	var flat: Image = await shot()
	var hist := {}
	var n_sail := 0
	for y in flat.get_height():
		for x in flat.get_width():
			var c := flat.get_pixel(x, y)
			if is_bg(c) or c.r < 0.25:   # Hintergrund und dunkles Holz zaehlen nicht
				continue
			var b := int(c.get_luminance() / 0.03)
			hist[b] = int(hist.get(b, 0)) + 1
			n_sail += 1
	var levels := []
	for b in hist:
		if hist[b] >= n_sail * 0.04:
			levels.append(snappedf(b * 0.03, 0.01))
	levels.sort()
	print("METRIC woelbung (eine Segelfarbe): %d Segelpixel, Helligkeitsstufen mit >= 4 %% der Flaeche: %s" % [n_sail, str(levels)])
	check("T170 Segel nicht flach: mindestens drei Helligkeitsstufen bei einer Segelfarbe (zwei Knickkanten je Seite)", levels.size() >= 3, str(levels))
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1, 1, 1)
	# --- Unterseite ---
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.look_at_from_position(Vector3(0, 6, 0), Vector3.ZERO, Vector3.FORWARD)
	var top2: Image = await shot()
	cam.look_at_from_position(Vector3(0, -6, 0), Vector3.ZERO, Vector3.FORWARD)
	var bottom: Image = await shot()
	var ct := 0
	var cb := 0
	for y in top2.get_height():
		for x in top2.get_width():
			if not is_bg(top2.get_pixel(x, y)):
				ct += 1
			if not is_bg(bottom.get_pixel(x, y)):
				cb += 1
	print("METRIC unterseite: von oben %d Pixel, von unten %d Pixel (%.1f %%)" % [ct, cb, 100.0 * cb / maxf(ct, 1.0)])
	check("T170 kein Durchscheinen von unten: Segel von unten gleich gross sichtbar (>= 98 %)", cb >= ct * 0.98, "%.1f %%" % (100.0 * cb / maxf(ct, 1.0)))
	# --- Render-Teile ---
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 45.0
	cam.look_at_from_position(Vector3(3.2, 2.2, -3.6), Vector3(0, -0.4, 0))
	var oblique: Image = await shot()
	scene.queue_free()
	await frames(2)
	# --- In der Welt: Flug mit Kurve ---
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	await ToolGuard.await_world(self, w)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 15.0
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	w.player.position.y += 120.0
	w.inventory.items[Glider.ITEM] = 1
	w.player.start_glide()
	var g: Glider = w.glider
	for k in 60:   # 1 s geradeaus
		w.player.step(1.0 / 60.0, Vector2(0, 0), false, false)
		g._process(1.0 / 60.0)
	var roll0 := rad_to_deg(g._flight.rotation.z)
	for k in 120:   # 2 s Rechtskurve (D)
		w.player.step(1.0 / 60.0, Vector2(1, 0), false, false)
		g._process(1.0 / 60.0)
	var roll1 := rad_to_deg(g._flight.rotation.z)
	var keel := -g._flight.global_transform.basis.z
	var fly := Vector2(-sin(w.player.glide_heading), -cos(w.player.glide_heading))
	var kdev := rad_to_deg(absf(Vector2(keel.x, keel.z).normalized().angle_to(fly)))
	print("METRIC flug: geradeaus Rollwinkel %.1f Grad, in der Kurve %.1f Grad (Grenze 12 + 2 Federn), Kiel %.1f Grad neben der Flugrichtung, Modell sichtbar %s" % [roll0, roll1, kdev, str(g._flight.visible)])
	check("T170 im Flug: Drachen sichtbar, geradeaus kaum Rollen (<= 2 Grad Federn), in der Kurve 10..14 Grad zur Kurvenseite, Kiel in Flugrichtung (< 2 Grad)", g._flight.visible and absf(roll0) <= 2.5 and roll1 <= -9.5 and roll1 >= -14.5 and kdev < 2.0, "%.1f / %.1f / %.1f" % [roll0, roll1, kdev])
	# Kamera fuer das Bild: seitlich hinter dem Spieler
	var cam2: Camera3D = w.player.camera
	var pp: Vector3 = w.player.global_position
	var back := Vector3(sin(w.player.glide_heading), 0, cos(w.player.glide_heading))
	cam2.global_position = pp + back * 6.0 + Vector3(2.5, 3.0, 0)
	cam2.look_at(pp + Vector3(0, 2.0, 0))
	w._hud_layer.visible = false
	await frames(6)
	var flight: Image = root.get_viewport().get_texture().get_image()
	var out := Image.create(1280, 320, false, Image.FORMAT_RGB8)
	var parts := [top, oblique, flight]
	for k in 3:
		var im: Image = (parts[k] as Image).duplicate()
		im.convert(Image.FORMAT_RGB8)
		im = im.get_region(Rect2i((im.get_width() - 960) / 2, 0, 960, 720)) if im.get_width() >= 960 else im
		im.resize(426, 320, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(im, Rect2i(0, 0, 426, 320), Vector2i(k * 427, 0))
	out.save_png(ProjectSettings.globalize_path("res://renders/122_drache_delta.png"))
	print("INFO Render renders/122_drache_delta.png (Aufsicht, Schraegansicht, im Flug mit Rechtskurve)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
