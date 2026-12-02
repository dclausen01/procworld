extends SceneTree

## T234 (Client): Der Index ist keine Identitaet. Der Hub schickt zu einem vollen Stand je Index [Art, Heimat]; apply_hub, on_hub_hit und die gesendeten Indizes
## (hub_of) ordnen ueber Art + Heimat zu. Seed 1337 (Heimatinsel). Grenzfall: Hub-Liste um zwei Tiere VOR Index 12 laenger (wie im Spiel 25 gegen 27) und
## zwei Tiere gleicher Art dicht beieinander; Treffer des Hubs mit Hub-Index muessen beim richtigen lokalen Tier landen.
## Gegenprobe: ohne roster (Verhalten vor T234) landet derselbe Stand beim falschen Tier.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.hand.set_process(false)
	var cs: Creatures = w.creatures
	cs.set_process(false)
	var n := cs.list.size()
	print("METRIC lokale Kreaturen: %d" % n)
	check("genug Kreaturen fuer den Grenzfall (>= 14)", n >= 14, str(n))
	var t0 := Time.get_ticks_usec()
	var exp := cs.export_for_hub()
	print("METRIC export_for_hub: %.1f ms (%d Tiere)" % [(Time.get_ticks_usec() - t0) / 1000.0, exp.size()])

	# Hub-Liste: lokale Liste, vor Index 12 zwei zusaetzliche Tiere (Wolf, Riese), die es lokal NICHT gibt (Heimat 900 m weit weg)
	var roster: Array = []
	var hub_of_local := {}   # lokaler Index -> Hub-Index
	for l in n:
		if l == 12:
			roster.append(["wolf", 90000.0, 90000.0])
			roster.append(["giant", 90100.0, 90000.0])
		var cr: Dictionary = cs.list[l]
		var home: Vector3 = cr["home"]
		hub_of_local[l] = roster.size()
		roster.append([Creatures.hub_kind(cr), snappedf(home.x, 0.01), snappedf(home.z, 0.01)])
	var entries: Array = []
	for h in roster.size():
		entries.append([h, float(h) * 10.0, 5.0, 0.0, "rest", "", 100.0 + h])   # hp = 100 + Hub-Index: jedes Tier traegt seine Kennung
	# --- neuer Weg: mit roster ---
	cs.apply_hub(entries, true, roster)
	var wrong := 0
	for l in n:
		if absf(float(cs.list[l]["hp"]) - (100.0 + float(hub_of_local[l]))) > 0.01:
			wrong += 1
	check("apply_hub mit roster: jedes lokale Tier hat den Stand SEINES Hub-Tiers (Hub 2 laenger)", wrong == 0, "%d von %d falsch" % [wrong, n])
	check("hub_of / local_of sind Gegenstuecke", cs.hub_of(12) == 14 and cs.local_of(14) == 12 and cs.local_of(12) == -1 and cs.hub_of(0) == 0, "%d %d %d" % [cs.hub_of(12), cs.local_of(14), cs.local_of(12)])
	# Treffer des Hubs (Hub-Index 14 = lokal 12)
	cs.on_hub_hit(14, 3.0, false, 0.0, 0.0)
	check("Treffer des Hubs (Index 14) senkt lokal Tier 12, nicht Tier 14", absf(float(cs.list[12]["hp"]) - 3.0) < 0.01 and (n <= 14 or absf(float(cs.list[14]["hp"]) - (100.0 + float(hub_of_local[14]))) < 0.01),
		"hp[12]=%.2f" % float(cs.list[12]["hp"]))
	cs.on_hub_hit(12, 1.0, false, 0.0, 0.0)   # Hub-Index 12 = Zusatztier ohne lokales Gegenstueck: ignorieren
	check("Treffer auf ein Hub-Tier ohne lokales Gegenstueck wird ignoriert (kein Absturz, kein falsches Tier)", absf(float(cs.list[12]["hp"]) - 3.0) < 0.01, "hp[12]=%.2f" % float(cs.list[12]["hp"]))
	# gleiche Liste: Identitaet (kein Umweg)
	var same: Array = []
	var ent2: Array = []
	for l in n:
		var home2: Vector3 = cs.list[l]["home"]
		same.append([Creatures.hub_kind(cs.list[l]), snappedf(home2.x, 0.01), snappedf(home2.z, 0.01)])
		ent2.append([l, 0.0, 0.0, 0.0, "rest", "", 50.0 + l])
	cs.apply_hub(ent2, true, same)
	check("gleiche Liste: Identitaet (hub_of(i) == i, Stand je Index)", cs.hub_of(5) == 5 and absf(float(cs.list[5]["hp"]) - 55.0) < 0.01, "%d" % cs.hub_of(5))
	# --- Gegenprobe: ohne roster (Verhalten vor T234) ---
	cs.apply_hub(entries, true, [])
	var wrong_old := 0
	for l in n:
		if absf(float(cs.list[l]["hp"]) - (100.0 + float(hub_of_local[l]))) > 0.01:
			wrong_old += 1
	print("METRIC ohne roster (alter Stand): %d von %d Tieren mit fremdem Stand" % [wrong_old, n])
	check("Gegenprobe: ohne roster landet der Stand beim falschen Tier (alter Stand rot)", wrong_old >= n - 12, "%d von %d falsch" % [wrong_old, n])
	print("CREATURE-ROSTER fehler=", fails)
	quit(0 if fails == 0 else 1)
