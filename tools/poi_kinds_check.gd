extends SceneTree

## T403: vier neue Ortsarten (Fischerhuette, Einsiedlerhuette, Signalstein, Schiffswrack). Teile (Argument):
##   regeln: zwoelf 10-km-Welten, nur die Regeln des Tickets, Stichprobe >= 50 Orte je Art
##   daten: drei Seeds, 1,1-km- und 10-km-Welt: jede Art vorhanden (10 km: je >= 3), Grenzen (Wrack/Insel, Signal/Insel, Abstaende, Hoehen, Meeresabstand),
##          Determinismus, Bestand (Ruinen/Landmarken/Zusatzpunkte) unveraendert
##   welt:  echte Welt: Fund ueber E (Zaehlung genau einmal, neun Gueter), Nachwachsen nach 2 Tagen (1,9 -> nein, 2,0 -> ja), Spielstand, Nachzug in eine
##          bestehende Welt (Module vorher/nachher gleich, Gelaendehash gleich), Signalfeuer nur im Dunkeln, export_for_hub
##   zeit:  Bildzeit der neuen Orte im Bild (12 Kopien eines Ortes an/aus/aus, Median der Paardifferenzen) und Codeanteil je Bild (Pois._process)
##   bild:  Karte (Symbole >= 40 Pixel, Farben unterscheidbar, Namen ueberlappen kein Symbol), Signalfeuer nachts im Bild, Huetten im Bild (unter Xvfb)
## Die Inselzaehlung hier ist eigener Code (30-m-Raster, Land = Boden ueber dem Meeresspiegel), nicht die der Erzeugung (55 m, flaches Wasser zaehlt als Land).
var fails := 0
const SEEDS := [1337, 42, 9001]
const KINDS: Array[StringName] = [&"fisher", &"hermit", &"signal", &"wreck"]
const SAVE := "user://t403_check.json"
const NAMES := {&"fisher": "Fischerhuette", &"hermit": "Einsiedlerhuette", &"signal": "Signalstein", &"wreck": "Schiffswrack"}
## Der alte Stand (Gegenprobe) kennt weder Places noch Ruins.places: dynamisch zugreifen, damit die Datenpruefung dort laeuft und rot wird.
var PL: GDScript = load("res://scripts/places.gd") if FileAccess.file_exists("res://scripts/places.gd") else null
var RU: GDScript = load("res://scripts/ruins.gd")

func place_colors() -> Dictionary:
	return (load("res://scripts/map_view.gd") as GDScript).get_script_constant_map().get("PLACE_COLORS", {})

static func places_of(r: Ruins) -> Array:
	var v: Variant = r.get("places")
	return v if v != null else []

func with_places(on: bool) -> void:
	RU.set("with_places", on)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

static func xz(s: Dictionary) -> Vector2:
	return Vector2(s["pos"].x, s["pos"].z)

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	match args[0] if args.size() > 0 else "daten":
		"daten":
			data_part()
		"regeln":
			data_part([&"archipel_gross"], range(2000, 2012), true)
		"welt":
			await world_part()
		"bild":
			await picture_part()
		"zeit":
			await time_part()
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

## Inselnummern in 30-m-Raster (8 Nachbarn, Land = Boden ueber dem Meeresspiegel). Gibt eine Funktion Punkt -> Nummer.
func island_labels(f: HeightField) -> Callable:
	var size := f.config.size_m
	var step := 30.0
	var n := int(ceil(size / step))
	var lab := PackedInt32Array()
	lab.resize(n * n)
	var land := PackedByteArray()
	land.resize(n * n)
	for j in n:
		for i in n:
			land[j * n + i] = 1 if f.above_water_at((float(i) + 0.5) * step - size * 0.5, (float(j) + 0.5) * step - size * 0.5) > 0.0 else 0
	var next := 0
	for s in n * n:
		if land[s] == 0 or lab[s] != 0:
			continue
		next += 1
		lab[s] = next
		var st: Array[int] = [s]
		while not st.is_empty():
			var u: int = st.pop_back()
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					var vx := u % n + dx
					var vy := u / n + dy
					if vx < 0 or vy < 0 or vx >= n or vy >= n:
						continue
					if land[vy * n + vx] == 1 and lab[vy * n + vx] == 0:
						lab[vy * n + vx] = next
						st.append(vy * n + vx)
	return func(p: Vector2) -> int:
		var ci := clampi(int(floor((p.x + size * 0.5) / step)), 0, n - 1)
		var cj := clampi(int(floor((p.y + size * 0.5) / step)), 0, n - 1)
		for r in 3:   # liegt der Punkt in einer Wasserzelle, zaehlt die naechste Landzelle
			for dy in range(-r, r + 1):
				for dx in range(-r, r + 1):
					var x := ci + dx
					var y := cj + dy
					if x >= 0 and y >= 0 and x < n and y < n and lab[y * n + x] != 0:
						return lab[y * n + x]
		return 0

## Naechster Meerpunkt (offenes Meer, wie Places.is_sea) im Umkreis `r`, gesucht auf einem 7-m-Raster (die Erzeugung tastet mit 8 m und Strahlen ab).
func nearest_sea(f: HeightField, isl: Dictionary, c: Vector2, r: float, step := 7.0) -> float:
	var best := INF
	var k := int(ceil(r / step))
	for dz in range(-k, k + 1):
		for dx in range(-k, k + 1):
			var q := c + Vector2(float(dx), float(dz)) * step
			var d := q.distance_to(c)
			if d < best and d <= r and PL.call("is_sea", f, isl, q.x, q.y):
				best = d
	return best

