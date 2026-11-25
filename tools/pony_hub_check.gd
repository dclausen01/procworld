extends SceneTree

## T131/T134: Fuettern ueber den ECHTEN Hub das Flachs wird erst bei der Bestaetigung abgezogen, bei Ablehnung nie;
## der Futterzaehler ist bei Ben sichtbar. Zwei Welten in einem Prozess. Aufruf ueber tools/pony_hub_check.sh.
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
	w.player.set_physics_process(false)
	return w

func aim(w: Node, i: int, dist := 2.0) -> void:
	var pp: Vector3 = w.ponies.list[i]["pos"]
	w.player.place_at(pp.x + dist, pp.z)
	w.player.yaw = PI * 0.5
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(0.8 - 1.7, dist)
	w.player.camera.rotation.x = w.player.pitch

## Geht langsam (1,8 m/s) bis `dist` an Pony i heran, nachdem ein Sprung auf 12 m Abstand abgeklungen ist (sonst zaehlt der Teleport als Sprint und senkt die Zutraulichkeit).
func approach(w: Node, i: int, dist: float) -> void:
	var pp: Vector3 = w.ponies.list[i]["pos"]
	w.player.place_at(pp.x + 12.0, pp.z)
	await frames(60)
	for k in 400:
		pp = w.ponies.list[i]["pos"]
		var cur: Vector3 = w.player.position
		var to := Vector2(pp.x + dist - cur.x, pp.z - cur.z)
		if to.length() < 0.05:
			break
		var step := minf(to.length(), 0.03)
		w.player.place_at(cur.x + to.normalized().x * step, cur.z + to.normalized().y * step)
		await process_frame
	w.player.yaw = PI * 0.5
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(0.8 - 1.7, dist)
	w.player.camera.rotation.x = w.player.pitch

