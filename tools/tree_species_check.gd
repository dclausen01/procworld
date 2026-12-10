extends SceneTree

## T302-T304: Baumarten je Inseltyp. Aufruf ueber tools/tree_species_check.sh.
## Teil 1 (rein): Anteile von TreeSpecies.pick (200 000 Zuege je Typ), Ufer-Arten, Laubgewichte je Jahreszeit, Dreiecke je Art.
## Teil 2 (xvfb, echte Welt): Anteile und Dichte auf den echten Segmenten jedes Typs (Wechsel ueber Segments.force_switch),
## Ertraege ueber den echten Erntevorgang (begin_work/advance_work), Stammradius in der Kollision (Vegetation.push_out),
## Laub im Jahreslauf im Bild (Baum ein/aus), Kokosnuss essen ueber den Essen-Knopf im Gepaeck, alte Welt ohne Laubbaeume.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func tris(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		n += (a[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3 if a[Mesh.ARRAY_INDEX] != null else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
	return n

func pure() -> void:
	var worst := 0.0
	for t: StringName in TreeSpecies.MIX:
		var w8: Dictionary = TreeSpecies.MIX[t]["w"]
		var cnt := {}
		var rng := RandomNumberGenerator.new()
		rng.seed = 77
		for k in 200000:
			var v := TreeSpecies.pick(t, rng.randf(), 1.0)   # 1 m ueber dem Wasser: alle Arten erlaubt
			cnt[v] = int(cnt.get(v, 0)) + 1
		var tot := 0
		for v in w8:
			if float(TreeSpecies.info(v)["shore"]) >= 0.0:   # Wasser-Art (Mangrove) waechst an Land nie
				tot += int(w8[v])
		var row := []
		for v in w8:
			var got := float(cnt.get(v, 0)) / 2000.0
			var want := 100.0 * float(w8[v]) / tot if float(TreeSpecies.info(v)["shore"]) >= 0.0 else 0.0
			worst = maxf(worst, absf(got - want))
			row.append("%s %.1f/%d" % [TreeSpecies.info(v)["id"], got, int(w8[v])])
		check("T302 %s: nur Arten der Tabelle, an Land keine Mangrove" % t, cnt.keys().all(func(v): return w8.has(v) and v != TreeSpecies.MANGROVE), str(cnt.keys()))
		print("METRIC t302 Anteile %s: %s" % [t, ", ".join(row)])
	check("T302 Anteile = Tabelle (+-0,5 Prozentpunkte)", worst <= 0.5, "%.2f" % worst)
	# Ufer-Arten: Weide (<= 4 m ueber Wasser), Mangrove nur im Wasser (Hoehe <= 0) und dort nur sie
	var far_w := 0
	var near_w := 0
	var land_m := 0
	var wet_m := 0
	var wet_other := 0
	for k in 20000:
		var u := float(k) / 20000.0
		far_w += 1 if TreeSpecies.pick(&"moor", u, 10.0) == TreeSpecies.WEIDE else 0
		near_w += 1 if TreeSpecies.pick(&"moor", u, 3.0) == TreeSpecies.WEIDE else 0
		land_m += 1 if TreeSpecies.pick(&"tropen", u, 0.01) == TreeSpecies.MANGROVE else 0
		wet_m += 1 if TreeSpecies.pick(&"tropen", u, -0.3) == TreeSpecies.MANGROVE else 0
		wet_other += 1 if TreeSpecies.pick(&"heimat", u, -0.3) == TreeSpecies.MANGROVE else 0
	check("T303 Weide nur bis 4 m ueber Wasser; Mangrove an Land 0, im Wasser 100 %, ohne Mangroven im Mix nie", far_w == 0 and near_w > 5000 and land_m == 0 and wet_m == 20000 and wet_other == 0, "Weide 10 m %d, 3 m %d; Mangrove Land %d, Wasser %d, Heimat %d" % [far_w, near_w, land_m, wet_m, wet_other])
	# T304: Laubgewichte (Fruehling, Sommer, Herbst, Winter)
	var mids := {"Fruehling": 1.5, "Sommer": 4.5, "Herbst": 7.5, "Winter": 10.5}
	var ok := true
	var k2 := 0
	for nm in mids:
		var lw := Weather.leaf_weights(mids[nm])
		ok = ok and absf(lw[k2] - 1.0) < 1e-4
		k2 += 1
	var sum_ok := true
	for k in 1200:
		var lw := Weather.leaf_weights(k * 0.01)
		sum_ok = sum_ok and absf(lw.x + lw.y + lw.z + lw.w - 1.0) < 1e-4
	check("T304 Laubgewichte: Jahreszeitmitte = 1 auf ihrer Jahreszeit, Summe immer 1", ok and sum_ok, str(Weather.leaf_weights(6.0)))

