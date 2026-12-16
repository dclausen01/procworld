extends SceneTree

## T426 Etappe 3: sparsame Pfade. Teile (Argument): daten | welt | bild
##   daten: Erzeugung ohne Spielwelt (10 km, Seeds 1337 und 42): Pfade vorhanden, nur zusammengehoerige Paare je Insel, je Ort hoechstens ein Pfad, je Insel hoechstens
##          die Haelfte der Orte, >= 1 km zwischen zwei Pfaden, Steigung <= 30 Grad (alle 0,5 m am Gelaende nachgerechnet), kein Wasser, keine Mauer, Enden am Ort,
##          deterministisch, world2 = 0 ohne Pfade, auf dem Pfad waechst nichts (Gegenprobe: ohne Sperre waechst dort etwas)
##   welt:  echte Welt, W ueber Input.parse_input_event und echte Physikschritte: 120 m den Pfad entlang laufen (kommt an, haengt nirgends)
##   bild:  (unter Xvfb) Pfad im Bild (Pixelunterschied Netz an/aus)
##   zeit:  (unter Xvfb) Bildzeit des ganzen Tickets: Kleinkram, Landmarken und Pfade an gegen aus, abwechselnd, an drei Standpunkten; Median <= +3 %
## Alter Stand (Gegenprobe): alles ueber get()/call(), damit dort FAIL-Zeilen statt Parse-Fehlern entstehen.
var fails := 0
var PA: GDScript = load("res://scripts/paths.gd") if FileAccess.file_exists("res://scripts/paths.gd") else null

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

static func xz(s: Dictionary) -> Vector2:
	return Vector2(s["pos"].x, s["pos"].z)

static func paths_of(r: Object) -> Array:
	var v: Variant = r.get("paths")
	return v if v != null else []

func field_for(sd: int, world2: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"archipel_gross")
	cfg.world_seed = sd
	cfg.set("world2", world2)
	var f := HeightField.new()
	f.generate(cfg)
	return f

func gen(f: HeightField, sd: int) -> Ruins:
	var r := Ruins.new()
	r.segment = "0_0"
	r.generate(f, sd)
	return r

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			data_part()
		"welt":
			await world_part(false)
		"bild":
			await world_part(true)
		"zeit":
			await time_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- Daten

