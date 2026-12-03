extends SceneTree

## T242: Tod und Zuordnung ueber den ECHTEN Hub mit zwei echten Spiel-Welten (Anna schiesst/haut, Ben ist FERN, jenseits NEAR_R = 150 m).
## Gesteuert von procworld-server/tools/creature_death_sync_check.py (Hub mit PW_RESPAWN=6). Auch am alten Stand lauffaehig (Zugriffe ueber get()).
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

func alive_count(w: Node) -> int:
	var n := 0
	for cr in w.creatures.list:
		if cr["state"] != &"dead":
			n += 1
	return n

func is_dead(w: Node, i: int) -> bool:
	return w.creatures.list[i]["state"] == &"dead" and float(w.creatures.list[i]["hp"]) <= 0.0

## Anna haut zu, bis Kreatur 0 bei ihr tot ist. Gibt die Zeit (ms) des Todes bei Anna zurueck, -1 wenn nie.
func kill_with(w: Node, i: int) -> int:
	for k in 60:
		if w.creatures.list[i]["state"] == &"dead":
			return Time.get_ticks_msec()
		var cp: Vector3 = w.creatures.list[i]["pos"]
		w.player.place_at(cp.x + 1.5, cp.z)
		w.player.yaw = PI * 0.5
		w.player.rotation.y = w.player.yaw
		w.player.pitch = 0.0
		w.player.camera.rotation.x = 0.0
		await frames(3)
		var origin: Vector3 = w.player.camera.global_position
		var dir: Vector3 = (Vector3(cp.x, cp.y + 0.8, cp.z) - origin).normalized()
		w.creatures.player_strike(origin, dir, 2)
		await wait_until(func(): return w.creatures.list[i]["state"] == &"dead", 0.5)
	return Time.get_ticks_msec() if w.creatures.list[i]["state"] == &"dead" else -1

