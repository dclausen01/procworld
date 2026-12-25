extends "res://tools/moor_check.gd"

## T548: jeder Inseltyp mit eigener Handschrift (Hoehe, Steilheit, Tuempel, Wald). Aufruf ueber tools/island_look_check.sh. Teile: daten | bild
## daten (kopflos): 20 Seeds, 10-km-Segmente, je Seed dasselbe Segment als jeder Typ; Vergleich mit dem Mischwald und mit der alten Fassung.
## bild (xvfb, kleine Welt): dasselbe Segment als jeder Typ, gleiche Kamera, 12 Uhr klar: Farbabstand zum Mischwald, Pflanzen- und Wasserpixel; Aufstieg zu Fuss.
const NEU := 2
const TYPEN := [&"mischwald", &"nord", &"tropen", &"fels", &"moor"]
const HOEHE := {&"mischwald": Vector2(140, 170), &"nord": Vector2(260, 300), &"tropen": Vector2(40, 80), &"fels": Vector2(280, 320), &"moor": Vector2(25, 70)}
const TUEMPEL := {&"mischwald": Vector2i(0, 0), &"nord": Vector2i(4, 10), &"tropen": Vector2i(6, 16), &"fels": Vector2i(0, 0), &"moor": Vector2i(6, 16)}
const BAEUME := {&"nord": Vector2(0.8, 1.0), &"tropen": Vector2(1.25, 9.0), &"fels": Vector2(0.3, 0.5), &"moor": Vector2(1.5, 9.0), &"vulkan": Vector2(0.15, 0.35)}

func plain(sd: int, t: StringName, ver: int) -> HeightField:
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg_for(sd, t, ver))
	return f

## Hoehen auf einem Raster (m), zum Vergleichen
func raster(f: HeightField) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for j in 24:
		for i in 24:
			out.append(f.base_height_at(-4600.0 + i * 400.0, -4600.0 + j * 400.0))
	return out

## gleich bis auf Rundung (base_height_at rechnet in schon gebauten Kacheln minimal anders)
func gleich(a: HeightField, b: HeightField) -> bool:
	var x := raster(a)
	var y := raster(b)
	for i in x.size():
		if absf(x[i] - y[i]) > 0.01:
			return false
	return true

## Kueste: [Rasterpunkte, an denen Land und Meer getauscht sind, groesster Abstand (m) eines solchen Punkts zur alten Uferlinie]. Die Gitterpunkte tauschen nie;
## dazwischen wird gemischt, und wo das Land flacher ansteigt, wandert die Linie innerhalb der Zelle.
func ufer(a: HeightField, b: HeightField) -> Array:
	var n := 0
	var weit := 0.0
	for j in 60:
		for i in 60:
			var x := -4500.0 + i * 150.0
			var z := -4500.0 + j * 150.0
			var land := b.base_height_at(x, z) > b.water_level
			if (a.base_height_at(x, z) > a.water_level) == land:
				continue
			n += 1
			var d := 0.25
			while d < 20.0:
				var hit := false
				for k in 32:
					var q := Vector2(x, z) + Vector2.from_angle(k * TAU / 32.0) * d
					hit = hit or (b.base_height_at(q.x, q.y) > b.water_level) != land
				if hit:
					break
				d += 0.25
			weit = maxf(weit, d)
	return [n, weit]

## Anteil steiler Stellen (> 35 Grad) am Land 
func steil(f: HeightField) -> float:
	var n := 0
	var s := 0
	for j in 70:
		for i in 70:
			var x := -4550.0 + i * 130.0
			var z := -4550.0 + j * 130.0
			if f.base_height_at(x, z) > f.water_level + 1.0:
				n += 1
				s += int(Vector2(f.base_height_at(x + 4, z) - f.base_height_at(x - 4, z), f.base_height_at(x, z + 4) - f.base_height_at(x, z - 4)).length() / 8.0 > 0.7)
	return float(s) / maxi(n, 1)

func landkacheln(f: HeightField, s: int, count: int) -> Array:
	var spots: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	for i in 400:
		var key := Vector2i(rng.randi_range(-10, 9), rng.randi_range(-10, 9))
		var land := 0
		for q in 16:
			var at := (Vector2(key) + Vector2(q % 4 + 0.5, q / 4 + 0.5) / 4.0) * Vegetation.TILE_M
			land += int(f.base_height_at(at.x, at.y) > f.water_level + 3.0)
		if land >= 12 and not spots.has(key):
			spots.append(key)
		if spots.size() >= count:
			break
	return spots

