extends SceneTree

## T507: Beim Beenden im Koop geht nichts verloren. ECHTER Hub, gesteuert von tools/leave_save_check.sh; je Schritt (--step) ein eigener Prozess.
## tausch: 5 von 12 Holz liegen als Pfand, Fenster zu -> nachher: 12 Holz. sturz: dasselbe, aber nur der Autosave, dann kill -9.
## offline: Hub weg, Boden gebaut, 20 Holz gesammelt, Fenster zu -> danach: Holz vollstaendig, Boden im Hub.
## spaeter: gespeichert, gesammelt, NOCH ein Boden, kill -9 -> das Journal ist juenger und gilt.

const WOOD := 12
const START := 30
var fails := 0
var sync := ""
var w: Node
var bert_link: HubLink
var bert: Node
var bert_inv := Inventory.new()

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func until(cond: Callable, s := 15.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0 and not cond.call():
		await process_frame
	return cond.call()

func tap(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func touch(name: String, text := "1") -> void:
	var f := FileAccess.open(sync.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()

func wood() -> int:
	return w.inventory.count(&"wood")

func close_window() -> void:
	print("INFO Fenster zu")
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)   # die Welt speichert und beendet selbst
	await create_timer(20.0).timeout
	check("die Welt beendet sich selbst", false)
	quit(1)

## Bert 2,5 m daneben; Anna fragt mit H, waehlt 5 Holz, bestaetigt mit Enter: 5 liegen im Pfand, Bert bestaetigt nicht.
func pledge() -> void:
	bert_link = HubLink.new()
	root.add_child(bert_link)
	bert_link.open("127.0.0.1", w.hub.port, "Bert", "testwelt", "test", {}, "bbbb2222")
	await bert_link.wait_welcome(6.0)
	bert = load("res://scripts/trade.gd").new()
	bert.inventory = bert_inv
	bert.my_id = bert_link.my_id
	root.add_child(bert)
	bert.set_process_input(false)
	bert.send_msg.connect(func(m): bert_link.send(m))
	bert_link.message.connect(func(d): bert.on_message(d))
	w.inventory.items = {&"wood": WOOD}
	bert_inv.items = {&"bread": 4}
	var q: Vector3 = w.player.global_position + Vector3(2.5, 0, 0)
	bert_link.send({"t": "pos", "x": q.x, "y": q.y, "z": q.z, "yaw": 0.0, "pitch": 0.0, "st": "walk", "lr": 0.0, "sh": false, "dw": false})
	await until(func(): return w.remote.id_by_name("Bert") > 0 and not w.trade.offers_for_hud().is_empty())
	await create_timer(1.0).timeout
	w.trade.request(w.remote.id_by_name("Bert"), "Bert")
	await until(func(): return bert.phase == &"ask")
	bert.accept()
	await until(func(): return bert.phase == &"open" and w.trade.phase == &"open")
	for i in 5:
		await tap(KEY_UP)
	bert.choose_item(1)
	await until(func(): return w.trade.both_offer() and int(w.trade.my_offer().get("n", 0)) == 5)
	await tap(KEY_ENTER)
	await until(func(): return w.trade.ok_ids.has(w.trade.my_id))
	check("5 Holz liegen im Pfand", int(w.trade.escrow.get("n", 0)) == 5 and wood() == WOOD - 5, "Bestand %d, Pfand %s" % [wood(), w.trade.escrow])

func flat_at(k: int) -> Vector3:
	var sp: Vector2 = w.terrain.find_spawn()
	return Vector3(sp.x + 6.0 * k, w.terrain.height_at(sp.x + 6.0 * k, sp.y), sp.y)

func floors() -> int:
	return w.builder.pieces.filter(func(p): return p["id"] == &"floor").size()

func _initialize() -> void:
	ToolGuard.watch(self, 170.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	sync = a[a.find("--sync") + 1]
	var step := a[a.find("--step") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	check(step + ": mit Hub verbunden", w.hub != null and w.hub.online, w._join_note)
	if w.hub == null:
		quit(1)
		return
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	var cost := int(Recipes.find(&"floor")["cost"][&"wood"])
	match step:
		"tausch":
			await pledge()
			await close_window()
		"sturz":
			await pledge()
			w.save_game(false)
			check("Autosave aendert den laufenden Tausch nicht", int(w.trade.escrow.get("n", 0)) == 5 and wood() == WOOD - 5 and w.trade.phase == &"open", "Bestand %d" % wood())
			touch("kill_me")
			await create_timer(60.0).timeout
		"nach_tausch", "nach_sturz":
			await create_timer(1.0).timeout
			check(step + ": alle %d Holz sind da, kein Brot" % WOOD, wood() == WOOD and w.inventory.count(&"bread") == 0, "%d Holz, %d Brot" % [wood(), w.inventory.count(&"bread")])
			quit(1 if fails > 0 else 0)
		"offline", "spaeter":
			w.inventory.items = {&"wood": START, &"stone": 40, &"fiber": 40}
			var had := floors()
			touch("down")
			await until(func(): return not w.hub.online and not w.builder.net_active, 20.0)
			var k := 0 if step == "offline" else 2
			var r: int = w.builder.place(&"floor", flat_at(k), 0)
			check(step + ": Boden ohne Hub gebaut", r >= 0 and w.builder.journal.size() == 1 and wood() == START - cost, "uid %d '%s', %d Holz" % [r, w.builder.message, wood()])
			await create_timer(1.5).timeout
			for i in 4:
				w.inventory.add(&"wood", 5)
			touch("soll", str(floors() - had))
			if step == "offline":
				await close_window()
			w.save_game(false)
			await create_timer(1.5).timeout
			w.inventory.add(&"wood", 7)
			var r2: int = w.builder.place(&"floor", flat_at(3), 0)
			check("spaeter: zweiter Boden", r2 >= 0 and w.builder.journal.size() == 2, "'%s'" % w.builder.message)
			touch("kill_me")
			await create_timer(60.0).timeout
		"nach_offline", "nach_altjournal", "nach_spaeter":
			var done := await until(func(): return w.builder.journal.is_empty() and w._replay_pending.is_empty(), 20.0)
			await create_timer(1.0).timeout
			var want := START - cost + 20
			var fl := 1
			if step == "nach_spaeter":
				want = START - 2 * cost + 27
				fl = 3
			check(step + ": Boden steht im Hub", done and floors() == fl, "%d Boeden (soll %d)" % [floors(), fl])
			check(step + ": Holz vollstaendig (soll %d)" % want, wood() == want, "%d Holz" % wood())
			quit(1 if fails > 0 else 0)
