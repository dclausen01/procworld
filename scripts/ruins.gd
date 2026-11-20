class_name Ruins
extends RefCounted

## POI-Typ Ruine (T33): Mauerreste um eine Grundflaeche von ~8x6 m mit Eingang, Truemmern, Sockel und Fundstueck.
## Alles deterministisch aus Seed und Gelaende; Mauern sind achsparallele Quader (Welt-AABB), Kollision wie bei
## Builder.push_out (hohe Mauern schieben hinaus, niedrige Reste sind begehbar). Keine Physik-Nodes.

const CELL := 140.0
const MIN_SPACING := 100.0
const MAX_RUINS := 12
const MIN_ABOVE_WATER := 5.0
const MAX_SPAN := 3.0            ## Hoehenspanne der Grundflaeche samt Rand (m); das Gelaende ist zerklueftet (gemessen: nur 8 von 1423 Landzellen <= 1,2 m)
const TUTORIAL_SPANS := [3.0, 4.5, 6.0]   ## Tutorial-Ruine: schrittweise lockern, bis es sie gibt
const WALL_T := 0.5
const SPAWN_MIN := 100.0         ## Tutorial-Ruine: Abstand zum Spawn
const SPAWN_MAX := 290.0
const GRID_SPAWN_MIN := 60.0
const RELIC_HOVER := 0.7         ## Fundstueck schwebt so hoch ueber dem Sockel

## Je Ruine: {id: StringName, pos: Vector3 (Mitte, Gelaende), size: Vector2 (Grundflaeche x,z), tutorial: bool,
##   walls: Array[{c: Vector3, s: Vector3}], rubble: Array[{c, s}], fund: StringName (Fundstueck-ID oder &""), relic: Vector3 (Sockelposition), entrance: Vector2 (Mitte des Eingangs, XZ)}
var sites: Array[Dictionary] = []

func generate(terrain: HeightField, seed_v: int) -> void:
	sites.clear()
	var spawn := terrain.find_spawn()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 1013
	var ang0 := rng.randf() * TAU
	var found := false
	for limit: float in TUTORIAL_SPANS:
		for r in range(int(SPAWN_MIN), int(SPAWN_MAX), 10):
			for k in 16:
				var a := ang0 + float(k) / 16.0 * TAU
				var c := spawn + Vector2(cos(a), sin(a)) * float(r)
				if _span(terrain, c) <= limit:
					_add(terrain, c, seed_v, true)
					found = true
					break
			if found:
				break
		if found:
			break
	var half := terrain.config.size_m * 0.5 - 90.0
	var n := int(floor(2.0 * half / CELL))
	var cells := []
	for j in n:
		for i in n:
			cells.append([rng.randf(), i, j])
	cells.sort_custom(func(a, b): return a[0] < b[0])
	for e in cells:
		if sites.size() >= MAX_RUINS:
			break
		var cr := RandomNumberGenerator.new()
		cr.seed = seed_v * 31337 + int(e[1]) * 977 + int(e[2]) * 7
		if cr.randf() > 0.85:
			continue
		for attempt in 16:
			var c := Vector2(-half + (float(e[1]) + cr.randf()) * CELL, -half + (float(e[2]) + cr.randf()) * CELL)
			if c.distance_to(spawn) >= GRID_SPAWN_MIN and _spaced(c) and _span(terrain, c) <= MAX_SPAN:
				_add(terrain, c, seed_v, false)
				break

func _spaced(c: Vector2) -> bool:
	for s in sites:
		if Vector2(s["pos"].x, s["pos"].z).distance_to(c) < MIN_SPACING:
			return false
	return true

## Hoehenspanne der Grundflaeche samt Rand (11x9 m); INF, wenn irgendwo weniger als MIN_ABOVE_WATER ueber Meer/See.
func _span(terrain: HeightField, c: Vector2) -> float:
	var lo := 1e9
	var hi := -1e9
	for iz in 5:
		for ix in 5:
			var x := c.x + (float(ix) / 4.0 - 0.5) * 11.0
			var z := c.y + (float(iz) / 4.0 - 0.5) * 9.0
			var h := terrain.height_at(x, z)
			if h - terrain.water_surface_at(x, z) < MIN_ABOVE_WATER:
				return INF
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo

