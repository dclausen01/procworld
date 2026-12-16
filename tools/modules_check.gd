extends SceneTree

## T137: Die Modulliste des Hubs (modules.json) enthaelt GENAU die Baumodule: alle Rezepte inklusive Varianten (HIDDEN, z. B. walltorch), keine Fundstuecke.
## Argumente: -- <modules.json des Hubs>. Rot bei jeder anderen Abweichung (auch bei veralteter Datei).
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func ids_of(d: Variant) -> Array:
	var out := []
	for k in (d["modules"] as Dictionary):
		out.append(k)
	out.sort()
	return out

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var hub_file := a[0]
	var tmp := OS.get_environment("MODCHECK_TMP") if OS.get_environment("MODCHECK_TMP") != "" else "user://modules_check.json"
	var fresh: Variant = JSON.parse_string(_run_export(tmp))   # frischer Export mit demselben Skript wie fuer den Hub
	var hub: Variant = JSON.parse_string(FileAccess.get_file_as_string(hub_file))
	check("modules.json lesbar", typeof(hub) == TYPE_DICTIONARY and hub.has("modules"), hub_file)
	var all := {}
	for r in Recipes.list():
		all[str(r["id"])] = true
	for r in Recipes.HIDDEN:
		all[str(r["id"])] = true
	var funde := []
	for f in Funde.ALL:
		funde.append(str(f["id"]))
	funde.sort()
	var hub_ids := ids_of(hub)
	var missing := []
	for id in all:
		if not hub_ids.has(id):
			missing.append(id)
	missing.sort()
	var extra := []
	for id in hub_ids:
		if not all.has(id):
			extra.append(id)
	print("INFO Rezepte+Varianten %d, Fundstuecke %d, Hub kennt %d" % [all.size(), funde.size(), hub_ids.size()])
	check("Diff Rezeptliste -> Hub ist genau 0 (Fundstuecke sind keine Rezepte, fehlen also nicht)", missing.is_empty(), str(missing))
	check("Hub kennt nichts, was kein Rezept ist", extra.is_empty(), str(extra))
	check("Wandfackel (walltorch) ist im Hub", hub_ids.has("walltorch"), "")
	var fund_in_hub := []
	for f in funde:
		if hub_ids.has(f):
			fund_in_hub.append(f)
	check("keines der %d Fundstuecke ist als Modul im Hub" % funde.size(), fund_in_hub.is_empty(), str(fund_in_hub))
	var changed := []   # T428: auch wenn nur der Inhalt abweicht, die Module beim Namen nennen
	for id in hub_ids:
		if all.has(id) and typeof(fresh) == TYPE_DICTIONARY and JSON.stringify(fresh["modules"].get(id)) != JSON.stringify(hub["modules"][id]):
			changed.append(id)
	check("Hub-Datei == frischer Export (nicht veraltet)", JSON.stringify(fresh) == JSON.stringify(hub), "" if changed.is_empty() else "geaendert: %s" % str(changed))
	quit(1 if fails > 0 else 0)

func _run_export(path: String) -> String:
	# eigener Prozess: das Export-Skript ruft quit()
	OS.execute(OS.get_executable_path(), ["--headless", "--path", ProjectSettings.globalize_path("res://"), "--script", "res://tools/export_modules.gd", "--", ProjectSettings.globalize_path(path)], [], true)
	return FileAccess.get_file_as_string(path)
