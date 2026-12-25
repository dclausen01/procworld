class_name Places
extends RefCounted

## T403: vier neue Ortsarten mit eigener Form, eigenem Fund und eigener Geschichte (nicht nur mehr Punkte):
##   fisher  Fischerhuette  - Kueste, <= 25 m ueber Wasser: Holzhuette, Netz, Trockengestell, Boot. Fund: Fischernetz (einmal) + Trockenfleisch ODER Salz (waechst nach 2 Tagen nach)
##   hermit  Einsiedlerhuette - Binnenland, 5-60 m hoch, >= 200 m vom Meer: Steinhuette mit Schlot, Bett, Kiste. Fund: 3 Kraeuterbuendel + Notiz
##   signal  Signalstein    - Huegel ab 80 m: hoher Stein, Feuerstelle auf der Krone (nachts Licht 8 m). Fund: 3 Kohle + "Karte der Umgebung" (300 m aufgedeckt)
##   wreck   Schiffswrack   - Strand, 0-3 m ueber Wasser: gebrochener Rumpf mit Mast. Fund: 4 Bretter, 2 Tau, Kiste (3-6 Holz/Stein/Faser)
## Die Orte sind abgeleitet (gleicher Seed = gleiche Orte, nichts im Hub, kein Eingriff ins Gelaende) und kommen als eigene Liste `Ruins.places`
## dazu: Ruinen, Landmarken und Zusatzpunkte (T363) bleiben Stueck fuer Stueck wie vorher. Fundzustand je Spieler lokal: Objekt `place` im Weltobjekt-Register (T421, got/regrow), gespeichert unter "objekte".

const KINDS: Array[StringName] = [&"wreck", &"signal", &"fisher", &"hermit"]   # Reihenfolge der Vergabe: die knappsten Orte zuerst
## Meldung beim ersten Entdecken (Finds-Banner), je Ortsart eigener Text
const FOUND := {&"fisher": "Eine Fischerhuette - hier liegen Vorraete", &"hermit": "Eine Einsiedlerhuette - hier liegt etwas",
	&"signal": "Ein Signalstein - hier liegt etwas", &"wreck": "Ein Schiffswrack - hier liegt etwas"}
const NAMES := {&"fisher": "Fischerhuette", &"hermit": "Einsiedlerhuette", &"signal": "Signalstein", &"wreck": "Schiffswrack"}
const HUT_GAP := 200.0        ## Mindestabstand zweier Huetten (Fischer/Einsiedler)
const WRECK_GAP := 400.0      ## zwischen zwei Wracks
const SIGNAL_GAP := 250.0
const OTHER_MIN := 60.0       ## zu jedem anderen Punkt
const FAR_SHARE := 0.43       ## Anteil aller Punkte (alte + neue) weiter als die halbe Weltbreite vom Start (T363: >= 0,40)
const SPAWN_MIN := 100.0
const MAX_SIGNAL_ISLE := 2    ## je Insel
const MAX_WRECK_ISLE := 1
const SEA_CLEAR := 200.0      ## Einsiedlerhuette: kein Meer naeher (Pruefung nimmt das feine Raster)
const SEA_CLEAR_GEN := 215.0  ## Erzeugung rechnet mit Rand, weil sie nur Strahlen abtastet
const COAST_R := 32.0         ## Fischerhuette: Meer in dieser Naehe (Bootsplatz zeigt zum Meer)
const BEACH_R := 30.0         ## Wrack: Meer in dieser Naehe
const FISHER_MAX_H := 25.0
const HERMIT_H := Vector2(5.0, 60.0)
const SIGNAL_MIN_H := 80.0
const WRECK_H := Vector2(0.3, 3.0)
const FISHER_H := Vector2(1.0, 10.0)
const REGROW_DAYS := 2.0
const REVEAL_R := 300.0
const POOL := 400
const WRECK_ITEMS: Array[StringName] = [&"wood", &"stone", &"fiber"]
const NOTES := [
	"Notiz: Wer das Feuer auf dem Stein sieht, ist nie ganz verloren.",
	"Notiz: Das Meer holt sich alles zurueck. Ich bleibe lieber oben.",
	"Notiz: Kraeuter nur bei Regen schneiden - sie halten dann laenger.",
	"Notiz: Das Wrack am Strand war einmal ein stolzes Schiff.",
	"Notiz: Im Winter wird die Huette warm, wenn man den Schlot nicht vergisst.",
	"Notiz: Fisch trocknet am besten im Wind, nicht in der Sonne.",
]

