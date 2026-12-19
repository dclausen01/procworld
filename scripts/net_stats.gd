class_name NetStats
extends Node
## T476: Messung fuer "Stottern im Hub-Spiel". Trennt drei Ursachen, die sich im Spiel gleich anfuehlen:
##   1. Bildzeit-Spitzen auf dem Client, verursacht durch die Verarbeitung der Hub-Nachrichten (Hauptthread),
##   2. Bildzeit-Spitzen aus anderen Gruenden (Rendern, Physik, GPU) - Nachrichten sind dann unschuldig,
##   3. unregelmaessiger Nachrichteneingang (Leitung/Funnel): Abstaende zwischen zwei Snapshots am Socket gemessen (`_rx_ms` des Netz-Threads,
##      also ohne Einfluss der Bildrate). Ein Snapshot kommt nominal alle 100 ms; grosse Luecken gefolgt von Schueben (Abstand < 20 ms) = Jitter.
## Immer an (ein paar Mikrosekunden je Nachricht), Ausgabe nur mit --net-stat oder PROCWORLD_NETSTAT=1: STAT-Zeile alle 10 s auf stdout und in
## user://netstat.log, dazu jeder Hitch (Bild > 100 ms) mit Ursache. Nicht gemessen (braucht den Hub): Roundtrip-Zeit und Zeit je Hub-Tick.

const HITCH_MS := 100.0
const WINDOW := 1200          ## Bilder im Fenster (20 s bei 60 fps)
const GAP_WINDOW := 600       ## Nachrichten je Art im Fenster (rund 60 s bei 10 Hz)
const REPORT_S := 10.0
const NOMINAL_GAP_MS := 100.0 ## Snapshot-Takt des Hubs (10 Hz)
const BURST_GAP_MS := 20.0
const MAX_AGE_MS := 5000.0    ## aeltere Nachrichten waren zurueckgehalten (hold beim Laden), nicht verspaetet
const TRACKED: Array[String] = ["pos", "creatures", "ponies"]
const LOG_PATH := "user://netstat.log"

class Ring:
	var a := PackedFloat32Array()
	var n := 0
	var i := 0
	func _init(size: int) -> void:
		a.resize(size)
	func push(v: float) -> void:
		a[i] = v
		i = (i + 1) % a.size()
		n = mini(n + 1, a.size())
	func values() -> PackedFloat32Array:
		return a.slice(0, n) if n < a.size() else a.duplicate()
	func pct(p: float) -> float:
		if n == 0:
			return 0.0
		var s := values()
		s.sort()
		return s[clampi(int(ceil(p * n)) - 1, 0, n - 1)]
	func tail_avg(k: int) -> float:   ## Mittel der letzten k Eintraege
		var m := mini(k, n)
		if m == 0:
			return 0.0
		var sum := 0.0
		for j in m:
			sum += a[(i - 1 - j + a.size()) % a.size()]
		return sum / m
	func maxv() -> float:
		var m := 0.0
		for v in values():
			m = maxf(m, v)
		return m
	func count_gt(x: float) -> int:
		var c := 0
		for v in values():
			if v > x:
				c += 1
		return c
	func count_lt(x: float) -> int:
		var c := 0
		for v in values():
			if v < x:
				c += 1
		return c

