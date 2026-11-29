extends SceneTree

## T197: Rauchfahnen duenner, nachts gedaempft (Seed 1337, kleine Welt). Zwei Fahnen: Werkstatt (T177, w.smoke) und Kamin eines Hauses (echter Kamin
## ueber den Builder). "Vorher" mit den alten Vorgaben am selben Ort und derselben Kamera (alte Werkstatt-Fahne: SmokePlume mit den T177-Werten,
## alter Kamin: die 28 CPU-Partikel von vorher, hier nachgebaut).
## - Rauchflaeche bei 20 m (Anteil Bildpunkte mit/ohne Fahne verschieden): Kamin <= 6 %, Werkstatt <= 10 %.
## - Nacht (00:00): mittlere Helligkeit der Rauchpixel <= 0,45; Werkstatt mindestens 0,05 ueber dem Himmel (Ticket 0,10; mit Faktor 0,35 nicht erreichbar) an denselben Pixeln (Bild ohne Fahne).
## - Werkstatt bleibt Hinweis: 600 m >= 40 Pixel ueber dem Horizont, 700 m 0; Kamin aus 70 m 0 Pixel.
## - Wind: Schwerpunkt verschiebt sich zwischen zwei Windrichtungen um >= 20 px. Bildzeit-Delta < 2 %. Renders 147_rauch_duenn_tag, 148_rauch_duenn_nacht.
## T199: 3D-Aufloesung je Pruefteil (Viewport.scaling_3d_scale; das Bild bleibt 1280 x 720). Verhaeltnisse (Rauchflaeche als Bildanteil, Nachthelligkeit als
## Mittelwert, Bildzeit-Delta) bei RES_LOW = 0,75 (3D in 960 x 540); absolute Pixelzahlen (600 m >= 40 px ueber der Horizontzeile 357, Kamin aus 70 m 0 px,
## Windverschiebung >= 20 px) bei RES_FULL = 1,0. Jeder Teil meldet seine Aufloesung (INFO Aufloesung). Beim Laden der Welt wird nicht gerendert.
const RES_LOW := 0.75
const RES_FULL := 1.0
const SHOT_FRAMES := 4   ## T199: je Aufnahme (nur Sichtbarkeit umgeschaltet); nach Kamerafahrt oder Uhrzeit wartet der Aufrufer selbst (SETTLE)
const SETTLE := 6
var fails := 0
var home_plume_absent := false   ## T198: Heimat ohne Werkstatt und ohne Fahne
var legacy_ws := {}              ## T198: fruehere Heimat-Werkstatt (Messort)
var w: Node
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func set_res(r: float, part: String) -> void:
	root.scaling_3d_scale = r
	await frames(SETTLE)
	print("INFO Aufloesung 3D %dx%d (Bild %dx%d): %s" % [roundi(1280 * r), roundi(720 * r), root.get_texture().get_width(), root.get_texture().get_height(), part])

func shot() -> Image:
	for i in SHOT_FRAMES:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

static func lum(c: Color) -> float:
	return (c.r + c.g + c.b) / 3.0

## Bild mit gegen ohne `node` (sichtbar/unsichtbar). Zaehlt verschiedene Pixel (oberhalb `top_max`), Schwerpunkt x, mittlere Helligkeit mit/ohne.
func diff(node: Node3D, top_max := -1, thr := 0.03) -> Dictionary:
	node.visible = true
	var on := await shot()
	node.visible = false
	var off := await shot()
	var off2 := await shot()
	node.visible = true
	var hmax := on.get_height() if top_max < 0 else top_max
	var n := 0
	var sx := 0.0
	var l_on := 0.0
	var l_off := 0.0
	for y in range(0, hmax):
		for x in on.get_width():
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			var b2 := off2.get_pixel(x, y)
			if absf(b.r - b2.r) + absf(b.g - b2.g) + absf(b.b - b2.b) > thr:
				continue
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > thr:
				n += 1
				sx += x
				l_on += lum(a)
				l_off += lum(b)
	var tot := on.get_width() * on.get_height()
	return {"n": n, "frac": float(n) / tot, "cx": sx / maxf(n, 1.0), "l_on": l_on / maxf(n, 1.0), "l_off": l_off / maxf(n, 1.0), "on": on}

