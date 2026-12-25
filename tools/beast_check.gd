extends SceneTree

## T153: Schattenwolf und Bergriese lokal. Lage (Ringe nach Weltgroesse), Wolf: tags 60 s in 15 m -> 0 Aggro (verborgen, nicht treffbar), nachts Aggro ab 22 m,
## Tempo 5,0, Biss 2, Spur weg 3 s nach tiefem Wasser (Gegenproben flaches Wasser / trocken). Riese: wittert auf 25 m, Tempo 0,8, Vorwarnung 1,5 s (Ring),
## Schlag 3 im 6-m-Radius (Gegenprobe 7 m, Schild hilft nicht), geht durch Wasser, 40 Leben (Axt- und Pfeiltreffer gezaehlt). Renders 104, 105.
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
const DT := 1.0 / 60.0
var t := 0.0
var starts := []
var strikes := []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

func xz(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func top_up() -> void:
	w.vitals.hearts = Vitals.MAX_HEARTS
	w.vitals.invuln = 0.0

func put(i: int, p: Vector2, state: StringName = &"rest") -> void:
	var cr: Dictionary = cs.list[i]
	cr["pos"] = ground(p)
	cr["home"] = cr["pos"]
	cr["state"] = state
	cr["atk"] = &""
	cr["at"] = 0.0
	cr["cd"] = 0.0
	cr["t"] = 5.0
	cr["hp"] = Creatures.max_hp(cr)
	cr["scent"] = -1.0

func depth(p: Vector2) -> float:
	return f.water_surface_at(p.x, p.y) - f.height_at(p.x, p.y)

## Ufer: Landpunkt L (>= 2 m ueber Wasser, eben genug) und Tiefwasserpunkt P (Tiefe >= 2 m) in 9..12 m, dazu ein Flachwasserpunkt S (0,3..0,9 m) in 8..14 m.
func shore() -> Dictionary:
	var half: float = f.config.size_m * 0.5
	var x := -half + 20.0
	while x < half - 20.0:
		var z := -half + 20.0
		while z < half - 20.0:
			if f.above_water_at(x, z) >= 2.0 and Creatures.slope_deg(f, x, z) < 15.0:
				var deep := Vector2.INF
				var shallow := Vector2.INF
				for a in 24:
					for r in [8.0, 10.0, 12.0, 14.0]:
						var q: Vector2 = Vector2(x, z) + Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * r
						var dq := depth(q)
						if deep == Vector2.INF and dq >= 2.0 and r <= 12.0:
							deep = q
						if shallow == Vector2.INF and dq >= 0.3 and dq <= 0.9:
							shallow = q
				if deep != Vector2.INF and shallow != Vector2.INF:
					return {"land": Vector2(x, z), "deep": deep, "shallow": shallow}
			z += 6.0
		x += 6.0
	return {}

## Kamera fuer einen Render: Standpunkt in `dist` m um `target`, dessen Boden der Zielhoehe am naechsten ist (keine Kuppe dazwischen), Blick auf target + aim_h.
func aim_camera(target: Vector2, dist: float, aim_h: float) -> Vector2:
	var best := target + Vector2(dist, 0)
	var best_s := 1e9
	for a in 24:
		var c := target + Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * dist
		if f.above_water_at(c.x, c.y) < 0.5:
			continue
		var worst := 0.0   # hoechster Buckel auf der Sichtlinie ueber der Linie Auge -> Ziel
		var eye := f.height_at(c.x, c.y) + 1.6
		var tgt := f.height_at(target.x, target.y) + aim_h
		for k in range(1, 10):
			var q := c.lerp(target, k / 10.0)
			worst = maxf(worst, f.height_at(q.x, q.y) - lerpf(eye, tgt, k / 10.0))
		var score := worst * 10.0 + absf(eye - 1.6 - f.height_at(target.x, target.y) - 1.0)
		if score < best_s:
			best_s = score
			best = c
	w.player.place_at(best.x, best.y)
	var look := target - best
	w.player.yaw = atan2(-look.x, -look.y)
	w.player.rotation.y = w.player.yaw
	var eye2 := f.height_at(best.x, best.y) + 1.6
	w.player.pitch = atan2(f.height_at(target.x, target.y) + aim_h - eye2, look.length())
	w.player.camera.rotation.x = w.player.pitch
	return best

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	Creatures.test_dodge = 0.0   # T161: Ausweichen aus (Treffer sicher); die Quoten prueft dodge_check
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.hand.set_process(false)
	cs = w.creatures
	cs.set_process(false)
	f = w.terrain
	cs.attack_started.connect(func(i): starts.append([t, i]))
	cs.attack_struck.connect(func(i, hurt): strikes.append([t, i, hurt]))
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)   # Ohnmacht nicht ausloesen (sie beruhigt alle Kreaturen und versetzt den Spieler)

	# --- Lage ---
	var start: Vector2 = f.find_spawn()
	var wolves: Array[int] = []
	var giants: Array[int] = []
	for i in cs.list.size():
		if Creatures.is_wolf(cs.list[i]):
			wolves.append(i)
		elif Creatures.is_giant(cs.list[i]):
			giants.append(i)
	var b: Dictionary = cs.bands
	print("METRIC ringe fernstes_land %.0f m, meter %s, wolf %.0f..%.0f m, riese ab %.0f m" % [b["far"], str(b["meters"]), b["wolf"][0], b["wolf"][1], b["giant"][0]])
	var wd := wolves.map(func(i): return snappedf(xz(cs.list[i]["home"]).distance_to(start), 1.0))
	var gd := giants.map(func(i): return snappedf(xz(cs.list[i]["home"]).distance_to(start), 1.0))
	var gh := giants.map(func(i): return snappedf(cs.list[i]["home"].y, 0.1))
	print("METRIC lage woelfe %s m, riesen %s m (Hoehe %s m)" % [str(wd), str(gd), str(gh)])
	var bestand := wolves.filter(func(i): return not cs.list[i].get("extra", false)).size()   # T358: die Zusaetze zaehlt enemy_density_check
	check("T153/T549 acht Schattenwoelfe im Bestand, alle (auch die T358-Zusaetze) im Wolfsring", bestand == 8 and wd.all(func(d): return d >= b["wolf"][0] - 1.0 and d < b["wolf"][1] + 1.0), str(wd))
	check("T153/T549 vier Bergriesen im aeussersten Ring", giants.size() == 4 and gd.all(func(d): return d >= b["giant"][0] - 1.0), str(gd))
	check("T153 Ringe: Riese weiter draussen als Wolf, Wolf weiter als der Start", b["giant"][0] >= b["wolf"][1] - 1.0 and b["wolf"][0] > 100.0, "")
	check("T153 Leben: Wolf 8, Riese 40", cs.list[wolves[0]]["hp"] == 8 and cs.list[giants[0]]["hp"] == 40, "")

	# Ruhe: andere Kreaturen weit weg schicken, Hindernisse aus
	cs.vegetation = null
	cs.ruins = null
	cs.builder = null
	var sh := shore()
	check("Ufer mit Tief- und Flachwasser gefunden", not sh.is_empty(), str(sh))
	var L: Vector2 = sh["land"]
	for i in cs.list.size():
		if i != wolves[0] and i != giants[0]:
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9
	var wi := wolves[0]
	var gi := giants[0]
	cs.list[gi]["pos"] = ground(L + Vector2(400, 400))
	cs.list[gi]["home"] = cs.list[gi]["pos"]

	# --- Wolf tagsueber: 60 s in 15 m ---
	cs.night = 0.0
	put(wi, L)
	starts.clear()
	t = 0.0
	var vis_day := false
	while t < 60.0:
		top_up()
		cs.advance(DT, ground(xz(cs.list[wi]["home"]) + Vector2(15, 0)), [])
		t += DT
		vis_day = vis_day or cs.list[wi]["state"] != &"hidden"
	var slot: Array = cs.instance_of(wi)   # T257: Platz je Art statt Kreatur-Index
	var day_scale: float = (slot[0] as MultiMesh).get_instance_transform(slot[1]).basis.get_scale().length()
	var hp_day: float = cs.list[wi]["hp"]
	var hit_day := cs.hit(wi, 2, ground(L + Vector2(1.5, 0)))
	print("METRIC wolf_tag angriffe %d in 60 s (15 m), sichtbar %s, Massstab %.2f" % [starts.size(), str(vis_day), day_scale])
	check("T153 Wolf tagsueber 60 s in 15 m: 0 Aggro, 0 Angriffe", starts.is_empty() and not vis_day, "%d" % starts.size())
	check("T153 Wolf tagsueber unsichtbar (Massstab 0) und nicht zu treffen", day_scale < 0.001 and not hit_day and cs.list[wi]["hp"] == hp_day, "")

	# --- Wolf nachts: Aggro ab 22 m ---
	cs.night = 1.0
	put(wi, L)
	t = 0.0
	var chase23 := false
	while t < 3.0:
		var wp := xz(cs.list[wi]["pos"])
		cs.advance(DT, ground(wp + Vector2(23.0, 0)), [])
		t += DT
		chase23 = chase23 or cs.list[wi]["state"] == &"chase"
	put(wi, L)
	cs.advance(DT, ground(L + Vector2(21.0, 0)), [])
	var chase21: bool = cs.list[wi]["state"] == &"chase"
	check("T153 nachts: 23 m kein Aggro (3 s), 21 m Aggro", not chase23 and chase21, "23 m %s / 21 m %s" % [str(chase23), str(chase21)])
	# Tempo: Spieler 15 m voraus, laeuft mit 6 m/s davon
	put(wi, L, &"chase")
	var away := (L - start).normalized()
	var p0 := xz(cs.list[wi]["pos"])
	var pp := L + away * 15.0
	t = 0.0
	while t < 2.0:
		pp += away * 6.0 * DT
		cs.advance(DT, ground(pp), [])
		t += DT
	var wspeed: float = xz(cs.list[wi]["pos"]).distance_to(p0) / t
	print("METRIC wolf_tempo %.2f m/s" % wspeed)
	check("T153 Wolf-Tempo 5,0 +-0,3", absf(wspeed - 5.0) <= 0.3, "%.2f m/s" % wspeed)
	# Biss: 2 Schaden
	put(wi, L, &"chase")
	var ahead := L + Vector2(1.6, 0)
	starts.clear()
	strikes.clear()
	t = 0.0
	w.vitals.hearts = 3
	w.vitals.invuln = 0.0
	while t < 2.0 and strikes.is_empty():
		cs.advance(DT, ground(ahead), [])
		t += DT
	check("T153 Biss 2 Schaden (Herzen 3 -> 1)", strikes.size() == 1 and strikes[0][2] and w.vitals.hearts == 1, "%d Herzen" % w.vitals.hearts)

	# --- Spur im Wasser ---
	var lost := func(target: Vector2, secs: float) -> float:
		put(wi, L, &"chase")
		t = 0.0
		while t < secs:
			top_up()
			cs.advance(DT, ground(target), [])
			t += DT
			if cs.list[wi]["state"] == &"return":
				return t
		return -1.0
	var t_deep: float = lost.call(sh["deep"], 6.0)
	var t_shallow: float = lost.call(sh["shallow"], 6.0)
	var t_dry: float = lost.call(L + Vector2(3.0, 0), 6.0)
	print("METRIC wolf_spur tiefwasser (%.1f m tief) verloren nach %.2f s, flachwasser (%.1f m) %s, trocken %s" % [depth(sh["deep"]), t_deep, depth(sh["shallow"]), "nie" if t_shallow < 0 else "%.2f s" % t_shallow, "nie" if t_dry < 0 else "%.2f" % t_dry])
	check("T153 Wolf: Spieler im tiefen Wasser -> Verfolgung endet nach 3 s +-0,5", absf(t_deep - 3.0) <= 0.5, "%.2f s" % t_deep)
	check("Gegenprobe: flaches Wasser (< 1,5 m) und trocken -> Verfolgung bleibt (6 s)", t_shallow < 0.0 and t_dry < 0.0, "")
	# die Frist laeuft weiter, auch wenn er wieder herauskommt
	put(wi, L, &"chase")
	t = 0.0
	var t_out := -1.0
	while t < 6.0:
		top_up()
		cs.advance(DT, ground(sh["deep"] if t < 0.5 else L + Vector2(4.0, 0)), [])
		t += DT
		if t_out < 0.0 and cs.list[wi]["state"] == &"return":
			t_out = t
	check("T153 Spur bleibt weg, auch wenn der Spieler nach 0,5 s wieder an Land ist (3 s)", absf(t_out - 3.0) <= 0.5, "%.2f s" % t_out)
	# heim: Platz 10 m landeinwaerts, Spieler bleibt im tiefen Wasser; nach dem Spurverlust geht der Wolf zurueck
	var inland: Vector2 = L - (sh["deep"] - L).normalized() * 10.0
	put(wi, L, &"chase")
	cs.list[wi]["home"] = ground(inland)
	t = 0.0
	var d_loss := -1.0
	var d_later := -1.0
	var t_loss := -1.0
	while t < 8.0:
		top_up()
		cs.advance(DT, ground(sh["deep"]), [])
		t += DT
		if t_loss < 0.0 and cs.list[wi]["state"] == &"return":
			t_loss = t
			d_loss = xz(cs.list[wi]["pos"]).distance_to(inland)
		if t_loss > 0.0 and t >= t_loss + 2.0 and d_later < 0.0:
			d_later = xz(cs.list[wi]["pos"]).distance_to(inland)
	print("METRIC wolf_heim abstand zum platz beim spurverlust %.1f m, 2 s spaeter %.1f m" % [d_loss, d_later])
	check("T153 Wolf kehrt nach dem Spurverlust heim (Abstand zum Platz sinkt)", d_loss > 3.0 and d_later >= 0.0 and d_later < d_loss - 3.0, "%.1f -> %.1f m" % [d_loss, d_later])
	cs.list[wi]["state"] = &"dead"
	cs.list[wi]["respawn"] = 1e9

	# --- Riese ---
	cs.night = 0.0   # der Riese wittert auch tags
	put(gi, L)
	t = 0.0
	var g26 := false
	while t < 3.0:
		cs.advance(DT, ground(xz(cs.list[gi]["pos"]) + Vector2(26.0, 0)), [])
		t += DT
		g26 = g26 or cs.list[gi]["state"] == &"chase"
	put(gi, L)
	cs.advance(DT, ground(L + Vector2(24.0, 0)), [])
	check("T153 Riese wittert auf 25 m (26 m nichts, 24 m Aggro), auch tags", not g26 and cs.list[gi]["state"] == &"chase", "")
	put(gi, L, &"chase")
	p0 = xz(cs.list[gi]["pos"])
	t = 0.0
	while t < 3.0:
		cs.advance(DT, ground(L + away * 15.0), [])
		t += DT
	var gspeed: float = xz(cs.list[gi]["pos"]).distance_to(p0) / t
	print("METRIC riese_tempo %.2f m/s" % gspeed)
	check("T153 Riese-Tempo 0,8 +-0,1", absf(gspeed - 0.8) <= 0.1, "%.2f m/s" % gspeed)
	# Vorwarnung und Schlag
	put(gi, L, &"chase")
	starts.clear()
	strikes.clear()
	t = 0.0
	w.vitals.hearts = 3
	w.vitals.invuln = 0.0
	w.hand.shield_up = true
	cs.shield_up = true
	var ring_seen := false
	var near_p := L + Vector2(3.0, 0)
	cs.player_yaw = atan2(-(L.x - near_p.x), -(L.y - near_p.y))   # Spieler blickt zum Riesen, Schild oben
	while t < 4.0 and strikes.is_empty():
		cs.advance(DT, ground(near_p), [])
		t += DT
		ring_seen = ring_seen or cs.ring_visible(gi)
	var warn: float = strikes[0][0] - starts[0][0] if not strikes.is_empty() and not starts.is_empty() else -1.0
	print("METRIC riese_vorwarnung %.2f s (Ausholen %.2f s, Schlag %.2f s), Ring %s, Herzen 3 -> %d (Schild oben)" % [warn, starts[0][0] if starts.size() > 0 else -1.0, strikes[0][0] if strikes.size() > 0 else -1.0, str(ring_seen), w.vitals.hearts])
	check("T153 Riese: Vorwarnung 1,5 s +-0,2 vor dem Schlag (Zeitstempel), Ring sichtbar", absf(warn - 1.5) <= 0.2 and ring_seen, "%.2f s" % warn)
	check("T153 Riese: Schlag 3 Schaden im 6-m-Radius, Schild hilft nicht (3 -> 0)", strikes.size() == 1 and strikes[0][2] and w.vitals.hearts == 0, "%d Herzen" % w.vitals.hearts)
	cs.shield_up = false
	w.hand.shield_up = false
	# Gegenprobe: waehrend der Vorwarnung auf 7 m zurueckweichen
	put(gi, L, &"chase")
	strikes.clear()
	t = 0.0
	top_up()
	while t < 4.0 and strikes.is_empty():
		cs.advance(DT, ground(L + Vector2(3.0 if cs.list[gi]["atk"] == &"" else 7.0, 0)), [])
		t += DT
	check("Gegenprobe: in 7 m beim Schlag -> kein Schaden (Ausweichen in der Vorwarnung lohnt)", strikes.size() == 1 and not strikes[0][2] and w.vitals.hearts == 3, "%d Herzen" % w.vitals.hearts)
	# durchs Wasser
	put(gi, L, &"chase")
	t = 0.0
	var wet := false
	var gstart := xz(cs.list[gi]["pos"])
	var dirw: Vector2 = (sh["deep"] - L).normalized()
	var far_p: Vector2 = L + dirw * (L.distance_to(sh["deep"]) + 5.0)   # Spieler weiter draussen: der Riese muss ins Wasser, um auf 4 m heranzukommen
	while t < 25.0 and not wet:
		cs.advance(DT, ground(far_p), [])
		t += DT
		var gp := xz(cs.list[gi]["pos"])
		wet = depth(gp) > 0.5
	print("METRIC riese_wasser nach %.1f s im Wasser (Tiefe %.1f m), %.1f m gegangen" % [t, depth(xz(cs.list[gi]["pos"])), xz(cs.list[gi]["pos"]).distance_to(gstart)])
	check("T153 Riese geht durch Wasser (steht im Wasser > 0,5 m tief)", wet, "")
	# 40 Leben: Axt (2) und volle Pfeile (3)
	for kind in ["axe", "arrow"]:
		put(gi, L + Vector2(40, 0))
		var n := 0
		while cs.list[gi]["state"] != &"dead" and n < 50:
			cs.hit(gi, 2.0 if kind == "axe" else 3.0, ground(L + Vector2(41.5, 0)), kind == "axe")
			cs.list[gi]["state"] = &"rest" if cs.list[gi]["state"] != &"dead" else &"dead"
			n += 1
		print("METRIC riese_leben_40 %s %d Treffer" % [kind, n])
		if kind == "axe":
			check("T153 Riese 40 Leben: 20 Axthiebe (Axt 2; das Ticket nennt 14 = volle Pfeile)", n == 20, "%d" % n)
		else:
			check("T153 Riese 40 Leben: 14 volle Pfeiltreffer (3)", n == 14, "%d" % n)

	# --- Renders ---
	w._hud_layer.visible = false
	w.flowers.visible = false
	# 104: Wolf nachts
	w.time_of_day.hour = 22.5
	cs.night = 1.0
	put(wi, L)
	cs.list[wi]["state"] = &"chase"
	cs.list[wi]["flash"] = 0.0
	var cam := aim_camera(L, 5.5, 0.5)
	cs.list[wi]["yaw"] = atan2(cam.y - L.y, cam.x - L.x) + PI * 0.4   # fast im Profil (Silhouette)
	cs.list[wi]["atk"] = &"windup"
	cs.list[wi]["at"] = 0.2
	cs._sync()
	w._process(0.0)
	await frames(10)
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/104_schattenwolf.png"))
	cs.list[wi]["state"] = &"dead"
	cs._sync()
	# 105: Riese mit Warnring
	w.time_of_day.hour = 16.0
	cs.night = 0.0
	put(gi, L)
	cs.list[gi]["state"] = &"chase"
	cs.list[gi]["flash"] = 0.0
	var cam2 := aim_camera(L, 14.0, 1.5)
	cs.list[gi]["yaw"] = atan2(cam2.y - L.y, cam2.x - L.x)
	cs.list[gi]["atk"] = &"windup"
	cs.list[gi]["at"] = 1.1
	cs._sync()
	w._process(0.0)
	await frames(10)
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/105_bergriese.png"))
	print("INFO Renders 104_schattenwolf, 105_bergriese")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
