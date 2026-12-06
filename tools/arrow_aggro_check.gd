extends SceneTree

## T224: Ein Pfeiltreffer macht jede Kreatur feindlich gegen den Schuetzen, auch ausserhalb von Sicht und Revier (lokale KI, ohne Hub). Den Hub und den
## Koop mit zwei Clients prueft tools/arrow_aggro_check.sh dazu. Echte Pfeile ueber Bow.fire (Flug, Treffertest, Creatures.arrow_hit wie im Spiel),
## Zeit in festen Schritten von Hand (Creatures.advance). Die Pruefung nutzt nur allgemeine Wege (fire, advance, Zustand, Stelle) und laeuft deshalb
## unveraendert auch am alten Stand (Gegenprobe: dort 0,00 m).
##  A Schuss aus 60 m auf Waechter, Wolf, Steinlaeufer (nachts): binnen 0,5 s chase, in 2 s Weg in Richtung Schuetze (Winkel <= 30 Grad; Wolf und
##    Steinlaeufer >= 3 m, Waechter >= 2 m: G_SPEED 1,2 m/s schafft in 2 s nur 2,4 m). Leine: Weg bis zum Aufgeben <= 60 m, dabei bis an den Revierrand
##    (sonst haette er nicht verfolgt), danach return/retreat und in 3 s >= 1 m naeher an die Heimat (kein Stehenbleiben an der Grenze).
##    Der Schuetze weicht nach dem Schuss 20 m zurueck: bliebe er stehen, saehe ihn der Wolf am Revierrand (40 m) aus 20 m (W_SIGHT 22) - dann gilt die
##    normale Verfolgung (T153), nicht die Leine des Reizes.
##  B Waechtergruppe: ein Pfeil auf EINEN schlafenden Waechter - alle Waechter der Ruine laufen los (Zaehlung: >= 1 m in 2 s Richtung Schuetze).
##  C Schuss aus 30 m auf einen Wolf, dann geht der Schuetze ausser Sicht (45 m quer, jenseits W_LOSE 35 m; die Kreaturen haben keine Sichtlinie,
##    "hinter dem Felsen" heisst hier: ausser Sichtweite): der Wolf erreicht die Stelle, sucht <= 8 s, gibt auf (return).
##    Zweiter Treffer waehrend der Suche (von einer neuen Stelle 40 m weiter): er laeuft dorthin und sucht dort wieder volle 8 s (erfrischt).
##  D Haus dazwischen: Schuetze im geschlossenen Haus (Boden, 4 Waende, Decke), Wolf 25 m davor: er kommt ans Haus, 0 Eindringlinge, 0 Treffer.
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
var b: Builder
var bow: Bow
const DT := 1.0 / 60.0
const HALF_OUT := 2.125
const HALF_IN := 1.875
var hurt_n := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

func fly_out() -> void:
	var n := 0
	while not bow.flights.is_empty() and n < 900:
		bow.advance(DT)
		n += 1

## Flache Abschussrichtung (ballistisch, Pfeil faellt mit Bow.ARROW_G) von `from` auf `to` mit Tempo v.
static func aim(from: Vector3, to: Vector3, v: float) -> Vector3:
	var d := to - from
	var hx := Vector2(d.x, d.z).length()
	var g := Bow.ARROW_G
	var disc := v * v * v * v - g * (g * hx * hx + 2.0 * d.y * v * v)
	var th := atan((v * v - sqrt(maxf(disc, 0.0))) / (g * hx))
	var hd := Vector2(d.x, d.z).normalized()
	return Vector3(hd.x * cos(th), sin(th), hd.y * cos(th)).normalized()

func body_h(i: int) -> float:
	match Creatures.kind_of(cs.list[i]):
		&"runner", &"wolf":
			return 0.6
		&"guard":
			return 1.3
	return 1.0

## Pfeil aus S (Stand des Schuetzen, Boden) auf Kreatur i. true = getroffen.
func shoot(i: int, s: Vector2) -> bool:
	var from := ground(s) + Vector3(0, 1.6, 0)
	var target: Vector3 = (cs.list[i]["pos"] as Vector3) + Vector3(0, body_h(i), 0)
	w.inventory.items[&"arrow"] = 1
	bow.log.clear()
	bow.fire(from, aim(from, target, Bow.speed_of(1.0)), 1.0)
	fly_out()
	return bow.log.any(func(e): return e["what"] == "creature" and e["i"] == i)

