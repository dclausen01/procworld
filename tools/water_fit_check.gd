extends SceneTree

## T442: Wasser traegt (nichts schwimmt), Felsen im Fluss, Faelle nur an tragender Kante. Aufruf ueber tools/water_fit_check.sh.
## Je Welt (Seed, Welt "klein") gemessen, alle Zahlen aus dem erzeugten Hoehenfeld und den echten Wassernetzen (w.lakes_node), nicht aus den Formeln der Korrektur:
##  (1) Seen: Randpunkte der Seeflaeche (Kanten, die nur ein Dreieck haben): Spiegel - Gelaende (Dreiecksinterpolation wie das Gelaendemesh) <= 0,10 m; erlaubter Rest
##      0,5 % der Randpunkte (Gitterdiagonale: ein tiefer Punkt, der nur ueber die Diagonale des Dreiecks am See haengt; der See selbst ist ueber 4er-Nachbarn gefuellt).
##  (2) Becken ("Pool"): aeussere Punktreihe (Beckenrand) gegen Gelaende, See, Flusswasser: <= 0,10 m.
##  (3) Gischtring (24 Punkte auf RING_OUT um den Fuss) gegen Gelaende/See/Fluss/Becken: <= 0,10 m.
##  (4) Faelle (Ueberlauf, Quelle, Kaskade): links/rechts (1 m seitlich) und hinten (1 m) der Oberkante: Gelaende (im See Spiegel) >= Kante - 0,15 m.
##  (5) Quellen: >= 1 je Welt.
##  (6) Felsen (rock_xf): 0 in/an Fluss, Becken oder See (9 Punkte, Radius 0,5 m).
## Gegenprobe: Korrekturen ausgeschaltet (LakeMap.require_support/fit_edges, Rivers.fit_pools, Vegetation.rocks_dry) -> jede Zeile mindestens 1 Treffer.
## (7) Bild: Wasser magenta, Himmel gruen, von der Seite auf ein Becken am Hang; unter der Wasserkante (3 Pixel) darf kein Himmel stehen.
const SEEDS := [1337, 42, 9001, 7, 2024, 31337]
const FALL_SEEDS := 3
const TOL := 0.10
const SUPPORT := 0.15
const LAKE_REST := 0.005
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func set_fixes(on: bool) -> void:
	LakeMap.require_support = on
	LakeMap.fit_edges = on
	Rivers.fit_pools = on
	Vegetation.rocks_dry = on

func build(seed_v: int) -> bool:
	if w != null:
		w.queue_free()
		await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", str(seed_v), "--world", "klein"])
	root.add_child(w)
	var ok: bool = await ToolGuard.await_world(self, w)
	await frames(2)
	return ok

func tri_h(f: HeightField, x: float, z: float) -> float:
	var n := f.config.resolution
	var fx := x / f.cell + n * 0.5
	var fz := z / f.cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var tx := clampf(fx - float(i), 0.0, 1.0)
	var tz := clampf(fz - float(j), 0.0, 1.0)
	var a := f.heights[j * n + i]
	var b := f.heights[j * n + i + 1]
	var c := f.heights[(j + 1) * n + i]
	var d := f.heights[(j + 1) * n + i + 1]
	if tx + tz <= 1.0:
		return a + (b - a) * tx + (c - a) * tz
	return d + (b - d) * (1.0 - tz) + (c - d) * (1.0 - tx)

func key(v: Vector3) -> String:
	return "%d,%d,%d" % [roundi(v.x * 100), roundi(v.y * 100), roundi(v.z * 100)]

func river_level(f: HeightField, x: float, z: float) -> float:
	if f.rivers == null:
		return -INF
	var q: Vector2 = f.rivers.nearest(x, z)
	return q.y if q.x <= Rivers.WET_HALF else -INF

