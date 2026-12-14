extends RefCounted
## T419: gezaehmte Nutztiere im Register. Jedes Tier ist ein Datensatz: Art (k), Besitzer (own), Revier (home_x/home_z, pen), Zeit der letzten Fortschreibung (last, Spielstunden),
## angesammelter Ertrag (acc, Bruchteil) und gesammelter Ertrag (stock, ganze Stuecke), Futter (fed_h: Stunden, die die letzte Mahlzeit noch reicht) und Hunger (starve_h: Stunden ohne
## Futter). Hub-autoritativ (T422): im Koop bucht der Hub Ertrag und Futter, solo schreibt der Client selbst (who = &"solo").
## Wilde Tiere stehen NICHT im Register (sie entstehen aus dem Seed); erst das Zaehmen legt den Datensatz an. Gespeichert wird alles (kein sparse): ein gezaehmtes Tier
## kommt mit Ort und Zustand zurueck.
static func spec() -> Dictionary:
	return {"kind": &"tame_animal", "defaults": {"k": &"", "own": "", "x": 0.0, "z": 0.0, "home_x": 0.0, "home_z": 0.0, "pen": "", "last": 0.0, "acc": 0.0, "stock": 0, "fed_h": 0.0, "starve_h": 0.0, "born": 0.0, "key": ""},
		"owner": "hub", "persist": true}
