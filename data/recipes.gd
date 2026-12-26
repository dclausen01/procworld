class_name Recipes
extends RefCounted

## Bau-Rezepte als reine Daten (docs/building.md). Der Bau-Code kennt keine
## einzelnen Module, nur diese Felder; ein weiteres Rezept hier ist sofort baubar.
##   id        Kennung
##   name      Anzeigename
##   place     Platzierungsart: &"floor" (Fläche, flächig angrenzend),
##             &"wall" (Kante eines Bodens / Rasterkante) oder
##             &"free" (T35: freistehend, 0,5-m-Raster, auf Gelände oder begehbarem Boden)
##   cost      Material -> Menge
##   unlock    Freischaltung (T35, docs/tech-tree.md): {"art": &"start"} immer frei, {"art": &"werkbank"} nur mit Werkbank
##             im Umkreis (Unlocks.WORKBENCH_R), {"art": &"fundstueck", "id": ...} (T36). Leeres {} gilt als start.
##             Ausgewertet in Unlocks.check; Builder.place setzt es durch, das Panel zeigt den Grund.
##   boxes     lokale Quader {c: Mitte, s: Maße}; lokal X = Breite, Z = Tiefe,
##             Fußpunkt-Mitte = Ursprung. Daraus entstehen Mesh und Kollision.
##   shape     &"box" oder &"slope" (Dachschräge, Mesh als Keil)
##   support   Auflage: &"none" (Standard), &"ground_or_stack" (Erdboden oder
##             Boden/Wand darunter), &"stack" (nur Boden/Wand darunter)
##   replaces  optional: Liste von Rezept-IDs; das Modul wird nur auf ein vorhandenes
##             Modul dieser Art gesetzt und tauscht es aus (Tür ersetzt Wand)
##   produces  optional (T45): {kind, per_hour, cap}: Bienenkorb erzeugt `kind` ueber Spielzeit
##   light     optional: {c, energy, range, color}: OmniLight, nachts an, tagsueber aus (Builder.set_daylight)
##   site      optional (T383): Standortregel (&"field", &"hill", &"river"), geprueft in Farm.site_problem
##   walk      optional (T69): begehbar wie ein Boden (Treppe), obwohl freistehend
##   vehicle   optional (T74): wird als bewegliche Einheit (Boats) abgesetzt, nicht als Modul; braucht Wasser am Ufer
##   bed       optional (T70): Schlafplatz (E): Zeit bis zum Morgen, Aufwachpunkt nach einer Ohnmacht
##   storage   optional (T69): {bonus}: erhoeht das Inventarlimit je Grundmaterial (Lagerkiste)
##   smoke     optional (T69): {c}: Rauchfahne an dieser lokalen Stelle (Kamin)
##   warms     optional (T69): {r, bonus}: waermt im Umkreis (Kamin), unter Dach voll
##   tabletop  optional (T44/45): die erste Box ist eine Tischplatte, auf der `on_table`-Module stehen koennen
##   needs     optional (T106): &"wall_below": nur auf den Oberkanten von Waenden (Decke); ohne Wand darunter wird das Setzen abgelehnt
##   elevated  optional (T106): liegt ueber einer Ebene (Decke): kein Sockel bis zum Gelaende (T82), kein Gelaendeausschnitt (T66)
##   stack     auf dem Oberrand dieses Moduls dürfen weitere gesetzt werden
const ALL := [
	{
		"id": &"floor", "cat": &"bauen", "name": "Boden", "place": &"floor", "shape": &"box", "stack": true,
		"cost": {&"wood": 4}, "unlock": {"art": &"start"}, "color": Color(0.55, 0.40, 0.24),
		"boxes": [{"c": Vector3(0, 0.125, 0), "s": Vector3(4, 0.25, 4)}],
	},
	{
		"id": &"wall", "cat": &"bauen", "name": "Wand", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack",
		"cost": {&"wood": 3}, "unlock": {"art": &"start"}, "color": Color(0.62, 0.46, 0.28),
		"boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(4, 3, 0.25)}],
	},
	{
		"id": &"door", "cat": &"bauen", "name": "Tuer-Rahmen", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack", "replaces": [&"wall", &"stonewall", &"timberwall", &"peatwall"],   # T179: auch in die Fachwerkwand
		"cost": {&"wood": 3, &"fiber": 1}, "unlock": {"art": &"start"}, "color": Color(0.50, 0.36, 0.20),
		"boxes": [
			{"c": Vector3(-1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(1.75, 1.5, 0), "s": Vector3(0.5, 3, 0.25)},
			{"c": Vector3(0, 2.5, 0), "s": Vector3(3, 1, 0.25)},
		],
	},
	{
		"id": &"roof", "cat": &"bauen", "name": "Dachschraege", "place": &"floor", "shape": &"slope", "stack": false, "support": &"stack",
		"cost": {&"wood": 2, &"fiber": 2}, "unlock": {"art": &"start"}, "color": Color(0.45, 0.22, 0.16),
		"boxes": [{"c": Vector3(0, 0.75, 0), "s": Vector3(4, 1.5, 4)}],
	},
	{
		# T38: Tuerblatt in einem Tuer-Rahmen (ersetzt ihn). Rahmen = `boxes`, beweglicher Fluegel = `leaf`:
		# Angel (lokal), Kollisionsbox geschlossen/offen, Oeffnungswinkel um Y. Stufe 0 (`unlock` leer = immer frei).
		"id": &"doorleaf", "cat": &"bauen", "name": "Tuerblatt", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack", "replaces": [&"door"],
		"needs": "einen Tuer-Rahmen",
		"cost": {&"wood": 5, &"fiber": 1}, "unlock": {"art": &"start"}, "color": Color(0.50, 0.36, 0.20),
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
	{
		# T35: Werkbank (Stufe 0: immer baubar, oeffnet die handwerkliche Stufe 1 im Umkreis)
		"id": &"workbench", "cat": &"bauen", "name": "Werkbank", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 4, &"stone": 4}, "unlock": {"art": &"start"}, "color": Color(0.46, 0.33, 0.20),
		"boxes": [
			{"c": Vector3(0, 0.85, 0), "s": Vector3(1.6, 0.12, 0.8)},
			{"c": Vector3(-0.68, 0.4, 0), "s": Vector3(0.14, 0.8, 0.7)},
			{"c": Vector3(0.68, 0.4, 0), "s": Vector3(0.14, 0.8, 0.7)},
		],
	},
	{
		# Stufe 1 (Werkbank in der Naehe): Steinboden, Steinwand, Leiter, Fackel
		"id": &"stonefloor", "cat": &"bauen", "name": "Steinboden", "place": &"floor", "shape": &"box", "stack": true,
		"cost": {&"stone": 4}, "unlock": {"art": &"werkbank"}, "color": Color(0.50, 0.50, 0.52),
		"boxes": [{"c": Vector3(0, 0.125, 0), "s": Vector3(4, 0.25, 4)}],
	},
	{
		"id": &"stonewall", "cat": &"bauen", "name": "Steinwand", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack",
		"cost": {&"stone": 4}, "unlock": {"art": &"werkbank"}, "color": Color(0.56, 0.56, 0.58),
		"boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(4, 3, 0.3)}],
	},
	{
		# T216: Leiter: zwei Holme 0,6 m breit, 3,25 m hoch (Fussboden bis Oberkante der Decke darueber, vorher 3,0 m Deko), zehn Sprossen. 2 Holz + 1 Faser.
		# `ladder`: blockt nicht (Builder.push_out ueberspringt sie), man klettert daran (PlayerController._step_ladder).
		"id": &"ladder", "cat": &"bauen", "name": "Leiter", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack", "ladder": true,
		"cost": {&"wood": 2, &"fiber": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.58, 0.42, 0.24),
		"boxes": [
			{"c": Vector3(-0.27, 1.625, 0), "s": Vector3(0.06, 3.25, 0.06)},
			{"c": Vector3(0.27, 1.625, 0), "s": Vector3(0.06, 3.25, 0.06)},
			{"c": Vector3(0, 0.30, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 0.60, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 0.90, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 1.20, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 1.50, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 1.80, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 2.10, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 2.40, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 2.70, 0), "s": Vector3(0.48, 0.04, 0.05)},
			{"c": Vector3(0, 3.00, 0), "s": Vector3(0.48, 0.04, 0.05)},
		],
	},
	{
		"id": &"torch", "cat": &"lichtquellen", "name": "Fackel", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 1, &"fiber": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.42, 0.30, 0.18),
		"wall_variant": &"walltorch",   # T56: zielt man an eine Wand, haengt die Fackel dort (Rezept `walltorch`), sonst steht sie
		"boxes": [
			{"c": Vector3(0, 0.6, 0), "s": Vector3(0.1, 1.2, 0.1)},
			{"c": Vector3(0, 1.3, 0), "s": Vector3(0.18, 0.22, 0.18), "emit": true},
		],
		"light": {"c": Vector3(0, 1.5, 0), "energy": 1.4, "range": 9.0, "color": Color(1.0, 0.72, 0.38)},
	},
	{
		# T44: Moebel (Stufe 1, Werkbank). Freistehend, Hindernis (Kollision ueber die Boxen), nicht begehbar.
		"id": &"table", "cat": &"moebel", "name": "Tisch", "place": &"free", "shape": &"box", "stack": false, "tabletop": true, "support": &"ground_or_stack",
		"cost": {&"wood": 6}, "unlock": {"art": &"werkbank"}, "color": Color(0.50, 0.36, 0.20),
		"boxes": [
			{"c": Vector3(0, 0.75, 0), "s": Vector3(1.6, 0.1, 0.9)},
			{"c": Vector3(-0.72, 0.35, -0.37), "s": Vector3(0.1, 0.7, 0.1)},
			{"c": Vector3(0.72, 0.35, -0.37), "s": Vector3(0.1, 0.7, 0.1)},
			{"c": Vector3(-0.72, 0.35, 0.37), "s": Vector3(0.1, 0.7, 0.1)},
			{"c": Vector3(0.72, 0.35, 0.37), "s": Vector3(0.1, 0.7, 0.1)},
		],
	},
	{
		# T44: Stuhl; Lehne an der lokalen -Z-Seite (drehbar wie jedes Modul: R / Mausrad)
		"id": &"chair", "cat": &"moebel", "name": "Stuhl", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 3}, "unlock": {"art": &"werkbank"}, "color": Color(0.56, 0.40, 0.23),
		"boxes": [
			{"c": Vector3(0, 0.45, 0), "s": Vector3(0.5, 0.08, 0.5)},
			{"c": Vector3(-0.2, 0.205, -0.2), "s": Vector3(0.06, 0.41, 0.06)},
			{"c": Vector3(0.2, 0.205, -0.2), "s": Vector3(0.06, 0.41, 0.06)},
			{"c": Vector3(-0.2, 0.205, 0.2), "s": Vector3(0.06, 0.41, 0.06)},
			{"c": Vector3(0.2, 0.205, 0.2), "s": Vector3(0.06, 0.41, 0.06)},
			{"c": Vector3(0, 0.78, -0.22), "s": Vector3(0.5, 0.5, 0.06)},
		],
	},
	{
		# T45: Bienenkorb. `produces`: Rohstoff, Menge je Spielstunde, Fassungsvermoegen. Sammeln mit E in der Naehe.
		"id": &"beehive", "cat": &"landwirtschaft", "name": "Bienenkorb", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 6, &"fiber": 2}, "unlock": {"art": &"werkbank"}, "color": Color(0.80, 0.62, 0.22),
		"boxes": [
			{"c": Vector3(-0.3, 0.3, 0), "s": Vector3(0.08, 0.6, 0.5)},
			{"c": Vector3(0.3, 0.3, 0), "s": Vector3(0.08, 0.6, 0.5)},
			{"c": Vector3(0, 0.8, 0), "s": Vector3(0.6, 0.5, 0.55)},
			{"c": Vector3(0, 1.1, 0), "s": Vector3(0.72, 0.1, 0.65), "color": Color(0.46, 0.30, 0.16)},
		],
		"produces": {"kind": &"wax", "per_hour": 0.25, "cap": 5},
	},
	{
		# T45: Kerze aus 1 Wachs, kleines Licht; steht auf dem Boden, dem Gelaende oder auf einem Tisch (`on_table`).
		"id": &"candle", "cat": &"lichtquellen", "name": "Kerze", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_table", "on_table": true,
		"cost": {&"wax": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.95, 0.90, 0.72),
		"boxes": [
			{"c": Vector3(0, 0.07, 0), "s": Vector3(0.08, 0.14, 0.08)},
			{"c": Vector3(0, 0.165, 0), "s": Vector3(0.04, 0.05, 0.04), "emit": true},
		],
		"light": {"c": Vector3(0, 0.25, 0), "energy": 0.5, "range": 4.0, "color": Color(1.0, 0.74, 0.42)},
	},
	{
		# T57: Fenster (Stufe 1, Werkbank). Setzt sich wie eine Wand in die Wandflaeche (4 x 3 m, gleiche Oberkante: Daecher liegen auf).
		# Rahmen (Holz) und durchsichtige Scheibe (`glass`); alle Boxen blockieren den Spieler, die Scheibe laesst den Blick frei.
		# `seals`: deckt Regen/Schnee wie ein Dach (Abdeckungskarte, T53).
		"id": &"window", "cat": &"bauen", "name": "Fenster", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack", "seals": true, "replaces": [&"wall", &"stonewall", &"timberwall", &"towerwall", &"peatwall"],
		"needs": "eine Wand",   # T75: setzt sich wie der Tuer-Rahmen in eine bestehende Wand und ersetzt sie. T194: auch Fachwerk- und Turmwand, Rahmen in deren Art
		"cost": {&"wood": 3, &"stone": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.50, 0.36, 0.20),
		"boxes": [
			{"c": Vector3(0, 0.45, 0), "s": Vector3(4, 0.9, 0.25)},
			{"c": Vector3(0, 2.7, 0), "s": Vector3(4, 0.6, 0.25)},
			{"c": Vector3(-1.75, 1.65, 0), "s": Vector3(0.5, 1.5, 0.25)},
			{"c": Vector3(1.75, 1.65, 0), "s": Vector3(0.5, 1.5, 0.25)},
			{"c": Vector3(0, 1.65, 0), "s": Vector3(3.0, 1.5, 0.06), "glass": true},
		],
	},
	{
		# T36: Stufe 2 (Fundstueck "Verwitterter Plan"): Steinturm-Wand, Schieferdach
		"id": &"towerwall", "cat": &"bauen", "name": "Steinturm-Wand", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack",
		"cost": {&"stone": 6}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.42, 0.42, 0.45),
		"boxes": [{"c": Vector3(0, 2.5, 0), "s": Vector3(4, 5, 0.5)}],
	},
	{
		"id": &"slateroof", "cat": &"bauen", "name": "Schieferdach", "place": &"floor", "shape": &"slope", "stack": false, "support": &"stack",
		"cost": {&"stone": 4}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.24, 0.29, 0.36),
		"boxes": [{"c": Vector3(0, 0.75, 0), "s": Vector3(4, 1.5, 4)}],
	},
	# T180: fuenf Steinteile fuer die Stufe "Verwitterter Plan" (nur Stein): Dachgrat, Steinpfeiler, Zinnenaufsatz, Rundbogen-Fenster, Steinstufe.
	{
		# Schiefer-Dachgrat: First-Abschluss auf der Firstkante einer Dachschraege (eigene Rastregel `ridge`), 4 m laengs, deckt Regen (`seals`).
		"id": &"slateridge", "cat": &"bauen", "name": "Schiefer-Dachgrat", "place": &"free", "shape": &"box", "stack": false, "support": &"none", "ridge": true, "seals": true,
		"cost": {&"stone": 3}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.20, 0.24, 0.30),
		"boxes": [{"c": Vector3(0, 0.08, 0), "s": Vector3(0.7, 0.26, 4.0)}, {"c": Vector3(0, 0.25, 0), "s": Vector3(0.36, 0.14, 4.0)}],
	},
	{
		# Steinpfeiler: frei, 1 x 1 x 2,6 m; stapelbar (traegt eine Wand oder Decke darauf).
		"id": &"stonepost", "cat": &"bauen", "name": "Steinpfeiler", "place": &"free", "shape": &"box", "stack": true, "support": &"ground_or_stack",
		"cost": {&"stone": 6}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.50, 0.50, 0.53),
		"boxes": [{"c": Vector3(0, 0.15, 0), "s": Vector3(1.0, 0.3, 1.0)}, {"c": Vector3(0, 1.35, 0), "s": Vector3(0.8, 2.1, 0.8)}, {"c": Vector3(0, 2.5, 0), "s": Vector3(1.0, 0.2, 1.0)}],
	},
	{
		# Zinnenaufsatz: 1 m hohe Krone auf einer Stein- oder Turmwand (eigene Rastregel `crown`), drei Zinnen auf einer Bruestung; nur Optik und Kollision.
		"id": &"crenel", "cat": &"bauen", "name": "Zinnenaufsatz", "place": &"wall", "shape": &"box", "stack": false, "support": &"stack", "crown": true, "needs_stone_below": true,
		"cost": {&"stone": 4}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.46, 0.46, 0.49),
		"boxes": [
			{"c": Vector3(0, 0.15, 0), "s": Vector3(4.0, 0.3, 0.4)},
			{"c": Vector3(-1.6, 0.65, 0), "s": Vector3(0.8, 0.7, 0.4)},
			{"c": Vector3(0, 0.65, 0), "s": Vector3(0.8, 0.7, 0.4)},
			{"c": Vector3(1.6, 0.65, 0), "s": Vector3(0.8, 0.7, 0.4)},
		],
	},
	{
		# Rundbogen-Fenster: ersetzt eine Stein-, Turm- oder Fachwerkwand; steinerner Bogen aus Stufen, Bruestung 1 m: kein Durchgehen. Deckt Regen.
		# In der Turmwand reicht es bis zu deren Oberkante (Rahmen-Art wie T179: frame = towerwall).
		# T204: Die Wand ist von 0 bis 3 m dicht (Pfeiler bis unter den Sturz, Bogenzwickel als Stufen ohne Spalt), die Bogenoeffnung (x +-1,0,
		# ab 1,0 m) ist verglast - Scheibe wie beim Fenster (glass, 0,06 m), oben in drei Stufen der Rundung folgend bis unter die Bogensteine.
		"id": &"archwindow", "cat": &"bauen", "name": "Rundbogen-Fenster", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack", "seals": true, "replaces": [&"stonewall", &"towerwall", &"timberwall"],
		"needs": "eine Stein-, Turm- oder Fachwerkwand",
		"cost": {&"stone": 4}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.56, 0.56, 0.58),
		"boxes": [
			{"c": Vector3(0, 0.5, 0), "s": Vector3(4.0, 1.0, 0.3)},
			{"c": Vector3(-1.5, 1.85, 0), "s": Vector3(1.0, 1.7, 0.3)},
			{"c": Vector3(1.5, 1.85, 0), "s": Vector3(1.0, 1.7, 0.3)},
			{"c": Vector3(-0.85, 2.4, 0), "s": Vector3(0.3, 0.6, 0.3)},
			{"c": Vector3(0.85, 2.4, 0), "s": Vector3(0.3, 0.6, 0.3)},
			{"c": Vector3(-0.55, 2.55, 0), "s": Vector3(0.3, 0.3, 0.3)},
			{"c": Vector3(0.55, 2.55, 0), "s": Vector3(0.3, 0.3, 0.3)},
			{"c": Vector3(0, 2.85, 0), "s": Vector3(4.0, 0.3, 0.3)},
			{"c": Vector3(0, 1.85, 0), "s": Vector3(0.8, 1.7, 0.06), "glass": true},
			{"c": Vector3(-0.55, 1.7, 0), "s": Vector3(0.3, 1.4, 0.06), "glass": true},
			{"c": Vector3(0.55, 1.7, 0), "s": Vector3(0.3, 1.4, 0.06), "glass": true},
			{"c": Vector3(-0.85, 1.55, 0), "s": Vector3(0.3, 1.1, 0.06), "glass": true},
			{"c": Vector3(0.85, 1.55, 0), "s": Vector3(0.3, 1.1, 0.06), "glass": true},
		],
	},
	{
		# Steinstufe: frei, 2 x 1 m, 0,25 m hoch, begehbar (Stufe zwischen Gelaende und Bodenplatte, bis die Treppe kommt).
		"id": &"stonestep", "cat": &"bauen", "name": "Steinstufe", "place": &"free", "shape": &"box", "stack": false, "walk": true, "support": &"ground_or_stack",
		"cost": {&"stone": 2}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.54, 0.53, 0.55),
		"boxes": [{"c": Vector3(0, 0.125, 0), "s": Vector3(2.0, 0.25, 1.0)}],
	},
	{
		# Stufe 3 (Fundstueck "Alte Werkzeugkiste"): Fachwerkwand, Schraege Wand. Boxen mit eigener Farbe (`color`).
		"id": &"timberwall", "cat": &"bauen", "name": "Fachwerkwand", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack",
		"cost": {&"wood": 3, &"fiber": 1}, "unlock": {"art": &"fundstueck", "id": &"alte_werkzeugkiste"}, "color": Color(0.38, 0.26, 0.15),
		"boxes": [
			{"c": Vector3(0, 1.5, 0), "s": Vector3(3.7, 2.7, 0.16), "color": Color(0.86, 0.81, 0.68)},
			{"c": Vector3(-1.9, 1.5, 0), "s": Vector3(0.2, 3.0, 0.28)},
			{"c": Vector3(1.9, 1.5, 0), "s": Vector3(0.2, 3.0, 0.28)},
			{"c": Vector3(0, 1.5, 0), "s": Vector3(0.15, 2.7, 0.28)},
			{"c": Vector3(0, 2.9, 0), "s": Vector3(4.0, 0.2, 0.28)},
			{"c": Vector3(0, 0.1, 0), "s": Vector3(4.0, 0.2, 0.28)},
		],
	},
	{
		# Giebel-/Keilwand: Dreieck statt Rechteck (Anzeige); Kollision wie beim Dach als umschliessende Box
		"id": &"slantwall", "cat": &"bauen", "name": "Schraege Wand", "place": &"wall", "shape": &"slope", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 2, &"fiber": 1}, "unlock": {"art": &"fundstueck", "id": &"alte_werkzeugkiste"}, "color": Color(0.58, 0.44, 0.27),
		"boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(4, 3, 0.25)}],
	},
	# ---- T69: Zweig BAUEN (Fundstueck "Zimmermannsplan", Werkstatt-Ruine)
	{
		# Treppe: sechs Stufen zu je 0,5 m (STEP_UP 0,6), 3 m Anstieg auf 3,6 m Laenge; lokal steigt sie Richtung +z. `walk`: begehbar wie ein Boden.
		# T143: Stufen sind duenne Platten (0,25 m) statt Vollkoerper bis zum Boden: darunter bleibt Kopffreiheit, damit eine zweite Treppe im selben Treppenhaus
		# (naechstes Geschoss) die Treppe darunter nicht blockiert. Die Trittflaechen (Oberkanten 0,5 .. 3,0 m) sind unveraendert.
		"id": &"stairs", "cat": &"bauen", "name": "Treppe", "place": &"free", "shape": &"box", "stack": false, "walk": true, "support": &"ground_or_stack",
		"cost": {&"wood": 4}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.55, 0.40, 0.24),
		"boxes": [
			{"c": Vector3(0, 0.375, -1.5), "s": Vector3(1.2, 0.25, 0.6)},
			{"c": Vector3(0, 0.875, -0.9), "s": Vector3(1.2, 0.25, 0.6)},
			{"c": Vector3(0, 1.375, -0.3), "s": Vector3(1.2, 0.25, 0.6)},
			{"c": Vector3(0, 1.875, 0.3), "s": Vector3(1.2, 0.25, 0.6)},
			{"c": Vector3(0, 2.375, 0.9), "s": Vector3(1.2, 0.25, 0.6)},
			{"c": Vector3(0, 2.875, 1.5), "s": Vector3(1.2, 0.25, 0.6)},
		],
	},
	{
		# T74: Ruderboot (Stufe 5, Verwitterte Karte). Kein Bau-Modul: `vehicle` setzt es als bewegliche Einheit (Boats) auf Wasser am Ufer ab.
		"id": &"boat", "cat": &"sonstiges", "name": "Ruderboot", "place": &"free", "shape": &"box", "stack": false, "vehicle": true, "support": &"water_edge",
		"cost": {&"wood": 12, &"fiber": 4}, "unlock": {"art": &"fundstueck", "id": &"verwitterte_karte"}, "color": Color(0.45, 0.30, 0.16),
		"boxes": [
			{"c": Vector3(0, 0.2, 0), "s": Vector3(1.2, 0.4, 2.6)},
			{"c": Vector3(0, 0.45, -1.15), "s": Vector3(0.9, 0.5, 0.3)},
		],
	},
	{
		# T140: Flugdrachen (Stufe 2, Verwitterter Plan). Kein Bau-Modul und kein Boot: `carry_item` legt ihn als Gepaeckstueck ins Inventar (nur einer).
		"id": &"glider", "cat": &"sonstiges", "name": "Flugdrachen", "place": &"free", "shape": &"box", "stack": false, "vehicle": true, "carry_item": &"drachen", "support": &"ground_or_stack",
		"cost": {&"wood": 6, &"fiber": 4, &"resin": 2}, "unlock": {"art": &"fundstueck", "id": &"verwitterter_plan"}, "color": Color(0.85, 0.75, 0.55),
		"boxes": [
			{"c": Vector3(0, 0.1, 0), "s": Vector3(3.2, 0.1, 1.4)},
			{"c": Vector3(0, 0.4, 0), "s": Vector3(0.1, 0.8, 0.1)},
		],
	},
	{
		# T482: Wetterfahne: Mast mit Pfeil (WeatherVane dreht ihn nach weather.wind_dir). Steht wie die Fackel auf Boden, Dach, Saeule oder Zaun.
		"id": &"weathervane", "cat": &"sonstiges", "name": "Wetterfahne", "place": &"free", "shape": &"box", "stack": false, "vane": true, "support": &"ground_or_stack",
		"cost": {&"barren": 1, &"wood": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.20, 0.20, 0.22),
		"boxes": [
			{"c": Vector3(0, 0.45, 0), "s": Vector3(0.07, 0.9, 0.07)},
		],
	},
	{
		# T485: Briefkasten (Briefmoewe): Pfosten, Kasten, rotes Faehnchen; T500: auf jeder Insel, auch mehrere.
		"id": &"mailbox", "cat": &"sonstiges", "name": "Briefkasten", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 2, &"fiber": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.20, 0.34, 0.55),
		"boxes": [
			{"c": Vector3(0, 0.5, 0), "s": Vector3(0.1, 1.0, 0.1)},
			{"c": Vector3(0, 1.14, 0), "s": Vector3(0.42, 0.28, 0.3)},
			{"c": Vector3(0.24, 1.3, 0), "s": Vector3(0.04, 0.26, 0.12)},
		],
	},
	{
		# T456: Schlitten (Werkbank). Gepaeckstueck wie der Flugdrachen: Tab - Gepaeck - Auslegen, E fahren, Shift+E aufnehmen. Faehrt nur auf Schnee (Sleds).
		"id": &"sled", "cat": &"sonstiges", "name": "Schlitten", "place": &"free", "shape": &"box", "stack": false, "vehicle": true, "carry_item": &"schlitten", "support": &"ground_or_stack",
		"cost": {&"wood": 6, &"barren": 2}, "unlock": {"art": &"werkbank"}, "color": Color(0.50, 0.34, 0.18),
		"boxes": [
			{"c": Vector3(0, 0.26, 0), "s": Vector3(0.62, 0.07, 1.3)},
			{"c": Vector3(-0.28, 0.07, 0), "s": Vector3(0.06, 0.10, 1.5), "color": Color(0.52, 0.54, 0.58)},
			{"c": Vector3(0.28, 0.07, 0), "s": Vector3(0.06, 0.10, 1.5), "color": Color(0.52, 0.54, 0.58)},
		],
	},
	# ---- T76: je ein Rezept pro saisonalem Rohstoff (Stufe 4/5, nie in Stufe 0-3)
	{
		# Pechfackel (Harz, Fruehling): heller und weiter als die Fackel
		"id": &"resintorch", "cat": &"lichtquellen", "name": "Pechfackel", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 1, &"resin": 1}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.36, 0.24, 0.12),
		"boxes": [
			{"c": Vector3(0, 0.7, 0), "s": Vector3(0.12, 1.4, 0.12)},
			{"c": Vector3(0, 1.5, 0), "s": Vector3(0.22, 0.26, 0.22), "emit": true},
		],
		"light": {"c": Vector3(0, 1.7, 0), "energy": 1.9, "range": 11.0, "color": Color(1.0, 0.62, 0.28)},
	},
	{
		# Honigkerze (Honig, Fruehling und Sommer): heller als die Kerze, steht auch auf dem Tisch
		"id": &"honeycandle", "cat": &"lichtquellen", "name": "Honigkerze", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_table", "on_table": true,
		"cost": {&"wax": 1, &"honey": 1}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.98, 0.78, 0.30),
		"boxes": [
			{"c": Vector3(0, 0.09, 0), "s": Vector3(0.1, 0.18, 0.1)},
			{"c": Vector3(0, 0.205, 0), "s": Vector3(0.05, 0.06, 0.05), "emit": true},
		],
		"light": {"c": Vector3(0, 0.3, 0), "energy": 0.9, "range": 6.0, "color": Color(1.0, 0.78, 0.40)},
	},
	{
		# Pilzbett (Pilz, Sommer und Herbst): Bett, in dem Ausruhen alle Herzen auffuellt
		"id": &"herbbed", "cat": &"landwirtschaft", "name": "Pilzbett", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack", "bed": true, "heals": true,
		"cost": {&"wood": 5, &"fiber": 3, &"mushroom": 2}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.52, 0.40, 0.30),
		"boxes": [
			{"c": Vector3(0, 0.2, 0), "s": Vector3(1.0, 0.4, 2.0)},
			{"c": Vector3(0, 0.47, 0.1), "s": Vector3(0.9, 0.14, 1.75), "color": Color(0.62, 0.74, 0.55)},
			{"c": Vector3(0, 0.6, -0.7), "s": Vector3(0.6, 0.12, 0.35), "color": Color(0.92, 0.90, 0.85)},
			{"c": Vector3(0, 0.55, -1.02), "s": Vector3(1.0, 0.7, 0.08)},
		],
	},
	{
		# Eislampe (Eiskristall, Winter): kuehles, helles Licht
		"id": &"icelamp", "cat": &"lichtquellen", "name": "Eislampe", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 1, &"ice": 1}, "unlock": {"art": &"fundstueck", "id": &"verwitterte_karte"}, "color": Color(0.60, 0.80, 0.95),
		"boxes": [
			{"c": Vector3(0, 0.5, 0), "s": Vector3(0.1, 1.0, 0.1)},
			{"c": Vector3(0, 1.15, 0), "s": Vector3(0.26, 0.3, 0.26), "emit": true, "color": Color(0.7, 0.9, 1.0)},
		],
		"light": {"c": Vector3(0, 1.3, 0), "energy": 1.7, "range": 8.0, "color": Color(0.7, 0.88, 1.0)},
	},
	{
		# T70: Bett (lokal liegt der Kopf an -z). E schlaeft: Zeit bis 06:00, das Bett wird zum Aufwachpunkt nach einer Ohnmacht.
		"id": &"bed", "cat": &"moebel", "name": "Bett", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack", "bed": true,
		"cost": {&"wood": 5, &"fiber": 3}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.52, 0.38, 0.22),
		"boxes": [
			{"c": Vector3(0, 0.2, 0), "s": Vector3(1.0, 0.4, 2.0)},
			{"c": Vector3(0, 0.47, 0.1), "s": Vector3(0.9, 0.14, 1.75), "color": Color(0.80, 0.78, 0.70)},
			{"c": Vector3(0, 0.6, -0.7), "s": Vector3(0.6, 0.12, 0.35), "color": Color(0.92, 0.90, 0.85)},
			{"c": Vector3(0, 0.55, -1.02), "s": Vector3(1.0, 0.7, 0.08)},
		],
	},
	{
		# Lagerkiste: erhoeht das Limit je Grundmaterial (Inventory.base_cap) um `bonus`; Inhalt = Inventar (bleibt im Spielstand).
		"id": &"chest", "cat": &"moebel", "name": "Lagerkiste", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 3, &"fiber": 1}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.50, 0.34, 0.18),
		"boxes": [
			{"c": Vector3(0, 0.25, 0), "s": Vector3(1.1, 0.5, 0.65)},
			{"c": Vector3(0, 0.57, 0), "s": Vector3(1.16, 0.14, 0.71), "color": Color(0.40, 0.26, 0.13)},
			{"c": Vector3(0, 0.38, 0.34), "s": Vector3(0.16, 0.18, 0.04), "color": Color(0.30, 0.30, 0.32)},
		],
		"storage": {"bonus": 40},
	},
	{
		# Kamin: Stein, raucht (`smoke`), Licht wie die Fackel, waermt (`warms`: Radius m, Grad; unter Dach voll, im Freien halb).
		"pot_seat": Vector3(0, 0.57, 0.08),   # T372: Topf-Unterkante 0,15 m ueber der Glut, etwas vor der Rueckwand
		"id": &"fireplace", "cat": &"lichtquellen", "name": "Kamin", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"stone": 6}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.50, 0.48, 0.46),
		"boxes": [
			{"c": Vector3(0, 0.15, 0), "s": Vector3(1.6, 0.3, 1.0)},
			{"c": Vector3(-0.65, 0.95, 0.05), "s": Vector3(0.3, 1.3, 0.8)},
			{"c": Vector3(0.65, 0.95, 0.05), "s": Vector3(0.3, 1.3, 0.8)},
			{"c": Vector3(0, 1.75, 0.05), "s": Vector3(1.6, 0.3, 0.8)},
			{"c": Vector3(0, 1.2, -0.35), "s": Vector3(1.6, 2.4, 0.3)},
			{"c": Vector3(0, 2.9, -0.35), "s": Vector3(0.7, 1.0, 0.5)},
			{"c": Vector3(0, 0.36, 0.0), "s": Vector3(0.8, 0.12, 0.4), "emit": true, "ember": true},
		],
		"light": {"c": Vector3(0, 0.8, 0.25), "energy": 1.6, "range": 10.0, "color": Color(1.0, 0.68, 0.34)},
		"smoke": {"c": Vector3(0, 3.45, -0.35)},
		"warms": {"r": 5.0, "bonus": 8.0},
	},
	{
		# T353: Lagerfeuer. Flach auf den Boden (keine Wand noetig), leuchtet und waermt wie der Kamin (gleiche Werte), raucht, brennt `burns` s
		# (10 min Spielzeit) und verlischt dann zu Asche (Modul weg, kein Material zurueck). Regen loescht es nicht (Cooking.burning).
		# Schiesspulver ist nur Zuender. Als Feuer zum Kochen zaehlt es wie der Kamin (Cooking.FIRE_IDS).
		"pot_seat": Vector3(0, 0.60, 0),   # T372: Topf-Unterkante 0,15 m ueber der Flamme
		"id": &"campfire", "cat": &"lichtquellen", "name": "Lagerfeuer", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 3, &"gunpowder": 1}, "unlock": {"art": &"start"}, "color": Color(0.42, 0.40, 0.38),
		"boxes": [
			{"c": Vector3(0, 0.06, 0), "s": Vector3(1.1, 0.12, 1.1)},
			{"c": Vector3(0, 0.18, 0), "s": Vector3(0.9, 0.12, 0.16), "color": Color(0.40, 0.26, 0.13)},
			{"c": Vector3(0, 0.26, 0), "s": Vector3(0.16, 0.12, 0.9), "color": Color(0.36, 0.23, 0.12)},
			{"c": Vector3(0, 0.36, 0), "s": Vector3(0.45, 0.18, 0.45), "emit": true, "ember": true},
		],
		"light": {"c": Vector3(0, 0.6, 0), "energy": 1.6, "range": 10.0, "color": Color(1.0, 0.68, 0.34)},
		"smoke": {"c": Vector3(0, 0.9, 0)},
		"warms": {"r": 5.0, "bonus": 8.0},
		"burns": 600.0,
	},
	{
		# T353/T373: Topf. Getragenes Gut wie Boot und Drache (Tab - Gepaeck - Auslegen), KEIN Eintrag im Baumenue ("carried"); er geht nur aufs
		# Feuer ("on_fire", T372). Fertiger Eintopf geht ins Gepaeck (T541); Inhalt nur aus alten Staenden, E nimmt ihn heraus, Shift+E nimmt den Topf auf.
		"carried": true, "on_fire": true,
		"id": &"pot", "cat": &"sonstiges", "name": "Topf", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"pot": 1}, "unlock": {"art": &"start"}, "color": Color(0.66, 0.42, 0.28),
		"boxes": [
			{"c": Vector3(0, 0.17, 0), "s": Vector3(0.42, 0.34, 0.42)},
			{"c": Vector3(0, 0.36, 0), "s": Vector3(0.50, 0.05, 0.50), "color": Color(0.52, 0.32, 0.20)},
		],
	},
	{
		# T106: Decke. Setzt sich wie ein Boden (4 x 4 m, 0,25 m dick), liegt aber auf der Oberkante der Waende (3 m ueber dem Fussboden) und
		# braucht mindestens eine Wand darunter (`needs`). Waende und Boeden rasten darauf wie auf einem Boden ein (`stack`).
		"id": &"ceiling", "cat": &"bauen", "name": "Decke", "place": &"floor", "shape": &"box", "stack": true, "support": &"stack", "needs": &"wall_below", "elevated": true,
		"cost": {&"wood": 5}, "unlock": {"art": &"werkbank"}, "color": Color(0.58, 0.43, 0.26),
		"boxes": [{"c": Vector3(0, 0.125, 0), "s": Vector3(4, 0.25, 4)}],
	},
	{
		# T106: Decke mit Treppenloch 2 x 2 m (x -1..1, z -0,4..1,6 lokal). Die Treppe (3,6 m lang, steigt nach +z, Ursprung in der Raummitte) laeuft unter dem
		# Loch hinauf (0,4 m Luft zu den Plattenraendern, der Spieler hat 0,3 m Radius); am oberen Ende (z 1,6..2) liegt Decke auf Stufenhoehe + 0,25 m:
		# man tritt von der letzten Stufe auf den Streifen und geht seitlich weiter.
		"id": &"ceiling_hole", "cat": &"bauen", "name": "Decke mit Treppenloch", "place": &"floor", "shape": &"box", "stack": true, "support": &"stack", "needs": &"wall_below", "elevated": true,
		"cost": {&"wood": 5}, "unlock": {"art": &"werkbank"}, "color": Color(0.58, 0.43, 0.26),
		"boxes": [
			{"c": Vector3(0, 0.125, -1.2), "s": Vector3(4, 0.25, 1.6)},
			{"c": Vector3(-1.5, 0.125, 0.575), "s": Vector3(1, 0.25, 1.95)},
			{"c": Vector3(1.5, 0.125, 0.575), "s": Vector3(1, 0.25, 1.95)},
			{"c": Vector3(0, 0.125, 1.775), "s": Vector3(4, 0.25, 0.45)},
		],
	},
	# T166: Trophaeen aus der Beute der Gegner (nur Beute, kein Holz), freiwillig; eigene Gruppe im Baumodus. Dazu das Raeucherwerk.
	{
		"id": &"pelt_rug", "cat": &"moebel", "name": "Fellteppich", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wolf_pelt": 1}, "unlock": {"art": &"trophaee"}, "color": Color(0.36, 0.35, 0.42),
		"boxes": [{"c": Vector3(0, 0.02, 0), "s": Vector3(1.6, 0.04, 1.1)}, {"c": Vector3(0, 0.05, -0.62), "s": Vector3(0.4, 0.08, 0.3)}],
	},
	{
		"id": &"stone_pillar", "cat": &"bauen", "name": "Steinsaeule", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"stone_shard": 2}, "unlock": {"art": &"trophaee"}, "color": Color(0.55, 0.55, 0.58),
		"boxes": [{"c": Vector3(0, 0.1, 0), "s": Vector3(0.55, 0.2, 0.55)}, {"c": Vector3(0, 0.9, 0), "s": Vector3(0.32, 1.4, 0.32)}, {"c": Vector3(0, 1.67, 0), "s": Vector3(0.48, 0.14, 0.48)}],
	},
	{
		"id": &"coin_heap", "cat": &"sonstiges", "name": "Muenzenhaufen", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_table", "on_table": true,
		"cost": {&"old_coin": 3}, "unlock": {"art": &"trophaee"}, "color": Color(0.90, 0.72, 0.25),
		"boxes": [{"c": Vector3(0, 0.04, 0), "s": Vector3(0.36, 0.08, 0.36)}, {"c": Vector3(0, 0.12, 0), "s": Vector3(0.26, 0.08, 0.26)}, {"c": Vector3(0, 0.19, 0), "s": Vector3(0.14, 0.06, 0.14)}],
	},
	{
		"id": &"rockheart_trophy", "cat": &"sonstiges", "name": "Trophaee Felsenherz", "place": &"free", "shape": &"box", "stack": false, "support": &"wall_mount", "wall_mount": true,
		"cost": {&"rock_heart": 1}, "unlock": {"art": &"trophaee"}, "color": Color(0.62, 0.24, 0.18),
		"boxes": [{"c": Vector3(0, 0, 0.03), "s": Vector3(0.6, 0.6, 0.06)}, {"c": Vector3(0, 0, 0.16), "s": Vector3(0.28, 0.28, 0.2)}],
	},
	{
		# T187: Heimkehr-Stein - flacher Steinring (2 x 2 m) mit den drei Beutestuecken aus T166, in der Mitte eine Spirale, die langsam glimmt (Waystone).
		# Mit dem Zimmermannsplan baubar; Splitter, Binden und Heimsprung macht der Knoten Waystone.
		"id": &"waystone", "cat": &"sonstiges", "name": "Heimkehr-Stein", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack", "waystone": true,
		"cost": {&"wolf_pelt": 1, &"shadow_tooth": 1, &"stone_shard": 1, &"stone": 6}, "unlock": {"art": &"fundstueck", "id": &"zimmermannsplan"}, "color": Color(0.55, 0.55, 0.58),
		"boxes": [
			{"c": Vector3(0, 0.1, 0), "s": Vector3(2.0, 0.2, 2.0)},
			{"c": Vector3(0, 0.3, -0.72), "s": Vector3(0.3, 0.2, 0.3), "color": Color(0.90, 0.88, 0.80)},   # Schattenzahn
			{"c": Vector3(0.62, 0.3, 0.36), "s": Vector3(0.34, 0.16, 0.34), "color": Color(0.36, 0.35, 0.42)},   # Wolfsfell
			{"c": Vector3(-0.62, 0.3, 0.36), "s": Vector3(0.26, 0.22, 0.26), "color": Color(0.62, 0.62, 0.66)},   # Steinsplitter
			{"c": Vector3(0, 0.45, 0), "s": Vector3(0.22, 0.5, 0.22), "emit": true},   # Spirale (glimmt langsam)
		],
	},
	{
		"id": &"incense", "cat": &"sonstiges", "name": "Raeucherwerk", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"shadow_tooth": 1, &"wood": 1}, "unlock": {"art": &"trophaee"}, "color": Color(0.46, 0.44, 0.40), "incense": true,
		"boxes": [{"c": Vector3(0, 0.06, 0), "s": Vector3(0.32, 0.12, 0.32)}, {"c": Vector3(0, 0.3, 0), "s": Vector3(0.04, 0.36, 0.04)}, {"c": Vector3(0, 0.5, 0), "s": Vector3(0.06, 0.05, 0.06), "emit": true}],
	},
	# ---- T190: Plan "Steinmetz" (MAUERWERK, Stufe 6) - dritte Insel
	{
		# Steintreppe aussen: sechs volle Stufen (je 0,5 m, Vollkoerper bis zum Boden), 3 m Anstieg auf 3,6 m; steigt lokal Richtung +z. Begehbar.
		"id": &"stonestair", "cat": &"bauen", "name": "Steintreppe", "place": &"free", "shape": &"box", "stack": false, "walk": true, "support": &"ground_or_stack",
		"cost": {&"stone": 8}, "unlock": {"art": &"fundstueck", "id": &"steinmetzplan"}, "color": Color(0.55, 0.54, 0.55),
		"boxes": [
			{"c": Vector3(0, 0.250, -1.50), "s": Vector3(1.6, 0.50, 0.6)},
			{"c": Vector3(0, 0.500, -0.90), "s": Vector3(1.6, 1.00, 0.6)},
			{"c": Vector3(0, 0.750, -0.30), "s": Vector3(1.6, 1.50, 0.6)},
			{"c": Vector3(0, 1.000, 0.30), "s": Vector3(1.6, 2.00, 0.6)},
			{"c": Vector3(0, 1.250, 0.90), "s": Vector3(1.6, 2.50, 0.6)},
			{"c": Vector3(0, 1.500, 1.50), "s": Vector3(1.6, 3.00, 0.6)},
		],
	},
	{
		# Tor-Bogen (T210): zwei Pfeiler und ein Sturz in der Wandlinie (4 m); Durchgang 1,6 m breit und 2,0 m hoch - begehbar, sonst blockt er.
		# Der Sturz deckt gegen Regen.
		"id": &"stonearch", "cat": &"bauen", "name": "Tor-Bogen", "place": &"wall", "shape": &"box", "stack": false, "support": &"ground_or_stack", "seals": true,
		"cost": {&"stone": 10}, "unlock": {"art": &"fundstueck", "id": &"steinmetzplan"}, "color": Color(0.58, 0.57, 0.58),
		"boxes": [
			{"c": Vector3(-1.4, 1.5, 0), "s": Vector3(1.2, 3.0, 0.6)},
			{"c": Vector3(1.4, 1.5, 0), "s": Vector3(1.2, 3.0, 0.6)},
			{"c": Vector3(0, 2.5, 0), "s": Vector3(1.6, 1.0, 0.6)},
		],
	},
	{
		# Bruecke 6 m (lokal entlang z), 1,6 m breit (T210), Gelaender aus Holz. Liegt mit beiden Enden auf dem Ufer (die Hoehe kommt vom hoeheren Ende, siehe
		# Builder._snap_bridge); begehbar; die Fahrbahn deckt gegen Regen (wer darunter steht, bleibt trocken).
		"id": &"stonebridge", "cat": &"bauen", "name": "Steinbruecke", "place": &"free", "shape": &"box", "stack": false, "walk": true, "support": &"none", "bridge": true, "seals": true,
		"cost": {&"stone": 12, &"wood": 4}, "unlock": {"art": &"fundstueck", "id": &"steinmetzplan"}, "color": Color(0.56, 0.55, 0.56),
		"boxes": [
			{"c": Vector3(0, 0.15, 0), "s": Vector3(1.6, 0.3, 6.0)},
			{"c": Vector3(-0.75, 0.75, 0), "s": Vector3(0.1, 0.9, 6.0), "color": Color(0.50, 0.36, 0.22)},
			{"c": Vector3(0.75, 0.75, 0), "s": Vector3(0.1, 0.9, 6.0), "color": Color(0.50, 0.36, 0.22)},
		],
		"snow": {"c": Vector3(0, 0.32, 0), "s": Vector3(1.4, 0.04, 5.9)},   # T210: Schneebelag zwischen den Gelaendern
	},
	# ---- T190: Plan "Brunnenbauer" (WASSER, Stufe 7) - dritte Insel
	{
		# Brunnen: Steinring (vier Mauern) um den Schacht, zwei Pfosten mit kleinem Dach (deckt gegen Regen). Wasserstelle (WaterSkin.SOURCES).
		"id": &"well", "cat": &"bauen", "name": "Brunnen", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack", "seals": true,
		"cost": {&"stone": 10, &"wood": 2}, "unlock": {"art": &"fundstueck", "id": &"brunnenbauerplan"}, "color": Color(0.54, 0.53, 0.52),
		"boxes": [
			{"c": Vector3(0, 0.45, -0.75), "s": Vector3(1.8, 0.9, 0.3)},
			{"c": Vector3(0, 0.45, 0.75), "s": Vector3(1.8, 0.9, 0.3)},
			{"c": Vector3(-0.75, 0.45, 0), "s": Vector3(0.3, 0.9, 1.2)},
			{"c": Vector3(0.75, 0.45, 0), "s": Vector3(0.3, 0.9, 1.2)},
			{"c": Vector3(0, 0.1, 0), "s": Vector3(1.2, 0.05, 1.2), "color": Color(0.16, 0.30, 0.42)},
			{"c": Vector3(-0.75, 1.55, 0), "s": Vector3(0.15, 1.3, 0.15), "color": Color(0.45, 0.32, 0.19)},
			{"c": Vector3(0.75, 1.55, 0), "s": Vector3(0.15, 1.3, 0.15), "color": Color(0.45, 0.32, 0.19)},
			{"c": Vector3(0, 2.28, 0), "s": Vector3(2.0, 0.15, 1.8), "color": Color(0.40, 0.28, 0.17)},
		],
	},
	{
		# Holzsteg 4 m (lokal entlang z): ein Ende am Ufer, das andere ueber dem Wasser (Builder._snap_jetty), Bohlen-Oberkante 0,35 m ueber dem Wasserspiegel,
		# zwei Pfaehle. Begehbar: man steigt aus dem Boot, ohne nass zu werden.
		"id": &"jetty", "cat": &"bauen", "name": "Holzsteg", "place": &"free", "shape": &"box", "stack": false, "walk": true, "support": &"none", "jetty": true, "seals": true,
		"cost": {&"wood": 6, &"fiber": 2}, "unlock": {"art": &"fundstueck", "id": &"brunnenbauerplan"}, "color": Color(0.52, 0.38, 0.22),
		"boxes": [
			{"c": Vector3(0, 0.0, 0), "s": Vector3(1.6, 0.2, 4.0)},
			{"c": Vector3(-0.7, -0.9, 1.7), "s": Vector3(0.2, 1.6, 0.2)},
			{"c": Vector3(0.7, -0.9, 1.7), "s": Vector3(0.2, 1.6, 0.2)},
		],
		"snow": {"c": Vector3(0, 0.12, 0), "s": Vector3(1.56, 0.04, 3.96)},   # T210: Schneebelag auf den Bohlen
	},
	{
		# Zisterne: gemauertes Becken (2,4 x 1,2 x 2,4 m) mit Holzdeckel, sammelt Regen und fuellt Brunnen im Umkreis von 8 m nach (T210, WaterSkin).
		# Wasserstelle (WaterSkin.SOURCES).
		"id": &"cistern", "cat": &"bauen", "name": "Zisterne", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"stone": 8, &"wood": 2}, "unlock": {"art": &"fundstueck", "id": &"brunnenbauerplan"}, "color": Color(0.50, 0.50, 0.51),
		"boxes": [
			{"c": Vector3(0, 0.6, 0), "s": Vector3(2.4, 1.2, 2.4)},
			{"c": Vector3(0, 1.25, 0), "s": Vector3(2.0, 0.1, 2.0), "color": Color(0.42, 0.30, 0.18)},
		],
	},
	# ---- T383: Korn -> Muehle -> Backofen -> Brot (Freischaltung ueber Erkenntnisse, T382; Ablauf in Farm)
	{
		# Feld 2 x 2 m auf hoechstens 20 Grad Hang; E saet und erntet.
		"id": &"field", "cat": &"landwirtschaft", "name": "Feld", "place": &"free", "shape": &"box", "stack": false, "walk": true, "support": &"none", "site": &"field",   # liegt immer auf dem Boden auf (builder._plan hebt es an den hoechsten Punkt)
		"cost": {&"fiber": 3}, "unlock": {"art": &"wissen", "stufe": 1}, "color": Color(0.22, 0.1416, 0.136), "material": &"soil",   # T407: Fasern zu einer Einfassung geflochten, kein Holz
		# T406: Erde (dunkel, leicht rotbraun: Farbton deutlich weg vom Holz) mit niedriger Einfassung (7 cm sichtbar ueber der Erde, 5 cm dick, nur am Rand)
		"boxes": [
			{"c": Vector3(0, -0.34, 0), "s": Vector3(2.0, 0.92, 2.0)},   # Oberkante 0,12 m; reicht am Hang bis in den Boden
			{"c": Vector3(0, 0.145, -0.975), "s": Vector3(2.0, 0.09, 0.05), "color": Color(0.58, 0.41, 0.22), "material": &"wood"},
			{"c": Vector3(0, 0.145, 0.975), "s": Vector3(2.0, 0.09, 0.05), "color": Color(0.58, 0.41, 0.22), "material": &"wood"},
			{"c": Vector3(-0.975, 0.145, 0), "s": Vector3(0.05, 0.09, 1.9), "color": Color(0.58, 0.41, 0.22), "material": &"wood"},
			{"c": Vector3(0.975, 0.145, 0), "s": Vector3(0.05, 0.09, 1.9), "color": Color(0.58, 0.41, 0.22), "material": &"wood"},
		],
	},
	{
		# Windmuehle: Steinsockel, Holzturm, Fluegelkreuz; nur auf einem Huegel.
		"id": &"windmill", "cat": &"landwirtschaft", "name": "Windmuehle", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack", "site": &"hill",
		"cost": {&"wood": 12, &"stone": 6}, "unlock": {"art": &"wissen", "stufe": 2}, "color": Color(0.60, 0.45, 0.28),
		"boxes": [
			{"c": Vector3(0, 0.4, 0), "s": Vector3(1.9, 0.8, 1.9), "color": Color(0.55, 0.54, 0.53)},
			{"c": Vector3(0, 2.2, 0), "s": Vector3(1.5, 2.8, 1.5)},
			{"c": Vector3(0, 3.8, 0), "s": Vector3(1.8, 0.4, 1.8), "color": Color(0.45, 0.22, 0.16)},
			{"c": Vector3(0, 3.0, 0.86), "s": Vector3(3.4, 0.3, 0.08), "color": Color(0.90, 0.86, 0.74), "rotor": true},   # T429: nur Kollision, gezeichnet wird MillRotor
			{"c": Vector3(0, 3.0, 0.92), "s": Vector3(0.3, 3.4, 0.08), "color": Color(0.90, 0.86, 0.74), "rotor": true},
		],
	},
	{
		# T461: Wassermuehle - nur am Fluss (site river, Farm.river_distance), Wasserrad siehe MillRotor.
		"id": &"watermill", "cat": &"landwirtschaft", "name": "Wassermuehle", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack", "site": &"river",
		"cost": {&"wood": 12, &"stone": 6}, "unlock": {"art": &"wissen", "stufe": 2}, "color": Color(0.52, 0.38, 0.22),
		"boxes": [
			{"c": Vector3(0, 1.0, 0), "s": Vector3(1.8, 2.0, 1.6)},
			{"c": Vector3(0, 2.15, 0), "s": Vector3(2.0, 0.3, 1.8), "color": Color(0.45, 0.22, 0.16)},
			{"c": Vector3(1.05, 0.8, 0), "s": Vector3(0.2, 1.6, 1.6), "color": Color(0.36, 0.26, 0.16)},
		],
	},
	{
		# Backofen: Steinsockel, Lehmkuppel, dunkles Ofenloch; braucht ein Feuer daneben.
		"id": &"bakeoven", "cat": &"landwirtschaft", "name": "Backofen", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"stone": 8, &"clay": 2}, "unlock": {"art": &"wissen", "stufe": 3}, "color": Color(0.70, 0.48, 0.32),
		"boxes": [
			{"c": Vector3(0, 0.35, 0), "s": Vector3(1.4, 0.7, 1.2), "color": Color(0.55, 0.54, 0.53)},
			{"c": Vector3(0, 0.95, 0), "s": Vector3(1.2, 0.5, 1.0)},
			{"c": Vector3(0, 1.3, 0), "s": Vector3(0.8, 0.2, 0.7)},
			{"c": Vector3(0, 0.88, 0.5), "s": Vector3(0.5, 0.32, 0.04), "color": Color(0.12, 0.08, 0.06)},
		],
	},
	{
		# T418 Teil C: kleiner Schmelzofen: Steinschacht mit Glutloch und Esse. E legt je 3 Eisenerz + 1 Holz ein (Farm: Art "smelt"), 45 s je Barren, hoechstens 5 im Ofen.
		"id": &"smelter", "cat": &"sonstiges", "name": "Schmelzofen", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"stone": 6, &"wood": 2, &"fiber": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.50, 0.49, 0.48),
		"boxes": [
			{"c": Vector3(0, 0.55, 0), "s": Vector3(1.0, 1.1, 1.0)},
			{"c": Vector3(0, 1.45, 0), "s": Vector3(0.5, 0.7, 0.5), "color": Color(0.40, 0.39, 0.38)},
			{"c": Vector3(0, 1.85, 0), "s": Vector3(0.62, 0.1, 0.62), "color": Color(0.32, 0.31, 0.30)},
			{"c": Vector3(0, 0.45, 0.5), "s": Vector3(0.4, 0.34, 0.04), "color": Color(0.95, 0.42, 0.10)},
		],
	},
	{
		# T419: Zaun, 2 m lang (Pfosten und Latten enden 5 cm vor dem Rand: Nachbarn und Ecken stossen an, ohne sich zu ueberlappen), 1,1 m hoch (Pfosten + zwei Querlatten). Mehrere Zaeune im 0,5-m-Raster ergeben ein Gehege (Pens); eine Luecke bleibt als Tor.
		"id": &"fence", "cat": &"bauen", "name": "Zaun", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.55, 0.38, 0.20),
		"boxes": [
			{"c": Vector3(-0.9, 0.55, 0), "s": Vector3(0.1, 1.1, 0.1)},
			{"c": Vector3(0, 0.55, 0), "s": Vector3(0.1, 1.1, 0.1)},
			{"c": Vector3(0.9, 0.55, 0), "s": Vector3(0.1, 1.1, 0.1)},
			{"c": Vector3(0, 0.4, 0), "s": Vector3(1.9, 0.1, 0.06), "color": Color(0.62, 0.44, 0.24)},
			{"c": Vector3(0, 0.85, 0), "s": Vector3(1.9, 0.1, 0.06), "color": Color(0.62, 0.44, 0.24)},
		],
	},
	{
		# T458: Gatter: Pfosten wie beim Zaun, dazwischen ein Fluegel (E schaltet wie eine Tuer). Geschlossen zaehlt er im Gehege als Zaun, offen hat er keine Kollision.
		# Frei wie der Zaun setzbar (Luecke); auf ein Zaunstueck gezielt ersetzt es dieses (`replaces_optional`, der Zaun wird erstattet).
		"id": &"gate", "cat": &"bauen", "name": "Gatter", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 2, &"barren": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.55, 0.38, 0.20), "replaces_optional": [&"fence", &"bamboofence"],
		"boxes": [
			{"c": Vector3(-0.9, 0.55, 0), "s": Vector3(0.14, 1.1, 0.14)},
			{"c": Vector3(0.9, 0.55, 0), "s": Vector3(0.14, 1.1, 0.14)},
		],
		"leaf": {
			"label": "Gatter", "aim_y": 0.6, "aim_box": {"c": Vector3(0, 0.6, 0), "s": Vector3(2.0, 1.2, 0.5)}, "open_free": true,
			"hinge": Vector3(-0.83, 0, 0), "angle": -PI * 0.5, "color": Color(0.62, 0.44, 0.24),
			"closed": {"c": Vector3(0, 0.6, 0), "s": Vector3(1.66, 0.9, 0.08)},
			"open": {"c": Vector3(-0.83, 0.6, 0.83), "s": Vector3(0.08, 0.9, 1.66)},
			"parts": [
				{"c": Vector3(0, 0.4, 0), "s": Vector3(1.66, 0.1, 0.06)},
				{"c": Vector3(0, 0.9, 0), "s": Vector3(1.66, 0.1, 0.06)},
				{"c": Vector3(-0.78, 0.62, 0), "s": Vector3(0.08, 0.86, 0.07)},
				{"c": Vector3(-0.26, 0.62, 0), "s": Vector3(0.08, 0.86, 0.07)},
				{"c": Vector3(0.26, 0.62, 0), "s": Vector3(0.08, 0.86, 0.07)},
				{"c": Vector3(0.78, 0.62, 0), "s": Vector3(0.08, 0.86, 0.07)},
				{"c": Vector3(-0.62, 0.4, 0.04), "s": Vector3(0.4, 0.05, 0.02), "color": Color(0.20, 0.20, 0.22)},
				{"c": Vector3(-0.62, 0.9, 0.04), "s": Vector3(0.4, 0.05, 0.02), "color": Color(0.20, 0.20, 0.22)},
			],
		},
	},
	{
		# T419: Futtertrog: Holzkasten mit Mulde. E mit Korn fuellt ihn (hoechstens LivestockTable.TROUGH_CAP); die Tiere im Gehege fressen daraus.
		"id": &"trough", "cat": &"landwirtschaft", "name": "Trog", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"wood": 2}, "unlock": {"art": &"werkbank"}, "color": Color(0.50, 0.34, 0.18),
		"boxes": [
			{"c": Vector3(-0.55, 0.15, 0), "s": Vector3(0.1, 0.3, 0.5)},
			{"c": Vector3(0.55, 0.15, 0), "s": Vector3(0.1, 0.3, 0.5)},
			{"c": Vector3(0, 0.15, -0.2), "s": Vector3(1.2, 0.3, 0.1)},
			{"c": Vector3(0, 0.15, 0.2), "s": Vector3(1.2, 0.3, 0.1)},
			{"c": Vector3(0, 0.04, 0), "s": Vector3(1.1, 0.08, 0.4), "color": Color(0.40, 0.27, 0.14)},
		],
	},
	{
		# T320: Bambusboden (Freischaltung: einmal Bambus im Gepaeck). Masse wie der Holzboden.
		"id": &"bamboofloor", "cat": &"bauen", "name": "Bambusboden", "place": &"floor", "shape": &"box", "stack": true,
		"cost": {&"bamboo": 4}, "unlock": {"art": &"material", "id": &"bamboo"}, "color": Color(0.72, 0.70, 0.34),
		"boxes": [{"c": Vector3(0, 0.125, 0), "s": Vector3(4, 0.25, 4)}],
	},
	{
		# T554: Torfsoden-Wand (Freischaltung: einmal Torf im Gepaeck). Masse und Kollision wie die Holzwand; unter Dach daemmt sie (Frost).
		"id": &"peatwall", "cat": &"bauen", "name": "Torfsoden-Wand", "place": &"wall", "shape": &"box", "stack": true, "support": &"ground_or_stack",
		"cost": {&"peat": 3}, "unlock": {"art": &"material", "id": &"peat"}, "color": Color(0.40, 0.27, 0.16), "material": &"peat",
		"boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(4, 3, 0.25)}],
	},
	{
		# T320: Bambuszaun: Masse wie der Zaun (haelt Tiere im Gehege), senkrechte Halme.
		"id": &"bamboofence", "cat": &"bauen", "name": "Bambuszaun", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"bamboo": 1}, "unlock": {"art": &"material", "id": &"bamboo"}, "color": Color(0.68, 0.72, 0.30),
		"boxes": [
			{"c": Vector3(-0.9, 0.55, 0), "s": Vector3(0.1, 1.1, 0.1)},
			{"c": Vector3(-0.54, 0.5, 0), "s": Vector3(0.07, 1.0, 0.07)},
			{"c": Vector3(-0.18, 0.55, 0), "s": Vector3(0.07, 1.1, 0.07)},
			{"c": Vector3(0.18, 0.5, 0), "s": Vector3(0.07, 1.0, 0.07)},
			{"c": Vector3(0.54, 0.55, 0), "s": Vector3(0.07, 1.1, 0.07)},
			{"c": Vector3(0.9, 0.55, 0), "s": Vector3(0.1, 1.1, 0.1)},
			{"c": Vector3(0, 0.4, 0), "s": Vector3(1.9, 0.08, 0.11), "color": Color(0.55, 0.52, 0.22)},
			{"c": Vector3(0, 0.85, 0), "s": Vector3(1.9, 0.08, 0.11), "color": Color(0.55, 0.52, 0.22)},
		],
	},
	{
		# T320: Floss aus Bambus (Fahrzeug wie das Boot: am Wasser absetzen), langsamer, ohne Segel.
		"id": &"raft", "cat": &"sonstiges", "name": "Floss", "place": &"free", "shape": &"box", "stack": false, "vehicle": true, "support": &"water_edge",
		"cost": {&"bamboo": 10, &"fiber": 4}, "unlock": {"art": &"material", "id": &"bamboo"}, "color": Color(0.68, 0.66, 0.30),
		"boxes": [{"c": Vector3(0, 0.14, 0), "s": Vector3(1.8, 0.22, 2.6)}],
	},
]

