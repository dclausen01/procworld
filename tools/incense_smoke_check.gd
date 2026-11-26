extends SceneTree

## T181: winzige Rauchsaeule ueber dem Raeucherwerk (Seed 1337, kleine Welt). Ein Raeucherwerk auf ebenem Grund nahe dem Spawn.
## Pixelprobe (Bild mit gegen ohne Saeule, Flacker-Maske aus zwei Bildern ohne): bei 5 m >= 60 Pixel, bei 40 m 0 Pixel. Wind zweimal quer zum Blick
## (Schwerpunkt der Rauch-Pixel wandert mit). Kein Licht, Schatten, Kollision, Ton. Masse: 1,2 m hoch, unten 0,15 m breit, 2-3 Schwaden.
## Erscheint genau dann, wenn ein Raeucherwerk steht: nach Speichern/Laden (Savegame.capture/apply wie die Welt) wieder da, nach dem Abbau 0 Saeulen
## und 0 Pixel, im fremden Segment (B) am dort gesetzten Raeucherwerk. Bildzeit mit/ohne < 1 %. Render 133_raeucherwerk.
var fails := 0
var w: Node
var cam: Camera3D
var b: Builder

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func plumes() -> Array:
	return w.find_children("IncenseSmoke", "SmokePlume", true, false)

## Pixel, die sich mit/ohne Saeule unterscheiden (Saeule steht still); Flackern (zwei Bilder ohne) zaehlt nicht. Schwerpunkt x, Bilder.
func plume_diff(sp: SmokePlume, thr := 0.03) -> Dictionary:
	sp.set_process(false)
	var on := await shot()
	sp.visible = false
	var off := await shot()
	var off2 := await shot()
	sp.visible = true
	var on2 := await shot()
	sp.set_process(true)
	var n := 0
	var sx := 0.0
	for y in on.get_height():
		for x in on.get_width():
			var a := on.get_pixel(x, y)
			var a2 := on2.get_pixel(x, y)
			var c := off.get_pixel(x, y)
			var c2 := off2.get_pixel(x, y)
			# zaehlt nur, wo die Szene in beiden Zustaenden stillstand (an = an, aus = aus): Nachladen nach einem Kamerasprung faellt heraus
			if absf(c.r - c2.r) + absf(c.g - c2.g) + absf(c.b - c2.b) > thr or absf(a.r - a2.r) + absf(a.g - a2.g) + absf(a.b - a2.b) > thr:
				continue
			if absf(a.r - c.r) + absf(a.g - c.g) + absf(a.b - c.b) > thr:
				n += 1
				sx += x
	return {"n": n, "cx": sx / maxf(n, 1.0), "on": on, "off": off}

## Pixel, die sich zwischen zwei Bildern unterscheiden (fuer "abgebaut": Bild jetzt gegen Bild ohne alles vorher).
func img_diff(a: Image, c: Image, thr := 0.03) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := c.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > thr:
				n += 1
	return n

## Kamera dist m vor der Saeule (Richtung dir), Augenhoehe 1,7 m ueber dem Gelaende, Blick auf die Saeulenmitte.
func view(base: Vector3, dir: Vector2, dist: float) -> void:
	var f: HeightField = w.terrain
	var p := Vector2(base.x, base.z) + dir * dist
	cam.global_position = Vector3(p.x, f.height_at(p.x, p.y) + 1.7, p.y)
	cam.look_at(base + Vector3(0, 0.6, 0))

## Ebener Platz (5 m Umkreis) mit freier Sicht nach `dir` bis 40 m, nahe dem Spawn.
func site(f: HeightField) -> Dictionary:
	var c0: Vector2 = f.find_spawn()
	var best := {}
	var bs := 1e9
	for dx in range(-60, 61, 6):
		for dz in range(-60, 61, 6):
			var c := c0 + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 3.0:
				continue
			var h0 := f.height_at(c.x, c.y)
			var rough := 0.0
			for k in 8:
				rough = maxf(rough, absf(f.height_at(c.x + cos(k * 0.785) * 5.0, c.y + sin(k * 0.785) * 5.0) - h0))
			for k in 8:
				var d := Vector2.from_angle(k * TAU / 8.0)
				var clear := 1e9
				var eye_at := c + d * 40.0
				var eye := f.height_at(eye_at.x, eye_at.y) + 1.7   # Augenhoehe am Standort in 40 m
				for s in range(1, 40):
					var q := c + d * float(s)
					clear = minf(clear, lerpf(h0 + 0.6, eye, s / 40.0) - f.height_at(q.x, q.y))
				var score := rough - minf(clear, 1.0) * 2.0
				if clear > 0.3 and score < bs:
					bs = score
					best = {"pos": Vector3(c.x, h0, c.y), "dir": d}
	return best

