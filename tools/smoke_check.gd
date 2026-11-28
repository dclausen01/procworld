extends SceneTree

## T177: Rauchfahne ueber der Werkstatt-Ruine (Seed 1337, kleine Welt). Sichtpunkte mit freier Sicht in 600 m und 700 m (gleiche Richtung): Pixel ueber dem
## Horizont, Bild mit gegen ohne Fahne: >= 40 bzw. 0. Wind: zwei Richtungen (quer zum Blick nach rechts / links) - der obere Teil der Fahne neigt sich
## mit (Schwerpunkt der Fahnen-Pixel). Kein Schatten, keine Kollision; bleibt nach dem Nehmen des Plans; nur im eigenen Segment (T198: Werkstatt und Fahne
## in (1,0); zurueck in der Heimat keine Fahne). Bildzeit mit/ohne Fahne in abwechselnden Bloecken: Delta < 3 %. Render 128_rauchfahne.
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

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Pixel, die sich mit/ohne Fahne unterscheiden; nur oberhalb der Zeile `top_max` (Horizont). Dazu der mittlere x-Wert (Schwerpunkt) und die Bilder.
func plume_diff(top_max: int, thr := 0.03) -> Dictionary:
	var sm: SmokePlume = w.smoke
	sm.set_process(false)   # Fahne steht fuer den Vergleich still
	var on := await shot()
	sm.visible = false
	var off := await shot()
	var off2 := await shot()   # zweites Bild ohne Fahne: Pixel, die von allein flackern, zaehlen nicht
	sm.visible = true
	sm.set_process(true)
	var n := 0
	var sx := 0.0
	for y in range(0, top_max):
		for x in on.get_width():
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			var b2 := off2.get_pixel(x, y)
			if absf(b.r - b2.r) + absf(b.g - b2.g) + absf(b.b - b2.b) > thr:
				continue
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > thr:
				n += 1
				sx += x
	return {"n": n, "cx": sx / maxf(n, 1.0), "on": on, "off": off}

## Kamera auf Augenhoehe (Gelaende/Wasser + 1,7 m) an p, waagerechter Blick zur Fahne.
func view_from(p: Vector2, target: Vector3, lift := 1.7) -> void:
	var f: HeightField = w.terrain
	var y := maxf(f.height_at(p.x, p.y), f.water_level) + lift
	cam.global_position = Vector3(p.x, y, p.y)
	cam.look_at(Vector3(target.x, y, target.z))

## Richtung (vom Werkstatt-Punkt weg), in der die Sichtlinie aus 700 m zur Fahnenmitte frei ist.
func clear_dir(ws: Vector3) -> Vector2:
	var f: HeightField = w.terrain
	var best := Vector2.RIGHT
	var best_clear := -1.0
	for k in 72:
		var d := Vector2.from_angle(k * TAU / 72.0)
		var p := Vector2(ws.x, ws.z) + d * 700.0
		var eye := maxf(f.height_at(p.x, p.y), f.water_level) + 1.7
		var top := ws.y + SmokePlume.ROOF + 6.0
		var clear := 1e9
		for s in range(1, 70):
			var q := Vector2(ws.x, ws.z) + d * (700.0 * s / 70.0)
			var line_h := lerpf(top, eye, s / 70.0)
			clear = minf(clear, line_h - maxf(f.height_at(q.x, q.y), f.water_level))
		if clear > best_clear:
			best_clear = clear
			best = d
	clear_margin = best_clear
	return best

