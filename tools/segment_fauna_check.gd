extends SceneTree

## T188a, Befund Dennis: "In fremden Segmenten bewegen sich Kreaturen kaum, lassen sich nicht treffen und greifen nicht an."
## Ein Client (Anna) gegen einen eigenen Hub (segment_fauna_check.sh), kleine Welt, Seed 1337, Nacht (Weltregie ueber den Hub, 23 Uhr).
## Dieselben Messungen erst in der Heimat (0, 0), dann in (1, 0); die Kreaturen fuehrt in beiden Faellen der Hub, gemessen wird, was beim Client ankommt:
##   Schattenwolf: 23 m kein Aggro, 21 m Aggro; Jagdtempo (Weglaenge der Hub-Stellungen / Zeit, solange > 4 m entfernt); Biss kommt (Viertel weg);
##   Treffer zaehlt (Lebensstand sinkt um den Schaden); erlegt -> Beute liegt (Kennung des Hubs).
##   Steinlaeufer: 23 m kein Aggro, 21 m Aggro; Jagdtempo.
## Je Zahl: (1, 0) gegen (0, 0) Abweichung < 5 %, und gegen T150/T153 (Steinlaeufer 3,0 m/s, Wolf 5,0 m/s).
## Ruhe ohne Spieler: Anna verlaesst (1, 0) fuer 20 s - die Schritte und die Rechenzeit von 1_0 im Hub-Log (STAT-SEG) bleiben stehen, der Steinlaeufer
## (angeschlagen) hat beim Wiederkommen denselben Lebensstand und Ort.
var fails := 0
var w: Node
var log_path := ""
var track := -1
var samples := []   ## [ms, x, z, state, hp]
var damage_seen := 0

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

func on_msg(d: Dictionary) -> void:
	if d.get("t", "") == "creatures" and track >= 0 and w._for_my_seg(d):
		for e in d["list"]:
			if int(e[0]) == track:
				samples.append([Time.get_ticks_msec(), float(e[1]), float(e[2]), str(e[4]), float(e[6])])
	elif d.get("t", "") == "cdamage":
		damage_seen += 1

func cr_pos(i: int) -> Vector3:
	return w.creatures.list[i]["pos"]

func state_of(i: int) -> String:
	return str(w.creatures.list[i]["state"])

## Spielerposition `dist` m von der Kreatur, Richtung moeglichst ueber Land (die Kreatur laeuft gerade heran).
func place_from(i: int, dist: float) -> void:
	var c := cr_pos(i)
	var f: HeightField = w.terrain
	var best := Vector2(1, 0)
	var bs := -1e9
	for k in 16:
		var dir := Vector2(cos(k * TAU / 16.0), sin(k * TAU / 16.0))
		var sc := 0.0
		for s in range(1, 8):
			var q := Vector2(c.x, c.z) + dir * dist * s / 7.0
			sc += minf(f.above_water_at(q.x, q.y), 2.0) - absf(f.height_at(q.x, q.y) - c.y) * 0.05
		if sc > bs:
			bs = sc
			best = dir
	var p := Vector2(c.x, c.z) + best * dist
	w.player.place_at(p.x, p.y)

func pick(kind: StringName) -> int:
	var best := -1
	var bd := 1e9
	var sp: Vector2 = w.terrain.find_spawn()
	for i in w.creatures.list.size():
		var cr: Dictionary = w.creatures.list[i]
		if Creatures.kind_of(cr) == kind and str(cr["state"]) != "dead":
			var d := Vector2(cr["pos"].x, cr["pos"].z).distance_to(sp)
			if d < bd:
				bd = d
				best = i
	return best

