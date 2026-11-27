extends SceneTree

## T187: Heimkehr-Stein (Seed 1337, kleine Welt). Bau ueber Builder.place: ohne Wolfsfell abgelehnt mit dem fehlenden Stueck in der Meldung, mit allen
## drei Trophaeen gebaut. Splitter herstellen (einmalig), ohne Bindung kein Sprung ("Kein Heimstein gebunden"), binden. Echt nach (1,0), dort im Wasser
## abgelehnt, an Land zurueckspringen: Wirbel 1,5 s +-0,2 (Zeit von Hand, 1/60 s), danach in (0,0) 1,5 m vor dem Steinring +-0,2 m. Abklingzeit: nach
## 30 s abgelehnt, nach 61 s erlaubt. Im Kampf abgelehnt (jagende Kreatur <= 30 m). Bindung uebersteht Speichern/Laden. Bildzeit (10 Steine gegen keine,
## je Stein ein Zehntel) < 2 %. Renders 140_heimstein, 141_wirbel.
var fails := 0
var w: Node
var ws: Waystone
var cam: Camera3D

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

## Ebener Landpunkt nahe `near` (Hoehenunterschied im 3-m-Umkreis klein, sicher ueber dem Wasser).
func flat(near: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3(near.x, f.height_at(near.x, near.y), near.y)
	var bs := 1e9
	for dx in range(-60, 61, 4):
		for dz in range(-60, 61, 4):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 3.0:
				continue
			var h0 := f.height_at(c.x, c.y)
			var sp := 0.0
			for k in 8:
				sp = maxf(sp, absf(f.height_at(c.x + cos(k * 0.785) * 3.0, c.y + sin(k * 0.785) * 3.0) - h0))
			if sp < bs:
				bs = sp
				best = Vector3(c.x, h0, c.y)
	return best

func stand(p: Vector3) -> void:
	var pl: PlayerController = w.player
	pl.position = p
	pl.velocity = Vector3.ZERO
	for i in 3:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)

