extends SceneTree

## T118 (Client): Ein bestaetigtes, spaeter zurueckgenommenes Modul ("retracted") verschwindet und das Material kommt zurueck ins lokale Inventar.
## Ohne Hubverbindung: ein nicht verbundener HubLink und eine Scheinbegruessung genuegen fuer _setup_mp().
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	var t := 0
	while w.player == null and t < 3000:
		await process_frame
		t += 1
	w.hub = HubLink.new()
	w.add_child(w.hub)
	w._hub_welcome = {"modules": [], "next_uid": 0, "players": [], "time": {"day": 0, "hour": 9.0}}
	w._setup_mp()
	w.inventory.items.clear()
	w.inventory.add(&"wood", 10)
	var piece := {"uid": 5, "id": &"floor", "pos": Vector3(10, w.terrain.height_at(10, 10), 10), "rot": 0, "by": "Anna#aaaa1111"}
	w.builder.apply_net_place(piece, true)   # vom Hub bestaetigt, Kosten abgezogen
	var after_place: int = w.inventory.count(&"wood")
	check("bestaetigtes Modul steht, Holz abgezogen", not w.builder.piece_by_uid(5).is_empty() and after_place < 10, "Holz %d" % after_place)
	w._on_hub_message({"t": "module", "ok": false, "op": "place", "uid": 5, "retracted": true, "reason": "Konflikt mit einer fremden Aenderung: Zelle ist schon belegt"})
	check("Rueckzug: Modul ist weg", w.builder.piece_by_uid(5).is_empty(), "")
	check("Rueckzug: Material zurueck im Inventar", w.inventory.count(&"wood") == 10, "Holz %d" % w.inventory.count(&"wood"))
	check("Rueckzug: Grund im HUD", "Konflikt" in w.ui._flash, w.ui._flash)
	# ohne retracted bleibt ein abgelehnter Wunsch folgenlos
	w._on_hub_message({"t": "module", "ok": false, "op": "place", "uid": null, "reason": "Zelle ist schon belegt"})
	check("normale Ablehnung aendert nichts am Inventar", w.inventory.count(&"wood") == 10, "")
	quit(1 if fails > 0 else 0)
