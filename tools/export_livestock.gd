extends SceneTree

## T419: Nutztier-Tabelle fuer den Hub (procworld-server/livestock.json): derselbe Inhalt wie data/livestock.gd, damit Client und Hub nie auseinanderlaufen
## (wie modules.json). Aufruf: godot --headless --path . --script res://tools/export_livestock.gd -- <pfad>

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var path := args[0] if args.size() > 0 else "livestock.json"
	var kinds := {}
	for k in LivestockTable.kinds():
		var r: Dictionary = LivestockTable.row(k)
		var e: Dictionary = r["ertrag"]
		kinds[str(k)] = {"item": str(e["item"]), "je_tag": float(e["je_tag"]), "max": int(e["max"]), "winter": float(e["winter"]), "regen": float(e["regen"])}
	var out := {"kinds": kinds, "futter_tage": LivestockTable.FUTTER_TAGE, "hunger_tage": LivestockTable.HUNGER_TAGE, "trough_cap": LivestockTable.TROUGH_CAP,
		"spieltag_h": LivestockTable.SPIELTAG_H, "follow_m": LivestockTable.FOLLOW_M}
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(out, "\t", true) + "\n")
	f.close()
	print("EXPORT %d Arten -> %s" % [kinds.size(), path])
	quit(0)
