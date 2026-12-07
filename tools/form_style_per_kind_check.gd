extends SceneTree

## T346: Formstufe je Objektart (trees / creatures / rocks / bushes, je 0/1/2; Standard 2/1/2/0). Ein Skript, Aufruf ueber tools/form_style_per_kind_check.sh:
##   mode=geometry   (kopflos) jede Art folgt nur ihrer Stufe (Dreiecke, geglaettete Normalen), vier+ Kombinationen, Spieler-Datei (alt, fehlend, kaputt), Sichern/Neustart.
##   mode=world      (kopflos) echte Welt mit expect=default|alt2|kaputt: Start, F1-Zeilen (vier + "Alle auf ..."), sofort wirksam, Nachbarn unberuehrt (Netz-Identitaet), Datei, Neustart.
##   Gegenprobe im Stand 2924: tools/form_style_per_kind_probe.gd (nur Aufrufe, die es dort gibt).
##   mode=images     Bildvergleich je Art aus FORM_DIR (n0 n1 n2 cd cx live rc): Abweichung in der Maske der Art <= 2 %, Gegenprobe > 5 %.
const FS := preload("res://tools/form_style_check.gd")
const T_TREE := {0: 56, 1: 116, 2: 224}      ## Baum0 je Stufe (Ist-Werte Stand 9c19de1, TICKETS T346)
const T_ROCK := {0: 42, 1: 28, 2: 48}        ## Fels0
const T_BUSH := {0: 48, 1: 36, 2: 80}        ## Busch0
const T_GUARD := {0: 180, 1: 1096, 2: 1428}  ## Waechter in der Welt (mit 24 Dreiecken Augen)
var fails := 0
var args := {}

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

# ---------------------------------------------------------------- Netze je Art
func kind_meshes(veg: Vegetation) -> Dictionary:
	return {
		&"trees": {"baum0": veg._tree_mesh(0), "baum1": veg._tree_mesh(1)},
		&"rocks": {"fels0": veg._rock_mesh(0), "fels1": veg._rock_mesh(1)},
		&"bushes": {"busch0": veg._bush_mesh(0), "busch1": veg._bush_mesh(1)},
		&"creatures": {"pony": Ponies._body_mesh(), "reh": Wildlife._mesh_for(&"deer"), "hase": Wildlife._mesh_for(&"hare"),
			"nacht": Creatures._kind_mesh(&""), "runner": Creatures._kind_mesh(&"runner"), "guard": Creatures._kind_mesh(&"guard"),
			"wolf": Creatures._kind_mesh(&"wolf"), "giant": Creatures._kind_mesh(&"giant")}}

## [Dreiecke, Anteil geglaetteter Normalen] je Netzname und Art
func measure(veg: Vegetation) -> Dictionary:
	var out := {}
	var all := kind_meshes(veg)
	for k in all:
		out[k] = {}
		for nm in all[k]:
			out[k][nm] = [FS.tris(all[k][nm]), FS.smooth_share(all[k][nm])]
	return out

func set_levels(l: Array) -> void:
	for i in FormStyle.KINDS.size():
		FormStyle.put(FormStyle.KINDS[i], l[i])
	CreatureSurface.sync()

func write_cfg(text: String) -> void:
	var f := FileAccess.open(PlayerSettings.path(), FileAccess.WRITE)
	f.store_string(text)
	f.close()
	PlayerSettings.reload()
	FormStyle.load_from_settings()

func lv() -> Array:
	return [FormStyle.of(&"trees"), FormStyle.of(&"creatures"), FormStyle.of(&"rocks"), FormStyle.of(&"bushes")]

