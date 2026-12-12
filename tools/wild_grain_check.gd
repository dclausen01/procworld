extends SceneTree

## T407: Wildkorn (goldene Aehrenbueschel im Gras) und Beet ohne Holz. Teile (Argument):
##   daten: drei Seeds (1,1-km-Welten): Vorkommen auf 200 x 200 m Grasstueck (>= 6), Dichte 1 je 180-320 m2, Gruppen 2-5, nie auf Strand/Fels/Schnee
##          (Stichprobe 200 Punkte je Untergrund + alle erzeugten Bueschel), Rezept Feld {fiber: 3}
##   welt:  echte Welt: Ernte ueber E (1 Korn + 1 Saatgut), Stoppeln, Nachwachsen nach 2 Spieltagen (+-2 h), zwei Ernten, Jahreszeiten (je 20 Bueschel),
##          Feld ohne Holz bauen, Spielstand, export_for_hub
##   bild:  Sichtbarkeit aus 8 m (>= 60 goldene Pixel je Buschel, Farbton 40-60 Grad, Gegenprobe ohne Wildkorn), Stoppeln ohne Gold, Fruehling gruen
##   zeit:  Bildzeit mit/ohne Wildkorn im Gras (<= +3 %), Codeanteil des Fensterwechsels
var fails := 0
const SEEDS := [1337, 42, 9001]
const SAVE := "user://t407_check.json"
var WG: GDScript = load("res://scripts/wild_grain.gd") if FileAccess.file_exists("res://scripts/wild_grain.gd") else null

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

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
		"zeit":
			await time_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func field_for(sd: int) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"klein")
	cfg.world_seed = sd
	var f := HeightField.new()
	f.generate(cfg)
	return f

static func slope(f: HeightField, x: float, z: float) -> float:
	var dx := f.height_at(x + 0.5, z) - f.height_at(x - 0.5, z)
	var dz := f.height_at(x, z + 0.5) - f.height_at(x, z - 0.5)
	return sqrt(dx * dx + dz * dz)

## Alle Bueschel der Welt (Zellen ueber die ganze Weltflaeche).
func all_tufts(f: HeightField, sd: int) -> Array:
	var half := f.config.size_m * 0.5
	var n := ceili(half / 30.0) + 1
	var out := []
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			out.append_array(WG.call("cell_members", f, sd, "0_0", i, j, [] as Array[Vector3]))
	return out