func incense_piece(uid: int, pos: Vector3) -> Dictionary:
	return {"uid": uid, "id": &"incense", "pos": pos, "rot": 0, "supported": true}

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
	if w.smoke != null:
		w.smoke.visible = false   # Werkstatt-Fahne (T177) aus dem Bild
	b = w.builder
	var f: HeightField = w.terrain
	cam = Camera3D.new()
	cam.fov = 70.0
	w.add_child(cam)
	cam.current = true
	# --- ohne Raeucherwerk: keine Saeule
	var s := site(f)
	var base: Vector3 = s["pos"]
	var dir: Vector2 = s["dir"]
	check("Ohne Raeucherwerk keine Rauchsaeule", plumes().is_empty(), "%d" % plumes().size())
	# --- Raeucherwerk setzen
	b.restore([incense_piece(1, base)], 10)
	await frames(3)
	var ps := plumes()
	check("Mit Raeucherwerk genau eine Saeule (am Modul)", ps.size() == 1, "%d" % ps.size())
	if ps.size() != 1:
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return
	var sp: SmokePlume = ps[0]
	var tip := sp.global_position
	var shadow := 0
	for mi in sp.find_children("*", "GeometryInstance3D", true, false):
		if (mi as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow += 1
	var coll := sp.find_children("*", "CollisionObject3D", true, false).size()
	var lights := sp.find_children("*", "Light3D", true, false).size()
	var audio := sp.find_children("*", "AudioStreamPlayer3D", true, false).size() + sp.find_children("*", "AudioStreamPlayer", true, false).size()
	check("Kein Licht, kein Schatten, keine Kollision, kein Ton", shadow == 0 and coll == 0 and lights == 0 and audio == 0, "Schatten %d, Kollision %d, Licht %d, Ton %d" % [shadow, coll, lights, audio])
	print("METRIC masse: Fuss %.2f m ueber dem Modulfuss (Glutspitze), Hoehe %.2f m, Flocke unten %.2f m, oben %.2f m, Schwaden %d, Flocken je Schwade %d, Deckkraft hoechstens %.2f, ausblenden %.0f-%.0f m" % [tip.y - base.y, sp.height, sp.size0, sp.size0 + sp.size_grow, sp.columns, sp.puffs, sp.alpha_max, sp.fade_from, sp.vis_end])
	check("Masse: 1,2 m hoch, unten 0,15 m breit, 2-3 Schwaden", absf(sp.height - 1.2) < 0.001 and absf(sp.size0 - 0.15) < 0.001 and sp.columns >= 2 and sp.columns <= 3, "")
	# --- 5 m und 40 m
	view(base, dir, 5.0)
	await frames(30)
	var r5 := await plume_diff(sp)
	view(base, dir, 40.0)
	await frames(30)
	var r40 := await plume_diff(sp)
	var in40 := sp.in_range
	# Gegenprobe: dieselbe 40-m-Sicht ohne Sichtgrenze - die Saeule muss dann zu sehen sein (sonst verdeckt das Gelaende und 0 Pixel saegt nichts)
	var ve := sp.vis_end
	var ff := sp.fade_from
	sp.vis_end = 1e6
	sp.fade_from = 1e6
	await frames(3)
	var r40free := await plume_diff(sp)
	sp.vis_end = ve
	sp.fade_from = ff
	await frames(3)
	print("METRIC pixel: 5 m %d, 40 m %d (Saeule in Sichtweite bei 40 m: %s); Gegenprobe 40 m ohne Sichtgrenze %d Pixel" % [r5["n"], r40["n"], str(in40), r40free["n"]])
	check("Gegenprobe: bei 40 m ohne Sichtgrenze ist die Saeule zu sehen (freie Sicht)", r40free["n"] > 0, "%d" % r40free["n"])
	check("Bei 5 m mindestens 60 Pixel", r5["n"] >= 60, "%d" % r5["n"])
	check("Ab 40 m 0 Pixel (kein Leuchtfeuer)", r40["n"] == 0, "%d" % r40["n"])
	# --- Wind zweimal quer zum Blick (3 m Abstand, Saeule zur Haelfte gewachsen)
	view(base, dir, 3.0)
	var right := Vector2(cam.global_transform.basis.x.x, cam.global_transform.basis.x.z).normalized()
	w.weather.wind_dir = right
	sp.t = 1.0
	await frames(2)
	var rr := await plume_diff(sp)
	w.weather.wind_dir = -right
	await frames(2)
	var rl := await plume_diff(sp)
	w.weather.wind_dir = Weather.CLOUD_DIR.normalized()
	print("METRIC wind quer (3 m): nach rechts Schwerpunkt x %.1f (%d Pixel), nach links %.1f (%d Pixel), Unterschied %.1f px" % [rr["cx"], rr["n"], rl["cx"], rl["n"], rr["cx"] - rl["cx"]])
	check("Zieht mit dem bestehenden Wind (zwei Richtungen, Schwerpunkt wandert zur Windseite)", rr["n"] > 60 and rl["n"] > 60 and rr["cx"] - rl["cx"] > 4.0, "%.1f px" % (rr["cx"] - rl["cx"]))
	# --- Bildzeit (Renderzeit, ABCCBA, 5-m-Sicht)
	view(base, dir, 5.0)
	await frames(6)
	# Paarweise im Wechsel: je Zyklus an / aus / aus (Gegenprobe), jeder Zustand 1 Vorlaufbild + 1 gemessenes Bild; je Zyklus die relative Differenz
	# an gegen aus und aus gegen aus (Grundrauschen); Median ueber 40 Zyklen. Langsame Lastschwankungen fallen so heraus.
	# Verstaerker: 19 weitere Saeulen an derselben Glutspitze (je 4 cm versetzt) - gemessen werden 20 Saeulen gegen keine, die Kosten einer
	# Saeule sind ein Zwanzigstel (das Grundrauschen der Bildzeit unter llvmpipe liegt bei ~1 %, eine einzelne Saeule liegt darunter)
	var extra: Array[SmokePlume] = []
	for k in 19:
		var e := SmokePlume.incense()
		e.weather = w.weather
		e.t = k * 0.23
		sp.get_parent().add_child(e)
		e.position = sp.position + Vector3((k % 5 - 2) * 0.04, 0, (k / 5 - 2) * 0.04)
		extra.append(e)
	await frames(3)
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var d_on := []
	var d_noise := []
	var t_on := []
	var t_off := []
	for cyc in 60:
		var v := []
		for kind in [0, 1, 2]:
			sp.visible = kind == 0
			for e in extra:
				e.visible = kind == 0
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			v.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.viewport_get_measured_render_time_gpu(vp))
		var ref: float = (v[1] + v[2]) * 0.5
		d_on.append((v[0] - ref) / ref)
		d_noise.append((v[2] - v[1]) / ref)
		t_on.append(v[0])
		t_off.append(ref)
	sp.visible = true
	for e in extra:
		e.queue_free()
	RenderingServer.viewport_set_measure_render_time(vp, false)
	for a in [d_on, d_noise, t_on, t_off]:
		a.sort()
	var m_on: float = t_on[t_on.size() / 2]
	var m_off: float = t_off[t_off.size() / 2]
	var d20: float = d_on[d_on.size() / 2]
	var delta := absf(d20) / 20.0
	print("METRIC bildzeit (Renderzeit, 60 Zyklen an/aus/aus, Median der Paardifferenzen): 20 Saeulen %.2f ms, keine %.2f ms, Delta %+.2f %% -> je Saeule %+.3f %%; Gegenprobe aus/aus %+.2f %% (je Saeule %.3f %%)" % [m_on, m_off, d20 * 100.0, d20 / 20.0 * 100.0, float(d_noise[d_noise.size() / 2]) * 100.0, absf(float(d_noise[d_noise.size() / 2])) / 20.0 * 100.0])
	check("Bildzeit-Delta unter 1 %", delta < 0.01, "%.2f %%" % (delta * 100.0))
	# --- Render 133: 2 m (Saeule gross), 5 m, 40 m nebeneinander
	view(base, dir, 1.6)
	cam.look_at(base + Vector3(0, 0.75, 0))
	await frames(3)
	var near := await shot()
	var out := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	var i1 := near.duplicate()
	i1.convert(Image.FORMAT_RGB8)
	out.blit_rect(i1, Rect2i(0, 0, 1280, 720), Vector2i.ZERO)
	var i2 := (r5["on"] as Image).duplicate()
	i2.convert(Image.FORMAT_RGB8)
	i2.resize(426, 240)
	out.blit_rect(i2, Rect2i(0, 0, 426, 240), Vector2i(854, 0))
	var i3 := (r40["on"] as Image).duplicate()
	i3.convert(Image.FORMAT_RGB8)
	i3.resize(426, 240)
	out.blit_rect(i3, Rect2i(0, 0, 426, 240), Vector2i(854, 240))
	out.save_png(ProjectSettings.globalize_path("res://renders/133_raeucherwerk.png"))
	print("INFO Render renders/133_raeucherwerk.png (gross: 1,6 m; rechts oben 5 m, rechts Mitte 40 m)")
	# --- Speichern/Laden (Savegame.capture/apply wie die Welt)
	var d: Dictionary = Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, b, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	b.restore([], 10)
	await frames(2)
	var none_mid := plumes().size()
	var err: String = Savegame.apply(JSON.parse_string(JSON.stringify(d)), w.player, w.time_of_day, w.inventory, b, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	await frames(3)
	var after_load := plumes()
	check("Nach Speichern/Laden wieder genau eine Saeule am Raeucherwerk", err == "" and none_mid == 0 and after_load.size() == 1 and (after_load[0] as SmokePlume).global_position.distance_to(tip) < 0.05, "Fehler '%s', dazwischen %d, danach %d" % [err, none_mid, after_load.size()])
	# --- Abbau: 0 Saeulen, 0 Pixel
	var uid := -1
	for p in b.pieces:
		if p["id"] == &"incense":
			uid = int(p["uid"])
	view(base, dir, 5.0)
	var node: Node3D = b._nodes[uid]
	node.visible = false   # Bezug: dieselbe Szene ohne Modul und ohne Saeule (nach dem Laden, gleiches Licht)
	await frames(3)
	var ref_empty := await shot()
	node.visible = true
	var removed := b.remove(uid)
	await frames(3)
	var after := await shot()
	var ghost := img_diff(after, ref_empty)
	var empty_noise := img_diff(await shot(), after)
	print("METRIC abbau: entfernt %s, Saeulen %d, Pixel gegen das Bild mit ausgeblendetem Modul %d (Rauschen zweier Bilder %d)" % [str(removed), plumes().size(), ghost, empty_noise])
	check("Nach dem Abbau 0 Saeulen und 0 Pixel Rauch", removed and plumes().is_empty() and ghost == 0, "%d Saeulen, %d Pixel" % [plumes().size(), ghost])
	# --- fremdes Segment: Raeucherwerk in B
	cam.current = false
	w.player.camera.current = true
	var sg: Segments = w.segments
	w.player.position = Vector3(sg.spacing * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	var t1 := Time.get_ticks_msec()
	while sg.switches < 1 and Time.get_ticks_msec() - t1 < 120000:
		await process_frame
	await frames(3)
	b = w.builder
	var fb: HeightField = w.terrain
	var cb: Vector2 = fb.find_spawn()
	var pb := Vector3(cb.x, fb.height_at(cb.x, cb.y), cb.y)
	var before_b := plumes().size()
	b.restore([incense_piece(1, pb)], 10)
	await frames(3)
	var in_b := plumes()
	print("METRIC segment: %s, Saeulen vor dem Setzen %d, danach %d" % [sg.key_of(sg.cur), before_b, in_b.size()])
	check("Im fremden Segment: Saeule am dort gesetzten Raeucherwerk (vorher keine)", sg.cur == Vector2i(1, 0) and before_b == 0 and in_b.size() == 1 and (in_b[0] as SmokePlume).global_position.distance_to(pb) < 1.0, "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
