extends SceneTree
## T108-Vorarbeit: WorldLink gegen einen laufenden Welt-Server. Aufruf: -- <url> <welt> <passwort>
func _initialize() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var link := WorldLink.new()
	root.add_child(link)
	link.configure(a[0], a[1], a[2], "Check")
	var fails := 0
	var m: Dictionary = await link.meta()
	print("CHECK meta ok=%s" % m["ok"]); fails += 0 if m["ok"] else 1
	var l: Dictionary = await link.acquire()
	print("CHECK acquire ok=%s" % l["ok"]); fails += 0 if l["ok"] else 1
	var other := WorldLink.new()
	root.add_child(other)
	other.configure(a[0], a[1], a[2], "Zweiter")
	var l2: Dictionary = await other.acquire()
	var busy: bool = l2["status"] == 409 and l2["data"]["gesperrt_von"] == "Check"
	print("CHECK zweiter besetzt=%s (%s)" % [busy, l2["error"]]); fails += 0 if busy else 1
	var d := {"version": Savegame.SAVE_VERSION, "seed": 1, "gen": {}, "player": {"pos": [0, 0, 0]}, "hour": 8, "inventory": {}, "builder": {}, "gathering": {}, "poi": {}, "funde": {}, "quest": {}}
	var u: Dictionary = await link.upload(d)
	print("CHECK upload ok=%s" % u["ok"]); fails += 0 if u["ok"] else 1
	var g: Dictionary = await link.download()
	var same: bool = g["ok"] and int(g["data"]["seed"]) == 1
	print("CHECK download ok=%s" % same); fails += 0 if same else 1
	var r: Dictionary = await link.release()
	print("CHECK release ok=%s" % r["ok"]); fails += 0 if r["ok"] else 1
	var dead := WorldLink.new()
	root.add_child(dead)
	dead.configure("http://127.0.0.1:1", "x", "x", "x")
	var x: Dictionary = await dead.meta()
	print("CHECK server weg: ok=%s error=%s" % [x["ok"], x["error"]]); fails += 0 if not x["ok"] else 1
	print("FAIL %d" % fails if fails else "ALLES OK")
	quit(1 if fails else 0)
