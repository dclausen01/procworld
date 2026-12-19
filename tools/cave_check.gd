extends SceneTree

## T418 Teil A: Hoehlen (Eingang, Gang, Dunkelheit). Teil B/C (Erz, Barren, Koop-Zaehlung) kommen mit ihren eigenen Zeilen dazu.
## Ableitung (kopflos, 6 Probewelten): Eingaenge ab 120 m, Dichte, Nichts in Sand/Gras/Wasser (200 Stichproben), Gangmasse, Steigung, Deckung.
## Im Spiel (klein, Seed 1337, echte Tasten und Physik): Eingang aus 15 m im Bild, Gang bis zum Ende und zurueck <= 90 s, Luma ohne und mit Fackel.
## Alles ueber untypisierte Zugriffe: im alten Stand (ohne Hoehlen) laeuft die Pruefung bis zum Ende und ist ROT.
## Hinweis (Hermes): Bildzeit ist nur Hinweis.

const HZ := 60.0
const MAX_WALK_S := 90.0
var fails := 0
var w: Node
var p: Node
var tick := 0
var CV                         ## Skript Caves (null im alten Stand)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func luma_mean(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / maxf(n, 1)

static func dark_count(img: Image, thr := 0.10) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b < thr:
				n += 1
	return n

func make(preset: StringName, seed_v: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = seed_v
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg)
	f.make_lakes([])
	return f

func look_yaw(d: Vector2) -> float:
	return atan2(-d.x, -d.y)

func hide_huds() -> void:
	for c in w.get_children():
		if c is CanvasLayer:
			(c as CanvasLayer).visible = false

static func diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var c := a.get_pixel(x, y)
			var d2 := b.get_pixel(x, y)
			if absf(c.r - d2.r) + absf(c.g - d2.g) + absf(c.b - d2.b) > 0.12:
				n += 1
	return n

func tap_e() -> void:
	key(KEY_E, true)
	key(KEY_E, false)
	await frames(2)

