extends SceneTree

## T174 Etappe 3, seit T193 ohne Gruppenregel: Ueberfahrt ueber den echten Hub (zwei Welten Anna/Ben in einem Prozess, kleine Welt, Seed 1337).
## (1) Anna am Wechselpunkt, Ben am Start (~2 km): Anna setzt ALLEIN ueber, Ben bleibt und bekommt "Anna ist nach Osten gesegelt". (2) Anna allein zurueck.
## segment_group_check.sh prueft zusaetzlich das Hub-Log (UEBERFAHRT Anna allein nach 1/0). Abgelehnt wird nur noch im Kampf (Hub-Test t193_test.py).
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

func at_sea(w: Node, x: float, z: float) -> void:
	w.player.riding = -1
	w.player.position = Vector3(x, w.terrain.water_level - 0.6, z)
	w.player.velocity = Vector3.ZERO

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	check("beide mit dem Hub verbunden", await wait_until(func(): return a.hub.online and b.hub.online, 10.0), "")
	var sa: Segments = a.segments
	var sb: Segments = b.segments
	var xs := sa.spacing * 0.5 + 450.0   # 450 m jenseits der Mitte (Wechselpunkt bei 400 m)
	# (1) T193: Ben am Start (~2 km), Anna allein am Wechselpunkt: sie darf ALLEIN uebersetzen, Ben bleibt und bekommt die Meldung
	var sp: Vector2 = b.terrain.find_spawn()
	b.player.place_at(sp.x, sp.y)
	var bp0: Vector3 = b.player.position
	at_sea(a, xs, 0.0)
	var alone: bool = await wait_until(func(): return sa.cur == Vector2i(1, 0), 120.0)   # Vorbau (Thread) + Antwort des Hubs
	var note: bool = await wait_until(func(): return not b.seg_left_log.is_empty(), 15.0)
	print("METRIC (1) Ben am Start (%.0f m entfernt): Anna %s, Ben %s (bewegt %.2f m), Ablehnungen %s, Meldung bei Ben %s" % [Vector2(sp.x, sp.y).distance_to(Vector2(xs, 0)), sa.key_of(sa.cur), sb.key_of(sb.cur), b.player.position.distance_to(bp0), str(a.seg_denied_log), str(b.seg_left_log)])
	check("T193: Anna setzt allein nach (1, 0) ueber, Ben bleibt in (0, 0) an seiner Stelle", alone and sb.cur == Vector2i.ZERO and a.seg_denied_log.is_empty() and b.player.position.distance_to(bp0) < 0.01, "")
	check("T193: Ben bekommt 'Anna ist nach Osten gesegelt'", note and b.seg_left_log[0] == "Anna ist nach Osten gesegelt", str(b.seg_left_log))
	# (2) zurueck: Anna allein, Ben weiter daheim
	at_sea(a, -xs, 0.0)
	var back: bool = await wait_until(func(): return sa.cur == Vector2i.ZERO, 120.0)
	print("METRIC (2) zurueck: Anna %s, Ben %s, Ablehnungen %s" % [sa.key_of(sa.cur), sb.key_of(sb.cur), str(a.seg_denied_log)])
	check("T193: Anna segelt allein zurueck, beide wieder in (0, 0)", back and sb.cur == Vector2i.ZERO and a.seg_denied_log.is_empty(), "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