var enabled := false          ## STAT-Zeilen ausgeben
var warmup := 30              ## die ersten Bilder nach start() zaehlen nicht (bei 5 fps waeren 120 Bilder 24 s Blindflug gewesen)
var active := true            ## false = Welt wird noch aufgebaut / Hub-Stau wird zugestellt: nichts zaehlt (world.gd ruft start() danach)
var frames := Ring.new(WINDOW)       ## Bildzeit ms
var msg_ms := Ring.new(WINDOW)       ## Zeit in Hub-Nachrichten je Bild (ms)
var msg_n := Ring.new(WINDOW)        ## Nachrichten je Bild
var age := Ring.new(WINDOW)          ## Alter einer Nachricht beim Verarbeitungsbeginn (ms): Socket -> Hauptthread
## Zerlegung der Bildzeit (aus den Engine-Messwerten, je Bild): wohin gehen die ms?
var r_proc := Ring.new(WINDOW)       ## Skript _process aller Knoten (ms)
var r_phys := Ring.new(WINDOW)       ## Physik je Bild (ms), alle Schritte zusammen
var r_steps := Ring.new(WINDOW)      ## Physikschritte je Bild (> 1: Aufholen, bei vielen droht die Abwaertsspirale)
var r_rcpu := Ring.new(WINDOW)       ## Rendern CPU (ms)
var r_rgpu := Ring.new(WINDOW)       ## Rendern GPU (ms, 0 = Treiber meldet nichts)
var r_draw := Ring.new(WINDOW)       ## Draw Calls je Bild
var r_prim := Ring.new(WINDOW)       ## Dreiecke je Bild
var _last_phys := -1
## Abschalt-Probe (--net-bisect / PROCWORLD_NETBISECT=1): findet den Knoten, dessen _process die Skriptzeit frisst. Opt-in, weil das Spiel fuer ein bis zwei
## Minuten sichtbar stoert (Knoten werden einzeln kurz abgeschaltet). Laeuft erst, wenn die Bildzeit laenger als BISECT_MIN_MS ist, hoechstens 3 Mal.
const BISECT_MIN_MS := 100.0   ## Bildzeit (ms), ab der die Probe loslaeuft
const BISECT_DROP_MS := 15.0   ## ein Knoten zaehlt als Fund, wenn sein Abschalten mindestens so viel Skriptzeit spart
var bisect := false
var _bisect_due := 20.0
var _bisect_tries := 0
var _bisect_running := false
## Knotenprofil (--net-profile / PROCWORLD_NETPROFILE=1): je arbeitendem Knoten zwei winzige Messknoten VOR und NACH seinem _process (eigene Prioritaet in
## der alten Reihenfolge). Zeigt im laufenden Spiel, wer in langen Bildern (> HITCH_MS) die Zeit braucht. Opt-in, weil es die Prioritaeten der Knoten umnummeriert
## (Reihenfolge untereinander bleibt, nur gegenueber Knoten mit Prioritaet 0 ausserhalb der Liste verschiebt sie sich).
var profile := false
var _pf_nodes: Array = []
var _pf_t0 := PackedInt64Array()
var _pf_cur := PackedInt64Array()        ## us dieses Bildes je Knoten
var _pf_slow_sum := PackedFloat64Array() ## ms in Hitch-Bildern
var _pf_fast_sum := PackedFloat64Array() ## ms in normalen Bildern
var _pf_slow_n := 0
var _pf_fast_n := 0
var _pf_labels: Array[String] = []
var probe_lines: Array[String] = []   ## Ergebnisse der Probe; werden nach jeder STAT-Zeile wiederholt (sonst scrollen sie aus dem Terminal)
var gaps := {}                       ## Art -> Ring der Abstaende am Socket (ms)
var by_type := {}                    ## Art -> {n, us, max_us}
var hitches: Array = []              ## letzte Hitches: {t, ms, msgs, msg_ms, top, kind}
var hitch_total := 0
var hitch_msgs := 0                  ## davon durch Nachrichtenverarbeitung (>= 50 % der Bildzeit)
var frame_count := 0
var log_path := LOG_PATH
var _last_rx := {}
var _f_msgs := 0
var _f_us := 0
var _f_top := ""
var _f_top_us := 0
var _last_us := 0
var _report_t := 0.0
var _skipped := 0

func _init() -> void:
	process_priority = 1000       # zuletzt im Bild: Nachrichten dieses Bildes sind bereits gezaehlt
	for t in TRACKED:
		gaps[t] = Ring.new(GAP_WINDOW)

func _ready() -> void:
	if is_inside_tree():
		RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)   # CPU-/GPU-Renderzeit je Bild