func land_area(f: HeightField, size: float) -> float:
	var n := 0
	var step := 20.0
	var x := -size * 0.5
	while x < size * 0.5:
		var z := -size * 0.5
		while z < size * 0.5:
			if f.height_at(x, z) > f.water_surface_at(x, z) + 0.3:
				n += 1
			z += step
		x += step
	return n * step * step / 1e6

func wood_ids() -> Array:
	var g: Gathering = w.gathering
	var out := []
	for k in g.kinds.size():
		if g.kinds[k] == &"wood":
			out.append(k)
	return out

func species_counts() -> Dictionary:
	var g: Gathering = w.gathering
	var cnt := {}
	for id in wood_ids():
		var v: int = w.vegetation.species_of(g.indices[id])
		cnt[v] = int(cnt.get(v, 0)) + 1
	return cnt

func new_world(islands: String) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.config = WorldConfig.new()
	ww.config.islands = islands
	ww.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(ww)
	if not await ToolGuard.await_world(self, ww):
		return null
	ww.player.set_physics_process(false)
	ww.time_of_day.hours_per_second = 0.0
	ww.time_of_day.hour = 12.0
	ww._autosave_t = -1e12
	return ww

## Erntet Knoten id ueber den echten Vorgang und gibt die Inventar-Zunahme {Material: Anzahl}.
func harvest_delta(id: int) -> Dictionary:
	var g: Gathering = w.gathering
	var inv: Inventory = w.inventory
	var before := inv.items.duplicate()
	g.regrow_at[id] = 0.0
	w.vegetation.set_node_active(&"wood", g.indices[id], true)
	g.begin_work(id)
	var el := 0.0
	while g.is_working() and el < 10.0:
		g.advance_work(1.0 / 60.0)
		el += 1.0 / 60.0
	var out := {}
	for m in inv.items:
		var d := int(inv.items[m]) - int(before.get(m, 0))
		if d != 0:
			out[m] = d
	return out

## Holzknoten unter Ufer + SHORE_MARGIN: [Zahl, davon Mangroven, kleinste und groesste Wassertiefe der Mangroven].
func water_trees() -> Array:
	var g: Gathering = w.gathering
	var f: HeightField = w.terrain
	var n := 0
	var nm := 0
	var dmin := 1e9
	var dmax := -1e9
	for id in wood_ids():
		var p: Vector3 = g.positions[id]
		var h := f.height_at(p.x, p.z)
		var s := f.water_surface_at(p.x, p.z)
		if h < s + Vegetation.SHORE_MARGIN:
			n += 1
			if w.vegetation.species_of(g.indices[id]) == TreeSpecies.MANGROVE:
				nm += 1
				dmin = minf(dmin, s - h)
				dmax = maxf(dmax, s - h)
	return [n, nm, dmin if nm > 0 else 0.0, dmax if nm > 0 else 0.0]

func first_of(sp: int) -> int:
	for id in wood_ids():
		if w.vegetation.species_of(w.gathering.indices[id]) == sp:
			return id
	return -1

