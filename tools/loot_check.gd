extends SceneTree

## T166: Beute lokal (ohne Hub). Jede der fuenf Arten laesst genau ihre Beute fallen (erst nach dem Aufloesen sichtbar, an der Todesstelle 0,2 m ueber dem
## Boden), E nimmt sie ins Gepaeck; hoechstens 20 liegen; Wildtiere lassen nichts fallen. Trophaeen (Fellteppich, Steinsaeule, Muenzenhaufen, Felsenherz)
## und Raeucherwerk lassen sich bauen (nur Beute, Raeucherwerk + 1 Holz); Raeucherwerk: Nachtkreatur 8 m daneben greift 60 s nicht an, danach wieder.
## Spielstand: Beute ueberlebt Speichern/Laden. Mit RECIPES_BEFORE: bestehende Rezepte, Fundstuecke und Quests unveraendert. Render 117.
var fails := 0
const DT := 1.0 / 60.0
var w: Node
var cs: Creatures
var f: HeightField
var lt: Loot

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, f.height_at(p.x, p.y), p.y)

func world(save: Dictionary = {}) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337"])
	if not save.is_empty():
		ww.pending_save = save
	root.add_child(ww)
	await ToolGuard.await_world(self, ww)
	ww.set_process(false)
	ww.player.set_physics_process(false)
	ww.time_of_day.hours_per_second = 0.0
	ww.wildlife.set_process(false)
	ww.creatures.set_process(false)
	ww.loot.set_process(false)
	if ww.vitals.fainted.is_connected(ww._on_faint):
		ww.vitals.fainted.disconnect(ww._on_faint)
	return ww

