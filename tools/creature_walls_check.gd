extends SceneTree

## T223: Gegner laufen nicht durch gebaute Waende. Ohne Hub (lokale KI); den Hub und den Koop mit zwei Clients prueft creature_walls_check.sh dazu.
## Gebaut wird ueber Builder.place (wie im Spiel), die Zeit laeuft in festen Schritten von Hand (Creatures.advance, Vitals.advance); die Pruefung nutzt
## nur allgemeine Wege (place/remove, advance, Herzen) und laeuft deshalb unveraendert auch am alten Stand (Gegenprobe).
##  A Waechter draussen, Spieler im geschlossenen Haus (4 Waende + Decke, 0,6 m hinter der Wand zum Waechter): 12 s lang 0 Eindringlinge je Bild,
##    kleinster Abstand zur Wand >= 0,30 m, 0 Treffer, Herzen unveraendert.
##  B Gegenprobe: Tor-Bogen statt der Wand zum Waechter -> der Waechter kommt in <= 6 s herein (Abstand zum Spieler < 2 m).
##  C dasselbe wie A mit einem Schattenwolf (nachts); Tuer zu blockt (Tuerblatt), offene Tuer laesst ihn herein.
##  D an einer 8 m langen Wand entlang: >= 6 m Weg in 10 s, Bewegung je Bild > 0,01 m solange er laeuft, keine Kehrtwende (Zittern).
##  E Bildzeit mit 27 Kreaturen am Haus: Anteil der Modul-Kollision <= 2 % der Bildzeit.
var fails := 0
var w: Node
var cs: Creatures
var f: HeightField
var b: Builder
const DT := 1.0 / 60.0
const HALF_OUT := 2.125   ## Haus 4 x 4 m: Wandmitte bei 2 m, Wand 0,25 m dick
const HALF_IN := 1.875
var hurt_n := 0
var struck_n := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

## Ebenster Bauplatz (Raster 4 m) im Ring rmin..rmax um p, nicht in Ruinenmauern. [Platz, Gefaelle]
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
			var v := 0.0   # Hausflaeche und Eingangsseite (Kreaturen steigen hoechstens 0,3 m auf den Boden)
			for gx in [-3.5, -1.75, 0.0, 1.75, 3.5]:
				for gz in [-3.5, -1.75, 0.0, 1.75, 3.5]:
					v = maxf(v, absf(f.height_at(p.x + gx, p.y + gz) - h))
			if v < best_v:
				best_v = v
				best = p
		r += 1.0
	return [best, best_v]

func clear_pieces() -> void:
	for p in b.pieces.duplicate():
		if p["id"] != &"workbench":
			b.remove(int(p["uid"]))

## Haus an c (Boden, vier Waende, Decke). face = Seite zum Gegner (Achse); front = Modul an dieser Seite (wall, stonearch, door) oder &"" (offen).
func build_house(c: Vector2, face: Vector2, front: StringName) -> Dictionary:
	var y: float = f.height_at(c.x, c.y)
	var uf := b.place(&"floor", Vector3(c.x, y, c.y), 0)
	var ft: float = b.piece_by_uid(uf)["pos"].y + Recipes.height(Recipes.find(&"floor"))
	var walls := []
	var front_uid := -1
	for spec in [[Vector2(0, -2), 0], [Vector2(0, 2), 0], [Vector2(-2, 0), 1], [Vector2(2, 0), 1]]:
		var off: Vector2 = spec[0]
		var at := Vector3(c.x + off.x, ft, c.y + off.y)
		if off.normalized().is_equal_approx(face):
			if front == &"door":
				b.place(&"wall", at, spec[1])
				front_uid = b.place(&"door", at, spec[1])   # ersetzt die Wand (Rahmen), dann das Blatt
				front_uid = b.place(&"doorleaf", at, spec[1])
				walls.append(front_uid)
				continue
			if front == &"":
				continue
			front_uid = b.place(front, at, spec[1])
			walls.append(front_uid)
			continue
		walls.append(b.place(&"wall", at, spec[1]))
	var wt: float = ft + Recipes.height(Recipes.find(&"wall"))
	var uc := b.place(&"ceiling", Vector3(c.x - face.x * 1.8, wt, c.y - face.y * 1.8), 0)   # Zielpunkt ueber der Rueckwand: die Decke rastet dort ein
	var ok := uf > 0 and uc > 0 and walls.all(func(u): return u > 0) and walls.size() == (4 if front != &"" else 3)
	print("INFO Haus %s Seite %s %s: Boden %d, Waende %s, Decke %d (%s)" % [str(c), str(face), front, uf, str(walls), uc, b.message])
	return {"ok": ok, "ft": ft, "front": front_uid}