func yields() -> void:
	var inv: Inventory = w.inventory
	inv.base_cap = 500
	w.hand.owned[&"axe"] = true
	w.hand.select(&"axe")
	w.gathering.camera = null
	var want := {TreeSpecies.FICHTE: {&"wood": 3}, TreeSpecies.TANNE: {&"wood": 3}, TreeSpecies.EICHE: {&"wood": 4}, TreeSpecies.BIRKE: {&"wood": 2, &"fiber": 1}}
	for sp in want:
		var id := first_of(sp)
		var d := harvest_delta(id) if id >= 0 else {}
		d.erase(&"resin")   # Bonusfunde (Harz an Nadelbaeumen) sind zufaellig und nicht Teil des Artertrags
		d.erase(&"honey")
		check("T303 Ertrag %s = %s" % [TreeSpecies.info(sp)["id"], str(want[sp])], id >= 0 and d == want[sp], str(d))

func yields_tropen_nord() -> void:
	var t: StringName = w.segments.island_type(w.segments.cur)
	if t == &"tropen":
		for e in [[TreeSpecies.PALME, {&"wood": 2, &"coconut": 1}], [TreeSpecies.BAMBUS, {&"bamboo": 3}], [TreeSpecies.FARN, {&"fiber": 2}]]:
			var id := first_of(e[0])
			var d := harvest_delta(id) if id >= 0 else {}
			d.erase(&"resin")   # Bonusfund (Gathering.bonus_for), zufaellig
			d.erase(&"honey")
			# T383: ab Wissensstufe 1 faellt beim Ernten von Faser Saatgut mit ab (World._seed_drop).
			# Saatgut ist hier kein Artertrag, sondern eine Wissens-Folge - deshalb fuer den Vergleich entfernen
			# und separat pruefen, dass es unter Stufe 1 NICHT kommt.
			var seed_drop: bool = int(d.get(&"seed", 0)) >= 1
			if seed_drop:
				d.erase(&"seed")
			check("T303 Ertrag %s = %s" % [TreeSpecies.info(e[0])["id"], str(e[1])], id >= 0 and d == e[1], str(d))
			if e[0] == TreeSpecies.FARN:
				check("T383 Faser-Ernte gibt Saatgut ab Stufe 1 (hier Stufe %d)" % w.knowledge.level(), seed_drop == (w.knowledge.level() >= 1), "Saatgut %s" % str(seed_drop))
	if t == &"nord":
		var id := first_of(TreeSpecies.KIEFER)
		var seq := []
		for k in 6:
			var d := harvest_delta(id) if id >= 0 else {}
			seq.append(int(d.get(&"resin", 0)))
		# Bonus-Harz (Gathering.bonus_for) ist zufaellig; die Kiefer gibt zusaetzlich sicher 1 Harz in Ernte 3 und 6
		check("T303 Kiefer: Harz sicher in jeder dritten Ernte (3. und 6.)", id >= 0 and seq[2] >= 1 and seq[5] >= 1, str(seq))
		print("METRIC t303 Kiefer Harz je Ernte 1..6: %s" % str(seq))

func collision() -> void:
	var veg: Vegetation = w.vegetation
	var g: Gathering = w.gathering
	var res := {}
	for sp in [TreeSpecies.EICHE, TreeSpecies.BIRKE]:
		var id := first_of(sp)
		if id < 0:
			continue
		w.vegetation.set_node_active(&"wood", g.indices[id], true)
		var o: Vector3 = g.positions[id]
		# Kreis (r 0,3) aus 2 m Entfernung auf den Stamm schieben: Endabstand = Stammradius + 0,3
		var p := Vector2(o.x + 0.01, o.z)
		var q := veg.push_out(p, 0.3)
		var xf: Transform3D = veg.tree_xf[g.indices[id] & Vegetation.HANDLE_MASK] if g.indices[id] >> Vegetation.TILE_SHIFT == 0 else Transform3D()
		res[sp] = [q.distance_to(Vector2(o.x, o.z)) - 0.3, xf.basis.x.length()]
	print("METRIC t302 Stammradius in der Kollision: %s" % str(res))
	if res.size() == 2:
		var oak: float = res[TreeSpecies.EICHE][0] / maxf(res[TreeSpecies.EICHE][1], 0.01)
		var bir: float = res[TreeSpecies.BIRKE][0] / maxf(res[TreeSpecies.BIRKE][1], 0.01)
		check("T302 Kollision: Eiche 0,45 und Birke 0,22 m Stammradius (je Massstab, +-0,02)", absf(oak - 0.45) <= 0.02 and absf(bir - 0.22) <= 0.02, "Eiche %.3f, Birke %.3f" % [oak, bir])
	else:
		check("T302 Kollision: Eiche und Birke gefunden", false, str(res))