func _initialize() -> void:
	Creatures.test_variant = 1
	Creatures.test_dodge = 0.0
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = await world()
	cs = w.creatures
	f = w.terrain
	lt = w.loot
	cs.vegetation = null
	cs.ruins = null
	cs.builder = null
	var sp: Vector2 = f.find_spawn()
	var L := sp + Vector2(25.0, 0.0)
	w.player.place_at(L.x + 200.0, L.y)
	# --- Beute je Art ---
	var want := {&"": [&"shadow_tooth", 1, "Nachtkreatur"], &"wolf": [&"wolf_pelt", 1, "Schattenwolf"], &"runner": [&"stone_shard", 2, "Steinlaeufer"], &"guard": [&"old_coin", 1, "Waechter"], &"giant": [&"rock_heart", 1, "Bergriese"]}
	var rows := []
	for kind: StringName in want:
		var i := -1
		for k in cs.list.size():
			if Creatures.kind_of(cs.list[k]) == kind and i < 0:
				i = k
		var cr: Dictionary = cs.list[i]
		cr["pos"] = ground(L)
		cr["state"] = &"chase"
		cr["hp"] = 1.0
		var n0 := lt.drops.size()
		cs.hit(i, 50.0, ground(L + Vector2(2, 0)))
		var d: Dictionary = lt.drops[-1] if lt.drops.size() > n0 else {}
		var early := lt.nearest(ground(L)).is_empty()
		lt.advance(Creatures.FX_S - 0.05)
		var still := lt.nearest(ground(L)).is_empty()
		lt.advance(0.1)
		var shown := not lt.nearest(ground(L)).is_empty()
		var off := Vector2(d["pos"].x - L.x, d["pos"].z - L.y).length() if not d.is_empty() else 99.0
		var lift: float = d["pos"].y - f.height_at(L.x, L.y) if not d.is_empty() else -1.0
		var inv0: int = w.inventory.count(want[kind][0])
		var took := lt.try_take(ground(L))
		var got: int = w.inventory.count(want[kind][0]) - inv0
		rows.append("%s -> %s x%d" % [want[kind][2], str(d.get("item", "-")), got])
		check("T166 %s laesst %s x%d fallen (nach 0,8 s sichtbar, an der Todesstelle, 0,2 m ueber dem Boden), E nimmt sie" % [want[kind][2], want[kind][0], want[kind][1]],
			not d.is_empty() and d["item"] == want[kind][0] and int(d["n"]) == want[kind][1] and early and still and shown and off < 0.3 and absf(lift - 0.2) < 0.02 and took != "" and got == want[kind][1],
			"%s x%d, Abstand %.2f m, Hoehe %.2f m, sichtbar vorher %s / nachher %s" % [str(d.get("item", "-")), got, off, lift, str(not still), str(shown)])
		cr["pos"] = ground(L + Vector2(500, 500))
	print("METRIC beute je art: %s" % "; ".join(rows))
	# hoechstens 20
	for k in 21:
		lt.drop(&"", ground(L + Vector2(k * 0.5, 3)), "", 0.0)
	var first_gone := true
	check("T166 hoechstens 20 liegen (21 angelegt, die aelteste weg)", lt.drops.size() == 20 and lt.drops[0]["id"] != "l6", "%d, aelteste %s" % [lt.drops.size(), lt.drops[0]["id"]])
	for d2 in lt.drops.duplicate():
		lt.remove(d2["id"])
	# Wildtiere: nichts
	var wl: Wildlife = w.wildlife
	var di := -1
	for k in wl.animals.size():
		if wl.animals[k]["sp"] == &"deer":
			di = k
			break
	var dpos: Vector3 = (wl.animals[di]["pos"] as Vector3) + Vector3(0, 0.5, 0)
	var dfrom := dpos + Vector3(8.0, 0.6, 0.0)
	w.inventory.items[&"arrow"] = 1
	var tv := dpos - dfrom
	var tt := Vector2(tv.x, tv.z).length() / Bow.speed_of(1.0)
	w.bow.log.clear()
	w.bow.fire(dfrom, (tv + Vector3(0, 0.5 * Bow.ARROW_G * tt * tt, 0)).normalized(), 1.0)
	for k in 120:
		w.bow.advance(DT)
	check("T166 kein Loot von Wildtieren (Reh getroffen, nichts liegt)", w.bow.log.size() == 1 and w.bow.log[0]["what"] == "animal" and lt.drops.is_empty(), str(w.bow.log.map(func(e): return e["what"])))

	# --- Bauen: Trophaeen und Raeucherwerk ---
	var b: Builder = w.builder
	var inv: Inventory = w.inventory
	inv.items = {&"wood": 30, &"stone": 10, &"fiber": 10, &"shadow_tooth": 1, &"wolf_pelt": 1, &"stone_shard": 2, &"old_coin": 3, &"rock_heart": 1}
	var B := sp + Vector2(-20.0, 10.0)
	var best := B
	var bs := 1e9
	for dx in range(-30, 31, 6):
		for dz in range(-30, 31, 6):
			var c := B + Vector2(dx, dz)
			var hs := []
			for q in [Vector2(-4, -4), Vector2(4, -4), Vector2(-4, 4), Vector2(4, 4), Vector2.ZERO]:
				hs.append(f.height_at(c.x + q.x, c.y + q.y))
			var span: float = hs.max() - hs.min()
			if span < bs and f.above_water_at(c.x, c.y) > 1.0:
				bs = span
				best = c
	B = best
	var h := f.height_at(B.x, B.y)
	w.player.place_at(B.x, B.y + 6.0)
	var uf := b.place(&"floor", Vector3(B.x, h, B.y), 0)
	var F: Vector3 = b.piece_by_uid(uf)["pos"] if uf > 0 else Vector3(B.x, h, B.y)
	var top := F.y + 0.25
	var uwall := b.place(&"wall", Vector3(F.x, top, F.z - 2.0), 0)
	var W: Vector3 = b.piece_by_uid(uwall)["pos"] if uwall > 0 else F
	var placed := {}
	placed[&"pelt_rug"] = b.place(&"pelt_rug", Vector3(F.x - 0.5, top, F.z + 0.8), 0)
	placed[&"stone_pillar"] = b.place(&"stone_pillar", Vector3(F.x + 1.4, top, F.z + 1.2), 0)
	placed[&"coin_heap"] = b.place(&"coin_heap", Vector3(F.x + 1.2, top, F.z - 0.9), 0)
	placed[&"rockheart_trophy"] = b.place(&"rockheart_trophy", Vector3(F.x - 0.6, top + 1.7, W.z + 0.3), 0)
	var reasons := {}
	for id: StringName in placed:
		reasons[id] = b.message if placed[id] <= 0 else ""
	var loot_left := inv.count(&"wolf_pelt") + inv.count(&"stone_shard") + inv.count(&"old_coin") + inv.count(&"rock_heart")
	print("METRIC trophaeen: %s (Boden %d, Wand %d), Beute danach %d, Holz %d" % [str(placed), uf, uwall, loot_left, inv.count(&"wood")])
	for id: StringName in placed:
		check("T166 %s gebaut und steht" % Recipes.find(id)["name"], placed[id] > 0 and b.piece_by_uid(placed[id])["id"] == id, str(reasons[id]))
	check("T166 Trophaeen kosten nur Beute (Beute aufgebraucht, kein Holz ausser Boden/Wand: 30 - 4 - 3 = 23)", loot_left == 0 and inv.count(&"wood") == 23, "Beute %d, Holz %d" % [loot_left, inv.count(&"wood")])
	check("T166 Gruppe 'Trophaeen' im Baumodus (eigene Stufe, frei)", Unlocks.stage(Recipes.find(&"pelt_rug")) == Unlocks.STAGE_TROPHY and Unlocks.stage_title(Unlocks.STAGE_TROPHY) == "Trophaeen" and Unlocks.check(Recipes.find(&"incense"), {})["ok"], "")
	# Raeucherwerk
	var I := F + Vector3(-1.4, 0.0, -1.2)
	var ui := b.place(&"incense", Vector3(I.x, top, I.z), 0)
	check("T166 Raeucherwerk gebaut (1 Schattenzahn + 1 Holz)", ui > 0 and inv.count(&"shadow_tooth") == 0 and inv.count(&"wood") == 22, "%s, Holz %d" % [b.message, inv.count(&"wood")])
	# Render 117
	w.time_of_day.hour = 16.5
	w._hud_layer.visible = false
	var camp := Vector2(F.x + 3.5, F.z + 4.5)
	w.player.place_at(camp.x, camp.y)
	var look := Vector2(F.x - camp.x, F.z - 0.3 - camp.y)
	w.player.yaw = atan2(-look.x, -look.y)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = -0.32
	w.player.camera.rotation.x = w.player.pitch
	await frames(10)
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/117_trophaeen.png"))
	# Raeucherwerk wirkt: Nachtkreatur 8 m daneben, Spieler am Raeucherwerk
	var ni := -1
	for k in cs.list.size():
		if Creatures.kind_of(cs.list[k]) == &"" and ni < 0:
			ni = k
	for k in cs.list.size():
		if k != ni:
			cs.list[k]["state"] = &"dead"
			cs.list[k]["respawn"] = 1e9
	var IP: Vector3 = b.piece_by_uid(ui)["pos"] if ui > 0 else I
	var nc: Dictionary = cs.list[ni]
	nc["pos"] = ground(Vector2(IP.x + 8.0, IP.z))
	nc["home"] = nc["pos"]
	nc["state"] = &"rest"
	nc["atk"] = &""
	nc["hp"] = 6.0
	cs.night = 1.0
	var pp := ground(Vector2(IP.x + 0.6, IP.z))
	var strikes := []
	var clk := [0.0]
	cs.attack_struck.connect(func(i, hurt): if i == ni: strikes.append([clk[0], hurt]))
	var t_inc0: float = cs.clock
	var lit_left: float = float(cs.incense[-1]["until"]) - cs.clock if not cs.incense.is_empty() else -1.0
	var closest := 99.0
	while clk[0] < 59.0:
		w.vitals.restore()
		cs.advance(DT, pp, [])
		clk[0] += DT
		closest = minf(closest, Vector2(nc["pos"].x - IP.x, nc["pos"].z - IP.z).length())
	var in60 := strikes.size()
	while clk[0] < 75.0 and strikes.size() == in60:
		cs.advance(DT, pp, [])
		clk[0] += DT
	var first_after: float = strikes[in60][0] if strikes.size() > in60 else -1.0
	print("METRIC raeucherwerk: wirkt noch %.1f s beim Start, 59 s lang %d Schlaege (naechster Abstand der Kreatur %.1f m), erster Schlag danach bei %.1f s" % [lit_left, in60, closest, first_after])
	check("T166 Raeucherwerk: Nachtkreatur 8 m daneben greift 59 s nicht an (haelt Abstand)", in60 == 0 and lit_left > 59.0, "%d Schlaege, %.1f m" % [in60, closest])
	check("Gegenprobe: nach Ablauf (60 s) greift sie wieder an", first_after >= 60.0 - 0.1, "%.1f s" % first_after)

	# --- Spielstand ---
	inv.items[&"shadow_tooth"] = 2
	inv.items[&"old_coin"] = 4
	inv.items[&"rock_heart"] = 1
	var save := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	w.queue_free()
	await process_frame
	var w2: Node = await world(save)
	var i2: Inventory = w2.inventory
	print("METRIC spielstand: Schattenzahn %d, Alte Muenze %d, Felsenherz %d nach dem Laden; Trophaeen %d" % [i2.count(&"shadow_tooth"), i2.count(&"old_coin"), i2.count(&"rock_heart"), w2.builder.pieces.filter(func(p): return p["id"] in [&"pelt_rug", &"stone_pillar", &"coin_heap", &"rockheart_trophy", &"incense"]).size()])
	check("T166 Beute ueberlebt Speichern/Laden (2 / 4 / 1), Trophaeen stehen noch", i2.count(&"shadow_tooth") == 2 and i2.count(&"old_coin") == 4 and i2.count(&"rock_heart") == 1 and w2.builder.pieces.filter(func(p): return p["id"] in [&"pelt_rug", &"stone_pillar", &"coin_heap", &"rockheart_trophy", &"incense"]).size() == 5, "")

	# --- Gegenprobe Rezepte/Fundstuecke/Quests ---
	var bp := OS.get_environment("RECIPES_BEFORE")
	var np := OS.get_environment("RECIPES_NOW")
	if bp != "" and np != "":
		var old_l := FileAccess.get_file_as_string(bp).split("\n")
		var new_l := FileAccess.get_file_as_string(np).split("\n")
		var missing := []
		for l in old_l:
			if not new_l.has(l):
				missing.append(l.substr(0, 40))
		var added := []
		for l in new_l:
			if not old_l.has(l):
				added.append(l.split(" ")[1])
		print("METRIC rezepte: vorher %d Eintraege, nachher %d; veraendert/fehlend %d; neu %s" % [old_l.size(), new_l.size(), missing.size(), str(added)])
		check("T166 Gegenprobe: kein bestehendes Rezept, Fundstueck oder Quest veraendert, nur die fuenf neuen", missing.is_empty() and added.size() == 5, str(missing))
	print("INFO Render renders/117_trophaeen.png")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
