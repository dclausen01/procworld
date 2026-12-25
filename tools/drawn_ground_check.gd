extends SceneTree

## T560: height_at liefert den gezeichneten Boden. Verglichen wird mit den Eckpunkten und Dreiecken des echten Gelaendenetzes (TerrainChunks._build_tile, Stufe 0),
## nicht mit einer zweiten Rechnung: Heimat klein, 10-km-Welt mit Fluessen und Tuempeln (Mischwald, Fels, Moor). Punkte: Zufall, dazu Zellmitten der am staerksten
## verdrehten Zellen, Flusszellen, Gitterlinien und Kachelraender. Vor T560 lag height_at bis ueber 10 cm daneben.
const LIMIT := 0.02

var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

## Hoehe des Netzes an (x, z): das Dreieck, in dem der Punkt liegt (oberstes, die Schuerze am Rand liegt darunter).
class Netz:
	var v: PackedVector3Array
	var idx: PackedInt32Array
	var grid := {}
	const G := 1.0
	func _init(m: ArrayMesh) -> void:
		var a := m.surface_get_arrays(0)
		v = a[Mesh.ARRAY_VERTEX]
		idx = a[Mesh.ARRAY_INDEX]
		for t in idx.size() / 3:
			var p := v[idx[t * 3]]
			var q := v[idx[t * 3 + 1]]
			var r := v[idx[t * 3 + 2]]
			if absf((q.x - p.x) * (r.z - p.z) - (r.x - p.x) * (q.z - p.z)) < 1e-6:
				continue   # Schuerze: senkrecht
			for i in range(floori(minf(p.x, minf(q.x, r.x)) / G), floori(maxf(p.x, maxf(q.x, r.x)) / G) + 1):
				for j in range(floori(minf(p.z, minf(q.z, r.z)) / G), floori(maxf(p.z, maxf(q.z, r.z)) / G) + 1):
					var k := Vector2i(i, j)
					if not grid.has(k):
						grid[k] = PackedInt32Array()
					grid[k].append(t)
	func y(x: float, z: float) -> float:
		var best := -INF
		for t: int in grid.get(Vector2i(floori(x / G), floori(z / G)), PackedInt32Array()):
			var p := v[idx[t * 3]]
			var q := v[idx[t * 3 + 1]]
			var r := v[idx[t * 3 + 2]]
			var d := (q.x - p.x) * (r.z - p.z) - (r.x - p.x) * (q.z - p.z)
			var b := ((x - p.x) * (r.z - p.z) - (r.x - p.x) * (z - p.z)) / d
			var c := ((q.x - p.x) * (z - p.z) - (x - p.x) * (q.z - p.z)) / d
			if b >= -1e-4 and c >= -1e-4 and b + c <= 1.0001:
				best = maxf(best, p.y + (q.y - p.y) * b + (r.y - p.y) * c)
		return best

func feld(preset: StringName, sd: int, t: StringName) -> HeightField:
	var c := WorldConfig.new()
	c.apply_preset(preset)
	c.world_seed = sd
	c.island_type = t
	var f := HeightField.new()
	root.add_child(f)
	f.generate(c)
	f.make_lakes([])
	return f