## Hoechster Punkt von Stamm und Aesten (Vertex-Alpha 0) einer Art in Mesh-Koordinaten.
func trunk_top(sp: int) -> float:
	var m: Mesh = w.vegetation._wood_meshes()[sp]
	var arr := m.surface_get_arrays(0)
	var top := 0.0
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	for k in vs.size():
		if cs[k].a < 0.05:
			top = maxf(top, vs[k].y)
	return top

## Abdeckung und Mittelfarbe eines Baums im Bild: Bild mit und ohne Baum vergleichen. crown_y: Bildzeile ueber dem hoechsten
## Stamm-/Astpunkt; [3] = Baumpixel nur darueber (reine Krone).
func tree_px(id: int, aim_h: float, crown_y := -1.0) -> Array:
	var g: Gathering = w.gathering
	await frames(4)
	var a := root.get_viewport().get_texture().get_image()
	w.vegetation.set_node_active(&"wood", g.indices[id], false)
	await frames(4)
	var b := root.get_viewport().get_texture().get_image()
	w.vegetation.set_node_active(&"wood", g.indices[id], true)
	var n := 0
	var nc := 0
	var acc := Color(0, 0, 0)
	var acc_c := Color(0, 0, 0)
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
				acc += ca
				if y < crown_y:
					nc += 1
					acc_c += ca
	return [n, Color(acc.r / maxf(n, 1), acc.g / maxf(n, 1), acc.b / maxf(n, 1)), a, nc, Color(acc_c.r / maxf(nc, 1), acc_c.g / maxf(nc, 1), acc_c.b / maxf(nc, 1))]

