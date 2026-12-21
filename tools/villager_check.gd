extends SceneTree

## T324: Bewohner je Insel. Teil A: Stellen (zwei Seeds, eigene Messung von Wasser und Neigung). Teil B: echte Welt, echte Tasten.
## Die Klasse Villagers wird nur ueber load()/get() angesprochen, damit der alte Stand rot wird statt nicht zu starten.

const KINDS: Array[StringName] = [&"nord", &"moor", &"tropen", &"fels"]
const GREET := {&"nord": "Jorin: Kalt heute. Zeig her, was du hast - ich tausche.", &"moor": "Wenke: Tritt leise, das Moor hoert mit. Brauchst du etwas?",
	&"tropen": "Ole: Ahoi! Von oben sieht man weit. Was fuehrt dich her?", &"fels": "Bran: Guter Stein, gute Arbeit. Hast du Vorrat dabei?"}
## Ticket T324, hier eigenstaendig abgeschrieben (Schnur = Tau, Steinbrocken = Steinsplitter, altes Goldstueck = Alte Muenze, Kraeuter = Kraeuterarten).
const TRADES := {
	&"nord": [[&"wool", 2, &"rope", 1], [&"wolf_pelt", 1, &"barren", 2], [&"feather", 5, &"arrow", 5]],
	&"moor": [[&"kraeuter", 3, &"stew", 1], [&"mushroom", 2, &"salt", 1], [&"kraeuter", 5, &"honey", 1]],
	&"tropen": [[&"coconut", 2, &"salt", 1], [&"fish", 3, &"barren", 1], [&"old_coin", 1, &"crystal", 1]],
	&"fels": [[&"stone", 5, &"barren", 1], [&"stone_shard", 2, &"crystal", 1], [&"coal", 5, &"barren", 1]],
}

var fails := 0
var w: Node
var V: GDScript

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func physics(n: int) -> void:
	for i in n:
		await physics_frame

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await process_frame
	key(code, false)
	await process_frame

# ---------------------------------------------------------------- Teil A: Stellen

## Eigene Messung: kleinster Abstand zum Wasser (dicht abgetastet bis 9 m) und Neigung ueber 4 m Basis.
func water_dist(t: HeightField, x: float, z: float) -> float:
	var r := 0.5
	while r <= 9.0:
		for k in 72:
			var a := float(k) * TAU / 72.0
			if t.height_at(x + cos(a) * r, z + sin(a) * r) <= t.water_surface_at(x + cos(a) * r, z + sin(a) * r):
				return r
		r += 0.5
	return 99.0

func slope(t: HeightField, x: float, z: float) -> float:
	var dx := (t.height_at(x + 2.0, z) - t.height_at(x - 2.0, z)) / 4.0
	var dz := (t.height_at(x, z + 2.0) - t.height_at(x, z - 2.0)) / 4.0
	return rad_to_deg(atan(Vector2(dx, dz).length()))

func part_a() -> void:
	for base in [1337, 4242]:
		var h: Dictionary = V.homes(base, "types2")
		var types := IslandTypes.all_types(base, "types2")
		check("Seed %d: vier Bewohner, vier verschiedene Inseln" % base, h.size() == 4 and h.values().all(func(v): return h.values().count(v) == 1), str(h))
		var nearest := true
		for k: StringName in KINDS:
			var ij: Vector2i = h.get(k, Vector2i(9, 9))
			for key_s: String in types:
				var p := key_s.split("_")
				if types[key_s] == k and Vector2(int(p[0]), int(p[1])).length() < Vector2(ij).length() - 0.001:
					nearest = false
		check("Seed %d: je Typ die dem Heimathafen naechste Insel" % base, nearest and h.keys().all(func(k): return types["%d_%d" % [h[k].x, h[k].y]] == k or (k == &"moor" and h[k] == Vector2i(1, 0))), "")
		var segs := Segments.new()
		var cfg0 := WorldConfig.new()
		cfg0.apply_preset(&"klein")
		segs.setup(base, cfg0.size_m)
		segs.islands = "types2"
		for k: StringName in KINDS:
			var cfg := WorldConfig.new()
			cfg.apply_preset(&"klein")
			cfg.world_seed = Segments.segment_seed(base, h[k].x, h[k].y)
			cfg.island_type = segs.island_type(h[k])
			var t := HeightField.new()
			root.add_child(t)
			t.generate(cfg)
			var rs := Ruins.new()
			rs.generate(t, cfg.world_seed)
			t.make_lakes(rs.lake_avoid())
			var cv := Caves.derive(t, false)
			var p: Vector3 = V.spot(t, k, cv, rs.all_sites())
			var p2: Vector3 = V.spot(t, k, cv, rs.all_sites())
			var wd := water_dist(t, p.x, p.z)
			var sl := slope(t, p.x, p.z)
			check("Seed %d %s: trocken, Wasser >= 8 m, Neigung < 20 Grad, zweiter Aufruf bitgleich" % [base, k],
				p != Vector3.INF and wd >= 8.0 and sl < 20.0 and p == p2 and absf(p.y - t.height_at(p.x, p.z)) < 0.001,
				"Stelle %s, Wasser %.1f m, Neigung %.1f Grad" % [str(p), wd, sl])
			t.free()
		segs.free()

