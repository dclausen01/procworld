extends SceneTree

## T163: Gegner holen sichtbarer aus. Teil 1 (Welt, lokale KI): Zeit vom Ausholen bis zum Schlag je Gegnertyp (Zeitstempel attack_started -> attack_struck)
## und Schaden. Teil 2 (eigene Szene, einfarbiger Hintergrund, Profilansicht): Silhouette in Ruhe gegen halbe Ausholzeit, Zahl der abweichenden Pixel je Typ.
## Mit WINDUP_OUT schreibt es die Zahlen als JSON (Lauf auf dem alten Stand), mit WINDUP_BEFORE vergleicht es: Trefferzeitpunkt <= 0,05 s anders, Schaden gleich,
## Silhouette >= 15 % mehr abweichende Pixel. Bildpaare je Typ und Render 114 (Streifen: je Gegner Ausholen -> Schlag).
var fails := 0
const DT := 1.0 / 60.0
const KINDS := [&"", &"runner", &"guard", &"wolf", &"giant"]
const NAMES := {&"": "Nachtkreatur", &"runner": "Steinlaeufer", &"guard": "Waechter", &"wolf": "Schattenwolf", &"giant": "Bergriese"}
const BG := Color(0.62, 0.78, 0.95)
var clock := 0.0
var ev := []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

## Teil 1: je Typ ein Angriff auf den stehenden Spieler. {kind: [Verzoegerung Ausholen -> Schlag (s), Viertel Schaden]}
func timing() -> Dictionary:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return {}
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.hand.set_process(false)
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	var cs: Creatures = w.creatures
	cs.set_process(false)
	cs.vegetation = null
	cs.ruins = null
	cs.builder = null
	cs.night = 1.0
	var f: HeightField = w.terrain
	cs.attack_started.connect(func(i): ev.append(["start", i, clock]))
	cs.attack_struck.connect(func(i, hurt): ev.append(["struck", i, clock, hurt]))
	var sp: Vector2 = f.find_spawn()
	var L := sp + Vector2(30.0, 0.0)
	var out := {}
	for kind in KINDS:
		var gi := -1
		for i in cs.list.size():
			if Creatures.kind_of(cs.list[i]) == kind and gi < 0:
				gi = i
		for i in cs.list.size():
			cs.list[i]["state"] = &"dead" if i != gi else &"chase"
			cs.list[i]["respawn"] = 1e9
		var cr: Dictionary = cs.list[gi]
		cr["pos"] = Vector3(L.x, f.height_at(L.x, L.y), L.y)
		cr["home"] = cr["pos"]
		cr["atk"] = &""
		cr["at"] = 0.0
		cr["cd"] = 0.0
		cr["hp"] = Creatures.max_hp(cr)
		cr["scent"] = -1.0
		cr["var"] = 1
		if kind == &"guard":
			var g: Dictionary = cs.guard_groups[cr["site"]]
			g["awake"] = true
			g["aggro"] = true
			g["gx"] = L.x
			g["gz"] = L.y
			g["next_atk"] = 0.0
			cr["due"] = 0.0
			cs.clock = 0.0
		var pp := L + Vector2(1.2, 0.0)
		var ppos := Vector3(pp.x, f.height_at(pp.x, pp.y), pp.y)
		w.vitals.restore()
		w.vitals.invuln = 0.0
		var q0: int = w.vitals.quarters
		ev.clear()
		clock = 0.0
		var t0 := -1.0
		var t1 := -1.0
		while clock < 6.0 and t1 < 0.0:
			cs.advance(DT, ppos, [])
			clock += DT
			for e in ev:
				if e[1] == gi and e[0] == "start" and t0 < 0.0:
					t0 = e[2]
				if e[1] == gi and e[0] == "struck" and t0 >= 0.0 and t1 < 0.0:
					t1 = e[2]
		out[str(kind)] = [snappedf(t1 - t0, 0.001), q0 - w.vitals.quarters, snappedf(t0, 0.001)]
		cr["state"] = &"dead"
	w.queue_free()
	await process_frame
	return out

