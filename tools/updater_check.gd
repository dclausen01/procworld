extends SceneTree
## T252: Treiber fuer tools/updater_check.py. Szenario per Argument nach "--": check | download | cancel | hub
## Ausgabe maschinenlesbar: "R <schluessel>=<wert>"; die Urteile faellt updater_check.py.

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var sc: String = args[0] if args.size() > 0 else "check"
	await process_frame
	var u := Updater.new()
	root.add_child(u)
	if sc == "hub":
		await _hub(args)
		quit(0)
		return
	var t0 := Time.get_ticks_msec()
	u.check()
	var call_ms := Time.get_ticks_msec() - t0   # blockiert der Aufruf? (Start darf nicht merklich laenger dauern)
	print("R check_call_ms=", call_ms)
	var guard := 0
	while u.state == "checking" and guard < 400:
		await create_timer(0.02).timeout
		guard += 1
	print("R state=", u.state)
	print("R msg=", u.message)
	print("R wait_ms=", Time.get_ticks_msec() - t0)
	print("R calls=", u.calls)
	print("R update_text=", _sheet_text(u))
	if sc in ["download", "cancel"] and u.state == "available":
		# echter Weg: der Knopf im F1-Menue
		var dl := _find_button("UpdateDownload")
		print("R button_visible=", dl != null and dl.visible)
		if dl != null:
			dl.pressed.emit()
		if sc == "cancel":
			var n := 0
			while u.progress <= 0.0 and n < 300:
				await create_timer(0.02).timeout
				n += 1
			print("R progress_before_cancel=", u.progress)
			var cb := _find_button("UpdateCancel")
			print("R cancel_visible=", cb != null and cb.visible)
			if cb != null:
				cb.pressed.emit()
		else:
			var m := 0
			while u.state == "downloading" and m < 600:
				await create_timer(0.02).timeout
				m += 1
		print("R dl_state=", u.state)
		print("R dl_msg=", u.message)
	quit(0)

var _sheet: CheatSheet

func _sheet_text(_u: Updater) -> String:
	if _sheet == null:
		_sheet = CheatSheet.new()
		root.add_child(_sheet)
	_sheet._update_refresh()
	return _sheet._upd_label.text.replace("\n", " | ")

func _find_button(nm: String) -> Button:
	if _sheet == null:
		return null
	_sheet._update_refresh()
	return _sheet.find_child(nm, true, false) as Button

## Anmeldung gegen einen echten Hub mit PW_PROTOCOL: Meldung und ob eine Anmeldung zustande kam.
func _hub(args: PackedStringArray) -> void:
	var h := HubLink.new()
	root.add_child(h)
	h.open("127.0.0.1", int(args[1]), "Pruefer", "testwelt", "test", {"seed": 1337, "gen": {}}, "pruefer-pid", false)
	var r: Dictionary = await h.wait_welcome(5.0)
	print("R joined=", r["ok"])
	print("R reason=", r["reason"])
	print("R hint=", Updater.protocol_hint(str(r["reason"])))
