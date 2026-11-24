extends SceneTree

## T146: Client gegen echten Hub (PW_VOTE_S=2) mit zwei Bot-Mitspielern A und B. Alle vier Faelle des Nachtrags mit Gegenprobe:
##  1 Gegenstimme (A Ja, B Nein) -> Zeit unveraendert, Grund mit Name; danach geht die naechste Anfrage wieder
##  2 Ablauf (beide schweigen) -> "keine Antwort von ...", nicht vor ~2 s, Zeit unveraendert
##  3 allein verbunden -> sofort geaendert, KEINE Rueckfrage an mich (Hub-Log "setzt allein" prueft die Shell)
##  4 doppelter Antrag waehrend einer offenen Abstimmung -> "Es laeuft schon eine Abstimmung", die offene wird danach normal entschieden
## dazu der Glueckfall (alle Ja, Tasten-Antwort J auf eine fremde Anfrage). Aufruf ueber tools/world_vote_check.sh -- --hub host:port --go <datei>
var fails := 0
var n_checks := 0
var msgs: Array = []

func check(name: String, ok: bool, value: String = "") -> void:
	n_checks += 1
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func wait_for(pred: Callable, max_frames := 1500) -> bool:
	var t := 0
	while not pred.call() and t < max_frames:
		await process_frame
		t += 1
	return pred.call()

func find_msg(kind: String, from := 0) -> Dictionary:
	for i in range(from, msgs.size()):
		if msgs[i].get("t", "") == kind:
			return msgs[i]
	return {}

