class_name RenderRound
extends RefCounted

## T255: Vergleichsrender "runde Formen". Stellt die Meshes von Gegnern, Wildtieren, Pony, Baeumen, Bueschen und Felsen
## in einer Reihe auf eine flache Wiese (Mittag, gleiche Kamera) und rendert dazu den Waldblick. Gleiche Serie vor und nach
## einer Formaenderung ergibt ein direkt vergleichbares Bildpaar. Aufruf: `godot ... -- --render <ordner> --only rund [--licht-alt] [--formen-alt]`.

static func run(w: Node, out_dir: String) -> void:
	w.time_of_day.hour = 12.0
	var args := OS.get_cmdline_user_args()
	if args.has("--licht-alt"):
		Graphics.harden(w.env, w.sun)   # T256: Licht vor T256
	if args.has("--formen-alt"):
		Ruins.round_boxes = false   # nur die aufgestellten Reihen; der Wald ist schon gebaut
		Vegetation.round_shapes = false
	var m: Array = w._meadow_shot()
	var cam_p: Vector3 = m[0]
	var look: Vector3 = m[1] - cam_p
	look.y = 0.0
	look = look.normalized()
	var side := look.cross(Vector3.UP).normalized()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	# 1) Gegner
	var foes: Array = []
	for k in [&"base", &"runner", &"guard", &"wolf", &"giant"]:
		foes.append([Creatures._kind_mesh(k), 1.0])
	await _lineup(w, out_dir, "rund_01_gegner", foes, cam_p, look, side, 7.0, 1.45, mat)
	# 2) Wildtiere und Pony (Kopf am Halsansatz)
	var animals: Array = [[Wildlife._mesh_for(&"deer"), 1.0], [Wildlife._mesh_for(&"hare"), 1.6]]
	var pony := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = Ponies._body_mesh()
	body.material_override = mat
	pony.add_child(body)
	var head := MeshInstance3D.new()
	head.mesh = Ponies._head_mesh()
	head.material_override = mat
	head.position = Ponies.HEAD_PIVOT
	pony.add_child(head)
	animals.append([pony, 1.0])
	await _lineup(w, out_dir, "rund_02_tiere", animals, cam_p, look, side, 5.5, 1.4, mat)
	# 3) Pflanzen und Felsen
	var veg: Vegetation = w.vegetation
	var plants: Array = [[veg._tree_mesh(0), 1.0], [veg._tree_mesh(1), 1.0], [veg._bush_mesh(0), 2.0], [veg._bush_mesh(1), 2.0], [veg._rock_mesh(0), 2.0], [veg._rock_mesh(1), 2.0]]
	await _lineup(w, out_dir, "rund_03_pflanzen", plants, cam_p, look, side, 20.0, 4.0, mat)
	# 4) Waldblick (wie 08_forest)
	var f: Array = w._forest_shot()
	w.camera.position = f[1]
	w.camera.look_at(f[0])
	await _shot(w, out_dir, "rund_04_wald")
	# 5) T256: gleicher Blick am Nachmittag (lange Schatten, Licht weich?)
	w.time_of_day.hour = 16.5
	await _shot(w, out_dir, "rund_05_wald_nachmittag")
	# 6/7) Uebersicht und Kueste (README-Bild, docs/preview.png)
	w.time_of_day.hour = 10.5
	w.camera.position = w._overview_position()
	w.camera.look_at(Vector3(0, 40, 0))
	await _shot(w, out_dir, "rund_06_uebersicht")
	var coast: Vector3 = w._coast_point()
	w.camera.position = coast + Vector3(55, 30, 70)
	w.camera.look_at(coast + Vector3(0, 12, 0))
	await _shot(w, out_dir, "rund_07_kueste")