func data_part() -> void:
	for sd in [1337, 42]:
		var f := field_for(sd, 1)
		var t0 := Time.get_ticks_msec()
		var r := gen(f, sd)
		var ms := Time.get_ticks_msec() - t0
		var list := paths_of(r)
		var tag := "Seed %d" % sd
		var total := 0.0
		for p: Dictionary in list:
			var q: PackedVector2Array = p["points"]
			for i in q.size() - 1:
				total += q[i].distance_to(q[i + 1])
		print("METRIC %s: %d Pfade, zusammen %.0f m, Ruinen/Orte-Erzeugung %d ms" % [tag, list.size(), total, ms])
		check("%s: Pfade vorhanden, aber sparsam (3..12: %d)" % [tag, list.size()], list.size() >= 3 and list.size() <= 12, "")
		var sites := {}
		for s: Dictionary in r.all_sites():
			sites[s["id"]] = s
		var isl := Places.island_grid(f)
		var per_island := {}
		var groups: Dictionary = PA.get_script_constant_map().get("GROUPS", {}) if PA != null else {}
		for s: Dictionary in r.all_sites():
			if groups.has(s["kind"]):
				var k := Places.island_at(isl, xz(s))
				per_island[k] = int(per_island.get(k, 0)) + 1
		var use := {}
		var joined := {}
		var bad_pair := 0
		var far_end := 0
		var steep := 0.0
		var wet := 0
		var wall := 0
		for p: Dictionary in list:
			var a: Dictionary = sites.get(p["a"], {})
			var b: Dictionary = sites.get(p["b"], {})
			if a.is_empty() or b.is_empty():
				bad_pair += 1
				continue
			var ia := Places.island_at(isl, xz(a))
			if ia != Places.island_at(isl, xz(b)) or groups[a["kind"]] != groups[b["kind"]]:
				bad_pair += 1
			use[p["a"]] = int(use.get(p["a"], 0)) + 1
			use[p["b"]] = int(use.get(p["b"], 0)) + 1
			joined[ia] = int(joined.get(ia, 0)) + 2
			var q: PackedVector2Array = p["points"]
			far_end += 1 if q[0].distance_to(xz(a)) > 12.0 or q[q.size() - 1].distance_to(xz(b)) > 12.0 else 0
			# unabhaengig nachgerechnet: alle 0,5 m ueber 1,5 m Grundlinie
			var fine := PackedVector2Array()
			for i in q.size() - 1:
				for k in 3:
					fine.append(q[i].lerp(q[i + 1], float(k) / 3.0))
			for i in range(3, fine.size()):
				var run := fine[i].distance_to(fine[i - 1]) + fine[i - 1].distance_to(fine[i - 2]) + fine[i - 2].distance_to(fine[i - 3])   # Weglaenge, nicht Sehne
				if run > 0.5:
					steep = maxf(steep, rad_to_deg(atan(absf(f.height_at(fine[i].x, fine[i].y) - f.height_at(fine[i - 3].x, fine[i - 3].y)) / run)))
			for pt in fine:
				var y := f.height_at(pt.x, pt.y)
				if y - f.water_surface_at(pt.x, pt.y) < 0.2:
					wet += 1
				if r.push_out(pt, y, 0.4, 1.8, 0.4).distance_to(pt) > 0.01:
					wall += 1
		check("%s: nur zusammengehoerige Paare derselben Insel (%d falsch)" % [tag, bad_pair], bad_pair == 0 and not list.is_empty(), "")
		check("%s: kein Wegenetz - jeder Ort haengt an hoechstens einem Pfad" % tag, not list.is_empty() and use.values().all(func(n): return n == 1), str(use.values()))
		var over := 0
		for k in joined:
			over += 1 if int(joined[k]) * 2 > int(per_island.get(k, 0)) else 0
		check("%s: je Insel hoechstens die Haelfte der Orte angeschlossen (%s von %s)" % [tag, str(joined), str(per_island)], over == 0 and not list.is_empty(), "")
		var gap := 1e9
		for i in list.size():
			for j in range(i + 1, list.size()):
				for a2 in list[i]["points"]:
					for b2 in list[j]["points"]:
						gap = minf(gap, (a2 as Vector2).distance_squared_to(b2))
		gap = sqrt(gap)
		check("%s: mindestens 1 km zwischen zwei Pfaden (%.0f m)" % [tag, gap], list.size() >= 2 and gap >= 1000.0, "")
		check("%s: Steigung <= 30 Grad (groesste %.1f)" % [tag, steep], not list.is_empty() and steep <= 30.0, "")
		check("%s: nicht durch Wasser (%d Punkte) und nicht durch Mauern (%d Punkte)" % [tag, wet, wall], not list.is_empty() and wet == 0 and wall == 0, "")
		check("%s: beide Enden am Ort (<= 12 m), %d daneben" % [tag, far_end], not list.is_empty() and far_end == 0, "")
		check("%s: deterministisch" % tag, str(paths_of(gen(f, sd))) == str(list), "")
		_vegetation_part(f, r, tag)
		f.free()
	var f0 := field_for(1337, 0)
	check("alte Welt (world2 = 0): keine Pfade", paths_of(gen(f0, 1337)).is_empty(), "")
	f0.free()

