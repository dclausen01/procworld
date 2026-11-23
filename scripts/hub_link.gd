class_name HubLink
extends Node
## T110: Verbindung zum Hub (Stufe 2): TCP, eine Zeile JSON je Nachricht (docs/multiplayer-stufe2.md).
## Nicht blockierend: alles laeuft ueber _process. `online` gilt nur, solange der Hub sich meldet
## (er sendet mindestens einmal je Sekunde `time`); nach OFFLINE_MS ohne Daten wird neu verbunden.

signal welcomed(d: Dictionary, again: bool)   ## again = Wiederverbindung (Hub-Stand uebernehmen)
signal message(d: Dictionary)
signal rejected(reason: String)
signal online_changed(on: bool)

const OFFLINE_MS := 5000
const RETRY_MS := 2000
const MAX_LINE := 4 * 1024 * 1024

var host := ""
var port := 8766
var player_name := ""
var welt := ""
var password := ""
var create := {}          ## {seed, gen} fuer eine noch leere Welt
var my_id := -1
var online := false
var last_welcome := {}
var _tcp := StreamPeerTCP.new()
var _buf := PackedByteArray()
var _last_rx := 0
var _next_try := 0
var _welcomed_once := false
var _joined := false
var _stopped := true

func open(h: String, p: int, who: String, world: String, pw: String, create_args: Dictionary) -> void:
	host = h
	port = p
	player_name = who
	welt = world
	password = pw
	create = create_args
	_stopped = false
	_welcomed_once = false
	_last_rx = Time.get_ticks_msec()   # nur hier: Wiederverbindungsversuche duerfen die Offline-Uhr nicht zuruecksetzen
	_connect()

func close() -> void:
	_stopped = true
	_tcp.disconnect_from_host()
	if online:
		online = false
		online_changed.emit(false)

func _connect() -> void:
	_tcp = StreamPeerTCP.new()
	_buf = PackedByteArray()
	_joined = false
	my_id = -1
	_next_try = Time.get_ticks_msec() + RETRY_MS
	if _tcp.connect_to_host(host, port) != OK:
		return

func send(d: Dictionary) -> void:
	if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED and _joined:
		_tcp.put_data((JSON.stringify(d) + "\n").to_utf8_buffer())

func _process(_delta: float) -> void:
	if _stopped:
		return
	_tcp.poll()
	var now := Time.get_ticks_msec()
	match _tcp.get_status():
		StreamPeerTCP.STATUS_CONNECTED:
			if not _joined:
				_joined = true
				_tcp.set_no_delay(true)
				var j := {"t": "join", "name": player_name, "welt": welt, "passwort": password, "protocol": 1}
				if not create.is_empty():
					j["create"] = create
				_tcp.put_data((JSON.stringify(j) + "\n").to_utf8_buffer())
			_read()
		StreamPeerTCP.STATUS_ERROR, StreamPeerTCP.STATUS_NONE:
			if now >= _next_try:
				_connect()
		StreamPeerTCP.STATUS_CONNECTING:
			if now >= _next_try:   # haengt: neu versuchen
				_tcp.disconnect_from_host()
				_connect()
	if online and now - _last_rx > OFFLINE_MS:
		_set_online(false)
	if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED and _joined and my_id >= 0 and now - _last_rx > OFFLINE_MS:
		_tcp.disconnect_from_host()   # Hub antwortet nicht mehr: neu verbinden
		_next_try = now

func _set_online(on: bool) -> void:
	if on != online:
		online = on
		online_changed.emit(on)

func _read() -> void:
	var n := _tcp.get_available_bytes()
	if n > 0:
		var r := _tcp.get_data(n)
		if r[0] == OK:
			_buf.append_array(r[1])
	if _buf.size() > MAX_LINE:
		_tcp.disconnect_from_host()
		return
	while true:
		var i := _buf.find(10)
		if i < 0:
			break
		var line := _buf.slice(0, i).get_string_from_utf8()
		_buf = _buf.slice(i + 1)
		var d: Variant = JSON.parse_string(line)
		if typeof(d) == TYPE_DICTIONARY:
			_last_rx = Time.get_ticks_msec()
			_handle(d)
	if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED and _buf.is_empty():
		_next_try = Time.get_ticks_msec()

func _handle(d: Dictionary) -> void:
	match d.get("t", ""):
		"welcome":
			my_id = int(d["id"])
			last_welcome = d
			var again := _welcomed_once
			_welcomed_once = true
			_set_online(true)
			welcomed.emit(d, again)
		"reject":
			_stopped = true
			_tcp.disconnect_from_host()
			rejected.emit(str(d.get("reason", "abgelehnt")))
		_:
			_set_online(true)
			d["_rx_ms"] = Time.get_unix_time_from_system() * 1000.0   # Ankunft (Tests messen daran Netz- und Anwendungszeit getrennt)
			message.emit(d)

## Wartet auf welcome oder reject (Zeitgrenze in s). {ok, welcome, reason}.
func wait_welcome(timeout_s: float = 6.0) -> Dictionary:
	var res := {"done": false, "ok": false, "welcome": {}, "reason": "Hub nicht erreichbar"}
	var on_w := func(d: Dictionary, _again: bool):
		res["done"] = true
		res["ok"] = true
		res["welcome"] = d
	var on_r := func(reason: String):
		res["done"] = true
		res["reason"] = reason
	welcomed.connect(on_w)
	rejected.connect(on_r)
	var t0 := Time.get_ticks_msec()
	while not res["done"] and Time.get_ticks_msec() - t0 < int(timeout_s * 1000.0):
		await get_tree().process_frame
	welcomed.disconnect(on_w)
	rejected.disconnect(on_r)
	if not res["ok"] and not res["done"]:
		_stopped = true
		_tcp.disconnect_from_host()
	return res
