extends SceneTree

## T166 Koop: zwei Spiel-Clients am echten Hub (PW_DODGE=0). Anna erlegt eine Nachtkreatur; beide sehen nach dem Aufloesen dieselbe Beute (Kennung vom Hub)
## an derselben Stelle (< 0,3 m). Beide druecken im selben Bild E: genau einer bekommt den Schattenzahn, der andere meldet "Schon genommen"; danach liegt bei
## beiden nichts mehr. Aufruf ueber tools/loot_hub_check.sh.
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
	var both: bool = await wait_until(func(): return not a.loot.visible_drops().is_empty() and not b.loot.visible_drops().is_empty(), 4.0)
	var da: Dictionary = a.loot.visible_drops()[0] if both else {}
	var db: Dictionary = b.loot.visible_drops()[0] if both else {}
	var dev: float = Vector2(da["pos"].x - db["pos"].x, da["pos"].z - db["pos"].z).length() if both else 99.0
	print("METRIC koop beute: Anna %s %s bei %s, Ben %s %s bei %s, Abweichung %.3f m" % [str(da.get("id", "-")), str(da.get("item", "-")), str(da.get("pos", "-")), str(db.get("id", "-")), str(db.get("item", "-")), str(db.get("pos", "-")), dev])
	check("T166 Koop: beide sehen dieselbe Beute (Kennung vom Hub, Schattenzahn) an derselben Stelle (< 0,3 m)", both and da["id"] == db["id"] and da["item"] == &"shadow_tooth" and dev < 0.3, "%.3f m" % dev)
	# beide an die Beute, im selben Bild E
	var lp: Vector3 = da["pos"] if both else home
	a.player.place_at(lp.x + 0.6, lp.z)
	b.player.place_at(lp.x - 0.6, lp.z)
	await create_timer(0.5).timeout
	var notes_a := []
	var notes_b := []
	a.loot.notice.connect(func(m): notes_a.append(m))
	b.loot.notice.connect(func(m): notes_b.append(m))
	var ia0: int = a.inventory.count(&"shadow_tooth")
	var ib0: int = b.inventory.count(&"shadow_tooth")
	var ta: String = a.loot.try_take(a.player.global_position)
	var tb: String = b.loot.try_take(b.player.global_position)
	await wait_until(func(): return a.loot.drops.is_empty() and b.loot.drops.is_empty() and notes_a.size() + notes_b.size() >= 2, 4.0)
	var ga: int = a.inventory.count(&"shadow_tooth") - ia0
	var gb: int = b.inventory.count(&"shadow_tooth") - ib0
	print("METRIC koop aufnehmen: Anna fragt %s, Ben fragt %s; Anna +%d (%s), Ben +%d (%s); liegend danach %d / %d" % [ta, tb, ga, str(notes_a), gb, str(notes_b), a.loot.drops.size(), b.loot.drops.size()])
	check("T166 Koop: genau einer bekommt die Beute", ta != "" and tb != "" and ga + gb == 1, "Anna +%d, Ben +%d" % [ga, gb])
	check("T166 Koop: der andere meldet 'Schon genommen'", (ga == 1 and notes_b.has("Schon genommen")) or (gb == 1 and notes_a.has("Schon genommen")), "%s / %s" % [str(notes_a), str(notes_b)])
	check("T166 Koop: danach liegt bei beiden nichts mehr", a.loot.drops.is_empty() and b.loot.drops.is_empty(), "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