func data_part() -> void:
	var cost: Dictionary = Recipes.find(&"field")["cost"]
	check("Rezept Feld kostet Faser 3 und kein Holz", cost == {&"fiber": 3} and int(cost.get(&"wood", 0)) == 0, str(cost))
	if WG == null:
		check("Wildkorn-Klasse vorhanden (scripts/wild_grain.gd)", false, "fehlt (alter Stand)")
		return
	var dens := []
	for sd in SEEDS:
		var f := field_for(sd)
		var tag := "Seed %d" % sd
		var tufts := all_tufts(f, sd)
		# bestes 200 x 200 m Grasstueck: hoechster Anteil geeigneter Punkte (20 x 20 Stichprobe)
		var half := f.config.size_m * 0.5 - 220.0
		var best := Vector2.ZERO
		var best_frac := -1.0
		var x0 := -half
		while x0 <= half - 200.0:
			var z0 := -half
			while z0 <= half - 200.0:
				var good := 0
				for a in 10:
					for b in 10:
						if WG.call("eligible", f, x0 + 10.0 + 20.0 * a, z0 + 10.0 + 20.0 * b, [] as Array[Vector3]):
							good += 1
				if float(good) > best_frac:
					best_frac = float(good)
					best = Vector2(x0, z0)
				z0 += 100.0
			x0 += 100.0
		var good := 0
		for a in 40:
			for b in 40:
				if WG.call("eligible", f, best.x + 2.5 + 5.0 * a, best.y + 2.5 + 5.0 * b, [] as Array[Vector3]):
					good += 1
		var grass_area := 40000.0 * float(good) / 1600.0
		var rect := Rect2(best, Vector2(200, 200))
		var inside := tufts.filter(func(t): return rect.has_point(Vector2(t["pos"].x, t["pos"].z)))
		var per := grass_area / maxf(float(inside.size()), 1.0)
		dens.append(per)
		print("METRIC %s: Grasstueck %s, %.0f %% Gras, %d Bueschel, 1 je %.0f m2" % [tag, str(best), 100.0 * float(good) / 1600.0, inside.size(), per])
		check("%s: >= 6 Bueschel auf einem 200 x 200 m Grasstueck" % tag, inside.size() >= 6, "%d" % inside.size())
		check("%s: Dichte 1 je 180-320 m2 Grasland" % tag, per >= 180.0 and per <= 320.0, "1 je %.0f m2 (%.0f m2 Gras)" % [per, grass_area])
		# Gruppen: Nachbarschaft (<= 3,7 m verbindet), Groesse 2-5
		var seen := {}
		var sizes := []
		for i in tufts.size():
			if seen.has(i):
				continue
			var stack := [i]
			seen[i] = true
			var n := 0
			while not stack.is_empty():
				var u: int = stack.pop_back()
				n += 1
				for k in tufts.size():
					if not seen.has(k) and Vector2(tufts[u]["pos"].x - tufts[k]["pos"].x, tufts[u]["pos"].z - tufts[k]["pos"].z).length() <= 3.7:
						seen[k] = true
						stack.append(k)
			sizes.append(n)
		var ok_sizes := sizes.filter(func(n): return n >= 2 and n <= 5).size()
		var hist := {}
		for n in sizes:
			hist[n] = int(hist.get(n, 0)) + 1
		check("%s: Gruppen 2-5 Bueschel (Nachbarschaft <= 3,7 m), mindestens 97 %% aller Gruppen" % tag, float(ok_sizes) >= 0.97 * float(sizes.size()), "%d von %d Gruppen, Verteilung %s" % [ok_sizes, sizes.size(), str(hist)])
		# Untergrund: 200 Stichprobenpunkte je Strand, Fels, Schnee; eigene Klassifikation (nicht die der Erzeugung)
		var rng := RandomNumberGenerator.new()
		rng.seed = sd
		var pools := {"Strand": [], "Fels": [], "Schnee": [], "Gras": []}
		var tries := 0
		while tries < 400000 and (pools["Strand"].size() < 200 or pools["Fels"].size() < 200 or pools["Schnee"].size() < 200 or pools["Gras"].size() < 200):
			tries += 1
			var p := Vector2(rng.randf_range(-half - 100.0, half + 100.0), rng.randf_range(-half - 100.0, half + 100.0))
			var aw := f.above_water_at(p.x, p.y)
			var sl := slope(f, p.x, p.y)
			if aw >= 0.3 and aw <= 4.4 and sl < 0.2 and pools["Strand"].size() < 200:
				pools["Strand"].append(p)
			elif aw >= 5.0 and sl >= 0.9 and aw < 120.0 and pools["Fels"].size() < 200:
				pools["Fels"].append(p)
			elif aw >= 125.0 and pools["Schnee"].size() < 200:
				pools["Schnee"].append(p)
			elif aw >= 6.0 and aw <= 60.0 and sl < 0.15 and f.moisture_at(p.x, p.y) > 0.5 and pools["Gras"].size() < 200:
				pools["Gras"].append(p)
		for g in ["Strand", "Fels", "Schnee"]:
			var hits := 0
			for p: Vector2 in pools[g]:
				if WG.call("eligible", f, p.x, p.y, [] as Array[Vector3]):
					hits += 1
			check("%s: Wildkorn 0 auf %s (%d Stichprobenpunkte)" % [tag, g, pools[g].size()], hits == 0 and pools[g].size() >= 100, "%d Treffer" % hits)
		var gras_ok := 0
		for p: Vector2 in pools["Gras"]:
			if WG.call("eligible", f, p.x, p.y, [] as Array[Vector3]):
				gras_ok += 1
		check("%s: Gegenprobe - auf Gras (%d Punkte, feucht, flach) ist Wildkorn moeglich (>= 60 %%)" % [tag, pools["Gras"].size()], pools["Gras"].size() >= 100 and float(gras_ok) >= 0.6 * float(pools["Gras"].size()), "%d von %d" % [gras_ok, pools["Gras"].size()])
		var bad := 0
		for t in tufts:
			var aw := f.above_water_at(t["pos"].x, t["pos"].z)
			if aw < 4.4 or slope(f, t["pos"].x, t["pos"].z) > 0.5 or aw >= 110.0:
				bad += 1
		check("%s: kein erzeugtes Buschel (%d) auf Strand, Fels oder Schnee" % [tag, tufts.size()], bad == 0 and tufts.size() > 100, "%d auf falschem Grund" % bad)
		f.free()
	var mean := 0.0
	for d in dens:
		mean += d / float(dens.size())
	print("METRIC mittlere Dichte 1 je %.0f m2 (Soll 180-320)" % mean)

