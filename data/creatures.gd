class_name CreatureTable
extends RefCounted

## T425: Kreaturen als Datentabelle - EINE Wahrheit je Art. Die Zahlen sind die bisherigen aus creatures.gd / loot.gd / island_enemies.gd (nichts erfunden);
## creatures.gd leitet seine Konstanten (HP, R_HP, ..., ARROW_DODGE, BODY_H, BODY_COLOR, PACK/FLEE/SEEK_KINDS) und Loot.TABLE von hier ab.
## Eine neue Art ist eine Zeile hier (Rahmen `ai`: welcher vorhandene Ablauf sie steuert; &"" = Nachtkreatur-Ablauf, also streifen/verfolgen/schlagen nach den
## Zahlen der Zeile). Verhaltensmarker sind Felder, keine Sonderklassen: panzer_vorn, rudel, lauern, fliegen, feuer, boss.
##
## Felder:
##   name, leben, groesse (Koerperhoehe m), farbe, ai (&"" | &"runner" | &"guard" | &"wolf" | &"giant")
##   tempo {streifen_tag, streifen_nacht, jagd_tag, jagd_nacht} (m/s; was die Art nicht kennt, fehlt)
##   sicht {tag, nacht} (m), revier (m), verlust (m: Verfolgung endet jenseits)
##   ausweichen (Pfeil, 0..1), ausweichen_nahkampf (Hieb, 0..1), ausweich_sicht (m)
##   angriff {art, schaden (Herzen, Variante B), reichweite (m), pause (s)}
##   beute [[item, min, max, chance]], inseln [Inseltypen mit Bestand], verhalten (&"passiv"|&"wehrhaft"|&"jagend"), nachts (nur nachts da), wasser (watet)
##   Marker: rudel, flucht (laeuft bei 25 % Leben weg), sucht (geht zur letzten Sichtung), panzer_vorn, lauern, fliegen, feuer, boss
## Ausweichen (Pfeil): Korridor 0,25-0,33; ZWEI benannte Ausnahmen (T437, Dennis 13.12.2026): Schattenwolf 0,45, Riese 0,05. Regel und Begruendung: docs/KREATUREN.md.

## T437: Ausweich-Regel. Jede Art liegt im Korridor ODER steht mit genau diesem Wert in der Ausnahmeliste (Wert + Begruendung). Eine neue Art mit z. B. 0,40
## ohne Eintrag macht creature_table_check rot (dodge_violations).
const DODGE_CORRIDOR := [0.25, 0.33]
const DODGE_EXCEPTIONS := {
	&"wolf": [0.45, "Flinkster Gegner (Jagdtempo 5 m/s): weicht oefter aus als der Korridor erlaubt"],
	&"giant": [0.05, "Traeger Koloss: weicht fast nie aus, ist aber nicht unfehlbar (vorher 0)"],
	&"dragon": [0.0, "T335: Boss - weicht nie aus (Balance: genau 150 Stahlbogen-Treffer)"],
}

## Arten (Tabelle + Laufzeitzeilen), die weder im Korridor liegen noch mit ihrem Wert in der Ausnahmeliste stehen: Text je Verstoss.
static func dodge_violations() -> Array:
	var out := []
	for k in kinds():
		var d := float(row(k)["ausweichen"])
		var in_corridor: bool = d >= float(DODGE_CORRIDOR[0]) - 1e-9 and d <= float(DODGE_CORRIDOR[1]) + 1e-9
		var exc: bool = DODGE_EXCEPTIONS.has(k) and absf(float(DODGE_EXCEPTIONS[k][0]) - d) < 1e-9
		if not in_corridor and not exc:
			out.append("%s %.2f" % [str(k) if str(k) != "" else "nacht", d])
	return out

const ALL_ISLES := [&"heimat", &"mischwald", &"nord", &"tropen", &"fels", &"moor", &"vulkan"]

const BASE := {   ## Marker-Vorgaben: jede Zeile erbt sie, bevor ihre eigenen Felder gelten
	"rudel": false, "flucht": false, "sucht": false, "panzer_vorn": false, "lauern": false, "fliegen": false, "feuer": false, "boss": false,
	"nachts": false, "wasser": false, "ausweichen_nahkampf": 0.0,
}

