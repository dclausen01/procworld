extends SceneTree

## T174 Etappe 3: Ueberfahrt nur mit der ganzen Gruppe, ueber den echten Hub (zwei Welten Anna/Ben in einem Prozess, kleine Welt, Seed 1337).
## Der Hub laesst den Wechsel zu, wenn jeder andere verbundene Spieler im Boot sitzt oder hoechstens 30 m vom Antragsteller entfernt ist (und niemand kaempft).
## (1) Anna steht am Wechselpunkt, Ben am Start (~2 km): abgelehnt, Meldung "Nicht alle sind an Bord", Bens Name im Log. (2) Gegenprobe Ticket: Ben 200 m
## entfernt: abgelehnt. (3) Ben 20 m neben Anna: beide wechseln nach (1, 0). (4) Zurueck: Ben sitzt 600 m entfernt im Boot - erlaubt, beide wieder daheim.
## segment_group_check.sh prueft zusaetzlich die Namen im Hub-Log (UEBERFAHRT ... nicht an Bord: Ben).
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
	# (1) Ben am Start
	var sp: Vector2 = b.terrain.find_spawn()
	b.player.place_at(sp.x, sp.y)
	at_sea(a, xs, 0.0)
	var denied1: bool = await wait_until(func(): return not a.seg_denied_log.is_empty(), 90.0)   # Vorbau (Thread) + Antwort des Hubs
	var line1: String = a.seg_denied_log[-1] if denied1 else ""
	print("METRIC (1) Ben am Start (%.0f m entfernt): %s; Annas Segment %s" % [Vector2(sp.x, sp.y).distance_to(Vector2(xs, 0)), line1, sa.key_of(sa.cur)])
	check("Ben weit weg: abgelehnt, Meldung mit Bens Name, niemand gewechselt", denied1 and line1.contains("Ben") and sa.cur == Vector2i.ZERO and sb.cur == Vector2i.ZERO, line1)
	# (2) Gegenprobe: Ben 200 m entfernt (im Wasser, nicht im Boot)
	a.seg_denied_log.clear()
	at_sea(b, xs - 200.0, 0.0)
	await create_timer(0.5).timeout
	var denied2: bool = await wait_until(func(): return not a.seg_denied_log.is_empty(), 15.0)
	print("METRIC (2) Ben 200 m entfernt: %s" % (a.seg_denied_log[-1] if denied2 else "keine Antwort"))
	check("Gegenprobe: Ben 200 m entfernt (nicht im Boot) - abgelehnt", denied2 and a.seg_denied_log[-1].contains("Ben") and sa.cur == Vector2i.ZERO, "")
	# (3) Ben 20 m neben Anna
	a.seg_denied_log.clear()
	at_sea(b, xs - 20.0, 0.0)
	var both: bool = await wait_until(func(): return sa.cur == Vector2i(1, 0) and sb.cur == Vector2i(1, 0), 120.0)
	print("METRIC (3) Ben 20 m entfernt: Anna %s, Ben %s, Ablehnungen %d; Ben jetzt bei x = %.0f (lokal in 1_0)" % [sa.key_of(sa.cur), sb.key_of(sb.cur), a.seg_denied_log.size(), b.player.position.x])
	check("Ben 20 m neben Anna: der Hub laesst zu, beide wechseln nach (1, 0)", both and a.seg_denied_log.is_empty(), "")
	# (4) zurueck: Ben sitzt 600 m entfernt im Boot
	b.boats.add(777, Vector3(-xs + 600.0, b.terrain.water_level, 0.0), 0.0)
	b.player.position = Vector3(-xs + 599.0, b.terrain.water_level - 0.5, 0.0)
	b.boats.board(777)
	at_sea(a, -xs, 0.0)
	var back: bool = await wait_until(func(): return sa.cur == Vector2i.ZERO and sb.cur == Vector2i.ZERO, 120.0)
	print("METRIC (4) Ben 600 m entfernt im Boot (riding %d): Anna %s, Ben %s, Ablehnungen %s" % [b.player.riding, sa.key_of(sa.cur), sb.key_of(sb.cur), str(a.seg_denied_log)])
	check("Ben im Boot (600 m weg) zaehlt als an Bord: beide wieder daheim", back and b.player.riding == 777, "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
