extends SceneTree

## T151: Ruinenwaechter. Lage (zwei je Fundstelle, keiner an der Tutorial-Ruine), vor dem Nehmen 60 s daneben 0 Angriffe, nach dem Nehmen Angriff mit 2 Schaden,
## Takt 2,5 s je Waechter (10 s gemessen), kein Doppelangriff (zwei Waechter nie in derselben Sekunde), 45 m / 20 s -> reglos am Posten (Gegenprobe 15 s),
## Fundstueck nur einmal, Waechter bleibt am POI, Spielstand (genommen -> wach), Render 102. Zeit laeuft in festen Schritten von Hand.
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
const DT := 1.0 / 60.0
var t := 0.0   ## Uhr der Pruefung (Mitglied: Lambdas sehen so den aktuellen Wert, lokale Variablen wuerden beim Anlegen kopiert)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func top_up() -> void:
	w.vitals.hearts = Vitals.MAX_HEARTS
	w.vitals.invuln = 0.0

func world_with(save: Dictionary) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337"])
	if not save.is_empty():
		ww.pending_save = save
	root.add_child(ww)
	return ww

func freeze(ww: Node) -> void:
	ww.set_process(false)
	ww.player.set_physics_process(false)
	ww.time_of_day.hours_per_second = 0.0
	ww.wildlife.set_process(false)
	ww.creatures.set_process(false)
	ww.hand.set_process(false)

