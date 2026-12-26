class_name Items
extends RefCounted

## T412: Gegenstands-Tabelle - die EINZIGE Wahrheit darueber, was ein Ding ist und wo es erscheint. Jede Zeile: id, name, kategorie, stapel, icon, aktion, quelle.
## Die Kategorie legt den Ort fest (ORT_VON): Rohstoff/Verbrauch/Platzierbar -> Inventar, Werkzeug -> Handplatz (nie Inventar), Ausruestung -> Koerperplatz
## (T411), Wissen -> Fundbuch. Ein neuer Gegenstand ist eine Zeile hier plus (bei Verbrauch/Platzierbar) seine Aktion in der UI.
## NICHT hier: Baumodule (data/recipes.gd: Boden, Wand, Feuerstelle ...) - die gehoeren ins Baumenue, nicht ins Gepaeck.
## Pruefung: tools/item_system_check.gd (Vollstaendigkeit, genau ein Ort, nichts Unsichtbares).

enum Kat { ROHSTOFF, WERKZEUG, AUSRUESTUNG, VERBRAUCH, PLATZIERBAR, WISSEN }
enum Ort { INVENTAR, HAND, KOERPER, FUNDBUCH }

const KAT_NAME := {Kat.ROHSTOFF: "Rohstoff", Kat.WERKZEUG: "Werkzeug", Kat.AUSRUESTUNG: "Ausruestung", Kat.VERBRAUCH: "Verbrauch", Kat.PLATZIERBAR: "Platzierbar", Kat.WISSEN: "Wissen"}
const ORT_VON := {Kat.ROHSTOFF: Ort.INVENTAR, Kat.WERKZEUG: Ort.HAND, Kat.AUSRUESTUNG: Ort.KOERPER, Kat.VERBRAUCH: Ort.INVENTAR, Kat.PLATZIERBAR: Ort.INVENTAR, Kat.WISSEN: Ort.FUNDBUCH}
const STAPEL_VON := {Kat.ROHSTOFF: 99, Kat.WERKZEUG: 1, Kat.AUSRUESTUNG: 1, Kat.VERBRAUCH: 10, Kat.PLATZIERBAR: 1, Kat.WISSEN: 0}
const ICON_VON := {Kat.ROHSTOFF: &"material", Kat.WERKZEUG: &"werkzeug", Kat.AUSRUESTUNG: &"kleidung", Kat.VERBRAUCH: &"material", Kat.PLATZIERBAR: &"stueck", Kat.WISSEN: &"notiz"}
const ICON_PX := 18   ## Symbolgroesse im HUD und im Inventar

static func _r(id: StringName, name: String, quelle: String) -> Dictionary:
	return {"id": id, "name": name, "kategorie": Kat.ROHSTOFF, "aktion": "E sammeln/ernten", "quelle": quelle}
static func _v(id: StringName, name: String, aktion: String, quelle: String) -> Dictionary:
	return {"id": id, "name": name, "kategorie": Kat.VERBRAUCH, "aktion": aktion, "quelle": quelle}
static func _p(id: StringName, name: String, aktion: String, quelle: String) -> Dictionary:
	return {"id": id, "name": name, "kategorie": Kat.PLATZIERBAR, "aktion": aktion, "quelle": quelle}
static func _w(id: StringName, name: String, aktion: String, quelle: String) -> Dictionary:
	return {"id": id, "name": name, "kategorie": Kat.WERKZEUG, "aktion": aktion, "quelle": quelle}

static func _a(id: StringName, name: String, aktion: String, quelle: String) -> Dictionary:
	return {"id": id, "name": name, "kategorie": Kat.AUSRUESTUNG, "aktion": aktion, "quelle": quelle}

static var _table := {}

