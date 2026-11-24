extends SceneTree

## T128: Hochhaus-Probe. Baut mit der echten Bau-API (Builder.place, wie beim Spielen mit Zielpunkt) ein VIERGESCHOSSIGES Haus:
## Boden -> 4 Waende -> Decke mit Loch -> 4 Waende -> Decke mit Loch -> 4 Waende -> Decke mit Loch -> 4 Waende -> Decke, je Geschoss eine Treppe durch das Loch
## (abwechselnd gedreht: U-Treppenhaus). Je Ebene: Hoehe (+-0,05 m), supported, und der Spieler steigt zu Fuss die Treppe hinauf und steht auf der Decke (Y je Geschoss im Bericht).
## Gegenproben: Decke ohne Wand darunter, schwebende Etage. Befunde, die Regeln der Spiele betreffen, werden NICHT im Test umgangen, sondern als eigenes Ticket gemeldet.
var fails := 0
var w: Node
var b: Builder
var report := []
var cx_dbg := 0.0
var cz_dbg := 0.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

## Bekannter, als EIGENES TICKET beschriebener Befund: muss derzeit scheitern (zeigt "OFFEN"). Wird er behoben (ok), schlaegt der Test an, damit der Marker entfernt wird.
var open_findings := 0
func known(ticket: String, name: String, ok: bool, value: String = "") -> void:
	if ok:
		print("CHECK ", name, " FAIL ", "Befund aus ", ticket, " ist behoben - Marker entfernen: ", value)
		fails += 1
	else:
		open_findings += 1
		print("CHECK ", name, " OFFEN ", ticket, " ", value)

func frames(n: int) -> void:
	for i in n:
		await process_frame

func flat_site() -> Vector3:
	var sp: Vector2 = w.terrain.find_spawn()
	var r := 0.0
	while r <= 500.0:
		for k in maxi(1, int(r / 6.0) * 2):
			var a := TAU * k / maxi(1, int(r / 6.0) * 2)
			var x: float = sp.x + cos(a) * r
			var z: float = sp.y + sin(a) * r
			var ok: bool = w.terrain.above_water_at(x, z) > 3.0
			var h0: float = w.terrain.height_at(x, z)
			for gx in [-8.0, 0.0, 8.0]:
				for gz in [-8.0, 0.0, 8.0]:
					if absf(w.terrain.height_at(x + gx, z + gz) - h0) > 1.2 or w.terrain.above_water_at(x + gx, z + gz) < 1.0:
						ok = false
			if ok:
				return Vector3(snappedf(x, 2.0), 0.0, snappedf(z, 2.0))
		r += 6.0
	return Vector3(sp.x, 0.0, sp.y)

## Setzt mit Zielpunkt `aim` (wie die Maus) und meldet die Abweichung zur erwarteten Stelle.
func put(id: StringName, aim: Vector3, rot: int, want: Vector3, label: String) -> int:
	var uid: int = b.place(id, aim, rot)
	if uid < 0:
		var near := []
		for q in b.pieces:
			if Vector2(q["pos"].x - want.x, q["pos"].z - want.z).length() < 3.0 and absf(q["pos"].y - want.y) < 4.0:
				near.append("%s(%.1f, %.2f, %.1f r%d)" % [q["id"], q["pos"].x - cx_dbg, q["pos"].y, q["pos"].z - cz_dbg, q["rot"]])
		check("%s setzbar" % label, false, "Meldung: '%s', Ziel (%.1f, %.2f, %.1f) rot %d; Nachbarn %s" % [b.message, want.x - cx_dbg, want.y, want.z - cz_dbg, rot, str(near)])
		return -1
	var p := b.piece_by_uid(uid)
	var d: Vector3 = p["pos"] - want
	var good: bool = absf(d.y) <= 0.05 and Vector2(d.x, d.z).length() <= 0.05 and b.is_supported(uid)
	if not good:
		check("%s: Stelle/Stuetzung" % label, false, "ist (%.2f, %.2f, %.2f) erwartet (%.2f, %.2f, %.2f), supported %s" % [p["pos"].x, p["pos"].y, p["pos"].z, want.x, want.y, want.z, str(b.is_supported(uid))])
	return uid