func gpos(i: int) -> Vector2:
	return Vector2(cs.list[i]["pos"].x, cs.list[i]["pos"].z)

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = world_with({})
	if not await ToolGuard.await_world(self, w):
		return
	freeze(w)
	cs = w.creatures
	f = w.terrain
	cs.night = 1.0

	# --- Lage ---
	var fund_sites := []
	var tut: Dictionary = {}
	for s in w.ruins.all_sites():
		if s.get("tutorial", false):
			tut = s
		elif s["fund"] != &"" and s.get("kind", &"") != &"plateau":   # T159: das Plateau hat absichtlich keine Waechter (eigene Pruefung in amber_check)
			fund_sites.append(s)
	var per_site := []
	var all_ok := true
	for s in fund_sites:
		var g := cs.guards_of(s["id"])
		per_site.append("%s:%d" % [s["id"], g.size()])
		all_ok = all_ok and g.size() == 2
	check("T151 zwei Waechter an jeder Ruine mit Fundstueck", fund_sites.size() >= 1 and all_ok, str(per_site))
	var near_tut := 0
	for i in cs.list.size():
		if Creatures.is_guard(cs.list[i]) and Vector2(cs.list[i]["home"].x - tut["pos"].x, cs.list[i]["home"].z - tut["pos"].z).length() < 60.0:
			near_tut += 1
	check("T151 Entscheid: kein Waechter an der Tutorial-Ruine (60 m)", cs.guards_of(tut["id"]).is_empty() and near_tut == 0, "%s, %d Waechter in 60 m" % [tut["id"], near_tut])
	var site: Dictionary = fund_sites[0]
	var sid: StringName = site["id"]
	var gi := cs.guards_of(sid)
	var relic: Vector3 = site["relic"]
	var rel := Vector2(relic.x, relic.z)
	print("INFO Waechter %s an %s (Fund %s), Posten %s / %s, Sockel %s" % [str(gi), sid, site["fund"], str(gpos(gi[0])), str(gpos(gi[1])), str(rel)])
	check("T151 Leben 14, Zustand vor dem Nehmen 'dormant'", cs.list[gi[0]]["hp"] == 14 and cs.list[gi[0]]["state"] == &"dormant" and cs.list[gi[1]]["state"] == &"dormant", "")

	# Angriffe zaehlen (nur Waechter)
	var starts := []    # [zeit, i]
	var strikes := []   # [zeit, i, hurt]
	t = 0.0
	cs.attack_started.connect(func(i):
		if Creatures.is_guard(cs.list[i]):
			starts.append([t, i]))
	cs.attack_struck.connect(func(i, hurt):
		if Creatures.is_guard(cs.list[i]):
			strikes.append([t, i, hurt]))

	# --- vor dem Nehmen: 60 s daneben stehen, dann vorbeilaufen ---
	var post0 := [gpos(gi[0]), gpos(gi[1])]
	var stand := rel   # am Sockel, also zwischen beiden (je 2,5 m)
	while t < 60.0:
		top_up()
		cs.advance(DT, ground(stand), [])
		t += DT
	var walk_t := 0.0
	while walk_t < 10.0:   # quer an der Ruine vorbei
		top_up()
		cs.advance(DT, ground(rel + Vector2(-15.0 + walk_t * 3.0, 3.0)), [])
		t += DT
		walk_t += DT
	var moved_pre := maxf(gpos(gi[0]).distance_to(post0[0]), gpos(gi[1]).distance_to(post0[1]))
	print("METRIC vor_dem_nehmen angriffe %d schlaege %d in %.0f s, bewegt %.3f m" % [starts.size(), strikes.size(), t, moved_pre])
	check("T151 vor dem Nehmen: 60 s daneben + Vorbeilaufen -> 0 Angriffe", starts.is_empty() and strikes.is_empty(), "%d Angriffe in %.0f s" % [starts.size(), t])
	check("T151 vor dem Nehmen: reglos (bewegt < 0,01 m, Zustand dormant)", moved_pre < 0.01 and cs.list[gi[0]]["state"] == &"dormant", "%.3f m" % moved_pre)

	# --- Nehmen ---
	w.player.place_at(relic.x, relic.z)
	w.player.position.y = relic.y
	var got: StringName = w.pois.try_loot(w.player.position)
	check("T151 Fundstueck genommen", got == sid, str(got))
	check("T151 nach dem Nehmen wach (idle)", cs.list[gi[0]]["state"] == &"idle" and cs.list[gi[1]]["state"] == &"idle", "%s / %s" % [cs.list[gi[0]]["state"], cs.list[gi[1]]["state"]])
	# erster Schlag: Schaden 2
	starts.clear()
	strikes.clear()
	t = 0.0
	w.vitals.hearts = Vitals.MAX_HEARTS
	w.vitals.invuln = 0.0
	var first_hearts := -1
	while t < 5.0 and strikes.is_empty():
		cs.advance(DT, ground(stand), [])
		t += DT
	if not strikes.is_empty():
		first_hearts = w.vitals.hearts
	print("METRIC erster_schlag nach %.2f s, getroffen %s, Herzen 3 -> %d" % [t, str(strikes[0][2]) if strikes.size() > 0 else "-", first_hearts])
	check("T151 nach dem Nehmen: greift an, Schaden 2 je Treffer (Herzen 3 -> 1)", strikes.size() == 1 and strikes[0][2] and first_hearts == 1, "%d Herzen" % first_hearts)

	# --- Takt ueber 10 s, beide Waechter ---
	starts.clear()
	strikes.clear()
	t = 0.0
	while t < 10.0 + 1e-6:
		top_up()
		cs.advance(DT, ground(stand), [])
		t += DT
	var per := {gi[0]: [], gi[1]: []}
	for s in strikes:
		per[s[1]].append(s[0])
	var gaps := []
	for k in per.keys():
		for j in range(1, per[k].size()):
			gaps.append(per[k][j] - per[k][j - 1])
	var gmin := 99.0
	var gmax := 0.0
	for g in gaps:
		gmin = minf(gmin, g)
		gmax = maxf(gmax, g)
	print("METRIC takt schlaege %d in 10 s, je Waechter %s, Abstaende %s" % [strikes.size(), str(per.values().map(func(a): return a.map(func(v): return snappedf(v, 0.01)))), str(gaps.map(func(v): return snappedf(v, 0.01)))])
	check("T151 Takt je Waechter 2,5 s +-0,2 (10 s gemessen)", gaps.size() >= 4 and gmin >= 2.3 and gmax <= 2.7, "min %.2f max %.2f s, %d Abstaende" % [gmin, gmax, gaps.size()])
	var all_hurt := strikes.all(func(s): return s[2])
	check("T151 jeder Schlag am Sockel trifft (Kegel 3 m)", strikes.size() >= 6 and all_hurt, "%d Schlaege" % strikes.size())
	# kein Doppelangriff: Schlaege verschiedener Waechter nie in derselben Sekunde
	var ts := strikes.duplicate()
	ts.sort_custom(func(a, b): return a[0] < b[0])
	var cross := 99.0
	for j in range(1, ts.size()):
		if ts[j][1] != ts[j - 1][1]:
			cross = minf(cross, ts[j][0] - ts[j - 1][0])
	print("METRIC doppelangriff kleinster_abstand_zweier_waechter %.2f s" % cross)
	check("T151 kein Doppelangriff: zwei Waechter schlagen nie in derselben Sekunde (Abstand >= 1,0 s)", cross >= 1.0 and cross < 99.0, "%.2f s" % cross)
	# Gegenprobe zur Pruefung: ohne den Gruppenabstand schlagen beide zugleich
	var gap_saved: float = cs.guard_groups[sid]["next_atk"]
	for k in gi:
		cs.list[k]["cd"] = 0.0
		cs.list[k]["atk"] = &""
	cs.guard_groups[sid]["next_atk"] = 0.0
	starts.clear()
	cs.clock = 1000.0
	# beide duerfen sofort: der erste setzt next_atk, der zweite muss warten
	cs.advance(DT, ground(stand), [])
	check("Gegenprobe: zwei bereite Waechter im selben Bild -> nur einer holt aus", starts.size() == 1, "%d Ausholbewegungen" % starts.size())

	# --- verlassen: 45 m, 20 s -> reglos ---
	var out := rel
	var best := -1.0
	for a in 16:   # begehbarer Punkt in 45 m
		var c := rel + Vector2(cos(a * TAU / 16.0), sin(a * TAU / 16.0)) * 45.0
		if f.above_water_at(c.x, c.y) > 1.0:
			out = c
			best = a
			break
	check("T151 Punkt in 45 m gefunden", best >= 0.0, str(out))
	t = 0.0
	var t_return := -1.0
	var t_idle := -1.0
	var t_out := -1.0
	var lured := 0.0
	while t < 60.0 and t_idle < 0.0:   # Spieler zieht mit 3 m/s ab (die Waechter folgen ihm), bis 45 m
		top_up()
		var pp := stand.lerp(out, minf(t / 15.0, 1.0))
		cs.advance(DT, ground(pp), [])
		t += DT
		if t_out < 0.0 and pp.distance_to(rel) > Creatures.G_AGGRO_R:
			t_out = t
			lured = maxf(gpos(gi[0]).distance_to(post0[0]), gpos(gi[1]).distance_to(post0[1]))
		if t_return < 0.0 and cs.list[gi[0]]["state"] != &"chase":   # return, oder direkt idle, wenn er schon am Posten steht
			t_return = t
		if t_return >= 0.0 and cs.list[gi[0]]["state"] == &"idle" and cs.list[gi[1]]["state"] == &"idle":
			t_idle = t
	var at_post := maxf(gpos(gi[0]).distance_to(post0[0]), gpos(gi[1]).distance_to(post0[1]))
	print("METRIC verlassen umkreis_verlassen %.2f s, waechter_vom_posten_weg %.1f m, rueckzug %.2f s danach, reglos_am_posten %.2f s danach, abstand zum posten %.2f m" % [t_out, lured, t_return - t_out, t_idle - t_out, at_post])
	check("T151 Waechter folgen dem Spieler (vom Posten weg gelockt)", lured > 5.0, "%.1f m" % lured)
	check("T151/T254 Spieler auf 45 m: Verfolgung endet <= 2 s nach Verlassen des 40-m-Umkreises (T254 ersetzt die 20 s Warten)", t_return >= t_out and t_return - t_out <= 2.0, "%.2f s" % (t_return - t_out))
	check("T151 danach wieder reglos am Posten (idle, Abstand < 0,6 m)", t_idle > 0.0 and at_post < 0.6, "%.2f m" % at_post)
	var p_idle := [gpos(gi[0]), gpos(gi[1])]
	starts.clear()
	t = 0.0
	while t < 10.0:
		cs.advance(DT, ground(out), [])
		t += DT
	var drift := maxf(gpos(gi[0]).distance_to(p_idle[0]), gpos(gi[1]).distance_to(p_idle[1]))
	check("T151 reglos: 10 s keine Bewegung, kein Angriff", drift < 0.01 and starts.is_empty(), "%.3f m" % drift)
	# wieder hinein: greift wieder an (wach bleibt wach)
	t = 0.0
	strikes.clear()
	while t < 12.0 and strikes.is_empty():
		top_up()
		cs.advance(DT, ground(stand), [])
		t += DT
	check("T151 zurueck im Umkreis: greift wieder an", not strikes.is_empty(), "nach %.1f s" % t)
	# Gegenprobe (T254): 15 s draussen -> Heimweg hat begonnen; zurueck im Umkreis -> Verfolgung sofort wieder (Aggro der Gruppe laeuft G_LEAVE_S weiter)
	t = 0.0
	var ret15 := false
	while t < 15.0:
		top_up()
		cs.advance(DT, ground(out), [])
		t += DT
		ret15 = ret15 or cs.list[gi[0]]["state"] == &"return" or cs.list[gi[0]]["state"] == &"idle"
	t = 0.0
	while t < 1.0:
		top_up()
		cs.advance(DT, ground(stand), [])
		t += DT
	check("Gegenprobe (T254): 15 s draussen -> heim, dann zurueck im Umkreis -> nach 1 s wieder Verfolgung", ret15 and cs.list[gi[0]]["state"] == &"chase", str(cs.list[gi[0]]["state"]))

	# --- Fundstueck nur einmal, Waechter bleibt am POI ---
	var got2: StringName = w.pois.try_loot(Vector3(relic.x, relic.y, relic.z))
	var stay := true
	for k in gi:
		stay = stay and cs.list[k]["state"] != &"dead" and gpos(k).distance_to(rel) <= Creatures.G_AGGRO_R + 0.5
	check("T151 Fundstueck nur einmal (zweites Nehmen: nichts)", got2 == &"", str(got2))
	check("T151 Waechter bleibt nach dem Nehmen am POI (nicht verschwunden, im Umkreis)", stay and cs.guards_of(sid).size() == 2, "")

	# --- Hieb vor dem Nehmen weckt (andere Ruine), Licht ---
	if fund_sites.size() >= 2:
		var s2: Dictionary = fund_sites[1]
		var g2 := cs.guards_of(s2["id"])
		cs.hit(g2[0], 2, ground(gpos(g2[0]) + Vector2(1.5, 0)))
		check("T151 Hieb vor dem Nehmen weckt beide Waechter dieser Ruine (Auslegung)", cs.guard_groups[s2["id"]]["aggro"] and cs.list[g2[1]]["state"] != &"dormant", "%s" % cs.list[g2[1]]["state"])

	# --- Spielstand: genommen -> wach; nicht genommen -> schlaeft ---
	var d := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	w.queue_free()
	await process_frame
	var w2 := world_with(d)
	if not await ToolGuard.await_world(self, w2):
		return
	freeze(w2)
	var c2: Creatures = w2.creatures
	var gl := c2.guards_of(sid)
	var other_dormant := true
	for s in fund_sites:
		if s["id"] != sid and (fund_sites.size() < 2 or s["id"] != fund_sites[1]["id"]):
			for k in c2.guards_of(s["id"]):
				other_dormant = other_dormant and c2.list[k]["state"] == &"dormant"
	check("T151 Spielstand: Fundstueck genommen -> Waechter nach dem Laden wach", gl.size() == 2 and c2.list[gl[0]]["state"] != &"dormant" and c2.list[gl[1]]["state"] != &"dormant" and c2.guard_groups[sid]["awake"], "%s / %s (Spieler steht am Sockel)" % [c2.list[gl[0]]["state"], c2.list[gl[1]]["state"]])
	check("T151 Spielstand: an Ruinen ohne Nehmen schlafen sie weiter (Gegenprobe)", other_dormant, "")
	check("T151 Hub-Export traegt Art, Ruine und Wachzustand", _export_ok(c2, sid), "")

	# --- Render 102: beide Waechter, einer holt aus ---
	w = w2
	cs = c2
	f = w2.terrain
	w2.time_of_day.hour = 16.0
	cs.night = 0.0
	w2._hud_layer.visible = false
	var a0 := gpos(gl[0])
	var a1 := gpos(gl[1])
	var mid := (a0 + a1) * 0.5
	var away := (mid - Vector2(site["pos"].x, site["pos"].z)).normalized()
	if away.length() < 0.5:
		away = Vector2(1, 0)
	var cam := mid + away * 7.5
	w2.player.place_at(cam.x, cam.y)
	var look := mid - cam
	w2.player.yaw = atan2(-look.x, -look.y)
	w2.player.rotation.y = w2.player.yaw
	w2.player.pitch = -0.08
	w2.player.camera.rotation.x = w2.player.pitch
	for k in gl:
		c2.list[k]["yaw"] = atan2(cam.y - c2.list[k]["pos"].z, cam.x - c2.list[k]["pos"].x)
	c2.list[gl[0]]["state"] = &"chase"
	c2.list[gl[0]]["atk"] = &"windup"
	c2.list[gl[0]]["at"] = Creatures.G_WINDUP_S * 0.9
	c2._sync()
	await frames(8)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://renders/102_ruinenwaechter.png"))
	print("INFO Render renders/102_ruinenwaechter.png")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func _export_ok(c: Creatures, sid: StringName) -> bool:
	var ex := c.export_for_hub()
	var k := c.guards_of(sid)[0]
	var e: Dictionary = ex[k]
	return e.get("kind") == "guard" and e.get("site") == str(sid) and e.get("awake") == true and str(e["grid"]).length() == Creatures.GRID_NG * Creatures.GRID_NG