func _add(terrain: HeightField, c: Vector2, seed_v: int, tutorial: bool) -> void:
	var idx := sites.size()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 104729 + idx * 31 + 5
	var gh := terrain.height_at(c.x, c.y)
	var site := {"id": StringName("ruin_%d" % idx), "pos": Vector3(c.x, gh, c.y), "tutorial": tutorial, "span": _span(terrain, c),
		"fund": (Funde.ALL[idx]["id"] if idx < Funde.ALL.size() else &"")}
	var fx := 8.0
	var fz := 6.0
	if rng.randi() % 2 == 1:
		fx = 6.0
		fz = 8.0
	site["size"] = Vector2(fx, fz)
	# Mauerstuecke entlang der vier Seiten (ca. 2 m lang)
	var pieces: Array[Dictionary] = []
	for side in 4:
		var along_x := side < 2
		var length := fx if along_x else fz
		var cnt := roundi(length / 2.0)
		var off := (fz if along_x else fx) * 0.5 * (-1.0 if side % 2 == 0 else 1.0)
		for k in cnt:
			var t := -length * 0.5 + (float(k) + 0.5) * length / float(cnt)
			var pc := Vector2(t, off) if along_x else Vector2(off, t)
			var ps := Vector2(length / float(cnt), WALL_T) if along_x else Vector2(WALL_T, length / float(cnt))
			pieces.append({"side": side, "t": t, "c": pc, "s": ps})
	var ent_side := rng.randi() % 4
	var keep: Array[bool] = []
	for p in pieces:
		var is_gap: bool = p["side"] == ent_side and absf(p["t"]) <= 1.6
		keep.append(not is_gap and rng.randf() < 0.6)
	var kept := keep.count(true)
	for i in pieces.size():
		if kept >= 4:
			break
		if not keep[i] and not (pieces[i]["side"] == ent_side and absf(pieces[i]["t"]) <= 1.6):
			keep[i] = true
			kept += 1
	# Eingang: Mitte der Seite
	var side_dir := [Vector2(0, -1), Vector2(0, 1), Vector2(-1, 0), Vector2(1, 0)][ent_side] as Vector2
	var entrance := side_dir * (fz * 0.5 if ent_side < 2 else fx * 0.5)
	var walls: Array[Dictionary] = []
	var first := true
	for i in pieces.size():
		if not keep[i]:
			continue
		var p: Dictionary = pieces[i]
		var wx: float = c.x + p["c"].x
		var wz: float = c.y + p["c"].y
		var sx: float = p["s"].x
		var sz: float = p["s"].y
		var gmin := 1e9
		var gmax := -1e9
		for cx in [-0.5, 0.5]:
			for cz in [-0.5, 0.5]:
				var hh := terrain.height_at(wx + cx * sx, wz + cz * sz)
				gmin = minf(gmin, hh)
				gmax = maxf(gmax, hh)
		var u := rng.randf()
		var h := 0.3 + 2.3 * u * u
		if rng.randf() < 0.25:
			h = 0.3 + 0.2 * rng.randf()
		if first and h < 1.8:
			h = 2.4
		first = false
		var lo := gmin - 0.6
		var hi := gmax + h
		walls.append({"c": Vector3(wx, (lo + hi) * 0.5, wz), "s": Vector3(sx, hi - lo, sz)})
	site["walls"] = walls
	site["entrance"] = c + entrance
	# Truemmer (nur Optik) und Sockel mit Fundstueck
	var rubble: Array[Dictionary] = []
	for k in 9:
		var rx := c.x + (rng.randf() * 2.0 - 1.0) * (fx * 0.5 + 2.0)
		var rz := c.y + (rng.randf() * 2.0 - 1.0) * (fz * 0.5 + 2.0)
		var sz3 := Vector3(0.3 + rng.randf() * 0.4, 0.25 + rng.randf() * 0.2, 0.3 + rng.randf() * 0.4)
		var g := terrain.height_at(rx, rz)
		rubble.append({"c": Vector3(rx, g + sz3.y * 0.3, rz), "s": sz3})
	var px := c.x + (rng.randf() * 2.0 - 1.0) * 0.8
	var pz := c.y + (rng.randf() * 2.0 - 1.0) * 0.6
	var pg := terrain.height_at(px, pz)
	rubble.append({"c": Vector3(px, pg + 0.15, pz), "s": Vector3(1.0, 0.6, 1.0)})
	site["rubble"] = rubble
	site["relic"] = Vector3(px, pg + 0.45 + RELIC_HOVER, pz)
	sites.append(site)