# ---------------------------------------------------------------- Geometrie und Datei
func geometry() -> void:
	var veg := Vegetation.new()
	veg.tree_material = ShaderMaterial.new()
	var table := []
	for l in 3:
		FormStyle.set_all(l)
		table.append(measure(veg))
	# Ist-Werte der gemeinsamen Stufen (Stand 9c19de1) bleiben: set_all(n) = alte Welt
	check("Gemeinsame Stufen wie 2924: Baum0 56/116/224, Fels0 42/28/48, Busch0 48/36/80", table[0][&"trees"]["baum0"][0] == 56 and table[1][&"trees"]["baum0"][0] == 116 and table[2][&"trees"]["baum0"][0] == 224 and table[0][&"rocks"]["fels0"][0] == 42 and table[1][&"rocks"]["fels0"][0] == 28 and table[2][&"rocks"]["fels0"][0] == 48 and table[0][&"bushes"]["busch0"][0] == 48 and table[1][&"bushes"]["busch0"][0] == 36 and table[2][&"bushes"]["busch0"][0] == 80, "%d/%d/%d" % [table[0][&"trees"]["baum0"][0], table[1][&"trees"]["baum0"][0], table[2][&"trees"]["baum0"][0]])
	check("Tabelle kann rot werden: Stufen 0/1/2 unterscheiden sich je Art in den Dreiecken", table[0][&"trees"]["baum0"][0] != table[2][&"trees"]["baum0"][0] and table[1][&"rocks"]["fels0"][0] != table[2][&"rocks"]["fels0"][0] and table[0][&"bushes"]["busch0"][0] != table[2][&"bushes"]["busch0"][0] and table[0][&"creatures"]["pony"][0] != table[2][&"creatures"]["pony"][0], "")
	# Vorgabe ohne Datei
	FormStyle.restore([FormStyle.MID, PackedInt32Array([2, 1, 2, 0])])
	check("Standard: Baeume 2, Tiere 1, Steine 2, Buesche 0", lv() == [2, 1, 2, 0], str(lv()))
	# Kombinationen: jede Art folgt nur ihrer Stufe
	var combos := [[2, 1, 2, 0], [0, 2, 1, 1], [2, 0, 0, 2], [1, 2, 0, 0], [0, 0, 0, 0], [2, 2, 2, 2], [1, 1, 2, 0]]
	for c in combos:
		set_levels(c)
		var m := measure(veg)
		var bad := []
		for i in FormStyle.KINDS.size():
			var kind: StringName = FormStyle.KINDS[i]
			for nm in m[kind]:
				var want: Array = table[c[i]][kind][nm]
				if m[kind][nm][0] != want[0] or absf(m[kind][nm][1] - want[1]) > 0.002:
					bad.append("%s %s %d/%.3f statt %d/%.3f" % [kind, nm, m[kind][nm][0], m[kind][nm][1], want[0], want[1]])
		check("Kombination Baeume %d Tiere %d Steine %d Buesche %d: jede Art genau wie bei gemeinsamer Stufe (Dreiecke und Normalen)" % c, bad.is_empty(), "; ".join(bad.slice(0, 2)))
	# Baeume allein umstellen: Nachbarn bleiben (Grenzfall aus dem Ticket)
	set_levels([1, 1, 1, 1])
	var before := measure(veg)
	FormStyle.put(&"trees", 2)
	var after := measure(veg)
	var same := true
	for k in [&"creatures", &"rocks", &"bushes"]:
		for nm in after[k]:
			same = same and after[k][nm][0] == before[k][nm][0] and is_equal_approx(after[k][nm][1], before[k][nm][1])
	check("Baeume 1 -> 2: Steine, Buesche und Tiere unveraendert, Baeume 116 -> 224", same and before[&"trees"]["baum0"][0] == 116 and after[&"trees"]["baum0"][0] == 224, "%d -> %d" % [before[&"trees"]["baum0"][0], after[&"trees"]["baum0"][0]])
	# Spieler-Datei
	var cases := [
		["fehlende Datei", null, [2, 1, 2, 0], 1],
		["{\"form_style\": 2} (alte Datei)", "{\"form_style\": 2}", [2, 2, 2, 2], 2],
		["{\"form_style\": 0} (alte Datei)", "{\"form_style\": 0}", [0, 0, 0, 0], 0],
		["{\"form_style\": 1}", "{\"form_style\": 1}", [1, 1, 1, 1], 1],
		["Gesamtzahl 2, Baeume 0", "{\"form_style\": 2, \"form_trees\": 0}", [0, 2, 2, 2], 2],
		["nur Baeume 0 (fehlende Felder = Standard)", "{\"form_trees\": 0}", [0, 1, 2, 0], 1],
		["alle vier", "{\"form_trees\": 1, \"form_creatures\": 0, \"form_rocks\": 0, \"form_bushes\": 2}", [1, 0, 0, 2], 1],
		["Gleitkomma 1.0 aus JSON", "{\"form_trees\": 1.0}", [1, 1, 2, 0], 1],
		["kaputte Werte: Text, 9, 1.5, null", "{\"form_trees\": \"x\", \"form_creatures\": 9, \"form_rocks\": 1.5, \"form_bushes\": null}", [2, 1, 2, 0], 1],
		["kaputte Werte: -1, true, NaN-Text", "{\"form_trees\": -1, \"form_creatures\": true, \"form_rocks\": \"NaN\", \"form_bushes\": [1]}", [2, 1, 2, 0], 1],
		["Gesamtzahl kaputt (7), ein Wert gut", "{\"form_style\": 7, \"form_bushes\": 2}", [2, 1, 2, 2], 1],
		["Gesamtzahl Text", "{\"form_style\": \"glatt\"}", [2, 1, 2, 0], 1],
		["kaputtes JSON", "{kaputt", [2, 1, 2, 0], 1],
		["leere Datei", "", [2, 1, 2, 0], 1],
	]
	for c in cases:
		if c[1] == null:
			if FileAccess.file_exists(PlayerSettings.path()):
				DirAccess.remove_absolute(PlayerSettings.path())
			PlayerSettings.reload()
			FormStyle.load_from_settings()
		else:
			write_cfg(c[1])
		check("Spieler-Datei %s -> %s" % [c[0], str(c[2])], lv() == c[2] and FormStyle.level == c[3], "%s, Vorgabe %d" % [str(lv()), FormStyle.level])
		var m := measure(veg)
		check("   Netze folgen der Datei (Baum %d, Fels %d, Busch %d)" % [T_TREE[c[2][0]], T_ROCK[c[2][2]], T_BUSH[c[2][3]]], m[&"trees"]["baum0"][0] == T_TREE[c[2][0]] and m[&"rocks"]["fels0"][0] == T_ROCK[c[2][2]] and m[&"bushes"]["busch0"][0] == T_BUSH[c[2][3]], "%d/%d/%d" % [m[&"trees"]["baum0"][0], m[&"rocks"]["fels0"][0], m[&"bushes"]["busch0"][0]])
	# Sichern und Neustart
	write_cfg("{\"form_style\": 2}")
	FormStyle.save_kind(&"rocks", 0)
	FormStyle.save_kind(&"bushes", 1)
	var raw := FileAccess.get_file_as_string(PlayerSettings.path())
	FormStyle.set_all(2)   # Zustand zerstoeren, dann aus der Datei lesen (= Neustart)
	PlayerSettings.reload()
	FormStyle.load_from_settings()
	check("Sichern/Neustart: Steine 0 und Buesche 1 ueberleben, der Rest bleibt 2 (alte Gesamtzahl)", lv() == [2, 2, 0, 1] and raw.contains("\"form_rocks\": 0") and raw.contains("\"form_style\": 2"), "%s" % str(lv()))
	FormStyle.save_all(1)
	PlayerSettings.reload()
	FormStyle.set_all(0)
	FormStyle.load_from_settings()
	check("Alle auf Mittel gesichert: alle vier 1 nach Neustart, Vorgabe 1", lv() == [1, 1, 1, 1] and FormStyle.level == 1, str(lv()))
	# Kein Absturz bei unbekannter Art
	check("Unbekannte Art faellt auf die Vorgabe zurueck, kein Absturz", FormStyle.of(&"gibtsnicht") == FormStyle.level, "")
	# Vorbau im Thread: Netze einer Art, waehrend der Hauptprozess eine andere umstellt (Segment-Vorbau baut im Thread)
	FormStyle.set_all(1)
	var res := [0]
	var th := Thread.new()
	th.start(func():
		for i in 40:
			res[0] += FS.box_tris())
	for i in 40:
		FormStyle.put(&"trees", i % 3)   # andere Art als die gelesene
	th.wait_to_finish()
	check("Thread baut Tierkaesten (Stufe 1: 40 x 108 Dreiecke), waehrend die Baumstufe im Hauptprozess wechselt", res[0] == 40 * 108, str(res[0]))
	veg.free()

