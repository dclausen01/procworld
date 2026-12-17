extends SceneTree

## T320: ortsgebundene Ressourcen je Inseltyp, Freischaltart "material". Aufruf ueber tools/island_resource_check.sh. Teile (Argument):
##   daten: Fundstellen je Inseltyp (4 Seeds), Bambus nur Tropen, Erzadern Fels x3, Freischaltung und Merkliste (rein)
##   welt:  echte Welt (klein, Seed 1337), Inselwechsel, Ernte ueber die Taste E, Nachwachsen 1,9 / 2,0 Spieltage, Winter-Grenzfall (Eis statt
##          Frostkristall), Schwefel x3
##   bau:   Torf im Schmelzofen, Bambus, Bambusboden gesperrt/frei, Floss fahren, Spielstand
##   bild:  Fundstellen und abgeerntete Reste im gerenderten Bild (Pixel mit/ohne)
##   bild2: Floss, Bambusboden, Bambuszaun im Bild
## Zugriffe auf Neues sind untypisiert, damit der alte Stand rot durchlaeuft statt nicht zu laden.

var fails := 0
var w: Node
var IG: GDScript = load("res://scripts/island_goods.gd") if FileAccess.file_exists("res://scripts/island_goods.gd") else null
const SAVE := "user://t320_check.json"
const SEEDS := [1337, 7, 99, 4242]
const ITEMS := {&"nord": &"frost_crystal", &"moor": &"peat", &"vulkan": &"obsidian"}

func mark(t: String) -> void:
	print("INFO ", Time.get_ticks_msec() / 1000, " s: ", t)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _initialize() -> void:
	ToolGuard.watch(self, 800.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			data_part()
		"welt":
			await world_part()
		"bau":
			await build_part()
		"bild":
			await picture_part()
		"bild2":
			await build_picture_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	if w != null and is_instance_valid(w) and w.segments.switches >= 2:
		# Nach zwei Inselwechseln kehrt quit() kopflos nicht zurueck (auch ohne diese Pruefung, Stand 2993): Prozess selbst beenden.
		OS.kill(OS.get_process_id())
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- Daten

func seg_of(seed_v: int, type: StringName) -> Vector2i:
	var types := IslandTypes.all_types(seed_v)
	for k: String in types:
		if types[k] == type:
			var p := k.split("_")
			return Vector2i(int(p[0]), int(p[1]))
	return Vector2i(99, 99)

func field_for(seed_v: int, type: StringName) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"klein")
	var ij := seg_of(seed_v, type)
	cfg.world_seed = Segments.segment_seed(seed_v, ij.x, ij.y)
	cfg.island_type = type
	var f := HeightField.new()
	f.generate(cfg)
	return f

## Unabhaengige Nachpruefung einer Stelle (nicht ueber IslandGoods.eligible).
func place_ok(f: HeightField, type: StringName, p: Vector3) -> bool:
	if f.height_at(p.x, p.z) <= f.water_surface_at(p.x, p.z):
		return false
	match type:
		&"nord":
			return p.y >= 80.0
		&"vulkan":
			return p.y >= 130.0
		&"moor":   # Binnensee in hoechstens 6 m: irgendein Punkt dort liegt unter einem See-Spiegel
			for dx in range(-6, 7):
				for dz in range(-6, 7):
					var x := p.x + dx
					var z := p.z + dz
					if Vector2(dx, dz).length() <= 6.0 and f.lake_id_at(x, z) >= 0 and f.standing_water_at(x, z) > f.height_at(x, z) and p.y - f.standing_water_at(x, z) <= 1.3:
						return true
	return false

