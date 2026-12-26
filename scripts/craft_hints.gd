class_name CraftHints
extends RefCounted

## T369/T386: "Fehlt: ..." sagt, woher das Fehlende kommt. Hergestelltes (alles, was ein Rezept in WaterSkin.RECIPES hat) nennt die Stelle und die
## Zutaten, bei fehlender Vorstufe die ganze Kette. T544: je Stoff hoechstens zwei Zeilen, die zweite beginnt mit "Quelle: ":
## "Topf 1" / "Quelle: Verarbeiten (Tab) - formen aus Lehm 2 (Wasser 2 + Stein 2) + Stein 1".
## Saisonales nennt Jahreszeiten, die laufende (wenn es gerade nichts gibt) und den Fundort. Alles andere bleibt "Name Zahl".
const VERBS := {&"leather": "gerben", &"clay": "anruehren", &"retted_flax": "roesten", &"gunpowder": "mischen", &"pot": "formen", &"fishnet": "knuepfen", &"rope": "drehen"}
const SOURCES := {
	&"mushroom": "Buesche (jeder 6.)",
	&"resin": "Baeume",
	&"honey": "Bienenkorb (0,25/Std., max. 3)",
	&"ice": "Felsen hoch oben",
}

## T320: ortsgebundene Stoffe: wo man sie findet.
const PLACES := {&"rosemary": "in Blumenflaechen im Sommer", &"thyme": "in Blumenflaechen im Sommer", &"sage": "in Blumenflaechen im Herbst, im Winter ueber 120 m",
	&"mugwort": "in Blumenflaechen im Herbst", &"bamboo": "nur auf Tropeninseln", &"frost_crystal": "nur auf Nordinseln an Felsen ueber 80 m",
	&"peat": "nur auf Moorinseln am Seeufer", &"obsidian": "nur auf der Vulkaninsel nahe dem Gipfel"}

static var season_day := -1.0   ## laufender Jahrestag (die Welt setzt ihn); < 0 = unbekannt

static func recipe_for(m: StringName) -> Dictionary:
	for r: Dictionary in WaterSkin.RECIPES:
		if (r["out"] as Dictionary).has(m):
			return r
	return {}

static func _name(m: StringName) -> String:
	return str(GameUi.MAT_NAMES.get(m, str(m)))

## Zusatz hinter "Name Zahl" ("" = keiner).
static func suffix(m: StringName, inv: Inventory) -> String:
	if Seasons.is_seasonal(m):
		var note := Seasons.season_note(m).replace(" und ", "/")
		if season_day >= 0.0 and not Seasons.available(m, season_day):
			note = "%s, gerade %s)" % [note.trim_suffix(")"), Seasons.season_name(season_day)]
		return "%s\nQuelle: %s" % [note, SOURCES[m]] if SOURCES.has(m) else note
	if PLACES.has(m):
		return " (%s)" % PLACES[m]
	var r := recipe_for(m)
	if r.is_empty():
		return ""
	var cost: Dictionary = r["cost"]
	var deeper := false   # fehlt eine Vorstufe, die selbst hergestellt werden muss?
	for c: StringName in cost:
		if not recipe_for(c).is_empty() and (inv == null or inv.count(c) < int(cost[c])):
			deeper = true
	var how := "Feuer mit Topf - kochen" if m == &"stew" else "Feuer (Tab, Verarbeiten) - räuchern" if m == &"smoked_fish" else "Verarbeiten (Tab) - %s" % VERBS.get(m, "herstellen")
	var parts: Array[String] = []
	for c: StringName in cost:
		var p := "%s %d" % [_name(c), int(cost[c])]
		var sub := recipe_for(c)
		if deeper and not sub.is_empty() and (inv == null or inv.count(c) < int(cost[c])):
			var inner: Array[String] = []
			for s: StringName in sub["cost"]:
				inner.append("%s %d" % [_name(s), int(sub["cost"][s])])
			p += " (%s)" % " + ".join(inner)
		parts.append(p)
	return "\nQuelle: %s aus %s" % [how, " + ".join(parts)]

## Text hinter "Fehlt: " fuer {Material: fehlende Menge}. Ohne Hinweise wie bisher "A 1, B 2" in der gegebenen Reihenfolge; mit Hinweisen
## ein Eintrag (ein oder zwei Zeilen) je Stoff, nach Namen sortiert.
static func text(miss: Dictionary, inv: Inventory) -> String:
	var parts: Array[String] = []
	var any := false
	for m: StringName in miss:
		var s := suffix(m, inv)
		any = any or s != ""
		parts.append("%s %d%s" % [_name(m), int(miss[m]), s])
	if not any:
		return ", ".join(parts)
	parts.sort()
	return "\n".join(parts)

## T544: Begruendung in Eintraege von hoechstens zwei Zeilen teilen (eine "Quelle:"-Zeile gehoert zum Stoff davor).
static func entries(reason: String) -> Array[String]:
	var out: Array[String] = []
	for l in reason.split("\n"):
		if l.begins_with("Quelle: ") and not out.is_empty():
			out[-1] += "\n" + l
		else:
			out.append(l)
	return out