## Gerade Strecke L + dir * t (t in t0..t1) ganz auf Land, Hang hoechstens 0,5 m je 2 m, und ein ebener Hausplatz bei t = 25.
func line_ok(L: Vector2, dir: Vector2, t0: float, t1: float) -> float:
	var worst := 0.0
	var t := t0
	var hp := f.height_at(L.x + dir.x * t0, L.y + dir.y * t0)
	while t <= t1:
		var p := L + dir * t
		if f.above_water_at(p.x, p.y) < 1.0:
			return INF
		var lat := Vector2(-dir.y, dir.x)
		for s in [-3.0, 3.0]:
			var q: Vector2 = p + lat * s
			if f.above_water_at(q.x, q.y) < 1.0:
				return INF
		var h := f.height_at(p.x, p.y)
		worst = maxf(worst, absf(h - hp))
		hp = h
		t += 2.0
	if worst > 0.5:
		return INF
	var hc := L + dir * 25.0
	var h0 := f.height_at(hc.x, hc.y)
	var flat := 0.0
	for gx in [-3.5, 0.0, 3.5]:
		for gz in [-3.5, 0.0, 3.5]:
			flat = maxf(flat, absf(f.height_at(hc.x + gx, hc.y + gz) - h0))
	return worst + flat * 2.0

## Gelaende fuer alle Faelle: Strecke von -20 m bis +85 m auf Land und nicht steil, Hausplatz bei +25 m eben.
func arena() -> Array:
	var half: float = f.config.size_m * 0.5
	var best := [Vector2.INF, Vector2.RIGHT, INF]
	var x := -half + 100.0
	while x < half - 100.0:
		var z := -half + 100.0
		while z < half - 100.0:
			if f.above_water_at(x, z) > 1.5:
				for k in 16:
					var dir := Vector2.from_angle(TAU * k / 16.0)
					var s := line_ok(Vector2(x, z), dir, -20.0, 85.0)
					if s < best[2]:
						best = [Vector2(x, z), dir, s]
			z += 16.0
		x += 16.0
	return best

func kill_all() -> void:
	for cr in cs.list:
		cr["state"] = &"dead"
		cr["respawn"] = 1e9
		cr["atk"] = &""

func put(i: int, p: Vector2, state: StringName) -> void:
	var cr: Dictionary = cs.list[i]
	cr["pos"] = ground(p)
	cr["home"] = cr["pos"]
	cr["state"] = state
	cr["atk"] = &""
	cr["at"] = 0.0
	cr["cd"] = 0.0
	cr["t"] = 30.0   # ruht: im alten Stand streift er nicht zufaellig los
	cr["hp"] = Creatures.max_hp(cr)
	cr["scent"] = -1.0
	cr["flat_t"] = 0.0
	cr.erase("path")
	cr["plan_at"] = -1.0

## Zeit laufen lassen (Spieler = Schuetze an ppos); je Bild fn(t) (true = abbrechen).
func run(seconds: float, ppos: Callable, fn: Callable) -> float:
	var t := 0.0
	while t < seconds - 1e-6:
		w.vitals.advance(DT)
		cs.advance(DT, ppos.call(t), [])
		t += DT
		if fn.call(t):
			break
	return t

func flat2(p: Vector3) -> Vector2:
	return Vector2(p.x, p.z)

## Fall A: Schuss aus 60 m auf Kreatur i (Heimat = Stand), danach 20 m zurueck. Gibt die Messwerte.
func leash_case(i: int, L: Vector2, dir: Vector2, others: Array = []) -> Dictionary:
	var cr: Dictionary = cs.list[i]
	var start := flat2(cr["pos"])
	var home := flat2(cr["home"])
	var S := start + dir * 60.0
	var hit := shoot(i, S)
	var back := ground(S + dir * 20.0)
	var m0: float = cr["moved"]
	var res := {"hit": hit, "chase": -1.0, "d2": 0.0, "ang": 180.0, "path": 0.0, "far": 0.0, "gave": -1.0, "gave_st": &"", "home_gain": 0.0, "others": []}
	var starts := others.map(func(k): return flat2(cs.list[k]["pos"]))
	var gave_d := [0.0]
	run(60.0, func(_t): return back, func(t):
		var p := flat2(cr["pos"])
		if res["chase"] < 0.0 and cr["state"] == &"chase":
			res["chase"] = t
		if absf(t - 2.0) < DT * 0.5:
			var mv := p - start
			res["d2"] = mv.dot(dir)
			res["ang"] = rad_to_deg(mv.angle_to(dir)) if mv.length() > 1e-6 else 180.0
			var o := []
			for n in others.size():
				o.append((flat2(cs.list[others[n]]["pos"]) - (starts[n] as Vector2)).dot(dir))
			res["others"] = o
		var off := (p - home).length()
		if Creatures.is_guard(cr):
			var g: Dictionary = cs.guard_groups[cr["site"]]
			off = (p - Vector2(float(g["gx"]), float(g["gz"]))).length()
		res["far"] = maxf(res["far"], off)
		if res["gave"] < 0.0 and t > 0.3 and (cr["state"] == &"return" or cr["state"] == &"retreat" or cr["state"] == &"patrol"):
			res["gave"] = t
			res["gave_st"] = cr["state"]
			res["path"] = float(cr["moved"]) - m0
			gave_d[0] = (p - home).length()
		if res["gave"] >= 0.0 and t >= res["gave"] + 3.0:
			res["home_gain"] = gave_d[0] - (p - home).length()
			return true
		return false)
	if res["gave"] < 0.0:
		res["path"] = float(cr["moved"]) - m0
	return res

