extends SceneTree

## T198: Plaene auf die ersten zwei Inseln verteilt (kleine Welt, Seed 1337). Soll aus Funde.SEGMENT: (0,0) Verwitterter Plan, Alte Werkzeugkiste (Ruinen),
## Verwitterte Karte (Turm), Bernsteinherz (Plateau); (1,0) nur der Zimmermannsplan (Werkstatt). In der Heimat keine Werkstatt-Ruine und keine Rauchfahne mehr.
## Gegenprobe Sackgasse: Ruderboot am Heimatstrand baubar, Segel daran, 1,5 km Ueberfahrt in 166,7 s +-10. Quest-Hinweis zeigt (Heimat leer) in die neue
## Richtung, Distanz +-5 m gegen die echte Lage in (1,0). Rauch steht in (1,0). Bestands-Spielstand mit drei Plaenen (inkl. Zimmermannsplan) laedt
## unveraendert, die Werkstatt in (1,0) zeigt ihm kein zweites Fundstueck.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func new_world(save := {}) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		ww.pending_save = save
	root.add_child(ww)
	if not await ToolGuard.await_world(self, ww):
		return null
	ww.player.set_physics_process(false)
	ww.time_of_day.hours_per_second = 0.0
	ww._autosave_t = -1e12
	return ww

## Fundstellen des aktuellen Segments: [[Typ, Fundstueck, id]].
func fund_sites() -> Array:
	var out := []
	for s in w.ruins.all_sites():
		if s["fund"] != &"":
			out.append([str(s.get("kind", &"ruin")), str(s["fund"]), str(s["id"])])
	return out

func kinds() -> Array:
	return w.ruins.landmarks.map(func(s): return str(s["kind"]))

func want(seg: String) -> Array:
	var out := []
	for f in Funde.ALL:
		if Funde.segment_of(f["id"]) == seg:
			out.append(str(f["id"]))
	out.sort()
	return out

func got(list: Array) -> Array:
	var out := list.map(func(e): return e[1])
	out.sort()
	return out

