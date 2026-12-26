extends SceneTree

## T508: Der Inhalt von Schmelzofen, Backofen, Feld, Bienenkorb ueberlebt jedes Neuladen des Hub-Stands. ECHTER Hub, gesteuert von tools/hub_reload_check.sh.
## Schritt a: fuellen - Hub weg und wieder da (dazwischen offline ein zweiter Ofen gebaut und gefuellt) - andere Insel und zurueck - dreimal Bett -
## Erzader ohne Hub-Antwort - Fenster zu. Schritt b: neuer Prozess, neu beigetreten.

var fails := 0
var sync := ""
var w: Node
var b: Builder
var farm: Farm

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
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

func of(id: StringName) -> Array:
	return b.pieces.filter(func(p): return p["id"] == id)

func hive_id() -> StringName:
	for r: Dictionary in Recipes.ALL:
		if r.has("produces"):
			return r["id"]
	return &""

## Modul ueber den Hub setzen (dieselbe Nachricht, die das Baumenue schickt).
func put(id: StringName, at: Vector2) -> Dictionary:
	var n := of(id).size()
	b.net_place.call(id, Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y), 0, -1)
	await until(func(): return of(id).size() > n, 8.0)
	var l := of(id)
	check("Hub setzt %s" % id, l.size() == n + 1)
	return l[-1] if l.size() > n else {}

func amount(p: Dictionary) -> int:
	return int(p.get("in", 0)) + int(p.get("out", 0))

func contents(tag: String, smelters: int) -> void:
	var s := of(&"smelter")
	var sums := s.map(amount)
	sums.sort()
	check(tag + ": Oefen mit Inhalt (5%s Schuebe Eisen)" % (" und 1" if smelters == 2 else ""), sums == ([1, 5] if smelters == 2 else [5]), str(sums))
	check(tag + ": Restwaerme im Ofen (1 Torf heizt 10 Schuebe, 5 verbraucht = 5 uebrig)", s.any(func(p): return int(p.get("heat", 0)) == 5), str(s.map(func(p): return p.get("heat"))))
	var o := of(&"bakeoven")
	check(tag + ": Backofen 2 Schuebe", o.size() == 1 and int(o[0].get("in", 0)) == 2, "%s" % [o.map(func(p): return p.get("in"))])
	var fl := of(&"field")
	check(tag + ": Aussaat steht (Reife mindestens 12 h)", fl.size() == 1 and float(fl[0].get("grow", -1.0)) >= 12.0, "%s" % [fl.map(func(p): return p.get("grow"))])
	check(tag + ": Feld bleibt geduengt (T555)", fl.size() == 1 and fl[0].get("fert", false) == true, "%s" % [fl.map(func(p): return p.get("fert"))])
	var hv := of(hive_id())
	check(tag + ": Bienenkorb Wachs >= 3, Honig >= 2", hv.size() == 1 and float(hv[0].get("wax", 0)) >= 3.0 and float(hv[0].get("honey", 0)) >= 2.0, "%s" % [hv.map(func(p): return [p.get("wax"), p.get("honey")])])

