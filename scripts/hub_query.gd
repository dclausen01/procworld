class_name HubQuery
extends RefCounted
## T350: Kurze Anfrage an den Hub VOR dem Beitritt (eine Zeile JSON hin, eine Antwort zurueck, Verbindung zu): Weltliste ("worlds") und
## Welt anlegen ("world_create"). Der Hub legt an, der Client schreibt nie Weltdateien. Gleiche Verbindungswege wie HubLink (TCP, TLS mit
## voller Zertifikatspruefung). Laeuft im Hauptthread ueber process_frame, das Menue bleibt bedienbar.

## Antwort vom Typ `want` auf `msg`. {ok, data, error}; ok = false bei Zeitueberschreitung, Verbindungs- oder TLS-Fehler.
static func ask(tree: SceneTree, host: String, port: int, tls: bool, msg: Dictionary, want: String, timeout_s := 6.0) -> Dictionary:
	var tcp := StreamPeerTCP.new()
	if host == "" or tcp.connect_to_host(host, port) != OK:
		return {"ok": false, "data": {}, "error": "Hub nicht erreichbar (Adresse pruefen)"}
	var io: StreamPeer = null
	var tlsp: StreamPeerTLS = null
	var sent := false
	var buf := PackedByteArray()
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(timeout_s * 1000.0):
		tcp.poll()
		var st := tcp.get_status()
		if st == StreamPeerTCP.STATUS_ERROR or st == StreamPeerTCP.STATUS_NONE:
			break
		if st == StreamPeerTCP.STATUS_CONNECTED and io == null:
			if tls:
				if tlsp == null:
					tlsp = StreamPeerTLS.new()
					if tlsp.connect_to_stream(tcp, HubLink.cert_name_for(host), TLSOptions.client(HubLink._trust_anchors())) != OK:
						return {"ok": false, "data": {}, "error": "TLS-Handshake nicht moeglich"}
				tlsp.poll()
				match tlsp.get_status():
					StreamPeerTLS.STATUS_CONNECTED:
						io = tlsp
					StreamPeerTLS.STATUS_ERROR, StreamPeerTLS.STATUS_ERROR_HOSTNAME_MISMATCH:
						return {"ok": false, "data": {}, "error": "Zertifikat des Hubs passt nicht"}
			else:
				io = tcp
		if io != null:
			if tlsp != null:
				tlsp.poll()
			if not sent:
				sent = true
				io.put_data((JSON.stringify(msg) + "\n").to_utf8_buffer())
			var n := io.get_available_bytes()
			if n > 0:
				var r := io.get_data(n)
				if r[0] == OK:
					buf.append_array(r[1])
			while buf.find(10) >= 0:
				var i := buf.find(10)
				var d: Variant = JSON.parse_string(buf.slice(0, i).get_string_from_utf8())
				buf = buf.slice(i + 1)
				if typeof(d) == TYPE_DICTIONARY:
					if str(d.get("t", "")) == want:
						tcp.disconnect_from_host()
						return {"ok": true, "data": d, "error": ""}
					if str(d.get("t", "")) == "error":   # Hub ohne T350 kennt die Anfrage nicht
						tcp.disconnect_from_host()
						return {"ok": false, "data": d, "error": "Dieser Hub kann das noch nicht (Hub-Update noetig)"}
		await tree.process_frame
	tcp.disconnect_from_host()
	return {"ok": false, "data": {}, "error": "Hub nicht erreichbar - Adresse in den Optionen pruefen oder spaeter erneut versuchen"}
