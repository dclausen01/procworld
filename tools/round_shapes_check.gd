extends SceneTree

## T255: runde Formen. Kopflos, reine Geometrie aus den echten Netzen (Ponies, Wildlife, Creatures, Vegetation).
## (1) Rundheit: Anteil der Eckpunkt-Normalen, die NICHT achsparallel sind (Kasten: 0 %), je Figur/Tier >= 40 %.
##     Pflanzen: Seitenzahl der Kronen (verschiedene Normalenrichtungen in der Waagrechten) >= 10 (Kegel: 8); Busch (>= 6) und Fels (>= 5) gewoelbt (Normalen-Hoehen; Kegel 4).
## (5) Pflanzen-Budget: Baum <= 350, Busch <= 100, Fels <= 60 Dreiecke (Tausende Instanzen; Bildzeit gemessen).
## (2) Huelle: jede Figur/jedes Tier bleibt in der Huelle der alten Quader (AABB rund in AABB eckig, +1 mm) und verliert hoechstens 6 cm Hoehe.
## (3) Geschlossen: jede Kante genau zweimal, gleiche Wicklung, Volumen negativ (wie die alten Netze). Grenzfaelle: gedrehter, stark gestreckter
##     Kasten (0,05 x 0,8 x 1,2 m, unter ROUND_MIN: bleibt eckig) und flacher Kasten (0,08 x 2 x 2 m, knapp ueber ROUND_MIN).
## (4) Budget: je Netz <= 3000 Dreiecke (Pony Koerper + Kopf zusammen).
## ROUND_OFF=1: alte Formen (Gegenprobe, muss bei (1) rot sein).
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

static func tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		t += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return t

## Anteil der Normalen (Flaeche 0), deren groesste Komponente < 0,995 ist.
static func round_share(m: Mesh) -> float:
	var n: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var c := 0
	for v in n:
		if maxf(absf(v.x), maxf(absf(v.y), absf(v.z))) < 0.995:
			c += 1
	return float(c) / float(maxi(n.size(), 1))

## Zahl verschiedener waagrechter Normalenrichtungen (auf 1 Grad gerundet) mit nennenswertem Waagrecht-Anteil, nur Eckpunkte im oberen
## Drittel (Baum: oberste Kronenstufe; sonst zaehlen versetzte Stufen und Stamm mit und ein 8-seitiger Kegelbaum ergaebe 16).
static func sides(m: Mesh) -> int:
	var arr := m.surface_get_arrays(0)
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var p: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var top := m.get_aabb().end.y
	var y0 := m.get_aabb().position.y + m.get_aabb().size.y * 0.67
	var seen := {}
	for i in n.size():
		var v := n[i]
		if p[i].y < y0 or p[i].y > top - 0.01:
			continue
		var hz := Vector2(v.x, v.z)
		if hz.length() > 0.3:
			seen[roundi(rad_to_deg(hz.angle())) % 360] = true
	return seen.size()

## Zahl verschiedener Normalen-Hoehen (y auf 0,1 gerundet): Kegel haben 2..3 Stufen, gewoelbte Formen mehr.
static func rings(m: Mesh) -> int:
	var n: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_NORMAL]
	var seen := {}
	for v in n:
		seen[roundi(v.y * 10.0)] = true
	return seen.size()

static func aabb(m: Mesh) -> AABB:
	return m.get_aabb()

## [entartet, Kanten nicht 2x, Wicklung uneinheitlich, Volumen]
static func closed(m: Mesh) -> Array:
	var arr := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var und := {}
	var dir := {}
	var vol := 0.0
	var deg := 0
	for t in range(0, idx.size(), 3):
		var ks := []
		for q in 3:
			var p := verts[idx[t + q]]
			ks.append("%d,%d,%d" % [roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0)])
		if ks[0] == ks[1] or ks[1] == ks[2] or ks[0] == ks[2]:
			deg += 1
		vol += verts[idx[t]].dot(verts[idx[t + 1]].cross(verts[idx[t + 2]])) / 6.0
		for e in 3:
			var a: String = ks[e]
			var b: String = ks[(e + 1) % 3]
			var u: String = a + "|" + b if a < b else b + "|" + a
			und[u] = int(und.get(u, 0)) + 1
			dir[a + ">" + b] = int(dir.get(a + ">" + b, 0)) + 1
	var bad := 0
	for u in und:
		if und[u] != 2:
			bad += 1
	var bd := 0
	for x in dir:
		if dir[x] != 1:
			bd += 1
	return [deg, bad, bd, vol]

static func box_mesh(c: Vector3, s: Vector3, rot: Basis) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	Ruins._add_rbox(v, n, col, ix, c, s, Color.WHITE, rot)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

## Pony als ein Netz-Paar (Koerper + Kopf am Halsansatz) -> Liste von [Netz, Versatz]
static func figures() -> Dictionary:
	var d := {"pony": Ponies._body_mesh(), "ponykopf": Ponies._head_mesh(), "reh": Wildlife._mesh_for(&"deer"), "hase": Wildlife._mesh_for(&"hare")}
	for k in [&"", &"runner", &"guard", &"wolf", &"giant"]:
		d["gegner_" + (str(k) if k != &"" else "nacht")] = Creatures._kind_mesh(k)
	return d