## Aggro (23 m nein, 21 m ja) und Jagdtempo der Kreatur i. {no23, yes21, speed, n}
func aggro_speed(i: int) -> Dictionary:
	w.vitals.restore()
	track = i
	# erst Abstand, bis die Kreatur nicht mehr jagt (eine Jagd aus einem frueheren Teil der Pruefung zaehlte sonst als Aggro aus 23 m)
	var st0 := state_of(i)
	place_from(i, 80.0)
	await wait_until(func(): return state_of(i) != "chase", 25.0)
	print("INFO Kreatur %d vor der Aggro-Messung: %s, nach Abstand 80 m: %s" % [i, st0, state_of(i)])
	place_from(i, 23.0)
	var d_start := Vector2(cr_pos(i).x, cr_pos(i).z).distance_to(Vector2(w.player.position.x, w.player.position.z))
	var d_min := d_start
	var t3 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t3 < 3000 and state_of(i) != "chase":
		d_min = minf(d_min, Vector2(cr_pos(i).x, cr_pos(i).z).distance_to(Vector2(w.player.position.x, w.player.position.z)))
		await process_frame
	print("INFO Kreatur %d bei 23 m: Abstand zu Beginn %.2f m, kleinster %.2f m, Zustand %s" % [i, d_start, d_min, state_of(i)])
	var no23 := state_of(i) != "chase" or d_min < 22.0   # wandert die Kreatur selbst unter den Aggro-Radius (22 m), ist die Jagd richtig
	samples.clear()
	place_from(i, 21.0)
	var yes21: bool = await wait_until(func(): return state_of(i) == "chase", 4.0)
	await wait_until(func(): return Vector2(cr_pos(i).x, cr_pos(i).z).distance_to(Vector2(w.player.position.x, w.player.position.z)) < 4.0, 12.0)
	var pp := Vector2(w.player.position.x, w.player.position.z)
	var path := 0.0
	var t0 := -1.0
	var t1 := -1.0
	var n := 0
	for k in range(1, samples.size()):
		var a: Array = samples[k - 1]
		var b: Array = samples[k]
		if a[3] != "chase" or b[3] != "chase" or Vector2(b[1], b[2]).distance_to(pp) < 4.5:
			continue
		if t0 < 0.0:
			t0 = a[0]
		t1 = b[0]
		path += Vector2(a[1], a[2]).distance_to(Vector2(b[1], b[2]))
		n += 1
	var speed := path / ((t1 - t0) / 1000.0) if t1 > t0 else 0.0
	return {"no23": no23, "yes21": yes21, "speed": speed, "n": n}

## Wolf: Biss, Treffer, Erlegen mit Beute. {bite_q, hit_drop, hits, killed, loot}
func wolf_fight(i: int) -> Dictionary:
	var q0: int = w.vitals.quarters
	var d0 := damage_seen
	await wait_until(func(): return damage_seen > d0, 8.0)
	await create_timer(0.3).timeout
	var bite_q: int = q0 - w.vitals.quarters
	w.vitals.restore()
	var hp0 := float(w.creatures.list[i]["hp"])
	w.creatures.strike_request.emit(i, 1)
	await wait_until(func(): return float(w.creatures.list[i]["hp"]) < hp0, 4.0)
	var hit_drop := hp0 - float(w.creatures.list[i]["hp"])
	var hits := 1
	var drops0: int = w.loot.drops.size()
	while state_of(i) != "dead" and hits < 40:
		w.vitals.restore()
		var p := cr_pos(i)
		var pp: Vector3 = w.player.position
		if Vector2(p.x, p.z).distance_to(Vector2(pp.x, pp.z)) > 2.5:
			w.player.place_at(p.x + 1.5, p.z)
			await create_timer(0.3).timeout
		w.creatures.strike_request.emit(i, 2)
		hits += 1
		await create_timer(0.5).timeout
	var looted: bool = await wait_until(func(): return w.loot.drops.size() > drops0, 4.0)
	var lid := str(w.loot.drops[-1]["id"]) if looted else ""
	w.vitals.restore()
	return {"bite_q": bite_q, "hit_drop": hit_drop, "hits": hits, "killed": state_of(i) == "dead", "loot": lid}

func stat_seg(key: String) -> Array:
	var last := [-1, -1.0]
	for line in FileAccess.get_file_as_string(log_path).split("\n"):
		if line.contains("STAT-SEG") and line.contains(" %s: " % key):
			var m := RegEx.create_from_string("(\\d+) Schritte, ([0-9.]+) ms").search(line)
			if m != null:
				last = [int(m.get_string(1)), float(m.get_string(2))]
	return last

