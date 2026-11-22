extends SceneTree

## T87: Messblock Gelaende-Kacheln. Zwei Laeufe (legacy = Einzelmesh vor T87, chunked = Kacheln mit LOD), dann compare.
## Aufruf ueber tools/chunk_check.sh. Ausgabe: METRIC-Zeilen, CHECK-Zeilen, Renders 68_*.
var fails := 0
var mode := "chunked"

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

## mittlere absolute Luma-Abweichung und Anteil Pixel mit Abweichung > 0.02
func compare(a: Image, b: Image) -> Vector2:
	var sum := 0.0
	var cnt := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var d := absf(luma(a.get_pixel(x, y)) - luma(b.get_pixel(x, y)))
			sum += d
			if d > 0.02:
				cnt += 1
	var n := float(a.get_height() / 2 * (a.get_width() / 2))
	return Vector2(sum / n, float(cnt) / n)

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mi := args.find("--mode")
	mode = args[mi + 1] if mi >= 0 else "chunked"
	if mode == "compare":
		await _compare()
		return
	HeightField.chunked = mode == "chunked"
	var t0 := Time.get_ticks_msec()
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	var build_ms := Time.get_ticks_msec() - t0
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	await frames(4)
	var f: HeightField = w.terrain
	print("METRIC ", mode, " build_ms ", build_ms)
	print("METRIC ", mode, " mem_static_mb ", "%.1f" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0))
	print("METRIC ", mode, " video_mem_mb ", "%.1f" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0))
	var cam: Camera3D = w.player.camera
	var half := f.config.size_m * 0.5
	var views := {
		"overview": [Vector3(0, 700, 1000), Vector3(0, 40, 0)],
		"ground": [Vector3(0, 0, 0), Vector3(1, 0, 0)],
		"seam": [Vector3(0, 0, 0), Vector3(0, 0, 0)],
	}
	var spawn := f.find_spawn()
	views["ground"] = [Vector3(spawn.x, f.height_at(spawn.x, spawn.y) + 1.7, spawn.y), Vector3(spawn.x + 300.0, f.height_at(spawn.x + 300.0, spawn.y) + 20.0, spawn.y + 40.0)]
	# Naht: Grenze zwischen Kachel (2,2) und (3,2) bei x = (2*64 + 64 - n/2)... Kamera 90 m darueber, 45 Grad
	var n := f.config.resolution
	var sx := (3 * TerrainChunks.CHUNK_CELLS - n * 0.5) * f.cell
	var sz := (2 * TerrainChunks.CHUNK_CELLS + 32 - n * 0.5) * f.cell
	views["seam"] = [Vector3(sx - 120.0, f.height_at(sx, sz) + 110.0, sz + 120.0), Vector3(sx + 30.0, f.height_at(sx, sz), sz)]
	for v in ["overview", "ground", "seam"]:
		cam.global_position = views[v][0]
		cam.look_at(views[v][1])
		if f.chunks != null:
			f.chunks.update_lods()
		await frames(6)
		var tt := Time.get_ticks_usec()
		var N := 20
		await frames(N)
		var ms := float(Time.get_ticks_usec() - tt) / 1000.0 / float(N)
		var prims := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
		var calls := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		print("METRIC ", mode, " ", v, " frame_ms ", "%.1f" % ms, " prims ", prims, " draw_calls ", calls)
		var img: Image = await shot()
		img.save_png("res://renders/68_%s_%s.png" % [mode, v])
		if f.chunks != null:
			print("METRIC ", mode, " ", v, " lods ", str(f.chunks.lod_counts()), " verts/tris ", str(f.chunks.current_totals()))
	if mode == "chunked":
		var ch: TerrainChunks = f.chunks
		check("T87 Kacheln in der Struktur", ch.tiles.size() == 25 and ch.get_child_count() == 25, "%d Kacheln, Knoten %s .. %s" % [ch.tiles.size(), ch.get_child(0).name, ch.get_child(ch.get_child_count() - 1).name])
		# Naht-Render: Kachel (2,2) Stufe 0, Nachbarn Stufe 2, gleiche Kamera, gegen alles Stufe 0
		cam.global_position = views["seam"][0]
		cam.look_at(views["seam"][1])
		ch.force_lod = 0
		ch.update_lods()
		var base: Image = await shot()
		ch.force_lod = -1
		for k in ch.tiles.size():
			var t: Dictionary = ch.tiles[k]
			var tx := int(t["i0"]) / TerrainChunks.CHUNK_CELLS
			var tz := int(t["j0"]) / TerrainChunks.CHUNK_CELLS
			ch.set_tile_lod(k, 0 if tx == 2 and tz == 2 else (1 if (tx + tz) % 2 == 0 else 2))
		var mixed: Image = await shot()
		mixed.save_png("res://renders/68_chunk_seam.png")
		base.save_png("res://renders/68_chunk_seam_lod0.png")
		# Risse: Pixel, die im Mischbild den Hintergrund/Himmel statt Gelaende zeigen, lassen sich nicht direkt zaehlen; stattdessen Abweichung zum reinen Stufe-0-Bild
		var d := compare(base, mixed)
		print("METRIC chunked seam mean_luma_diff ", "%.4f" % d.x, " pixel_share_diff ", "%.4f" % d.y)
		check("T87 Naht: Mischbild weicht kaum vom Stufe-0-Bild ab", d.x < 0.02 and d.y < 0.15, "mittlere Luma-Abweichung %.4f, %.1f %% der Pixel > 0.02" % [d.x, d.y * 100.0])
		# Rissprobe: ein Riss waere ein harter Farbsprung (Himmel/Hintergrund statt Gelaende) -> Pixel mit Luma-Abweichung > 0.15 zum Stufe-0-Bild
		var strong := 0
		for y in range(0, base.get_height(), 2):
			for x in range(0, base.get_width(), 2):
				if absf(luma(base.get_pixel(x, y)) - luma(mixed.get_pixel(x, y))) > 0.15:
					strong += 1
		print("METRIC chunked seam strong_diff_pixels ", strong, " of ", base.get_width() / 2 * (base.get_height() / 2))
		check("T87 Naht: keine harten Farbspruenge (Risse) im Mischbild", strong < 100, "%d Pixel mit Abweichung > 0.15" % strong)
	quit(1 if fails > 0 else 0)

func _compare() -> void:
	for v in ["overview", "ground", "seam"]:
		var a := Image.load_from_file(ProjectSettings.globalize_path("res://renders/68_legacy_%s.png" % v))
		var b := Image.load_from_file(ProjectSettings.globalize_path("res://renders/68_chunked_%s.png" % v))
		if a == null or b == null:
			check("T87 Vergleich %s" % v, false, "Bild fehlt")
			continue
		var d := compare(a, b)
		print("METRIC compare ", v, " mean_luma_diff ", "%.4f" % d.x, " pixel_share_diff ", "%.4f" % d.y)
		check("T87 Optik %s unveraendert (Einzelmesh vs. Kacheln)" % v, d.x < 0.01 and d.y < 0.05, "mittlere Luma-Abweichung %.4f, %.2f %% der Pixel > 0.02" % [d.x, d.y * 100.0])
	quit(1 if fails > 0 else 0)
