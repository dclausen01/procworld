extends SceneTree

## T363: Punkte (Ruinen, Werkstatt, Turm, Steinkreis, Brunnen) wachsen mit der Landflaeche. Teile (Argument):
##   daten: Seeds 1337, 42, 9001, 1,1-km- und 10-km-Welt: Zahl gegen die Formel, Abstaende, Start, Determinismus, Bestand unveraendert
##   welt:  echte Welt (10 km und 1,1 km): Entdecken durch Hinlaufen, Karte mit Symbol und Namen, export_for_hub, Nachzug in einen Spielstand mit Bauten
##   zeit:  nur Ladezeit der Welt (Argumente: zeit <klein|archipel_gross>), fuer den Vergleich mit dem alten Stand
##   bild:  Kartenbild (unter Xvfb)
## Neue Punkte tragen "_x" in der ID. Die Pruefung benutzt nur all_sites(), damit sie auch am alten Stand laeuft (Gegenprobe).
var fails := 0
const SEEDS := [1337, 42, 9001]
const TYPES: Array[StringName] = [&"workshop", &"tower", &"plateau", &"well_ruin"]
const SAVE := "user://t363_check.json"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

static func xz(s: Dictionary) -> Vector2:
	return Vector2(s["pos"].x, s["pos"].z)

