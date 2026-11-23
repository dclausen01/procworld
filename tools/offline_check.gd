extends SceneTree

## T121: Offline-Bauten werden beim Wiederverbinden nachgespielt, Material verschwindet nicht. ECHTER Hub, gesteuert von tools/offline_check.sh.
## Ablauf: online -> Hub weg (Wiederverbinden gesperrt) -> 3 Boeden offline -> Hub zurueck, Bot belegt die Zelle des dritten -> Wiederverbinden freigeben.
var fails := 0
var sync := ""
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func touch(name: String, text := "1") -> void:
	var f := FileAccess.open(sync.path_join(name), FileAccess.WRITE)
	f.store_string(text)
	f.close()

func wait_file(name: String, timeout_s := 60.0) -> String:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(sync.path_join(name)):
			await process_frame
			return FileAccess.get_file_as_string(sync.path_join(name))
		await process_frame
	return ""

func wait_until(cond: Callable, timeout_s := 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func flat_site(from: Vector2) -> Vector3:
	var r := 0.0
	while r <= 400.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var ang := TAU * k / steps
			var x := from.x + cos(ang) * r
			var z := from.y + sin(ang) * r
			var ok: bool = w.terrain.height_at(x, z) > w.terrain.water_level + 1.5
			for gx in [0.0, 8.0, 16.0, 24.0, 32.0]:
				for gz in [-4.0, 0.0, 4.0]:
					var dx: float = (w.terrain.height_at(x + gx + 1.0, z + gz) - w.terrain.height_at(x + gx - 1.0, z + gz)) * 0.5
					var dz: float = (w.terrain.height_at(x + gx, z + gz + 1.0) - w.terrain.height_at(x + gx, z + gz - 1.0)) * 0.5
					if rad_to_deg(atan(sqrt(dx * dx + dz * dz))) > 8.0 or w.terrain.height_at(x + gx, z + gz) < w.terrain.water_level + 1.5:
						ok = false
			if ok:
				return Vector3(x, 0.0, z)
		r += 6.0
	return Vector3(from.x, 0.0, from.y)

func floor_cost() -> Dictionary:
	return Recipes.find(&"floor")["cost"]

func journal_exists() -> bool:
	return FileAccess.file_exists(w._journal_file())

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	sync = a[a.find("--sync") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	var t := 0
	while w.player == null and t < 3000:
		await process_frame
		t += 1
	await frames(5)
	check("mit Hub verbunden", w.hub != null and w.hub.online, w._join_note)
	if w.hub == null:
		quit(1)
		return
	var port: int = w.hub.port
	var site := flat_site(w.terrain.find_spawn())
	w.player.place_at(site.x, site.z)
	await frames(20)
	w.inventory.items.clear()
	w.inventory.add(&"wood", 40)
	w.inventory.add(&"stone", 40)
	w.inventory.add(&"fiber", 40)
	var start: Dictionary = w.inventory.items.duplicate()
	var cost := floor_cost()
	print("METRIC kosten_boden ", cost)
	touch("a_ready")
	await wait_file("hub_down", 30.0)
	w.hub.port = 18999   # Wiederverbinden sperren, bis der Test es freigibt
	check("Hub offline erkannt", await wait_until(func(): return not w.hub.online and not w.builder.net_active, 12.0), "")
	# drei Boeden offline (je 4 m Abstand = bündig, keine Ueberlappung)
	var ids := []
	for i in 3:
		var x := site.x + 8.0 * i
		var r: int = w.builder.place(&"floor", Vector3(x, w.terrain.height_at(x, site.z), site.z), 0)
		ids.append(r)
	check("drei Boeden lokal gesetzt", ids.all(func(u): return u >= 0) and w.builder.journal.size() == 3, str(ids))
	var spent := {}
	for m in cost:
		spent[m] = int(start.get(m, 0)) - w.inventory.count(m)
	var exact := true
	for m in cost:
		exact = exact and spent[m] == 3 * int(cost[m])
	print("METRIC offline_abgezogen ", spent)
	check("Material offline um genau 3 x Rezeptkosten gesunken", exact, "Abzug %s, erwartet 3 x %s" % [spent, cost])
	check("Journal-Datei vorhanden (Absturzschutz)", journal_exists(), w._journal_file())
	# Journal ueberlebt: neu einlesen
	var saved_entries: Array = w.builder.journal.duplicate(true)
	var saved_inv: Dictionary = w.inventory.items.duplicate()
	w.builder.journal.clear()
	w.builder.journal_delta.clear()
	w.inventory.items.clear()
	w._journal_load()
	check("Journal nach Neueinlesen unveraendert (3 Eintraege, Inventar zurueck)", w.builder.journal.size() == 3 and w.inventory.count(&"wood") == int(saved_inv.get(&"wood", -1)) and w.builder.journal_delta.size() == cost.size(), "%d Eintraege" % w.builder.journal.size())
	var p3: Dictionary = w.builder.piece_by_uid(ids[2])
	touch("a_offline", "%f %f %f %d" % [p3["pos"].x, p3["pos"].y, p3["pos"].z, p3["rot"]])
	await wait_file("hub_back", 40.0)   # Hub laeuft wieder, der Bot hat die Zelle des dritten Bodens belegt
	var wood_offline: int = w.inventory.count(&"wood")
	w.hub.port = port
	check("wieder verbunden", await wait_until(func(): return w.hub.online and w.builder.net_active, 15.0), "")
	check("Nachspielen fertig (Journal leer)", await wait_until(func(): return w.builder.journal.is_empty() and w._replay_pending.is_empty(), 15.0), "%d offen" % w._replay_pending.size())
	await frames(10)
	var mine := 0
	var ids_now := []
	for p in w.builder.pieces:
		if str(p.get("by", "")).begins_with("Anna#"):
			mine += 1
			ids_now.append("%s@%.1f,%.1f" % [p["id"], p["pos"].x, p["pos"].z])
	check("zwei von drei Offline-Boeden stehen im Hub-Stand (dritte Zelle war belegt)", mine == 2, str(ids_now))
	var end_wood: int = w.inventory.count(&"wood")
	var want: Dictionary = {}
	for m in cost:
		want[m] = int(start.get(m, 0)) - 2 * int(cost[m])
	var inv_ok := true
	for m in cost:
		inv_ok = inv_ok and w.inventory.count(m) == int(want[m])
	print("METRIC material_start ", start, " nach_nachspielen ", w.inventory.items, " erwartet ", want)
	check("Material: genau 2 x Kosten weg, abgelehnter Boden vollstaendig erstattet", inv_ok, "Holz %d (offline %d, erwartet %d)" % [end_wood, wood_offline, int(want.get(&"wood", -1))])
	var note := ""
	for l in w.chat.lines:
		if "Offline-Bauten" in l:
			note = str(l)
	check("Meldung: 2 uebernommen, 1 abgelehnt, Material zurueck (Holz 4)", "2 uebernommen" in note and "1 abgelehnt" in note and "wood 4" in note, note)
	check("Journal-Datei nach Nachspielen entfernt", not journal_exists(), "")
	# T123: ein langes Journal (70 Eintraege) wird getaktet nachgespielt und vom Hub NICHT als Flut getrennt
	for i in 70:
		w.builder.journal.append({"op": "place", "local_uid": 900 + i, "id": "floor", "pos": [600.0 + 4.0 * i, 5.0, 600.0], "rot": 0, "cell": "floor:%d:20:1200:0" % (1200 + 8 * i)})
	var t_burst := Time.get_ticks_msec()
	var conns: int = w.hub.connects
	w._replay_journal()
	var done: bool = await wait_until(func(): return w.builder.journal.is_empty() and w._replay_pending.is_empty(), 40.0)
	var dt := Time.get_ticks_msec() - t_burst
	var far := 0
	for p in w.builder.pieces:
		if p["pos"].x >= 599.0 and p["pos"].z == 600.0:
			far += 1
	print("METRIC nachspielen_70_ms ", dt, " verbindungen_neu ", w.hub.connects - conns)
	check("70 Journal-Eintraege: alle vom Hub angenommen, nicht getrennt", done and far == 70 and w.hub.online and w.hub.connects == conns, "%d Module in %d ms (~%.1f Nachrichten/s), Neuverbindungen %d" % [far, dt, 70.0 * 1000.0 / maxf(dt, 1), w.hub.connects - conns])
	# T124: Material-Reservierung. Material fuer genau EINEN Boden, zwei Bauauftraege direkt hintereinander (vor der Bestaetigung).
	w.inventory.items.clear()
	w.inventory.add(&"wood", int(cost[&"wood"]))
	var n_before: int = w.builder.pieces.size()
	var x1 := site.x + 24.0
	var x2 := site.x + 32.0
	var q1: int = w.builder.place(&"floor", Vector3(x1, w.terrain.height_at(x1, site.z), site.z), 0)
	var q2: int = w.builder.place(&"floor", Vector3(x2, w.terrain.height_at(x2, site.z), site.z), 0)
	var msg2: String = w.builder.message
	check("zweiter schneller Auftrag wird sofort abgelehnt (Material reserviert)", q1 == 0 and q2 == -1 and "Fehlt" in msg2, "Auftrag 1 -> %d, Auftrag 2 -> %d, Meldung '%s'" % [q1, q2, msg2])
	await wait_until(func(): return w.builder.pieces.size() > n_before and w.builder._reserved.is_empty(), 6.0)
	await frames(5)
	print("METRIC reservierung_module_neu ", w.builder.pieces.size() - n_before, " holz ", w.inventory.count(&"wood"))
	check("genau ein Modul bestaetigt, Holz 0, nie Modul ohne Material", w.builder.pieces.size() - n_before == 1 and w.inventory.count(&"wood") == 0 and w.builder._reserved.is_empty(), "%d neu, Holz %d, offene Reservierungen %d" % [w.builder.pieces.size() - n_before, w.inventory.count(&"wood"), w.builder._reserved.size()])
	# T124: Gemeinschaftsbau (ohne Erbauer) abreissen erstattet nichts; eigenes Modul erstattet
	var by_other: int = w.hub.my_id + 1
	var cp := {"uid": 7001, "id": "floor", "pos": [x1 + 100.0, 5.0, site.z], "rot": 0}
	w._on_hub_message({"t": "module", "ok": true, "op": "place", "by_id": by_other, "by": "", "piece": cp})
	var inv_c: Dictionary = w.inventory.items.duplicate()
	w._on_hub_message({"t": "module", "ok": true, "op": "remove", "uid": 7001, "by_id": w.hub.my_id, "community": true})
	check("Gemeinschaftsbau weg, Inventar unveraendert (kein Material erstattet)", w.builder.piece_by_uid(7001).is_empty() and w.inventory.items == inv_c, "Holz %d -> %d" % [int(inv_c.get(&"wood", 0)), w.inventory.count(&"wood")])
	var own: Dictionary = w.builder.pieces[w.builder.pieces.size() - 1]
	var wood_own: int = w.inventory.count(&"wood")
	w._on_hub_message({"t": "module", "ok": true, "op": "remove", "uid": own["uid"], "by_id": w.hub.my_id})
	check("Gegenprobe: eigenes Modul abreissen erstattet die Kosten", w.inventory.count(&"wood") == wood_own + int(cost[&"wood"]), "Holz %d -> %d" % [wood_own, w.inventory.count(&"wood")])
	# zweiter Client sieht beide
	var ben := HubLink.new()
	root.add_child(ben)
	ben.open("127.0.0.1", port, "Ben", "testwelt", "test", {}, "bbbb2222")
	var r2: Dictionary = await ben.wait_welcome(6.0)
	var seen := 0
	if r2["ok"]:
		for m in r2["welcome"]["modules"]:
			if str(m.get("by", "")).begins_with("Anna#"):
				seen += 1
	check("zweiter Client (Ben) sieht alle nachgespielten Boeden von Anna (2 + 70 + 1)", r2["ok"] and seen == 73, "%d Boeden von Anna (2 + 70 aus dem langen Journal + 1 Reservierungstest)" % seen)
	ben.close()
	touch("a_done")
	print("ALLES OK" if fails == 0 else "FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)
