extends SceneTree

## T306: Gegner je Inseltyp. Welt Seed 1 (Inseltypen "types1"), Segmentwechsel ueber den Spielweg (Segments.force_switch) in je ein Segment jedes Typs.
## Kopflos (Teil 1): Leben/Schaden gemessen, Zahl je Art, Steinhaut (Pfeil/Axt), Moor-Ausweichen, Mischwald lauert (7 m ja, 9,5 m nein), Nord tags wach,
## Frost (echter Treffer einer Nord-Kreatur, dann W gedrueckt: Tempo je Physikschritt), Gift (echter Treffer, Viertel je Bild), Glut (an Land / in 0,7 m
## tiefem Wasser), Nebel (Moor nachts: Instanz verborgen ab 8 m, waehrend die Kreatur echt herankommt).
## Mit Bild (Teil 2, xvfb): sieben Nachtkreaturen (B) nebeneinander, je eine Inselpraegung - Pixelfarbe je Typ, Abstand >= 25 RGB; Render 128_praegung.
## Alle Zugriffe auf T306-Teile laufen ueber get()/has_method(), damit dieselbe Pruefung auch den alten Stand misst (Gegenprobe rot mit Zahl).
var fails := 0
var w: Node
var cs: Creatures
const SEG := {&"heimat": Vector2i(0, 0), &"mischwald": Vector2i(1, 0), &"nord": Vector2i(1, -1), &"tropen": Vector2i(0, 1), &"fels": Vector2i(-1, 0),
		&"moor": Vector2i(2, 0), &"vulkan": Vector2i(-1, -2)}
const ORDER: Array[StringName] = [&"heimat", &"mischwald", &"nord", &"tropen", &"fels", &"moor", &"vulkan"]
const RUNNER_B := {&"heimat": 10.0, &"mischwald": 10.0, &"nord": 12.0, &"tropen": 8.5, &"fels": 13.0, &"moor": 10.0, &"vulkan": 14.0}
const DT := 1.0 / 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func goto(t: StringName) -> void:
	if w.segments.cur != SEG[t]:
		w.segments.force_switch(SEG[t])
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(3)
	cs = w.creatures
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)

func isle_of(cr: Dictionary) -> StringName:
	return cr.get("isle", &"heimat")

func count_kinds() -> Dictionary:
	var c := {"night": 0, "runner": 0, "guard": 0, "wolf": 0, "giant": 0, "crab": 0, "frostwolf": 0, "alpha": 0, "lizard": 0, "eagle": 0, "ember": 0, "dragon": 0}
	for cr in cs.list:
		if cr.get("extra", false):
			continue   # T358: T306 regelt den Bestand je Inseltyp, die Zusaetze zaehlt enemy_density_check
		var k: StringName = Creatures.kind_of(cr)
		c["night" if k == &"" else str(k)] += 1
	return c

func first_of(kind: StringName) -> int:
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == kind:
			return i
	return -1

## Alle ausser Kreatur `keep` aus dem Spiel nehmen (tot, keine Wiederkehr), damit nur sie handelt.
func only(keep: int) -> void:
	for i in cs.list.size():
		if i != keep:
			cs.list[i]["state"] = &"dead"
			cs.list[i]["respawn"] = 1e9
	cs._sync()

func heal() -> void:
	w.vitals.hearts = 3
	w.vitals.invuln = 0.0

## Ebene Stelle nahe p (Land), fuer Gehproben.
func flat_near(c0: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3(c0.x, f.height_at(c0.x, c0.y), c0.y)
	var bs := 1e9
	for dx in range(-200, 201, 10):
		for dz in range(-200, 201, 10):
			var c := c0 + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 13:
				var h := f.height_at(c.x, c.y - 24.0 + i * 2.0)
				lo = minf(lo, h)
				hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, f.height_at(c.x, c.y), c.y)
	return best

