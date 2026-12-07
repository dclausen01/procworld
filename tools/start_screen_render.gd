extends SceneTree

## T350: Startbildschirm als PNG (Vorher/Nachher). Aufruf: -- --out <ordner> [--page <name>] (ohne Seite: Hauptseite).
func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var out: String = a[a.find("--out") + 1] if a.has("--out") else "res://renders"
	var page: String = a[a.find("--page") + 1] if a.has("--page") else ""
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--start-screen"])
	root.add_child(w)
	var t := 0
	while w.menu_nodes.is_empty() and t < 600:
		await process_frame
		t += 1
	if page != "" and w.has_method("menu_show"):
		w.menu_show(page)
	for i in 90:
		await process_frame
	DirAccess.make_dir_recursive_absolute(out)
	root.get_viewport().get_texture().get_image().save_png(out.path_join("start_%s.png" % (page if page != "" else "haupt")))
	quit(0)