func _initialize() -> void:
	ToolGuard.watch(self, 170.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	Ponies.test_start_trust = 0.6   # die Hub-Kurve selbst prueft procworld-server/tools/t134_test.py
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	var ok_mode: bool = await wait_until(func(): return a.ponies.hub_mode and b.ponies.hub_mode, 8.0)
	check("beide im Hub-Betrieb mit Ponys", ok_mode and a.ponies.list.size() > 0, "%d Ponys" % a.ponies.list.size())
	a.inventory.items = {&"fiber": 8}
	b.inventory.items = {&"fiber": 8}
	var trust: float = a.ponies.list[0]["trust"]
	check("Hub-Stand: Zutraulichkeit der Ponys (Pruefstand: 0,60 ab Start, ohne Wartezeit)", trust >= 0.6, "%.3f" % trust)
	await approach(a, 0, 2.0)
	await approach(b, 0, 6.0)   # Ben steht ruhig in der Naehe und sieht die Gaben (der Hub meldet nur an Spieler in 150 m)
	# Gabe 1: das Flachs ist erst nach der Bestaetigung weg
	aim(a, 0)
	await frames(30)   # die Position erreicht den Hub mit 10 Hz
	var pi: PonyInteract = a.pony_interact
	var fiber_pre: int = a.inventory.count(&"fiber")
	pi._process(0.0)
	pi.press_e()
	var fiber_immediately: int = a.inventory.count(&"fiber")
	var got: bool = await wait_until(func(): return a.inventory.count(&"fiber") == fiber_pre - 1, 3.0)
	check("Gabe ueber den Hub: Flachs sofort noch %d (unveraendert), nach der Bestaetigung %d" % [fiber_immediately, a.inventory.count(&"fiber")], fiber_immediately == fiber_pre and got, "")
	# Gaben 2-5
	for k in 4:
		aim(a, 0)
		await frames(30)
		pi._process(0.0)
		pi.press_e()
		await frames(20)
	await wait_until(func(): return a.ponies.list[0]["feeds"] == 5 and b.ponies.list[0]["feeds"] == 5, 4.0)
	print("METRIC fuetterzaehler_anna %d ben %d flachs_anna %d zutraulichkeit_ben %.2f" % [a.ponies.list[0]["feeds"], b.ponies.list[0]["feeds"], a.inventory.count(&"fiber"), b.ponies.list[0]["trust"]])
	await wait_until(func(): return bool(b.ponies.list[0].get("rideable", false)), 3.0)
	check("T169 Ben sieht dasselbe: zahm und reitbar (Hub-Stand pfeed/ponies)", bool(a.ponies.list[0].get("tame", false)) and bool(b.ponies.list[0].get("tame", false)) and bool(a.ponies.list[0].get("rideable", false)) and bool(b.ponies.list[0].get("rideable", false)), "Anna %s/%s, Ben %s/%s" % [str(a.ponies.list[0].get("tame")), str(a.ponies.list[0].get("rideable")), str(b.ponies.list[0].get("tame")), str(b.ponies.list[0].get("rideable"))])
	check("5 Gaben: Futterzaehler bei Anna UND Ben = 5, Annas Flachs 8 -> 3", a.ponies.list[0]["feeds"] == 5 and b.ponies.list[0]["feeds"] == 5 and a.inventory.count(&"fiber") == 3, "Anna Flachs %d" % a.inventory.count(&"fiber"))
	aim(a, 0)
	await frames(30)
	pi._process(0.0)
	pi.press_e()
	check("nach 5 Gaben oeffnet E die Auswahl", pi.menu_open and pi.menu_items.size() == 2, str(pi.menu_items))
	pi.close_menu()
	# Ablehnung: Ben ist weit weg und fuettert trotzdem (Test umgeht die lokale Reichweite): Hub lehnt ab, kein Verbrauch
	var pp: Vector3 = b.ponies.list[0]["pos"]
	b.player.place_at(pp.x + 40.0, pp.z)
	await frames(10)
	var b_fiber: int = b.inventory.count(&"fiber")
	b.pony_interact.feed(0)
	await frames(30)
	print("METRIC ben_flachs_vorher %d nachher_ablehnung %d meldung '%s'" % [b_fiber, b.inventory.count(&"fiber"), b.ui._flash])
	check("Ben fuettert aus 40 m: der Hub lehnt ab ('zu weit weg'), Flachs bleibt %d, Zaehler bleibt 5" % b_fiber, b.inventory.count(&"fiber") == b_fiber and "zu weit" in b.ui._flash and a.ponies.list[0]["feeds"] == 5, b.ui._flash)
	# --- T132: Reiten ueber den Hub, exklusiv ---
	aim(a, 0)
	await frames(30)
	pi._process(0.0)
	pi.press_e()
	pi.choose(2)   # Auswahl [2] Aufsteigen
	var rode: bool = await wait_until(func(): return a.player.riding_pony == 0, 3.0)
	check("A steigt auf (pmount -> pride): sitzt im Sattel, Baumodus/Ernten gesperrt", rode and a.gathering.blocked and a.ponies.list[0]["rider"] == a.hub.my_id, "Reiter-id %s" % str(a.ponies.list[0]["rider"]))
	await wait_until(func(): return b.ponies.list[0]["rider"] == a.hub.my_id and b.ponies.list[0]["state"] == &"ridden", 3.0)
	check("B sieht das Pony mit A darauf (Zustand ridden, Reiter = A)", b.ponies.list[0]["rider"] == a.hub.my_id and b.ponies.list[0]["state"] == &"ridden", str(b.ponies.list[0]["state"]))
	# B versucht aufzusteigen: abgelehnt
	b.player.place_at(b.ponies.list[0]["pos"].x + 2.0, b.ponies.list[0]["pos"].z)
	await frames(30)
	b._ride_request(0)
	await frames(30)
	check("B versucht aufzusteigen: abgelehnt 'Pony ist schon besetzt', B sitzt nicht", b.player.riding_pony < 0 and "schon besetzt" in b.ui._flash, b.ui._flash)
	# A reitet 3 s geradeaus, B sieht das Pony mitfahren
	a.player.yaw = PI * 0.5
	a.player.ride_heading = a.player.yaw
	var worst := 0.0
	var hist := []
	var t0 := Time.get_ticks_msec()
	var last_ms := t0
	while Time.get_ticks_msec() - t0 < 3000:
		await process_frame
		var now := Time.get_ticks_msec()
		a.player.step(minf(float(now - last_ms) / 1000.0, 0.05), Vector2(0, 1), false, false)   # echte Bildzeit: gleiche Strecke wie im Spiel
		last_ms = now
		hist.append([now, a.player.position])
		var pb: Vector3 = b.ponies.list[0]["pos"]
		var best := 1e9
		for hh in hist:
			if now - hh[0] <= 600:
				best = minf(best, Vector2(hh[1].x - pb.x, hh[1].z - pb.z).length())
		if now - t0 > 900:
			worst = maxf(worst, best)
	print("METRIC reiter_mitfahrt_groesste_abweichung_bei_ben_m %.2f gestrecke_m %.1f" % [worst, Vector2(a.player.position.x - hist[0][1].x, a.player.position.z - hist[0][1].z).length()])
	check("Pony faehrt bei B mit A mit (Abweichung zu Annas Bahn der letzten 0,6 s <= 0,5 m)", worst <= 0.5, "%.2f m" % worst)
	# Absteigen: pdismount -> pride rider 0
	var pony_at: Vector3 = a.ponies.list[0]["pos"]
	pi.press_e()
	var off: bool = await wait_until(func(): return a.player.riding_pony < 0 and b.ponies.list[0]["rider"] == 0, 3.0)
	await frames(20)
	var drift_b := Vector2(b.ponies.list[0]["pos"].x - pony_at.x, b.ponies.list[0]["pos"].z - pony_at.z).length()
	print("METRIC absteigen_hub_frei %s pony_verschiebung_bei_ben_m %.2f anna_zu_fuss %s rider_ben_sieht %s" % [str(off), drift_b, str(a.player.riding_pony < 0), str(b.ponies.list[0]["rider"])])
	check("A steigt ab (E): frei bei beiden, das Pony bleibt stehen (+-0,5 m)", off and drift_b <= 0.5, "%.2f m" % drift_b)
	b.player.place_at(b.ponies.list[0]["pos"].x + 2.0, b.ponies.list[0]["pos"].z)
	await frames(30)
	b._ride_request(0)
	var b_rode: bool = await wait_until(func(): return b.player.riding_pony == 0, 3.0)
	check("nach dem Absteigen kann B aufsteigen", b_rode, "")
	quit(1 if fails > 0 else 0)
