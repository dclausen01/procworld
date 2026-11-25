extends SceneTree

## T165 Koop: zwei Spiel-Clients am echten Hub (PW_DODGE=0). Anna erlegt eine Nachtkreatur mit zwei vollen Pfeilen; beide Clients starten den Todeseffekt
## aus der bestehenden Todesmeldung (chit killed + Stelle) am selben Ort (Abweichung < 0,3 m), 2 s spaeter ist bei beiden nichts mehr da. Aufruf ueber
## tools/dissolve_hub_check.sh.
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
	Creatures.test_variant = 1
	ToolGuard.watch(self, 170.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	var ok_mode: bool = await wait_until(func(): return a.creatures.hub_mode and b.creatures.hub_mode, 10.0)
	check("beide im Hub-Betrieb mit Kreaturen", ok_mode, "")
	var ci := -1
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
	await wait_until(func(): return a.creatures.list[ci].has("tx") and b.creatures.list[ci].has("tx"), 10.0)
	await create_timer(1.0).timeout
	a.inventory.items[&"arrow"] = 6
	var shots := 0
	while a.creatures.list[ci]["state"] != &"dead" and shots < 5:
		var cpos: Vector3 = a.creatures.list[ci]["pos"]
		var from: Vector3 = a.player.global_position + Vector3(0, 1.6, 0)
		a.bow.fire(from, aim(from, cpos + Vector3(0, 1.0, 0), Bow.speed_of(1.0)), 1.0)
		shots += 1
		await wait_until(func(): return a.bow.flights.is_empty(), 3.0)
		await create_timer(0.8).timeout
	var both: bool = await wait_until(func(): return a.creatures.fx.any(func(e): return e["i"] == ci) and b.creatures.fx.any(func(e): return e["i"] == ci), 3.0)
	var ea: Array = a.creatures.fx.filter(func(e): return e["i"] == ci)
	var eb: Array = b.creatures.fx.filter(func(e): return e["i"] == ci)
	var oa: Vector3 = ea[0]["origin"] if not ea.is_empty() else Vector3.INF
	var ob: Vector3 = eb[0]["origin"] if not eb.is_empty() else Vector3.INF
	var dev := Vector2(oa.x - ob.x, oa.z - ob.z).length() if both else 99.0
	print("METRIC koop tod nach %d Pfeilen: Effekt Anna %s, Ben %s, Abweichung %.3f m" % [shots, str(oa), str(ob), dev])
	check("T165 Koop: beide Clients zeigen den Effekt (aus der Todesmeldung, keine neue Nachricht)", both and a.creatures.list[ci]["state"] == &"dead" and b.creatures.list[ci]["state"] == &"dead", "")
	check("T165 Koop: derselbe Ort bei beiden (Abweichung < 0,3 m)", dev < 0.3, "%.3f m" % dev)
	await create_timer(2.2).timeout
	var la: int = a.creatures.fx_objects_near(oa, 2.0) if both else -1
	var lb: int = b.creatures.fx_objects_near(ob, 2.0) if both else -1
	check("T165 Koop: 2 s nach dem Tod bei beiden kein Objekt mehr in 2 m", la == 0 and lb == 0, "%d / %d" % [la, lb])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