## Zusätzliche Rezepte zur Laufzeit (Tech-Tree, Mods, Tests): kommen in dieselbe
## Liste wie ALL und sind sofort baubar, der Bau-Code bleibt unverändert.
static var extra: Array[Dictionary] = []

## T56: Rezepte, die nur als Setzart eines anderen Rezepts vorkommen (nicht in Hotbar/Panel, aber bau-, speicher- und ladbar).
## Ursprung der Wandfackel = Mittelpunkt der Halterung auf der Wandflaeche; lokal +z zeigt von der Wand weg.
const HIDDEN: Array[Dictionary] = [
	{
		"id": &"walltorch", "cat": &"lichtquellen", "name": "Wandfackel", "place": &"free", "shape": &"box", "stack": false, "support": &"wall_mount", "wall_mount": true,
		"cost": {&"wood": 1, &"fiber": 1}, "unlock": {"art": &"werkbank"}, "color": Color(0.42, 0.30, 0.18),
		"boxes": [
			{"c": Vector3(0, 0, 0.02), "s": Vector3(0.14, 0.34, 0.04)},
			{"c": Vector3(0, -0.02, 0.15), "s": Vector3(0.05, 0.05, 0.26)},
			{"c": Vector3(0, 0.28, 0.27), "s": Vector3(0.09, 0.62, 0.09)},
			{"c": Vector3(0, 0.66, 0.27), "s": Vector3(0.17, 0.22, 0.17), "emit": true},
		],
		"light": {"c": Vector3(0, 0.72, 0.3), "energy": 1.4, "range": 9.0, "color": Color(1.0, 0.72, 0.38)},
	},
]