## Ziele je Welt nach Landflaeche (km2): Huetten 1 je 5 km2, Signalsteine 1 je 10 km2, Wracks 1 je 8 km2 (hoechstens 1 je Insel, 2 Signale je Insel).
static func target_count(kind: StringName, km2: float) -> int:
	match kind:
		&"signal":
			return clampi(roundi(km2 / 10.0), 1, 6)
		&"wreck":
			return clampi(roundi(km2 / 8.0), 1, 6)
	return clampi(roundi(km2 / 5.0), 1, 8)

const ISLAND_STEP := 30.0       ## Raster der Inselzaehlung; die Abnahme zaehlt auf demselben Gitter, aber nur mit Land > 0 m: unsere Inseln sind Vereinigungen ihrer Inseln
const OPEN_SEA_M2 := 100000.0   ## Wasser unter Meereshoehe zaehlt als Meer, wenn es den Rand der Welt beruehrt oder mindestens so gross ist (Tuempel nicht)

## Meer an (x, z): Boden unter dem Meeresspiegel UND in einem offenen Gewaesser des Insel-Rasters (`island_grid`).
static func is_sea(t: HeightField, isl: Dictionary, x: float, z: float) -> bool:
	if t.plan_height_at(x, z) >= t.water_level:
		return false
	var n: int = isl["n"]
	var step: float = isl["step"]
	var ci := clampi(int(floor((x + float(isl["half"])) / step)), 0, n - 1)
	var cj := clampi(int(floor((z + float(isl["half"])) / step)), 0, n - 1)
	var op: PackedByteArray = isl["open"]
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var u := ci + dx
			var v := cj + dy
			if u >= 0 and v >= 0 and u < n and v < n and op[v * n + u] == 1:
				return true
	return false

## Meer innerhalb r (Strahlen, Schritt `step`)? Fuer Kueste/Strand: schnell, nur Strahlen.
static func sea_within(t: HeightField, isl: Dictionary, c: Vector2, r: float, dirs: int, step: float) -> bool:
	var d := step
	while d <= r:
		for k in dirs:
			var q := c + Vector2.from_angle(float(k) * TAU / float(dirs)) * d
			if is_sea(t, isl, q.x, q.y):
				return true
		d += step
	return false

## Kein Meer im Kreis r um c (Raster `step`)? Genau, aber teuer (r 204, step 8: rund 2000 Gelaendeabrufe) - nur fuer Anwaerter.
static func sea_free_disk(t: HeightField, isl: Dictionary, c: Vector2, r: float, step: float) -> bool:
	var k := int(ceil(r / step))
	for dz in range(-k, k + 1):
		for dx in range(-k, k + 1):
			var q := c + Vector2(float(dx), float(dz)) * step
			if q.distance_to(c) <= r and is_sea(t, isl, q.x, q.y):
				return false
	return true