# ---------------------------------------------------------------- Welt

func open_world(sd: int, pending := {}) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", str(sd)])
	w.pending_save = pending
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

## Jahreszeit setzen (Index 0 Fruehling .. 3 Winter): auf den ersten Tag der Zeit, `into_h` Stunden hinein.
func set_season(w: Node, idx: int, into_h := 1.0, noon := false) -> void:
	var h := 0.0
	while h < 24.0 * 13.0:
		if Seasons.index(Seasons.season_day(h)) == idx and Seasons.index(Seasons.season_day(h - 1.0)) != idx:
			break
		h += 1.0
	set_clock(w, h + into_h)
	if noon:
		w.time_of_day.hour = 12.0
	await frames(4)

func set_clock(w: Node, total_h: float) -> void:
	w.time_of_day.day = int(floor(total_h / 24.0))
	w.time_of_day.hour = total_h - 24.0 * float(w.time_of_day.day)

## Die Mitte des dichtesten Gras-Fensters: Spieler hin, Fenster neu fuellen.
func go_to_grass(w: Node) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3.ZERO
	var best_n := -1
	var half := f.config.size_m * 0.5 - 200.0
	var x := -half
	while x <= half:
		var z := -half
		while z <= half:
			var n := 0
			for j in range(-4, 5):
				for i in range(-4, 5):
					n += (WG.call("cell_members", f, f.config.world_seed, "0_0", floori(x / 30.0) + i, floori(z / 30.0) + j, [] as Array[Vector3]) as Array).size()
			if n > best_n:
				best_n = n
				best = Vector3(x, 0, z)
			z += 120.0
		x += 120.0
	w.player.place_at(best.x, best.z)
	await frames(10)
	w.wildgrain.update(w.player.global_position, true)
	return best

## Naechstes Buschel (Zustand `want`), Spieler 1,0 m daneben, blickt hin. -1: keins.
func stand_by(w: Node, want_keys: Array, skip: Dictionary, need_ripe := false) -> Dictionary:
	for m: Dictionary in w.wildgrain.members():
		if skip.has(m["key"]) or (want_keys.size() > 0 and not want_keys.has(m["key"])) or (need_ripe and not w.wildgrain.is_ripe(m["key"])):
			continue
		var p: Vector3 = m["pos"]
		var q := Vector3(p.x + 1.0, 0, p.z)
		w.player.place_at(q.x, q.z)
		w.player.yaw = atan2(1.0, 0.0) * 1.0 + PI * 0.0
		w.player.rotation.y = PI * 0.5   # -x blicken (dort steht das Buschel)
		w.player.yaw = PI * 0.5
		await frames(4)
		return m
	return {}

