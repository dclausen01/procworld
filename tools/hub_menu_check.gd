extends SceneTree

## T145: Startmenue mit Hub als Vorgabe, Adressvorschlag, "Passwort merken" (join.cfg), Stufe 1 nur ueber "Erweitert". Render 97_startmenu_hub_standard.
var fails := 0
func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 120.0)
	await process_frame
	var backup := ""
	if FileAccess.file_exists(WorldJoin.CFG_PATH):
		backup = FileAccess.get_file_as_string(WorldJoin.CFG_PATH)
		DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldJoin.CFG_PATH))
	# 1. Erster Start: Vorschlag, Hub vorausgewaehlt, Passwort leer
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray()
	root.add_child(w)
	var t := 0
	while w.menu_nodes.is_empty() and t < 600:
		await process_frame
		t += 1
	for i in 4:
		await process_frame
	var n: Dictionary = w.menu_nodes
	check("Hub-Haekchen vorausgewaehlt, Text 'Mit anderen spielen (Hub)'", n["hub"].button_pressed and n["hub"].text == "Mit anderen spielen (Hub)", n["hub"].text)
	check("Adresse beim ersten Start = tls-Vorschlag", n["url"].text == "tls://hermes-server.tail471c97.ts.net", n["url"].text)
	check("Passwort leer, 'Passwort merken' aus", n["pw"].text == "" and not n["pw_keep"].button_pressed)
	check("Erweitert zugeklappt, Stufe 1 nicht gewaehlt", not n["adv_box"].visible and not n["stage1"].button_pressed)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	root.get_viewport().get_texture().get_image().save_png("res://renders/97_startmenu_hub_standard.png")
	# 2. Erweitert -> Stufe 1 schaltet den Hub aus (und umgekehrt)
	n["advanced"].pressed.emit()
	check("Erweitert klappt auf", n["adv_box"].visible)
	n["stage1"].button_pressed = true
	check("Stufe 1 gewaehlt -> Hub aus", not n["hub"].button_pressed)
	n["hub"].button_pressed = true
	check("Hub gewaehlt -> Stufe 1 aus", not n["stage1"].button_pressed)
	# 3. Passwort merken (Speicherung wie nach gelungenem Verbinden)
	WorldJoin.save_pw(true, "geheim")
	var r := WorldJoin.load_pw()
	var txt := FileAccess.get_file_as_string(WorldJoin.CFG_PATH)
	check("mit Haekchen steht das Passwort in der Datei", r["remember"] and r["pw"] == "geheim" and "geheim" in txt)
	WorldJoin.save_pw(false, "geheim")
	r = WorldJoin.load_pw()
	txt = FileAccess.get_file_as_string(WorldJoin.CFG_PATH)
	check("ohne Haekchen kein Passwort (Datei und Feld)", not r["remember"] and r["pw"] == "" and "geheim" not in txt)
	# 4. Neustart: Feld vorbelegt
	WorldJoin.save_pw(true, "geheim")
	w.queue_free()
	await process_frame
	var w2 = load("res://scenes/world.tscn").instantiate()
	w2.cli_args = PackedStringArray()
	root.add_child(w2)
	t = 0
	while w2.menu_nodes.is_empty() and t < 600:
		await process_frame
		t += 1
	await process_frame
	check("Neustart: Passwortfeld vorbelegt, Haekchen gesetzt", w2.menu_nodes["pw"].text == "geheim" and w2.menu_nodes["pw_keep"].button_pressed)
	# aufraeumen
	DirAccess.remove_absolute(ProjectSettings.globalize_path(WorldJoin.CFG_PATH))
	if backup != "":
		var f := FileAccess.open(WorldJoin.CFG_PATH, FileAccess.WRITE)
		f.store_string(backup)
		f.close()
	quit(1 if fails > 0 else 0)
