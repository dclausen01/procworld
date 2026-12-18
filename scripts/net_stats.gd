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
var warmup := 120             ## die ersten Bilder (Welt wird noch aufgebaut) zaehlen nicht
var frames := Ring.new(WINDOW)       ## Bildzeit ms
var msg_ms := Ring.new(WINDOW)       ## Zeit in Hub-Nachrichten je Bild (ms)
var msg_n := Ring.new(WINDOW)        ## Nachrichten je Bild
var age := Ring.new(WINDOW)          ## Alter einer Nachricht beim Verarbeitungsbeginn (ms): Socket -> Hauptthread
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

## Aufruf fuer JEDE verarbeitete Hub-Nachricht (usec = Dauer der Verarbeitung, rx_ms = Ankunft am Socket, Unix-ms; 0 = unbekannt).
func note_msg(t: String, usec: int, rx_ms: float) -> void:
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
		record_frame((now - _last_us) / 1000.0)
	_last_us = now
	_report_t += delta
	if enabled and _report_t >= REPORT_S:
		_report_t = 0.0
		_log(line())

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
	return "STAT Bildzeit p50/p95/p99/max %.1f/%.1f/%.1f/%.1f ms (%d Bilder) | Hitch >100 ms: %d, davon durch Nachrichten: %d | Nachrichten/Bild max %d, Zeit/Bild p95 %.2f ms max %.1f ms | Alter am Hauptthread p95/max %.0f/%.0f ms | %s | teuerste Art: %s" % [
		s["p50"], s["p95"], s["p99"], s["max"], s["frames"], s["hitches"], s["hitches_msgs"], s["msgs_max"], s["msg_ms_p95"], s["msg_ms_max"],
		s["age_p95"], s["age_max"], " | ".join(parts), top if top != "" else "-"]

func _log(text: String) -> void:
	print(text)
	var f := FileAccess.open(log_path, FileAccess.READ_WRITE if FileAccess.file_exists(log_path) else FileAccess.WRITE)
	if f != null:
		f.seek_end()
		f.store_line(text)

## --net-stat oder PROCWORLD_NETSTAT=1 schaltet die Ausgabe ein.
static func wanted(cli: PackedStringArray) -> bool:
	return cli.has("--net-stat") or OS.get_environment("PROCWORLD_NETSTAT") == "1"