func world_part() -> void:
	var w := await open_world(1337)
	if w == null:
		return
	if WG == null or w.get("wildgrain") == null:
		check("Welt: Wildkorn vorhanden", false, "kein wildgrain (alter Stand)")
		await close_world(w)
		return
	w.player.set_physics_process(false)
	await go_to_grass(w)
	var wg = w.wildgrain
	var inv: Inventory = w.inventory
	check("Welt: Wildkorn im Fenster um den Spieler (>= 20 Bueschel)", wg.members().size() >= 20, "%d" % wg.members().size())
	# --- Jahreszeiten: je 20 Bueschel ueber den echten Weg (E), jedes Buschel einmal
	var used := {}
	var seasons := {0: "Fruehling", 1: "Sommer", 2: "Herbst", 3: "Winter"}
	for idx in [1, 2, 0, 3]:
		await set_season(w, idx)
		var got_grain := 0
		var got_seed := 0
		var tried := 0
		var keys20 := []
		var attempts := 0
		while tried < 20 and attempts < 80:
			attempts += 1
			var m := await stand_by(w, [], used, idx in [1, 2])
			if m.is_empty():
				break
			used[m["key"]] = true
			var win: Dictionary = w.interact.winner
			var tk := str(win.get("target", ""))
			if idx in [1, 2]:
				if str(win.get("text", "")) != "Wildkorn ernten" or not tk.begins_with("wildkorn"):
					continue   # ein Baum oder Busch daneben ist naeher: dieses Buschel gilt nicht
				used[tk.substr(8)] = true
			var g0 := inv.count(&"grain")
			var s0 := inv.count(&"seed")
			await key_e()
			got_grain += inv.count(&"grain") - g0
			got_seed += inv.count(&"seed") - s0
			tried += 1
			if idx in [1, 2]:
				keys20.append(tk.substr(8))
		var want := 20 if idx in [1, 2] else 0
		check("Saison %s: E an 20 Bueschel gibt %d Korn und %d Saatgut" % [seasons[idx], want, want], tried == 20 and got_grain == want and got_seed == want, "%d geprueft, Korn %d, Saatgut %d" % [tried, got_grain, got_seed])
		var mm_ripe: int = wg._ripe.multimesh.instance_count
		var mm_green: int = wg._green.multimesh.instance_count
		var mm_stub: int = wg._stub.multimesh.instance_count
		print("METRIC Instanzen %s: reif %d, gruen %d, Stoppeln %d" % [seasons[idx], mm_ripe, mm_green, mm_stub])
		if idx == 3:
			check("Saison Winter: nichts im Gras (0 Instanzen)", mm_ripe + mm_green + mm_stub == 0, "%d" % (mm_ripe + mm_green + mm_stub))
		if idx == 0:
			check("Saison Fruehling: gruene Halme stehen (Instanzen), keine reifen", mm_green > 0 and mm_ripe == 0, "gruen %d, reif %d" % [mm_green, mm_ripe])
		if idx in [1, 2]:
			var stubs := keys20.filter(func(k): return wg.state_of(k) == 3).size()
			check("Saison %s: die 20 geernteten sind Stoppeln (Zustand) und im Fenster stehen Stoppeln-Instanzen" % seasons[idx], stubs == 20 and mm_stub > 0, "%d von 20, %d Stoppeln-Instanzen im Fenster" % [stubs, mm_stub])
	# --- Ernte genau, Stoppeln, Nachwachsen nach 2 Spieltagen (+-2 h), Zaehlung ueber zwei Ernten
	await set_season(w, 2, 0.5)   # Anfang Herbst: die naechsten zwei Tage bleiben Herbst
	wg.taken.clear()
	wg._dirty = true
	await frames(3)
	var m := await stand_by(w, [], {})
	var key: String = m["key"]
	for o: Dictionary in wg.members():   # Nachbarn in 5 m als eben geerntet vermerken: nur dieses Buschel ist erreichbar
		if o["key"] != key and Vector2(o["pos"].x - m["pos"].x, o["pos"].z - m["pos"].z).length() < 5.0:
			wg.taken[o["key"]] = w.time_of_day.total_hours() / 24.0
	var t0: float = w.time_of_day.total_hours()
	var g0 := inv.count(&"grain")
	var s0 := inv.count(&"seed")
	await key_e()
	check("Ernte ueber E: genau 1 Korn + 1 Saatgut", inv.count(&"grain") == g0 + 1 and inv.count(&"seed") == s0 + 1, "Korn %d -> %d, Saatgut %d -> %d" % [g0, inv.count(&"grain"), s0, inv.count(&"seed")])
	check("Nach der Ernte: Stoppeln (abgeerntet)", wg.state_of(key) == 3, "Zustand %d" % wg.state_of(key))
	await key_e()
	check("Zweites E am selben Buschel gibt nichts", inv.count(&"grain") == g0 + 1, "Korn %d" % inv.count(&"grain"))
	set_clock(w, t0 + 48.0 - 2.0)
	await frames(4)
	check("2 Tage minus 2 Stunden nach der Ernte: noch Stoppeln", wg.state_of(key) == 3 and not wg.is_ripe(key), "")
	await key_e()
	check("... und E gibt noch nichts", inv.count(&"grain") == g0 + 1, "Korn %d" % inv.count(&"grain"))
	set_clock(w, t0 + 48.0 + 2.0)
	await frames(4)
	check("2 Tage plus 2 Stunden nach der Ernte: wieder reif", wg.state_of(key) == 2 and wg.is_ripe(key), "")
	await key_e()
	check("Zweite Ernte nach dem Nachwachsen: insgesamt 2 Korn + 2 Saatgut", inv.count(&"grain") == g0 + 2 and inv.count(&"seed") == s0 + 2, "Korn %d, Saatgut %d (Start %d/%d)" % [inv.count(&"grain"), inv.count(&"seed"), g0, s0])
	# --- Spielstand
	var st: Dictionary = wg.state()
	var d: Dictionary = w.save_dict()
	check("Spielstand: geerntetes Wildkorn (Frist laeuft) steht im Spielstand", d.has("wildkorn") and (d["wildkorn"] as Dictionary).has(key), str((d.get("wildkorn", {}) as Dictionary).size()))
	wg.taken.clear()
	wg.restore(st)
	check("Spielstand: nach dem Laden ist das Buschel noch Stoppeln", wg.state_of(key) == 3, "")
	# --- Beet ohne Holz
	inv.items.clear()
	inv.add(&"fiber", 3)
	var list := []
	for i in 6:
		list.append("probe:%d" % i)
	w.knowledge.restore(list)   # Wissensstufe 1: das Feld ist freigeschaltet
	var c0: Vector3 = w.player.global_position
	# Gegenprobe zuerst: nur Holz (5), keine Faser -> an jedem Platz scheitert das Setzen; auf mindestens einem Platz an den Kosten ("Fehlt")
	inv.items.clear()
	inv.add(&"wood", 5)
	var refused_cost := false
	var placed_wood := false
	for r in range(8, 120, 6):
		for k in 24:
			var a := float(k) * TAU / 24.0
			var cand := Vector3(c0.x + cos(a) * r, 0, c0.z + sin(a) * r)
			cand.y = w.terrain.height_at(cand.x, cand.z)
			if w.terrain.above_water_at(cand.x, cand.z) < 3.0:
				continue
			var u: int = w.builder.place(&"field", cand, 0)
			placed_wood = placed_wood or u >= 0
			refused_cost = refused_cost or "ehlt" in w.builder.message
	check("Beet: Gegenprobe - mit nur Holz (5) und keiner Faser nicht baubar (Meldung 'Fehlt ...')", refused_cost and not placed_wood and inv.count(&"wood") == 5, "Kosten abgelehnt %s, gesetzt %s, Holz %d" % [refused_cost, placed_wood, inv.count(&"wood")])
	inv.items.clear()
	inv.add(&"fiber", 3)
	var cnt: int = w.builder.pieces.size()
	var uid := -1
	for r in range(8, 300, 6):   # ersten Platz in Ringen suchen, an dem sich ein Feld setzen laesst (<= 20 Grad)
		for k in 24:
			var a := float(k) * TAU / 24.0
			var cand := Vector3(c0.x + cos(a) * r, 0, c0.z + sin(a) * r)
			cand.y = w.terrain.height_at(cand.x, cand.z)
			if w.terrain.above_water_at(cand.x, cand.z) < 3.0:
				continue
			uid = w.builder.place(&"field", cand, 0)
			if uid >= 0:
				break
		if uid >= 0:
			break
	check("Beet: Feld ist mit 0 Holz und 3 Faser baubar (Faser danach 0, Holz 0)", uid >= 0 and w.builder.pieces.size() == cnt + 1 and inv.count(&"fiber") == 0 and inv.count(&"wood") == 0, "uid %d, Faser %d, Holz %d, Meldung '%s'" % [uid, inv.count(&"fiber"), inv.count(&"wood"), w.builder.message])
	# --- export_for_hub
	var t0u := Time.get_ticks_usec()
	var ce: Array = w.creatures.export_for_hub()
	var pe: Array = w.ponies.export_for_hub()
	var ms := (Time.get_ticks_usec() - t0u) / 1000.0
	check("export_for_hub <= 400 ms je Segment", ms <= 400.0, "%.0f ms (%d Kreaturen)" % [ms, ce.size()])
	await close_world(w)

