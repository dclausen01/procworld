extends SceneTree

## T108: Startmenue "Mit Welt verbinden" (Render 84_join_menu): Welt besetzt -> Name und Restzeit im Menue; danach frei -> Verbinden schliesst das Menue.
## Aufruf: -- --seed 1337 --url <server>   (Welt testwelt, Passwort test)
var fails := 0
func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var url: String = a[a.find("--url") + 1]
	var holder := WorldLink.new()
	root.add_child(holder)
	holder.configure(url, "testwelt", "test", "Anna")
	var ha: Dictionary = await holder.acquire()
	check("Anna haelt die Welt", ha["ok"], str(ha["error"]))
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	while w.player == null:
		await process_frame
	await frames(3)
	var done := [false]
	var run := func():
		await w._start_menu()
		done[0] = true
	run.call()
	await frames(5)
	var n: Dictionary = w.menu_nodes
	n["stage1"].button_pressed = true   # T145: Stufe 1 nur ueber Erweitert
	n["url"].text = url
	n["welt"].text = "testwelt"
	n["pw"].text = "test"
	n["name"].text = "Ben"
	n["join"].pressed.emit()
	var t := 0
	while "besetzt" not in n["info"].text and t < 600:
		await process_frame
		t += 1
	await frames(5)
	check("Menue zeigt besetzt mit Name und Restzeit", "Anna" in n["info"].text and "Min." in n["info"].text and not done[0], n["info"].text)
	check("Lokal weiterspielen moeglich (Menue offen)", not done[0], "")
	root.get_viewport().get_texture().get_image().save_png("res://renders/84_join_menu.png")
	await holder.release()
	n["join"].pressed.emit()
	t = 0
	while not done[0] and t < 600:
		await process_frame
		t += 1
	check("frei: Verbinden schliesst das Menue", done[0] and w.link != null and w.link.has_lease(), n["info"].text if is_instance_valid(n["info"]) else "")
	await w.quit_clean()
	var m: Dictionary = await holder.meta()
	check("am Ende frei", m["ok"] and not m["data"]["gesperrt"], "")
	quit(1 if fails > 0 else 0)