## Geht in Richtung dir (Welt) bis max_frames oder bis Y >= stop_y; die Blickrichtung wird gesucht (Yaw-Konvention des Spielers).
func go(dir: Vector3, max_frames: int, stop_y: float = INF, until: float = INF) -> void:
	var best_yaw := 0.0
	var best := -1e9
	var p0: Vector3 = w.player.position
	for cand in [0.0, PI * 0.5, PI, -PI * 0.5]:
		w.player.yaw = cand
		w.player.rotation.y = cand
		w.player.position = p0
		w.player.step(1.0 / 60.0, Vector2(0, 1), false, false)
		var gain: float = (w.player.position - p0).dot(dir)
		if gain > best:
			best = gain
			best_yaw = cand
	w.player.position = p0
	w.player.yaw = best_yaw
	w.player.rotation.y = best_yaw
	for i in max_frames:
		w.player.step(1.0 / 60.0, Vector2(0, 1), false, false)
		if w.player.position.y >= stop_y or w.player.position.dot(dir) >= until:
			return

## Render 87: Haus an der Suedseite aufgeschnitten (nur fuer das Bild, nach allen Pruefungen), Blick von aussen.
func render_tower(cx: float, cz: float, gy: float, ids: Dictionary) -> void:
	for k in 4:
		var u: int = ids["walls"][4 * k + 1]
		if u >= 0:
			b.remove(u)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	w.player.position = Vector3(cx + 0.5, gy + 9.0, cz + 28.0)
	w.player.yaw = 0.0
	w.player.rotation.y = w.player.yaw
	w.player.pitch = 0.06
	w.player.camera.rotation.x = w.player.pitch
	for i in 6:
		await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("res://renders")
	img.save_png("res://renders/87_tower.png")
	var lit := 0
	for y in range(0, img.get_height(), 8):
		for x in range(0, img.get_width(), 8):
			var c := img.get_pixel(x, y)
			if absf(c.r - c.g) < 0.04 and c.b < 0.6 and c.r > 0.25:
				lit += 1
	print("INFO Render 87_tower.png gespeichert")

func stand_on(p: Vector3) -> void:
	w.player.position = p
	w.player.velocity = Vector3.ZERO
	w.player.on_ground = true