## Alle Zeilen (stapel und icon werden aus der Kategorie ergaenzt, wenn eine Zeile sie nicht selbst setzt).
static func all() -> Dictionary:
	if not _table.is_empty():
		return _table
	var rows: Array[Dictionary] = [
		# --- Rohstoffe (Inventar, Stapel 99)
		_r(&"wood", "Holz", "Ernte: Baeume"), _r(&"stone", "Stein", "Ernte: Felsen"), _r(&"fiber", "Faser", "Ernte: Gras"), _r(&"wax", "Wachs", "Bienenstock"),
		_r(&"resin", "Harz", "Ernte: Baeume (Saison)"), _r(&"honey", "Honig", "Bienenstock"), _r(&"mushroom", "Pilz", "Ernte: Wald (Saison)"), _r(&"ice", "Eiskristall", "Ernte: Schnee"),
		_r(&"bamboo", "Bambus", "Ernte: Tropen"), _r(&"frost_crystal", "Frostkristall", "Fund: Nordinsel, Fels ueber 80 m"), _r(&"peat", "Torf", "Fund: Moorinsel, Seeufer"), _r(&"obsidian", "Obsidian", "Fund: Vulkaninsel, Gipfelzone"), _r(&"shadow_tooth", "Schattenzahn", "Beute: Schattenwesen"), _r(&"wolf_pelt", "Wolfsfell", "Beute: Wolf"),
		_r(&"stone_shard", "Steinsplitter", "Beute: Steinwesen"), _r(&"old_coin", "Alte Muenze", "Beute"), _r(&"rock_heart", "Felsenherz", "Beute: Felsenwesen"), _r(&"armor_plate", "Panzerplatte", "Beute: Krabbenpanzer"), _r(&"frost_pelt", "Frostfell", "Beute: Frostwolf"), _r(&"lizard_skin", "Echsenhaut", "Beute: Sumpfechse"), _r(&"dragon_scale", "Drachenschuppe", "Beute: Drache"), _r(&"ember_stone", "Glutstein", "Beute: Glutgeist - brennt im Schmelzofen wie 20 Holz"),
		_r(&"leather", "Leder", "Rezept: Gerben"), _r(&"clay", "Lehm", "Rezept: Lehm anruehren"), _r(&"retted_flax", "Roestflachs", "Rezept: Flachs roesten"),
		_r(&"sulfur", "Schwefel", "Ernte: Vulkan"), _r(&"coal", "Kohle", "Ernte/Fund"), _r(&"gunpowder", "Schiesspulver", "Rezept: Schiesspulver mischen"),
		_r(&"seed", "Saatgut", "Ernte: Wildkorn"), _r(&"grain", "Korn", "Ernte: Wildkorn, Feld"), _r(&"flour", "Mehl", "Muehle"),
		_r(&"feather", "Feder", "Fund: Vogelnest"), _r(&"jerky", "Trockenfleisch", "Fund: Fischerhuette"), _r(&"salt", "Salz", "Fund: Fischerhuette"), _r(&"plank", "Bretter", "Fund: Wrack"), _r(&"rope", "Tau", "Rezept: Tau drehen"),
		_r(&"fish", "Fisch", "Fang mit dem Fischernetz"), _r(&"egg", "Ei", "Ernte: Huhn im Gehege"), _r(&"milk", "Milch", "Ernte: Ziege im Gehege"), _r(&"wool", "Wolle", "Ernte: Schaf im Gehege (scheren)"), _r(&"barren", "Eisenbarren", "Ernte: Schmelzofen (3 Eisenerz + 1 Holz)"), _r(&"iron_ore", "Eisenerz", "Ernte: Eisenader in Hoehlen (Spitzhacke)"), _r(&"crystal", "Kristall", "Ernte: Kristallader in Hoehlen (Spitzhacke)"), _r(&"arrow", "Pfeile", "Rezept: Pfeile (Bogen)"), _r(&"explosive_arrow", "Explosivpfeile", "Rezept: Explosivpfeile (Werkbank)"), _r(&"waystone_shard", "Heimstein-Splitter", "Fund"),
		_r(&"rosemary", "Rosmarin", "Ernte: Blumenflaechen im Sommer"), _r(&"thyme", "Thymian", "Ernte: Blumenflaechen im Sommer"),
		_r(&"sage", "Salbei", "Ernte: Blumenflaechen im Herbst, im Winter ueber 120 m"), _r(&"mugwort", "Beifuss", "Ernte: Blumenflaechen im Herbst"),
		# --- Verbrauch (Inventar, Stapel 10)
		_v(&"water", "Wasser", "Wasserschlauch fuellen/trinken", "Quelle, See"), _v(&"stew", "Eintopf", "E essen", "Rezept: Eintopf (Feuer)"), _v(&"bread", "Brot", "E essen", "Backofen"),
		_v(&"smoked_fish", "Räucherfisch", "Tab - Gepaeck - Essen: alle Herzen voll", "Rezept: Räucherfisch (Feuer, 1 Fisch + 1 Torf)"),
		_v(&"coconut", "Kokosnuss", "E essen", "Ernte: Palme"), _v(&"herbs", "Kraeuterbuendel", "E essen", "Fund: Einsiedler"),
		# --- Platzierbar (Inventar als Stueck)
		_p(&"pot", "Topf", "Auslegen am Feuer", "Rezept: Topf formen"), _p(&"drachen", "Flugdrache", "Auslegen, E daran", "Rezept: Flugdrache"), _p(&"boat", "Boot", "Auslegen im Wasser", "Bau: Boot"),
		_p(&"schlitten", "Schlitten", "Auslegen im Schnee, E daran", "Bau: Schlitten"),
		# --- Werkzeug (Handplatz, nie Inventar)
		_w(&"axe", "Axt", "Q waehlen, LMB hauen", "Rezept: Werkbank"), _w(&"torch", "Fackel", "Q waehlen, leuchtet nachts", "Rezept: Fackel"), _w(&"bow", "Bogen", "Q waehlen, LMB spannen/schiessen", "Rezept: Werkbank"),
		_w(&"fishnet", "Fischernetz", "Q waehlen, am Wasser LMB auswerfen", "Rezept: 3 Faser + 1 Holz; Fund: Fischerhuette"),
		_w(&"pickaxe", "Spitzhacke", "Q waehlen, E an der Erzader", "Rezept: 2 Holz + 3 Stein (Werkbank)"),
		_w(&"shield", "Schild", "RMB halten", "Rezept: Start"), _w(&"lantern", "Handlaterne", "getragen, leuchtet nachts", "Rezept: Werkbank"), _w(&"climbing", "Kletterausruestung", "getragen, steile Haenge", "Rezept: verwitterte Karte"),
		_w(&"flute", "Floete", "Tab - Gepaeck - Spielen, Ziffern 1-8", "Rezept: Werkbank"),
		# --- Ausruestung (Koerperplatz, T411): K oeffnen, E an/aus
		_a(&"wool_coat", "Wollmantel", "K oeffnen, E an/aus (+3 K)", "Rezept: 4 Faser + 2 Leder (Werkbank)"),
		_a(&"fur_cap", "Fellmuetze", "K oeffnen, E an/aus (+2 K)", "Rezept: 2 Wolfsfell + 1 Faser (Werkbank)"),
		_a(&"wool_gloves", "Wollhandschuhe", "K oeffnen, E an/aus (+1 K)", "Rezept: 2 Faser + 1 Wolfsfell (Werkbank)"),
	]
	for f in Funde.ALL:
		rows.append({"id": f["id"], "name": f["name"], "kategorie": Kat.WISSEN, "aktion": "F1 lesen", "quelle": "Fund"})
	for r in rows:
		var k: int = r["kategorie"]
		if not r.has("stapel"):
			r["stapel"] = STAPEL_VON[k]
		if not r.has("icon"):
			r["icon"] = ICON_VON[k]
		_table[r["id"]] = r
	return _table

static func has(id: StringName) -> bool:
	return all().has(id)

static func get_item(id: StringName) -> Dictionary:
	return all().get(id, {})

## Kategorie oder -1 (unbekannt).
static func kat(id: StringName) -> int:
	return int(all().get(id, {}).get("kategorie", -1))

static func ort(id: StringName) -> int:
	var k := kat(id)
	return int(ORT_VON[k]) if k >= 0 else -1

static func name_of(id: StringName) -> String:
	return str(all().get(id, {}).get("name", id))

## Alle Items einer Kategorie.
static func of_kat(k: int) -> Array[StringName]:
	var out: Array[StringName] = []
	for id: StringName in all():
		if int(all()[id]["kategorie"]) == k:
			out.append(id)
	return out

## Werkzeuge gehoeren in den Handplatz: Inventory.add leitet sie dorthin um (HandTool.grant).
static func goes_to_hand(id: StringName) -> bool:
	return kat(id) == Kat.WERKZEUG