func _initialize() -> void:
	Creatures.test_variant = 1
	ToolGuard.watch(self, 200.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	var ok_mode: bool = await wait_until(func(): return a.creatures.hub_mode and b.creatures.hub_mode, 6.0)
	check("beide Clients im Hub-Betrieb", ok_mode, "%d / %d Kreaturen" % [a.creatures.list.size(), b.creatures.list.size()])
	var home: Vector3 = a.creatures.list[0]["home"]
	var chits := []
	b.hub.message.connect(func(d: Dictionary): if d.get("t", "") == "chit": chits.append(d))
	# Ben steht 200 m entfernt (nicht in NEAR_R): er bekommt weder chit noch Tick-Eintraege der Kreatur 0
	a.player.place_at(home.x + 14.0, home.z)
	b.player.place_at(home.x + 200.0, home.z)
	await frames(30)
	check("Kreatur 0: bei beiden lebendig vor dem Schuss", not is_dead(a, 0) and not is_dead(b, 0), "hp %s / %s" % [a.creatures.list[0]["hp"], b.creatures.list[0]["hp"]])
	# --- 1 Tod ---
	var t_a := await kill_with(a, 0)
	check("Anna erlegt Kreatur 0 (echter Weg: player_strike -> Hub -> chit)", t_a > 0, "")
	var b_dead: bool = await wait_until(func(): return is_dead(b, 0), 3.0)
	var dt := (Time.get_ticks_msec() - t_a) if t_a > 0 else -1
	print("METRIC tod_bei_ben_ms_nach_anna %d (fern 200 m) alive_a %d alive_b %d" % [dt, alive_count(a), alive_count(b)])
	check("Ben (200 m fern) zeigt dieselbe Kreatur tot, hp 0, innerhalb 0,3 s", b_dead and dt <= 300, "%d ms" % dt)
	check("alive_count bei Anna und Ben gleich", alive_count(a) == alive_count(b), "%d / %d" % [alive_count(a), alive_count(b)])
	# --- 2 Treffer auf das tote Tier ---
	var hp_b := float(b.creatures.list[0]["hp"])
	chits.clear()
	b.creatures.list[0]["state"] = &"rest"   # Zwei-Wahrheiten-Lage: Ben haelt das Tier (noch) fuer lebendig
	b.creatures.list[0]["hp"] = 6.0
	b.hub.send({"t": "chit", "i": b.creatures.hub_of(0), "dmg": 2})
	var got: bool = await wait_until(func(): return not chits.is_empty(), 2.0)
	var rej: Dictionary = chits[0] if got else {}
	check("Treffer von Ben auf das tote Tier: abgelehnt 'bereits tot', kein hp-Feld (0 Schaden)", got and rej.get("ok", true) == false and rej.get("reason", "") == "bereits tot" and not rej.has("hp"), str(rej))
	var healed: bool = await wait_until(func(): return is_dead(b, 0), 2.0)
	check("danach ist das Tier bei Ben wieder tot (hp 0) - keine zwei Wahrheiten", healed, "")
	# --- 3 Wiederkehr (Hub: 6 s) ---
	var up: bool = await wait_until(func(): return not is_dead(a, 0) and not is_dead(b, 0) and float(a.creatures.list[0]["hp"]) > 0.0 and float(b.creatures.list[0]["hp"]) > 0.0, 15.0)
	check("nach der Wiederkehr leben Kreatur 0 bei Anna und Ben (hp > 0)", up, "hp %s / %s" % [a.creatures.list[0]["hp"], b.creatures.list[0]["hp"]])
	# Gegenprobe: Ben kann es toeten, Anna sieht denselben Tod
	b.player.place_at(home.x + 14.0, home.z)
	a.player.place_at(home.x + 200.0, home.z)
	await frames(20)
	var t_b := await kill_with(b, 0)
	var a_dead: bool = await wait_until(func(): return is_dead(a, 0), 3.0)
	check("Ben erlegt das wiedergekehrte Tier, Anna (jetzt fern) sieht denselben Tod", t_b > 0 and a_dead, "")
	var up2: bool = await wait_until(func(): return not is_dead(a, 0) and not is_dead(b, 0), 15.0)
	check("zweite Wiederkehr: bei beiden lebendig", up2, "")
	# --- 4 Zuordnung ohne Gegenstueck ---
	b.player.place_at(home.x + 14.0, home.z)
	await frames(30)
	var cnt0: int = int(b.creatures.get("unmatched_count") if b.creatures.get("unmatched_count") != null else 0)
	var res_cb: Callable = b._on_roster_lost if b.has_method("_on_roster_lost") else Callable()
	if res_cb.is_valid():
		b.creatures.roster_lost.disconnect(res_cb)   # Neuaufbau kurz sperren, um das Ausblenden nach 2 s zu messen
	var roster: Array = b.creatures.get("_roster").duplicate(true) if b.creatures.get("_roster") != null else []
	var broken: Array = roster.duplicate(true)
	if broken.size() > 0:
		broken[0][0] = "nonexistent"   # eine Kreatur weniger in der Hub-Liste: Eintrag 0 hat kein lokales Gegenstueck, lokal 0 kein Hub-Gegenstueck
		b.creatures.set_roster(broken)
	await wait_until(func(): return int(b.creatures.get("unmatched_count") if b.creatures.get("unmatched_count") != null else 0) > cnt0, 3.0)
	var cnt1: int = int(b.creatures.get("unmatched_count") if b.creatures.get("unmatched_count") != null else 0)
	var lg: Array = b.creatures.get("unmatched_log") if b.creatures.get("unmatched_log") != null else []
	print("METRIC ohne_gegenstueck_eintraege %d, letzte Logzeile: %s" % [cnt1 - cnt0, str(lg.back()) if not lg.is_empty() else "-"])
	check("Hub-Eintrag ohne Gegenstueck wird GEMELDET (Zaehler und Logzeile mit hi, Art, Heimat)", cnt1 > cnt0 and not lg.is_empty() and "ohne Gegenstueck" in str(lg.back()) and "hi=0" in str(lg.back()), "")
	var hid: bool = await wait_until(func(): return b.creatures.list[0]["state"] == &"hidden", 3.5)
	check("lokales Tier ohne Hub-Gegenstueck ist nach 2 s ausgeblendet", hid, "state %s" % b.creatures.list[0]["state"])
	# Neuaufbau freigeben: Ben schickt die Liste erneut, der Hub antwortet mit dem vollen Stand samt Zuordnung
	if res_cb.is_valid():
		b.creatures.roster_lost.connect(res_cb)
	var fixed: bool = await wait_until(func(): return b.creatures.list[0]["state"] != &"hidden" and b.creatures.hub_of(0) == 0, 8.0)
	await frames(60)
	var ghosts := 0
	for i in b.creatures.list.size():
		if b.creatures.hub_of(i) < 0 or b.creatures.list[i].get("orphan_hid", false):
			ghosts += 1
	var last_cnt: int = int(b.creatures.get("unmatched_count") if b.creatures.get("unmatched_count") != null else 0)
	check("Zuordnung neu aufgebaut: Tier 0 sichtbar, 0 Geister (ohne Hub-Gegenstueck oder ausgeblendet) nach 5 s", fixed and ghosts == 0, "Geister %d, state %s" % [ghosts, b.creatures.list[0]["state"]])
	print("INFO unmatched_gesamt %d" % last_cnt)
	quit(1 if fails > 0 else 0)