## Regeln des Tickets je Welt. `light`: nur die Regeln (ohne Bestandsvergleich und Determinismus) - fuer die grosse Stichprobe.
func data_part(presets: Array = [&"klein", &"archipel_gross"], seeds: Array = SEEDS, light := false) -> void:
	var worst_gen := 0.0
	var big := {}
	for preset: StringName in presets:
		var sample := {}   # Art -> Zahl geprueft (Stichprobe bis 50)
		for sd in seeds:
			var f := field_for(preset, sd)
			var t0 := Time.get_ticks_msec()
			var r := gen(f, sd)
			var base: Ruins = null
			if not light:
				with_places(false)
				base = gen(f, sd)   # derselbe Stand ohne die neuen Orte (Bestand)
				with_places(true)
			var tag := "%s %d" % [preset, sd]
			var isl: Dictionary = PL.call("island_grid", f) if PL != null else {}
			var lab := island_labels(f)
			var by := {}
			for k in KINDS:
				by[k] = places_of(r).filter(func(s): return s["kind"] == k)
			var minimum := 3 if preset == &"archipel_gross" else 1
			for k in KINDS:
				check("%s: %s vorhanden (mindestens %d)" % [tag, NAMES[k], minimum], (by[k] as Array).size() >= minimum, "%d" % (by[k] as Array).size())
			# je Insel
			var per := {}
			for k: StringName in [&"wreck", &"signal"]:
				for s in by[k]:
					var key := "%s:%d" % [k, lab.call(xz(s))]
					per[key] = int(per.get(key, 0)) + 1
			var max_wreck := 0
			var max_signal := 0
			for key in per:
				if str(key).begins_with("wreck"):
					max_wreck = maxi(max_wreck, int(per[key]))
				else:
					max_signal = maxi(max_signal, int(per[key]))
			check("%s: Wrack <= 1 je Insel, Signalstein <= 2 je Insel" % tag, max_wreck <= 1 and max_signal <= 2, "Wrack max %d, Signal max %d (%d Inseln besetzt)" % [max_wreck, max_signal, per.size()])
			# Abstaende
			var huts: Array = (by[&"fisher"] as Array) + (by[&"hermit"] as Array)
			var hut_min := INF
			for i in huts.size():
				for j in range(i + 1, huts.size()):
					hut_min = minf(hut_min, xz(huts[i]).distance_to(xz(huts[j])))
			var wr_min := INF
			for i in (by[&"wreck"] as Array).size():
				for j in range(i + 1, (by[&"wreck"] as Array).size()):
					wr_min = minf(wr_min, xz(by[&"wreck"][i]).distance_to(xz(by[&"wreck"][j])))
			check("%s: Huetten >= 200 m auseinander, Wracks >= 400 m" % tag, hut_min >= 200.0 and wr_min >= 400.0, "Huetten %.0f m (%d), Wracks %.0f m (%d)" % [hut_min, huts.size(), wr_min, (by[&"wreck"] as Array).size()])
			# Hoehen und Meeresabstand
			var fisher_ok := true
			var fisher_max := 0.0
			var coast_far := 0.0
			var boat_ok := true
			var boat_txt := ""
			for s in by[&"fisher"]:
				var a := f.above_water_at(s["pos"].x, s["pos"].z)
				fisher_max = maxf(fisher_max, a)
				fisher_ok = fisher_ok and a <= 25.0 and a >= 0.0
				var d_hut := minf(nearest_sea(f, isl, xz(s), 45.0, 2.0), 999.0)
				coast_far = maxf(coast_far, d_hut)
				var boat: Array = (s["wood"] as Array).filter(func(b): return b.get("part", "") == "boat")
				var bc := Vector2.ZERO
				for b in boat:
					bc += Vector2(b["c"].x, b["c"].z) / float(boat.size())
				var d_boat := minf(nearest_sea(f, isl, bc, 45.0, 2.0), 999.0)
				boat_ok = boat_ok and boat.size() >= 5 and d_boat < d_hut
				boat_txt += "%.0f>%.0f " % [d_hut, d_boat]
			var n_f: int = (by[&"fisher"] as Array).size()
			check("%s: Fischerhuette <= 25 m ueber Wasser und an der Kueste (Meer <= 35 m)" % tag, fisher_ok and coast_far <= 35.0, "%d Stueck, hoechstens %.1f m ueber Wasser, Meer in %.0f m" % [n_f, fisher_max, coast_far])
			check("%s: Fischerhuette: Bootsplatz (Boot >= 5 Teile) liegt dem Meer naeher als die Huette (Meeresabstand Huette>Boot: %s)" % [tag, boat_txt.strip_edges()], boat_ok, "")
			var hermit_min := INF
			var hermit_h := Vector2(1e9, -1e9)
			for s in by[&"hermit"]:
				hermit_min = minf(hermit_min, nearest_sea(f, isl, xz(s), 260.0))
				var a := f.above_water_at(s["pos"].x, s["pos"].z)
				hermit_h = Vector2(minf(hermit_h.x, a), maxf(hermit_h.y, a))
			check("%s: Einsiedlerhuette >= 200 m vom Meer, 5-60 m hoch" % tag, hermit_min >= 200.0 and hermit_h.x >= 5.0 and hermit_h.y <= 60.0, "naechstes Meer %.0f m, Hoehe %.0f-%.0f m" % [hermit_min, hermit_h.x, hermit_h.y])
			var sig_min := 1e9
			for s in by[&"signal"]:
				sig_min = minf(sig_min, f.above_water_at(s["pos"].x, s["pos"].z))
			check("%s: Signalstein auf Huegeln ab 80 m" % tag, sig_min >= 80.0, "niedrigster %.0f m" % sig_min)
			var wr_h := Vector2(1e9, -1e9)
			for s in by[&"wreck"]:
				var a := f.above_water_at(s["pos"].x, s["pos"].z)
				wr_h = Vector2(minf(wr_h.x, a), maxf(wr_h.y, a))
			check("%s: Wrack am Strand (0-3 m ueber Wasser)" % tag, wr_h.x >= 0.0 and wr_h.y <= 3.0, "%.1f-%.1f m" % [wr_h.x, wr_h.y])
			# Abstand zu allem anderen, Start, Bestand
			var others: Array = base.all_sites() if base != null else r.all_sites().filter(func(q): return not NAMES.has(q["kind"]) if q.has("kind") else true)
			var other_min := INF
			for s in places_of(r):
				for o in others:
					other_min = minf(other_min, xz(s).distance_to(xz(o)))
			var sp := f.find_spawn()
			var spawn_min := INF
			for s in places_of(r):
				spawn_min = minf(spawn_min, xz(s).distance_to(sp))
			check("%s: neue Orte >= 60 m von jedem anderen Punkt, >= 100 m vom Start" % tag, other_min >= 60.0 and spawn_min >= 100.0, "%.0f m / %.0f m" % [other_min, spawn_min])
			var same := true
			var core: Array = base.all_sites() if base != null else []
			var core2: Array = r.all_sites().filter(func(q): return not NAMES.has(q["kind"]) if q.has("kind") else true)
			same = core.size() == core2.size()
			for i in mini(core.size(), core2.size()):
				same = same and xz(core[i]).is_equal_approx(xz(core2[i])) and str(core[i]["id"]) == str(core2[i]["id"]) and core[i]["fund"] == core2[i]["fund"] and core[i]["walls"] == core2[i]["walls"]
			if not light:
				check("%s: Ruinen, Landmarken und Zusatzpunkte unveraendert (%d Stueck, gleiche Lage, Mauern, Fundstuecke)" % [tag, core.size()], same and places_of(base).is_empty(), "")
			var again := r if light else gen(f, sd)
			var det := places_of(again).size() == places_of(r).size()
			for i in mini(places_of(again).size(), places_of(r).size()):
				det = det and str(places_of(again)[i]["id"]) == str(places_of(r)[i]["id"]) and xz(places_of(again)[i]).is_equal_approx(xz(places_of(r)[i])) and places_of(again)[i]["goods"] == places_of(r)[i]["goods"]
			if not light:
				check("%s: deterministisch (gleicher Seed, gleiche Orte und Gueter)" % tag, det, "%d Orte" % places_of(r).size())
			var geo := true   # jede Art: eigene Form (Anzahl Teile) und Gueter wie im Ticket
			var shapes := {}
			for s in places_of(r):
				var k: StringName = s["kind"]
				var parts: int = (s["walls"] as Array).size() + (s["wood"] as Array).size() + (s["rubble"] as Array).size()
				shapes[k] = parts
				geo = geo and parts >= 8
				var items := {}
				for g: Dictionary in s["goods"]:
					if g.has("item"):
						items[g["item"]] = int(g["n"])
				match k:
					&"fisher":
						geo = geo and items.get(&"fishnet", 0) == 1 and (items.get(&"jerky", 0) == 2 or items.get(&"salt", 0) == 2)
					&"hermit":
						geo = geo and items.get(&"herbs", 0) == 3 and s["goods"].any(func(g): return g.has("note"))
					&"signal":
						geo = geo and items.get(&"coal", 0) == 3 and s["goods"].any(func(g): return g.get("reveal", 0.0) == 300.0) and s.has("fire")
					_:
						var crate := 0
						for m: StringName in [&"wood", &"stone", &"fiber"]:
							crate += int(items.get(m, 0))
						geo = geo and items.get(&"plank", 0) == 4 and items.get(&"rope", 0) == 2 and crate >= 3 and crate <= 6
			check("%s: jede Art mit eigener Form (>= 8 Teile) und den Gueter des Tickets" % tag, geo, str(shapes))
			worst_gen = maxf(worst_gen, (Time.get_ticks_msec() - t0) / 1000.0)
			for k in KINDS:
				sample[k] = int(sample.get(k, 0)) + (by[k] as Array).size()
			f.free()
		print("METRIC Stichprobe %s: %s Orte je Art geprueft" % [preset, str(sample)])
		if light:
			var low := KINDS.filter(func(k): return int(sample.get(k, 0)) < 50)
			check("Stichprobe >= 50 Orte je Art ueber %d Welten (%s): %s" % [seeds.size(), preset, str(sample)], low.is_empty(), "zu wenig: %s" % str(low))
	print("METRIC Erzeugung samt Pruefung je Welt hoechstens %.1f s" % worst_gen)
	# Zahl der Orte je Art ueber alle Seeds (Stichprobe >= 50 gibt es erst in der 10-km-Welt zusammen: Orte je Art siehe METRIC oben)

