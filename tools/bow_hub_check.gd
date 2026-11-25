extends SceneTree

## T152 Koop: zwei Spiel-Clients (Anna schiesst, Ben schaut zu) an einem echten Hub. Treffer entscheidet Anna (arrow_hit), der Hub fuehrt die Lebenspunkte:
## beide zeigen denselben Lebensstand (Abweichung 0). Annas Pfeil fliegt auch bei Ben sichtbar (Startpunkt-Abweichung < 0,3 m), Bens Anzeige prueft keine
## Treffer. Gegenprobe: Fehlschuss in den Boden aendert nichts. Zwei Welten in einem Prozess; Aufruf ueber tools/bow_hub_check.sh.
var fails := 0
var base_args: PackedStringArray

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

func new_world(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return w
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	return w

static func aim(from: Vector3, to: Vector3, v: float) -> Vector3:
	var d := to - from
	var t := Vector2(d.x, d.z).length() / v
	return (d + Vector3(0, 0.5 * Bow.ARROW_G * t * t, 0)).normalized()

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	ToolGuard.watch(self, 170.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	var ok_mode: bool = await wait_until(func(): return a.creatures.hub_mode and b.creatures.hub_mode, 10.0)
	check("beide im Hub-Betrieb mit Kreaturen", ok_mode, "")
	var ci := -1   # eine Nachtkreatur an einer Ruine ohne Waechter (sonst steht ein Waechter in der Schusslinie)
	for i in a.creatures.list.size():
		var c: Dictionary = a.creatures.list[i]
		if Creatures.kind_of(c) != &"":
			continue
		var free := true
		for k in a.creatures.list.size():
			if Creatures.is_guard(a.creatures.list[k]) and (a.creatures.list[k]["home"] as Vector3).distance_to(c["home"]) < 30.0:
				free = false
		if free:
			ci = i
			break
	var home: Vector3 = a.creatures.list[ci]["home"]
	a.player.place_at(home.x + 9.0, home.z)
	b.player.place_at(home.x, home.z + 14.0)
	var seen: bool = await wait_until(func(): return a.creatures.list[ci].has("tx") and b.creatures.list[ci].has("tx"), 10.0)
	await create_timer(1.0).timeout
	var hp0: float = float(a.creatures.list[ci]["hp"])
	check("Kreatur %d bei beiden vom Hub gemeldet, Leben gleich" % ci, seen and hp0 == float(b.creatures.list[ci]["hp"]), "Anna %.1f, Ben %.1f" % [hp0, float(b.creatures.list[ci]["hp"])])

	# Bens Anzeige fremder Pfeile beobachten
	var remote := {}
	var b_track := []
	var watch := func():
		for f in b.bow.flights:
			if not f["own"]:
				if remote.is_empty():
					remote["start"] = f["start"]   # Dictionary aendern (ein Lambda haette eine neue Zuweisung nur in seiner Kopie)
				b_track.append(f["pos"])
	# --- Treffer: Anna schiesst voll gespannt ---
	a.inventory.items[&"arrow"] = 3
	b.inventory.items[&"arrow"] = 0
	var cpos: Vector3 = a.creatures.list[ci]["pos"]
	var from: Vector3 = a.player.global_position + Vector3(0, 1.6, 0)
	a.bow.fire(from, aim(from, cpos + Vector3(0, 1.2, 0), Bow.speed_of(1.0)), 1.0)
	var t0 := Time.get_ticks_msec()
	var a_track := []
	while Time.get_ticks_msec() - t0 < 6000:
		watch.call()
		for f in a.bow.flights:
			if f["own"]:
				a_track.append(f["pos"])
		if float(a.creatures.list[ci]["hp"]) < hp0 and float(b.creatures.list[ci]["hp"]) < hp0 and not remote.is_empty() and b.bow.flights.is_empty():
			break
		await process_frame
	var ha: float = float(a.creatures.list[ci]["hp"])
	var hb: float = float(b.creatures.list[ci]["hp"])
	var hit_log: Array = a.bow.log.filter(func(e): return e["what"] == "creature")
	print("METRIC koop treffer anna_log %s, leben anna %.1f ben %.1f (vorher %.1f)" % [str(hit_log.map(func(e): return [e["i"], e["dmg"]])), ha, hb, hp0])
	check("Anna trifft (Entscheidung beim Schuetzen, arrow_hit)", hit_log.size() == 1 and hit_log[0]["i"] == ci and absf(hit_log[0]["dmg"] - 3.0) < 1e-6, "")
	check("beide Clients zeigen denselben Lebensstand (Abweichung 0), 3 Schaden", ha == hb and absf(hp0 - ha - 3.0) < 1e-6, "Anna %.1f, Ben %.1f" % [ha, hb])
	var dev: float = (remote["start"] as Vector3).distance_to(from) if not remote.is_empty() else 99.0
	var b_moved: float = (b_track[-1] as Vector3).distance_to(b_track[0]) if b_track.size() >= 2 else 0.0
	print("METRIC koop pfeilflug ben start_abweichung %.3f m, bei ben %d Bilder im Flug, %.1f m geflogen; bei anna %d Bilder" % [dev, b_track.size(), b_moved, a_track.size()])
	check("Pfeilflug bei Ben sichtbar (fliegt, >= 3 Bilder, > 2 m)", b_track.size() >= 3 and b_moved > 2.0, "%d Bilder, %.1f m" % [b_track.size(), b_moved])
	check("Pfeilflug bei Anna sichtbar", a_track.size() >= 3, "%d Bilder" % a_track.size())
	check("Startpunkt-Abweichung Anna/Ben < 0,3 m", dev < 0.3, "%.3f m" % dev)
	check("Bens Anzeige prueft keine Treffer (kein eigener Einschlag, kein Pfeil abgezogen)", b.bow.log.is_empty() and b.inventory.count(&"arrow") == 0, "")

	# --- Gegenprobe: Fehlschuss in den Boden ---
	await create_timer(1.0).timeout
	var hp1: float = float(a.creatures.list[ci]["hp"])
	a.bow.fire(from, Vector3(-1.0, -0.4, 0.0).normalized(), 1.0)
	await create_timer(1.5).timeout
	check("Gegenprobe: Fehlschuss in den Boden aendert die Leben nicht (bei beiden)", float(a.creatures.list[ci]["hp"]) == hp1 and float(b.creatures.list[ci]["hp"]) == hp1 and a.bow.log[-1]["what"] == "ground", "%.1f / %.1f" % [float(a.creatures.list[ci]["hp"]), float(b.creatures.list[ci]["hp"])])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
