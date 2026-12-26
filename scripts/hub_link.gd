class_name HubLink
extends Node
## T110: Verbindung zum Hub (Stufe 2): TCP, eine Zeile JSON je Nachricht (docs/multiplayer-stufe2.md).
## T113: Ein eigener Thread besitzt den Socket und liest unabhaengig von der Bildrate; der Hauptthread holt in _process ab.
## `online` gilt nur, solange der Hub sich meldet (er sendet mindestens einmal je Sekunde `time`); nach OFFLINE_MS ohne Daten
## wird neu verbunden.

signal welcomed(d: Dictionary, again: bool)   ## again = Wiederverbindung (Hub-Stand uebernehmen)
signal message(d: Dictionary)
signal rejected(reason: String)              ## abgelehnt oder getrennt; nach einem gelungenen Beitritt wird weiter versucht (je Grund nur eine Meldung bis zum naechsten welcome)
signal gave_up(reason: String)               ## T512: nach einem gelungenen Beitritt endgueltig abgelehnt - kein neuer Versuch mehr
signal online_changed(on: bool)

const OFFLINE_MS := 5000
const RETRY_MS := 2000
const RETRY_MAX_MS := 10000   ## T512: nach jeder weiteren Ablehnung 2 s laenger warten, hoechstens so lange
## T512: Hier hilft kein neuer Versuch (Anfang des Grunds aus hub.py). "Unbekannte Welt" zaehlt am Hub wie ein falsches Passwort als Fehlversuch und sperrt die IP.
const FINAL_REASONS: Array[String] = ["Passwort falsch", "Protokoll", "Unbekannte Welt", "Diese Welt gibt es nicht mehr", "Name fehlt"]
const MAX_LINE := 4 * 1024 * 1024

var host := ""
var port := 8766
var player_name := ""
var pid := ""              # T117: stabile Kurzkennung (Erbauer-Kennung name#pid im Hub)
var welt := ""
var password := ""
var create := {}          ## {seed, gen} fuer eine noch leere Welt
var my_id := -1
var seg := [0, 0]          ## T188a: Segment, in dem dieser Client steht (geht mit join mit: Wiederverbinden landet im richtigen Segment)
var online := false
var bytes_by_t := {}   ## T422: gesendete Bytes je Nachrichtenart
var count_by_t := {}   ## T422: gesendete Nachrichten je Art
var last_welcome := {}
## T129: TLS (Tailscale-Funnel). Das Zertifikat wird immer geprueft; Namensprobe gegen `tls_name`.
const FUNNEL_NAME := "hermes-server.tail471c97.ts.net"
var use_tls := false
var tls_name := ""         ## Name fuer SNI und Zertifikatspruefung (leer: der Host, bei einer IP-Adresse der Funnel-Name)
var _tls_ca: X509Certificate = null   ## nur Pruefstand: PROCWORLD_TLS_CA (Datei) fuegt eine eigene Zertifizierungsstelle HINZU; die Pruefung bleibt an
var tls_error := ""        ## letzter TLS-Fehler (Text fuers Menue), leer = keiner
var _thread: Thread
var _mutex := Mutex.new()
var _in: Array = []
var _out: Array = []
var _run := false
var _welcomed_once := false
var _stopped := true
var _told := ""            ## T512: zuletzt gemeldeter Grund (ohne Ziffern, "noch 30 s" zaehlt herunter)
var connects := 0          ## T123: Zahl der TCP-Verbindungsversuche (Pruefstand)
## Nebenbefund T156: Solange die Welt noch aufgebaut wird (ueber viele Bilder), ist `message` noch nicht verbunden. `hold` haelt Nachrichten
## bis release() zurueck, statt sie ins Leere zu senden (sonst blieb z. B. ein Mitspieler unsichtbar, der waehrend meines Ladens beitrat).
var hold := false
var _held: Array = []

func release() -> void:
	hold = false
	var evs := _held
	_held = []
	for d in evs:
		message.emit(d)

