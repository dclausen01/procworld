extends SceneTree

## T129: HubLink ueber TLS gegen den Tailscale-Funnel (100.73.221.90:10000, SNI hermes-server.tail471c97.ts.net).
## Ohne gueltige Welt/Passwort kommt vom Hub ein `reject` -- auch das ist eine Antwort DURCH den TLS-Tunnel und belegt Handshake + Protokoll.
## Mit TLS_WELT / TLS_PW (Umgebung) einer echten Welt kommt `welcome`.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	await process_frame
	var ep := WorldJoin.hub_endpoint("tls://hermes-server.tail471c97.ts.net")
	check("Adresse tls://host -> Port 10000, TLS", ep == ["hermes-server.tail471c97.ts.net", 10000, true], str(ep))
	check("Adresse host:10000 -> TLS", WorldJoin.hub_endpoint("100.73.221.90:10000")[2] == true, "")
	check("Adresse 100.73.221.90:8766 bleibt Klartext", WorldJoin.hub_endpoint("100.73.221.90:8766") == ["100.73.221.90", 8766, false], "")
	check("Adresse tls://host:4443 nimmt den Port", WorldJoin.hub_endpoint("tls://x.example:4443") == ["x.example", 4443, true], "")
	check("IP -> Zertifikatsname ist der Funnel-Name", HubLink.cert_name_for("100.73.221.90") == HubLink.FUNNEL_NAME, "")
	var welt := OS.get_environment("TLS_WELT")
	if welt == "":
		welt = "tls-probe-gibt-es-nicht"
	var h := HubLink.new()
	root.add_child(h)
	var t0 := Time.get_ticks_msec()
	h.open("100.73.221.90", 10000, "TlsProbe", welt, OS.get_environment("TLS_PW"), {}, "tlsprobe1", true)
	var r: Dictionary = await h.wait_welcome(8.0)
	var ms := Time.get_ticks_msec() - t0
	print("METRIC tls_antwort_ms ", ms)
	# Gilt NUR bei welcome oder einer echten Absage des Hubs; "Hub nicht erreichbar", Zertifikats- oder Zeitfehler sind FAIL.
	const HUB_REJECTS := ["Unbekannte Welt", "Passwort falsch", "Name fehlt", "Protokollversion", "Welt ist noch leer", "Welt ist belegt", "Diese Kennung"]
	var from_hub: bool = r["ok"]
	for k in HUB_REJECTS:
		if str(r["reason"]).begins_with(k):
			from_hub = true
	check("Handshake + join durch den Funnel: welcome oder reject DES HUBS", from_hub, "ok=%s Grund=%s" % [r["ok"], r["reason"]])
	check("kein TLS-Fehler gemeldet", h.tls_error == "", h.tls_error)
	h.close()
	# Fehlerfall: falscher Name im Zertifikat
	var bad := HubLink.new()
	root.add_child(bad)
	bad.open("100.73.221.90", 10000, "TlsProbe", welt, "", {}, "tlsprobe2", true, "falsch.example.org")
	var rb: Dictionary = await bad.wait_welcome(8.0)
	check("falscher Hostname: klare Meldung, kein welcome", not rb["ok"] and "Zertifikat passt nicht zu falsch.example.org" in str(rb["reason"]), str(rb["reason"]))
	bad.close()
	quit(1 if fails > 0 else 0)
