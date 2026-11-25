extends SceneTree

## T161 Koop: zwei Spiel-Clients (Anna schiesst, Ben schaut zu) an einem echten Hub (PW_DODGE=4: Nachtkreatur weicht sicher aus, der Riese nie).
## Ausweichen: der Hub entscheidet, beide zeigen denselben Seitschritt (Abweichung < 0,3 m). Felswurf: beide sehen dasselbe Ziel und den Ring
## (Abweichung < 0,3 m), Anna nimmt 8 Viertel, Ben (8 m daneben) nichts. Zwei Welten in einem Prozess; Aufruf ueber tools/dodge_hub_check.sh.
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
	if w.vitals.fainted.is_connected(w._on_faint):
		w.vitals.fainted.disconnect(w._on_faint)
	return w

static func aim(from: Vector3, to: Vector3, v: float) -> Vector3:
	var d := to - from
	var t := Vector2(d.x, d.z).length() / v
	return (d + Vector3(0, 0.5 * Bow.ARROW_G * t * t, 0)).normalized()

## Standpunkt in `dist` m um `c` mit freier Schusslinie (kein Buckel ueber der Linie Auge -> Ziel in hgt m), trocken.
static func stand(f: HeightField, c: Vector3, dist: float, hgt: float) -> Vector2:
	var best := Vector2(c.x + dist, c.z)
	var best_s := 1e9
	for a in 24:
		var p := Vector2(c.x, c.z) + Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * dist
		if f.above_water_at(p.x, p.y) < 0.5:
			continue
		var eye := f.height_at(p.x, p.y) + 1.6
		var worst := -1e9
		for k in range(1, 12):
			var q := p.lerp(Vector2(c.x, c.z), k / 12.0)
			worst = maxf(worst, f.height_at(q.x, q.y) - lerpf(eye, c.y + hgt, k / 12.0))
		if worst < best_s:
			best_s = worst
			best = p
	return best