## Randpunkte einer Netzflaeche (Weltkoordinaten): Punkte an Kanten, die nur ein Dreieck haben.
func rim_points(mi: MeshInstance3D) -> Array:
	var arr := mi.mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ix = arr[Mesh.ARRAY_INDEX]
	if ix == null:
		return []
	var cnt := {}
	for t in range(0, ix.size(), 3):
		for e in 3:
			var ku := key(vs[ix[t + e]])
			var kv := key(vs[ix[t + (e + 1) % 3]])
			var ek := (ku + "|" + kv) if ku < kv else (kv + "|" + ku)
			cnt[ek] = int(cnt.get(ek, 0)) + 1
	var pts := {}
	for t in range(0, ix.size(), 3):
		for e in 3:
			var u: int = ix[t + e]
			var v2: int = ix[t + (e + 1) % 3]
			var ku := key(vs[u])
			var kv := key(vs[v2])
			var ek := (ku + "|" + kv) if ku < kv else (kv + "|" + ku)
			if cnt[ek] == 1:
				pts[ku] = mi.global_transform * vs[u]
				pts[kv] = mi.global_transform * vs[v2]
	return pts.values()

## Messwerte einer Welt.
func measure(seed_v: int) -> Dictionary:
	var f: HeightField = w.terrain
	var r := {"seed": seed_v, "lake_pts": 0, "lake_over": 0, "lake_max": 0.0, "pools": 0, "pool_pts": 0, "pool_over": 0, "pool_max": 0.0, "ring_pts": 0, "ring_over": 0,
		"falls": 0, "fall_bad": 0, "springs": 0, "rocks": 0, "rock_wet": 0}
	for mi in (w.lakes_node as Node3D).get_children():
		if mi is MeshInstance3D and mi.name.begins_with("Lake"):
			for p: Vector3 in rim_points(mi):
				var g := p.y - tri_h(f, p.x, p.z)
				r["lake_pts"] += 1
				r["lake_max"] = maxf(r["lake_max"], g)
				if g > TOL:
					r["lake_over"] += 1
	var rivers_node := (w.lakes_node as Node3D).get_node_or_null("Rivers")
	if rivers_node != null:
		for mi in rivers_node.get_children():
			if mi is MeshInstance3D and mi.name.begins_with("Pool"):
				r["pools"] += 1
				var vs: PackedVector3Array = (mi as MeshInstance3D).mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var c := vs[0]
				for q in range(vs.size() - 28, vs.size()):   # aeusserste Punktreihe
					var p := vs[q]
					if Vector2(p.x - c.x, p.z - c.z).length() < 0.3:
						continue
					var sup := maxf(f.height_at(p.x, p.z), river_level(f, p.x, p.z))
					if f.lake_id_at(p.x, p.z) >= 0:
						sup = maxf(sup, f.standing_water_at(p.x, p.z))
					r["pool_pts"] += 1
					r["pool_max"] = maxf(r["pool_max"], p.y - sup)
					if p.y - sup > TOL:
						r["pool_over"] += 1
	for fl: Dictionary in f.lake_map.falls:
		var ft: Vector2 = fl["foot"]
		var by := Waterfalls.sole(f, ft) + Waterfalls.RING_UP
		for k in 24:
			var a := TAU * k / 24.0
			var q := ft + Vector2(cos(a), sin(a)) * Waterfalls.RING_OUT
			var sup := maxf(f.height_at(q.x, q.y), river_level(f, q.x, q.y))
			if f.lake_id_at(q.x, q.y) >= 0:
				sup = maxf(sup, f.standing_water_at(q.x, q.y))
			if f.rivers != null:
				for pl in f.rivers.pools:   # ein Becken, das an dieser Stelle gezeichnet wird (Ufer in dieser Richtung), traegt den Ring
					var pc: Vector2 = pl["pos"]
					var ang := atan2(q.y - pc.y, q.x - pc.x)
					if q.distance_to(pc) <= Rivers.POOL_WET and q.distance_to(pc) <= f.rivers.pool_edge_radius(f, pc, ang, float(pl["level"]) - 0.005):
						sup = maxf(sup, float(pl["level"]))
			r["ring_pts"] += 1
			if by - sup > TOL:
				r["ring_over"] += 1
	for grp: Array in [f.lake_map.falls, f.lake_map.cascades]:
		for o: Dictionary in grp:
			r["falls"] += 1
			if o.get("spring", false):
				r["springs"] += 1
			var d := Vector2(o["dir"])
			var e: Vector2 = o["edge"]
			var perp := Vector2(-d.y, d.x)
			var top: float = o["top"]
			var bad := false
			for q: Vector2 in [e + perp, e - perp, e - d]:
				var sup := f.base_height_at(q.x, q.y)
				if f.lake_id_at(q.x, q.y) >= 0:
					sup = maxf(sup, f.standing_water_at(q.x, q.y))
				if sup < top - SUPPORT:
					bad = true
			if bad:
				r["fall_bad"] += 1
	for xf: Transform3D in w.vegetation.rock_xf:
		r["rocks"] += 1
		var wet := false
		for k in 9:
			var p := Vector2(xf.origin.x, xf.origin.z)
			if k > 0:
				var a := TAU * float(k - 1) / 8.0
				p += Vector2(cos(a), sin(a)) * 0.5
			if f.rivers != null and f.rivers.wet(p.x, p.y):
				wet = true
			if f.lake_id_at(p.x, p.y) >= 0 and f.height_at(p.x, p.y) < f.standing_water_at(p.x, p.y):
				wet = true
		if wet:
			r["rock_wet"] += 1
	return r

