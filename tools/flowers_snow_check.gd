extends SceneTree

## T200: Blumen stecken unter dem Schnee (kleine Welt, Seed 1337, Heimat und (1,0)). Pixelprobe: nur die Blumen (Renderebene 20) vor Schwarz in einem
## eigenen Viewport ohne HUD, Kamera mit 20 m Sichtweite auf ein Blumenbeet (8 x 8 m, >= 20 Blumen); gezaehlt werden Bluetenpixel (nicht gruen-dominant: Stiele zaehlen nicht).
## Frueher Winter (Jahrestag 9,2: noch ~15 % Bluete) ist der Fall aus Dennis' Bild. Je Beet:
##   Winter ohne Schneedecke  -> Blueten sichtbar (der Ausgangszustand, Gegenprobe der Probe)
##   Winter mit Schneedecke 1 -> 0 Pixel
##   Fruehling (volle Bluete) -> > 200 Pixel
## Schneefreier Fleck (Schneedecke 0,5, nach der Formel des Gelaende-Shaders kein Schnee am Beet): Blumen weiter sichtbar. (1,0): gleiches Ergebnis.
## Statt Bildzeit (auf diesem Rechner nicht messbar, T192-Nachtrag 3): keine zusaetzlichen Draw-Calls und Knoten durch den Schnee. Render 149_blumen_schnee.
const MARK := 1 << 19
const WINTER_SD := 9.2
const SPRING_SD := 1.5
var fails := 0
var w: Node
var vp: SubViewport
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

# --- Schnee-Formel des Gelaende-Shaders (terrain.gdshader / flower.gdshader) auf der CPU
static func hash21(p: Vector2) -> float:
	p = Vector2(fposmod(p.x, 1024.0), fposmod(p.y, 1024.0))
	var p3 := Vector3(p.x, p.y, p.x) * 0.1031 + Vector3.ONE * 0.0137
	p3 = Vector3(p3.x - floor(p3.x), p3.y - floor(p3.y), p3.z - floor(p3.z))
	var d := p3.dot(Vector3(p3.y, p3.z, p3.x) + Vector3.ONE * 33.33)
	p3 += Vector3.ONE * d
	var v := (p3.x + p3.y) * p3.z
	return v - floor(v)

static func vnoise(p: Vector2) -> float:
	var i := Vector2(floor(p.x), floor(p.y))
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var a := hash21(i)
	var b := hash21(i + Vector2(1, 0))
	var c := hash21(i + Vector2(0, 1))
	var d := hash21(i + Vector2(1, 1))
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)

func snow_amount(o: Vector3, cover: float) -> float:
	var pk: float = w.flowers.snow_pack(o)
	var ny: float = pk - floor(pk)
	var wk: float = (floor(pk) - 1.0) / 14.0
	var sn_lo := vnoise(Vector2(o.x, o.z) * 0.22 + Vector2.ONE * 311.0) * 0.6 + vnoise(Vector2(o.x, o.z) * 0.09 + Vector2.ONE * 71.0) * 0.4
	var adhere := smoothstep(0.28 + (sn_lo - 0.5) * 0.16, 0.50 + (sn_lo - 0.5) * 0.16, ny)
	var f2 := adhere * 0.70 + sn_lo * 0.30 + clampf(o.y / 400.0, 0.0, 0.1)
	var thr2 := lerpf(1.04, 0.35, cover)
	return smoothstep(thr2, thr2 + 0.30, f2) * wk * 0.96

## Blumenbeete: 8-m-Zellen mit mindestens 20 Blumen (im fruehen Winter bluehen ~15 %, ein Beet zeigt dann im Mittel 3 Blueten).
func flower_points() -> Array:
	var out := []
	for x in w.flowers.xf:
		out.append((x as Transform3D).origin)
	return out

