extends SceneTree

## T174 Etappe 1: Archipel-Segmente in der echten Welt (Seed 1337, Welt aus SEG_WORLD: klein oder archipel_gross).
## A = Heimat (0, 0). Modul bauen, Fundstueck nehmen, Weg aufdecken. Dann aufs Meer: 300 m jenseits der Mitte kein Wechsel (Hysterese), 450 m jenseits Wechsel nach
## B = (1, 0). In B: Seed berechnet, genau EIN Hoehenfeld/Vegetation/Kreaturen-Knoten, Modul aus A nicht da, Fundstellen nicht genommen, Aufdeckung getrennt.
## Zurueck: 100 m jenseits der Mitte (von B aus) kein Wechsel, 450 m jenseits zurueck nach A: Modul, Fundstueck, Aufdeckung wie vorher; das Modul aus B fehlt.
## Speicher: RSS (VmRSS) vorher, Spitze waehrend des Wechsels (VmHWM nach Zuruecksetzen ueber /proc/self/clear_refs), danach; Grenze 1,6x. Zweite Runde: kein Wachsen.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

static func status_kb(field: String) -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return -1
	while true:   # procfs meldet Dateigroesse 0: get_as_text() liest nichts, also zeilenweise
		var line := f.get_line()
		if line.begins_with(field + ":"):
			return int(line.split(":")[1].strip_edges().split(" ")[0])
		if f.eof_reached() or line == "" and f.get_position() > 4096:
			break
	return -1

static func reset_peak() -> bool:
	var f := FileAccess.open("/proc/self/clear_refs", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("5")
	f.close()
	return true

## Zahl der Knoten einer Klasse direkt unter der Welt (Segmentinhalt haengt dort).
func count_of(cls: String) -> int:
	var n := 0
	for c in w.get_children():
		if c.get_script() != null and (c.get_script() as Script).get_global_name() == cls:
			n += 1
	return n

func seg_nodes() -> String:
	return "Hoehenfeld %d, Vegetation %d, Blumen %d, Kreaturen %d, Wildtiere %d, Ponys %d, Seen %d" % [count_of("HeightField"), count_of("Vegetation"), count_of("Flowers"),
		count_of("Creatures"), count_of("Wildlife"), count_of("Ponies"), w.get_children().filter(func(c): return c.name.begins_with("Lakes")).size()]

func one_each() -> bool:
	return count_of("HeightField") == 1 and count_of("Vegetation") == 1 and count_of("Flowers") == 1 and count_of("Creatures") == 1 and count_of("Wildlife") == 1 and count_of("Ponies") == 1

## Spieler auf das Meer an lokaler Stelle (x, z) setzen und ein paar Bilder laufen lassen (die Welt prueft jedes Bild).
func sea_at(x: float, z: float) -> void:
	w.player.position = Vector3(x, w.terrain.water_level - 0.6, z)
	w.player.velocity = Vector3.ZERO
	await frames(3)

func perf() -> String:
	return "Objekte %d, Ressourcen %d, Knoten %d, statisch %.1f MB, Video %.1f MB, Texturen %.1f MB, Puffer %.1f MB, RSS %.1f MB" % [Performance.get_monitor(Performance.OBJECT_COUNT), Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT), Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, status_kb("VmRSS") / 1024.0]

## T174 Etappe 2: der Wechsel wartet auf den Vorbau (Thread) - bis zu `max_s` Sekunden Bilder laufen lassen, bis `n` Wechsel erreicht sind.
func wait_switch(n: int, max_s := 120.0) -> void:
	var t0 := Time.get_ticks_msec()
	while w.segments.switches < n and Time.get_ticks_msec() - t0 < max_s * 1000.0:
		await process_frame

func uids() -> Array:
	return w.builder.pieces.map(func(p): return int(p["uid"]))