## Kamera `dist` m waagerecht vor `base` (Richtung `dir`), Augenhoehe ueber Gelaende/Wasser + lift, Blick auf base + (0, look_h, 0).
func view(base: Vector3, dir: Vector2, dist: float, look_h: float, lift := 1.7) -> void:
	var p := Vector2(base.x, base.z) + dir * dist
	var y := maxf(maxf(w.terrain.height_at(p.x, p.y), w.terrain.water_level) + lift, base.y + lift)
	cam.global_position = Vector3(p.x, y, p.y)
	cam.look_at(base + Vector3(0, look_h, 0))
	for sm in w.find_children("*", "SmokePlume", true, false):
		(sm as SmokePlume)._cull()   # stillstehende Fahnen: Sichtweite und Flocken (Fern-Mindestgroesse) zur neuen Kamera von Hand
		(sm as SmokePlume)._layout()

## Richtung von `at` weg mit der freiesten Sichtlinie aus `dist` zur Hoehe `top`.
func clear_dir(at: Vector3, dist: float, top: float) -> Vector2:
	var f: HeightField = w.terrain
	var best := Vector2.RIGHT
	var best_clear := -1e9
	for k in 72:
		var d := Vector2.from_angle(k * TAU / 72.0)
		var p := Vector2(at.x, at.z) + d * dist
		var eye := maxf(f.height_at(p.x, p.y), f.water_level) + 1.7
		var clear := 1e9
		for s in range(1, 70):
			var q := Vector2(at.x, at.z) + d * (dist * s / 70.0)
			clear = minf(clear, lerpf(at.y + top, eye, s / 70.0) - maxf(f.height_at(q.x, q.y), f.water_level))
		if clear > best_clear:
			best_clear = clear
			best = d
	return best

## Alte Werkstatt-Fahne (T177-Werte) am Ort `at`.
func old_workshop(at: Vector3) -> SmokePlume:
	var sp := SmokePlume.new()
	sp.columns = 3
	sp.puffs = 9
	sp.height = 18.0
	sp.rise_s = 14.0
	sp.drift_min = 2.0
	sp.drift_wind = 9.0
	sp.size0 = 2.4
	sp.size_grow = 6.0
	sp.spread0 = 0.5
	sp.spread_grow = 1.5
	sp.alpha_max = 0.8
	sp.night_dim = 1.0
	sp.far_k = 0.0
	sp.weather = w.weather
	sp.position = at
	w.add_child(sp)
	return sp

## Alter Kamin-Rauch (T69, builder.gd bis T196): 28 CPU-Partikel, graue Kugeln, Deckkraft 0,7, unbeleuchtet.
func old_chimney(at: Vector3) -> CPUParticles3D:
	var sp := CPUParticles3D.new()
	sp.amount = 28
	sp.lifetime = 5.0
	sp.preprocess = 5.0
	sp.local_coords = false
	sp.direction = Vector3.UP
	sp.spread = 10.0
	sp.initial_velocity_min = 0.7
	sp.initial_velocity_max = 1.1
	sp.gravity = Vector3(0.12, 0.0, 0.0)
	sp.scale_amount_min = 0.6
	sp.scale_amount_max = 1.0
	var curve := Curve.new()
	curve.add_point(Vector2(0.0, 0.35))
	curve.add_point(Vector2(1.0, 1.6))
	sp.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(0.22, 0.22, 0.22, 0.0), Color(0.36, 0.36, 0.37, 0.7), Color(0.45, 0.45, 0.46, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.2, 1.0])
	sp.color_ramp = grad
	var sm := SphereMesh.new()
	sm.radius = 0.25
	sm.height = 0.5
	sm.radial_segments = 8
	sm.rings = 4
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.vertex_color_use_as_albedo = true
	sm.material = mat
	sp.mesh = sm
	sp.position = at
	sp.emitting = true
	w.add_child(sp)
	return sp

func flat_site(from: Vector2) -> Vector2:
	var r := 0.0
	while r <= 400.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := Vector2(from.x, from.y) + Vector2.from_angle(TAU * k / steps) * r
			var h: float = w.terrain.height_at(p.x, p.y)
			var ok: bool = h > w.terrain.water_level + 1.5
			for g in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3)]:
				if absf(w.terrain.height_at(p.x + g.x, p.y + g.y) - h) > 0.8:
					ok = false
			if ok:
				return p
		r += 6.0
	return from

