extends SceneTree

## T513: Koop, ECHTER Hub (kopflos, gesteuert von tools/local_module_check.sh). (a) Erz nach der Ueberfahrt zur Nachbarinsel und zurueck;
## (b) vom Hub abgelehnte Module: Rechtsklick entfernt sie ohne Material, online wie offline, nach neuem Verbinden sind sie weg; Verschieben/Ersetzen sagt warum nicht;
## (c) nach einem resync des Hubs sind sie noch zu sehen und tragen. Gegenprobe alter Stand: (b) rot.

var fails := 0
var sync := ""
var w: Node
var b: Builder

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func until(cond: Callable, s := 20.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0 and not cond.call():
		await process_frame
	return cond.call()

func secs(s: float) -> void:
	await create_timer(s).timeout

func touch(name: String) -> void:
	FileAccess.open(sync.path_join(name), FileAccess.WRITE).store_string("1")

func locals() -> Array:
	return b.pieces.filter(func(p): return p.get("local_only", false))

func kept() -> int:
	return (w._local_only as Array).size()

func goods() -> int:
	return w.inventory.items.values().reduce(func(x, y): return int(x) + int(y), 0)

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame
		await process_frame

## 2,5 m neben die Decke stellen, hinauf auf ihre Mitte sehen. Baumodus an.
func aim_at(pc: Dictionary) -> void:
	var q: Vector3 = pc["pos"]
	w.player.position = Vector3(q.x, w.terrain.height_at(q.x, q.z + 2.5) + 0.1, q.z + 2.5)
	w.player.velocity = Vector3.ZERO
	w.player.yaw = 0.0
	w.player.rotation.y = 0.0
	w.player.pitch = atan2(q.y + 0.1 - (w.player.position.y + 1.6), 2.5)
	w.player.camera.rotation.x = w.player.pitch
	b.force_captured = true
	b.select(&"wall")
	b.active = true
	await secs(0.3)

func right_click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame
		await process_frame

func hub_away() -> void:
	touch("down")
	await until(func(): return not w.hub.online and not b.net_active)

func hub_back() -> void:
	touch("up")
	await until(func(): return w.hub.online and b.net_active, 40.0)
	await until(func(): return b.journal.is_empty() and w._replay_pending.is_empty())
	await secs(1.0)

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	sync = a[a.find("--sync") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	b = w.builder
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	await until(func(): return w.hub != null and w.hub.online, 10.0)
	check("am Hub", w.hub != null and w.hub.online)
	if w.hub == null:
		quit(1)
		return

	# ---- drei Decken ohne Wand, die der Hub ablehnt ("ohne Halt"), auf dem echten Weg: Journal, Hub weg und wieder da
	var sp: Vector2 = w.terrain.find_spawn()
	await hub_away()
	for i in 3:
		var at := Vector3(sp.x + 6.0 * i, 0.0, sp.y + 6.0)
		at.y = snappedf(w.terrain.height_at(at.x, at.z), 0.25) + 3.0
		b.journal.append({"op": "place", "seg": b.seg, "local_uid": 7001 + i, "id": "ceiling", "pos": [at.x, at.y, at.z], "rot": 0, "cell": Builder.cell_key(&"ceiling", at, 0)})
	w._journal_save()
	await hub_back()
	check("Aufbau: drei abgelehnte Decken stehen nur hier", locals().size() == 3 and kept() == 3, "%d sichtbar, %d vermerkt" % [locals().size(), kept()])
	if locals().size() < 3:
		return done()

	# ---- (c) resync
	var got := [0]
	w.hub.message.connect(func(d): got[0] += int(d.get("t", "") == "resync"))
	w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 40}
	touch("edit")
	await secs(1.0)
	var fl := Vector3(sp.x - 12.0, 0.0, sp.y)
	fl.y = w.terrain.height_at(fl.x, fl.z)
	b.net_place.call(&"campfire", fl, 0, -1)
	await until(func(): return got[0] > 0, 60.0)
	await secs(0.5)
	check("(c) resync: die abgelehnten Decken sind noch da, mit Knoten", got[0] > 0 and locals().size() == 3 and locals().all(func(p): return b._nodes.has(int(p["uid"])) and (b._nodes[int(p["uid"])] as Node3D).is_visible_in_tree()), "%d resync, %d sichtbar" % [got[0], locals().size()])

	# ---- (b) Verschieben und Ersetzen sagen warum nicht
	var one: Dictionary = locals()[0]
	await aim_at(one)
	await key(KEY_F)
	check("(b) F (verschieben) geht nicht und sagt warum", b.moving_uid == -1 and b.message.contains("nur bei dir"), "'%s'" % b.message)
	var wp := Vector3(sp.x - 6.0, 0.0, sp.y + 6.0)
	wp.y = snappedf(w.terrain.height_at(wp.x, wp.z), 0.25)
	w._keep_local({"op": "place", "seg": b.seg, "id": "wall", "pos": [wp.x, wp.y, wp.z], "rot": 0})   # eine abgelehnte Wand fuer den Tuer-Rahmen
	var wuid := int(b.pieces.back()["uid"])
	var n0: int = b.pieces.size()
	var r: int = b.place(&"door", wp + Vector3(0, 1, 0), 0)
	check("(b) Tuer-Rahmen hinein geht nicht und sagt warum", r == -1 and b.pieces.size() == n0 and b.message.contains("nur bei dir"), "%d '%s'" % [r, b.message])
	b.remove(wuid)

	# ---- (b) online abreissen
	await aim_at(one)
	var g0 := goods()
	await right_click()
	await secs(1.5)
	check("(b) online: Rechtsklick entfernt sie, kein Material", locals().size() == 2 and kept() == 2 and goods() == g0, "%d sichtbar, %d vermerkt, Material %+d, '%s'" % [locals().size(), kept(), goods() - g0, w.ui._flash])

	# ---- (b) offline abreissen
	await hub_away()
	var two: Dictionary = locals()[0]
	await aim_at(two)
	g0 = goods()
	await right_click()
	await secs(0.5)
	check("(b) offline: Rechtsklick entfernt sie, kein Material, nichts fuer den Hub", locals().size() == 1 and kept() == 1 and goods() == g0 and b.journal.is_empty(), "%d sichtbar, %d vermerkt, Material %+d, Journal %d" % [locals().size(), kept(), goods() - g0, b.journal.size()])
	await hub_back()
	check("(b) neu verbunden: abgerissene bleiben weg, die dritte steht", locals().size() == 1 and kept() == 1, "%d sichtbar, %d vermerkt" % [locals().size(), kept()])
	b.active = false

	# ---- (a) Erz nach der Ueberfahrt
	w.segments.force_switch(Vector2i(1, 0))
	await until(func(): return w.segments.cur == Vector2i(1, 0) and w.hub_seg_states > 0, 40.0)
	await secs(3.0)
	var out_ok: bool = w.ore.mine_request.get_connections().size() == 1
	var states: int = w.hub_seg_states
	w.segments.force_switch(Vector2i.ZERO)   # 1_0 hat keine Hoehle: abbauen wieder zu Hause, dort war die Ader im Befund tot
	await until(func(): return w.segments.cur == Vector2i.ZERO and w.hub_seg_states > states, 40.0)
	await secs(2.0)
	var ore: Ore = w.ore
	check("(a) nach der Ueberfahrt und wieder zu Hause hoert der Hub auf die Adern", out_ok and ore.mine_request.get_connections().size() == 1 and ore.hub_mode, "%s, %d Verbindungen" % [out_ok, ore.mine_request.get_connections().size()])
	var cv: Dictionary = {}
	for c: Dictionary in w.caves.caves:
		if not (c["veins"] as Array).is_empty():
			cv = c
			break
	if cv.is_empty():
		check("(a) Hoehle mit Ader zu Hause", false)
		return done()
	var ci := int(cv["id"])
	var vi := int(cv["veins"][0]["vein"])
	w.hand.owned[&"pickaxe"] = true
	w.hand.current = &"pickaxe"
	var before := goods()
	var left := ore.left_of(ci, vi)
	ore.mine(ci, vi)
	await until(func(): return goods() > before, 10.0)
	check("(a) ein Stueck Erz kommt an, die Ader zeigt eins weniger", goods() == before + 1 and ore.left_of(ci, vi) == left - 1, "Gepaeck %+d, Ader %d -> %d" % [goods() - before, left, ore.left_of(ci, vi)])
	done()

func done() -> void:
	print("LOKALMODUL %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)