# ---------------------------------------------------------------- Teil B: echte Welt

func inv_copy() -> Dictionary:
	var d := {}
	for m in w.inventory.items:
		if int(w.inventory.items[m]) != 0:
			d[m] = int(w.inventory.items[m])
	return d

func give(id: StringName, n: int) -> void:
	w.inventory.items[&"rosemary" if id == &"kraeuter" else id] = n

func clear_inv() -> void:
	for m in w.inventory.items.keys():
		w.inventory.items[m] = 0

func dist_to(v: Node) -> float:
	var f: Node3D = v.figure
	return Vector2(w.player.position.x - f.position.x, w.player.position.z - f.position.z).length()

func face(v: Node) -> void:
	var f: Node3D = v.figure
	var d: Vector3 = f.position - w.player.position
	w.player.yaw = atan2(-d.x, -d.z)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = 0.0
	w.player.camera.rotation.x = 0.0

## Haelt die Taste, bis die Bedingung gilt (hoechstens 6 s Physik).
func walk(code: Key, done: Callable) -> void:
	key(code, true)
	for i in 360:
		if done.call():
			break
		await physics_frame
		await process_frame
	key(code, false)
	await physics(15)
	await frames(2)

func approach(v: Node) -> void:
	var f: Node3D = v.figure
	# Anlaufrichtung mit ebenem Weg suchen (4 m Anlauf)
	for k in 16:
		var a := float(k) * TAU / 16.0
		var x := f.position.x + cos(a) * 4.0
		var z := f.position.z + sin(a) * 4.0
		if absf(w.terrain.height_at(x, z) - f.position.y) > 1.2:
			continue
		w.player.place_at(x, z)
		face(v)
		await physics(20)
		await walk(KEY_W, func(): return dist_to(v) <= 1.6)
		if dist_to(v) <= 1.9:
			return

## Bild ohne und mit `node` vergleichen: Zahl der geaenderten Pixel.
func pixels_of(node: Node, rect := Rect2i()) -> int:
	Engine.time_scale = 0.0   # Wasser, Wind und Regen stehen: nur `node` unterscheidet die Bilder
	await frames(3)
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	node.set("visible", false)
	await frames(3)
	await RenderingServer.frame_post_draw
	var b := root.get_texture().get_image()
	node.set("visible", true)
	Engine.time_scale = 1.0
	var n := 0
	var r := rect if rect.size.x > 0 else Rect2i(0, 0, a.get_width(), a.get_height())
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	return n