## Name, gegen den das Zertifikat geprueft wird: ein Hostname gilt selbst, bei einer IP-Adresse (Tailnet-IP zum Funnel) der Funnel-Name.
static func cert_name_for(h: String) -> String:
	return FUNNEL_NAME if h.is_valid_ip_address() else h

## T129-Nachtrag: Vertrauensanker. Godots mbedtls-Bündel kennt die Kette des Funnels nicht (Let's Encrypt -> ISRG Root X2 -> ISRG Root X1, Fehler -0x2700),
## darum liegt ISRG Root X1 im Projekt. `TLSOptions.client(cert)` ERSETZT den Standardspeicher, die Pruefung bleibt voll an (client_unsafe ist tabu).
## Pruefstand: PROCWORLD_TLS_CA (Datei) wird als zusaetzlicher Anker angehaengt.
const CA_PATH := "res://assets/ca/isrg-root-x1.pem"
static func _trust_anchors() -> X509Certificate:
	var pem := FileAccess.get_file_as_string(CA_PATH)
	var extra := OS.get_environment("PROCWORLD_TLS_CA")
	if extra != "" and FileAccess.file_exists(extra):
		pem += "\n" + FileAccess.get_file_as_string(extra)
	var ca := X509Certificate.new()
	if pem == "" or ca.load_from_string(pem) != OK:
		push_error("HubLink: Vertrauensanker %s nicht lesbar" % CA_PATH)
		return null   # dann gilt der Standardspeicher von Godot (Pruefung bleibt an)
	return ca

func open(h: String, p: int, who: String, world: String, pw: String, create_args: Dictionary, player_pid: String = "", tls := false, cert_name := "") -> void:
	close()
	use_tls = tls
	tls_name = cert_name if cert_name != "" else cert_name_for(h)
	tls_error = ""
	_tls_ca = null
	if tls:
		_tls_ca = _trust_anchors()
	host = h
	port = p
	player_name = who
	pid = player_pid
	welt = world
	password = pw
	create = create_args
	_welcomed_once = false
	_in.clear()
	_out.clear()
	_stopped = false
	_run = true
	_thread = Thread.new()
	_thread.start(_net_loop)

func close() -> void:
	_stopped = true
	_run = false
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()
	_thread = null
	if online:
		online = false
		online_changed.emit(false)

func _exit_tree() -> void:
	_run = false
	if _thread != null and _thread.is_started():
		_thread.wait_to_finish()

func send(d: Dictionary) -> void:
	var line := (JSON.stringify(d) + "\n").to_utf8_buffer()
	_mutex.lock()
	if _out.size() < 4000:
		_out.append(line)
	var t := str(d.get("t", "?"))
	count_by_t[t] = int(count_by_t.get(t, 0)) + 1
	bytes_by_t[t] = int(bytes_by_t.get(t, 0)) + line.size()   # T422: Sync-Bytes je Nachrichtenart (Pruefung: Client-Dinge erzeugen keine)
	_mutex.unlock()

# ---------------------------------------------------------------- Netz-Thread (T113)
# Der Thread besitzt den Socket (Lesen, Schreiben, Wiederverbinden, Offline-Uhr) und liegt unabhaengig von der Bildrate auf der Lauer.
# Der Hauptthread holt die fertigen Nachrichten in _process ab; "_rx_ms" ist die Ankunftszeit am Socket (nicht erst beim Abholen).

const POLL_MS := 2

func _push(ev: Dictionary) -> void:
	_mutex.lock()
	_in.append(ev)
	_mutex.unlock()

static func is_final(reason: String) -> bool:
	return FINAL_REASONS.any(func(r: String) -> bool: return reason.begins_with(r))