## Echter Treffer: Nachtkreatur i greift den Spieler an (Spieler steht 1,2 m daneben, KI laeuft im Spielablauf). Gibt die Viertel direkt danach (-1: kein Treffer).
func take_hit(i: int) -> int:
	only(i)
	heal()
	var cr: Dictionary = cs.list[i]
	cr["state"] = &"rest"
	cr["t"] = 0.0
	var p: Vector3 = cr["pos"]
	w.player.place_at(p.x + 1.2, p.z)
	var q0: int = w.vitals.quarters
	var t0 := Time.get_ticks_msec()
	while w.vitals.quarters == q0 and Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	var q: int = w.vitals.quarters
	cr["state"] = &"dead"   # danach keine weiteren Treffer: gemessen wird nur, was der eine Treffer nachzieht
	cr["respawn"] = 1e9
	return q if q != q0 else -1

## Kreaturen-Bild (Spielweg: Creatures._process mit fester Schrittweite) n-mal; gibt die Viertel nach jedem Schritt.
func run_creatures(n: int) -> Array:
	var out := []
	for k in n:
		cs._process(DT)
		out.append(w.vitals.quarters)
	return out

func part_headless() -> void:
	# ---------------- Heimat: Bezug
	await goto(&"heimat")
	var counts := {}
	var hp_r := {}
	counts[&"heimat"] = count_kinds()
	hp_r[&"heimat"] = cs.list[first_of(&"runner")]["hp"]
	var bc_home: Color = Creatures.body_color(cs.list[first_of(&"")])
	check("T306 Heimat unveraendert: Koerperfarbe Nachtkreatur = BODY_COLOR", bc_home.is_equal_approx(Creatures.BODY_COLOR[&""]), str(bc_home))
	print("METRIC heimat isle %s" % str(cs.get("isle")))
	var colors := {&"heimat": {}}
	for k: StringName in [&"", &"runner", &"wolf", &"giant"]:
		var j := first_of(k)
		if j >= 0:
			colors[&"heimat"][k] = Creatures.body_color(cs.list[j])

	for t: StringName in ORDER.slice(1):
		await goto(t)
		var typ: StringName = w.segments.island_type(SEG[t])
		check("T306 Segment %s ist %s (Seed 1)" % [str(SEG[t]), t], typ == t, str(typ))
		check("T306 %s: Kreaturen kennen ihren Inseltyp" % t, cs.list.size() > 0 and isle_of(cs.list[0]) == t, str(isle_of(cs.list[0]) if cs.list.size() > 0 else &"-"))
		counts[t] = count_kinds()
		var ri := first_of(&"runner")
		hp_r[t] = cs.list[ri]["hp"] if ri >= 0 else -1.0
		colors[t] = {}
		for k: StringName in [&"", &"runner", &"wolf", &"giant"]:
			var j := first_of(k)
			var probe := {"kind": k, "var": 1, "isle": t}   # gleiche Praegung auch fuer Arten, die hier nicht leben (Farbtabelle)
			colors[t][k] = Creatures.body_color(cs.list[j] if j >= 0 else probe)
		match t:
			&"mischwald":
				await lauern()
			&"nord":
				await nord_awake()
				await frost()
			&"tropen":
				await poison()
			&"fels":
				stone()
			&"moor":
				mist_dodge()
				await mist()
			&"vulkan":
				vulkan_stats()
				await ember()
	# ---------------- Leben und Zahl je Art
	var rows := []
	var hp_ok := true
	for t: StringName in ORDER:
		rows.append("%s %.1f" % [t, float(hp_r[t])])
		hp_ok = hp_ok and absf(float(hp_r[t]) - float(RUNNER_B[t])) < 0.051
	print("METRIC steinlaeufer_B_leben " + ", ".join(rows))
	check("T306 Steinlaeufer B Leben: Heimat 10, Nord 12, Tropen 8,5, Fels 13, Vulkan 14 (Mischwald/Moor 10)", hp_ok, ", ".join(rows))
	for t: StringName in ORDER:
		print("METRIC zahl %s %s" % [t, str(counts[t])])
	check("T306/T549 Fels: 5-6 Riesen (doppelt, hoechstens 1 weniger)", counts[&"fels"]["giant"] in [5, 6], str(counts[&"fels"]["giant"]))
	check("T306 Tropen: 0 Woelfe", counts[&"tropen"]["wolf"] == 0, str(counts[&"tropen"]["wolf"]))
	check("T331 Frostwoelfe und Leitwoelfe (T549: 4) nur auf der Nordinsel", ORDER.all(func(t): return (counts[t]["alpha"] == 4 and counts[t]["frostwolf"] >= 12) if t == &"nord" else counts[t]["alpha"] + counts[t]["frostwolf"] == 0), str(ORDER.map(func(t): return [counts[t]["alpha"], counts[t]["frostwolf"]])))
	check("T332 Sumpfechsen nur auf Moor- und Tropeninsel", ORDER.all(func(t): return (counts[t]["lizard"] > 0) == (t in [&"moor", &"tropen"])), str(ORDER.map(func(t): return counts[t]["lizard"])))
	check("T333 Klippenadler (T549: 7-8) nur auf der Felsinsel", ORDER.all(func(t): return (counts[t]["eagle"] >= 7 and counts[t]["eagle"] <= 8) if t == &"fels" else counts[t]["eagle"] == 0), str(ORDER.map(func(t): return counts[t]["eagle"])))
	check("T334 Glutgeister (T549: 13-14) nur auf der Vulkaninsel", ORDER.all(func(t): return (counts[t]["ember"] >= 13 and counts[t]["ember"] <= 14) if t == &"vulkan" else counts[t]["ember"] == 0), str(ORDER.map(func(t): return counts[t]["ember"])))
	check("T330 Krabben nur auf der Tropeninsel", ORDER.all(func(t): return (counts[t]["crab"] > 0) == (t == &"tropen")), str(ORDER.map(func(t): return counts[t]["crab"])))
	check("T306 Nord und Vulkan: 0 Woelfe (Platz der eigenen Art bleibt leer)", counts[&"nord"]["wolf"] == 0 and counts[&"vulkan"]["wolf"] == 0, "%d/%d" % [counts[&"nord"]["wolf"], counts[&"vulkan"]["wolf"]])
	check("T306 Fels doppelt so viele Steinlaeufer wie Heimat, Tropen/Moor halb", counts[&"fels"]["runner"] == 2 * counts[&"heimat"]["runner"] and counts[&"tropen"]["runner"] * 2 == counts[&"heimat"]["runner"] and counts[&"moor"]["runner"] * 2 == counts[&"heimat"]["runner"],
		"Heimat %d, Fels %d, Tropen %d, Moor %d" % [counts[&"heimat"]["runner"], counts[&"fels"]["runner"], counts[&"tropen"]["runner"], counts[&"moor"]["runner"]])
	check("T306 Heimat: Zahlen verdoppelt (T549: 8 Woelfe, 4 Riesen, 8 Steinlaeufer)", counts[&"heimat"]["wolf"] == 8 and counts[&"heimat"]["giant"] == 4 and counts[&"heimat"]["runner"] == 8, str(counts[&"heimat"]))
	# ---------------- Farben (Tabelle wie im Shader; die Pixel prueft Teil 2)
	var worst := 1e9
	var worst_s := ""
	for k: StringName in [&"", &"runner", &"wolf", &"giant"]:
		for a in ORDER.size():
			for b in range(a + 1, ORDER.size()):
				# unterscheidbar am Koerper ODER an den Rissen (der Vulkan ist russschwarz wie die Heimat-Nachtkreatur, aber mit gluehenden Rissen)
				var ca: Color = colors[ORDER[a]][k]
				var cb: Color = colors[ORDER[b]][k]
				var ga: Color = ca + glow(ORDER[a])
				var gb: Color = cb + glow(ORDER[b])
				var d := maxf(Vector3(ca.r - cb.r, ca.g - cb.g, ca.b - cb.b).length(), Vector3(ga.r - gb.r, ga.g - gb.g, ga.b - gb.b).length()) * 255.0
				if d < worst:
					worst = d
					worst_s = "%s %s/%s" % [str(k) if k != &"" else "nacht", ORDER[a], ORDER[b]]
	check("T306 Farbe je Art (Koerper oder Risse): Inseltypen untereinander >= 25 RGB auseinander", worst >= 25.0, "kleinster %.1f (%s)" % [worst, worst_s])