func data_part() -> void:
	if IG == null:
		check("Fundstellen-Klasse vorhanden (scripts/island_goods.gd)", false, "fehlt (alter Stand)")
	var cave_small := 0
	var cave_rich := 0
	for sd in SEEDS:
		for type: StringName in ITEMS:
			var f := field_for(sd, type)
			var sites: Array = IG.call("all_sites", f, type) if IG != null else []
			var bad := sites.filter(func(s): return not place_ok(f, type, s["pos"])).size()
			check("Seed %d %s: >= 10 Fundstellen %s, alle am richtigen Ort" % [sd, type, ITEMS[type]], sites.size() >= 10 and bad == 0, "%d Stellen, %d falsch" % [sites.size(), bad])
		# Erzadern: dieselbe Insel einmal als Fels, einmal als Mischwald
		var f := field_for(sd, &"fels")
		for c: Dictionary in Caves.derive(f):
			cave_rich += (c["veins"] as Array).size()
		f.config.island_type = &"mischwald"
		for c: Dictionary in Caves.derive(f):
			cave_small += (c["veins"] as Array).size()
	check("Felsinsel: 3x so viele Erzadern wie dieselbe Insel als Mischwald (4 Seeds, +-10 %)", cave_small >= 12 and absf(float(cave_rich) / maxf(cave_small, 1) - 3.0) <= 0.3, "%d statt %d" % [cave_rich, cave_small])
	# Andere Inseltypen: keine Stelle, auch auf hohem Fels
	var f := field_for(1337, &"nord")
	for type: StringName in [&"heimat", &"tropen", &"mischwald", &"fels"]:
		var n: int = (IG.call("all_sites", f, type) as Array).size() if IG != null else -1
		check("%s: 0 Fundstellen (Gelaende der Nordinsel als %s)" % [type, type], n == 0, "%d" % n)
	var bamboo_types: Array = TreeSpecies.MIX.keys().filter(func(t): return TreeSpecies.has_species(t, TreeSpecies.BAMBUS))
	check("Bambus waechst nur auf der Tropeninsel", bamboo_types == [&"tropen"], str(bamboo_types))
	# Freischaltung
	var r: Dictionary = Recipes.find(&"bamboofloor")
	check("Rezepte Bambusboden, Bambuszaun, Floss mit Freischaltart material", [&"bamboofloor", &"bamboofence", &"raft"].all(func(id): return (Recipes.find(id).get("unlock", {}) as Dictionary).get("art", &"") == &"material"))
	if not r.is_empty():
		var inv := Inventory.new()
		var lock := Unlocks.check(r, {"materials": inv.call("known")})
		check("Ohne Bambus gesperrt: 'Material fehlt: Bambus'", not lock["ok"] and lock["reason"] == "Material fehlt: Bambus", str(lock))
		inv.add(&"bamboo", 1)
		inv.items[&"bamboo"] = 0
		check("Nach 1 Bambus frei und bleibt frei, wenn er verbaut ist", Unlocks.check(r, {"materials": inv.call("known")})["ok"], str(inv.call("known")))
		var other := Inventory.new()
		check("Je Spieler: ein zweites Inventar ohne Bambus bleibt gesperrt", not Unlocks.check(r, {"materials": other.call("known")})["ok"])

# ---------------------------------------------------------------- Welt

func open_world(pending := {}) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.pending_save = pending
	w.solo_path = SAVE
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	calm()
	return true

func calm() -> void:
	w.segments.process_mode = Node.PROCESS_MODE_DISABLED   # kein Vorbau im Hintergrund: die Spruenge ueber die Insel loesten ihn aus, die Wechsel macht die Pruefung selbst
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	if w.creatures != null:
		w.creatures.process_mode = Node.PROCESS_MODE_DISABLED

func close_world() -> void:
	root.remove_child(w)
	w.queue_free()
	await frames(10)

func go(type: StringName) -> void:
	var ij := seg_of(1337, type)
	if w.segments.cur != ij:
		w.segments.force_switch(ij)
	await frames(20)
	calm()

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key) -> void:
	key(k, true)
	await frames(2)
	key(k, false)
	await frames(4)

func inv(m: StringName) -> int:
	return w.inventory.count(m)

func set_days(d: float) -> void:
	w.time_of_day.day = int(floor(d))
	w.time_of_day.hour = 24.0 * (d - floor(d))

func days() -> float:
	return w.time_of_day.day + w.time_of_day.hour / 24.0

func look_at_point(t: Vector3) -> void:
	var d: Vector3 = t - (w.player.position + Vector3(0, 1.6, 0))
	w.player.yaw = atan2(-d.x, -d.z)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	w.player.camera.rotation.x = w.player.pitch