# ---------------------------------------------------------------- Bild

func gold_mask(img: Image) -> Array:
	var out := []
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.s >= 0.5 and c.v >= 0.45 and c.h * 360.0 >= 36.0 and c.h * 360.0 <= 64.0:
				out.append(Vector2i(x, y))
	return out

func shot() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Spieler `dist` m vom Buschel, Blick darauf (freie Sicht, trocken); false, wenn keine Richtung frei ist.
func look_at_tuft(w: Node, tp: Vector3, dist: float) -> bool:
	var p: PlayerController = w.player
	var target := tp + Vector3(0, 0.55, 0)
	for k in 16:
		var a := float(k) * TAU / 16.0
		var q := Vector3(tp.x + sin(a) * dist, 0.0, tp.z + cos(a) * dist)
		q.y = w.terrain.height_at(q.x, q.z) + 1.7
		var clear: bool = w.terrain.above_water_at(q.x, q.z) > 0.5
		for t in range(1, 20):
			var m := Vector3(q.x, q.y, q.z).lerp(target, float(t) / 20.0)
			if w.terrain.height_at(m.x, m.z) > m.y - 0.2:
				clear = false
				break
		if clear:
			p.global_position = Vector3(q.x, q.y - 1.6, q.z)
			var dxz := Vector2(target.x - q.x, target.z - q.z)
			p.yaw = atan2(-dxz.x, -dxz.y)
			p.rotation.y = p.yaw
			p.pitch = atan2(target.y - q.y, dxz.length())
			p.camera.rotation.x = p.pitch
			return true
	return false