# ---------------------------------------------------------------- Welt
func tri_of(mm: MultiMeshInstance3D) -> int:
	return FS.tris((mm as MultiMeshInstance3D).multimesh.mesh)

func world_mode() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	PlayerSettings.reload()
	var expect: String = args.get("expect", "default")
	var want: Array = {"default": [2, 1, 2, 0], "alt2": [2, 2, 2, 2], "kaputt": [2, 1, 2, 0]}[expect]
	FormStyle.set_all(0)   # Pruefstand: Voreinstellung der Klasse bewusst falsch, die Welt liest die Datei selbst
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var veg: Vegetation = w.vegetation
	var cs: Creatures = w.creatures
	var tree_mm := func(): return veg.variant_nodes[&"wood"][0] as MultiMeshInstance3D
	var rock_mm := func(): return veg.variant_nodes[&"stone"][0] as MultiMeshInstance3D
	var bush_mm := func(): return veg.variant_nodes[&"fiber"][0] as MultiMeshInstance3D
	var guard := func(): return FS.tris((cs._mms[&"guard"].multimesh as MultiMesh).mesh)
	var counts := func(): return [tri_of(tree_mm.call()), guard.call(), tri_of(rock_mm.call()), tri_of(bush_mm.call())]
	var expect_counts := func(l: Array): return [T_TREE[l[0]], T_GUARD[l[1]], T_ROCK[l[2]], T_BUSH[l[3]]]
	check("Start (%s): Stufen %s" % [expect, str(want)], lv() == want, str(lv()))
	check("Start (%s): Netze der Welt je Art wie die Stufe (Baum/Waechter/Fels/Busch)" % expect, counts.call() == expect_counts.call(want), "%s statt %s" % [str(counts.call()), str(expect_counts.call(want))])
	# Kachelknoten (neue Segmentstuecke) nutzen dieselbe Stufe
	var tile_bad := 0
	var tile_n := 0
	for tile in veg._by_idx.values():
		for pr in [["nodes_wood", 0, &"trees"], ["nodes_stone", 2, &"rocks"], ["nodes_fiber", 3, &"bushes"]]:
			var tn: Array = tile.get("nodes_" + String(pr[0]).substr(6), [])
			if not tn.is_empty():
				tile_n += 1
				if tri_of(tn[0]) != expect_counts.call(want)[pr[1]]:
					tile_bad += 1
	check("Start (%s): Kachelknoten (%d) zeigen dieselbe Stufe wie die Gesamtknoten" % [expect, tile_n], tile_bad == 0, "%d abweichend" % tile_bad)
	var opt: OptionButton = w.cheat.find_child("FormStyleOption", true, false)
	var kind_opt := {}
	for k in FormStyle.KINDS:
		kind_opt[k] = w.cheat.find_child("FormKindOption_" + String(k), true, false)
	var rows_ok := opt != null and opt.item_count == 4
	for k in FormStyle.KINDS:
		rows_ok = rows_ok and kind_opt[k] != null and (kind_opt[k] as OptionButton).item_count == 3 and (kind_opt[k] as OptionButton).selected == FormStyle.of(k)
	check("F1 > Grafik: vier Zeilen (je 3 Stufen, Anzeige = aktuelle Stufe) plus \"Alle auf ...\"", rows_ok, "")
	if not rows_ok:
		quit(1)
		return
	if expect == "default":
		var ids := func(): return [(tree_mm.call() as MultiMeshInstance3D).multimesh.mesh.get_instance_id(), (cs._mms[&"guard"].multimesh as MultiMesh).mesh.get_instance_id(), (rock_mm.call() as MultiMeshInstance3D).multimesh.mesh.get_instance_id(), (bush_mm.call() as MultiMeshInstance3D).multimesh.mesh.get_instance_id()]
		# jede Art einzeln, jede andere Stufe: sofort wirksam, Nachbarn unberuehrt (gleiches Netzobjekt), Datei gesichert
		for step in [[&"trees", 0], [&"trees", 1], [&"bushes", 2], [&"bushes", 1], [&"rocks", 0], [&"rocks", 1], [&"creatures", 0], [&"creatures", 2], [&"creatures", 1], [&"trees", 2], [&"rocks", 2], [&"bushes", 0]]:
			var k: StringName = step[0]
			var i: int = FormStyle.KINDS.find(k)
			var before_ids: Array = ids.call()
			(kind_opt[k] as OptionButton).item_selected.emit(step[1])
			var immediate: Array = counts.call()   # gleich nach dem Umschalten, ohne Bild dazwischen
			await process_frame
			var now_ids: Array = ids.call()
			var l := lv()
			var file := FileAccess.get_file_as_string(PlayerSettings.path())
			var others_same := true
			for j in 4:
				if j != i and now_ids[j] != before_ids[j]:
					others_same = false
			check("%s -> %d: eigene Netze sofort neu (%d Dreiecke), andere Arten unberuehrt (gleiches Netzobjekt), Datei \"%s\": %d" % [k, step[1], expect_counts.call(l)[i], FormStyle.KIND_KEYS[k], step[1]],
				immediate == expect_counts.call(l) and counts.call() == expect_counts.call(l) and l[i] == step[1] and others_same and now_ids[i] != before_ids[i] and file.contains("\"%s\": %d" % [FormStyle.KIND_KEYS[k], step[1]]), "%s, Stufen %s" % [str(immediate), str(l)])
		check("Nach den Einzelschritten wieder Standard 2/1/2/0", lv() == [2, 1, 2, 0], str(lv()))
		# vier Kombinationen ueber die Zeilen, u. a. Baeume 2 + Buesche 0 gleichzeitig (Standard) und das Gegenteil
		for c in [[0, 2, 1, 1], [2, 0, 0, 2], [1, 1, 2, 0], [2, 1, 2, 0]]:
			for i in 4:
				(kind_opt[FormStyle.KINDS[i]] as OptionButton).item_selected.emit(c[i])
			await process_frame
			check("Kombination %s ueber F1: Netze %s" % [str(c), str(expect_counts.call(c))], lv() == c and counts.call() == expect_counts.call(c), "%s" % str(counts.call()))
			var sel_ok := true
			for i in 4:
				sel_ok = sel_ok and (kind_opt[FormStyle.KINDS[i]] as OptionButton).selected == c[i]
		# "Alle auf ..." setzt alle vier und die Vorgabe
		opt.item_selected.emit(3)
		await process_frame
		var file2 := FileAccess.get_file_as_string(PlayerSettings.path())
		check("Alle auf Glatt: alle vier 2, Netze %s, Datei form_style 2, Zeilen angeglichen" % str(expect_counts.call([2, 2, 2, 2])), lv() == [2, 2, 2, 2] and counts.call() == expect_counts.call([2, 2, 2, 2]) and file2.contains("\"form_style\": 2") and (kind_opt[&"bushes"] as OptionButton).selected == 2 and opt.selected == 0, "%s %s" % [str(lv()), str(counts.call())])
		opt.item_selected.emit(1)
		await process_frame
		check("Alle auf Kloetzchen: alle vier 0 (eckig), Netze %s" % str(expect_counts.call([0, 0, 0, 0])), lv() == [0, 0, 0, 0] and counts.call() == expect_counts.call([0, 0, 0, 0]), str(counts.call()))
		# danach eine Art einzeln: Vorgabe und die anderen bleiben
		(kind_opt[&"bushes"] as OptionButton).item_selected.emit(1)
		await process_frame
		check("Nach \"Alle auf 0\" nur Buesche 1: Rest bleibt 0, Vorgabe 0", lv() == [0, 0, 0, 1] and FormStyle.level == 0, "%s Vorgabe %d" % [str(lv()), FormStyle.level])
		# Neustart: Zustand aus der Datei
		PlayerSettings.reload()
		FormStyle.set_all(2)
		FormStyle.load_from_settings()
		check("Neustart: Stufen [0,0,0,1] aus der Datei", lv() == [0, 0, 0, 1], str(lv()))
	# Spielbetrieb nach dem Umschalten: zwei Sekunden weiterlaufen (Segment, Tiere)
	for i in 120:
		await process_frame
	check("2 s weitergelaufen ohne Absturz, Welt vollstaendig", ToolGuard.world_problem(w) == "", "")

