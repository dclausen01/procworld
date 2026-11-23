extends SceneTree

## T139: Windstein (zweiter Gipfel), HUD-Windanzeige, Gleitfaktor 1,5. Headless. Aufruf ueber tools/windstone_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	# 1) Platzierung fuer zwei Seeds und zwei Weltformen
	for sd in [1337, 42]:
		for preset in [&"klein", &"archipel_gross"]:
			var cfg := WorldConfig.new()
			cfg.world_seed = sd
			cfg.apply_preset(preset)
			var f := HeightField.new()
			f.generate(cfg)
			var sp: Vector2 = f.find_spawn()
			var pr := SummitSecret.pick_pair(f, sp)
			var tel: Dictionary = pr["telescope"]
			var ws: Dictionary = pr["windstone"]
			if ws.is_empty():
				print("INFO Seed %d %s: kein Windstein (kein zulaessiger Gipfel), Fernrohr %s" % [sd, preset, "da" if not tel.is_empty() else "auch nicht"])
				continue
			var dist := Vector2(ws["pos"].x, ws["pos"].z).distance_to(sp)
			var dscope := 1e9
			if not tel.is_empty():
				dscope = Vector2(ws["pos"].x, ws["pos"].z).distance_to(Vector2(tel["pos"].x, tel["pos"].z))
			var all := f.summits(Vegetation.TREE_MAX_H + SummitSecret.WIND_ABOVE_TREE, SummitSecret.SEP, 12)
			var higher_ok := 0   # zulaessige Gipfel, die hoeher sind als der Windstein-Gipfel, aber nicht das Fernrohr
			for a in all:
				if a["h"] > ws["h"] + 0.01 and (tel.is_empty() or a["pos"] != tel["pos"]) and Vector2(a["pos"].x, a["pos"].z).distance_to(sp) >= SummitSecret.WIND_MIN_SPAWN_DIST and (tel.is_empty() or Vector2(a["pos"].x, a["pos"].z).distance_to(Vector2(tel["pos"].x, tel["pos"].z)) >= SummitSecret.WIND_MIN_FROM_SCOPE):
					higher_ok += 1
			print("INFO Seed %d %s: Windstein bei (%.1f, %.1f, %.1f) Hoehe %.1f m, %.0f m vom Start, %.0f m vom Fernrohr (%s)" % [sd, preset, ws["pos"].x, ws["pos"].y, ws["pos"].z, ws["h"], dist, dscope, "bei (%.0f, %.0f) %.1f m" % [tel["pos"].x, tel["pos"].z, tel["h"]] if not tel.is_empty() else "kein Fernrohr"])
			check("Seed %d %s: Windstein >= Baumgrenze + 30, >= 200 m vom Start, >= 300 m vom Fernrohr, naechsthoechster" % [sd, preset], ws["h"] >= Vegetation.TREE_MAX_H + 30.0 and dist >= 200.0 and dscope >= 300.0 and higher_ok == 0 and (tel.is_empty() or ws["h"] <= tel["h"] + 0.01), "h %.1f, hoehere zulaessige %d" % [ws["h"], higher_ok])
	# 2) Szene (Hub-Seed 1337, grosse Welt)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	var ws_node: SummitSecret = w.windstone
	var tel_node: SummitSecret = w.summit
	check("genau ein Windstein, ein Fernrohr, verschiedene Gipfel", ws_node != null and not ws_node.site.is_empty() and ws_node.visible and tel_node.site["pos"] != ws_node.site["pos"], "")
	var sp3: Vector3 = ws_node.site["pos"]
	var g: WindGauge = w.wind_gauge
	await frames(3)
	check("ohne Windstein: keine Anzeige", not g.visible and g.strokes == 0 and WindGauge.glide_factor(w.inventory) == 1.0, "")
	check("Aufnahme bei 3,0 m scheitert", not ws_node.try_pick(sp3 + Vector3(3.0, 0, 0)) and w.inventory.count(SummitSecret.WIND_ITEM) == 0, "")
	check("Aufnahme bei 2,4 m gelingt", ws_node.try_pick(sp3 + Vector3(2.4, 0, 0)) and w.inventory.count(SummitSecret.WIND_ITEM) == 1 and not ws_node.visible, "")
	check("Fernrohr-Aufnahme am Windstein-Gipfel geht nicht (anderer Ort)", not tel_node.try_pick(sp3), "")
	await frames(3)
	check("mit Windstein: Anzeige da", g.visible and g.strokes >= 1, "Striche %d" % g.strokes)
	# Staerke 1..3 aus der Windstaerke (Zeit steht, damit der erzwungene Wind gilt)
	w.time_of_day.hours_per_second = 0.0
	var res := []
	for v in [0.1, 0.5, 0.9]:
		w.weather.force_wind(v)
		await frames(3)
		res.append(g.strokes)
	check("Staerke: Wind 0,1 / 0,5 / 0,9 -> 1 / 2 / 3 Striche", res == [1, 2, 3], str(res))
	# Pfeil dreht mit dem Blick: Differenz der Pfeilwinkel == Differenz der Blickwinkel
	w.player.yaw = 0.0
	await frames(3)
	var a0: float = g.arrow_angle
	w.player.yaw = 0.7
	await frames(3)
	var a1: float = g.arrow_angle
	var wd := Weather.CLOUD_DIR.normalized()
	var want_world := atan2(wd.x, -wd.y)
	print("METRIC pfeil_vorwaerts_bei_yaw0_rad %.3f windrichtung_welt_rad %.3f nach_yaw_0.7_rad %.3f" % [a0, want_world, a1])
	check("Pfeil: Windrichtung relativ zum Blick (Yaw 0: %.2f rad, Yaw 0,7: %.2f rad)" % [a0, a1], absf(wrapf(a0 - want_world, -PI, PI)) < 0.01 and absf(wrapf(a1 - a0 - 0.7, -PI, PI)) < 0.01, "")
	# Gleitfaktor
	check("Gleitfaktor mit Windstein 1,5 (ohne 1,0)", is_equal_approx(WindGauge.glide_factor(w.inventory), 1.5), str(WindGauge.glide_factor(w.inventory)))
	# Spielstand-Rundlauf
	var d := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats)
	check("Spielstand enthaelt windstein", int((d["inventory"] as Dictionary).get("windstein", 0)) == 1, str(d["inventory"]))
	w.inventory.items.clear()
	var back := Savegame.parse(Savegame.to_text(d))
	var err := Savegame.apply(back["data"], w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats)
	check("nach Laden: Windstein im Inventar, Gleitfaktor 1,5", err == "" and w.inventory.count(SummitSecret.WIND_ITEM) == 1 and WindGauge.glide_factor(w.inventory) == 1.5, err)
	quit(1 if fails > 0 else 0)