## Vor eine Stelle stellen (1,3 m), auf der der Vermittler wirklich "inselgut" anbietet; {} wenn keine.
func stand_by_site(min_i := 0) -> Dictionary:
	var sites: Array = IG.call("all_sites", w.terrain, w.terrain.config.island_type, w.segments.cur_key())
	var tried := 0
	for s: Dictionary in sites:
		if tried >= 40:
			break
		tried += 1
		if tried <= min_i:
			continue
		var p: Vector3 = s["pos"]
		for k in 8:
			var q := p + Vector3(cos(k * TAU / 8.0), 0, sin(k * TAU / 8.0)) * 1.3
			if absf(w.terrain.height_at(q.x, q.z) - p.y) > 0.9:
				continue
			w.player.place_at(q.x, q.z)
			look_at_point(p + Vector3(0, 0.3, 0))
			w.isle_goods.update(w.player.position, true)
			await frames(20)   # Physik weiterlaufen lassen: der Spieler steht wirklich dort
			if str(w.interact.winner.get("target", "")) == "inselgut" + str(s["key"]):
				return s
	return {}

func harvest_on(type: StringName, label: String) -> void:
	var item: StringName = ITEMS[type]
	await go(type)
	if w.get("isle_goods") == null or IG == null:
		check("%s: %s ernten" % [type, label], false, "keine Fundstellen (alter Stand)")
		return
	var s := await stand_by_site()
	if s.is_empty():
		check("%s: an einer Fundstelle bietet E die Ernte an" % type, false, "keine erreichbare Stelle")
		return
	var t0 := days()
	var before := inv(item)
	check("%s: Angebot nennt %s" % [type, label], str(w.interact.winner.get("text", "")).begins_with(label), str(w.interact.winner.get("text", "")))
	await tap(KEY_E)
	await frames(30)
	check("%s: E gibt genau 1 %s" % [type, label], inv(item) == before + 1, "%d -> %d" % [before, inv(item)])
	await tap(KEY_E)
	check("%s: zweites E an derselben Stelle gibt nichts" % type, inv(item) == before + 1 and not w.isle_goods.is_ripe(s["key"]), "%d" % inv(item))
	set_days(t0 + 1.9)
	await frames(40)
	await tap(KEY_E)
	check("%s: nach 1,9 Spieltagen noch nicht da" % type, not w.isle_goods.is_ripe(s["key"]) and inv(item) == before + 1, "%d" % inv(item))
	set_days(t0 + 2.001)
	await frames(40)
	await tap(KEY_E)
	check("%s: nach 2,0 Spieltagen wieder da und erntbar" % type, inv(item) == before + 2, "%d" % inv(item))
	set_days(t0)
	w.time_of_day.hour = 12.0

func sulfur_share() -> float:
	var g: Gathering = w.gathering
	var n := 0
	var s := 0
	# Wurf ueber viele Schluessel auf dieser Insel (mineral_for auf echten Steinknoten, plus Schluessel-Variation)
	var id := g.kinds.find(&"stone")
	if id < 0:
		return -1.0
	var keep: int = g.keys[id]
	for k in 20000:
		g.keys[id] = k * 7919 + 13
		s += int(g.mineral_for(id) == &"sulfur")
		n += 1
	g.keys[id] = keep
	return float(s) / n