func beds(pts: Array, n: int, pick: Callable) -> Array:
	var grid := {}
	for p: Vector3 in pts:
		var k := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
		if not grid.has(k):
			grid[k] = []
		grid[k].append(p)
	var cands := []
	for k in grid:
		var l: Array = grid[k]
		if l.size() >= 20:
			var c := Vector3.ZERO
			for p: Vector3 in l:
				c += p
			c /= l.size()
			var near := pts.filter(func(p): return Vector2(p.x - c.x, p.z - c.z).length() <= 30.0)   # alles, was die Kamera (9 m vor der Mitte, 20 m Sicht) zeigen kann
			if pick.call(near):
				cands.append([l.size(), c, near])
	cands.sort_custom(func(a, b): return a[0] > b[0])
	var out := []
	for e in cands:
		var far := true
		for o in out:
			if (o[1] as Vector3).distance_to(e[1]) < 40.0:
				far = false
		if far:
			out.append(e)
		if out.size() >= n:
			break
	return out

func mark_flowers() -> void:
	for n in w.flowers.find_children("*", "VisualInstance3D", true, false):
		(n as VisualInstance3D).layers = MARK

func set_state(sd: float, cover: float) -> void:
	w.weather.force_season(sd)
	w.weather.set_cover(cover)
	await frames(2)

## Bluetenpixel um das Beet `c` (Kamera 9 m schraeg darueber, Sichtweite 20 m).
func petal_px(c: Vector3, dist := 9.0, far := 20.0) -> int:
	var dir := Vector3(0.0, 0.8, 1.0).normalized()
	cam.far = far
	cam.global_position = c + dir * dist
	cam.look_at(c, Vector3.UP)
	await frames(4)
	var img := vp.get_texture().get_image()
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var p := img.get_pixel(x, y)
			if p.r + p.g + p.b > 0.08 and not (p.g > p.r * 1.1 and p.g > p.b * 1.1):
				n += 1
	return n

