class_name RenderRound
extends RefCounted

## T255: Vergleichsrender "runde Formen". Stellt die Meshes von Gegnern, Wildtieren, Pony, Baeumen, Bueschen und Felsen
## in einer Reihe auf eine flache Wiese (Mittag, gleiche Kamera) und rendert dazu den Waldblick. Gleiche Serie vor und nach
## einer Formaenderung ergibt ein direkt vergleichbares Bildpaar. Aufruf: `godot ... -- --render <ordner> --only rund`.

static func run(w: Node, out_dir: String) -> void:
	w.time_of_day.hour = 12.0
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

static func _lineup(w: Node, out_dir: String, name: String, items: Array, cam_p: Vector3, look: Vector3, side: Vector3, dist: float, cam_h: float, mat: Material) -> void:
	var root := Node3D.new()
	w.add_child(root)
	var n := items.size()
	var spacing := dist * 0.32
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
	await _shot(w, out_dir, name)
	root.queue_free()

static func _shot(w: Node, out_dir: String, name: String) -> void:
	for i in 12:
		await RenderingServer.frame_post_draw
	var img: Image = w.get_viewport().get_texture().get_image()
	var path := out_dir.path_join(name + ".png")
	img.save_png(path)
	print("RENDER ", path, " ", img.get_size())
