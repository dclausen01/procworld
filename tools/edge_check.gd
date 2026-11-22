extends SceneTree

## T84: Rand der Welt. Spieler 300 m ausserhalb der Gelaendekante (Blick zur Insel) und Vogelperspektive. Pixelmessung: im Streifen des Bildes, der ueber dem Wasser
## die letzten 60 m vor/ueber der Kante zeigt, muss das Bild mit Gelaende dem reinen Wasserbild (Gelaende und Vegetation ausgeblendet) gleichen, sofern kein Land
## dort liegt; ausserdem Tiefe der Randschuerze und Draw-Calls. Schreibt renders/65_world_edge.png (Vogelperspektive) und 65_world_edge_water.png (Schwimmerblick).
## Aufruf ueber tools/edge_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(5)
	return root.get_viewport().get_texture().get_image()

func diff_share(a: Image, b: Image, r: Rect2i) -> float:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	return float(n) / maxf(float(r.get_area()), 1.0)

## Misst fuer eine Welt (mit/ohne Randschuerze): Anteil der Pixel entlang der Kantenlinie des hoechsten Randpunkts, die sich vom reinen Wasserbild unterscheiden
## (= Gelaende sichtbar, kein Durchblick), plus Draw-Calls. Schreibt auf Wunsch die Bilder.
func measure(apron: bool, tag: String) -> Dictionary:
	HeightField.edge_apron = apron
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._set_water("time_override", 0.0)
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	var f: HeightField = w.terrain
	var cam: Camera3D = w.player.camera
	var half := f.config.size_m * 0.5
	var n := f.config.resolution
	var high_z := 0.0
	var high_h := -1e9
	for k in range(0, n, 2):
		var hh := f.heights[k * n]
		if hh > high_h:
			high_h = hh
			high_z = (k - n * 0.5) * f.cell
	var out := {"edge_h": high_h, "z": high_z}
	# Schwimmerblick 300 m vor der Westkante auf den hoechsten Randpunkt (Berg an der Kante), erhoeht fuer Bildzeilen
	var cp := Vector3(-half - 300.0, f.water_level + 40.0, high_z)
	w.player.place_at(cp.x, cp.z)
	cam.global_position = cp
	cam.look_at(Vector3(-half, f.water_level + minf(high_h - f.water_level, 120.0) * 0.5, high_z))
	await frames(3)
	var with_t: Image = await shot()
	with_t.save_png("res://renders/65_world_edge_%s.png" % tag)
	var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	f.visible = false
	w.vegetation.visible = false
	w.flowers.visible = false
	var water_only: Image = await shot()
	f.visible = true
	# Kantenlinie: Punkte (x = Kante, y = Wasserstand+3 .. Randhoehe-3, z) projiziert; dort muss Gelaende zu sehen sein
	var hits := 0
	var total := 0
	var top := minf(high_h - 3.0, f.water_level + 120.0)
	for k in 40:
		var y := lerpf(f.water_level + 3.0, top, float(k) / 39.0)
		var q := cam.unproject_position(Vector3(-half + 0.5, y, high_z))
		for dz in [-6.0, 0.0, 6.0]:
			var qq := cam.unproject_position(Vector3(-half + 0.5, y, high_z + dz))
			var px := Vector2i(qq)
			if px.x < 0 or px.y < 0 or px.x >= 1280 or px.y >= 720:
				continue
			total += 1
			var ca := with_t.get_pixel(px.x, px.y)
			var cb := water_only.get_pixel(px.x, px.y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				hits += 1
	out["share"] = float(hits) / maxf(float(total), 1.0)
	out["total"] = total
	out["calls"] = calls
	# Vogelperspektive nur mit Schuerze
	if apron:
		cam.global_position = Vector3(-half - 450.0, 900.0, high_z + 250.0)
		cam.look_at(Vector3(-half + 100.0, 0.0, high_z))
		w.vegetation.visible = true
		w.flowers.visible = true
		await frames(3)
		(await shot()).save_png("res://renders/65_world_edge.png")
		var mesh: ArrayMesh = (f.get_node("TerrainMesh") as MeshInstance3D).mesh
		var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var ring := 4 * (n - 1)
		var worst := -1e9
		var min_out := 1e9
		for q in range(verts.size() - ring, verts.size()):
			worst = maxf(worst, verts[q].y - f.water_level)
			min_out = minf(min_out, maxf(absf(verts[q].x), absf(verts[q].z)) - half)
		out["worst"] = worst
		out["min_out"] = min_out
		out["ring"] = ring
	w.queue_free()
	await frames(3)
	return out

func _initialize() -> void:
	HeightField.chunked = false   # T87: diese Pruefung liest das Einzelmesh "TerrainMesh" (Zustand vor T87)
	var before: Dictionary = await measure(false, "before")
	var after: Dictionary = await measure(true, "after")
	HeightField.edge_apron = true
	print("INFO T84 hoechster Randpunkt (Westkante) %.1f m bei z %.0f; Kantenlinie: vorher %.1f %% / nachher %.1f %% der %d Messpunkte zeigen Gelaende; Draw-Calls %d / %d" % [after["edge_h"], after["z"], before["share"] * 100.0, after["share"] * 100.0, after["total"], before["calls"], after["calls"]])
	# T98: der Randdeckel schneidet Randberge ab; ohne Randberg gibt es auch ohne Schuerze keinen Durchblick mehr (kein Fehler, nur Info)
	print("INFO T84 ohne Randschuerze: %.1f %% Gelaende sichtbar (Durchblick nur noch bei hohem Randpunkt)" % (before["share"] * 100.0))
	check("T84 mit Randschuerze Gelaende entlang der Kante geschlossen", after["share"] >= 0.95, "%.1f %% von %d Punkten" % [after["share"] * 100.0, after["total"]])
	check("T84 Randschuerze: Aussenrand mindestens 8 m unter Wasser, mindestens 100 m ausserhalb (Ecken diagonal)", after["worst"] <= -8.0 and after["min_out"] >= 100.0, "hoechster Aussenpunkt %.1f m ueber Wasser, kleinster Randabstand %.0f m, %d Vertices" % [after["worst"], after["min_out"], after["ring"]])
	check("T84 Draw-Calls hoechstens +1 (Schuerze im selben Mesh und Material)", after["calls"] <= before["calls"] + 1, "%d / %d" % [before["calls"], after["calls"]])
	quit(1 if fails > 0 else 0)