# ---------------------------------------------------------------- Welt

func open_world(preset: String, sd: int, pending := {}) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", preset, "--seed", str(sd)])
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

func stand_at(w: Node, r: Vector3) -> void:
	var p: PlayerController = w.player
	p.global_position = Vector3(r.x, w.terrain.height_at(r.x, r.z) + 0.2, r.z)
	p.velocity = Vector3.ZERO
	await frames(3)
	await physics_frame

func stock(w: Node) -> Dictionary:
	var d: Dictionary = w.inventory.items.duplicate()
	for tid in w.hand.owned:   # T412: Werkzeuge (Fischernetz) liegen im Handplatz, zaehlen hier aber als Gut
		d[tid] = 1
	return d

func delta(a: Dictionary, b: Dictionary) -> Dictionary:
	var out := {}
	for k in b:
		var d := int(b[k]) - int(a.get(k, 0))
		if d != 0:
			out[k] = d
	return out

func want_of(s: Dictionary) -> Dictionary:
	var out := {}
	for g: Dictionary in s["goods"]:
		if g.has("item"):
			out[g["item"]] = int(g["n"])
	return out

func terrain_hash(w: Node) -> int:
	var a := []
	for j in 24:
		for i in 24:
			a.append(snappedf(w.terrain.height_at(-500.0 + float(i) * 43.0, -500.0 + float(j) * 43.0), 0.001))
	return hash(a)

func find_text(n: Node, needle: String) -> bool:
	if n is Label and (n as Label).text.contains(needle):
		return true
	for c in n.get_children():
		if find_text(c, needle):
			return true
	return false

