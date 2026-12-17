extends SceneTree

## T117: Schreibt die Modulliste fuer den Hub (procworld-server/modules.json): je Rezept-ID Art (place), Hoehe, Grundflaechen-Quader, needs, replaces,
## und welche Felder es gibt (open: Tuerblatt, produces: Wachs/Honig). T223: walk (begehbar) und leaf_boxes (Tuerblatt offen/zu) fuer die Kreaturen. Aufruf: godot --headless --script res://tools/export_modules.gd -- <ausgabedatei>
func _initialize() -> void:
	var out := "res://modules.json"
	var a := OS.get_cmdline_user_args()
	if a.size() > 0:
		out = a[0]
	var mods := {}
	# T137: ALLE Baumodule, auch Varianten, die nur als Setzart eines anderen Rezepts vorkommen (Recipes.HIDDEN, z. B. walltorch). Fundstuecke (Funde) sind keine Module.
	var all: Array[Dictionary] = Recipes.list()
	for r: Dictionary in Recipes.HIDDEN:
		all.append(r)
	for r in all:
		var boxes := []
		for b: Dictionary in r["boxes"]:
			boxes.append({"c": [b["c"].x, b["c"].y, b["c"].z], "s": [b["s"].x, b["s"].y, b["s"].z]})
		var needs := ""
		if r.get("needs", &"") == &"wall_below":
			needs = "wall_below"
		mods[str(r["id"])] = {
			"place": str(r["place"]), "shape": str(r["shape"]), "height": Recipes.height(r), "boxes": boxes,
			"needs": needs, "elevated": bool(r.get("elevated", false)),
			"replaces": (r.get("replaces", r.get("replaces_optional", [])) as Array).map(func(x): return str(x)),   # T458: auch wahlweises Ersetzen erlaubt der Hub
			"vehicle": bool(r.get("vehicle", false)),
			"leaf": Recipes.has_leaf(r), "produces": r.has("produces"),
			"walk": Recipes.walkable(r),   # T223: begehbar (Kreaturen steigen bis 0,3 m hinauf)
		}
		if r.has("burns"):   # T353: Lagerfeuer verlischt am Hub nach `burns` s
			mods[str(r["id"])]["burns"] = float(r["burns"])
		if Recipes.has_leaf(r):   # T223: Tuerblatt zu = Wand fuer Kreaturen, offen = Durchgang
			var lb := {}
			for st in ["open", "closed"]:
				var b: Dictionary = r["leaf"][st]
				if st == "open" and r["leaf"].get("open_free", false):
					b = {"c": Vector3(0, -50, 0), "s": Vector3.ZERO}   # T458: offenes Gatter sperrt keine Kreatur
				lb[st] = {"c": [b["c"].x, b["c"].y, b["c"].z], "s": [b["s"].x, b["s"].y, b["s"].z]}
			mods[str(r["id"])]["leaf_boxes"] = lb
	var f := FileAccess.open(out, FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 1, "modules": mods}, "\t"))
	f.close()
	print("EXPORT ", mods.size(), " Module -> ", out)
	quit(0)
