extends SceneTree

## T133: Kreaturen ueber den ECHTEN Hub, zwei Welten (Anna, Ben) in einem Prozess plus ein spaeter Beitritt (Cleo). Gesteuert von tools/creature_hub_check.sh.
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

func stand_near(w: Node, p: Vector3, dx: float, dz: float) -> void:
	w.player.place_at(p.x + dx, p.z + dz)

func cpos(w: Node, i: int) -> Vector3:
	return w.creatures.list[i]["pos"]

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	ToolGuard.watch(self, 140.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	check("Anna: mit Hub verbunden, Kreaturen vorhanden", a.hub != null and a.hub.online and a.creatures.list.size() >= 1, "%d Kreaturen" % a.creatures.list.size())
	var b = await new_world("Ben", "bbbb2222")
	check("Ben: mit Hub verbunden", b.hub != null and b.hub.online, "")
	var ok_mode: bool = await wait_until(func(): return a.creatures.hub_mode and b.creatures.hub_mode, 6.0)
	check("beide Clients im Hub-Betrieb (Hub fuehrt die Kreaturen, Anna hat creature_init geschickt)", ok_mode, "")
	# T130/T134: Ponys im Hub: Anna hat pony_init geschickt (Herden, Zutraulichkeit), beide zeigen denselben Stand
	var pok: bool = await wait_until(func(): return a.ponies.hub_mode and b.ponies.hub_mode, 6.0)
	var pd := 0.0
	if pok:
		for i in a.ponies.list.size():
			pd = maxf(pd, a.ponies.list[i]["pos"].distance_to(b.ponies.list[i]["pos"]))
	print("METRIC ponys_im_hub %d groesster_abstand_a_b_m %.3f zutraulichkeit_a %.2f b %.2f" % [a.ponies.list.size(), pd, a.ponies.list[0]["trust"], b.ponies.list[0]["trust"]])
	check("Ponys: beide Clients im Hub-Betrieb, gleiche Stellen (<= 0,3 m), gleiche Zutraulichkeit", pok and a.ponies.list.size() > 0 and pd <= 0.3 and absf(float(a.ponies.list[0]["trust"]) - float(b.ponies.list[0]["trust"])) < 0.001, "%d Ponys" % a.ponies.list.size())
	var home: Vector3 = a.creatures.list[0]["home"]
	print("INFO Kreatur 0: Heimat (%.1f, %.1f), %d Kreaturen insgesamt" % [home.x, home.z, a.creatures.list.size()])
	# --- weit weg: Nachrichtenzahl 0 ---
	var far := Vector3(home.x + 400.0, 0, home.z + 400.0)
	var counts := [0]
	var tap := func(d: Dictionary): if d.get("t", "") == "creatures": counts[0] += 1
	a.hub.message.connect(tap)
	b.hub.message.connect(tap)
	a.player.place_at(-400.0 if home.x > 0 else 400.0, -400.0 if home.z > 0 else 400.0)
	b.player.place_at(a.player.position.x + 5.0, a.player.position.z)
	await frames(30)
	counts[0] = 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 6000:
		await process_frame
	print("METRIC creatures_nachrichten_fern_6s %d" % counts[0])
	check("beide Spieler fern von allen Revieren: 0 Kreaturen-Nachrichten in 6 s", counts[0] == 0, "%d" % counts[0])
	# --- beide im Revier 0, Kreatur an beiden an derselben Stelle ---
	stand_near(a, home, 14.0, 0.0)
	stand_near(b, home, -14.0, 3.0)
	await wait_until(func(): return counts[0] > 5, 4.0)
	await frames(40)
	var d_ab := cpos(a, 0).distance_to(cpos(b, 0))
	print("METRIC kreatur0_abstand_a_b_m %.3f a=%s b=%s" % [d_ab, cpos(a, 0), cpos(b, 0)])
	check("Kreatur 0 liegt bei Anna und Ben innerhalb 0,3 m", d_ab <= 0.3, "%.3f m" % d_ab)
	# --- Annaeherung: Verfolgung, Spruenge zwischen zwei Bildern <= 0,5 m ---
	var prev: Vector3 = cpos(a, 0)
	var max_jump := 0.0
	var chased := false
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 5000:
		var cp: Vector3 = cpos(a, 0)
		a.player.place_at(cp.x + 3.0, cp.z)   # Spieler steht 3 m neben der Kreatur (Sichtweite am Tag 5 m)
		b.player.place_at(cp.x - 8.0, cp.z)
		await process_frame
		var now: Vector3 = cpos(a, 0)
		max_jump = maxf(max_jump, Vector2(now.x - prev.x, now.z - prev.z).length())
		prev = now
		chased = chased or a.creatures.list[0]["state"] == &"chase" or a.creatures.list[0]["atk"] != &""
	print("METRIC groesster_sprung_zwischen_bildern_m %.3f" % max_jump)
	check("Verfolgung sichtbar (chase/Angriff), Spruenge zwischen zwei Bildern <= 0,5 m", chased and max_jump <= 0.5, "groesster Sprung %.3f m" % max_jump)
	# --- spaeter Beitritt waehrend der Verfolgung ---
	var c = await new_world("Cleo", "cccc3333")
	var d_join := cpos(a, 0).distance_to(cpos(c, 0))   # Stand aus welcome (zum Zeitpunkt des Beitritts) gegen die Live-Stelle: Hub-Zeit seit dem Beitritt
	stand_near(c, home, 10.0, 0.0)
	var prev_c: Vector3 = cpos(c, 0)
	var max_jump_c := 0.0
	for k in 90:
		var cpa: Vector3 = cpos(a, 0)
		a.player.place_at(cpa.x + 3.0, cpa.z)
		await process_frame
		var nc: Vector3 = cpos(c, 0)
		max_jump_c = maxf(max_jump_c, Vector2(nc.x - prev_c.x, nc.z - prev_c.z).length())
		prev_c = nc
	var d_ac := cpos(a, 0).distance_to(cpos(c, 0))
	print("METRIC beitritt_abstand_beim_start_m %.3f nach_1_5_s_m %.3f groesster_sprung_m %.3f zustand_c %s zustand_a %s" % [d_join, d_ac, max_jump_c, c.creatures.list[0]["state"], a.creatures.list[0]["state"]])
	check("Cleo tritt in der Verfolgung bei: Zustand chase uebernommen, gleitet ohne Sprung (<= 0,5 m je Bild) und liegt nach 1,5 s bei Anna (<= 0,3 m)", c.creatures.hub_mode and c.creatures.list[0]["state"] == &"chase" and max_jump_c <= 0.5 and d_ac <= 0.3, "Start %.3f m, nach 1,5 s %.3f m, groesster Sprung %.3f m" % [d_join, d_ac, max_jump_c])
	# --- Treffer ueber den Hub ---
	var cr_pos: Vector3 = cpos(a, 0)
	a.player.place_at(cr_pos.x + 1.5, cr_pos.z)
	a.player.yaw = PI * 0.5   # blickt nach -X, die Kreatur liegt westlich
	a.player.rotation.y = a.player.yaw
	a.player.pitch = 0.0
	a.player.camera.rotation.x = 0.0
	await frames(4)
	var hp_before: int = a.creatures.list[0]["hp"]
	var origin: Vector3 = a.player.camera.global_position
	var dir: Vector3 = (Vector3(cpos(a, 0).x, cpos(a, 0).y + 0.8, cpos(a, 0).z) - origin).normalized()
	var idx: int = a.creatures.player_strike(origin, dir, 2)
	var gleich: bool = await wait_until(func(): return a.creatures.list[0]["hp"] == hp_before - 2 and b.creatures.list[0]["hp"] == hp_before - 2 and c.creatures.list[0]["hp"] == hp_before - 2, 3.0)
	print("METRIC hp_vorher %d hp_anna %d hp_ben %d hp_cleo %d" % [hp_before, a.creatures.list[0]["hp"], b.creatures.list[0]["hp"], c.creatures.list[0]["hp"]])
	check("Treffer (Anna, Axt 2): Hub verteilt, bei allen drei HP %d -> %d" % [hp_before, hp_before - 2], idx == 0 and gleich, "Anna %d, Ben %d, Cleo %d" % [a.creatures.list[0]["hp"], b.creatures.list[0]["hp"], c.creatures.list[0]["hp"]])
	# T314: drei Spieler in 40 m -> der Hub fuehrt in der Begegnung 6 x (1 + 0,5 x 2) = 12 Leben; "alle HP" heisst voll fuer drei
	check("lokal wurde NICHT vorab getroffen (Anna hatte vor der Antwort noch alle HP: 12 = 6 x2,0 fuer drei Spieler, T314)", hp_before == 12, "hp_vorher %d" % hp_before)
	# --- Hub weg: lokale KI uebernimmt ---
	a.hub.close()
	await frames(5)
	check("Hub-Verbindung weg: Anna faellt auf die lokale KI zurueck", not a.creatures.hub_mode, "")
	quit(1 if fails > 0 else 0)