func part_b() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	var v: Node = w.get("villagers")
	check("Welt hat Bewohner (Stand b3019: keine)", v != null)
	if v == null:
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.day = 5           # Herbst: Beifuss und Salbei stehen
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	w.weather.set_process(false)
	w.creatures.set_process(false)
	w.creatures.set_physics_process(false)
	Engine.max_physics_steps_per_frame = 1
	var homes: Dictionary = V.homes(w.segments.base_seed, w.segments.islands)
	check("Heimatinsel ohne Bewohner", v.figure == null, "Segment %s" % str(w.segments.cur))
	var shots: Array[Image] = []
	for k: StringName in KINDS:
		w.segments.force_switch(homes[k])
		await frames(10)
		v = w.villagers
		if v.figure == null:
			check("%s: Bewohner steht auf der Insel" % k, false, str(homes[k]))
			continue
		var figs: int = v.get_children().filter(func(c): return c is BodyFigure).size()
		check("%s: genau eine Figur auf Insel %s" % [k, str(homes[k])], v.kind == k and figs == 1, "%s, %d Figuren" % [str(v.kind), figs])
		var fig: Node3D = v.figure
		var start := fig.position
		# Name ab 6 m, Drehen ab 4 m
		w.player.place_at(fig.position.x, fig.position.z + 7.0)
		face(v)
		await frames(10)
		var tag_far: bool = v.tag.visible
		await approach(v)
		var d0 := dist_to(v)
		await frames(40)
		var to: Vector3 = w.player.position - fig.position
		var turn := absf(angle_difference(fig.rotation.y, atan2(-to.x, -to.z)))
		check("%s: Name erst unter 6 m, dreht sich zum Spieler, steht still" % k, not tag_far and v.tag.visible and turn < 0.1 and fig.position == start, "Abstand %.2f m, Drehfehler %.2f rad" % [d0, turn])
		if k == &"nord":
			v.set_process(false)   # sonst blendet _process das Schild sofort wieder ein
			var tp: int = await pixels_of(v.tag)
			v.set_process(true)
			check("Name im Bild (Pixel)", tp > 300 and tp < 20000, "%d px" % tp)
		clear_inv()
		await frames(5)
		check("%s: Hinweis unter dem Fadenkreuz" % k, str(w.interact.hint).contains("E — Reden"), "'%s'" % str(w.interact.hint))
		await tap(KEY_E)
		var ls: Array = v.lines()
		check("%s: E in %.1f m oeffnet, Begruessung woertlich, drei Angebote und Tschuess" % [k, d0], v.open and ls.size() >= 5 and ls[0] == GREET[k] and ls[1].begins_with("1: ") and ls[3].begins_with("3: ") and ls[4] == "4: Tschuess", str(ls))
		if k == &"nord":
			var pp: int = await pixels_of(v._panel)
			check("Dialogfeld im Bild 1280x720 (Pixel)", pp > 40000, "%d px" % pp)
			root.size = Vector2i(1024, 768)
			await frames(5)
			var pr: Rect2 = v._panel.get_global_rect()
			var xf: Transform2D = root.get_final_transform()
			var px := Rect2(xf * pr.position, xf.basis_xform(pr.size))
			var pp2: int = await pixels_of(v._panel)
			check("Dialogfeld im Fenster 1024x768 ganz im Bild", Rect2(0, 0, 1024, 768).encloses(px) and pp2 > 30000, "%s, %d px" % [str(px), pp2])
			root.size = Vector2i(1280, 720)
			await frames(5)
			# Bewegen bei offenem Feld, dann verlassen
			var before: Vector3 = w.player.position
			await walk(KEY_S, func(): return dist_to(v) >= 2.5)
			check("Bewegung bei offenem Feld moeglich, unter 3 m bleibt es offen", w.player.position.distance_to(before) > 0.5 and v.open and dist_to(v) < 3.0, "%.2f m" % dist_to(v))
			await walk(KEY_S, func(): return dist_to(v) >= 3.2)
			check("weiter als 3 m: Feld schliesst", not v.open, "%.2f m" % dist_to(v))
			await tap(KEY_E)
			check("E aus %.1f m oeffnet nicht" % dist_to(v), not v.open)
			await approach(v)
			await tap(KEY_E)
		await tap(KEY_ESCAPE)
		check("%s: Esc schliesst (kein Pause-Menue)" % k, not v.open and not Modals.any_open() and not paused)
		await tap(KEY_E)
		await tap(KEY_4)
		check("%s: 4 schliesst" % k, not v.open and not Modals.any_open())
		await tap(KEY_E)
		w.time_of_day.day = 5
		w.time_of_day.set_hour(12.0)
		var codes := [KEY_1, KEY_2, KEY_3]
		for i in 3:
			var o: Array = TRADES[k][i]
			clear_inv()
			give(o[0], int(o[1]) - 1)
			var snap := inv_copy()
			await tap(codes[i])
			check("%s Angebot %d ohne genug Ware: Fehlt, Inventar unveraendert" % [k, i + 1], v.open and str(v.status).begins_with("Fehlt: 1 ") and inv_copy() == snap, str(v.status))
			clear_inv()
			give(o[0], int(o[1]) + 1)
			await tap(codes[i])
			var want := {o[2]: int(o[3])}
			want[&"rosemary" if o[0] == &"kraeuter" else o[0]] = 1
			check("%s Angebot %d: %d %s -> %d %s genau" % [k, i + 1, o[1], o[0], o[3], o[2]], v.status == "Danke!" and inv_copy() == want, "%s / %s" % [v.status, str(inv_copy())])
			give(o[0], int(o[1]) + 1)
			var snap2 := inv_copy()
			await tap(codes[i])
			check("%s Angebot %d zweimal am Tag: Morgen wieder!" % [k, i + 1], v.status == "Morgen wieder!" and inv_copy() == snap2, str(v.status))
		# Tageswechsel erst um 06:00
		w.time_of_day.day = 6
		w.time_of_day.set_hour(5.9)
		give(TRADES[k][0][0], 9)
		await tap(KEY_1)
		var early: String = v.status
		w.time_of_day.set_hour(6.1)
		await tap(KEY_1)
		check("%s: um 05:54 noch gesperrt, um 06:06 wieder moeglich" % k, early == "Morgen wieder!" and v.status == "Danke!", "%s / %s" % [early, v.status])
		if k == &"moor":
			# Kraeuter auch gemischt
			clear_inv()
			w.inventory.items[&"thyme"] = 1
			w.inventory.items[&"sage"] = 2
			w.time_of_day.day = 7
			await tap(KEY_1)
			check("Kraeuter gemischt (1 Thymian + 2 Salbei) zaehlen zusammen", v.status == "Danke!" and w.inventory.count(&"stew") == 1 and w.inventory.count(&"sage") == 0, v.status)
		await tap(KEY_ESCAPE)
		var mk: Array = v.marks()
		if k == &"moor":
			var hm: Array = mk.filter(func(m): return m["poi"] == &"herbspot")
			var far := 0.0
			for m: Dictionary in hm:
				far = maxf(far, (m["pos"] as Vector2).distance_to(Vector2(fig.position.x, fig.position.z)))
			check("Kraeuterfrau: genau 5 Kraeuterstellen, keine ausserhalb 150 m", hm.size() == 5 and far <= 150.0, "%d Stellen, weiteste %.0f m" % [hm.size(), far])
		if k == &"fels":
			var cm: Array = mk.filter(func(m): return m["poi"] == &"cave")
			var real: bool = cm.size() == 1 and w.caves.caves.any(func(c): return Vector2(c["mouth"].x, c["mouth"].z).distance_to(cm[0]["pos"]) < 0.1)
			var cd: float = (cm[0]["pos"] as Vector2).distance_to(Vector2(fig.position.x, fig.position.z)) if not cm.is_empty() else -1.0
			await tap(KEY_E)
			await tap(KEY_ESCAPE)
			check("Steinmetz: genau 1 Hoehleneingang (auch nach zweitem Gespraech), bis 600 m", real and cd <= 600.0 and v.marks().size() == mk.size(), "%d Marken, %.0f m" % [cm.size(), cd])
		if k == &"tropen":
			var want_n := 0
			for i in range(-2, 3):
				for j in range(-2, 3):
					var key_s := "%d_%d" % [i, j]
					if maxi(absi(i - w.segments.cur.x), absi(j - w.segments.cur.y)) <= 3 and not w.segments.visited.has(key_s):
						want_n += 1
			check("Leuchtturmwaerter: Namen aller nie gesehenen Nachbarinseln bis 3 Segmente", v.named.size() >= want_n and want_n > 0 and not v.named.has("0_0"), "%d Namen, %d nie betreten" % [v.named.size(), want_n])
		if k == &"tropen":
			await world_map_probe(v)
		if k == &"fels":
			var t0 := Time.get_ticks_usec()
			for i in 2000:
				v._process(1.0 / 60.0)
			var us := float(Time.get_ticks_usec() - t0) / 2000.0
			check("Bildzeit: Code-Anteil der Bewohner je Bild unter 0,33 ms (2 % von 16,7 ms)", us < 330.0, "%.1f us" % us)
		if k == &"moor" or k == &"fels":
			await map_probe(v, k)
		# Bild von vorn
		var fr: Vector3 = -fig.global_transform.basis.z
		var cam := Camera3D.new()
		cam.fov = 40.0
		w.add_child(cam)
		cam.look_at_from_position(fig.position + Vector3(fr.x, 0, fr.z).normalized() * 3.6 + Vector3(0, 1.5, 0), fig.position + Vector3(0, 1.1, 0))
		cam.current = true
		await frames(5)
		var crop := Rect2i(440, 60, 400, 600)
		w.player.visible = false      # nur der Bewohner: ohne eigenen Arm und ohne HUD
		w._hud_layer.visible = false
		var fp: int = await pixels_of(fig, crop)
		var noise: int = await pixels_of(v.tag if not v.tag.visible else w.interact, crop)   # nichts Sichtbares umgeschaltet = Rauschen
		check("%s: Figur von vorn im Bild (Pixel im Ausschnitt, deutlich ueber Bildrauschen)" % k, fp > 8000 and fp > noise * 3, "%d px, Rauschen %d px" % [fp, noise])
		await RenderingServer.frame_post_draw
		shots.append(root.get_texture().get_image())
		cam.current = false
		w.player.camera.current = true
		cam.queue_free()
		w.player.visible = true
		w._hud_layer.visible = true
	if shots.size() == 4:
		var sheet := Image.create(1280, 720, false, shots[0].get_format())
		for i in 4:
			var s := shots[i]
			s.resize(640, 360)
			sheet.blit_rect(s, Rect2i(0, 0, 640, 360), Vector2i((i % 2) * 640, (i / 2) * 360))
		sheet.save_png("res://renders/t324_bewohner.png")
	# Speichern / Laden
	var d: Dictionary = w.save_dict()
	var st: Dictionary = JSON.parse_string(JSON.stringify(d.get("bewohner", {})))
	var fresh: Node = V.new()
	fresh.restore(st)
	check("Spielstand: genommene Angebote, Tipps und Inselnamen ueberstehen JSON", fresh.used.size() == v.used.size() and fresh.named.size() == v.named.size() and fresh.tips.size() == v.tips.size() and v.used.size() >= 12,
		"%d Angebote, %d Namen, %d Segmente mit Tipps" % [fresh.used.size(), fresh.named.size(), fresh.tips.size()])
	fresh.free()

