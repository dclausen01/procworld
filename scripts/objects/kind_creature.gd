extends RefCounted
## T433: Kreaturen im Register. Jede Kreatur hat EINEN Datensatz: der State des Objekts ist derselbe Dictionary, auf dem Creatures arbeitet
## (`Creatures.list` ist nur die geordnete Sicht darauf). Heimat = Objektposition; die laufende Position steht im State und kommt vom Hub.
## Der Hub bleibt autoritativ fuer Leben und Tod (owner hub): apply_hub ueberschreibt den geladenen Zustand.
## Gespeichert wird nur, was sich geaendert hat (tot oder verletzt): hp, tot, Rest der Wiederkehr; alles andere entsteht aus dem Seed.
static func spec() -> Dictionary:
	return {"kind": &"creature", "defaults": {}, "owner": "hub", "persist": true, "merge": true, "ref": true}

static func save_state(o: Dictionary) -> Dictionary:
	var cr: Dictionary = o["state"]
	var dead: bool = cr.get("state", &"") == &"dead"
	var hp := float(cr.get("hp", 0.0))
	if not dead and hp >= float(cr.get("hp0", hp)) - 0.0001:
		return {}
	return {"hp": snappedf(hp, 0.01), "dead": dead, "respawn": snappedf(float(cr.get("respawn", 0.0)), 0.01)}

static func load_state(o: Dictionary, saved: Dictionary) -> void:
	var cr: Dictionary = o["state"]
	cr["hp"] = float(saved.get("hp", cr.get("hp", 1.0)))
	if saved.get("dead", false):
		cr["state"] = &"dead"
		cr["atk"] = &""
		cr["respawn"] = float(saved.get("respawn", 0.0))
