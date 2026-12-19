class_name Quests
extends RefCounted

## Quests als reine Daten (T33). Ein Schritt reagiert auf ein Ereignis:
##   on      Ereignisart: &"harvest" (kind, amount), &"place" (recipe), &"discover" (poi), &"loot" (fund: ID des Fundstuecks)
##   <Filter> weitere Felder (ausser on/amount/text) muessen im Ereignis gleich sein
##   amount  wie oft/wie viel (Standard 1); Ereignisse mit `amount` zaehlen ihre Menge
##   text    Anzeigetext des Schritts
## T468: jeder Schritt zaehlt fuer sich, in beliebiger Reihenfolge; fertig ist der Quest, wenn alle Schritte erledigt sind.
## Das Tutorial (ALL) hat keine Belohnung. T322: Inselaufgaben (ISLAND) haben `segment_type` (Inseltyp, der sie anbietet) und `reward`
## {art: heart, sonst: Veredelung} oder {art: item, id: Veredelung}; Ereignisse dazu: &"kill" (kind), &"craft" (recipe), &"catch".
const ALL := [
	{
		"id": &"tutorial", "title": "Erste Schritte",
		"steps": [
			{"on": &"harvest", "kind": &"wood", "amount": 8, "text": "Sammle Holz"},
			{"on": &"harvest", "kind": &"stone", "amount": 4, "text": "Sammle Stein"},
			{"on": &"place", "recipe": &"floor", "amount": 1, "text": "Baue einen Boden (B, Ziffer 1)"},
			{"on": &"discover", "poi": &"ruin", "text": "Finde die Ruine"},
			{"on": &"loot", "text": "Nimm ein Fundstueck mit (E)"},
		],
	},
]

const EVENT_KINDS := [&"harvest", &"place", &"discover", &"loot", &"kill", &"craft", &"catch"]

const ISLAND := [
	{"id": &"insel_nord", "title": "Jagd im Eis", "segment_type": &"nord", "reward": {"art": &"heart", "sonst": &"frost_string"},
		"steps": [{"on": &"kill", "kind": &"frostwolf", "amount": 3, "text": "Erlege Frostwoelfe"}]},
	{"id": &"insel_mischwald", "title": "Kraeuterkueche", "segment_type": &"mischwald", "reward": {"art": &"item", "id": &"fletching"},
		"steps": [{"on": &"craft", "recipe": &"herb_stew", "amount": 2, "text": "Koche Kraeuter-Eintopf"}]},
	{"id": &"insel_tropen", "title": "Fangtag", "segment_type": &"tropen", "reward": {"art": &"item", "id": &"lizard_grip"},
		"steps": [{"on": &"catch", "amount": 5, "text": "Fange Fische"}]},
	{"id": &"insel_fels", "title": "Herr der Klippen", "segment_type": &"fels", "reward": {"art": &"item", "id": &"armor_plating"},
		"steps": [{"on": &"kill", "kind": &"eagle", "amount": 2, "text": "Erlege Steinadler"}]},
	{"id": &"insel_moor", "title": "Im Sumpf", "segment_type": &"moor", "reward": {"art": &"item", "id": &"frost_cover"},
		"steps": [{"on": &"kill", "kind": &"lizard", "amount": 4, "text": "Erlege Sumpfechsen"}]},
	{"id": &"insel_vulkan", "title": "Glut ersticken", "segment_type": &"vulkan", "reward": {"art": &"item", "id": &"ember_blade"},
		"steps": [{"on": &"kill", "kind": &"ember", "amount": 3, "text": "Erlege Glutgeister"}]},
]

static func for_island(isle: StringName) -> Dictionary:
	for q: Dictionary in ISLAND:
		if q["segment_type"] == isle:
			return q
	return {}

static func find(id: StringName) -> Dictionary:
	for q: Dictionary in ALL:
		if q["id"] == id:
			return q
	return {}

static func valid(q: Dictionary) -> bool:
	for key in ["id", "title", "steps"]:
		if not q.has(key):
			return false
	var steps: Array = q["steps"]
	if steps.is_empty():
		return false
	for s: Dictionary in steps:
		if not s.has("on") or not s.has("text") or not (s["on"] in EVENT_KINDS):
			return false
		if s.has("amount") and int(s["amount"]) <= 0:
			return false
	return true
