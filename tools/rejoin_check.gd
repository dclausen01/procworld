extends SceneTree

## T512: Nach einer Ablehnung beim Wiederbeitritt weiter versuchen. Kopflos, ECHTER Hub hinter tools/rejoin_proxy.py.
## A) Aussetzer: der Hub haelt die tote Leitung noch und lehnt ab (mind. 3 Versuche), danach kommt der Spieler von allein zurueck.
## B) Passwort inzwischen falsch: genau ein Versuch, klare Meldung, Spiel laeuft weiter. Gegenprobe alter Stand: A) ein einziger Versuch, nie wieder online.

var fails := 0
var w: Node
var dir := ""

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func until(cond: Callable, s: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0 and not cond.call():
		await process_frame
	return cond.call()

func joins() -> PackedStringArray:
	return FileAccess.get_file_as_string(dir.path_join("joins")).strip_edges().split("\n")

func flag(name: String, on: bool) -> void:
	if on:
		FileAccess.open(dir.path_join(name), FileAccess.WRITE).store_string("1")
	else:
		DirAccess.remove_absolute(dir.path_join(name))

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	dir = a[a.find("--dir") + 1]
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(a)
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w._autosave_t = -1e12
	await until(func(): return w.hub != null and w.hub.online, 10.0)
	check("verbunden", w.hub != null and w.hub.online, w._join_note)
	if w.hub == null:
		quit(1)
		return
	var why := []
	w.hub.rejected.connect(func(r): why.append(r))
	var seen := {}
	process_frame.connect(func(): seen[str(w.ui._flash)] = true)

	# ---- A) Aussetzer
	var n0 := joins().size()
	flag("hold", true)
	await until(func(): return not w.hub.online, 8.0)
	check("A) Aussetzer: Einzelspieler", not w.hub.online and not w.builder.net_active)
	await until(func(): return joins().size() - n0 >= 3, 25.0)
	await create_timer(0.5).timeout
	var tries := joins().size() - n0
	check("A) mindestens 3 Versuche, solange der Hub ablehnt", tries >= 3 and not w.hub.online and not why.is_empty() and why[0] == "Diese Kennung ist schon verbunden", "%d Versuche %s, Grund %s" % [tries, joins(), why])
	check("A) der Grund wird nur einmal gemeldet", why.size() == 1 and seen.keys().any(func(t): return t.contains("schon verbunden")), "%d Meldungen bei %d Versuchen" % [why.size(), tries])
	flag("hold", false)
	var t0 := Time.get_ticks_msec()
	var back := await until(func(): return w.hub.online and w.builder.net_active, 20.0)
	check("A) danach von allein wieder online (hoechstens 12 s)", back and Time.get_ticks_msec() - t0 <= 12000, "%.1f s, %s" % [(Time.get_ticks_msec() - t0) / 1000.0, w._net_label.text])
	await create_timer(3.0).timeout
	check("A) die Verbindung haelt", w.hub.online, w._net_label.text)

	# ---- B) falsches Passwort
	n0 = joins().size()
	flag("badpw", true)
	await until(func(): return w._net_label.text.contains("getrennt"), 12.0)
	var label: String = w._net_label.text
	await create_timer(9.0).timeout
	tries = joins().size() - n0
	check("B) falsches Passwort: genau ein Versuch", tries == 1 and not w.hub.online, "%d Versuche" % tries)
	var said: Array = seen.keys().filter(func(t): return t.contains("Passwort falsch"))
	check("B) klare Meldung und Anzeige", label == "Hub: getrennt (Passwort falsch)" and said.any(func(t): return t.contains("kein neuer Versuch")) and not said.any(func(t): return t.contains("verbinde neu")), "%s, %s" % [label, said])
	var h0: float = w.time_of_day.total_hours()
	await create_timer(1.0).timeout
	check("B) allein laeuft das Spiel weiter", w.time_of_day.total_hours() > h0 and not w.builder.net_active)
	print("REJOIN %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)
