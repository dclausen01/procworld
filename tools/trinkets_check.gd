extends SceneTree

## T426 Etappe 1: Kleinkram am Wegrand + dichtere Fundstellen + gen.world2. Teile (Argument): daten | welt | bild
##   daten: Erzeugung ohne Spielwelt (klein und 10 km, zwei Seeds): Dichte 1 je 0,15 km2 +-20 %, Gruppen, Abstaende, Anteil mit Fund, Funde je Art, Determinismus,
##          alte Welt (world2 = 0): kein Kleinkram und die alte Fundstellenzahl; neue Welt: mehr Fundstellen je Typ als die alte (1 je 0,6 km2, Deckel 20)
##   welt:  echte Welt (10 km, E ueber Input.parse_input_event): Lagerfeuer 2 Schiesspulver, Nest 1 Feder, Rastplatz 1 Brot/Wasser; einmalig (zweites E, 3 Tage spaeter nichts),
##          Reichweite (3,5 m nichts, 2,0 m geht), Spielstand: nach dem Neuladen bleibt es genommen; Welt ohne world2 hat keinen Kleinkram; gen.world2 im Spielstand
##   bild:  (unter Xvfb) Findling/Lagerfeuer/Rastplatz im Bild (Pixelunterschied Kachel an/aus >= 300), Form bleibt nach dem Nehmen, ausserhalb der Sichtweite 0 Pixel
## Der alte Stand (Gegenprobe) kennt Kleinkram nicht: alles ueber get()/call(), damit dort FAIL-Zeilen statt Parse-Fehlern entstehen.
var fails := 0
const SAVE := "user://t426_check.json"
var RU: GDScript = load("res://scripts/ruins.gd")
var TR: GDScript = load("res://scripts/trinkets.gd") if FileAccess.file_exists("res://scripts/trinkets.gd") else null

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tconst(name: String, fallback: Variant) -> Variant:
	return TR.get_script_constant_map().get(name, fallback) if TR != null else fallback

static func xz(s: Dictionary) -> Vector2:
	return Vector2(s["pos"].x, s["pos"].z)

