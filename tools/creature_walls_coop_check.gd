extends SceneTree

## T223 im Koop mit ZWEI getrennten Clients (zwei Godot-Prozesse, ein echter Hub). Aufruf ueber tools/creature_walls_coop_check.sh.
## A baut neben einer Ruine ein geschlossenes Haus (Boden, 4 Waende, Decke) ueber den echten Bauweg (Builder.place -> Hub), nimmt das Fundstueck
## (Pois.try_loot -> guard_wake: die Waechter im Hub erwachen) und geht ins Haus; B steht mit im Haus. Der Hub fuehrt die Waechter (creature_sim.py).
## Je Client: 12 s an der Rueckwand (die Waechter muessten herein), 6 s 0,6 m hinter der Wand zur Ruine (Schlag durch die Wand) - 0 Eindringlinge
## in jedem gezeichneten Bild, 0 Treffer, Herzen unveraendert. Danach vergleichen beide die gezeichneten Waechter-Stellen: <= 0,05 m auseinander.
var fails := 0
var w: Node
var role := ""
var sync_dir := ""
var f: HeightField
const HALF_OUT := 2.125
const HALF_IN := 1.875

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

## wie creature_walls_check.gd: ebenster Platz (Hausflaeche und Eingang) im Ring um den Sockel
func flat_site(from: Vector2, rmin: float, rmax: float) -> Array:
	var best := Vector2(INF, INF)
	var best_v := 1e9
	var r := rmin
	while r <= rmax:
		var steps := maxi(1, int(r / 3.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			p = Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
			var h: float = f.height_at(p.x, p.y)
			if h < f.water_level + 1.5 or w.ruins.push_out(p, h, 9.0, 1.0, 0.3).distance_to(p) > 0.01:
				continue
			var v := 0.0
			for gx in [-3.5, -1.75, 0.0, 1.75, 3.5]:
				for gz in [-3.5, -1.75, 0.0, 1.75, 3.5]:
					v = maxf(v, absf(f.height_at(p.x + gx, p.y + gz) - h))
			if v < best_v:
				best_v = v
				best = p
		r += 1.0
	return [best, best_v]

static func inside(p: Vector3, c: Vector2) -> bool:
	return absf(p.x - c.x) < HALF_OUT and absf(p.z - c.y) < HALF_OUT

static func house_gap(p: Vector3, c: Vector2) -> float:
	var q := Vector2(absf(p.x - c.x), absf(p.z - c.y))
	return (q - Vector2(HALF_OUT, HALF_OUT)).max(Vector2.ZERO).length() if (q.x > HALF_OUT or q.y > HALF_OUT) else 0.0

func stand(p: Vector3) -> void:
	w.player.position = p
	w.player.velocity = Vector3.ZERO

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
	w.time_of_day.hour = 12.0
	f = w.terrain
	var b: Builder = w.builder
	var cs: Creatures = w.creatures
	var online: bool = await wait_until(func(): return w.hub != null and w.hub.online and w.remote.figures.size() >= 1 and cs.hub_mode, 60.0)
	check("am Hub, der andere Client ist da, Kreaturen vom Hub", online, "Spieler sichtbar: %d, hub_mode %s" % [w.remote.figures.size() if w.remote else -1, str(cs.hub_mode)])
	# gleicher Platz bei beiden (gleicher Seed)
	var site: Dictionary = {}
	var c := Vector2(INF, INF)
	var best_v := 1e9
	for s in w.ruins.all_sites():
		if cs.guards_of(s["id"]).is_empty():
			continue
		var fs := flat_site(Vector2(s["relic"].x, s["relic"].z), 12.0, 34.0)
		if fs[1] < best_v:
			best_v = fs[1]
			c = fs[0]
			site = s
	var gi := cs.guards_of(site["id"])
	var relic: Vector3 = site["relic"]
	var to_ruin := Vector2(relic.x - c.x, relic.z - c.y)
	var face := Vector2(signf(to_ruin.x), 0) if absf(to_ruin.x) > absf(to_ruin.y) else Vector2(0, signf(to_ruin.y))
	print("INFO ", role, ": Ruine %s, Haus %s, Seite zur Ruine %s, Waechter %s" % [site["id"], str(c), str(face), str(gi)])
	mark("ready")
	await wait_mark(("B" if role == "A" else "A") + "_ready")
	var ft := 0.0
	if role == "A":
		b.funde[&"zimmermannsplan"] = true
		w.inventory.base_cap = 2000
		w.inventory.items = {&"wood": 900, &"stone": 900, &"fiber": 200}
		w.player.place_at(c.x - face.x * 8.0, c.y - face.y * 8.0)
		b.place(&"workbench", Vector3(c.x - face.x * 8.0, f.height_at(c.x - face.x * 8.0, c.y - face.y * 8.0), c.y - face.y * 8.0), 0)
		b.place(&"floor", Vector3(c.x, f.height_at(c.x, c.y), c.y), 0)
		await wait_until(func(): return b.pieces.size() >= 2, 10.0)
	await wait_until(func(): return b.pieces.any(func(p): return p["id"] == &"floor"), 20.0)
	for p in b.pieces:
		if p["id"] == &"floor":
			ft = p["pos"].y + Recipes.height(Recipes.find(&"floor"))
	if role == "A":
		for spec in [[Vector2(0, -2), 0], [Vector2(0, 2), 0], [Vector2(-2, 0), 1], [Vector2(2, 0), 1]]:
			var off: Vector2 = spec[0]
			b.place(&"wall", Vector3(c.x + off.x, ft, c.y + off.y), spec[1])
		await wait_until(func(): return b.pieces.filter(func(p): return p["id"] == &"wall").size() == 4, 10.0)
		b.place(&"ceiling", Vector3(c.x - face.x * 1.8, ft + 3.0, c.y - face.y * 1.8), 0)
	var built: bool = await wait_until(func(): return b.pieces.filter(func(p): return p["id"] == &"wall").size() == 4 and b.pieces.any(func(p): return p["id"] == &"ceiling"), 20.0)
	check("Haus steht bei beiden (4 Waende, Decke, vom Hub bestaetigt)", built, "%d Module: %s" % [b.pieces.size(), str(b.pieces.map(func(p): return p["id"]))])
	var pback := Vector3(c.x - face.x * (HALF_IN - 0.4) + (0.4 if role == "A" else -0.4) * absf(face.y), ft, c.y - face.y * (HALF_IN - 0.4) + (0.4 if role == "A" else -0.4) * absf(face.x))
	var pwall := Vector3(c.x + face.x * (HALF_IN - 0.6) + (0.4 if role == "A" else -0.4) * absf(face.y), ft, c.y + face.y * (HALF_IN - 0.6) + (0.4 if role == "A" else -0.4) * absf(face.x))
	if role == "A":
		w.player.place_at(relic.x, relic.z)
		w.player.position.y = relic.y
		var got: StringName = w.pois.try_loot(w.player.position)
		check("A nimmt das Fundstueck (Waechter erwachen im Hub)", got == site["id"], str(got))
	stand(pback)
	mark("inside")
	await wait_mark(("B" if role == "A" else "A") + "_inside")
	var hearts0: int = w.vitals.hearts
	var dmg := [0]
	cs.attack_struck.connect(func(_k, hurt):
		if hurt:
			dmg[0] += 1)
	var intr := 0
	var gap := 1e9
	var near := 1e9
	var frames_n := 0
	var atk := 0
	var last_atk := {}
	for phase in 2:
		var pp: Vector3 = pback if phase == 0 else pwall
		stand(pp)
		var t0 := Time.get_ticks_msec()
		# Rueckwand 12 s; an der Wand mindestens 6 s und bis ein Waechter in Reichweite ausgeholt hat (hoechstens 20 s; sie kommen vom Sockel)
		while Time.get_ticks_msec() - t0 < 12000 if phase == 0 else (Time.get_ticks_msec() - t0 < 6000 or not (atk >= 1 and near < Creatures.G_HIT_R)) and Time.get_ticks_msec() - t0 < 20000:
			await RenderingServer.frame_post_draw
			w.vitals.invuln = 0.0
			frames_n += 1
			for k in gi:
				var p: Vector3 = cs.list[k]["pos"]
				intr += 1 if inside(p, c) else 0
				gap = minf(gap, house_gap(p, c))
				if phase == 1:
					near = minf(near, Vector2(p.x - pp.x, p.z - pp.z).length())
					if cs.list[k]["atk"] == &"windup" and last_atk.get(k, &"") != &"windup":
						atk += 1
				last_atk[k] = cs.list[k]["atk"]
	print("METRIC %s koop eindringlinge %d in %d Bildern, kleinster_abstand_zur_wand %.2f m, naechster_waechter (Wand) %.2f m, ausholen %d, treffer %d, herzen %d -> %d" % [role, intr, frames_n, gap, near, atk, dmg[0], hearts0, w.vitals.hearts])
	check("0 Eindringlinge in jedem Bild, Abstand zur Wand >= 0,30 m", intr == 0 and gap >= 0.30, "%d, %.2f m" % [intr, gap])
	check("0 Treffer durch die Wand, Herzen unveraendert (Waechter holen aus, Spieler im Kegel)", dmg[0] == 0 and w.vitals.hearts == hearts0 and (role == "B" or (atk >= 1 and near < Creatures.G_HIT_R)), "%d Treffer, %d x Ausholen, %.2f m" % [dmg[0], atk, near])
	# Stellen vergleichen, sobald der Hub die Waechter 2 s lang nicht mehr bewegt (sie stehen an der Wand) und das Bild nachgeglitten ist
	var still_since := Time.get_ticks_msec()
	var last_t := gi.map(func(k): return Vector2(float(cs.list[k].get("tx", 0.0)), float(cs.list[k].get("tz", 0.0))))
	var t_set := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t_set < 30000:
		await RenderingServer.frame_post_draw
		var now_t := gi.map(func(k): return Vector2(float(cs.list[k].get("tx", 0.0)), float(cs.list[k].get("tz", 0.0))))
		var moved := false
		for n in gi.size():
			moved = moved or (now_t[n] as Vector2).distance_to(last_t[n]) > 0.001
		if moved:
			still_since = Time.get_ticks_msec()
			last_t = now_t
		var glided: bool = gi.all(func(k): return Vector2(float(cs.list[k].get("tx", cs.list[k]["pos"].x)) - cs.list[k]["pos"].x, float(cs.list[k].get("tz", cs.list[k]["pos"].z)) - cs.list[k]["pos"].z).length() < 0.005)
		if Time.get_ticks_msec() - still_since >= 2000 and glided:
			break
	var mine := ""
	for k in gi:
		mine += "%.4f %.4f;" % [cs.list[k]["pos"].x, cs.list[k]["pos"].z]
	mark("pos", mine)
	await wait_mark(("B" if role == "A" else "A") + "_pos")
	var other := FileAccess.get_file_as_string(sync_dir.path_join(("B" if role == "A" else "A") + "_pos")).split(";", false)
	var worst := 0.0
	for n in gi.size():
		var xy := other[n].split(" ")
		worst = maxf(worst, Vector2(float(xy[0]) - cs.list[gi[n]]["pos"].x, float(xy[1]) - cs.list[gi[n]]["pos"].z).length())
	print("METRIC %s koop stellen_unterschied %.3f m (%s)" % [role, worst, mine])
	check("beide Clients zeigen die Waechter an derselben Stelle (<= 0,05 m)", worst <= 0.05, "%.3f m" % worst)
	mark("done")
	await wait_mark(("B" if role == "A" else "A") + "_done", 60.0)
	print("ZUSAMMENFASSUNG ", role, " ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
