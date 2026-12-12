extends RefCounted
## T421: Kreaturen (Creatures.list); Leben und Bewegung fuehrt der Hub, hier Art und Heimat.
static func spec() -> Dictionary:
	return {"kind": &"creature", "defaults": {"ck": &""}, "owner": "hub", "persist": false}

static func collect(w: Node) -> Array:
	var out := []
	var c: Creatures = w.creatures
	if c == null:
		return out
	var seg: String = w.builder.seg if w.builder != null else "0_0"
	for i in c.list.size():
		out.append({"key": str(i), "seg": seg, "pos": c.list[i]["pos"], "state": {"ck": Creatures.kind_of(c.list[i])}})
	return out