## Fall C: Schuss aus 30 m, dann ausser Sicht; refresh = zweiter Treffer 4 s nach der Ankunft von einer Stelle 40 m weiter.
func hide_case(i: int, L: Vector2, dir: Vector2, refresh: bool) -> Dictionary:
	var cr: Dictionary = cs.list[i]
	var lat := Vector2(-dir.y, dir.x)
	var S1 := L + dir * 30.0
	var S2 := L - dir * 10.0
	var res := {"hit": shoot(i, S1), "hit2": false, "arr": -1.0, "arr2": -1.0, "gave": -1.0, "path": 0.0}
	var hide := [ground(dry(S1, lat, 45.0))]
	var goal := [S1]
	var m0: float = cr["moved"]
	run(60.0, func(_t): return hide[0], func(t):
		var d: float = (flat2(cr["pos"]) - goal[0]).length()
		if res["arr"] < 0.0 and goal[0] == S1 and d <= 2.05:   # PROV_REACHED 2 m (Zahl fest: laeuft auch am alten Stand)
			res["arr"] = t
		elif goal[0] == S2 and res["arr2"] < 0.0 and d <= 2.05:
			res["arr2"] = t
		if refresh and res["arr"] >= 0.0 and goal[0] == S1 and t >= res["arr"] + 4.0:
			cr["hp"] = Creatures.max_hp(cr)   # T312: zwei volle Pfeile (8 - 3 - 3 = 2 von 8 = 25 %) liessen den Wolf fliehen - hier geht es nur ums Erfrischen
			res["hit2"] = shoot(i, S2)
			goal[0] = S2
			hide[0] = ground(dry(S2, -lat, 45.0))
		if res["arr"] >= 0.0 and cr["state"] == &"return":
			res["gave"] = t
			return true
		return false)
	res["path"] = float(cr["moved"]) - m0
	return res

## Versteck quer zur Strecke (Seite side, sonst die andere): nicht im tiefen Wasser (dort verlöre der Wolf die Spur nach W_SCENT_S - ein anderer Fall).
func dry(p: Vector2, side: Vector2, d: float) -> Vector2:
	for s in [side, -side]:
		var q: Vector2 = p + s * d
		if not cs.player_deep(ground(q)):
			return q
	return p + side * d

func build_house(c: Vector2, face: Vector2) -> Dictionary:
	var y: float = f.height_at(c.x, c.y)
	var uf := b.place(&"floor", Vector3(c.x, y, c.y), 0)
	var ft: float = b.piece_by_uid(uf)["pos"].y + Recipes.height(Recipes.find(&"floor")) if uf > 0 else y
	var walls := []
	for spec in [[Vector2(0, -2), 0], [Vector2(0, 2), 0], [Vector2(-2, 0), 1], [Vector2(2, 0), 1]]:
		var off: Vector2 = spec[0]
		walls.append(b.place(&"wall", Vector3(c.x + off.x, ft, c.y + off.y), spec[1]))
	var wt: float = ft + Recipes.height(Recipes.find(&"wall"))
	var uc := b.place(&"ceiling", Vector3(c.x - face.x * 1.8, wt, c.y - face.y * 1.8), 0)
	print("INFO Haus %s: Boden %d, Waende %s, Decke %d (%s)" % [str(c), uf, str(walls), uc, b.message])
	return {"ok": uf > 0 and uc > 0 and walls.all(func(u): return u > 0), "ft": ft}

