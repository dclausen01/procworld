class_name LivestockTable
extends RefCounted

## T419: Nutztiere als Datenzeilen (Muster T425). EINE Wahrheit je Art; eine neue Art ist eine Zeile hier, kein Code.
## Kein Schlachten (Entscheidung Dennis, 12.12.2026): Zucht gibt ausschliesslich Ei, Milch und Wolle - kein Fleisch, kein Fell. Fleisch und Fell kommen nur aus der Jagd.
##
## Felder:
##   name       Anzeigename
##   inseln     Heimat-Inseltypen (IslandTypes) - nur dort laufen wilde Tiere dieser Art herum
##   gruppe     [min, max] Tiere je Fundstelle
##   groesse    Koerperhoehe (m); farbe: Hauptfarbe
##   tempo      Gehen (m/s) im Revier, folgen: Tempo beim Folgen (m/s)
##   ertrag     {item, je_tag (Stueck je Spieltag), max (im Tier gesammelt), winter (Faktor), regen (Faktor), verb (Text am Tier)}
##   futter     1 Korn je FUTTER_TAGE Spieltage aus dem Trog; ohne Futter nach HUNGER_TAGE Spieltagen kein Ertrag mehr (Mager, kein Tod)
const FOLLOW_M := 12.0        ## folgt bis zu diesem Abstand zum Spieler (nach Korn aus der Hand)
const FOLLOW_S := 180.0       ## so lange laeuft ein angefuettertes Tier mit (Echtsekunden), dann verliert es das Interesse
const FUTTER_TAGE := 2.0      ## 1 Korn je 2 Spieltage und Tier
const HUNGER_TAGE := 4.0      ## so lange ohne Futter, dann kein Ertrag mehr
const TROUGH_CAP := 8         ## so viel Korn fasst ein Trog
const SPIELTAG_H := 24.0      ## Spieltag = 24 Spielstunden = 60 min (T-Entscheidung: Tageslaenge 60 min)
const MAGER := 0.72           ## Breite des Tiers bei Hunger (1 = satt); sichtbar duenner

const ROWS := {
	&"hen": {
		"name": "Huhn", "inseln": [&"heimat", &"mischwald"], "gruppe": [2, 3], "groesse": 0.42, "farbe": Color(0.93, 0.90, 0.82),
		"tempo": 0.8, "folgen": 2.4,
		"ertrag": {"item": &"egg", "je_tag": 1.0, "max": 3, "winter": 0.5, "regen": 0.75, "verb": "Ei nehmen"},
	},
	&"goat": {
		"name": "Ziege", "inseln": [&"fels", &"nord"], "gruppe": [1, 2], "groesse": 0.85, "farbe": Color(0.62, 0.52, 0.40),
		"tempo": 0.9, "folgen": 2.6,
		"ertrag": {"item": &"milk", "je_tag": 1.0, "max": 3, "winter": 0.75, "regen": 0.75, "verb": "melken"},
	},
	&"sheep": {
		"name": "Schaf", "inseln": [&"nord", &"moor"], "gruppe": [2, 3], "groesse": 0.9, "farbe": Color(0.93, 0.92, 0.88),
		"tempo": 0.7, "folgen": 2.4,
		"ertrag": {"item": &"wool", "je_tag": 1.0, "max": 3, "winter": 0.5, "regen": 1.0, "verb": "scheren"},
	},
}

static func kinds() -> Array:
	return ROWS.keys()

static func row(k: StringName) -> Dictionary:
	return ROWS.get(k, {})

## Arten, die auf diesem Inseltyp heimisch sind.
static func at_isle(isle: StringName) -> Array:
	var out := []
	for k in ROWS:
		if (ROWS[k]["inseln"] as Array).has(isle):
			out.append(k)
	return out

## Ertragsfaktor je Spielstunde-Rate: Jahreszeit (0 Fruehling .. 3 Winter) und Regen (true/false).
static func yield_factor(k: StringName, season: int, rain: bool) -> float:
	var e: Dictionary = ROWS[k]["ertrag"]
	var f := 1.0
	if season == 3:
		f *= float(e["winter"])
	if rain:
		f *= float(e["regen"])
	return f
