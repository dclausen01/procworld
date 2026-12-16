extends SceneTree
## T430: Treiber fuer tools/updater_mac_check.py. Echter Weg: Updater prueft, der Knopf "Herunterladen" im F1-Menue laedt (PW_UPDATE_PLATFORM=mac).
## Ausgabe "R <schluessel>=<wert>". Argumente nach "--": [render]. Laeuft auch am alten Stand (Gegenprobe): fehlende Dinge werden nur ueber get()/find_child gelesen.

func _px_diff(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	var rr := r.intersection(Rect2i(Vector2i.ZERO, a.get_size()))
	for y in range(rr.position.y, rr.end.y):
		for x in range(rr.position.x, rr.end.x):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				n += 1
	return n

## Pixel eines Steuerelements: Bild mit und ohne (visible = false), Rechteck in Fensterpixeln (Dehnung canvas_items)
func _control_px(c: Control) -> Array:
	var anc: Node = c.get_parent()   # die Seite scrollt: Zeile wie beim Spieler ins Blickfeld holen
	while anc != null and not (anc is ScrollContainer):
		anc = anc.get_parent()
	if anc != null:
		(anc as ScrollContainer).ensure_control_visible(c)
		await process_frame
		await process_frame
	await RenderingServer.frame_post_draw
	var with_img := root.get_texture().get_image()
	c.modulate.a = 0.0   # nicht visible: das Menue setzt die Sichtbarkeit jedes Bild neu
	await RenderingServer.frame_post_draw
	var without := root.get_texture().get_image()
	c.modulate.a = 1.0
	var r := Rect2i(root.get_final_transform() * c.get_global_rect())
	return [_px_diff(with_img, without, r), Rect2i(Vector2i.ZERO, with_img.get_size()).encloses(r), r]

func _initialize() -> void:
	var render := OS.get_cmdline_user_args().has("render")
	await process_frame
	var u := Updater.new()
	root.add_child(u)
	var n := 0
	while u.state == "checking" and n < 400:
		await create_timer(0.02).timeout
		n += 1
	print("R state0=", u.state)
	var sheet := CheatSheet.new()
	root.add_child(sheet)
	if render:
		sheet.set_open(true)
		sheet._show_tab(3)
		await process_frame
	sheet._update_refresh()
	var dl := sheet.find_child("UpdateDownload", true, false) as Button
	var ap := sheet.find_child("UpdateApply", true, false) as Button
	print("R apply_exists_before=", ap != null)
	print("R apply_visible_before=", ap != null and ap.visible)
	if dl != null:
		dl.pressed.emit()
	n = 0
	while u.state == "downloading" and n < 600:
		await create_timer(0.05).timeout
		n += 1
	for i in 3:
		await process_frame
	sheet._update_refresh()
	print("R state=", u.state)
	print("R msg=", u.message)
	print("R label=", sheet._upd_label.text.replace("\n", " | "))
	print("R apply_visible=", ap != null and ap.visible)
	var sc := str(u.get("mac_script"))
	print("R script=", sc)
	print("R script_exists=", sc != "" and sc != "<null>" and FileAccess.file_exists(sc))
	print("R script_mode=", "%o" % FileAccess.get_unix_permissions(sc) if sc != "" and FileAccess.file_exists(sc) else "-")
	var prep := ""
	if u.has_method("prepare_replace"):
		prep = u.prepare_replace()
	print("R prepared=", prep)
	if prep != "":
		print("R conf=", FileAccess.get_file_as_string(prep.get_base_dir().path_join("ProcWorld-Update.conf")).replace("\n", ";"))
	print("R window=", root.size)
	if OS.get_environment("PW462_BLOCK") != "" and sc != "" and sc != "<null>":   # T462: Auftrag nicht schreibbar -> Knopfweg muss melden, nicht schweigen
		var conf := sc.get_base_dir().path_join("ProcWorld-Update.conf")
		if FileAccess.file_exists(conf):
			DirAccess.remove_absolute(conf)
		DirAccess.make_dir_absolute(conf)
		print("R block_ret=", u.replace_and_quit())
		print("R block_state=", u.state)
		print("R block_msg=", u.message)
	if render and (ap == null or not ap.visible):   # T462: die Meldung ohne Knopf muss trotzdem ganz zu sehen sein
		var only: Array = await _control_px(sheet._upd_label)
		print("R label_px=", only[0])
		print("R label_in_window=", only[1])
	if render and ap != null and ap.visible:
		var m: Array = await _control_px(ap)
		print("R apply_px=", m[0])
		print("R apply_in_window=", m[1])
		print("R apply_rect=", m[2])
		var lb: Array = await _control_px(sheet._upd_label)
		print("R label_px=", lb[0])
		print("R label_in_window=", lb[1])
	quit(0)