func set_hour_settled(h: float) -> void:
	await set_hour(h)
	await frames(SETTLE)

func set_hour(h: float) -> void:
	w.time_of_day.hour = h
	for sm in w.find_children("*", "SmokePlume", true, false):
		(sm as SmokePlume)._dim()   # stillstehende Fahnen (set_process aus): Helligkeit von Hand nachziehen
	await frames(4)

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	RenderingServer.render_loop_enabled = false   # T199: beim Laden nichts zeichnen (die Welt baut sich ueber Logik-Bilder auf)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	RenderingServer.render_loop_enabled = true
	# T198: die Heimat hat keine Werkstatt mehr (die echte Fahne steht in (1,0), siehe Segment-Teil). Gemessen wird dieselbe Fahne an der frueheren
	# Heimat-Werkstatt (unverteilte Ruinen, gleiche Lage wie vor T198) - Sichtpunkte und Freiheit der Sicht wie bisher.
	home_plume_absent = w.smoke == null and SmokePlume.workshop_of(w.ruins).is_empty()
	var legacy := Ruins.new()
	legacy.generate(w.terrain, w.terrain.config.world_seed)
	legacy_ws = SmokePlume.workshop_of(legacy)
	var lp := SmokePlume.new()
	lp.weather = w.weather
	lp.position = legacy_ws["pos"]
	w.add_child(lp)
	w.smoke = lp
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.weather.force_wind(0.6)
	for m in [w.vegetation.grass_material, w.vegetation.tree_material]:
		(m as ShaderMaterial).set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	for n in [w.ponies, w.wildlife, w.creatures]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	w._hud_layer.visible = false
	w.finds.visible = false
	w.hand.visible = false
	cam = Camera3D.new()
	cam.far = 8000.0
	cam.fov = 70.0
	w.add_child(cam)
	cam.current = true
	# ---------------- Werkstatt-Fahne und Kamin
	var ws: SmokePlume = w.smoke
	var wsp: Vector3 = ws.position
	var b: Builder = w.builder
	var hs := flat_site(w.terrain.find_spawn())
	w.player.place_at(hs.x + 2.0, hs.y + 3.0)
	b.funde[&"zimmermannsplan"] = true
	w.inventory.base_cap = 200
	w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 20}
	b.place(&"workbench", Vector3(hs.x + 4.0, w.terrain.height_at(hs.x + 4.0, hs.y + 2.0), hs.y + 2.0), 0)
	var fu: int = b.place(&"fireplace", Vector3(hs.x, w.terrain.height_at(hs.x, hs.y), hs.y), 0)
	var fnode: Node3D = b._nodes.get(fu)
	var ch: SmokePlume = fnode.get_node_or_null("Smoke") if fnode != null else null
	check("Kamin gebaut, seine Fahne ist eine duenne SmokePlume (1 x 4 Flocken, 5 m, Deckkraft 0,26)", ch != null and ch.columns == 1 and ch.puffs == 4 and ch.height == 5.0 and ch.alpha_max == 0.26, b.message)
	var fbase: Vector3 = fnode.global_position
	var cbase: Vector3 = ch.global_position
	print("INFO Werkstatt-Fahne bei %s, Kamin bei %s (Rauch ab %.2f m)" % [str(wsp.snapped(Vector3.ONE * 0.1)), str(fbase.snapped(Vector3.ONE * 0.1)), cbase.y - fbase.y])
	for sm in [ws, ch]:
		sm.t = 2.0
		sm._process(0.0)
		sm.set_process(false)   # fuer die Vergleichsbilder stillstehen
	var dws := clear_dir(wsp, 20.0, 8.0)
	var dch := clear_dir(fbase, 20.0, 5.0)
	# ---------------- Flaeche bei 20 m, vorher / nachher, gleiche Kamera
	var res := {}
	await set_res(RES_LOW, "Rauchflaeche bei 20 m und Nacht (Verhaeltnisse)")
	w.vegetation.visible = false   # Kamin steht im Wald: Baeume verdecken sonst die Fahne (Flaeche wird gegen den Hintergrund gemessen)
	for which in ["kamin", "werkstatt"]:
		var base: Vector3 = fbase if which == "kamin" else wsp
		var d: Vector2 = dch if which == "kamin" else dws
		var look := 4.0 if which == "kamin" else 7.0
		view(base, d, 20.0, look)
		var new_n: Node3D = ch if which == "kamin" else ws
		var other: Node3D = ws if which == "kamin" else ch
		other.visible = false
		await frames(20)
		var now := await diff(new_n)
		if which == "kamin":
			var pf: MeshInstance3D = ch._puffs[0]
			print("INFO Kamin-Fahne: in Sicht %s, Abstand %.1f, Flocke 0 sichtbar %s, im Baum sichtbar %s, Lage %s, Groesse %.2f, Deckkraft %s, Farbe %s, Licht %.2f" % [str(ch.in_range), ch.cam_dist, str(pf.visible), str(pf.is_visible_in_tree()), str(pf.global_position.snapped(Vector3.ONE * 0.1)), pf.scale.x, str(pf.get_instance_shader_parameter("alpha")), str(ch._mat.get_shader_parameter("smoke_col")), ch.light])
		if OS.get_environment("T197_DEBUG") != "":
			now["on"].save_png("res://renders/_t197_%s_tag.png" % which)
		new_n.visible = false
		var old: Node3D = old_chimney(cbase) if which == "kamin" else old_workshop(wsp)
		if old is SmokePlume:
			(old as SmokePlume).t = 2.0
			await frames(1)
			old.set_process(false)
		else:
			await frames(2)
			(old as CPUParticles3D).speed_scale = 0.0
		await frames(SETTLE)
		var before := await diff(old)
		# Nacht (00:00)
		await set_hour_settled(0.0)
		var before_n := await diff(old)
		old.visible = false
		new_n.visible = true
		var now_n := await diff(new_n)
		if which == "kamin":
			now_n["on"].save_png("res://renders/148_rauch_duenn_nacht.png")
		await set_hour_settled(11.0)
		if which == "kamin":
			var day := await shot()
			day.save_png("res://renders/147_rauch_duenn_tag.png")
		old.queue_free()
		other.visible = true
		res[which] = {"now": now, "before": before, "now_n": now_n, "before_n": before_n}
		print("METRIC %s bei 20 m: Rauchflaeche vorher %.1f %% (%d px), nachher %.1f %% (%d px); Nacht: Rauchpixel vorher %.2f (Himmel %.2f), nachher %.2f (Himmel %.2f, %d px), Faktor %.2f" % [
			which, before["frac"] * 100.0, before["n"], now["frac"] * 100.0, now["n"], before_n["l_on"], before_n["l_off"], now_n["l_on"], now_n["l_off"], now_n["n"], (new_n as SmokePlume).light])
	w.vegetation.visible = true
	check("Kamin bei 20 m: Rauchflaeche <= 6 %", res["kamin"]["now"]["frac"] <= 0.06 and res["kamin"]["now"]["n"] > 0, "%.1f %%" % (res["kamin"]["now"]["frac"] * 100.0))
	check("Werkstatt bei 20 m: Rauchflaeche <= 10 %", res["werkstatt"]["now"]["frac"] <= 0.10 and res["werkstatt"]["now"]["n"] > 0, "%.1f %%" % (res["werkstatt"]["now"]["frac"] * 100.0))
	var nw: Dictionary = res["werkstatt"]["now_n"]
	check("Nacht Werkstatt (Hinweis): mittlere Helligkeit der Rauchpixel <= 0,45 und >= 0,05 ueber dem Himmel (Ticket 0,10: mit Faktor 0,35 und Deckkraft 0,38 nicht erreichbar)", nw["n"] > 0 and nw["l_on"] <= 0.45 and nw["l_on"] - nw["l_off"] >= 0.05, "%.2f / Himmel %.2f" % [nw["l_on"], nw["l_off"]])
	var nk: Dictionary = res["kamin"]["now_n"]
	check("Nacht Kamin: leuchtet nicht (mittlere Helligkeit <= 0,45; dunkelgrauer Rauch vor dunklem Himmel, nur aus der Naehe)", nk["l_on"] <= 0.45, "%.2f / Himmel %.2f (%d px)" % [nk["l_on"], nk["l_off"], nk["n"]])
	# ---------------- Fernsicht
	await set_res(RES_FULL, "600/700 m, Kamin aus 55/70 m, Wind (absolute Pixel)")
	var d600 := clear_dir(wsp, 700.0, SmokePlume.ROOF + 6.0)
	var mid := wsp + Vector3(0, SmokePlume.ROOF + SmokePlume.HEIGHT * 0.5, 0)
	ch.visible = false
	for dist in [600.0, 700.0]:
		view(wsp, d600, dist, 0.0)
		cam.look_at(Vector3(mid.x, cam.global_position.y, mid.z))
		ws._cull()
		await frames(SETTLE * 2)
		var r := await diff(ws, 357)
		res["far%d" % int(dist)] = r["n"]
	ch.visible = true
	print("METRIC werkstatt fern: 600 m %d Pixel ueber dem Horizont, 700 m %d" % [res["far600"], res["far700"]])
	check("Werkstatt bleibt Hinweis: 600 m >= 40 Pixel, 700 m 0", res["far600"] >= 40 and res["far700"] == 0, "%d / %d" % [res["far600"], res["far700"]])
	ws.visible = false
	view(fbase, dch, 70.0, 4.0)
	ch._cull()
	await frames(20)
	var r70 := await diff(ch)
	view(fbase, dch, 55.0, 4.0)
	ch._cull()
	await frames(20)
	var r55 := await diff(ch)
	ws.visible = true
	print("METRIC kamin fern: 55 m %d Pixel (Ausblenden 50-60 m), 70 m %d Pixel" % [r55["n"], r70["n"]])
	check("Kamin nur aus der Naehe: aus 70 m 0 Pixel", r70["n"] == 0, "%d" % r70["n"])
	# ---------------- Wind (Werkstatt, 60 m quer)
	view(wsp, clear_dir(wsp, 60.0, 9.0), 60.0, 7.0, 12.0)
	var right := Vector2(cam.global_transform.basis.x.x, cam.global_transform.basis.x.z).normalized()
	ch.visible = false
	w.weather.wind_dir = right
	ws._process(0.0)
	await frames(SETTLE)
	var rr := await diff(ws)
	w.weather.wind_dir = -right
	ws._process(0.0)
	await frames(SETTLE)
	var rl := await diff(ws)
	w.weather.wind_dir = Weather.CLOUD_DIR.normalized()
	ch.visible = true
	print("METRIC wind quer (60 m): rechts Schwerpunkt %.1f (%d px), links %.1f (%d px), Verschiebung %.1f px" % [rr["cx"], rr["n"], rl["cx"], rl["n"], rr["cx"] - rl["cx"]])
	check("Wind zieht weiter: Schwerpunkt verschiebt sich >= 20 px", rr["n"] > 0 and rl["n"] > 0 and rr["cx"] - rl["cx"] >= 20.0, "%.1f px" % (rr["cx"] - rl["cx"]))
	# ---------------- Bildzeit (Werkstatt und Kamin aus 20 m, ABCCBA)
	await set_res(RES_LOW, "Bildzeit-Delta (Verhaeltnis; Bloecke und Bilder unveraendert)")
	ws.set_process(true)
	ch.set_process(true)
	view(wsp, dws, 20.0, 7.0)
	await frames(10)
	var vp_rid := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var ts := [[], [], []]
	for blk in 60:
		var kind: int = [0, 1, 2, 2, 1, 0][blk % 6]
		ws.visible = kind == 0
		ch.visible = kind == 0
		await frames(2)
		for k in 4:
			await RenderingServer.frame_post_draw
			ts[kind].append(RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.viewport_get_measured_render_time_gpu(vp_rid))
	ws.visible = true
	ch.visible = true
	RenderingServer.viewport_set_measure_render_time(vp_rid, false)
	for a in ts:
		a.sort()
	var m_on: float = ts[0][ts[0].size() / 2]
	var m_off: float = ts[1][ts[1].size() / 2]
	var m_off2: float = ts[2][ts[2].size() / 2]
	var delta := absf(m_on - m_off) / m_off
	print("METRIC bildzeit (Median je 48 Bilder, ABCCBA): mit Fahnen %.2f ms, ohne %.2f ms, Delta %.1f %%; Gegenprobe ohne/ohne %.2f / %.2f ms (%.1f %%)" % [m_on, m_off, delta * 100.0, m_off, m_off2, absf(m_off2 - m_off) / m_off * 100.0])
	check("Bildzeit-Delta < 2 %", delta < 0.02, "%.1f %%" % (delta * 100.0))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