func line(r: Dictionary) -> String:
	return "Seed %d: Seen %d Randpunkte, %d ueber 0,10 (max %.2f m) | Becken %d, Rand %d Punkte, %d ueber (max %.2f m) | Ring %d Punkte, %d ueber | Faelle %d (Quellen %d), ohne Auflage %d | Felsen %d, im Wasser %d" % [
		r["seed"], r["lake_pts"], r["lake_over"], r["lake_max"], r["pools"], r["pool_pts"], r["pool_over"], r["pool_max"], r["ring_pts"], r["ring_over"], r["falls"], r["springs"], r["fall_bad"], r["rocks"], r["rock_wet"]]

## ---------------------------------------------------------------- Bild
## Das Becken und ein Gelaendestueck (Radius PATCH_R um die Beckenmitte, aus height_at) werden getrennt gerendert, je Pixel als Tiefe (Meter/16) in R, Hintergrund gruen.
## Die Kamera haengt ausserhalb am am tiefsten abfallenden Ufer, knapp ueber dem Spiegel, und blickt auf den Beckenrand. Unter der unteren Wasserkante jeder Bildspalte
## (2 Pixel tiefer) steht im Gelaendebild entweder nichts (Himmel/Hintergrund) oder Gelaende; liegt es mehr als GAP_M weiter weg als die Wasserkante, hat das Wasser dort
## kein Gelaende darunter (schwimmende Silhouette). Gezaehlt werden Spalten.
const PATCH_R := 4.0
const GAP_M := 0.5
const DEPTH_SHADER := "shader_type spatial;\nrender_mode unshaded, cull_disabled;\nvoid fragment() { ALBEDO = vec3(length(VERTEX) / 16.0, 0.0, 0.0); }\n"

func depth_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = DEPTH_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	return m

func patch_mesh(f: HeightField, c: Vector2) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var step := 0.25
	var m := int(PATCH_R / step)
	for j in range(-m, m):
		for i in range(-m, m):
			var q := [Vector2(i, j), Vector2(i + 1, j), Vector2(i, j + 1), Vector2(i + 1, j + 1)]
			var v: Array = []
			for e: Vector2 in q:
				var x := c.x + e.x * step
				var z := c.y + e.y * step
				v.append(Vector3(x, f.height_at(x, z), z))
			if Vector2((v[0] as Vector3).x - c.x, (v[0] as Vector3).z - c.y).length() > PATCH_R:
				continue
			for k: int in [0, 2, 1, 1, 2, 3]:
				st.add_vertex(v[k])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = depth_mat()
	return mi

func steepest_away(f: HeightField, pool: Dictionary) -> float:
	var c: Vector2 = pool["pos"]
	var lvl: float = pool["level"]
	var best_a := 0.0
	var best := -INF
	for k in 36:
		var a := TAU * k / 36.0
		var p := c + Vector2(cos(a), sin(a)) * (Rivers.POOL_WET + 0.1)
		var drop := lvl - f.height_at(p.x, p.y)
		if drop > best:
			best = drop
			best_a = a
	return best_a

