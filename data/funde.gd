class_name Funde
extends RefCounted

## Fundstuecke als reine Daten (docs/tech-tree.md). Sie sind KEIN Material und zaehlen nicht ins Inventar; der Spielstand
## fuehrt sie unter `funde`. Ruine Nr. i traegt das i-te Fundstueck dieser Liste (jedes ist einmalig); Ruinen jenseits
## der Liste haben keins. Das Einsammeln schaltet in T33 nichts frei (die Freischaltlogik folgt in T36).
const ALL := [
	{"id": &"verwitterter_plan", "name": "Verwitterter Plan", "stage": 2},
	{"id": &"alte_werkzeugkiste", "name": "Alte Werkzeugkiste", "stage": 3},
]

static func find(id: StringName) -> Dictionary:
	for f: Dictionary in ALL:
		if f["id"] == id:
			return f
	return {}

static func name_of(id: StringName) -> String:
	return find(id).get("name", str(id))