const ROWS := {
	&"": {
		"name": "Nachtkreatur", "leben": 6, "groesse": 1.8, "farbe": Color(0.06, 0.06, 0.09), "ai": &"",
		"tempo": {"streifen_tag": 0.7, "streifen_nacht": 1.8, "jagd_tag": 1.4, "jagd_nacht": 3.4},
		"sicht": {"tag": 5.0, "nacht": 22.0}, "revier": 18.0, "verlust": 30.0,
		"ausweichen": 0.25, "ausweich_sicht": 22.0,
		"angriff": {"art": &"schlag", "schaden": 1, "reichweite": 1.7, "pause": 1.3},
		"beute": [[&"shadow_tooth", 1, 1, 1.0]],
		"inseln": ALL_ISLES, "verhalten": &"jagend",
		"rudel": true, "flucht": true, "sucht": true,
	},
	&"runner": {
		"name": "Steinlaeufer", "leben": 10, "groesse": 0.9, "farbe": Color(0.42, 0.41, 0.40), "ai": &"runner",
		"tempo": {"jagd_tag": 1.5, "jagd_nacht": 3.0},
		"sicht": {"tag": 10.0, "nacht": 22.0}, "revier": 25.0,
		"ausweichen": 0.33, "ausweichen_nahkampf": 0.4, "ausweich_sicht": 22.0,
		"angriff": {"art": &"sprung", "schaden": 2, "reichweite": 1.6, "pause": 1.0},
		"beute": [[&"stone_shard", 2, 2, 1.0]],
		"inseln": ALL_ISLES, "verhalten": &"jagend",
		"rudel": true, "flucht": true, "sucht": true,
	},
	&"guard": {
		"name": "Ruinenwaechter", "leben": 14, "groesse": 2.6, "farbe": Color(0.46, 0.47, 0.43), "ai": &"guard",
		"tempo": {"jagd_tag": 1.2, "jagd_nacht": 1.2},
		"sicht": {"tag": 40.0, "nacht": 40.0}, "revier": 40.0,
		"ausweichen": 0.25, "ausweich_sicht": 40.0,
		"angriff": {"art": &"kegel", "schaden": 2, "reichweite": 3.0, "pause": 2.5},
		"beute": [[&"old_coin", 1, 1, 1.0]],
		"inseln": ALL_ISLES, "verhalten": &"wehrhaft",
	},
	&"wolf": {
		"name": "Schattenwolf", "leben": 8, "groesse": 0.9, "farbe": Color(0.10, 0.10, 0.14), "ai": &"wolf",
		"tempo": {"streifen_tag": 1.6, "streifen_nacht": 1.6, "jagd_tag": 5.0, "jagd_nacht": 5.0},
		"sicht": {"nacht": 22.0}, "revier": 40.0, "verlust": 35.0,
		"ausweichen": 0.45, "ausweich_sicht": 22.0,
		"angriff": {"art": &"biss", "schaden": 2, "reichweite": 2.2, "pause": 1.5},
		"beute": [[&"wolf_pelt", 1, 1, 1.0]],
		"inseln": [&"heimat", &"mischwald", &"fels", &"moor"], "verhalten": &"jagend", "nachts": true,
		"rudel": true, "flucht": true, "sucht": true,
	},
	&"giant": {
		"name": "Bergriese", "leben": 40, "groesse": 4.5, "farbe": Color(0.38, 0.33, 0.28), "ai": &"giant",
		"tempo": {"jagd_tag": 0.8, "jagd_nacht": 0.8},
		"sicht": {"tag": 25.0, "nacht": 25.0}, "revier": 40.0, "verlust": 35.0,
		"ausweichen": 0.05, "ausweich_sicht": 25.0,
		"angriff": {"art": &"stampfen", "schaden": 3, "reichweite": 6.0, "pause": 2.0},
		"beute": [[&"rock_heart", 1, 1, 1.0]],
		"inseln": ALL_ISLES, "verhalten": &"wehrhaft", "sucht": true,
	},
	&"crab": {   # T330: Krabbenpanzer (Nachtkreatur-Ablauf; Panzer vorn, Drehung 90 Grad/s, Strand)
		"name": "Krabbenpanzer", "leben": 12, "groesse": 0.7, "farbe": Color(0.72, 0.30, 0.16), "ai": &"crab",
		"tempo": {"streifen_tag": 0.6, "streifen_nacht": 0.6, "jagd_tag": 1.5, "jagd_nacht": 1.5},
		"sicht": {"tag": 10.0, "nacht": 10.0}, "revier": 12.0, "verlust": 16.0,
		"ausweichen": 0.25, "ausweich_sicht": 10.0,
		"angriff": {"art": &"zange", "schaden": 1, "reichweite": 1.5, "pause": 1.5},
		"beute": [[&"armor_plate", 1, 1, 1.0]],
		"inseln": [&"tropen"], "verhalten": &"jagend", "panzer_vorn": true, "rudel": true,
	},
	&"frostwolf": {   # T331: Werte des Schattenwolfs (T153), aber auch tags wach; Ausweichen im Korridor (T437)
		"name": "Frostwolf", "leben": 8, "groesse": 0.9, "farbe": Color(0.74, 0.78, 0.84), "ai": &"wolf",
		"tempo": {"streifen_tag": 1.6, "streifen_nacht": 1.6, "jagd_tag": 5.0, "jagd_nacht": 5.0},
		"sicht": {"tag": 15.0, "nacht": 22.0}, "revier": 60.0, "verlust": 35.0,
		"ausweichen": 0.33, "ausweich_sicht": 22.0,
		"angriff": {"art": &"biss", "schaden": 2, "reichweite": 2.2, "pause": 1.5},
		"beute": [[&"frost_pelt", 1, 1, 1.0]],
		"inseln": [&"nord"], "verhalten": &"jagend",
		"rudel": true, "flucht": true, "sucht": true,
	},
	&"alpha": {   # T331: Leitwolf - groesser (x 1,25), heult beim Entdecken; faellt er, flieht das Rudel
		"name": "Leitwolf", "leben": 12, "groesse": 1.125, "farbe": Color(0.60, 0.66, 0.76), "ai": &"wolf",
		"tempo": {"streifen_tag": 1.6, "streifen_nacht": 1.6, "jagd_tag": 5.0, "jagd_nacht": 5.0},
		"sicht": {"tag": 15.0, "nacht": 22.0}, "revier": 60.0, "verlust": 35.0,
		"ausweichen": 0.33, "ausweich_sicht": 22.0,
		"angriff": {"art": &"biss", "schaden": 2, "reichweite": 2.2, "pause": 1.5},
		"beute": [[&"frost_pelt", 1, 1, 1.0]],
		"inseln": [&"nord"], "verhalten": &"jagend",
		"rudel": true, "flucht": true, "sucht": true,
	},
	&"lizard": {   # T332: Sumpfechse - lauert im Flachwasser (eigener Ablauf)
		"name": "Sumpfechse", "leben": 12, "groesse": 0.5, "farbe": Color(0.24, 0.32, 0.12), "ai": &"lizard",
		"tempo": {"streifen_tag": 1.0, "streifen_nacht": 1.0, "jagd_tag": 1.0, "jagd_nacht": 1.0, "wasser": 4.0},
		"sicht": {"tag": 10.0, "nacht": 10.0}, "revier": 20.0, "verlust": 16.0,
		"ausweichen": 0.25, "ausweich_sicht": 10.0,
		"angriff": {"art": &"schnappen", "schaden": 2, "reichweite": 2.0, "pause": 1.5},
		"beute": [[&"lizard_skin", 1, 1, 1.0]],
		"inseln": [&"moor", &"tropen"], "verhalten": &"jagend", "lauern": true, "wasser": true,
	},
	&"eagle": {   # T333: Klippenadler - kreist ueber den Klippen der Felsinsel (eigener Ablauf)
		"name": "Klippenadler", "leben": 6, "groesse": 0.4, "farbe": Color(0.34, 0.24, 0.14), "ai": &"eagle",
		"tempo": {"streifen_tag": 9.0, "streifen_nacht": 9.0, "jagd_tag": 9.0, "jagd_nacht": 9.0, "sturz": 22.0},
		"sicht": {"tag": 30.0, "nacht": 30.0}, "revier": 40.0, "verlust": 45.0,
		"ausweichen": 0.25, "ausweich_sicht": 45.0,
		"angriff": {"art": &"sturz", "schaden": 2, "reichweite": 1.5, "pause": 8.0},
		"beute": [[&"feather", 1, 1, 1.0]],
		"inseln": [&"fels"], "verhalten": &"jagend", "fliegt": true,
	},
	&"ember": {   # T334: Glutgeist - nur auf dem Vulkan, Feuerstoss in die Flaeche (eigener Ablauf; ohne Inselfaktoren, die Werte gelten so)
		"name": "Glutgeist", "leben": 10, "groesse": 1.0, "farbe": Color(1.0, 0.42, 0.06), "ai": &"ember",
		"tempo": {"streifen_tag": 1.0, "streifen_nacht": 1.0, "jagd_tag": 2.0, "jagd_nacht": 2.0},
		"sicht": {"tag": 12.0, "nacht": 12.0}, "revier": 30.0, "verlust": 22.0,
		"ausweichen": 0.25, "ausweich_sicht": 12.0,
		"angriff": {"art": &"feuer", "schaden": 2, "reichweite": 4.0, "pause": 3.0},
		"beute": [[&"ember_stone", 1, 1, 1.0]],
		"inseln": [&"vulkan"], "verhalten": &"jagend", "leuchtet": true,
	},
	&"dragon": {   # T335: der Drache im Krater (eigener Ablauf in scripts/dragon.gd, ohne Insel- und Variantenfaktoren)
		"name": "Drache", "leben": 750, "groesse": 3.5, "farbe": Color(0.48, 0.07, 0.04), "ai": &"dragon",
		"tempo": {"streifen_tag": 4.0, "streifen_nacht": 4.0, "jagd_tag": 4.0, "jagd_nacht": 4.0, "flug": 14.0},
		"sicht": {"tag": 60.0, "nacht": 60.0}, "revier": 60.0, "verlust": 110.0,
		"ausweichen": 0.0, "ausweich_sicht": 60.0,
		"angriff": {"art": &"feuer", "schaden": 3, "reichweite": 9.0, "pause": 5.0},
		"beute": [[&"dragon_scale", 5, 5, 1.0]],
		"inseln": [&"vulkan"], "verhalten": &"jagend", "fliegt": true,
	},
}