## T323: die zwei Inselbauwerke. Die Kosten haengen an der Insel, auf der gebaut wird (`island`, setzt die Welt beim Aufbau jedes Segments);
## auf anderen Inseln sind sie gesperrt (`islands`). "cost" ist der Wert ausserhalb (Anzeige).
static var island: StringName = &"heimat"
static var _landmarks: Array[Dictionary] = []
const LANDMARKS: Array[Dictionary] = [
	{
		"id": &"lighthouse", "cat": &"bauen", "name": "Leuchtturm", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"cost": {&"stone": 20, &"bamboo": 10}, "cost_by_island": {&"tropen": {&"stone": 20, &"bamboo": 10}, &"nord": {&"stone": 20, &"frost_crystal": 10}},
		"islands": [&"tropen", &"nord"], "island_reason": "nur auf Tropen- oder Nordinseln", "unlock": {"art": &"start"}, "color": Color(0.82, 0.80, 0.74),
		"boxes": [
			{"c": Vector3(0, 0.3, 0), "s": Vector3(3.2, 0.6, 3.2), "color": Color(0.45, 0.43, 0.41)},
			{"c": Vector3(0, 2.1, 0), "s": Vector3(2.4, 3.0, 2.4)},
			{"c": Vector3(0, 5.1, 0), "s": Vector3(2.1, 3.0, 2.1), "color": Color(0.70, 0.22, 0.16)},
			{"c": Vector3(0, 8.1, 0), "s": Vector3(1.8, 3.0, 1.8)},
			{"c": Vector3(0, 9.75, 0), "s": Vector3(2.4, 0.3, 2.4), "color": Color(0.30, 0.30, 0.32)},
			{"c": Vector3(0, 10.9, 0), "s": Vector3(1.2, 1.2, 1.2), "color": Color(1.0, 0.90, 0.55), "emit": true},
			{"c": Vector3(-0.75, 10.9, -0.75), "s": Vector3(0.14, 2.0, 0.14), "color": Color(0.20, 0.20, 0.22)},
			{"c": Vector3(-0.75, 10.9, 0.75), "s": Vector3(0.14, 2.0, 0.14), "color": Color(0.20, 0.20, 0.22)},
			{"c": Vector3(0.75, 10.9, -0.75), "s": Vector3(0.14, 2.0, 0.14), "color": Color(0.20, 0.20, 0.22)},
			{"c": Vector3(0.75, 10.9, 0.75), "s": Vector3(0.14, 2.0, 0.14), "color": Color(0.20, 0.20, 0.22)},
			{"c": Vector3(0, 11.75, 0), "s": Vector3(1.9, 0.5, 1.9), "color": Color(0.70, 0.22, 0.16)},
		],
	},
	{
		# Leiter an der Vorderseite (`rungs`: Abstand der Leiterebene von der Mitte, Hoehe), oben die Plattform (walk) mit Gelaender.
		"id": &"lookout", "cat": &"bauen", "name": "Aussichtsturm", "place": &"free", "shape": &"box", "stack": false, "support": &"ground_or_stack",
		"walk": true, "rungs": {"z": 1.35, "h": 8.8},
		"cost": {&"stone": 20, &"resin": 10}, "cost_by_island": {&"mischwald": {&"stone": 20, &"resin": 10}, &"fels": {&"stone": 20, &"feather": 10}},
		"islands": [&"mischwald", &"fels"], "island_reason": "nur auf Mischwald- oder Felsinseln", "unlock": {"art": &"start"}, "color": Color(0.55, 0.40, 0.22),
		"boxes": [
			{"c": Vector3(-1.15, 4.35, -1.15), "s": Vector3(0.22, 8.7, 0.22), "color": Color(0.36, 0.24, 0.13), "post": true},
			{"c": Vector3(-1.15, 9.575, -1.15), "s": Vector3(0.14, 1.55, 0.14), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(-1.15, 4.35, 1.15), "s": Vector3(0.22, 8.7, 0.22), "color": Color(0.36, 0.24, 0.13), "post": true},
			{"c": Vector3(-1.15, 9.575, 1.15), "s": Vector3(0.14, 1.55, 0.14), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(1.15, 4.35, -1.15), "s": Vector3(0.22, 8.7, 0.22), "color": Color(0.36, 0.24, 0.13), "post": true},
			{"c": Vector3(1.15, 9.575, -1.15), "s": Vector3(0.14, 1.55, 0.14), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(1.15, 4.35, 1.15), "s": Vector3(0.22, 8.7, 0.22), "color": Color(0.36, 0.24, 0.13), "post": true},
			{"c": Vector3(1.15, 9.575, 1.15), "s": Vector3(0.14, 1.55, 0.14), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(0, 8.7, 0), "s": Vector3(2.6, 0.2, 2.6)},
			{"c": Vector3(-1.24, 9.55, 0), "s": Vector3(0.1, 0.12, 2.6), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(1.24, 9.55, 0), "s": Vector3(0.1, 0.12, 2.6), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(0, 9.55, -1.24), "s": Vector3(2.6, 0.12, 0.1), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(-0.87, 9.55, 1.24), "s": Vector3(0.86, 0.12, 0.1), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(0.87, 9.55, 1.24), "s": Vector3(0.86, 0.12, 0.1), "color": Color(0.36, 0.24, 0.13)},
			{"c": Vector3(0, 10.425, 0), "s": Vector3(3.0, 0.15, 3.0), "color": Color(0.55, 0.30, 0.18)},
			{"c": Vector3(-0.3, 4.4, 1.33), "s": Vector3(0.08, 8.8, 0.06), "color": Color(0.36, 0.24, 0.13), "stile": true},
			{"c": Vector3(0.3, 4.4, 1.33), "s": Vector3(0.08, 8.8, 0.06), "color": Color(0.36, 0.24, 0.13), "stile": true},
			{"c": Vector3(0, 0.3, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 0.6, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 0.9, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 1.2, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 1.5, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 1.8, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 2.1, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 2.4, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 2.7, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 3.0, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 3.3, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 3.6, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 3.9, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 4.2, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 4.5, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 4.8, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 5.1, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 5.4, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 5.7, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 6.0, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 6.3, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 6.6, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 6.9, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 7.2, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 7.5, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 7.8, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 8.1, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
			{"c": Vector3(0, 8.4, 1.33), "s": Vector3(0.6, 0.05, 0.04), "color": Color(0.36, 0.24, 0.13), "rung": true},
		],
	},
]

static func set_island(t: StringName) -> void:
	if t == island and not _landmarks.is_empty():
		return
	island = t
	_landmarks = []
	for r: Dictionary in LANDMARKS:
		var c: Dictionary = r.duplicate()
		c["cost"] = (r["cost_by_island"] as Dictionary).get(t, r["cost"])
		_landmarks.append(c)

## T373: die Rezepte im Baumenue (Liste, Zahlentasten, Mausrad): ohne getragene Gueter.
static func menu() -> Array[Dictionary]:
	return list().filter(func(r: Dictionary) -> bool: return not r.get("carried", false))

static func list() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for r: Dictionary in ALL:
		out.append(r)
	if _landmarks.is_empty():
		set_island(island)
	out.append_array(_landmarks)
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
	if r["place"] != &"floor" and r["place"] != &"wall" and r["place"] != &"free":
		return false
	if (r["boxes"] as Array).is_empty() or (r["cost"] as Dictionary).is_empty():
		return false
	for m: StringName in r["cost"]:
		if int(r["cost"][m]) <= 0:
			return false
	return true

static func has_leaf(r: Dictionary) -> bool:
	return r.has("leaf")

## T476: find kopierte bei jedem Aufruf die ganze Liste (list()) und suchte linear: 6 us je Aufruf, und boxes_of/Aim.resolve rufen es je Bauteil und Bild.
## Jetzt je ein Index fuer ALL und HIDDEN (beide const, also nie veraltet), `extra` (zur Laufzeit registriert, Tests leeren es) bleibt eine kleine lineare Suche.
## Reihenfolge wie zuvor: ALL, dann extra, dann HIDDEN; bei doppelter Kennung gewinnt der erste.
static var _idx_all := {}
static var _idx_hidden := {}

static func find(id: StringName) -> Dictionary:
	if _idx_all.is_empty():
		for r: Dictionary in ALL:
			if not _idx_all.has(r["id"]):
				_idx_all[r["id"]] = r
		for r: Dictionary in HIDDEN:
			if not _idx_hidden.has(r["id"]):
				_idx_hidden[r["id"]] = r
	var a: Variant = _idx_all.get(id)
	if a != null:
		return a
	if _landmarks.is_empty():
		set_island(island)
	for r: Dictionary in _landmarks:   # T323: Kosten je Insel, deshalb nicht im festen Index
		if r["id"] == id:
			return r
	for r: Dictionary in extra:
		if r["id"] == id:
			return r
	return _idx_hidden.get(id, {})

## Referenz (so war find bis T475): nur fuer die Pruefung.
static func find_slow(id: StringName) -> Dictionary:
	for r: Dictionary in list():
		if r["id"] == id:
			return r
	for r: Dictionary in HIDDEN:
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
	return bool(r.get("walk", false)) or is_floor(r)

## Flaechiger Boden (ohne Treppe): Gras sperren, Gelaende ausblenden (T66).
static func is_floor(r: Dictionary) -> bool:
	return r["place"] == &"floor" and r["shape"] == &"box"