func grab() -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func image_probe(label: String, a_far: float = NAN, off_deg: float = 0.0) -> Array:
	var f: HeightField = w.terrain
	if f.rivers == null or f.rivers.pools.is_empty():
		return [0, 0, 0.0]
	var pool: Dictionary = f.rivers.pools[0]
	if is_nan(a_far):
		a_far = steepest_away(f, pool)
	var c: Vector2 = pool["pos"]
	var lvl: float = pool["level"]
	root.disable_3d = false
	for ch in w.get_children():
		if ch is Node3D:
			(ch as Node3D).visible = false
	var lakes := w.lakes_node as Node3D
	lakes.visible = true
	for ch in lakes.get_children():
		(ch as Node3D).visible = false
	var rv := lakes.get_node("Rivers") as Node3D
	rv.visible = true
	for ch in rv.get_children():
		(ch as Node3D).visible = false
	var pn := rv.get_node("Pool0") as MeshInstance3D
	pn.visible = true
	pn.material_override = depth_mat()
	var patch := patch_mesh(f, c)
	w.add_child(patch)
	w.env.background_mode = Environment.BG_COLOR
	w.env.background_color = Color(0, 1, 0)
	w.env.fog_enabled = false
	w.env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	w._hud_layer.visible = false
	w.player.set_physics_process(false)
	w.set_process(false)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.fov = 40.0
	cam.current = true
	a_far += deg_to_rad(off_deg)
	var out := c + Vector2(cos(a_far), sin(a_far)) * 8.0
	cam.global_position = Vector3(out.x, lvl + 0.35, out.y)
	cam.look_at(Vector3(c.x + cos(a_far) * 2.4, lvl - 0.2, c.y + sin(a_far) * 2.4))
	patch.visible = false
	var img_w := await grab()
	patch.visible = true
	pn.visible = false
	var img_t := await grab()
	var water := 0
	var gap := 0
	for x in img_w.get_width():
		var last := -1
		for y in img_w.get_height():
			var px := img_w.get_pixel(x, y)
			if px.g < 0.5 and px.r > 0.01:
				last = y
				water += 1
		if last < 0:
			continue
		var dw := img_w.get_pixel(x, last).r * 16.0
		var t := img_t.get_pixel(x, mini(last + 2, img_t.get_height() - 1))
		if t.g > 0.5 and t.r < 0.1:
			gap += 1   # nichts darunter
		elif t.r * 16.0 - dw > GAP_M:
			gap += 1   # Gelaende erst deutlich weiter hinten
	img_w.save_png((OS.get_environment("PW_SHOT_DIR") if OS.get_environment("PW_SHOT_DIR") != "" else "user:/") + "/water_fit_%s_w.png" % label)
	img_t.save_png((OS.get_environment("PW_SHOT_DIR") if OS.get_environment("PW_SHOT_DIR") != "" else "user:/") + "/water_fit_%s_t.png" % label)
	print("INFO Bildprobe ", label, ": Wasserpixel ", water, ", Spalten ohne Gelaende unter der Wasserkante ", gap, ", Blick von ", snappedf(rad_to_deg(a_far), 1.0), " Grad")
	cam.queue_free()
	patch.queue_free()
	root.disable_3d = true
	return [water, gap, a_far]

