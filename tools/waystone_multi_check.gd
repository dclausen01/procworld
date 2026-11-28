extends SceneTree

## T192: mehrere Heimsteine mit Auswahlmenue (kleine Welt, Seed 1337). Je ein Stein in (0,0), (1,0) und (2,0), alle mit demselben Splitter gebunden.
## Ein Ziel: kein Menue, direkter Sprung. Drei Ziele: Menue mit 3 Eintraegen, Entfernung je Eintrag gegen eine eigene Rechnung (+-5 m); Esc springt nicht;
## Auswahl springt zum gewaehlten Stein (1,5 m vor dem Ring, +-0,2 m); Abklingzeit 60 s gilt auch hier; waehrend des Menues ist ein Dialog offen (kein Bauen,
## kein Ernten). Nachtrag 3: statt Bildzeit (auf diesem Rechner nicht messbar, gehoert in T199) die Aufbauzeit der Zielliste (< 10 000 us) und
## keine Dauerlast (menu_builds bleibt 1 ueber 60 Bilder, Knotenzahl +-0, Pfeiltasten bauen nichts neu). Render 142_heimstein_menue.
var fails := 0
var w: Node
var ws: Waystone

var t_start := 0
func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value, "   [nach %d s]" % ((Time.get_ticks_msec() - t_start) / 1000))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func flat_near(from: Vector2) -> Vector2:
	var r := 0.0
	while r < 400.0:
		for k in 24:
			var p := from + Vector2.from_angle(TAU * k / 24.0) * r
			var h: float = w.terrain.height_at(p.x, p.y)
			var ok: bool = h > w.terrain.water_level + 1.5
			for g in [Vector2(-3, 0), Vector2(3, 0), Vector2(0, -3), Vector2(0, 3)]:
				if absf(w.terrain.height_at(p.x + g.x, p.y + g.y) - h) > 0.8:
					ok = false
			if ok:
				return p
		r += 6.0
	return from

## Stein im aktuellen Segment bauen und binden; gibt die uid.
func build_and_bind() -> int:
	var sp: Vector2 = w.terrain.find_spawn()
	var at := flat_near(sp + Vector2(10, 0))
	w.player.place_at(at.x, at.y + 4.0)
	w.inventory.items.merge({&"wolf_pelt": 1, &"shadow_tooth": 1, &"stone_shard": 1, &"stone": 6}, true)
	var uid: int = w.builder.place(&"waystone", Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y), 0)
	w.player.place_at(at.x, at.y + 1.5)
	var r: String = ws.use_stone(uid) if uid >= 0 else w.builder.message
	print("INFO Stein in %s: uid %d bei %s - %s" % [w.segments.cur_key(), uid, str(at.snapped(Vector2.ONE)), r])
	return uid

func switch_to(ij: Vector2i) -> void:
	w.segments.force_switch(ij)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(3)

func whirl() -> void:
	for i in 20:
		ws.advance(0.1)

func glob(seg: Vector2i, local: Vector3) -> Vector2:
	return Vector2(local.x, local.z) + Vector2(seg) * w.segments.spacing