func _initialize() -> void:
	var off := OS.get_environment("ROUND_OFF") == "1"
	var veg := Vegetation.new()
	veg.tree_material = ShaderMaterial.new()
	# Bezug: alte Formen
	Ruins.round_boxes = false
	Vegetation.round_shapes = false
	var old := figures()
	Ruins.round_boxes = not off
	Vegetation.round_shapes = not off
	var cur := figures()
	# (1) Rundheit Figuren
	for k in cur:
		var sh := round_share(cur[k])
		print("METRIC %s: runde Normalen %.0f %% (alt %.0f %%), Dreiecke %d (alt %d)" % [k, sh * 100.0, round_share(old[k]) * 100.0, tris(cur[k]), tris(old[k])])
		check("T255 %s rund (>= 40 %% nicht achsparallele Normalen)" % k, sh >= 0.40, "%.2f" % sh)
	# (1) Pflanzen
	for k in 2:
		var tm := veg._tree_mesh(k)
		var bm := veg._bush_mesh(k)
		var rm := veg._rock_mesh(k)
		print("METRIC baum%d: %d Richtungen, %d Dreiecke | busch%d: %d Hoehen, %d Dreiecke | fels%d: %d Hoehen, %d Dreiecke" % [k, sides(tm), tris(tm), k, rings(bm), tris(bm), k, rings(rm), tris(rm)])
		check("T255 Baum %d mindestens 10 Seiten" % k, sides(tm) >= 10, str(sides(tm)))
		check("T255 Busch %d gewoelbt (>= 6 Normalen-Hoehen)" % k, rings(bm) >= 6, "%d Hoehen, %d Seiten" % [rings(bm), sides(bm)])
		check("T255 Fels %d gewoelbt (>= 5 Normalen-Hoehen, Kegel 4)" % k, rings(rm) >= 5, "%d Hoehen, %d Seiten" % [rings(rm), sides(rm)])
		for pair in [["Baum", tm], ["Busch", bm], ["Fels", rm]]:
			var c: Array = closed(pair[1])
			check("T255 %s %d geschlossen, Wicklung wie bisher" % [pair[0], k], c[0] == 0 and c[1] == 0 and c[2] == 0 and c[3] < 0.0, str(c))
	for k in 2:
		check("T255 Budget Baum %d <= 350 Dreiecke" % k, tris(veg._tree_mesh(k)) <= 350, str(tris(veg._tree_mesh(k))))
		check("T255 Budget Busch %d <= 100 Dreiecke" % k, tris(veg._bush_mesh(k)) <= 100, str(tris(veg._bush_mesh(k))))
		check("T255 Budget Fels %d <= 60 Dreiecke" % k, tris(veg._rock_mesh(k)) <= 60, str(tris(veg._rock_mesh(k))))
	# Hoehe Baum unveraendert (Kollision, Faellen und Sichtweite rechnen mit ~9 m)
	Vegetation.round_shapes = false
	var t_old := veg._tree_mesh(0).get_aabb()
	Vegetation.round_shapes = not off
	var t_new := veg._tree_mesh(0).get_aabb()
	check("T255 Baumhoehe gleich (+-0,05 m)", absf(t_new.end.y - t_old.end.y) <= 0.05, "%.2f / alt %.2f" % [t_new.end.y, t_old.end.y])
	check("T255 Kronenradius gleich (+-0,05 m)", absf(t_new.size.x - t_old.size.x) <= 0.1, "%.2f / alt %.2f" % [t_new.size.x, t_old.size.x])
	# (2) Huelle
	for k in cur:
		var a: AABB = aabb(old[k]).grow(0.001)
		var b: AABB = aabb(cur[k])
		var inside := a.encloses(b)
		var dh: float = a.end.y - b.end.y
		check("T255 %s in alter Huelle, Hoehe -%.3f m" % [k, dh], inside and dh <= 0.06, "%s in %s" % [b, a])
	# (3) Geschlossen: alle Figuren-Flaechen 0 und Grenzfaelle
	for k in cur:
		var c: Array = closed(cur[k])
		# Figuren bestehen aus mehreren sich durchdringenden Kaesten: Kanten sind je Kasten geschlossen, Volumen negativ
		check("T255 %s geschlossen, Wicklung wie bisher" % k, c[0] == 0 and c[1] == 0 and c[2] == 0 and c[3] < 0.0, str(c))
	var thin := box_mesh(Vector3(0.3, 0.5, 0.1), Vector3(0.05, 0.8, 1.2), Basis(Vector3.RIGHT, 0.4))
	check("T255 Grenzfall duenner Kasten (0,05 m < ROUND_MIN) bleibt Quader", tris(thin) == 12 and closed(thin)[1] == 0, "%d Dreiecke" % tris(thin))
	var flat := box_mesh(Vector3.ZERO, Vector3(0.08, 2.0, 2.0), Basis(Vector3.UP, 0.7) * Basis(Vector3.FORWARD, 0.3))
	var cf := closed(flat)
	check("T255 Grenzfall flacher, gedrehter Kasten geschlossen", cf[0] == 0 and cf[1] == 0 and cf[2] == 0 and cf[3] < 0.0, str(cf))
	var fo := closed(box_mesh(Vector3.ZERO, Vector3(0.08, 2.0, 2.0), Basis.IDENTITY))
	check("T255 Grenzfall flacher Kasten: Volumen fast wie Quader (>= 95 %)", absf(fo[3]) >= 0.95 * 0.32, "%.4f m3 (Quader 0,32)" % absf(fo[3]))
	# (4) Budget
	for k in cur:
		var t: int = tris(cur[k]) + (tris(cur["ponykopf"]) if k == "pony" else 0)
		check("T255 %s hoechstens 3000 Dreiecke" % k, t <= 3000, str(t))
	veg.free()
	print("ROUND-SHAPES %s" % ("OK" if fails == 0 else "ROT (%d)" % fails))
	quit(1 if fails > 0 else 0)