## Farbe der gluehenden Risse (Vulkan: Akzent x (Grundgluehen + Rissstaerke), wie im Shader); andere Typen und alter Stand: keine.
func glow(t: StringName) -> Color:
	var sc: Script = load("res://scripts/island_enemies.gd") if FileAccess.file_exists("res://scripts/island_enemies.gd") else null
	if sc == null or t != &"vulkan":
		return Color(0, 0, 0, 0)
	var acc: Color = sc.COLORS[t][1]
	return Color(acc.r, acc.g, acc.b, 0.0) * (float(sc.GLOW) + float(sc.CRACK_GAIN))

## Mischwald: Nachtkreatur tags bei 7 m aufmerksam (Sicht 8 statt 5), bei 9,5 m nicht.
func lauern() -> void:
	w.time_of_day.hour = 12.0
	await frames(2)
	var i := first_of(&"")
	only(i)
	cs.set_process(false)
	var res := []
	for dd in [9.5, 7.0]:
		var cr: Dictionary = cs.list[i]
		cr["state"] = &"rest"
		cr["t"] = 5.0
		var p: Vector3 = cr["pos"]
		w.player.place_at(p.x + dd, p.z)
		w.player.set_physics_process(false)
		var chased := false
		for k in 60:
			cs.advance(DT, w.player.global_position, [])
			chased = chased or cr["state"] == &"chase"
		res.append(chased)
		w.player.set_physics_process(true)
	cs.set_process(true)
	check("T306 Mischwald lauert: tags bei 7 m verfolgt", res[1], str(res[1]))
	check("T306 Mischwald lauert: tags bei 9,5 m nicht (Sicht 8 m)", not res[0], str(res[0]))