static func is_new(s: Dictionary) -> bool:
	return str(s["id"]).contains("_x")

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			data_part()
		"welt":
			await world_part()
		"zeit":
			await time_part(args[1])
		"bild":
			await picture_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func field_for(preset: StringName, sd: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(preset)
	cfg.world_seed = sd
	var f := HeightField.new()
	f.generate(cfg)
	return f

func gen(f: HeightField, sd: int, seg := "0_0") -> Ruins:
	var r := Ruins.new()
	r.segment = seg
	r.generate(f, sd)
	return r

## Eigene Landmessung (feineres Raster als im Spiel).
func land_km2(f: HeightField) -> float:
	var n := 200
	var land := 0
	for j in n:
		for i in n:
			var x: float = ((i + 0.5) / n - 0.5) * f.config.size_m
			var z: float = ((j + 0.5) / n - 0.5) * f.config.size_m
			if f.height_at(x, z) > f.water_surface_at(x, z):
				land += 1
	return float(land) / float(n * n) * f.config.size_m * f.config.size_m / 1e6

static func fingerprint(list: Array) -> int:
	return hash(list.map(func(s): return [str(s["id"]), str(s.get("fund", &"")), snappedf(s["pos"].x, 0.01), snappedf(s["pos"].z, 0.01), (s["walls"] as Array).size()]))

func data_part() -> void:
	for sd: int in SEEDS:
		var typed := {}
		for preset: StringName in [&"klein", &"archipel_gross"]:
			var tag := "%s Seed %d" % ["1,1 km" if preset == &"klein" else "10 km", sd]
			var f := field_for(preset, sd)
			var km2 := land_km2(f)
			var t0 := Time.get_ticks_msec()
			var r := gen(f, sd)
			var ms := Time.get_ticks_msec() - t0
			var all := r.all_sites()
			var spawn := f.find_spawn()
			var count := {}
			for s in all:
				var k: StringName = s.get("kind", &"ruin")
				count[k] = int(count.get(k, 0)) + 1
			var n_typed := 0
			for k in TYPES:
				n_typed += int(count.get(k, 0))
			typed[preset] = n_typed
			print("INFO %s: Land %.2f km2, %d Punkte %s, davon neu %d, Erzeugung %d ms" % [tag, km2, all.size(), str(count), all.filter(is_new).size(), ms])
			var want_ruin := clampi(int(km2 / 0.8), 1, 16)
			var rc: Dictionary = (load("res://scripts/ruins.gd") as GDScript).get_script_constant_map()   # T426: Formel aus den Konstanten der Erzeugung (Welt-Fassung 2: dichter)
			var want_type := clampi(int(km2 / float(rc.get("POI_KM2_W2", rc["POI_KM2"]))), 1, int(rc.get("POI_MAX_W2", rc["POI_MAX"])))
			var bad := []
			for k in TYPES:
				if int(count.get(k, 0)) != want_type:
					bad.append("%s %d" % [k, int(count.get(k, 0))])
			check("%s: je Typ %d Punkte (Formel)" % [tag, want_type], bad.is_empty(), str(bad))
			# Ruinen: nie weniger als bisher (kleine Welt: bis 12 mit Fundstuecken), sonst die Formel
			var old_ruins := r.sites.size()
			check("%s: Ruinen = Formel %d, mindestens der Bestand %d" % [tag, want_ruin, old_ruins], int(count.get(&"ruin", 0)) == maxi(want_ruin, old_ruins), str(count.get(&"ruin", 0)))
			if preset == &"archipel_gross":
				check("%s: mindestens 8 Ruinen" % tag, int(count.get(&"ruin", 0)) >= 8, str(count.get(&"ruin", 0)))
			# Abstaende: jedes Paar mit mindestens einem neuen Punkt
			var near_same := 1e9
			var near_other := 1e9
			var near_spawn := 1e9
			for i in all.size():
				if is_new(all[i]):
					near_spawn = minf(near_spawn, xz(all[i]).distance_to(spawn))
				for j in range(i + 1, all.size()):
					if not (is_new(all[i]) or is_new(all[j])):
						continue
					var d := xz(all[i]).distance_to(xz(all[j]))
					if all[i].get("kind", &"ruin") == all[j].get("kind", &"ruin"):
						near_same = minf(near_same, d)
					else:
						near_other = minf(near_other, d)
			var new_in_250 := all.filter(func(s): return is_new(s) and xz(s).distance_to(spawn) <= 250.0).size()
			var all_in_250 := all.filter(func(s): return xz(s).distance_to(spawn) <= 250.0).size()
			var old_in_250 := all_in_250 - new_in_250
			var far := all.filter(func(s): return xz(s).distance_to(spawn) > f.config.size_m * 0.5).size()
			print("METRIC %s: naechster Abstand gleicher Typ %.0f m, anderer Typ %.0f m, neu zum Start %.0f m, <= 250 m: %d (davon alt %d), weiter als halbe Breite %d von %d (%.0f %%)" % [tag, near_same, near_other, near_spawn, all_in_250, old_in_250, far, all.size(), 100.0 * far / all.size()])
			check("%s: Abstaende gleicher Typ >= 150 m, anderer >= 60 m" % tag, near_same >= 150.0 and near_other >= 60.0, "%.0f / %.0f" % [near_same, near_other])
			check("%s: kein neuer Punkt <= 120 m vom Start, neue nur bis insgesamt 2 in 250 m" % tag, near_spawn > 120.0 and new_in_250 <= maxi(2 - old_in_250, 0), "%.0f m, %d neu / %d alt" % [near_spawn, new_in_250, old_in_250])
			if preset == &"archipel_gross":
				check("%s: >= 40 %% weiter als die halbe Inselbreite" % tag, far >= 0.40 * all.size(), "%d von %d" % [far, all.size()])
			# Determinismus (neues Feld, neu erzeugt) und anderes Segment
			var f2 := field_for(preset, sd)
			var r2 := gen(f2, sd)
			check("%s: deterministisch" % tag, fingerprint(r2.all_sites()) == fingerprint(all), "%d" % fingerprint(all))
			# Bestand: Ruinen und Landmarken genau wie ohne Zusatzpunkte; Hash fuer den Vergleich mit dem alten Stand
			var old_part := all.filter(func(s): return not is_new(s))
			print("METRIC %s: Bestand-Hash %d (%d Punkte), Gelaende-Hash %d" % [tag, fingerprint(old_part), old_part.size(), hash(range(400).map(func(i): return snappedf(f.height_at((i % 20 - 10) * f.config.size_m / 22.0, (i / 20 - 10) * f.config.size_m / 22.0), 0.001)))])
			check("%s: neue Punkte ohne Fundstueck" % tag, all.filter(is_new).all(func(s): return s["fund"] == &""), "")
			f.free()
			f2.free()
		check("Seed %d: 10 km hat >= 5x so viele Punkte (ohne Ruinen) wie 1,1 km" % sd, typed[&"archipel_gross"] >= 5 * typed[&"klein"], "%d zu %d" % [typed[&"archipel_gross"], typed[&"klein"]])

func open_world(preset: String, sd: int, pending := {}) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", preset, "--seed", str(sd)])
	w.pending_save = pending
	w.solo_path = SAVE
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	return w

func close_world(w: Node) -> void:
	root.remove_child(w)
	w.queue_free()
	await frames(10)

func time_part(preset: String) -> void:
	var w := await open_world(preset, 1337)
	if w != null:
		print("METRIC Ladezeit %s: %d ms (%d Punkte)" % [preset, w.load_ms, w.ruins.all_sites().size()])

func world_part() -> void:
	for preset: String in ["archipel_gross", "klein"]:
		var w := await open_world(preset, 1337)
		if w == null:
			return
		var p: PlayerController = w.player
		var tag := "Welt %s" % preset
		var all: Array = w.ruins.all_sites()
		var extra: Array = all.filter(is_new)
		check("%s: neue Punkte vorhanden und je ein Netz in der Szene" % tag, extra.size() > 0 and extra.all(func(s): return w.pois.get_node_or_null(NodePath(str(s["id"]))) != null), "%d neu von %d" % [extra.size(), all.size()])
		var t0 := Time.get_ticks_usec()
		var ce: Array = w.creatures.export_for_hub()
		var t1 := Time.get_ticks_usec()
		var pe: Array = w.ponies.export_for_hub()
		var t2 := Time.get_ticks_usec()
		print("METRIC %s export_for_hub: Kreaturen %.0f ms (%d), Ponys %.0f ms (%d)" % [tag, (t1 - t0) / 1000.0, ce.size(), (t2 - t1) / 1000.0, pe.size()])
		check("%s: export_for_hub <= 600 ms je Segment (Kreaturen + Ponys)" % tag, (t2 - t0) / 1000.0 <= 600.0, "%.0f ms" % ((t2 - t0) / 1000.0))
		# Raster-Hash (nur Heimat + Raster, Tiere bewegen sich): gleich dem alten Stand, wenn die Beschleunigung nichts aendert
		print("METRIC %s Raster-Hash: Kreaturen %d, Ponys %d" % [tag, hash(ce.map(func(e): return [e["hx"], e["hz"], e["grid"]])), hash(pe.map(func(e): return [e["hx"], e["hz"], e["grid"]]))])
		# Entdecken auf dem Spielweg: Spieler hinstellen, Zeit laufen lassen
		var walked := 0
		for s in extra.slice(0, 3):
			p.global_position = Vector3(s["pos"].x + 9.0, w.terrain.height_at(s["pos"].x + 9.0, s["pos"].z) + 1.0, s["pos"].z)
			p.velocity = Vector3.ZERO
			var until := Time.get_ticks_msec() + 2500
			while Time.get_ticks_msec() < until and not w.pois.discovered_ids.has(s["id"]):
				await physics_frame
			walked += 1 if w.pois.discovered_ids.has(s["id"]) else 0
		check("%s: neue Punkte werden beim Hinkommen entdeckt" % tag, walked == mini(3, extra.size()), "%d" % walked)
		for s in all:   # Rest ueber dieselbe Funktion, ohne 60 Mal Kacheln zu laden
			w.pois.poll_discovery(s["pos"])
		w.map_view.open()
		await frames(10)
		var names := {}
		var labels: Array = w.map_view.get("poi_labels") if w.map_view.get("poi_labels") != null else []
		var off_frame := 0
		var farthest := 0.0
		var overlap := 0
		for i in labels.size():
			var l: Dictionary = labels[i]
			names[l["id"]] = l["name"]
			var r: Rect2 = l["label"]
			off_frame += 0 if Rect2(-0.5, -0.5, MapView.VIEW + 1.0, MapView.VIEW + 1.0).encloses(r) else 1
			farthest = maxf(farthest, (l["px"] as Vector2).distance_to((l["px"] as Vector2).clamp(r.position, r.end)))
			for j in range(i + 1, labels.size()):
				overlap += 1 if r.intersection(labels[j]["label"]).get_area() > 4.0 else 0
		print("METRIC %s Karte: %d Namen, ausserhalb des Rahmens %d, groesster Abstand Name-Symbol %.0f px, ueberlappende Paare %d" % [tag, labels.size(), off_frame, farthest, overlap])
		check("%s: jeder Name im Rahmen und am Symbol (<= 12 px)" % tag, off_frame == 0 and farthest <= 12.0, "%d / %.0f px" % [off_frame, farthest])
		check("%s: Karte zeigt jeden entdeckten Punkt mit Namen" % tag, names.size() == all.size() and not names.values().has(""), "%d von %d; %s" % [names.size(), all.size(), str(names.values().reduce(func(acc, n): return acc if (acc as Array).has(n) else acc + [n], []))])
		w.map_view.close()
		if preset == "klein":
			await migration(w, preset)
		else:
			await close_world(w)

## Nachzug in eine bestehende Welt: Bauten dort, wo ein neuer Punkt hinkaeme (Grenzfall), und eines weit weg. Danach neu laden.
func migration(w: Node, preset: String) -> void:
	var extra: Array = w.ruins.all_sites().filter(is_new)
	if extra.is_empty():
		check("Nachzug: ein neuer Punkt zum Ueberbauen vorhanden", false, "keiner")
		return
	var hit: Dictionary = extra[0]
	var b: Builder = w.builder
	for k: StringName in [&"wood", &"stone", &"fiber"]:
		w.inventory.items[k] = 999
	var sp: Vector2 = w.terrain.find_spawn()
	var placed := []
	for at: Vector2 in [xz(hit), sp + Vector2(30, 12)]:
		var uid := -1
		for off: Vector2 in [Vector2.ZERO, Vector2(2, 0), Vector2(0, 2), Vector2(-2, 0), Vector2(0, -2), Vector2(2, 2), Vector2(-2, -2)]:
			var q := at + off
			uid = b.place(&"floor", Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y), 0)
			if uid >= 0:
				break
		placed.append(uid)
		if uid < 0:
			print("INFO place abgelehnt: ", b.message)
	check("Nachzug: zwei Module ueber den Spielweg gesetzt (eins auf einem neuen Punkt)", placed.all(func(u): return u >= 0), str(placed))
	var before: Array = b.pieces.map(func(q): return [int(q["uid"]), str(q["id"]), snappedf(q["pos"].x, 0.01), snappedf(q["pos"].y, 0.01), snappedf(q["pos"].z, 0.01)])
	var n_extra: int = w.ruins.all_sites().filter(is_new).size()
	w.save_game(false)
	await close_world(w)
	var data := Savegame.read(SAVE)
	if not data["ok"]:
		check("Nachzug: Spielstand lesbar", false, str(data))
		return
	var w2 := await open_world(preset, 1337, data["data"])
	if w2 == null:
		return
	var after: Array = w2.builder.pieces.map(func(q): return [int(q["uid"]), str(q["id"]), snappedf(q["pos"].x, 0.01), snappedf(q["pos"].y, 0.01), snappedf(q["pos"].z, 0.01)])
	check("Nachzug: Module unveraendert", after == before and before.size() == 2, "%s" % str(after))
	var ids: Array = w2.ruins.all_sites().map(func(s): return s["id"])
	check("Nachzug: der ueberbaute Punkt ist weg (Netz auch), alle anderen sind da", not ids.has(hit["id"]) and w2.pois.get_node_or_null(NodePath(str(hit["id"]))) == null and ids.filter(func(i): return str(i).contains("_x")).size() == n_extra - 1, "%s, neu %d von %d" % [hit["id"], ids.filter(func(i): return str(i).contains("_x")).size(), n_extra])
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))

func picture_part() -> void:
	var w := await open_world("archipel_gross", 1337)
	if w == null:
		return
	var m: ExploreMap = w.explore_map
	m.cells.fill(1)
	for s in w.ruins.all_sites():
		w.pois.poll_discovery(s["pos"])
	w.map_view.open()
	for i in 20:
		await process_frame
	for i in 3:
		await RenderingServer.frame_post_draw
	var out := OS.get_environment("T363_BILDER")
	if out == "":
		out = ProjectSettings.globalize_path("res://renders")
	DirAccess.make_dir_recursive_absolute(out)
	root.get_viewport().get_texture().get_image().save_png(out.path_join("t363_karte_10km.png"))
	print("INFO Karte: %d Punkte beschriftet, Bild in %s" % [w.map_view.poi_labels.size(), out])