## T53: Mauerkronen als Abdeckung (gleiche Karte wie Builder.rain_cover_into). Ruinen haben kein Dach: innen bleibt es nass.
func rain_cover_into(img: Image, origin: Vector2, cell: float) -> void:
	var n := img.get_width()
	var ext := float(n) * cell
	for s in sites:
		if s["pos"].x < origin.x - 12.0 or s["pos"].x > origin.x + ext + 12.0 or s["pos"].z < origin.y - 12.0 or s["pos"].z > origin.y + ext + 12.0:
			continue
		for w: Dictionary in s["walls"]:
			var top: float = w["c"].y + w["s"].y * 0.5
			var i0 := clampi(int(floor((w["c"].x - w["s"].x * 0.5 - origin.x) / cell)), 0, n - 1)
			var i1 := clampi(int(floor((w["c"].x + w["s"].x * 0.5 - origin.x) / cell)), 0, n - 1)
			var j0 := clampi(int(floor((w["c"].z - w["s"].z * 0.5 - origin.y) / cell)), 0, n - 1)
			var j1 := clampi(int(floor((w["c"].z + w["s"].z * 0.5 - origin.y) / cell)), 0, n - 1)
			for j in range(j0, j1 + 1):
				for i in range(i0, i1 + 1):
					if top > img.get_pixel(i, j).r:
						img.set_pixel(i, j, Color(top, 0, 0))

## Sperrzonen fuer die Vegetation: je Ruine (Mitte x, Radius, Mitte z). Radius deckt Grundflaeche samt Truemmern (<= 7 m) plus Rand.
const AVOID_R := 8.0
func avoid_zones() -> Array[Vector3]:
	var out: Array[Vector3] = []
	for s in sites:
		out.append(Vector3(s["pos"].x, AVOID_R, s["pos"].z))
	return out

# ---------------------------------------------------------------- Kollision

## Wie Builder.push_out: Kreis (Radius r) gegen die Mauer-Quader; niedrige Reste (Oberkante <= Fuss + step) sind begehbar.
func push_out(p: Vector2, y: float, r: float, head: float, step: float) -> Vector2:
	for s in sites:
		if Vector2(s["pos"].x, s["pos"].z).distance_to(p) > 9.0:
			continue
		for w: Dictionary in s["walls"]:
			var lo: float = w["c"].y - w["s"].y * 0.5
			var hi: float = lo + w["s"].y
			if hi <= y + step + 0.001:
				continue
			if lo >= y + head or hi <= y + 0.1:
				continue
			var q := Vector2(p.x - w["c"].x, p.y - w["c"].z)
			var half := Vector2(w["s"].x * 0.5, w["s"].z * 0.5)
			var cl := Vector2(clampf(q.x, -half.x, half.x), clampf(q.y, -half.y, half.y))
			var d := q - cl
			if d.length() >= r:
				continue
			var t: Vector2
			if d.length() > 1e-5:
				t = cl + d.normalized() * r
			else:
				var ex := half.x - absf(q.x)
				var ez := half.y - absf(q.y)
				if ex < ez:
					t = Vector2(signf(q.x) * (half.x + r) if q.x != 0.0 else half.x + r, q.y)
				else:
					t = Vector2(q.x, signf(q.y) * (half.y + r) if q.y != 0.0 else half.y + r)
			p = Vector2(w["c"].x + t.x, w["c"].z + t.y)
	return p

# ---------------------------------------------------------------- Mesh

## Ein Mesh je Ruine (Mauern, Truemmer, Sockel), Vertexfarben fuer Steintoene, Ursprung = Ruinenmitte.
static func build_mesh(site: Dictionary) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(str(site["id"]))
	var origin: Vector3 = site["pos"]
	for list_name in ["walls", "rubble"]:
		for b: Dictionary in site[list_name]:
			var tone := 0.27 + 0.08 * rng.randf()   # Vertexfarben sind linear: 0.3 wirkt als mittleres Grau
			var col := Color(tone, tone * 0.97, tone * 0.88)
			if list_name == "rubble":
				col = col.darkened(0.08)
			_add_box(verts, norms, cols, idx, b["c"] - origin, b["s"], col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

static func _add_box(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array, c: Vector3, s: Vector3, col: Color) -> void:
	var h := s * 0.5
	var faces := [
		[Vector3.UP, Vector3(-h.x, h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z), 1.0],
		[Vector3.DOWN, Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, -h.y, -h.z), Vector3(-h.x, -h.y, -h.z), 0.6],
		[Vector3.RIGHT, Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, h.y, -h.z), Vector3(h.x, -h.y, -h.z), 0.85],
		[Vector3.LEFT, Vector3(-h.x, -h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, h.y, h.z), Vector3(-h.x, -h.y, h.z), 0.85],
		[Vector3.BACK, Vector3(-h.x, -h.y, h.z), Vector3(-h.x, h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(h.x, -h.y, h.z), 0.9],
		[Vector3.FORWARD, Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z), Vector3(-h.x, -h.y, -h.z), 0.9],
	]
	for f in faces:
		var base := verts.size()
		var shade: float = f[5]
		for k in 4:
			verts.append(c + (f[k + 1] as Vector3))
			norms.append(f[0])
			cols.append(Color(col.r * shade, col.g * shade, col.b * shade))
		# Ecken stehen von aussen gesehen im Uhrzeigersinn (Godot: Vorderseite)
		idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