func world_part() -> void:
	var w := await open_world("klein", 1337)
	if w == null:
		return
	var sites: Array = w.ruins.places
	var by := {}
	for k in KINDS:
		by[k] = sites.filter(func(s): return s["kind"] == k)
		check("Welt: %s als Netz in der Szene (Mesh) und entdeckbar" % NAMES[k], (by[k] as Array).size() > 0 and w.pois.get_node_or_null(NodePath(str((by[k] as Array)[0]["id"]))) != null, "")
	# --- Meldung beim Entdecken: jede Ortsart mit eigenem Text, nie "Eine Ruine"
	for k in KINDS:
		var s0: Dictionary = (by[k] as Array)[0]
		var n0: int = w.finds.log.size()
		w.pois.poll_discovery(s0["pos"])
		await frames(2)
		var texts: Array = w.finds.log.slice(n0)
		w.finds._queue.clear()
		var want_txt: String = PL.FOUND[k] if PL != null and PL.get("FOUND") != null else "?"
		check("Meldung %s: eigener Text \"%s\", nicht die Ruinenmeldung" % [NAMES[k], want_txt], texts == [want_txt], str(texts))
	var all_txt := {}
	for k in KINDS:
		all_txt[PL.FOUND[k]] = true
	check("Meldungen der vier Ortsarten sind voneinander und von der Ruine verschieden", all_txt.size() == 4 and not all_txt.has("Eine Ruine - hier liegt etwas"), str(all_txt.keys()))
	var t0 := Time.get_ticks_usec()
	var ce: Array = w.creatures.export_for_hub()
	var t1 := Time.get_ticks_usec()
	var pe: Array = w.ponies.export_for_hub()
	var t2 := Time.get_ticks_usec()
	print("METRIC export_for_hub: Kreaturen %.0f ms (%d), Ponys %.0f ms (%d)" % [(t1 - t0) / 1000.0, ce.size(), (t2 - t1) / 1000.0, pe.size()])
	check("export_for_hub <= 400 ms je Segment (Kreaturen + Ponys)", (t2 - t0) / 1000.0 <= 400.0, "%.0f ms" % ((t2 - t0) / 1000.0))
	var tod: TimeOfDay = w.time_of_day
	# --- neun Gueter ueber den echten Weg (E), genau einmal
	var total := {}
	var seen_goods := {}
	for k in KINDS:
		var s: Dictionary = (by[k] as Array)[0]
		w.pois.poll_discovery(s["pos"])
		await stand_at(w, s["relic"])
		var before := stock(w)
		var rev0: int = w.explore_map.revealed_count()
		var heard := []
		var cb := func(_id, goods, _pos): heard.append(goods)
		w.pois.goods_taken.connect(cb)
		await key_e()
		var d1 := delta(before, stock(w))
		var rev1: int = w.explore_map.revealed_count()
		await key_e()
		await key_e()
		var d2 := delta(before, stock(w))
		w.pois.goods_taken.disconnect(cb)
		var want := want_of(s)
		if k == &"wreck":   # Kiste: Holz/Stein/Faser zusammen 3-6
			var crate := 0
			for m: StringName in [&"wood", &"stone", &"fiber"]:
				crate += int(d1.get(m, 0))
				want.erase(m)
				d1.erase(m)
			check("Fund %s: Kiste liefert 3-6 Holz/Stein/Faser" % NAMES[k], crate >= 3 and crate <= 6, "%d" % crate)
			d2.erase(&"wood")
			d2.erase(&"stone")
			d2.erase(&"fiber")
		check("Fund %s: genau die Gueter des Tickets, einmal (%s)" % [NAMES[k], str(want)], d1 == want and heard.size() == 1, "bekam %s, Signale %d" % [str(d1), heard.size()])
		check("Fund %s: E zweimal mehr nimmt nichts mehr" % NAMES[k], d2 == want, "gesamt %s" % str(d2))
		for key in d1:
			total[key] = int(total.get(key, 0)) + int(d1[key])
		seen_goods[k] = d1
		if k == &"hermit":
			await frames(3)
			check("Fund Einsiedlerhuette: Notiz erscheint als Meldung im Bild-Text", find_text(w.ui, "Notiz:"), "")
		if k == &"signal":
			check("Fund Signalstein: Karte der Umgebung deckt 300 m auf (Zellen)", rev1 > rev0 + 20, "%d neue Zellen" % (rev1 - rev0))
		check("Fund %s: Vorratskorb verschwindet nach dem Nehmen" % NAMES[k], not (w.pois._goods_nodes[s["id"]] as Node3D).visible, "")
	check("Neun Gueter zusammen im Gepaeck (Netz, Trockenfleisch/Salz, Kraeuter, Kohle, Bretter, Tau, Kiste)", int(total.get(&"fishnet", 0)) == 1 and int(total.get(&"herbs", 0)) == 3 and int(total.get(&"coal", 0)) == 3 and int(total.get(&"plank", 0)) == 4 and int(total.get(&"rope", 0)) == 2 and (int(total.get(&"jerky", 0)) + int(total.get(&"salt", 0))) == 2, str(total))
	# --- Nachwachsen des Fischerhuetten-Guts nach 2 Spieltagen
	var fs: Dictionary = (by[&"fisher"] as Array)[0]
	var regrow_item: StringName = &"jerky" if want_of(fs).has(&"jerky") else &"salt"
	var t_take: float = w.pois.now_days()
	tod.day += 1
	await frames(2)
	var left19: bool = (w.pois.goods_available(fs["id"]) as Array).is_empty()
	# 1,9 Tage nach dem Nehmen: Stunde so setzen, dass genau 1,9 Tage um sind
	_set_days(w, t_take + 1.9)
	await frames(2)
	var at19: bool = (w.pois.goods_available(fs["id"]) as Array).is_empty()
	_set_days(w, t_take + 2.0)
	await frames(2)
	var at20: Array = w.pois.goods_available(fs["id"])
	check("Nachwachsen %s: nach 1 Tag und nach 1,9 Tagen noch leer" % regrow_item, left19 and at19, "")
	check("Nachwachsen %s: nach 2,0 Tagen wieder da (nur das nachwachsende Gut, kein zweites Netz)" % regrow_item, at20.size() == 1 and at20[0].get("item", &"") == regrow_item, str(at20))
	var b2 := stock(w)
	await stand_at(w, fs["relic"])
	await key_e()
	var d3 := delta(b2, stock(w))
	check("Nachwachsen %s: E nimmt es wieder (2 Stueck), das Netz bleibt einmalig" % regrow_item, d3 == {regrow_item: 2}, str(d3))
	check("Vorratskorb nach dem erneuten Nehmen wieder verborgen", not (w.pois._goods_nodes[fs["id"]] as Node3D).visible, "")
	# --- Kraeuterbuendel essen
	w.vitals.quarters = w.vitals.max_quarters() - 2
	var h0: int = w.inventory.count(&"herbs")
	var q0: int = w.vitals.quarters
	w.water_skin.eat_herbs()
	check("Kraeuterbuendel essen: +1 Viertel Herz, ein Buendel weniger", w.vitals.quarters == q0 + 1 and w.inventory.count(&"herbs") == h0 - 1, "%d -> %d Viertel, Buendel %d -> %d" % [q0, w.vitals.quarters, h0, w.inventory.count(&"herbs")])
	# --- Rezepte
	for k: StringName in [&"fiber", &"wood"]:
		w.inventory.items[k] = 20
	w.hand.owned.erase(&"fishnet")   # T412: das Netz ist ein Werkzeug (Handplatz), das Rezept steht dort
	w.inventory.items[&"rope"] = 0
	w.hand.craft(&"fishnet")
	w.water_skin.craft(&"rope")
	check("Rezepte: Fischernetz = 3 Faser + 1 Holz (im Handplatz), Tau = 2 Faser", w.hand.owned.has(&"fishnet") and w.inventory.count(&"fishnet") == 0 and w.inventory.count(&"rope") == 1 and w.inventory.count(&"fiber") == 15 and w.inventory.count(&"wood") == 19, "Netz %d, Tau %d, Faser %d, Holz %d" % [int(w.hand.owned.has(&"fishnet")), w.inventory.count(&"rope"), w.inventory.count(&"fiber"), w.inventory.count(&"wood")])
	# --- Signalfeuer nur im Dunkeln (Knoten; das Bild misst der Teil bild)
	var sg: Dictionary = (by[&"signal"] as Array)[0]
	var fire: Dictionary = w.pois._fires[sg["id"]]
	tod.hour = 12.0
	await frames(4)
	var day_lit: bool = (fire["light"] as OmniLight3D).visible
	tod.hour = 23.0
	await frames(4)
	var night_lit: bool = (fire["light"] as OmniLight3D).visible and (fire["flame"] as Node3D).visible
	check("Signalfeuer: mittags aus, um 23 Uhr an, Licht 8 m", not day_lit and night_lit and is_equal_approx((fire["light"] as OmniLight3D).omni_range, 8.0), "Tag %s, Nacht %s, Reichweite %.1f" % [day_lit, night_lit, (fire["light"] as OmniLight3D).omni_range])
	tod.hour = 12.0
	# --- Spielstand: Genommenes bleibt genommen (auch die Wachszeit), Nachzug in eine bestehende Welt
	var uids := []
	var b: Builder = w.builder
	for k: StringName in [&"wood", &"stone", &"fiber"]:
		w.inventory.items[k] = 999
	var hit: Dictionary = (by[&"hermit"] as Array)[0]
	var far: Vector2 = w.terrain.find_spawn() + Vector2(30, 12)
	for at: Vector2 in [xz(hit) + Vector2(1, 1), far]:
		var uid := -1
		for off: Vector2 in [Vector2.ZERO, Vector2(2, 0), Vector2(0, 2), Vector2(-2, 0), Vector2(0, -2), Vector2(2, 2), Vector2(-2, -2)]:
			var q := at + off
			uid = b.place(&"floor", Vector3(q.x, w.terrain.height_at(q.x, q.y), q.y), 0)
			if uid >= 0:
				break
		uids.append(uid)
	check("Nachzug: zwei Module ueber den Spielweg gesetzt (eins auf der Einsiedlerhuette)", uids.all(func(u): return u >= 0), str(uids))
	var before_mods: Array = b.pieces.map(func(q): return [int(q["uid"]), str(q["id"]), snappedf(q["pos"].x, 0.01), snappedf(q["pos"].y, 0.01), snappedf(q["pos"].z, 0.01)])
	var hash0 := terrain_hash(w)
	var n_places: int = w.ruins.places.size()
	var got_before: Array = w.pois.places_state()["got"]
	w.save_game(false)
	await close_world(w)
	var data := Savegame.read(SAVE)
	if not data["ok"]:
		check("Spielstand lesbar", false, str(data))
		return
	var w2 := await open_world("klein", 1337, data["data"])
	if w2 == null:
		return
	var after_mods: Array = w2.builder.pieces.map(func(q): return [int(q["uid"]), str(q["id"]), snappedf(q["pos"].x, 0.01), snappedf(q["pos"].y, 0.01), snappedf(q["pos"].z, 0.01)])
	check("Nachzug: Modulzahl und Module vorher/nachher identisch (kein Modulverlust)", after_mods == before_mods and before_mods.size() == 2, "%d -> %d Module" % [before_mods.size(), after_mods.size()])
	check("Nachzug: Gelaendehash unveraendert", terrain_hash(w2) == hash0, "%d" % hash0)
	var ids: Array = w2.ruins.places.map(func(s): return s["id"])
	check("Nachzug: der ueberbaute Ort ist weg (Netz und Vorratskorb auch), alle anderen da", not ids.has(hit["id"]) and w2.pois.get_node_or_null(NodePath(str(hit["id"]))) == null and not w2.pois._goods_nodes.has(hit["id"]) and ids.size() == n_places - 1, "%s, Orte %d von %d" % [hit["id"], ids.size(), n_places])
	var got_after: Array = w2.pois.places_state()["got"]
	var still_taken := true
	for k in KINDS:
		var s: Dictionary = (by[k] as Array)[0]
		if s["id"] == hit["id"]:
			continue
		still_taken = still_taken and (w2.pois.goods_available(s["id"]) as Array).is_empty()
	check("Spielstand: alles Genommene bleibt genommen (auch das eben wieder genommene Trockenfleisch)", still_taken and got_after.size() >= got_before.size() - 1, "%d Eintraege" % got_after.size())
	var fs2: Dictionary = (by[&"fisher"] as Array)[0]
	_set_days(w2, w2.pois.now_days() + 2.0)
	await frames(2)
	var again: Array = w2.pois.goods_available(fs2["id"])
	check("Spielstand: die Wachszeit lief mit - 2 Tage nach dem Laden wartet das Trockenfleisch wieder, das Netz nicht", again.size() == 1 and again[0].get("regrow", 0.0) == 2.0, str(again))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))
	await close_world(w2)