## Nord: tags wach - Nachtkreatur verfolgt tags aus 15 m (Sichtweite der Nacht).
func nord_awake() -> void:
	w.time_of_day.hour = 12.0
	await frames(2)
	var i := first_of(&"")
	only(i)
	var cr: Dictionary = cs.list[i]
	cr["state"] = &"rest"
	cr["t"] = 5.0
	var p: Vector3 = cr["pos"]
	cs.set_process(false)
	var ppos := Vector3(p.x + 15.0, p.y, p.z)
	var chased := false
	for k in 60:
		cs.advance(DT, ppos, [])
		chased = chased or cr["state"] == &"chase"
	cs.set_process(true)
	check("T306 Nord: tags wach (verfolgt aus 15 m)", chased, "night %.2f, Zustand %s" % [cs.night, str(cr["state"])])

## Nord: Frost - nach dem echten Treffer W halten; Tempo je Physikschritt (feste 1/60 s).
func frost() -> void:
	w.time_of_day.hour = 12.0
	await frames(2)
	var i := first_of(&"")
	var q := await take_hit(i)
	check("T306 Nord: echter Treffer der Nachtkreatur", q >= 0, "Viertel %d" % q)
	var pl = w.player
	pl.set_physics_process(false)
	var fl := flat_near(Vector2(pl.position.x, pl.position.z))
	pl.position = fl + Vector3(0, 0.05, 0)
	pl.velocity = Vector3.ZERO
	pl.yaw = 0.0
	pl.rotation.y = 0.0
	key(KEY_W, true)
	var xs := [Vector2(pl.position.x, pl.position.z)]
	var slow_steps := 0
	for k in 240:
		pl.step(DT, pl.read_move(), false, false)
		xs.append(Vector2(pl.position.x, pl.position.z))
		if float(pl.get("chill_t") if pl.get("chill_t") != null else 0.0) > 0.0:
			slow_steps += 1
	key(KEY_W, false)
	pl.set_physics_process(true)
	var v_slow: float = (xs[108] - xs[18]).length() / (90 * DT)    # 0,3..1,8 s
	var v_after: float = (xs[234] - xs[144]).length() / (90 * DT)  # 2,4..3,9 s
	var t_slow := (slow_steps + 1) * DT
	print("METRIC frost: %.2f m/s in 0,3-1,8 s, %.2f m/s in 2,4-3,9 s, verlangsamt %.2f s" % [v_slow, v_after, t_slow])
	check("T306 Frost: 3,5 +- 0,1 m/s nach dem Treffer", absf(v_slow - 3.5) <= 0.1, "%.2f m/s" % v_slow)
	check("T306 Frost: danach wieder 5,0 m/s (+- 0,1)", absf(v_after - 5.0) <= 0.1, "%.2f m/s" % v_after)
	check("T306 Frost: dauert 2,0 +- 0,1 s", absf(t_slow - 2.0) <= 0.1, "%.2f s" % t_slow)