func rect_around(w: Node, tp: Vector3, half_px: int) -> Rect2i:
	var tr := root.get_final_transform()
	var q: Vector2 = tr * w.player.camera.unproject_position(tp + Vector3(0, 0.45, 0))
	return Rect2i(int(q.x) - half_px, int(q.y) - half_px, half_px * 2, half_px * 2)

func picture_part() -> void:
	var w := await open_world(1337)
	if w == null:
		return
	if WG == null or w.get("wildgrain") == null:
		check("Bild: Wildkorn vorhanden", false, "alter Stand")
		await close_world(w)
		return
	w.player.set_physics_process(false)
	await go_to_grass(w)
	await set_season(w, 1, 12.0, true)
	var wg = w.wildgrain
	var out := OS.get_environment("T407_BILDER")
	var tried := 0
	var good := []
	var hues := []
	var shots_saved := false
	for m: Dictionary in wg.members():
		if tried >= 6:
			break
		var tp: Vector3 = m["pos"]
		if not look_at_tuft(w, tp, 8.0):
			continue
		tried += 1
		await frames(4)
		var with_img := await shot()
		wg.visible = false
		await frames(3)
		var without_img := await shot()
		wg.visible = true
		var r := rect_around(w, tp, 55)
		var gw := gold_mask(with_img).filter(func(v: Vector2i): return r.has_point(v))
		var gwo := gold_mask(without_img).filter(func(v: Vector2i): return r.has_point(v))
		var base := {}
		for v in gwo:
			base[v] = true
		var fresh := gw.filter(func(v: Vector2i): return not base.has(v))
		var hsum := 0.0
		for v: Vector2i in fresh:
			hsum += with_img.get_pixel(v.x, v.y).h * 360.0
		var hmean := hsum / maxf(float(fresh.size()), 1.0)
		print("METRIC Buschel %s aus 8 m: %d goldene Pixel mit, %d ohne Wildkorn, neu %d, Farbton %.0f Grad" % [m["key"], gw.size(), gwo.size(), fresh.size(), hmean])
		good.append(fresh.size())
		hues.append(hmean)
		if out != "" and not shots_saved:
			with_img.save_png(out.path_join("t407_wildkorn_8m.png"))
			without_img.save_png(out.path_join("t407_ohne_wildkorn_8m.png"))
			shots_saved = true
	check("Bild: %d Bueschel aus 8 m mit freier Sicht geprueft" % tried, tried >= 5, "%d" % tried)
	good.sort()
	check("Bild: aus 8 m >= 60 goldene Pixel je Buschel (neu gegenueber ohne Wildkorn)", tried >= 5 and good[0] >= 60, "kleinster Wert %s, alle %s" % [str(good[0]) if not good.is_empty() else "-", str(good)])
	var hok := hues.all(func(h): return h >= 40.0 and h <= 60.0)
	check("Bild: Farbton der Pixel 40-60 Grad", tried >= 5 and hok, str(hues.map(func(h): return snappedf(h, 0.1))))
	# Stoppeln: geerntetes Buschel ohne Gold
	var m2: Dictionary = wg.members()[0]
	var tp2: Vector3 = m2["pos"]
	var seen_ok := look_at_tuft(w, tp2, 6.0)
	await frames(4)
	var before := await shot()
	for o: Dictionary in wg.members():   # die ganze Gruppe (Nachbarn in 4 m) ernten
		if Vector2(o["pos"].x - tp2.x, o["pos"].z - tp2.z).length() <= 4.0:
			wg.harvest(o["key"])
	await frames(4)
	var after := await shot()
	var r2 := rect_around(w, tp2, 32)
	var gb := gold_mask(before).filter(func(v: Vector2i): return r2.has_point(v)).size()
	var ga := gold_mask(after).filter(func(v: Vector2i): return r2.has_point(v)).size()
	print("METRIC Stoppeln: goldene Pixel vorher %d, nachher %d" % [gb, ga])
	check("Bild: nach der Ernte Stoppeln - Gold im Rahmen um mindestens 80 %% weniger", seen_ok and gb >= 40 and ga <= int(0.2 * float(gb)), "%d -> %d" % [gb, ga])
	# Fruehling: gruen, kein Gold
	await set_season(w, 0, 12.0, true)
	wg.taken.clear()
	wg._dirty = true
	await frames(4)
	var spring := await shot()
	var gs := gold_mask(spring).filter(func(v: Vector2i): return r2.has_point(v)).size()
	check("Bild: im Fruehling kein Gold im Rahmen (gruene Halme)", gs <= int(0.2 * float(maxi(gb, 1))), "%d Pixel (Sommer %d)" % [gs, gb])
	await close_world(w)