## Insel-Raster: zusammenhaengendes Land (8 Nachbarn, flaches Wasser zaehlt als Land - gruppiert eher zu viel als zu wenig).
## {step, n, half, lab: PackedInt32Array}; Beschriftung 0 = Wasser, 1.. = Insel.
static func island_grid(t: HeightField) -> Dictionary:
	var size := t.config.size_m
	var step := ISLAND_STEP
	var n := int(ceil(size / step))
	var lab := PackedInt32Array()
	lab.resize(n * n)
	var land := PackedByteArray()
	land.resize(n * n)
	var sea := PackedByteArray()   # Meer (Boden unter dem Meeresspiegel) - fuer den Abstand zum Meer, ohne weitere Gelaendeabrufe
	sea.resize(n * n)
	var half := size * 0.5
	for j in n:
		for i in n:
			var a := t.above_water_at((float(i) + 0.5) * step - half, (float(j) + 0.5) * step - half)
			land[j * n + i] = 1 if a > -1.0 else 0
			sea[j * n + i] = 1 if a < 0.0 else 0
	var next := 0
	var stack: Array[int] = []
	for s in n * n:
		if land[s] == 0 or lab[s] != 0:
			continue
		next += 1
		lab[s] = next
		stack.append(s)
		while not stack.is_empty():
			var u: int = stack.pop_back()
			var ux := u % n
			var uy := u / n
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var vx := ux + dx
					var vy := uy + dy
					if vx < 0 or vy < 0 or vx >= n or vy >= n:
						continue
					var v := vy * n + vx
					if land[v] == 1 and lab[v] == 0:
						lab[v] = next
						stack.append(v)
	# offenes Meer: zusammenhaengendes Wasser unter Meereshoehe, das den Rand beruehrt oder gross genug ist
	var open := PackedByteArray()
	open.resize(n * n)
	var seen := PackedByteArray()
	seen.resize(n * n)
	for s0 in n * n:
		if sea[s0] == 0 or seen[s0] == 1:
			continue
		var comp: Array[int] = [s0]
		seen[s0] = 1
		var head := 0
		var edge := false
		while head < comp.size():
			var u: int = comp[head]
			head += 1
			var ux := u % n
			var uy := u / n
			if ux == 0 or uy == 0 or ux == n - 1 or uy == n - 1:
				edge = true
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var vx := ux + dx
					var vy := uy + dy
					if vx < 0 or vy < 0 or vx >= n or vy >= n:
						continue
					var v := vy * n + vx
					if sea[v] == 1 and seen[v] == 0:
						seen[v] = 1
						comp.append(v)
		if edge or float(comp.size()) * step * step >= OPEN_SEA_M2:
			for u in comp:
				open[u] = 1
	# Abstand zum naechsten Meer-Feld in Metern (Fasenabstand, zwei Durchgaenge)
	var dist := PackedFloat32Array()
	dist.resize(n * n)
	for k in n * n:
		dist[k] = 0.0 if open[k] == 1 else 1e9
	var diag := step * 1.4142
	for j in n:
		for i in n:
			var k := j * n + i
			if i > 0: dist[k] = minf(dist[k], dist[k - 1] + step)
			if j > 0:
				dist[k] = minf(dist[k], dist[k - n] + step)
				if i > 0: dist[k] = minf(dist[k], dist[k - n - 1] + diag)
				if i < n - 1: dist[k] = minf(dist[k], dist[k - n + 1] + diag)
	for j in range(n - 1, -1, -1):
		for i in range(n - 1, -1, -1):
			var k := j * n + i
			if i < n - 1: dist[k] = minf(dist[k], dist[k + 1] + step)
			if j < n - 1:
				dist[k] = minf(dist[k], dist[k + n] + step)
				if i < n - 1: dist[k] = minf(dist[k], dist[k + n + 1] + diag)
				if i > 0: dist[k] = minf(dist[k], dist[k + n - 1] + diag)
	return {"step": step, "n": n, "half": half, "lab": lab, "sea_dist": dist, "open": open}

static func island_at(g: Dictionary, p: Vector2) -> int:
	var n: int = g["n"]
	var step: float = g["step"]
	var ci := clampi(int(floor((p.x + float(g["half"])) / step)), 0, n - 1)
	var cj := clampi(int(floor((p.y + float(g["half"])) / step)), 0, n - 1)
	var lab: PackedInt32Array = g["lab"]
	for r in 3:   # liegt der Punkt in einer Wasserzelle, zaehlt die naechste Landzelle
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var x := ci + dx
				var y := cj + dy
				if x >= 0 and y >= 0 and x < n and y < n and lab[y * n + x] != 0:
					return lab[y * n + x]
	return 0

## Hoehenspanne der Grundflaeche (halbe Kantenlaengen hx, hz).
static func span(t: HeightField, c: Vector2, hx: float, hz: float) -> float:
	var lo := 1e9
	var hi := -1e9
	for iz in 3:
		for ix in 3:
			var h := t.plan_height_at(c.x + (float(ix) - 1.0) * hx, c.y + (float(iz) - 1.0) * hz)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo

## Alle neuen Orte einer Welt. `others` = Positionen (XZ) aller schon vorhandenen Punkte; `spawn` = Startpunkt.
static func generate(t: HeightField, seed_v: int, others: Array[Vector2], spawn: Vector2, km2: float) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var isl := island_grid(t)
	var half := t.config.size_m * 0.5 - 90.0
	var island_of := {}   # Index in `out` -> Inselnummer
	var counts := {}      # "kind:insel" -> Zahl
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 403])
	var pools := {}
	for kind: StringName in KINDS:
		pools[kind] = _pool(t, rng, kind, half, spawn, isl)
	var want := {}
	for kind: StringName in KINDS:
		want[kind] = target_count(kind, km2)
	var placed := {}
	# T363 bleibt gueltig: mindestens FAR_SHARE aller Punkte liegen weiter als die halbe Weltbreite vom Start - die neuen Orte ziehen dafuer bevorzugt nach aussen
	var far_r := t.config.size_m * 0.5
	var n_all := others.size()
	var n_far := 0
	for q in others:
		n_far += 1 if q.distance_to(spawn) > far_r else 0
	var rounds := 0
	var progress := true
	while progress and rounds < 12:   # reihum, damit keine Art die besten Stellen allein bekommt
		progress = false
		rounds += 1
		for kind: StringName in KINDS:
			if int(placed.get(kind, 0)) >= int(want[kind]):
				continue
			var want_far := float(n_far) < FAR_SHARE * float(n_all + 1)
			var pick := _pick(t, kind, pools[kind], out, others, spawn, isl, counts, want_far, far_r)
			if pick.is_empty() and want_far:
				pick = _pick(t, kind, pools[kind], out, others, spawn, isl, counts, false, far_r)
			if pick.is_empty():
				continue
			n_all += 1
			n_far += 1 if (pick["c"] as Vector2).distance_to(spawn) > far_r else 0
			var c: Vector2 = pick["c"]
			var site := _make(t, kind, c, seed_v, int(placed.get(kind, 0)), float(pick["span"]), isl)
			out.append(site)
			var key := "%s:%d" % [kind, int(pick["isle"])]
			counts[key] = int(counts.get(key, 0)) + 1
			placed[kind] = int(placed.get(kind, 0)) + 1
			progress = true
	return out

## Vorrat zufaelliger Stellen, die die billige Hoehenbedingung der Art erfuellen (ein Gelaendeabruf je Versuch).
static func _pool(t: HeightField, rng: RandomNumberGenerator, kind: StringName, half: float, spawn: Vector2, isl: Dictionary) -> Array[Vector2]:
	var rg: Vector2
	match kind:
		&"fisher": rg = FISHER_H
		&"hermit": rg = HERMIT_H
		&"signal": rg = Vector2(SIGNAL_MIN_H, 1e9)
		_: rg = WRECK_H
	var pool: Array[Vector2] = []
	var tries := 0
	var deep: Array[int] = []   # Einsiedlerhuette: nur Rasterfelder weit vom Meer (Strahlenprobe prueft spaeter genau)
	if kind == &"hermit":
		var sd: PackedFloat32Array = isl["sea_dist"]
		for k in sd.size():
			if sd[k] >= SEA_CLEAR_GEN + float(isl["step"]) * 0.5:
				deep.append(k)
		if deep.is_empty():
			return pool
	while pool.size() < POOL and tries < POOL * 40:
		tries += 1
		var c := Vector2(rng.randf_range(-half, half), rng.randf_range(-half, half))
		if kind == &"hermit":
			var cell: int = deep[rng.randi() % deep.size()]
			var st: float = isl["step"]
			c = Vector2((float(cell % int(isl["n"])) + rng.randf()) * st - float(isl["half"]), (float(cell / int(isl["n"])) + rng.randf()) * st - float(isl["half"]))
		if c.distance_to(spawn) < SPAWN_MIN:
			continue
		var a := t.above_water_at(c.x, c.y)
		if a >= rg.x and a <= rg.y:
			pool.append(c)
	return pool