## Auf dem Pfad waechst nichts: Kacheln entlang der Pfade mit und ohne Sperre erzeugen und zaehlen, was naeher als 1,5 m an der Mittellinie steht.
func _vegetation_part(f: HeightField, r: Ruins, tag: String) -> void:
	var list := paths_of(r)
	var cells: Dictionary = PA.call("clear_cells", list) if PA != null else {}
	var on := 0
	var off := 0
	for blocked in [false, true]:
		var v := Vegetation.new()
		v.terrain = f
		v.avoid = r.avoid_zones()
		if blocked:
			v.set("path_cells", cells)
		var done := {}
		var near := 0
		for p: Dictionary in list.slice(0, 3):
			var q: PackedVector2Array = p["points"]
			for i in range(0, q.size(), 20):
				var key := Vector2i(floori(q[i].x / Vegetation.TILE_M), floori(q[i].y / Vegetation.TILE_M))
				if done.has(key):
					continue
				done[key] = true
				var tile := v.generate_tile(key)
				for kind in ["wood", "stone", "fiber", "grass"]:
					for xf: Transform3D in tile.get(kind, []):
						var w := Vector2(xf.origin.x, xf.origin.z)
						for k in range(maxi(i - 25, 0), mini(i + 25, q.size())):
							if w.distance_to(q[k]) < 1.2:
								near += 1
								break
		if blocked:
			on = near
		else:
			off = near
		v.free()
	print("METRIC %s: Bewuchs naeher als 1,2 m an der Mittellinie: ohne Sperre %d, mit Sperre %d" % [tag, off, on])
	check("%s: auf dem Pfad waechst nichts (%d; ohne Sperre %d)" % [tag, on, off], on == 0 and off > 0, "")

# ---------------------------------------------------------------- Welt und Bild

func open_world() -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "archipel_gross", "--seed", "1337"])
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"archipel_gross")
	cfg.world_seed = 1337
	w.config = cfg
	w.solo_path = "user://t426_paths.json"
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	if w.creatures != null:
		w.creatures.set_process(false)   # keine Gegner auf dem Weg: gemessen wird das Gelaende
		w.creatures.set_physics_process(false)
	return w

