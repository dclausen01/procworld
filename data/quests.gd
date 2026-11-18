class_name Quests
extends RefCounted

## Quests als reine Daten (T33). Ein Schritt reagiert auf ein Ereignis:
##   on      Ereignisart: &"harvest" (kind, amount), &"place" (recipe), &"discover" (poi), &"loot" (fund: ID des Fundstuecks)
##   <Filter> weitere Felder (ausser on/amount/text) muessen im Ereignis gleich sein
##   amount  wie oft/wie viel (Standard 1); Ereignisse mit `amount` zaehlen ihre Menge
##   text    Anzeigetext des Schritts
## Die Schritte laufen nacheinander; Ereignisse fuer spaetere Schritte zaehlen nicht vorab.
## Es gibt KEINE Belohnungs- oder Freischaltlogik: ein Quest zeigt nur Fortschritt.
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

const EVENT_KINDS := [&"harvest", &"place", &"discover", &"loot"]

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