func pruefe(name: String, f: HeightField, tiles: int, veg: Vegetation = null) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 560
	var n := f.config.resolution
	var cc: int = TerrainChunks.CHUNK_CELLS
	var res := {"Zufall": PackedFloat32Array(), "verdreht": PackedFloat32Array(), "Fluss/Tuempel": PackedFloat32Array(), "Gitterlinie": PackedFloat32Array()}
	var foot := {"Baeume": PackedFloat32Array(), "Buesche": PackedFloat32Array(), "Gras": PackedFloat32Array()}   # Fusspunkt gegen das Netz
	var worst := {}
	var picks: Array[Vector2i] = []
	if f.rivers != null:   # Kacheln mit Wasserlauf zuerst
		for k: int in f.rivers.cells:
			var key := Vector2i((k % n) / cc, (k / n) / cc)
			if not picks.has(key) and picks.size() < tiles / 2:
				picks.append(key)
	for tries in 2000:
		if picks.size() >= tiles:
			break
		var key := Vector2i(rng.randi_range(0, (n - 2) / cc), rng.randi_range(0, (n - 2) / cc))
		var m := (Vector2(key) + Vector2(0.5, 0.5)) * cc - Vector2(n, n) * 0.5
		if not picks.has(key) and f.base_height_at(m.x * f.cell, m.y * f.cell) > f.water_level + 1.0:
			picks.append(key)
	for key in picks:
		var i0 := key.x * cc
		var j0 := key.y * cc
		var i1 := mini(i0 + cc, n - 1)
		var j1 := mini(j0 + cc, n - 1)
		var netz := Netz.new(f.chunks._build_tile(i0, j0, i1, j1, 1))
		if veg != null:
			var lo := (Vector2(i0, j0) - Vector2(n, n) * 0.5) * f.cell
			var tile := Rect2(lo, (Vector2(i1, j1) - Vector2(n, n) * 0.5) * f.cell - lo)
			for e: Array in [["Baeume", veg.tree_xf, 0.2], ["Buesche", veg.bush_xf, 0.05], ["Gras", veg.grass_xf, 0.05]]:
				for t: Transform3D in e[1]:
					if tile.has_point(Vector2(t.origin.x, t.origin.z)):
						foot[e[0]].append(absf(t.origin.y + float(e[2]) - netz.y(t.origin.x, t.origin.z)))
		var pts: Array = []
		for k in 300:
			pts.append(["Zufall", Vector2(rng.randf_range(i0, i1), rng.randf_range(j0, j1))])
		var twist: Array = []
		for j in range(j0, j1):
			for i in range(i0, i1):
				if f.rivers != null and f.rivers.cells.has(j * n + i):
					for k in 3:
						pts.append(["Fluss/Tuempel", Vector2(i + rng.randf(), j + rng.randf())])
				else:
					var h := func(a: int, b: int) -> float: return f.base_height_at((a - n * 0.5) * f.cell, (b - n * 0.5) * f.cell)
					twist.append([absf(h.call(i, j) + h.call(i + 1, j + 1) - h.call(i + 1, j) - h.call(i, j + 1)), i, j])
		twist.sort_custom(func(a, b): return a[0] > b[0])
		for e: Array in twist.slice(0, 40):
			pts.append(["verdreht", Vector2(e[1] + 0.5, e[2] + 0.5)])
			pts.append(["verdreht", Vector2(e[1] + 0.25, e[2] + 0.6)])
		for k in 40:
			pts.append(["Gitterlinie", Vector2(rng.randi_range(i0, i1 - 1), rng.randf_range(j0, j1))])
			pts.append(["Gitterlinie", Vector2(rng.randf_range(i0, i1), [j0 + 0.0, j1 - 0.001][k % 2])])
		for e: Array in pts:
			var p: Vector2 = (e[1] - Vector2(n, n) * 0.5) * f.cell
			var y := netz.y(p.x, p.y)
			if y == -INF:
				check("%s: Netz deckt den Punkt" % name, false, str(p))
				return
			var d := absf(f.height_at(p.x, p.y) - y)
			res[e[0]].append(d)
			if d > float(worst.get(e[0], [-1.0])[0]):
				worst[e[0]] = [d, p]
	for k: String in foot:
		var a: PackedFloat32Array = foot[k]
		if veg != null:
			a.sort()
			check("%s, %s: Fuss auf dem gezeichneten Boden (2 cm)" % [name, k], a.size() >= 20 and a[-1] <= LIMIT, "hoechstens %.3f m, %d Stueck" % [a[-1] if a.size() > 0 else -1.0, a.size()])
	for k: String in res:
		var a: PackedFloat32Array = res[k]
		if a.is_empty():
			continue
		a.sort()
		var over := 0
		for d in a:
			over += int(d > LIMIT)
		check("%s, %s: gezeichneter Boden gegen height_at hoechstens 2 cm" % [name, k], a[-1] <= LIMIT, "hoechstens %.3f m bei %s, 95 %% unter %.3f m, %d von %d Punkten darueber" % [a[-1], str(worst[k][1].snapped(Vector2(0.1, 0.1))), a[int(a.size() * 0.95)], over, a.size()])

func _initialize() -> void:
	await process_frame
	for e: Array in [["Heimat klein", &"klein", 1337, &"heimat"], ["Mischwald 10 km", &"archipel_gross", 3, &"mischwald"], ["Fels 10 km", &"archipel_gross", 5, &"fels"], ["Moor 10 km", &"archipel_gross", 7, &"moor"]]:
		var f := feld(e[1], e[2], e[3])
		var veg: Vegetation = null
		if e[1] == &"klein":
			veg = Vegetation.new()
			veg.build(f)
		pruefe(e[0], f, 8, veg)
		if veg != null:
			veg.free()
		f.queue_free()
		await process_frame
	print("ERGEBNIS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
