class_name IslandTypes
extends RefCounted

## T300: Inseltyp je Segment aus dem Welt-Seed, rein rechnerisch (gleiche Formel wie procworld-server/island_types.py).
## Typen: heimat | mischwald | nord | tropen | fels | moor | vulkan (docs/plan-zukunft.md 3.1/3.2).
## (0,0) heimat, (1,0) mischwald fest; Ring 1 (ohne (1,0)): die drei kleinsten Schluessel bekommen nord, tropen, fels, der Rest 40/20/20/10/10;
## Ring 2: kleinster Schluessel vulkan (genau einer je Welt), der Rest 20/20/20/15/15. Alte Welten (gen ohne "islands") sind ueberall heimat.

const VERSION := "types1"        ## Versionsschluessel im gen (gen["islands"])
const SALT := 0x15A1D            ## trennt den Inselschluessel vom Segment-Seed
const MASK62 := (1 << 62) - 1
const RING1_FORCED := [&"nord", &"tropen", &"fels"]
const RING1_WEIGHTS := [[&"mischwald", 40], [&"nord", 20], [&"tropen", 20], [&"fels", 10], [&"moor", 10]]
const RING2_WEIGHTS := [[&"mischwald", 20], [&"nord", 20], [&"tropen", 20], [&"fels", 15], [&"moor", 15]]
const NAMES := {&"heimat": "Heimatinsel", &"mischwald": "Mischwaldinsel", &"nord": "Nordinsel", &"tropen": "Tropeninsel",
		&"fels": "Felsinsel", &"moor": "Moorinsel", &"vulkan": "Vulkaninsel"}

static func key(base: int, i: int, j: int) -> int:
	return Segments.splitmix64(Segments.segment_seed(base, i, j) + SALT) & MASK62

static func _weighted(k: int, weights: Array) -> StringName:
	var total := 0
	for w: Array in weights:
		total += int(w[1])
	var r := (k >> 8) % total
	for w: Array in weights:
		if r < int(w[1]):
			return w[0]
		r -= int(w[1])
	return weights[-1][0]

## "i_j" -> Typ fuer alle Segmente des Gitters (Segments.MAX_IJ).
static func all_types(base: int) -> Dictionary:
	var out := {"0_0": &"heimat", "1_0": &"mischwald"}
	var ring1: Array = []
	var ring2: Array = []
	var m := Segments.MAX_IJ
	for i in range(-m, m + 1):
		for j in range(-m, m + 1):
			var k := "%d_%d" % [i, j]
			if out.has(k):
				continue
			var e := [key(base, i, j), i, j]
			if maxi(absi(i), absi(j)) == 1:
				ring1.append(e)
			else:
				ring2.append(e)
	ring1.sort()   # Arrays vergleichen elementweise: Schluessel, dann i, dann j (wie Python)
	ring2.sort()
	for n in ring1.size():
		var e: Array = ring1[n]
		out["%d_%d" % [e[1], e[2]]] = RING1_FORCED[n] if n < RING1_FORCED.size() else _weighted(e[0], RING1_WEIGHTS)
	for n in ring2.size():
		var e: Array = ring2[n]
		out["%d_%d" % [e[1], e[2]]] = &"vulkan" if n == 0 else _weighted(e[0], RING2_WEIGHTS)
	return out

## Typ des Segments (i, j); `islands` = Versionsschluessel der Welt ("" = alte Welt -> heimat).
static func type_of(base: int, i: int, j: int, islands: String) -> StringName:
	if islands != VERSION or maxi(absi(i), absi(j)) > Segments.MAX_IJ:
		return &"heimat"
	return all_types(base).get("%d_%d" % [i, j], &"heimat")

static func display_name(t: StringName) -> String:
	return NAMES.get(t, "Insel")