func world_part() -> void:
	if not await open_world():
		return
	await frames(10)
	for pair in [[&"nord", "Frostkristall"], [&"moor", "Torf"], [&"vulkan", "Obsidian"]]:
		mark("ernte %s" % pair[0])
		await harvest_on(pair[0], pair[1])
	mark("schwefel")
	await go(&"vulkan")
	var sv := sulfur_share()
	await go(&"nord")
	var sn := sulfur_share()
	check("Schwefel auf dem Vulkan 3x (6 % -> 18 %)", absf(sv - 0.18) <= 0.012 and absf(sn - 0.06) <= 0.008, "Vulkan %.3f, Nord %.3f" % [sv, sn])
	mark("winter")
	# Winter in der Heimat: Fels ueber 80 m gibt Eiskristall, nie Frostkristall
	await go(&"heimat")
	var g: Gathering = w.gathering
	var winter := 0.0
	for d in range(0, 13):
		if Seasons.index(Seasons.season_day(d * 24.0)) == 3:
			winter = d * 24.0
			break
	g.season_day = Seasons.season_day(winter)
	var high := 0
	var ice0 := inv(&"ice")
	var frost0 := inv(&"frost_crystal")
	var hi := PackedInt32Array()
	for x in range(-500, 501, 40):
		for z in range(-500, 501, 40):
			if w.terrain.height_at(x, z) >= 90.0 and hi.size() < 40:
				w.player.place_at(x, z)
				w.vegetation.update_tiles(w.player.position, true)
				for id in g.kinds.size():
					if g.kinds[id] == &"stone" and g.positions[id].y >= 80.0 and g.is_ready(id) and hi.size() < 40:
						w.inventory.items[&"stone"] = 0
						if g.harvest_id(id) == id:
							hi.append(id)
	high = hi.size()
	g.season_day = Seasons.season_day(winter)
	check("Grenzfall Heimat im Winter: Felsen ueber 80 m geben Eiskristall, 0 Frostkristall", high >= 10 and inv(&"ice") - ice0 >= high - 1 and inv(&"frost_crystal") == frost0, "%d Felsen, Eis +%d, Frostkristall +%d" % [high, inv(&"ice") - ice0, inv(&"frost_crystal") - frost0])
	mark("fertig")   # die Welt bleibt stehen: quit() raeumt sie mit ab

## Zweiter Weltteil (eigener Lauf, sonst ueber 10 min): Torf im Ofen, Bambus, Freischaltung, Floss, Spielstand.
func build_part() -> void:
	if not await open_world():
		return
	await frames(10)
	await smelter_part()
	await bamboo_part()
	await close_world()

var floor_spot := Vector3.ZERO

func try_place(id: StringName) -> int:
	var c: Vector3 = w.player.position
	for r in range(4, 120, 4):
		for k in 16:
			var q := Vector2.from_angle(TAU * k / 16.0) * float(r)
			var pt := Vector3(c.x + q.x, 0, c.z + q.y)
			pt.y = w.terrain.height_at(pt.x, pt.z)
			if pt.y <= w.terrain.water_level + 0.6:
				continue
			if absf(w.terrain.height_at(pt.x, pt.z + 1.7) - pt.y) > 0.35 or absf(w.terrain.height_at(pt.x + 1.5, pt.z) - pt.y) > 0.5:
				continue   # ebener Platz: der Spieler steht 1,7 m davor auf gleicher Hoehe
			var uid: int = w.builder.place(id, pt, 0)
			if uid > 0:
				floor_spot = pt
				return uid
			if not w.builder.message.begins_with("Platz") and not w.builder.message.contains("Fluss"):
				return -1
	return -1

