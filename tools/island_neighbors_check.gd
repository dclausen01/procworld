extends SceneTree

## T448: Inseltypen types2 - Nachbarinseln abwechslungsreich. Rein rechnerisch (kein Bild), 200 Seeds x alle Ring-1-Segmente.
## Aufruf ueber tools/island_neighbors_check.sh (schreibt zusaetzlich die Typen aller Seeds nach $OUT; island_neighbors_check.py vergleicht sie mit dem Hub).
## Gegenprobe: am Stand vor T448 (VERSION types1) sind die Regeln verletzt; die Pruefung liest die Version ueber get_script_constant_map(), damit sie dort FAIL statt Parse-Fehler liefert.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

const RING1 := ["1_0", "1_1", "0_1", "-1_1", "-1_0", "-1_-1", "0_-1", "1_-1"]   # im Kreis: aufeinanderfolgende teilen eine Kante
const ORTH := [[1, 0], [-1, 0], [0, 1], [0, -1]]
const DIAG := [[1, 1], [1, -1], [-1, 1], [-1, -1]]

static func seeds() -> Array:
	var out: Array = [1, 42, 1337, 987654321]
	for n in range(1, 197):
		out.append((n * 2654435761 + 17) % 2147483647)
	return out

## Verstoesse einer Welt: [Zahl verschiedener Typen im Ring 1, orthogonale gleiche Paare, diagonale gleiche Paare]
static func ring_stats(t: Dictionary) -> Array:
	var kinds := {}
	for k in RING1:
		kinds[t[k]] = true
	var orth := 0
	var diag := 0
	for k in RING1:
		var ij := (k as String).split("_")
		var i := int(ij[0])
		var j := int(ij[1])
		for d in ORTH:
			var o := "%d_%d" % [i + d[0], j + d[1]]
			if t.has(o) and RING1.has(o) and t[o] == t[k] and k < o:
				orth += 1
		for d in DIAG:
			var o := "%d_%d" % [i + d[0], j + d[1]]
			if t.has(o) and RING1.has(o) and t[o] == t[k] and k < o:
				diag += 1
	return [kinds.size(), orth, diag]

