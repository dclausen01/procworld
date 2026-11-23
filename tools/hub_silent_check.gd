extends SceneTree

## T123: Ein Hub, der die Verbindung annimmt, aber nie antwortet (kein welcome): der Client verbindet nach OFFLINE_MS erneut.
## Argumente: -- --port N --count-file <datei> (der Pruefstand zaehlt die Verbindungen serverseitig mit).
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var port := int(a[a.find("--port") + 1])
	var h := HubLink.new()
	root.add_child(h)
	h.open("127.0.0.1", port, "Stumm", "testwelt", "test", {}, "stumm001")
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 13500:
		await process_frame
	print("METRIC verbindungsversuche_client ", h.connects)
	check("Hub schweigt: Client verbindet nach OFFLINE_MS (5 s) erneut (>= 3 Versuche in 13,5 s)", h.connects >= 3, "%d Versuche" % h.connects)
	check("nie ein welcome", h.my_id == -1 and not h.online, "")
	h.close()
	quit(1 if fails > 0 else 0)