func switch_to(ij: Vector2i) -> void:
	w.segments.force_switch(ij)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(5)

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = await new_world()
	if w == null:
		return
	var t0 := Time.get_ticks_msec()
	while w.pois.remote.is_empty() and Time.get_ticks_msec() - t0 < 120000:
		await process_frame
	print("INFO Fundstellen aller Segmente (Hintergrund, %d ms): %s" % [Time.get_ticks_msec() - t0, str(w.pois.remote.map(func(e): return "%s %s %s" % [e["seg"], e["fund"], str((e["pos"] as Vector3).snapped(Vector3.ONE * 0.1))]))])
	# ---------------- (0,0)
	var a := fund_sites()
	print("METRIC (0,0) Fundstellen %d: %s; Landmarken %s; Rauchfahne %s" % [a.size(), str(a), str(kinds()), str(w.smoke != null)])
	check("(0,0): Fundstellen genau nach Tabelle %s" % str(want("0_0")), got(a) == want("0_0"), str(got(a)))
	check("(0,0): kein Zimmermannsplan, keine Werkstatt-Ruine, keine Rauchfahne", not got(a).has("zimmermannsplan") and not kinds().has("workshop") and w.smoke == null, str(kinds()))
	check("(0,0): Turm mit der Verwitterten Karte weiterhin da", a.any(func(e): return e[0] == "tower" and e[1] == "verwitterte_karte"), "")
	# ---------------- Boot und Segel am Heimatstrand
	var f: HeightField = w.terrain
	var boats: Boats = w.boats
	var b: Builder = w.builder
	var sp: Vector2 = f.find_spawn()
	var shore := Vector2.INF
	var dir := Vector2.ZERO
	var r := 0.0
	while r < 900.0 and shore == Vector2.INF:
		for k in 64:
			var q := sp + Vector2.from_angle(TAU * k / 64.0) * r
			if boats.depth_at(q.x, q.y) > -1.0 or boats.depth_at(q.x, q.y) < -3.0 or f.height_at(q.x, q.y) < f.water_level + 1.0:
				continue
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				if boats.depth_at(q.x + d.x * 4.0, q.y + d.y * 4.0) > 1.0 and boats.depth_at(q.x + d.x * 24.0, q.y + d.y * 24.0) > 2.0 and boats.depth_at(q.x + d.x * 60.0, q.y + d.y * 60.0) > 2.0:
					shore = q
					dir = d
					break
			if shore != Vector2.INF:
				break
		r += 4.0
	w.inventory.base_cap = 200
	w.inventory.items = {&"wood": 40, &"fiber": 20}
	w.pois.funde[&"verwitterte_karte"] = true   # Turm der Heimat geleert (die Karte liegt zu Hause)
	w.player.place_at(shore.x - dir.x * 2.0, shore.y - dir.y * 2.0)
	var uid: int = b.place(&"boat", Vector3(shore.x, f.height_at(shore.x, shore.y), shore.y), 0)
	print("METRIC Heimatstrand bei %s (Richtung %s): Boot uid %d (%s)" % [str(shore.snapped(Vector2.ONE)), str(dir), uid, b.message])
	check("Ruderboot am Heimatstrand baubar (Verwitterte Karte aus dem Heimat-Turm)", uid > 0 and boats.by_uid(uid).size() > 0, b.message)
	var bp: Vector3 = boats.by_uid(uid).get("pos", Vector3.ZERO)
	w.player.place_at(bp.x - dir.x * 1.5, bp.z - dir.y * 1.5)
	var picked: bool = boats.pick_up()
	var why: String = boats.rig_sail(w.inventory)
	w.player.yaw = atan2(-dir.x, -dir.y)
	w.player.rotation.y = w.player.yaw
	var put: bool = boats.place_carried()
	var sail: bool = boats.has_sail(uid)
	check("Segel am Heimatstrand gesetzt (3 Faser, 2 Holz, kein Plan)", picked and why == "" and put and sail, "%s %s" % [why, str(put)])
	# Ueberfahrt: 1,5 km Fahrstrecke, Zeit in Schritten zu 1/60 s (an Land: um 30 Grad drehen)
	# Ueberfahrt auf offener See zwischen Heimat und (1,0): erste Stelle ostwaerts mit 1,6 km freiem Wasser geradeaus (am Heimatstrand selbst
	# gibt es nur kurze freie Strecken, das Boot stiesse dauernd an Land und die Zeit waere die der Hindernisse, nicht die der Fahrt)
	var heading := Vector2(1, 0)
	var start := Vector3.INF
	for zz in range(-800, 801, 40):
		var xx := 0.0
		while xx < w.segments.spacing and start == Vector3.INF:
			var run := 0.0
			while run < 1600.0 and boats.in_water(xx + run, zz):
				run += 5.0
			if run >= 1600.0:
				start = Vector3(xx, f.water_level, zz)
			xx += 25.0
		if start != Vector3.INF:
			break
	boats.by_uid(uid)["pos"] = start
	print("INFO Ueberfahrt ab %s ostwaerts (1,6 km freies Wasser)" % str(start.snapped(Vector3.ONE)))
	var path := 0.0
	var steps := 0
	var turns := 0
	var p: Vector3 = boats.by_uid(uid)["pos"]
	while path < 1500.0 and steps < 60 * 400:
		var q: Vector3 = boats.row(uid, heading, 1.0 / 60.0)
		var dd := Vector2(q.x - p.x, q.z - p.z).length()
		if dd < 1e-4:
			heading = heading.rotated(PI / 6.0)
			turns += 1
		path += dd
		p = q
		steps += 1
	var t_cross := steps / 60.0
	print("METRIC Ueberfahrt: %.0f m in %.1f s (Segel %s, %d Richtungswechsel an Land)" % [path, t_cross, str(sail), turns])
	check("Gegenprobe: Ueberfahrt 1,5 km moeglich in 166,7 s +-10", path >= 1500.0 and absf(t_cross - 166.7) <= 10.0, "%.1f s" % t_cross)
	boats.remove(uid)
	# ---------------- Quest-Hinweis: Heimat leer -> neue Richtung
	w.player.place_at(sp.x, sp.y)
	for s in w.ruins.all_sites():
		w.pois.discovered_ids[s["id"]] = true
	var hint: Dictionary = w.pois.hint_from(w.player.global_position)
	var ws_remote := {}
	for e in w.pois.remote:
		if e["fund"] == &"zimmermannsplan":
			ws_remote = e
	var player_glob: Vector2 = w.segments.to_global(Vector2(w.player.global_position.x, w.player.global_position.z))
	print("METRIC Hinweis aus der Heimat: %s" % str(hint))
	# ---------------- (1,0)
	await switch_to(Vector2i(1, 0))
	var bsites := fund_sites()
	var ws: Dictionary = SmokePlume.workshop_of(w.ruins)
	print("METRIC (1,0) Fundstellen %d: %s; Landmarken %s; Rauchfahne %s bei %s (Werkstatt %s)" % [bsites.size(), str(bsites), str(kinds()), str(w.smoke != null), str(w.smoke.position if w.smoke != null else "-"), str(ws.get("pos", "-"))])
	check("(1,0): Zimmermannsplan (Werkstatt) und Steinmetz-Plan (zweite Truhe, T210) %s" % str(want("1_0")), got(bsites) == want("1_0") and bsites.size() == 2 and bsites.any(func(e): return e[0] == "workshop" and e[1] == "zimmermannsplan") and bsites.any(func(e): return e[0] == "workshop_chest" and e[1] == "steinmetzplan"), str(bsites))
	check("Rauch steht in (1,0) an der Werkstatt", w.smoke != null and not ws.is_empty() and w.smoke.position.distance_to(ws["pos"]) < 0.01, "")
	var true_glob: Vector2 = w.segments.to_global(Vector2(ws["pos"].x, ws["pos"].z)) if not ws.is_empty() else Vector2.INF
	var true_d := true_glob.distance_to(player_glob)
	var remote_ok: bool = not ws_remote.is_empty() and (ws_remote["pos"] as Vector3).distance_to(ws.get("pos", Vector3.INF)) < 0.01
	print("METRIC Hinweis: %s m nach %s (Segment %s); echte Entfernung zur Werkstatt in (1,0) %.1f m; vorberechnete Lage = echte Lage %s" % [str(hint.get("dist", -1)), str(hint.get("dir", "-")), str(hint.get("seg", "-")), true_d, str(remote_ok)])
	check("Quest-Hinweis zeigt in die neue Richtung (Werkstatt in (1,0)), Distanz +-5 m", str(hint.get("seg", "")) == "1_0" and absf(float(hint.get("dist", 0.0)) - true_d) <= 5.0 and str(hint.get("dir", "")) == Pois.compass(true_glob - player_glob) and remote_ok, "%.1f / %.1f m" % [float(hint.get("dist", 0.0)), true_d])
	w.queue_free()
	await frames(5)
	# ---------------- Bestands-Spielstand mit drei Plaenen
	w = await new_world()
	var save: Dictionary = w.save_dict()
	save["funde"] = ["verwitterter_plan", "alte_werkzeugkiste", "zimmermannsplan"]
	var text := Savegame.to_text(save)
	w.queue_free()
	await frames(5)
	var parsed: Dictionary = Savegame.parse(text)
	w = await new_world(parsed["data"])
	var fl: Array = w.pois.funde.keys().map(func(k): return str(k))
	fl.sort()
	var ctx := {"funde": w.pois.funde}
	var unlocked := 0
	var unl_want := 0
	for rr in Recipes.list():
		var u: Dictionary = rr.get("unlock", {})
		if StringName(u.get("art", &"")) == &"fundstueck" and save["funde"].has(str(u.get("id", ""))):
			unl_want += 1
			if Unlocks.check(rr, ctx)["ok"]:
				unlocked += 1
	print("METRIC Bestand: Funde nach dem Laden %s; freigeschaltete Rezepte %d von %d" % [str(fl), unlocked, unl_want])
	check("Bestands-Spielstand mit drei Plaenen laedt unveraendert (Funde und Freischaltung)", fl == ["alte_werkzeugkiste", "verwitterter_plan", "zimmermannsplan"] and unlocked == unl_want and unl_want > 0, str(fl))
	await switch_to(Vector2i(1, 0))
	var ws_id: StringName = SmokePlume.workshop_of(w.ruins).get("id", &"")
	check("Bestand: die Werkstatt in (1,0) zeigt kein zweites Fundstueck (Plan schon im Besitz)", ws_id != &"" and w.pois.is_looted(ws_id), str(ws_id))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
