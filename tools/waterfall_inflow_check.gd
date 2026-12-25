extends SceneTree

## T365: Der Wasserfall kommt sichtbar aus dem See (Aufruf ueber tools/waterfall_inflow_check.sh).
## "welt" (kopflos): Synthetik (See 3/11/13/21 m vor der Kante, Stamm in der Rinne), Seeds 1337/42/9001/7 (Anschluss, Luecke, Hoehensprung, nichts
## ueber Luft, Rinne ja/nein), Modul in der Rinne (builder.place/remove), zugefrorene Seen (Jahrestag, echter Weg ueber world._process).
## "bild" (xvfb): Seed 1337 von oben und unten, Wasseranteil vor der Kante, Bildzeit mit/ohne Rinne.
## Gemessen wird am fertigen Netz (Dreiecke), nicht an der Rechnung der Umsetzung; den Weg See -> Kante rechnet die Pruefung selbst, deshalb laeuft
## sie auch am Stand 2929 (Gegenprobe rot). "Raycast nach unten" = height_at / Seeflaeche (das Gelaende hat keine Physikkoerper).

const SEEDS := ["1337", "42", "9001", "7"]
const MAX_M := 12.0
const STEP := 0.05

class Field extends HeightField:
	var gn := 0
	var gc := 2.0
	func plan_height_at(x: float, z: float) -> float:   # T560: Rechenhoehe und gezeichneter Boden sind im Kunstgelaende dasselbe
		return height_at(x, z)
	func height_at(x: float, z: float) -> float:
		var fx := clampf(x / gc + gn * 0.5, 0.0, gn - 1.001)
		var fz := clampf(z / gc + gn * 0.5, 0.0, gn - 1.001)
		var i := int(fx)
		var j := int(fz)
		var tx := fx - i
		var tz := fz - j
		var a := heights[j * gn + i]
		var b := heights[j * gn + i + 1]
		var c := heights[(j + 1) * gn + i]
		var d := heights[(j + 1) * gn + i + 1]
		return a + (b - a) * tx + (c - a) * tz if tx + tz <= 1.0 else d + (c - d) * (1.0 - tx) + (b - d) * (1.0 - tz)
	func water_surface_at(x: float, z: float) -> float:
		var i := clampi(roundi(x / gc + gn * 0.5), 0, gn - 1)
		var j := clampi(roundi(z / gc + gn * 0.5), 0, gn - 1)
		var id := lake_map.lake_id[j * gn + i]
		return float(lake_map.lakes[id]["level"]) if id >= 0 else -100.0

var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	var args := OS.get_cmdline_user_args()
	await process_frame
	if args.size() > 0 and args[0] == "bild":
		await picture(args[1])
	else:
		synthetic()
		for sd in SEEDS:
			await world_part(sd)
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

# ------------------------------------------------------------------ Messen am Netz

## Dreiecke eines Wasserfall-Netzes ohne Gischt: [{p: [3 Vector3], flat: bool (Rinne: Vertexfarbe g = 1)}].
static func tris_of(m: Mesh) -> Array:
	var out := []
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var col: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix: Variant = a[Mesh.ARRAY_INDEX]
	var order := PackedInt32Array()
	if ix == null or (ix as PackedInt32Array).is_empty():
		for k in v.size():
			order.append(k)
	else:
		order = ix
	for k in range(0, order.size(), 3):
		if col[order[k]].r > 0.5:
			continue
		out.append({"p": [v[order[k]], v[order[k + 1]], v[order[k + 2]]], "flat": col[order[k]].g > 0.5})
	return out

static func lake_tris(lm: LakeMap, id: int, hs: PackedFloat32Array) -> Array:
	var s := lm.surface_arrays(id, hs)
	var v: PackedVector3Array = s["verts"]
	var ix: PackedInt32Array = s["idxs"]
	var out := []
	for k in range(0, ix.size(), 3):
		out.append({"p": [v[ix[k]], v[ix[k + 1]], v[ix[k + 2]]]})
	return out

