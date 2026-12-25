extends SceneTree

## T323: Leuchtturm (Tropen/Nord) und Aussichtsturm (Mischwald/Fels). Teile: --teil licht | turm | hang (T502) | hub (mit --hub).
## Gegenprobe: am Stand ohne T323 sind die Rezepte unbekannt.

var fails := 0
var w: Node
var p: Node
var b: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(sec * 1000.0):
		await process_frame

func key(k: Key, uni := 0) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.unicode = uni if down else 0
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(1)
	await frames(1)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func stand(x: float, z: float) -> void:
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.position = Vector3(x, maxf(w.terrain.height_at(x, z), w.terrain.water_level) + 0.1, z)
	p.velocity = Vector3.ZERO
	await frames(3)

func mouse(btn: MouseButton) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = btn
		ev.pressed = down
		ev.position = root.get_final_transform() * (root.get_visible_rect().size * 0.5)
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(3)

func hold(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func look(at: Vector3) -> void:
	var d: Vector3 = (at - (p.position + Vector3(0, p.eye_height, 0))).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

func night(on: bool) -> void:
	w.time_of_day.hour = 0.0 if on else 12.0
	await frames(4)

func of_type(t: StringName) -> Vector2i:
	for r in range(1, Segments.MAX_IJ + 1):
		for i in range(-r, r + 1):
			for j in range(-r, r + 1):
				if maxi(absi(i), absi(j)) == r and w.segments.island_type(Vector2i(i, j)) == t:
					return Vector2i(i, j)
	return Vector2i(99, 99)

func go(ij: Vector2i) -> void:
	p.process_mode = Node.PROCESS_MODE_INHERIT
	w.segments.force_switch(ij)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(8)
	w.creatures.set_process(false)
	print("INFO Insel %s %s nach %d s" % [ij, w.segments.island_type(ij), int(Time.get_ticks_msec() / 1000)])

## Ebener trockener Bauplatz nahe dem Spieler.
func site() -> Vector3:
	var t = w.terrain
	var o := Vector2(p.position.x, p.position.z)
	for k in 3000:
		var q := o + Vector2.from_angle(k * 2.399) * (8.0 + k * 0.15)
		var h: float = t.height_at(q.x, q.y)
		if h < t.water_level + 2.0:
			continue
		var ok := true
		for dx in [-2.0, 0.0, 2.0]:
			for dz in [-2.0, 0.0, 2.0, 4.0, 6.0]:
				if absf(t.height_at(q.x + dx, q.y + dz) - h) > 0.45:
					ok = false
		if ok:
			return Vector3(q.x, h, q.y)
	return Vector3.INF

## Bauen ueber den echten Weg: Baumodus (B), Rezept waehlen, ins Ziel schauen, linke Maustaste.
func build(id: StringName, at: Vector3) -> int:
	p.process_mode = Node.PROCESS_MODE_INHERIT
	p.place_at(at.x, at.z + 5.0)
	await wait(1.0)
	await key(KEY_B)
	b.select(id)
	look(at)
	await frames(6)
	var before: int = b.pieces.size()
	await mouse(MOUSE_BUTTON_LEFT)
	await frames(4)
	var uid := -1
	if b.pieces.size() > before:
		uid = int(b.pieces.back()["uid"])
	await key(KEY_B)
	return uid

func message_of(id: StringName, at: Vector3) -> String:
	return str(b._plan(id, at, 0)["message"])

func bright(a: Image, r: Rect2i) -> int:
	var n := 0
	var q := r.intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	for y in range(q.position.y, q.end.y):
		for x in range(q.position.x, q.end.x):
			if a.get_pixel(x, y).get_luminance() > 0.7:
				n += 1
	return n

func changed(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c1 := a.get_pixel(x, y)
			var c2 := b.get_pixel(x, y)
			if absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b) > 0.12:
				n += 1
	return n

func load_world() -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	if not OS.get_cmdline_user_args().has("--hub"):
		w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	await frames(5)
	p = w.player
	b = w.builder
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	w.creatures.set_process(false)
	w.wildlife.process_mode = Node.PROCESS_MODE_DISABLED
	w.hand.force_captured = true
	w.builder.force_captured = true   # sonst verwirft der Bauer den Klick (Xvfb faengt die Maus nicht)
	return true

func part() -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--teil")
	return a[i + 1] if i >= 0 and a.size() > i + 1 else "licht"

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	if not await load_world():
		return
	if Recipes.find(&"lighthouse").is_empty() or Recipes.find(&"lookout").is_empty():
		check("Rezepte Leuchtturm und Aussichtsturm", false, "alter Stand: unbekannt")
	else:
		match part():
			"licht":
				await light()
			"turm":
				await tower()
			"hang":
				await slopes()
			"hub":
				await coop()
	print("LANDMARK-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)

## Kosten je Inseltyp, Sperre auf der Heimat, Bau, Lichtpunkt aus 3500 m, Autopilot, Kegel.
func light() -> void:
	var inv = w.inventory
	for m in [&"stone", &"bamboo", &"frost_crystal", &"resin", &"feather"]:
		inv.items[m] = 40
	var at := site()
	check("Heimat: gesperrt mit Inseltyp als Grund", message_of(&"lighthouse", at) == "nur auf Tropen- oder Nordinseln" and message_of(&"lookout", at) == "nur auf Mischwald- oder Felsinseln", message_of(&"lighthouse", at))
	var n0: int = b.pieces.size()
	await build(&"lighthouse", at)
	check("Heimat: Klick baut nichts, Material bleibt", b.pieces.size() == n0 and inv.count(&"stone") == 40)
	w.ui.open_panel()
	await frames(8)
	var reason := ""
	for c in root.find_children("*", "Control", true, false):
		var t := str(c.get("text")) if "text" in c else ""
		t += " " + (c as Control).tooltip_text
		if (c as Control).is_visible_in_tree() and t.contains("nur auf Tropen"):
			reason = t
	check("Rezeptfenster nennt den Grund", reason != "", reason)
	w.ui.close_panel()
	load("res://data/recipes.gd").call("set_island", &"nord")
	check("Kosten Nord", Recipes.find(&"lighthouse")["cost"] == {&"stone": 20, &"frost_crystal": 10}, str(Recipes.find(&"lighthouse")["cost"]))
	load("res://data/recipes.gd").call("set_island", &"fels")
	check("Kosten Fels", Recipes.find(&"lookout")["cost"] == {&"stone": 20, &"feather": 10}, str(Recipes.find(&"lookout")["cost"]))
	load("res://data/recipes.gd").call("set_island", &"heimat")

	var ij := of_type(&"tropen")
	await go(ij)
	check("Tropen: Kosten Stein + Bambus", Recipes.find(&"lighthouse")["cost"] == {&"stone": 20, &"bamboo": 10}, str(Recipes.find(&"lighthouse")["cost"]))
	at = site()
	inv.items[&"stone"] = 20
	inv.items[&"bamboo"] = 9
	n0 = b.pieces.size()
	await build(&"lighthouse", at)
	check("9 Bambus: Meldung, nichts gebaut", b.pieces.size() == n0 and message_of(&"lighthouse", at).contains("Bambus"), message_of(&"lighthouse", at))
	inv.items[&"bamboo"] = 10
	var uid := await build(&"lighthouse", at)
	check("Leuchtturm gebaut, Material verbraucht", uid > 0 and inv.count(&"stone") == 0 and inv.count(&"bamboo") == 0, "uid %d" % uid)
	if uid < 0:
		return
	var tower_pos: Vector3 = b.piece_by_uid(uid)["pos"]
	check("12 m hoch", absf(Recipes.height(Recipes.find(&"lighthouse")) - 12.0) <= 0.1, str(Recipes.height(Recipes.find(&"lighthouse"))))

	# Kegel: nachts sichtbar und dreht sich
	await night(true)
	var lm = w.landmarks
	var yaw0: float = lm.beams[0].rotation.y if lm.beams.size() == 1 else 0.0
	await frames(12)   # je Bild hoechstens 8 Physikschritte Spielzeit: ueber Bilder messen, nicht ueber die Wanduhr
	var turned: float = absf(angle_difference(yaw0, lm.beams[0].rotation.y)) if lm.beams.size() == 1 else 0.0
	check("nachts 1 Lichtkegel, er dreht sich", lm.beams.size() == 1 and lm.beams[0].visible and turned > 0.1, "%d Kegel, %.2f rad in 12 Bildern" % [lm.beams.size(), turned])
	await stand(tower_pos.x, tower_pos.z + 45.0)
	look(tower_pos + Vector3(0, 7, 0))
	var out_dir := OS.get_environment("PW_BILD")
	if out_dir != "":
		(await shot()).save_png(out_dir.path_join("127_leuchtturm_nacht.png"))
	await night(false)
	check("tags kein Kegel", not lm.beams[0].visible)

	# aus der Nachbarinsel in 3500 m
	var nb := ij + Vector2i(-1 if ij.x > -Segments.MAX_IJ else 1, 0)
	await go(nb)
	var side: Vector2 = Vector2(ij - nb) * w.segments.spacing
	var lamp := tower_pos + Vector3(side.x, 10.9, side.y)
	var dir: float = signf(side.x)
	await stand(lamp.x - dir * 3500.0, lamp.z)
	look(lamp + Vector3(0, 150.0, 0))   # Punkt unter dem Fadenkreuz
	await night(true)
	await wait(2.0)
	var cam: Camera3D = p.camera
	var pt: MeshInstance3D = lm.points[0] if lm.points.size() > 0 else null
	var sp: Vector2 = root.get_final_transform() * cam.unproject_position(pt.global_position if pt != null else lamp)
	var box := Rect2i(Vector2i(sp) - Vector2i(10, 10), Vector2i(20, 20))
	var dist := Vector2(cam.global_position.x - lamp.x, cam.global_position.z - lamp.z).length()
	var img := await shot()
	var nn := bright(img, box)
	check("Nacht, %d m: Lichtpunkt >= 4 helle Pixel" % roundi(dist), absf(dist - 3500.0) <= 20.0 and nn >= 4, "%d Pixel bei %s" % [nn, sp])
	if out_dir != "":
		img.save_png(out_dir.path_join("127_leuchtturm_fern.png"))
	lm.process_mode = Node.PROCESS_MODE_DISABLED
	lm.visible = false
	var off := bright(await shot(), box)
	lm.visible = true
	lm.process_mode = Node.PROCESS_MODE_INHERIT
	check("ohne das Licht dort dunkel", off == 0, "%d Pixel" % off)
	await night(false)
	await wait(2.0)   # Wasser und Himmel ziehen nach dem Zeitsprung nach (sonst 138 Pixel dunkles Nachtwasser im ersten Bild)
	pt = lm.points[0]
	# enge Box um den Lichtpunkt: die 20x20-Box reicht unter den Horizont, dort bewegen sich die Wellen (18 Pixel Unterschied ohne Aenderung)
	var near := Rect2i(Vector2i(sp) - Vector2i(4, 4), Vector2i(8, 8))
	await shot()   # Wegwerfbild: das erste Bild nach dem Zeitsprung zeigt noch Nachtwasser
	await wait(2.0)
	img = await shot()
	var ctl := await shot()
	var noise := changed(img, ctl, near)
	var shown: bool = pt.visible
	lm.process_mode = Node.PROCESS_MODE_DISABLED
	lm.visible = false
	var img2 := await shot()
	lm.visible = true
	pt.visible = true   # Positivprobe: erzwungen muss dieselbe Messung anschlagen
	var forced := changed(await shot(), img2, near)
	pt.visible = false
	lm.process_mode = Node.PROCESS_MODE_INHERIT
	var diff := changed(img, img2, near)
	print("METRIC tags: Kontrolle %d, erzwungener Lichtpunkt %d Pixel" % [noise, forced])
	check("tags: 0 Pixel vom Licht", not shown and diff == 0 and forced >= 4, "%d (erzwungen %d)" % [diff, forced])

	# Autopilot: auch unbesucht und von weiter weg ein Ziel
	w.segments.visited.erase(Segments.key_of(ij))
	var from := Vector2(p.position.x - dir * 1500.0, p.position.z)
	var hits: Array = w.boats.autopilot_targets(from).filter(func(e): return e["ij"] == ij)
	var lit_g: Vector2 = Vector2(tower_pos.x, tower_pos.z) + Vector2(ij) * w.segments.spacing
	check("Autopilot kennt die Leuchtturm-Insel (unbesucht, ueber Sichtweite)", hits.size() == 1 and (hits[0]["aim_g"] as Vector2).distance_to(lit_g) <= 2.0, str(hits))
	var keep: Callable = w.boats.beacons
	w.boats.beacons = Callable()
	check("Gegenprobe: ohne Leuchtturm kein Ziel dort", w.boats.autopilot_targets(from).filter(func(e): return e["ij"] == ij).is_empty())
	w.boats.beacons = keep

## Mischwald: Bau, Leiter hinauf, E, Radius; wieder hinunter.
func tower() -> void:
	var inv = w.inventory
	var ij := of_type(&"mischwald")
	await go(ij)
	check("Mischwald: Kosten Stein + Harz", Recipes.find(&"lookout")["cost"] == {&"stone": 20, &"resin": 10}, str(Recipes.find(&"lookout")["cost"]))
	inv.items[&"stone"] = 20
	inv.items[&"resin"] = 10
	var at := site()
	var uid := await build(&"lookout", at)
	check("Aussichtsturm gebaut, 10 m", uid > 0 and inv.count(&"resin") == 0 and absf(Recipes.height(Recipes.find(&"lookout")) - 10.4) <= 0.5, "uid %d" % uid)
	if uid < 0:
		return
	var pc: Dictionary = b.piece_by_uid(uid)
	var tp: Vector3 = pc["pos"]
	var front: Vector3 = Basis(Vector3.UP, pc["rot"] * PI * 0.5) * Vector3(0, 0, 1)
	p.place_at(tp.x + front.x * 1.75, tp.z + front.z * 1.75)
	await wait(1.0)
	look(tp + Vector3(0, 1.7, 0))
	check("unten kein Ausschau-Angebot", w.landmarks.offers().is_empty())
	hold(KEY_W, true)
	var t0 := Time.get_ticks_msec()
	while p.position.y < tp.y + 8.7 and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	await frames(6)
	hold(KEY_W, false)
	await wait(2.0)
	check("mit W die Leiter hinauf auf die Plattform", absf(p.position.y - (tp.y + 8.8)) <= 0.15 and p.on_ladder < 0 and p.on_ground, "Hoehe %.2f" % (p.position.y - tp.y))
	var map = w.explore_map
	map.cells.fill(0)
	map.all_known = false
	await frames(3)
	check("oben bietet E die Aussicht an", w.landmarks.offers().size() == 1)
	await key(KEY_E)
	await frames(5)
	var cs: float = map.size_m / ExploreMap.N
	var inner_miss := 0
	var outer_hit := 0
	var outer_all := 0
	var far := 0.0
	for j in ExploreMap.N:
		for i in ExploreMap.N:
			var d := Vector2((i + 0.5) * cs - map.size_m * 0.5 - tp.x, (j + 0.5) * cs - map.size_m * 0.5 - tp.z).length()
			var on: bool = map.cells[j * ExploreMap.N + i] != 0
			if d <= 580.0 and not on:
				inner_miss += 1
			if d > 620.0:
				outer_all += 1
				if on:
					outer_hit += 1
			if on:
				far = maxf(far, d)
	check("E deckt 600 +- 20 m auf", inner_miss == 0 and outer_hit == 0 and outer_all > 0 and far >= 580.0 and far <= 620.0, "innen fehlend %d, ausserhalb %d von %d, weiteste Zelle %.0f m, Karte %.0f m" % [inner_miss, outer_hit, outer_all, far, map.size_m])
	var inv_b: Basis = Basis(Vector3.UP, pc["rot"] * PI * 0.5).inverse()
	look(tp + front * 3.0 + Vector3(0, 8.8 + 1.7, 0))
	hold(KEY_W, true)   # ueber die Plattform zur Luecke im Gelaender
	t0 = Time.get_ticks_msec()
	while (inv_b * (p.position - tp)).z < 0.5 and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	hold(KEY_W, false)
	await frames(3)
	look(tp + Vector3(0, 8.8 + 1.7, 0))
	hold(KEY_S, true)
	t0 = Time.get_ticks_msec()
	while p.position.y > tp.y + 0.6 and Time.get_ticks_msec() - t0 < 90000:
		await process_frame
	await frames(6)
	hold(KEY_S, false)
	await wait(1.0)
	check("mit S wieder hinunter", p.position.y <= tp.y + 0.7 and p.on_ladder < 0, "Hoehe %.2f, Leiter %d" % [p.position.y - tp.y, p.on_ladder])

## T502: Bauplatz, dessen Boden an der Leiterbasis (1,35 m vor der Mitte, +z) um lo..hi (m) hoeher liegt als die Mitte (negativ: bergab); quer dazu fast eben.
func slope_site(lo: float, hi: float, want_twist := false) -> Vector3:
	var t = w.terrain
	var o := Vector2(p.position.x, p.position.z)
	for k in 60000:
		var q := o + Vector2.from_angle(k * 2.399) * (6.0 + sqrt(float(k)) * 2.2)
		q = q.snapped(Vector2(0.5, 0.5))
		var h: float = t.height_at(q.x, q.y)
		if h < t.water_level + 2.0:
			continue
		var d: float = t.height_at(q.x, q.y + 1.35) - h
		if d < lo or d > hi or absf(t.height_at(q.x + 0.3, q.y + 1.35) - t.height_at(q.x - 0.3, q.y + 1.35)) > 0.06:
			continue
		if absf((t.height_at(q.x, q.y + 2.7) - h) - 2.0 * d) > 0.12 or absf(t.height_at(q.x, q.y + 5.0) - h) > 4.0:
			continue
		var dry := true   # auch davor kein Wasser: mit S laeuft man nach dem Abstieg noch ein Stueck hangabwaerts, schwimmend steht man nie am Boden
		for dz in [2.0, 4.0, 6.0, 8.0]:
			dry = dry and t.height_at(q.x, q.y + dz) > t.water_surface_at(q.x, q.y + dz) + 0.3
		var tw := twist_at(q)
		if want_twist:   # T560: ein Bauplatz, an dem Rechenhoehe und gezeichneter Boden mindestens 9 cm auseinanderliegen (bis b3048 schwebte der Turm dort)
			dry = dry and tw > 0.09
		if dry and b._plan(&"lookout", Vector3(q.x, h, q.y), 0)["ok"]:
			return Vector3(q.x, h, q.y)
	return Vector3.INF

## T548: groesster Abstand (m) zwischen gerechnetem Boden (bilinear, plan_height_at; bis b3048 height_at) und gezeichnetem (zwei Dreiecke je Zelle, TerrainChunks) unter den vier
## Pfosten und der Leiter. In verdrehten Zellen klafft er auf jeder Insel (b3047: 15 % der Landpunkte ueber 0,05 m): bis b3048 schwebte der Turm dort (T560).
func twist_at(q: Vector2) -> float:
	var t: HeightField = w.terrain
	var worst := 0.0
	for o: Vector2 in [Vector2(-1.26, -1.26), Vector2(1.26, -1.26), Vector2(-1.26, 1.26), Vector2(1.26, 1.26), Vector2(0.3, 1.33)]:
		var n: float = t.config.resolution * 0.5
		var f: Vector2 = (q + o) / t.cell + Vector2(n, n)
		var i := f.floor()
		var h := func(a: float, c: float) -> float: return t.height_at((i.x + a - n) * t.cell, (i.y + c - n) * t.cell)
		var u := f - i
		var drawn: float
		if u.x + u.y <= 1.0:
			drawn = h.call(0, 0) + (h.call(1, 0) - h.call(0, 0)) * u.x + (h.call(0, 1) - h.call(0, 0)) * u.y
		else:
			drawn = h.call(1, 1) + (h.call(0, 1) - h.call(1, 1)) * (1.0 - u.x) + (h.call(1, 0) - h.call(1, 1)) * (1.0 - u.y)
		var calc: float = t.plan_height_at(q.x + o.x, q.y + o.y) if t.has_method("plan_height_at") else t.height_at(q.x + o.x, q.y + o.y)
		worst = maxf(worst, absf(drawn - calc))
	return worst

## Abstand (m) vom Boden zum untersten Leiterpixel am Holm lokal x = 0,3 und Pixel der Leiter dicht ueber dem Boden zwischen den Holmen (unterste Sprosse).
## Leiter = Unterschied zum selben Bild ohne den Turm.
func ladder_gap(uid: int, tp: Vector3, shot_name: String) -> Array:
	var base := tp + Vector3(0, 0, 1.35)
	base.y = w.terrain.height_at(base.x, base.z)
	var foot := tp + Vector3(0.3, 0, 1.33)
	foot.y = w.terrain.height_at(foot.x, foot.z)
	w.vegetation.visible = false
	var cam := Camera3D.new()
	cam.fov = 50.0
	w.add_child(cam)
	cam.look_at_from_position(base + Vector3(1.1, 0.55, 1.5), base + Vector3(0, 0.25, 0))
	var before := root.get_camera_3d()
	cam.current = true
	p.visible = false
	Engine.time_scale = 0.0
	var parts: Array = b._nodes[uid].find_children("*", "MeshInstance3D", true, false)   # ohne Schatten: er liegt bergab unter dem Fuss im Bild und zaehlte als Leiter
	for m in parts:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await frames(2)
	var a := await shot()
	b._nodes[uid].visible = false
	var none := await shot()
	b._nodes[uid].visible = true
	for m in parts:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	Engine.time_scale = 1.0
	if OS.get_environment("PW_BILD") != "":
		a.save_png(OS.get_environment("PW_BILD").path_join("t502_%s.png" % shot_name))
	var ft := root.get_final_transform()
	var g: Vector2 = ft * cam.unproject_position(foot)
	var up: Vector2 = ft * cam.unproject_position(foot + Vector3(0, 0.5, 0))
	var per_m := (g.y - up.y) / 0.5
	var low := -1
	for y in range(a.get_height() - 1, -1, -1):
		if changed(a, none, Rect2i(int(g.x) - 3, y, 7, 1)) >= 2:
			low = y
			break
	var m: Vector2 = ft * cam.unproject_position(base + Vector3(0, 0.03, -0.02))
	var rung := changed(a, none, Rect2i(Vector2i(m) - Vector2i(8, 8), Vector2i(16, 16)))
	before.current = true
	p.visible = true
	cam.queue_free()
	w.vegetation.visible = true
	return [(g.y - low) / per_m if low >= 0 else INF, rung]

## Groesster Spalt (m) zwischen Boden und unterstem Pfostenpixel an der aeusseren Kante der vier Eckpfosten; Kamera je Pfosten von aussen. Der Turm wirft dabei
## keinen Schatten (er zaehlte sonst mit), alle Anzeigen sind aus (Fadenkreuz und Meldungen liegen auf dem Pfosten).
func post_gap(uid: int, tp: Vector3) -> float:
	var worst := 0.0
	w.vegetation.visible = false
	p.visible = false
	var before := root.get_camera_3d()
	var ft := root.get_final_transform()
	Engine.time_scale = 0.0
	var parts: Array = b._nodes[uid].find_children("*", "MeshInstance3D", true, false)   # nicht am Licht: das Spiel stellt dessen Schatten jedes Bild neu
	for m in parts:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var layers: Array = root.find_children("*", "CanvasLayer", true, false).filter(func(l): return l.visible)
	for l in layers:
		l.visible = false
	var each := []
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var out := Vector3(sx, 0, sz).normalized()
			var foot := tp + Vector3(sx * 1.26, 0, sz * 1.26)
			foot.y = w.terrain.height_at(foot.x, foot.z)
			var eye := foot + out * 1.6
			eye.y = maxf(foot.y, w.terrain.height_at(eye.x, eye.z)) + 0.6
			var cam := Camera3D.new()
			cam.fov = 50.0
			w.add_child(cam)
			cam.look_at_from_position(eye, foot + Vector3(0, 0.3, 0))
			cam.current = true
			var a := await shot()
			b._nodes[uid].visible = false
			var none := await shot()
			b._nodes[uid].visible = true
			var g: Vector2 = ft * cam.unproject_position(foot)
			var per_m: float = (g.y - (ft * cam.unproject_position(foot + Vector3(0, 0.3, 0))).y) / 0.3
			var low := -1   # zusammenhaengend vom Pfosten (0,3 m ueber dem Boden) nach unten bis zu seinem Ende
			var y := int((ft * cam.unproject_position(foot + Vector3(0, 0.3, 0))).y)
			var top := y - int(0.3 * per_m)   # haengt der Pfosten hoeher, beginnt er erst weiter oben
			while y > top and changed(a, none, Rect2i(int(g.x) - 3, y, 7, 1)) < 3:
				y -= 1
			while y < a.get_height() and changed(a, none, Rect2i(int(g.x) - 3, y, 7, 1)) >= 3:
				low = y
				y += 1
			var stray := PackedInt32Array()
			for y2 in range(low + 4, a.get_height()):
				if changed(a, none, Rect2i(int(g.x) - 3, y2, 7, 1)) >= 3:
					stray.append(y2)
			if stray.size() > 0:
				print("INFO Pfosten (%d, %d): Ende y %d, Boden y %d; %d fremde Zeilen darunter, y %d bis %d" % [int(sx), int(sz), low, int(g.y), stray.size(), stray[0], stray[-1]])
				if OS.get_environment("PW_BILD") != "":
					none.save_png(OS.get_environment("PW_BILD").path_join("t502_ohne_turm_%d.png" % uid))
					a.save_png(OS.get_environment("PW_BILD").path_join("t502_mit_turm_%d.png" % uid))
			var gap: float = (g.y - low) / per_m if low >= 0 else 9.0   # negativ: der Pfosten steckt im Boden (gezeichnetes Gelaende etwas tiefer als berechnet) - kein Spalt
			each.append(snappedf((g.y - low) / per_m, 0.001))
			if gap > worst:
				worst = gap
				if OS.get_environment("PW_BILD") != "":
					a.save_png(OS.get_environment("PW_BILD").path_join("t502_pfosten_%d.png" % uid))
			cam.queue_free()
	before.current = true
	Engine.time_scale = 1.0
	for m in parts:
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	for l in layers:
		l.visible = true
	p.visible = true
	w.vegetation.visible = true
	print("METRIC Spalt je Pfosten (+ = ueber dem Boden): %s m" % str(each))
	return worst

func ride(k: Key, until: Callable, sec: float) -> void:
	hold(k, true)
	var t0 := Time.get_ticks_msec()
	while not until.call() and Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await process_frame
	await frames(6)
	hold(k, false)
	await wait(1.0)

## T502: Turm am Hang, Leiter bergab, bergauf und am steilen Hang: hinauf, Aussicht, wieder hinunter bis auf den Boden.
func slopes() -> void:
	await go(of_type(&"mischwald"))
	for c: Array in [["bergab", -0.50, -0.35], ["bergauf", 0.35, 0.50], ["steil bergab", -1.15, -0.85], ["bergauf verdreht", 0.35, 0.50, true], ["steil verdreht", -1.15, -0.85, true]]:
		var nm: String = c[0]
		w.inventory.items[&"stone"] = 20
		w.inventory.items[&"resin"] = 10
		var at := slope_site(c[1], c[2], c.size() > 3)
		if at == Vector3.INF:
			check(nm + ": Bauplatz gefunden", false)
			continue
		p.process_mode = Node.PROCESS_MODE_INHERIT
		p.place_at(at.x, at.z + 5.0)
		await wait(1.0)
		var uid: int = b.place(&"lookout", at, 0)
		await frames(4)
		if uid < 0:
			check(nm + ": Turm gebaut", false, b.message)
			continue
		var tp: Vector3 = b.piece_by_uid(uid)["pos"]
		var drop: float = w.terrain.height_at(tp.x, tp.z + 1.35) - tp.y
		print("INFO %s: Rechenhoehe (plan) gegen gezeichneten Boden hoechstens %.3f m" % [nm, twist_at(Vector2(tp.x, tp.z))])
		print("INFO %s: Boden an der Leiter %+.2f m zur Turmmitte (%.0f Grad)" % [nm, drop, rad_to_deg(atan(absf(drop) / 1.35))])
		var pic := await ladder_gap(uid, tp, nm.replace(" ", "_"))
		check(nm + ": Leiter reicht im Bild bis an den Boden (Spalt <= 0,05 m), Sprosse am Boden", absf(pic[0]) <= 0.05 and pic[1] >= 20, "Spalt %.3f m, Sprosse %d Pixel" % pic)
		var pg := await post_gap(uid, tp)
		check(nm + ": alle vier Turmpfosten reichen im Bild bis an den Boden (<= 0,05 m)", pg <= 0.05, "groesster Spalt %.3f m" % pg)
		var deep := 0.0
		for bx: Dictionary in b.boxes_of(b.piece_by_uid(uid)):
			if absf(bx["c"].z - 1.33) < 0.001:
				deep = maxf(deep, w.terrain.height_at(tp.x + bx["c"].x, tp.z + 1.33) - (tp.y + bx["c"].y - bx["s"].y * 0.5))
		check(nm + ": nichts von der Leiter steckt im Fels (<= 0,05 m)", deep <= 0.05, "%.2f m" % deep)
		p.place_at(tp.x, tp.z + 1.75)
		await wait(1.0)
		look(tp + Vector3(0, 1.7, 0))
		var y0: float = p.position.y
		hold(KEY_W, true)
		await wait(4.0)
		check(nm + ": W greift die Leiter", p.on_ladder == uid and p.position.y > y0 + 0.2, "Hoehengewinn %.2f m" % (p.position.y - y0))
		await ride(KEY_W, func(): return p.position.y >= tp.y + 8.7 or p.on_ladder < 0, 90.0)
		check(nm + ": oben auf der Plattform", absf(p.position.y - (tp.y + 8.8)) <= 0.15 and p.on_ladder < 0 and p.on_ground, "Hoehe %.2f" % (p.position.y - tp.y))
		check(nm + ": E bietet die Aussicht an", w.landmarks.offers().size() == 1)
		if p.position.y < tp.y + 8.0:
			continue
		look(tp + Vector3(0, 8.8 + 1.7, 3.0))
		await ride(KEY_W, func(): return p.position.z - tp.z >= 0.5, 60.0)
		look(tp + Vector3(0, 8.8 + 1.7, 0))
		await ride(KEY_S, func(): return p.on_ladder < 0 and p.position.y < tp.y + 2.0, 90.0)
		var ground: float = w.terrain.height_at(p.position.x, p.position.z)
		check(nm + ": mit S hinunter bis auf den Boden", p.on_ladder < 0 and p.on_ground and absf(p.position.y - ground) <= 0.05, "%.2f m ueber dem Boden, Leiter %d, schwimmt %s" % [p.position.y - ground, p.on_ladder, p.swimming])
	# auf einem gebauten Boden endet die Leiter am Boden dieses Bodens, und das Baumenue-Teil Leiter bleibt unveraendert
	var q := slope_site(-0.50, -0.35)
	var deck := {"uid": 9901, "id": &"lookout", "pos": q + Vector3(0, 1.0, 0), "rot": 0}
	check("Turm auf gebautem Boden: Leiter wie im Rezept", b.boxes_of(deck) == Recipes.find(&"lookout")["boxes"])
	var us := Time.get_ticks_usec()
	for i in 20000:
		b.boxes_of(b.pieces.back())
	print("METRIC boxes_of am Hang %.2f us je Aufruf" % ((Time.get_ticks_usec() - us) / 20000.0))

## Ein Mitspieler baut auf einer anderen Insel: die Welt erfaehrt es.
func coop() -> void:
	var lm = w.landmarks
	await wait(1.0)
	check("anfangs kein Leuchtturm", lm.lighthouses().is_empty(), str(lm.lighthouses()))
	var pid := OS.create_process("python3", [ProjectSettings.globalize_path("res://tools/landmark_bot.py"), OS.get_environment("PW_PORT"), OS.get_environment("SRV")])
	await wait(6.0)
	var l: Array = lm.lighthouses()
	check("Leuchtturm des Mitspielers auf Insel (1, 0) bekannt, Abweichung 0", l.size() == 1 and l[0]["ij"] == Vector2i(1, 0) and (l[0]["pos"] as Vector3).is_equal_approx(Vector3(12.0, 5.0, -7.0)), str(l))
	w.hub.message.disconnect(w._on_hub_message)   # die Hub-Uhr wuerde die Nacht sofort ueberschreiben
	await night(true)
	await wait(1.0)
	check("als Fernlicht gezeichnet", lm.points.size() == 1 and lm.points[0].visible, "Punkte %d, Tageslicht %.2f, Stunde %.1f, Spieler %s" % [lm.points.size(), w.time_of_day.daylight(), w.time_of_day.hour, p.position])
	check("Autopilot-Ziel", lm.beacons().has(Vector2i(1, 0)), str(lm.beacons()))
	w.hub.message.connect(w._on_hub_message)
	var t0 := Time.get_ticks_msec()
	while not lm.lighthouses().is_empty() and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
	check("abgerissen: Licht weg", lm.lighthouses().is_empty(), str(lm.lighthouses()))
	OS.kill(pid)
