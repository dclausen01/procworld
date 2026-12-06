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
			tot += int(w8[v])
		var row := []
		for v in w8:
			var got := float(cnt.get(v, 0)) / 2000.0
			var want := 100.0 * float(w8[v]) / tot
			worst = maxf(worst, absf(got - want))
			row.append("%s %.1f/%d" % [TreeSpecies.info(v)["id"], got, int(w8[v])])
		check("T302 %s: nur Arten der Tabelle" % t, cnt.keys().all(func(v): return w8.has(v)), str(cnt.keys()))
		print("METRIC t302 Anteile %s: %s" % [t, ", ".join(row)])
	check("T302 Anteile = Tabelle (+-0,5 Prozentpunkte)", worst <= 0.5, "%.2f" % worst)
	# Ufer-Arten: Weide (<= 4 m) und Mangrove (<= 2,5 m) nur nahe am Wasser
	var far_w := 0
	var near_w := 0
	var far_m := 0
	for k in 20000:
		var u := float(k) / 20000.0
		far_w += 1 if TreeSpecies.pick(&"moor", u, 10.0) == TreeSpecies.WEIDE else 0
		near_w += 1 if TreeSpecies.pick(&"moor", u, 3.0) == TreeSpecies.WEIDE else 0
		far_m += 1 if TreeSpecies.pick(&"tropen", u, 3.0) == TreeSpecies.MANGROVE else 0
	check("T302 Weide nur bis 4 m ueber Wasser, Mangrove nur bis 2,5 m", far_w == 0 and far_m == 0 and near_w > 5000, "Weide 10 m %d, 3 m %d; Mangrove 3 m %d" % [far_w, near_w, far_m])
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
			check("T303 Ertrag %s = %s" % [TreeSpecies.info(e[0])["id"], str(e[1])], id >= 0 and d == e[1], str(d))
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

## Abdeckung und Mittelfarbe eines Baums im Bild: Bild mit und ohne Baum vergleichen.
func tree_px(id: int, aim_h: float) -> Array:
	var g: Gathering = w.gathering
	await frames(4)
	var a := root.get_viewport().get_texture().get_image()
	w.vegetation.set_node_active(&"wood", g.indices[id], false)
	await frames(4)
	var b := root.get_viewport().get_texture().get_image()
	w.vegetation.set_node_active(&"wood", g.indices[id], true)
	var n := 0
	var acc := Color(0, 0, 0)
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
				acc += ca
	return [n, Color(acc.r / maxf(n, 1), acc.g / maxf(n, 1), acc.b / maxf(n, 1)), a]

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
		var row := {}
		for nm in ["Sommer", "Herbst", "Winter"]:
			w.weather.season_forced = {"Sommer": 4.5, "Herbst": 7.5, "Winter": 10.5}[nm]   # Zeit steht: Weather._update_season nimmt season_forced
			w.weather.set_cover(0.0)
			var r: Array = await tree_px(best, 4.5)
			row[nm] = r
			(r[2] as Image).save_png("res://renders/t304_%s_%s.png" % [TreeSpecies.info(sp)["id"], nm.to_lower()])
		out[sp] = row
		print("METRIC t304 %s: Sommer %d px %s, Herbst %d px %s, Winter %d px" % [TreeSpecies.info(sp)["id"], row["Sommer"][0], str(row["Sommer"][1]), row["Herbst"][0], str(row["Herbst"][1]), row["Winter"][0]])
	for sp in [TreeSpecies.BIRKE, TreeSpecies.EICHE]:
		if not out.has(sp):
			continue
		var s: Array = out[sp]["Sommer"]
		var h: Array = out[sp]["Herbst"]
		var wi: Array = out[sp]["Winter"]
		var cs: Color = s[1]
		var ch: Color = h[1]
		check("T304 %s: Sommer gruen (Farbton >= 80 Grad), Herbst gelb/braun (<= 65 Grad)" % TreeSpecies.info(sp)["id"], cs.h * 360.0 >= 80.0 and ch.h * 360.0 <= 65.0 and s[0] > 300, "%.0f / %.0f Grad" % [cs.h * 360.0, ch.h * 360.0])
		check("T304 %s: Winter kahl (<= 45 %% der Sommerflaeche)" % TreeSpecies.info(sp)["id"], int(wi[0]) <= 0.45 * int(s[0]), "%d / %d px" % [wi[0], s[0]])
	if out.has(TreeSpecies.FICHTE):
		var fs: Array = out[TreeSpecies.FICHTE]["Sommer"]
		var fw: Array = out[TreeSpecies.FICHTE]["Winter"]
		var fh: Color = out[TreeSpecies.FICHTE]["Herbst"][1]
		check("T304 Gegenprobe Fichte (immergruen): Winterflaeche >= 70 % (Hintergrund wechselt mit der Jahreszeit), Herbst bleibt gruen (>= 80 Grad)", int(fw[0]) >= 0.7 * int(fs[0]) and fh.h * 360.0 >= 80.0, "%d / %d px, Herbst %.0f Grad" % [fw[0], fs[0], fh.h * 360.0])
	w.ui.visible = true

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
