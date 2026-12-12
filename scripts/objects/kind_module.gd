extends RefCounted
## T421: Module (Builder.pieces). Bau und Abbau laufen weiter im Builder; hier die gemeinsame Sicht.
static func spec() -> Dictionary:
	return {"kind": &"module", "defaults": {"id": &"", "rot": 0}, "owner": "hub", "persist": true}

static func collect(w: Node) -> Array:
	var out := []
	var b: Builder = w.builder
	if b == null:
		return out
	for p: Dictionary in b.pieces:
		out.append({"key": str(p["uid"]), "seg": str(p.get("seg", b.seg)), "pos": p["pos"], "state": {"id": p["id"], "rot": int(p["rot"])}})
	return out