# ---------------------------------------------------------------- Bilder
## Bildspalten eines Platzes im Reihenbild: +-0,3 Platzabstand um die Mitte (Schatten der Nachbarn bleiben draussen).
func slot_range(xs: Array, i: int, w: int) -> Vector2i:
	var gap: float = (xs[xs.size() - 1] - xs[0]) / float(xs.size() - 1)
	return Vector2i(clampi(int(xs[i] - 0.3 * gap), 0, w), clampi(int(xs[i] + 0.3 * gap), 0, w))

const MASK_Y_MAX := 395   ## Zeilen unterhalb (Fuesse, Bodenschatten) zaehlen nicht: Schatten der Nachbarn haengen von deren Stufe ab

func images() -> void:
	var dir := OS.get_environment("FORM_DIR")
	var names := ["n0", "n1", "n2", "cd", "cx", "live", "rc"]
	var im := {}
	for k in names:
		var img := Image.load_from_file("%s/%s/formen_reihe.png" % [dir, k])
		if img == null:
			check("Bild %s vorhanden" % k, false, "")
			return
		im[k] = img
	var slots := FileAccess.get_file_as_string("%s/n1/formen_reihe.slots" % dir).split(" ")
	var xs := []
	for s in slots:
		xs.append(float(s))
	var w: int = (im["n0"] as Image).get_width()
	var h: int = (im["n0"] as Image).get_height()
	var kind_slots := {&"creatures": [0, 1, 2, 3, 4], &"bushes": [5], &"rocks": [6], &"trees": [7]}
	var combos := {"cd": [2, 1, 2, 0], "cx": [0, 2, 1, 2], "live": [2, 1, 2, 0]}
	var worst_new := 0.0
	for kind in FormStyle.KINDS:
		var ki: int = FormStyle.KINDS.find(kind)
		# Maske: Pixel im Bereich der Art, die von der Stufe dieser Art abhaengen (zwei der drei gemeinsamen Bilder verschieden)
		var mask := []
		for si in kind_slots[kind]:
			var r := slot_range(xs, si, w)
			for y in mini(h, MASK_Y_MAX):
				for x in range(r.x, r.y):
					var c0: Color = (im["n0"] as Image).get_pixel(x, y)
					var c1: Color = (im["n1"] as Image).get_pixel(x, y)
					var c2: Color = (im["n2"] as Image).get_pixel(x, y)
					if FS.pix_diff(c0, c2) > 0.05 or FS.pix_diff(c1, c2) > 0.05 or FS.pix_diff(c0, c1) > 0.05:
						mask.append(Vector2i(x, y))
		check("Maske der Art %s: >= 400 Pixel (Messung hat etwas zu messen)" % kind, mask.size() >= 400, "%d Pixel" % mask.size())
		for cn in combos:
			var l: int = combos[cn][ki]
			var dev := mean_dev(im[cn], im["n%d" % l], mask)
			worst_new = maxf(worst_new, dev)
			check("%s: Art %s (Stufe %d) entspricht dem Bild mit gemeinsamer Stufe %d (<= 2 %%)" % [cn, kind, l, l], dev <= 0.02, "%.2f %%" % (dev * 100.0))
			var wrong := mean_dev(im[cn], im["n%d" % ((l + 1) % 3)], mask)
			var wrong2 := mean_dev(im[cn], im["n%d" % ((l + 2) % 3)], mask)
			check("Gegenprobe %s/%s: die beiden anderen Stufen weichen deutlich ab (> 5 %%)" % [cn, kind], wrong > 0.05 and wrong2 > 0.05, "%.1f / %.1f %%" % [wrong * 100.0, wrong2 * 100.0])
		# Stand 2924 (rc: gleiche Datei mit den vier Werten, dort wirkungslos): Standardbild der Art muss abweichen, sofern die Art vom globalen Wert 1 abweicht
		var d_rc := mean_dev(im["rc"], im["n%d" % combos["cd"][ki]], mask)
		print("METRIC Stand 2924, Art %s (Soll Stufe %d): Abweichung %.2f %%" % [kind, combos["cd"][ki], d_rc * 100.0])
		if combos["cd"][ki] != 1:
			check("Gegenprobe Stand 2924: Art %s zeigt dort NICHT ihre Stufe %d (Abweichung > 5 %%)" % [kind, combos["cd"][ki]], d_rc > 0.05, "%.1f %%" % (d_rc * 100.0))
	print("METRIC schlechteste Abweichung je Art neuer Stand: %.2f %%" % (worst_new * 100.0))

func mean_dev(a: Image, b: Image, mask: Array) -> float:
	var s := 0.0
	for p in mask:
		s += FS.pix_diff(a.get_pixel(p.x, p.y), b.get_pixel(p.x, p.y))
	return s / float(maxi(mask.size(), 1))

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() == 2 else "1"
	var mode: String = args.get("mode", "geometry")
	match mode:
		"geometry":
			geometry()
		"world":
			await world_mode()
		"images":
			images()
	print("FORM-KIND %s %s" % [mode, "OK" if fails == 0 else "ROT (%d)" % fails])
	quit(1 if fails > 0 else 0)
