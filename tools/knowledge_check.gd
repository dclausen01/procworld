extends SceneTree

## T382: Erkenntnisse. Welt "klein", Seed 1337, mit Fenster. (1) Ernte und Bau zaehlen je Art einmal (echte Ernte, echtes Setzen, echtes Kochen).
## (2) Stufen genau bei 6/12/18/24, Wissensbuch zeigt dieselben Zahlen. (3) Rezept der Stufe 2 (hier als Pruefrezept angemeldet): vorher gesperrt mit
## Grund, nachher baubar; Werkbank/Kamin unveraendert. (4) J oeffnet das Buch (im Bild), Esc schliesst. (5) ueberlebt Tod, Spielstand und Neustart;
## alter Spielstand ohne Feld startet mit 0. Gegenprobe Stand 2941: es gibt keine Erkenntnisse.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func start_world(save: Dictionary) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		w.pending_save = save
	root.add_child(w)
	return await ToolGuard.await_world(self, w)

func kn() -> Node:
	return w.get_node_or_null("Knowledge")

func _initialize() -> void:
	ToolGuard.watch(self, 500.0)
	await process_frame
	if not await start_world({}):
		return
	if kn() == null:
		check("Erkenntnisse vorhanden (Gegenprobe: alter Stand hat keine)", false)
		quit(1)
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	await frames(5)
	var k := kn()
	check("Neue Welt: 0 Erkenntnisse, Stufe 0", k.count() == 0 and k.level() == 0, str(k.got.keys()))
	# (1) Ernte
	var g: Gathering = w.gathering
	var woods := []
	var stone := -1
	for i in g.kinds.size():
		if g.kinds[i] == &"wood" and woods.size() < 2:
			woods.append(i)
		if g.kinds[i] == &"stone" and stone < 0:
			stone = i
	w.inventory.items = {}
	g.harvest_id(woods[0])
	var after1: int = k.count()
	g.harvest_id(woods[1])
	var after2: int = k.count()
	g.harvest_id(stone)
	check("Erste Ernte zaehlt, zweite desselben Stoffs nicht, anderer Stoff schon", after1 >= 1 and after2 == after1 and k.count() > after2, "%d / %d / %d: %s" % [after1, after2, k.count(), str(k.got.keys())])
	# Bauen: zweimal dasselbe Modul
	var t: HeightField = w.terrain
	var b: Builder = w.builder
	var base: Vector3 = w.player.position
	var placed := 0
	var n0: int = k.count()
	for dx in range(-30, 31, 6):
		for dz in range(6, 31, 6):
			if placed >= 2:
				break
			w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 20}
			var q := Vector3(base.x + dx, 0.0, base.z + dz)
			q.y = t.height_at(q.x, q.z)
			if b.place(&"floor", q, 0) > 0:
				placed += 1
	check("Erster Bau eines Modultyps zaehlt einmal", placed == 2 and k.count() == n0 + 1 and k.got.has("bau:floor"), "gesetzt %d, +%d" % [placed, k.count() - n0])
	# Kochen
	var at := Vector3(base.x + 1.2, 0.0, base.z)
	at.y = t.height_at(at.x, at.z)
	b.pieces.append({"uid": 8901, "id": &"campfire", "pos": at, "rot": 0, "supported": true, "burn": 600.0})
	b.pieces.append({"uid": 8902, "id": &"pot", "pos": at + Vector3(0, 0.6, 0), "rot": 0, "supported": true})
	b._spawn_node(b.piece_by_uid(8901))
	b._spawn_node(b.piece_by_uid(8902))
	w.inventory.items = {&"water": 1, &"mushroom": 1, &"honey": 1}
	w.cooking.start({&"water": 1, &"mushroom": 1, &"honey": 1})
	w.cooking.advance(20.0)
	check("Erstes Gekochtes zaehlt", k.got.has("gekocht"), str(k.got.keys()))
	# (2) Stufen
	k.restore([])
	var seen := []
	for i in 26:
		k.add("probe:%d" % i)
		seen.append(k.level())
	var want := []
	for i in 26:
		want.append(mini((i + 1) / 6, 4))
	check("Stufen genau bei 6 / 12 / 18 / 24", seen == want and seen[4] == 0 and seen[5] == 1 and seen[11] == 2 and seen[17] == 3 and seen[23] == 4, str(seen))
	# (3) Freischaltung
	k.restore([])
	for i in 11:
		k.add("probe:%d" % i)
	var rec: Dictionary = Recipes.find(&"floor").duplicate(true)
	rec["id"] = &"probe_muehle"
	rec["name"] = "Pruefmuehle"
	rec["unlock"] = {"art": &"wissen", "stufe": 2}
	var reg := Recipes.register(rec)
	w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 20}
	var q2 := Vector3(base.x - 40.0, 0.0, base.z - 20.0)
	q2.y = t.height_at(q2.x, q2.z)
	var r1: int = b.place(&"probe_muehle", q2, 0)
	var msg1: String = b.message
	var txt1: String = GameUi.state_text(rec, w.inventory, w.ui._ctx())
	check("Stufe-2-Rezept mit 11 Erkenntnissen gesperrt, Grund genannt", reg and r1 < 0 and msg1.contains("fehlt: Stufe 2 (Wissen)") and txt1.contains("fehlt: Stufe 2 (Wissen)"), "%s / %s" % [msg1, txt1])
	var book: String = k.book_text()
	check("Wissensbuch: Stufe 1, 11 Erkenntnisse, noch 1 bis Stufe 2, dann Pruefmuehle", book.contains("Stufe 1 - 11 Erkenntnisse") and book.contains("Noch 1 Erkenntnis bis Stufe 2") and book.contains("Pruefmuehle"), book)
	k.add("probe:11")
	var ok_build := false
	for dx in range(-60, -20, 6):
		var q3 := Vector3(base.x + dx, 0.0, base.z - 20.0)
		q3.y = t.height_at(q3.x, q3.z)
		w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 20}
		if b.place(&"probe_muehle", q3, 0) > 0:
			ok_build = true
			break
	check("Mit der 12. Erkenntnis baubar", ok_build and GameUi.state_text(rec, w.inventory, w.ui._ctx()) == "Baubar", b.message)
	var bench := Unlocks.check(Recipes.find(&"workbench"), w.ui._ctx())
	var fp := Unlocks.check(Recipes.find(&"fireplace"), w.ui._ctx())
	check("Fundstueck-Stufen unveraendert (Werkbank frei, Kamin braucht den Zimmermannsplan)", bench["ok"] and not fp["ok"] and str(fp["reason"]).contains("Zimmermannsplan"), "%s / %s" % [str(bench), str(fp)])
	# (4) J
	await frames(3)
	key(KEY_J)
	await frames(6)
	var open_ok: bool = k.is_open
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png("res://renders/t382_wissensbuch.png")
	var gold := 0
	var white := 0
	for y in range(120, 600, 1):
		for x in range(340, 940, 1):
			var c := img.get_pixel(x, y)
			if c.r > 0.85 and c.g > 0.65 and c.g < 0.9 and c.b < 0.45:
				gold += 1
			if c.r > 0.8 and c.g > 0.8 and c.b > 0.8:
				white += 1
	check("J oeffnet das Wissensbuch (Ueberschrift und Text im Bild)", open_ok and gold >= 80 and white >= 500, "gold %d, hell %d" % [gold, white])
	key(KEY_ESCAPE)
	await frames(4)
	check("Esc schliesst, Steuerung wieder frei", not k.is_open and not Modals.any_open() and not w.player.ui_blocked)
	key(KEY_J)
	await frames(3)
	key(KEY_J)
	await frames(3)
	check("J schliesst ebenfalls", not k.is_open and not Modals.any_open())
	# (5) Tod, Spielstand, Neustart
	var n: int = k.count()
	w.vitals.invuln = 0.0
	w.vitals.damage(w.vitals.max_quarters())
	await frames(10)
	check("Erkenntnisse ueberleben den Tod", k.count() >= n, "%d -> %d" % [n, k.count()])
	n = k.count()
	var d: Dictionary = w.save_dict()
	var path := "user://t382_stand.json"
	Savegame.write(d, path)
	var back: Dictionary = Savegame.read(path)["data"]
	root.remove_child(w)
	w.queue_free()
	await frames(5)
	if await start_world(back):
		await frames(5)
		check("Neustart aus dem Spielstand: gleiche Zahl und Stufe", kn().count() == n and kn().level() == mini(n / 6, 4), "%d -> %d" % [n, kn().count()])
		root.remove_child(w)
		w.queue_free()
		await frames(5)
	var old := back.duplicate(true)
	old.erase("wissen")
	if await start_world(old):
		await frames(5)
		check("Aelterer Spielstand ohne Feld: 0 Erkenntnisse, laeuft", kn().count() == 0 and w.player != null, str(kn().count()))
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