func bamboo_part() -> void:
	await go(&"tropen")
	var g: Gathering = w.gathering
	w.inventory.items = {&"wood": 40, &"stone": 40, &"fiber": 40}
	w.inventory.set("seen", {})
	var sp: Vector2 = w.terrain.find_spawn()   # nach dem Inselwechsel steht der Spieler sonst im Meer
	w.player.place_at(sp.x, sp.y)
	await frames(10)
	var p0: Vector3 = w.player.position
	var locked := try_place(&"bamboofloor")
	check("Bambusboden vor dem ersten Bambus gesperrt ('Material fehlt: Bambus')", locked <= 0 and w.builder.message == "Material fehlt: Bambus", "uid %d '%s'" % [locked, w.builder.message])
	# Bambus schneiden ueber den echten Weg: Axt in der Hand, davor stellen, E halten
	w.inventory.add(&"axe", 1)
	w.hand.select(&"axe")
	var got := -1
	var tried := 0
	var seen_tiles := 0
	for x in range(-500, 501, 50):
		for z in range(-500, 501, 50):
			if got >= 0 or w.terrain.height_at(x, z) < w.terrain.water_level + 1.0 or seen_tiles > 60:
				continue
			seen_tiles += 1
			w.player.place_at(x, z)
			w.vegetation.update_tiles(w.player.position, true)
			await frames(2)
			for id in g.kinds.size():
				if got >= 0 or tried >= 25 or g.kinds[id] != &"wood" or w.vegetation.species_of(g.indices[id]) != TreeSpecies.BAMBUS or not g.is_ready(id):
					continue
				var t: Vector3 = g.positions[id]
				if t.y < w.terrain.water_level + 0.3 or Vector2(t.x - x, t.z - z).length() > 80.0:
					continue
				tried += 1
				w.player.place_at(t.x + 1.6, t.z)
				look_at_point(t + Vector3(0, 1.2, 0))
				await frames(10)
				if w.interact.winner.is_empty() or not str(w.interact.winner.get("target", "")).begins_with("h"):
					pass
				var b0 := inv(&"bamboo")
				key(KEY_E, true)
				for i in 240:
					await process_frame
					if inv(&"bamboo") > b0:
						break
				key(KEY_E, false)
				await frames(4)
				if inv(&"bamboo") > b0 and not g.is_ready(id):
					got = id
	check("Bambus mit E geschnitten (3 je Horst)", got >= 0 and inv(&"bamboo") == 3, "Knoten %d, Bambus %d, %d Versuche" % [got, inv(&"bamboo"), tried])
	if got >= 0:
		g.advance(1.9 * 3600.0)
		var early := g.is_ready(got)
		g.advance(0.1 * 3600.0 + 1.0)
		check("Bambus waechst nach 2,0 Spieltagen nach, nach 1,9 nicht", not early and g.is_ready(got), "1,9: %s, 2,0: %s" % [early, g.is_ready(got)])
	w.inventory.items[&"bamboo"] = 4
	w.player.place_at(p0.x, p0.z)
	await frames(10)
	var uid := try_place(&"bamboofloor")
	check("Nach dem ersten Bambus: Bambusboden baubar, 4 Bambus verbraucht", uid > 0 and inv(&"bamboo") == 0, "uid %d, Bambus %d, '%s'" % [uid, inv(&"bamboo"), w.builder.message])
	var again := try_place(&"bamboofloor")
	check("Bambus verbaut: Rezept bleibt frei (Grund ist das Material, nicht die Sperre)", again <= 0 and w.builder.message.begins_with("Fehlt: Bambus"), w.builder.message)
	await raft_part()
	# Spielstand: Merkliste, Fundstellen, Floss
	w.inventory.items[&"bamboo"] = 0
	var d: Dictionary = JSON.parse_string(JSON.stringify(w.save_dict()))
	check("Spielstand: Merkliste enthaelt Bambus, obwohl keiner mehr im Gepaeck ist", (d.get("materials", []) as Array).has("bamboo") and int((d["inventory"] as Dictionary).get("bamboo", 0)) == 0, str(d.get("materials", "fehlt")))
	var other := Inventory.new()
	var rest := Savegame.apply(d, w.player, w.time_of_day, other, w.builder, w.gathering)
	check("Spielstand laden: Bambusboden bleibt frei", rest == "" and (other.get("seen") as Dictionary).has(&"bamboo") if other.get("seen") != null else false, rest)

