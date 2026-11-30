extends SceneTree

## T224 im Koop mit ZWEI getrennten Clients (zwei Godot-Prozesse, ein echter Hub, nachts). Aufruf ueber tools/arrow_aggro_coop_check.sh.
## A schiesst mit dem echten Bogen (Bow.fire -> Treffer -> arrow_hit an den Hub) aus 30 m auf einen Schattenwolf, der ihn nicht sieht (W_SIGHT 22 m);
## B steht daneben. Danach gehen beide ausser Sicht (45 m quer). Der Hub fuehrt Lebenspunkte und KI (creature_sim.py).
## Je Client: binnen 0,5 s nach dem Einschlag zeigt er den Wolf in chase; der Wolf erreicht die Stelle des Schuetzen, steht dort suchend, gibt nach
## <= 8 s auf (return). Beide vergleichen die gezeichnete Stelle des suchenden Wolfs: <= 0,05 m, und denselben Zustand.
var fails := 0
var w: Node
var role := ""
var sync_dir := ""
var f: HeightField

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", role, ": ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func mark(what: String, body := "1") -> void:
	var fa := FileAccess.open(sync_dir.path_join("%s_%s" % [role, what]), FileAccess.WRITE)
	fa.store_string(body)
	fa.close()

func wait_mark(who_what: String, timeout_s := 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(sync_dir.path_join(who_what)):
			return true
		await process_frame
	return false

func wait_until(cond: Callable, timeout_s := 15.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

static func now_s() -> float:
	return Time.get_unix_time_from_system()

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

static func aim(from: Vector3, to: Vector3, v: float) -> Vector3:
	var d := to - from
	var hx := Vector2(d.x, d.z).length()
	var g := Bow.ARROW_G
	var disc := v * v * v * v - g * (g * hx * hx + 2.0 * d.y * v * v)
	var th := atan((v * v - sqrt(maxf(disc, 0.0))) / (g * hx))
	var hd := Vector2(d.x, d.z).normalized()
	return Vector3(hd.x * cos(th), sin(th), hd.y * cos(th)).normalized()

## Richtung ab der Heimat: 0..30 m Land, Hang <= 0,5 m je 2 m (beide Clients rechnen gleich: gleicher Seed).
func pick_dir(h: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_s := INF
	for k in 16:
		var dir := Vector2.from_angle(TAU * k / 16.0)
		var worst := 0.0
		var hp := f.height_at(h.x, h.y)
		var t := 0.0
		while t <= 32.0:
			var p := h + dir * t
			if f.above_water_at(p.x, p.y) < 1.0:
				worst = INF
				break
			var hh := f.height_at(p.x, p.y)
			worst = maxf(worst, absf(hh - hp))
			hp = hh
			t += 2.0
		if worst < best_s:
			best_s = worst
			best = dir
	print("INFO ", role, ": Richtung %s, Hang %.2f m je 2 m" % [str(best), best_s])
	return best

func stand(p: Vector2) -> void:
	w.player.place_at(p.x, p.y)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	sync_dir = OS.get_environment("PW_SYNC")
	var i := args.find("--role")
	role = args[i + 1] if i >= 0 else "A"
	var cli := PackedStringArray()
	for k in args.size():
		if args[k] == "--role" or (k > 0 and args[k - 1] == "--role"):
			continue
		cli.append(args[k])
	cli.append_array(["--join-name", "Anna" if role == "A" else "Ben", "--join-pid", "aaaa1111" if role == "A" else "bbbb2222"])
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = cli
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	f = w.terrain
	var cs: Creatures = w.creatures
	var wi := -1
	for k in cs.list.size():
		if Creatures.is_wolf(cs.list[k]):
			wi = k
			break
	var home: Vector3 = cs.list[wi]["home"]
	var H := Vector2(home.x, home.z)
	var dir := pick_dir(H)
	var lat := Vector2(-dir.y, dir.x)
	var S1 := H + dir * 30.0
	var hide := S1 + lat * 45.0
	if cs.player_deep(ground(hide)):
		hide = S1 - lat * 45.0
	if role == "A":   # allein am Hub: Nacht sofort (ohne Abstimmung), erst dann startet B
		await wait_until(func(): return w.hub != null and w.hub.online, 60.0)
		stand(S1 + lat * 60.0)
		w.hub.send({"t": "world_request", "what": "time", "day": 0, "hour": 22.0})
		await wait_until(func(): return cs.hub_mode, 10.0)
		await create_timer(1.5).timeout
		mark("night")
	var online: bool = await wait_until(func(): return w.hub != null and w.hub.online and w.remote.figures.size() >= 1 and cs.hub_mode, 90.0)
	check("am Hub, der andere Client ist da, Kreaturen vom Hub", online, "Spieler sichtbar: %d, hub_mode %s" % [w.remote.figures.size() if w.remote else -1, str(cs.hub_mode)])
	print("INFO ", role, ": Wolf %d, Heimat %s, Schuetze bei %s (30 m), Versteck %s" % [wi, str(H), str(S1), str(hide)])
	stand(S1 + (Vector2.ZERO if role == "A" else lat * 1.0))
	mark("at_s1")
	await wait_mark(("B" if role == "A" else "A") + "_at_s1")
	var awake: bool = await wait_until(func(): return cs.list[wi]["state"] != &"hidden" and cs.list[wi]["state"] != &"dead", 20.0)
	check("Wolf ist wach (Nacht vom Hub), in seinem Revier", awake and Vector2(cs.list[wi]["pos"].x, cs.list[wi]["pos"].z).distance_to(H) < Creatures.W_REVIER, "%s bei %s" % [cs.list[wi]["state"], str(cs.list[wi]["pos"])])
	await create_timer(0.6).timeout   # Stelle beim Hub angekommen
	var t_shot := 0.0
	if role == "A":   # nachts streift der Wolf: geschossen wird, wenn er ruht; daneben (er lief los) -> naechster Pfeil, hoechstens 6
		var hit := false
		var tries := 0
		while not hit and tries < 6:
			tries += 1
			await wait_until(func(): return cs.list[wi]["state"] == &"rest" and Vector2(float(cs.list[wi].get("tx", 0.0)) - cs.list[wi]["pos"].x, float(cs.list[wi].get("tz", 0.0)) - cs.list[wi]["pos"].z).length() < 0.01, 30.0)
			w.inventory.items[&"arrow"] = 1
			var from: Vector3 = w.player.position + Vector3(0, 1.6, 0)
			var target: Vector3 = (cs.list[wi]["pos"] as Vector3) + Vector3(0, 0.6, 0)
			w.bow.log.clear()
			w.bow.fire(from, aim(from, target, Bow.speed_of(1.0)), 1.0)
			await wait_until(func(): return w.bow.flights.is_empty(), 20.0)
			t_shot = now_s()
			hit = w.bow.log.any(func(e): return e["what"] == "creature" and e["i"] == wi)
			print("INFO A: Schuss %d aus %.1f m (Wolf %s): %s" % [tries, Vector2(target.x - from.x, target.z - from.z).length(), cs.list[wi]["state"], "Treffer" if hit else str(w.bow.log)])
		check("A trifft den Wolf aus ~30 m mit dem echten Bogen (arrow_hit an den Hub)", hit, "%d Pfeile" % tries)
		mark("shot", "%.4f" % t_shot)
	else:
		await wait_mark("A_shot", 30.0)
		t_shot = float(FileAccess.get_file_as_string(sync_dir.path_join("A_shot")))
	stand(hide + (Vector2.ZERO if role == "A" else lat * 1.0))   # ausser Sicht (45 m quer, W_LOSE 35 m)
	var t_chase := -1.0
	var t_still := -1.0
	var t_ret := -1.0
	var still_pos := Vector3.INF
	var last_t := Vector2.INF
	var since := now_s()
	while now_s() - t_shot < 40.0:
		await process_frame   # kopflos: kein frame_post_draw
		var cr: Dictionary = cs.list[wi]
		if t_chase < 0.0 and cr["state"] == &"chase":
			t_chase = now_s() - t_shot
		var tt := Vector2(float(cr.get("tx", cr["pos"].x)), float(cr.get("tz", cr["pos"].z)))
		if tt.distance_to(last_t) > 0.001:
			last_t = tt
			since = now_s()
		var glided: bool = tt.distance_to(Vector2(cr["pos"].x, cr["pos"].z)) < 0.005
		if t_still < 0.0 and cr["state"] == &"chase" and Vector2(cr["pos"].x, cr["pos"].z).distance_to(S1) < 3.5 and glided and now_s() - since >= 1.0:
			t_still = now_s() - t_shot
			still_pos = cr["pos"]
		if t_still >= 0.0 and cr["state"] == &"return":
			t_ret = now_s() - t_shot
			break
	var search := t_ret - t_still + 1.0 if t_ret >= 0.0 and t_still >= 0.0 else -1.0   # still gilt erst 1 s nach dem letzten Schritt
	print("METRIC %s koop chase_nach %.2f s, steht_suchend_ab %.2f s bei %s (%.2f m von der Stelle), aufgegeben_nach %.2f s, suche ~%.2f s" % [
		role, t_chase, t_still, str(still_pos), Vector2(still_pos.x, still_pos.z).distance_to(S1) if still_pos != Vector3.INF else -1.0, t_ret, search])
	check("binnen 0,5 s nach dem Einschlag zeigt dieser Client den Wolf in chase", t_chase >= 0.0 and t_chase <= 0.5, "%.2f s" % t_chase)
	check("Wolf erreicht die Stelle des Schuetzen, sucht <= 8 s (7,3..8,8 s, Takt und Gleiten), gibt auf (return)", search >= 7.3 and search <= 8.8, "%.2f s" % search)
	mark("pos", "%.4f %.4f" % [still_pos.x, still_pos.z])
	await wait_mark(("B" if role == "A" else "A") + "_pos")
	var xy := FileAccess.get_file_as_string(sync_dir.path_join(("B" if role == "A" else "A") + "_pos")).split(" ")
	var dd := Vector2(float(xy[0]) - still_pos.x, float(xy[1]) - still_pos.z).length()
	print("METRIC %s koop stellen_unterschied %.3f m" % [role, dd])
	check("beide Clients zeigen den suchenden Wolf an derselben Stelle (<= 0,05 m)", dd <= 0.05, "%.3f m" % dd)
	mark("done")
	await wait_mark(("B" if role == "A" else "A") + "_done", 60.0)
	print("ZUSAMMENFASSUNG ", role, " ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
