extends SceneTree

## T206: Bauten nach Hin- und Rueckreise WO und WIE vorher (kleine Welt, Seed 1337). Modus aus den Argumenten: ohne --hub Einzelspiel, mit --hub Koop
## (eigener Hub vom .sh; --old-hub nur fuer den Vergleich mit dem Hub vor T188a). Haus in (0,0): Steinboden, vier Steinwaende (zwei gedreht), Tuer und Fenster
## in der Steinwand (Wandart), Decke, Schieferschraege gedreht. In (1,0) ein zweites Haus an anderer lokaler Stelle.
## Je Segment vor dem Wechsel die vollstaendige Liste (uid, id, Position, Drehung, Wandart, Hoehe ueber Gelaende); nach Hin- und Rueckreise:
## gleiche Menge (jede uid genau einmal, keine Fremdmodule), Position <= 0,01 m, Drehung exakt, Wandart gleich, Hoehe ueber Gelaende <= 0,05 m;
## Modulknoten im Szenenbaum = Modulzahl; Pixelprobe (nur Bauteile, Ebene 20, eigener Viewport) an drei Stellen der (1,0)-Bauten in (0,0): 0 Pixel;
## Bild des eigenen Hauses (nur Bauteile) vor/nach: 0 Pixel Unterschied. Zweiter Durchlauf ebenso. Render 155_rueckkehr_haus.
## Nachtrag: Hangplatte (Steinboden an 0,8-1,6 m Gefaelle): Schnittwand (T82) und Unterbau je Bodenplatte vor/nach gleich (<= 0,01 m, gleiche Vertex-Zahl),
## Schnitthoehe <= Plattendicke + Gelaendeabfall + 0,05 m; Bild der Hangplatte von der Talseite <= 2 % anders.
const MARK := 1 << 19
var fails := 0
var w: Node
var hub_mode := false
var start_sh := ""
var hub_pid := -1
var vp: SubViewport
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func wait_until(cond: Callable, timeout_s := 15.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func flat_site(from: Vector2) -> Vector2:
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var h: float = w.terrain.height_at(p.x, p.y)
			var ok: bool = h > w.terrain.water_level + 1.5
			for gx in [-5.0, 0.0, 5.0]:
				for gz in [-5.0, 0.0, 5.0]:
					if absf(w.terrain.height_at(p.x + gx, p.y + gz) - h) > 0.4:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
		r += 6.0
	return from

## Hangstelle: Gelaende faellt ueber die 4-m-Platte um 0,8 .. 1,6 m (nicht im Wasser). Vector2.INF = keine.
func slope_site(from: Vector2) -> Vector2:
	for r in range(12, 300, 3):
		for k in 32:
			var p := from + Vector2.from_angle(TAU * k / 32.0) * r
			p = Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
			var hs := []
			for gx in [-2.0, 0.0, 2.0]:
				for gz in [-2.0, 0.0, 2.0]:
					hs.append(w.terrain.height_at(p.x + gx, p.y + gz))
			var drop: float = hs.max() - hs.min()
			if drop >= 0.8 and drop <= 1.6 and hs.min() > w.terrain.water_level + 1.0:
				return p
	return Vector2.INF

## T206-Nachtrag: Schnittwand (T82, "Cut") und Unterbau einer Bodenplatte: Vertex-Zahl, groesste Hoehe der Schnittwand ueber der Plattenoberseite,
## Hoehe des Unterbaus; dazu die Obergrenze Plattendicke + Gelaendeabfall unter der Grundflaeche + 0,05 m.
func floor_cut(p: Dictionary) -> Dictionary:
	var r := Recipes.find(p["id"])
	var fb: Dictionary = r["boxes"][0]
	var top_y: float = p["pos"].y + float(fb["c"].y) + float(fb["s"].y) * 0.5
	var lo := INF
	var hi := -INF
	for gx in range(-4, 5):
		for gz in range(-4, 5):
			var h: float = w.terrain.height_at(p["pos"].x + gx * 0.5, p["pos"].z + gz * 0.5)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	var n := 0
	var depth := 0.0
	var node: Node3D = w.builder._nodes.get(int(p["uid"]))
	var cut := node.get_node_or_null("Cut") as MeshInstance3D if node != null else null
	if cut != null and cut.mesh != null:
		var arr: Array = cut.mesh.surface_get_arrays(0)
		var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		n = vs.size()
		for v in vs:
			depth = maxf(depth, v.y - (top_y - float(p["pos"].y)))
	var sup: Dictionary = w.builder.support_of(p)
	return {"cut_n": n, "cut_h": depth, "sup_h": float(sup["s"].y) if not sup.is_empty() else 0.0, "bound": float(fb["s"].y) + (hi - lo) + 0.05}

func place(id: StringName, at: Vector3, rot: int) -> void:
	var n0: int = w.builder.pieces.size()
	var rev0: int = w.builder.revision
	w.builder.place(id, at, rot)
	if hub_mode:
		await wait_until(func(): return w.builder.revision != rev0 and (w.builder.pieces.size() != n0 or Recipes.find(id).has("replaces")), 10.0)
		await frames(2)

## Haus an c: Steinboden, vier Steinwaende (Seitenwaende gedreht), Tuer und Fenster in Steinwaenden (ersetzen je eine Wand), Decke, Schieferschraege gedreht:
## mit Werkbank 8 Module.
func build_house(c: Vector2) -> void:
	w.player.place_at(c.x + 6.0, c.y + 6.0)
	await place(&"workbench", Vector3(c.x + 6.0, w.terrain.height_at(c.x + 6.0, c.y + 4.0), c.y + 4.0), 0)
	await place(&"stonefloor", Vector3(c.x, w.terrain.height_at(c.x, c.y), c.y), 0)
	var fl := {}
	for p in w.builder.pieces:
		if p["id"] == &"stonefloor" and Vector2(p["pos"].x, p["pos"].z).distance_to(c) < 0.5:
			fl = p
	var ft: float = fl["pos"].y + Recipes.height(Recipes.find(&"stonefloor"))
	for spec in [[Vector3(0, 0, -2), 0], [Vector3(0, 0, 2), 0], [Vector3(-2, 0, 0), 1], [Vector3(2, 0, 0), 1]]:
		await place(&"stonewall", Vector3(c.x, ft, c.y) + spec[0], spec[1])
	await place(&"door", Vector3(c.x, ft + 1.0, c.y + 2.0), 0)
	await place(&"window", Vector3(c.x + 2.0, ft + 1.5, c.y), 1)
	await place(&"ceiling", Vector3(c.x, ft + 3.0, c.y - 1.8), 0)
	var ct := ft + 3.0 + Recipes.height(Recipes.find(&"ceiling"))
	await place(&"slateroof", Vector3(c.x, ct, c.y), 1)

func snapshot() -> Dictionary:
	var out := {}
	for p in w.builder.pieces:
		var pos: Vector3 = p["pos"]
		out[int(p["uid"])] = {"id": str(p["id"]), "pos": pos, "rot": int(p["rot"]), "frame": str(p.get("frame", "")), "hg": pos.y - w.terrain.height_at(pos.x, pos.z)}
		if Recipes.is_floor(Recipes.find(p["id"])):
			out[int(p["uid"])].merge(floor_cut(p))
	return out

func module_nodes() -> int:
	var n := 0
	for ch in w.builder.get_children():
		if ch != w.builder._ghost and ch != w.builder._old_ghost and not ch.is_queued_for_deletion():
			n += 1
	return n

## Vergleich: {missing, extra, dup, dpos (max), drot, dframe, dhg (max), detail fuer die Stichprobe}
func compare(before: Dictionary, after: Dictionary) -> Dictionary:
	var uids: Array = w.builder.pieces.map(func(p): return int(p["uid"]))
	var seen := {}
	for u in uids:
		seen[u] = true
	var dup: int = uids.size() - seen.size()
	var missing := before.keys().filter(func(u): return not after.has(u))
	var extra := after.keys().filter(func(u): return not before.has(u))
	var dpos := 0.0
	var dhg := 0.0
	var drot := 0
	var dframe := 0
	var dcut := 0.0
	var dcut_n := 0
	var cut_over := []
	for u in after:
		if after[u].has("cut_h") and float(after[u]["cut_h"]) > float(after[u]["bound"]) + 1e-4:
			cut_over.append([u, snappedf(float(after[u]["cut_h"]), 0.01), snappedf(float(after[u]["bound"]), 0.01)])
	for u in before:
		if not after.has(u):
			continue
		var a: Dictionary = before[u]
		var b: Dictionary = after[u]
		dpos = maxf(dpos, (a["pos"] as Vector3).distance_to(b["pos"]))
		dhg = maxf(dhg, absf(float(a["hg"]) - float(b["hg"])))
		drot += 1 if a["rot"] != b["rot"] else 0
		dframe += 1 if a["frame"] != b["frame"] or a["id"] != b["id"] else 0
		if a.has("cut_h") and b.has("cut_h"):
			dcut = maxf(dcut, maxf(absf(float(a["cut_h"]) - float(b["cut_h"])), absf(float(a["sup_h"]) - float(b["sup_h"]))))
			dcut_n += 1 if a["cut_n"] != b["cut_n"] else 0
	return {"missing": missing, "extra": extra, "dup": dup, "dpos": dpos, "dhg": dhg, "drot": drot, "dframe": dframe, "dcut": dcut, "dcut_n": dcut_n, "cut_over": cut_over}

func mark_builder() -> void:
	for n in w.builder.find_children("*", "VisualInstance3D", true, false):
		(n as VisualInstance3D).layers = MARK

func builder_image(at: Vector3, from: Vector3) -> Image:
	mark_builder()
	cam.global_position = from
	cam.look_at(at, Vector3.UP)
	await frames(4)
	return vp.get_texture().get_image()

static func lit(img: Image) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 0.03:
				n += 1
	return n

static func img_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.0:
				n += 1
	return n

## Koop: Hub neu starten (wie ein Neustart auf dem Server) und warten, bis der Client wieder verbunden ist und den Stand seines Segments hat.
func restart_hub() -> bool:
	if hub_pid <= 0:
		return true
	OS.execute("kill", ["-TERM", str(hub_pid)])
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(hub_pid) and Time.get_ticks_msec() - t0 < 10000:
		await create_timer(0.1).timeout
	await wait_until(func(): return not w.hub.online, 15.0)
	hub_pid = OS.create_process("bash", [start_sh])
	var ok: bool = await wait_until(func(): return w.hub.online and w.builder.net_active, 40.0)
	await create_timer(2.0).timeout
	return ok

func go(ij: Vector2i) -> bool:
	var sg: Segments = w.segments
	var n0 := sg.switches
	if hub_mode:
		var dir := ij - sg.cur
		w.player.position = Vector3(float(dir.x) * (sg.spacing * 0.5 + 450.0), w.terrain.water_level - 0.6, float(dir.y) * (sg.spacing * 0.5 + 450.0))
		var ok: bool = await wait_until(func(): return sg.cur == ij, 180.0)
		var sp: Vector2 = w.terrain.find_spawn()
		w.player.place_at(sp.x, sp.y)
		await wait_until(func(): return w.hub_seg_states > 0 and w.creatures.hub_mode, 30.0)
		await create_timer(1.5).timeout
		return ok
	sg.force_switch(ij)
	var sp2: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp2.x, sp2.y)
	await frames(4)
	return sg.switches > n0