## Anteil des Landes im Umkreis von 700 m, den man vom Startpunkt zu Fuss erreicht (bergauf hoechstens 45 Grad wie der Spieler, bergab frei, 6-m-Raster)
func zu_fuss(f: HeightField) -> float:
	var o := f.find_spawn()
	const N := 233
	const ST := 6.0
	var h := PackedFloat32Array()
	h.resize(N * N)
	var land := 0
	for j in N:
		for i in N:
			h[j * N + i] = f.height_at(o.x + (i - N / 2) * ST, o.y + (j - N / 2) * ST)
			land += int(h[j * N + i] > f.water_level + 0.5)
	var seen := PackedByteArray()
	seen.resize(N * N)
	var todo := PackedInt32Array([(N / 2) * N + N / 2])
	seen[todo[0]] = 1
	var got := 0
	while not todo.is_empty():
		var k := todo[todo.size() - 1]
		todo.remove_at(todo.size() - 1)
		got += int(h[k] > f.water_level + 0.5)
		var ci := k % N
		var cj := k / N
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]:
			var i := ci + d.x
			var j := cj + d.y
			if i < 0 or j < 0 or i >= N or j >= N or seen[j * N + i] == 1 or h[j * N + i] < f.water_level - 3.0:
				continue
			if h[j * N + i] - h[k] <= Vector2(d).length() * ST:
				seen[j * N + i] = 1
				todo.append(j * N + i)
	return float(got) / maxi(land, 1)