## T341: Bildserie fuer den Formenvergleich: Waldblick und eine Reihe Tiere/Gegner/Pflanzen, Mittag, gleiche Kamera. Schreibt <tag>_wald.png und <tag>_reihe.png.
## Die Funktion nutzt nur Aufrufe, die es auch vor T341 gab (Referenzbilder aus dem Stand b2923 entstehen mit derselben Datei). `--live=<n>`: erst nach dem Aufbau
## auf Stufe n umschalten (World.set_form_style, Test "wirkt sofort"); Bilder folgen nach einem Bild Wartezeit.
static func form_shots(w: Node, out_dir: String, tag: String) -> void:
	w.time_of_day.hour = 12.0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--live=") and w.has_method("set_form_style"):
			w.set_form_style(int(a.substr(7)))
		if a.begins_with("--live-kind=") and w.has_method("set_form_kind"):   # T346: "baeume:2,tiere:..." -> je Art zur Laufzeit umschalten
			for pr in a.substr(12).split(","):
				var kv := pr.split(":")
				w.set_form_kind(StringName(kv[0]), int(kv[1]))
	for n in w.vegetation.get_children():   # Gras wiegt sich mit der Zeit (je Lauf anders) und gehoert nicht zu den Formen: aus
		if String(n.name).begins_with("Grass"):
			n.visible = false
	var uargs := OS.get_cmdline_user_args()
	if uargs.has("--nur-reihe"):   # T346: nur die aufgestellte Reihe zaehlt: Weltbaeume, -steine, -buesche und -tiere aus (sonst stoeren sie die Auswertung je Art)
		for kd in w.vegetation.variant_nodes:
			for nd in w.vegetation.variant_nodes[kd]:
				(nd as Node3D).visible = false
		for tl in w.vegetation._by_idx.values():
			for kd in ["wood", "stone", "fiber"]:
				for nd in tl.get("nodes_" + kd, []):
					(nd as Node3D).visible = false
		for nm in ["creatures", "wildlife", "ponies", "remote"]:
			var nn = w.get(nm)
			if nn is Node3D:
				(nn as Node3D).visible = false
	if not uargs.has("--nur-reihe"):   # T346: Waldbild weglassen (spart Zeit)
		var f: Array = w._forest_shot()
		w.camera.position = f[1]
		w.camera.look_at(f[0])
		await _shot(w, out_dir, tag + "_wald")
	var m: Array = w._meadow_shot()
	var cam_p: Vector3 = m[0]
	var look: Vector3 = m[1] - cam_p
	look.y = 0.0
	look = look.normalized()
	var side := look.cross(Vector3.UP).normalized()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	var items: Array = []
	for k in [&"guard", &"wolf", &"runner"]:
		items.append([Creatures._kind_mesh(k), 1.0])
	items.append([Wildlife._mesh_for(&"deer"), 1.0])
	var pony := Node3D.new()
	var body := MeshInstance3D.new()
	body.mesh = Ponies._body_mesh()
	body.material_override = mat
	pony.add_child(body)
	var head := MeshInstance3D.new()
	head.mesh = Ponies._head_mesh()
	head.material_override = mat
	head.position = Ponies.HEAD_PIVOT
	pony.add_child(head)
	items.append([pony, 1.0])
	var veg: Vegetation = w.vegetation
	var big := 1.2 if uargs.has("--breit") else 2.0   # T346: --breit: kleiner, damit die Plaetze sich nicht verdecken
	items.append([veg._bush_mesh(0), big])
	items.append([veg._rock_mesh(0), big])
	items.append([veg._tree_mesh(0), 0.3 if uargs.has("--breit") else 0.5])
	await _lineup(w, out_dir, tag + "_reihe", items, cam_p, look, side, 7.5 if uargs.has("--breit") else 6.0, 1.3, mat)   # T346: --breit = alle acht Plaetze im Bild (engerer Abstand)

