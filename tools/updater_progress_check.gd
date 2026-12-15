extends SceneTree
## T445: Treiber fuer tools/updater_progress_check.py. Ein Download ueber den echten Knopf im F1-Menue ("Herunterladen"), dabei Messung je Bild.
## Ausgabe maschinenlesbar "R <schluessel>=<wert>". Argumente nach "--": <Szenario> [render]. Die Urteile faellt das Python-Skript.
## Laeuft auch am alten Stand (Gegenprobe): dort fehlen dl_got/progress_text, gelesen wird nur ueber get().

func _list(dir: String) -> String:
	var out := []
	var d := DirAccess.open(dir)
	if d == null:
		return "-"
	for f in d.get_files():
		var fa := FileAccess.open(dir.path_join(f), FileAccess.READ)
		out.append("%s:%d" % [f, fa.get_length() if fa != null else -1])
	return ",".join(out) if not out.is_empty() else "leer"

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var render := args.has("render")
	await process_frame
	var u := Updater.new()
	root.add_child(u)
	var n := 0
	while u.state == "checking" and n < 400:
		await create_timer(0.02).timeout
		n += 1
	print("R state0=", u.state)
	if u.state != "available":
		print("R msg=", u.message)
		quit(0)
		return
	var sheet := CheatSheet.new()
	root.add_child(sheet)
	if render:
		sheet.set_open(true)
		sheet._show_tab(3)
		await process_frame
	sheet._update_refresh()
	var dl := sheet.find_child("UpdateDownload", true, false) as Button
	print("R button=", dl != null and dl.visible)
	var t0 := Time.get_ticks_msec()
	if dl != null:
		dl.pressed.emit()
	var first_state := u.state
	print("R state_after_click=", first_state)
	print("R msg_after_click=", u.message)
	print("R click_ms=", Time.get_ticks_msec() - t0)
	var flow := 0
	var zero := 0
	var max_p := 0.0
	var text_mid := ""
	var shots := 0
	var px_text := -1
	var lbl_in := false
	var limit_ms := 26000
	var last_b := 0
	var last_t := t0
	while u.state == "downloading" and Time.get_ticks_msec() - t0 < limit_ms:
		await process_frame
		var bytes := 0
		var http: HTTPRequest = u.get("_http")
		if http != null:
			bytes = http.get_downloaded_bytes()
		max_p = maxf(max_p, float(u.progress))
		if http != null and bytes != last_b:
			last_b = bytes
			last_t = Time.get_ticks_msec()
		if bytes > 0:
			flow += 1
			if float(u.progress) <= 0.0 and int(u.get("dl_total") if u.get("dl_total") != null else 1) > 0:
				zero += 1   # Bytes fliessen, Gesamtgroesse bekannt, Anzeige 0: genau der Fehler
		if render and shots == 0 and bytes > 1_000_000:
			sheet._update_refresh()
			var lab: Label = sheet._upd_label
			var anc: Node = lab.get_parent()
			while anc != null and not (anc is ScrollContainer):
				anc = anc.get_parent()
			if anc != null:   # Einstellungsseite scrollt: Zeile wie beim Spieler ins Blickfeld holen
				(anc as ScrollContainer).ensure_control_visible(lab)
				await process_frame
				await process_frame
			text_mid = lab.text.replace("\n", " | ")
			await RenderingServer.frame_post_draw
			var with_img := root.get_texture().get_image()
			lab.visible = false
			await RenderingServer.frame_post_draw
			var without := root.get_texture().get_image()
			lab.visible = true
			var r := Rect2i(root.get_final_transform() * lab.get_global_rect())
			print("R text_rect=", r)
			lbl_in = Rect2i(Vector2i.ZERO, with_img.get_size()).encloses(r)
			px_text = 0
			var rr := r.intersection(Rect2i(Vector2i.ZERO, with_img.get_size()))
			for y in range(rr.position.y, rr.end.y):
				for x in range(rr.position.x, rr.end.x):
					var a := with_img.get_pixel(x, y)
					var b := without.get_pixel(x, y)
					if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.15:
						px_text += 1
			shots = 1
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	await process_frame
	await process_frame
	print("R state=", u.state)
	print("R msg=", u.message)
	print("R secs=", "%.2f" % secs)
	print("R stall_s=", "%.2f" % (float(Time.get_ticks_msec() - last_t) / 1000.0))   # Stillstand: letzte neue Bytes bis Ende
	print("R progress=", "%.3f" % float(u.progress))
	print("R max_progress=", "%.3f" % max_p)
	print("R flow_frames=", flow)
	print("R zero_frames=", zero)
	print("R text_mid=", text_mid)
	print("R text_px=", px_text)
	print("R text_in_window=", lbl_in)
	print("R window=", root.size)
	print("R text_end=", u.call("progress_text") if u.has_method("progress_text") else "-")
	print("R updates=", _list("user://updates"))
	var tgt := OS.get_environment("PW_UPDATE_TARGET")
	print("R target_dir=", _list(tgt.get_base_dir()) if tgt != "" else "-")
	quit(0)