func daten() -> void:
	var von := 1
	var bis := 20
	for a in OS.get_cmdline_user_args():
		if a.begins_with("bis="):
			bis = int(a.substr(4))
		elif a.begins_with("von="):
			von = int(a.substr(4))
	var tops := {}
	var ponds := {}
	var steep := {}
	var wood_n := {}
	var walk := {}
	var weiteste := 0.0
	var bad := {"gleich": [], "kueste": [], "alt": [], "fest": [], "lage": []}
	for t: StringName in TYPEN + [&"vulkan"]:
		tops[t] = []
		ponds[t] = []
		steep[t] = 0.0
		wood_n[t] = 0
	for s in range(von, bis + 1):
		var sd := Segments.segment_seed(s, 1, 1)
		var w0 := plain(sd, &"mischwald", 0)   # Gelaende vor T547
		var keys := landkacheln(w0, s, 4)
		var line := ""
		for t: StringName in TYPEN + [&"vulkan"]:
			# Ruinen (17 s je Insel) nur fuer drei Welten; sonst Tuempel ohne Sperrflaechen
			var f := field(sd, t, NEU) if s <= 2 and TUEMPEL.get(t, Vector2i.ZERO).y > 0 else plain(sd, t, NEU)
			if not f.has_meta("ruins"):
				f.make_lakes([])
			var ps := ponds_of(f)
			if t != &"vulkan":
				tops[t].append(top_of(f))
				ponds[t].append(ps.size())
				var cf := plain(sd, t, NEU)
				var cf_zelle := cf.cell
				var cd := ufer(cf, w0)
				weiteste = maxf(weiteste, float(cd[1]))
				cf.free()
				if int(cd[0]) > 18 or float(cd[1]) > cf_zelle:
					bad["kueste"].append("%s %d: %s" % [t, s, str(cd)])
			for p: Dictionary in ps:
				var c: Vector2 = p["pos"]
				var above := f.base_height_at(c.x, c.y) - f.water_level
				if above <= 0.0 or above > 25.0 or f.water_surface_at(c.x, c.y) - f.height_at(c.x, c.y) < 0.2 or f.water_surface_at(c.x, c.y) - f.height_at(c.x, c.y) > 1.1:
					bad["lage"].append("%s %d: %.1f m hoch, %.2f m tief" % [t, s, above, f.water_surface_at(c.x, c.y) - f.height_at(c.x, c.y)])
			steep[t] += steil(f) / (bis - von + 1)
			for n in trees(f, keys):
				wood_n[t] += n
			line += " %s %.0f m/%d T;" % [t, top_of(f), ps.size()]
			if s <= 3:
				var f2 := plain(sd, t, NEU)
				if not f.has_meta("ruins"):
					f2.make_lakes([])
					if str(ponds_of(f2)) != str(ps):
						bad["gleich"].append("%s %d Tuempel" % [t, s])
				walk[t] = walk.get(t, []) + [zu_fuss(f)]
				if not gleich(f2, f):
					bad["gleich"].append("%s %d" % [t, s])
				f2.free()
				# b3046-Welten (shapes 1): nur das Moor hat eine Form, alle anderen Typen wie vor T547
				var f1 := plain(sd, t, 1)
				var ref := plain(sd, t, 0)
				if gleich(f1, ref) != (t != &"moor") or (t == &"moor" and not gleich(f1, f)):
					bad["alt"].append("%s %d" % [t, s])
				if t == &"vulkan" and (not gleich(f, ref) or f.crater != ref.crater or not f.has_crater()):
					bad["fest"].append("vulkan %d" % s)
				f1.free()
				ref.free()
			f.free()
		if s <= 3:
			var h2 := plain(sd, &"heimat", NEU)
			var h0 := plain(sd, &"heimat", 0)
			if not gleich(h2, h0) or trees(h2, keys) != trees(h0, keys):
				bad["fest"].append("heimat %d" % s)
			h2.free()
			h0.free()
		w0.free()
		print("METRIC Seed %d:%s" % [s, line])
	for t: StringName in TYPEN:
		var hs: Array = tops[t]
		var ns: Array = ponds[t]
		var b: Vector2 = HOEHE[t]
		var c: Vector2i = TUEMPEL[t]
		check("%s: hoechste Erhebung %.0f bis %.0f m (Seeds %d bis %d)" % [t, b.x, b.y, von, bis], hs.min() >= b.x and hs.max() <= b.y, "%.0f bis %.0f m" % [hs.min(), hs.max()])
		check("%s: %d bis %d Tuempel" % [t, c.x, c.y], ns.min() >= c.x and ns.max() <= c.y, "%d bis %d" % [ns.min(), ns.max()])
	check("Tuempel im Flachland (0 bis 25 m ueber dem Meer) und 0,2 bis 1,1 m tief", bad["lage"].is_empty(), str(bad["lage"]))
	check("Nord und Fels schroffer als Mischwald, Tropen und Moor hoechstens halb so steil", steep[&"nord"] > steep[&"mischwald"] and steep[&"fels"] > steep[&"mischwald"] and maxf(steep[&"tropen"], steep[&"moor"]) < 0.5 * steep[&"mischwald"],
		", ".join(TYPEN.map(func(t): return "%s %.0f %%" % [t, 100.0 * steep[t]])))
	for t: StringName in BAEUME:
		var q := float(wood_n[t]) / maxf(wood_n[&"mischwald"], 1.0)
		check("%s: Baeume je Mischwald-Baum %.2f bis %.2f" % [t, BAEUME[t].x, BAEUME[t].y], q >= BAEUME[t].x and q <= BAEUME[t].y, "%.2f" % q)
	for t: StringName in ([&"nord", &"fels"] if not walk.is_empty() else []):
		check("%s: zu Fuss vom Start aus erreichbares Land (700 m) >= 0,75 x Mischwald" % t, mittel(walk[t]) >= 0.75 * mittel(walk[&"mischwald"]), "%.0f %% gegen %.0f %%, je Seed %s" % [100.0 * mittel(walk[t]), 100.0 * mittel(walk[&"mischwald"]), str(walk[t].map(func(x): return snappedf(x, 0.01)))])
	check("Kuestenlinie aller Typen wie vorher (hoechstens eine Gitterzelle verschoben, <= 0,5 % der Punkte)", bad["kueste"].is_empty(), "hoechstens %.1f m %s" % [weiteste, str(bad["kueste"])])
	if von > 3:
		return
	check("Heimat und Vulkan: Gelaende und Krater wie vorher, Heimat samt Baeumen (Seeds 1 bis 3)", bad["fest"].is_empty(), str(bad["fest"]))
	check("Welten aus b3046 (shapes 1): nur das Moor geformt (Seeds 1 bis 3)", bad["alt"].is_empty(), str(bad["alt"]))
	check("zweimal gebaut = gleich (Seeds 1 bis 3)", bad["gleich"].is_empty(), str(bad["gleich"]))

func mittel(a: Array) -> float:
	var sum := 0.0
	for x: float in a:
		sum += x
	return sum / maxi(a.size(), 1)

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	return root.get_texture().get_image()

## Anteil verschiedener Bildpunkte
func unterschied(a: Image, b: Image, lim := 0.06, von := 0.0, bis := 1.0) -> float:
	var n := 0
	var d := 0
	for y in range(int(a.get_height() * von), int(a.get_height() * bis), 3):
		for x in range(0, a.get_width(), 3):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			n += 1
			d += int(absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > lim)
	return float(d) / n

