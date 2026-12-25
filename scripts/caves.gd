class_name Caves
extends RefCounted

## T418 Teil A: Hoehlen im Hochgebirge - nur die ABLEITUNG (rein aus Seed und Gelaende, nichts wird gespeichert und die Hoehenkarte bleibt unberuehrt).
## Eingang: Fels ab MIN_H m, vor einer Felswand (>= 45 Grad, wie der Terrain-Shader Fels malt), davor ebener Grund, kein Wasser. Dichte 1 je 6 km2 Felsflaeche, mindestens 1
## je Insel (die Felsflaeche ueber 120 m ist in den Probewelten nur 0,03-0,25 km2: sonst gaebe es nie eine Hoehle - wie bei den Quellen, T417 Teil C).
## Gang: gerade Hauptstrecke 22-58 m tief (vom Eingang gerechnet), Breite 2,5-4 m, Hoehe 2,4-3 m, 1-2 rechtwinklige Abzweige (Sackgassen), Gefaelle <= 12 Grad.
## Alles liegt UNTER dem Gelaende (Deckung >= 1,2 m); sichtbar ist nur der Vorbau (APPROACH m) mit schwarzer Tuer an der Wand - gebaut von CaveWorld.
## Segment {a: Boden-Mitte am Anfang, d: Richtung (xz), len, w, h, g: Gefaelle dy/dm, t0: Kollisionsbeginn (<= 0), kind: main/branch, cuts: Oeffnungen in den Waenden}.

const MIN_H := 120.0
static var min_h := MIN_H   ## Pruefungen: Gegenprobe (Eingaenge auch unter 120 m)
## T472: die eine zusaetzliche Hoehle der Heimatinsel hat eigene Schwellen: Fels ab 60 m, Wand ab 35 Grad.
const HOME_MIN_H := 60.0
const HOME_WALL_K := 0.7      ## Anstieg je Meter vor dem Eingang (tan 35 Grad; sonst 0,9)
const HOME_MIN_D := 40.0      ## nicht auf dem Startplatz selbst
static var wall_k := 0.9
const KM2 := 6.0
const APPROACH := 2.0        ## Vorbau vor der Felswand (m)
const SCAN := 10.0           ## Raster der Suche (m)
const SPACING := 150.0
const SALT := 0x0cafe418
const DEPTH_MIN := 22.0
const DEPTH_MAX := 58.0
const COVER := 1.2           ## so viel Fels ueber der Decke
const WALL_RISE := 7.0       ## Wand: Anstieg auf den ersten 7 m ab dem Eingang (>= 45 Grad)
const FLAT_MAX := 0.7        ## Neigung des Vorplatzes (tan 35 Grad; begehbar ist bis tan 45)
const GRADE_MAX := 0.21      ## tan 12 Grad

static var rej := {}   ## Diagnose: warum Kandidaten ausfielen
static func _no(r: String) -> Dictionary:
	rej[r] = int(rej.get(r, 0)) + 1
	return {}

static func _hash(a: int, b: int, c: int) -> int:
	var h := (a * 73856093) ^ (b * 19349663) ^ (c * 83492791) ^ SALT
	h = (h ^ (h >> 13)) * 1274126177
	return (h ^ (h >> 16)) & 0x7fffffff

static func _slope_b(f: HeightField, x: float, z: float) -> float:
	return Vector2((f.base_height_at(x + 1.0, z) - f.base_height_at(x - 1.0, z)) * 0.5, (f.base_height_at(x, z + 1.0) - f.base_height_at(x, z - 1.0)) * 0.5).length()

static func _slope(f: HeightField, x: float, z: float) -> float:
	return Vector2((f.plan_height_at(x + 1.0, z) - f.plan_height_at(x - 1.0, z)) * 0.5, (f.plan_height_at(x, z + 1.0) - f.plan_height_at(x, z - 1.0)) * 0.5).length()