## Abstand eines Punkts zur Aussenkante des Hauses (0 = in der Wand oder drinnen).
static func house_gap(p: Vector3, c: Vector2) -> float:
	var q := Vector2(absf(p.x - c.x), absf(p.z - c.y))
	return (q - Vector2(HALF_OUT, HALF_OUT)).max(Vector2.ZERO).length() if (q.x > HALF_OUT or q.y > HALF_OUT) else 0.0

static func inside(p: Vector3, c: Vector2) -> bool:
	return absf(p.x - c.x) < HALF_OUT and absf(p.z - c.y) < HALF_OUT

## Zeit laufen lassen; je Bild fn(t) aufrufen (gibt true zum Abbrechen).
func run(seconds: float, ppos: Vector3, fn: Callable) -> float:
	var t := 0.0
	while t < seconds - 1e-6:
		w.vitals.advance(DT)
		cs.advance(DT, ppos, [])
		t += DT
		if fn.call(t):
			break
	return t

func place_creature(i: int, p: Vector2) -> void:
	var cr: Dictionary = cs.list[i]
	cr["pos"] = Vector3(p.x, f.height_at(p.x, p.y), p.y)
	cr["state"] = &"rest" if not Creatures.is_guard(cr) else &"idle"
	cr["atk"] = &""
	cr["t"] = 0.0
	cr.erase("path")   # Aufstellen ist ein Sprung: alten Weg vergessen
	cr["plan_at"] = -1.0