## Tropen: Gift - genau 1 Viertel nach 3,0 +- 0,1 s, kein zweites.
func poison() -> void:
	w.time_of_day.hour = 12.0
	await frames(2)
	var i := first_of(&"")
	var q := await take_hit(i)
	check("T306 Tropen: echter Treffer der Nachtkreatur", q >= 0, "Viertel %d" % q)
	cs.set_process(false)
	var qs := run_creatures(600)   # 10 s
	cs.set_process(true)
	var lost := []
	for k in qs.size():
		var prev: int = q if k == 0 else qs[k - 1]
		if qs[k] < prev:
			lost.append([(k + 1) * DT, prev - qs[k]])
	print("METRIC gift: Verluste nach dem Treffer [s, Viertel] %s" % str(lost))
	var ok := lost.size() == 1 and int(lost[0][1]) == 1 and absf(float(lost[0][0]) - 3.0) <= 0.1
	check("T306 Gift: genau 1 Viertel nach 3,0 +- 0,1 s, kein zweites (10 s)", ok, str(lost))

## Vulkan: Glut - 1 Viertel nach 2,0 s an Land; in 0,7 m tiefem Wasser keins.
func ember() -> void:
	w.time_of_day.hour = 12.0
	await frames(2)
	var res := {}
	for where in ["land", "wasser"]:
		await goto(&"vulkan")
		var i := first_of(&"")
		var q := await take_hit(i)
		check("T306 Vulkan (%s): echter Treffer der Nachtkreatur" % where, q >= 0, "Viertel %d" % q)
		if where == "wasser":
			var f: HeightField = w.terrain
			var spot := Vector3.INF
			var best := 1e9
			for oz in range(-700, 701, 6):
				for ox in range(-700, 701, 6):
					var dep := f.water_surface_at(ox, oz) - f.height_at(ox, oz)
					if dep >= 0.68 and dep <= 0.75 and absf(dep - 0.7) < best:
						best = absf(dep - 0.7)
						spot = Vector3(ox, f.height_at(ox, oz), oz)
			print("INFO Glut: Wasserstelle %s, Tiefe %.2f m" % [str(spot), f.water_surface_at(spot.x, spot.z) - spot.y])
			w.player.set_physics_process(false)
			w.player.position = spot
		cs.set_process(false)
		var qs := run_creatures(300)   # 5 s
		cs.set_process(true)
		w.player.set_physics_process(true)
		var lost := []
		for k in qs.size():
			var prev: int = q if k == 0 else qs[k - 1]
			if qs[k] < prev:
				lost.append([snappedf((k + 1) * DT, 0.01), prev - qs[k]])
		res[where] = lost
	print("METRIC glut: an Land %s, im Wasser %s" % [str(res["land"]), str(res["wasser"])])
	check("T306 Glut an Land: 1 Viertel nach 2,0 +- 0,1 s", res["land"].size() == 1 and int(res["land"][0][1]) == 1 and absf(float(res["land"][0][0]) - 2.0) <= 0.1, str(res["land"]))
	check("T306 Glut im 0,7 m tiefen Wasser: kein Viertel", res["wasser"].is_empty(), str(res["wasser"]))