## Eine Insel: alle Hoehlen. Leer fuer Lazy-Welten (grosse Archipele) und alte Welten ohne Fluesse (config.rivers == 0 ist hier ohne Belang).
static func derive(f: HeightField, home := false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if f == null or f.lazy:
		return out
	var half := f.config.size_m * 0.5
	var seed_v := int(f.config.world_seed)
	var cand: Array[Dictionary] = []
	var rock_cells := 0
	var x := -half + SCAN
	while x < half - SCAN:
		var z := -half + SCAN
		while z < half - SCAN:
			if f.base_height_at(x, z) >= min_h - 2.0 and f.plan_height_at(x, z) >= min_h:
				var gx := (f.plan_height_at(x + 1.0, z) - f.plan_height_at(x - 1.0, z)) * 0.5
				var gz := (f.plan_height_at(x, z + 1.0) - f.plan_height_at(x, z - 1.0)) * 0.5
				if Vector2(gx, gz).length() >= 1.0:
					rock_cells += 1
					var cell := _foot(f, x, z, Vector2(gx, gz).normalized(), seed_v)
					if not cell.is_empty():
						cand.append(cell)
			z += SCAN
		x += SCAN
	var rock_km2 := rock_cells * SCAN * SCAN / 1e6
	var want := maxi(1, int(rock_km2 / KM2))
	cand.sort_custom(func(a, b): return a["key"] < b["key"])
	for c in cand:
		if out.size() >= want:
			break
		var near := false
		for o in out:
			if Vector2(o["mouth"].x - c["x"], o["mouth"].z - c["z"]).length() < SPACING:
				near = true
				break
		if near:
			continue
		var cave := _build(f, c, seed_v, out.size())
		if not cave.is_empty():
			out.append(cave)
	if home:   # T472: erst NACH den Fels-Hoehlen - deren Plaetze, Kennungen und Adern bleiben bitgleich
		var h := _home_cave(f, seed_v, out)
		if not h.is_empty():
			out.append(h)
	return out

## T472: Rasterzellen (SCAN) der Landmasse, auf der der Startpunkt liegt.
static func home_land(f: HeightField) -> Dictionary:
	var sp := f.find_spawn()
	var half := f.config.size_m * 0.5 - SCAN
	var seen := {Vector2i.ZERO: true}
	var todo: Array[Vector2i] = [Vector2i.ZERO]
	while not todo.is_empty():
		var c: Vector2i = todo.pop_back()
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := c + d
			var p := sp + Vector2(q) * SCAN
			if seen.has(q) or absf(p.x) > half or absf(p.y) > half or f.plan_height_at(p.x, p.y) <= f.water_level + 0.3:
				continue
			seen[q] = true
			todo.append(q)
	return seen

## T472: genau eine Hoehle auf der Heimatinsel, so NAH am Start wie moeglich (damit man sie findet). {} wenn keine passt.
static func _home_cave(f: HeightField, seed_v: int, others: Array[Dictionary]) -> Dictionary:
	var sp := f.find_spawn()
	var spots: Array[Dictionary] = []
	for c: Vector2i in home_land(f):
		var p := sp + Vector2(c) * SCAN
		if Vector2(c).length() * SCAN < HOME_MIN_D or f.plan_height_at(p.x, p.y) < HOME_MIN_H:
			continue
		var g := Vector2((f.plan_height_at(p.x + 1.0, p.y) - f.plan_height_at(p.x - 1.0, p.y)) * 0.5, (f.plan_height_at(p.x, p.y + 1.0) - f.plan_height_at(p.x, p.y - 1.0)) * 0.5)
		if g.length() >= HOME_WALL_K:
			spots.append({"p": p, "up": g.normalized(), "d": Vector2(c).length_squared(), "k": _hash(c.x, c.y, seed_v)})
	spots.sort_custom(func(a, b): return a["d"] < b["d"] if a["d"] != b["d"] else a["k"] < b["k"])
	var old_min := min_h
	min_h = HOME_MIN_H
	wall_k = HOME_WALL_K
	var out := {}
	for s in spots:
		var cell := _foot(f, s["p"].x, s["p"].y, s["up"], seed_v)
		if cell.is_empty() or others.any(func(o): return Vector2(o["mouth"].x - cell["x"], o["mouth"].z - cell["z"]).length() < SPACING):
			continue
		out = _build(f, cell, seed_v, others.size())
		if not out.is_empty():
			var m: Vector3 = out["mouth"]   # _build verschiebt den Eingang noch: erst jetzt steht fest, ob er trocken liegt
			if m.y - maxf(f.water_surface_at(m.x, m.z), f.water_level) < 1.0:
				out = {}
				continue
			out["home"] = true
			break
	min_h = old_min
	wall_k = 0.9
	return out

## Von einem Wandpunkt (x, z) mit Steigrichtung `up` zurueck zum Fuss der Wand: erster ebener Punkt (Neigung <= FLAT_MAX) innerhalb 16 m; dort ein
## Eingang, wenn die Wand steil vor ihm steht (Anstieg >= WALL_RISE auf WALL_RISE m), ebener Vorplatz, kein Wasser. {} wenn keiner passt.
static func _foot(f: HeightField, x: float, z: float, up: Vector2, seed_v: int) -> Dictionary:
	var t := 0.0
	while t <= 16.0:
		var px := x - up.x * t
		var pz := z - up.y * t
		if _slope_b(f, px, pz) <= FLAT_MAX:
			if f.plan_height_at(px, pz) < min_h:
				return _no("zu_tief")
			if f.plan_height_at(px, pz) - maxf(f.water_surface_at(px, pz), f.water_level) < 1.0:
				return _no("wasser")
			var y := f.plan_height_at(px, pz)
			if f.plan_height_at(px + up.x * WALL_RISE, pz + up.y * WALL_RISE) - y < WALL_RISE * wall_k or f.plan_height_at(px + up.x * 3.5, pz + up.y * 3.5) - y < 1.5:
				return _no("keine_wand")
			if f.plan_height_at(px - up.x * 3.0, pz - up.y * 3.0) > y + 1.0:
				return _no("vorplatz")
			return {"x": px, "z": pz, "d": up, "key": _hash(int(px * 3.0), int(pz * 3.0), seed_v ^ 0x5a5a)}
		t += 1.0
	return _no("kein_fuss")

static func _cover_ok(f: HeightField, p: Vector2, d: Vector2, y0: float, g: float, h: float, w: float, t: float) -> bool:
	var n := Vector2(-d.y, d.x)
	var y := y0 + g * t
	for lat in [-w * 0.5, 0.0, w * 0.5]:
		var q: Vector2 = p + d * t + n * lat
		if f.plan_height_at(q.x, q.y) < y + h + COVER:
			return false
	return true

## Laenge, bis zu der die Deckung hält (>= Mindest), sonst 0.
static func _reach(f: HeightField, p: Vector2, d: Vector2, y0: float, g: float, h: float, w: float, t_from: float, t_max: float) -> float:
	var t := t_from
	var last := 0.0
	while t <= t_max:
		if not _cover_ok(f, p, d, y0, g, h, w, t):
			break
		last = t
		t += 1.0
	return last

## Boden und Vorbau am Eingang p (Richtung d, Seite n): Gefaelle des Vorplatzes, Stufe an der Tuer <= 0,55 m, Vorbau hoechstens 1 m ueber dem Gelaende,
## aus 15 m freie Sicht auf die Tuer. {y0, g} oder {why}.
static func _mouth(f: HeightField, p: Vector2, d: Vector2, n: Vector2, w: float) -> Dictionary:
	var g := clampf((f.plan_height_at(p.x + d.x * APPROACH, p.y + d.y * APPROACH) - f.plan_height_at(p.x, p.y)) / APPROACH, -0.21, 0.42)
	var y0 := -1e9
	for t in [0.0, APPROACH * 0.5, APPROACH]:
		for lat in [-w * 0.5, 0.0, w * 0.5]:
			var q: Vector2 = p + d * t + n * lat
			y0 = maxf(y0, f.plan_height_at(q.x, q.y) - g * t)
	y0 += 0.03
	for lat in [-w * 0.5, 0.0, w * 0.5]:
		var q0: Vector2 = p + n * lat
		if y0 - f.plan_height_at(q0.x, q0.y) > 0.55:
			return {"why": "stufe"}
	for t in [0.0, APPROACH * 0.5, APPROACH]:
		for lat in [-w * 0.5, 0.0, w * 0.5]:
			var q2: Vector2 = p + d * t + n * lat
			if y0 + g * t - f.plan_height_at(q2.x, q2.y) > 1.0:
				return {"why": "vorbau_uneben"}
	var eye := p - d * 15.0
	var eye_y := f.plan_height_at(eye.x, eye.y) + 1.7
	var door_y := y0 + g * APPROACH + 1.2
	var door := p + d * APPROACH
	for k in range(1, 15):
		var u := float(k) / 15.0
		var q3 := eye.lerp(door, u)
		if f.plan_height_at(q3.x, q3.y) > lerpf(eye_y, door_y, u) - 0.1:
			return {"why": "sicht"}
	return {"y0": y0, "g": g}

static func _build(f: HeightField, c: Dictionary, seed_v: int, idx: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(c["key"]) ^ seed_v
	var d: Vector2 = c["d"]
	var n := Vector2(-d.y, d.x)
	var p0 := Vector2(c["x"], c["z"])
	var w := rng.randf_range(2.5, 4.0)
	var h := rng.randf_range(2.4, 3.0)
	# Eingang leicht verschieben (entlang der Wand und davor/dahinter), bis Stufe, Vorbau und Sicht passen
	var mouth := {}
	var p := p0
	var why := "vorbau_uneben"
	for dt in [0.0, -1.0, 1.0, -2.0, 2.0, -3.0, 3.0]:
		for dl in [0.0, -2.0, 2.0, -4.0, 4.0, -6.0, 6.0]:
			p = p0 + d * dt + n * dl
			if f.plan_height_at(p.x, p.y) < min_h:
				why = "zu_tief"
				continue
			var r := _mouth(f, p, d, n, w)
			if r.has("y0"):
				mouth = r
				break
			why = r["why"]
		if not mouth.is_empty():
			break
	if mouth.is_empty():
		return _no(why)
	var y0: float = mouth["y0"]
	var g: float = mouth["g"]
	var reach := _reach(f, p, d, y0, g, h, w, APPROACH + 5.0, DEPTH_MAX)
	if reach < DEPTH_MIN:
		return _no("deckung_%d" % int(reach / 5.0))
	var length := minf(reach, rng.randf_range(DEPTH_MIN, DEPTH_MAX))
	length = maxf(length, DEPTH_MIN)
	var main := {"a": Vector3(p.x, y0, p.y), "d": d, "len": length, "w": w, "h": h, "g": g, "t0": 0.0, "kind": &"main", "cuts": []}
	var segs: Array = [main]
	var want := 1 + (rng.randi() % 2)
	var used: Array[float] = []
	var sides := [1.0, -1.0]
	if rng.randf() < 0.5:
		sides.reverse()
	for b in 6:
		if segs.size() - 1 >= want:
			break
		var tj := rng.randf_range(0.3, 0.75) * length
		if tj < APPROACH + 6.0 or used.any(func(u): return absf(u - tj) < 9.0):
			continue
		var side: float = sides[segs.size() - 1]
		var wb := rng.randf_range(2.5, minf(4.0, w + 0.5))
		var hb := rng.randf_range(2.4, h)
		var gb := tan(deg_to_rad(rng.randf_range(-8.0, 8.0)))
		var yj := y0 + g * tj
		var db: Vector2 = n * side
		var pj: Vector2 = p + d * tj + db * (w * 0.5)
		var lb_max := _reach(f, pj, db, yj, gb, hb, wb, 2.0, 18.0)
		if lb_max < 8.0:
			continue
		var lb := minf(lb_max, rng.randf_range(8.0, 18.0))
		var far := p + d * tj + db * (w * 0.5 + lb)
		if Vector2(far.x - p.x, far.y - p.y).length() > 60.0:
			continue
		used.append(tj)
		segs.append({"a": Vector3(pj.x, yj, pj.y), "d": db, "len": lb, "w": wb, "h": hb, "g": gb, "t0": -w * 0.5, "kind": &"branch", "cuts": []})
		(main["cuts"] as Array).append({"t": tj, "half": wb * 0.5, "side": side, "h": hb})
	if segs.size() < 2:
		return _no("kein_abzweig")
	return {"id": idx, "mouth": Vector3(p.x, y0, p.y), "dir": d, "segs": segs, "depth": length, "approach": APPROACH, "veins": _veins(rng, segs, idx, seed_v, ROCK_VEINS if f.config.island_type == &"fels" else 1)}

## Gefaelle der Strecke in Grad (fuer Pruefungen).
static func grade_deg(seg: Dictionary) -> float:
	return rad_to_deg(atan(float(seg["g"])))

# ---------------------------------------------------------------- Erzadern (T418 Teil B)

const VEIN_MIN := 3
const VEIN_MAX := 6
const VEIN_SPACING := 3.5    ## Abstand zweier Adern an derselben Wand (m)
const HARVESTS := 3          ## Ernten je Ader
const ROCK_VEINS := 3        ## T320: reiche Erzadern auf der Felsinsel (dreimal so viele je Hoehle)

## Punkt der Strecke s bei (t, lat, up) in Weltkoordinaten (wie CaveWorld._pt).
static func at(s: Dictionary, t: float, lat: float, up: float) -> Vector3:
	var a: Vector3 = s["a"]
	var d: Vector2 = s["d"]
	return Vector3(a.x + d.x * t - d.y * lat, a.y + float(s["g"]) * t + up, a.z + d.y * t + d.x * lat)

## 3-6 Adern an den Waenden: Eisen (die meisten), Kohle (1-2), Kristall nur in jeder dritten Hoehle (Hash des Seeds und der Hoehle).
static func _veins(rng: RandomNumberGenerator, segs: Array, idx: int, seed_v: int, rich: int = 1) -> Array:
	var slots := []
	for si in segs.size():
		var s: Dictionary = segs[si]
		var t := (APPROACH + 6.0) if si == 0 else 2.0
		while t <= float(s["len"]) - 1.5:
			for side in [-1.0, 1.0]:
				var blocked := false
				for k in (s["cuts"] as Array):
					if float(k["side"]) == side and absf(t - float(k["t"])) < float(k["half"]) + 0.8:
						blocked = true
				if not blocked:
					slots.append([si, t, side])
			t += 1.5
	for i in range(slots.size() - 1, 0, -1):   # mischen (rng: deterministisch)
		var j := int(rng.randi() % (i + 1))
		var tmp = slots[i]
		slots[i] = slots[j]
		slots[j] = tmp
	var n := (VEIN_MIN + int(rng.randi() % (VEIN_MAX - VEIN_MIN + 1))) * rich   # T320
	var spacing := VEIN_SPACING if rich == 1 else 1.5   # T320: dreimal so viele passen nur dichter
	var picked := []
	for sl in slots:
		if picked.size() >= n:
			break
		var ok := true
		for q in picked:
			if q[0] == sl[0] and q[2] == sl[2] and absf(float(q[1]) - float(sl[1])) < spacing:
				ok = false
		if ok:
			picked.append(sl)
	var crystal := _hash(idx, seed_v, 0x7c5) % 3 == 0
	var kinds: Array[StringName] = []
	if crystal:
		kinds.append(&"crystal")
	for k in (1 if picked.size() < 5 else 2) * rich:
		kinds.append(&"coal")
	while kinds.size() < picked.size():
		kinds.append(&"iron")
	kinds.resize(picked.size())
	for i in range(kinds.size() - 1, 0, -1):
		var j := int(rng.randi() % (i + 1))
		var tmp2 = kinds[i]
		kinds[i] = kinds[j]
		kinds[j] = tmp2
	var out := []
	for i in picked.size():
		var sl: Array = picked[i]
		var s: Dictionary = segs[sl[0]]
		var up := rng.randf_range(0.9, 1.5)
		var side: float = sl[2]
		out.append({"vein": i, "kind": kinds[i], "seg": int(sl[0]), "t": float(sl[1]), "side": side, "up": up,
			"pos": at(s, float(sl[1]), side * (float(s["w"]) * 0.5 - 0.1), up)})
	return out
