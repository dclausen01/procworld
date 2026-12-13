extends SceneTree

## T381: Jeder Wasserfall endet in Wasser (Becken + Bach), oben weicher Uebergang. Teil 1 misst am Gelaende und an den Netzen (neue Welten,
## fuenf Seeds), Teil 2 spielt Seed 42 mit Fenster (Bilder von oben, unten, der Seite). Gegenprobe: ohne T381 gibt es keine Becken.
const SEEDS := [1337, 514372588, 42, 9001, 7]
var fails := 0
const MAX_DCALLS := 40
const MAX_TRIS := 10000
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func wet(f: HeightField, p: Vector2, min_depth := 0.01) -> bool:
	return f.water_surface_at(p.x, p.y) - f.height_at(p.x, p.y) > min_depth

func geometry() -> void:
	var total := 0
	var diam := INF
	var depth := INF
	var cont: Array[String] = []
	var gap := 0.0
	var dry_end: Array[String] = []
	var over := Vector2(INF, -INF)
	var foam := Vector2(INF, -INF)
	var jump := 0.0
	var thaw: Array[String] = []
	var pools := 0
	for seed_v: int in SEEDS:
		var cfg := WorldConfig.new()
		cfg.world_seed = seed_v
		var f := HeightField.new()
		f.data_only = true
		f.generate(cfg)
		f.make_lakes([])
		var node := Waterfalls.build(f)
		if node == null:
			continue
		for mi in node.get_children():
			var fall: Dictionary = mi.get_meta("fall")
			var tag := "%d/See %d" % [seed_v, fall["lake"]]
			var foot: Vector2 = fall["foot"]
			total += 1
			# Becken: kleinster Durchmesser ueber 8 Achsen, Tiefe in der Mitte
			var d_min := INF
			for k in 8:
				var dir := Vector2.from_angle(k * PI / 8.0)
				var sum := 0.0
				for s: float in [-1.0, 1.0]:
					var r := 0.0
					while r < 6.0 and wet(f, foot + dir * s * r):
						r += 0.05
					sum += r
				d_min = minf(d_min, sum)
			diam = minf(diam, d_min)
			depth = minf(depth, f.water_surface_at(foot.x, foot.y) - f.height_at(foot.x, foot.y))
			# Fortlauf: Becken mit Bach, der bis zu seinem Ziel (hoechstens 60 m geprueft) durchgehend nass ist; sonst steht dort ohnehin ein See/Meer
			if f.standing_water_at(foot.x, foot.y) - f.base_height_at(foot.x, foot.y) < 0.35:
				pools += 1
				var stream: Dictionary = {}
				for r: Dictionary in f.rivers.list if f.rivers != null else []:
					if int(r["lake"]) < 0 and (r["points"] as PackedVector2Array)[0].distance_to(foot) < 0.1:
						stream = r
				if stream.is_empty():
					cont.append(tag + " ohne Bach")
				else:
					var pts: PackedVector2Array = stream["points"]
					var s := 0.0
					for k in range(1, pts.size()):
						s += pts[k - 1].distance_to(pts[k])
						if s > 60.0:
							break
						if not wet(f, pts[k]):
							cont.append("%s trocken bei %.0f m" % [tag, s])
							break
			# Anschluss unten: tiefste Ecken des Bandes
			var arr := (mi as MeshInstance3D).mesh.surface_get_arrays(0)
			var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
			var low := INF
			for k in verts.size():
				if cols[k].r < 0.5:
					low = minf(low, verts[k].y)
			var mid := Vector2.ZERO
			var n_low := 0
			for k in verts.size():
				if cols[k].r < 0.5 and verts[k].y < low + 0.01:
					mid += Vector2(verts[k].x, verts[k].z)
					n_low += 1
			mid /= maxf(n_low, 1)
			if not wet(f, mid, 0.2):
				dry_end.append(tag)
			gap = maxf(gap, absf(low - f.water_surface_at(mid.x, mid.y)))
			print("INFO fuge %s: %.3f m, Quelle %s, Band unten %.2f, Wasser %.2f, Fall top %.2f drop %.1f" % [tag, absf(low - f.water_surface_at(mid.x, mid.y)), str(fall.has("spring")), low, f.water_surface_at(mid.x, mid.y), float(fall["top"]), float(fall["drop"])])
			# Anschluss oben
			var lip: MeshInstance3D = mi.get_node_or_null("Lip")
			if lip == null:
				over = Vector2(0.0, over.y)
				foam = Vector2(0.0, foam.y)
			else:
				var la := lip.mesh.surface_get_arrays(0)
				var lv: PackedVector3Array = la[Mesh.ARRAY_VERTEX]
				var lc: PackedColorArray = la[Mesh.ARRAY_COLOR]
				var rows := Waterfalls.inflow_rows(f, fall)
				var start: Vector2 = fall["edge"] if rows.is_empty() else (fall["inflow"] as PackedVector2Array)[(fall["inflow"] as PackedVector2Array).size() - 1]
				var y0: float = float(fall["top"]) + (0.0 if rows.is_empty() else Waterfalls.IN_LIFT)
				var flow := (foot - start).normalized()
				var back := 0.0
				var f_lo := INF
				var f_hi := -INF
				for k in lv.size():
					var a := (Vector2(lv[k].x, lv[k].z) - start).dot(flow)
					jump = maxf(jump, absf(lv[k].y - y0))
					if lc[k].r < 0.5:
						back = maxf(back, -a)
					else:
						f_lo = minf(f_lo, a)
						f_hi = maxf(f_hi, a)
				over = Vector2(minf(over.x, back), maxf(over.y, back))
				foam = Vector2(minf(foam.x, f_hi - f_lo), maxf(foam.y, f_hi - f_lo))
			# Winter
			f.lakes_frozen = true
			if f.ice_at(foot.x, foot.y) == -INF:
				thaw.append(tag)
			f.lakes_frozen = false
		node.free()
	print("INFO %d Wasserfaelle, davon %d mit gebautem Becken" % [total, pools])
	check("Becken am Fuss: Durchmesser >= 3 m", total >= 10 and diam >= 3.0, "kleinster %.2f m ueber %d Faelle" % [diam, total])
	check("Becken: Tiefe >= 0,35 m", depth >= 0.35, "kleinste %.2f m" % depth)
	check("Wasser laeuft weiter (Bach durchgehend nass oder See/Meer)", cont.is_empty(), str(cont))
	check("Unter dem Bandende ist Wasser", dry_end.is_empty(), str(dry_end))
	check("Anschluss unten: Fuge <= 0,05 m", gap <= 0.05, "groesste %.3f m" % gap)
	check("Anschluss oben: Ueberlappung 0,15-0,3 m", over.x >= 0.15 and over.y <= 0.3, "%.2f..%.2f m" % [over.x, over.y])
	check("Gischtkante 0,2-0,4 m breit", foam.x >= 0.2 and foam.y <= 0.4, "%.2f..%.2f m" % [foam.x, foam.y])
	check("Anschluss oben: Hoehensprung <= 0,05 m", jump <= 0.05, "%.3f m" % jump)
	check("Winter: auch das Becken traegt Eis", thaw.is_empty(), str(thaw))