func leaves() -> void:
	var g: Gathering = w.gathering
	var p: PlayerController = w.player
	var cam: Camera3D = p.camera
	w.weather.force(&"clear")
	w.weather.set_cover(0.0)
	w.weather.clock_running = false
	w.ui.visible = false
	w.finds.visible = false
	var out := {}
	for sp in [TreeSpecies.BIRKE, TreeSpecies.EICHE, TreeSpecies.FICHTE]:
		# niedrig stehender Baum der Art (unter der Winter-Schneegrenze), frei sichtbar
		var best := -1
		var bh := 1e9
		for id in wood_ids():
			if w.vegetation.species_of(g.indices[id]) == sp and g.positions[id].y < bh and g.positions[id].y > w.terrain.water_level + 3.0:
				bh = g.positions[id].y
				best = id
		if best < 0:
			check("T304 Baum %s gefunden" % TreeSpecies.info(sp)["id"], false)
			continue
		var o: Vector3 = g.positions[best]
		p.place_at(o.x + 14.0, o.z + 3.0)
		cam.look_at(o + Vector3(0, 4.5, 0))
		var hix: int = g.indices[best]
		var txf: Transform3D = w.vegetation.tree_xf[hix] if hix >> Vegetation.TILE_SHIFT == 0 else (w.vegetation._by_idx[hix >> Vegetation.TILE_SHIFT]["xf"][&"wood"] as Array)[hix & Vegetation.HANDLE_MASK]
		var cy := cam.unproject_position(txf * Vector3(0.0, trunk_top(sp) + 0.3, 0.0)).y
		var row := {}
		for nm in ["Sommer", "Herbst", "Winter"]:
			w.weather.season_forced = {"Sommer": 4.5, "Herbst": 7.5, "Winter": 10.5}[nm]   # Zeit steht: Weather._update_season nimmt season_forced
			w.weather.set_cover(0.0)
			var r: Array = await tree_px(best, 4.5, cy)
			row[nm] = r
			(r[2] as Image).save_png("res://renders/t304_%s_%s.png" % [TreeSpecies.info(sp)["id"], nm.to_lower()])
		out[sp] = row
		print("METRIC t304 %s: Sommer %d px %s, Herbst %d px %s, Winter %d px; Krone ueber Stamm/Aesten Sommer %d, Winter %d px; Kronenfarbe Sommer %.0f Grad, Herbst %.0f Grad" % [TreeSpecies.info(sp)["id"], row["Sommer"][0], str(row["Sommer"][1]), row["Herbst"][0], str(row["Herbst"][1]), row["Winter"][0], row["Sommer"][3], row["Winter"][3], (row["Sommer"][4] as Color).h * 360.0, (row["Herbst"][4] as Color).h * 360.0])
	for sp in [TreeSpecies.BIRKE, TreeSpecies.EICHE]:
		if not out.has(sp):
			continue
		var s: Array = out[sp]["Sommer"]
		var h: Array = out[sp]["Herbst"]
		var wi: Array = out[sp]["Winter"]
		var cs: Color = s[4]   # Kronenfarbe: nur Baumpixel ueber dem hoechsten Stamm-/Astpunkt (der weisse Birkenstamm zog das Mittel ins Gruen-Grau)
		var ch: Color = h[4]
		check("T304 %s: Krone Sommer gruen (Farbton >= 80 Grad), Herbst gelb/braun (<= 65 Grad)" % TreeSpecies.info(sp)["id"], cs.h * 360.0 >= 80.0 and ch.h * 360.0 <= 65.0 and s[0] > 300, "%.0f / %.0f Grad" % [cs.h * 360.0, ch.h * 360.0])
		check("T304 %s: Winter kahl - Kronenbereich ueber Stamm und Aesten <= 5 %% der Sommerpixel, Stamm bleibt sichtbar" % TreeSpecies.info(sp)["id"], int(wi[3]) <= 0.05 * int(s[3]) and int(s[3]) > 300 and int(wi[0]) > 100, "Krone %d / %d px, ganzer Baum Winter %d px" % [wi[3], s[3], wi[0]])
	if out.has(TreeSpecies.FICHTE):
		var fs: Array = out[TreeSpecies.FICHTE]["Sommer"]
		var fw: Array = out[TreeSpecies.FICHTE]["Winter"]
		var fh: Color = out[TreeSpecies.FICHTE]["Herbst"][1]
		check("T304 Gegenprobe Fichte (immergruen): Winterflaeche >= 70 % (Hintergrund wechselt mit der Jahreszeit), Herbst bleibt gruen (>= 80 Grad)", int(fw[0]) >= 0.7 * int(fs[0]) and fh.h * 360.0 >= 80.0, "%d / %d px, Herbst %.0f Grad" % [fw[0], fs[0], fh.h * 360.0])
	w.ui.visible = true

