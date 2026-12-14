extends RefCounted
## T418 Teil B: Erzadern in Hoehlen. Die Adern selbst entstehen aus dem Seed (Caves._veins); das Register ist die EINZIGE Stelle fuer ihren Zustand: `left` (Ernten uebrig, 3 am Anfang).
## Hub-autoritativ (T422, Authority.HUB_ONLY): im Koop bucht der Hub jede Ernte genau einmal (ore_mine), solo schreibt der Client selbst (who = &"solo").
## Gespeichert wird nur Geaendertes (sparse), aufgelegt wird auf die vom Seed gesetzten Adern (merge).
static func spec() -> Dictionary:
	return {"kind": &"ore", "defaults": {"cave": 0, "vein": 0, "ore": &"", "left": 3}, "owner": "hub", "persist": true, "merge": true, "sparse": true}
