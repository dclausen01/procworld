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
##   support   Auflage: &"none" (Standard), &"ground_or_stack" (Erdboden oder
##             Boden/Wand darunter), &"stack" (nur Boden/Wand darunter)
##   replaces  optional: Liste von Rezept-IDs; das Modul wird nur auf ein vorhandenes
##             Modul dieser Art gesetzt und tauscht es aus (Tür ersetzt Wand)
##   stack     auf dem Oberrand dieses Moduls dürfen weitere gesetzt werden
const ALL := [
	{
		"id": &"floor", "name": "Boden", "place": &"floor", "shape": &"box", "stack": true,
		"cost": {&"wood": 4}, "unlock": {}, "color": Color(0.55, 0.40, 0.24),
		"boxes": [{"c": Vector3(0, 0.125, 0), "s": Vector3(4, 0.25, 4)}],
	},
	{
		"id": &"wall", "name": "Wand", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack",
		"cost": {&"wood": 3}, "unlock": {}, "color": Color(0.62, 0.46, 0.28),
		"boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(4, 3, 0.25)}],
	},
	{
		"id": &"door", "name": "Tuer-Rahmen", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack", "replaces": [&"wall"],
		"cost": {&"wood": 3, &"fiber": 1}, "unlock": {}, "color": Color(0.50, 0.36, 0.20),
		"boxes": [
			{"c": Vector3(-1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(0, 2.5, 0), "s": Vector3(3, 1, 0.25)},
		],
	},
	{
		"id": &"roof", "name": "Dachschraege", "place": &"floor", "shape": &"slope", "stack": false, "support": &"stack",
		"cost": {&"wood": 2, &"fiber": 2}, "unlock": {}, "color": Color(0.45, 0.22, 0.16),
		"boxes": [{"c": Vector3(0, 0.75, 0), "s": Vector3(4, 1.5, 4)}],
	},
	{
		# T38: Tuerblatt in einem Tuer-Rahmen (ersetzt ihn). Rahmen = `boxes`, beweglicher Fluegel = `leaf`:
		# Angel (lokal), Kollisionsbox geschlossen/offen, Oeffnungswinkel um Y. Stufe 0 (`unlock` leer = immer frei).
		"id": &"doorleaf", "name": "Tuerblatt", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack", "replaces": [&"door"],
		"needs": "einen Tuer-Rahmen",
		"cost": {&"wood": 5, &"fiber": 1}, "unlock": {}, "color": Color(0.50, 0.36, 0.20),
		"boxes": [
			{"c": Vector3(-1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(0, 2.5, 0), "s": Vector3(3, 1, 0.25)},
		],
		"leaf": {
			"hinge": Vector3(-1.5, 0, 0), "angle": -PI * 0.5, "color": Color(0.40, 0.26, 0.13),
			"closed": {"c": Vector3(0, 1.0, 0), "s": Vector3(3.0, 2.0, 0.1)},
			"open": {"c": Vector3(-1.5, 1.0, 1.5), "s": Vector3(0.1, 2.0, 3.0)},
		},
	},
]

## Zusätzliche Rezepte zur Laufzeit (Tech-Tree, Mods, Tests): kommen in dieselbe
## Liste wie ALL und sind sofort baubar, der Bau-Code bleibt unverändert.
static var extra: Array[Dictionary] = []

static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in ALL:
		out.append(r)
	out.append_array(extra)
	return out

static func register(r: Dictionary) -> bool:
	if not valid(r) or not find(r["id"]).is_empty():
		return false
	extra.append(r)
	return true

## Pflichtfelder und Plausibilität eines Rezepts.
static func valid(r: Dictionary) -> bool:
	for key in ["id", "name", "place", "shape", "stack", "cost", "unlock", "color", "boxes"]:
		if not r.has(key):
			return false
	if r["place"] != &"floor" and r["place"] != &"wall":
		return false
	if (r["boxes"] as Array).is_empty() or (r["cost"] as Dictionary).is_empty():
		return false
	for m: StringName in r["cost"]:
		if int(r["cost"][m]) <= 0:
			return false
	return true

static func has_leaf(r: Dictionary) -> bool:
	return r.has("leaf")

static func find(id: StringName) -> Dictionary:
	for r: Dictionary in list():
		if r["id"] == id:
			return r
	return {}

## Höhe des Moduls (Oberkante der Quader über dem Fußpunkt).
static func height(r: Dictionary) -> float:
	var top := 0.0
	for b: Dictionary in r["boxes"]:
		top = maxf(top, b["c"].y + b["s"].y * 0.5)
	return top

## Begehbar: flache Flächenmodule (Böden). Wände, Dächer usw. sind Hindernisse.
static func walkable(r: Dictionary) -> bool:
	return r["place"] == &"floor" and r["shape"] == &"box"
