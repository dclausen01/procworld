extends SceneTree

## T138: Gipfelgeheimnis ohne Bild (headless): Gipfelwahl fuer zwei Seeds, Aufnehmen bei 2,4 m / 3 m, Zoom (Blickwinkel), Zielentfernung, Spielstand-Rundlauf.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	await frames(2)

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	# 1) Gipfelwahl fuer zwei Seeds und zwei Weltformen (ohne Szene)
	for sd in [1337, 42]:
		for preset in [&"klein", &"archipel_gross"]:
			var cfg := WorldConfig.new()
			cfg.world_seed = sd
			cfg.apply_preset(preset)
			var f := HeightField.new()
			f.generate(cfg)
			var sp: Vector2 = f.find_spawn()
			var s := SummitSecret.pick(f, sp)
			var all := f.summits(Vegetation.TREE_MAX_H + SummitSecret.MIN_ABOVE_TREE, SummitSecret.SEP, 8)
			if s.is_empty():
				var any_ok := false
				for a in all:
					if Vector2(a["pos"].x, a["pos"].z).distance_to(sp) >= SummitSecret.MIN_SPAWN_DIST:
						any_ok = true
				check("Seed %d %s: kein Gipfel erfuellt die Bedingungen -> kein Fernrohr (Gipfel: %d)" % [sd, preset, all.size()], not any_ok, "")
				continue
			var dist := Vector2(s["pos"].x, s["pos"].z).distance_to(sp)
			var higher := 0
			for a in all:
				if a["h"] > s["h"] + 0.01 and Vector2(a["pos"].x, a["pos"].z).distance_to(sp) >= SummitSecret.MIN_SPAWN_DIST:
					higher += 1
			print("INFO Seed %d %s: Fernrohr bei (%.1f, %.1f, %.1f), Hoehe %.1f m, %.0f m vom Start, Baumgrenze %.0f m" % [sd, preset, s["pos"].x, s["pos"].y, s["pos"].z, s["h"], dist, Vegetation.TREE_MAX_H])
			check("Seed %d %s: Gipfel >= Baumgrenze + 40 m, >= 250 m vom Start, hoechster zulaessiger" % [sd, preset], s["h"] >= Vegetation.TREE_MAX_H + 40.0 and dist >= 250.0 and higher == 0, "h %.1f, dist %.0f, hoehere zulaessige %d" % [s["h"], dist, higher])
			var s2 := SummitSecret.pick(f, sp)
			check("Seed %d %s: Platz deterministisch (zweiter Aufruf gleich)" % [sd, preset], s2["pos"] == s["pos"], "")
	# 2) Szene: Hub-Seed 1337, grosse Welt
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	var sm: SummitSecret = w.summit
	check("genau ein Fernrohr in der Welt", sm != null and not sm.site.is_empty() and sm.visible and sm.inventory.count(SummitSecret.ITEM) == 0, str(sm.site.get("pos")))
	var sp3: Vector3 = sm.site["pos"]
	# Aufnahme bei 3,0 m scheitert, bei 2,4 m gelingt
	check("Aufnahme bei 3,0 m scheitert", not sm.try_pick(sp3 + Vector3(3.0, 0, 0)) and w.inventory.count(SummitSecret.ITEM) == 0, "")
	check("Aufnahme bei 2,4 m gelingt (Inventar: gipfelfernrohr)", sm.try_pick(sp3 + Vector3(2.4, 0, 0)) and w.inventory.count(SummitSecret.ITEM) == 1 and not sm.visible, "")
	check("kein zweites Mal aufnehmbar", not sm.try_pick(sp3), "")
	# Zoom: R gehalten
	w.player.place_at(sp3.x + 6.0, sp3.z)
	w.player.set_physics_process(false)
	w.player.yaw = PI * 0.5
	w.player.rotation.y = w.player.yaw
	w.player.pitch = 0.0
	w.player.camera.rotation.x = 0.0
	await frames(5)
	var fov0: float = w.player.camera.fov
	await key(KEY_R, true)
	var t0 := Time.get_ticks_msec()
	var fov_mid := 0.0
	while Time.get_ticks_msec() - t0 < 100:
		await process_frame
	fov_mid = w.player.camera.fov
	await frames(30)
	var fov1: float = w.player.camera.fov
	check("Zoom: Blickwinkel 70 -> 22 Grad, weich (nach 0,1 s dazwischen)", absf(fov0 - 70.0) < 0.01 and absf(fov1 - 22.0) < 0.5 and fov_mid > 25.0 and fov_mid < 68.0, "vorher %.1f, nach 0,1 s %.1f, danach %.1f" % [fov0, fov_mid, fov1])
	check("beim Zielen: Gehtempo (kein Sprint), Ernten/Bauen/Schlagen gesperrt", w.player.scoping and w.gathering.blocked and w.hand.blocked and w.builder.blocked, "")
	# Zielentfernung gegen unabhaengiges Marschieren in 0,5-m-Schritten
	# Fernsicht suchen: Richtung (16 Blickrichtungen, flacher Blick), in der das Gelaende erst nach 300 bis 6000 m getroffen wird
	var best_yaw := 0.0
	var best_d := 0.0
	for k in 16:
		w.player.yaw = TAU * k / 16.0
		w.player.rotation.y = w.player.yaw
		w.player.pitch = -0.03
		w.player.camera.rotation.x = -0.03
		await process_frame
		var rd: float = w.scope.ray_distance()
		if rd > 300.0 and rd < 6000.0 and rd > best_d:
			best_d = rd
			best_yaw = w.player.yaw
	w.player.yaw = best_yaw
	w.player.rotation.y = best_yaw
	await frames(12)
	var o: Vector3 = w.player.camera.global_position
	var d: Vector3 = -w.player.camera.global_transform.basis.z
	var tt := 1.0
	while tt < 8000.0 and (o + d * tt).y > w.terrain.height_at((o + d * tt).x, (o + d * tt).z):
		tt += 0.5
	var shown: float = w.scope.distance
	print("METRIC zielentfernung_angezeigt_m %.1f unabhaengig_gemessen_m %.1f label '%s'" % [shown, tt, w.scope._label.text])
	check("Zielentfernung (Fernsicht %.0f m) stimmt (+-2 %% oder 3 m) und steht im Bild" % tt, shown > 300.0 and absf(shown - tt) <= maxf(3.0, 0.02 * tt) and w.scope._label.text == "%d m" % roundi(shown), "%.1f gegen %.1f m" % [shown, tt])
	await key(KEY_R, false)
	await frames(30)
	check("R losgelassen: Blickwinkel wieder 70, Sperren weg", absf(w.player.camera.fov - 70.0) < 0.5 and not w.player.scoping and not w.gathering.blocked, "%.1f" % w.player.camera.fov)
	# nicht im Baumodus
	w.builder.active = true
	await key(KEY_R, true)
	await frames(30)
	check("im Baumodus zoomt R nicht (dort dreht es)", absf(w.player.camera.fov - 70.0) < 0.5 and not w.scope.aiming, "%.1f" % w.player.camera.fov)
	await key(KEY_R, false)
	w.builder.active = false
	# Spielstand-Rundlauf
	var d_save := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats)
	check("Spielstand enthaelt gipfelfernrohr", int((d_save["inventory"] as Dictionary).get("gipfelfernrohr", 0)) == 1, str(d_save["inventory"]))
	var txt := Savegame.to_text(d_save)
	var back := Savegame.parse(txt)
	w.inventory.items.clear()
	var err := Savegame.apply(back["data"], w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats)
	check("nach Laden: Fernrohr im Inventar", err == "" and w.inventory.count(SummitSecret.ITEM) == 1, err)
	quit(1 if fails > 0 else 0)
