extends SceneTree

## T476: Minimap-Neuaufbau in Zeilenscheiben. Vorher: refresh() rechnete 17-46 ms am Stueck alle 0,5 s (Bildzeit-Spitze, im Hub-Spiel sichtbar als +45 ms alle 0,5-0,6 s).
## Prueft: (1) Bild aus Scheiben (1 Zeile, 7 Zeilen, alles auf einmal) ist Byte fuer Byte gleich render_region (mit aufgedecktem Gebiet und Marken);
## (2) im laufenden _process: groesste Zeit eines Bildes < 50 % von refresh(), Job endet nach <= 80 Bildern, bis dahin bleiben Bild und _center stehen, danach neu;
## (3) Gegenprobe: mit SLICE_MS = 1000 (alles in einem Bild) faellt (2) durch. Aufruf ueber tools/minimap_slice_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	OS.set_environment("PW_CFG_PATH", "user://minimap_slice_check_cfg.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerSettings.path()))
	PlayerSettings.reload()
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	var em: ExploreMap = w.explore_map
	var c := Vector2(w.player.global_position.x, w.player.global_position.z)
	for dx in range(-150, 151, 25):   # ein Teil des Gebiets aufdecken, der Rest bleibt verborgen
		for dz in range(-150, 151, 25):
			em.reveal(c.x + dx, c.y + dz)
	var mm: Minimap = w.minimap
	var marks: Array[Dictionary] = [{"kind": &"poi", "pos": c + Vector2(20, 10)}, {"kind": &"build", "pos": c + Vector2(-30, 5)}]
	var full: Image = em.render_region(w.terrain, c, mm.extent(), mm.RES, marks, Rect2())
	var diff_n := 0
	for rows in [1, 7, 90]:
		var st := em.render_region_begin(w.terrain, c, mm.extent(), mm.RES, marks, Rect2())
		var steps := 0
		while not em.render_region_rows(st, rows):
			steps += 1
		if (st["img"] as Image).get_data() != full.get_data():
			diff_n += 1
	check("T476 Bild aus Scheiben (1, 7, 90 Zeilen) = render_region, Byte fuer Byte", diff_n == 0, "%d Abweichungen" % diff_n)
	var blank := Image.create(mm.RES, mm.RES, false, Image.FORMAT_RGBA8)
	check("T476 Bild ist nicht leer (aufgedecktes Gebiet und Marken sind drin)", full.get_data() != blank.get_data(), "")

	# --- (2) laufender _process ---
	mm.visible = true
	mm.refresh()
	var t0 := Time.get_ticks_usec()
	for i in 5:
		mm.refresh()
	var ms_sync := (Time.get_ticks_usec() - t0) / 5000.0
	var center0: Vector2 = mm.view_center()
	var tex0 := mm._tex.texture
	w.player.global_position += Vector3(10.0, 0.0, 0.0)   # weiter als MOVE_M: der naechste Neuaufbau beginnt
	var worst := 0.0
	var frames_n := 0
	var held_center := true
	var held_tex := true
	while frames_n < 120:
		var tp := Time.get_ticks_usec()
		mm._process(0.016)
		worst = maxf(worst, (Time.get_ticks_usec() - tp) / 1000.0)
		frames_n += 1
		if mm._job.is_empty():
			break
		held_center = held_center and mm.view_center() == center0
		held_tex = held_tex and mm._tex.texture == tex0
	check("T476 Neuaufbau in Scheiben: groesste Bildzeit der Minimap < 50 %% von refresh() (%.1f ms)" % ms_sync, worst < 0.5 * ms_sync, "%.1f ms (refresh %.1f ms)" % [worst, ms_sync])
	check("T476 Job endet nach <= 80 Bildern", mm._job.is_empty() and frames_n <= 80, "%d Bilder" % frames_n)
	check("T476 waehrend des Jobs bleiben altes Bild und _center stehen", held_center and held_tex and frames_n > 1, "%d Bilder" % frames_n)
	check("T476 danach: neues Bild und neues _center (10 m weiter)", mm.view_center().distance_to(center0) > 5.0 and mm._tex.texture != tex0, "%.1f m" % mm.view_center().distance_to(center0))
	# --- (4) Segmentwechsel mitten im Job: Gelaende ersetzt oder freigegeben -> Job wird verworfen, kein Zugriff auf Freigegebenes ---
	w.player.global_position += Vector3(10.0, 0.0, 0.0)
	mm.refresh()   # Ausgangslage: _center bei der Spielerposition
	w.player.global_position += Vector3(10.0, 0.0, 0.0)
	mm._process(0.016)   # Job beginnt
	var job_started := not mm._job.is_empty()
	var old_field: HeightField = mm.field
	mm.field = null   # ersetzt
	mm._process(0.016)
	var dropped_replaced := mm._job.is_empty()
	mm.field = old_field
	mm.refresh()
	w.player.global_position += Vector3(10.0, 0.0, 0.0)
	mm._process(0.016)
	var tmp := HeightField.new()
	mm._job["field"] = tmp   # der Job haelt ein Gelaende, das gleich freigegeben wird
	tmp.free()
	mm._process(0.016)   # darf keinen Fehler ausloesen ("previously freed instance")
	check("T476 Segmentwechsel im Job: Gelaende ersetzt -> Job verworfen", job_started and dropped_replaced, "gestartet %s, verworfen %s" % [str(job_started), str(dropped_replaced)])
	check("T476 Segmentwechsel im Job: Gelaende freigegeben -> Job verworfen, danach neuer Job moeglich", mm._job.is_empty() or is_instance_valid(mm._job.get("field")), "")
	quit(1 if fails > 0 else 0)