func count_msg(kind: String) -> int:
	var c := 0
	for m in msgs:
		if m.get("t", "") == kind:
			c += 1
	return c

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	var ep: String = a[a.find("--hub") + 1]
	var gofile: String = a[a.find("--go") + 1]
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--hub", ep, "--join-welt", "testwelt", "--join-pw", "test", "--join-name", "Godot", "--seed", "1337"])
	root.add_child(w)
	await wait_for(func(): return w.player != null and w.hub != null and w.hub.online, 4000)
	check("im Hub verbunden", w.hub != null and w.hub.online)
	w.hub.message.connect(func(d): msgs.append(d))
	var dp: DebugPanel = w.debug_panel
	var tod = w.time_of_day
	for i in 60:
		await process_frame
	check("Debug-Menue im Hub: Antrag statt lokaler Aenderung", dp.net_request.is_valid())

	# ---- Fall 3: allein verbunden (die Bots warten auf die go-Datei)
	check("3 Vorbedingung: ausser mir niemand verbunden", w.remote.figures.size() == 0)
	msgs.clear()
	dp.set_hour(20.0)
	await wait_for(func(): return absf(tod.hour - 20.0) < 0.3, 600)
	check("3 allein: sofort auf 20:00 geaendert", absf(tod.hour - 20.0) < 0.3, "%.2f" % tod.hour)
	await wait_for(func(): return not find_msg("world_result").is_empty(), 300)
	check("3 allein: Ergebnis ok, KEINE Rueckfrage an mich", find_msg("world_result").get("ok", false) and count_msg("world_vote") == 0 and count_msg("world_wait") == 0, "votes=%d" % count_msg("world_vote"))
	# Gegenprobe: mit Mitspielern waere dieselbe Anfrage eine Rueckfrage (siehe Fall 1)

	# ---- Bots dazuholen
	var gf := FileAccess.open(gofile, FileAccess.WRITE)
	gf.store_string("go")
	gf.close()
	await wait_for(func(): return w.remote.figures.size() >= 2, 3000)
	check("Mitspieler A und B sind da", w.remote.figures.size() >= 2, str(w.remote.figures.size()))

	# ---- Fall 1: Gegenstimme (A Ja, B Nein)
	w.hub.send({"t": "chat", "text": "A=yes B=no"})
	for i in 20:
		await process_frame
	var before: float = tod.hour
	msgs.clear()
	dp.set_hour(6.0)
	await wait_for(func(): return not find_msg("world_result").is_empty(), 900)
	var r1 := find_msg("world_result")
	for i in 30:
		await process_frame
	check("1 Gegenstimme: abgelehnt, Grund nennt BotB", not r1.is_empty() and not r1.get("ok", true) and "BotB" in str(r1.get("reason", "")), str(r1.get("reason", "")))
	check("1 Gegenstimme: Zeit unveraendert (vor %.2f, nach %.2f)" % [before, tod.hour], absf(tod.hour - before) < 0.6)   # die Uhr laeuft weiter (0,007 h/s); der Antrag haette um 14 h verstellt
	check("1 Gegenstimme: kein world_set verteilt", find_msg("world_set").is_empty())
	# Gegenprobe: danach geht die naechste Anfrage wieder (B jetzt Ja) -> Zeit aendert sich wirklich
	w.hub.send({"t": "chat", "text": "A=yes B=yes"})
	for i in 20:
		await process_frame
	msgs.clear()
	dp.set_hour(6.0)
	await wait_for(func(): return absf(tod.hour - 6.0) < 0.3, 900)
	check("1 Gegenprobe: Abstimmung war zu, naechste Anfrage mit allen Ja -> 06:00", absf(tod.hour - 6.0) < 0.3, "%.2f" % tod.hour)

	# ---- Fall 4: doppelter Antrag waehrend einer offenen Abstimmung (A Ja, B schweigt -> die offene laeuft aus)
	w.hub.send({"t": "chat", "text": "A=yes B=silent"})
	for i in 20:
		await process_frame
	before = tod.hour
	msgs.clear()
	var t_start := Time.get_ticks_msec()
	dp.set_hour(14.0)
	dp.net_request.call({"what": "weather", "kind": "rain"})
	await wait_for(func(): return count_msg("world_result") >= 1, 600)
	var dbl := find_msg("world_result")
	check("4 zweiter Antrag: abgelehnt mit 'Es laeuft schon eine Abstimmung'", not dbl.get("ok", true) and "schon eine Abstimmung" in str(dbl.get("reason", "")), str(dbl.get("reason", "")))
	check("4 die offene Abstimmung besteht weiter (der zweite Antrag hat sie nicht beendet, nichts gesetzt)", count_msg("world_result") == 1 and find_msg("world_set").is_empty() and not find_msg("world_wait").is_empty(), "")
	await wait_for(func(): return count_msg("world_result") >= 2, 900)
	var open_res: Dictionary = msgs[msgs.size() - 1] if count_msg("world_result") >= 2 else {}
	var last_res := {}
	for m in msgs:
		if m.get("t", "") == "world_result":
			last_res = m
	check("4 die offene wird danach normal entschieden (Ablauf: keine Antwort von BotB)", count_msg("world_result") == 2 and "keine Antwort von BotB" in str(last_res.get("reason", "")), str(last_res.get("reason", "")))
	check("4 Zeit nicht auf 14:00 (nur der erste Antrag lief, abgelehnt), Wetter unveraendert", absf(tod.hour - before) < 0.6 and find_msg("world_set").is_empty() and dp.free_weather, "%.2f" % tod.hour)

	# ---- Fall 2: Ablauf (beide schweigen), Countdown 2 s
	w.hub.send({"t": "chat", "text": "A=silent B=silent"})
	for i in 20:
		await process_frame
	before = tod.hour
	msgs.clear()
	t_start = Time.get_ticks_msec()
	dp.set_hour(10.0)
	await wait_for(func(): return not find_msg("world_result").is_empty(), 1200)
	var waited := (Time.get_ticks_msec() - t_start) / 1000.0
	var r2 := find_msg("world_result")
	check("2 Ablauf: abgelehnt, 'keine Antwort von BotA, BotB'", not r2.is_empty() and not r2.get("ok", true) and "keine Antwort von" in str(r2.get("reason", "")) and "BotA" in str(r2.get("reason", "")) and "BotB" in str(r2.get("reason", "")), str(r2.get("reason", "")))
	check("2 Ablauf erst nach dem Countdown (>= 1,5 s, < 8 s bei PW_VOTE_S=2; gemessen %.1f s)" % waited, waited >= 1.5 and waited < 8.0)
	check("2 Ablauf: Zeit unveraendert (vor %.2f, nach %.2f)" % [before, tod.hour], absf(tod.hour - before) < 0.6)
	# Gegenprobe Abstimmung zu: Anfrage mit Ja geht wieder
	w.hub.send({"t": "chat", "text": "A=yes B=yes"})
	for i in 20:
		await process_frame
	dp.set_hour(10.0)
	await wait_for(func(): return absf(tod.hour - 10.0) < 0.3, 900)
	check("2 Gegenprobe: danach ist die Abstimmung zu, Anfrage mit allen Ja -> 10:00", absf(tod.hour - 10.0) < 0.3, "%.2f" % tod.hour)

	# ---- Gluecksfall: fremde Anfrage (Bot A Regen), ich antworte per Taste J, B stimmt Ja
	msgs.clear()
	w.hub.send({"t": "chat", "text": "go"})
	await wait_for(func(): return w.world_vote.is_open(), 1200)
	check("Rueckfrage erscheint bei fremder Anfrage", w.world_vote.is_open())
	# der Countdown des Hubs ist kurz (PW_VOTE_S=2): letztes gezeichnetes Bild holen (Render 98, Dialog meist schon sichtbar), sofort antworten
	var shot := root.get_viewport().get_texture().get_image()
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_J
	ev.keycode = KEY_J
	ev.pressed = true
	w.world_vote._input(ev)   # direkt statt ueber die Eingabewarteschlange: der Hub-Countdown (2 s) ist kuerzer als ein langsames Bild
	shot.save_png("res://renders/98_world_vote.png")
	await wait_for(func(): return not dp.free_weather, 900)
	check("Ja (J) -> Wetter Regen erzwungen, Rueckfrage zu", not dp.free_weather and w.weather.forced["rain"] > 0.5 and not w.world_vote.is_open(), str(w.weather.forced))
	print("INFO Pruefungen: ", n_checks)
	check("alle vier Faelle nachgewiesen (Anzahl Pruefungen >= 20)", n_checks >= 20, str(n_checks))
	quit(1 if fails > 0 else 0)