func _lines(res_new: Array, res_old: Array) -> void:
	var sum := func(arr: Array, k: String, upto: int = 99) -> float:
		var t := 0.0
		for i in mini(arr.size(), upto):
			t += float(arr[i][k])
		return t
	var lp_new: float = sum.call(res_new, "lake_pts")
	var lo_new: float = sum.call(res_new, "lake_over")
	var lo_old: float = sum.call(res_old, "lake_over")
	var lp_old: float = sum.call(res_old, "lake_pts")
	check("Seen: Randpunkte ueber 0,10 m <= 0,5 %% (%d von %d)" % [lo_new, lp_new], lp_new > 0 and lo_new / lp_new <= LAKE_REST, "%.2f %%" % (100.0 * lo_new / maxf(lp_new, 1.0)))
	check("Gegenprobe Seen (Korrektur aus): Randpunkte ueber 0,10 m >= 5 %", lp_old > 0 and lo_old / lp_old >= 0.05, "%d von %d = %.1f %%" % [lo_old, lp_old, 100.0 * lo_old / maxf(lp_old, 1.0)])
	check("Becken: Rand ueber 0,10 m = 0 (6 Welten, %d Becken)" % sum.call(res_new, "pools"), sum.call(res_new, "pool_over") == 0 and sum.call(res_new, "pools") >= 6, "Randpunkte %d, max %.2f m" % [sum.call(res_new, "pool_pts"), res_new.map(func(x): return x["pool_max"]).max()])
	check("Gegenprobe Becken: mindestens 1 Randpunkt ueber 0,10 m", sum.call(res_old, "pool_over") >= 1, "%d Randpunkte, max %.2f m" % [sum.call(res_old, "pool_over"), res_old.map(func(x): return x["pool_max"]).max()])
	check("Gischtring: 24 Punkte je Fall ueber 0,10 m = 0", sum.call(res_new, "ring_over") == 0 and sum.call(res_new, "ring_pts") > 0, "%d Punkte" % sum.call(res_new, "ring_pts"))
	check("Faelle (Ueberlauf, Quelle, Kaskade) ohne Auflage = 0 (3 Seeds, %d Faelle)" % sum.call(res_new, "falls", FALL_SEEDS), sum.call(res_new, "fall_bad", FALL_SEEDS) == 0 and sum.call(res_new, "falls", FALL_SEEDS) >= 3, "")
	check("Gegenprobe Faelle: mindestens 1 Fall ohne Auflage", sum.call(res_old, "fall_bad", FALL_SEEDS) >= 1, "%d von %d" % [sum.call(res_old, "fall_bad", FALL_SEEDS), sum.call(res_old, "falls", FALL_SEEDS)])
	var spring_ok := true
	for r: Dictionary in res_new:
		if int(r["springs"]) < 1:
			spring_ok = false
	check("Quellen bleiben: mindestens 1 je Welt (6 Welten)", spring_ok, str(res_new.map(func(x): return x["springs"])))
	check("Felsen in/an Fluss, Becken, See = 0 (6 Welten, %d Felsen)" % sum.call(res_new, "rocks"), sum.call(res_new, "rock_wet") == 0 and sum.call(res_new, "rocks") > 3000, "")
	check("Gegenprobe Felsen: mindestens 1 im Wasser", sum.call(res_old, "rock_wet") >= 1, "%d" % sum.call(res_old, "rock_wet"))

func _image_part() -> void:
	# ------------------------------------------------ Bild: Seed mit Becken, alt gegen neu
	var img_seed := 42
	set_fixes(false)
	if not await build(img_seed):
		return
	var old_img := await image_probe("alt")   # Blick auf das am tiefsten abfallende Ufer: nur Info (dort verlaesst der Bach das Becken / fehlt das Ufer)
	var a_far: float = old_img[2]
	var old_gap := 0
	var old_water := int(old_img[0])
	for od in [90.0, 180.0, 270.0]:   # von den drei anderen Seiten: dort steht das Ufer, das Wasser muss aufliegen
		var r := await image_probe("alt%d" % int(od), a_far, od)
		old_gap += int(r[1])
	set_fixes(true)
	if not await build(img_seed):
		return
	var new_img := await image_probe("neu", a_far)
	var new_gap := 0
	var new_water := int(new_img[0])
	for od in [90.0, 180.0, 270.0]:
		var r := await image_probe("neu%d" % int(od), a_far, od)
		new_gap += int(r[1])
		new_water += int(r[0])
	check("Bild: Becken ist im Bild (alt %d, neu %d Pixel, 4 Ansichten)" % [old_water, new_water], old_water > 200 and new_water > 200, "")
	check("Bild neu: unter der Wasserkante liegt Gelaende (3 Ansichten, Spalten ohne Gelaende darunter: %d)" % new_gap, new_gap == 0, "")
	check("Gegenprobe Bild alt: mindestens 1 Spalte ohne Gelaende unter dem Wasser", old_gap >= 1, "%d Spalten" % old_gap)
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	var res_new := []
	var res_old := []
	root.disable_3d = true
	var only_img := "bild" in OS.get_cmdline_user_args()   # Entwicklung: nur die Bildprobe
	set_fixes(true)
	for sd: int in ([] if only_img else SEEDS):
		if not await build(sd):
			return
		var r := measure(sd)
		res_new.append(r)
		print("NEU  ", line(r))
	set_fixes(false)
	for sd: int in ([] if only_img else SEEDS):
		if not await build(sd):
			return
		var r := measure(sd)
		res_old.append(r)
		print("ALT  ", line(r))
	if not only_img:
		_lines(res_new, res_old)
	await _image_part()