# ---------------------------------------------------------------- Zeit

func frame_ms(n: int) -> float:
	var v := []
	await RenderingServer.frame_post_draw
	var t := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var t2 := Time.get_ticks_usec()
		v.append((t2 - t) / 1000.0)
		t = t2
	v.sort()
	return v[v.size() / 2]

func time_part() -> void:
	var w := await open_world(1337)
	if w == null:
		return
	if WG == null or w.get("wildgrain") == null:
		check("Zeit: Wildkorn vorhanden", false, "alter Stand")
		await close_world(w)
		return
	w.player.set_physics_process(false)
	await go_to_grass(w)
	await set_season(w, 1, 12.0, true)
	var wg = w.wildgrain
	# Blick auf die dichteste Stelle des Fensters
	var best: Dictionary = wg.members()[0]
	look_at_tuft(w, best["pos"], 9.0)
	await frames(10)
	var copies := 8   # llvmpipe rauscht 1-5 %: das reife Gold 8 x zusaetzlich zeichnen, Kosten = Delta / 9
	var extra: Array[Node] = []
	for i in copies:
		var c: Node = wg._ripe.duplicate()
		wg.add_child(c)
		extra.append(c)
	await frames(10)
	var diffs := []
	var offs := []
	var ons := []
	var noise := []
	for cyc in 7:
		wg.visible = true
		wg.set_process(true)
		var on := await frame_ms(8)
		wg.visible = false
		wg.set_process(false)
		var off_a := await frame_ms(8)
		var off_b := await frame_ms(8)
		diffs.append(on - (off_a + off_b) * 0.5)
		noise.append(off_b - off_a)
		ons.append(on)
		offs.append((off_a + off_b) * 0.5)
	wg.visible = true
	wg.set_process(true)
	diffs.sort()
	noise.sort()
	offs.sort()
	ons.sort()
	var frame: float = offs[offs.size() / 2]
	var d: float = float(diffs[diffs.size() / 2]) / float(copies + 1)
	for c in extra:
		c.queue_free()
	print("METRIC Bildzeit: Bild %.0f ms (ohne Wildkorn) / %.0f ms (mit 9 Zeichnungen); Delta je Zeichnung %.1f ms = %.2f %%; Gegenprobe aus/aus %.1f ms; %d Bueschel im Fenster" % [frame, ons[ons.size() / 2], d, d / frame * 100.0, absf(noise[noise.size() / 2]), wg.members().size()])
	check("Bildzeit: Wildkorn im Gras kostet <= 3 %", d / frame * 100.0 <= 3.0, "%.2f %%" % (d / frame * 100.0))
	var t0 := Time.get_ticks_usec()
	for i in 20:
		wg.update(w.player.global_position + Vector3(30.0 * float(i % 2), 0, 0), true)
	var ms := float(Time.get_ticks_usec() - t0) / 20000.0
	print("METRIC Fensterwechsel (alle 25 m Weg): %.1f ms" % ms)
	check("Codeanteil: Fensterwechsel (Erzeugen + MultiMesh) <= 30 ms", ms <= 30.0, "%.1f ms" % ms)
	await close_world(w)
