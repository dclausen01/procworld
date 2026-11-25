extends SceneTree

## T130: Pony-Herden und Zutraulichkeit (ohne Bild, Welt klein, Seed 1337). Aufruf ueber tools/pony_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 220.0)
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	var po: Ponies = w.ponies
	var f: HeightField = w.terrain
	var sp: Vector2 = f.find_spawn()
	w.player.set_physics_process(false)
	po.set_process(false)
	# --- Lebensraum und Verteilung ---
	print("INFO %d Herden, %d Ponys" % [po.herds.size(), po.list.size()])
	check("2-4 Herden in der 1,1-km-Welt", po.herds.size() >= 2 and po.herds.size() <= 4, "%d Herden" % po.herds.size())
	var sizes_ok := true
	var sizes := []
	for hd in po.herds:
		sizes.append(hd["count"])
		sizes_ok = sizes_ok and hd["count"] >= 3 and hd["count"] <= 6
	check("3-6 Ponys je Herde", sizes_ok, str(sizes))
	var sep_ok := true
	var min_sep := 1e9
	for i in po.herds.size():
		for j in range(i + 1, po.herds.size()):
			var d := Vector2(po.herds[i]["home"].x - po.herds[j]["home"].x, po.herds[i]["home"].z - po.herds[j]["home"].z).length()
			min_sep = minf(min_sep, d)
	check("Herden mindestens 150 m auseinander", po.herds.size() < 2 or min_sep >= 150.0, "kleinster Abstand %.0f m" % min_sep)
	var hab_ok := true
	var rep := []
	for hd in po.herds:
		var h: Vector3 = hd["home"]
		var d_ruin := 1e9
		for s in w.ruins.all_sites():
			d_ruin = minf(d_ruin, Vector2(h.x - s["pos"].x, h.z - s["pos"].z).length())
		var d_spawn := Vector2(h.x - sp.x, h.z - sp.y).length()
		var slope := rad_to_deg(atan(po._slope(h.x, h.z)))
		var ok: bool = d_ruin >= 40.0 and d_spawn >= 120.0 and slope < 12.0 and f.above_water_at(h.x, h.z) > 0.0 and h.y < Vegetation.TREE_MAX_H
		hab_ok = hab_ok and ok
		rep.append("(%.0f, %.0f) Ruine %.0f m, Start %.0f m, Hang %.1f Grad, Hoehe %.0f m" % [h.x, h.z, d_ruin, d_spawn, slope, h.y])
	check("Lebensraum: >= 40 m von Ruinen, >= 120 m vom Start, Hang < 12 Grad, ueber Wasser, unter der Baumgrenze", hab_ok, "; ".join(rep))
	# --- deterministisch ---
	var first_pos: Vector3 = po.list[0]["pos"]
	po.generate(1337, sp)
	check("deterministisch aus dem Seed (gleiche erste Position)", po.list[0]["pos"].distance_to(first_pos) < 0.001, "")
	# --- T169: Zutraulichkeit 0,30 -> 0,60 in 15 s ruhiger Naehe, dann dauerhaft zahm ---
	var p0: Dictionary = po.list[0]
	p0["trust"] = Ponies.TRUST_START
	p0["tame"] = false
	var sim_t := 0.0
	var t60 := -1.0
	while sim_t < 20.0:
		var pp: Vector3 = p0["pos"]
		po.advance(0.1, Vector3(pp.x + 3.0, pp.y, pp.z), 0.5)   # ruhig, 3 m neben dem Pony (Tempo 0,5 m/s)
		sim_t += 0.1
		if t60 < 0.0 and float(p0["trust"]) >= 0.60 - 1e-6:
			t60 = sim_t
	print("METRIC zutraulichkeit 0,30 -> 0,60 nach %.1f s (vorher 120 s), zahm %s" % [t60, str(p0["tame"])])
	check("T169 0,30 -> 0,60 in 15 s +-2 ruhiger Naehe, danach zahm", absf(t60 - 15.0) <= 2.0 and bool(p0["tame"]), "%.1f s" % t60)
	var more := 0.0
	while more < 60.0:
		var pp2: Vector3 = p0["pos"]
		po.advance(0.1, Vector3(pp2.x + 3.0, pp2.y, pp2.z), 0.5)
		more += 0.1
	check("ohne Fuettern hoechstens 0,65", absf(float(p0["trust"]) - 0.65) < 0.001, "%.3f" % p0["trust"])
	# --- zahm: 5 s Sprint in 4 m -> bleibt; Gegenprobe nicht zahm -> faellt ---
	var before: float = p0["trust"]
	var pp3: Vector3 = p0["pos"]
	var steps := 0
	var fled_tame := false
	while steps < 50:
		po.advance(0.1, Vector3(pp3.x + 4.0, pp3.y, pp3.z), 9.0)   # Sprint (9 m/s) in 4 m
		fled_tame = fled_tame or p0["state"] == &"flee"
		steps += 1
	print("METRIC zahm 5 s Sprint in 4 m: %.3f -> %.3f, Zustand %s, geflohen %s" % [before, p0["trust"], str(p0["state"]), str(fled_tame)])
	check("T169 zahm: 5 s Sprint in 4 m -> Zutraulichkeit bleibt, keine Flucht, bleibt zahm", absf(float(p0["trust"]) - before) < 1e-6 and not fled_tame and bool(p0["tame"]), "%.3f" % p0["trust"])
	var pg: Dictionary = po.list[1]
	pg["trust"] = 0.55
	pg["tame"] = false
	var bg: float = pg["trust"]
	var ppg: Vector3 = pg["pos"]
	for k in 10:
		po.advance(0.1, Vector3(ppg.x + 4.0, ppg.y, ppg.z), 9.0)
	print("METRIC nicht zahm 1 s Sprint in 4 m: %.3f -> %.3f" % [bg, pg["trust"]])
	check("Gegenprobe nicht zahm: Sprint in 4 m -> Abfall >= 0,25 wie bisher", bg - float(pg["trust"]) >= 0.25 and not bool(pg["tame"]), "%.3f -> %.3f" % [bg, pg["trust"]])
	# --- zahm: 60 s auf 30 m weg, zurueck -> flieht nicht, nichts verloren ---
	var b2: float = p0["trust"]
	var home0: Vector3 = p0["pos"]
	for k in 600:
		po.advance(0.1, Vector3(home0.x + 30.0, home0.y, home0.z), 1.0)
	var fled_back := false
	var pl := Vector3(home0.x + 30.0, home0.y, home0.z)
	for k in 90:   # zurueck mit 4 m/s bis 1,5 m (30 m: 7,5 s)
		var cur0: Vector3 = p0["pos"]
		var to0 := Vector2(cur0.x - pl.x, cur0.z - pl.z)
		if to0.length() > 1.5:
			pl += Vector3(to0.x, 0, to0.y).normalized() * 0.4
		po.advance(0.1, pl, 4.0)
		fled_back = fled_back or p0["state"] == &"flee"
	var dback := Vector2(p0["pos"].x - pl.x, p0["pos"].z - pl.z).length()
	print("METRIC zahm 60 s auf 30 m, zurueck mit 4 m/s: Zutraulichkeit %.3f -> %.3f, geflohen %s, naechster Abstand %.2f m" % [b2, p0["trust"], str(fled_back), dback])
	check("T169 zahm: 60 s auf 30 m weg und zurueck -> keine Flucht, Zutraulichkeit unveraendert (vorher -0,10/min bis 0)", not fled_back and absf(float(p0["trust"]) - b2) < 1e-6 and dback <= 1.6, "%.3f, %.2f m" % [p0["trust"], dback])
	# --- bei 0,6 laesst es 1,5 m heran, bei 0,3 flieht es ---
	var pa: Dictionary = po.list[1]
	var pb: Dictionary = po.list[min(2, po.list.size() - 1)] if po.list.size() > 2 else po.list[1]
	pa["trust"] = 0.6
	pa["state"] = &"graze"
	var pos_a: Vector3 = pa["pos"]
	var player_pos := Vector3(pos_a.x + 14.0, pos_a.y, pos_a.z)
	var dist_min := 1e9
	for k in 80:   # Spieler geht mit 4 m/s auf das Pony zu bis 1,5 m
		var cur: Vector3 = pa["pos"]
		var to := Vector2(cur.x - player_pos.x, cur.z - player_pos.z)
		var dist := to.length()
		if dist > 1.5:
			player_pos += Vector3(to.x, 0, to.y).normalized() * 0.4
		po.advance(0.1, player_pos, 4.0)
		dist_min = minf(dist_min, Vector2(pa["pos"].x - player_pos.x, pa["pos"].z - player_pos.z).length())
	print("METRIC zutraulich_0.6_naechster_abstand_m %.2f zustand %s" % [dist_min, str(pa["state"])])
	check("Zutraulichkeit 0,6: das Pony bleibt stehen, der Spieler kommt bis ~1,5 m heran", dist_min <= 1.6 and pa["state"] == &"calm" and absf(pa["pos"].x - pos_a.x) < 0.01, "%.2f m, %s" % [dist_min, str(pa["state"])])
	pb = po.list[0] if po.list.size() < 3 else po.list[2]
	pb["trust"] = 0.3
	pb["tame"] = false
	pb["state"] = &"graze"
	var pos_b: Vector3 = pb["pos"]
	var pl_b := Vector3(pos_b.x + 14.0, pos_b.y, pos_b.z)
	var fled := 0.0
	for k in 40:
		var cur2: Vector3 = pb["pos"]
		var to2 := Vector2(cur2.x - pl_b.x, cur2.z - pl_b.z)
		if to2.length() > 8.0:
			pl_b += Vector3(to2.x, 0, to2.y).normalized() * 0.4   # Spieler naehert sich mit 4 m/s bis auf 8 m
		po.advance(0.1, pl_b, 4.0)
		fled = maxf(fled, Vector2(pb["pos"].x - pos_b.x, pb["pos"].z - pos_b.z).length())
	print("METRIC zutraulich_0.3_geflohen_m %.2f zustand %s" % [fled, str(pb["state"])])
	check("Zutraulichkeit 0,3 (nicht zahm): das Pony flieht (Spieler laeuft mit 4 m/s heran)", pb["state"] == &"flee" and fled > 3.0, "geflohen %.2f m, Zustand %s" % [fled, str(pb["state"])])
	# --- Treffer: zahm erschrickt 60 s (Abstand), bleibt zahm; nicht zahm -0,50 ---
	var ph: Dictionary = po.list[0]
	ph["trust"] = 0.65
	ph["tame"] = true
	ph["shy"] = 0.0
	ph["state"] = &"calm"
	var o := Vector3(ph["pos"].x + 1.5, ph["pos"].y + 1.5, ph["pos"].z)
	var dir := (Vector3(ph["pos"].x, ph["pos"].y + 0.8, ph["pos"].z) - o).normalized()
	var hit := po.player_strike(o, dir, 2)
	var ply := Vector3(o.x, ph["pos"].y, o.z)
	var dmin_shy := 1e9
	var shy_end := -1.0
	var tt := 0.0
	while tt < 75.0:
		po.advance(0.1, ply, 0.5)
		tt += 0.1
		if tt > 5.0 and float(ph["shy"]) > 0.0:
			dmin_shy = minf(dmin_shy, Vector2(ph["pos"].x - ply.x, ph["pos"].z - ply.z).length())
		if shy_end < 0.0 and float(ph["shy"]) <= 0.0:
			shy_end = tt
	print("METRIC treffer zahm: Zutraulichkeit %.2f, erschrocken bis %.1f s, Abstand dabei mindestens %.2f m, danach %s, zahm %s" % [ph["trust"], shy_end, dmin_shy, str(ph["state"]), str(ph["tame"])])
	check("T169 Treffer bei zahmem Pony: 60 s Abstand (>= 5 m), danach wieder ruhig, zahm noch da", hit == 0 and absf(shy_end - 60.0) <= 0.5 and dmin_shy >= 5.0 and ph["state"] == &"calm" and bool(ph["tame"]) and absf(float(ph["trust"]) - 0.65) < 1e-6, "%.1f s, %.2f m" % [shy_end, dmin_shy])
	var pn: Dictionary = po.list[1]
	pn["trust"] = 0.55
	pn["tame"] = false
	var on := Vector3(pn["pos"].x + 1.5, pn["pos"].y + 1.5, pn["pos"].z)
	var hit2 := po.player_strike(on, (Vector3(pn["pos"].x, pn["pos"].y + 0.8, pn["pos"].z) - on).normalized(), 2)
	check("Gegenprobe nicht zahm: Treffer -0,50", hit2 == 1 and absf(float(pn["trust"]) - 0.05) < 0.001, "%.3f" % pn["trust"])
	var o_hand := po.player_strike(on, (Vector3(pn["pos"].x, pn["pos"].y + 0.8, pn["pos"].z) - on).normalized(), 0)
	check("leere Hand schlaegt nicht", o_hand == -1 and absf(float(pn["trust"]) - 0.05) < 0.001, "")
	# --- Spielstand: Zutraulichkeit, Futter, zahm, reitbar ---
	po.list[0]["trust"] = 0.42
	po.list[0]["tame"] = true
	po.list[1]["trust"] = 0.77
	po.list[1]["feeds"] = 3
	po.list[1]["rideable"] = true
	var d_save := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, po)
	var txt := Savegame.to_text(d_save)
	po.list[0]["trust"] = 0.0
	po.list[0]["tame"] = false
	po.list[1]["trust"] = 0.0
	po.list[1]["feeds"] = 0
	po.list[1]["rideable"] = false
	var back := Savegame.parse(txt)
	var err := Savegame.apply(back["data"], w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, po)
	check("Spielstand: Zutraulichkeit, Futter, zahm und reitbar je Pony nach dem Laden wieder da", err == "" and absf(float(po.list[0]["trust"]) - 0.42) < 0.001 and bool(po.list[0]["tame"]) and absf(float(po.list[1]["trust"]) - 0.77) < 0.001 and po.list[1]["feeds"] == 3 and bool(po.list[1]["rideable"]), "%.3f / %.3f / %d" % [po.list[0]["trust"], po.list[1]["trust"], po.list[1]["feeds"]])
	# --- grosse Welt: Herdenzahl begrenzt ---
	check("Hub-Export: Raster je Pony (19 x 19) und Zahl <= 64", po.export_for_hub().size() <= 64 and (po.export_for_hub()[0]["grid"] as String).length() == 361, "")
	quit(1 if fails > 0 else 0)
