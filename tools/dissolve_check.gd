extends SceneTree

## T165: Gegner loesen sich beim Tod auf. Eigene Szene (Himmel, ebener Boden, keine Bewegung im Bild): Nachtkreatur Variante A und D erlegt.
## Pixelprobe der Wuerfel (Bild gegen das leere Bild, Schatten ausgeblendet): 0,1 s >= 60 Pixel, 0,9 s 0, dazwischen fallend; D dunkler als A;
## 24 Wuerfel 0,08..0,16 m; 2 s nach dem Tod kein Objekt in 2 m; Hieb ins Nichts waehrend des Effekts aendert nichts; der Effekt startet im selben Aufruf
## wie der Treffer. Render 116 (Streifen: Treffer -> 0,2 s -> 0,5 s -> 0,8 s). Den Koop-Teil prueft dissolve_hub_check.
var fails := 0
const BG := Color(0.62, 0.78, 0.95)
var cs: Creatures

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

## Pixel, die sich gegenueber dem leeren Bild aendern; Mittelwert ihrer Helligkeit.
static func diff(img: Image, empty: Image) -> Array:
	var n := 0
	var lum := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			var q := empty.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.1:
				n += 1
				lum += p.get_luminance()
	return [n, lum / maxf(n, 1.0)]

func set_shadows(on: bool) -> void:
	for e in cs.fx:
		if e["shadow"] != null:
			(e["shadow"] as Node3D).visible = on

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.6
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	scene.add_child(sun)
	sun.look_at_from_position(Vector3(1, 3, 2), Vector3.ZERO)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.45, 0.52, 0.30)
	ground.material_override = gm
	scene.add_child(ground)
	var cam := Camera3D.new()
	cam.fov = 50.0
	scene.add_child(cam)
	cam.current = true
	cam.look_at_from_position(Vector3(0, 1.7, 4.5), Vector3(0, 0.9, 0))
	cs = Creatures.new()
	scene.add_child(cs)
	cs.set_process(false)
	for v in [0, 3]:
		cs.list.append({"home": Vector3.ZERO, "pos": Vector3(500, -50, 0), "yaw": 0.0, "state": &"dead", "t": 0.0, "cd": 0.0, "hp": 1.0, "rng": RandomNumberGenerator.new(),
			"respawn": 1e9, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "var": v})
	cs._rebuild()
	var empty: Image = await shot()
	var res := {}
	var strip := []
	for idx in 2:
		var cr: Dictionary = cs.list[idx]
		cr["pos"] = Vector3.ZERO
		cr["state"] = &"rest"
		cr["yaw"] = PI * 0.5   # zur Kamera
		cr["hp"] = 1.0
		cr["respawn"] = 0.0
		cs._sync()
		var alive: Image = await shot()
		var n_fx0 := cs.fx.size()
		var killed := cs.hit(idx, 3.0, Vector3(0, 0, 3))
		var same_call: bool = killed and cs.fx.size() == n_fx0 + 1 and cs.list[idx]["state"] == &"dead"
		var e: Dictionary = cs.fx[-1]
		var sizes: Array = e["parts"].map(func(p): return p["s"])
		var counts := []
		var lum01 := 0.0
		var imgs := {0.0: alive}
		for k in range(1, 10):
			cs.fx_step(0.1)
			set_shadows(false)
			var im: Image = await shot()
			var d := diff(im, empty)
			counts.append(d[0])
			if k == 1:
				lum01 = d[1]
			set_shadows(true)
			if k in [2, 5, 8] and idx == 0:
				imgs[k / 10.0] = await shot()
		var mono := true
		for k in range(1, counts.size()):
			mono = mono and counts[k] <= counts[k - 1]
		res[idx] = {"counts": counts, "lum": lum01}
		print("METRIC variante %s: Effekt im selben Aufruf %s, %d Wuerfel %.2f..%.2f m, Wuerfelpixel je 0,1 s %s, mittlere Helligkeit bei 0,1 s %.3f" % ["A" if idx == 0 else "D", str(same_call), sizes.size(), sizes.min(), sizes.max(), str(counts), lum01])
		check("T165 Variante %s: Tod und Effekt im selben Aufruf wie der Treffer, 24 Wuerfel 0,08..0,16 m" % ("A" if idx == 0 else "D"), same_call and sizes.size() == 24 and sizes.min() >= 0.08 and sizes.max() <= 0.16, "")
		check("T165 Variante %s: 0,1 s nach dem Tod >= 60 Wuerfelpixel, 0,9 s 0, dazwischen fallend" % ("A" if idx == 0 else "D"), counts[0] >= 60 and counts[8] == 0 and mono, str(counts))
		# Hieb ins Nichts waehrend des Effekts
		if idx == 0:
			var hp_before: float = float(cr["hp"])
			for e2 in cs.fx:
				e2["t"] = 0.3
			var hit_i := cs.player_strike(Vector3(0, 1.0, 1.5), Vector3(0, 0, -1), 2)
			check("T165 Gegenprobe: Hieb in den Effekt trifft nichts (Kreatur ist tot)", hit_i == -1 and float(cr["hp"]) == hp_before and cr["state"] == &"dead", "%d" % hit_i)
			strip = [imgs[0.0], imgs[0.2], imgs[0.5], imgs[0.8]]
		# 2 s nach dem Tod: nichts mehr
		for e3 in cs.fx:
			e3["t"] = 0.9
		cs.fx_step(1.1)
		await frames(2)
		var left := cs.fx_objects_near(Vector3.ZERO, 2.0)
		check("T165 Variante %s: 2 s nach dem Tod kein Objekt in 2 m (Wuerfel nach 0,8 s, Schatten nach 1,5 s entfernt)" % ("A" if idx == 0 else "D"), left == 0 and cs.fx.is_empty(), "%d" % left)
		cr["pos"] = Vector3(500, -50, 0)
	print("METRIC farbe: Wuerfel Variante A Helligkeit %.3f, Variante D %.3f" % [res[0]["lum"], res[1]["lum"]])
	check("T165 Farbe der Variante: D deutlich dunkler als A (Helligkeit < 60 %)", res[1]["lum"] < res[0]["lum"] * 0.6, "%.3f / %.3f" % [res[0]["lum"], res[1]["lum"]])
	var W := 1280
	var H := 720
	var out := Image.create(W, H / 2, false, Image.FORMAT_RGB8)
	for k in 4:
		var im2: Image = (strip[k] as Image).duplicate()
		im2.convert(Image.FORMAT_RGB8)
		im2 = im2.get_region(Rect2i(W / 2 - 256, 60, 512, 600))
		im2.resize(W / 4, H / 2, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(im2, Rect2i(0, 0, W / 4, H / 2), Vector2i(k * W / 4, 0))
	out.save_png(ProjectSettings.globalize_path("res://renders/116_tod_aufloesen.png"))
	print("INFO Render renders/116_tod_aufloesen.png (Treffer -> 0,2 s -> 0,5 s -> 0,8 s, Variante A)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