## Hoechste Wasserhoehe ueber (x, z) unter den Dreiecken, -INF = kein Wasser dort.
static func water_y(tris: Array, q: Vector2) -> float:
	var best := -INF
	for t: Dictionary in tris:
		var a: Vector3 = t["p"][0]
		var b: Vector3 = t["p"][1]
		var c: Vector3 = t["p"][2]
		var den := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(den) < 1e-9:
			continue
		var u := ((b.z - c.z) * (q.x - c.x) + (c.x - b.x) * (q.y - c.z)) / den
		var v := ((c.z - a.z) * (q.x - c.x) + (a.x - c.x) * (q.y - c.z)) / den
		if u >= -1e-5 and v >= -1e-5 and u + v <= 1.0 + 1e-5:
			best = maxf(best, u * a.y + v * b.y + (1.0 - u - v) * c.y)
	return best

static func cell_pos(lm: LakeMap, c: int) -> Vector2:
	return Vector2((c % lm.n - lm.n * 0.5) * lm.cell, (c / lm.n - lm.n * 0.5) * lm.cell)

## Stehendes Wasser laut Hydrologie: Seespiegel, wo alle Ecken des Gelaendedreiecks bis dorthin gefuellt sind, sonst -INF.
static func standing(lm: LakeMap, q: Vector2, top: float) -> float:
	var fx := q.x / lm.cell + lm.n * 0.5
	var fz := q.y / lm.cell + lm.n * 0.5
	var i := clampi(int(floor(fx)), 0, lm.n - 2)
	var j := clampi(int(floor(fz)), 0, lm.n - 2)
	var a := j * lm.n + i
	var ids := [a, a + 1, a + lm.n] if (fx - i) + (fz - j) <= 1.0 else [a + lm.n + 1, a + 1, a + lm.n]
	for c: int in ids:
		if lm.filled[c] < top - 0.001:
			return -INF
	return top

## Eigener Weg: von der Ueberlaufzelle durch die Fuellflaeche (4er-Nachbarn) zur naechsten Seezelle. [Zellen vom See zur Schwelle], leer = keiner.
static func own_way(lm: LakeMap, f: Dictionary) -> Array:
	var from := {int(f["cell"]): -1}
	var queue: Array = [int(f["cell"])]
	var k := 0
	while k < queue.size() and k < 4000:
		var c: int = queue[k]
		k += 1
		if lm.lake_id[c] == int(f["lake"]):
			var way := []
			var q := c
			while q >= 0:
				way.append(cell_pos(lm, q))
				q = from[q]
			return way
		for d: int in [1, -1, lm.n, -lm.n]:
			var q: int = c + d
			if q >= 0 and q < lm.n * lm.n and not from.has(q) and absf(lm.filled[q] - float(f["top"])) < 0.001:
				from[q] = c
				queue.append(q)
	return []