## Engine-Messwerte des letzten Bildes in die Zerlegung schreiben (nur _process; Pruefungen koennen es ebenfalls rufen).
func sample_engine() -> void:
	if not active:
		return
	var steps := 0
	var pf := Engine.get_physics_frames()
	if _last_phys >= 0:
		steps = pf - _last_phys
	_last_phys = pf
	r_proc.push(Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
	r_phys.push(Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0)
	r_steps.push(steps)
	var vp := get_viewport().get_viewport_rid() if is_inside_tree() else RID()
	r_rcpu.push(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.get_frame_setup_time_cpu() if vp.is_valid() else 0.0)
	r_rgpu.push(RenderingServer.viewport_get_measured_render_time_gpu(vp) if vp.is_valid() else 0.0)
	r_draw.push(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	r_prim.push(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))

class PfProbe extends Node:
	var ns: NetStats
	var idx := 0
	var is_begin := true
	func _process(_d: float) -> void:
		ns._pf_hit(idx, is_begin)

func _pf_hit(i: int, begin: bool) -> void:
	var now := Time.get_ticks_usec()
	if begin:
		_pf_t0[i] = now
	else:
		_pf_cur[i] += now - _pf_t0[i]

## Knoten in Baumreihenfolge (Vorordnung = Reihenfolge, in der gleichrangige Knoten laufen), nur solche mit Prioritaet 0.
func _pf_collect(root: Node, out: Array) -> void:
	for c in root.get_children():
		if c != self and not (c is HubLink) and not (c is PfProbe) and (c.is_processing() or c.is_processing_internal()) and c.process_priority == 0 and c.get_script() != null:
			out.append(c)
		_pf_collect(c, out)

func setup_profile(root: Node) -> int:
	_pf_nodes.clear()
	_pf_collect(root, _pf_nodes)
	var n := _pf_nodes.size()
	_pf_t0.resize(n)
	_pf_cur.resize(n)
	_pf_slow_sum.resize(n)
	_pf_fast_sum.resize(n)
	_pf_labels.clear()
	for i in n:
		var node: Node = _pf_nodes[i]
		_pf_labels.append(node_label(node, root))
		node.process_priority = 10 + i * 3
		for b in [true, false]:
			var pb := PfProbe.new()
			pb.ns = self
			pb.idx = i
			pb.is_begin = b
			pb.process_priority = 10 + i * 3 + (-1 if b else 1)
			add_child(pb)
	profile = true
	return n

func _pf_end_frame(ms: float) -> void:
	var slow := ms > HITCH_MS
	for i in _pf_nodes.size():
		var d := _pf_cur[i] / 1000.0
		if slow:
			_pf_slow_sum[i] += d
		else:
			_pf_fast_sum[i] += d
		_pf_cur[i] = 0
	if slow:
		_pf_slow_n += 1
	else:
		_pf_fast_n += 1

func profile_text(top := 6) -> String:
	if _pf_nodes.is_empty():
		return "PROFIL aus"
	var idx: Array = range(_pf_nodes.size())
	var slow_n := maxi(_pf_slow_n, 1)
	var fast_n := maxi(_pf_fast_n, 1)
	idx.sort_custom(func(a, b): return _pf_slow_sum[a] / slow_n > _pf_slow_sum[b] / slow_n)
	var parts: Array[String] = []
	var total_slow := 0.0
	var total_fast := 0.0
	for i in _pf_nodes.size():
		total_slow += _pf_slow_sum[i] / slow_n
		total_fast += _pf_fast_sum[i] / fast_n
	for k in mini(top, idx.size()):
		var i: int = idx[k]
		parts.append("%s %.1f ms (normal %.1f)" % [_pf_labels[i], _pf_slow_sum[i] / slow_n, _pf_fast_sum[i] / fast_n])
	return "PROFIL in %d langen Bildern (>%d ms), Mittel je Knoten; in %d normalen daneben | Summe aller Knoten: lang %.1f ms, normal %.1f ms | %s" % [_pf_slow_n, int(HITCH_MS), _pf_fast_n, total_slow, total_fast, "; ".join(parts)]

func profile_reset() -> void:
	for i in _pf_nodes.size():
		_pf_slow_sum[i] = 0.0
		_pf_fast_sum[i] = 0.0
	_pf_slow_n = 0
	_pf_fast_n = 0

## Ab jetzt zaehlt es: nach hub.release() (zurueckgehaltene Nachrichten sind zugestellt), Messfenster leer.
func start() -> void:
	active = true
	_skipped = 0
	frames = Ring.new(WINDOW)
	msg_ms = Ring.new(WINDOW)
	msg_n = Ring.new(WINDOW)
	age = Ring.new(WINDOW)
	for r in ["r_proc", "r_phys", "r_steps", "r_rcpu", "r_rgpu", "r_draw", "r_prim"]:
		set(r, Ring.new(WINDOW))
	_last_phys = -1
	for t in TRACKED:
		gaps[t] = Ring.new(GAP_WINDOW)
	by_type.clear()
	_last_rx.clear()
	hitches.clear()
	hitch_total = 0
	hitch_msgs = 0
	frame_count = 0
	_f_msgs = 0
	_f_us = 0
	_f_top = ""
	_f_top_us = 0
	_report_t = 0.0

## Aufruf fuer JEDE verarbeitete Hub-Nachricht (usec = Dauer der Verarbeitung, rx_ms = Ankunft am Socket, Unix-ms; 0 = unbekannt).
func note_msg(t: String, usec: int, rx_ms: float) -> void:
	if not active:
		return
	var s: Dictionary = by_type.get(t, {"n": 0, "us": 0, "max_us": 0})
	s["n"] += 1
	s["us"] += usec
	s["max_us"] = maxi(int(s["max_us"]), usec)
	by_type[t] = s
	_f_msgs += 1
	_f_us += usec
	if usec >= _f_top_us:
		_f_top_us = usec
		_f_top = t
	if rx_ms > 0.0:
		var a := Time.get_unix_time_from_system() * 1000.0 - rx_ms - usec / 1000.0
		if a >= 0.0 and a <= MAX_AGE_MS:
			age.push(a)
		if gaps.has(t):
			if _last_rx.has(t):
				(gaps[t] as Ring).push(maxf(rx_ms - float(_last_rx[t]), 0.0))
			_last_rx[t] = rx_ms

## Ein Bild abschliessen (ms = Wanduhr zwischen zwei _process-Aufrufen). Oeffentlich, damit Pruefungen es mit festen Werten fuettern koennen.
func record_frame(ms: float) -> void:
	if not active:
		return
	var m_ms := _f_us / 1000.0
	var m_n := _f_msgs
	var top := _f_top
	_f_msgs = 0
	_f_us = 0
	_f_top = ""
	_f_top_us = 0
	if _skipped < warmup:
		_skipped += 1
		return
	frame_count += 1
	if profile:
		_pf_end_frame(ms)
	frames.push(ms)
	msg_ms.push(m_ms)
	msg_n.push(m_n)
	if ms > HITCH_MS:
		var by_msgs := m_ms >= ms * 0.5
		hitch_total += 1
		if by_msgs:
			hitch_msgs += 1
		var h := {"t": Time.get_ticks_msec() / 1000.0, "ms": ms, "msgs": m_n, "msg_ms": m_ms, "top": top, "kind": "Nachrichten" if by_msgs else "sonst"}
		hitches.append(h)
		if hitches.size() > 50:
			hitches.pop_front()
		if enabled:
			_log("HITCH t=%.1f s Bild=%.0f ms Nachrichten=%d (%.1f ms, groesste: %s) Ursache=%s" % [h["t"], ms, m_n, m_ms, top if top != "" else "-", h["kind"]])

func _process(delta: float) -> void:
	var now := Time.get_ticks_usec()
	if _last_us != 0:
		sample_engine()
		record_frame((now - _last_us) / 1000.0)
	_last_us = now
	_report_t += delta
	if enabled and _report_t >= REPORT_S:
		_report_t = 0.0
		_log(line())
		for pl in probe_lines:
			print("(Probe, Wiederholung) ", pl)
		if profile:
			_log(profile_text())
			profile_reset()
	if bisect and active and not _bisect_running and _bisect_tries < 3:
		_bisect_due -= delta
		if _bisect_due <= 0.0:
			_bisect_due = 30.0
			if frames.n >= 10 and frames.tail_avg(10) > BISECT_MIN_MS:
				_bisect_tries += 1
				_bisect_async()

func _bisect_async() -> void:
	_bisect_running = true
	var was := active
	active = false   # waehrend der Probe laufen die Bilder absichtlich anders: nicht mitzaehlen
	var root := get_parent()
	_log(nodes_text(root))
	var cpu_slow := cpu_probe()   # feste Rechenaufgabe im (langsamen) Ausgangszustand
	var wl := world_parts_text(root)
	_log(wl)
	probe_lines.append(wl)
	var dl: Array = run_delta_probe(root)
	_log(delta_text(dl, cpu_slow))
	probe_lines.append(delta_text(dl, cpu_slow))
	var zl: Array = await run_timescale()
	_log(timescale_text(zl))
	probe_lines.append(timescale_text(zl))
	var cv: Array = await run_curve(root)
	_log(curve_text(cv))
	probe_lines.append(curve_text(cv))
	var grp: Dictionary = await run_groups(root)
	_log(groups_text(grp))
	probe_lines.append(groups_text(grp))
	var res: Dictionary = await run_bisect(root)
	_log(bisect_text(res))
	probe_lines.append(bisect_text(res))
	var cpu_end := cpu_probe()   # dieselbe Aufgabe nach der Zeitlupe (Spiel ist dann meist im schnellen Zustand)
	var cpu_line := "BISECT-CPU feste Rechenaufgabe (300000 Schritte): vorher %.1f ms, nachher %.1f ms (Bildzeit vorher %.0f ms)" % [cpu_slow, cpu_end, frames.tail_avg(10)]
	_log(cpu_line)
	probe_lines.append(cpu_line)
	active = was
	_bisect_running = false

## Knoten unter `root`, die im Bild arbeiten (_process oder interner Prozess), ohne den Messknoten und die Hub-Verbindung.
func bisect_candidates(root: Node) -> Array:
	var out: Array = []
	var stack: Array = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n == self or n is HubLink:
			continue
		if n.is_processing() or n.is_processing_internal():
			out.append(n)
	return out

## Mittlere Bildzeit (ms) ueber frames_n Bilder, Wanduhr zwischen zwei Bildanfaengen. Bewusst nicht Performance.TIME_PROCESS: das liefert
## ohne echtes Fenster 0. Im Spiel ist die Bildzeit bei diesem Fehlerbild fast gleich der Skriptzeit (Render CPU/GPU zusammen ~12 ms).
func _measure_proc(frames_n: int) -> float:
	var tree := get_tree()
	await tree.process_frame   # ein Bild einschwingen
	var t0 := Time.get_ticks_usec()
	for i in frames_n:
		await tree.process_frame
	return (Time.get_ticks_usec() - t0) / 1000.0 / frames_n

static func _switch(nodes: Array, state: Dictionary, on: bool) -> void:
	for n in nodes:
		if is_instance_valid(n):
			n.set_process(on and state[n][0])
			n.set_process_internal(on and state[n][1])

## Halbierungssuche nach den groessten Skriptzeit-Fressern. Gibt {base, all_off, n, hogs: [{path, cls, drop}], rest} zurueck; stellt alles wieder her.
func run_bisect(root: Node, max_hogs := 4, frames_n := 3) -> Dictionary:
	var cands := bisect_candidates(root)
	var state := {}
	for n in cands:
		state[n] = [n.is_processing(), n.is_processing_internal()]
	var res := {"base": 0.0, "all_off": 0.0, "n": cands.size(), "hogs": [], "rest": 0.0}
	var cur: float = await _measure_proc(frames_n)
	res["base"] = cur
	_switch(cands, state, false)
	res["all_off"] = await _measure_proc(frames_n)   # bleibt das hoch, liegt die Zeit NICHT in einem _process (Signale, await, Tweens, Animation, Rendern ...)
	_switch(cands, state, true)
	var off: Array = []
	for round in max_hogs:
		var pool: Array = cands.filter(func(n): return is_instance_valid(n) and not off.has(n))
		while pool.size() > 1:
			var half := pool.size() / 2
			var a_part: Array = pool.slice(0, half)
			var b_part: Array = pool.slice(half)
			_switch(a_part, state, false)
			var ta: float = await _measure_proc(2)
			_switch(a_part, state, true)
			_switch(b_part, state, false)
			var tb: float = await _measure_proc(2)
			_switch(b_part, state, true)
			pool = a_part if ta <= tb else b_part
		if pool.is_empty():
			break
		var hog: Node = pool[0]
		_switch([hog], state, false)
		var t: float = await _measure_proc(frames_n)
		if cur - t < BISECT_DROP_MS:
			_switch([hog], state, true)
			break
		res["hogs"].append({"path": str(hog.get_path()), "cls": (str(hog.get_script().resource_path) if str(hog.get_script().resource_path) != "" else hog.get_class()) if hog.get_script() != null else hog.get_class(), "drop": cur - t})
		cur = t
		off.append(hog)
	res["rest"] = cur
	_switch(cands, state, true)
	return res

## Posten von world._process einzeln gemessen (die Welt liefert sie: net_probe_parts). Leer, wenn `root` keine Welt ist.
func world_parts_text(root: Node) -> String:
	if not root.has_method("net_probe_parts"):
		return "BISECT-WELT keine Welt (net_probe_parts fehlt)"
	var parts: Dictionary = root.net_probe_parts(0.5)
	var keys := parts.keys()
	keys.sort_custom(func(a, b): return float(parts[a]) > float(parts[b]) if (parts[a] is float and parts[b] is float) else false)
	var items: Array[String] = []
	for k in keys:
		if parts[k] is float:
			items.append("%s %.1f ms" % [k, parts[k]])
	return "BISECT-WELT world._process bei delta 0,5 s, Posten einzeln | %s | Signatur geaendert: %s | Kreaturenliste: %s | Bauteile: %s | Hub online: %s" % [", ".join(items), str(parts.get("sig_geaendert", "?")), str(parts.get("kreaturen", "?")), str(parts.get("bauteile", "?")), str(parts.get("hub_online", "?"))]

## Feste Rechenaufgabe (ms). Gleich im langsamen und im schnellen Zustand = die Bildzeit ist echte Arbeit; viel laenger im langsamen = der Hauptthread
## wird ausgebremst (anderer Thread, Systemlast), nicht die Skripte.
func cpu_probe(n := 300000) -> float:
	var t0 := Time.get_ticks_usec()
	var x := 0.0
	for i in n:
		x += sqrt(float(i)) * 0.5
	if x < 0.0:
		print(x)   # nur damit die Schleife nicht wegoptimiert aussieht
	return (Time.get_ticks_usec() - t0) / 1000.0

## Direktaufruf: je arbeitendem Knoten _process mit kleinem und grossem delta, Zeit je Aufruf. Zeigt Knoten, deren Arbeit mit delta waechst.
## ACHTUNG: ruft _process wirklich auf (Spielzustand schreitet um das delta fort); nur fuer die Diagnose. Gibt [{path, small, large}] zurueck, absteigend nach large.
func run_delta_probe(root: Node, small := 0.016, large := 0.5) -> Array:
	var out: Array = []
	for n in bisect_candidates(root):
		if not n.has_method("_process") or n.get_script() == null:
			continue
		var t0 := Time.get_ticks_usec()
		n._process(small)
		n._process(small)
		var ts := (Time.get_ticks_usec() - t0) / 2000.0
		var t1 := Time.get_ticks_usec()
		n._process(large)
		var tl := (Time.get_ticks_usec() - t1) / 1000.0
		out.append({"path": node_label(n, root), "small": ts, "large": tl})
	out.sort_custom(func(a, b): return float(a["large"]) > float(b["large"]))
	return out

func delta_text(r: Array, cpu_ms: float) -> String:
	var parts: Array[String] = []
	var sum_s := 0.0
	var sum_l := 0.0
	for e in r:
		sum_s += float(e["small"])
		sum_l += float(e["large"])
	for e in r:
		if parts.size() >= 10:
			break
		parts.append("%s: %.2f -> %.1f ms" % [e["path"], e["small"], e["large"]])
	return "BISECT-DELTA _process je Knoten bei delta 0,016 -> 0,5 s | Summe %.1f -> %.1f ms (%d Knoten) | Rechenprobe %.1f ms | groesste: %s" % [sum_s, sum_l, r.size(), cpu_ms, "; ".join(parts)]

## Zeitlupen-Probe: Engine.time_scale verkleinert das `delta`, das jedes _process bekommt. Sinkt die Bildzeit dabei stark, waechst die Arbeit mit dem
## delta (Rueckkopplung: langes Bild -> viel Arbeit -> langes Bild); bleibt sie gleich, kostet jedes Bild eine feste Zeit. Gibt [[Massstab, ms], ...] zurueck.
func run_timescale(scales: Array = [1.0, 0.25, 0.05], frames_n := 3) -> Array:
	var old := Engine.time_scale
	var out: Array = []
	for sc in scales:
		Engine.time_scale = float(sc)
		out.append([float(sc), await _measure_proc(frames_n)])
	Engine.time_scale = old
	return out

func timescale_text(r: Array) -> String:
	var parts: Array[String] = []
	for e in r:
		parts.append("Zeitmassstab %.2f: %.0f ms" % [e[0], e[1]])
	return "BISECT-ZEITLUPE Bildzeit bei verkleinertem delta | %s" % " | ".join(parts)

## Kurve: die Knoten der Liste in Schritten kumulativ abschalten und die Bildzeit je Schritt messen. Zeigt, ob die Zeit an wenigen Knoten haengt
## (Sprung) oder verteilt ist (allmaehliches Absinken). Gibt [[Anzahl abgeschaltet, ms], ...] zurueck.
func run_curve(root: Node, step := 8, frames_n := 2) -> Array:
	var cands := bisect_candidates(root)
	var state := {}
	for n in cands:
		state[n] = [n.is_processing(), n.is_processing_internal()]
	var out: Array = [[0, await _measure_proc(frames_n)]]
	var k := step
	while true:
		var upto := mini(k, cands.size())
		_switch(cands.slice(0, upto), state, false)
		out.append([upto, await _measure_proc(frames_n)])
		if upto >= cands.size():
			break
		k += step
	_switch(cands, state, true)
	return out

func curve_text(r: Array) -> String:
	var parts: Array[String] = []
	for e in r:
		parts.append("%d aus: %.0f ms" % [e[0], e[1]])
	return "BISECT-KURVE Knoten kumulativ abgeschaltet (Reihenfolge wie in BISECT-KNOTEN) | %s" % " | ".join(parts)

## Kurzname eines Knotens fuer die Logzeile: Pfad ab `root`, dazu Skriptdatei bzw. Klasse.
static func node_label(n: Node, root: Node) -> String:
	var sc := ""
	if n.get_script() != null:
		sc = str(n.get_script().resource_path).get_file()
	return "%s [%s]" % [str(root.get_path_to(n)), sc if sc != "" else n.get_class()]

func nodes_text(root: Node) -> String:
	var parts: Array[String] = []
	for n in bisect_candidates(root):
		parts.append(node_label(n, root))
	return "BISECT-KNOTEN %d arbeitende Knoten: %s" % [parts.size(), " | ".join(parts)]

## Teilbaum-Messung: je direktem Kind von `root` alle arbeitenden Knoten darunter abschalten. Findet auch Kosten, die auf viele Knoten verteilt sind
## oder nur zusammen entstehen. Gibt {noise, base, groups: [{name, n, drop}]} zurueck (absteigend nach gesparter Zeit).
func run_groups(root: Node, frames_n := 4) -> Dictionary:
	var cands := bisect_candidates(root)
	var state := {}
	var groups := {}
	for n in cands:
		state[n] = [n.is_processing(), n.is_processing_internal()]
		var top: Node = n
		while top.get_parent() != null and top.get_parent() != root:
			top = top.get_parent()
		var key := str(top.name)
		if not groups.has(key):
			groups[key] = []
		(groups[key] as Array).append(n)
	var b: Array[float] = []
	for i in 3:
		b.append(await _measure_proc(frames_n))
	var base := (b[0] + b[1] + b[2]) / 3.0
	var res := {"base": base, "noise": maxf(b[0], maxf(b[1], b[2])) - minf(b[0], minf(b[1], b[2])), "groups": []}
	for key in groups:
		var list: Array = groups[key]
		_switch(list, state, false)
		var t: float = await _measure_proc(frames_n)
		_switch(list, state, true)
		(res["groups"] as Array).append({"name": key, "n": list.size(), "drop": base - t})
	(res["groups"] as Array).sort_custom(func(x, y): return float(x["drop"]) > float(y["drop"]))
	return res

func groups_text(r: Dictionary) -> String:
	var parts: Array[String] = []
	for g in r["groups"]:
		if parts.size() >= 12:
			break
		parts.append("%s (%d Knoten) -%.0f ms" % [g["name"], g["n"], g["drop"]])
	return "BISECT-GRUPPEN Grundlinie %.0f ms, Rauschen +-%.0f ms | je Teilbaum abgeschaltet: %s" % [r["base"], float(r["noise"]) / 2.0, "; ".join(parts)]

func bisect_text(r: Dictionary) -> String:
	var parts: Array[String] = []
	var k := 1
	for h in r["hogs"]:
		parts.append("%d. %s (%s) -%.0f ms" % [k, h["path"], h["cls"], h["drop"]])
		k += 1
	return "BISECT Bildzeit %.0f ms bei %d arbeitenden Knoten | alle abgeschaltet: %.0f ms | Funde: %s | Rest nach Abschalten der Funde: %.0f ms" % [
		r["base"], r["n"], r["all_off"], "; ".join(parts) if not parts.is_empty() else "keiner (> %.0f ms einzeln)" % BISECT_DROP_MS, r["rest"]]

func summary() -> Dictionary:
	var g := {}
	for t in TRACKED:
		var r: Ring = gaps[t]
		g[t] = {"n": r.n, "p50": r.pct(0.5), "p95": r.pct(0.95), "max": r.maxv(), "late": r.count_gt(2.5 * NOMINAL_GAP_MS), "burst": r.count_lt(BURST_GAP_MS)}
	return {
		"frames": frames.n, "p50": frames.pct(0.5), "p95": frames.pct(0.95), "p99": frames.pct(0.99), "max": frames.maxv(),
		"hitches": hitch_total, "hitches_msgs": hitch_msgs,
		"msg_ms_p95": msg_ms.pct(0.95), "msg_ms_max": msg_ms.maxv(), "msgs_max": int(msg_n.maxv()),
		"age_p95": age.pct(0.95), "age_max": age.maxv(), "gaps": g,
		"proc_p50": r_proc.pct(0.5), "proc_p95": r_proc.pct(0.95), "phys_p50": r_phys.pct(0.5), "phys_p95": r_phys.pct(0.95),
		"steps_p50": r_steps.pct(0.5), "steps_max": r_steps.maxv(), "rcpu_p50": r_rcpu.pct(0.5), "rcpu_p95": r_rcpu.pct(0.95),
		"rgpu_p50": r_rgpu.pct(0.5), "rgpu_p95": r_rgpu.pct(0.95), "draw_p50": r_draw.pct(0.5), "prim_p50": r_prim.pct(0.5),
	}

func line() -> String:
	var s := summary()
	var parts: Array[String] = []
	for t in TRACKED:
		var d: Dictionary = s["gaps"][t]
		parts.append("%s %d (Abstand p50/p95/max %.0f/%.0f/%.0f ms, >250 ms: %d, Schub <20 ms: %d)" % [t, d["n"], d["p50"], d["p95"], d["max"], d["late"], d["burst"]])
	var top := ""
	var top_us := 0
	for t in by_type:
		if int(by_type[t]["us"]) > top_us:
			top_us = int(by_type[t]["us"])
			top = "%s %d x je %.2f ms (max %.1f ms)" % [t, by_type[t]["n"], by_type[t]["us"] / 1000.0 / by_type[t]["n"], by_type[t]["max_us"] / 1000.0]
	var split := "Zerlegung p50/p95: Skript %.1f/%.1f ms, Physik %.1f/%.1f ms (Schritte/Bild p50 %.0f, max %.0f), Render CPU %.1f/%.1f ms, GPU %.1f/%.1f ms, Draw Calls %.0f, Dreiecke %.0f" % [
		s["proc_p50"], s["proc_p95"], s["phys_p50"], s["phys_p95"], s["steps_p50"], s["steps_max"], s["rcpu_p50"], s["rcpu_p95"], s["rgpu_p50"], s["rgpu_p95"], s["draw_p50"], s["prim_p50"]]
	return "STAT Bildzeit p50/p95/p99/max %.1f/%.1f/%.1f/%.1f ms (%d Bilder) | Hitch >100 ms: %d, davon durch Nachrichten: %d | Nachrichten/Bild max %d, Zeit/Bild p95 %.2f ms max %.1f ms | Alter am Hauptthread p95/max %.0f/%.0f ms | %s | teuerste Art: %s" % [
		s["p50"], s["p95"], s["p99"], s["max"], s["frames"], s["hitches"], s["hitches_msgs"], s["msgs_max"], s["msg_ms_p95"], s["msg_ms_max"],
		s["age_p95"], s["age_max"], " | ".join(parts), top if top != "" else "-"] + " | " + split

var _path_told := false

func _log(text: String) -> void:
	if not _path_told:
		_path_told = true
		print("NETSTAT Logdatei: ", ProjectSettings.globalize_path(log_path), " (Abschalt-Probe: ", "an" if bisect else "aus, PROCWORLD_NETBISECT=1 schaltet sie ein", ")")
	print(text)
	var f := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line(text)

## --net-stat oder PROCWORLD_NETSTAT=1 schaltet die Ausgabe ein.
static func wanted_profile(cli: PackedStringArray) -> bool:
	return cli.has("--net-profile") or OS.get_environment("PROCWORLD_NETPROFILE") == "1"

static func wanted(cli: PackedStringArray) -> bool:
	return wanted_profile(cli) or cli.has("--net-stat") or cli.has("--net-bisect") or OS.get_environment("PROCWORLD_NETSTAT") == "1" or wanted_bisect(cli)

static func wanted_bisect(cli: PackedStringArray) -> bool:
	return cli.has("--net-bisect") or OS.get_environment("PROCWORLD_NETBISECT") == "1"
