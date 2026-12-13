extends SceneTree

## T422: Autoritaetsregel (ohne Hub). Zaehlt Verstoesse, prueft Zuordnung und Doku. Der Koop-Teil (zwei Clients, Hub) steht in authority_hub_check.sh.
var fails := 0
const SAVE := "user://t422_check.json"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	Authority.report = false   # der Debug-Fehler wuerde die Pruefung als Skriptfehler zaehlen; der Zaehler ist, was geprueft wird
	await run()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func doc_rows() -> Dictionary:
	var rows := {}
	for line in FileAccess.get_file_as_string("res://docs/AUTHORITAET.md").split("\n"):
		if line.begins_with("| `"):
			var cells := line.split("|")
			var kind := cells[1].strip_edges().trim_prefix("`").trim_suffix("`")
			rows[kind] = cells[2].strip_edges() if cells.size() > 2 else ""
	return rows

func run() -> void:
	# --- Zuordnung und Doku
	WorldObjects.register_builtin()
	var unklar := []
	for k in WorldObjects.kinds:
		if Authority.classify(k) == &"unklar":
			unklar.append(k)
	check("Jede Art im Register ist eingeordnet (%s): 0 unklar" % str(WorldObjects.kinds.keys()), unklar.is_empty(), str(unklar))
	var both := Authority.HUB_ONLY.filter(func(k): return Authority.CLIENT_ONLY.has(k))
	check("Keine Art steht in beiden Listen", both.is_empty(), str(both))
	var rows := doc_rows()
	var missing := []
	for k in Authority.HUB_ONLY + Authority.CLIENT_ONLY:
		if not rows.has(str(k)) or str(rows[str(k)]).length() < 20:
			missing.append(k)
	check("docs/AUTHORITAET.md: jede Art der Listen hat eine Zeile mit Begruendung (%d Zeilen), 0 ohne" % rows.size(), missing.is_empty() and rows.size() == Authority.HUB_ONLY.size() + Authority.CLIENT_ONLY.size(), str(missing))
	check("Doku nennt die Regel von Dennis woertlich", FileAccess.get_file_as_string("res://docs/AUTHORITAET.md").contains("Alles, was der Client verwalten kann, ohne dass es zu Sync-Problemen im"), "")
	# --- Waechter, trocken
	Authority.reset()
	check("assert_authority: client -> Hub-Art abgewiesen, hub/solo erlaubt, client -> Client-Art erlaubt", not Authority.assert_authority(&"module", &"client") and Authority.assert_authority(&"module", &"hub") and Authority.assert_authority(&"module", &"solo") and Authority.assert_authority(&"particles", &"client"), "")
	check("Grenzfall unbekannte Art: abgewiesen und gezaehlt (nie stillschweigend erlaubt)", not Authority.assert_authority(&"geisterart", &"hub") and int(Authority.violations.get(&"geisterart", 0)) == 1, str(Authority.violations))
	# --- Echte Welt: Verstoss wird erkannt, Zustand bleibt
	Authority.reset()
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.solo_path = SAVE
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	var reg: WorldObjects = w.objects
	var cs: Creatures = w.creatures
	var o: Dictionary = {}
	for x in reg.query(w.segments.cur_key(), &"creature"):
		o = x
		break
	var hp0 := float(o["state"]["hp"])
	var before := JSON.stringify(reg.to_save_kinds([&"creature", &"module", &"place"]))
	var ok_w := reg.set_state(o["id"], {"hp": 0.0, "state": &"dead"}, &"client")
	check("Client schreibt in ein Hub-Objekt (Kreatur): abgewiesen, Zaehler %d, Zustand unveraendert (hp %.2f)" % [Authority.violations.get(&"creature", 0), float(o["state"]["hp"])], not ok_w and int(Authority.violations.get(&"creature", 0)) == 1 and float(o["state"]["hp"]) == hp0 and o["state"]["state"] != &"dead", "")
	check("... auch remove als Client: abgewiesen, Objekt bleibt", not reg.remove(o["id"], &"client") and not reg.get_obj(o["id"]).is_empty() and int(Authority.violations.get(&"creature", 0)) == 2, "")
	check("... Speichertext unveraendert", JSON.stringify(reg.to_save_kinds([&"creature", &"module", &"place"])) == before, "")
	var pl: Dictionary = reg.query(w.segments.cur_key(), &"place")[0]
	var okc := reg.set_state(pl["id"], {"got": true}, &"client")
	check("Client schreibt in ein Client-Objekt (Ort): erlaubt, kein Verstoss mehr (weiter %d)" % Authority.violation_count(), okc and pl["state"]["got"] == true and Authority.violation_count() == 2, "")
	# Hub-Schreibweg bleibt offen (Hub-Nachricht und Solo)
	var okh := reg.set_state(o["id"], {"hp": hp0 - 1.0}, &"hub")
	check("Hub schreibt in dieselbe Kreatur: erlaubt (hp %.2f -> %.2f)" % [hp0, float(o["state"]["hp"])], okh and float(o["state"]["hp"]) == hp0 - 1.0 and Authority.violation_count() == 2, "")
	# Ernte-Weg der Orte benutzt den Client-Pfad ohne Verstoss
	Authority.reset()
	var site: Dictionary = {}
	for s: Dictionary in w.ruins.places:
		if s["kind"] == &"hermit":
			site = s
	w.pois.poll_discovery(site["pos"])
	w.player.global_position = Vector3(site["relic"].x, w.terrain.height_at(site["relic"].x, site["relic"].z) + 0.2, site["relic"].z)
	await frames(3)
	var took: StringName = w.pois.try_take_goods(w.player.global_position)
	check("Echter Spielweg (Vorrat nehmen am Ort): geht ueber den Client-Pfad, 0 Verstoesse", took != &"" and Authority.violation_count() == 0, "%s" % took)
	root.remove_child(w)
	w.queue_free()
	await frames(5)