## Genannte Inselnamen auf der Weltkarte (M, G): mit und ohne vergleichen.
func world_map_probe(v: Node) -> void:
	await tap(KEY_M)
	await tap(KEY_G)
	await frames(30)
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	var with_n: int = w.map_view.island_labels.size()
	var keep: Dictionary = v.named.duplicate()
	v.named.clear()
	w.map_view._dirty = true
	await frames(30)
	await RenderingServer.frame_post_draw
	var b := root.get_texture().get_image()
	var without_n: int = w.map_view.island_labels.size()
	v.named.merge(keep)
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.15:
				n += 1
	a.save_png("res://renders/t324_weltkarte.png")
	check("Leuchtturmwaerter: genannte Namen stehen auf der Weltkarte (Namen und Pixel)", with_n > without_n and n > 500, "%d statt %d Namen, %d px" % [with_n, without_n, n])
	await tap(KEY_G)
	await tap(KEY_M)
	await frames(3)

## Kartenpunkte im Bild: Karte (M) mit und ohne Tipps vergleichen.
func map_probe(v: Node, k: StringName) -> void:
	await tap(KEY_M)
	await frames(10)
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	var keep: Dictionary = v.tips
	v.tips = {}
	w.map_view._dirty = true
	await frames(10)
	await RenderingServer.frame_post_draw
	var b := root.get_texture().get_image()
	v.tips = keep
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.15:
				n += 1
	a.save_png("res://renders/t324_karte_%s.png" % k)
	check("%s: Tipp ist auf der Karte (M) zu sehen (Pixel)" % k, n > 60, "%d px" % n)
	await tap(KEY_M)
	await frames(3)

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	if ResourceLoader.exists("res://scripts/villagers.gd"):
		V = load("res://scripts/villagers.gd")
		part_a()
	else:
		check("Bewohner vorhanden (Stand b3019: keine)", false)
	if V != null:
		await part_b()
	else:
		w = load("res://scenes/world.tscn").instantiate()
		w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
		root.add_child(w)
		if await ToolGuard.await_world(self, w):
			check("Welt hat Bewohner", w.get("villagers") != null)
	print("VILLAGER %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