func key_w(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_W
	ev.keycode = KEY_W
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func place(w: Node, q: Vector2, toward: Vector2) -> void:
	var p: PlayerController = w.player
	p.global_position = Vector3(q.x, w.terrain.height_at(q.x, q.y) + 0.3, q.y)
	p.velocity = Vector3.ZERO
	var d := toward - q
	p.yaw = atan2(-d.x, -d.y)
	p.rotation.y = p.yaw

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

static func diff_pixels(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	return n

func world_part(picture: bool) -> void:
	var w := await open_world()
	if w == null:
		return
	var list := paths_of(w.ruins)
	if list.is_empty():
		check("Pfad in der echten Welt vorhanden", false, "keiner")
		return
	var out := OS.get_environment("T426_BILDER")
	if out == "":
		out = ProjectSettings.globalize_path("res://renders")
	DirAccess.make_dir_recursive_absolute(out)
	for n in mini(2, list.size()):
		var q: PackedVector2Array = list[n]["points"]
		var start := mini(q.size() / 4, q.size() - 2)
		var goal := mini(start + 80, q.size() - 1)   # 80 Punkte zu 1,5 m = 120 m
		place(w, q[start], q[start + 4])
		await frames(30)
		var t0 := Time.get_ticks_msec()
		while w.vegetation.pending_tiles() > 0 and Time.get_ticks_msec() - t0 < 40000:
			await frames(4)
		if picture:
			for c in w.find_children("*", "CanvasLayer", true, false):
				(c as CanvasLayer).visible = false
			w.player.set_physics_process(false)
			place(w, q[start], q[mini(start + 6, q.size() - 1)])
			w.player.pitch = -0.35
			w.player.camera.rotation.x = -0.35
			await frames(20)
			Engine.time_scale = 0.0
			await frames(3)
			var on := await shot()
			on.save_png(out.path_join("t426_pfad_%d.png" % n))
			var nodes: Array = w.pois.find_children("Pfad_*", "MeshInstance3D", true, false)
			for m: Node3D in nodes:
				m.visible = false
			await frames(3)
			var off := await shot()
			for m: Node3D in nodes:
				m.visible = true
			Engine.time_scale = 1.0
			var px := diff_pixels(on, off)
			print("METRIC Pfad %d im Bild: %d Pixel Unterschied Netz an/aus (%d Kacheln)" % [n, px, nodes.size()])
			check("Pfad %d: aus Augenhoehe entlang gesehen >= 3000 Pixel" % n, px >= 3000, "%d" % px)
			w.player.set_physics_process(true)
		else:
			var p: PlayerController = w.player
			var i := start + 1
			var ticks := 0
			var off_max := 0.0
			var path_len := float(goal - start) * 1.5
			key_w(true)
			while i < goal and ticks < 60 * 60:
				var here := Vector2(p.global_position.x, p.global_position.z)
				while i < goal and here.distance_to(q[i]) < 2.0:
					i += 1
				var d := q[i] - here
				p.yaw = atan2(-d.x, -d.y)
				p.rotation.y = p.yaw
				var near := 1e9
				for k in range(maxi(i - 6, 0), mini(i + 2, q.size())):
					near = minf(near, here.distance_to(q[k]))
				off_max = maxf(off_max, near)
				await physics_frame
				ticks += 1
			key_w(false)
			var secs := float(ticks) / float(Engine.physics_ticks_per_second)
			print("METRIC Pfad %d gelaufen: %.0f m in %.1f s Spielzeit, groesste Abweichung %.1f m, erreicht Punkt %d von %d" % [n, path_len, secs, off_max, i, goal])
			check("Pfad %d begehbar: %.0f m mit W gelaufen, nicht haengengeblieben (Punkt %d/%d, Abweichung %.1f m <= 3)" % [n, path_len, i, goal, off_max], i >= goal and off_max <= 3.0 and secs <= path_len / 2.0, "")

func _t426_nodes(w: Node) -> Array:
	var out: Array = []
	for pat in ["Pfad_*", "Kleinkram_*", "Rauchsaeule", "Mast", "Banner*"]:
		out.append_array(w.pois.find_children(pat, "Node3D", true, false))
	return out

func _median_ms(n: int) -> float:
	var t: Array = []
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		t.append((now - last) / 1000.0)
		last = now
	t.sort()
	return t[t.size() / 2]

func time_part() -> void:
	var w := await open_world()
	if w == null:
		return
	var list := paths_of(w.ruins)
	var views: Array = []   # [Name, Standpunkt, Blickziel]
	if not list.is_empty():
		var q: PackedVector2Array = list[0]["points"]
		views.append(["Pfad", q[q.size() / 4], q[q.size() / 4 + 6]])
	for s: Dictionary in w.ruins.all_sites():
		if s["kind"] == &"hermit":
			views.append(["Huette 60 m", xz(s) + Vector2(60, 0), xz(s)])
			break
	for s: Dictionary in w.ruins.trinkets:
		views.append(["Kleinkram", xz(s) + Vector2(8, 0), xz(s)])
		break
	w.player.set_physics_process(false)
	var on_sum := 0.0
	var off_sum := 0.0
	for v: Array in views:
		place(w, v[1], v[2])
		await frames(10)
		var t0 := Time.get_ticks_msec()
		while w.vegetation.pending_tiles() > 0 and Time.get_ticks_msec() - t0 < 40000:
			await frames(4)
		var nodes := _t426_nodes(w)
		var on: Array = []
		var off: Array = []
		for round_i in 4:
			for state in ([true, false] if round_i % 2 == 0 else [false, true]):
				for n: Node3D in nodes:
					n.visible = state
				await frames(2)
				(on if state else off).append(await _median_ms(8))
		for n: Node3D in nodes:
			n.visible = true
		on.sort()
		off.sort()
		var a: float = (on[1] + on[2]) * 0.5
		var b: float = (off[1] + off[2]) * 0.5
		on_sum += a
		off_sum += b
		print("METRIC Bildzeit %s: mit T426 %.1f ms, ohne %.1f ms (%+.1f %%), %d Knoten" % [v[0], a, b, (a / b - 1.0) * 100.0, nodes.size()])
	var ratio := on_sum / maxf(off_sum, 0.001)
	check("Bildzeit ueber %d Standpunkte <= +3 %% (%+.1f %%)" % [views.size(), (ratio - 1.0) * 100.0], views.size() == 3 and ratio <= 1.03, "")