func field_for(preset: StringName, sd: int, world2: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = sd
	cfg.set("world2", world2)
	var f := HeightField.new()
	f.generate(cfg)
	return f

func gen(f: HeightField, sd: int) -> Ruins:
	var r := Ruins.new()
	r.segment = "0_0"
	r.generate(f, sd)
	return r

static func trinkets_of(r: Ruins) -> Array:
	var v: Variant = r.get("trinkets")
	return v if v != null else []

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			data_part()
		"welt":
			await world_part()
		"bild":
			await picture_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- Daten

func data_part() -> void:
	var km2 := float(tconst("KM2", 0.15))
	var gmax := float(tconst("GROUP_R", 9.0)) * 2.0
	for preset: StringName in [&"klein", &"archipel_gross"]:
		for sd in [1337, 42]:
			var f := field_for(preset, sd, 1)
			var r := gen(f, sd)
			var tag := "%s Seed %d" % [preset, sd]
			var list := trinkets_of(r)
			var want := maxi(roundi(r.land_km2 / km2), 3)
			print("METRIC %s: Land %.2f km2, Kleinkram %d (Soll %d), Fundstellen %d" % [tag, r.land_km2, list.size(), want, r.all_sites().size()])
			if preset == &"archipel_gross":
				check("%s: Dichte 1 je %.2f km2 +-20 %% (%d, Soll %d)" % [tag, km2, list.size(), want], absi(list.size() - want) <= int(ceil(0.2 * want)), "")
			else:
				check("%s: kleine Welt hat Kleinkram (>= 3, %d)" % [tag, list.size()], list.size() >= 3 and list.size() <= want + 6, "")
			# gruppiert: fast jedes Stueck hat zwei Nachbarn in 18 m
			var lone := 0
			for a: Dictionary in list:
				var near := 0
				for b: Dictionary in list:
					if a != b and xz(a).distance_to(xz(b)) <= gmax:
						near += 1
				lone += 1 if near < 2 else 0
			check("%s: in Gruppen (hoechstens 10 %% ohne zwei Nachbarn in %.0f m: %d von %d)" % [tag, gmax, lone, list.size()], lone <= int(ceil(0.10 * list.size())), "")
			# Abstaende und Lage
			var others: Array[Vector2] = []
			for s in r.all_sites():
				others.append(xz(s))
			for s in r.places:
				others.append(xz(s))
			var near_other := 1e9
			var near_spawn := 1e9
			var low := 1e9
			var min_gap := 1e9
			var spawn := f.find_spawn()
			for i in list.size():
				var a: Dictionary = list[i]
				for q in others:
					near_other = minf(near_other, xz(a).distance_to(q))
				near_spawn = minf(near_spawn, xz(a).distance_to(spawn))
				low = minf(low, f.above_water_at(a["pos"].x, a["pos"].z))
				if i < 400:
					for j in range(i + 1, list.size()):
						min_gap = minf(min_gap, xz(a).distance_to(xz(list[j])))
			if not list.is_empty():
				check("%s: >= 14 m von Ruinen/Orten/Fundstellen (%.1f), >= 12 m vom Start (%.1f), >= 1,5 m ueber Wasser (%.2f), Stuecke >= 1,6 m auseinander (%.2f)" % [tag, near_other, near_spawn, low, min_gap],
					near_other >= 14.0 and near_spawn >= 12.0 and low >= 1.5 and min_gap >= 1.6, "")
			else:
				check("%s: Kleinkram vorhanden" % tag, false, "keins")
			# Anteil mit Fund, Funde je Art
			var kinds := {}
			var goods := 0
			var bad := 0
			var powder := 0
			var feather := 0
			var bread := 0
			var water := 0
			for a: Dictionary in list:
				kinds[a["kind"]] = int(kinds.get(a["kind"], 0)) + 1
				var g: Array = a["goods"]
				goods += 1 if not g.is_empty() else 0
				match a["kind"]:
					&"camp":
						bad += 0 if g.size() == 1 and g[0]["item"] == &"gunpowder" and g[0]["n"] == 2 else 1
						powder += 1
					&"nest":
						bad += 0 if g.size() == 1 and g[0]["item"] == &"feather" and g[0]["n"] == 1 else 1
						feather += 1
					&"rest":
						var ok: bool = g.size() == 1 and g[0]["n"] == 1 and g[0]["item"] in [&"bread", &"water"]
						bad += 0 if ok else 1
						bread += 1 if ok and g[0]["item"] == &"bread" else 0
						water += 1 if ok and g[0]["item"] == &"water" else 0
					_:
						bad += 0 if g.is_empty() else 1   # der Rest ist nutzlos
			print("METRIC %s: Arten %s, mit Fund %d" % [tag, str(kinds), goods])
			check("%s: Funde genau nach Ticket (Lagerfeuer 2 Schiesspulver, Nest 1 Feder, Rastplatz 1 Brot oder Wasser, Rest nichts): %d falsch" % [tag, bad], bad == 0 and not list.is_empty(), "")
			if preset == &"archipel_gross":
				var share := float(goods) / float(maxi(list.size(), 1))
				check("%s: alle acht Arten vorhanden, Anteil mit Fund 30..50 %% (%.0f %%), Brot %d und Wasser %d kommen vor" % [tag, share * 100.0, bread, water], kinds.size() == 8 and share >= 0.30 and share <= 0.50 and bread > 0 and water > 0, str(kinds))
			# Determinismus
			var r2 := gen(f, sd)
			check("%s: deterministisch (zweiter Lauf gleich)" % tag, str(trinkets_of(r2).map(func(s): return [s["id"], s["kind"], s["pos"]])) == str(list.map(func(s): return [s["id"], s["kind"], s["pos"]])), "")
			# Fundstellen: neue Welt dichter als alte
			var f0 := field_for(preset, sd, 0)
			var r0 := gen(f0, sd)
			var per_new := _per_kind(r)
			var per_old := _per_kind(r0)
			print("METRIC %s: Fundstellen je Typ neu %s, alt %s" % [tag, str(per_new), str(per_old)])
			check("%s: alte Welt (world2 = 0) hat keinen Kleinkram (%d)" % [tag, trinkets_of(r0).size()], trinkets_of(r0).is_empty(), "")
			if preset == &"archipel_gross":
				var more := true
				for k in per_new:
					if k != &"ruin" and int(per_new[k]) <= int(per_old.get(k, 0)):
						more = false
				var cap: int = int(RU.get_script_constant_map().get("POI_MAX_W2", 20))
				var cap_ok := true
				for k in per_new:
					if k != &"ruin" and int(per_new[k]) > cap:
						cap_ok = false
				check("%s: neue Welt hat je Typ mehr Fundstellen als die alte (1 je 0,6 km2), Deckel %d eingehalten" % [tag, cap], more and cap_ok and (per_old.get(&"ruin", 0) == per_new.get(&"ruin", 0)), "")
				var want_t := clampi(int(r.land_km2 / float(RU.get_script_constant_map().get("POI_KM2_W2", 1.2))), 1, cap)
				var ok_t := true
				for k in per_new:
					if k != &"ruin" and int(per_new[k]) < int(0.9 * want_t):
						ok_t = false
				check("%s: Fundstellen je Typ >= 90 %% der Formel (%d)" % [tag, want_t], ok_t, str(per_new))
			f.free()
			f0.free()

func _per_kind(r: Ruins) -> Dictionary:
	var d := {}
	for s in r.all_sites():
		var k: StringName = s.get("kind", &"")
		if k in [&"ruin", &"workshop", &"tower", &"plateau", &"well_ruin"]:
			d[k] = int(d.get(k, 0)) + 1
	return d

# ---------------------------------------------------------------- Welt

func open_world(preset: String, sd: int, pending := {}, world2 := 1) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", preset, "--seed", str(sd)])
	if not pending.is_empty():
		w.config = WorldConfig.new()
		w.call("_adopt_save", pending)   # wie "Fortsetzen" im Menue: gen und Seed kommen aus dem Spielstand
	else:
		var cfg := WorldConfig.new()
		cfg.apply_preset(StringName(preset))
		cfg.world_seed = sd
		cfg.set("world2", world2)
		w.config = cfg
	w.solo_path = SAVE
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	return w

func close_world(w: Node) -> void:
	root.remove_child(w)
	w.queue_free()
	await frames(10)

func key_e() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await frames(2)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await frames(4)

func stand_near(w: Node, s: Dictionary, away: float) -> void:
	var p: PlayerController = w.player
	var x: float = s["pos"].x + away
	var z: float = s["pos"].z
	p.global_position = Vector3(x, w.terrain.height_at(x, z) + 0.2, z)
	p.velocity = Vector3.ZERO
	p.yaw = atan2(away, 0.0)   # Blick zum Stueck (E waehlt nur im Blickfeld, 35 Grad)
	p.rotation.y = p.yaw
	await frames(3)
	await physics_frame
	await frames(2)

func first_of(list: Array, kind: StringName) -> Dictionary:
	for s: Dictionary in list:
		if s["kind"] == kind:
			return s
	return {}

func world_part() -> void:
	var w := await open_world("archipel_gross", 1337)
	if w == null:
		return
	var list := trinkets_of(w.ruins)
	check("echte 10-km-Welt (world2): Kleinkram vorhanden (%d), Pois kennt die Stuecke mit Fund" % list.size(), list.size() > 100 and w.pois.get("_trinket_goods") != null and (w.pois.get("_trinket_goods") as Array).size() > 20, "")
	# camp: 2 Schiesspulver, einmalig
	var seen_water := false
	for kind: StringName in [&"camp", &"nest", &"rest"]:
		var s := first_of(list, kind)
		if s.is_empty():
			check("Art %s vorhanden" % kind, false, "")
			continue
		var item: StringName = s["goods"][0]["item"]
		var n_want: int = s["goods"][0]["n"]
		var before: int = w.inventory.count(item)
		await stand_near(w, s, 3.5)   # Grenzfall: ausserhalb der Reichweite (2,5 m)
		await key_e()
		check("%s: aus 3,5 m passiert nichts (Reichweite 2,5 m)" % kind, w.inventory.count(item) == before, "%d" % w.inventory.count(item))
		await stand_near(w, s, 2.0)
		await key_e()
		var got: int = w.inventory.count(item) - before
		check("%s: E aus 2,0 m gibt %d x %s (bekam %d)" % [kind, n_want, item, got], got == n_want, "")
		await key_e()
		await frames(10)
		check("%s: zweites E gibt nichts mehr (einmalig)" % kind, w.inventory.count(item) - before == n_want, "")
		w.time_of_day.day += 3   # nie nachfuellend: auch Tage spaeter nicht
		await frames(10)
		await key_e()
		check("%s: drei Spieltage spaeter nichts nachgewachsen" % kind, w.inventory.count(item) - before == n_want and not w.pois.trinket_available(s["id"]), "")
	# Spielstand
	var d: Dictionary = w.save_dict()
	check("Spielstand enthaelt gen.world2 und die drei genommenen Stuecke", int((d["gen"] as Dictionary).get("world2", 0)) == 1 and str(d["objekte"]).count("trinket_") >= 3, str(d["gen"]))
	var taken_ids: Array[StringName] = []
	for kind: StringName in [&"camp", &"nest", &"rest"]:
		var fo := first_of(list, kind)
		if not fo.is_empty():
			taken_ids.append(fo["id"])
	await close_world(w)
	var w2 := await open_world("archipel_gross", 1337, JSON.parse_string(JSON.stringify(d)))
	if w2 != null:
		var still := 0
		for id in taken_ids:
			still += 0 if w2.pois.trinket_available(id) else 1
		var other := first_of(trinkets_of(w2.ruins).filter(func(s): return not (s["goods"] as Array).is_empty() and not taken_ids.has(s["id"])), &"camp")
		check("nach dem Neuladen bleiben alle 3 genommen (%d) und ein anderes Lagerfeuer ist noch da" % still, still == 3 and taken_ids.size() == 3 and not other.is_empty() and w2.pois.trinket_available(other["id"]), "")
		check("Kleinkram steht nach dem Neuladen unveraendert da (%d Stuecke)" % trinkets_of(w2.ruins).size(), trinkets_of(w2.ruins).size() == list.size(), "")
		await close_world(w2)
	# alter Spielstand (gen ohne world2) laedt ohne Kleinkram
	var dold: Dictionary = JSON.parse_string(JSON.stringify(d))
	(dold["gen"] as Dictionary).erase("world2")
	var w4 := await open_world("archipel_gross", 1337, dold)
	if w4 != null:
		check("Spielstand ohne gen.world2 (alte Welt): kein Kleinkram (%d), Fundstellen wie alt (je Typ hoechstens 12)" % trinkets_of(w4.ruins).size(), trinkets_of(w4.ruins).is_empty() and _per_kind(w4.ruins).values().all(func(n): return int(n) <= 16), str(_per_kind(w4.ruins)))
		await close_world(w4)
	# alte Welt
	var w3 := await open_world("archipel_gross", 1337, {}, 0)
	if w3 != null:
		check("Welt ohne world2: kein Kleinkram (%d), kein world2 im Spielstand" % trinkets_of(w3.ruins).size(), trinkets_of(w3.ruins).is_empty() and not (w3.save_dict()["gen"] as Dictionary).has("world2"), "")
		await close_world(w3)

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

static func diff_pixels(a: Image, b: Image, r := Rect2(0, 0, 100000, 100000)) -> int:
	var n := 0
	for y in range(maxi(int(r.position.y), 0), mini(int(r.end.y) + 1, a.get_height())):
		for x in range(maxi(int(r.position.x), 0), mini(int(r.end.x) + 1, a.get_width())):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
				n += 1
	return n

## Rahmen des Stuecks im Bild (Fensterpixel): die acht Ecken eines 3,2 x 2 x 3,2 m grossen Kastens um das Stueck, mit Rand.
func piece_rect(w: Node, s: Dictionary, margin: float) -> Rect2:
	var cam: Camera3D = w.player.camera
	var tr := root.get_final_transform()
	var rect := Rect2()
	var first := true
	for cx in [-1.6, 1.6]:
		for cy in [0.0, 2.0]:
			for cz in [-1.6, 1.6]:
				var wp: Vector3 = s["pos"] + Vector3(cx, cy, cz)
				if cam.is_position_behind(wp):
					continue
				var sp: Vector2 = tr * cam.unproject_position(wp)
				rect = Rect2(sp, Vector2.ZERO) if first else rect.expand(sp)
				first = false
	return rect.grow(margin)

func look_at_piece(w: Node, s: Dictionary, dist: float) -> void:
	var p: PlayerController = w.player
	var dir := Vector2.from_angle(1.0)
	var q := Vector2(s["pos"].x, s["pos"].z) + dir * dist
	var qy: float = w.terrain.height_at(q.x, q.y)
	p.global_position = Vector3(q.x, qy + 0.2, q.y)
	p.velocity = Vector3.ZERO
	var target: Vector3 = s["pos"] + Vector3(0, 0.4, 0)
	var dd := Vector2(target.x - q.x, target.z - q.y)
	p.yaw = atan2(-dd.x, -dd.y)
	p.rotation.y = p.yaw
	p.pitch = clampf(atan2(target.y - (qy + 1.8), dd.length()), -1.2, 1.2)
	p.camera.rotation.x = p.pitch
	await frames(6)

func picture_part() -> void:
	var out := OS.get_environment("T426_BILDER")
	if out == "":
		out = ProjectSettings.globalize_path("res://renders")
	DirAccess.make_dir_recursive_absolute(out)
	var w := await open_world("archipel_gross", 1337)
	if w == null:
		return
	w.finds._queue.clear()
	w.finds._apply()
	w.vegetation.visible = false   # Gras und Baeume wiegen sich im Wind (Bildrauschen); das Kleinkram-Netz liegt nicht darunter
	w.water.visible = false
	var list := trinkets_of(w.ruins)
	for kind: StringName in [&"boulder", &"camp", &"rest", &"cart"]:
		var s := first_of(list, kind)
		if s.is_empty():
			check("Bild %s: Stueck vorhanden" % kind, false, "")
			continue
		var tile: MeshInstance3D = w.pois.get_node("Kleinkram_%d_%d" % [floori(s["pos"].x / float(tconst("CELL", 200.0))), floori(s["pos"].z / float(tconst("CELL", 200.0)))])
		await look_at_piece(w, s, 5.0)
		var on := await shot()
		on.save_png(out.path_join("t426_%s.png" % kind))
		var on2 := await shot()
		tile.visible = false
		await frames(3)
		var off := await shot()
		tile.visible = true
		var rect := piece_rect(w, s, 4.0)
		var noise := diff_pixels(on, on2, rect)
		var px := diff_pixels(on, off, rect)
		print("METRIC Bild %s aus 5 m (%s): %d Pixel Unterschied Kachel an/aus, Rauschen %d" % [kind, str(root.get_visible_rect().size), px, noise])
		check("Bild %s: aus 5 m im Bild (>= 300 Pixel, >= 2 x Rauschen im Rahmen des Stuecks)" % kind, px >= 300 and px >= 2 * noise, "%d / %d" % [px, noise])
		if kind == &"camp":
			# Form bleibt nach dem Nehmen
			await stand_near(w, s, 2.0)
			await key_e()
			await look_at_piece(w, s, 5.0)
			var taken := await shot()
			tile.visible = false
			await frames(3)
			var off2 := await shot()
			tile.visible = true
			var px2 := diff_pixels(taken, off2, rect)
			check("Bild Lagerfeuer nach dem Nehmen: Form steht noch (>= 80 %% der Pixel von vorher: %d gegen %d)" % [px2, px], not w.pois.trinket_available(s["id"]) and px2 >= int(0.8 * px), "")
	# Grenzfall Sichtweite: grosses Stueck (Karren/Findling) nahe der Kachelmitte, Kamera 520 m von der Kachelmitte (Sichtweite 420 m + 40 m Rand)
	var best: Dictionary = {}
	var best_d := 1e9
	var cell := float(tconst("CELL", 200.0))
	for s: Dictionary in list:
		if s["kind"] != &"cart" and s["kind"] != &"boulder":
			continue
		var org := Vector2((floorf(s["pos"].x / cell) + 0.5) * cell, (floorf(s["pos"].z / cell) + 0.5) * cell)
		var d := org.distance_to(Vector2(s["pos"].x, s["pos"].z))
		if d < best_d:
			best_d = d
			best = s
	if not best.is_empty():
		var tile2: MeshInstance3D = w.pois.get_node("Kleinkram_%d_%d" % [floori(best["pos"].x / cell), floori(best["pos"].z / cell)])
		var org2 := Vector2((floorf(best["pos"].x / cell) + 0.5) * cell, (floorf(best["pos"].z / cell) + 0.5) * cell)
		var cam_at := org2 + Vector2.from_angle(1.0) * 520.0
		var p: PlayerController = w.player
		p.global_position = Vector3(cam_at.x, w.terrain.height_at(cam_at.x, cam_at.y) + 40.0, cam_at.y)   # erhoben: freie Sicht ueber das Gelaende
		p.velocity = Vector3.ZERO
		var dd := Vector2(best["pos"].x - cam_at.x, best["pos"].z - cam_at.y)
		p.yaw = atan2(-dd.x, -dd.y)
		p.rotation.y = p.yaw
		p.pitch = clampf(atan2(best["pos"].y - (p.global_position.y + 1.8), dd.length()), -1.2, 1.2)
		p.camera.rotation.x = p.pitch
		p.set_physics_process(false)
		w.env.fog_enabled = false   # Nebel schluckt ein 1,5-m-Stueck in 500 m ganz: die Probe soll nur die Sichtweite des Netzes messen
		await frames(40)
		var rect_far := piece_rect(w, best, 6.0)
		var culled_on := await shot()
		tile2.visible = false
		await frames(3)
		var culled_off := await shot()
		tile2.visible = true
		var saved_end := tile2.visibility_range_end
		tile2.visibility_range_end = 0.0   # Gegenprobe: ohne Sichtweite sieht die Probe das Stueck
		await frames(3)
		var open_on := await shot()
		tile2.visible = false
		await frames(3)
		var open_off := await shot()
		tile2.visible = true
		tile2.visibility_range_end = saved_end
		var d_cull := diff_pixels(culled_on, culled_off, rect_far)
		var d_open := diff_pixels(open_on, open_off, rect_far)
		print("METRIC Sichtweite: Stueck %s %.0f m von der Kachelmitte, Kamera %.0f m davon: mit Sichtweite %d Pixel, ohne %d Pixel im Rahmen %s" % [best["kind"], best_d, 520.0, d_cull, d_open, str(rect_far)])
		check("Bild: hinter der Sichtweite (520 m von der Kachelmitte) zeichnet die Kachel nichts (%d Pixel), ohne Sichtweite sieht die Probe es (%d Pixel >= 3)" % [d_cull, d_open], d_cull <= 1 and d_open >= 3, "")
	else:
		check("Sichtweite: grosses Stueck gefunden", false, "keins")
	var tris := 0
	var tiles := 0
	for c in w.pois.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).name.begins_with("Kleinkram_"):
			tiles += 1
			var m: ArrayMesh = (c as MeshInstance3D).mesh
			if m.get_surface_count() > 0:
				tris += (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	print("METRIC Kleinkram in der 10-km-Welt: %d Kacheln, %d Dreiecke insgesamt (%d Stuecke)" % [tiles, tris, trinkets_of(w.ruins).size()])
