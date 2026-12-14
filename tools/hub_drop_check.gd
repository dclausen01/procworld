extends SceneTree

## T443: Rueckfall in den Einzelspieler, wenn der Hub den Spieler trennt oder wegfaellt. ECHTER Hub (tools/hub_drop_check.sh), Anna = ganze Welt.
## A) Anna schickt anhaltend 80 pos/s ueber 12 s -> der Hub trennt MIT Meldung -> Kreaturen laufen lokal, ein echter Mausklick mit der Axt trifft (Lebenspunkte sinken),
##    danach verbindet sie sich von allein zurueck.  B) Der Hub wird abgeschaltet (Shell, Markierung hub_down) -> nach <= 2 s lokal, Hieb trifft; Hub wieder an -> zurueck.
## Zugriffe untypisiert: im alten Stand bleibt der Client im Hub-Betrieb mit toter Leitung - die Pruefung wird dort rot.
var fails := 0
var w: Node
var sync := ""

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func touch(name: String) -> void:
	var f := FileAccess.open(sync.path_join(name), FileAccess.WRITE)
	f.store_string("1")
	f.close()

func has(name: String) -> bool:
	return FileAccess.file_exists(sync.path_join(name))

func wait_until(cond: Callable, timeout_s := 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

## Kreatur i 1,5 m vor dem Spieler (ruhend, volle Lebenspunkte), Blick auf sie; liefert die Lebenspunkte nach einem echten Klick mit der Axt (nach 0,6 s Spielzeit).
func swing_at(i: int) -> Array:
	var cr: Dictionary = w.creatures.list[i]
	var pl = w.player
	var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
	cr["pos"] = pl.global_position + fwd * 1.5
	cr["state"] = &"rest"
	cr["t"] = 99.0
	cr["hp"] = Creatures.max_hp(cr)
	var hp0: float = cr["hp"]
	w.hand.owned[&"axe"] = true
	w.hand.select(&"axe")
	w.hand.force_captured = true
	pl.camera.look_at(cr["pos"] + Vector3(0, 0.9, 0))
	await frames(2)
	await click()   # echter Mausklick -> HandTool.swing(true) -> struck -> Welt -> Creatures.player_strike
	for j in 30:
		w.hand.advance(0.02)   # der Hieb laeuft (wie creature_check: 0,6 s Spielzeit in festen Schritten)
		cr["pos"] = pl.global_position + fwd * 1.5
		cr["state"] = &"rest"
	return [hp0, float(cr["hp"]), str(cr["state"])]

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	sync = a[a.find("--sync") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	root.disable_3d = true   # nichts zu messen im Bild: die Bildrate soll die Rueckfallzeit nicht verfaelschen
	await frames(5)
	check("Anna ist mit dem Hub verbunden, Kreaturen laufen im Hub-Betrieb", w.hub != null and w.hub.online and w.creatures.hub_mode, "online %s, hub_mode %s" % [str(w.hub.online if w.hub != null else null), str(w.creatures.hub_mode)])
	if w.hub == null:
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w.weather.force(&"clear", 1.0)
	var idx := 0
	for i in w.creatures.list.size():
		if str(w.creatures.list[i].get("kind", &"")) == "":
			idx = i
			break
	var reasons: Array = []
	w.hub.rejected.connect(func(r): reasons.append([r, Time.get_ticks_msec()]))
	# ---------------------------------------------------------------- A) anhaltende Flut -> der Hub trennt mit Meldung -> Rueckfall
	var t_start := Time.get_ticks_msec()
	var sent := 0
	var cut_ms := 0
	while Time.get_ticks_msec() - t_start < 15000 and reasons.is_empty():
		var due := int((Time.get_ticks_msec() - t_start) / 1000.0 * 80.0)
		while sent < due:
			w.hub.send({"t": "pos", "x": 1.0 + (sent % 50) * 0.01, "y": 5.0, "z": 1.0, "yaw": 0.0, "pitch": 0.0, "st": "walk", "lr": 0.0, "sh": false, "dw": false})
			sent += 1
		await process_frame
	var got_reason: bool = not reasons.is_empty()
	cut_ms = int(reasons[0][1]) if got_reason else Time.get_ticks_msec()
	var fell: bool = await wait_until(func(): return not w.creatures.hub_mode and not w.hub.online, 3.0)
	var fall_s: float = (Time.get_ticks_msec() - cut_ms) / 1000.0
	check("A) Hub trennt nach anhaltender Flut (80 pos/s) MIT Meldung an den Client (%d gesendet)" % sent, got_reason and str(reasons[0][0]).contains("pos"), str(reasons[0][0]) if got_reason else "keine Meldung")
	check("A) Rueckfall: nach <= 2 s keine Hub-Betriebsart mehr (Kreaturen lokal, hub.online aus)", fell and fall_s <= 2.0, "%.2f s, hub_mode %s, online %s" % [fall_s, str(w.creatures.hub_mode), str(w.hub.online)])
	var net_txt: String = str(w._net_label.text)
	check("A) Anzeige: 'Hub: offline'", net_txt.contains("offline"), net_txt)
	var hit_a := await swing_at(idx)
	check("A) Hieb trifft lokal: Lebenspunkte sinken (%.1f -> %.1f)" % [hit_a[0], hit_a[1]], hit_a[1] < hit_a[0] or hit_a[2] == "dead", "%s" % str(hit_a))
	# Selbst verbinden: der Netz-Thread versucht es alle 2 s; die Flut hoert auf
	var back: bool = await wait_until(func(): return w.hub.online and w.creatures.hub_mode, 15.0)
	check("A) Wiederverbindung von allein (<= 15 s): Hub-Betrieb wieder an", back, "online %s, hub_mode %s" % [str(w.hub.online), str(w.creatures.hub_mode)])
	await frames(10)
	# ---------------------------------------------------------------- B) der Hub wird abgeschaltet
	touch("b_ready")
	var down: bool = await wait_until(func(): return has("hub_down"), 30.0)
	var down_ms := float(FileAccess.get_file_as_string(sync.path_join("hub_down")).strip_edges())   # Uhrzeit (Unix-ms), zu der die Shell den Hub beendet hat
	var fell2: bool = await wait_until(func(): return not w.creatures.hub_mode, 8.0)
	var fall2: float = (Time.get_unix_time_from_system() * 1000.0 - down_ms) / 1000.0
	check("B) Hub aus: nach <= 2 s laufen die Kreaturen lokal", down and fell2 and fall2 <= 2.0, "%.2f s" % fall2)
	var hit_b := await swing_at(idx)
	check("B) Hub aus: ein Hieb trifft (Lebenspunkte %.1f -> %.1f)" % [hit_b[0], hit_b[1]], hit_b[1] < hit_b[0] or hit_b[2] == "dead", str(hit_b))
	touch("b_hit")
	var back2: bool = await wait_until(func(): return has("hub_back") and w.hub.online and w.creatures.hub_mode, 40.0)
	check("B) Hub wieder an: der Client verbindet sich zurueck (Hub-Betrieb)", back2, "online %s, hub_mode %s" % [str(w.hub.online), str(w.creatures.hub_mode)])
	touch("done")
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