## T342: Kreaturen-Oberflaeche. Wolf, Riese, Pony, Spielerfigur je bei 8 m und 40 m, gleiche Kamera, echtes Material der Art (Koerper-Shader bzw. Pony-/Spielermaterial),
## dazu je Abstand ein leeres Bild (Maske = Pixel, die sich mit der Figur aendern). `--flach`: Oberflaeche aus (Referenz fuer Verhaeltnis je Pixel; nur im neuen Stand).
## Nutzt nur Aufrufe, die es auch im Stand 2924 gibt (dort entstehen die Gegenprobe-Bilder mit derselben Datei).
static func creature_shots(w: Node, out_dir: String, tag: String) -> void:
	w.time_of_day.hour = 12.0
	for n in w.vegetation.get_children():
		if String(n.name).begins_with("Grass"):
			n.visible = false
	var args := OS.get_cmdline_user_args()
	var has_cs := ProjectSettings.has_setting("shader_globals/cs_amp")   # im Stand 2924 gibt es die Parameter nicht
	if args.has("--flach"):   # Referenz "Grundfarbe": keine Streuung je Flaeche (im Stand 2924 gibt es nur die), keine Oberflaeche, kein Rand
		if ResourceLoader.exists("res://scripts/form_style.gd"):   # fehlt in Staenden vor T341 (dort gibt es auch keine Streuung)
			(load("res://scripts/form_style.gd") as GDScript).set("jitter_amp", 0.0)
	if not args.has("--lit"):   # Albedo-Ansicht: nur Umgebungslicht, gleichmaessig, ohne Sonne/Spiegelung: Helligkeit = Farbe der Flaeche, unabhaengig von der Lage zur Sonne
		w.sun.visible = false
		w.env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		w.env.ambient_light_color = Color(1, 1, 1)
		w.env.ambient_light_energy = 1.0
		w.env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		w.env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		w.env.ssao_enabled = false
		w.env.glow_enabled = false
		w.env.fog_enabled = false
	var m: Array = w._meadow_shot()
	var look: Vector3 = m[1] - m[0]
	look.y = 0.0
	look = look.normalized()
	var center: Vector3 = m[0] + look * 20.0
	center.y = float(w.terrain.height_at(center.x, center.z))
	var yaw := atan2(look.x, look.z) + 0.6 * PI
	var kinds := {}
	for k in [&"wolf", &"giant"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.mesh = Creatures._kind_mesh(k)
		mm.instance_count = 1
		mm.set_instance_custom_data(0, Color(0.0, 1.0 / 3.0, 0.0, 0.0))   # Variante B (normal), kein Aufblitzen
		var sc: float = 2.4 if k == &"giant" else 1.0
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3.ONE * sc), center))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
		kinds[String(k)] = mi
	var pscr: GDScript = load("res://scripts/ponies.gd")
	var has_mat := pscr.has_method("_material")
	var pony := Node3D.new()
	for part in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = Ponies._body_mesh() if part == 0 else Ponies._head_mesh()
		if has_mat:
			mm.mesh.surface_set_material(0, pscr.call("_material", &"pony"))
		else:
			var sm := StandardMaterial3D.new()
			sm.vertex_color_use_as_albedo = true
			sm.roughness = 0.9
			mm.mesh.surface_set_material(0, sm)
		mm.instance_count = 1
		mm.set_instance_color(0, Color(0.85, 0.72, 0.55))
		mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, yaw), center + (Vector3.ZERO if part == 0 else Vector3(0, 0, 0))))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
		if part == 1:
			mm.set_instance_transform(0, Transform3D(Basis(Vector3.UP, yaw), center) * Transform3D(Basis.IDENTITY, Ponies.HEAD_PIVOT))
		pony.add_child(mi)
	kinds["pony"] = pony
	var rp := RemotePlayers.new()
	w.add_child(rp)
	rp._make(7, "Anna", "#d08040")
	var fig: Node3D = rp.figures[7]["node"]
	fig.position = center
	fig.rotation.y = yaw
	(fig.get_node("Nametag") as Node3D).visible = false
	kinds["player"] = fig
	for node in kinds.values():   # kein Schatten auf den Boden: sonst zaehlt er zur Maske
		for gi in node.find_children("*", "GeometryInstance3D", true, false) + ([node] if node is GeometryInstance3D else []):
			(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if node.get_parent() == null:
			w.add_child(node)
		node.visible = false
	if has_cs:   # nach dem Bau der Netze (jeder Bau gleicht die Staerke mit der Formstufe ab)
		if args.has("--flach"):
			RenderingServer.global_shader_parameter_set("cs_amp", 0.0)
		if args.has("--flach") or args.has("--norand"):
			RenderingServer.global_shader_parameter_set("cs_edge", 0.0)
	for d in [8.0, 40.0]:
		var cam_p: Vector3 = center - look * d
		cam_p.y = float(w.terrain.height_at(cam_p.x, cam_p.z)) + 1.4
		w.camera.position = cam_p
		w.camera.look_at(center + Vector3(0, 1.5, 0))
		await _shot(w, out_dir, "%s_leer_%dm" % [tag, int(d)])
		for k in ["wolf", "giant", "pony", "player"]:
			(kinds[k] as Node3D).visible = true
			await _shot(w, out_dir, "%s_%s_%dm" % [tag, k, int(d)])
			(kinds[k] as Node3D).visible = false

## T342: Bildzeit mit vielen Kreaturen: je Art 40 Kopien (Wolf, Riese, Wachter, Laeufer, Pony mit Kopf) und 20 Spielerfiguren im Blickfeld, echtes Material der Art.
## Misst 60 Bilder nach 20 Bildern Anlauf und schreibt Median und Mittel (ms) in <out_dir>/zeit.txt. Gleiche Datei im Stand 2924 -> Vergleich.
static func creature_time(w: Node, out_dir: String) -> void:
	w.time_of_day.hour = 12.0
	for n in w.vegetation.get_children():
		if String(n.name).begins_with("Grass"):
			n.visible = false
	var m: Array = w._meadow_shot()
	var look: Vector3 = m[1] - m[0]
	look.y = 0.0
	look = look.normalized()
	var side := look.cross(Vector3.UP).normalized()
	var center: Vector3 = m[0] + look * 16.0
	var pscr: GDScript = load("res://scripts/ponies.gd")
	var meshes: Array = []
	for k in [&"wolf", &"giant", &"guard", &"runner"]:
		meshes.append([Creatures._kind_mesh(k), null, 1.0])
	for part in 2:
		var pm: ArrayMesh = Ponies._body_mesh() if part == 0 else Ponies._head_mesh()
		if pscr.has_method("_material"):
			pm.surface_set_material(0, pscr.call("_material", &"pony"))
		else:
			var sm := StandardMaterial3D.new()
			sm.vertex_color_use_as_albedo = true
			sm.roughness = 0.9
			pm.surface_set_material(0, sm)
		meshes.append([pm, null, 1.0])
	var row := 0
	for e in meshes:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = (e[0] as ArrayMesh).surface_get_material(0) is StandardMaterial3D or row >= 4
		mm.mesh = e[0]
		var n := 40
		mm.instance_count = n
		for i in n:
			var p: Vector3 = center + side * (float(i % 8) - 3.5) * 4.0 + look * (float(i / 8) * 3.0 + float(row) * 1.5)
			p.y = float(w.terrain.height_at(p.x, p.z))
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, float(i) * 0.7), p))
			mm.set_instance_custom_data(i, Color(0.0, 1.0 / 3.0, 0.0, 0.0))
			if mm.use_colors:
				mm.set_instance_color(i, Color(0.85, 0.72, 0.55))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
		w.add_child(mi)
		row += 1
	var rp := RemotePlayers.new()
	w.add_child(rp)
	for i in 20:
		rp._make(100 + i, "P", "#d08040")
		var fig: Node3D = rp.figures[100 + i]["node"]
		var p: Vector3 = center + side * (float(i % 10) - 4.5) * 3.0 - look * (3.0 + float(i / 10) * 2.0)
		p.y = float(w.terrain.height_at(p.x, p.z))
		fig.position = p
		(fig.get_node("Nametag") as Node3D).visible = false
	w.camera.position = m[0] + Vector3(0, 2.0, 0)
	w.camera.look_at(center + Vector3(0, 0.5, 0))
	for i in 20:
		await RenderingServer.frame_post_draw
	var dts: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 60:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		dts.append(float(now - last) / 1000.0)
		last = now
	var sorted := dts.duplicate()
	sorted.sort()
	var sum := 0.0
	for d in dts:
		sum += d
	var f := FileAccess.open(out_dir.path_join("zeit.txt"), FileAccess.WRITE)
	f.store_string("median_ms=%.3f mean_ms=%.3f n=%d\n" % [sorted[30], sum / dts.size(), dts.size()])
	f.close()
	print("ZEIT median_ms=%.3f mean_ms=%.3f" % [sorted[30], sum / dts.size()])

