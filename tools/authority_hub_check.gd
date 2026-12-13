extends SceneTree

## T422: Autoritaet im Koop ueber den ECHTEN Hub (zwei Clients Anna und Ben). Gesteuert von tools/authority_hub_check.sh.
## Argumente: -- --seed 1337 --hub 127.0.0.1:PORT --join-welt testwelt --join-pw test
var fails := 0
var base_args: PackedStringArray

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_until(cond: Callable, timeout_s := 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func new_world(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return w
	await frames(5)
	w.player.set_physics_process(false)
	return w

## Bytes aller Nachrichtenarten ausser `pos` (die Pose geht jedes Bild raus und ist nicht Gegenstand) minus Grundwert
func non_pos(d: Dictionary) -> int:
	var n := 0
	for t in d:
		if t != "pos" and t != "ping":
			n += int(d[t])
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 200.0)
	await process_frame
	Authority.report = false
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	check("Anna und Ben mit dem Hub verbunden", a.hub != null and a.hub.online and b.hub != null and b.hub.online, "")
	await frames(30)
	# --- Teil 1: Client-only erzeugt 0 Sync-Bytes
	for k: StringName in [&"wood", &"stone", &"fiber"]:
		a.inventory.items[k] = 999
	var site: Dictionary = {}
	for s: Dictionary in a.ruins.places:
		if s["kind"] == &"hermit":
			site = s
	# Fenster A (Vergleichswert): Tageslicht verstellen und Werkzeug wechseln - das gab es schon vor T422. Fenster B: dasselbe plus Vorrat nehmen und Ort entdecken.
	var win := func(with_goods: bool) -> Dictionary:
		var s0: Dictionary = a.hub.bytes_by_t.duplicate()
		var c0: Dictionary = a.hub.count_by_t.duplicate()
		var f0 := Engine.get_process_frames()
		var took := &""
		var off := 0.0 if with_goods else 15.0   # beide Fenster: Spieler wird versetzt (die Pose geht nur bei Bewegung raus), nur B nimmt etwas
		a.player.global_position = Vector3(site["relic"].x + off, a.terrain.height_at(site["relic"].x + off, site["relic"].z) + 0.2, site["relic"].z)
		await frames(3)
		if with_goods:
			a.pois.poll_discovery(site["pos"])
			took = a.pois.try_take_goods(a.player.global_position)
		a.time_of_day.hour = 22.0 if with_goods else 21.0
		for i in 8:
			a.hand.select(&"axe" if i % 2 == 0 else &"torch")
			await frames(10)
		await frames(60 - (3 if with_goods else 0))
		var total := 0
		var np := 0
		for t in a.hub.bytes_by_t:
			var d: int = int(a.hub.bytes_by_t[t]) - int(s0.get(t, 0))
			total += d
			if t != "pos" and t != "ping":
				np += d
		var msgs := 0
		for t in a.hub.count_by_t:
			msgs += int(a.hub.count_by_t[t]) - int(c0.get(t, 0))
		return {"msgs": msgs, "total": total, "non_pos": np, "frames": Engine.get_process_frames() - f0, "took": took, "types": a.hub.bytes_by_t.keys().filter(func(t): return not s0.has(t) and t != "pos")}
	var wa: Dictionary = await win.call(false)
	var wb: Dictionary = await win.call(true)
	print("METRIC Fenster A (ohne Vorrat) %d B in %d Bildern, Fenster B (mit Vorrat nehmen %s) %d B in %d Bildern; Bytes ausser pos A %d, B %d" % [wa["total"], wa["frames"], wb["took"], wb["total"], wb["frames"], wa["non_pos"], wb["non_pos"]])
	check("Client-only (Vorrat nehmen am Ort, Ort entdecken): 0 Sync-Bytes (alle Arten ausser pos: +%d B), keine neue Nachrichtenart %s" % [wb["non_pos"], str(wb["types"])], wb["took"] != &"" and wb["non_pos"] == 0 and (wb["types"] as Array).is_empty(), "")
	var per_a := float(wa["msgs"]) / float(wa["frames"])
	var per_b := float(wb["msgs"]) / float(wb["frames"])
	print("METRIC Nachrichten je Bild: A %.3f (%d), B %.3f (%d); Bytes je Bild A %.2f, B %.2f (die Pose pos wird je nach Ort und Stunde unterschiedlich lang)" % [per_a, wa["msgs"], per_b, wb["msgs"], float(wa["total"]) / float(wa["frames"]), float(wb["total"]) / float(wb["frames"])])
	check("Datenmenge: ausser der Pose pos (je Fenster 15-17 Nachrichten, Zeitraster 10 Hz, +-2 Rauschen) geht in beiden Fenstern NICHTS raus - Aktionen +0 B gegenueber Vergleich (A %d B, B %d B)" % [wa["non_pos"], wb["non_pos"]], wa["non_pos"] == 0 and wb["non_pos"] == 0 and absi(int(wb["msgs"]) - int(wa["msgs"])) <= 3, "")
	# --- Gegenprobe: eine Hub-Art erzeugt sehr wohl Bytes (die Messung kann also ausschlagen)
	var m0 := int(a.hub.bytes_by_t.get("module", 0))
	var far: Vector2 = a.terrain.find_spawn() + Vector2(30, 12)
	var uid: int = a.builder.place(&"floor", Vector3(far.x, a.terrain.height_at(far.x, far.y), far.y), 0)
	await frames(5)
	var m1 := int(a.hub.bytes_by_t.get("module", 0))
	check("Gegenprobe: ein Modul setzen (Hub-Art) erzeugt Sync-Bytes (%d B Nachricht module)" % (m1 - m0), m1 - m0 > 0, "uid %d" % uid)
	# --- Teil 2: Koop - viermal dasselbe Ziel, der Hub bucht genau einmal
	var arrived: bool = await wait_until(func(): return not b.builder.pieces.is_empty() and b.builder.pieces.size() == a.builder.pieces.size(), 6.0)
	check("Ben sieht Annas Modul (Hub hat verteilt)", arrived, "%d" % b.builder.pieces.size())
	var uid0: int = int(a.builder.pieces[0]["uid"]) if not a.builder.pieces.is_empty() else -1
	var booked := [0]
	var refused := [0]
	var tap := func(d: Dictionary):
		if d.get("t", "") == "module" and d.get("op", "") == "remove" and int(d.get("uid", -2)) == uid0:
			if d.get("ok", false):
				booked[0] += 1
			else:
				refused[0] += 1
	a.hub.message.connect(tap)
	var seg_arr: Array = [a.segments.cur.x, a.segments.cur.y] if a.segments != null else [0, 0]
	for i in 4:
		var who: Node = a if i % 2 == 0 else b
		who.hub.send({"t": "module", "op": "remove", "uid": uid0, "rid": 900 + i, "seg": seg_arr})
		await frames(2)
	await wait_until(func(): return a.builder.pieces.is_empty() and b.builder.pieces.is_empty(), 5.0)
	await frames(30)
	print("METRIC vier Abbau-Anfragen derselben uid: gebucht %d, abgewiesen %d" % [booked[0], refused[0]])
	check("Zwei Clients, viermal dasselbe Modul abbauen: Hub bucht genau 1 (abgewiesen %d)" % refused[0], booked[0] == 1, "")
	check("Beide sehen dasselbe Ergebnis: 0 Module bei Anna und Ben", a.builder.pieces.is_empty() and b.builder.pieces.is_empty(), "%d / %d" % [a.builder.pieces.size(), b.builder.pieces.size()])
	check("Register folgt: Module bei Anna %d, bei Ben %d" % [a.objects.count(&"module"), b.objects.count(&"module")], a.objects.count(&"module") == 0 and b.objects.count(&"module") == 0, "")
	a.hub.close()
	quit(1 if fails > 0 else 0)
