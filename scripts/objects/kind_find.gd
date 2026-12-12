extends RefCounted
## T421: Fundstellen (jeder Punkt mit Fundstueck; geborgen oder nicht steht in Pois.taken).
static func spec() -> Dictionary:
	return {"kind": &"find", "defaults": {"fund": &"", "taken": false}, "owner": "client", "persist": true}

static func collect(w: Node) -> Array:
	var out := []
	var r: Ruins = w.ruins
	if r == null:
		return out
	for s: Dictionary in r.all_sites():
		if s.get("fund", &"") != &"":
			out.append({"key": str(s["id"]), "seg": r.segment if r.segment != "" else "0_0", "pos": s["pos"],
				"state": {"fund": s["fund"], "taken": w.pois.is_looted(s["id"]) if w.pois != null else false}})
	return out