func _initialize() -> void:
	ToolGuard.watch(self, 1400.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	var args := PackedStringArray()
	var k := ua.find("--start-hub")
	if k >= 0:
		start_sh = ua[k + 1]
	for i in ua.size():
		if k >= 0 and (i == k or i == k + 1):
			continue
		args.append(ua[i])
	hub_mode = args.has("--hub")
	if start_sh != "":
		hub_pid = OS.create_process("bash", [start_sh])
		await create_timer(1.0).timeout
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = args + PackedStringArray(["--join-name", "Dennis", "--join-pid", "dddd4444"]) if hub_mode else args
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._autosave_t = -1e12
	if hub_mode:
		var on: bool = await wait_until(func(): return w.hub.online and w.builder.net_active, 20.0)
		check("mit dem Hub verbunden", on, "")
	print("INFO Modus: %s" % ("Koop (Hub)" if hub_mode else "Einzelspiel"))
	vp = SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	cam = Camera3D.new()
	cam.cull_mask = MARK
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.7, 0.7)
	cam.environment = env
	vp.add_child(cam)
	cam.make_current()
	w.builder.funde[&"zimmermannsplan"] = true
	w.builder.funde[&"verwitterter_plan"] = true
	w.inventory.base_cap = 900
	w.inventory.items = {&"wood": 400, &"stone": 400, &"fiber": 100}
	# ---------------- (0,0): Haus
	var c0 := flat_site(w.terrain.find_spawn())
	await build_house(c0)
	var ss := slope_site(c0)
	if ss != Vector2.INF:
		w.player.place_at(c0.x + 6.0, c0.y + 6.0)
		await place(&"stonefloor", Vector3(ss.x, w.terrain.height_at(ss.x, ss.y), ss.y), 0)
	var slope_uid := -1
	for p in w.builder.pieces:
		if p["id"] == &"stonefloor" and Vector2(p["pos"].x, p["pos"].z).distance_to(ss) < 0.5:
			slope_uid = int(p["uid"])
	var home := snapshot()
	var sp_pos: Vector3 = home[slope_uid]["pos"] if home.has(slope_uid) else Vector3.ZERO
	var valley := Vector2.ZERO   # Talseite: Richtung des Gelaendeabfalls
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		if w.terrain.height_at(sp_pos.x + d.x * 3.0, sp_pos.z + d.y * 3.0) < w.terrain.height_at(sp_pos.x + valley.x * 3.0, sp_pos.z + valley.y * 3.0) or valley == Vector2.ZERO:
			valley = d
	var slope_cam := sp_pos + Vector3(valley.x * 8.0, 2.5, valley.y * 8.0)
	var img_slope := await builder_image(sp_pos + Vector3(0, 0.3, 0), slope_cam) if home.has(slope_uid) else null
	if home.has(slope_uid):
		print("METRIC Hangplatte uid %d bei %s: Schnittwand %d Vertices, hoechstens %.3f m (Grenze %.3f), Unterbau %.3f m; Bild von der Talseite %d Bauteil-Pixel" % [slope_uid, str(sp_pos.snapped(Vector3.ONE * 0.01)), home[slope_uid]["cut_n"], home[slope_uid]["cut_h"], home[slope_uid]["bound"], home[slope_uid]["sup_h"], lit(img_slope)])
	check("Hangplatte gesetzt (Schnittwand oder Unterbau vorhanden)", home.has(slope_uid) and (int(home[slope_uid]["cut_n"]) > 0 or float(home[slope_uid]["sup_h"]) > 0.0), str(slope_uid))
	var hc := Vector3(c0.x, w.terrain.height_at(c0.x, c0.y) + 2.0, c0.y)
	var house_cam := hc + Vector3(-9.0, 5.0, 11.0)
	var img_before := await builder_image(hc, house_cam)
	print("METRIC (0,0) vor der Reise: %d Module, Modulknoten %d, Bauteil-Pixel im Hausbild %d" % [home.size(), module_nodes(), lit(img_before)])
	check("Ausgangslage: Haus in (0,0) mit gedrehten Waenden, Tuer/Fenster in Steinwand, gedrehter Schraege", home.size() >= 9 and home.values().any(func(e): return e["id"] == "slateroof" and e["rot"] == 1) and home.values().any(func(e): return e["frame"] == "stonewall"), str(home.size()))
	# ---------------- (1,0): zweites Haus an anderer lokaler Stelle
	var ok1 := await go(Vector2i(1, 0))
	if hub_mode:   # T196/T206: ein Neustart des Hubs, waehrend der Spieler in (1,0) ist - danach wird dort gebaut
		var rs := await restart_hub()
		print("INFO Hub in (1,0) neu gestartet, wieder verbunden %s" % str(rs))
	var c1 := flat_site(w.terrain.find_spawn() + Vector2(25, 15))
	await build_house(c1)
	var other := snapshot()
	var probes := []   # drei Stellen der (1,0)-Bauten (lokal), fuer die Pixelprobe in (0,0)
	for u in other:
		if other[u]["id"] in ["stonewall", "slateroof", "door"] and probes.size() < 3:
			probes.append(other[u]["pos"])
	print("METRIC (1,0): %d Module (uids %s), Pixelprobe-Stellen %s" % [other.size(), str(other.keys()), str(probes.map(func(p): return (p as Vector3).snapped(Vector3.ONE * 0.1)))])
	check("In (1,0) uebergesetzt und zweites Haus gebaut", ok1 and other.size() >= 8, str(other.size()))
	# ---------------- zwei Durchlaeufe
	for run in [1, 2]:
		var ok0 := await go(Vector2i(0, 0))
		if hub_mode and run == 1:   # und noch einmal zu Hause: der Stand kommt dann frisch vom Hub (welcome)
			var rs0 := await restart_hub()
			print("INFO Hub in (0,0) neu gestartet, wieder verbunden %s" % str(rs0))
		var after := snapshot()
		var cmp := compare(home, after)
		var foreign := other.keys().filter(func(u): return after.has(u) and (after[u]["pos"] as Vector3).distance_to(other[u]["pos"]) < 0.01 and not home.has(u))
		var px_probe := []
		for p: Vector3 in probes:
			px_probe.append(lit(await builder_image(p + Vector3(0, 1.0, 0), p + Vector3(-6.0, 4.0, 6.0))))
		var img_after := await builder_image(hc, house_cam)
		var dimg := img_diff(img_before, img_after)
		var dslope := -1
		var slope_lit := 0
		if img_slope != null:
			var img_s2 := await builder_image(sp_pos + Vector3(0, 0.3, 0), slope_cam)
			dslope = img_diff(img_slope, img_s2)
			slope_lit = lit(img_slope)
		var a_sl: Dictionary = after.get(slope_uid, {})
		print("METRIC Durchlauf %d Schnittwaende: max. Abweichung Hoehe %.4f m, abweichende Vertex-Zahlen %d, ueber der Grenze %s; Hangplatte nachher %s Vertices, %.3f m, Unterbau %.3f m; Bild Talseite %d von %d Pixeln anders" % [run, cmp["dcut"], cmp["dcut_n"], str(cmp["cut_over"]), str(a_sl.get("cut_n", "-")), float(a_sl.get("cut_h", -1.0)), float(a_sl.get("sup_h", -1.0)), dslope, slope_lit])
		check("Durchlauf %d: Schnittwand je Bodenplatte <= Plattendicke + Gelaendeabfall + 0,05 m, vor/nach gleich (<= 0,01 m, gleiche Vertex-Zahl)" % run, cmp["cut_over"].is_empty() and cmp["dcut"] <= 0.01 and cmp["dcut_n"] == 0, "%.4f m, %d, %s" % [cmp["dcut"], cmp["dcut_n"], str(cmp["cut_over"])])
		check("Durchlauf %d: Bild der Hangplatte von der Talseite <= 2 %% anders" % run, dslope >= 0 and slope_lit > 0 and float(dslope) <= 0.02 * slope_lit, "%d / %d" % [dslope, slope_lit])
		var sample := []
		for u in home:
			if (home[u]["id"] == "stonewall" and home[u]["rot"] == 1) or home[u]["id"] == "slateroof":
				var a: Dictionary = after.get(u, {})
				sample.append("%s uid %d: rot %d -> %s, dpos %.3f m" % [home[u]["id"], u, home[u]["rot"], str(a.get("rot", "-")), (home[u]["pos"] as Vector3).distance_to(a.get("pos", Vector3.INF)) if not a.is_empty() else INF])
		print("METRIC Durchlauf %d zurueck in (0,0): Module %d (vorher %d), Modulknoten %d, fehlend %s, zusaetzlich %s (davon aus (1,0) %s), doppelt %d, max. Versatz %.4f m, Drehung abweichend %d, Wandart/id abweichend %d, Hoehe ueber Gelaende max. %.4f m; Pixelprobe an den (1,0)-Stellen %s; Hausbild Unterschied %d Pixel" % [
			run, after.size(), home.size(), module_nodes(), str(cmp["missing"]), str(cmp["extra"]), str(foreign), cmp["dup"], cmp["dpos"], cmp["drot"], cmp["dframe"], cmp["dhg"], str(px_probe), dimg])
		print("METRIC Stichprobe Durchlauf %d: %s" % [run, " | ".join(PackedStringArray(sample.slice(0, 3)))])
		check("Durchlauf %d (0,0): gleiche Menge, jede uid genau einmal, keine Fremdmodule, Modulknoten = Module" % run, ok0 and cmp["missing"].is_empty() and cmp["extra"].is_empty() and cmp["dup"] == 0 and module_nodes() == home.size(), "%d / %d" % [after.size(), home.size()])
		check("Durchlauf %d (0,0): Position <= 0,01 m, Drehung exakt, Wandart gleich, Hoehe ueber Gelaende <= 0,05 m" % run, cmp["dpos"] <= 0.01 and cmp["drot"] == 0 and cmp["dframe"] == 0 and cmp["dhg"] <= 0.05, "%.4f m, %d, %d, %.4f m" % [cmp["dpos"], cmp["drot"], cmp["dframe"], cmp["dhg"]])
		check("Durchlauf %d (0,0): an drei Stellen der (1,0)-Bauten 0 Bauteil-Pixel; Hausbild 0 Pixel Unterschied" % run, px_probe.all(func(n): return n == 0) and dimg == 0, "%s / %d" % [str(px_probe), dimg])
		if run == 1:
			await render_house(hc, house_cam)
		var ok1b := await go(Vector2i(1, 0))
		var after1 := snapshot()
		var cmp1 := compare(other, after1)
		print("METRIC Durchlauf %d zurueck in (1,0): Module %d (vorher %d), fehlend %s, zusaetzlich %s, max. Versatz %.4f m, Drehung abweichend %d, Hoehe max. %.4f m" % [run, after1.size(), other.size(), str(cmp1["missing"]), str(cmp1["extra"]), cmp1["dpos"], cmp1["drot"], cmp1["dhg"]])
		check("Durchlauf %d (1,0): gleiche Menge, Position <= 0,01 m, Drehung exakt, Hoehe <= 0,05 m" % run, ok1b and cmp1["missing"].is_empty() and cmp1["extra"].is_empty() and cmp1["dup"] == 0 and cmp1["dpos"] <= 0.01 and cmp1["drot"] == 0 and cmp1["dframe"] == 0 and cmp1["dhg"] <= 0.05, "")
	if hub_pid > 0:
		OS.execute("kill", ["-TERM", str(hub_pid)])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func render_house(at: Vector3, from: Vector3) -> void:
	var rc := Camera3D.new()
	w.add_child(rc)
	rc.global_position = from
	rc.look_at(at, Vector3.UP)
	rc.make_current()
	w._hud_layer.visible = false
	w.finds.visible = false
	await frames(5)
	root.get_viewport().get_texture().get_image().save_png("res://renders/155_rueckkehr_haus.png")
	rc.queue_free()
	w._hud_layer.visible = true
	w.player.camera.make_current()
	print("INFO Render renders/155_rueckkehr_haus.png")