## T302 Bildzeit: gleiche Baumstandorte, einmal als Arten-Knoten (bis 4 Arten je Kachel), einmal als 2 Fichten-Varianten je Kachel
## (Stand vor T302, im Pruefstand aus denselben Transformationen gebaut). 40 Zyklen A/B/B im selben Blick, Median der Paardifferenzen.
func frame_cost() -> void:
	var veg: Vegetation = w.vegetation
	var groups := []
	if veg.tiled:
		for t in veg._by_idx.values():
			groups.append(t["nodes_wood"])
	else:
		groups.append(veg.variant_nodes[&"wood"])
	var a_nodes: Array = []
	var b_nodes: Array = []
	var meshes := [veg._tree_mesh(0), veg._tree_mesh(1)]
	var n_trees := 0
	for grp in groups:
		var xs := [[], []]
		for nd: MultiMeshInstance3D in grp:
			a_nodes.append(nd)
			for k in nd.multimesh.instance_count:
				var xf := nd.global_transform * nd.multimesh.get_instance_transform(k)
				xs[veg.variant_at(xf.origin, 21)].append(xf)
				n_trees += 1
		for v in 2:
			var mm := MultiMesh.new()
			mm.transform_format = MultiMesh.TRANSFORM_3D
			mm.use_colors = true
			mm.mesh = meshes[v]
			mm.instance_count = xs[v].size()
			for k in xs[v].size():
				mm.set_instance_transform(k, xs[v][k])
				mm.set_instance_color(k, Color(1, 1, 1))
			var mi := MultiMeshInstance3D.new()
			mi.multimesh = mm
			mi.visible = false
			root.add_child(mi)
			b_nodes.append(mi)
	# Blick in den Wald: vom Spawn zur dichtesten Baumrichtung
	var p: PlayerController = w.player
	var sp: Vector2 = w.terrain.find_spawn()
	p.place_at(sp.x, sp.y)
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var vis_a := {}
	for nd in a_nodes:
		vis_a[nd] = nd.visible
	var d_cpu := []
	var d_gpu := []
	var d_noise := []
	var dc := [0, 0]
	for cyc in 40:
		var cpu := []
		var gpu := []
		for kind in [0, 1, 2]:
			for nd in a_nodes:
				nd.visible = vis_a[nd] and kind == 0
			for nd in b_nodes:
				nd.visible = kind != 0
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			cpu.append(RenderingServer.viewport_get_measured_render_time_cpu(vp))
			gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
			if cyc == 0 and kind < 2:
				dc[kind] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		var ref: float = (cpu[1] + cpu[2]) * 0.5
		d_cpu.append(cpu[0] / maxf(ref, 1e-4))
		d_gpu.append(gpu[0] / maxf((gpu[1] + gpu[2]) * 0.5, 1e-4))
		d_noise.append(cpu[2] / maxf(cpu[1], 1e-4))
	RenderingServer.viewport_set_measure_render_time(vp, false)
	for nd in a_nodes:
		nd.visible = vis_a[nd]
	for nd in b_nodes:
		nd.queue_free()
	d_cpu.sort()
	d_gpu.sort()
	d_noise.sort()
	var rc: float = d_cpu[20]
	print("METRIC t302 Bildzeit %d Baeume, %d Kacheln: Arten/2 Varianten CPU x%.3f, GPU x%.3f, Gegenprobe B/B CPU x%.3f; Draw-Calls %d gegen %d" % [n_trees, groups.size(), rc, d_gpu[20], d_noise[20], dc[0], dc[1]])
	check("T302 Bildzeit Codeanteil (CPU): Arten <= 1,3x 2 Varianten", rc <= 1.3, "x%.3f" % rc)

## T303: Kokosnuss und Bambus ueberstehen Speichern und Laden (echter Weg: save_dict -> Datei -> neue Welt mit pending_save).
func save_load() -> void:
	var inv: Inventory = w.inventory
	inv.items[&"coconut"] = 3
	inv.items[&"bamboo"] = 7
	var path := OS.get_user_data_dir().path_join("t303_check.json")
	var ok := Savegame.write(w.save_dict(), path)
	var rd := Savegame.read(path)
	var d: Dictionary = rd.get("data", {})
	ok = ok and bool(rd.get("ok", false))
	w.queue_free()
	await frames(3)
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	ww.pending_save = d
	root.add_child(ww)
	if not await ToolGuard.await_world(self, ww):
		check("T303 Welt mit Spielstand", false)
		return
	w = ww
	var c: int = w.inventory.count(&"coconut")
	var b: int = w.inventory.count(&"bamboo")
	print("METRIC t303 Speichern/Laden: Kokosnuss 3 -> %d, Bambus 7 -> %d, Arten-Modus nach dem Laden %s" % [c, b, str(w.vegetation.species_mode())])
	check("T303 Kokosnuss und Bambus nach Speichern/Laden gleich (3 / 7), Welt bleibt mit Baumarten", ok and c == 3 and b == 7 and w.vegetation.species_mode(), "%d / %d" % [c, b])
	DirAccess.remove_absolute(path)