func _initialize() -> void:
	var sc = load("res://scripts/island_types.gd")
	var consts: Dictionary = sc.get_script_constant_map()
	var ver := str(consts.get("VERSION", ""))
	print("INFO Version im Quelltext: %s" % ver)
	var all := {}
	var few := 0
	var orth_bad := 0
	var diag_bad := 0
	var fixed_bad := 0
	var volc_bad := 0
	var home_bad := 0
	var counts := {}
	var n_ring := 0
	for s in seeds():
		var t: Dictionary = sc.all_types(s)
		all[str(s)] = t
		var st := ring_stats(t)
		if st[0] < 4:
			few += 1
		if st[1] > 0:
			orth_bad += 1
		if st[2] > 0:
			diag_bad += 1
		if t["1_0"] != &"mischwald":
			fixed_bad += 1
		var volc := 0
		var homes := 0
		for k in t:
			if t[k] == &"vulkan":
				volc += 1
				if maxi(absi(int(k.split("_")[0])), absi(int(k.split("_")[1]))) != 2:
					volc_bad += 1
			if t[k] == &"heimat":
				homes += 1
				if k != "0_0":
					home_bad += 1
		if volc != 1:
			volc_bad += 1
		if t["0_0"] != &"heimat" or homes != 1:
			home_bad += 1
		for k in RING1:
			counts[t[k]] = int(counts.get(t[k], 0)) + 1
			n_ring += 1
	print("METRIC Seeds %d, Ring-1-Segmente %d, Haeufigkeit: %s" % [all.size(), n_ring, str(counts)])
	check("%d Seeds: in jedem Ring 1 mindestens 4 verschiedene Typen (Seeds mit weniger: %d)" % [all.size(), few], all.size() == 200 and few == 0)
	check("kein orthogonales Nachbarpaar gleichen Typs im Ring 1 (Seeds mit Paar: %d)" % orth_bad, orth_bad == 0)
	print("METRIC Seeds mit diagonalem Paar gleichen Typs (Wunsch, keine Bedingung): %d von %d" % [diag_bad, all.size()])
	check("(1, 0) ist immer mischwald (Verstoesse %d)" % fixed_bad, fixed_bad == 0)
	check("heimat nur auf (0, 0) (Verstoesse %d)" % home_bad, home_bad == 0)
	check("genau eine Vulkaninsel je Welt, nur in Ring 2 (Verstoesse %d)" % volc_bad, volc_bad == 0)
	var top := ""
	var low := ""
	var hi := -1
	var lo := 1 << 30
	for k in counts:
		if int(counts[k]) > hi:
			hi = int(counts[k])
			top = str(k)
		if int(counts[k]) < lo:
			lo = int(counts[k])
			low = str(k)
	check("Gewichtung nicht gekippt: haeufigster Typ mischwald (%s), seltenster moor (%s)" % [top, low], top == "mischwald" and low == "moor")
	var shares := {}
	for k in [&"mischwald", &"nord", &"tropen", &"fels", &"moor"]:
		shares[k] = 100.0 * float(int(counts.get(k, 0))) / float(n_ring)
	print("METRIC Anteile im Ring 1 in %%: %s" % str(shares))
	# Baender: Erwartung = feste Plaetze (mischwald (1,0), nord/tropen/fels je 1 von 8 = 12,5 %) plus 4 gezogene Plaetze (50 %) nach 40/20/20/10/10, +-10 Prozentpunkte
	var exp := {&"mischwald": 12.5 + 50.0 * 0.4, &"nord": 12.5 + 50.0 * 0.2, &"tropen": 12.5 + 50.0 * 0.2, &"fels": 12.5 + 50.0 * 0.1, &"moor": 50.0 * 0.1}
	var band_ok := true
	var band_txt := ""
	for k in exp:
		var d := absf(float(shares[k]) - float(exp[k]))
		band_txt += "%s %.1f/%.1f  " % [k, shares[k], exp[k]]
		if d > 10.0 or float(shares[k]) <= 0.0:
			band_ok = false
	check("Anteile je Typ in den Baendern (+-10 Prozentpunkte um die Erwartung, kein Typ auf 0 %%): %s" % band_txt, band_ok)
	# Ring 2 unveraendert: gleiche Typen wie types1 (Ring 2 haengt nicht von Ring 1 ab)
	var ring2_same := true
	var legacy_ok := consts.has("LEGACY")
	if legacy_ok:
		for s in seeds():
			var t1: Dictionary = sc.all_types(s, consts["LEGACY"])
			var t2: Dictionary = all[str(s)]
			for k in t1:
				var r := maxi(absi(int(k.split("_")[0])), absi(int(k.split("_")[1])))
				if r != 1 and t1[k] != t2[k]:
					ring2_same = false
	check("Ring 2 gegenueber types1 unveraendert (200 Seeds)", legacy_ok and ring2_same)
	# alte Welten: types1 gegen den eingefrorenen Stand vor T448 (tools/data/island_types1_snapshot.json)
	var snap = JSON.parse_string(FileAccess.get_file_as_string("res://tools/data/island_types1_snapshot.json"))
	var snap_bad := 0
	var snap_n := 0
	for sk in snap["seeds"]:
		for k in snap["seeds"][sk]:
			var ij := (k as String).split("_")
			var got := str(sc.type_of(int(sk), int(ij[0]), int(ij[1]), "types1"))
			snap_n += 1
			if got != str(snap["seeds"][sk][k]):
				snap_bad += 1
	check("types1-Welten unveraendert: %d Segmente aus %d Seeds gleich dem Stand vor T448 (Abweichungen %d)" % [snap_n, snap["seeds"].size(), snap_bad], snap_bad == 0 and snap_n == 25 * 30)
	check("Welt ohne islands-Feld bleibt ueberall heimat", str(sc.type_of(1337, 1, 1, "")) == "heimat" and str(sc.type_of(1337, 2, 0, "")) == "heimat")
	check("neue Welt (WorldConfig) bekommt die Version %s" % ver, WorldConfig.new().islands == ver)
	# Gegenprobe im Lauf: wie viele Seeds verletzt types1 die Regel (Zahl fuer die Abnahme)
	if legacy_ok:
		var viol := 0
		for s in seeds():
			var st := ring_stats(sc.all_types(s, consts["LEGACY"]))
			if st[0] < 4 or st[1] > 0:
				viol += 1
		check("Gegenprobe types1: mindestens 20 von 200 Seeds verletzen die Regel (%d)" % viol, viol >= 20)
	var out := OS.get_environment("OUT")
	if out != "":
		var f := FileAccess.open(out, FileAccess.WRITE)
		f.store_string(JSON.stringify(all))
		f.close()
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
