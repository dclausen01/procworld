extends SceneTree

## T141: Module verschieben (lokal, ohne Hub): gleiche uid, Material unveraendert, Kiste mit Inhalt, Statik, Abbruch ohne Verlust, Journal. Aufruf ueber tools/move_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 180.0)
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	var b: Builder = w.builder
	var inv: Inventory = w.inventory
	inv.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	b.active = true
	var sp: Vector2 = w.terrain.find_spawn()
	var x0 := snappedf(sp.x + 20.0, 2.0)
	var z0 := snappedf(sp.y, 2.0)
	var h0: float = w.terrain.height_at(x0, z0)
	# --- Wand 4 m verschieben: gleiche uid, Material unveraendert ---
	var wuid: int = b.place(&"wall", Vector3(x0, h0, z0), 0)
	var wall: Dictionary = b.piece_by_uid(wuid)
	var inv_before := inv.items.duplicate()
	var old_pos: Vector3 = wall["pos"]
	var count_before := b.pieces.size()
	check("Aufnehmen (F): begin_move gelingt, Modul bleibt in den Daten am alten Platz", b.begin_move(wuid) and b.moving_uid == wuid and b.piece_by_uid(wuid)["pos"] == old_pos, "")
	var aim := Vector3(old_pos.x + 4.0, w.terrain.height_at(old_pos.x + 4.0, old_pos.z), old_pos.z)
	var r1: int = b.primary_click(aim)
	var moved: Dictionary = b.piece_by_uid(wuid)
	print("METRIC wand_verschoben von (%.2f, %.2f, %.2f) nach (%.2f, %.2f, %.2f) uid %d -> %d" % [old_pos.x, old_pos.y, old_pos.z, moved["pos"].x, moved["pos"].y, moved["pos"].z, wuid, r1])
	check("Wand 4 m verschoben: gleiche uid, neue Stelle (4,0 m), keine zusaetzliche Kopie", r1 == wuid and absf(moved["pos"].x - old_pos.x - 4.0) < 0.01 and b.pieces.size() == count_before and moving_none(b), "%d Module (vorher %d)" % [b.pieces.size(), count_before])
	check("Material vorher == nachher (nichts abgezogen, nichts erstattet)", inv.items == inv_before, "%s -> %s" % [str(inv_before), str(inv.items)])
	# --- Drehen beim Tragen ---
	b.begin_move(wuid)
	b.rotate_piece()
	var rr: int = b.rot
	var aim2 := Vector3(moved["pos"].x, w.terrain.height_at(moved["pos"].x, moved["pos"].z + 4.0), moved["pos"].z + 4.0)
	b.primary_click(aim2)
	check("R dreht beim Tragen, Klick setzt mit neuer Drehung", b.piece_by_uid(wuid)["rot"] == rr and inv.items == inv_before, "rot %d" % b.piece_by_uid(wuid)["rot"])
	# --- Abbruch: Esc -> altes Platz ---
	var pos_now: Vector3 = b.piece_by_uid(wuid)["pos"]
	b.begin_move(wuid)
	var node_hidden := not (b._nodes[wuid] as Node3D).visible
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_ESCAPE
	ev.keycode = KEY_ESCAPE
	ev.pressed = true
	b._unhandled_input(ev)
	check("Esc bricht ab: Modul steht unveraendert am alten Platz und ist wieder sichtbar", node_hidden and moving_none(b) and b.piece_by_uid(wuid)["pos"] == pos_now and (b._nodes[wuid] as Node3D).visible, "")
	# --- Werkbank und Zimmermannsplan fuer Kiste, Bienenkorb, Decke ---
	var ax := x0 + 20.0
	var az := z0 + 10.0
	w.player.place_at(ax, az)
	b.place(&"workbench", Vector3(ax - 3.0, w.terrain.height_at(ax - 3.0, az), az), 0)
	b.funde[&"zimmermannsplan"] = true
	inv.base_cap = 60
	inv.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	# --- Kiste mit Inhalt ---
	var cuid: int = b.place(&"chest", Vector3(ax, w.terrain.height_at(ax, az + 4.0), az + 4.0), 0)
	check("Kiste steht", cuid >= 0, b.message)
	inv.items[&"wood"] = 3
	var cap_before := inv.cap_bonus
	var wood_before := inv.count(&"wood")
	b.begin_move(cuid)
	b.primary_click(Vector3(ax + 4.0, w.terrain.height_at(ax + 4.0, az + 4.0), az + 4.0))
	print("METRIC kiste_inhalt_holz_vorher %d nachher %d lagerbonus_vorher %d nachher %d" % [wood_before, inv.count(&"wood"), cap_before, inv.cap_bonus])
	check("Kiste mit 3 Holz verschoben: Inhalt noch da (Holz %d), Lagerbonus gleich (%d)" % [inv.count(&"wood"), inv.cap_bonus], inv.count(&"wood") == 3 and inv.cap_bonus == cap_before and cap_before > 0 and absf(b.piece_by_uid(cuid)["pos"].x - (ax + 4.0)) < 0.5, "")
	# --- Zustand: Bienenkorb-Wachs bleibt (Material wieder auffuellen: der Kisteninhalt-Test hat das Holz auf 3 gesetzt) ---
	inv.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	var hive: int = b.place(&"beehive", Vector3(ax - 3.0, w.terrain.height_at(ax - 3.0, az - 5.0), az - 5.0), 0)
	check("Bienenkorb steht", hive >= 0, b.message)
	var hp: Dictionary = b.piece_by_uid(hive)
	hp["wax"] = 0.7
	hp["honey"] = 0.3
	b.begin_move(hive)
	b.primary_click(Vector3(ax - 7.0, w.terrain.height_at(ax - 7.0, az - 5.0), az - 5.0))
	check("Bienenkorb verschoben: Wachs 0,7 / Honig 0,3 bleiben", b.piece_by_uid(hive)["wax"] == 0.7 and b.piece_by_uid(hive)["honey"] == 0.3, "")
	# --- Statik: Deckenstuetze ---
	var sx := ax + 4.0
	var sz := az - 4.0
	var sy: float = w.terrain.height_at(sx, sz)
	var swall: int = b.place(&"wall", Vector3(sx, sy, sz), 0)
	var swp: Dictionary = b.piece_by_uid(swall)
	var ceil_uid: int = b.place(&"ceiling", Vector3(sx, swp["pos"].y + 3.0, sz), 0)
	check("Ausgangslage Wand + Decke steht", ceil_uid >= 0, b.message)
	b.begin_move(swall)
	var r_bad: int = b.primary_click(Vector3(sx + 8.0, w.terrain.height_at(sx + 8.0, sz), sz))
	check("Deckenstuetze verschieben: abgelehnt mit 'Die Decke darueber verliert ihre Wand'", r_bad == -1 and "Decke darueber verliert ihre Wand" in b.message and b.piece_by_uid(swall)["pos"] == swp["pos"], b.message)
	b.cancel_move()
	# --- Fremdes Modul (Hub-Erbauer) ---
	b.my_by = "Anna#aaaa1111"
	b.piece_by_uid(wuid)["by"] = "Ben#bbbb2222"
	check("Fremdes Modul: begin_move abgelehnt (Grund nennt Ben)", not b.begin_move(wuid) and "Ben" in b.message and "verschieben" in b.message, b.message)
	b.piece_by_uid(wuid)["by"] = "Anna#aaaa1111"
	check("Eigenes Modul: begin_move geht", b.begin_move(wuid), "")
	b.cancel_move()
	# --- Platz belegt ---
	var w2: int = b.place(&"wall", Vector3(x0 + 40.0, w.terrain.height_at(x0 + 40.0, z0), z0), 0)
	b.begin_move(wuid)
	b.rot = int(b.piece_by_uid(w2)["rot"])   # gleiche Drehung wie der Nachbar, sonst ist es eine andere Kante
	var r_occ: int = b.primary_click(Vector3(x0 + 40.0, w.terrain.height_at(x0 + 40.0, z0), z0))
	check("Zielplatz belegt: abgelehnt", r_occ == -1 and b.message == "Platz belegt", b.message)
	b.cancel_move()
	# --- Journal (Hub-Welt offline) ---
	b.journaling = true
	b.journal_clear()
	var p3: Dictionary = b.piece_by_uid(w2)
	b.begin_move(w2)
	b.primary_click(Vector3(x0 + 44.0, w.terrain.height_at(x0 + 44.0, z0 + 8.0), z0 + 8.0))
	b.begin_move(w2)
	b.primary_click(Vector3(x0 + 48.0, w.terrain.height_at(x0 + 48.0, z0 + 8.0), z0 + 8.0))
	check("Offline-Journal: zwei Zuege desselben Moduls = EIN move-Eintrag, ohne Materialdelta", b.journal.size() == 1 and b.journal[0]["op"] == "move" and int(b.journal[0]["uid"]) == w2 and b.journal_delta.is_empty(), str(b.journal))
	quit(1 if fails > 0 else 0)

func moving_none(b: Builder) -> bool:
	return b.moving_uid == -1 and b._old_ghost == null