func _initialize() -> void:
	Creatures.test_variant = 1
	Creatures.test_dodge = 0.0   # T224 prueft Treffer, nicht das Ausweichen (T161)
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.hand.set_process(false)
	cs = w.creatures
	cs.set_process(false)
	f = w.terrain
	b = w.builder
	bow = w.bow
	bow.set_process(false)
	bow.wildlife = null
	bow.ponies = null
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	cs.vegetation = null   # Baeume sind nicht Gegenstand (Strecke frei)
	cs.ruins = null        # Waechter werden auf die Strecke versetzt (keine fremden Mauern)
	cs.night = 1.0
	cs.attack_struck.connect(func(_i, hurt):
		if hurt:
			hurt_n += 1)
	var ar := arena()
	var L: Vector2 = ar[0]
	var dir: Vector2 = ar[1]
	var lat := Vector2(-dir.y, dir.x)
	print("INFO Strecke ab %s Richtung %s (Hang/Ebenheit %.2f)" % [str(L), str(dir), ar[2]])
	check("Strecke -20..85 m auf Land gefunden", L != Vector2.INF, str(L))
	w.player.place_at(L.x + 400.0, L.y + 400.0)   # Spieler weit weg (kein Aufsammeln); die KI bekommt den Schuetzen als ppos
	var pick := {}
	for i in cs.list.size():
		var k: StringName = Creatures.kind_of(cs.list[i])
		if not pick.has(k):
			pick[k] = i
	var site: StringName = cs.list[pick[&"guard"]]["site"]
	var gi := cs.guards_of(site)

	# ---------------- A + B: 60 m
	var res := {}
	for k: StringName in [&"guard", &"wolf", &"runner"]:
		kill_all()
		var others := []
		if k == &"guard":
			var g: Dictionary = cs.guard_groups[site]
			var c := L - dir * 2.5
			g["gx"] = c.x
			g["gz"] = c.y
			g["awake"] = false
			g["aggro"] = false
			g["away"] = 0.0
			for n in gi.size():
				put(gi[n], L + lat * (1.25 if n == 0 else -1.25), &"dormant")
			others = gi.slice(1)
			res[k] = leash_case(gi[0], L, dir, others)
		else:
			put(pick[k], L, &"rest")
			res[k] = leash_case(pick[k], L, dir)
	var names := {&"guard": "Waechter", &"wolf": "Wolf", &"runner": "Steinlaeufer"}
	for k: StringName in res:
		var r: Dictionary = res[k]
		var rr := Creatures.G_AGGRO_R - Creatures.G_EDGE if k == &"guard" else (Creatures.W_REVIER if k == &"wolf" else Creatures.R_REVIER)
		print("METRIC %s treffer %s, chase_nach %.2f s, weg_2s_richtung_schuetze %.2f m (Winkel %.0f Grad), weg_bis_aufgeben %.1f m, weitester_abstand %.1f m (Leine %.1f), aufgeben %.1f s %s, danach_3s_naeher_heim %.2f m" % [
			names[k], r["hit"], r["chase"], r["d2"], r["ang"], r["path"], r["far"], rr, r["gave"], r["gave_st"], r["home_gain"]])
		var need := 2.0 if k == &"guard" else 3.0
		check("A %s aus 60 m getroffen, binnen 0,5 s chase" % names[k], r["hit"] and r["chase"] >= 0.0 and r["chase"] <= 0.5, "%.2f s" % r["chase"])
		check("A %s: in 2 s >= %.0f m in Richtung Schuetze, Winkel <= 30 Grad" % [names[k], need], r["d2"] >= need and r["ang"] <= 30.0, "%.2f m, %.0f Grad" % [r["d2"], r["ang"]])
		check("A %s: Leine haelt - bis an den Rand (>= %.1f m), Weg <= 60 m, danach heim (>= 1 m in 3 s)" % [names[k], rr - 2.0],
			r["far"] >= rr - 2.0 and r["path"] <= 60.0 and r["gave"] >= 0.0 and r["home_gain"] >= 1.0, "%.1f m, %.1f m, %.2f m" % [r["far"], r["path"], r["home_gain"]])
	var go: Array = res[&"guard"]["others"]
	var woke := 1 if res[&"guard"]["d2"] >= 1.0 else 0
	for v in go:
		woke += 1 if v >= 1.0 else 0
	print("METRIC waechtergruppe %d Waechter an der Ruine, losgelaufen %d (Weg in 2 s: %.2f / %s m)" % [gi.size(), woke, res[&"guard"]["d2"], str(go)])
	check("B Waechtergruppe: ein Pfeil auf EINEN - alle %d laufen los (>= 1 m in 2 s)" % gi.size(), woke == gi.size() and gi.size() >= 2, "%d von %d" % [woke, gi.size()])

	# ---------------- C: Suchen und Erfrischen (Wolf)
	kill_all()
	var wi: int = pick[&"wolf"]
	put(wi, L, &"rest")
	var h1 := hide_case(wi, L, dir, false)
	var search1: float = h1["gave"] - h1["arr"] if h1["gave"] >= 0.0 and h1["arr"] >= 0.0 else -1.0
	print("METRIC suche treffer %s, an_der_stelle_nach %.2f s, aufgegeben_nach %.2f s, suche %.2f s, weg %.1f m" % [h1["hit"], h1["arr"], h1["gave"], search1, h1["path"]])
	check("C Wolf erreicht die Stelle des Schuetzen (ausser Sicht), sucht <= 8 s und gibt auf (7,9..8,05 s)", search1 >= 7.9 and search1 <= 8.05, "%.2f s" % search1)
	kill_all()
	put(wi, L, &"rest")
	var h2 := hide_case(wi, L, dir, true)
	var search2: float = h2["gave"] - h2["arr2"] if h2["gave"] >= 0.0 and h2["arr2"] >= 0.0 else -1.0
	print("METRIC erfrischt treffer %s/%s, erste_stelle %.2f s, zweite_stelle %.2f s, aufgegeben %.2f s, suche_an_der_zweiten %.2f s, ab_erster_ankunft %.2f s" % [
		h2["hit"], h2["hit2"], h2["arr"], h2["arr2"], h2["gave"], search2, h2["gave"] - h2["arr"]])
	check("C zweiter Treffer erfrischt: zur neuen Stelle, dort wieder volle 8 s (ab erster Ankunft > 12 s)", h2["hit2"] and search2 >= 7.9 and search2 <= 8.05 and h2["gave"] - h2["arr"] > 12.0,
		"%.2f s, %.2f s" % [search2, h2["gave"] - h2["arr"]])

	# ---------------- D: Haus dazwischen (Schuetze drin, Wolf 25 m davor)
	kill_all()
	b.funde[&"zimmermannsplan"] = true
	w.inventory.base_cap = 2000
	w.inventory.items = {&"wood": 900, &"stone": 900, &"fiber": 200, &"arrow": 1}
	var hc := L + dir * 25.0
	hc = Vector2(snappedf(hc.x, 4.0), snappedf(hc.y, 4.0))   # Bauraster (wie T223): Waende und Decke rasten sauber ein
	var wolf_at := hc - dir * 25.0
	var face := Vector2(signf(-dir.x), 0) if absf(dir.x) > absf(dir.y) else Vector2(0, signf(-dir.y))   # Hausseite zum Wolf
	w.player.place_at(hc.x + lat.x * 8.0, hc.y + lat.y * 8.0)   # Decke braucht die Werkbank in der Naehe des Bauenden
	b.place(&"workbench", ground(hc + lat * 9.0), 0)
	var hs := build_house(hc, face)
	w.player.place_at(L.x + 400.0, L.y + 400.0)
	check("D Aufbau: Haus mit 4 Waenden und Decke steht", hs["ok"], b.message)
	var pin := Vector3(hc.x - face.x * (HALF_IN - 0.4), hs["ft"], hc.y - face.y * (HALF_IN - 0.4))   # an der Rueckwand: der Wolf muesste herein
	put(wi, wolf_at, &"rest")
	var hit_d := shoot(wi, Vector2(pin.x, pin.z))   # Pfeile fliegen durch Module (Bow kennt keine Waende) - der Schuss geht aus dem Haus
	var hearts0: int = w.vitals.hearts
	hurt_n = 0
	var intr := [0]
	var near := [1e9]
	run(14.0, func(_t): return pin, func(_t):
		var p: Vector3 = cs.list[wi]["pos"]
		if absf(p.x - hc.x) < HALF_OUT and absf(p.z - hc.y) < HALF_OUT:
			intr[0] += 1
		near[0] = minf(near[0], Vector2(p.x - hc.x, p.z - hc.y).length())
		return false)
	print("METRIC haus treffer %s, eindringlinge %d, naechster_zur_hausmitte %.2f m, schlaege_getroffen %d, herzen %d -> %d" % [hit_d, intr[0], near[0], hurt_n, hearts0, w.vitals.hearts])
	check("D Haus dazwischen: gereizter Wolf kommt ans Haus (<= 4 m zur Mitte), 0 Eindringlinge, 0 Treffer", hit_d and near[0] <= 4.0 and intr[0] == 0 and hurt_n == 0 and w.vitals.hearts == hearts0,
		"%.2f m, %d, %d" % [near[0], intr[0], hurt_n])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
