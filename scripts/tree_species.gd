class_name TreeSpecies
extends RefCounted

## T302/T303: Baumarten je Inseltyp (docs/plan-zukunft.md 4, Tabelle 3.1). Jede Art ist eine eigene "Variante" der Holzknoten
## (eigenes MultiMesh je Kachel), daher Kollision, Ertrag und Laub je Art. Alte Welten (gen ohne "islands") behalten genau die zwei
## Fichten-Varianten von vorher (Vegetation.variant_at, 50/50).
##   r      Stammradius bei Massstab 1 (Kollision), wood/extra  Ertrag je Ernte, leaf  Laubart fuer den Jahreslauf (T304, 0 = immergruen),
##   shore  nur bis so viele Meter ueber dem Wasser (0 = ueberall, -1 = nur im Flachwasser, siehe MANGROVE_DEPTH)
enum { FICHTE, TANNE, EICHE, BIRKE, BUCHE, KIEFER, WEIDE, PALME, MANGROVE, BAMBUS, FARN, TOTBAUM }
const ALL := [
	{"id": &"fichte", "name": "Fichte", "r": 0.35, "wood": 3, "extra": {}, "leaf": 0, "shore": 0.0},
	{"id": &"tanne", "name": "Tanne", "r": 0.35, "wood": 3, "extra": {}, "leaf": 0, "shore": 0.0},
	{"id": &"eiche", "name": "Eiche", "r": 0.45, "wood": 4, "extra": {}, "leaf": 2, "shore": 0.0},
	{"id": &"birke", "name": "Birke", "r": 0.22, "wood": 2, "extra": {&"fiber": 1}, "leaf": 1, "shore": 0.0},
	{"id": &"buche", "name": "Buche", "r": 0.38, "wood": 3, "extra": {}, "leaf": 3, "shore": 0.0},
	{"id": &"kiefer", "name": "Kiefer", "r": 0.30, "wood": 3, "extra": {}, "leaf": 0, "shore": 0.0},
	{"id": &"weide", "name": "Weide", "r": 0.35, "wood": 2, "extra": {&"fiber": 2}, "leaf": 1, "shore": 4.0},
	{"id": &"palme", "name": "Palme", "r": 0.25, "wood": 2, "extra": {&"coconut": 1}, "leaf": 0, "shore": 0.0},
	{"id": &"mangrove", "name": "Mangrove", "r": 0.30, "wood": 2, "extra": {}, "leaf": 0, "shore": -1.0},
	{"id": &"bambus", "name": "Bambus", "r": 0.60, "wood": 0, "extra": {&"bamboo": 3}, "leaf": 0, "shore": 0.0},
	{"id": &"farn", "name": "Baumfarn", "r": 0.0, "wood": 0, "extra": {&"fiber": 2}, "leaf": 0, "shore": 0.0},
	{"id": &"totbaum", "name": "Totbaum", "r": 0.30, "wood": 2, "extra": {}, "leaf": 0, "shore": 0.0},
]
const MANGROVE_DEPTH := 0.5   ## T303: Mangroven stehen im Wasser 0..0,5 m tief, und dort nur sie
const PINE_RESIN_EVERY := 3   ## Kiefer: jede dritte Ernte am selben Baum gibt 1 Harz

## Anteile je Inseltyp (Summe 100) und Dichte (Anteil der Baumstandorte, die bleiben).
const MIX := {
	&"heimat": {"w": {FICHTE: 30, TANNE: 30, EICHE: 25, BIRKE: 15}, "density": 1.0},
	&"mischwald": {"w": {EICHE: 40, BUCHE: 30, BIRKE: 15, FICHTE: 15}, "density": 1.0},
	&"nord": {"w": {FICHTE: 25, TANNE: 25, KIEFER: 30, BIRKE: 20}, "density": 1.0},
	&"tropen": {"w": {PALME: 55, FARN: 25, MANGROVE: 10, BAMBUS: 10}, "density": 1.0},
	&"fels": {"w": {KIEFER: 60, FICHTE: 40}, "density": 0.4},
	&"moor": {"w": {BIRKE: 40, WEIDE: 30, TOTBAUM: 30}, "density": 1.0},
	&"vulkan": {"w": {TOTBAUM: 70, KIEFER: 30}, "density": 0.25},
}

static func count() -> int:
	return ALL.size()

static func info(v: int) -> Dictionary:
	return ALL[clampi(v, 0, ALL.size() - 1)]

static func has_species(t: StringName, v: int) -> bool:
	return ((MIX.get(t, MIX[&"heimat"]) as Dictionary)["w"] as Dictionary).has(v)

static func density(t: StringName) -> float:
	return float((MIX.get(t, MIX[&"heimat"]) as Dictionary)["density"])

## Art fuer den Zufallswert u (0..1) auf Inseltyp t; `above_water` = Hoehe ueber dem Wasser (Ufer-Arten nur dort, sonst die naechste Art).
static func pick(t: StringName, u: float, above_water: float) -> int:
	var w: Dictionary = (MIX.get(t, MIX[&"heimat"]) as Dictionary)["w"]
	if above_water <= 0.0 and w.has(MANGROVE):
		return MANGROVE   # T303: im Flachwasser stehen nur Mangroven
	var allowed := {}
	var total := 0
	for v: int in w:
		var sh: float = ALL[v]["shore"]
		if sh < 0.0:
			continue   # Wasser-Art (Mangrove): an Land nie
		if sh == 0.0 or above_water <= sh:
			allowed[v] = int(w[v])
			total += int(w[v])
	if total == 0:
		return FICHTE
	var r := u * float(total)
	var last := FICHTE
	for v: int in allowed:
		last = v
		if r < float(allowed[v]):
			return v
		r -= float(allowed[v])
	return last