func raft_part() -> void:
	var p: Node = w.player
	var boats: Node = w.boats
	# Uferpunkt am Meer mit tiefem Wasser nach Westen/Osten
	var spot := Vector3.ZERO
	var aim := Vector3.ZERO
	var dir := Vector3.ZERO
	for k in 72:
		var v := Vector3(cos(k * TAU / 72.0), 0, sin(k * TAU / 72.0))
		for r in range(80, 540, 4):
			var q: Vector3 = v * float(r)
			if boats.depth_at(q.x, q.z) > 1.0:
				var land: Vector3 = q - v * 5.0
				if w.terrain.height_at(land.x, land.z) > w.terrain.water_level - 0.4 and boats.depth_at((q + v * 40.0).x, (q + v * 40.0).z) > 1.0:
					spot = land
					aim = q
					dir = v
				break
		if spot != Vector3.ZERO:
			break
	p.place_at(spot.x, spot.z)
	await frames(5)
	w.inventory.items = {&"bamboo": 10, &"fiber": 4, &"wood": 30}
	var uid: int = w.builder.place(&"raft", aim, 0)
	check("Floss am Ufer baubar (10 Bambus + 4 Faser)", uid > 0 and inv(&"bamboo") == 0 and inv(&"fiber") == 0 and boats.get("rafts") != null and boats.rafts.has(uid), "uid %d '%s'" % [uid, w.builder.message])
	if uid <= 0 or boats.get("rafts") == null:
		return
	var b: Dictionary = boats.by_uid(uid)
	look_at_point(b["pos"])
	p.position = Vector3(b["pos"].x - dir.x * 2.0, b["pos"].y, b["pos"].z - dir.z * 2.0)
	await frames(3)
	await tap(KEY_E)
	check("Floss mit E bestiegen", p.riding == uid, "riding %d" % p.riding)
	p.yaw = atan2(-dir.x, -dir.z)
	p.rotation.y = p.yaw
	var v_raft := await row_speed(uid)
	boats.rafts.erase(uid)
	var v_boat := await row_speed(uid)
	boats.rafts[uid] = true
	check("Floss faehrt 3,5 m/s, Ruderboot 5,0 m/s (W gehalten)", absf(v_raft - 3.5) <= 0.35 and absf(v_boat - 5.0) <= 0.5, "Floss %.2f, Boot %.2f" % [v_raft, v_boat])
	await tap(KEY_E)

## Strecke je Sekunde Spielzeit bei gehaltenem W (Physikschritte zaehlen).
func row_speed(uid: int) -> float:
	var boats: Node = w.boats
	key(KEY_W, true)
	for i in 10:
		await physics_frame
	var a: Vector3 = boats.by_uid(uid)["pos"]
	for i in 60:
		await physics_frame
	var b: Vector3 = boats.by_uid(uid)["pos"]
	key(KEY_W, false)
	await frames(3)
	return Vector2(a.x - b.x, a.z - b.z).length() / (60.0 / Engine.physics_ticks_per_second)

