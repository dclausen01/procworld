extends SceneTree

## T439: Das Netz ist EIN Mesh (ein MeshInstance3D, <= 3 Flaechenteile = <= 3 Draw Calls, <= 6000 Dreiecke).
## Gemessen wird dreifach: (1) am Knoten (Anzahl MeshInstance3D im Netz, Flaechen, Dreiecke aus den Index-Arrays), (2) am Renderer
## (RenderingServer Draw Calls und Dreiecke je Bild mit und ohne Netz, offenes UND halb geschlossenes Netz, echter Fishing-Knoten),
## (3) die Gegenprobe PW_NET_SPLIT=1 baut das Netz aus je einem Knoten je Speiche/Ring/Senker (928 Knoten, einer je Dreieck) und muss ROT sein.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame
	await RenderingServer.frame_post_draw

func info() -> Vector2:
	return Vector2(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

func meshes_in(n: Node) -> Array:
	var out: Array = []
	if n is MeshInstance3D and n.visible:
		out.append(n)
	for c in n.get_children():
		out.append_array(meshes_in(c))
	return out

func tris_of(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		var arr := m.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		t += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
	return t

func _initialize() -> void:
	ToolGuard.watch(self, 120.0)
	root.size = Vector2i(1280, 720)
	var cam := Camera3D.new()
	root.add_child(cam)
	var cpos := Vector3(0, 4.0, 5.0)
	cam.global_transform = Transform3D(Basis.looking_at(-cpos, Vector3.UP), cpos)
	cam.current = true
	var f := Fishing.new()
	root.add_child(f)
	f.camera = cam
	f.set_process(false)
	f._build()
	var split := OS.get_environment("PW_NET_SPLIT") == "1"
	f._hide_all()
	await frames(4)
	var base := info()
	var worst_calls := 0.0
	var worst_tris := 0.0
	var counts := ""
	for rad: float in [Fishing.R_OPEN, 0.8]:
		f.radius = rad
		f._show_net(Vector3(0, 0.0, 0))
		if split and f._net.get_child_count() == 0:   # Gegenprobe: das Netz aus je einem Knoten je Dreieck
			var am := Fishing.build_net_mesh()
			for s in am.get_surface_count():
				var arr := am.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
				var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
				for t in idx.size() / 3:
					var sub := ArrayMesh.new()
					var a := []
					a.resize(Mesh.ARRAY_MAX)
					a[Mesh.ARRAY_VERTEX] = PackedVector3Array([verts[idx[t * 3]], verts[idx[t * 3 + 1]], verts[idx[t * 3 + 2]]])
					sub.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
					sub.surface_set_material(0, am.surface_get_material(s))
					var mi := MeshInstance3D.new()
					mi.mesh = sub
					f._net.add_child(mi)
			f._net.mesh = ArrayMesh.new()
		await frames(4)
		var with_net := info()
		var ms := meshes_in(f._net)
		var tris := 0
		var surf := 0
		for m: MeshInstance3D in ms:
			tris += tris_of(m.mesh)
			surf += m.mesh.get_surface_count()
		var dc := with_net.x - base.x
		var dt := with_net.y - base.y
		worst_calls = maxf(worst_calls, dc)
		worst_tris = maxf(worst_tris, dt)
		counts += " [r %.1f: %d Knoten, %d Flaechen, %d Dreiecke (Index), Renderer +%d Draw Calls +%d Dreiecke]" % [rad, ms.size(), surf, tris, dc, dt]
		check("EIN Mesh: r %.1f m: %d sichtbare MeshInstance3D im Netz (= 1), %d Flaechenteile (<= 3), %d Dreiecke (<= 6000)" % [rad, ms.size(), surf, tris], ms.size() == 1 and surf <= 3 and tris <= 6000, "")
		check("Renderer: r %.1f m: Netz kostet +%d Draw Calls (<= 3) und +%d Dreiecke (<= 6000)" % [rad, dc, dt], dc <= 3 and dc >= 1 and dt <= 6000 and dt >= 1, "")
	print("INFO", counts)
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