func _initialize() -> void:
	t_start = Time.get_ticks_msec()
	ToolGuard.watch(self, 1200.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._autosave_t = -1e12
	ws = w.waystone
	ws.set_process(false)
	w.builder.funde[&"zimmermannsplan"] = true
	w.inventory.base_cap = 200
	w.inventory.items = {&"wood": 10, &"fiber": 10, &"shadow_tooth": 1}
	ws.craft_shard()
	# ---------------- (0,0): ein Ziel -> direkter Sprung
	var u0 := build_and_bind()
	var sp0: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp0.x - 60.0, sp0.y)
	var r1 := ws.start_jump()
	var menu1 := ws.menu_open
	whirl()
	var b0: Dictionary = ws.bindings[0]
	var want0 := Waystone.front_point(b0["pos"], int(b0["rot"]))
	var d0 := Vector2(w.player.position.x - want0.x, w.player.position.z - want0.z).length()
	print("METRIC ein Ziel: Antwort '%s', Menue %s, Ankunft %.2f m vom Zielpunkt" % [r1, str(menu1), d0])
	check("Ein Ziel: kein Menue, direkter Sprung (1,5 m vor dem Ring, +-0,2 m)", u0 >= 0 and r1 == "" and not menu1 and d0 <= 0.2, "%.2f m" % d0)
	ws.cooldown = 0.0
	# ---------------- (1,0) und (2,0): weitere Steine
	await switch_to(Vector2i(1, 0))
	var u1 := build_and_bind()
	await switch_to(Vector2i(2, 0))
	var u2 := build_and_bind()
	check("Drei Steine in drei Segmenten, alle mit demselben Splitter gebunden", u1 >= 0 and u2 >= 0 and ws.bindings.size() == 3 and w.inventory.count(Waystone.SHARD) == 1, str(ws.bindings.map(func(b): return "%s %s" % [b["name"], str(b["seg"])])))
	# ---------------- Menue
	var sp2: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp2.x + 30.0, sp2.y + 20.0)
	await frames(2)
	var r2 := ws.start_jump()
	await frames(4)
	var entries := ws.menu_labels.map(func(l): return (l as Label).text)
	var me := glob(Vector2i(2, 0), w.player.position)
	var dist_ok := true
	var dist_info := []
	for i in ws.bindings.size():
		var b: Dictionary = ws.bindings[i]
		var want := me.distance_to(glob(b["seg"], b["pos"]))
		var txt: String = entries[i] if i < entries.size() else ""
		var m := txt.split(" · ")[-1].replace(" m", "").replace(" ", "") if txt != "" else "-1"
		var got := float(m)
		dist_info.append("%s: %.0f / %.0f" % [txt, got, want])
		dist_ok = dist_ok and absf(got - want) <= 5.0
	print("METRIC Menue (%s): %s" % [r2, " | ".join(PackedStringArray(dist_info))])
	check("Mehrere Ziele: Menue mit 3 Eintraegen (Name, Segment, Entfernung +-5 m)", ws.menu_open and entries.size() == 3 and dist_ok and whirl_idle(), str(entries))
	check("Menue ist ein Dialog: Bauen und Ernten gesperrt", Modals.is_open(&"waystone_menu") and w.interact._blocked(), "")
	root.get_viewport().get_texture().get_image().save_png("res://renders/142_heimstein_menue.png")
	# T192-Nachtrag 3: Aufbauzeit der Zielliste (us) und keine Dauerlast (nichts wird neu aufgebaut, solange das Menue offen ist)
	ws.close_menu()
	await frames(2)
	var builds0: int = ws.menu_builds
	ws.open_menu()
	var build_us: int = ws.menu_build_us
	await frames(2)
	var nodes0 := count_nodes(ws._menu_layer)
	var nodes_min := nodes0
	var nodes_max := nodes0
	for k in 60:
		await RenderingServer.frame_post_draw
		var n := count_nodes(ws._menu_layer)
		nodes_min = mini(nodes_min, n)
		nodes_max = maxi(nodes_max, n)
	var builds_60: int = ws.menu_builds - builds0
	var sel0: int = ws.menu_sel
	ws.menu_key(KEY_DOWN)
	ws.menu_key(KEY_UP)
	await frames(2)
	var builds_keys: int = ws.menu_builds - builds0
	print("METRIC Menue: Aufbau der Zielliste (%d Eintraege) %d us; Aufbauten nach dem Oeffnen %d, nach 60 Bildern %d, nach Pfeil runter/hoch %d; Knoten im Menue %d (min %d, max %d ueber 60 Bilder)" % [ws.bindings.size(), build_us, 1, builds_60, builds_keys, nodes0, nodes_min, nodes_max])
	check("Aufbauzeit der Zielliste < 10 000 us", build_us > 0 and build_us < 10000, "%d us" % build_us)
	check("Keine Dauerlast: menu_builds bleibt bei 1 ueber 60 Bilder, Knotenzahl unveraendert (+-0)", builds_60 == 1 and nodes_min == nodes0 and nodes_max == nodes0, "%d Aufbauten, Knoten %d..%d" % [builds_60, nodes_min, nodes_max])
	check("Auswahl mit Pfeilen baut nichts neu (nur Umfaerben)", builds_keys == 1 and ws.menu_sel == sel0 and count_nodes(ws._menu_layer) == nodes0, "%d Aufbauten" % builds_keys)
	# Esc: kein Sprung
	var pos_before: Vector3 = w.player.position
	ws.menu_key(KEY_ESCAPE)
	whirl()
	check("Esc im Menue teleportiert nicht", not ws.menu_open and w.segments.cur == Vector2i(2, 0) and w.player.position.distance_to(pos_before) < 0.01 and ws.cooldown == 0.0, "")
	# Auswahl: Stein in (1,0)
	ws.start_jump()
	var i1 := -1
	for i in ws.bindings.size():
		if ws.bindings[i]["seg"] == Vector2i(1, 0):
			i1 = i
	while ws.menu_sel != i1:
		ws.menu_key(KEY_DOWN)
	ws.menu_key(KEY_ENTER)
	whirl()
	var b1: Dictionary = ws.bindings[i1]
	var want1 := Waystone.front_point(b1["pos"], int(b1["rot"]))
	var d1 := Vector2(w.player.position.x - want1.x, w.player.position.z - want1.z).length()
	print("METRIC Auswahl %s: jetzt in %s, %.2f m vom Zielpunkt" % [b1["name"], w.segments.cur_key(), d1])
	check("Auswahl springt zum gewaehlten Stein (1,0), 1,5 m davor (+-0,2 m)", w.segments.cur == Vector2i(1, 0) and d1 <= 0.2, "%.2f m" % d1)
	# Abklingzeit
	var r3 := ws.start_jump()
	var menu3 := ws.menu_open
	ws.advance(61.0)
	var r4 := ws.start_jump()
	print("METRIC Abklingzeit: sofort '%s' (Menue %s), nach 61 s '%s' (Menue %s)" % [r3, str(menu3), r4, str(ws.menu_open)])
	check("Abklingzeit 60 s gilt auch mit mehreren Zielen", r3.begins_with("Der Heimstein ruht noch") and not menu3 and r4 == "" and ws.menu_open, r3)
	ws.close_menu()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

static func count_nodes(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += count_nodes(k)
	return c

func whirl_idle() -> bool:
	return ws.whirl_t < 0.0