## Misst einen Wasserfall am Netz.
func measure(fld: HeightField, f: Dictionary, mesh: Mesh) -> Dictionary:
	var lm := fld.lake_map
	var top: float = f["top"]
	var way := own_way(lm, f)
	var dist := (way.size() - 1) * lm.cell + lm.cell * 0.5 if not way.is_empty() else INF
	var fall := tris_of(mesh)
	var lake := lake_tris(lm, f["lake"], fld.heights)
	var flat := fall.filter(func(t: Dictionary) -> bool: return t["flat"])
	var edge: Vector2 = f["edge"]
	var dir := Vector2(f["dir"] as Vector2i)
	var upstream := 0   # Ecken hinter dem Ueberlaufpunkt (seewaerts)
	var ymax := -INF
	for t: Dictionary in fall:
		for p: Vector3 in t["p"]:
			ymax = maxf(ymax, p.y)
			if (Vector2(p.x, p.z) - edge).dot(dir) < -0.01:
				upstream += 1
	var air := 0
	var air_max := 0.0
	var deep_max := 0.0
	for t: Dictionary in flat:
		var a: Vector3 = t["p"][0]
		var b: Vector3 = t["p"][1]
		var c: Vector3 = t["p"][2]
		for p: Vector3 in [a, b, c, (a + b + c) / 3.0]:
			var q := Vector2(p.x, p.z)
			var ground := fld.height_at(q.x, q.y)
			deep_max = maxf(deep_max, p.y - maxf(ground, water_y(lake, q)))
			var gap := p.y - maxf(maxf(ground, water_y(lake, q)), standing(lm, q, top))
			air_max = maxf(air_max, gap)
			if gap > 0.16:
				air += 1
	# Mittellinie See -> Schwelle -> Ueberlaufpunkt
	var line := way.duplicate()
	line.append(edge)
	var hole := 0.0
	var run := 0.0
	var jump := 0.0
	var prev_y := NAN
	var start_off := INF
	for k in range(1, line.size()):
		var a: Vector2 = line[k - 1]
		var b: Vector2 = line[k]
		var steps := ceili(a.distance_to(b) / STEP)
		for s in steps:
			var q := a.lerp(b, float(s) / steps)
			var y := maxf(water_y(fall, q), water_y(lake, q))
			var seen := y > fld.height_at(q.x, q.y) + 0.005
			if k == 1 and s == 0:
				start_off = absf(y - top) if seen else INF
			run = 0.0 if seen else run + a.distance_to(b) / steps
			hole = maxf(hole, run)
			if seen and k < line.size() - 1:   # bis zur Schwelle; dahinter faellt das Wasser
				if not is_nan(prev_y):
					jump = maxf(jump, absf(y - prev_y))
				prev_y = y
			else:
				prev_y = NAN
	return {"dist": dist, "flat": flat.size(), "upstream": upstream, "ymax": ymax - top, "hole": hole, "jump": jump, "start": start_off, "air": air, "air_max": air_max, "deep": deep_max}

func judge(tag: String, m: Dictionary) -> void:
	if m["dist"] <= MAX_M:
		check("%s: Rinne vorhanden (See %.1f m)" % [tag, m["dist"]], m["flat"] > 0, "%d Dreiecke" % m["flat"])
		check("%s: Anschluss See/Rinne <= 0,05 m, Sprung bis zur Schwelle <= 0,05 m" % tag, m["start"] <= 0.05 and m["jump"] <= 0.05, "Anschluss %.3f, Sprung %.3f m" % [m["start"], m["jump"]])
		check("%s: keine Luecke > 0,1 m See -> Ueberlauf" % tag, m["hole"] <= 0.1, "laengste %.2f m" % m["hole"])
		check("%s: nichts ueber Luft" % tag, m["flat"] > 0 and m["air"] == 0, "%d Punkte, max %.3f m ueber Boden/stehendem Wasser (ueber gezeichnetem Wasser/Boden %.3f)" % [m["air"], m["air_max"], m["deep"]])
	else:
		check("%s: keine Rinne (See %.1f m), Band wie in 2929" % [tag, m["dist"]], m["flat"] == 0 and m["upstream"] == 0 and absf(m["ymax"]) < 0.001, "%d Rinnendreiecke, Oberkante %+.3f m" % [m["flat"], m["ymax"]])

# ------------------------------------------------------------------ Synthetik

## 48 x 48 Zellen a 2 m: See (Spiegel 20, Radius 7 Zellen), flache Schwelle (20,0 m) der Laenge `sill` Zellen, dann Absturz 6 m.
func synth(sill: int) -> Field:
	var n := 48
	var f := Field.new()
	f.gn = n
	var hs := PackedFloat32Array()
	hs.resize(n * n)
	var last := 30 - sill          # letzte tiefe Seezelle in Zeile 24
	for j in n:
		for i in n:
			var h := 23.0
			if Vector2(i, j).distance_to(Vector2(last - 6, 24)) <= 6.2:
				h = 17.0
			elif j == 24 and i > last and i <= 30:
				h = 20.0
			if i > 30:
				h = (14.0 - 0.05 * (i - 30)) if j == 24 else minf(23.0, 14.0 + absi(j - 24) * 4.0)
			hs[j * n + i] = h
	f.heights = hs
	f.lake_map = LakeMap.new()
	f.lake_map.compute(hs, n, 2.0, -100.0)
	return f