func bild() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "3"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	calm()
	var ij := Vector2i(1, 0)
	var spots: Array = []
	var sp := Vector2.ZERO
	var boden := {}
	var blick := {}
	var pflanzen := {}
	for t: StringName in [&"mischwald", &"nord", &"tropen", &"fels", &"moor", &"vulkan"]:
		w.segments.set("type_test", {ij: t})
		if w.segments.cur == ij:
			go(Vector2i.ZERO)
			await frames(3)
		go(ij)
		await frames(20)
		calm()
		if w.terrain.config.island_type != t:
			check("%s: Vergleichsinsel hat den Typ" % t, false, str(w.terrain.config.island_type))
			return
		if spots.is_empty():   # Standorte aus dem Mischwald, fuer alle Typen dieselben (Kuestenlinie ist gleich)
			sp = w.terrain.find_spawn()
			for k in 60:
				var q := sp + Vector2.from_angle(k * 2.4) * (30.0 + 12.0 * k)
				var above: float = w.terrain.base_height_at(q.x, q.y) - w.terrain.water_level
				if above > 6.0 and above < 60.0 and w.terrain.water_surface_at(q.x, q.y) < w.terrain.height_at(q.x, q.y):
					spots.append(q)
				if spots.size() >= 3:
					break
		var g: Array = []
		for q: Vector2 in spots:
			g.append(await ground(q, 0.0))
		boden[t] = g
		await stand(sp, 0.0, 0.0, 2)
		var cam := Camera3D.new()   # ueber dem Meer, Blick ueber die ganze Insel
		w.add_child(cam)
		cam.far = 3000.0
		cam.look_at_from_position(Vector3(0.0, w.terrain.water_level + 150.0, 780.0), Vector3(0.0, w.terrain.water_level + 45.0, 0.0))
		cam.make_current()
		await frames(8)
		var bild_t := shot()
		bild_t.save_png("res://renders/t548_%s.png" % t)
		blick[t] = bild_t
		wood(false)
		await frames(3)
		var ohne := shot()
		wood(true)
		pflanzen[t] = unterschied(bild_t, ohne)
		w.player.camera.make_current()
		cam.queue_free()
		var ps := ponds_of(w.terrain)
		print("METRIC %s: Pflanzen im Bild %.0f %%, Tuempel %d, hoechste Erhebung %.0f m" % [t, 100.0 * pflanzen[t], ps.size(), top_of(w.terrain)])
		if t == &"nord" or t == &"tropen":
			if ps.is_empty():
				check("%s: Tuempel im Bild" % t, false, "keine Tuempel")
			else:
				var p: Dictionary = ps[0]
				var c: Vector2 = p["pos"]
				await stand(c + Vector2(0, float(p["reach"]) + 2.0), 0.0, -0.3)
				var mit := shot()
				mit.save_png("res://renders/t548_%s_tuempel.png" % t)
				var disc: Node3D = w.find_child("LakePond0", true, false)
				disc.visible = false
				await frames(3)
				check("%s: Tuempel im Bild (>= 0,5 %% der Bildpunkte)" % t, unterschied(mit, shot()) >= 0.005, "%.1f %%" % (100.0 * unterschied(mit, shot())))
				disc.visible = true
				var m: ShaderMaterial = w._pond_mat
				check("%s: eigenes Wasser" % t, m != null and m.get_shader_parameter("shallow_color") != Color(0.17, 0.13, 0.07), str(m.get_shader_parameter("shallow_color")) if m != null else "-")
	for t: StringName in blick:
		if t == &"mischwald":
			continue
		var d := unterschied(blick[t], blick[&"mischwald"], 0.12, 0.35, 0.8)   # ohne Himmel und Vordergrundwasser
		var f := 0.0
		for i in spots.size():
			var a: Color = boden[t][i]
			var b: Color = boden[&"mischwald"][i]
			f += Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() / spots.size()
		check("%s: sieht anders aus als der Mischwald (>= 20 %% der Bildpunkte im Inselband, Boden >= 0,03)" % t, d >= 0.20 and f >= 0.03, "%.0f %%, Bodenfarbe %.3f" % [100.0 * d, f])
	check("Pflanzen im Bild: Fels und Vulkan hoechstens halb so viel wie der Mischwald", maxf(pflanzen[&"fels"], pflanzen[&"vulkan"]) <= 0.5 * pflanzen[&"mischwald"] and pflanzen[&"mischwald"] > 0.005,
		", ".join(pflanzen.keys().map(func(t): return "%s %.1f %%" % [t, 100.0 * pflanzen[t]])))