func measure(seg: String) -> Dictionary:
	var out := {}
	var wi := pick(&"wolf")
	var ri := pick(&"runner")
	out["wolf_i"] = wi
	out["runner_i"] = ri
	out["wolf_var"] = int(w.creatures.list[wi].get("var", 1))
	out["runner"] = await aggro_speed(ri)
	w.player.place_at(w.terrain.find_spawn().x, w.terrain.find_spawn().y)   # Laeufer abschuetteln: weit weg, er kehrt heim
	await create_timer(1.0).timeout
	out["wolf"] = await aggro_speed(wi)
	out["fight"] = await wolf_fight(wi)
	print("METRIC %s: Steinlaeufer %d: 23 m kein Aggro %s, 21 m Aggro %s, Tempo %.2f m/s (%d Stellungen); Wolf %d (Variante %d): 23 m kein Aggro %s, 21 m Aggro %s, Tempo %.2f m/s (%d); Biss %d Viertel, Treffer -%.2f, erlegt %s nach %d Hieben, Beute '%s'" % [seg, ri, str(out["runner"]["no23"]), str(out["runner"]["yes21"]), out["runner"]["speed"], out["runner"]["n"], wi, out["wolf_var"], str(out["wolf"]["no23"]), str(out["wolf"]["yes21"]), out["wolf"]["speed"], out["wolf"]["n"], out["fight"]["bite_q"], out["fight"]["hit_drop"], str(out["fight"]["killed"]), out["fight"]["hits"], out["fight"]["loot"]])
	return out