func finish() -> void:
	quit(1 if fails > 0 else 0)

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	sync = a[a.find("--sync") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	b = w.builder
	farm = w.farm
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	check("mit Hub verbunden", w.hub != null and w.hub.online, w._join_note)
	if w.hub == null:
		return finish()
	if a[a.find("--step") + 1] == "b":
		await secs(2.0)
		contents("neu beigetreten", 2)
		# Grenzfall: Backofen und Bienenkorb gibt es am Hub nicht mehr (ein anderer hat sie abgebaut) - der eigene Inhalt kommt ins Gepaeck
		w.inventory.items = {}
		var left := b.pieces.filter(func(p): return p["id"] != &"bakeoven" and p["id"] != hive_id())
		w._restore_from_hub({"seg": [0, 0], "modules": left.map(func(p): return Savegame.record_of(p, "0_0")), "next_uid": 100})
		check("verschwunden am Hub: Mehl 4, Wasser 2, Wachs 3, Honig 2 zurueck", w.inventory.count(&"flour") == 4 and w.inventory.count(&"water") == 2 and w.inventory.count(&"wax") == 3 and w.inventory.count(&"honey") == 2 and of(&"bakeoven").is_empty(), str(w.inventory.items))
		return finish()
	# ---- Module ueber den Hub, Inhalt ueber dieselbe Funktion wie E
	var sp: Vector2 = w.terrain.find_spawn()
	var inv: Inventory = w.inventory
	inv.items = {&"wood": 200, &"stone": 200, &"fiber": 200}
	b.funde[&"verwitterte_karte"] = true
	var bench := await put(&"workbench", sp + Vector2(4, 0))
	var smelt := await put(&"smelter", sp + Vector2(8, 0))
	var oven := await put(&"bakeoven", sp + Vector2(12, 0))
	var field := await put(&"field", sp + Vector2(16, 0))
	var hive := await put(hive_id(), sp + Vector2(20, 0))
	var bed := await put(&"bed", sp + Vector2(24, 0))
	if [bench, smelt, oven, field, hive, bed].any(func(p): return p.is_empty()):
		return finish()
	inv.items = {&"iron_ore": 15, &"peat": 2, &"flour": 4, &"water": 2, &"seed": 1}
	farm.use(int(smelt["uid"]))
	farm.use(int(oven["uid"]))
	farm.use(int(field["uid"]))   # T555: das erste E duengt (1 Torf), das zweite saet
	farm.use(int(field["uid"]))
	field["grow"] = 12.0
	hive["wax"] = 3.0
	hive["honey"] = 2.0
	check("gefuellt: alles aus dem Gepaeck", inv.count(&"iron_ore") == 0 and inv.count(&"peat") == 0 and inv.count(&"flour") == 0 and inv.count(&"seed") == 0, str(inv.items))
	contents("gefuellt", 1)
	# ---- Hub weg, offline ein zweiter Ofen, Hub wieder da
	touch("down")
	await until(func(): return not w.hub.online and not b.net_active)
	inv.items = {&"wood": 40, &"stone": 40, &"fiber": 40, &"iron_ore": 3}
	w.player.position = (bench["pos"] as Vector3) + Vector3(0, 0.2, 1.5)
	await secs(0.5)
	var at := sp + Vector2(8, 6)
	var u2: int = b.place(&"smelter", Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y), 0)
	check("offline zweiter Ofen", u2 > 0, "uid %d '%s'" % [u2, b.message])
	if u2 > 0:
		farm.use(u2)
	touch("up")
	await until(func(): return w.hub.online and b.net_active, 40.0)
	await until(func(): return b.journal.is_empty() and w._replay_pending.is_empty())
	await secs(1.0)
	contents("nach dem Abriss", 2)
	check("nach dem Abriss: kein Erz doppelt im Gepaeck", inv.count(&"iron_ore") == 0, "%d" % inv.count(&"iron_ore"))
	# ---- andere Insel und zurueck
	w.segments.force_switch(Vector2i(1, 0))
	await until(func(): return w.hub_seg_states > 0 and w.segments.cur == Vector2i(1, 0))
	await secs(3.0)
	check("auf 1_0 liegt nichts von zu Hause", of(&"smelter").is_empty())
	w.segments.force_switch(Vector2i.ZERO)
	var states: int = w.hub_seg_states
	await until(func(): return w.hub_seg_states > states)
	await secs(1.0)
	contents("nach der Inselfahrt", 2)
	# ---- dreimal Bett
	w.weather.set_process(false)
	field = of(&"field")[0]
	field["grow"] = 0.0
	var beds := of(&"bed")
	var t0: float = w.time_of_day.total_hours()
	var hours := []
	for i in 3:
		b.sleep_in(int(beds[0]["uid"]))
		await secs(4.0)   # mehrere Zeitmeldungen des Hubs
		hours.append(snappedf(w.time_of_day.total_hours() - t0, 0.1))
		if i == 0:
			var g1 := float(of(&"field")[0]["grow"])
			check("einmal Bett: Reife = 1,3 x vergangene Uhrzeit (T555 geduengt)", hours[0] > 5.0 and absf(g1 - 1.3 * float(hours[0])) < 0.5, "+%.1f h, Uhr +%.1f h" % [g1, hours[0]])
	var grown := float(of(&"field")[0]["grow"])
	var gone: float = w.time_of_day.total_hours() - t0
	var due := minf(1.3 * gone, Farm.GROW_H)
	check("dreimal Bett: jeder Schlaf bringt den naechsten Morgen und bleibt", hours[1] - hours[0] > 20.0 and hours[2] - hours[1] > 20.0 and absf(float(w.time_of_day.hour) - 6.0) < 0.5, "Vorsprung %s h, Uhr %.2f" % [hours, w.time_of_day.hour])
	check("dreimal Bett: Reife = 1,3 x vergangene Uhrzeit, hoechstens reif", absf(grown - due) < 0.5, "+%.1f h, Uhr +%.1f h" % [grown, gone])
	# ---- Erzader: Antwort des Hubs bleibt aus
	var ore: Ore = w.ore
	var c: Dictionary = w.caves.caves[0]
	var ci := int(c["id"])
	var vi := int(c["veins"][0]["vein"])
	w.hand.owned[&"pickaxe"] = true
	w.hand.current = &"pickaxe"
	await until(func(): return ore.hub_mode)
	var asked := [0]
	ore.mine_request.connect(func(_c, _v): asked[0] += 1)
	w.hub.message.disconnect(w._on_hub_message)
	ore.mine(ci, vi)
	await secs(HandTool.MINE_S + 1.0)
	w.hub.message.connect(w._on_hub_message)
	ore.mine(ci, vi)
	await secs(HandTool.MINE_S + 0.3)
	check("Ader: sofort danach noch keine zweite Anfrage", asked[0] == 1, "%d" % asked[0])
	await secs(4.0)
	var before: int = inv.items.values().reduce(func(x, y): return int(x) + int(y), 0)
	ore.mine(ci, vi)
	await secs(HandTool.MINE_S + 1.5)
	var after: int = inv.items.values().reduce(func(x, y): return int(x) + int(y), 0)
	check("Ader: nach dem Warten reagiert E wieder und bringt ein Stueck", asked[0] == 2 and after == before + 1, "%d Anfragen, Gepaeck %d -> %d" % [asked[0], before, after])
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await secs(20.0)
	quit(1)
