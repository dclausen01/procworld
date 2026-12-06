extends SceneTree

## T254: Waechter kehrt von der Reviergrenze an den Posten zurueck, statt dort stehen zu bleiben (lokale KI, Seed 1337, kleine Welt;
## den Hub prueft procworld-server/tools/t254_test.py). Die Zeit laeuft in festen Schritten (Creatures.advance), Spieler = Fusspunkt.
##  A Herauslocken: Spieler 30 m vor der Ruine (Waechter kommen), dann 45 m: nach <= 2 s geht er sichtbar zurueck, nach <= 25 s am Posten
##    (<= 1 m), Zustand idle (Ruhezustand der Waechter, siehe Ticket-Abweichung), 0 Treffer noetig; ohne Spieler in Sicht nie > 3 s an derselben Stelle.
##  B Gereizt (T224): Pfeiltreffer aus 50 m, danach dieselbe Rueckkehr (<= 25 s nach dem Treffer am Posten, idle, nie > 3 s Stand).
##  C Wand auf dem Rueckweg (3 Waende quer zwischen Waechter und Posten): nie > 3 s an derselben Stelle, am Ende am Posten.
##  E Grenzfall: Start genau auf 40,0 m und auf 38,0 m (knapp innerhalb, ausserhalb der T201-Zone): dieselbe Rueckkehr.
##  D Unveraendert: Spieler kommt zurueck ins Revier -> der Waechter verfolgt wieder (Abstand nimmt ab).
## "An derselben Stelle" = in einem 3-s-Fenster weniger als 0,3 m bewegt, solange er nicht am Posten ist.
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
var b: Builder
const DT := 1.0 / 60.0
const STAND_WIN := 3.0
const STAND_EPS := 0.3

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)