func _net_loop() -> void:
	var ever := false   # T512: schon einmal beigetreten
	var refused := 0    # T512: Ablehnungen seit dem letzten welcome
	var tcp := StreamPeerTCP.new()
	var buf := PackedByteArray()
	var joined := false
	var my := -1
	var on := false
	var last_rx := Time.get_ticks_msec()
	var next_try := Time.get_ticks_msec()
	var started := false
	var tls: StreamPeerTLS = null
	var io: StreamPeer = null
	var conn_ms := Time.get_ticks_msec()   # T123: Uhr ab dem Verbindungsaufbau (nicht erst ab welcome)
	while _run:
		var now := Time.get_ticks_msec()
		if not started or (tcp.get_status() in [StreamPeerTCP.STATUS_NONE, StreamPeerTCP.STATUS_ERROR] and now >= next_try) \
				or (tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING and now >= next_try):
			if started:
				tcp.disconnect_from_host()
			tcp = StreamPeerTCP.new()
			tls = null
			io = null
			buf = PackedByteArray()
			joined = false
			my = -1
			_mutex.lock()
			_out.clear()   # Anfragen aus der Offline-Zeit nicht nachtraeglich senden
			_mutex.unlock()
			next_try = now + RETRY_MS
			conn_ms = now
			connects += 1
			started = true
			tcp.connect_to_host(host, port)
		tcp.poll()
		io = null
		if on and tcp.get_status() in [StreamPeerTCP.STATUS_NONE, StreamPeerTCP.STATUS_ERROR]:
			on = false   # T443: der Hub hat die Leitung geschlossen (oder ist weg): sofort offline, nicht erst nach OFFLINE_MS
			_push({"ev": "online", "on": false})
		if tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED:
			if use_tls:
				if tls == null:
					tcp.set_no_delay(true)
					tls = StreamPeerTLS.new()
					if tls.connect_to_stream(tcp, tls_name, TLSOptions.client(_tls_ca)) != OK:
						tls_error = "TLS-Handshake nicht moeglich"
						tls = null
						tcp.disconnect_from_host()
				if tls != null:
					tls.poll()
					match tls.get_status():
						StreamPeerTLS.STATUS_CONNECTED:
							io = tls
						StreamPeerTLS.STATUS_ERROR_HOSTNAME_MISMATCH:
							tls_error = "Zertifikat passt nicht zu %s" % tls_name
							tls = null
							tcp.disconnect_from_host()
						StreamPeerTLS.STATUS_ERROR:
							tls_error = "Zertifikat passt nicht zu %s (oder ist nicht vertrauenswuerdig)" % tls_name   # mbedtls meldet beides als STATUS_ERROR
							tls = null
							tcp.disconnect_from_host()
			else:
				io = tcp
		if io != null:
			if not joined:
				joined = true
				tcp.set_no_delay(true)
				var j := {"t": "join", "name": player_name, "welt": welt, "passwort": password, "protocol": Updater.proto(), "save_version": SaveMigration.CURRENT}   # T423
				if pid != "":
					j["pid"] = pid
				if not create.is_empty():
					j["create"] = create
				j["seg"] = seg
				io.put_data((JSON.stringify(j) + "\n").to_utf8_buffer())
			_mutex.lock()
			var outgoing := _out.duplicate()
			_out.clear()
			_mutex.unlock()
			if my >= 0:
				for line in outgoing:
					io.put_data(line)
			var n := io.get_available_bytes()
			if n > 0:
				var r := io.get_data(n)
				if r[0] == OK:
					buf.append_array(r[1])
			while true:
				var i := buf.find(10)
				if i < 0:
					break
				var line := buf.slice(0, i).get_string_from_utf8()
				buf = buf.slice(i + 1)
				var d: Variant = JSON.parse_string(line)
				if typeof(d) != TYPE_DICTIONARY:
					continue
				last_rx = Time.get_ticks_msec()
				d["_rx_ms"] = Time.get_unix_time_from_system() * 1000.0
				match d.get("t", ""):
					"welcome":
						my = int(d["id"])
						ever = true
						refused = 0
						_push({"ev": "welcome", "d": d})
						if not on:
							on = true
							_push({"ev": "online", "on": true})
					"reject":
						var mid := my >= 0   # T443: nach dem welcome = der Hub hat uns MITTEN IM SPIEL getrennt (z. B. Nachrichtenlimit): offline melden und neu verbinden
						var why := str(d.get("reason", "abgelehnt"))
						var again := mid or (ever and not is_final(why))   # T512: auch der Wiederbeitritt darf abgelehnt werden (der Hub haelt die tote Leitung noch)
						_push({"ev": "reject", "reason": why, "again": again})
						if again:
							if on:
								on = false
								_push({"ev": "online", "on": false})
							tcp.disconnect_from_host()
							buf = PackedByteArray()
							joined = false
							my = -1
							refused += 1
							next_try = Time.get_ticks_msec() + mini(RETRY_MS * refused, RETRY_MAX_MS)
							break
						_run = false
					_:
						if not on:
							on = true
							_push({"ev": "online", "on": true})
						_push({"ev": "msg", "d": d})
			if buf.size() > MAX_LINE:
				tcp.disconnect_from_host()
			if Time.get_ticks_msec() - maxi(last_rx, conn_ms) > OFFLINE_MS:
				tcp.disconnect_from_host()   # Hub antwortet nicht mehr: neu verbinden
				next_try = Time.get_ticks_msec()
		elif tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED and Time.get_ticks_msec() - conn_ms > OFFLINE_MS:
			tcp.disconnect_from_host()   # T123: TCP steht, aber TLS-Handshake haengt / nie ein welcome: auch das ist "keine Antwort"
			next_try = Time.get_ticks_msec()
		if on and Time.get_ticks_msec() - last_rx > OFFLINE_MS:
			on = false
			_push({"ev": "online", "on": false})
		OS.delay_msec(POLL_MS)
	tcp.disconnect_from_host()