func _set_days(w: Node, days: float) -> void:
	var tod: TimeOfDay = w.time_of_day
	tod.day = int(floor(days))
	tod.hour = fposmod(days, 1.0) * 24.0

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

static func cdist(a: Color, b: Color) -> float:
	return (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) * 255.0

func picture_part() -> void:
	var out := OS.get_environment("T403_BILDER")
	if out == "":
		out = ProjectSettings.globalize_path("res://renders")
	DirAccess.make_dir_recursive_absolute(out)
	var w := await open_world("klein", 1337)
	if w == null:
		return
	w.explore_map.cells.fill(1)
	for s in w.ruins.all_sites():
		w.pois.poll_discovery(s["pos"])
	w.map_view.open()
	await frames(15)
	var img := await shot()
	img.save_png(out.path_join("t403_karte.png"))
	var mv: MapView = w.map_view
	var tr := root.get_final_transform()
	var cols := {}
	var rects := {}
	for k in KINDS:
		var s: Dictionary = (w.ruins.places.filter(func(p): return p["kind"] == k))[0]
		var q: Vector2 = tr * (mv._frame_pos + mv.world_to_view(s["pos"].x, s["pos"].z))
		var col: Color = place_colors()[k]
		var n := 0
		for y in range(int(q.y) - 12, int(q.y) + 13):
			for x in range(int(q.x) - 12, int(q.x) + 13):
				if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height() and cdist(img.get_pixel(x, y), col) <= 45.0:
					n += 1
		cols[k] = col
		rects[k] = Rect2(q - Vector2(10, 10), Vector2(20, 20))
		print("METRIC Symbol %s: %d Pixel in der Farbe, Mitte %s" % [NAMES[k], n, str(q)])
		check("Karte: Symbol %s im Bild (>= 40 Pixel)" % NAMES[k], n >= 40, "%d Pixel" % n)
	var min_d := 1e9
	for a in KINDS:
		for b in KINDS:
			if str(a) < str(b):
				min_d = minf(min_d, cdist(cols[a], cols[b]))
	var gold := Color(0.98, 0.80, 0.25)
	for k in KINDS:
		min_d = minf(min_d, cdist(cols[k], gold))
	check("Karte: Farben unterscheidbar (kleinster Abstand zu allen anderen und zum alten Gold >= 100 von 765)", min_d >= 100.0, "%.0f" % min_d)
	var overlap := 0
	for l in mv.poi_labels:
		var lr := Rect2(tr * (mv._frame_pos + (l["label"] as Rect2).position), (l["label"] as Rect2).size * tr.get_scale())
		for k in KINDS:
			var s: Dictionary = (w.ruins.places.filter(func(p): return p["kind"] == k))[0]
			var q: Vector2 = tr * (mv._frame_pos + mv.world_to_view(s["pos"].x, s["pos"].z))
			var sym := Rect2(q - Vector2(7, 7), Vector2(14, 14))
			overlap += 1 if sym.intersects(lr) and str(l["id"]) != str(s["id"]) else 0
			overlap += 1 if sym.intersects(lr) and str(l["id"]) == str(s["id"]) and sym.intersection(lr).get_area() > 2.0 else 0
	check("Karte: kein Name ueberlappt eines der vier neuen Symbole", overlap == 0, "%d Ueberlappungen bei %d Namen" % [overlap, mv.poi_labels.size()])
	var named := mv.poi_labels.filter(func(l): return NAMES.values().has(l["name"])).size()
	check("Karte: alle neuen Orte mit Namen beschriftet", named == w.ruins.places.size(), "%d von %d" % [named, w.ruins.places.size()])
	mv.close()
	await frames(5)
	# --- Signalfeuer im Bild: nachts an, mittags aus; Licht auf dem Boden
	var sg: Dictionary = (w.ruins.places.filter(func(p): return p["kind"] == &"signal"))[0]
	var p: PlayerController = w.player
	p.set_physics_process(false)
	var crown: Vector3 = (sg["fire"] as Vector3) + Vector3(0, 0.9, 0)
	var found := aim(w, crown, [22.0, 30.0, 16.0, 40.0])
	check("Bild: Standort mit freier Sicht auf die Krone des Signalsteins gefunden", found, str(p.global_position))
	var from: Vector3 = p.global_position
	p.camera.rotation.x = p.pitch   # die Neigung wirkt nur ueber die Maus; hier direkt gesetzt
	w.time_of_day.hour = 12.0
	await frames(6)
	var day := await shot()
	day.save_png(out.path_join("t403_signal_tag.png"))
	w.time_of_day.hour = 23.0
	await frames(6)
	var night := await shot()
	night.save_png(out.path_join("t403_signal_nacht.png"))
	var cam: Camera3D = p.camera
	var fpos: Vector2 = tr * cam.unproject_position((sg["fire"] as Vector3) + Vector3(0, 0.9, 0))   # Flamme in Fensterpixeln
	var f_day := flame_pixels(day, fpos, 60)
	var f_night := flame_pixels(night, fpos, 60)
	print("METRIC Signalfeuer im Bild (Fenster um die Flamme %s): mittags %d Pixel, um 23 Uhr %d Pixel" % [str(fpos), f_day, f_night])
	check("Signalfeuer im Bild: nachts >= 40 helle orange Pixel, mittags 0", f_night >= 40 and f_day == 0, "%d / %d" % [f_night, f_day])
	# Boden im Lichtkreis: Helligkeit mit und ohne Licht (Gegenprobe: Licht aus)
	var fire: Dictionary = w.pois._fires[sg["id"]]
	var lit := luminance_below(night, 0.55)
	(fire["light"] as OmniLight3D).light_energy = 0.0
	(fire["light"] as OmniLight3D).visible = false
	w.pois.set_process(false)
	await frames(3)
	var dark := await shot()
	var unlit := luminance_below(dark, 0.55)
	print("METRIC Boden im Bild: mit Licht %.3f, ohne Licht %.3f" % [lit, unlit])
	check("Signalfeuer beleuchtet den Boden (untere Bildhaelfte heller als ohne Licht)", lit > unlit * 1.15, "%.3f gegen %.3f" % [lit, unlit])
	w.pois.set_process(true)
	# --- Fischerhuette im Bild: Meer dahinter, Netz, Trockengestell und Boot sichtbar (Pixelunterschied mit/ohne das Teil bzw. das Wasser)
	var fs: Dictionary = (w.ruins.places.filter(func(q): return q["kind"] == &"fisher"))[0]
	w.time_of_day.hour = 12.0
	var dsea: Vector2 = PL.call("rot", int(fs["turn"]), 0.0, 1.0)
	var hut2 := xz(fs)
	var perp := Vector2(-dsea.y, dsea.x)
	var cam_ok := false
	var target := Vector3(hut2.x + dsea.x * 2.5, fs["pos"].y + 1.0, hut2.y + dsea.y * 2.5)
	# Standort schraeg vor der Huette (zum Meer hin versetzt, seitlich): Huette, Netz, Gestell und Boot im Bild, das Meer seitlich dahinter
	for fl: Array in [[6.0, 9.0], [6.0, -9.0], [8.0, 8.0], [8.0, -8.0], [3.0, 10.0], [3.0, -10.0], [10.0, 6.0], [10.0, -6.0], [0.0, 12.0], [0.0, -12.0]]:
		var q2: Vector2 = hut2 + dsea * float(fl[0]) + perp * float(fl[1])
		var qy: float = w.terrain.height_at(q2.x, q2.y) + 1.7
		var clear: bool = w.terrain.above_water_at(q2.x, q2.y) > 0.5
		for ti in range(1, 24):
			var m := Vector3(q2.x, qy, q2.y).lerp(target, float(ti) / 24.0)
			if w.terrain.height_at(m.x, m.z) > m.y - 0.3:
				clear = false
				break
		if clear and not cam_ok:
			p.global_position = Vector3(q2.x, qy - 1.6, q2.y)
			var dd := Vector2(target.x - q2.x, target.z - q2.y)
			p.yaw = atan2(-dd.x, -dd.y)
			p.rotation.y = p.yaw
			p.pitch = clampf(atan2(target.y - qy, dd.length()) * 0.9, -1.2, 1.2)
			cam_ok = true
	check("Bild Fischerhuette: Standort mit freier Sicht (Huette mit Meer dahinter) gefunden", cam_ok, str(p.global_position))
	p.camera.rotation.x = p.pitch
	w.finds._queue.clear()   # Banner der Anfangsruine soll nicht im Bild stehen
	w.finds._apply()
	await frames(6)
	var fimg := await shot()
	fimg.save_png(out.path_join("t403_fisher.png"))
	await frames(2)
	var again_img := await shot()   # Rauschen: dieselbe Ansicht nochmal (Wasser, Gras bewegen sich)
	var water: MeshInstance3D = w.water
	water.visible = false
	await frames(4)
	var no_sea := await shot()
	water.visible = true
	var sea_px := diff_pixels(fimg, no_sea, Rect2(0, 0, fimg.get_width(), fimg.get_height()))
	print("METRIC Fischerhuette im Bild: %d Pixel Meer (Unterschied mit/ohne Wasser)" % sea_px)
	var sea_noise := diff_pixels(fimg, again_img, Rect2(0, 0, fimg.get_width(), fimg.get_height()))
	check("Bild Fischerhuette: Meer im Bild (Unterschied mit/ohne Wasser >= 20000 Pixel und >= 3 x Rauschen)", sea_px >= 20000 and sea_px >= 3 * sea_noise, "%d Pixel gegen Rauschen %d" % [sea_px, sea_noise])
	var mi: MeshInstance3D = w.pois.get_node(str(fs["id"]))
	var full_mesh: Mesh = mi.mesh
	var cam3: Camera3D = p.camera
	for part: String in ["net", "rack", "boat"]:
		var rect := Rect2()
		var first := true
		for b: Dictionary in fs["wood"]:
			if b.get("part", "") != part:
				continue
			for cx in [-0.5, 0.5]:
				for cy in [-0.5, 0.5]:
					for cz in [-0.5, 0.5]:
						var wp: Vector3 = b["c"] + Vector3(cx * b["s"].x, cy * b["s"].y, cz * b["s"].z)
						if cam3.is_position_behind(wp):
							continue
						var sp2: Vector2 = tr * cam3.unproject_position(wp)
						rect = Rect2(sp2, Vector2.ZERO) if first else rect.expand(sp2)
						first = false
		var variant := fs.duplicate()
		var vw: Array[Dictionary] = []
		for b: Dictionary in fs["wood"]:   # Teil auf Groesse 0 setzen statt entfernen: die Zufallsfolge der Farben bleibt, nur das Teil fehlt
			var b2 := b.duplicate()
			if b2.get("part", "") == part:
				b2["s"] = Vector3.ZERO
			vw.append(b2)
		variant["wood"] = vw
		mi.mesh = Ruins.build_mesh(variant)
		await frames(4)
		var without := await shot()
		mi.mesh = full_mesh
		var n_px := diff_pixels(fimg, without, rect)
		var noise := diff_pixels(fimg, again_img, rect)
		print("METRIC Fischerhuette im Bild: %s %d Pixel im Rahmen %s, Rauschen (gleiche Ansicht zweimal) %d" % [part, n_px, str(rect), noise])
		check("Bild Fischerhuette: %s im Bild (Unterschied mit/ohne das Teil >= 150 Pixel und >= 3 x Rauschen)" % {"net": "Netz", "rack": "Trockengestell", "boat": "Boot am Bootsplatz"}[part], n_px - noise >= 150 and n_px >= 3 * noise, "%d Pixel gegen Rauschen %d" % [n_px, noise])
	# --- Orte im Bild: jede Art von aussen gesehen (Pixel, die nicht Gelaende sind: Holz/Stein-Farben der Teile)
	for k: StringName in [&"hermit", &"wreck", &"signal"]:
		var s: Dictionary = (w.ruins.places.filter(func(q): return q["kind"] == k))[0]
		var ok := aim(w, (s["pos"] as Vector3) + Vector3(0, 1.4 if k != &"signal" else 4.0, 0), [13.0, 17.0, 10.0, 22.0])
		p.camera.rotation.x = p.pitch
		w.time_of_day.hour = 12.0
		await frames(6)
		(await shot()).save_png(out.path_join("t403_%s.png" % k))
		check("Bild: %s von aussen gesehen (freie Sicht gefunden)" % NAMES[k], ok, "")
	await close_world(w)