## Naechster Platz: aus dem Vorrat der mit dem groessten Abstand zu allem Vorhandenen, der alle Regeln erfuellt (teure Pruefungen erst fuer die Anwaerter).
static func _pick(t: HeightField, kind: StringName, pool: Array[Vector2], out: Array[Dictionary], others: Array[Vector2], spawn: Vector2, isl: Dictionary, counts: Dictionary, want_far := false, far_r := 0.0) -> Dictionary:
	var scored: Array = []
	for c in pool:
		var gap := 1e9
		var ok := true
		for q in others:
			gap = minf(gap, c.distance_to(q))
		for s in out:
			var q := Vector2(s["pos"].x, s["pos"].z)
			var d := c.distance_to(q)
			gap = minf(gap, d)
			var k: StringName = s["kind"]
			var hut := kind in [&"fisher", &"hermit"] and k in [&"fisher", &"hermit"]
			if (hut and d < HUT_GAP) or (kind == &"wreck" and k == &"wreck" and d < WRECK_GAP) or (kind == &"signal" and k == &"signal" and d < SIGNAL_GAP):
				ok = false
				break
		if ok and gap >= OTHER_MIN and (not want_far or c.distance_to(spawn) > far_r):
			scored.append([gap, c])
	scored.sort_custom(func(a, b): return a[0] > b[0])
	var checked := 0
	for e in scored:
		var c: Vector2 = e[1]
		var isle := island_at(isl, c)
		if kind == &"wreck" and int(counts.get("wreck:%d" % isle, 0)) >= MAX_WRECK_ISLE:
			continue
		if kind == &"signal" and int(counts.get("signal:%d" % isle, 0)) >= MAX_SIGNAL_ISLE:
			continue
		checked += 1
		if checked > 60:
			break
		var sp := 0.0
		match kind:
			&"fisher":
				sp = span(t, c, 3.0, 2.5)
				if sp > 1.6 or not sea_within(t, isl, c, COAST_R, 12, 10.0):
					pool.erase(c)
					continue
			&"hermit":
				sp = span(t, c, 2.5, 2.5)
				if sp > 3.5 or sea_within(t, isl, c, SEA_CLEAR, 24, 25.0) or not sea_free_disk(t, isl, c, SEA_CLEAR + 4.0, 8.0) or not sea_free_disk(t, isl, c, SEA_CLEAR + 4.0, 4.0):   # erst grob, dann fein (nur fuer Anwaerter)
					pool.erase(c)   # die Eignung haengt nur vom Gelaende ab: nie wieder pruefen
					continue
			&"signal":
				sp = span(t, c, 2.0, 2.0)
				if sp > 3.0:
					pool.erase(c)
					continue
			_:
				sp = span(t, c, 3.5, 1.5)
				if sp > 2.5 or not sea_within(t, isl, c, BEACH_R, 12, 6.0):
					pool.erase(c)
					continue
		return {"c": c, "span": sp, "isle": isle}
	return {}

# ---------------------------------------------------------------- Form

static func _g(t: HeightField, x: float, z: float) -> float:
	return t.plan_height_at(x, z)

## Quader auf dem Gelaende: Mitte (x,z), Breite/Tiefe, von `lo` (relativ zum Fusspunkt y0) bis `hi`. Reicht tiefer in den Boden, damit nichts schwebt.
static func _col(t: HeightField, list: Array[Dictionary], x: float, z: float, w: float, d: float, y0: float, hi: float, wood := false, part := "") -> void:
	var gmin := 1e9
	for cx in [-0.5, 0.5]:
		for cz in [-0.5, 0.5]:
			gmin = minf(gmin, _g(t, x + cx * w, z + cz * d))
	var lo := minf(gmin, y0) - 0.5
	var top := y0 + hi
	var e := {"c": Vector3(x, (lo + top) * 0.5, z), "s": Vector3(w, top - lo, d)}
	if wood:
		e["wood"] = true
	if part != "":
		e["part"] = part   # T403: Teilgruppe (Netz, Gestell, Boot) - fuer die Bildpruefung
	list.append(e)

## Freischwebendes Teil (Dach, Querbalken, Netz): Mitte (x, y, z).
static func _part(list: Array[Dictionary], x: float, y: float, z: float, w: float, h: float, d: float, part := "") -> void:
	var e := {"c": Vector3(x, y, z), "s": Vector3(w, h, d), "wood": true}
	if part != "":
		e["part"] = part
	list.append(e)

## Ortsversatz (dx, dz) der Huette um k Vierteldrehungen: k = 0 -> Tuer und Bootsplatz nach +z, 1 -> +x, 2 -> -z, 3 -> -x.
static func rot(k: int, dx: float, dz: float) -> Vector2:
	match k & 3:
		0: return Vector2(dx, dz)
		1: return Vector2(dz, -dx)
		2: return Vector2(-dx, -dz)
		_: return Vector2(-dz, dx)

static func _lcol(t: HeightField, list: Array[Dictionary], c: Vector2, k: int, dx: float, dz: float, w: float, d: float, y0: float, hi: float, wood := true, part := "") -> void:
	var q := c + rot(k, dx, dz)
	_col(t, list, q.x, q.y, d if k & 1 else w, w if k & 1 else d, y0, hi, wood, part)