func _initialize() -> void:
	ToolGuard.watch(self, 1100.0)
	await process_frame
	var preset := OS.get_environment("SEG_WORLD") if OS.get_environment("SEG_WORLD") != "" else "klein"
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", preset])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	var sg: Segments = w.segments
	var half: float = sg.spacing * 0.5
	print("INFO Welt %s: Land %.0f m, Mittelpunktabstand %.0f m, Wechsel ab %.0f m vom Mittelpunkt, Ladezeit %d ms" % [preset, w.config.size_m, sg.spacing, half + Segments.HYST_M, w.load_ms])
	# ---------------- A: bauen, Fundstueck, Aufdecken
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	w.inventory.add(&"wood", 40)
	var uid_a: int = w.builder.place(&"floor", Vector3(sp.x + 6.0, w.terrain.height_at(sp.x + 6.0, sp.y), sp.y), 0)
	var pos_a: Vector3 = w.builder.piece_by_uid(uid_a).get("pos", Vector3.ZERO)
	var site_a := {}
	for s in w.ruins.all_sites():
		if s["fund"] != &"" and not w.pois.is_looted(s["id"]):
			site_a = s
			break
	var looted_a: StringName = w.pois.try_loot(site_a["relic"]) if not site_a.is_empty() else &""
	var x := sp.x - 200.0
	while x <= sp.x + 200.0:
		w.explore_map.reveal(x, sp.y)
		x += 5.0
	var rev_a: int = w.explore_map.revealed_count()
	var key_a: String = w.pois.taken_key(looted_a)
	print("METRIC A (0_0): Modul uid %d bei %s, Fundstueck %s genommen (Schluessel %s), Aufdeckung %d Zellen, Seed %d" % [uid_a, str(pos_a.snapped(Vector3.ONE * 0.1)), str(site_a.get("fund", "")), key_a, rev_a, w.terrain.config.world_seed])
	check("A vorbereitet: Modul gebaut, Fundstueck genommen (Schluessel mit Segmentkennung)", uid_a > 0 and looted_a != &"" and w.pois.taken.has("0_0:%s" % looted_a), "uid %d, %s" % [uid_a, key_a])
	await sea_at(sp.x, sp.y)   # Ausgangspunkt fuer die Messung: Spieler zurueck an den Start
	w.player.place_at(sp.x, sp.y)
	await frames(20)
	var rss0 := status_kb("VmRSS")
	print("METRIC speicher vor A->B: %s" % perf())
	# ---------------- Hysterese vor dem Wechsel
	await sea_at(half + 300.0, 0.0)
	check("Hysterese: 300 m jenseits der Mitte noch kein Wechsel", sg.switches == 0 and sg.cur == Vector2i.ZERO, "Wechsel %d" % sg.switches)
	# ---------------- Wechsel A -> B
	var peak_ok := reset_peak()
	await sea_at(half + 450.0, 0.0)
	await wait_switch(1)
	var hwm1 := status_kb("VmHWM")
	await frames(30)
	var rss1 := status_kb("VmRSS")
	print("METRIC speicher nach A->B: %s" % perf())
	var seed_b := Segments.segment_seed(1337, 1, 0)
	check("Wechsel 450 m jenseits der Mitte nach B = (1, 0), Seed berechnet", sg.switches == 1 and sg.cur == Vector2i(1, 0) and w.terrain.config.world_seed == seed_b and w.seg_seed == seed_b,
		"Segment %s, Seed %d (Soll %d), %d ms" % [str(sg.cur), w.terrain.config.world_seed, seed_b, sg.last_switch_ms])
	print("METRIC schritte A->B (ms): %s" % str(w.seg_prof))
	var px: float = w.player.position.x
	check("Spieler im neuen Segment an der lokalen Stelle (450 m jenseits der Mitte = %.0f m)" % (half + 450.0 - sg.spacing), absf(px - (half + 450.0 - sg.spacing)) < 0.01, "x = %.1f" % px)
	print("METRIC B-Knoten: %s" % seg_nodes())
	check("Genau ein Segment im Speicher (je ein Hoehenfeld, Vegetation, Blumen, Kreaturen, Wildtiere, Ponys)", one_each(), seg_nodes())
	var a_in_b: bool = uids().has(uid_a)
	var any_looted_b := 0
	var fund_sites_b := 0
	for s in w.ruins.all_sites():
		if s["fund"] != &"":
			fund_sites_b += 1
			if w.pois.is_looted(s["id"]):
				any_looted_b += 1
	var rev_b0: int = w.explore_map.revealed_count()
	print("METRIC B (1_0): Module %d (uid %d da: %s), Fundstellen %d, davon genommen %d, Aufdeckung %d Zellen (A hatte %d), Ruinen %d" % [w.builder.pieces.size(), uid_a, str(a_in_b), fund_sites_b, any_looted_b, rev_b0, rev_a, w.ruins.all_sites().size()])
	check("Modul aus A ist in B nicht vorhanden", not a_in_b and w.builder.pieces.is_empty(), "%d Module" % w.builder.pieces.size())
	check("Fundstellen in B sind nicht genommen (das Fundstueck aus A zaehlt nur in A)", fund_sites_b > 0 and any_looted_b == 0, "%d von %d" % [any_looted_b, fund_sites_b])
	check("Aufdeckung getrennt: B beginnt ohne die Zellen aus A", rev_b0 < rev_a, "%d gegen %d" % [rev_b0, rev_a])
	# in B bauen und aufdecken
	var sb: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sb.x, sb.y)
	var uid_b: int = w.builder.place(&"floor", Vector3(sb.x + 6.0, w.terrain.height_at(sb.x + 6.0, sb.y), sb.y), 0)
	for k in 40:
		w.explore_map.reveal(sb.x, sb.y - 200.0 + k * 10.0)
	var rev_b: int = w.explore_map.revealed_count()
	print("METRIC B gebaut: Modul uid %d, Aufdeckung %d Zellen" % [uid_b, rev_b])
	# ---------------- Hysterese und Rueckkehr B -> A
	await sea_at(-half - 100.0, 0.0)
	check("Hysterese zurueck: 100 m jenseits der Mitte (von B aus) kein Wechsel", sg.switches == 1 and sg.cur == Vector2i(1, 0), "Wechsel %d" % sg.switches)
	reset_peak()
	await sea_at(-half - 450.0, 0.0)
	await wait_switch(2)
	var hwm2 := status_kb("VmHWM")
	await frames(30)
	var rss2 := status_kb("VmRSS")
	print("METRIC speicher nach B->A: %s" % perf())
	check("Rueckkehr nach A = (0, 0) mit dem Grund-Seed", sg.switches == 2 and sg.cur == Vector2i.ZERO and w.terrain.config.world_seed == 1337, "Segment %s, %d ms" % [str(sg.cur), sg.last_switch_ms])
	var back: Dictionary = w.builder.piece_by_uid(uid_a)
	var rev_a2: int = w.explore_map.revealed_count()
	print("METRIC A nach Rueckkehr: Module %d, uid %d da: %s bei %s, uid %d (B) da: %s, Fundstueck genommen %s, Aufdeckung %d Zellen (vorher %d); %s" % [w.builder.pieces.size(), uid_a, str(not back.is_empty()),
		str((back.get("pos", Vector3.ZERO) as Vector3).snapped(Vector3.ONE * 0.1)), uid_b, str(uids().has(uid_b)), str(w.pois.is_looted(looted_a)), rev_a2, rev_a, seg_nodes()])
	check("Modul aus A nach der Rueckkehr wieder da (gleiche Stelle), Modul aus B nicht", not back.is_empty() and (back["pos"] as Vector3).distance_to(pos_a) < 0.01 and not uids().has(uid_b), "")
	check("Fundstueck in A bleibt genommen, Aufdeckung von A unveraendert", w.pois.is_looted(looted_a) and rev_a2 >= rev_a and rev_a2 < rev_a + 60, "%d gegen %d" % [rev_a2, rev_a])
	check("Wieder genau ein Segment im Speicher", one_each(), seg_nodes())
	# ---------------- zweite Runde: B wieder betreten - im Boot (es faehrt mit), Modul und Aufdeckung aus B sind da
	var boat_at := Vector3(half + 450.0, w.terrain.water_level, 0.0)
	w.boats.add(777, boat_at, 0.0)
	w.player.riding = 777
	await sea_at(half + 450.0, 0.0)
	await wait_switch(3)
	var boat: Dictionary = w.boats.by_uid(777)
	var boat_x: float = (boat.get("pos", Vector3.INF) as Vector3).x
	print("METRIC boot: vor dem Wechsel x = %.0f, danach im Boot %s, Boot bei x = %.1f (Soll %.0f), Boote in B %d" % [boat_at.x, str(w.player.riding == 777), boat_x, boat_at.x - sg.spacing, w.boats.boats.size()])
	check("Im Boot uebergesetzt: das Boot faehrt mit (gleiche lokale Stelle wie der Spieler), der Spieler sitzt weiter darin", sg.cur == Vector2i(1, 0) and w.player.riding == 777 and absf(boat_x - (boat_at.x - sg.spacing)) < 0.01, "x = %.1f" % boat_x)
	var rev_b2: int = w.explore_map.revealed_count()
	check("Zweiter Besuch in B: Modul aus B da, Aufdeckung von B erhalten", sg.cur == Vector2i(1, 0) and uids().has(uid_b) and not uids().has(uid_a) and rev_b2 >= rev_b, "uid %d, %d Zellen (vorher %d)" % [uid_b, rev_b2, rev_b])
	w.boats.boats[0]["pos"] = Vector3(-half - 450.0, w.terrain.water_level, 0.0)   # das Boot faehrt mit dem Spieler (Physik steht)
	await sea_at(-half - 450.0, 0.0)
	await wait_switch(4)
	check("Zurueck im Boot: Boot wieder in A, in B bleibt keins zurueck", sg.cur == Vector2i.ZERO and w.player.riding == 777 and not w.boats.by_uid(777).is_empty() and not (sg.store["1_0"]["boats"] as Array).any(func(b): return int(b["uid"]) == 777), "")
	await frames(30)
	var rss3 := status_kb("VmRSS")
	print("METRIC speicher nach Runde 2: %s" % perf())
	# ---------------- Speicher
	var r1 := float(hwm1) / float(rss0)
	var r2 := float(hwm2) / float(rss0)
	print("METRIC RSS: vorher %.1f MB; Wechsel A->B Spitze %.1f MB (%.2fx), danach %.1f MB; B->A Spitze %.1f MB (%.2fx), danach %.1f MB; nach zwei Runden %.1f MB (%.2fx); Spitzenmessung %s" % [
		rss0 / 1024.0, hwm1 / 1024.0, r1, rss1 / 1024.0, hwm2 / 1024.0, r2, rss2 / 1024.0, rss3 / 1024.0, float(rss3) / float(rss0), "VmHWM nach clear_refs" if peak_ok else "NICHT moeglich (nur VmRSS)"])
	check("RSS beim Wechsel hoechstens 1,6x (Spitze waehrend des Wechsels, beide Richtungen)", peak_ok and rss0 > 0 and hwm1 > 0 and hwm2 > 0 and r1 <= 1.6 and r2 <= 1.6, "%.2fx / %.2fx" % [r1, r2])
	check("Kein Wachsen nach zwei Runden (<= 1,15x)", rss0 > 0 and rss3 > 0 and float(rss3) / float(rss0) <= 1.15, "%.2fx" % (float(rss3) / float(rss0)))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
