extends SceneTree

## T148: Pony deutlich groesser als Reh. Masse aus den Laufzeit-Meshes, Pixelprobe aus 10 m frontal, Treffer in der Mitte / auf Kniehoehe, Render 99_groessenvergleich.
var fails := 0
func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

static func _ymax(m: ArrayMesh, zmin := -1e9, zmax := 1e9) -> float:
	var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var y := -1e9
	for p in v:
		if p.z >= zmin and p.z <= zmax:
			y = maxf(y, p.y)
	return y

func _mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return m

func _animal(kind: String, at: Vector3, tint: Color) -> Node3D:
	var n := Node3D.new()
	n.position = at
	var mat := _mat()
	mat.albedo_color = tint
	var mi := MeshInstance3D.new()
	if kind == "pony":
		mi.mesh = Ponies._body_mesh()
		var hd := MeshInstance3D.new()
		hd.mesh = Ponies._head_mesh()
		hd.position = Ponies.HEAD_PIVOT
		hd.material_override = mat
		n.add_child(hd)
	else:
		mi.mesh = Wildlife._mesh_for(&"deer")
	mi.material_override = mat
	n.add_child(mi)
	return n

func _bbox(img: Image, bg: Color) -> Rect2i:
	var x0 := img.get_width()
	var y0 := img.get_height()
	var x1 := -1
	var y1 := -1
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if absf(c.r - bg.r) + absf(c.g - bg.g) + absf(c.b - bg.b) > 0.05:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1) if x1 >= 0 else Rect2i()

func _initialize() -> void:
	ToolGuard.watch(self, 120.0)
	await process_frame
	# ---- Masse aus der Laufzeit
	var pb := Ponies._body_mesh()
	var ph := Ponies._head_mesh()
	var dm := Wildlife._mesh_for(&"deer")
	var p_sh := _ymax(pb, -1.0, 1.0)
	var p_head := Ponies.HEAD_PIVOT.y + _ymax(ph)
	var d_sh := _ymax(dm, -0.5, 0.9)
	var d_head := _ymax(dm)
	var pv: PackedVector3Array = pb.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var zmin := 1e9
	var zmax := -1e9
	for v in pv:
		if v.y > 0.4 and v.y < 1.1 and absf(v.x) < 0.4:   # Rumpf ohne Beine, Schweif zaehlt nicht mit
			zmin = minf(zmin, v.z)
			if v.y < 0.95 or v.y > 1.0:
				zmax = maxf(zmax, v.z)
	print("METRIC pony schulter %.2f kopf %.2f | reh schulter %.2f kopf %.2f" % [p_sh, p_head, d_sh, d_head])
	check("Pony-Schulter 1,05 m +-0,03", absf(p_sh - 1.05) <= 0.03, "%.3f" % p_sh)
	check("Reh-Schulter 0,72 m +-0,03", absf(d_sh - 0.72) <= 0.03, "%.3f" % d_sh)
	check("Pony-Kopf >= 1,45 m", p_head >= 1.45, "%.3f" % p_head)
	check("Reh-Kopf <= 1,20 m", d_head <= 1.20, "%.3f" % d_head)
	check("Pony ueberragt das Reh (Kopf und Schulter)", p_head > d_head and p_sh > d_sh)
	# ---- Pixelprobe: beide aus 10 m frontal, gleiche Kamera
	var bg := Color(1, 1, 1)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = bg
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var cam := Camera3D.new()
	cam.fov = 30.0
	cam.current = true
	root.add_child(cam)
	var sz := {}
	for kind in ["pony", "reh"]:
		var a := _animal("pony" if kind == "pony" else "deer", Vector3.ZERO, Color(0.4, 0.3, 0.2))
		root.add_child(a)
		cam.position = Vector3(0, 1.0, -10.0)   # Tiere blicken nach -Z: Kamera vor ihnen = frontal
		cam.look_at(Vector3(0, 1.0, 0))
		for i in 3:
			await RenderingServer.frame_post_draw
		var img := root.get_viewport().get_texture().get_image()
		var bb := _bbox(img, bg)
		sz[kind] = bb
		print("METRIC frontal 10 m %s: Hoehe %d px, Breite %d px" % [kind, bb.size.y, bb.size.x])
		a.queue_free()
		await process_frame
	var ratio := float((sz["pony"] as Rect2i).size.y) / float(maxi((sz["reh"] as Rect2i).size.y, 1))
	var wratio := float((sz["pony"] as Rect2i).size.x) / float(maxi((sz["reh"] as Rect2i).size.x, 1))
	check("Pony-Silhouette frontal mindestens 1,3x so hoch wie das Reh", ratio >= 1.3, "%.2f (Breite %.2fx)" % [ratio, wratio])
	# ---- Render 99: beide nebeneinander (Seitenansicht), 10 m
	var a1 := _animal("pony", Vector3(-1.6, 0, 0), Color(0.55, 0.38, 0.22))
	var a2 := _animal("deer", Vector3(1.6, 0, 0), Color(0.30, 0.17, 0.08))
	a1.rotation.y = -PI / 2.0   # Blick nach -X
	a2.rotation.y = -PI / 2.0
	root.add_child(a1)
	root.add_child(a2)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(20, 20)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.75, 0.85, 0.7)
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ground.material_override = gm
	root.add_child(ground)
	cam.position = Vector3(0, 1.0, 10.0)
	cam.look_at(Vector3(0, 0.8, 0))
	cam.fov = 24.0
	for i in 3:
		await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	root.get_viewport().get_texture().get_image().save_png("res://renders/99_groessenvergleich.png")
	# ---- Treffer: Mitte trifft, Kniehoehe nicht
	var po := Ponies.new()
	po.list = [{"pos": Vector3(0, 0, 0), "trust": 0.80, "feeds": 0, "rider": 0}]
	var eye := Vector3(0, 1.7, 2.0)
	var mid := Vector3(0, Ponies.MID_H, 0)
	var hit_mid := po.player_strike(eye, (mid - eye).normalized(), 1)
	var trust_after: float = po.list[0]["trust"]
	check("Axt auf die Mitte trifft, Zutraulichkeit -0,50", hit_mid == 0 and absf(trust_after - 0.30) < 0.02, "%d / %.2f" % [hit_mid, trust_after])
	po.list[0]["trust"] = 0.80
	var knee := Vector3(0, 0.30, 0)
	var hit_knee := po.player_strike(eye, (knee - eye).normalized(), 1)
	check("Hieb auf Kniehoehe (0,30 m) trifft nicht", hit_knee == -1 and absf(float(po.list[0]["trust"]) - 0.80) < 1e-6, "%d" % hit_knee)
	var hit_back := po.player_strike(eye, (Vector3(0, 1.3, 0) - eye).normalized(), 1)
	check("Hieb auf den Ruecken (1,3 m) trifft", hit_back == 0)
	var rear := po.player_strike(eye, (Vector3(0, 0.95, 1.0) - eye).normalized(), 1)   # Hinterteil, 1 m hinter der Mitte
	print("INFO Hinterteil-Hieb: ", rear)
	check("Reitkamera 2,0 m = Ruecken + 0,95 m", absf(PlayerController.PONY_EYE - (p_sh + 0.95)) < 0.02, "%.2f" % PlayerController.PONY_EYE)
	po.free()
	quit(1 if fails > 0 else 0)
