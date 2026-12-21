extends SceneTree

## T476: Messwerkzeug fuer das Stottern im Hub-Spiel (scripts/net_stats.gd). Prueft das Werkzeug selbst, nicht den Hub:
##  1. Spaetere Eingabe bekannter Abstaende: Perzentile, Luecken und Schuebe kommen richtig heraus.
##  2. Echter Weg (_process, Wanduhr): ein Bild, das in der Nachrichtenverarbeitung haengt, wird als "Nachrichten" gezaehlt, ein gleich langes
##     Bild OHNE Nachrichten als "sonst" (Gegenprobe: ein Zaehler, der alles dem Netz anlastet, faellt hier durch).
##  3. Anbindung: world._on_hub_message meldet jede Nachricht an net_stats (Gegenprobe: im Stand 3011 gibt es net_stats nicht).
## Aufruf ueber tools/net_stats_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

## Knoten, der im Bild VOR dem Messknoten (Prioritaet 0 < 1000) arbeitet: Nachrichten bearbeiten (mit echter Wartezeit) oder nur ein langes Bild machen.
class Worker extends Node:
	var ns: NetStats
	var todo: Array = []   # je Bild: {"msg_ms": int, "other_ms": int}
	func _process(_d: float) -> void:
		if todo.is_empty():
			return
		var job: Dictionary = todo.pop_front()
		if int(job["msg_ms"]) > 0:
			var t0 := Time.get_ticks_usec()
			OS.delay_msec(int(job["msg_ms"]))
			ns.note_msg("creatures", Time.get_ticks_usec() - t0, 0.0)
		if int(job["other_ms"]) > 0:
			OS.delay_msec(int(job["other_ms"]))

## Ein Knoten, der im Bild bewusst Zeit verbraucht (Fresser), und Mitlaeufer mit ein wenig Arbeit.
class Hog extends Node:
	var ms := 40
	func _process(_d: float) -> void:
		OS.delay_msec(ms)
class Idler extends Node:
	var x := 0.0
	func _process(d: float) -> void:
		x += d

## Arbeit waechst mit delta (Rueckkopplung): je Bild 90 % der vergangenen Bildzeit verbrauchen.
class Spiral extends Node:
	func _process(d: float) -> void:
		OS.delay_msec(int(d * 900.0))