## Spieler an einen Standort mit freier Sicht auf `target` stellen (Abstaende der Reihe nach, 12 Himmelsrichtungen) und hinsehen lassen.
func aim(w: Node, target: Vector3, dists: Array) -> bool:
	var p: PlayerController = w.player
	for dist: float in dists:
		for k in 12:
			var a := float(k) * TAU / 12.0
			var q := Vector3(target.x + sin(a) * dist, 0.0, target.z + cos(a) * dist)
			q.y = w.terrain.height_at(q.x, q.z) + 1.7
			var clear := true
			for t in range(1, 24):
				var m := q.lerp(target, float(t) / 24.0)
				if w.terrain.height_at(m.x, m.z) > m.y - 0.3:
					clear = false
					break
			if clear and w.terrain.above_water_at(q.x, q.z) > 0.5:
				p.global_position = Vector3(q.x, q.y - 1.6, q.z)
				var dxz := Vector2(target.x - q.x, target.z - q.z)
				p.yaw = atan2(-dxz.x, -dxz.y)
				p.rotation.y = p.yaw
				p.pitch = clampf(atan2(target.y - q.y, dxz.length()) * 0.9, -1.2, 1.2)
				return true
	return false

## Pixel, die sich zwischen zwei Bildern im Rahmen merklich unterscheiden (Summe der Kanalunterschiede > 0.12).
static func diff_pixels(a: Image, b: Image, r: Rect2) -> int:
	var n := 0
	for y in range(maxi(int(r.position.y), 0), mini(int(r.end.y) + 1, a.get_height()), 1):
		for x in range(maxi(int(r.position.x), 0), mini(int(r.end.x) + 1, a.get_width()), 1):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
				n += 1
	return n