func dev(a: float, b: float) -> float:
	return absf(a - b) / maxf(absf(b), 1e-6) * 100.0

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var ua := OS.get_cmdline_user_args()
	log_path = ua[ua.find("--hub-log") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein", "--hub", ua[ua.find("--hub") + 1], "--join-welt", "testwelt", "--join-pw", "test", "--join-name", "Anna", "--join-pid", "aaaa1111"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w._autosave_t = -1e12
	var on: bool = await wait_until(func(): return w.hub != null and w.hub.online and w.creatures.hub_mode, 20.0)
	check("mit dem Hub verbunden, Kreaturen vom Hub", on, "")
	if not on:
		quit(1)
		return
	w.hub.message.connect(on_msg)
	w.hub.send({"t": "world_request", "what": "time", "day": 0, "hour": 23.0})   # allein: sofort
	await wait_until(func(): return absf(w.time_of_day.hour - 23.0) < 0.1, 5.0)
	w.time_of_day.hours_per_second = 0.0
	var home := await measure("0_0")
	# nach (1, 0)
	w.segments.force_switch(Vector2i(1, 0))
	w.player.place_at(w.terrain.find_spawn().x, w.terrain.find_spawn().y)   # an Land, nicht jenseits der Wechselgrenze
	var there: bool = await wait_until(func(): return w.segments.cur == Vector2i(1, 0) and w.creatures.hub_mode, 60.0)
	check("in (1, 0), Kreaturen vom Hub", there, "")
	var far := await measure("1_0")
	var rr := 3.0
	var wr := 5.0
	print("METRIC vergleich: Steinlaeufer %.2f / %.2f m/s (Abw. %.1f %%, gegen 3,0: %.1f %%), Wolf %.2f / %.2f m/s (Abw. %.1f %%, gegen 5,0: %.1f %%), Biss %d / %d Viertel (Variante %d / %d), Treffer -%.2f / -%.2f" % [far["runner"]["speed"], home["runner"]["speed"], dev(far["runner"]["speed"], home["runner"]["speed"]), dev(far["runner"]["speed"], rr), far["wolf"]["speed"], home["wolf"]["speed"], dev(far["wolf"]["speed"], home["wolf"]["speed"]), dev(far["wolf"]["speed"], wr), far["fight"]["bite_q"], home["fight"]["bite_q"], far["wolf_var"], home["wolf_var"], far["fight"]["hit_drop"], home["fight"]["hit_drop"]])
	for k in ["runner", "wolf"]:
		var ref := rr if k == "runner" else wr
		check("%s Aggro wie daheim: 23 m nichts, 21 m Jagd (0_0 und 1_0)" % k, home[k]["no23"] and home[k]["yes21"] and far[k]["no23"] and far[k]["yes21"], "")
		check("%s Tempo in (1, 0) wie daheim (< 5 %%) und wie T150/T153 (%.1f m/s, < 5 %%)" % [k, ref], home[k]["n"] >= 5 and far[k]["n"] >= 5 and dev(far[k]["speed"], home[k]["speed"]) < 5.0 and dev(far[k]["speed"], ref) < 5.0, "%.2f / %.2f" % [far[k]["speed"], home[k]["speed"]])
	var bite_ok: bool = home["fight"]["bite_q"] > 0 and far["fight"]["bite_q"] > 0
	if home["wolf_var"] == far["wolf_var"]:
		bite_ok = bite_ok and far["fight"]["bite_q"] == home["fight"]["bite_q"]
	check("Gegenangriff kommt in (1, 0) wie daheim (Biss kostet Viertel; gleiche Variante -> gleicher Schaden)", bite_ok, "%d / %d" % [far["fight"]["bite_q"], home["fight"]["bite_q"]])
	check("Treffer zaehlt in (1, 0) wie daheim: Lebensstand sinkt um genau den Schaden (1)", far["fight"]["hit_drop"] == 1.0 and home["fight"]["hit_drop"] == 1.0, "%.2f / %.2f" % [far["fight"]["hit_drop"], home["fight"]["hit_drop"]])
	check("Beute faellt in (1, 0) wie daheim (erlegt, Kennung des Hubs)", far["fight"]["killed"] and home["fight"]["killed"] and str(far["fight"]["loot"]).begins_with("h") and str(home["fight"]["loot"]).begins_with("h"), "%s / %s" % [far["fight"]["loot"], home["fight"]["loot"]])
	# Ruhe ohne Spieler: Steinlaeufer in (1, 0) anschlagen, dann 20 s weg
	var ri: int = far["runner_i"]
	track = ri
	place_from(ri, 2.0)
	await create_timer(0.6).timeout
	var rhp0 := float(w.creatures.list[ri]["hp"])
	for k in 12:
		if float(w.creatures.list[ri]["hp"]) < rhp0:
			break
		place_from(ri, 2.0)
		await create_timer(0.3).timeout
		w.creatures.strike_request.emit(ri, 1)
		await create_timer(0.6).timeout
	w.player.place_at(w.terrain.find_spawn().x + 60.0, w.terrain.find_spawn().y)   # weg vom Laeufer, damit er nicht mehr jagt (an Land, diesseits der Grenze)
	await create_timer(2.0).timeout
	var leave_hp := float(w.creatures.list[ri]["hp"])
	var leave_pos := cr_pos(ri)
	w.segments.force_switch(Vector2i.ZERO)
	w.player.place_at(w.terrain.find_spawn().x, w.terrain.find_spawn().y)
	await wait_until(func(): return w.segments.cur == Vector2i.ZERO and w.creatures.hub_mode, 60.0)
	await create_timer(3.0).timeout
	var s1 := stat_seg("1_0")
	await create_timer(20.0).timeout
	var s2 := stat_seg("1_0")
	var s00a := stat_seg("0_0")
	w.segments.force_switch(Vector2i(1, 0))
	w.player.place_at(w.terrain.find_spawn().x + 60.0, w.terrain.find_spawn().y)   # wieder dort, wo Anna (1, 0) verlassen hat
	await wait_until(func(): return w.segments.cur == Vector2i(1, 0) and w.creatures.hub_mode, 60.0)
	var back_hp := float(w.creatures.list[ri]["hp"])
	var back_pos := cr_pos(ri)
	print("METRIC ruhe: 1_0 ohne Spieler (20 s): Schritte %d -> %d, Rechenzeit %.1f -> %.1f ms (0_0 mit Spieler zuletzt %d Schritte); Steinlaeufer %d beim Gehen hp %.2f bei %s, beim Wiederkommen hp %.2f bei %s (Abstand %.2f m)" % [s1[0], s2[0], s1[1], s2[1], s00a[0], ri, leave_hp, str(leave_pos.snapped(Vector3.ONE * 0.01)), back_hp, str(back_pos.snapped(Vector3.ONE * 0.01)), Vector2(leave_pos.x, leave_pos.z).distance_to(Vector2(back_pos.x, back_pos.z))])
	check("Ohne Spieler keine Simulation in (1, 0): Schritte und Rechenzeit stehen 20 s still", s1[0] >= 0 and s1[0] == s2[0] and s1[1] == s2[1], "%s -> %s" % [str(s1), str(s2)])
	check("Zustand bleibt beim Wiederkommen: Lebensstand gleich (angeschlagen) und Ort gleich (< 0,5 m)", leave_hp < Creatures.max_hp(w.creatures.list[ri]) and back_hp == leave_hp and Vector2(leave_pos.x, leave_pos.z).distance_to(Vector2(back_pos.x, back_pos.z)) < 0.5, "%.2f / %.2f" % [leave_hp, back_hp])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