static func _lpart(list: Array[Dictionary], c: Vector2, k: int, dx: float, y: float, dz: float, w: float, h: float, d: float, part := "") -> void:
	var q := c + rot(k, dx, dz)
	_part(list, q.x, y, q.y, d if k & 1 else w, h, w if k & 1 else d, part)

## Vierteldrehung, bei der der Bootsplatz (5,8 m von der Mitte) dem naechsten Meer am naechsten liegt (24 Richtungen, 2-m-Schritte bis 40 m);
## ohne Meer in der Naehe nach dem Seed.
static func sea_turn(t: HeightField, isl: Dictionary, c: Vector2, seed_v: int) -> int:
	var best := -1
	var best_d := 1e9
	for k in 4:
		var b := c + rot(k, 0.0, 5.8)
		var d := 2.0
		var found := 1e9
		while d <= 40.0 and found > 1e8:
			for i in 24:
				var q := b + Vector2.from_angle(float(i) * TAU / 24.0) * d
				if is_sea(t, isl, q.x, q.y):
					found = d
					break
			d += 2.0
		if found < best_d - 0.01:
			best_d = found
			best = k
	return best if best >= 0 else int(absi(seed_v)) % 4

static func _make(t: HeightField, kind: StringName, c: Vector2, seed_v: int, n: int, sp: float, isl: Dictionary = {}) -> Dictionary:
	var gh := _g(t, c.x, c.y)
	var id := StringName("%s_p%d" % [kind, n])
	var site := {"id": id, "kind": kind, "pos": Vector3(c.x, gh, c.y), "tutorial": false, "span": sp, "fund": &""}
	var walls: Array[Dictionary] = []
	var rubble: Array[Dictionary] = []
	var wood: Array[Dictionary] = []
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 4031, str(id)])
	var relic_xz := c
	var goods: Array = []
	var fk := sea_turn(t, isl, c, seed_v + n) if kind == &"fisher" and not isl.is_empty() else 0
	match kind:
		&"fisher":
			site["size"] = Vector2(12.0, 12.0)
			site["turn"] = fk   # Vierteldrehungen: Bootsplatz zeigt zum Meer
			_fisher(t, c, gh, walls, wood, rubble, fk)
			relic_xz = c + rot(fk, 0.0, 0.2)
			var jerky := n % 2 == 0   # abwechselnd Trockenfleisch / Salz (jede Welt mit Huetten hat beides, sobald es zwei gibt)
			goods = [{"item": &"fishnet", "n": 1}, {"item": &"jerky" if jerky else &"salt", "n": 2, "regrow": REGROW_DAYS}]
			site["entrance"] = c + rot(fk, 0.0, 2.6)
		&"hermit":
			site["size"] = Vector2(5.0, 5.0)
			_hermit(t, c, gh, walls, wood, rubble)
			relic_xz = c + Vector2(1.2, -1.2)
			goods = [{"item": &"herbs", "n": 3}, {"note": NOTES[rng.randi() % NOTES.size()]}]
			site["entrance"] = c + Vector2(0.0, 2.5)
		&"signal":
			site["size"] = Vector2(4.0, 4.0)
			_signal(t, c, gh, walls, wood, rubble, site)
			relic_xz = c + Vector2(0.0, 1.9)
			goods = [{"item": &"coal", "n": 3}, {"reveal": REVEAL_R}]
			site["entrance"] = c + Vector2(0.0, 2.5)
		_:
			site["size"] = Vector2(9.0, 4.0)
			_wreck(t, c, gh, walls, wood, rubble)
			relic_xz = c + Vector2(-0.6, 1.9)
			goods = [{"item": &"plank", "n": 4}, {"item": &"rope", "n": 2}, {"item": WRECK_ITEMS[rng.randi() % WRECK_ITEMS.size()], "n": rng.randi_range(3, 6)}]
			site["entrance"] = c + Vector2(0.0, 2.4)
	var rg := _g(t, relic_xz.x, relic_xz.y)
	site["walls"] = walls
	site["rubble"] = rubble
	site["wood"] = wood
	site["goods"] = goods
	site["relic"] = Vector3(relic_xz.x, rg + 0.3, relic_xz.y)
	return site