## Zeilen zur Laufzeit (Pruefungen, spaetere Arten per Datei): kind -> Zeile. Nur Tabellenzeilen, kein Code.
static var extra := {}

static func has(kind: StringName) -> bool:
	return ROWS.has(kind) or extra.has(kind)

static func kinds() -> Array:
	var out := ROWS.keys()
	for k in extra.keys():
		if not out.has(k):
			out.append(k)
	return out

## Zeile der Art mit Vorgaben (BASE) aufgefuellt; unbekannte Art = Nachtkreatur.
static func row(kind: StringName) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var src: Dictionary = extra[kind] if extra.has(kind) else (ROWS[kind] if ROWS.has(kind) else ROWS[&""])   # Laufzeitzeilen ueberschreiben (Pruefungen)
	var out := BASE.duplicate()
	out.merge(src, true)
	if ROWS.has(kind) or extra.has(kind):
		_cache[kind] = out
	return out

static var _cache := {}   ## fertig zusammengesetzte Zeilen (je Bild viele Abfragen); add_row/remove_row leeren ihn

static func add_row(kind: StringName, r: Dictionary) -> void:
	var base: Dictionary = ROWS[r.get("ai", &"")] if ROWS.has(r.get("ai", &"")) else ROWS[&""]
	var merged := base.duplicate(true)
	merged.merge(r, true)
	extra[kind] = merged
	_cache.erase(kind)

static func remove_row(kind: StringName) -> void:
	extra.erase(kind)
	_cache.erase(kind)

static func marker(kind: StringName, name: String) -> bool:
	return bool(row(kind).get(name, false))

static func hp(kind: StringName) -> int:
	return int(row(kind)["leben"])

static func dodge(kind: StringName) -> float:
	return float(row(kind)["ausweichen"])