## Hauptthread: Nachrichten des Netz-Threads abholen und als Signale ausgeben.
func _process(_delta: float) -> void:
	if _thread == null:
		return
	_mutex.lock()
	var evs := _in.duplicate()
	_in.clear()
	_mutex.unlock()
	for ev in evs:
		match ev["ev"]:
			"welcome":
				var d: Dictionary = ev["d"]
				my_id = int(d["id"])
				last_welcome = d
				var again := _welcomed_once
				_welcomed_once = true
				_told = ""
				welcomed.emit(d, again)
			"online":
				if ev["on"] != online:
					online = ev["on"]
					online_changed.emit(online)
			"reject":
				if not bool(ev["again"]):
					_stopped = true   # endgueltig, der Netz-Thread ist zu Ende
					if _welcomed_once:
						gave_up.emit(ev["reason"])
					else:
						rejected.emit(ev["reason"])
					continue
				var said := ""
				for ch in str(ev["reason"]):
					if not ch.is_valid_int():
						said += ch
				if said != _told:
					_told = said
					rejected.emit(ev["reason"])
			"msg":
				if hold:
					_held.append(ev["d"])
				else:
					message.emit(ev["d"])

## Wartet auf welcome oder reject (Zeitgrenze in s). {ok, welcome, reason}.
func wait_welcome(timeout_s: float = 6.0) -> Dictionary:
	var res := {"done": false, "ok": false, "welcome": {}, "reason": "Hub nicht erreichbar"}
	var on_w := func(d: Dictionary, _again: bool):
		res["done"] = true
		res["ok"] = true
		res["welcome"] = d
		res["reason"] = ""   # bei Erfolg kein Fehlertext stehen lassen
	var on_r := func(reason: String):
		res["done"] = true
		res["reason"] = reason
	welcomed.connect(on_w)
	rejected.connect(on_r)
	var t0 := Time.get_ticks_msec()
	while not res["done"] and Time.get_ticks_msec() - t0 < int(timeout_s * 1000.0):
		if tls_error != "":
			res["reason"] = tls_error   # klare Meldung statt stillem Abbruch (T129)
			break
		await get_tree().process_frame
	welcomed.disconnect(on_w)
	rejected.disconnect(on_r)
	if not res["ok"]:
		close()
	return res