var clear_margin := 0.0   ## kleinster Abstand der Sichtlinie (700 m -> Fahnenmitte) ueber dem Gelaende; < 0: Huegel verdecken den unteren Teil

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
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
	# Szene einfrieren: zwischen zwei Aufnahmen darf sich nur die Fahne aendern (Baeume, Gras, Wasser schwanken sonst und zaehlen mit)
	for m in [w.vegetation.grass_material, w.vegetation.tree_material]:
		(m as ShaderMaterial).set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	for n in [w.ponies, w.wildlife, w.creatures]:
		n.process_mode = Node.PROCESS_MODE_DISABLED   # Tiere auf den Huegeln ueber dem Horizont stehen still
	w._hud_layer.visible = false
	w.finds.visible = false
	w.hand.visible = false
	var sm: SmokePlume = w.smoke
	var ws := legacy_ws
	check("T198: Heimat ohne Werkstatt-Ruine und ohne Fahne", home_plume_absent, "")
	check("Rauchfahne an der Werkstatt-Ruine (Messort: fruehere Heimat-Werkstatt)", sm != null and not ws.is_empty() and sm.position.distance_to(ws["pos"]) < 0.01, str(ws.get("pos", "-")))
	var shadow := 0
	var coll := sm.find_children("*", "CollisionObject3D", true, false).size()
	for mi in sm.find_children("*", "GeometryInstance3D", true, false):
		if (mi as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
			shadow += 1
	check("Kein Schatten, keine Kollision (keine Lichter, kein Ton)", shadow == 0 and coll == 0 and sm.find_children("*", "Light3D", true, false).is_empty() and sm.find_children("*", "AudioStreamPlayer3D", true, false).is_empty(), "%d / %d" % [shadow, coll])
	cam = Camera3D.new()
	cam.far = 8000.0
	cam.fov = 70.0
	w.add_child(cam)
	cam.current = true
	var mid := Vector3(ws["pos"].x, ws["pos"].y + SmokePlume.ROOF + SmokePlume.HEIGHT * 0.5, ws["pos"].z)
	var d := clear_dir(ws["pos"])
	# --- 600 m / 700 m
	view_from(Vector2(ws["pos"].x, ws["pos"].z) + d * 600.0, mid)
	await frames(4)
	var r600 := await plume_diff(357)
	view_from(Vector2(ws["pos"].x, ws["pos"].z) + d * 700.0, mid)
	await frames(4)
	var r700 := await plume_diff(357)
	var sm_vis: bool = sm.in_range
	# Rauschen der Probe: zwei Bilder ohne Fahne muessen gleich sein
	sm.visible = false
	var n1 := await shot()
	var n2 := await shot()
	sm.visible = true
	var noise := 0
	for y in range(0, 357):
		for x in n1.get_width():
			var a1 := n1.get_pixel(x, y)
			var a2 := n2.get_pixel(x, y)
			if absf(a1.r - a2.r) + absf(a1.g - a2.g) + absf(a1.b - a2.b) > 0.03:
				noise += 1
	print("METRIC rauschen der probe (zwei Bilder ohne Fahne, 700 m): %d Pixel" % noise)
	print("METRIC fahne: Richtung %s (Sichtlinie zur Fahnenmitte %.1f m ueber dem Gelaende - negativ: Huegel verdecken den unteren Teil), 600 m: %d Pixel ueber dem Horizont, 700 m: %d Pixel (Fahne in Sichtweite: %s)" % [str(d.snapped(Vector2.ONE * 0.01)), clear_margin, r600["n"], r700["n"], str(sm_vis)])
	check("Bei 600 m mindestens 40 Pixel ueber dem Horizont", r600["n"] >= 40, "%d" % r600["n"])
	check("Bei 700 m nichts (0 Pixel)", r700["n"] == 0, "%d" % r700["n"])
	# --- Wind: zwei Richtungen quer zum Blick (150 m Abstand)
	var p150 := Vector2(ws["pos"].x, ws["pos"].z) + d * 150.0
	view_from(p150, mid, 25.0)   # 25 m ueber dem Gelaende: freie Sicht auf die ganze Fahne
	var right := Vector2(cam.global_transform.basis.x.x, cam.global_transform.basis.x.z).normalized()
	w.weather.wind_dir = right
	sm.t = 3.0
	await frames(2)
	var rr := await plume_diff(357)
	w.weather.wind_dir = -right
	await frames(2)
	var rl := await plume_diff(357)
	w.weather.wind_dir = Weather.CLOUD_DIR.normalized()
	print("METRIC wind quer: Wind nach rechts -> Schwerpunkt x %.1f (%d Pixel), nach links -> %.1f (%d Pixel), Unterschied %.1f px" % [rr["cx"], rr["n"], rl["cx"], rl["n"], rr["cx"] - rl["cx"]])
	check("Richtung folgt dem Wind (zwei Windrichtungen: die Fahne neigt sich zur Windseite)", rr["n"] > 30 and rl["n"] > 30 and rr["cx"] - rl["cx"] > 8.0, "%.1f px" % (rr["cx"] - rl["cx"]))   # T197: duennere Fahne (vorher > 100 Pixel)
	# --- Bildzeit mit/ohne Fahne (abwechselnde Bloecke, 600-m-Sicht)
	view_from(Vector2(ws["pos"].x, ws["pos"].z) + d * 600.0, mid)
	await frames(10)
	# Renderzeit des Viewports (CPU + GPU, ohne Skript-Rauschen), 20 abwechselnde Bloecke zu 4 Bildern (ABBA), Median je Zustand
	var vp_rid := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp_rid, true)
	var t_on := []
	var t_off := []
	var t_off2 := []   # Gegenprobe: zweite Gruppe "aus" (Grundrauschen der Messung)
	for blk in 36:
		var kind: int = [0, 1, 2, 2, 1, 0][blk % 6]   # 0 = an, 1 = aus, 2 = aus (Gegenprobe), ABCCBA
		sm.visible = kind == 0
		await frames(2)
		for k in 4:
			await RenderingServer.frame_post_draw
			var rt := RenderingServer.viewport_get_measured_render_time_cpu(vp_rid) + RenderingServer.viewport_get_measured_render_time_gpu(vp_rid)
			[t_on, t_off, t_off2][kind].append(rt)
	sm.visible = true
	RenderingServer.viewport_set_measure_render_time(vp_rid, false)
	t_on.sort()
	t_off.sort()
	var m_on: float = t_on[t_on.size() / 2]
	var m_off: float = t_off[t_off.size() / 2]
	t_off2.sort()
	var m_off2: float = t_off2[t_off2.size() / 2]
	var delta := absf(m_on - m_off) / m_off
	print("METRIC bildzeit (Renderzeit des Viewports, Median aus je 48 Bildern, Bloecke ABCCBA): mit Fahne %.2f ms, ohne %.2f ms, Delta %.1f %%; Gegenprobe ohne/ohne %.2f / %.2f ms, Rauschen %.1f %%" % [
		m_on, m_off, delta * 100.0, m_off, m_off2, absf(m_off2 - m_off) / m_off * 100.0])
	check("Bildzeit unveraendert (Delta < 3 %)", delta < 0.03, "%.1f %%" % (delta * 100.0))
	# --- Render 128: 600 m (Hinweis am Horizont, Ausschnitt vergroessert) und 150 m
	var img600: Image = (r600["on"] as Image).duplicate()
	# Fuer das Bild: Standort in 100 m mit der freiesten Sicht auf die ganze Fahne (Huegel ringsum), 6 m ueber dem Gelaende
	var f: HeightField = w.terrain
	var best_p := p150
	var best_c := -1e9
	for k in 72:
		var dd := Vector2.from_angle(k * TAU / 72.0)
		var q0 := Vector2(ws["pos"].x, ws["pos"].z) + dd * 100.0
		var eye := maxf(f.height_at(q0.x, q0.y), f.water_level) + 6.0
		var cl := 1e9
		for st in range(1, 40):
			var q := Vector2(ws["pos"].x, ws["pos"].z) + dd * (100.0 * st / 40.0)
			cl = minf(cl, lerpf(ws["pos"].y + SmokePlume.ROOF, eye, st / 40.0) - maxf(f.height_at(q.x, q.y), f.water_level))
		if cl > best_c:
			best_c = cl
			best_p = q0
	view_from(best_p, mid, 6.0)
	await frames(3)
	var img150 := await shot()
	var out := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	var a := img150.duplicate()
	a.convert(Image.FORMAT_RGB8)
	a.resize(640, 360)
	out.blit_rect(a, Rect2i(0, 0, 640, 360), Vector2i(0, 0))
	var b := img600.duplicate()
	b.convert(Image.FORMAT_RGB8)
	b.resize(640, 360)
	out.blit_rect(b, Rect2i(0, 0, 640, 360), Vector2i(640, 0))
	var crop := img600.get_region(Rect2i(480, 250, 320, 180))
	crop.convert(Image.FORMAT_RGB8)
	crop.resize(1280, 360, Image.INTERPOLATE_NEAREST)
	out.blit_rect(crop, Rect2i(0, 0, 1280, 360), Vector2i(0, 360))
	out.save_png(ProjectSettings.globalize_path("res://renders/128_rauchfahne.png"))
	print("INFO Render renders/128_rauchfahne.png (oben: 100 m mit freier Sicht und 600 m, unten: 600 m vergroessert)")
	# --- nur im eigenen Segment: die echte Fahne steht an der Werkstatt in (1,0) (T198), genau eine; sie bleibt nach dem Nehmen des Plans
	cam.current = false
	w.player.camera.current = true
	sm.queue_free()
	w.smoke = null
	var sg: Segments = w.segments
	w.player.position = Vector3(sg.spacing * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	var t1 := Time.get_ticks_msec()
	while sg.switches < 1 and Time.get_ticks_msec() - t1 < 120000:
		await process_frame
	await frames(3)
	var ws_b := SmokePlume.workshop_of(w.ruins)
	var plumes := w.find_children("*", "SmokePlume", true, false).size()
	print("METRIC segment: %s, Fahnen in der Welt %d, Fahne an %s (Werkstatt von B %s)" % [sg.key_of(sg.cur), plumes, str(w.smoke.position if w.smoke != null else "-"), str(ws_b.get("pos", "-"))])
	check("Nur im eigenen Segment: in (1,0) genau eine Fahne, an der Werkstatt", sg.cur == Vector2i(1, 0) and plumes == 1 and w.smoke != null and not ws_b.is_empty() and w.smoke.position.distance_to(ws_b["pos"]) < 0.01, "")
	var sm_b: SmokePlume = w.smoke
	var took: StringName = w.pois.try_loot(ws_b["relic"]) if ws_b.has("relic") else &""
	await frames(3)
	check("Fahne bleibt nach dem Nehmen des Zimmermannsplans", took != &"" and w.pois.funde.has(&"zimmermannsplan") and is_instance_valid(sm_b) and sm_b.visible and sm_b.is_inside_tree(), str(took))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
