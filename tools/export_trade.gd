extends SceneTree

## T420: handelbare Waren fuer den Hub (procworld-server/trade.json): alles, was im Inventar liegt (Rohstoff, Verbrauch, Platzierbares) - nie Werkzeug (Handplatz),
## Ausruestung (Koerper) oder Wissen (Fundbuch). Gleiche Quelle wie das Spiel (data/items.gd), damit Client und Hub nie auseinanderlaufen.
## Aufruf: godot --headless --path . --script res://tools/export_trade.gd -- <pfad>

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else "trade.json"
	var ids := []
	for k in [Items.Kat.ROHSTOFF, Items.Kat.VERBRAUCH, Items.Kat.PLATZIERBAR]:
		for id in Items.of_kat(k):
			ids.append(str(id))
	ids.sort()
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify({"items": ids, "reach_m": 4.0, "ask_s": 15.0, "max_n": 999}, "\t", true) + "\n")
	f.close()
	print("EXPORT %d Waren -> %s" % [ids.size(), path])
	quit(0)
