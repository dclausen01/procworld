extends SceneTree

## T180: fuenf Steinteile der Stufe "Verwitterter Plan" (Seed 1337, kleine Welt, ebener Platz). Ohne Fundstueck gesperrt mit Grund, mit Fundstueck baubar.
## Dachgrat: auf der Firstkante zweier Schieferschraegen (ohne First abgelehnt); Abdeckung am First: 0 nasse Zellen mit Grat (Befund ohne Grat als Messwert).
## Rundbogen-Fenster: ersetzt Steinwand (und Turmwand: dann 5 m hoch), deckt Regen (seals), blockt den Spieler; Gegenprobe Tuer-Rahmen laesst durch.
## Steinstufe: Spieler steigt 0,25 m hoch, schwebt nicht, kommt wieder herunter. Zinnen: auf Steinwand ja, auf Holzwand abgelehnt mit Meldung.
## Steinpfeiler: traegt eine Wand auf seiner Oberkante (Stuetzpruefung), Gegenprobe 1 m hoeher nicht. Bildzeit mit/ohne Steinbau < 3 %. Render 132_steinbau.
var fails := 0
var w: Node
var b: Builder
var f: HeightField

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Ebener Platz fuer eine 40 x 12 m grosse Baustelle (kleinster Hoehenunterschied), Bezugshoehe = Mittel.
func flat_site(near: Vector2) -> Vector3:
	var best := Vector3(near.x, 0, near.y)
	var bs := 1e9
	for dx in range(-160, 161, 8):
		for dz in range(-160, 161, 8):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 11:
				for k in 4:
					var h := f.height_at(c.x - 4.0 + i * 4.0, c.y - 4.0 + k * 4.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, (lo + hi) * 0.5, c.y)
	print("INFO Baustelle bei (%.0f, %.0f), Hoehenunterschied %.2f m" % [best.x, best.z, bs])
	return best

func piece(uid: int, id: StringName, pos: Vector3, rot := 0) -> Dictionary:
	return {"uid": uid, "id": id, "pos": pos, "rot": rot, "supported": true}

## Nasse Zellen (Abdeckung unter `below`) in der Firstzone (|x - rx| < 0,5, |z - rz| < 1,9) und die niedrigste Deckhoehe dort.
func ridge_cover(rx: float, rz: float, below: float) -> Dictionary:
	var img := Image.create(48, 48, false, Image.FORMAT_RF)
	img.fill(Color(-1000, 0, 0))
	var origin := Vector2(snappedf(rx, 0.5) - 12.0, snappedf(rz, 0.5) - 12.0)
	b.rain_cover_into(img, origin, 0.5)
	var wet := 0
	var hmin := 1e9
	var n := 0
	for j in 48:
		for i in 48:
			var x := origin.x + (i + 0.5) * 0.5
			var z := origin.y + (j + 0.5) * 0.5
			if absf(x - rx) < 0.5 and absf(z - rz) < 1.9:
				n += 1
				var h := img.get_pixel(i, j).r
				hmin = minf(hmin, h)
				if h < below:
					wet += 1
	return {"wet": wet, "n": n, "hmin": hmin}

## Spieler laeuft `secs` Sekunden geradeaus (Blick yaw) ab p; gibt die Endposition und die hoechste Standhoehe ueber dem Startgelaende.
func walk(p: Vector3, yaw: float, secs: float) -> Dictionary:
	var pl: PlayerController = w.player
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	pl.rotation.y = yaw
	var ymax := -1e9
	var ys := []
	for s in int(secs * 60.0):
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		ymax = maxf(ymax, pl.position.y)
		ys.append(pl.position.y)
	return {"end": pl.position, "ymax": ymax, "ys": ys}

