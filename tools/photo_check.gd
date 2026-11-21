extends SceneTree

## T30: Foto-Nachweis in der echten Spielszene. Aufruf ueber tools/photo_check.sh (Xvfb + Vulkan).
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)  # HUD-Text und Autosave stehen still
	w.pois.set_process(false)  # Fundstueck dreht sich sonst zwischen den Aufnahmen
	w.inventory.add(&"wood", 7)
	w.inventory.add(&"fiber", 2)
	await frames(2)
	await frames(4)
	var with_hud: Image = root.get_viewport().get_texture().get_image()
	Photo.home_override = ProjectSettings.globalize_path("user://check_home")   # nicht in das echte ~/ProcWorld schreiben
	var photos := ProjectSettings.globalize_path(Photo.dir())
	var before := DirAccess.get_files_at(photos).size() if DirAccess.dir_exists_absolute(photos) else 0
	var path: String = await w.take_photo()
	check("T30 Foto gespeichert", path != "" and FileAccess.file_exists(path), path)
	var photo := Image.load_from_file(path)
	check("T30 Foto hat Fenstergroesse", photo.get_size() == with_hud.get_size(), "%s gegen %s" % [str(photo.get_size()), str(with_hud.get_size())])
	var rects: Array[Rect2i] = []
	for c in [w.ui._res_bar, w.ui._status, w.ui._hotbar, w.ui._hint, w.ui._quest_label, w.ui._hand_label]:   # T83: Handwerkzeug-Anzeige (T59) fehlte in der Liste, der Check war seitdem rot
		rects.append(Rect2i((c as Control).get_global_rect().grow(10.0)))
	rects.append(Rect2i(610, 330, 60, 60))   # Fadenkreuz (T54) liegt in der HUD-Ebene und fehlte in der Liste
	var inside := 0
	var outside := 0
	for y in photo.get_height():
		for x in photo.get_width():
			if photo.get_pixel(x, y) != with_hud.get_pixel(x, y):
				var in_ui := false
				for rr in rects:
					if rr.has_point(Vector2i(x, y)):
						in_ui = true
				if in_ui:
					inside += 1
				else:
					outside += 1
	check("T30 Foto ohne HUD: Abweichung nur in den UI-Rechtecken", inside > 2000 and outside == 0, "%d Pixel in den UI-Rechtecken %s, %d ausserhalb" % [inside, str(rects), outside])
	check("T30 HUD danach wieder sichtbar", w._hud_layer.visible, str(w._hud_layer.visible))
	check("T30 Datei im Foto-Ordner", DirAccess.get_files_at(photos).size() == before + 1, "%d Dateien" % DirAccess.get_files_at(photos).size())
	# Zweites Foto in derselben Sekunde ueberschreibt nichts; gleichzeitige Aufnahme wird ignoriert.
	var res := []
	var starter := func() -> void:
		res.append(await w.take_photo())
	starter.call()  # erste Aufnahme laeuft als eigene Coroutine
	var b: String = await w.take_photo()  # zweite, waehrend die erste noch auf den Frame wartet
	while res.is_empty():
		await process_frame
	var a_path: String = res[0]
	check("T30 Doppelte Aufnahme ignoriert", b == "" and a_path != "", "erste '%s', zweite '%s'" % [a_path.get_file(), b])
	var third: String = await w.take_photo()
	check("T30 Kein Ueberschreiben", third != "" and third != a_path and third != path, third.get_file())
	for f in [path, a_path, third]:
		DirAccess.remove_absolute(f)
	quit(1 if fails > 0 else 0)
