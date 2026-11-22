extends SceneTree

## T88: Ladezeit und Speicher einer Welt in der echten Szene (Xvfb/llvmpipe). Aufruf ueber tools/world_load_check.sh -- --seed N --world archipel
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	await process_frame
	await process_frame
	var ready_ms := Time.get_ticks_msec() - t0
	await frames(3)
	var first_ms := Time.get_ticks_msec() - t0
	var f: HeightField = w.terrain
	print("METRIC world size_m ", f.config.size_m, " resolution ", f.config.resolution, " cell %.2f" % f.cell, " tiles ", (f.chunks.tiles.size() if not f.lazy else f.chunks._lazy_tiles.size()) if f.chunks != null else 0, " lazy ", f.lazy)
	print("METRIC world ready_ms ", ready_ms, " first_frame_ms ", first_ms)
	print("METRIC world mem_static_mb ", "%.1f" % (Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0), " video_mem_mb ", "%.1f" % (Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0))
	if w.vegetation.tiled:
		var live := 0
		for id in w.gathering.kinds.size():
			if w.gathering.kinds[id] != &"":
				live += 1
		print("METRIC world veg_tiles ", w.vegetation.loaded_tiles().size(), " erntbare_knoten ", live, " gras_fern ", w.vegetation.grass_total() - w.vegetation.near_xf.size())
	else:
		print("METRIC world trees ", w.vegetation.tree_xf.size(), " grass ", w.vegetation.grass_xf.size(), " flowers ", w.flowers.xf.size())
	print("METRIC world load_ms ", w.load_ms, " (Generierung bis Spieler bereit)")
	check("T88 Ladezeit (Generierung) unter 10 s", w.load_ms < 10000, "%d ms; erste Bilder auf llvmpipe zusaetzlich %d ms" % [w.load_ms, first_ms - w.load_ms])
	if w.get("player") != null:
		w.player.set_physics_process(false)
	var cam: Camera3D = w.player.camera
	var half := f.config.size_m * 0.5
	cam.global_position = Vector3(0, 750.0, 0.45 * minf(f.config.size_m, 2200.0))
	cam.look_at(Vector3(0, 0, 0))
	w.env.fog_enabled = false   # wie die anderen Fernrender: der Dunst (Ende 700 m) wuerde die Inseln schlucken
	if f.chunks != null:
		if f.lazy:
			var tb := Time.get_ticks_msec()
			f.chunks.update_lazy(cam.global_position, -1)
			print("METRIC world lazy_mesh_ms ", Time.get_ticks_msec() - tb, " tiles ", f.chunks._lazy_tiles.size())
		else:
			f.chunks.update_lods()
	await frames(6)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png("res://renders/69_world_far.png")
	if f.chunks != null and not f.lazy:
		print("METRIC world lods ", str(f.chunks.lod_counts()), " verts/tris ", str(f.chunks.current_totals()))
	quit(1 if fails > 0 else 0)