## Fischerhuette: Holzhuette 4 x 3 m (Tuer nach lokal +z), Trockengestell mit Fischen, aufgespanntes Netz, Boot auf Rollen am Bootsplatz.
## `k` dreht alles so, dass der Bootsplatz zum Meer zeigt (lokal +z -> Meer).
static func _fisher(t: HeightField, c: Vector2, y0: float, walls: Array[Dictionary], wood: Array[Dictionary], rubble: Array[Dictionary], k: int) -> void:
	var H := 2.3
	_lcol(t, walls, c, k, 0.0, -1.4, 4.0, 0.25, y0, H)           # Rueckwand
	_lcol(t, walls, c, k, -1.9, 0.0, 0.25, 3.0, y0, H)           # links
	_lcol(t, walls, c, k, 1.9, 0.0, 0.25, 3.0, y0, H)            # rechts
	_lcol(t, walls, c, k, -1.25, 1.4, 1.5, 0.25, y0, H)          # vorn links
	_lcol(t, walls, c, k, 1.25, 1.4, 1.5, 0.25, y0, H)           # vorn rechts (Tuer 1 m dazwischen)
	for w in walls:
		w["wood"] = true
	_lpart(wood, c, k, 0.0, y0 + H + 0.15, 0.0, 4.6, 0.25, 3.6)  # Dach
	_lpart(wood, c, k, 0.0, y0 + H + 0.4, -0.3, 4.2, 0.2, 2.4)   # Dachfirst
	_lpart(wood, c, k, 0.0, y0 + 0.05, 0.0, 3.6, 0.1, 2.6)       # Boden
	# Trockengestell rechts: zwei hohe Pfosten, Querstange, fuenf Fische
	for dz in [-1.6, 1.6]:
		_lcol(t, wood, c, k, 3.6, dz, 0.2, 0.2, y0, 2.4, true, "rack")
	_lpart(wood, c, k, 3.6, y0 + 2.3, 0.0, 0.16, 0.16, 3.4, "rack")
	for i in 5:
		_lpart(wood, c, k, 3.6, y0 + 1.7, -1.2 + float(i) * 0.6, 0.12, 0.8, 0.25, "rack")
	# Netz links: zwei Pfosten, breites aufgespanntes Netz, Schwimmer unten
	for dz in [-1.8, 1.8]:
		_lcol(t, wood, c, k, -3.6, dz, 0.2, 0.2, y0, 2.4, true, "net")
	_lpart(wood, c, k, -3.6, y0 + 1.4, 0.0, 0.08, 1.8, 3.6, "net")
	_lpart(wood, c, k, -3.6, y0 + 0.4, 0.0, 0.2, 0.2, 3.6, "net")
	# Bootsplatz zum Meer: Boot (Rumpf, Borde, Bug) auf zwei Rollen, Steg davor
	var b := c + rot(k, 0.0, 5.8)
	var by := _g(t, b.x, b.y)
	_lpart(wood, c, k, -0.9, by + 0.08, 5.8, 0.25, 0.16, 1.6, "boat")   # Rollen
	_lpart(wood, c, k, 0.9, by + 0.08, 5.8, 0.25, 0.16, 1.6, "boat")
	_lpart(wood, c, k, 0.0, by + 0.3, 5.8, 4.0, 0.22, 1.5, "boat")      # Rumpf
	_lpart(wood, c, k, 0.0, by + 0.7, 5.1, 4.0, 0.5, 0.14, "boat")      # Bord
	_lpart(wood, c, k, 0.0, by + 0.7, 6.5, 4.0, 0.5, 0.14, "boat")      # Bord
	_lpart(wood, c, k, 2.1, by + 0.9, 5.8, 0.3, 0.9, 1.5, "boat")       # Bug
	_lpart(wood, c, k, 0.0, by + 0.65, 5.8, 0.15, 0.1, 1.3, "boat")     # Ruderbank
	_lpart(wood, c, k, 0.0, _g(t, c.x, c.y) + 0.35, 0.0, 0.7, 0.6, 0.6)  # Vorratskorb (Fundstelle, mitte der Huette)