## T346: Bildzeit im Waldblick (Baeume, Steine, Buesche, Tiere der Welt): 20 Bilder Anlauf, 60 gemessen, Median nach <out_dir>/zeit.txt.
## Nutzt nur Aufrufe, die es auch im Stand vor T346 gibt (gleiche Datei im Referenzbaum).
static func form_time(w: Node, out_dir: String) -> void:
	w.time_of_day.hour = 12.0
	w.time_of_day.hours_per_second = 0.0
	var f: Array = w._forest_shot()
	w.camera.position = f[1]
	w.camera.look_at(f[0])
	for i in 20:
		await RenderingServer.frame_post_draw
	var dts: Array[float] = []
	var last := Time.get_ticks_usec()
	for i in 60:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		dts.append(float(now - last) / 1000.0)
		last = now
	var sorted := dts.duplicate()
	sorted.sort()
	var fh := FileAccess.open(out_dir.path_join("zeit.txt"), FileAccess.WRITE)
	fh.store_string("median_ms=%.3f n=%d\n" % [sorted[30], dts.size()])
	fh.close()
	print("ZEIT median_ms=%.3f" % sorted[30])

static func _lineup(w: Node, out_dir: String, name: String, items: Array, cam_p: Vector3, look: Vector3, side: Vector3, dist: float, cam_h: float, mat: Material) -> void:
	var root := Node3D.new()
	w.add_child(root)
	var n := items.size()
	var spacing := dist * (0.2 if OS.get_cmdline_user_args().has("--breit") else 0.32)
	var center := cam_p + look * dist
	for i in n:
		var it = items[i][0]
		var sc: float = items[i][1]
		var node: Node3D
		if it is Mesh:
			var mi := MeshInstance3D.new()
			mi.mesh = it
			if (it as Mesh).surface_get_material(0) == null or (it as Mesh).surface_get_material(0) is ShaderMaterial and (it as Mesh).get_surface_count() > 1:
				mi.set_surface_override_material(0, mat)   # Pony, Kreaturen: Vertexfarbe statt Instanzfarbe/Varianten-Shader
			node = mi
		else:
			node = it
		var p: Vector3 = center + side * (float(i) - float(n - 1) * 0.5) * spacing
		p.y = float(w.terrain.height_at(p.x, p.z))
		node.position = p
		node.scale = Vector3.ONE * sc
		# leicht schraeg zur Kamera, damit Flanke und Front sichtbar sind
		node.basis = Basis(Vector3.UP, atan2(look.x, look.z) + 0.6 * PI) * Basis.from_scale(Vector3.ONE * sc)
		root.add_child(node)
	var ground: float = w.terrain.height_at(center.x, center.z)
	w.camera.position = Vector3(cam_p.x, maxf(cam_p.y, ground + cam_h), cam_p.z)
	w.camera.look_at(Vector3(center.x, ground + cam_h * 0.55, center.z))
	var xs := PackedStringArray()   # T346: Bildspalte (Pixel) jedes Platzes, fuer die Auswertung je Art
	for i in n:
		var np: Vector3 = (root.get_child(i) as Node3D).position
		xs.append("%.1f" % w.camera.unproject_position(np).x)
	var sf := FileAccess.open(out_dir.path_join(name + ".slots"), FileAccess.WRITE)
	sf.store_string(" ".join(xs))
	sf.close()
	await _shot(w, out_dir, name)
	root.queue_free()