## Wirbel von Hand bis zur Ankunft (1/60 s); gibt die Dauer zurueck. `mid` = Callable, die bei der Haelfte einmal laeuft (Render).
func run_whirl(mid: Callable = Callable()) -> float:
	var t := 0.0
	var did_mid := false
	while ws.whirl_t >= 0.0 and t < 5.0:
		ws.advance(1.0 / 60.0)
		t += 1.0 / 60.0
		if not did_mid and t >= 0.75 and mid.is_valid():
			did_mid = true
			await mid.call()
	return ws.last_jump_s

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var pl: PlayerController = w.player
	pl.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(19.2)   # Abendlicht: das Glimmen ist zu sehen
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.creatures.set_process(false)
	ws = w.waystone
	ws.set_process(false)   # Zeit von Hand
	var b: Builder = w.builder
	var inv: Inventory = w.inventory
	w.pois.funde[&"zimmermannsplan"] = true
	var site := flat(w.terrain.find_spawn())
	stand(site + Vector3(0, 0, 2.2))   # in Reichweite von E (2,6 m)
	# --- Bau: ohne Wolfsfell abgelehnt, mit allen drei gebaut
	inv.items = {&"stone": 20, &"shadow_tooth": 2, &"stone_shard": 1, &"fiber": 5, &"wood": 5}
	var u0: int = b.place(&"waystone", site + Vector3(0, 0.1, 0), 0)
	var msg0 := b.message
	inv.items[&"wolf_pelt"] = 1
	var uid: int = b.place(&"waystone", site + Vector3(0, 0.1, 0), 0)
	var sp: Dictionary = b.piece_by_uid(uid)
	print("METRIC bau: ohne Wolfsfell uid %d '%s'; mit allen drei uid %d bei %s; danach Wolfsfell %d, Schattenzahn %d, Steinsplitter %d, Stein %d" % [u0, msg0, uid, str((sp.get("pos", Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.01)), inv.count(&"wolf_pelt"), inv.count(&"shadow_tooth"), inv.count(&"stone_shard"), inv.count(&"stone")])
	check("Bau nur mit allen drei Trophaeen: ohne Wolfsfell abgelehnt ('Fehlt: Wolfsfell 1'), mit allen gebaut (Kosten abgezogen)", u0 < 0 and msg0.contains("Wolfsfell") and uid > 0 and inv.count(&"wolf_pelt") == 0 and inv.count(&"stone_shard") == 0 and inv.count(&"stone") == 14, msg0)
	# --- ohne Splitter / ohne Bindung
	var r_noshard := ws.start_jump()
	var off := ws.offers()
	var r_craft := ws.use_stone(uid)
	var r_craft2 := ws.craft_shard()
	var r_nobind := ws.start_jump()
	check("Angebot am Stein (E) vorhanden: 'Splitter herstellen'", not off.is_empty() and str(off[0]["text"]).begins_with("Splitter herstellen"), str(off))
	print("METRIC splitter: Angebot am Stein '%s'; ohne Splitter '%s'; herstellen '%s' (Splitter %d, Schattenzahn %d, Faser %d, Holz %d); zweites Mal '%s'; ohne Bindung '%s'" % [off[0]["text"] if not off.is_empty() else "-", r_noshard, r_craft, inv.count(Waystone.SHARD), inv.count(&"shadow_tooth"), inv.count(&"fiber"), inv.count(&"wood"), r_craft2, r_nobind])
	check("Splitter am Stein herstellen (1 Schattenzahn, 2 Faser, 1 Holz), nur einmal", inv.count(Waystone.SHARD) == 1 and inv.count(&"shadow_tooth") == 0 and inv.count(&"fiber") == 3 and inv.count(&"wood") == 4 and r_craft2 == "Du hast schon einen Splitter", r_craft)
	check("Ohne Bindung abgelehnt: 'Kein Heimstein gebunden', kein Sprung", r_nobind == "Kein Heimstein gebunden" and ws.whirl_t < 0.0, r_nobind)
	var r_bind := ws.use_stone(uid)
	check("Splitter an den Heimstein gebunden", ws.bindings.size() == 1 and int(ws.bound()["uid"]) == uid, r_bind)
	# --- Render 140: der Stein im Abendlicht
	cam = Camera3D.new()
	cam.fov = 55.0
	w.add_child(cam)
	cam.look_at_from_position(site + Vector3(2.6, 1.9, 3.2), site + Vector3(0, 0.3, 0))
	cam.current = true
	w._hud_layer.visible = false
	ws.advance(1.2)   # Glimmen auf einem hellen Punkt
	await frames(4)
	(await shot()).save_png(ProjectSettings.globalize_path("res://renders/140_heimstein.png"))
	cam.current = false
	pl.camera.current = true
	w._hud_layer.visible = true
	# --- Speichern/Laden der Bindung
	var dd: Dictionary = JSON.parse_string(JSON.stringify(ws.to_dict()))
	var saved := ws.bindings.duplicate(true)
	ws.restore({})
	ws.restore(dd)
	check("Bindung uebersteht Speichern/Laden", ws.bindings.size() == 1 and ws.bindings[0]["seg"] == saved[0]["seg"] and int(ws.bindings[0]["uid"]) == uid and (ws.bindings[0]["pos"] as Vector3).distance_to(saved[0]["pos"]) < 0.01, str(dd))
	# --- echt nach (1,0)
	var sg: Segments = w.segments
	pl.position = Vector3(sg.spacing * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	var t0 := Time.get_ticks_msec()
	while sg.switches < 1 and Time.get_ticks_msec() - t0 < 150000:
		await process_frame
	await frames(5)
	w.creatures.set_process(false)
	pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var r_water := ws.start_jump()
	var land := flat(w.terrain.find_spawn())
	stand(land)
	var seg_before := sg.cur
	var r_go := ws.start_jump()
	var wcam := Camera3D.new()
	w.add_child(wcam)
	var dur := await run_whirl(func():
		wcam.look_at_from_position(pl.global_position + Vector3(3.5, 2.2, 3.5), pl.global_position + Vector3(0, 1.2, 0))
		wcam.current = true
		w._hud_layer.visible = false
		await frames(2)
		(await shot()).save_png(ProjectSettings.globalize_path("res://renders/141_wirbel.png"))
		wcam.current = false
		pl.camera.current = true
		w._hud_layer.visible = true)
	await frames(3)
	var stone_now: Dictionary = b.piece_by_uid(uid)
	var want := Waystone.front_point(stone_now.get("pos", Vector3.ZERO), int(stone_now.get("rot", 0)))
	var dist := Vector2(pl.position.x - want.x, pl.position.z - want.z).length()
	var from_ring := Vector2(pl.position.x - stone_now.get("pos", Vector3.ZERO).x, pl.position.z - stone_now.get("pos", Vector3.ZERO).z).length() - Waystone.RING_R
	print("METRIC sprung: in %s im Wasser '%s'; an Land '%s'; Wirbel %.3f s; Segment %s -> %s; Spieler %.2f m vom Zielpunkt, %.2f m vor dem Steinring" % [sg.key_of(seg_before), r_water, r_go, dur, sg.key_of(seg_before), sg.key_of(sg.cur), dist, from_ring])
	check("Im Wasser abgelehnt", r_water == "Nicht im Wasser", r_water)
	check("Von (1,0) zurueck: Wirbel 1,5 s +-0,2, danach in (0,0) 1,5 m vor dem Stein +-0,2 m", seg_before == Vector2i(1, 0) and r_go == "" and absf(dur - 1.5) <= 0.2 and sg.cur == Vector2i.ZERO and not stone_now.is_empty() and dist <= 0.2, "%.3f s, %.2f m" % [dur, dist])
	# --- Abklingzeit
	var r_cd0 := ws.start_jump()
	ws.advance(30.0)
	var r_cd30 := ws.start_jump()
	var st30 := ws.status_text()
	ws.advance(31.0)
	var r_cd61 := ws.start_jump()
	var ok61 := r_cd61 == "" and ws.whirl_t >= 0.0
	await run_whirl()
	print("METRIC abklingzeit: sofort '%s', nach 30 s '%s' (Gepaeck '%s'), nach 61 s '%s'" % [r_cd0, r_cd30, st30, r_cd61])
	check("Abklingzeit: nach 30 s abgelehnt, nach 61 s erlaubt", r_cd30.begins_with("Der Heimstein ruht noch") and ok61, r_cd30)
	# --- im Kampf
	ws.advance(61.0)
	var cr: Dictionary = w.creatures.list[0] if not w.creatures.list.is_empty() else {}
	var r_fight := "-"
	if not cr.is_empty():
		var old_state: StringName = cr["state"]
		var old_pos: Vector3 = cr["pos"]
		cr["state"] = &"chase"
		cr["pos"] = pl.position + Vector3(10.0, 0, 0)
		r_fight = ws.start_jump()
		cr["state"] = old_state
		cr["pos"] = old_pos
	print("METRIC kampf: jagende Kreatur 10 m entfernt -> '%s'" % r_fight)
	check("Im Kampf abgelehnt", r_fight == "Nicht im Kampf" and ws.whirl_t < 0.0, r_fight)
	# --- Bildzeit: 10 Steine sichtbar gegen unsichtbar (je Stein ein Zehntel)
	var extra := []
	var pieces := b.pieces.duplicate(true)
	for k in 9:
		pieces.append({"uid": 9000 + k, "id": &"waystone", "pos": stone_now["pos"] + Vector3(-12.0 + k * 3.0, 0, -6.0), "rot": 0, "supported": true})
	b.restore(pieces, b._next_uid)
	await frames(2)
	for p in b.pieces:
		if p["id"] == &"waystone":
			extra.append(b._nodes[p["uid"]])
	cam.look_at_from_position(stone_now["pos"] + Vector3(0, 4.0, 10.0), stone_now["pos"] + Vector3(0, 0.5, -3.0))
	cam.current = true
	await frames(4)
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var d_on := []
	var d_noise := []
	for cyc in 40:
		var v := []
		for kind in [0, 1, 2]:
			for n in extra:
				(n as Node3D).visible = kind == 0
			ws.advance(0.1)
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			v.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.viewport_get_measured_render_time_gpu(vp))
		var ref: float = (v[1] + v[2]) * 0.5
		d_on.append((v[0] - ref) / ref)
		d_noise.append((v[2] - v[1]) / ref)
	RenderingServer.viewport_set_measure_render_time(vp, false)
	for n in extra:
		(n as Node3D).visible = true
	d_on.sort()
	d_noise.sort()
	var dn: float = d_on[d_on.size() / 2]
	var per := dn / float(extra.size())
	print("METRIC bildzeit (40 Zyklen an/aus/aus, Median der Paardifferenzen): %d Steine %+.2f %% -> je Stein %+.3f %%; Gegenprobe aus/aus %+.2f %%" % [extra.size(), dn * 100.0, per * 100.0, float(d_noise[d_noise.size() / 2]) * 100.0])
	check("Bildzeit-Delta < 2 % (je Stein)", extra.size() == 10 and absf(per) < 0.02, "%.3f %%" % (absf(per) * 100.0))
	print("INFO Renders renders/140_heimstein.png (Stein im Abendlicht), renders/141_wirbel.png (Wirbel bei 0,75 s)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
