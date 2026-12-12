extends RefCounted
## T421: Orte (Fischer-/Einsiedlerhuette, Signalstein, Wrack = Ruins.places). Fundzustand je Spieler bleibt in Pois.places_got.
static func spec() -> Dictionary:
	return {"kind": &"place", "defaults": {"id": &"", "pk": &""}, "owner": "client", "persist": false}

static func collect(w: Node) -> Array:
	var out := []
	var r: Ruins = w.ruins
	if r == null:
		return out
	for s: Dictionary in r.places:
		out.append({"key": str(s["id"]), "seg": r.segment if r.segment != "" else "0_0", "pos": s["pos"], "state": {"id": s["id"], "pk": s["kind"]}})
	return out
