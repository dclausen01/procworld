extends SceneTree
## T453: Treiber fuer tools/updater_mac_dl_check.py. Download ueber den echten Knopf im F1-Menue ("Herunterladen", dann ggf. "Abbrechen").
## Ausgabe "R <schluessel>=<wert>". Argumente nach "--": [cancel]. Laeuft auch am alten Stand (Gegenprobe): fehlende Dinge nur ueber get().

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
	var cancel := OS.get_cmdline_user_args().has("cancel")
	await process_frame
	var u := Updater.new()
	root.add_child(u)
	if OS.get_cmdline_user_args().has("logroll"):   # Rotation: 3000 lange Zeilen (~ 600 KB) -> Datei bleibt unter 64 KB und endet mit der letzten Zeile
		if u.has_method("log_line"):
			for i in 3000:
				u.call("log_line", "probe", "Zeile %d %s" % [i, "x".repeat(180)])
		var t := FileAccess.get_file_as_string("user://updater.log") if FileAccess.file_exists("user://updater.log") else ""
		print("R roll_size=", t.length())
		print("R roll_last=", t.strip_edges().split("\n")[-1].substr(0, 60) if t != "" else "-")
		print("R roll_first=", t.split("\n")[0].substr(0, 60) if t != "" else "-")
		quit(0)
		return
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
	sheet._update_refresh()
	var dl := sheet.find_child("UpdateDownload", true, false) as Button
	var t0 := Time.get_ticks_msec()
	if dl != null:
		dl.pressed.emit()
	print("R state_after_click=", u.state)
	print("R msg_after_click=", u.message)
	print("R click_ms=", Time.get_ticks_msec() - t0)
	var max_p := 0.0
	var last_b := -1
	var last_t := t0
	var cancelled := false
	var pid := int(u.get("_curl_pid")) if u.get("_curl_pid") != null else -1
	print("R curl_pid=", pid)
	while u.state == "downloading" and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
		max_p = maxf(max_p, float(u.progress))
		if int(u.dl_got) != last_b:
			last_b = int(u.dl_got)
			last_t = Time.get_ticks_msec()
		if cancel and not cancelled and u.dl_got > 1_000_000:
			cancelled = true
			var cb := sheet.find_child("UpdateCancel", true, false) as Button
			sheet._update_refresh()
			if cb != null:
				cb.pressed.emit()
			print("R cancel_state=", u.state)
	var secs := float(Time.get_ticks_msec() - t0) / 1000.0
	await create_timer(0.3).timeout
	print("R state=", u.state)
	print("R msg=", u.message)
	print("R secs=", "%.2f" % secs)
	print("R stall_s=", "%.2f" % (float(Time.get_ticks_msec() - last_t) / 1000.0))
	print("R progress=", "%.3f" % float(u.progress))
	print("R max_progress=", "%.3f" % max_p)
	print("R dl_got=", u.dl_got)
	print("R text=", u.progress_text() if u.has_method("progress_text") else "-")
	print("R curl_alive=", pid > 0 and OS.is_process_running(pid))
	print("R updates=", _list("user://updates"))
	var lg := ProjectSettings.globalize_path("user://updater.log")
	var ltxt := FileAccess.get_file_as_string("user://updater.log") if FileAccess.file_exists("user://updater.log") else ""
	print("R log_exists=", FileAccess.file_exists("user://updater.log"))
	print("R log_size=", ltxt.length())
	print("R log=", ltxt.replace("\n", " ## "))
	quit(0)
