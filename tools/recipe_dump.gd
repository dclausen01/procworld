extends SceneTree

## T166-Gegenprobe: schreibt alle Rezepte (auch HIDDEN), Fundstuecke und Quests als Text je Kennung nach <datei> (eine Zeile je Eintrag), damit ein
## Lauf auf dem alten Stand mit dem neuen verglichen werden kann. Aufruf: godot --headless --script res://tools/recipe_dump.gd -- <datei>
func _initialize() -> void:
	var lines: Array[String] = []
	var all: Array[Dictionary] = Recipes.list()
	for r: Dictionary in Recipes.HIDDEN:
		all.append(r)
	for r in all:
		lines.append("rezept %s %s" % [r["id"], var_to_str(r).replace("\n", " ")])
	for fd: Dictionary in Funde.ALL:
		lines.append("fund %s %s" % [fd["id"], var_to_str(fd).replace("\n", " ")])
	for q in Quests.ALL:
		lines.append("quest %s" % var_to_str(q).replace("\n", " "))
	lines.sort()
	var f := FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	f.store_string("\n".join(lines))
	f.close()
	print("DUMP %d Eintraege" % lines.size())
	quit(0)