func synthetic() -> void:
	for sill: int in [1, 5, 6, 10]:
		var f := synth(sill)
		var tag := "Synthetik Schwelle %d Zellen" % sill
		if f.lake_map.falls.size() != 1:
			check("%s: Gelaende gueltig (1 Wasserfall)" % tag, false, "%d" % f.lake_map.falls.size())
			continue
		var node := Waterfalls.build(f)
		var m := measure(f, f.lake_map.falls[0], (node.get_child(0) as MeshInstance3D).mesh)
		check("%s: Abstand wie gebaut (%d m)" % [tag, sill * 2 + 1], absf(m["dist"] - (sill * 2 + 1)) < 0.01, "%.1f m" % m["dist"])
		judge(tag, m)
		if sill == 5:
			tree_part(f, node)
		node.free()
		f.free()

## Ein Stamm mitten in der Rinne: dort fehlt sie, daneben bleibt sie.
func tree_part(f: Field, node: Node3D) -> void:
	var script: GDScript = load("res://scripts/waterfalls.gd")
	var way := own_way(f.lake_map, f.lake_map.falls[0])
	var at: Vector2 = way[way.size() / 2]
	var mi := node.get_child(0) as MeshInstance3D
	var before := tris_of(mi.mesh).size()
	var veg := Vegetation.new()
	veg.tree_xf.append(Transform3D(Basis(), Vector3(at.x, 20.0, at.y)))
	veg._var[&"wood"] = PackedInt32Array([0])
	veg._build_tree_grid()
	if script.get_script_method_list().any(func(d: Dictionary) -> bool: return d["name"] == "refresh"):
		script.call("refresh", node, f, veg, null)
	var r: float = veg._tree_radius[0]
	var after := tris_of(mi.mesh)
	var inside := 0
	for t: Dictionary in after:
		var c: Vector3 = (t["p"][0] + t["p"][1] + t["p"][2]) / 3.0
		if Vector2(c.x, c.z).distance_to(at) < r:
			inside += 1
	check("Stamm in der Rinne (Radius %.2f m): dort fehlt sie, der Rest bleibt" % r, inside == 0 and after.size() < before and after.size() > before / 2, "%d -> %d Dreiecke, %d im Stamm" % [before, after.size(), inside])
	veg.free()

# ------------------------------------------------------------------ Welt

func make_world(sd: String) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", sd])
	root.add_child(ww)
	if not await ToolGuard.await_world(self, ww):
		return null
	ww._autosave_t = -1e12
	ww.time_of_day.hours_per_second = 0.0
	ww.time_of_day.hour = 12.0
	ww.creatures.set_process(false)
	ww.weather.force(&"clear")
	return ww

func falls_node() -> Node3D:
	return w.lakes_node.get_node_or_null("Waterfalls")