func at(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

## Begehbare Richtung von der Ruinenmitte aus: 0..48 m ohne Wasser, ohne steile Stufe, nicht in Ruinenmauern.
func good_dir(c: Vector2) -> Vector2:
	var best := Vector2.ZERO
	var best_v := 1e9
	for k in 16:
		var u := Vector2.from_angle(TAU * k / 16.0)
		var worst := 0.0
		var ok := true
		var prev := f.height_at(c.x + u.x * 4.0, c.y + u.y * 4.0)
		var r := 4.5
		while r <= 48.0:
			var p := c + u * r
			var h := f.height_at(p.x, p.y)
			if f.above_water_at(p.x, p.y) < 0.8 or (r > 8.0 and w.ruins.push_out(p, h, 1.5, 1.0, 0.3).distance_to(p) > 0.01):
				ok = false
				break
			worst = maxf(worst, absf(h - prev) / 0.5)
			prev = h
			r += 0.5
		if ok and worst < best_v:
			best_v = worst
			best = u
	print("INFO Richtung %s, steilste Stufe %.2f" % [str(best), best_v])
	return best

func reset_guards(gi: Array, g: Dictionary) -> void:
	for k in gi:
		var cr: Dictionary = cs.list[k]
		cr["pos"] = cr["home"]
		cr["state"] = &"idle"
		cr["atk"] = &""
		cr["t"] = 0.0
		cr["hp"] = float(Creatures.G_HP)
		cr.erase("path")
		cr["plan_at"] = -1.0
		cs._prov_clear(cr)
	g["aggro"] = false
	g["away"] = 0.0

## Laeuft `secs` mit dem Spieler an `pp`. Zaehlt je Waechter: laengster Stand (Fenster), Zeitpunkt "sichtbar zurueck", Ankunft am Posten.
func watch(gi: Array, pp: Vector3, secs: float, rec: Dictionary) -> void:
	var t := 0.0
	var hist := {}
	for k in gi:
		hist[k] = []
		if not rec.has(k):
			rec[k] = {"stand": 0.0, "back": -1.0, "home": -1.0, "d0": flat(cs.list[k]["pos"]).distance_to(flat(cs.list[k]["home"])), "since": -1.0,
				"gu0": int(cs.list[k].get("gave_up", 0)), "gu": -1.0, "leash_d": -1.0}
	while t < secs - 1e-6:
		w.vitals.advance(DT)
		cs.advance(DT, pp, [])
		t += DT
		for k in gi:
			var cr: Dictionary = cs.list[k]
			var r: Dictionary = rec[k]
			var dh := flat(cr["pos"]).distance_to(flat(cr["home"]))
			if r["gu"] < 0.0 and int(cr.get("gave_up", 0)) > int(r["gu0"]):
				r["gu"] = t   # T224: Reiz aufgegeben (Leine oder Suche vorbei)
				r["leash_d"] = dh
			if r["back"] < 0.0 and dh < float(r["d0"]) - 0.25:
				r["back"] = t
			if r["home"] < 0.0 and dh <= 1.0 and cr["state"] == &"idle":
				r["home"] = t
			var hk: Array = hist[k]
			hk.append([t, flat(cr["pos"])])
			while hk.size() > 1 and t - float(hk[0][0]) > STAND_WIN + 1e-6:
				hk.pop_front()
			# Stand: Fenster voll (3 s), Bewegung im Fenster < STAND_EPS, nicht am Posten
			if dh > 1.0 and t - float(hk[0][0]) >= STAND_WIN - DT * 0.5:
				var span := 0.0
				for e in hk:
					span = maxf(span, (e[1] as Vector2).distance_to(hk[0][1]))
				if span < STAND_EPS:
					if float(r["since"]) < 0.0:
						r["since"] = t - STAND_WIN
					r["stand"] = maxf(float(r["stand"]), t - float(r["since"]))
				else:
					r["since"] = -1.0
			elif dh <= 1.0:
				r["since"] = -1.0

func _initialize() -> void:
	Creatures.test_dodge = 0.0
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	cs = w.creatures
	f = w.terrain
	b = w.builder
	cs.process_mode = Node.PROCESS_MODE_DISABLED
	w.wildlife.set_process(false)
	cs.night = 0.0
	var hits := [0]
	cs.attack_struck.connect(func(_i, hurt):
		if hurt:
			hits[0] += 1
			w.vitals.hearts = w.vitals.max_hearts)   # Pruefstand: auffuellen, der Spieler soll nicht sterben

	# Ruine mit Waechtern und begehbarer Richtung
	var site_id: StringName = &""
	var u := Vector2.ZERO
	var c := Vector2.ZERO
	for s in w.ruins.all_sites():
		if cs.guards_of(s["id"]).is_empty():
			continue
		c = Vector2(s["relic"].x, s["relic"].z)
		u = good_dir(c)
		if u != Vector2.ZERO:
			site_id = s["id"]
			break
	check("Ruine mit Waechtern und freier Richtung", site_id != &"", str(site_id))
	if site_id == &"":
		quit(1)
		return
	var gi: Array = cs.guards_of(site_id)
	var g: Dictionary = cs.guard_groups[site_id]
	cs.wake_site(site_id)
	print("INFO Ruine %s, Mitte %s, Waechter %s, Posten %s / %s" % [site_id, str(c), str(gi), str(flat(cs.list[gi[0]]["home"])), str(flat(cs.list[gi[1]]["home"]))])
	var p30 := at(c + u * 30.0)
	var p45 := at(c + u * 45.0)
	var p50 := at(c + u * 50.0)

	# ---------------- A: herauslocken (30 m), dann 45 m weg
	reset_guards(gi, g)
	var lure := {}
	watch(gi, p30, 25.0, lure)
	var gd := []
	for k in gi:
		gd.append(flat(cs.list[k]["pos"]).distance_to(c))
	print("METRIC A Lockphase: Waechter %.2f / %.2f m von der Mitte, Zustand %s / %s" % [gd[0], gd[1], cs.list[gi[0]]["state"], cs.list[gi[1]]["state"]])
	check("A Lockphase: beide Waechter folgen bis an den Spieler (>= 25 m von der Mitte)", gd[0] >= 25.0 and gd[1] >= 25.0, "%.1f / %.1f m" % [gd[0], gd[1]])
	var ra := {}
	hits[0] = 0
	watch(gi, p45, 25.0, ra)
	for k in gi:
		var r: Dictionary = ra[k]
		var cr: Dictionary = cs.list[k]
		var dh := flat(cr["pos"]).distance_to(flat(cr["home"]))
		print("METRIC A Waechter %d: Start %.2f m vom Posten, sichtbar zurueck nach %.2f s, am Posten nach %.2f s, nach 25 s %.2f m, Zustand %s, laengster Stand %.2f s" % [
			k, r["d0"], r["back"], r["home"], dh, cr["state"], r["stand"]])
		check("A W%d geht innerhalb 2 s sichtbar zurueck" % k, r["back"] >= 0.0 and r["back"] <= 2.0, "%.2f s" % r["back"])
		check("A W%d nach <= 25 s am Posten (<= 1 m), Zustand idle" % k, dh <= 1.0 and cr["state"] == &"idle" and r["home"] >= 0.0, "%.2f m, %s, %.2f s" % [dh, cr["state"], r["home"]])
		check("A W%d nie > 3 s an derselben Stelle (ohne Spieler in Sicht)" % k, float(r["stand"]) <= STAND_WIN + 1e-3, "%.2f s" % r["stand"])
	check("A 0 Treffer noetig (kein Treffer auf den Spieler beim Rueckweg)", hits[0] == 0, str(hits[0]))

	# ---------------- B: gereizt per Pfeil aus 50 m. Der Weg zur Leine (38,5 m, Verfolgungstempo 1,2 m/s) ist T224 und dauert ~30 s;
	# die 25 s des Tickets zaehlen ab dem Aufgeben ("danach dieselbe Rueckkehr").
	reset_guards(gi, g)
	var shot := cs.arrow_hit(gi[0], 1.0, p50)
	var rb := {}
	watch(gi, p50, 75.0, rb)
	for k in gi:
		var r: Dictionary = rb[k]
		var cr: Dictionary = cs.list[k]
		var dh := flat(cr["pos"]).distance_to(flat(cr["home"]))
		var back_s: float = float(r["home"]) - float(r["gu"]) if r["home"] >= 0.0 and r["gu"] >= 0.0 else INF
		print("METRIC B Waechter %d (Treffer %s): aufgegeben nach %.2f s (%.2f m vom Posten), am Posten nach %.2f s (= %.2f s nach dem Aufgeben), Ende %.2f m, Zustand %s, laengster Stand %.2f s" % [
			k, shot, r["gu"], r["leash_d"], r["home"], back_s, dh, cr["state"], r["stand"]])
		check("B W%d gereizt: Reiz endet an der Leine (aufgegeben)" % k, r["gu"] >= 0.0, "%.2f s" % r["gu"])
		check("B W%d gereizt: <= 25 s nach dem Aufgeben am Posten (<= 1 m), idle" % k, back_s <= 25.0 and dh <= 1.0 and cr["state"] == &"idle", "%.2f s, %.2f m, %s" % [back_s, dh, cr["state"]])
		check("B W%d gereizt: nie > 3 s an derselben Stelle" % k, float(r["stand"]) <= STAND_WIN + 1e-3, "%.2f s" % r["stand"])

	# ---------------- C: drei Waende quer auf dem Rueckweg
	reset_guards(gi, g)
	b.funde[&"zimmermannsplan"] = true
	b.funde[&"verwitterter_plan"] = true
	w.inventory.base_cap = 2000
	w.inventory.items = {&"wood": 900, &"stone": 900, &"fiber": 200}
	var lat := Vector2(-u.y, u.x)
	var mid := c + u * 18.0
	var rot := 0 if absf(lat.x) > 0.5 else 1
	var uids := []
	for o in [-4.0, 0.0, 4.0]:
		var q: Vector2 = mid + lat * o
		uids.append(b.place(&"wall", Vector3(q.x, f.height_at(q.x, q.y), q.y), rot))
	print("INFO C Waende %s (%s), Achse %s" % [str(uids), b.message, str(lat)])
	check("C Aufbau: drei Waende quer", uids.all(func(x): return x > 0), str(uids))
	for k in gi:
		var cr: Dictionary = cs.list[k]
		cr["pos"] = at(c + u * 30.0 + lat * (0.5 if k == gi[0] else -1.0))
		cr["state"] = &"chase"
	g["aggro"] = true
	var rc := {}
	watch(gi, p45, 40.0, rc)
	for k in gi:
		var r: Dictionary = rc[k]
		var cr: Dictionary = cs.list[k]
		var dh := flat(cr["pos"]).distance_to(flat(cr["home"]))
		print("METRIC C Waechter %d: am Posten nach %.2f s, Ende %.2f m, Zustand %s, laengster Stand %.2f s" % [k, r["home"], dh, cr["state"], r["stand"]])
		check("C W%d mit Wand: nie > 3 s an derselben Stelle" % k, float(r["stand"]) <= STAND_WIN + 1e-3, "%.2f s" % r["stand"])
		check("C W%d mit Wand: am Ende am Posten (<= 1 m)" % k, dh <= 1.0, "%.2f m" % dh)
	for x in uids:
		if x > 0:
			b.remove(int(x))

	# ---------------- E: Grenzfall genau auf der Grenze (40,0 m und 38,0 m, knapp ausserhalb der T201-Zone G_EDGE) - Kandidat 2 des Tickets
	for rr in [Creatures.G_AGGRO_R, Creatures.G_AGGRO_R - Creatures.G_EDGE - 0.5]:
		reset_guards(gi, g)
		var ce: Dictionary = cs.list[gi[0]]
		cs.list[gi[1]]["state"] = &"dormant"
		ce["pos"] = at(c + u * rr)
		ce["state"] = &"chase"
		g["aggro"] = true
		var re := {}
		watch([gi[0]], p45, 25.0, re)
		var r: Dictionary = re[gi[0]]
		var dh := flat(ce["pos"]).distance_to(flat(ce["home"]))
		print("METRIC E Start %.1f m von der Mitte: sichtbar zurueck nach %.2f s, am Posten nach %.2f s, Ende %.2f m, Zustand %s, laengster Stand %.2f s" % [rr, r["back"], r["home"], dh, ce["state"], r["stand"]])
		check("E Start %.1f m: zurueck <= 2 s, am Posten <= 25 s, idle, nie > 3 s Stand" % rr, r["back"] >= 0.0 and r["back"] <= 2.0 and dh <= 1.0 and ce["state"] == &"idle" and float(r["stand"]) <= STAND_WIN + 1e-3,
			"%.2f s / %.2f m / %s / %.2f s" % [r["back"], dh, ce["state"], r["stand"]])

	# ---------------- F: Spieler pendelt an der Grenze (alle 0,5 s zwischen 39 und 41 m) bzw. steht reglos knapp draussen (40,5 m), in Sicht
	for mode in ["pendel", "steht"]:
		reset_guards(gi, g)
		var cf: Dictionary = cs.list[gi[0]]
		cs.list[gi[1]]["state"] = &"dormant"
		cf["pos"] = at(c + u * 30.0)
		cf["state"] = &"chase"
		g["aggro"] = true
		var rf := {}
		for n in 40:   # 20 s in 0,5-s-Stuecken
			var rr: float = (39.0 if n % 2 == 0 else 41.0) if mode == "pendel" else 40.5
			watch([gi[0]], at(c + u * rr), 0.5, rf)
		var rg: Dictionary = rf[gi[0]]
		var dhf := flat(cf["pos"]).distance_to(flat(cf["home"]))
		print("METRIC F %s: nach 20 s %.2f m vom Posten, Zustand %s, laengster Stand %.2f s" % [mode, dhf, cf["state"], rg["stand"]])
		if mode == "steht":
			check("F steht draussen (40,5 m): Waechter nach 20 s am Posten (<= 1 m), idle, kein Stand > 3 s", dhf <= 1.0 and cf["state"] == &"idle" and float(rg["stand"]) <= STAND_WIN + 1e-3, "%.2f m / %s / %.2f s" % [dhf, cf["state"], rg["stand"]])
		else:
			check("F pendelt an der Grenze (39/41 m): Waechter bleibt nie > 3 s an derselben Stelle stehen", float(rg["stand"]) <= STAND_WIN + 1e-3, "%.2f s" % rg["stand"])

	# ---------------- D: Spieler kommt zurueck ins Revier -> Verfolgung wie bisher
	reset_guards(gi, g)
	watch(gi, p30, 10.0, {})
	watch(gi, p45, 3.0, {})
	var d0 := flat(cs.list[gi[0]]["pos"]).distance_to(flat(p30))
	watch(gi, p30, 4.0, {})
	var d1 := flat(cs.list[gi[0]]["pos"]).distance_to(flat(p30))
	print("METRIC D zurueck ins Revier: Abstand zum Spieler %.2f -> %.2f m, Zustand %s" % [d0, d1, cs.list[gi[0]]["state"]])
	check("D Spieler wieder im Revier: Waechter verfolgt (Abstand nimmt ab)", d1 < d0 - 1.0, "%.2f -> %.2f m" % [d0, d1])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