func shot() -> Image:
	for i in 4:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func count_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.08:
				n += 1
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 540.0)
	await process_frame
	geometry()
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "42", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var t: HeightField = w.terrain
	var streams: Node3D = w.lakes_node.get_node_or_null("Rivers")
	var falls: Node3D = w.lakes_node.get_node_or_null(Waterfalls.NODE_NAME)
	var pool_node: MeshInstance3D = streams.get_node_or_null("Pool0") if streams != null else null
	if pool_node == null or falls == null:
		check("Welt hat Becken mit Wasserflaeche (Gegenprobe: alter Stand hat keine)", false)
		quit(1)
		return
	var pool: Dictionary = t.rivers.pools[0]
	var foot: Vector2 = pool["pos"]
	var level: float = pool["level"]
	var edge: Vector2 = pool["edge"]
	var out := (foot - edge).normalized()
	var side := Vector2(-out.y, out.x)
	var fall_mi: MeshInstance3D = null
	for mi in falls.get_children():
		if (mi.get_meta("fall")["foot"] as Vector2).distance_to(foot) < 0.1:
			fall_mi = mi
	var top: float = fall_mi.get_meta("fall")["top"]
	var p: PlayerController = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)

	# ---- im Becken stehen
	p.position = Vector3(foot.x, level - 0.2, foot.y)
	p.velocity = Vector3.ZERO
	p.reset_fall()
	for i in 40:
		await physics_frame
	check("Im Becken watet man (Fuesse unter Wasser, kein Schwimmen)", p.in_water and not p.swimming and p.position.y < level - 0.3, "Fuesse %.2f m unter dem Spiegel" % (level - p.position.y))

	p.set_physics_process(false)
	w.vegetation.visible = false
	w.flowers.visible = false
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	w.set_process(false)
	w._set_water("time_override", 0.5)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://docs/bilder/t381"))
	var mid := Vector3(foot.x, level, foot.y)
	var views := {
		"oben": [mid + Vector3(out.x * 5.0, 9.0, out.y * 5.0), mid],
		"unten": [mid + Vector3(out.x * 9.0, 3.0, out.y * 9.0), mid + Vector3(0, (top - level) * 0.4, 0)],
		"seite": [mid + Vector3(side.x * 10.0, 5.0, side.y * 10.0), mid + Vector3(0, 1.5, 0)],
	}
	var seen := {}
	for v: String in views:
		cam.look_at_from_position(views[v][0], views[v][1])
		var a := await shot()
		a.save_png("res://docs/bilder/t381/t381_%s.png" % v)
		pool_node.visible = false
		var b := await shot()
		pool_node.visible = true
		seen[v] = count_diff(a, b)
	check("Wasser des Beckens im Bild (von oben >= 1500 Bildpunkte)", int(seen["oben"]) >= 1500, str(seen))

	# ---- oberer Anschluss im Bild: am durchsichtigen Ende darf sich die Seefarbe hoechstens um 3 % aendern, am Saum muss es heller sein
	var lip: MeshInstance3D = fall_mi.get_node("Lip")
	var rows := Waterfalls.inflow_rows(t, fall_mi.get_meta("fall"))
	var way: PackedVector2Array = fall_mi.get_meta("fall").get("inflow", PackedVector2Array())
	var start: Vector2 = edge if rows.is_empty() else way[way.size() - 1]
	var y0 := top if rows.is_empty() else top + Waterfalls.IN_LIFT
	var flow := (foot - start).normalized()
	var s3 := Vector3(start.x, y0, start.y)
	# Blick 1,2 m neben die Schwelle: in der Bildmitte laegen Fadenkreuz und Hinweistext ueber den Messpunkten
	var aside := Vector3(-flow.y, 0.0, flow.x) * 1.2
	cam.look_at_from_position(s3 + Vector3(flow.x * 1.2, 2.2, flow.y * 1.2) + aside, s3 + aside)
	var with_lip := await shot()
	with_lip.save_png("res://docs/bilder/t381/t381_kante.png")
	lip.visible = false
	var no_lip := await shot()
	lip.visible = true
	var worst := 0.0
	var bright := 0.0
	var cross := Vector2(-flow.y, flow.x)
	for k in 7:
		var o := cross * (k - 3) * 0.2
		var q := start - flow * (Waterfalls.LIP_OVERLAP - 0.02) + o
		var px := Vector2i(cam.unproject_position(Vector3(q.x, y0 + 0.02, q.y)))
		var c := with_lip.get_pixelv(px)
		var d := no_lip.get_pixelv(px)
		worst = maxf(worst, (absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b)) / 3.0)
		var fq := start + flow * 0.05 + o
		var fp := Vector2i(cam.unproject_position(Vector3(fq.x, y0 + 0.02, fq.y)))
		bright += (with_lip.get_pixelv(fp).get_luminance() - no_lip.get_pixelv(fp).get_luminance()) / 7.0
	check("Oben im Bild: am Seeanschluss Farbabweichung <= 3 %", worst <= 0.03, "%.1f %%" % (worst * 100.0))
	check("Oben im Bild: Gischtkante sichtbar heller", bright >= 0.04, "+%.3f Helligkeit" % bright)

	# ---- Bildzeit mit und ohne das Neue
	cam.look_at_from_position(views["unten"][0], views["unten"][1])
	var added: Array[Node3D] = []   # nur was T381 hinzufuegt: Becken, Baeche vom Becken, Saum (die Fluesse selbst zaehlen bei T380)
	for k in t.rivers.pools.size():
		added.append(streams.get_node("Pool%d" % k))
	for k in t.rivers.list.size():
		if int(t.rivers.list[k]["lake"]) < 0 and streams.has_node("River%d" % k):
			added.append(streams.get_node("River%d" % k))
	for mi in falls.get_children():
		if mi.has_node("Lip"):
			added.append(mi.get_node("Lip"))
	# T417: Urteil ueber die Arbeit (Draw Calls, Dreiecke je Bild, mit/ohne das Neue), nicht ueber die Wanduhr (llvmpipe rauscht 3-8 %): die Zeit bleibt Hinweis
	var cost := [[0.0, 0.0], [0.0, 0.0]]
	var times := [[], []]
	for round_i in 12:
		for on in 2:
			for n: Node3D in added:
				n.visible = on == 1
			await shot()
			cost[on] = [float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)), float(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))]
			var t0 := Time.get_ticks_usec()
			for i in 3:
				await process_frame
				await RenderingServer.frame_post_draw
			(times[on] as Array).append((Time.get_ticks_usec() - t0) / 3000.0)
	for on in 2:
		(times[on] as Array).sort()
	var ratio: float = times[1][6] / times[0][6]
	var dcalls: float = cost[1][0] - cost[0][0]
	var dtris: float = cost[1][1] - cost[0][1]
	print("INFO Bildzeit (nur Hinweis): %.0f -> %.0f ms (%.3f)" % [times[0][6], times[1][6], ratio])
	check("Arbeit je Bild durch das Neue: <= %d Draw Calls und <= %d Dreiecke" % [MAX_DCALLS, MAX_TRIS], dcalls <= MAX_DCALLS and dtris <= MAX_TRIS, "+%d Draw Calls (%d Knoten), +%d Dreiecke" % [dcalls, added.size(), dtris])

	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