func probe_segment(tag: String, n_beds: int) -> Dictionary:
	mark_flowers()
	var pts := flower_points()
	var bs := beds(pts, n_beds, func(l): return l.all(func(p): return snow_amount(p, 1.0) > 0.6))   # geschlossene Decke im ganzen Blickfeld (Shader-Schwelle 0,5)
	var res := []
	for e in bs:
		var c: Vector3 = e[1]
		await set_state(WINTER_SD, 0.0)
		var wnone := await petal_px(c)
		await set_state(WINTER_SD, 1.0)
		var wsnow := await petal_px(c)
		await set_state(SPRING_SD, 0.0)
		var spring := await petal_px(c)
		res.append({"at": c.snapped(Vector3.ONE * 0.1), "n": e[0], "winter_frei": wnone, "winter_schnee": wsnow, "fruehling": spring})
	print("METRIC %s Beete (Blumen, Winter ohne Decke / mit Decke / Fruehling): %s" % [tag, str(res)])
	return {"beds": res, "pts": pts}

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.weather.follow_time = false
	w._autosave_t = -1e12
	vp = SubViewport.new()
	vp.size = Vector2i(640, 360)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	cam = Camera3D.new()
	cam.far = 20.0
	cam.cull_mask = MARK
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.6, 0.6, 0.6)
	cam.environment = env
	vp.add_child(cam)
	cam.make_current()
	# ---------------- Heimat: drei Beete
	var home := await probe_segment("0_0", 3)
	var hb: Array = home["beds"]
	check("Heimat: drei Beete mit geschlossener Schneedecke gefunden", hb.size() == 3, str(hb.size()))
	check("Winter ohne Decke: Blueten sichtbar (Gegenprobe der Probe, Fall aus Dennis' Bild)", hb.size() == 3 and hb.all(func(r): return r["winter_frei"] > 0), str(hb.map(func(r): return r["winter_frei"])))
	check("Winter mit geschlossener Schneedecke: je 0 Bluetenpixel", hb.size() == 3 and hb.all(func(r): return r["winter_schnee"] == 0), str(hb.map(func(r): return r["winter_schnee"])))
	check("Gegenprobe Fruehling: je > 200 Bluetenpixel", hb.size() == 3 and hb.all(func(r): return r["fruehling"] > 200), str(hb.map(func(r): return r["fruehling"])))
	# Schneefreier Fleck: teilweise Decke; Beet, an dem nach der Gelaendeformel fast kein Schnee liegt (>= 70 % der Blumen in 9 m < 0,4), nahe Kamera
	# (5 m, Sicht 12 m). Gegenprobe am selben Beet mit voller Decke: 0.
	var bare_px := -1
	var full_px := -1
	var bare_at := Vector3.ZERO
	var cover_used := -1.0
	for cv in [0.5, 0.4, 0.3]:
		var cands := []
		var grid := {}
		for p: Vector3 in home["pts"]:
			var k := Vector2i(floori(p.x / 8.0), floori(p.z / 8.0))
			grid[k] = grid.get(k, []) + [p]
		for k in grid:
			if (grid[k] as Array).size() < 20:
				continue
			var c := Vector3.ZERO
			for p: Vector3 in grid[k]:
				c += p
			c /= (grid[k] as Array).size()
			var near: Array = home["pts"].filter(func(p): return Vector2(p.x - c.x, p.z - c.z).length() <= 9.0)
			var bare_n := near.filter(func(p): return snow_amount(p, cv) < 0.4).size()
			var all_snow := near.all(func(p): return snow_amount(p, 1.0) > 0.6)
			if near.size() >= 20 and float(bare_n) / near.size() >= 0.7 and all_snow:
				cands.append([bare_n, c])
		if cands.is_empty():
			continue
		cands.sort_custom(func(x, y): return x[0] > y[0])
		cover_used = cv
		bare_at = cands[0][1]
		await set_state(WINTER_SD, cv)
		bare_px = await petal_px(bare_at, 5.0, 12.0)
		await set_state(WINTER_SD, 1.0)
		full_px = await petal_px(bare_at, 5.0, 12.0)
		break
	print("METRIC Schneedecke %.1f: schneefreier Fleck bei %s -> %d Bluetenpixel; derselbe Fleck mit voller Decke -> %d" % [cover_used, str(bare_at.snapped(Vector3.ONE * 0.1)), bare_px, full_px])
	check("Winter, schneefreier Fleck (teilweise Decke): Blumen weiter sichtbar; mit voller Decke dort 0", bare_px > 0 and full_px == 0, "%d / %d" % [bare_px, full_px])
	# Draw-Calls und Knoten: Schnee kostet keine zusaetzlichen
	await set_state(WINTER_SD, 0.0)
	var nodes0: int = w.flowers.find_children("*", "", true, false).size()
	var dc0 := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	await set_state(WINTER_SD, 1.0)
	var nodes1: int = w.flowers.find_children("*", "", true, false).size()
	var dc1 := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	print("METRIC Last: Draw-Calls ohne/mit Schnee %d / %d, Knoten der Blumen %d / %d (Bildzeit hier nicht messbar, T192-Nachtrag 3)" % [dc0, dc1, nodes0, nodes1])
	check("Keine zusaetzliche Last durch den Schnee: Draw-Calls und Blumenknoten unveraendert", dc0 == dc1 and nodes0 == nodes1, "%d/%d, %d/%d" % [dc0, dc1, nodes0, nodes1])
	# Render: Beet im Winter mit Decke (normale Kamera)
	await render(hb[0]["at"] if not hb.is_empty() else Vector3.ZERO)
	# ---------------- (1,0)
	w.segments.force_switch(Vector2i(1, 0))
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(4)
	var nb := await probe_segment("1_0", 3)
	var bb: Array = nb["beds"]
	check("(1,0): gleiches Ergebnis - Winter mit Decke je 0 Pixel, ohne Decke sichtbar, Fruehling > 200", bb.size() == 3 and bb.all(func(r): return r["winter_schnee"] == 0 and r["winter_frei"] > 0 and r["fruehling"] > 200), str(bb.map(func(r): return [r["winter_frei"], r["winter_schnee"], r["fruehling"]])))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func render(c: Vector3) -> void:
	await set_state(WINTER_SD, 1.0)
	var rc := Camera3D.new()
	w.add_child(rc)
	rc.global_position = c + Vector3(0, 2.5, 6.0)
	rc.look_at(c, Vector3.UP)
	rc.make_current()
	w._hud_layer.visible = false
	await frames(5)
	root.get_viewport().get_texture().get_image().save_png("res://renders/149_blumen_schnee.png")
	rc.queue_free()
	w._hud_layer.visible = true
	print("INFO Render renders/149_blumen_schnee.png")
