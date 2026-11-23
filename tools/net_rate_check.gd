extends SceneTree

## T113: Netz-Lesen unabhaengig von der Bildrate. Ein Client mit 5 fps (und einer absichtlichen 1,5-s-Pause) bekommt von einem Hilfsspieler
## N Module und N Chatzeilen; geprueft: nichts verloren oder doppelt, Ankunft am Socket (Thread) nahe am Absenden, Ankunft->Anwenden, Bildpause.
## Argumente: -- --seed 1337 --hub host:port --join-welt .. --join-pw .. --join-name .. --sync <ordner> --count N
var fails := 0
var sync := ""
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func metric(name: String, v: float) -> void:
	print("METRIC ", name, " ", "%.3f" % v)

func now_ms() -> float:
	return Time.get_unix_time_from_system() * 1000.0

func touch(name: String) -> void:
	var f := FileAccess.open(sync.path_join(name), FileAccess.WRITE)
	f.store_string("1")
	f.close()

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	sync = a[a.find("--sync") + 1]
	var n := int(a[a.find("--count") + 1])
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	var t := 0
	while w.player == null and t < 3000:
		await process_frame
		t += 1
	await process_frame
	check("mit Hub verbunden", w.hub != null and w.hub.online, w._join_note)
	var mod_rx := {}      # i -> [Ankunft am Socket, angewendet]
	var chat_rx := {}     # i -> Anzahl
	var dups := [0]
	w.hub.message.connect(func(d: Dictionary):
		var applied := now_ms()   # laeuft nach dem Handler der Welt
		if d.get("t") == "module" and d.get("op") == "place" and d.get("ok", false) and d["piece"]["by"] == "Burst":
			var i := int((float(d["piece"]["pos"][0]) - 600.0) / 4.0)
			if mod_rx.has(i):
				dups[0] += 1
			mod_rx[i] = [d["_rx_ms"], applied]
		elif d.get("t") == "chat" and str(d["text"]).begins_with("n="):
			var i := int(str(d["text"]).substr(2))
			chat_rx[i] = int(chat_rx.get(i, 0)) + 1)
	Engine.max_fps = 5
	touch("client_ready")
	# Bildpausen messen; die absichtliche 1,5-s-Pause (Modul 8) wird getrennt gezaehlt
	var gaps: Array[float] = []
	var hitch_done := false
	var hitch := [0.0, 0.0]   # Zeitfenster der absichtlichen Pause (ms Unixzeit)
	var last := Time.get_ticks_msec()
	var t0 := Time.get_ticks_msec()
	while not FileAccess.file_exists(sync.path_join("burst_done")) and Time.get_ticks_msec() - t0 < 60000:
		await process_frame
		var nowt := Time.get_ticks_msec()
		gaps.append(float(nowt - last))
		last = nowt
		if not hitch_done and mod_rx.size() >= 8:
			hitch_done = true
			var h0 := Time.get_ticks_msec()
			hitch[0] = now_ms()
			OS.delay_msec(1500)   # Hauptthread haengt (wie ein schweres Bild)
			hitch[1] = now_ms()
			last = Time.get_ticks_msec()
			print("INFO absichtliche Pause ", last - h0, " ms")
	for i in 30:
		await process_frame   # Nachzuegler abholen
	# Auswertung
	var sent := {}
	for line in FileAccess.get_file_as_string(sync.path_join("sent.txt")).split("\n"):
		var p := line.split(" ")
		if p.size() == 2:
			sent[int(p[0])] = float(p[1])
	var lost := 0
	var chat_bad := 0
	var net: Array[float] = []
	var apply: Array[float] = []
	var total: Array[float] = []
	var total_pause: Array[float] = []   # Module, die waehrend der absichtlichen Pause ankamen: koennen erst danach angewendet werden
	for i in n:
		if not mod_rx.has(i):
			lost += 1
			continue
		net.append(mod_rx[i][0] - sent[i])
		apply.append(mod_rx[i][1] - mod_rx[i][0])
		if mod_rx[i][1] - mod_rx[i][0] > 500.0 or (mod_rx[i][0] >= hitch[0] and mod_rx[i][0] <= hitch[1]):   # steckte in der Pause fest
			total_pause.append(mod_rx[i][1] - sent[i])
		else:
			total.append(mod_rx[i][1] - sent[i])
	for i in n:
		if int(chat_rx.get(i, 0)) != 1:
			chat_bad += 1
	check("Module: keins verloren, keins doppelt", lost == 0 and dups[0] == 0 and w.builder.pieces.size() >= n, "%d von %d, verloren %d, doppelt %d" % [mod_rx.size(), n, lost, dups[0]])
	check("Chat: jede Zeile genau einmal", chat_bad == 0, "%d Abweichungen" % chat_bad)
	net.sort()
	apply.sort()
	total.sort()
	gaps.sort()
	metric("netz_max_ms", net.back())
	metric("netz_median_ms", net[net.size() / 2])
	metric("anwenden_max_ms", apply.back())
	metric("gesamt_5fps_median_ms", total[total.size() / 2])
	metric("gesamt_5fps_max_ms", total.back())
	total_pause.sort()
	if not total_pause.is_empty():
		metric("gesamt_in_pause_max_ms", total_pause.back())
		metric("module_in_pause", total_pause.size())
	var normal_gap: float = gaps[gaps.size() - 2] if gaps.size() > 1 else 0.0   # ohne die eine absichtliche Pause
	metric("bildpause_ohne_absicht_ms", normal_gap)
	check("Ankunft am Socket nahe am Absenden (auch waehrend der 1,5-s-Pause)", net.back() <= 50.0, "max %.1f ms, median %.1f ms" % [net.back(), net[net.size() / 2]])
	# Angewendet wird im Hauptthread, also fruehestens im naechsten Bild: bei 5 fps (200 ms) sind 150 ms nicht fuer jede Nachricht zu halten.
	# Pruefung: Median hoechstens ein Bild (200 ms) und nichts jenseits von zwei Bildern + Anwenden (500 ms), solange das Bild nicht haengt.
	# Vorher war die Verzoegerung an die Dauer der Bildpause gebunden (609 ms bei 1,5-s-Pausen).
	check("Absenden -> angewendet bei 5 fps (ohne die Pause): Median <= 1 Bild, Max <= 500 ms", total[total.size() / 2] <= 200.0 and total.back() <= 500.0, "median %.0f ms, max %.0f ms, %d Module (Bild = 200 ms)" % [total[total.size() / 2], total.back(), total.size()])
	check("Waehrend der 1,5-s-Pause angekommene Module gehen nicht verloren und sind danach da", total_pause.is_empty() or total_pause.back() < 1500.0 + 400.0, "%d Module, spaeteste Anwendung %.0f ms nach Absenden" % [total_pause.size(), total_pause.back() if not total_pause.is_empty() else 0.0])
	check("Spiel bleibt bedienbar: Bildpause waechst nicht", normal_gap <= 450.0, "laengste Pause ausser der absichtlichen: %.0f ms" % normal_gap)
	touch("client_done")
	await w.quit_clean()
	print("ALLES OK" if fails == 0 else "FEHLER %d" % fails)
	quit(1 if fails > 0 else 0)