func wait_s(s: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < s * 1000.0:
		await process_frame

func world_part(sd: String) -> void:
	w = await make_world(sd)
	if w == null:
		check("Seed %s: Welt gebaut" % sd, false)
		return
	var f: HeightField = w.terrain
	var node := falls_node()
	if node == null:
		check("Seed %s: Wasserfaelle" % sd, false)
		return
	var e0: Vector2 = f.lake_map.falls[0]["edge"]
	w.player.set_physics_process(false)
	w.player.place_at(e0.x, e0.y)   # Vegetationskacheln am ersten Fall laden
	await wait_s(1.5)
	var with := 0
	var without := 0
	for k in f.lake_map.falls.size():
		var m := measure(f, f.lake_map.falls[k], (node.get_node("Waterfall%d" % k) as MeshInstance3D).mesh)
		judge("Seed %s See %d" % [sd, f.lake_map.falls[k]["lake"]], m)
		if m["flat"] > 0:
			with += 1
		else:
			without += 1
	print("METRIC Seed %s: %d Wasserfaelle, %d mit Rinne, %d ohne" % [sd, f.lake_map.falls.size(), with, without])
	if sd == "1337":
		await module_part(f, node)
		await frost_part(node)
	w.queue_free()
	w = null
	for i in 4:
		await process_frame

## Wand in die Rinne setzen (builder.place), 1,5 s spielen, wieder entfernen.
func module_part(f: HeightField, node: Node3D) -> void:
	var fl: Dictionary = f.lake_map.falls[0]
	var way := own_way(f.lake_map, fl)
	var mi := node.get_node("Waterfall0") as MeshInstance3D
	var before := tris_of(mi.mesh)
	var sill: Vector2 = way[way.size() - 1]
	var at := sill.lerp(way[way.size() - 2], 0.5)
	w.inventory.add(&"wood", 50)
	var uid: int = w.builder.place(&"wall", Vector3(at.x, f.height_at(at.x, at.y), at.y), 0)
	check("Modul: Wand in der Rinne gesetzt", uid > 0, w.builder.message)
	if uid <= 0:
		return
	await wait_s(1.5)
	var count := func(tris: Array) -> int:
		var n := 0
		for t: Dictionary in tris:
			if not t["flat"]:
				continue
			for b: Vector3 in [Vector3(1, 1, 1) / 3.0, Vector3(0.6, 0.2, 0.2), Vector3(0.2, 0.6, 0.2), Vector3(0.2, 0.2, 0.6)]:
				if w.builder._piece_at_point(t["p"][0] * b.x + t["p"][1] * b.y + t["p"][2] * b.z) >= 0:
					n += 1
					break
		return n
	var now := tris_of(mi.mesh)
	check("Modul: Rinne schneidet nicht hinein (1,5 s nach dem Setzen)", count.call(before) > 0 and count.call(now) == 0, "Dreiecke im Modul %d -> %d" % [count.call(before), count.call(now)])
	w.builder.remove(uid)
	await wait_s(1.5)
	check("Modul entfernt: Rinne wieder vollstaendig", tris_of(mi.mesh).size() == before.size(), "%d / %d / %d" % [before.size(), now.size(), tris_of(mi.mesh).size()])

func frost_part(node: Node3D) -> void:
	var day: float = w.weather.season_forced
	w.weather.season_forced = 11.0
	await wait_s(1.0)
	check("Zugefroren: Rinne und Band ausgeblendet", w.terrain.lakes_frozen and not node.visible)
	w.weather.season_forced = day
	await wait_s(1.0)
	check("Getaut: wieder sichtbar", not w.terrain.lakes_frozen and node.visible)

# ------------------------------------------------------------------ Bild

const MASK := "shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
void fragment() { if (COLOR.r > 0.5 || COLOR.a < 0.5) { discard; } ALBEDO = vec3(1.0, 0.0, 1.0); }"

func shot(frames := 20) -> Image:
	for i in frames:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Anteil der Wasserfall-Pixel (Maske) oberhalb der Bildzeile y_max am ganzen Bild.
static func share(img: Image, y_max: float) -> float:
	var n := 0
	for y in range(0, clampi(int(y_max), 0, img.get_height())):
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r > 0.7 and c.b > 0.7 and c.g < 0.25:
				n += 1
	return float(n) / (img.get_width() * img.get_height())

func picture(out: String) -> void:
	w = await make_world("1337")
	if w == null:
		check("Bild: Welt gebaut", false)
		return
	var f: HeightField = w.terrain
	var fl: Dictionary = f.lake_map.falls[0]
	var e: Vector2 = fl["edge"]
	var top: float = fl["top"]
	var d := Vector2(fl["dir"] as Vector2i)
	w.player.set_physics_process(false)
	w.player.place_at(e.x, e.y)
	for c in w.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.make_current()
	var node := falls_node()
	var mi := node.get_node("Waterfall0") as MeshInstance3D
	var mat := mi.material_override
	var mask := ShaderMaterial.new()
	mask.shader = Shader.new()
	mask.shader.code = MASK
	# "oben" = Spielerblick: Augenhoehe ueber dem Spiegel, 1 m vor dem Ueberlaufpunkt, zurueck zum See. "steil" nur als zweite Zahl (haengt an der Hoehe).
	var views := {"steil": [Vector3(e.x + d.x * 1.5, top + 5.5, e.y + d.y * 1.5), Vector3(e.x - d.x * 1.5, top, e.y - d.y * 1.5)],
		"oben": [Vector3(e.x + d.x, top + PlayerController.EYE_HEIGHT, e.y + d.y), Vector3(e.x - d.x * 2.5, top, e.y - d.y * 2.5)],
		"unten": [Vector3(e.x + d.x * 16.0, float(fl["bottom"]) + 2.5, e.y + d.y * 16.0), Vector3(e.x, top - 3.0, e.y)]}
	var lip := cell_pos(f.lake_map, fl["cell"])
	for k: String in views:
		cam.global_position = views[k][0]
		cam.look_at(views[k][1], Vector3.UP)
		var photo := await shot(40)
		if k != "steil":
			photo.save_png("%s/t365_%s.png" % [out, k])
		mi.material_override = mask
		var img := await shot()
		mi.material_override = mat
		var to_px := img.get_height() / root.get_visible_rect().size.y   # unproject_position rechnet in logischen Pixeln
		if k == "steil":
			var y_far := cam.unproject_position(Vector3(e.x, top, e.y)).y * to_px
			print("METRIC steil von 5,5 m Hoehe: Wasser oberhalb der Kante %.1f %% der Bildflaeche" % (share(img, y_far - 3.0) * 100.0))
		elif k == "oben":
			var y_edge := cam.unproject_position(Vector3(e.x, top, e.y)).y * to_px
			var s := share(img, y_edge - 3.0)
			check("Von oben: Wasser oberhalb der Kante >= 6 % der Bildflaeche", y_edge < img.get_height() and s >= 0.06, "%.1f %% (oberhalb Zeile %.0f)" % [s * 100.0, y_edge])
		else:
			var y_lip := cam.unproject_position(Vector3(lip.x, top, lip.y)).y * to_px
			var s := share(img, y_lip + 25.0)
			check("Von unten: Wasser reicht bis an die Oberkante", s > 0.0, "%.3f %% bis 25 px unter der Oberkante" % (s * 100.0))
	# Bildzeit: dieselbe Ansicht mit allen Netzen wie jetzt gegen alle Netze ohne Rinne (= 2929), abwechselnd
	cam.global_position = views["oben"][0]
	cam.look_at(views["oben"][1], Vector3.UP)
	var now_mesh := []
	var old_mesh := []
	for k in f.lake_map.falls.size():
		var bare: Dictionary = (f.lake_map.falls[k] as Dictionary).duplicate()
		bare.erase("inflow")
		now_mesh.append((node.get_node("Waterfall%d" % k) as MeshInstance3D).mesh)
		old_mesh.append(Waterfalls.fall_mesh(f, bare))
	var med := {"mit": [], "ohne": []}
	for round_ in 8:
		for mode: String in ["mit", "ohne"]:
			for k in now_mesh.size():
				(node.get_node("Waterfall%d" % k) as MeshInstance3D).mesh = now_mesh[k] if mode == "mit" else old_mesh[k]
			await shot(4)
			var ts: Array[float] = []
			var t0 := Time.get_ticks_usec()
			for i in 15:
				await RenderingServer.frame_post_draw
				var t1 := Time.get_ticks_usec()
				ts.append((t1 - t0) / 1000.0)
				t0 = t1
			ts.sort()
			med[mode].append(ts[7])
	for mode: String in med:
		(med[mode] as Array).sort()
	var a: float = med["ohne"][4]
	var b: float = med["mit"][4]
	check("Bildzeit <= +3 %", b / a <= 1.03, "%.1f -> %.1f ms (%.3f)" % [a, b, b / a])
	var script: GDScript = load("res://scripts/waterfalls.gd")
	if script.get_script_method_list().any(func(x: Dictionary) -> bool: return x["name"] == "refresh"):
		var t0 := Time.get_ticks_usec()
		for i in 20:
			script.call("refresh", node, f, w.vegetation, w.builder)
		print("METRIC refresh (alle 0,5 s): %.2f ms" % ((Time.get_ticks_usec() - t0) / 20000.0))
