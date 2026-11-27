extends SceneTree

## T188a: Hub-Zustand je Segment, mit drei echten Clients (Anna, Ben, Cara in einem Prozess, kleine Welt, Seed 1337) gegen einen eigenen Hub,
## den dieser Pruefstand selbst startet und neu startet (Startskript vom .sh: tools/segment_hub_check.sh).
## (1) Segmentwechsel mit 3 Clients: alle drei auf See am Wechselpunkt -> der Hub laesst zu, alle drei in (1, 0), jeder hat den Stand von (1, 0) (seg_state).
## (2) Cara kehrt nach (0, 0) zurueck (Pruefstand: Wechsel ohne Gruppe, das gibt es regulaer erst mit T193), meldet sich dort an.
## (3) Anna trifft in (1, 0) eine Kreatur: Ben (auch in 1, 0) sieht denselben Lebensstand (Abweichung 0); Cara in (0, 0) bekommt keinen Treffer, ihre
##     Kreatur mit derselben Nummer bleibt bei vollen Lebenspunkten (dieselbe Kreatur laeuft in (0, 0) nicht mit). Sichtbarkeit: Ben sieht Anna, nicht Cara.
## (4) Anna baut in (1, 0): Ben bekommt das Modul, Cara nicht.
## (5) Hub-Neustart (SIGTERM, neu starten): die Clients verbinden sich neu; Lebensstand der Kreatur und das Modul in (1, 0) sind wieder da, Caras (0, 0)
##     unveraendert. Speicherbedarf je Segment aus save.json.
var fails := 0
var base_args: PackedStringArray
var start_sh := ""
var data_dir := ""
var hub_pid := -1

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func wait_until(cond: Callable, timeout_s := 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func start_hub() -> void:
	hub_pid = OS.create_process("bash", [start_sh])
	await create_timer(1.0).timeout

func stop_hub() -> void:
	OS.execute("kill", ["-TERM", str(hub_pid)])
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(hub_pid) and Time.get_ticks_msec() - t0 < 10000:
		await create_timer(0.1).timeout

func new_world(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return w
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	return w

func at_sea(w: Node, x: float, z: float) -> void:
	w.player.riding = -1
	w.player.position = Vector3(x, w.terrain.water_level - 0.6, z)
	w.player.velocity = Vector3.ZERO

func cr_hp(w: Node, i: int) -> float:
	return float(w.creatures.list[i]["hp"]) if i >= 0 and i < w.creatures.list.size() else -1.0

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	var k := ua.find("--start-hub")
	start_sh = ua[k + 1]
	data_dir = ua[ua.find("--data") + 1]
	base_args = PackedStringArray()
	for i in ua.size():
		if i == k or i == k + 1 or ua[i] == "--data" or (i > 0 and ua[i - 1] == "--data"):
			continue
		base_args.append(ua[i])
	await start_hub()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	var c = await new_world("Cara", "cccc3333")
	var ws := [a, b, c]
	var conn: bool = await wait_until(func(): return a.hub != null and b.hub != null and c.hub != null and a.hub.online and b.hub.online and c.hub.online, 15.0)
	check("drei Clients mit dem Hub verbunden", conn, "")
	if not conn:
		await stop_hub()
		quit(1)
		return
	var chits := {"Cara": 0, "Ben": 0}
	c.hub.message.connect(func(d): if d.get("t", "") == "chit": chits["Cara"] += 1)
	b.hub.message.connect(func(d): if d.get("t", "") == "chit": chits["Ben"] += 1)
	# (1) Wechsel mit drei Clients
	var sa: Segments = a.segments
	var xs: float = sa.spacing * 0.5 + 450.0
	var st0: Array = ws.map(func(w): return w.hub_seg_states)
	at_sea(b, xs - 10.0, 4.0)
	at_sea(c, xs - 20.0, -4.0)
	at_sea(a, xs, 0.0)
	var all3: bool = await wait_until(func(): return ws.all(func(w): return w.segments.cur == Vector2i(1, 0)), 180.0)
	var got_state: bool = await wait_until(func(): return range(3).all(func(i): return ws[i].hub_seg_states > st0[i] and ws[i].creatures.hub_mode), 30.0)
	print("METRIC (1) Wechsel: %s; Segmentstaende %s -> %s; hub_mode %s; Kreaturen in 1_0 je Client %s" % [str(ws.map(func(w): return w.segments.cur_key())), str(st0), str(ws.map(func(w): return w.hub_seg_states)), str(ws.map(func(w): return w.creatures.hub_mode)), str(ws.map(func(w): return w.creatures.list.size()))])
	check("Segmentwechsel mit 3 Clients: alle drei in (1, 0), jeder hat den Stand von (1, 0) vom Hub", all3 and got_state, "")
	# (2) Cara zurueck nach (0, 0)
	c.segments.force_switch(Vector2i.ZERO)
	var csp: Vector2 = c.terrain.find_spawn()
	c.player.place_at(csp.x, csp.y)   # an Land in (0, 0): nicht mehr jenseits der Wechselgrenze (sonst setzt der Client offline allein wieder ueber)
	var c_home: bool = await wait_until(func(): return c.segments.cur == Vector2i.ZERO and c.creatures.hub_mode, 60.0)
	await create_timer(1.0).timeout
	var ida: int = b.remote.id_by_name("Anna")
	var idc: int = b.remote.id_by_name("Cara")
	var vis := [b.remote.figures[ida]["node"].visible, b.remote.figures[idc]["node"].visible, c.remote.figures[c.remote.id_by_name("Anna")]["node"].visible]
	print("METRIC (2) Cara in %s (hub_mode %s); Ben sieht Anna %s, Cara %s; Cara sieht Anna %s" % [c.segments.cur_key(), str(c.creatures.hub_mode), str(vis[0]), str(vis[1]), str(vis[2])])
	check("Cara in (0, 0) mit dem Stand von (0, 0); Ben sieht Anna, nicht Cara; Cara sieht Anna nicht", c_home and vis[0] and not vis[1] and not vis[2], str(vis))
	# (3) Anna trifft eine Kreatur in (1, 0)
	var ci := -1
	for i in a.creatures.list.size():
		var cr: Dictionary = a.creatures.list[i]
		if Creatures.kind_of(cr) == &"" and str(cr["state"]) != "dead" and i < c.creatures.list.size():
			ci = i
			break
	var cp: Vector3 = a.creatures.list[ci]["pos"]
	a.player.place_at(cp.x + 1.5, cp.z)
	b.player.place_at(cp.x + 4.0, cp.z + 3.0)
	await create_timer(1.0).timeout
	var hp0 := cr_hp(a, ci)
	var hc0 := cr_hp(c, ci)
	var cmax: float = Creatures.max_hp(c.creatures.list[ci])
	chits["Cara"] = 0
	chits["Ben"] = 0
	a.creatures.strike_request.emit(ci, 1)
	var hit: bool = await wait_until(func(): return cr_hp(a, ci) < hp0 and cr_hp(b, ci) < hp0, 10.0)
	await create_timer(1.0).timeout
	var ha := cr_hp(a, ci)
	var hb := cr_hp(b, ci)
	var hc := cr_hp(c, ci)
	print("METRIC (3) Kreatur %d in 1_0 (%s): vorher %.2f, Anna %.2f, Ben %.2f (Abweichung %.2f); Ben chit %d; Cara in 0_0 Kreatur %d: %.2f (voll %.2f, vorher %.2f), chit bei Cara %d" % [ci, Creatures.kind_of(a.creatures.list[ci]), hp0, ha, hb, absf(ha - hb), chits["Ben"], ci, hc, cmax, hc0, chits["Cara"]])
	check("Anna trifft in (1, 0): Ben sieht denselben Lebensstand (Abweichung 0)", hit and ha < hp0 and ha == hb and chits["Ben"] >= 1, "%.2f / %.2f" % [ha, hb])
	check("Dieselbe Kreatur laeuft in (0, 0) nicht mit: Cara bekommt keinen Treffer, Lebenspunkte voll", chits["Cara"] == 0 and hc == cmax and hc == hc0, "%.2f / %.2f" % [hc, cmax])
	# (4) Anna baut in (1, 0)
	var nb0: int = b.builder.pieces.size()
	var nc0: int = c.builder.pieces.size()
	a.inventory.items = {&"wood": 20}
	var bp: Vector3 = a.player.position + Vector3(0, 0, -4.0)
	bp.y = a.terrain.height_at(bp.x, bp.z)
	a.builder.place(&"floor", bp, 0)
	var built: bool = await wait_until(func(): return b.builder.pieces.size() == nb0 + 1, 10.0)
	await create_timer(1.0).timeout
	print("METRIC (4) Modul in 1_0: Anna %d, Ben %d (vorher %d), Cara in 0_0 %d (vorher %d)" % [a.builder.pieces.size(), b.builder.pieces.size(), nb0, c.builder.pieces.size(), nc0])
	check("Bauen in (1, 0): Ben bekommt das Modul, Cara in (0, 0) nicht", built and c.builder.pieces.size() == nc0, "")
	# (5) Hub-Neustart
	await create_timer(2.5).timeout   # Speicherverzoegerung abwarten ist nicht noetig (SIGTERM schreibt), aber Positionen sollen angekommen sein
	await stop_hub()
	var off: bool = await wait_until(func(): return not a.hub.online and not b.hub.online, 15.0)
	a.creatures.hub_mode = false
	var saved := JSON.parse_string(FileAccess.get_file_as_string(data_dir + "/testwelt/save.json")) as Dictionary
	await start_hub()
	var st1: Array = ws.map(func(w): return w.hub_seg_states)
	var back: bool = await wait_until(func(): return range(3).all(func(i): return ws[i].hub.online and ws[i].hub_seg_states > st1[i]), 40.0)
	await create_timer(1.0).timeout
	var ha2 := cr_hp(a, ci)
	var hb2 := cr_hp(b, ci)
	var hc2 := cr_hp(c, ci)
	var hs: Dictionary = saved.get("hub_segments", {})
	var s10: Dictionary = hs.get("1_0", {})
	var s00: Dictionary = hs.get("0_0", {})
	var saved_hp := float(s10.get("creatures", [])[ci].get("hp", -1)) if s10.get("creatures", []).size() > ci else -1.0
	var saved_hp0 := float(s00.get("creatures", [])[ci].get("hp", -1)) if s00.get("creatures", []).size() > ci else -1.0
	print("METRIC (5) Neustart: offline %s, wieder da %s; save.json 1_0 Kreatur %d hp %.2f, Module %d; 0_0 Kreatur %d hp %.2f; nach dem Neustart Anna %.2f, Ben %.2f, Cara (0_0) %.2f; Module Ben %d, Cara %d" % [str(off), str(back), ci, saved_hp, (s10.get("builder", {}).get("pieces", []) as Array).size(), ci, saved_hp0, ha2, hb2, hc2, b.builder.pieces.size(), c.builder.pieces.size()])
	check("Hub-Neustart: Lebensstand in (1, 0) bleibt (Anna = Ben = vorher), Modul bleibt, (0, 0) unveraendert", back and ha2 == ha and hb2 == ha and saved_hp == ha and hc2 == hc and b.builder.pieces.size() == nb0 + 1 and c.builder.pieces.size() == nc0, "%.2f %.2f %.2f" % [ha2, hb2, hc2])
	for key in hs:
		print("METRIC speicher je Segment: %s %d Bytes (Module %d, Kreaturen %d, Ponys %d, Beute %d)" % [key, JSON.stringify(hs[key]).to_utf8_buffer().size() + (JSON.stringify(saved.get("builder", {})).to_utf8_buffer().size() + JSON.stringify(saved.get("ponies", [])).to_utf8_buffer().size() if key == "0_0" else 0), (hs[key].get("builder", saved.get("builder", {}) if key == "0_0" else {}).get("pieces", []) as Array).size(), (hs[key].get("creatures", []) as Array).size(), (hs[key].get("ponies", saved.get("ponies", []) if key == "0_0" else []) as Array).size(), (hs[key].get("loot", {}) as Dictionary).size()])
	await stop_hub()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