func coconut() -> void:
	var inv: Inventory = w.inventory
	var vit: Vitals = w.vitals
	inv.items[&"coconut"] = 2
	var f0 := inv.count(&"fiber")
	vit.quarters = maxi(vit.max_quarters() - 3, 1)
	var q0 := vit.quarters
	var ui = w.ui
	ui.open_panel()
	ui._refresh(true)
	await frames(2)
	var btn := ui._inv_box.find_child("LuggageBtn_coconut", true, false) as Button
	var found := btn != null   # der Knopf baut das Gepaeck neu auf (Knopf danach freigegeben)
	if found:
		btn.pressed.emit()
	await frames(2)
	check("T303 Kokosnuss essen (Knopf im Gepaeck): +1 Viertel, +2 Faser, -1 Kokosnuss", found and vit.quarters == q0 + 1 and inv.count(&"fiber") == f0 + 2 and inv.count(&"coconut") == 1, "Viertel %d->%d, Faser %d->%d, Kokos %d" % [q0, vit.quarters, f0, inv.count(&"fiber"), inv.count(&"coconut")])
	vit.quarters = vit.max_quarters()
	ui._refresh(true)
	btn = ui._inv_box.find_child("LuggageBtn_coconut", true, false) as Button
	if btn != null:
		btn.pressed.emit()
	check("T303 Kokosnuss bei vollem Herz: nur Faser, Herz bleibt voll", vit.quarters == vit.max_quarters() and inv.count(&"fiber") == f0 + 4 and inv.count(&"coconut") == 0, "Faser %d" % inv.count(&"fiber"))
	ui.close_panel()