## Umriss des Nachbarn am Horizont: so hoch wie die Insel selbst (er rechnete ohne Inseltyp und zeigte ueberall dasselbe Gebirge). Im Bild gemessen: oberste Zeile,
## in der sich das Bild ohne den Umriss aendert, umgerechnet in Meter.
func umriss() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "3"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	calm()
	var ij := Vector2i(1, 0)
	var key := Segments.key_of(ij)
	w.segments.enabled = true
	w.player.process_mode = Node.PROCESS_MODE_DISABLED
	w.player.position = Vector3(500.0, w.terrain.water_level + 3.0, 0.0)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.far = 9000.0
	cam.fov = 20.0
	cam.look_at_from_position(w.player.position, w.player.position + Vector3(100.0, 3.0, 0.0))
	cam.make_current()
	for l in root.find_children("*", "CanvasLayer", true, false):
		l.visible = false
	for t: StringName in [&"mischwald", &"nord", &"tropen", &"fels", &"moor"]:
		w.segments.set("type_test", {ij: t})
		if w.segments.sil.has(key):
			var e: Dictionary = w.segments.sil[key]
			if e["node"] != null:
				e["node"].queue_free()
			w.segments.sil.erase(key)
		var t0 := Time.get_ticks_msec()
		while (not w.segments.sil.has(key) or w.segments.sil[key]["node"] == null) and Time.get_ticks_msec() - t0 < 60000:
			await process_frame
		if not w.segments.sil.has(key) or w.segments.sil[key]["node"] == null:
			check("%s: Umriss am Horizont" % t, false, "nach 60 s keiner da")
			return
		var node: MeshInstance3D = w.segments.sil[key]["node"]
		await frames(3)
		w.segments.enabled = false
		node.visible = true
		await frames(3)
		var mit := shot()
		mit.save_png("res://renders/t548_umriss_%s.png" % t)
		node.visible = false
		await frames(3)
		var ohne := shot()
		w.segments.enabled = true
		var f := HeightField.new()
		f.data_only = true
		f.generate(cfg_neighbour(ij, t))
		var at := Vector3.ZERO   # hoechster Rasterpunkt des Umrisses auf dem echten Gelaende
		var half: float = f.config.size_m * 0.5
		for j in Silhouette.GRID:
			for i in Silhouette.GRID:
				var x := -half + float(i) / (Silhouette.GRID - 1) * f.config.size_m
				var z := -half + float(j) / (Silhouette.GRID - 1) * f.config.size_m
				var h := f.height_at(x, z)
				if h > at.y:
					at = Vector3(x, h, z)
		var soll := at.y - f.water_level
		var top := at + Vector3(w.segments.spacing, w.terrain.water_level - f.water_level, 0.0)
		f.free()
		var ft := root.get_final_transform()
		var y_soll: float = (ft * cam.unproject_position(top)).y
		var y_meer: float = (ft * cam.unproject_position(top - Vector3(0, soll, 0))).y
		var y_ist := -1
		for y in range(mini(int(y_meer), mit.get_height() - 1), -1, -1):   # T559: vom Meer aus zusammenhaengend nach oben (unter Last zaehlte einmal etwas am Himmel: 657 m)
			var n := 0
			for x in range(0, mit.get_width(), 2):
				var a := mit.get_pixel(x, y)
				var b := ohne.get_pixel(x, y)
				n += int(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.02)
			if n >= 2:
				y_ist = y
			elif y_ist >= 0 and y_ist - y > 4:
				break
		var ist := (y_meer - y_ist) / (y_meer - y_soll) * soll if y_ist >= 0 else 0.0
		check("%s: Umriss am Horizont so hoch wie die Insel (+-15 %%)" % t, absf(ist / soll - 1.0) <= 0.15, "im Bild %.0f m, Insel %.0f m" % [ist, soll])

func cfg_neighbour(ij: Vector2i, t: StringName) -> WorldConfig:
	var c: WorldConfig = w.config.duplicate()
	c.world_seed = Segments.segment_seed(w.segments.base_seed, ij.x, ij.y)
	c.island_type = t
	return c

func _initialize() -> void:
	if "umriss" in OS.get_cmdline_user_args():
		await process_frame
		ToolGuard.watch(self, 900.0)
		await umriss()
		print("ERGEBNIS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
	else:
		await super()
