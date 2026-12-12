extends RefCounted
## T421: Orte (Fischer-/Einsiedlerhuette, Signalstein, Wrack). Die Orte selbst entstehen aus dem Seed (Ruins.places); das Register ist die EINZIGE Stelle
## fuer ihren Spielzustand: got (einmalige Gueter genommen) und regrow (Spieltag der letzten Entnahme nachwachsender Gueter, -1 = nie).
## Gespeichert wird nur Geaendertes (sparse), aufgelegt wird auf die vom Seed gesetzten Orte (merge). savegame.gd/world.gd kennen den Zustand nicht mehr.
static func spec() -> Dictionary:
	return {"kind": &"place", "defaults": {"id": &"", "pk": &"", "got": false, "regrow": -1.0}, "owner": "client", "persist": true, "merge": true, "sparse": true}
