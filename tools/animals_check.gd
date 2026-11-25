extends SceneTree

## T168: Tiere und Gegner detaillierter (nur Kaestchen). Je Tier ein Bild aus 3/4-Ansicht, 8 m, vor einfarbigem Hintergrund (eigene Szene): sichtbare Pixel,
## Breite und Hoehe der Silhouette. Dazu die Bildzeit in der echten Spielszene (Seed 1337, feste Kamera mit Herde und Wild im Bild, Mittel ueber 150 Bilder
## nach 30 Bildern Anlauf). Mit ANIM_OUT/ANIM_PNG_DIR schreibt es Zahlen und Bilder (Lauf auf dem alten Stand), mit ANIM_BEFORE/ANIM_BEFORE_PNG_DIR vergleicht es:
## Pony und Reh >= 15 % mehr Pixel, Breite <= +10 %; Bildzeit <= +10 %. Renders 120 (Pony, Reh, Hase) und 121 (fuenf Gegner), je alt (oben) / neu (unten).
var fails := 0
const BG := Color(0.62, 0.78, 0.95)
const ANIMALS := ["pony", "reh", "hase"]
const ENEMIES := ["nacht", "laeufer", "waechter", "wolf", "riese"]

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _vc_mat(tint: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.albedo_color = tint
	m.roughness = 0.9
	return m

## Modell eines Tiers als Knoten (Fusspunkt im Ursprung, Blick nach -Z) und seine ungefaehre Hoehe (fuer die Kamera).
func model(kind: String) -> Array:
	var n := Node3D.new()
	var h := 1.5
	match kind:
		"pony":
			var b := MeshInstance3D.new()
			b.mesh = Ponies._body_mesh()
			b.material_override = _vc_mat(Color(0.62, 0.45, 0.30))
			n.add_child(b)
			var hd := MeshInstance3D.new()
			hd.mesh = Ponies._head_mesh()
			hd.position = Ponies.HEAD_PIVOT
			hd.material_override = b.material_override
			n.add_child(hd)
			h = 1.6
		"reh", "hase":
			var m := MeshInstance3D.new()
			m.mesh = Wildlife._mesh_for(&"deer" if kind == "reh" else &"hare")
			n.add_child(m)
			h = 1.2 if kind == "reh" else 0.6
		_:
			var k: StringName = {"nacht": &"", "laeufer": &"runner", "waechter": &"guard", "wolf": &"wolf", "riese": &"giant"}[kind]
			var mi := MeshInstance3D.new()
			mi.mesh = Creatures._kind_mesh(k)
			var sc: float = {&"guard": Creatures.G_SCALE, &"giant": Creatures.GI_SCALE}.get(k, 1.0)
			mi.scale = Vector3.ONE * sc
			n.add_child(mi)
			h = {&"": 2.0, &"runner": 1.0, &"guard": 2.4 * Creatures.G_SCALE, &"wolf": 1.1, &"giant": 2.0 * Creatures.GI_SCALE}[k]
	return [n, h]

static func silhouette(img: Image) -> Array:
	var cnt := 0
	var x0 := img.get_width()
	var x1 := -1
	var y0 := img.get_height()
	var y1 := -1
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if absf(c.r - BG.r) + absf(c.g - BG.g) + absf(c.b - BG.b) > 0.08:
				cnt += 1
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	return [cnt, x1 - x0 + 1 if x1 >= 0 else 0, y1 - y0 + 1 if y1 >= 0 else 0]

## Bild je Tier: 3/4 von vorn-seitlich, 8 m (fuer grosse Gegner proportional weiter, gleiche Bildhoehe), Blickhoehe auf halber Hoehe.
func shots() -> Dictionary:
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
	sun.look_at_from_position(Vector3(2, 3, -2), Vector3.ZERO)
	var cam := Camera3D.new()
	cam.fov = 30.0
	scene.add_child(cam)
	cam.current = true
	var out := {}
	for kind in ANIMALS + ENEMIES:
		var mh: Array = model(kind)
		var n: Node3D = mh[0]
		var h: float = mh[1]
		scene.add_child(n)
		var dist := 8.0 * maxf(1.0, h / 2.0)   # grosse Gegner weiter weg (sonst ragen sie aus dem Bild)
		var dir := Vector3(sin(deg_to_rad(45.0)), 0.0, -cos(deg_to_rad(45.0)))   # vorn-seitlich (Tier blickt nach -Z)
		cam.look_at_from_position(dir * dist + Vector3(0, h * 0.5, 0), Vector3(0, h * 0.5, 0))
		await frames(4)
		var img: Image = root.get_viewport().get_texture().get_image()
		var s := silhouette(img)
		out[kind] = {"px": s[0], "w": s[1], "h": s[2], "img": img, "dist": dist}
		n.queue_free()
		await frames(1)
	scene.queue_free()
	await frames(1)
	return out

## Bildzeit in der echten Szene: Seed 1337, Kamera ueber der ersten Herde, Ponys/Wild/Kreaturen laufen weiter. Mittel ueber 150 Bilder.
func frame_time() -> float:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	await ToolGuard.await_world(self, w)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 15.0
	var pp: Vector3 = w.ponies.list[0]["pos"]
	w.player.place_at(pp.x + 9.0, pp.z + 6.0)
	var look := Vector2(pp.x - (pp.x + 9.0), pp.z - (pp.z + 6.0))
	w.player.yaw = atan2(-look.x, -look.y)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = -0.12
	w.player.camera.rotation.x = w.player.pitch
	await frames(30)
	var t0 := Time.get_ticks_usec()
	await frames(150)
	var ms := float(Time.get_ticks_usec() - t0) / 150.0 / 1000.0
	var vis := 0
	for sp in w.wildlife._mm:
		vis += (w.wildlife._mm[sp] as MultiMeshInstance3D).multimesh.instance_count
	print("METRIC bildzeit spielszene %.2f ms je Bild (150 Bilder; %d Wildtiere, %d Ponys, %d Kreaturen in der Welt)" % [ms, vis, w.ponies.list.size(), w.creatures.list.size()])
	w.queue_free()
	await frames(2)
	return ms

static func tri_count(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		t += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return t

func _initialize() -> void:
	Creatures.test_variant = 1
	ToolGuard.watch(self, 900.0)
	await process_frame
	var tris := {"pony": tri_count(Ponies._body_mesh()) + tri_count(Ponies._head_mesh()), "reh": tri_count(Wildlife._mesh_for(&"deer")), "hase": tri_count(Wildlife._mesh_for(&"hare"))}
	for e in ENEMIES:
		var k: StringName = {"nacht": &"", "laeufer": &"runner", "waechter": &"guard", "wolf": &"wolf", "riese": &"giant"}[e]
		tris[e] = tri_count(Creatures._kind_mesh(k))
	var sh: Dictionary = await shots()
	var ms: float = -1.0 if OS.get_environment("ANIM_SHOTS_ONLY") == "1" else await frame_time()
	var res := {"ms": ms, "tris": tris}
	for k in sh:
		res[k] = {"px": sh[k]["px"], "w": sh[k]["w"], "h": sh[k]["h"]}
		print("METRIC %s: %d Pixel, Breite %d px, Hoehe %d px (3/4-Ansicht, %.0f m), %d Dreiecke" % [k, sh[k]["px"], sh[k]["w"], sh[k]["h"], sh[k]["dist"], tris[k]])
	var out_p := OS.get_environment("ANIM_OUT")
	var dir := OS.get_environment("ANIM_PNG_DIR")
	if dir != "":
		for k in sh:
			(sh[k]["img"] as Image).save_png("%s/%s.png" % [dir, k])
	if ms < 0.0:
		quit(0)   # nur Bilder (Zwischenstand beim Bauen)
		return
	if out_p != "":
		var fo := FileAccess.open(out_p, FileAccess.WRITE)
		fo.store_string(JSON.stringify(res))
		fo.close()
		quit(0)
		return
	var bp := OS.get_environment("ANIM_BEFORE")
	var before: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(bp)) if bp != "" and FileAccess.file_exists(bp) else {}
	check("Vorher-Zahlen vom alten Stand gelesen", not before.is_empty(), bp)
	if before.is_empty():
		quit(1)
		return
	for k in ANIMALS + ENEMIES:
		var b0: Dictionary = before[k]
		var gp := float(sh[k]["px"]) / maxf(float(b0["px"]), 1.0) - 1.0
		var gw := float(sh[k]["w"]) / maxf(float(b0["w"]), 1.0) - 1.0
		var gh := float(sh[k]["h"]) / maxf(float(b0["h"]), 1.0) - 1.0
		print("METRIC vergleich %s: Pixel %d -> %d (%+.0f %%), Breite %d -> %d (%+.0f %%), Hoehe %d -> %d (%+.0f %%), Dreiecke %d -> %d" % [k, b0["px"], sh[k]["px"], gp * 100.0, b0["w"], sh[k]["w"], gw * 100.0, b0["h"], sh[k]["h"], gh * 100.0, int(before["tris"][k]), tris[k]])
		if k in ["pony", "reh"]:
			check("T168 %s: >= 15 %% mehr sichtbare Pixel, Breite hoechstens +10 %%" % k, gp >= 0.15 and gw <= 0.10, "%+.0f %% Pixel, %+.0f %% Breite" % [gp * 100.0, gw * 100.0])
	var gms: float = ms / maxf(float(before["ms"]), 0.001) - 1.0
	print("METRIC bildzeit vorher %.2f ms, nachher %.2f ms (%+.1f %%)" % [float(before["ms"]), ms, gms * 100.0])
	check("T168 Bildzeit hoechstens +10 %", gms <= 0.10, "%+.1f %%" % (gms * 100.0))
	# Renders 120/121: oben alt, unten neu
	var bdir := OS.get_environment("ANIM_BEFORE_PNG_DIR")
	for pair in [["120_tiere_neu", ANIMALS], ["121_gegner_details", ENEMIES]]:
		var names: Array = pair[1]
		var cw := 1280 / names.size()
		var outi := Image.create(1280, 720, false, Image.FORMAT_RGB8)
		for ki in names.size():
			for row in 2:
				var im: Image = Image.load_from_file("%s/%s.png" % [bdir, names[ki]]) if row == 0 else (sh[names[ki]]["img"] as Image).duplicate()
				if im == null:
					continue
				im.convert(Image.FORMAT_RGB8)
				var rw := mini(im.get_width(), int(im.get_height() * float(cw) / 360.0))
				im = im.get_region(Rect2i((im.get_width() - rw) / 2, 0, rw, im.get_height()))
				im.resize(cw, 360, Image.INTERPOLATE_BILINEAR)
				outi.blit_rect(im, Rect2i(0, 0, cw, 360), Vector2i(ki * cw, row * 360))
		outi.save_png(ProjectSettings.globalize_path("res://renders/%s.png" % pair[0]))
	print("INFO Renders renders/120_tiere_neu.png (Pony, Reh, Hase), renders/121_gegner_details.png (Nachtkreatur, Steinlaeufer, Waechter, Wolf, Riese); je oben alt, unten neu")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