func _initialize() -> void:
	Creatures.test_variant = 1
	Creatures.test_dodge = 0.0
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.creatures.set_process(false)
	w.wildlife.set_process(false)
	cs = w.creatures
	f = w.terrain
	b = w.builder
	cs.night = 0.0
	b.funde[&"zimmermannsplan"] = true
	b.funde[&"verwitterter_plan"] = true
	b.funde[&"steinmetzplan"] = true
	w.inventory.base_cap = 2000
	w.inventory.items = {&"wood": 900, &"stone": 900, &"fiber": 200}
	cs.attack_struck.connect(func(_i, hurt):
		struck_n += 1
		if hurt:
			hurt_n += 1)

	# Ruine mit Waechtern und ebenem Bauplatz daneben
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
	var lat := Vector2(-face.y, face.x)
	print("INFO Ruine %s, Bauplatz %s (Gefaelle %.2f m auf 7 m), Seite zur Ruine %s, Waechter %s" % [site["id"], str(c), best_v, str(face), str(gi)])
	w.player.place_at(c.x - face.x * 9.0, c.y - face.y * 9.0)
	b.place(&"workbench", Vector3(c.x - face.x * 9.0, f.height_at(c.x - face.x * 9.0, c.y - face.y * 9.0), c.y - face.y * 9.0), 0)
	cs.wake_site(site["id"])
	var g: Dictionary = cs.guard_groups[site["id"]]
	var guard_starts := [c + face * (HALF_OUT + 4.0) + lat * 1.0, c + face * (HALF_OUT + 4.5) - lat * 1.5]

	# ---------------- A: geschlossenes Haus, Waechter
	var h := build_house(c, face, &"wall")
	var door_at := c + face * (HALF_OUT + 0.5)
	print("INFO Stufe am Eingang (Bodenoberkante - Gelaende davor) %.2f m" % (float(h["ft"]) - f.height_at(door_at.x, door_at.y)))
	check("A Aufbau: Haus mit 4 Waenden und Decke steht", h["ok"], b.message)
	# A1 (12 s): Spieler in der Hausmitte - der Waechter muesste herein (er holt erst aus 2,4 m aus); A2 (6 s): 0,6 m hinter der Wand zu ihm (Schlag durch die Wand)
	var pmid := Vector3(c.x, h["ft"], c.y)
	var ppos := Vector3(c.x + face.x * (HALF_IN - 0.6), h["ft"], c.y + face.y * (HALF_IN - 0.6))
	for k in 2:
		place_creature(gi[k], guard_starts[k])
	g["aggro"] = true
	var hearts0: int = w.vitals.hearts
	hurt_n = 0
	var intr := [0]
	var gap := [1e9]
	var closest := [1e9]
	var watch := func(pp: Vector3) -> Callable:
		return func(_t):
			for k in gi:
				var p: Vector3 = cs.list[k]["pos"]
				if inside(p, c):
					intr[0] += 1
				gap[0] = minf(gap[0], house_gap(p, c))
				closest[0] = minf(closest[0], Vector2(p.x - pp.x, p.z - pp.z).length())
			return false
	run(12.0, pmid, watch.call(pmid))
	var intr_mid: int = intr[0]
	closest[0] = 1e9
	struck_n = 0
	run(6.0, ppos, watch.call(ppos))
	print("METRIC A_waechter eindringlinge %d (Mitte %d, Wand %d; Bilder x Waechter), kleinster_abstand_zur_wand %.2f m, naechster_am_spieler (Wand) %.2f m, schlaege %d, treffer %d, herzen %d -> %d" % [intr[0], intr_mid, intr[0] - intr_mid, gap[0], closest[0], struck_n, hurt_n, hearts0, w.vitals.hearts])
	check("A Waechter: 18 s lang 0 Eindringlinge je Bild (12 s Spieler in der Hausmitte, 6 s an der Wand)", intr[0] == 0, "%d" % intr[0])
	check("A Waechter: kleinster Abstand zur Wand >= 0,30 m", gap[0] >= 0.30, "%.2f m" % gap[0])
	check("A Waechter steht vor der Wand und schlaegt zu, Spieler im Schlagkegel (sonst saehe der Test keinen Schlag)", closest[0] < Creatures.G_HIT_R and struck_n >= 2, "%.2f m, %d Schlaege" % [closest[0], struck_n])
	check("A Waechter: 0 Treffer durch die Wand, Herzen unveraendert", hurt_n == 0 and w.vitals.hearts == hearts0, "%d Treffer, Herzen %d -> %d" % [hurt_n, hearts0, w.vitals.hearts])

	# ---------------- B: Tor-Bogen statt der Wand (Gegenprobe: die Wand ist dicht, keine Zaubermauer)
	clear_pieces()
	var hb := build_house(c, face, &"stonearch")
	check("B Aufbau: Haus mit Tor-Bogen zur Ruine", hb["ok"], b.message)
	var pc := Vector3(c.x - face.x * (HALF_IN - 0.4), hb["ft"], c.y - face.y * (HALF_IN - 0.4))   # an der Rueckwand
	for k in 2:
		place_creature(gi[k], guard_starts[k])
	g["aggro"] = true
	var t_in := [INF]
	run(8.0, pc, func(t):
		for k in gi:
			var p: Vector3 = cs.list[k]["pos"]
			if Vector2(p.x - c.x, p.z - c.y).length() < 2.0 and t_in[0] == INF:
				t_in[0] = t
		return t_in[0] != INF)
	print("METRIC B_torbogen waechter_drin_nach %.2f s (Stellen %s)" % [t_in[0], str(gi.map(func(k): return Vector2(cs.list[k]["pos"].x - c.x, cs.list[k]["pos"].z - c.y)))])
	check("B Gegenprobe Tor-Bogen: Waechter kommt in <= 6 s herein (Abstand zur Hausmitte < 2 m)", t_in[0] <= 6.0, "%.2f s" % t_in[0])
	g["aggro"] = false
	for k in 2:
		place_creature(gi[k], guard_starts[k] + face * 20.0)   # aus dem Weg (Ruinenseite)
		cs.list[gi[k]]["state"] = &"dormant"

	# ---------------- C: Schattenwolf (nachts), geschlossenes Haus; Tuer zu / offen
	clear_pieces()
	cs.night = 1.0
	var wi := -1
	for k in cs.list.size():
		if Creatures.is_wolf(cs.list[k]):
			wi = k
			break
	var hc := build_house(c, face, &"wall")
	var wolf_start := c + face * (HALF_OUT + 5.0) + lat * 1.0
	cs.list[wi]["home"] = Vector3(wolf_start.x, f.height_at(wolf_start.x, wolf_start.y), wolf_start.y)
	place_creature(wi, wolf_start)
	hurt_n = 0
	struck_n = 0
	hearts0 = w.vitals.hearts
	var wintr := [0]
	var wgap := [1e9]
	var wclose := [1e9]
	var wwatch := func(pp: Vector3) -> Callable:
		return func(_t):
			var p: Vector3 = cs.list[wi]["pos"]
			if inside(p, c):
				wintr[0] += 1
			wgap[0] = minf(wgap[0], house_gap(p, c))
			wclose[0] = minf(wclose[0], Vector2(p.x - pp.x, p.z - pp.z).length())
			return false
	run(12.0, pmid, wwatch.call(pmid))
	var wintr_mid: int = wintr[0]
	wclose[0] = 1e9
	struck_n = 0
	run(6.0, ppos, wwatch.call(ppos))
	print("METRIC C_wolf eindringlinge %d (Mitte %d), kleinster_abstand_zur_wand %.2f m, naechster_am_spieler (Wand) %.2f m, bisse %d, treffer %d, herzen %d -> %d" % [wintr[0], wintr_mid, wgap[0], wclose[0], struck_n, hurt_n, hearts0, w.vitals.hearts])
	check("C Wolf: 18 s lang 0 Eindringlinge (Mitte und Wand), Abstand zur Wand >= 0,30 m", hc["ok"] and wintr[0] == 0 and wgap[0] >= 0.30, "%d, %.2f m" % [wintr[0], wgap[0]])
	check("C Wolf beisst an der Wand zu, trifft aber 0-mal", struck_n >= 2 and hurt_n == 0 and w.vitals.hearts == hearts0, "%d Bisse, %d Treffer" % [struck_n, hurt_n])
	# Tuer zu: blockt (Kreaturen oeffnen keine Tueren); offen: Durchgang
	clear_pieces()
	var hd := build_house(c, face, &"door")
	var leaf: Dictionary = b.piece_by_uid(int(hd["front"]))
	check("C Aufbau: Tuer mit Blatt (zu) zur Ruine", hd["ok"] and not leaf.is_empty() and not leaf.get("open", true), str(leaf.get("id", "")))
	place_creature(wi, wolf_start)
	var dintr := [0]
	run(8.0, pc, func(_t):
		if inside(cs.list[wi]["pos"], c):
			dintr[0] += 1
		return false)
	b.toggle_door(int(hd["front"]))
	place_creature(wi, wolf_start)
	var d_in := [INF]
	run(8.0, pc, func(t):
		if Vector2(cs.list[wi]["pos"].x - c.x, cs.list[wi]["pos"].z - c.y).length() < 2.0:
			d_in[0] = t
		return d_in[0] != INF)
	print("METRIC C_tuer zu: eindringlinge %d in 8 s; offen: drin nach %.2f s" % [dintr[0], d_in[0]])
	check("C Tuer zu blockt den Wolf (0 Eindringlinge in 8 s)", dintr[0] == 0, "%d" % dintr[0])
	check("C Gegenprobe: Tuer offen -> Wolf kommt herein (Abstand zur Hausmitte < 2 m in <= 6 s)", d_in[0] <= 6.0, "%.2f s (Stelle %s)" % [d_in[0], str(Vector2(cs.list[wi]["pos"].x - c.x, cs.list[wi]["pos"].z - c.y))])
	cs.list[wi]["home"] = Vector3(wolf_start.x, 0, wolf_start.y) + Vector3(0, 0, 400.0)
	place_creature(wi, wolf_start + Vector2(0, 400.0))
	cs.night = 0.0

	# ---------------- D: an einer 8 m langen Wand entlang (Waechter)
	clear_pieces()
	var y0: float = f.height_at(c.x, c.y)
	var wa := b.place(&"wall", Vector3(c.x - 2.0 * lat.x, y0, c.y - 2.0 * lat.y), 0 if absf(lat.x) > 0.5 else 1)
	var wb := b.place(&"wall", Vector3(c.x + 2.0 * lat.x, y0, c.y + 2.0 * lat.y), 0 if absf(lat.x) > 0.5 else 1)
	check("D Aufbau: zwei Waende in einer Linie (8 m)", wa > 0 and wb > 0, b.message)
	var gd := gi[0]
	place_creature(gd, c + face * 3.0 + lat * 0.5)
	cs.list[gi[1]]["state"] = &"dormant"
	cs.list[gd]["state"] = &"idle"
	g["aggro"] = true
	var behind := c - face * 3.0
	var pd := Vector3(behind.x, f.height_at(behind.x, behind.y), behind.y)
	var path := [0.0]
	var slow := [0]
	var moving := [0]
	var flips := [0]
	var last := [cs.list[gd]["pos"]]
	var lastv := [Vector2.ZERO]
	var reached := [INF]
	run(10.0, pd, func(t):
		var p: Vector3 = cs.list[gd]["pos"]
		var mv := Vector2(p.x - last[0].x, p.z - last[0].z)
		last[0] = p
		var dist := Vector2(p.x - pd.x, p.z - pd.z).length()
		if reached[0] == INF and dist <= Creatures.G_HIT_R * 0.8 + 0.05:
			reached[0] = t
		if reached[0] == INF and cs.list[gd]["atk"] == &"":
			moving[0] += 1
			path[0] += mv.length()
			if mv.length() <= 0.01:
				slow[0] += 1
			if lastv[0].length() > 0.001 and mv.length() > 0.001 and mv.normalized().dot(lastv[0].normalized()) < -0.5:
				flips[0] += 1
			lastv[0] = mv
		return false)
	print("METRIC D_wand_entlang weg %.2f m in %d Bildern, Bilder <= 0,01 m %d, Kehrtwenden %d, am Ziel nach %.2f s" % [path[0], moving[0], slow[0], flips[0], reached[0]])
	check("D an der 8-m-Wand entlang: >= 6 m Weg in 10 s (oder vorher am Ziel hinter der Wand)", path[0] >= 6.0 or (reached[0] <= 10.0 and path[0] >= 4.0), "%.2f m, Ziel %.2f s" % [path[0], reached[0]])
	check("D kein Zittern: Bewegung je Bild > 0,01 m solange er laeuft, 0 Kehrtwenden", slow[0] == 0 and flips[0] == 0, "%d langsame Bilder, %d Kehrtwenden" % [slow[0], flips[0]])
	g["aggro"] = false

	# ---------------- E: Bildzeit mit 27 Kreaturen am Haus (Codeanteil der Modul-Kollision)
	clear_pieces()
	var he := build_house(c, face, &"wall")
	var pick := []
	for k in cs.list.size():
		if not Creatures.is_guard(cs.list[k]) and pick.size() < 25:
			pick.append(k)
	var src_n := pick.size()
	while pick.size() < 25:   # die Welt hat weniger: Kopien anhaengen (eigener Zufall)
		var cp: Dictionary = cs.list[pick[pick.size() % src_n]].duplicate()
		var rg := RandomNumberGenerator.new()
		rg.seed = 223 + pick.size()
		cp["rng"] = rg
		cs.list.append(cp)
		pick.append(cs.list.size() - 1)
	cs._rebuild()
	pick.append_array(gi)
	cs.night = 1.0
	for n in pick.size():
		var k: int = pick[n]
		var at := c + Vector2.from_angle(TAU * n / pick.size()) * (4.0 + float(n % 4) * 2.0)
		cs.list[k]["home"] = Vector3(at.x, f.height_at(at.x, at.y), at.y)
		cs.list[k]["hp"] = Creatures.max_hp(cs.list[k])
		place_creature(k, at)
		if Creatures.is_guard(cs.list[k]):
			cs.list[k]["state"] = &"idle"
	g["aggro"] = true
	var saved := {}
	for k in pick:
		saved[k] = cs.list[k].duplicate()
	var t_with := 0
	var t_without := 0
	var rounds := 240
	for rep in 2:
		for mode in 2:
			for k in pick:
				for key in saved[k]:
					cs.list[k][key] = saved[k][key]
			cs.builder = b if mode == 0 else null
			var t0 := Time.get_ticks_usec()
			for n in rounds:
				cs.advance(DT, ppos, [])
			var dt_us := Time.get_ticks_usec() - t0
			if mode == 0:
				t_with += dt_us
			else:
				t_without += dt_us
	cs.builder = b
	var t1 := Time.get_ticks_usec()
	await frames(30)
	var frame_us := float(Time.get_ticks_usec() - t1) / 30.0
	var per_with := float(t_with) / (2.0 * rounds)
	var per_without := float(t_without) / (2.0 * rounds)
	var share := (per_with - per_without) / frame_us
	var near := 0
	for k in pick:
		if Vector2(cs.list[k]["pos"].x - c.x, cs.list[k]["pos"].z - c.y).length() < 12.0:
			near += 1
	print("METRIC E_bildzeit %d Kreaturen (%d am Haus), advance mit Modulen %.0f us, ohne %.0f us, Bild %.0f us -> Anteil %.2f %%" % [pick.size(), near, per_with, per_without, frame_us, share * 100.0])
	check("E Bildzeit mit 27 Kreaturen: Modul-Kollision <= 2 % der Bildzeit", he["ok"] and pick.size() == 27 and share <= 0.02, "%.2f %%" % (share * 100.0))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
