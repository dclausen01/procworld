extends RefCounted
## T421: Ruinen, Landmarken, Zusatzpunkte (alles aus Ruins.sites/landmarks/extras) - abgeleitet aus dem Seed, nicht gespeichert.
static func spec() -> Dictionary:
	return {"kind": &"poi", "defaults": {"id": &"", "pk": &"ruin"}, "owner": "client", "persist": false}

static func collect(w: Node) -> Array:
	var out := []
	var r: Ruins = w.ruins
	if r == null:
		return out
	for s: Dictionary in r.sites + r.landmarks + r.extras:
		out.append({"key": str(s["id"]), "seg": r.segment if r.segment != "" else "0_0", "pos": s["pos"], "state": {"id": s["id"], "pk": s.get("kind", &"ruin")}})
	return out