func scene() -> void:
	w = await new_world("types1")
	if w == null:
		check("Welt", false)
		return
	# Dreiecke je Art (Massstab: alte Fichte)
	var meshes: Array = w.vegetation._wood_meshes()
	var base := tris(meshes[0])
	var row := []
	var worst := 0
	for v in meshes.size():
		var n := tris(meshes[v])
		worst = maxi(worst, n)
		row.append("%s %d" % [TreeSpecies.info(v)["id"], n])
	print("METRIC t302 Dreiecke je Art: %s" % ", ".join(row))
	check("T302 Dreiecke je Art <= 350 (Budget Baum aus T255, tools/round_shapes_check.gd)", worst <= 350, "%d (Fichte %d)" % [worst, base])
	# Laubart je Holzknoten im Shader gesetzt
	var kinds := {}
	for nd in w.vegetation.find_children("*", "MultiMeshInstance3D", true, false):
		var lk = (nd as GeometryInstance3D).get_instance_shader_parameter("leaf_kind")
		if lk != null and int(lk) > 0:
			kinds[int(lk)] = true
	check("T304 Laubart (leaf_kind) an den Holzknoten gesetzt (Birke 1, Eiche 2)", kinds.has(1) and kinds.has(2), str(kinds.keys()))
	await leaves()
	await frame_cost()
	collision()
	yields()
	await coconut()
	# Anteile und Dichte je Inseltyp auf den echten Segmenten
	var dens := {}
	var by_type := {}
	for i in range(-2, 3):
		for j in range(-2, 3):
			var t: StringName = w.segments.island_type(Vector2i(i, j))
			if not by_type.has(t):
				by_type[t] = Vector2i(i, j)
	print("INFO Segmente je Typ: %s" % str(by_type))
	for t in by_type:
		var ij: Vector2i = by_type[t]
		if ij != w.segments.cur:
			w.segments.force_switch(ij)
			var sp: Vector2 = w.terrain.find_spawn()
			w.player.place_at(sp.x, sp.y)
			await frames(5)
		var cnt := species_counts()
		var tot := 0
		for v in cnt:
			tot += int(cnt[v])
		var area := land_area(w.terrain, w.config.size_m)
		dens[t] = tot / maxf(area, 0.001)
		var w8: Dictionary = TreeSpecies.MIX[t]["w"]
		var only := cnt.keys().all(func(v): return w8.has(v))
		var parts := []
		for v in cnt:
			parts.append("%s %.0f%%" % [TreeSpecies.info(v)["id"], 100.0 * cnt[v] / maxf(tot, 1)])
		print("METRIC t302 Segment %s %s: %d Baeume auf %.3f km2 Land (%.0f/km2): %s" % [str(ij), t, tot, area, dens[t], ", ".join(parts)])
		check("T302 %s: nur Arten der Tabelle, Hauptart vorhanden" % t, only and tot > 0, str(cnt))
		var wet := water_trees()
		print("METRIC t303 Segment %s %s: Baeume im/am Wasser %d, davon Mangroven %d, Tiefe %.2f..%.2f m" % [str(ij), t, wet[0], wet[1], wet[2], wet[3]])
		if t == &"tropen":
			check("T303 Tropen: Mangroven stehen alle im Flachwasser 0..0,5 m (und es gibt welche)", wet[1] >= 5 and wet[1] == cnt.get(TreeSpecies.MANGROVE, 0) and wet[2] >= -0.001 and wet[3] <= 0.501, "%d Mangroven, im Wasser %d, Tiefe %.2f..%.2f" % [cnt.get(TreeSpecies.MANGROVE, 0), wet[1], wet[2], wet[3]])
		check("T303 %s: kein anderer Baum unter Ufer+1,5 m" % t, wet[0] == wet[1], "%d am Wasser, %d Mangroven" % [wet[0], wet[1]])
		if t == &"heimat":
			var oak: float = 100.0 * cnt.get(TreeSpecies.EICHE, 0) / maxf(tot, 1)
			var bir: float = 100.0 * cnt.get(TreeSpecies.BIRKE, 0) / maxf(tot, 1)
			check("T302 Heimat: Eiche 25 % und Birke 15 % (+-6)", absf(oak - 25.0) <= 6.0 and absf(bir - 15.0) <= 6.0, "%.1f / %.1f" % [oak, bir])
		yields_tropen_nord()
	var ref := 0.0
	var nref := 0
	for t in dens:
		if TreeSpecies.density(t) >= 1.0:
			ref += dens[t]
			nref += 1
	ref /= maxf(nref, 1)
	for t in [&"fels", &"vulkan"]:
		if dens.has(t):
			var r: float = dens[t] / maxf(ref, 0.001)
			check("T302 %s: Baumdichte je km2 Land <= %.2fx der anderen Typen" % [t, TreeSpecies.density(t) + 0.2], r <= TreeSpecies.density(t) + 0.2, "x%.2f" % r)
	await save_load()
	w.queue_free()
	await frames(3)
	# Gegenprobe alte Welt: keine Laubbaeume, nur die zwei Fichten-Varianten, Ertrag 3 Holz
	w = await new_world("")
	if w == null:
		return
	var oc := species_counts()
	check("T302 alte Welt (gen ohne islands): nur Fichte/Tanne (Varianten 0/1)", oc.keys().all(func(v): return v <= 1) and oc.size() == 2, str(oc))
	var id: int = wood_ids()[0]
	w.inventory.base_cap = 500
	w.gathering.camera = null
	var d := harvest_delta(id)
	d.erase(&"resin")
	d.erase(&"honey")
	check("T302 alte Welt: Ertrag weiter 3 Holz", d == {&"wood": 3}, str(d))

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	pure()
	if not "--pure" in OS.get_cmdline_user_args():
		await scene()
	print("RESULT ", "OK" if fails == 0 else "FAIL %d" % fails)
	quit(1 if fails else 0)
