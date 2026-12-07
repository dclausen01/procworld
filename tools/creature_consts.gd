extends SceneTree

## T342: Hash aller Konstanten von Kreaturen, Ponys und Wildtieren (Trefferboxen, HP, Reichweiten, Tempo, Schaden ...). Laeuft unveraendert in jedem Stand;
## tools/creature_surface_check.sh vergleicht den Hash des neuen Stands mit dem des Stands 2924 (bitgleich).
func _initialize() -> void:
	var txt := ""
	for sc in [Creatures, Ponies, Wildlife]:
		var m: Dictionary = (sc as Script).get_script_constant_map()
		var keys: Array = m.keys()
		keys.sort()
		for k in keys:
			txt += "%s.%s=%s;" % [(sc as Script).resource_path.get_file(), k, str(m[k])]
	print("CONSTS count=", txt.count(";"), " hash=", txt.hash())
	quit()