func _on_tick() -> void:
	tick += 1

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	CV = load("res://scripts/caves.gd") if ResourceLoader.exists("res://scripts/caves.gd") else null
	check("Hoehlen vorhanden (Gegenprobe: der alte Stand hat keine)", CV != null and ResourceLoader.exists("res://scripts/cave_world.gd"))
	if CV == null:
		print("INFO fails ", fails)
		quit(1)
		return

	# ---------------------------------------------------------------- Ableitung in sechs Welten
	var n_world := 0
	var n_cave := 0
	var low := 0
	var wet := 0
	var wall_bad := 0
	var depth_bad := []
	var wh_bad := 0
	var branch_bad := 0
	var grade_max := 0.0
	var cover_bad := 0
	var near_bad := 0
	var det_bad := 0
	var stats := []
	var samples := 0
	var t_max := 0.0
	for preset: StringName in [&"klein", &"archipel"]:
		for seed_v: int in [1337, 514372588, 42]:
			var f := make(preset, seed_v)
			var t0 := Time.get_ticks_usec()
			var list: Array = CV.derive(f)
			t_max = maxf(t_max, (Time.get_ticks_usec() - t0) / 1000.0)
			var again: Array = CV.derive(f)
			det_bad += 0 if str(list) == str(again) else 1
			n_world += 1
			var half := f.config.size_m * 0.5
			var rock := 0.0
			var x := -half + 10.0
			while x < half - 10.0:
				var z := -half + 10.0
				while z < half - 10.0:
					if f.height_at(x, z) >= 120.0 and Vector2((f.height_at(x + 1, z) - f.height_at(x - 1, z)) * 0.5, (f.height_at(x, z + 1) - f.height_at(x, z - 1)) * 0.5).length() >= 1.0:
						rock += 100.0
					z += 10.0
				x += 10.0
			var rock_km2 := rock / 1e6
			var want := maxi(1, int(rock_km2 / 6.0))
			if list.size() < want:
				depth_bad.append("%s/%d: %d < %d" % [preset, seed_v, list.size(), want])
			stats.append("%s/%d %d Hoehle(n) bei %.3f km2 Fels" % [preset, seed_v, list.size(), rock_km2])
			for c: Dictionary in list:
				n_cave += 1
				var m: Dictionary = c["segs"][0]
				var mouth: Vector3 = c["mouth"]
				if mouth.y < 120.0:
					low += 1
				if mouth.y - maxf(f.water_surface_at(mouth.x, mouth.z), f.water_level) < 1.0:
					wet += 1
				var d: Vector2 = m["d"]
				var ahead := f.height_at(mouth.x + d.x * 7.0, mouth.z + d.y * 7.0) - f.height_at(mouth.x, mouth.z)
				if ahead < 6.0:
					wall_bad += 1
				var dep: float = c["depth"]
				if dep < 20.0 or dep > 60.0:
					depth_bad.append("tief %.1f" % dep)
				var nb := 0
				for s: Dictionary in c["segs"]:
					var wd: float = s["w"]
					var hh: float = s["h"]
					if wd < 2.5 or wd > 4.0 or hh < 2.2 or hh > 3.0:
						wh_bad += 1
					grade_max = maxf(grade_max, absf(CV.grade_deg(s)))
					if s["kind"] == &"branch":
						nb += 1
					# Deckung: der Fels ueber der Decke (nach dem Vorbau + 5 m)
					var len: float = s["len"]
					var t: float = 7.0 if s["kind"] == &"main" else 2.0
					while t <= len:
						var q := Vector2((s["a"] as Vector3).x, (s["a"] as Vector3).z) + (s["d"] as Vector2) * t
						if f.height_at(q.x, q.y) < (s["a"] as Vector3).y + float(s["g"]) * t + hh + 1.0:
							cover_bad += 1
						t += 2.0
				if nb < 1 or nb > 2:
					branch_bad += 1
			# Stichproben: 200 Punkte in Sand, Gras und Wasser (unter 120 m oder im Wasser): kein Eingang in der Naehe
			var rng := RandomNumberGenerator.new()
			rng.seed = seed_v
			var k := 0
			while k < 200 / 6 + 1:
				var sx := rng.randf_range(-half, half)
				var sz := rng.randf_range(-half, half)
				var h := f.height_at(sx, sz)
				if h < 120.0 or h - f.water_surface_at(sx, sz) < 0.5:
					samples += 1
					k += 1
					for c: Dictionary in list:
						if Vector2((c["mouth"] as Vector3).x - sx, (c["mouth"] as Vector3).z - sz).length() < 4.0:
							near_bad += 1
	check("Eingaenge: 1 je 6 km2 Felsflaeche, mindestens 1 je Welt (Fels ueber 120 m ist nur 0,03-0,25 km2)", depth_bad.is_empty() and n_cave >= n_world, "%d Hoehlen in %d Welten; %s" % [n_cave, n_world, "; ".join(stats)])
	check("Eingang ab 120 m, im Trockenen, vor einer Felswand (>= 6 m Anstieg auf 7 m)", low == 0 and wet == 0 and wall_bad == 0, "unter 120 m %d, nass %d, ohne Wand %d" % [low, wet, wall_bad])
	check("0 Eingaenge in Sand/Gras/Wasser (%d Stichproben unter 120 m oder im Wasser, 4-m-Umkreis)" % samples, near_bad == 0 and samples >= 200, "%d Treffer" % near_bad)
	check("Gang 20-60 m tief, Breite 2,5-4 m, Hoehe 2,2-3 m, 1-2 Abzweige", depth_bad.is_empty() and wh_bad == 0 and branch_bad == 0, "Masse ausserhalb %d, Abzweige falsch %d, Tiefe %s" % [wh_bad, branch_bad, str(depth_bad)])
	check("Gefaelle <= 25 Grad im Gang (Ableitung), Gang liegt unter dem Fels (Deckung >= 1 m)", grade_max <= 25.0 and cover_bad == 0, "groesstes Gefaelle %.1f Grad, ohne Deckung %d Punkte" % [grade_max, cover_bad])
	check("Ableitung deterministisch (zweimal gleich) und schnell (< 1500 ms je Welt)", det_bad == 0 and t_max < 1500.0, "%d Abweichungen, langsamste %.0f ms" % [det_bad, t_max])
	# Gegenprobe der Eingangsregel: ohne die 120-m-Grenze entstehen Eingaenge im Tiefland
	CV.min_h = 0.0
	var low_n := 0
	for sd: int in [1337, 514372588, 42]:
		for c: Dictionary in CV.derive(make(&"klein", sd)):
			if (c["mouth"] as Vector3).y < 120.0:
				low_n += 1
	CV.min_h = 120.0
	print("INFO Gegenprobe ohne 120-m-Grenze: %d Eingaenge unter 120 m (die Zeile 'Eingang ab 120 m' wuerde rot)" % low_n)
	check("Gegenprobe der Pruefung: ohne die Grenze gibt es Eingaenge unter 120 m", low_n > 0, "%d" % low_n)

	# ---------------------------------------------------------------- im Spiel
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.weather.force(&"clear", 1.0)
	var cw = w.get("caves")
	check("Welt hat Hoehlen (kleine Welt, Seed 1337: >= 1)", cw != null and cw.caves.size() >= 1, "%d" % (cw.caves.size() if cw != null else -1))
	if cw == null or cw.caves.is_empty():
		print("INFO fails ", fails)
		quit(1)
		return
	physics_frame.connect(_on_tick)
	var c: Dictionary = cw.caves[0]
	var m: Dictionary = c["segs"][0]
	var d: Vector2 = m["d"]
	var mouth: Vector3 = c["mouth"]
	var door := Vector3(mouth.x + d.x * c["approach"], mouth.y + 1.2, mouth.z + d.y * c["approach"])

	# Eingang aus 15 m: dunkle Pixel gegenueber der nackten Felswand (Portal ausgeblendet)
	root.disable_3d = false
	hide_huds()
	var eye := Vector3(mouth.x - d.x * 15.0, w.terrain.height_at(mouth.x - d.x * 15.0, mouth.z - d.y * 15.0), mouth.z - d.y * 15.0)
	p.position = eye
	p.velocity = Vector3.ZERO
	p.yaw = look_yaw(d)
	p.rotation.y = p.yaw
	var camp: Vector3 = eye + Vector3(0, 1.7, 0)
	p.pitch = atan2(door.y - camp.y, 15.0 + float(c["approach"]))
	p.camera.rotation.x = p.pitch
	var portal: Node3D = cw.get_node("Portal_%d" % int(c["id"]))
	await frames(4)
	portal.visible = true
	var with_img := await shot()
	portal.visible = false
	var without := await shot()
	portal.visible = true
	with_img.save_png(OS.get_environment("PW_CAVE_SHOTS") + "/eingang_mit.png") if OS.get_environment("PW_CAVE_SHOTS") != "" else null
	var dk := dark_count(with_img) - dark_count(without)
	check("Eingang aus 15 m sichtbar: >= 300 dunkle Pixel mehr als an der nackten Felswand", dk >= 300, "%d dunkle Pixel mehr (%d gegen %d)" % [dk, dark_count(with_img), dark_count(without)])

	# Arbeit je Bild am Eingang (Hinweis Hermes: Urteil ueber Draw Calls und Dreiecke, nicht ueber die Uhr)
	cw.visible = false
	await shot()
	var st0 := Vector2(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	cw.visible = true
	await shot()
	var st1 := Vector2(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
	check("Arbeit je Bild am Eingang durch die Hoehle: <= 10 Draw Calls, <= 3000 Dreiecke (Bildzeit nur Hinweis)", st1.x - st0.x <= 10.0 and st1.y - st0.y <= 3000.0, "%+d Draw Calls, %+d Dreiecke" % [int(st1.x - st0.x), int(st1.y - st0.y)])

	# Gang ablaufen mit echter Taste W: bis zum Ende, in den Abzweig, zurueck zur Tuer
	var segs: Array = c["segs"]
	var main_end: Vector2 = cw.call("_xz", m, float(m["len"]) - 1.0, 0.0)
	var b: Dictionary = segs[1]
	var cut: Dictionary = (m["cuts"] as Array)[0]
	var junction: Vector2 = cw.call("_xz", m, float(cut["t"]), 0.0)
	var b_end: Vector2 = cw.call("_xz", b, float(b["len"]) - 1.0, 0.0)
	var b_in: Vector2 = cw.call("_xz", b, 1.0, 0.0)
	var start := Vector2(mouth.x - d.x * 4.0, mouth.z - d.y * 4.0)
	p.position = Vector3(start.x, w.terrain.height_at(start.x, start.y), start.y)
	p.velocity = Vector3.ZERO
	await frames(3)
	var route := [[main_end, "Ende"], [junction, "Abzweig"], [b_in, "Abzweig-Eingang"], [b_end, "Abzweig-Ende"], [b_in, "zurueck"], [junction, "zurueck"], [Vector2(mouth.x - d.x * 2.0, mouth.z - d.y * 2.0), "Tuer"]]
	var t_start := tick
	var reached := []
	var inside_seen := false
	var slope_max := 0.0
	var ymax_drop := 0.0
	var last_xz := Vector2(p.position.x, p.position.z)
	var last_y: float = p.position.y
	var acc := 0.0
	var acc_dy := 0.0
	var was_in := false
	var step_max := 0.0
	key(KEY_W, true)
	for leg in route:
		var tgt: Vector2 = leg[0]
		var t_leg := tick
		while tick - t_leg < int(MAX_WALK_S * HZ):
			var here := Vector2(p.position.x, p.position.z)
			if here.distance_to(tgt) < 0.9:
				reached.append(str(leg[1]))
				break
			var dir := (tgt - here).normalized()
			p.yaw = look_yaw(dir)
			p.rotation.y = p.yaw
			await physics_frame
			inside_seen = inside_seen or cw.inside
			if cw.inside != was_in:   # Uebergang Tuer: die Stufe messen, das Fenster nicht in die Steigung rechnen
				step_max = maxf(step_max, absf(p.position.y - last_y))
				acc = 0.0
				acc_dy = 0.0
				last_xz = Vector2(p.position.x, p.position.z)
				last_y = p.position.y
				was_in = cw.inside
				continue
			var now := Vector2(p.position.x, p.position.z)
			acc += now.distance_to(last_xz)
			acc_dy += p.position.y - last_y
			last_xz = now
			last_y = p.position.y
			if acc >= 0.5:
				if cw.inside:
					var ang := absf(rad_to_deg(atan2(acc_dy, acc)))
					if ang > slope_max:
						slope_max = ang
						print("INFO steilstes Fenster %.1f Grad bei (%.1f, %.1f, %.1f) Weg %d" % [ang, p.position.x, p.position.y, p.position.z, reached.size()])
				acc = 0.0
				acc_dy = 0.0
	key(KEY_W, false)
	var secs := float(tick - t_start) / HZ
	check("Spieler kommt bis zum Ende, in den Abzweig und wieder heraus (7 Wegpunkte, echte Taste W)", reached.size() == route.size() and inside_seen and not cw.inside, "erreicht %s, drinnen gesehen %s, am Ende drinnen %s" % [str(reached), str(inside_seen), str(cw.inside)])
	check("Weg in <= %d s ablaufbar" % int(MAX_WALK_S), reached.size() == route.size() and secs <= MAX_WALK_S, "%.1f s" % secs)
	check("Stufe an der Tuer (Gelaende -> Gangboden, beim Ueberschreiten) <= 0,6 m (STEP_UP)", step_max <= 0.6, "groesste Stufe %.2f m" % step_max)
	check("Steigung im Gang <= 25 Grad (gemessen an der echten Bewegung, 0,5-m-Fenster)", slope_max <= 25.0, "groesste %.1f Grad" % slope_max)

	# Gangmasse an 5 Messstellen (Kollision: Breite ueber resolve, Hoehe ueber ceiling_at - floor_at)
	p.position = Vector3(mouth.x + d.x * 8.0, mouth.y, mouth.z + d.y * 8.0)
	cw.inside = true
	cw.active = 0
	var wid_bad := 0
	var hei_bad := 0
	var rows := []
	for i in 5:
		var t: float = 8.0 + (float(m["len"]) - 3.0 - 8.0) * float(i) / 4.0
		for k in (m["cuts"] as Array):   # nicht an einem Abzweig messen (dort ist der Gang breiter)
			if absf(t - float(k["t"])) < float(k["half"]) + 1.5:
				t = float(k["t"]) + float(k["half"]) + 2.0 if float(k["t"]) + float(k["half"]) + 2.0 < float(m["len"]) - 1.0 else float(k["t"]) - float(k["half"]) - 2.0
		var c0: Vector2 = cw.call("_xz", m, t, 0.0)
		var edge := [0.0, 0.0]
		for sgn in [-1, 1]:
			var lo := 0.0   # noch nicht verschoben
			var hi := 6.0   # sicher verschoben
			for it in 24:   # Halbierung: Kante auf < 1e-6 m genau (vorher 0,02-m-Schritte: bis zu 4 cm Ueberschuss je Seite)
				var mid := (lo + hi) * 0.5
				var q: Vector2 = cw.call("_xz", m, t, mid * sgn)
				var r: Vector3 = cw.resolve(Vector3(q.x, mouth.y, q.y))
				if Vector2(r.x, r.z).distance_to(q) > 1e-4:
					hi = mid
				else:
					lo = mid
			edge[0 if sgn < 0 else 1] = lo
		var width: float = edge[0] + edge[1] + 2.0 * float(cw.R)
		var hgt: float = cw.ceiling_at(c0.x, c0.y) - cw.floor_at(c0.x, c0.y)
		rows.append("t%.0f %.3f x %.3f (Ableitung %.3f)" % [t, width, hgt, float(m["w"])])
		if absf(width - float(m["w"])) > 0.002 or width < 2.5 - 0.002 or width > 4.0 + 0.002:   # Toleranz 2 mm (Halbierung), Kollision = Ableitung = Ticket 2,5-4,0
			wid_bad += 1
		if hgt < 2.2 or hgt > 3.0:
			hei_bad += 1
	check("5 Messstellen: Breite 2,5-4 m und Hoehe 2,2-3 m (Kollision)", wid_bad == 0 and hei_bad == 0, "; ".join(rows))
	# Gegenprobe der Messung: eine um 4 cm zu breite Kollision (4,02 m statt 4,0) muss die Zeile rot machen
	var w_keep: float = m["w"]
	m["w"] = 4.02
	var tq: float = 8.0
	var e2 := [0.0, 0.0]
	for sgn in [-1, 1]:
		var lo := 0.0
		var hi := 6.0
		for it in 24:
			var mid := (lo + hi) * 0.5
			var q2: Vector2 = cw.call("_xz", m, tq, mid * sgn)
			var r2: Vector3 = cw.resolve(Vector3(q2.x, mouth.y, q2.y))
			if Vector2(r2.x, r2.z).distance_to(q2) > 1e-4:
				hi = mid
			else:
				lo = mid
		e2[0 if sgn < 0 else 1] = lo
	var wide: float = e2[0] + e2[1] + 2.0 * float(cw.R)
	m["w"] = w_keep
	check("Gegenprobe der Messung: Kollision auf 4,02 m gestellt -> gemessen > 4,0 (Zeile wuerde rot)", wide > 4.0 + 0.002, "%.3f m" % wide)
	cw.leave()

	# Dunkelheit: 5 m hinter der Tuer, ohne und mit Fackel
	var depth5 := Vector2(mouth.x + d.x * (float(c["approach"]) + 5.0), mouth.z + d.y * (float(c["approach"]) + 5.0))
	p.position = Vector3(mouth.x - d.x * 1.0, w.terrain.height_at(mouth.x - d.x * 1.0, mouth.z - d.y * 1.0), mouth.z - d.y * 1.0)
	p.yaw = look_yaw(d)
	p.rotation.y = p.yaw
	await frames(2)
	key(KEY_W, true)
	var t_walk := tick
	while Vector2(p.position.x, p.position.z).distance_to(depth5) > 0.5 and tick - t_walk < 600:
		p.yaw = look_yaw((depth5 - Vector2(p.position.x, p.position.z)).normalized())
		p.rotation.y = p.yaw
		await physics_frame
	key(KEY_W, false)
	await frames(3)
	p.pitch = 0.0
	p.camera.rotation.x = 0.0
	var dark_img := await shot()
	var l_dark := luma_mean(dark_img)
	check("Dunkelheit: 5 m hinter der Tuer, ohne Fackel mittags Luma <= 0,05", cw.inside and l_dark <= 0.05, "drinnen %s, Luma %.4f" % [str(cw.inside), l_dark])
	# Gegenprobe der Messung: laesst man die Sonne in den Innenraum, wird es hell
	w.sun.light_cull_mask = 0xFFFFF
	var bright := luma_mean(await shot())
	w.sun.light_cull_mask = 0xFFFFF & ~2
	print("INFO Gegenprobe Sonne darf hinein: Luma %.4f (die Dunkelheitszeile wuerde rot)" % bright)
	check("Gegenprobe der Pruefung: mit Sonne im Innenraum ist die Luma ueber 0,05", bright > 0.05, "%.4f" % bright)
	w.hand.owned[&"torch"] = true
	w.hand.select(&"torch")
	await frames(6)
	var lit_img := await shot()
	var l_lit := luma_mean(lit_img)
	check("Fackel im Gang: Luma >= 0,25 im Bild (Fackel leuchtet auch tagsueber im Gang)", l_lit >= 0.25, "%.4f (Licht %.2f)" % [l_lit, w.hand.light_energy()])
	w.hand.select(&"")

	# ================================================================ Teil B: Spitzhacke, Erzadern, Hub-Zaehler
	var tool_cost: Dictionary = w.hand.recipe(&"pickaxe")["cost"] if HandTool.TOOLS.has(&"pickaxe") else {}   # alter Stand: kein Rezept -> leer
	check("Spitzhacke: eigenes Werkzeug fuer 2 Holz + 3 Stein an der Werkbank, kein Stufensystem", tool_cost == {&"wood": 2, &"stone": 3} and HandTool.TOOLS.has(&"pickaxe") and w.hand.recipe(&"pickaxe")["unlock"]["art"] == &"werkbank", str(tool_cost))
	var bench := {"uid": 1, "id": &"workbench", "pos": p.position + Vector3(2.0, 0, 0), "rot": 0, "supported": true}
	cw.leave()
	p.position = Vector3(mouth.x - d.x * 3.0, w.terrain.height_at(mouth.x - d.x * 3.0, mouth.z - d.y * 3.0), mouth.z - d.y * 3.0)
	var tl: Array[Dictionary] = []
	w.builder.restore(tl, 100)
	w.inventory.items = {&"wood": 2, &"stone": 3}
	var no_bench: Dictionary = w.hand.craft_state(&"pickaxe")
	var typed: Array[Dictionary] = []
	typed.assign([bench])
	w.builder.restore(typed, 100)
	var made: bool = w.hand.craft(&"pickaxe")
	check("Spitzhacke herstellen: ohne Werkbank nicht, mit Werkbank 1 Stueck, Kosten exakt abgezogen", (not no_bench["ok"]) and made and w.hand.owned.has(&"pickaxe") and w.inventory.count(&"wood") == 0 and w.inventory.count(&"stone") == 0, "ohne Werkbank '%s', Holz %d Stein %d" % [str(no_bench["reason"]), w.inventory.count(&"wood"), w.inventory.count(&"stone")])
	w.builder.restore(tl, 100)

	# Adern aus der Ableitung: 3-6 je Hoehle in den 6 Welten, Erzarten, Kristall 1 je 3 Hoehlen (Stichprobe 9 Hoehlen)
	var vein_bad := 0
	var no_iron := 0
	var coal_bad := 0
	var kinds_all := []
	for preset: StringName in [&"klein", &"archipel"]:
		for seed_v: int in [1337, 514372588, 42]:
			for cc: Dictionary in CV.derive(make(preset, seed_v)):
				var nv: int = (cc.get("veins", []) as Array).size()
				if nv < 3 or nv > 6:
					vein_bad += 1
				var ki := (cc.get("veins", []) as Array).map(func(v): return v["kind"])
				if not ki.has(&"iron"):
					no_iron += 1
				var nc: int = ki.count(&"coal")
				if nc < 1 or nc > 2:
					coal_bad += 1
				kinds_all.append(ki)
	check("Adern: 3-6 je Hoehle, mindestens eine Eisenader, 1-2 Kohle (6 Welten)", vein_bad == 0 and no_iron == 0 and coal_bad == 0 and kinds_all.size() == 6, "falsche Zahl %d, ohne Eisen %d, Kohle falsch %d; %s" % [vein_bad, no_iron, coal_bad, str(kinds_all.map(func(k): return k.size()))])
	var sample := 0
	var crystal := 0
	var seeds9 := [1337, 514372588, 42, 7, 100, 2024, 31415, 999, 12345, 777, 5150, 8675309]
	for sd: int in seeds9:
		if sample >= 9:
			break
		for cc: Dictionary in CV.derive(make(&"klein", sd)):
			if sample >= 9:
				break
			sample += 1
			if (cc.get("veins", []) as Array).any(func(v): return v["kind"] == &"crystal"):
				crystal += 1
	check("Kristall selten: 1 je 3 Hoehlen (Stichprobe %d Hoehlen: 2-4 mit Kristall)" % sample, sample == 9 and crystal >= 2 and crystal <= 4, "%d von %d Hoehlen haben eine Kristallader" % [crystal, sample])

	# Abbau solo mit echter Taste E: jede Ader 3 Ernten, dann leer
	var orn = w.get("ore")
	var all_veins := 0   # T472: die Welt hat jetzt auch die Start-Hoehle
	for cc: Dictionary in cw.caves:
		all_veins += (cc.get("veins", []) as Array).size()
	check("Erz-Knoten und Register: Adern der Hoehle stehen als Objekte (Art ore, Hub-Art)", orn != null and w.objects.count(&"ore") == all_veins and Authority.classify(&"ore") == &"hub", "%d Objekte von %d Adern in %d Hoehlen, Art %s" % [w.objects.count(&"ore"), all_veins, cw.caves.size(), str(Authority.classify(&"ore"))])
	var vein_n: int = (c.get("veins", []) as Array).size()
	if orn == null:
		check("Abbau, Bild und Koop nicht pruefbar: es gibt keinen Erz-Knoten (alter Stand)", false, "w.ore fehlt")
	else:
		var vi := 0
		for k in (c["veins"] as Array).size():
			if c["veins"][k]["kind"] == &"iron":
				vi = k
				break
		var vd: Dictionary = c["veins"][vi]
		var vseg: Dictionary = c["segs"][int(vd["seg"])]
		var stand: Vector2 = cw.call("_xz", vseg, float(vd["t"]), 0.0)
		p.position = Vector3(stand.x, cw.floor_at(stand.x, stand.y), stand.y)
		cw.inside = true
		cw.active = 0
		cw._prev = stand
		p.velocity = Vector3.ZERO
		await frames(2)
		var cam_p: Vector3 = p.position + Vector3(0, p.eye_height, 0)
		var dir: Vector3 = ((vd["pos"] as Vector3) - cam_p).normalized()
		p.yaw = atan2(-dir.x, -dir.z)
		p.rotation.y = p.yaw
		p.pitch = asin(dir.y)
		p.camera.rotation.x = p.pitch
		w.inventory.items = {}
		# sichtbar im Bild: mit Fackel zeigt die Ader Pixel, die ohne sie (ausgeblendet) fehlen
		var vm: MeshInstance3D = cw.get_node("Veins_%d" % int(c["id"]))
		w.hand.select(&"torch")
		await frames(4)
		cw.call("set_vein_left", 0, int(vd["vein"]), 3)
		var full_tris := (vm.mesh as ArrayMesh).get_faces().size() / 3
		var v_on := await shot()
		cw.call("set_vein_left", 0, int(vd["vein"]), 0)   # leere Ader: Netz weg (tick() setzt visible selbst zurueck, darum ueber den Zustand)
		var v_off := await shot()
		cw.call("set_vein_left", 0, int(vd["vein"]), 3)
		if OS.get_environment("PW_CAVE_SHOTS") != "":
			v_on.save_png(OS.get_environment("PW_CAVE_SHOTS") + "/ader_an.png")
			v_off.save_png(OS.get_environment("PW_CAVE_SHOTS") + "/ader_aus.png")
		var vpx := diff_px(v_on, v_off)
		check("Ader im Bild: mit Fackel >= 200 Pixel Unterschied gegen die nackte Wand", vpx >= 200, "%d Pixel" % vpx)
		w.hand.select(&"")
		root.disable_3d = true
		var stam0: float = p.stamina.value if p.get("stamina") != null else -1.0
		# ohne Spitzhacke in der Hand: Hinweis, nichts kommt
		w.hand.select(&"")
		await frames(3)
		var offer_txt := ""
		for o in orn.offers():
			offer_txt = str(o["text"])
		await tap_e()
		var tw0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - tw0 < 1500:   # Echtzeit: laenger als ein Hieb (0,9 s)
			await process_frame
		check("ohne Spitzhacke in der Hand: Angebot nennt sie, E gibt nichts", offer_txt.contains("Spitzhacke") and w.inventory.count(&"iron_ore") == 0 and orn.left_of(int(c["id"]), int(vd["vein"])) == 3, "Angebot '%s', Erz %d, Rest %d" % [offer_txt, w.inventory.count(&"iron_ore"), orn.left_of(int(c["id"]), int(vd["vein"]))])
		w.hand.select(&"pickaxe")
		await frames(3)
		var got := []
		var times := []
		for k in 4:
			var before: int = w.inventory.count(&"iron_ore")
			var t_k := Time.get_ticks_msec()
			var g0 := tick
			await tap_e()
			var waited := 0
			while w.inventory.count(&"iron_ore") == before and waited < 150:
				await process_frame
				waited += 1
			got.append(w.inventory.count(&"iron_ore") - before)
			times.append((Time.get_ticks_msec() - t_k) / 1000.0)
			await frames(10)
		var left_end: int = orn.left_of(int(c["id"]), int(vd["vein"]))
		check("Eisenader: genau 3 Ernten (1 Eisenerz je Ernte), die 4. gibt nichts (Rest 0)", got == [1, 1, 1, 0] and w.inventory.count(&"iron_ore") == 3 and left_end == 0, "Ernten je Versuch %s, Eisenerz %d, Rest %d" % [str(got), w.inventory.count(&"iron_ore"), left_end])
		var stam1: float = p.stamina.value if p.get("stamina") != null else -1.0
		check("Abbau kostet keine Ausdauer (wie das Faellen)", absf(stam1 - stam0) < 0.01 or stam1 >= stam0, "%.2f -> %.2f" % [stam0, stam1])
		var vmesh: MeshInstance3D = cw.get_node("Veins_%d" % int(c["id"]))
		var tris_after := (vmesh.mesh as ArrayMesh).get_faces().size() / 3 if vmesh.mesh.get_surface_count() > 0 else 0
		var vj0 := (int(vd["vein"]) + 1) % (c["veins"] as Array).size()
		check("Adern im Bild: abgebaute Ader zeigt nichts mehr (0), die anderen noch alle 3 Erzstuecke; ein Netz je Hoehle", int(cw.call("vein_left_shown", 0, int(vd["vein"]))) == 0 and int(cw.call("vein_left_shown", 0, vj0)) == 3 and tris_after > 0 and tris_after < full_tris, "abgebaut %d, andere %d, Dreiecke %d -> %d" % [int(cw.call("vein_left_shown", 0, int(vd["vein"]))), int(cw.call("vein_left_shown", 0, vj0)), full_tris, tris_after])
		# Zustand im Speicherstand: nur die angebrochene Ader steht drin (sparse), mit Rest 0
		var saved: Array = w.objects.to_save_kind(&"ore")
		check("Spielstand: die abgebaute Ader steht mit Rest 0 im Register-Stand (sparse: nur Geaendertes)", saved.size() == 1 and int((saved[0]["state"] as Dictionary).get("left", -1)) == 0, "%d Eintraege %s" % [saved.size(), str(saved.map(func(e): return e.get("state", {})))])
		# Koop-Weg im Client: Anfrage statt Buchung, Buchung erst mit der Antwort des Hubs
		var vj := (vi + 1) % (c["veins"] as Array).size()
		var vd2: Dictionary = c["veins"][vj]
		var hub_was: bool = w.creatures.hub_mode
		w.creatures.hub_mode = true   # der echte Weg: die Welt reicht ihn jedes Bild an den Erz-Knoten weiter
		await frames(3)
		var reqs := []
		var cb := func(cv, vn): reqs.append([cv, vn])
		orn.mine_request.connect(cb)
		var inv_kind: StringName = ({&"iron": &"iron_ore", &"coal": &"coal", &"crystal": &"crystal"} as Dictionary)[vd2["kind"]]
		var inv0: int = w.inventory.count(inv_kind)
		orn.mine(int(c["id"]), int(vd2["vein"]))
		var tw := Time.get_ticks_msec()
		while reqs.is_empty() and Time.get_ticks_msec() - tw < 5000:
			await process_frame
		await frames(5)
		var pend_ok: bool = reqs.size() == 1 and w.inventory.count(inv_kind) == inv0 and orn.left_of(int(c["id"]), int(vd2["vein"])) == 3
		orn.on_hub_ore({"ok": true, "cave": int(c["id"]), "vein": int(vd2["vein"]), "left": 2})
		var booked: bool = w.inventory.count(inv_kind) == inv0 + 1 and orn.left_of(int(c["id"]), int(vd2["vein"])) == 2
		orn.on_hub_state([{"cave": int(c["id"]), "vein": int(vd2["vein"]), "left": 1}])   # ein anderer Spieler hat geerntet
		var other: bool = w.inventory.count(inv_kind) == inv0 + 1 and orn.left_of(int(c["id"]), int(vd2["vein"])) == 1
		orn.on_hub_ore({"ok": false, "cave": int(c["id"]), "vein": int(vd2["vein"]), "left": 0, "reason": "erschoepft"})
		var gone: bool = w.inventory.count(inv_kind) == inv0 + 1 and orn.left_of(int(c["id"]), int(vd2["vein"])) == 0
		orn.mine_request.disconnect(cb)
		w.creatures.hub_mode = hub_was
		await frames(3)
		check("Koop im Client: E schickt nur eine Anfrage (nichts gebucht), Antwort ok bucht 1 Erz, fremde Ernte senkt den Rest ohne Erz, 'erschoepft' leert die Ader", pend_ok and booked and other and gone, "Anfrage %s, gebucht %s, fremd %s, erschoepft %s" % [str(pend_ok), str(booked), str(other), str(gone)])
	# Arbeit: export_for_hub
	var tx := Time.get_ticks_usec()
	var ex: Array = w.creatures.export_for_hub()
	var ex_ms := (Time.get_ticks_usec() - tx) / 1000.0
	check("export_for_hub <= 400 ms", ex_ms <= 400.0, "%.1f ms (%d Kreaturen)" % [ex_ms, ex.size()])
	root.disable_3d = true
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