func _initialize() -> void:
	Creatures.test_variant = 1
	ToolGuard.watch(self, 200.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	var ok_mode: bool = await wait_until(func(): return a.creatures.hub_mode and b.creatures.hub_mode, 10.0)
	check("beide im Hub-Betrieb mit Kreaturen", ok_mode, "")
	var f: HeightField = a.terrain

	# --- Ausweichen: Nachtkreatur an einer Ruine ohne Waechter ---
	var ci := -1
	for i in a.creatures.list.size():
		var c: Dictionary = a.creatures.list[i]
		if Creatures.kind_of(c) != &"":
			continue
		var free := true
		for k in a.creatures.list.size():
			if Creatures.is_guard(a.creatures.list[k]) and (a.creatures.list[k]["home"] as Vector3).distance_to(c["home"]) < 30.0:
				free = false
		if free:
			ci = i
			break
	var home: Vector3 = a.creatures.list[ci]["home"]
	a.player.place_at(home.x + 9.0, home.z)
	b.player.place_at(home.x, home.z + 14.0)
	await wait_until(func(): return a.creatures.list[ci].has("tx") and b.creatures.list[ci].has("tx"), 10.0)
	await create_timer(1.0).timeout
	var seen_a := {}
	var seen_b := {}
	a.creatures.dodged.connect(func(i): if i == ci: seen_a["p"] = Vector2(float(a.creatures.list[ci]["tx"]), float(a.creatures.list[ci]["tz"])))
	b.creatures.dodged.connect(func(i): if i == ci: seen_b["p"] = Vector2(float(b.creatures.list[ci]["tx"]), float(b.creatures.list[ci]["tz"])))
	var before: Vector3 = a.creatures.list[ci]["pos"]
	var hp0: float = float(a.creatures.list[ci]["hp"])
	a.inventory.items[&"arrow"] = 3
	var from: Vector3 = a.player.global_position + Vector3(0, 1.6, 0)
	a.bow.fire(from, aim(from, before + Vector3(0, 1.0, 0), Bow.speed_of(1.0)), 1.0)
	var got: bool = await wait_until(func(): return seen_a.has("p") and seen_b.has("p"), 6.0)
	await create_timer(0.5).timeout
	var pa: Vector3 = a.creatures.list[ci]["pos"]
	var pb: Vector3 = b.creatures.list[ci]["pos"]
	var dev := Vector2(pa.x - pb.x, pa.z - pb.z).length()
	var hub_dev: float = (seen_a["p"] as Vector2).distance_to(seen_b["p"]) if got else 99.0
	var step: float = (seen_a["p"] as Vector2).distance_to(Vector2(before.x, before.z)) if got else 0.0
	print("METRIC koop ausweichen: Sprung vom Hub %.2f m, Ziel Anna/Ben Abweichung %.3f m, Anzeige nach 0,5 s Abweichung %.3f m, Leben %.1f -> %.1f / %.1f" % [step, hub_dev, dev, hp0, float(a.creatures.list[ci]["hp"]), float(b.creatures.list[ci]["hp"])])
	check("T161 Koop: der Hub laesst ausweichen, beide Clients bekommen den Sprung", got, "")
	check("T161 Koop: beide zeigen denselben Ausweichsprung (Abweichung < 0,3 m)", got and hub_dev < 0.3 and dev < 0.3, "%.3f / %.3f m" % [hub_dev, dev])
	check("T161 Koop: ausgewichen -> kein Schaden bei beiden", float(a.creatures.list[ci]["hp"]) == hp0 and float(b.creatures.list[ci]["hp"]) == hp0, "")

	# --- Felswurf ---
	var gi := -1
	for i in a.creatures.list.size():
		if Creatures.is_giant(a.creatures.list[i]):
			gi = i
			break
	var gh: Vector3 = a.creatures.list[gi]["home"]
	var P := stand(f, gh, 20.0, 2.2)
	var side := (P - Vector2(gh.x, gh.z)).normalized().orthogonal()
	a.player.place_at(P.x, P.y)
	b.player.place_at(P.x + side.x * 8.0, P.y + side.y * 8.0)
	var have: bool = await wait_until(func(): return a.creatures.list[gi].has("tx") and b.creatures.list[gi].has("tx"), 10.0)
	await create_timer(1.0).timeout
	a.vitals.restore()
	b.vitals.restore()
	a.vitals.invuln = 0.0
	var qa0: int = a.vitals.quarters
	var qb0: int = b.vitals.quarters
	var gpos: Vector3 = a.creatures.list[gi]["pos"]
	var pp: Vector3 = a.player.global_position
	from = pp + Vector3(0, 1.6, 0)
	a.bow.fire(from, aim(from, gpos + Vector3(0, 2.2, 0), Bow.speed_of(1.0)), 1.0)
	var thrown: bool = await wait_until(func(): return a.creatures.throw_state(gi)["on"] and b.creatures.throw_state(gi)["on"], 4.0)
	await create_timer(0.3).timeout
	var ta: Dictionary = a.creatures.throw_state(gi)
	var tb: Dictionary = b.creatures.throw_state(gi)
	var tdev := Vector2(ta["x"] - tb["x"], ta["z"] - tb["z"]).length()
	var to_anna := Vector2(ta["x"] - pp.x, ta["z"] - pp.z).length()
	await wait_until(func(): return not a.creatures.throw_state(gi)["on"] and a.vitals.quarters < qa0, 3.0)
	await create_timer(0.5).timeout
	print("METRIC koop wurf: Riese %s, Ziel Anna (%.1f, %.1f) / Ben (%.1f, %.1f), Abweichung %.3f m, %.2f m von Anna; Ring %s/%s; Anna %d -> %d, Ben %d -> %d Viertel" % [str(have), ta["x"], ta["z"], tb["x"], tb["z"], tdev, to_anna, str(ta["ring"]), str(tb["ring"]), qa0, a.vitals.quarters, qb0, b.vitals.quarters])
	check("T161 Koop: Felswurf bei beiden (Ring sichtbar)", thrown and ta["ring"] and tb["ring"], "")
	check("T161 Koop: derselbe Einschlagort bei beiden (Abweichung < 0,3 m), am Ort der Schuetzin", tdev < 0.3 and to_anna < 1.0, "%.3f / %.2f m" % [tdev, to_anna])
	check("T161 Koop: Anna nimmt 8 Viertel, Ben 8 m daneben nichts", qa0 - a.vitals.quarters == 8 and b.vitals.quarters == qb0, "%d / %d" % [qa0 - a.vitals.quarters, qb0 - b.vitals.quarters])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
