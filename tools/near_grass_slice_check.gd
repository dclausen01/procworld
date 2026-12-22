extends SceneTree

## T476: Nah-Gras in Zeilenscheiben. Vorher rechnete der Neuaufbau beim Laufen alle 8 m 38-70 ms am Stueck (82 ms im Knotenprofil des Hub-Spiels).
## Prueft: (1) Scheiben-Weg = "alles sofort", Instanz fuer Instanz, an mehreren Orten; (2) groesste Zeit je Bild < 50 % des sofortigen Aufbaus, fertig nach
## <= 80 Bildern, bis dahin stehen die alten Halme, danach MultiMesh = near_xf; (3) Bauen (apply_blocked) mitten im Aufbau: Ergebnis wie sofort, ohne
## veralteten Nachzuegler. Aufruf ueber tools/near_grass_slice_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func sync_xf(v: Vegetation, p: Vector3) -> Array:
	v._near_key = Vector2i(1 << 30, 1 << 30)
	v.update_near_grass(p)
	return v.near_xf.duplicate()

## Laeuft step_near_grass bis zum Ende; {frames, worst_ms, held: alte Halme blieben bis zum Schluss}
func run_steps(v: Vegetation, p: Vector3) -> Dictionary:
	var old: Array = v.near_xf.duplicate()
	var old_n := v.grass_near.multimesh.instance_count
	var frames_n := 0
	var worst := 0.0
	var held := true
	while frames_n < 300:
		var t := Time.get_ticks_usec()
		v.step_near_grass(p)
		worst = maxf(worst, (Time.get_ticks_usec() - t) / 1000.0)
		frames_n += 1
		if v._near_job.is_empty():
			break
		held = held and v.near_xf == old and v.grass_near.multimesh.instance_count == old_n
	return {"frames": frames_n, "worst": worst, "held": held}

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	OS.set_environment("PW_CFG_PATH", "user://near_grass_slice_check_cfg.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerSettings.path()))
	PlayerSettings.reload()
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.set_process(false)
	var v: Vegetation = w.vegetation
	v.set_process(false)   # nur diese Pruefung schreitet das Nah-Gras fort

	# Orte mit moeglichst viel Gras suchen (ein Ort ohne Halme wuerde nichts pruefen)
	var p0: Vector3 = w.player.global_position
	var spots: Array = []
	for dx in range(-600, 601, 120):
		for dz in range(-600, 601, 120):
			var p := p0 + Vector3(dx, 0, dz)
			var n := sync_xf(v, p).size()
			spots.append([n, p])
	spots.sort_custom(func(a, b): return a[0] > b[0])
	var best: Array = spots.slice(0, 4)
	check("T476 Testorte haben Nah-Gras (je >= 300 Halme)", best.size() == 4 and int(best[3][0]) >= 300, str(best.map(func(s): return s[0])))

	var diff := 0
	var held_all := true
	var frames_max := 0
	var worst := 0.0
	var mm_ok := true
	var ms_sync := 0.0
	for k in best.size():
		var p: Vector3 = best[k][1]
		var want := sync_xf(v, p)
		var other: Vector3 = best[(k + 1) % best.size()][1]
		sync_xf(v, other)
		var t := Time.get_ticks_usec()
		sync_xf(v, p)
		ms_sync += (Time.get_ticks_usec() - t) / 1000.0
		sync_xf(v, other)   # alte Halme stehen, dann in Scheiben nach p
		var r := run_steps(v, p)
		held_all = held_all and r["held"]
		frames_max = maxi(frames_max, r["frames"])
		worst = maxf(worst, r["worst"])
		if v.near_xf != want:
			diff += 1
		mm_ok = mm_ok and v.grass_near.multimesh.instance_count == want.size()   # Transforms liefert der kopflose Renderer nicht zurueck
	ms_sync /= best.size()
	check("T476 Scheiben = sofort, Instanz fuer Instanz (4 Orte)", diff == 0, "%d Abweichungen" % diff)
	check("T476 groesste Zeit je Bild < 50 %% des sofortigen Aufbaus (%.1f ms)" % ms_sync, worst < 0.5 * ms_sync, "%.1f ms" % worst)
	check("T476 fertig nach <= 80 Bildern (mehr als 1)", frames_max > 1 and frames_max <= 80, "%d Bilder" % frames_max)
	check("T476 bis zum Schluss stehen die alten Halme, dann MultiMesh = near_xf", held_all and mm_ok, "stehen %s, MultiMesh %s" % [str(held_all), str(mm_ok)])

	# --- Bauen mitten im Aufbau ---
	var pa: Vector3 = best[0][1]
	var pb: Vector3 = best[1][1]
	v.follow = w.player
	w.player.global_position = pa
	sync_xf(v, pb)
	v.step_near_grass(pa)
	var started := not v._near_job.is_empty()
	var rect := Rect2(pa.x - 10.0, pa.z - 10.0, 20.0, 20.0)
	var rects: Array[Rect2] = [rect]
	v.apply_blocked(rects, rect)
	var inside := 0
	for x: Transform3D in v.near_xf:
		if rect.has_point(Vector2(x.origin.x, x.origin.z)):
			inside += 1
	for i in 100:
		v.step_near_grass(pa)
	var after := v.near_xf.duplicate()
	var want_blocked := sync_xf(v, pa)
	check("T476 Bauen mitten im Aufbau: Job verworfen, kein Gras in der Sperrzone, danach wie der vollstaendige Aufbau", started and v._near_job.is_empty() and inside == 0 and after == want_blocked and after.size() > 0, "gestartet %s, in der Zone %d, Halme %d / %d" % [str(started), inside, after.size(), want_blocked.size()])
	# --- (4) Bauen und Abriss: kein Neuaufbau am Stueck mehr (das war die 112-252-ms-Modulnachricht im Hub) ---
	w.player.global_position = pa
	var none: Array[Rect2] = []
	v.apply_blocked(none, rect)   # Sperre aus dem vorigen Abschnitt aufheben
	var full := sync_xf(v, pa)
	var t_sync := Time.get_ticks_usec()
	sync_xf(v, pa)
	var ms_full := (Time.get_ticks_usec() - t_sync) / 1000.0
	var t_bl := Time.get_ticks_usec()
	v.apply_blocked(rects, rect)
	var ms_block := (Time.get_ticks_usec() - t_bl) / 1000.0
	var left := 0
	for x: Transform3D in v.near_xf:
		if rect.has_point(Vector2(x.origin.x, x.origin.z)):
			left += 1
	check("T476 Bauen: Gras unter dem Boden sofort weg, Aufruf < 40 %% des Neuaufbaus (%.1f ms)" % ms_full, left == 0 and v.near_xf.size() < full.size() and ms_block < 0.4 * ms_full, "%.1f ms, %d in der Zone, %d -> %d Halme" % [ms_block, left, full.size(), v.near_xf.size()])
	var filtered := v.near_xf.duplicate()
	for i in 100:
		v.step_near_grass(pa)
	check("T476 Bauen: der Neuaufbau in Scheiben ergibt dieselben Halme wie das Filtern", v.near_xf == filtered and v._near_job.is_empty() and not v._near_stale, "%d / %d" % [v.near_xf.size(), filtered.size()])
	v.apply_blocked(none, rect)
	for i in 100:
		v.step_near_grass(pa)
	check("T476 Abriss: die Halme kommen in Scheiben zurueck (gleich wie vor dem Bau)", v.near_xf == full, "%d / %d" % [v.near_xf.size(), full.size()])
	quit(1 if fails > 0 else 0)