func _initialize() -> void:
	ToolGuard.watch(self, 700.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w._hud_layer.visible = false
	w.hand.visible = false
	w.finds.visible = false
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	b = w.builder
	f = w.terrain
	var ids := [&"slateridge", &"stonepost", &"crenel", &"archwindow", &"stonestep"]
	# --- Freischaltung
	w.pois.funde.erase(&"verwitterter_plan")
	var locked := []
	for id in ids:
		var u := Unlocks.check(Recipes.find(id), b.unlock_ctx())
		locked.append("%s: %s" % [id, "frei" if u["ok"] else str(u.get("reason", ""))])
	print("METRIC ohne Fundstueck: %s" % "; ".join(locked))
	check("Ohne Verwitterten Plan alle fuenf gesperrt, mit Grund", locked.all(func(t): return not t.ends_with("frei") and t.contains("Verwitterter Plan")), "")
	w.pois.funde[&"verwitterter_plan"] = true
	var open := ids.all(func(id): return Unlocks.check(Recipes.find(id), b.unlock_ctx())["ok"])
	var names: Array = Recipes.list().filter(func(r): return ids.has(r["id"])).map(func(r): return "%s (%s)" % [r["name"], str(r["cost"])])
	print("METRIC mit Fundstueck: alle frei %s; Reihenfolge und Kosten: %s" % [str(open), ", ".join(names)])
	check("Mit Verwitterten Plan alle fuenf baubar; Reihenfolge Dachgrat, Steinpfeiler, Zinnenaufsatz, Rundbogen-Fenster, Steinstufe; Kosten 3/6/4/4/2 Stein", open and Recipes.list().filter(func(r): return ids.has(r["id"])).map(func(r): return r["id"]) == ids and Recipes.list().filter(func(r): return ids.has(r["id"])).map(func(r): return int(r["cost"].get(&"stone", 0))) == [3, 6, 4, 4, 2], "")
	w.inventory.items = {&"stone": 200, &"wood": 60, &"fiber": 20}
	var o := flat_site(f.find_spawn())
	var y := snappedf(o.y, 0.25)
	# --- Steinhaus mit Satteldach (8 x 4 m), First laengs z bei x0 + 2
	var x0 := o.x
	var z0 := o.z
	# Haus wie im Spiel: zwei Steinboeden (Unterbau bis zum Gelaende), Waende auf deren Kanten, darauf das Satteldach
	var yh := y + 0.25   # Fussboden-Oberkante
	var house: Array[Dictionary] = [
		piece(20, &"stonefloor", Vector3(x0, y, z0)), piece(21, &"stonefloor", Vector3(x0 + 4.0, y, z0)),
		piece(1, &"stonewall", Vector3(x0, yh, z0 - 2.0)), piece(2, &"stonewall", Vector3(x0 + 4.0, yh, z0 - 2.0)),
		piece(3, &"stonewall", Vector3(x0, yh, z0 + 2.0)), piece(4, &"stonewall", Vector3(x0 + 4.0, yh, z0 + 2.0)),
		piece(5, &"stonewall", Vector3(x0 - 2.0, yh, z0), 1), piece(6, &"stonewall", Vector3(x0 + 6.0, yh, z0), 1),
		piece(7, &"slateroof", Vector3(x0, yh + 3.0, z0), 0), piece(8, &"slateroof", Vector3(x0 + 4.0, yh + 3.0, z0), 2),
		# Wehrmauer: zwei Steinwaende, daneben eine Holzwand (Gegenprobe Zinnen) und eine Turmwand (Rundbogen-Fenster, 5 m)
		piece(10, &"stonewall", Vector3(x0 + 12.0, y, z0)), piece(11, &"stonewall", Vector3(x0 + 16.0, y, z0)),
		piece(12, &"wall", Vector3(x0 + 20.0, y, z0)), piece(13, &"towerwall", Vector3(x0 + 26.0, y, z0)),
		piece(14, &"wall", Vector3(x0 + 32.0, f.height_at(x0 + 32.0, z0), z0)),   # Gegenprobe Durchgehen: wird Tuer-Rahmen (auf der Gelaendehoehe an ihrem Ort)
	]
	b.restore(house, 100)
	await frames(2)
	# --- Dachgrat
	var nor := b._plan(&"slateridge", Vector3(x0 + 20.0, y + 4.0, z0 + 6.0), 0)
	var before := ridge_cover(x0 + 2.0, z0, yh + 3.0)
	var rid: int = b.place(&"slateridge", Vector3(x0 + 2.0, yh + 4.4, z0 + 0.3), 0)
	var rp := b.piece_by_uid(rid)
	var after := ridge_cover(x0 + 2.0, z0, yh + 3.0)
	var top := yh + 3.0 + 1.5
	print("METRIC dachgrat: ohne Dach '%s'; gesetzt uid %d bei %s (First bei x %.1f, y %.2f); Firstzone %d Zellen: ohne Grat nass %d (niedrigste Deckhoehe %.2f), mit Grat nass %d (niedrigste %.2f)" % [nor["message"], rid, str((rp.get("pos", Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.01)), x0 + 2.0, top, before["n"], before["wet"], before["hmin"], after["wet"], after["hmin"]])
	check("Dachgrat ohne Dachfirst abgelehnt ('Der Grat braucht einen Dachfirst')", not nor["ok"] and nor["message"] == "Der Grat braucht einen Dachfirst", nor["message"])
	check("Dachgrat sitzt auf dem First und deckt: 0 nasse Zellen unter dem First, Deckhoehe nicht niedriger als ohne Grat", rid > 0 and absf(rp["pos"].x - (x0 + 2.0)) < 0.01 and after["wet"] == 0 and after["hmin"] >= before["hmin"] - 0.001, "%d nass" % after["wet"])
	# --- Rundbogen-Fenster in der Steinwand (Laengswand vorn) und in der Turmwand
	var aw: int = b.place(&"archwindow", Vector3(x0, yh + 1.5, z0 - 2.0), 0)
	var awt: int = b.place(&"archwindow", Vector3(x0 + 26.0, y + 2.0, z0), 0)
	var awp := b.piece_by_uid(aw)
	var awtp := b.piece_by_uid(awt)
	var img := Image.create(48, 48, false, Image.FORMAT_RF)
	img.fill(Color(-1000, 0, 0))
	var org := Vector2(snappedf(x0, 0.5) - 12.0, snappedf(z0 - 2.0, 0.5) - 12.0)
	b.rain_cover_into(img, org, 0.5)
	var seal := 1e9
	for xx in [-1.5, -0.5, 0.5, 1.5]:
		var i := int(floor((x0 + xx - org.x) / 0.5))
		var j := int(floor((z0 - 2.0 - org.y) / 0.5))
		seal = minf(seal, img.get_pixel(i, j).r)
	var tall := Recipes.height(b.recipe_of(awtp)) if not awtp.is_empty() else -1.0
	# Durchgehen: frontal gegen das Fenster (Bruestung 1 m) - Gegenprobe Tuer-Rahmen in der Holzwand (ohne Blatt) laesst durch
	var dr: int = b.place(&"door", Vector3(x0 + 32.0, y + 1.5, z0), 0)
	var g_win := walk(Vector3(x0, y, z0 - 4.0), PI, 3.0)   # yaw PI: Blick nach +z, durch die Fensteroeffnung
	var g_door := walk(Vector3(x0 + 32.0, f.height_at(x0 + 32.0, z0 - 2.0), z0 - 2.0), PI, 3.0)
	print("METRIC rundbogen: Steinwand uid %d (Wandart '%s', gestuetzt %s), Turmwand uid %d (Wandart '%s', Hoehe %.1f m); Regen ueber dem Fenster gedeckt bis %.2f m (Fenster oben %.2f); Spieler vor dem Fenster z %.2f -> %.2f (Fensterebene %.2f), durch den Tuer-Rahmen z %.2f -> %.2f" % [aw, str(awp.get("frame", "")), str(awp.get("supported", false)), awt, str(awtp.get("frame", "")), tall, seal, yh + 3.0, z0 - 4.0, g_win["end"].z, z0 - 2.0, z0 - 2.0, g_door["end"].z])
	check("Rundbogen-Fenster ersetzt Stein- und Turmwand (in der Turmwand 5 m hoch)", aw > 0 and awt > 0 and b.piece_by_uid(1).is_empty() and b.piece_by_uid(13).is_empty() and absf(tall - 5.0) < 0.01, "")
	check("Rundbogen-Fenster deckt Regen (seals): Abdeckung ueber der Fensterflaeche bis zur Oberkante", seal >= yh + 3.0 - 0.01, "%.2f" % seal)
	check("Rundbogen-Fenster blockt den Spieler (kein Durchgehen); Gegenprobe Tuer-Rahmen laesst durch", g_win["end"].z < z0 - 2.0 and dr > 0 and g_door["end"].z > z0 + 0.5, "Fenster %.2f, Rahmen %.2f" % [g_win["end"].z, g_door["end"].z])
	# --- Zinnen: auf Steinwand ja, auf Holzwand nein
	var cr: int = b.place(&"crenel", Vector3(x0 + 12.0, y + 3.3, z0 + 0.2), 0)
	var cr2: int = b.place(&"crenel", Vector3(x0 + 16.0, y + 3.3, z0 + 0.2), 0)
	var crp := b.piece_by_uid(cr)
	var wood_plan := b._plan(&"crenel", Vector3(x0 + 20.0, y + 3.3, z0 + 0.2), 0)
	print("METRIC zinnen: auf Steinwand uid %d/%d bei y %.2f (Wandkrone %.2f, gestuetzt %s); auf Holzwand: '%s'" % [cr, cr2, (crp.get("pos", Vector3.ZERO) as Vector3).y, y + 3.0, str(crp.get("supported", false)), wood_plan["message"]])
	check("Zinnen auf Steinwand gesetzt (auf der Krone, gestuetzt)", cr > 0 and cr2 > 0 and absf(crp["pos"].y - (y + 3.0)) < 0.01 and crp["supported"], "")
	check("Zinnen auf Holzwand abgelehnt mit 'Zinnen brauchen eine Steinwand darunter'", not wood_plan["ok"] and wood_plan["message"] == "Zinnen brauchen eine Steinwand darunter", wood_plan["message"])
	# --- Steinpfeiler: Tor aus zwei Pfeilern, Wand darauf
	var gx := x0 + 4.0
	var gz := z0 + 9.0
	var p1: int = b.place(&"stonepost", Vector3(gx - 2.0, f.height_at(gx - 2.0, gz) + 0.5, gz), 0)
	var p2: int = b.place(&"stonepost", Vector3(gx + 2.0, f.height_at(gx + 2.0, gz) + 0.5, gz), 0)
	var pp1 := b.piece_by_uid(p1)
	var ptop: float = pp1["pos"].y + Recipes.height(Recipes.find(&"stonepost")) if not pp1.is_empty() else 0.0
	var lintel := piece(300, &"stonewall", Vector3(gx, ptop, gz))
	var floating := piece(301, &"stonewall", Vector3(gx + 12.0, ptop + 1.0, gz))
	var all := b.pieces.duplicate()
	all.append(lintel)
	all.append(floating)
	b.restore(all, b._next_uid)
	await frames(2)
	var lin := b.piece_by_uid(300)
	var flo := b.piece_by_uid(301)
	print("METRIC steinpfeiler: uid %d/%d, Oberkante %.2f; Wand darauf gestuetzt %s; Gegenprobe frei schwebend gestuetzt %s" % [p1, p2, ptop, str(lin.get("supported", false)), str(flo.get("supported", true))])
	check("Steinpfeiler traegt die gestapelte Wand (Stuetzpruefung); Gegenprobe ohne Pfeiler nicht", p1 > 0 and p2 > 0 and lin["supported"] and not flo["supported"], "")
	all = b.pieces.filter(func(q): return q["uid"] != 301)
	b.restore(all, b._next_uid)
	# --- Steinstufe: auf ebenem Grund, der Spieler steigt 0,25 m hoch, bleibt oben stehen und geht wieder herunter (beide Richtungen)
	# T459: Der Platz war nicht eben (Anlauf hoeher als die Stufe, dahinter 0,2 m tiefer); der "groesste Abstand zum Boden" mass den Fall hinter der
	# Stufe. Jetzt wird der Grund unter der Stufe eingeebnet.
	var sx := x0 + 12.0
	var sz := z0 + 9.0
	var flat := f.height_at(sx, sz)
	var n := f.config.resolution
	for j in n:
		for i in n:
			if absf((i - n * 0.5) * f.cell - sx) < 6.0 and absf((j - n * 0.5) * f.cell - sz) < 9.0:
				f.heights[j * n + i] = flat
	var st: int = b.place(&"stonestep", Vector3(sx, flat + 0.3, sz), 0)
	var stp := b.piece_by_uid(st)
	var pl: PlayerController = w.player
	var step_h: float = stp["pos"].y + 0.25 - flat if not stp.is_empty() else -1.0
	var bumpy := 0.0
	for k in range(-40, 41):
		bumpy = maxf(bumpy, absf(f.height_at(sx, sz + k * 0.1) - flat))
	check("Steinstufe: Probeplatz eben (4 m davor und dahinter), Oberkante 0,25 m ueber dem Grund", bumpy < 0.01 and absf(step_h - 0.25) < 0.01, "uneben %.3f m, Oberkante %.3f m" % [bumpy, step_h])
	for dir in [[1.0, PI, "von Sueden"], [-1.0, 0.0, "von Norden"]]:
		var s: float = dir[0]
		pl.position = Vector3(sx, flat, sz - 2.0 * s)
		pl.velocity = Vector3.ZERO
		pl.yaw = dir[1]
		pl.rotation.y = dir[1]
		var start := pl.position.y - flat
		var i := 0
		while i < 120 and (pl.position.z - sz) * s < 0.0:   # mit W bis zur Stufenmitte
			pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
			i += 1
		var lo := 1e9
		var hi := -1e9
		for k in 60:   # 1 s ohne Taste oben stehen
			pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
			if k >= 20:
				lo = minf(lo, pl.position.y - flat)
				hi = maxf(hi, pl.position.y - flat)
		var rest_dz := absf(pl.position.z - sz)
		for k in 40:   # weiter und hinunter (rund 3 m, im eingeebneten Bereich)
			pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		var beyond := (pl.position.z - sz) * s
		var down := pl.position.y - flat
		print("METRIC steinstufe %s: Start %.3f m, oben %.3f..%.3f m (%.2f m neben der Mitte), danach %.2f m hinter der Mitte auf %.3f m" % [dir[2], start, lo, hi, rest_dz, beyond, down])
		check("Steinstufe %s: Spieler steigt 0,25 m hoch und steht oben (schwebt nicht)" % dir[2], st > 0 and absf(start) < 0.01 and rest_dz < 0.5 and absf(lo - step_h) < 0.02 and absf(hi - step_h) < 0.02, "%.3f..%.3f m" % [lo, hi])
		check("Steinstufe %s: geht darueber hinweg und steht wieder auf dem Grund" % dir[2], beyond > 1.2 and absf(down) < 0.02, "%.2f m weiter, %.3f m" % [beyond, down])
	# --- Bildzeit mit/ohne Steinbau (Renderzeit des Viewports, abwechselnde Bloecke)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = Vector3(x0 + 10.0, y + 13.0, z0 + 30.0)   # von der Gegenseite, erhoeht (freie Sicht ueber die Baustelle)
	cam.look_at(Vector3(x0 + 14.0, y + 2.0, z0 + 2.0))
	cam.current = true
	await frames(4)
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var t_on := []
	var t_off := []
	var t_off2 := []
	var new_uids := b.pieces.filter(func(q): return ids.has(q["id"])).map(func(q): return int(q["uid"]))
	for blk in 36:
		var kind: int = [0, 1, 2, 2, 1, 0][blk % 6]
		for u in new_uids:
			(b._nodes[u] as Node3D).visible = kind == 0
		await frames(2)
		for k in 4:
			await RenderingServer.frame_post_draw
			[t_on, t_off, t_off2][kind].append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.viewport_get_measured_render_time_gpu(vp))
	for u in new_uids:
		(b._nodes[u] as Node3D).visible = true
	RenderingServer.viewport_set_measure_render_time(vp, false)
	for a in [t_on, t_off, t_off2]:
		a.sort()
	var m_on: float = t_on[t_on.size() / 2]
	var m_off: float = t_off[t_off.size() / 2]
	var m_off2: float = t_off2[t_off2.size() / 2]
	var delta := absf(m_on - m_off) / m_off
	print("METRIC bildzeit (Renderzeit, Median je 48 Bilder, ABCCBA): mit den neuen Teilen %.2f ms, ohne %.2f ms, Delta %.1f %%; Gegenprobe ohne/ohne Rauschen %.1f %%" % [m_on, m_off, delta * 100.0, absf(m_off2 - m_off) / m_off * 100.0])
	check("Bildzeit-Delta mit den neuen Teilen < 3 %", delta < 0.03, "%.1f %%" % (delta * 100.0))
	# --- Render 132
	await frames(3)
	var r := await shot()
	r.save_png(ProjectSettings.globalize_path("res://renders/132_steinbau.png"))
	print("INFO Render renders/132_steinbau.png (Steinhaus mit Grat und Rundbogen-Fenster, Zinnenmauer, Turmwand mit Fenster, Tor aus Pfeilern, Steinstufe)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
