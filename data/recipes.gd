class_name Recipes
extends RefCounted

## Bau-Rezepte als reine Daten (docs/building.md). Der Bau-Code kennt keine
## einzelnen Module, nur diese Felder; ein weiteres Rezept hier ist sofort baubar.
##   id        Kennung
##   name      Anzeigename
##   place     Platzierungsart: &"floor" (Fläche, flächig angrenzend) oder
##             &"wall" (Kante eines Bodens / Rasterkante)
##   cost      Material -> Menge
##   unlock    Freischaltbedingungen (v1 leer = immer frei; Tech-Tree hängt hier an)
##   boxes     lokale Quader {c: Mitte, s: Maße}; lokal X = Breite, Z = Tiefe,
##             Fußpunkt-Mitte = Ursprung. Daraus entstehen Mesh und Kollision.
##   shape     &"box" oder &"slope" (Dachschräge, Mesh als Keil)
##   stack     auf dem Oberrand dieses Moduls dürfen weitere gesetzt werden
const ALL := [
	{
		"id": &"floor", "name": "Boden", "place": &"floor", "shape": &"box", "stack": true,
		"cost": {&"wood": 4}, "unlock": {}, "color": Color(0.55, 0.40, 0.24),
		"boxes": [{"c": Vector3(0, 0.125, 0), "s": Vector3(4, 0.25, 4)}],
	},
	{
		"id": &"wall", "name": "Wand", "place": &"wall", "shape": &"box", "stack": true,
		"cost": {&"wood": 3}, "unlock": {}, "color": Color(0.62, 0.46, 0.28),
		"boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(4, 3, 0.25)}],
	},
	{
		"id": &"door", "name": "Tuer-Rahmen", "place": &"wall", "shape": &"box", "stack": true,
		"cost": {&"wood": 3, &"fiber": 1}, "unlock": {}, "color": Color(0.50, 0.36, 0.20),
		"boxes": [
			{"c": Vector3(-1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(0, 2.5, 0), "s": Vector3(3, 1, 0.25)},
		],
	},
	{
		"id": &"roof", "name": "Dachschraege", "place": &"floor", "shape": &"slope", "stack": false,
		"cost": {&"wood": 2, &"fiber": 2}, "unlock": {}, "color": Color(0.45, 0.22, 0.16),
		"boxes": [{"c": Vector3(0, 0.75, 0), "s": Vector3(4, 1.5, 4)}],
	},
]

static func find(id: StringName) -> Dictionary:
	for r: Dictionary in ALL:
		if r["id"] == id:
			return r
	return {}

## Höhe des Moduls (Oberkante der Quader über dem Fußpunkt).
static func height(r: Dictionary) -> float:
	var top := 0.0
	for b: Dictionary in r["boxes"]:
		top = maxf(top, b["c"].y + b["s"].y * 0.5)
	return top
