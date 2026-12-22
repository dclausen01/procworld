extends SceneTree

## T521: "Beenden und ersetzen" speichert wie das Schliessen des Fensters. Teil 1: Welt, 7 Holz aufnehmen, sofort den Knopf im F1-Menue klicken (echte Maus),
## das Spiel beendet sich selbst. Teil 2: Neustart mit dem geschriebenen Stand. Das Terminal ist eine xdg-open-Attrappe (tools/updater_save_check.sh).

var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func click(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	var two := OS.get_environment("PW_TEIL") == "2"
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	if two:
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(Savegame.PATH))
		check("Teil 1 hat einen Spielstand geschrieben", d is Dictionary)
		if not d is Dictionary:
			quit(1)
			return
		w.pending_save = d
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	if two:
		for i in 10:
			await process_frame
		check("nach dem Neustart ist das Aufgesammelte da", w.inventory.count(&"wood") == 7, "%d Holz" % w.inventory.count(&"wood"))
		quit(1 if fails > 0 else 0)
		return
	w._autosave_t = -1e12   # der Selbstspeicher soll nicht aushelfen
	w.inventory.add(&"wood", 7)
	var u: Updater = w.get_node("Updater")
	var dir := ProjectSettings.globalize_path("user://updates")
	DirAccess.make_dir_recursive_absolute(dir)
	u.mac_zip = dir.path_join("p.zip")
	u.mac_script = dir.path_join(Updater.MAC_SCRIPT)
	FileAccess.open(u.mac_script, FileAccess.WRITE).store_string("#!/bin/bash\n")
	u.state = "ready"
	w.cheat.set_open(true)
	w.cheat._show_tab(3)
	for i in 5:
		await process_frame
	var b := w.cheat.find_child("UpdateApply", true, false) as Button
	check("Knopf ist zu sehen, noch kein Spielstand", b != null and b.is_visible_in_tree() and not FileAccess.file_exists(Savegame.PATH))
	var anc: Node = b.get_parent()
	while anc != null and not anc is ScrollContainer:
		anc = anc.get_parent()
	if anc != null:
		(anc as ScrollContainer).ensure_control_visible(b)
		await process_frame
		await process_frame
	print("INFO Klick auf den Knopf")
	await click(root.get_final_transform() * b.get_global_rect().get_center())
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 30000:
		await process_frame
	check("das Spiel beendet sich nach dem Klick", false, "laeuft nach 30 s noch")
	quit(1)