static func _shot(w: Node, out_dir: String, name: String) -> void:
	for i in 12:
		await RenderingServer.frame_post_draw
	var img: Image = w.get_viewport().get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("RENDER ", path, " ", img.get_size())

## T256: Abnahme weicheres Licht. Gleiche Reihe (Gegner, Mittag), einmal mit dem Licht vor T256 (Graphics.harden), einmal mit T256.
## Messung: mittlere Helligkeit dreier Schattenflecken (unter den Figuren) gegen zwei sonnige Wiesenflecken, und Bildmittel.
## Aufruf `--only licht`; `--licht-alt` = Gegenprobe (beide Bilder mit altem Licht: muss rot sein).
static func light_check(w: Node, out_dir: String) -> int:
	var fails := 0
	var m: Array = w._meadow_shot()
	var cam_p: Vector3 = m[0]
	var look: Vector3 = m[1] - cam_p
	look.y = 0.0
	look = look.normalized()
	var side := look.cross(Vector3.UP).normalized()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	var foes: Array = []
	for k in [&"base", &"runner", &"guard", &"wolf", &"giant"]:
		foes.append([Creatures._kind_mesh(k), 1.0])
	w.time_of_day.hour = 12.0
	var res := {}
	for mode in ["alt", "neu"]:
		if mode == "alt" or OS.get_cmdline_user_args().has("--licht-alt"):
			Graphics.harden(w.env, w.sun)
		else:
			Graphics.soft_light = true
			Graphics.soften_env(w.env)
			Graphics.soften_sun(w.sun)
		await _lineup(w, out_dir, "licht_" + mode, foes, cam_p, look, side, 7.0, 1.45, mat)
		var img := Image.load_from_file(out_dir.path_join("licht_" + mode + ".png"))
		var sh := (_luma(img, Rect2i(1030, 440, 40, 20)) + _luma(img, Rect2i(600, 450, 40, 15)) + _luma(img, Rect2i(170, 425, 40, 15))) / 3.0
		var lit := (_luma(img, Rect2i(800, 560, 100, 60)) + _luma(img, Rect2i(350, 560, 100, 60))) / 2.0
		res[mode] = [sh, lit, lit / maxf(sh, 0.001), _luma(img, Rect2i(0, 0, img.get_width(), img.get_height()))]
		print("METRIC licht %s: Schatten %.3f, Sonne %.3f, Verhaeltnis %.2f, Bildmittel %.3f" % [mode, sh, lit, res[mode][2], res[mode][3]])
	var drop: float = 1.0 - float(res["neu"][2]) / float(res["alt"][2])
	var dmean: float = absf(float(res["neu"][3]) / float(res["alt"][3]) - 1.0)
	for c in [["T256 Schattenkontrast mindestens 25 % weicher", drop >= 0.25, "%.0f %%" % (drop * 100.0)],
			["T256 Bildhelligkeit bleibt (+-5 %)", dmean <= 0.05, "%.1f %%" % (dmean * 100.0)],
			["T256 Schatten bleiben sichtbar (Sonne/Schatten >= 1,6)", float(res["neu"][2]) >= 1.6, "%.2f" % res["neu"][2]]]:
		print("CHECK ", c[0], " ", "OK " if c[1] else "FAIL ", c[2])
		if not c[1]:
			fails += 1
	print("SOFT-LIGHT %s" % ("OK" if fails == 0 else "ROT (%d)" % fails))
	return fails

static func _luma(img: Image, r: Rect2i) -> float:
	var s := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / float(maxi(n, 1))