static func flame_pixels(img: Image, at: Vector2, r: int) -> int:
	var n := 0
	for y in range(maxi(int(at.y) - r, 0), mini(int(at.y) + r, img.get_height())):
		for x in range(maxi(int(at.x) - r, 0), mini(int(at.x) + r, img.get_width())):
			var c := img.get_pixel(x, y)
			if c.r > 0.9 and c.g > 0.35 and c.g < 0.75 and c.b < 0.35:
				n += 1
	return n

static func luminance_below(img: Image, from_frac: float) -> float:
	var s := 0.0
	var n := 0
	for y in range(int(img.get_height() * from_frac), img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			var c := img.get_pixel(x, y)
			s += c.r * 0.3 + c.g * 0.59 + c.b * 0.11
			n += 1
	return s / maxf(n, 1)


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

## Bildzeit: ein Ort (Fischerhuette) mit 12 Kopien im Bild, an/aus/aus gemessen (llvmpipe rauscht 1-4 %, ein einzelner Ort waere nicht aufzuloesen).
## Kosten je Ort = Delta / 13, im Abstand 13 m (Huette fuellt ein Sechstel des Bildes) - naeher und groesser kommt kein Ort ins Bild, und zwei Huetten
## stehen nie im selben Bild (Mindestabstand 200 m, bei 200 m ein Pixelbruchteil).
func time_part() -> void:
	var w := await open_world("klein", 1337)
	if w == null:
		return
	var p: PlayerController = w.player
	p.set_physics_process(false)
	var s: Dictionary = (w.ruins.places.filter(func(q): return q["kind"] == &"fisher"))[0]
	check("Zeit: Standort mit freier Sicht auf die Fischerhuette", aim(w, (s["pos"] as Vector3) + Vector3(0, 1.4, 0), [13.0, 17.0, 10.0]), "")
	p.camera.rotation.x = p.pitch
	var src: MeshInstance3D = w.pois.get_node(NodePath(str(s["id"])))
	var nodes: Array[MeshInstance3D] = [src]
	for i in 12:
		var c: MeshInstance3D = src.duplicate()
		w.pois.add_child(c)
		nodes.append(c)
	await frames(10)
	var diffs := []
	var offs := []
	var ons := []
	var off2 := []
	for cyc in 7:
		for n in nodes:
			n.visible = true
		var on := await frame_ms(8)
		for n in nodes:
			n.visible = false
		var off_a := await frame_ms(8)
		var off_b := await frame_ms(8)
		diffs.append(on - (off_a + off_b) * 0.5)
		off2.append(off_b - off_a)
		ons.append(on)
		offs.append((off_a + off_b) * 0.5)
	diffs.sort()
	off2.sort()
	ons.sort()
	offs.sort()
	var frame: float = offs[offs.size() / 2]
	var d: float = diffs[diffs.size() / 2]
	var noise: float = absf(off2[off2.size() / 2])
	var per := d / 13.0
	print("METRIC Bildzeit: Bild %.0f ms (Orte aus) / %.0f ms (13 Kopien an); Delta %.1f ms, je Ort %.2f ms = %.2f %%; Gegenprobe aus/aus %.1f ms" % [frame, ons[ons.size() / 2], d, per, per / frame * 100.0, noise])
	check("Bildzeit: ein Ort in 13 m Abstand im Bild kostet <= 3 %%, mehr als einen gibt es dort nicht (Huetten >= 200 m, Wracks >= 400 m auseinander)", per / frame * 100.0 <= 3.0, "%.2f %%" % (per / frame * 100.0))
	# Codeanteil: Pois._process (Feuer, Vorratskoerbe) je Bild
	for n in nodes:
		n.visible = true
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		w.pois._process(0.016)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	print("METRIC Pois._process je Bild: %.1f us (%d Orte)" % [us, w.ruins.places.size()])
	check("Codeanteil: Pois._process <= 50 us je Bild", us <= 50.0, "%.1f us" % us)
	await close_world(w)