## Einsiedlerhuette: Steinhuette 4 x 4 m (Tuer nach +z), Rauchschlot hinten, Bett, Vorratskiste.
static func _hermit(t: HeightField, c: Vector2, y0: float, walls: Array[Dictionary], wood: Array[Dictionary], rubble: Array[Dictionary]) -> void:
	var H := 2.4
	_col(t, walls, c.x, c.y - 1.9, 4.0, 0.4, y0, H)
	_col(t, walls, c.x - 1.8, c.y, 0.4, 3.6, y0, H)
	_col(t, walls, c.x + 1.8, c.y, 0.4, 3.6, y0, H)
	_col(t, walls, c.x - 1.15, c.y + 1.9, 1.7, 0.4, y0, H)
	_col(t, walls, c.x + 1.15, c.y + 1.9, 1.7, 0.4, y0, H)
	_col(t, walls, c.x, c.y - 2.3, 0.8, 0.8, y0, H + 1.3)             # Rauchschlot ragt ueber das Dach
	_part(wood, c.x, y0 + H + 0.15, c.y, 4.6, 0.3, 4.6)               # Dach
	_part(wood, c.x - 0.7, y0 + 0.3, c.y - 0.8, 1.9, 0.35, 0.9)       # Bett
	_part(wood, c.x - 1.3, y0 + 0.55, c.y - 0.8, 0.5, 0.2, 0.7)       # Kissen
	_part(wood, c.x + 1.2, y0 + 0.3, c.y - 1.2, 0.8, 0.6, 0.6)        # Vorratskiste (Fundstelle)
	for k in 3:
		rubble.append({"c": Vector3(c.x + 2.6 + float(k) * 0.4, y0 + 0.15, c.y + 0.6 - float(k) * 0.8), "s": Vector3(0.5, 0.3, 0.5)})

## Signalstein: hoher Stein 1,6 x 6 x 1,6 m, auf der Krone eine Feuerstelle (Ring aus vier Steinen), Flamme siehe Pois (`fire`).
static func _signal(t: HeightField, c: Vector2, y0: float, walls: Array[Dictionary], wood: Array[Dictionary], rubble: Array[Dictionary], site: Dictionary) -> void:
	var H := 6.0
	_col(t, walls, c.x, c.y, 1.8, 1.8, y0, H)
	_col(t, walls, c.x, c.y, 2.4, 2.4, y0, 1.2)                        # breiter Fuss
	var top := y0 + H
	for k in 4:
		var a := float(k) * PI * 0.5
		walls.append({"c": Vector3(c.x + cos(a) * 0.85, top + 0.2, c.y + sin(a) * 0.85), "s": Vector3(0.5, 0.4, 0.5)})
	_part(wood, c.x, top + 0.1, c.y, 0.7, 0.2, 0.7)                    # Holzscheite
	site["fire"] = Vector3(c.x, top + 0.45, c.y)
	for k in 3:
		rubble.append({"c": Vector3(c.x + (float(k) - 1.0) * 0.9, _g(t, c.x + (float(k) - 1.0) * 0.9, c.y + 2.0) + 0.2, c.y + 2.0), "s": Vector3(0.5, 0.4, 0.5)})

## Wrack: gebrochener Rumpf (Boden, ein hoher und ein abgebrochener Bord, Bug), schraeger Mast als Pfosten mit Rah, Planken und Kiste daneben.
static func _wreck(t: HeightField, c: Vector2, y0: float, walls: Array[Dictionary], wood: Array[Dictionary], rubble: Array[Dictionary]) -> void:
	_col(t, walls, c.x, c.y, 7.0, 2.2, y0, 0.5, true)                  # Kielboden
	_col(t, walls, c.x - 0.5, c.y - 1.0, 6.0, 0.25, y0, 1.7, true)     # Bord hinten (hoch)
	_col(t, walls, c.x + 1.2, c.y + 1.0, 3.2, 0.25, y0, 0.8, true)     # Bord vorn (abgebrochen)
	_col(t, walls, c.x + 3.4, c.y, 0.3, 1.6, y0, 2.4, true)            # Bug ragt hoch
	_col(t, walls, c.x - 0.6, c.y, 0.3, 0.3, y0, 5.6, true)            # Mast
	_part(wood, c.x - 0.6, y0 + 4.6, c.y, 0.2, 0.2, 3.2)               # Rah
	for k in 3:   # Planken im Sand
		_part(wood, c.x - 2.2 + float(k) * 0.4, _g(t, c.x - 2.2 + float(k) * 0.4, c.y + 2.3) + 0.1, c.y + 2.3, 1.6, 0.12, 0.3)
	_part(wood, c.x - 0.6, _g(t, c.x - 0.6, c.y + 1.9) + 0.3, c.y + 1.9, 0.8, 0.6, 0.6)   # Kiste (Fundstelle)