func smelter_part() -> void:
	await go(&"heimat")
	var b: Node = w.builder
	var farm: Node = w.get_node("Farm")
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	var p0: Vector2 = w.terrain.find_spawn()
	w.player.place_at(p0.x, p0.y)
	await frames(3)
	var bench := try_place(&"workbench")
	w.player.position = floor_spot + Vector3(0, 0.3, 1.5)
	await frames(3)
	var uid := try_place(&"smelter")
	if uid <= 0:
		check("Schmelzofen fuer die Torf-Pruefung gesetzt", false, "Werkbank %d '%s'" % [bench, b.message])
		return
	var at: Vector3 = b.piece_by_uid(uid)["pos"]
	w.player.position = at + Vector3(0, 0.1, 1.7)
	look_at_point(at + Vector3(0, 0.5, 0))
	await frames(10)
	w.inventory.items = {&"iron_ore": 9, &"peat": 2}
	await tap(KEY_E)
	var pc: Dictionary = b.piece_by_uid(uid)
	check("Torf heizt ohne Holz: 9 Erz + 2 Torf -> 3 Schuebe, 1 halber Torf bleibt im Ofen", int(pc.get("in", 0)) == 3 and inv(&"iron_ore") == 0 and inv(&"peat") == 0 and int(pc.get("heat", 0)) == 1, "in %d, heat %d, Erz %d, Torf %d" % [int(pc.get("in", 0)), int(pc.get("heat", 0)), inv(&"iron_ore"), inv(&"peat")])
	w.inventory.items = {&"iron_ore": 6}
	await tap(KEY_E)
	check("Restwaerme reicht fuer genau 1 weiteren Schub ohne Brennstoff", int(pc.get("in", 0)) == 4 and inv(&"iron_ore") == 3 and int(pc.get("heat", 0)) == 0, "in %d, Erz %d" % [int(pc.get("in", 0)), inv(&"iron_ore")])
	w.inventory.items = {}
	farm.on_taken(pc)
	check("Abbauen gibt Erz und Torf zurueck, kein Holz aus Torf", inv(&"iron_ore") == 12 and inv(&"wood") == 0 and inv(&"peat") == 2, "Erz %d, Holz %d, Torf %d" % [inv(&"iron_ore"), inv(&"wood"), inv(&"peat")])

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff_px(a: Image, c: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

## Standpunkt 3,5 m neben p auf gleicher Hoehe oder darueber, mit freier Sichtlinie ueber das Gelaende; Vector3.INF wenn keiner.
func view_point(p: Vector3) -> Vector3:
	for k in 12:
		var q := p + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * 3.5
		q.y = w.terrain.height_at(q.x, q.z)
		if q.y < p.y - 1.5 or q.y > p.y + 2.2 or q.y <= w.terrain.water_surface_at(q.x, q.z):
			continue
		var eye := q + Vector3(0, 1.6, 0)
		var clear := true
		for i in range(1, 10):
			var m := eye.lerp(p + Vector3(0, 0.4, 0), i / 10.0)
			if w.terrain.height_at(m.x, m.z) > m.y:
				clear = false
		if clear:
			return q
	return Vector3.INF

## Fenster um die Bildschirmlage eines Weltpunkts (Canvas -> Fensterpixel).
func rect_at(p: Vector3, half: Vector2) -> Rect2i:
	var cam: Camera3D = root.get_camera_3d()
	var s: Vector2 = root.get_final_transform() * cam.unproject_position(p)
	return Rect2i(Vector2i(s - half), Vector2i(half * 2.0)).intersection(Rect2i(0, 0, root.size.x, root.size.y))

## Pixel, die der Knoten im Ausschnitt ausmacht (mit/ohne); Rauschen (zwei Bilder ohne Aenderung) wird mitgemessen.
func pixels_of(node: Node3D, r: Rect2i) -> Array:
	Engine.time_scale = 0.0   # Wasser, Gras und Wolken stehen: nur der Knoten aendert das Bild
	await frames(2)
	var a := await shot()
	node.visible = false
	var b := await shot()
	var c := await shot()
	node.visible = true
	Engine.time_scale = 1.0
	return [diff_px(a, b, r), diff_px(b, c, r), a]

func picture_part() -> void:
	if not await open_world():
		return
	await frames(10)   # sonst verpufft der erste Inselwechsel
	var out := "res://renders"
	for pair in [[&"nord", "frost"], [&"moor", "torf"], [&"vulkan", "obsidian"]]:
		await go(pair[0])
		if w.get("isle_goods") == null or IG == null:
			check("%s: Fundstelle im Bild" % pair[0], false, "keine Fundstellen (alter Stand)")
			continue
		# Stelle mit freier Sicht ueber das Gelaende aus 3,5 m; hoechstens 3 Versuche (ein Baum kann davorstehen)
		var s := {}
		var full: Array = [0, 0, null]
		var r := Rect2i()
		var tries := 0
		var all: Array = IG.call("all_sites", w.terrain, w.terrain.config.island_type, w.segments.cur_key())
		mark("%s: Insel %s, %d Stellen, %d mit freier Sicht" % [pair[0], w.terrain.config.island_type, all.size(), all.filter(func(c): return view_point(c["pos"]) != Vector3.INF).size()])
		for cand: Dictionary in IG.call("all_sites", w.terrain, w.terrain.config.island_type, w.segments.cur_key()):
			var eye := view_point(cand["pos"])
			if eye == Vector3.INF:
				continue
			tries += 1
			var p: Vector3 = cand["pos"]
			w.player.place_at(eye.x, eye.z)
			look_at_point(p + Vector3(0, 0.3, 0))
			w.isle_goods.update(w.player.position, true)
			await frames(6)
			look_at_point(p + Vector3(0, 0.3, 0))
			r = rect_at(p + Vector3(0, 0.3, 0), Vector2(90, 70))
			full = await pixels_of(w.isle_goods.get_node("Full"), r)
			s = cand
			mark("%s Versuch %d: %d Pixel" % [pair[0], tries, full[0]])
			if full[0] >= 400 or tries >= 3:
				break
		if s.is_empty():
			check("%s: Fundstelle im Bild" % pair[0], false, "keine Stelle mit freier Sicht")
			continue
		(full[2] as Image).save_png(ProjectSettings.globalize_path(out.path_join("t320_%s.png" % pair[1])))
		check("%s: Fundstelle aus 3,5 m sichtbar (>= 400 Pixel)" % pair[0], full[0] >= 400 and full[0] > 3 * full[1], "%d Pixel, Rauschen %d" % [full[0], full[1]])
		w.isle_goods.harvest(s["key"])
		var rest := await pixels_of(w.isle_goods.get_node("Rest"), r)
		check("%s: abgeerntet bleibt ein flacher Rest (sichtbar, unter der Haelfte)" % pair[0], rest[0] >= 40 and rest[0] < full[0] * 0.6, "%d statt %d Pixel" % [rest[0], full[0]])

## Zweiter Bildteil (eigener Lauf): Floss, Bambusboden, Bambuszaun.
func build_picture_part() -> void:
	if not await open_world():
		return
	await frames(10)
	var out := "res://renders"
	await go(&"tropen")
	mark("tropen")
	var boats: Node = w.boats
	if boats.get("rafts") == null:
		check("Floss im Bild", false, "kein Floss (alter Stand)")
	else:
		var spot := Vector3.ZERO
		for k in 72:
			var v := Vector3(cos(k * TAU / 72.0), 0, sin(k * TAU / 72.0))
			for r in range(80, 540, 4):
				var q: Vector3 = v * float(r)
				if boats.depth_at(q.x, q.z) > 1.0:
					spot = q
					var eye: Vector3 = q - v * 5.0
					w.player.place_at(eye.x, eye.z)
					break
			if spot != Vector3.ZERO:
				break
		w.player.set_physics_process(false)
		boats.rafts[9001] = true
		boats.add(9001, Vector3(spot.x, w.terrain.water_level, spot.z), 0.6)
		var mid := Vector3(spot.x, w.terrain.water_level + 0.2, spot.z)
		var cam := Camera3D.new()   # eigene Kamera: der Spielerkoerper soll nicht davorstehen
		root.add_child(cam)
		cam.position = mid + Vector3(0, 3.5, 4.0)
		cam.look_at(mid)
		cam.make_current()
		w.player.visible = false
		await frames(10)
		var r2 := rect_at(mid, Vector2(200, 110))
		var raft := await pixels_of(boats._nodes[9001], r2)
		(raft[2] as Image).save_png(ProjectSettings.globalize_path(out.path_join("t320_floss.png")))
		check("Floss auf dem Wasser sichtbar (>= 3000 Pixel)", raft[0] >= 3000 and raft[0] > 3 * raft[1], "%d Pixel, Rauschen %d" % [raft[0], raft[1]])
		boats.remove(9001)
		w.player.visible = true
		w.player.camera.make_current()
		cam.queue_free()
		w.player.set_physics_process(true)
	for id: StringName in [&"bamboofloor", &"bamboofence"]:
		var sp: Vector2 = w.terrain.find_spawn()
		w.player.place_at(sp.x, sp.y)
		w.inventory.items = {&"bamboo": 8}
		w.inventory.set("seen", {&"bamboo": true})
		var uid := try_place(id)
		if uid <= 0:
			check("%s im Bild" % id, false, "nicht baubar '%s'" % w.builder.message)
			continue
		var at: Vector3 = w.builder.piece_by_uid(uid)["pos"]
		var reach := 5.0 if id == &"bamboofloor" else 3.0
		var eye := at + Vector3(0, 0, reach)
		w.player.place_at(eye.x, eye.z)
		w.player.position.y = maxf(w.player.position.y, at.y + (1.0 if id == &"bamboofloor" else 0.0))
		w.player.set_physics_process(false)
		look_at_point(at + Vector3(0, 0.4, 0))
		await frames(6)
		var r3 := rect_at(at + Vector3(0, 0.4, 0), Vector2(220, 120))
		var px := await pixels_of(w.builder._nodes[uid], r3)
		(px[2] as Image).save_png(ProjectSettings.globalize_path(out.path_join("t320_%s.png" % id)))
		check("%s im Bild sichtbar (>= 1500 Pixel)" % id, px[0] >= 1500 and px[0] > 3 * px[1], "%d Pixel, Rauschen %d" % [px[0], px[1]])
		w.player.set_physics_process(true)