## Fels: Steinhaut - Pfeil 3 macht 1,5, Axt 2 bleibt 2.
func stone() -> void:
	var i := first_of(&"runner")
	var cr: Dictionary = cs.list[i]
	Creatures.test_dodge = 0.0
	cr["state"] = &"rest"
	cr["hp"] = Creatures.max_hp(cr)
	var h0: float = cr["hp"]
	cs.arrow_hit(i, 3.0, Vector3(INF, 0, INF))
	var d_arrow: float = h0 - float(cr["hp"])
	cr["state"] = &"rest"
	cr["hp"] = h0
	cs.hit(i, 2.0, Vector3(INF, 0, INF), false, false)
	var d_axe: float = h0 - float(cr["hp"])
	Creatures.test_dodge = -1.0
	cr["hp"] = h0
	cr["state"] = &"rest"
	print("METRIC steinhaut: Pfeil 3 -> %.2f, Axt 2 -> %.2f" % [d_arrow, d_axe])
	check("T306 Steinhaut: Pfeil (3) macht 1,5", absf(d_arrow - 1.5) < 1e-3, "%.2f" % d_arrow)
	check("T306 Steinhaut: Axt (2) unveraendert 2", absf(d_axe - 2.0) < 1e-3, "%.2f" % d_axe)

func mist_dodge() -> void:
	var r: float = Creatures.dodge_chance(cs.list[first_of(&"runner")])
	var g := first_of(&"giant")
	var gd: float = Creatures.dodge_chance(cs.list[g]) if g >= 0 else 0.0
	var home := float(Creatures.ARROW_DODGE[&"runner"])
	print("METRIC moor ausweichen: Steinlaeufer %.2f (Heimat %.2f), Riese %.2f" % [r, home, gd])
	check("T306 Moor: Pfeil-Ausweichen +0,1 (Steinlaeufer)", absf(r - (home + 0.1)) < 1e-6, "%.2f statt %.2f" % [r, home])
	check("T306 Moor: der Riese bekommt den Moor-Bonus nicht (T437: weiter 0,05)", gd == 0.05, "%.2f" % gd)

## Moor nachts: Kreatur kommt aus 16 m heran; je Bild Abstand und ob die Instanz gezeichnet wird.
func mist() -> void:
	w.time_of_day.hour = 0.0
	await frames(3)
	var i := first_of(&"")
	only(i)
	heal()
	var cr: Dictionary = cs.list[i]
	cr["state"] = &"rest"
	cr["t"] = 0.0
	var p: Vector3 = cr["pos"]
	w.player.place_at(p.x + 16.0, p.z)
	w.player.set_physics_process(false)
	var far_vis := 0
	var far_n := 0
	var near_vis := 0
	var near_n := 0
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 20000:
		await process_frame
		var cp: Vector3 = cr["pos"]
		var pp: Vector3 = w.player.global_position
		var d := Vector2(cp.x - pp.x, cp.z - pp.z).length()
		var vis: bool = not (cs.has_method("misted") and cs.call("misted", cr))   # kopflos speichert der RenderingServer keine Instanzen: der Zustand, nach dem _sync verbirgt; die Pixel misst Teil 2
		if d >= 10.0:
			far_n += 1
			far_vis += int(vis)
		elif d <= 7.0 and d > 2.0:
			near_n += 1
			near_vis += int(vis)
		if d < 2.0:
			break
	w.player.set_physics_process(true)
	print("METRIC nebel (night %.2f, Spielablauf): ab 10 m %d von %d Bildern sichtbar, 2-7 m %d von %d" % [cs.night, far_vis, far_n, near_vis, near_n])
	check("T306 Nebel: nachts ab 10 m nicht gezeichnet", far_n > 0 and far_vis == 0, "%d von %d" % [far_vis, far_n])
	check("T306 Nebel: ab 7 m gezeichnet", near_n > 0 and near_vis == near_n, "%d von %d" % [near_vis, near_n])
	w.time_of_day.hour = 12.0

func vulkan_stats() -> void:
	var g := first_of(&"giant")
	var cr: Dictionary = cs.list[g].duplicate()
	cr["var"] = 3
	var hp := Creatures.max_hp(cr)
	var f := float(Creatures.dmg_of(cr, Creatures.GI_DAMAGE)) / float(Creatures.GI_DAMAGE * Vitals.QUARTERS)
	print("METRIC vulkan riese D: Leben %.1f, Schadenfaktor %.2f" % [hp, f])
	check("T306 Vulkan: Riese D Leben 100 (Deckel 2,5)", absf(hp - 100.0) < 0.05, "%.1f" % hp)
	check("T306 Vulkan: Schadenfaktor D x Vulkan = 2,0 (Deckel)", absf(f - 2.0) < 0.01, "%.2f" % f)