## Teil 2: Profilbilder. {kind: [abweichende Pixel Ruhe -> halbe Ausholzeit]}, Bilder [ruhe, halb, umkehr, schlag] je Typ.
func silhouettes(imgs: Dictionary) -> Dictionary:
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = BG
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	scene.add_child(sun)
	sun.look_at_from_position(Vector3(1, 2, 3), Vector3.ZERO)
	var cam := Camera3D.new()
	cam.fov = 40.0
	scene.add_child(cam)
	cam.current = true
	var cs := Creatures.new()
	scene.add_child(cs)
	cs.set_process(false)
	for kind in KINDS:
		var c := {"kind": kind, "home": Vector3.ZERO, "pos": Vector3(1000, 0, 0), "yaw": 0.0, "state": &"chase", "t": 0.0, "cd": 0.0, "hp": 1.0, "rng": RandomNumberGenerator.new(),
			"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "scent": -1.0, "var": 1}
		if kind == &"":
			c.erase("kind")
		cs.list.append(c)
	cs._rebuild()
	for k in cs._rings.keys():   # Warnringe (Riese) gehoeren nicht zur Silhouette
		(cs._rings[k] as Node).queue_free()
	cs._rings.clear()
	var dur := {&"": Creatures.WINDUP_S, &"runner": Creatures.R_WINDUP_S, &"guard": Creatures.G_WINDUP_S, &"wolf": Creatures.W_WINDUP_S, &"giant": Creatures.GI_WARN_S}
	var hgt := {&"": 2.4, &"runner": 1.6, &"guard": 3.2, &"wolf": 1.4, &"giant": 5.8}
	var out := {}
	for ki in KINDS.size():
		var kind: StringName = KINDS[ki]
		for j in cs.list.size():
			cs.list[j]["pos"] = Vector3(1000, -100, 0)
			cs.list[j]["state"] = &"dead"
		var cr: Dictionary = cs.list[ki]
		cr["pos"] = Vector3.ZERO
		cr["state"] = &"chase"
		cr["yaw"] = 0.0   # schaut nach +x: Profil fuer die Kamera auf +z
		var h: float = hgt[kind]
		cam.look_at_from_position(Vector3(0, h * 0.5, h * 2.9), Vector3(0, h * 0.5, 0))
		var shots := []
		for pose in [[&"", 0.0], [&"windup", float(dur[kind]) * 0.5], [&"windup", float(dur[kind]) - 0.01], [&"strike", Creatures.STRIKE_S * 0.9]]:
			cr["atk"] = pose[0]
			cr["at"] = pose[1]
			if kind == &"runner" and pose[0] == &"strike":
				cr["atk"] = &"jump"   # der Steinlaeufer "schlaegt" mit dem Sprung
				cr["at"] = Creatures.R_JUMP_S * 0.5
			cs._sync()
			await frames(3)
			shots.append(root.get_viewport().get_texture().get_image())
		imgs[str(kind)] = shots
		var a: Image = shots[0]
		var b: Image = shots[1]
		var diff := 0
		for y in range(0, a.get_height(), 1):
			for x in range(0, a.get_width(), 1):
				var sa := _fg(a.get_pixel(x, y))
				var sb := _fg(b.get_pixel(x, y))
				if sa != sb:
					diff += 1
		out[str(kind)] = diff
	scene.queue_free()
	return out

static func _fg(c: Color) -> bool:
	return absf(c.r - BG.r) + absf(c.g - BG.g) + absf(c.b - BG.b) > 0.12

func _initialize() -> void:
	Creatures.test_variant = 1
	ToolGuard.watch(self, 500.0)
	await process_frame
	var tm: Dictionary = await timing()
	var imgs := {}
	var sil: Dictionary = await silhouettes(imgs)
	for kind in KINDS:
		var k := str(kind)
		print("METRIC %s: Ausholen -> Schlag %.3f s (Ausholbeginn bei %.3f s), Schaden %d Viertel, Silhouette Ruhe -> halbe Ausholzeit %d Pixel" % [NAMES[kind], tm[k][0], tm[k][2], tm[k][1], sil[k]])
	var res := {"timing": tm, "sil": sil}
	var out_p := OS.get_environment("WINDUP_OUT")
	var dir := OS.get_environment("WINDUP_PNG_DIR")
	if dir != "":
		for kind in KINDS:
			(imgs[str(kind)][1] as Image).save_png("%s/%s_halb.png" % [dir, NAMES[kind]])
	if out_p != "":
		var fo := FileAccess.open(out_p, FileAccess.WRITE)
		fo.store_string(JSON.stringify(res))
		fo.close()
		quit(0)
		return
	var before := {}
	var bp := OS.get_environment("WINDUP_BEFORE")
	if bp != "" and FileAccess.file_exists(bp):
		before = JSON.parse_string(FileAccess.get_file_as_string(bp))
	check("Vorher-Zahlen vom alten Stand gelesen", not before.is_empty(), bp)
	if before.is_empty():
		quit(1)
		return
	for kind in KINDS:
		var k := str(kind)
		var b0: Array = before["timing"][k]
		var dt: float = absf(float(tm[k][0]) - float(b0[0]))
		print("METRIC timing %s: vorher %.3f s, nachher %.3f s (Abweichung %.3f s), Schaden %d -> %d Viertel" % [NAMES[kind], b0[0], tm[k][0], dt, int(b0[1]), tm[k][1]])
		check("T163 %s: Trefferzeitpunkt hoechstens 0,05 s anders, Schaden gleich" % NAMES[kind], dt <= 0.05 and int(b0[1]) == int(tm[k][1]) and tm[k][0] > 0.0, "%.3f s, %d/%d" % [dt, int(b0[1]), tm[k][1]])
		var s0: float = float(before["sil"][k])
		var s1: float = float(sil[k])
		print("METRIC pose %s: Silhouette Ruhe -> halbe Ausholzeit vorher %d, nachher %d Pixel (%+.0f %%)" % [NAMES[kind], s0, s1, (s1 / maxf(s0, 1.0) - 1.0) * 100.0])
		check("T163 %s: Pose auf halber Ausholzeit deutlicher (>= 15 %% mehr abweichende Pixel)" % NAMES[kind], s1 >= s0 * 1.15, "%d -> %d" % [s0, s1])
	# Render 114: oben Umkehrpunkt des Ausholens, unten Schlag; Bildpaare vorher/nachher (halbe Ausholzeit) als 114_ausholen_vergleich
	var W := 1280
	var H := 720
	var cw := W / 5
	var strip := Image.create(W, H, false, Image.FORMAT_RGB8)
	var cmp := Image.create(W, H, false, Image.FORMAT_RGB8)
	for ki in KINDS.size():
		var k := str(KINDS[ki])
		for row in 2:
			var im: Image = (imgs[k][2 + row] as Image).duplicate()
			im.convert(Image.FORMAT_RGB8)
			im = im.get_region(Rect2i((im.get_width() - cw * 2) / 2, 0, cw * 2, im.get_height()))
			im.resize(cw, H / 2, Image.INTERPOLATE_BILINEAR)
			strip.blit_rect(im, Rect2i(0, 0, cw, H / 2), Vector2i(ki * cw, row * H / 2))
		var bdir := OS.get_environment("WINDUP_BEFORE_PNG_DIR")
		var pair := [Image.load_from_file("%s/%s_halb.png" % [bdir, NAMES[KINDS[ki]]]) if bdir != "" else null, imgs[k][1]]
		for row in 2:
			if pair[row] == null:
				continue
			var im2: Image = (pair[row] as Image).duplicate()
			im2.convert(Image.FORMAT_RGB8)
			im2 = im2.get_region(Rect2i((im2.get_width() - cw * 2) / 2, 0, cw * 2, im2.get_height()))
			im2.resize(cw, H / 2, Image.INTERPOLATE_BILINEAR)
			cmp.blit_rect(im2, Rect2i(0, 0, cw, H / 2), Vector2i(ki * cw, row * H / 2))
	strip.save_png(ProjectSettings.globalize_path("res://renders/114_ausholen.png"))
	cmp.save_png(ProjectSettings.globalize_path("res://renders/114_ausholen_vergleich.png"))
	print("INFO Render renders/114_ausholen.png (oben Umkehrpunkt des Ausholens, unten Schlag; Nachtkreatur, Steinlaeufer, Waechter, Wolf, Riese), Bildpaare halbe Ausholzeit vorher (oben) / nachher (unten): renders/114_ausholen_vergleich.png")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
