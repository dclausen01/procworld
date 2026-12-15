class_name IslandTypes
extends RefCounted

## T300: Inseltyp je Segment aus dem Welt-Seed, rein rechnerisch (gleiche Formel wie procworld-server/island_types.py).
## T448: Version types2 (neue Welten) - Ring 1 ohne gleiche Nachbarn; types1 (aeltere Welten) rechnet unveraendert weiter.
## Typen: heimat | mischwald | nord | tropen | fels | moor | vulkan (docs/plan-zukunft.md 3.1/3.2).
## (0,0) heimat, (1,0) mischwald fest; Ring 1 (ohne (1,0)): die drei kleinsten Schluessel bekommen nord, tropen, fels, der Rest 40/20/20/10/10;
## Ring 2: kleinster Schluessel vulkan (genau einer je Welt), der Rest 20/20/20/15/15. Alte Welten (gen ohne "islands") sind ueberall heimat.
## types2 (Ring 1): die vier uebrigen Segmente werden in Schluesselreihenfolge gezogen (gewichtet wie types1); hat ein orthogonaler Nachbar (auch (1,0) und
## die festen drei) den Zug schon, oder (Wunsch) ein diagonaler, kommt der erste Typ der Gewichtungsliste, den kein orthogonaler Nachbar hat. Ergebnis: (1,0) mischwald + nord + tropen + fels = immer >= 4 Typen, nie ein gleiches Paar.
## Gleiche Formel in procworld-server/island_types.py (Gleichheit prueft tools/island_neighbors_check.sh).

const VERSION := "types2"        ## Versionsschluessel neuer Welten im gen (gen["islands"])
const LEGACY := "types1"         ## aeltere Welten: Ring 1 ohne Nachbarschaftsregel (unveraendert)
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

## "i_j" -> Typ fuer alle Segmente des Gitters (Segments.MAX_IJ). version: VERSION (types2) oder LEGACY (types1).
static func all_types(base: int, version := VERSION) -> Dictionary:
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
		if n < RING1_FORCED.size():
			out["%d_%d" % [e[1], e[2]]] = RING1_FORCED[n]
		elif version == LEGACY:
			out["%d_%d" % [e[1], e[2]]] = _weighted(e[0], RING1_WEIGHTS)
		else:
			out["%d_%d" % [e[1], e[2]]] = _ring1_pick(e, out)
	for n in ring2.size():
		var e: Array = ring2[n]
		out["%d_%d" % [e[1], e[2]]] = &"vulkan" if n == 0 else _weighted(e[0], RING2_WEIGHTS)
	return out

## T448: Zug fuer das Ring-1-Segment e = [Schluessel, i, j] gegen die schon vergebenen Typen in `out`.
## Der gezogene Typ gilt, wenn weder ein orthogonaler noch ein diagonaler Nachbar ihn hat; sonst der erste Typ der Gewichtungsliste (mischwald, nord,
## tropen, fels, moor), den kein orthogonaler Nachbar hat (Diagonalen sind nur Wunsch). So bleibt mischwald haeufigster und moor seltenster Typ.
static func _ring1_pick(e: Array, out: Dictionary) -> StringName:
	var drawn := _weighted(e[0], RING1_WEIGHTS)
	var orth: Array = []
	var diag: Array = []
	for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
		orth.append(out.get("%d_%d" % [e[1] + d[0], e[2] + d[1]], &""))
	for d in [[1, 1], [1, -1], [-1, 1], [-1, -1]]:
		diag.append(out.get("%d_%d" % [e[1] + d[0], e[2] + d[1]], &""))
	if not orth.has(drawn) and not diag.has(drawn):
		return drawn
	for w: Array in RING1_WEIGHTS:
		if not orth.has(w[0]):
			return w[0]
	return drawn

## Typ des Segments (i, j); `islands` = Versionsschluessel der Welt ("" = alte Welt -> heimat).
static func type_of(base: int, i: int, j: int, islands: String) -> StringName:
	if (islands != VERSION and islands != LEGACY) or maxi(absi(i), absi(j)) > Segments.MAX_IJ:
		return &"heimat"
	return all_types(base, islands).get("%d_%d" % [i, j], &"heimat")

static func display_name(t: StringName) -> String:
	return NAMES.get(t, "Insel")