## Teil 2: Pixelprobe - sieben Nachtkreaturen B nebeneinander, je eine Praegung; Mitte des Koerpers je Kreatur.
func part_pixels() -> void:
	cs = w.creatures
	cs.visible = false
	w.wildlife.visible = false
	w.ponies.visible = false
	w.flowers.visible = false
	w._hud_layer.visible = false
	w.ui.visible = false
	for cl in w.find_children("*", "CanvasLayer", true, false):
		(cl as CanvasLayer).visible = false   # Fundmeldungen ("Eine Ruine - hier liegt etwas") lagen sonst ueber den Koerpern
	w.vegetation.visible = false   # Gras verdeckt die Beine und wiegt sich (Pixelvergleich)
	w.time_of_day.hour = 13.0
	w.weather.set_process(false)
	var f: HeightField = w.terrain
	var spot := Vector2.ZERO
	var best := 1e9
	for oz in range(-300, 301, 15):
		for ox in range(-300, 301, 15):
			if f.above_water_at(ox, oz) < 3.0:
				continue
			var mx := 0.0
			for qx in range(-12, 13, 4):
				for qz in range(-12, 5, 4):
					mx = maxf(mx, absf(f.height_at(ox + qx, oz + qz) - f.height_at(ox, oz)))
			if mx < best:
				best = mx
				spot = Vector2(ox, oz)
	var cv := Creatures.new()
	w.add_child(cv)
	cv.set_process(false)
	cv.setup(f)
	cv.night = 1.0
	var gap := 1.5
	for k in ORDER.size():
		var x := spot.x + (float(k) - 3.0) * gap
		var p := Vector3(x, f.height_at(x, spot.y), spot.y)
		cv.list.append({"kind": &"", "var": 1, "isle": ORDER[k], "pos": p, "home": p, "yaw": PI * 0.5, "state": &"rest", "atk": &"", "at": 0.0, "flash": 0.0, "hp": 1.0})
	cv._rebuild()
	cv._sync()
	var dist := 8.0
	var cam: Camera3D = w.player.camera
	var eye := Vector3(spot.x, f.height_at(spot.x, spot.y + dist) + 1.6, spot.y + dist)
	w.player.place_at(spot.x, spot.y + dist)
	w.player.yaw = 0.0
	w.player.rotation.y = 0.0
	w.player.pitch = atan2(f.height_at(spot.x, spot.y) + 0.9 - eye.y, dist)
	cam.rotation.x = w.player.pitch
	await RenderingServer.frame_post_draw
	for n in 6:
		await RenderingServer.frame_post_draw
	var img: Image = root.get_viewport().get_texture().get_image()
	var cols := []
	var desc := []
	for k in ORDER.size():
		var p: Vector3 = cv.list[k]["pos"]
		var c2 := cam.unproject_position(p + Vector3(0, 1.1, 0))
		var acc := Color(0, 0, 0)
		var n := 0
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				acc += img.get_pixelv(Vector2i(c2) + Vector2i(dx, dy))
				n += 1
		var c := Color(acc.r / n, acc.g / n, acc.b / n)
		cols.append(c)
		desc.append("%s rgb(%d,%d,%d)" % [ORDER[k], int(c.r * 255), int(c.g * 255), int(c.b * 255)])
	print("METRIC pixel nachtkreatur B: " + "; ".join(desc))
	var worst := 1e9
	var ws := ""
	for a in ORDER.size():
		for b in range(a + 1, ORDER.size()):
			var d := Vector3(cols[a].r - cols[b].r, cols[a].g - cols[b].g, cols[a].b - cols[b].b).length() * 255.0
			if d < worst:
				worst = d
				ws = "%s/%s" % [ORDER[a], ORDER[b]]
	check("T306 Pixel: sieben Praegungen im Bild je >= 25 RGB auseinander", worst >= 25.0, "kleinster %.1f (%s)" % [worst, ws])
	var vul: Color = cols[ORDER.find(&"vulkan")]
	check("T306 Pixel: Vulkan glimmt (Rot ueber Gruen/Blau)", vul.r > vul.g + 0.05 and vul.r > vul.b + 0.05, "rgb(%d,%d,%d)" % [int(vul.r * 255), int(vul.g * 255), int(vul.b * 255)])
	img.save_png(ProjectSettings.globalize_path("res://renders/128_praegung.png"))
	print("INFO Render renders/128_praegung.png (Nachtkreatur B: %s von links)" % ", ".join(ORDER))
	# Nebel im Bild: eine Moor-Nachtkreatur nachts 7, 10 und 15 m vor dem Spieler; Koerperpixel = Pixel im GANZEN Bild, die sich gegen das Bild ohne Kreatur aendern.
	# T454: Die Welt steht dabei still. Vorher liefen die Huehner zwischen Basis- und Messbild weiter und zaehlten als "Koerper" (496 bis 1166 Pixel auf 10 m).
	cv.visible = false
	if w.water != null:
		w.water.visible = false   # das Meer glitzert am Horizont (Pixelvergleich Bild gegen Bild)
	for animals in [w.wildlife, w.livestock]:
		if animals != null:
			animals.visible = false   # Tiere koennten die Kreatur auch verdecken (dann waere 0 Pixel wertlos)
	w.process_mode = Node.PROCESS_MODE_DISABLED
	Engine.time_scale = 0.0   # Wind, Wolken, Rauch
	var base: Image = await still()
	var noise := changed(base, await still(12))
	print("METRIC nebel messruhe: %d Pixel ohne Kreatur" % noise)
	check("T454 Nebel-Messung ruhig: ohne Kreatur 0 Pixel Unterschied", noise == 0, "%d" % noise)
	cv.visible = true
	var pp: Vector3 = w.player.global_position
	var px := {}
	var frei := {}
	for dd in [7.0, 10.0, 15.0]:
		var z: float = pp.z - dd
		var p := Vector3(pp.x, f.height_at(pp.x, z), z)
		for isle in [&"moor", &"heimat"]:   # heimat = Sichtkontrolle ohne Nebel an derselben Stelle
			cv.list.clear()
			cv.list.append({"kind": &"", "var": 1, "isle": isle, "pos": p, "home": p, "yaw": PI * 0.5, "state": &"rest", "atk": &"", "at": 0.0, "flash": 0.0, "hp": 1.0})
			cv.night = 1.0
			cv._ppos = pp
			cv._rebuild()
			cv._sync()
			if dd > 8.0:
				cv._update_bars(pp)   # wie im Spiel: auch die Lebensanzeige darf die verborgene Kreatur nicht verraten
			var n := changed(base, await still())
			if isle == &"moor":
				px[dd] = n
			else:
				frei[dd] = n
	Engine.time_scale = 1.0
	w.process_mode = Node.PROCESS_MODE_INHERIT
	print("METRIC nebel pixel: 7 m %d, 10 m %d, 15 m %d Koerperpixel; ohne Nebel %d / %d / %d" % [px[7.0], px[10.0], px[15.0], frei[7.0], frei[10.0], frei[15.0]])
	check("T306 Nebel im Bild: aus 10 m 0 Koerperpixel", px[10.0] == 0, "%d" % px[10.0])
	check("T306 Nebel im Bild: aus 7 m sichtbar (>= 200 Pixel)", px[7.0] >= 200, "%d" % px[7.0])
	check("T454 Nebel im Bild: aus 15 m 0 Koerperpixel", px[15.0] == 0, "%d" % px[15.0])
	check("T454 Sichtlinie frei: ohne Nebel aus 10 und 15 m >= 200 Pixel", frei[10.0] >= 200 and frei[15.0] >= 200, "%d / %d" % [frei[10.0], frei[15.0]])

## Bild nach n gezeichneten Frames.
func still(n := 4) -> Image:
	for i in n:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Pixel, die sich zwischen zwei Bildern deutlich unterscheiden.
func changed(a: Image, b: Image) -> int:
	var cnt := 0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				cnt += 1
	return cnt

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	Creatures.test_variant = 1   # Leben in Variante B messen (die Varianten prueft variant_check)
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	if DisplayServer.get_name() == "headless":
		await part_headless()
	else:
		await part_pixels()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
