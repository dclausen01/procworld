class_name SaveMigration
extends RefCounted

## T423: EIN Ort fuer die Versionen des Spielstands. Jede neue Feldgruppe bekommt hier ihre Zeile, nicht verstreut in den Systemen.
## `version` (im Spielstand: Schluessel "version", die Zahl, die das Ticket save_version nennt) zaehlt die Formate des Spielstands (heute CURRENT);
## `gen_version` zaehlt die Fassungen der Weltserzeugung (Gelaende), getrennt davon. MIGRATIONS: Version v -> v + 1, Name der Funktion (keine Lambdas im statischen Speicher).
## Regel: eine Migration FUELLT nur, was ein altes Format nicht kennt, mit dem Wert, den das Spiel bei fehlendem Feld ohnehin annimmt - sie erfindet nichts.

const CURRENT := 4
## Fassungen der Weltserzeugung: 1 Gratstaerke (T77), 2 Gipfelrundung (T103), 3 Inseltypen (T300), 4 Fluesse (T380), 5 Welt-Fassung 2 (T426), 6 Inselformen (T547). Neue Erzeugungsschluessel erhoehen die Zahl.
const GEN_VERSION := 6
const GEN_KEYS := ["ridge_soft", "peak_round", "islands", "rivers", "world2", "shapes"]
const MIGRATIONS := {0: &"m0_1", 1: &"m1_2", 2: &"m2_3", 3: &"m3_4"}

## Zieht einen Spielstand von Version `from` auf CURRENT hoch.
static func run(d: Dictionary, from: int) -> Dictionary:
	var sc: GDScript = load("res://scripts/save_migration.gd")
	for v in range(maxi(from, 0), CURRENT):
		d = sc.call(MIGRATIONS[v], d)
	return d

## Welche Erzeugungsfassung hat dieses `gen` (je vorhandenem Schluessel eine Stufe)?
static func gen_version_of(gen: Dictionary) -> int:
	var n := 0
	for k in GEN_KEYS:
		if gen.has(k):
			n += 1
	return n

## v0 (vor Einfuehrung der Versionsnummer, nur im Test): "time" statt "hour".
static func m0_1(d: Dictionary) -> Dictionary:
	if d.has("time") and not d.has("hour"):
		d["hour"] = d["time"]
		d.erase("time")
	d["version"] = 1
	return d

## v1 -> v2 (T33): POI-, Fundstueck- und Quest-Zustand fehlen; leer = nichts gefunden, Quest beginnt neu.
static func m1_2(d: Dictionary) -> Dictionary:
	if not d.has("poi"):
		d["poi"] = {"discovered": []}
	if not d.has("funde"):
		d["funde"] = []
	if not d.has("quest"):
		d["quest"] = {}
	d["version"] = 2
	return d

## v2 -> v3 (T174 Etappe 3): alter Stand = Heimatsegment 0_0, Felder oben bleiben, wie sie sind.
static func m2_3(d: Dictionary) -> Dictionary:
	d["segment"] = [0, 0]
	d["segments"] = {"0_0": {"seed": d.get("seed", 0), "heimat": true}}
	d["version"] = 3
	return d

## v3 -> v4 (T423): Felder, die seit v3 dazukamen, ohne dass ein Altstand sie hat. Standardwerte = das, was das Spiel bei fehlendem Feld annimmt.
## NICHT gefuellt (Fehlen ist selbst eine Aussage): gegner_alt (T358: fehlt = alle bekannten Segmente alt), satt, heal, ponies, gathering.regrow_keys.
static func m3_4(d: Dictionary) -> Dictionary:
	var defaults := {
		"day": 0, "snow_cover": 0.0, "map": "", "carried_boat": -1, "boats": [], "riding": -1, "spawn_bed": -1,
		"hand": {"owned": [], "current": ""}, "boat_sails": [], "announced": [], "waystone": {}, "wildkorn": {}, "wissen": [], "objekte": [],
	}
	for k in defaults:
		if not d.has(k):
			d[k] = defaults[k].duplicate(true) if defaults[k] is Array or defaults[k] is Dictionary else defaults[k]
	# T421: der alte Schluessel "orte" (genommene Vorraete) wandert in das Register-Format "objekte"
	if d.has("orte"):
		var o: Dictionary = d["orte"]
		var list: Array = d["objekte"]
		for k in o.get("got", []):
			list.append({"id": "place:%s" % str(k), "kind": "place", "seg": str(k).get_slice(":", 0), "pos": [0, 0, 0], "state": {"got": true}, "owner": "client"})
		var rg: Dictionary = o.get("regrow", {})
		for k in rg:
			list.append({"id": "place:%s" % str(k), "kind": "place", "seg": str(k).get_slice(":", 0), "pos": [0, 0, 0], "state": {"regrow": float(rg[k])}, "owner": "client"})
		d.erase("orte")
	if not d.has("gen_version"):
		d["gen_version"] = gen_version_of(d.get("gen", {}) if d.get("gen") is Dictionary else {})
	d["version"] = 4
	return d