## Knoten, der nur jedes 5. Bild 120 ms braucht (wie ein 0,5-s-Takt im Spiel).
class Selten extends Node:
	var k := 0
	func _process(_d: float) -> void:
		k += 1
		if k % 5 == 0:
			OS.delay_msec(120)

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	await process_frame

	# --- 1. bekannte Eingabe -> bekannte Ausgabe -------------------------------------------------
	var s := NetStats.new()
	s.warmup = 0
	for i in 1000:
		s.record_frame(16.0 + (i % 5))   # 16..20 ms
	var a := s.summary()
	check("T476 Bildzeit p50 aus 16..20 ms", absf(float(a["p50"]) - 18.0) <= 1.0, "%.1f" % a["p50"])
	check("T476 Bildzeit p95 aus 16..20 ms", absf(float(a["p95"]) - 20.0) <= 1.0, "%.1f" % a["p95"])
	check("T476 ruhiger Lauf: kein Hitch", int(a["hitches"]) == 0, str(a["hitches"]))
	# Eingang mit Jitter: 20 Snapshots im Takt von 100 ms, dann 450 ms Luecke, dann ein Schub von 4 Snapshots im Abstand von 5 ms
	var t := 1.0e9
	for i in 20:
		s.note_msg("creatures", 100, t)
		t += 100.0
	t += 450.0
	for i in 5:
		s.note_msg("creatures", 100, t)
		t += 5.0
	var g: Dictionary = s.summary()["gaps"]["creatures"]
	check("T476 Luecke >250 ms wird gezaehlt", int(g["late"]) == 1, str(g["late"]))
	check("T476 Schub (Abstand <20 ms) wird gezaehlt", int(g["burst"]) == 4, str(g["burst"]))
	check("T476 groesster Abstand = 550 ms", absf(float(g["max"]) - 550.0) < 1.0, "%.0f" % g["max"])
	check("T476 Abstand p50 = 100 ms (Takt)", absf(float(g["p50"]) - 100.0) < 1.0, "%.0f" % g["p50"])
	check("T476 Verarbeitungszeit je Art summiert", int(s.by_type["creatures"]["n"]) == 25 and int(s.by_type["creatures"]["us"]) == 2500, str(s.by_type["creatures"]))
	s.free()

	# 1b. Langsames Spiel (5 fps, 10 s = 50 Bilder) darf nicht im Aufwaermen verschwinden (Fund vom 18.12.: "0 Bilder"), Aufbauphase zaehlt nicht
	var sl := NetStats.new()
	sl.active = false
	for i in 50:
		sl.record_frame(1500.0)   # Welt wird aufgebaut: Riesenbilder
	sl.note_msg("pos", 100, Time.get_unix_time_from_system() * 1000.0 - 4000.0)   # zurueckgehaltene Nachricht
	check("T476 vor start() zaehlt nichts (Aufbau, zurueckgehaltene Nachrichten)", sl.frames.n == 0 and sl.age.n == 0 and sl.by_type.is_empty() and sl.hitch_total == 0, "%d Bilder, %d Alter" % [sl.frames.n, sl.age.n])
	sl.start()
	for i in 50:
		sl.record_frame(200.0)
	check("T476 5 fps, 10 s: Bilder werden gezaehlt (nicht 0)", sl.frames.n >= 15, "%d von 50" % sl.frames.n)
	check("T476 5 fps: Bildzeit p95 = 200 ms und Hitches erkannt", absf(float(sl.summary()["p95"]) - 200.0) < 1.0 and sl.hitch_total == sl.frames.n, "%.0f ms, %d Hitches" % [sl.summary()["p95"], sl.hitch_total])
	sl.free()

	# --- 2. echter Weg: Wanduhr, Bild mit/ohne Nachrichten ---------------------------------------
	var ns := NetStats.new()
	ns.warmup = 5
	root.add_child(ns)
	var wk := Worker.new()
	wk.ns = ns
	root.add_child(wk)
	for i in 30:
		await process_frame
	wk.todo = [{"msg_ms": 160, "other_ms": 0}]
	for i in 3:
		await process_frame
	wk.todo = [{"msg_ms": 0, "other_ms": 160}]
	for i in 3:
		await process_frame
	wk.todo = [{"msg_ms": 5, "other_ms": 160}]   # Grenzfall: Nachrichten sind da, aber nicht die Ursache
	for i in 3:
		await process_frame
	var hs := ns.hitches
	check("T476 drei Hitches erkannt", hs.size() == 3, str(hs.size()))
	if hs.size() == 3:
		check("T476 Hitch in der Nachrichtenverarbeitung -> Nachrichten (>= 150 ms, 'creatures')", hs[0]["kind"] == "Nachrichten" and float(hs[0]["ms"]) >= 150.0 and hs[0]["top"] == "creatures", "%s %.0f ms" % [hs[0]["kind"], hs[0]["ms"]])
		check("T476 Gegenprobe: gleich langes Bild ohne Nachrichten -> sonst", hs[1]["kind"] == "sonst" and int(hs[1]["msgs"]) == 0, "%s %.0f ms" % [hs[1]["kind"], hs[1]["ms"]])
		check("T476 Grenzfall: 5 ms Nachrichten in 165-ms-Bild -> sonst", hs[2]["kind"] == "sonst" and int(hs[2]["msgs"]) == 1, "%s %.0f ms, Nachrichten %.1f ms" % [hs[2]["kind"], hs[2]["ms"], hs[2]["msg_ms"]])
	check("T476 Zaehler: 1 von 3 Hitches durch Nachrichten", ns.hitch_total == 3 and ns.hitch_msgs == 1, "%d/%d" % [ns.hitch_msgs, ns.hitch_total])
	var sp := ns.summary()
	check("T476 Zerlegung: Physikschritte je Bild gemessen (>= 1 bei 160-ms-Bildern, 60 Hz)", ns.r_steps.n > 0 and float(sp["steps_max"]) >= 2.0, "max %.0f" % sp["steps_max"])
	check("T476 STAT-Zeile enthaelt die Zerlegung", "Zerlegung p50/p95: Skript" in ns.line() and "Draw Calls" in ns.line(), "")
	check("T476 STAT-Zeile nennt Bildzeit, Hitch und Abstaende", ns.line().begins_with("STAT Bildzeit p50/p95/p99/max") and "Hitch >100 ms: 3, davon durch Nachrichten: 1" in ns.line() and "creatures" in ns.line(), "")
	wk.queue_free()
	ns.queue_free()

	# --- 2b. Abschalt-Probe: findet den Fresser in einem Baum mit Mitlaeufern (Gegenprobe: ohne Fresser findet sie nichts) ---
	var toy := Node.new()
	root.add_child(toy)
	var hog_node := Hog.new()
	hog_node.name = "Fresser"
	for i in 37:
		var idl := Idler.new()
		idl.name = "Mitlaeufer%d" % i
		toy.add_child(idl)
		if i == 23:
			toy.add_child(hog_node)
	var nb := NetStats.new()
	root.add_child(nb)
	var rb: Dictionary = await nb.run_bisect(toy, 3, 3)
	var hogs: Array = rb["hogs"]
	check("T476 Abschalt-Probe: findet den Fresser unter 38 Knoten", hogs.size() == 1 and str(hogs[0]["path"]).ends_with("/Fresser"), "%s" % [str(hogs)])
	check("T476 Abschalt-Probe: gesparte Zeit passt zu 40 ms (25..60)", hogs.size() == 1 and float(hogs[0]["drop"]) >= 25.0 and float(hogs[0]["drop"]) <= 60.0, "%.1f ms" % (float(hogs[0]["drop"]) if hogs.size() == 1 else -1.0))
	check("T476 Abschalt-Probe: alles abgeschaltet -> Bildzeit sinkt (alle aus < Grundlinie - 25 ms)", float(rb["all_off"]) < float(rb["base"]) - 25.0, "%.0f -> %.0f ms" % [rb["base"], rb["all_off"]])
	check("T476 Abschalt-Probe: stellt alles wieder her", hog_node.is_processing() and toy.get_child(0).is_processing(), "")
	hog_node.ms = 0   # Gegenprobe: derselbe Baum ohne Fresser
	var rc: Dictionary = await nb.run_bisect(toy, 3, 3)
	check("T476 Gegenprobe: ohne Fresser keine Funde", (rc["hogs"] as Array).is_empty(), str(rc["hogs"]))
	check("T476 Abschalt-Probe: Text nennt Fund", "Fresser" in nb.bisect_text(rb) and "keiner" in nb.bisect_text(rc), "")
	# Teilbaum-Messung: der Fresser liegt zwei Ebenen tief in "GruppeX", Rauschen und Reihenfolge werden gemeldet
	var gx := Node.new()
	gx.name = "GruppeX"
	var gy := Node.new()
	gy.name = "Unter"
	gx.add_child(gy)
	toy.add_child(gx)
	var hog2 := Hog.new()
	hog2.name = "Fresser2"
	hog2.ms = 40
	gy.add_child(hog2)
	hog_node.ms = 0
	for i in 5:
		var idl2 := Idler.new()
		idl2.name = "Gx%d" % i
		gx.add_child(idl2)
	var rg: Dictionary = await nb.run_groups(toy, 3)
	var gl: Array = rg["groups"]
	check("T476 Gruppenmessung: Teilbaum mit dem Fresser steht oben", gl.size() > 0 and gl[0]["name"] == "GruppeX" and float(gl[0]["drop"]) >= 25.0, str(gl.slice(0, 2)))
	check("T476 Gruppenmessung: Mitlaeufer-Gruppen sparen < 15 ms", gl.size() > 1 and float(gl[1]["drop"]) < 15.0, "%.1f ms" % (float(gl[1]["drop"]) if gl.size() > 1 else -1.0))
	check("T476 Gruppenzeile nennt Rauschen und Teilbaum", "Rauschen" in nb.groups_text(rg) and "GruppeX" in nb.groups_text(rg), "")
	check("T476 Knotenliste nennt Fresser mit Klasse", "GruppeX/Unter/Fresser2" in nb.nodes_text(toy), "")
	hog2.ms = 0   # Gegenprobe: ohne Fresser spart kein Teilbaum etwas
	var rg0: Dictionary = await nb.run_groups(toy, 3)
	check("T476 Gegenprobe Gruppen: ohne Fresser spart kein Teilbaum >= 15 ms", float((rg0["groups"] as Array)[0]["drop"]) < 15.0, "%.1f ms" % float((rg0["groups"] as Array)[0]["drop"]))
	# Delta-Probe: Knoten mit delta-proportionaler Arbeit steht oben, feste Last und Mitlaeufer nicht
	var spi := Spiral.new()
	spi.name = "SpiraleD"
	toy.add_child(spi)
	var fest := Hog.new()   # feste Last: 5 ms, unabhaengig von delta
	fest.name = "Fest5"
	fest.ms = 5
	toy.add_child(fest)
	var dl: Array = nb.run_delta_probe(toy)
	check("T476 Delta-Probe: delta-proportionaler Knoten steht oben (0,5 s -> ~450 ms)", dl.size() > 0 and str(dl[0]["path"]).begins_with("SpiraleD") and float(dl[0]["large"]) >= 300.0 and float(dl[0]["small"]) < 40.0, str(dl.slice(0, 1)))
	var fest_e := {}
	for e in dl:
		if str(e["path"]).begins_with("Fest5"):
			fest_e = e
	check("T476 Delta-Probe: feste Last bleibt gleich (5 ms -> 5 ms +-3)", not fest_e.is_empty() and absf(float(fest_e["large"]) - float(fest_e["small"])) < 3.0, str(fest_e))
	check("T476 Delta-Zeile nennt Summe und Rechenprobe", "Summe" in nb.delta_text(dl, 1.5) and "Rechenprobe 1.5 ms" in nb.delta_text(dl, 1.5), "")
	check("T476 Rechenprobe liefert eine Zeit > 0", nb.cpu_probe(50000) > 0.0, "")
	spi.free()
	fest.free()

	# Zeitlupen-Probe: feste Last bleibt, delta-proportionale Last (Rueckkopplung) bricht bei kleinem Massstab ein
	hog2.ms = 40
	var z_fest: Array = await nb.run_timescale([1.0, 0.05], 3)
	check("T476 Zeitlupe: feste Last (40 ms je Bild) bleibt bei Massstab 0,05 (>= 70 %)", float(z_fest[1][1]) >= 0.7 * float(z_fest[0][1]), "%.0f -> %.0f ms" % [z_fest[0][1], z_fest[1][1]])
	hog2.ms = 0
	var spiral := Spiral.new()
	spiral.name = "Spirale"
	toy.add_child(spiral)
	var sp_extra := Hog.new()   # Grundlast, damit die Rueckkopplung anspringt (T = c / (1 - 0,9))
	sp_extra.ms = 10
	toy.add_child(sp_extra)
	var z_sp: Array = await nb.run_timescale([1.0, 0.05], 4)
	check("T476 Zeitlupe: delta-proportionale Last bricht bei Massstab 0,05 ein (< 60 %, feste Last bleibt >= 70 %)", float(z_sp[1][1]) < 0.6 * float(z_sp[0][1]), "%.0f -> %.0f ms" % [z_sp[0][1], z_sp[1][1]])
	check("T476 Zeitlupe stellt time_scale wieder her", is_equal_approx(Engine.time_scale, 1.0), str(Engine.time_scale))
	check("T476 Zeitlupen-Zeile nennt Massstab", "Zeitmassstab 0.05" in nb.timescale_text(z_sp), "")
	spiral.queue_free()
	sp_extra.queue_free()
	# Kurve: Fresser steht in der Mitte, die Kurve faellt erst nach dem Schritt, der ihn einschliesst
	hog2.ms = 40
	var cv: Array = await nb.run_curve(toy, 8, 2)
	var first_drop := -1
	for e in cv:
		if float(e[1]) < 0.5 * float(cv[0][1]):
			first_drop = int(e[0])
			break
	var idx_hog := nb.bisect_candidates(toy).find(hog2)
	check("T476 Kurve: Sprung erst im Schritt, der den Fresser einschliesst", first_drop > idx_hog and first_drop <= idx_hog + 8, "Fresser auf Platz %d, Sprung bei %d" % [idx_hog + 1, first_drop])
	check("T476 Kurve: stellt alles wieder her", hog2.is_processing(), "")
	check("T476 Kurvenzeile nennt Schritte", "BISECT-KURVE" in nb.curve_text(cv) and "0 aus:" in nb.curve_text(cv), "")
	nb.queue_free()
	toy.queue_free()

	# --- 2c. Knotenprofil: wer verbraucht die Zeit in den langen Bildern (nicht: wer ist im Mittel teuer) ---
	var ptoy := Node.new()
	root.add_child(ptoy)
	for i in 3:
		var pid := Idler.new()
		pid.name = "Ruhig%d" % i
		ptoy.add_child(pid)
	var psel := Selten.new()
	psel.name = "Selten"
	ptoy.add_child(psel)
	for i in 2:
		var pid2 := Idler.new()
		pid2.name = "Ruhig%d" % (i + 3)
		ptoy.add_child(pid2)
	var np := NetStats.new()
	np.warmup = 0
	root.add_child(np)
	var n_prof := np.setup_profile(ptoy)
	for i in 70:
		await process_frame
	check("T476 Profil: alle 6 arbeitenden Knoten erfasst", n_prof == 6, str(n_prof))
	var prios: Array = []
	for ch in ptoy.get_children():
		prios.append(ch.process_priority)
	var ordered := true
	for i in range(1, prios.size()):
		if not (prios[i] > prios[i - 1]):
			ordered = false
	check("T476 Profil: Reihenfolge der Knoten bleibt (Prioritaeten steigen in Baumreihenfolge)", ordered, str(prios))
	var si := np._pf_labels.find(np._pf_labels.filter(func(l): return l.begins_with("Selten"))[0])
	var slow_mean: float = np._pf_slow_sum[si] / maxf(float(np._pf_slow_n), 1.0)
	var fast_mean: float = np._pf_fast_sum[si] / maxf(float(np._pf_fast_n), 1.0)
	check("T476 Profil: der seltene Fresser kostet in langen Bildern ~120 ms (100..160), in normalen ~0", np._pf_slow_n >= 8 and slow_mean >= 100.0 and slow_mean <= 160.0 and fast_mean < 5.0, "lang %.0f ms (%d Bilder), normal %.1f ms (%d Bilder)" % [slow_mean, np._pf_slow_n, fast_mean, np._pf_fast_n])
	var worst_quiet := 0.0
	for i in np._pf_nodes.size():
		if i != si:
			worst_quiet = maxf(worst_quiet, np._pf_slow_sum[i] / maxf(float(np._pf_slow_n), 1.0))
	check("T476 Gegenprobe Profil: ruhige Knoten werden in langen Bildern nicht beschuldigt (< 5 ms)", worst_quiet < 5.0, "%.2f ms" % worst_quiet)
	check("T476 Profilzeile nennt den Fresser zuerst", np.profile_text().find("Selten") >= 0 and np.profile_text().find("Selten") < np.profile_text().find("Ruhig"), np.profile_text().substr(0, 150))
	np.queue_free()
	ptoy.queue_free()

	# --- 3. Anbindung an die Welt -----------------------------------------------------------------
	OS.set_environment("PW_CFG_PATH", "user://net_stats_check_cfg.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerSettings.path()))
	PlayerSettings.reload()
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.hub = HubLink.new()   # nur fuer my_id; kein Netz
	w.add_child(w.hub)
	w.net_stats = NetStats.new()
	w.net_stats.warmup = 0
	w.add_child(w.net_stats)
	var now_ms := Time.get_unix_time_from_system() * 1000.0
	for i in 3:
		w._on_hub_message({"t": "unbekannt_t476", "_rx_ms": now_ms - 30.0})
	var bt: Dictionary = w.net_stats.by_type
	check("T476 world._on_hub_message meldet jede Nachricht (3 von 3)", bt.has("unbekannt_t476") and int(bt["unbekannt_t476"]["n"]) == 3, str(bt))
	check("T476 Alter am Hauptthread gemessen (>= 25 ms bei 30 ms Vorlauf)", float(w.net_stats.age.maxv()) >= 25.0, "%.1f ms" % w.net_stats.age.maxv())
	# Posten von world._process einzeln (Diagnose): Schluessel vorhanden, Signatur-Abweichung erzeugt einen sync-Posten (Gegenprobe: unveraendert -> kein sync)
	w.objects.sync(w)
	var p0: Dictionary = w.net_probe_parts(0.5)
	check("T476 Welt-Posten: alle Schluessel gemessen", p0.has("finds") and p0.has("objekte_signatur") and p0.has("objekte_sync") and p0.has("objekte_tick") and p0.has("zufluesse") and p0.has("bienenstoecke") and p0.has("karte_aufdecken") and p0.has("segmente") and p0.has("kreaturen"), str(p0.keys()))
	check("T476 Welt-Posten: Signatur gleich -> kein sync", p0["sig_geaendert"] == false and float(p0["objekte_sync"]) < 0.5, "sig_geaendert %s, sync %.2f ms" % [str(p0["sig_geaendert"]), p0["objekte_sync"]])
	w.objects._sig = "veraendert"
	var p1: Dictionary = w.net_probe_parts(0.5)
	check("T476 Welt-Posten: Signatur weicht ab -> sync wird gemessen (> 0,1 ms, Gegenprobe zum Fall ohne Abweichung)", p1["sig_geaendert"] == true and float(p1["objekte_sync"]) > 0.1, "sync %.2f ms" % float(p1["objekte_sync"]))
	check("T476 Welt-Posten: Positions-Versand einzeln gemessen (Strahl nach oben, Bauteile)", p0.has("pos_dach_strahl") and p0.has("strahl_hoch_direkt") and p0.has("ein_schritt_bauteile") and int(p0["bauteile"]) >= 0, str(p0.get("bauteile", "-")))
	check("T476 Welt-Zeile nennt Posten und Signatur", "objekte_sync" in w.net_stats.world_parts_text(w) and "Signatur geaendert" in w.net_stats.world_parts_text(w), "")
	quit(1 if fails > 0 else 0)