func _initialize() -> void:
	ToolGuard.watch(self, 250.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	b = w.builder
	b.auto_animate = false
	w.player.set_physics_process(false)
	w.inventory.items = {&"wood": 999, &"stone": 999, &"fiber": 999}
	w.pois.funde[&"zimmermannsplan"] = true
	var site := flat_site()
	var cx := site.x
	var cz := site.z
	cx_dbg = cx
	cz_dbg = cz
	var gy: float = snappedf(w.terrain.height_at(cx, cz), 0.25)
	print("INFO Bauplatz (%.0f, %.0f), Gelaende %.2f m" % [cx, cz, gy])
	var floor_uid := put(&"floor", Vector3(cx, gy + 0.1, cz), 0, Vector3(cx, gy, cz), "Boden Erdgeschoss")
	var level_top := [gy + 0.25]   # Oberkante Fussboden je Ebene (0 = Erdgeschoss)
	var ids := {"walls": [], "ceilings": [], "doors": [], "benches": []}
	for k in 4:
		var y0: float = level_top[k]
		stand_on(Vector3(cx - 1.4, y0, cz - 1.4))
		var bench: int = b.place(&"workbench", Vector3(cx - 1.0, y0 + 0.05, cz - 1.0), 1)   # Westecke vorn, die Ostseite bleibt als Weg zur naechsten Treppe frei
		if bench < 0:
			check("Werkbank Geschoss %d setzbar" % (k + 1), false, b.message)
		ids["benches"].append(bench)
		var walls := [[Vector3(cx, y0, cz - 2.0), 0, -1.0], [Vector3(cx, y0, cz + 2.0), 0, 1.0], [Vector3(cx + 2.0, y0, cz), 1, 0.0], [Vector3(cx - 2.0, y0, cz), 1, 0.0]]
		for wv in walls:
			var aim: Vector3 = wv[0] + Vector3(0, 0.1, 0)
			var uid := put(&"wall", aim, wv[1], wv[0], "Wand Geschoss %d" % (k + 1))
			ids["walls"].append(uid)
		var y_top := y0 + 3.0
		var cid: StringName = &"ceiling_hole" if k < 3 else &"ceiling"
		var crot := 0   # alle Decken gleich gedreht: Fluege gleichsinnig (Wendeltreppe mit Seitenweg), siehe T143
		var cuid := put(cid, Vector3(cx, y_top + 0.1, cz - 1.9), crot if cid == &"ceiling_hole" else 0, Vector3(cx, y_top, cz), "%s ueber Geschoss %d" % ["Decke mit Loch" if k < 3 else "Dachdecke", k + 1])
		ids["ceilings"].append(cuid)
		level_top.append(y_top + 0.25)
	# --- Treppen ueber die normale Bau-API: je Geschoss eine, abwechselnd gedreht ---
	var stairs_ok := []
	for k in 3:
		var y0: float = level_top[k]
		var srot := 0
		stand_on(Vector3(cx - 1.4, y0, cz - 1.4))
		var before := b.pieces.size()
		var uid: int = b.place(&"stairs", Vector3(cx, y0 + 0.1, cz), srot)
		if uid >= 0:
			var sp := b.piece_by_uid(uid)
			stairs_ok.append(absf(sp["pos"].y - y0) <= 0.05)
			if absf(sp["pos"].y - y0) > 0.05:
				b.remove(uid)   # falsch gesetzte Treppe wieder entfernen (T142), Ersatz folgt unten
				print("INFO Treppe Geschoss %d (Drehung %d): gesetzt auf Y %.2f statt %.2f (Zielpunkt Raummitte, Ebene %.2f)" % [k + 1, srot, sp["pos"].y, y0, y0])
		else:
			stairs_ok.append(false)
			print("INFO Treppe Geschoss %d (Drehung %d): nicht setzbar: '%s'" % [k + 1, srot, b.message])
	print("METRIC treppen_ueber_bau_api_auf_richtiger_ebene %s" % str(stairs_ok))
	check("Treppe Geschoss 1 (Erdgeschoss, Raummitte) per Zielpunkt auf der richtigen Ebene", stairs_ok[0], "")
	check("Treppe Geschoss 2 und 3 (Raummitte ueber dem Treppenloch) per Zielpunkt auf der richtigen Ebene setzbar", stairs_ok[1] and stairs_ok[2], str(stairs_ok))
	# Gegenprobe T142: Zielpunkt auf Erdgeschosshoehe in der Raummitte bleibt im Erdgeschoss (die Decke darueber zieht die Treppe nicht nach oben)
	var low: Dictionary = b.snap(&"stairs", Vector3(cx, level_top[0] + 0.1, cz), 0)
	check("Zielpunkt auf Erdgeschosshoehe: Treppe bleibt im Erdgeschoss (Y %.2f, Soll %.2f)" % [low["pos"].y, level_top[0]], absf(low["pos"].y - level_top[0]) <= 0.05, "")
	var n_pieces := b.pieces.size()
	print("INFO %d Module (4 Geschosse)" % n_pieces)
	var tops := []
	for k in 5:
		tops.append("%.2f" % level_top[k])
	print("METRIC fussbodenhoehen_je_ebene %s" % str(tops))
	var spacing_ok := true
	for k in 4:
		spacing_ok = spacing_ok and absf(float(level_top[k + 1]) - float(level_top[k]) - 3.25) <= 0.05
	check("Ebenen liegen 3,25 m uebereinander (Wand 3,0 + Decke 0,25): 4 Geschosse + Dach", spacing_ok, str(tops))
	var unsup := []
	for p in b.pieces:
		if not b.is_supported(p["uid"]):
			unsup.append("%s@%.2f" % [p["id"], p["pos"].y])
	check("alle %d Module supported (keine rote Markierung)" % b.pieces.size(), unsup.is_empty(), str(unsup))
	# --- zu Fuss durch das U-Treppenhaus ---
	var log := []
	var ok_all := true
	stand_on(Vector3(cx + 1.3, level_top[0], cz - 1.4))
	for k in 3:
		# Weg: Ostseite entlang bis vor den Fuss der Treppe, seitwaerts auf den untersten Tritt, geradeaus hinauf (Wendeltreppe, Fluege gleichsinnig)
		go(Vector3(0, 0, -1), 200, INF, -(cz - 1.4))
		go(Vector3(-1, 0, 0), 60, INF, -(cx + 0.2))
		go(Vector3(0, 0, 1), 900, level_top[k + 1] - 0.02)
		var pp: Vector3 = w.player.position
		var inside: bool = absf(pp.x - cx) < 2.0 and absf(pp.z - cz) < 2.0
		var reached: bool = pp.y >= level_top[k + 1] - 0.02 and inside
		log.append("Geschoss %d -> Ebene %d: Y %.2f (Soll %.2f), x %.2f z %.2f %s" % [k + 1, k + 2, pp.y, level_top[k + 1], pp.x - cx, pp.z - cz, "OK" if reached else "NICHT ERREICHT"])
		ok_all = ok_all and reached
		if not reached:
			break
		# oben angekommen (Hinterstreifen): zur Ostseite, dann nach vorn zum Fuss der naechsten Treppe
		go(Vector3(1, 0, 0), 200, INF, cx + 1.3)
	print("METRIC treppenhaus_zu_fuss %s" % str(log))
	check("zu Fuss durch das U-Treppenhaus: je Geschoss steht der Spieler auf der Decke darueber (Y = Soll -0,02 m)", ok_all, "; ".join(log))
	# --- Standhoehe je Ebene: der Spieler steht auf dem Randstreifen jeder Decke (ohne Treppe) auf dem richtigen Y ---
	var stand := []
	var stand_ok := true
	for k in 4:
		var zz: float = cz - 1.2   # Randstreifen der Decke (Loch z -0,4..1,6)
		if k == 3:
			zz = cz   # Dachdecke ohne Loch
		stand_on(Vector3(cx + 1.2, level_top[k + 1] + 0.3, zz))
		for i in 30:
			w.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
		var dy: float = w.player.position.y - float(level_top[k + 1])
		stand.append("Decke %d: Y %.2f (Soll %.2f, Abw. %+.3f)" % [k + 1, w.player.position.y, level_top[k + 1], dy])
		stand_ok = stand_ok and absf(dy) <= 0.05 and w.player.on_ground
	print("METRIC standhoehe_je_decke %s" % str(stand))
	check("Spieler steht auf jeder der 4 Decken auf dem erwarteten Y (+-0,05 m)", stand_ok, "; ".join(stand))
	# --- Gegenprobe T143: gegen jede der vier Waende laufen darf den Spieler nie auf die Aussenseite schieben ---
	var wall_runs := []
	var wall_ok := true
	for d in [Vector3(1, 0, 0), Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 0, -1)]:
		stand_on(Vector3(cx + 0.9, level_top[0], cz + 0.9))
		go(d, 150)
		var q: Vector3 = w.player.position
		var inside: bool = absf(q.x - cx) < 2.0 and absf(q.z - cz) < 2.0
		wall_runs.append("%s -> (%.2f, %.2f) %s" % [str(d), q.x - cx, q.z - cz, "innen" if inside else "AUSSEN"])
		wall_ok = wall_ok and inside
	check("gegen alle vier Waende laufen: Spieler bleibt im Haus (|x|,|z| < 2,0 m)", wall_ok, "; ".join(wall_runs))
	# --- Gegenproben ---
	var far := Vector3(cx + 40.0, 0, cz)
	far.y = snappedf(w.terrain.height_at(far.x, far.z), 0.25)
	stand_on(Vector3(far.x, far.y, far.z))
	b.place(&"workbench", Vector3(far.x + 5.0, far.y + 0.1, far.z + 5.0), 0)
	var c0: int = b.place(&"ceiling", Vector3(far.x, far.y + 3.1, far.z), 0)
	check("Decke ohne Wand darunter wird abgelehnt (Meldung im HUD)", c0 < 0 and "Waende darunter" in b.message, "'%s'" % b.message)
	# schwebende Etage: Haus 1 Geschoss, Waende wieder abreissen (Decke schwebt), Wand auf die Decke, dann Decke darauf
	var f2: int = b.place(&"floor", Vector3(far.x, far.y + 0.1, far.z), 0)
	var fy := far.y + 0.25
	var ws2 := []
	for wv in [[Vector3(far.x, fy, far.z - 2.0), 0], [Vector3(far.x, fy, far.z + 2.0), 0]]:
		ws2.append(b.place(&"wall", wv[0] + Vector3(0, 0.1, 0), wv[1]))
	var c1: int = b.place(&"ceiling", Vector3(far.x, fy + 3.1, far.z - 1.9), 0)
	check("Hilfshaus: Boden, 2 Waende, Decke stehen", f2 >= 0 and ws2[0] >= 0 and c1 >= 0, b.message)
	for u in ws2:
		b.remove(u)
	var slab_sup := b.is_supported(c1) if c1 >= 0 else true
	var wall_on_slab: int = b.place(&"wall", Vector3(far.x, fy + 3.25 + 0.1, far.z - 2.0), 0)
	var c2: int = b.place(&"ceiling", Vector3(far.x, fy + 6.25 + 0.1, far.z - 1.9), 0) if wall_on_slab >= 0 else -2
	print("METRIC schwebende_etage decke_unten_supported %s wand_auf_decke %s decke_darueber %s meldung '%s'" % [str(slab_sup), str(wall_on_slab), str(c2), b.message])
	check("schwebende Etage: Wand auf einer Decke OHNE Wand darunter wird abgelehnt (Meldung im HUD), damit auch die Decke darueber", wall_on_slab < 0 and c2 == -2 and "Stuetze" in b.message, "Decke unten supported=%s, Wand auf der Decke uid %d, Meldung '%s'" % [str(slab_sup), wall_on_slab, b.message])
	print("INFO offene Befunde (eigene Tickets): %d" % open_findings)
	if "render" in OS.get_cmdline_user_args():
		await render_tower(cx, cz, gy, ids)
	quit(1 if fails > 0 else 0)
