extends SceneTree

## T136: Der Hinweis zeigt auf die naechste Ruine MIT Fundstueck; leere Ruinen melden sich genau einmal. Seed 1337 (Hub-Seed), Welt wie im Spiel.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var pois: Pois = w.pois
	var sites: Array[Dictionary] = pois.ruins.all_sites()
	var with_fund := sites.filter(func(s): return s["fund"] != &"")
	print("INFO Ruinen/Landmarken %d, mit Fundstueck %d" % [sites.size(), with_fund.size()])
	var r0: Dictionary = {}
	for s in sites:
		if s["id"] == &"ruin_0":
			r0 = s
	# Hinweis vom Spawn aus
	var p: Vector3 = w.player.position
	var nearest_any := {}
	var nd := 1e18
	for s in sites:
		var d := Vector2(s["pos"].x - p.x, s["pos"].z - p.z).length()
		if d < nd:
			nd = d
			nearest_any = s
	var hint := pois.hint_from(p)
	print("INFO Spieler (%.0f, %.0f); naechste Ruine ueberhaupt: %s (%.0f, %.0f) Fund '%s'; Hinweis: %s" % [p.x, p.z, nearest_any["id"], nearest_any["pos"].x, nearest_any["pos"].z, nearest_any["fund"], str(hint)])
	check("Hinweis zielt auf eine Ruine mit Fundstueck", not hint.is_empty() and (hint["id"] as StringName) != &"" and not pois.is_looted(hint["id"]), str(hint.get("id")))
	var nearest_with := {}
	var nwd := 1e18
	for s in with_fund:
		if pois.discovered_ids.has(s["id"]):
			continue
		var d := Vector2(s["pos"].x - p.x, s["pos"].z - p.z).length()
		if d < nwd:
			nwd = d
			nearest_with = s
	check("Hinweis == naechste Ruine mit Fundstueck (Position +-1 m)", not hint.is_empty() and Vector2(hint["pos"].x - nearest_with["pos"].x, hint["pos"].z - nearest_with["pos"].z).length() <= 1.0, "%s bei (%.0f, %.0f)" % [nearest_with["id"], nearest_with["pos"].x, nearest_with["pos"].z])
	# Tutorial-Ruine ruin_0 hat das Fundstueck (Hub-Seed 1337)
	check("ruin_0 ist die Tutorial-Ruine mit verwittertem Plan", not r0.is_empty() and r0["fund"] == &"verwitterter_plan" and r0["tutorial"] == true, "bei (%.0f, %.0f)" % [r0["pos"].x, r0["pos"].z])
	var from_r0 := pois.hint_from(Vector3(r0["pos"].x + 400.0, 0, r0["pos"].z))
	print("INFO Hinweis aus 400 m Osten von ruin_0: ", from_r0)
	# nur eine leere Ruine als naechste: Hinweis darf sie nie nennen
	var empties := sites.filter(func(s): return s["fund"] == &"")
	var named_empty := false
	for e in empties:
		var h := pois.hint_from(Vector3(e["pos"].x + 5.0, 0, e["pos"].z))
		if not h.is_empty() and h["id"] == e["id"]:
			named_empty = true
	check("auch direkt neben einer leeren Ruine nennt der Hinweis nie diese (%d leere)" % empties.size(), not named_empty, "")
	# schon geleerte Ruine wird uebersprungen
	var h1 := pois.hint_from(Vector3(r0["pos"].x + 30.0, 0, r0["pos"].z))
	pois.funde[&"verwitterter_plan"] = true
	var h2 := pois.hint_from(Vector3(r0["pos"].x + 30.0, 0, r0["pos"].z))
	check("geleerte Ruine (ruin_0) wird uebersprungen", h1.get("id") == &"ruin_0" and h2.get("id") != &"ruin_0", "%s -> %s" % [h1.get("id"), h2.get("id")])
	pois.funde.erase(&"verwitterter_plan")
	# leere Ruine: genau einmal
	var told := []
	pois.empty_ruin_near.connect(func(id): told.append(id))
	var e0: Dictionary = empties[0]
	var far := Vector3(e0["pos"].x + 30.0, 0, e0["pos"].z)
	var near := Vector3(e0["pos"].x + 8.0, 0, e0["pos"].z)
	pois.poll_empty(far)
	var n_far := told.size()
	pois.poll_empty(near)
	pois.poll_empty(near)
	pois.poll_empty(far)
	pois.poll_empty(near)
	check("leere Ruine: bei 30 m nichts, bei 8 m genau EINE Meldung, nie wieder", n_far == 0 and told.size() == 1 and told[0] == e0["id"], "%d Meldungen" % told.size())
	var rn := pois.poll_empty(Vector3(r0["pos"].x + 3.0, 0, r0["pos"].z))
	check("Ruine MIT Fundstueck meldet sich nicht als leer", rn.is_empty(), "")
	quit(1 if fails > 0 else 0)
