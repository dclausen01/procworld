extends SceneTree

## T354: Laubbaum-Krone am GEBAUTEN Netz messen (Aufruf ueber tools/leaf_tree_check.sh).
## Nutzt nur Dinge, die es auch im Stand 2926 gibt (_species_mesh, FormStyle, Baum-Shader), damit dieselbe Datei die Gegenprobe ist.
## Netz in Teile zerlegt (zusammenhaengende Dreiecke): Laub = Vertex-Alpha > 0,05, Holz = Alpha 0. Keine Zahl aus dem Quelltext der Baeume.
##   1 Anschluss  senkrechter Strahl in der Stammachse: wie tief steckt die Stamm-Oberkante im Laub (m; negativ = Luecke)
##   2 Blobs      schwaechste Verbindung im besten Spannbaum der Kronenteile (m Ueberlappung auf der Verbindungslinie; negativ = Abstand)
##   2b Spalt     groesstes senkrechtes Loch in der Krone (ringsum Laub) bzw. Luecke Stamm-Krone in der Achse, 24 Richtungen x 2 Blickhoehen (m)
##   3 Astende    Abstand jedes Ast-Endes zur Laubflaeche (m; negativ = im Laub); dazu Astlaenge (kahl bleiben nur Stummel)
##   4 Versatz    waagrechter Abstand Kronen-Schwerpunkt (Volumen) zur Stammachse an der Oberkante (m)
## Modus "netz" (kopflos) oder "bild" (xvfb: Spalte/Versatz/Helligkeit im gerenderten Bild je Jahreszeit und Abstand).

const SPECIES := ["EICHE", "BIRKE", "BUCHE", "WEIDE", "PALME"]
const CLOSED := ["EICHE", "BIRKE", "BUCHE", "WEIDE"]   ## Kronen aus geschlossenen Koerpern; Palme hat Wedel (offen so gewollt)
const OTHERS := ["FICHTE", "TANNE", "KIEFER", "MANGROVE", "BAMBUS", "FARN", "TOTBAUM", "PALME"]   ## muessen bitgleich bleiben (Vergleich im .sh)
const MIN_TRUNK := 0.5
const MIN_BLOB := 0.4
const MAX_GAP := 0.3
const MAX_OFF := 0.3
const MAX_STUB := 0.6
const PX := 0.04

var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var mode: String = args[0] if args.size() > 0 else "netz"
	var out: String = args[1] if args.size() > 1 else ""
	if mode == "netz":
		net_mode()
	elif mode == "bild":
		await image_mode(out)
	elif mode == "zeit":
		await time_mode()
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func species_id(nm: String) -> int:
	return int((load("res://scripts/tree_species.gd") as Script).get_script_constant_map()[nm])

func make_veg() -> Vegetation:
	var v := Vegetation.new()
	v.tree_material = ShaderMaterial.new()
	v.tree_material.shader = load("res://shaders/tree.gdshader")
	return v

# ------------------------------------------------------------------ Zerlegen

func parts(mesh: ArrayMesh) -> Array:
	var a := mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var ids := {}
	var vid := PackedInt32Array()
	vid.resize(v.size())
	for k in v.size():
		var key := [Vector3i(roundi(v[k].x * 1000.0), roundi(v[k].y * 1000.0), roundi(v[k].z * 1000.0)), c[k].a > 0.05]
		if not ids.has(key):
			ids[key] = ids.size()
		vid[k] = ids[key]
	var par := PackedInt32Array()
	par.resize(ids.size())
	for k in par.size():
		par[k] = k
	var find := func(p: PackedInt32Array, x: int) -> int:
		while p[x] != x:
			x = p[x]
		return x
	for t in range(0, ix.size(), 3):
		for q in [1, 2]:
			var r0: int = find.call(par, vid[ix[t]])
			var r1: int = find.call(par, vid[ix[t + q]])
			if r0 != r1:
				par[r1] = r0
	var by := {}
	for t in range(0, ix.size(), 3):
		var r: int = find.call(par, vid[ix[t]])
		if not by.has(r):
			by[r] = {"tri": PackedVector3Array(), "leaf": c[ix[t]].a > 0.05 or c[ix[t + 1]].a > 0.05 or c[ix[t + 2]].a > 0.05}
		var tri: PackedVector3Array = by[r]["tri"]
		tri.append_array(PackedVector3Array([v[ix[t]], v[ix[t + 1]], v[ix[t + 2]]]))
		by[r]["tri"] = tri
	return by.values()

func centroid(tri: PackedVector3Array) -> Vector3:
	var s := Vector3.ZERO
	var area := 0.0
	for t in range(0, tri.size(), 3):
		var ar := (tri[t + 1] - tri[t]).cross(tri[t + 2] - tri[t]).length() * 0.5
		s += (tri[t] + tri[t + 1] + tri[t + 2]) / 3.0 * ar
		area += ar
	return s / maxf(area, 1e-9)

## Abschnitte [t0, t1] eines Strahls im Inneren eines geschlossenen Koerpers.
func inside_spans(tri: PackedVector3Array, o: Vector3, dir: Vector3) -> Array:
	var ts := []
	for t in range(0, tri.size(), 3):
		var h: Variant = Geometry3D.ray_intersects_triangle(o, dir, tri[t], tri[t + 1], tri[t + 2])
		if h != null:
			ts.append((h as Vector3 - o).dot(dir))
	ts.sort()
	var u := []
	for x in ts:
		if u.is_empty() or x - u[-1] > 1e-4:
			u.append(x)
	var spans := []
	for k in range(0, u.size() - 1, 2):
		spans.append(Vector2(u[k], u[k + 1]))
	return spans

func union_spans(list: Array) -> Array:
	list.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
	var out := []
	for s: Vector2 in list:
		if not out.is_empty() and s.x <= (out[-1] as Vector2).y:
			out[-1] = Vector2((out[-1] as Vector2).x, maxf((out[-1] as Vector2).y, s.y))
		else:
			out.append(s)
	return out

func tri_dist(p: Vector3, a: Vector3, b: Vector3, c: Vector3) -> float:
	var n := (b - a).cross(c - a)
	if n.length() > 1e-9:
		n = n.normalized()
		var q := p - n * (p - a).dot(n)
		var s0 := (b - a).cross(q - a).dot(n)
		var s1 := (c - b).cross(q - b).dot(n)
		var s2 := (a - c).cross(q - c).dot(n)
		if (s0 >= 0.0 and s1 >= 0.0 and s2 >= 0.0) or (s0 <= 0.0 and s1 <= 0.0 and s2 <= 0.0):
			return absf((p - a).dot(n))
	var d := p.distance_to(Geometry3D.get_closest_point_to_segment(p, a, b))
	d = minf(d, p.distance_to(Geometry3D.get_closest_point_to_segment(p, b, c)))
	return minf(d, p.distance_to(Geometry3D.get_closest_point_to_segment(p, c, a)))

# ------------------------------------------------------------------ Projektion

## Fuellt ein Dreieck (Bildpunkte) zeilenweise mit `val`.
static func fill(img: PackedByteArray, w: int, h: int, a: Vector2, b: Vector2, c: Vector2, val: int) -> void:
	var y0 := maxi(ceili(minf(a.y, minf(b.y, c.y)) - 0.5), 0)
	var y1 := mini(floori(maxf(a.y, maxf(b.y, c.y)) - 0.5), h - 1)
	var e := [a, b, c]
	for y in range(y0, y1 + 1):
		var yc := y + 0.5
		var lo := 1e9
		var hi := -1e9
		for k in 3:
			var p: Vector2 = e[k]
			var q: Vector2 = e[(k + 1) % 3]
			if (p.y <= yc and q.y > yc) or (q.y <= yc and p.y > yc):
				var x := p.x + (q.x - p.x) * (yc - p.y) / (q.y - p.y)
				lo = minf(lo, x)
				hi = maxf(hi, x)
		for x in range(maxi(ceili(lo - 0.5), 0), mini(floori(hi - 0.5), w - 1) + 1):
			img[y * w + x] = val

## Groesster senkrechter Durchblick (m), Parallelprojektion: leere Strecke zwischen Laub und Laub mit Laub auch links und rechts, oder zwischen
## Stamm und Laub in der Spalte der Stammachse (neben dem Stamm sieht man unter jeder Krone durch). 1 = Stamm, 2 = Laub.
func max_gap(trunk: Array, leaf: Array, axis: Vector3) -> float:
	var w := int(16.0 / PX)
	var h := int(16.0 / PX)
	var worst := 0
	for az in 24:
		for el in [0.0, 20.0]:
			var yaw := az / 24.0 * TAU
			var right := Vector3(cos(yaw), 0.0, -sin(yaw))
			var fwd := Vector3(sin(yaw), 0.0, cos(yaw))
			var e := deg_to_rad(el)
			var up := Vector3(0.0, cos(e), 0.0) + fwd * sin(e)   # Blick von unten nach oben
			var img := PackedByteArray()
			img.resize(w * h)
			for group in [[trunk, 1], [leaf, 2]]:
				for tri: PackedVector3Array in group[0]:
					for t in range(0, tri.size(), 3):
						var pts := []
						for q in 3:
							var p := tri[t + q]
							pts.append(Vector2(p.dot(right) / PX + w * 0.5, h - 40 - p.dot(up) / PX))
						fill(img, w, h, pts[0], pts[1], pts[2], group[1])
			var ax := int(axis.dot(right) / PX + w * 0.5)
			for x in w:
				var run := 0
				var above := 0
				for y in h:   # von oben nach unten
					var val := img[y * w + x]
					if val != 0:
						# Loch durch die Krone: auch links und rechts steht Laub (sonst nur Einkerbung im Umriss)
						if above == 2 and run > worst and ((val == 1 and x == ax) or (val == 2 and flanked(img, w, x, y - (run + 1) / 2))):
							worst = run
						above = val
						run = 0
					else:
						run += 1
	return worst * PX

static func flanked(img: PackedByteArray, w: int, x: int, y: int) -> bool:
	var l := false
	var r := false
	for i in x:
		l = l or img[y * w + i] == 2
	for i in range(x + 1, w):
		r = r or img[y * w + i] == 2
	return l and r

# ------------------------------------------------------------------ Messen

func measure(mesh: ArrayMesh) -> Dictionary:
	var leaf: Array = []
	var wood: Array = []
	for p in parts(mesh):
		(leaf if p["leaf"] else wood).append(p["tri"])
	var trunk: Array = []
	var branch_ends: Array[Vector3] = []
	var other_wood: Array = []
	var lengths: Array[float] = []
	for tri: PackedVector3Array in wood:
		var cen := centroid(tri)
		var far := cen
		for p in tri:
			if p.distance_to(cen) > far.distance_to(cen):
				far = p
		var axis := (far - cen).normalized()
		var e1 := Vector3.ZERO
		var e0 := Vector3.ZERO
		var n1 := 0
		var n0 := 0
		var seen := {}
		for p in tri:
			var key := Vector3i((p * 1000.0).round())
			if seen.has(key):
				continue
			seen[key] = true
			if (p - cen).dot(axis) > 0.0:
				e1 += p
				n1 += 1
			else:
				e0 += p
				n0 += 1
		e1 /= maxi(n1, 1)
		e0 /= maxi(n0, 1)
		var lo := e0 if e0.y < e1.y else e1
		var hi := e1 if e0.y < e1.y else e0
		var thin := true   # Zylinderstueck: alle Ecken nah an der Linie unten-oben (Kokosnuss ist rund)
		for p in tri:
			thin = thin and p.distance_to(Geometry3D.get_closest_point_to_segment(p, lo, hi)) < 0.2
		if thin and lo.y > 0.5 and (hi - lo).length() > 0.3 and (hi - lo).angle_to(Vector3.UP) > deg_to_rad(25.0):
			branch_ends.append(hi)   # Ast: duennes, schraeg abstehendes Holzstueck ueber dem Boden
			lengths.append((hi - lo).length())
			other_wood.append(tri)
		else:
			trunk.append(tri)
	var top := 0.0
	for tri: PackedVector3Array in trunk:
		for p in tri:
			top = maxf(top, p.y)
	var tc := Vector2.ZERO
	var tn := 0
	for tri: PackedVector3Array in trunk:
		for p in tri:
			if p.y > top - 0.1:
				tc += Vector2(p.x, p.z)
				tn += 1
	tc /= maxi(tn, 1)
	var closed: bool = leaf.all(func(tri: PackedVector3Array) -> bool: return not inside_spans(tri, centroid(tri) + Vector3(0.0113, -20.0, 0.0071), Vector3.UP).is_empty() and absf(centroid(tri).y) < 100.0) and leaf.size() <= 4
	var res := {"top": top, "axis": tc, "closed": closed, "parts": leaf.size(), "branches": branch_ends.size()}
	# 1 Anschluss
	var ray_o := Vector3(tc.x + 0.0113, 0.0, tc.y + 0.0071)
	if closed:
		var spans := []
		for tri: PackedVector3Array in leaf:
			spans.append_array(inside_spans(tri, ray_o, Vector3.UP))
		var best := -99.0
		for s: Vector2 in union_spans(spans):
			var ov := minf(top, s.y) - s.x
			if s.x > top:
				ov = -(s.x - top)
			if s.y > top - 0.5 or s.x > top:
				best = maxf(best, ov)
		res["trunk"] = best
	else:
		var d := 99.0
		for tri: PackedVector3Array in leaf:
			for p in tri:
				d = minf(d, p.distance_to(Vector3(tc.x, top, tc.y)))
		res["trunk"] = -d
	# 2 Verbindung der Kronenteile (Prim: groesste Ueberlappung zuerst, Ergebnis ist das schwaechste Glied)
	var weakest := 99.0
	if closed and leaf.size() > 1:
		var done := [0]
		while done.size() < leaf.size():
			var bv := -999.0
			var bj := -1
			for i in done:
				for j in leaf.size():
					if done.has(j):
						continue
					var a := centroid(leaf[i])
					var b := centroid(leaf[j])
					var dir := (b - a).normalized()
					var o := a - dir * 20.0 + Vector3(0.0057, 0.0033, 0.0091)
					var sa := inside_spans(leaf[i], o, dir)
					var sb := inside_spans(leaf[j], o, dir)
					var ov := -999.0
					for x: Vector2 in sa:
						for y: Vector2 in sb:
							ov = maxf(ov, minf(x.y, y.y) - maxf(x.x, y.x))
					if ov > bv:
						bv = ov
						bj = j
			done.append(bj)
			weakest = minf(weakest, bv)
	res["blob"] = weakest
	res["gap"] = max_gap(trunk, leaf, Vector3(tc.x, 0.0, tc.y))
	# 3 Ast-Enden
	var ends := []
	for e in branch_ends:
		var d := 99.0
		var inside := false
		for tri: PackedVector3Array in leaf:
			for t in range(0, tri.size(), 3):
				d = minf(d, tri_dist(e, tri[t], tri[t + 1], tri[t + 2]))
			if closed:
				for s: Vector2 in inside_spans(tri, e + Vector3(0.0041, -20.0, 0.0029), Vector3.UP):
					inside = inside or (20.0 > s.x and 20.0 < s.y)
		ends.append(-d if inside else d)
	res["ends"] = ends
	res["len"] = lengths.max() if not lengths.is_empty() else 0.0
	res["end_max"] = ends.max() if not ends.is_empty() else -99.0
	# 4 Versatz
	var com := Vector2.ZERO
	var vol := 0.0
	if closed:
		var step := 0.1
		var x := -7.0 + 0.0517
		while x < 7.0:
			var z := -7.0 + 0.0483
			while z < 7.0:
				var spans := []
				for tri: PackedVector3Array in leaf:
					spans.append_array(inside_spans(tri, Vector3(x, -1.0, z), Vector3.UP))
				for s: Vector2 in union_spans(spans):
					com += Vector2(x, z) * (s.y - s.x)
					vol += s.y - s.x
				z += step
			x += step
		com /= maxf(vol, 1e-9)
	else:
		var s := Vector3.ZERO
		for tri: PackedVector3Array in leaf:
			s += centroid(tri)
		s /= maxi(leaf.size(), 1)
		com = Vector2(s.x, s.z)
	res["off"] = com.distance_to(tc)
	var lo := 99.0
	var hi := -99.0
	var rad := 0.0
	for tri: PackedVector3Array in leaf:
		for p in tri:
			lo = minf(lo, p.y)
			hi = maxf(hi, p.y)
			rad = maxf(rad, Vector2(p.x, p.z).length())
	res["lo"] = lo
	res["hi"] = hi
	res["rad"] = rad
	return res

func tri_count(m: ArrayMesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3

func mesh_hash(m: ArrayMesh) -> int:
	var a := m.surface_get_arrays(0)
	return hash([a[Mesh.ARRAY_VERTEX], a[Mesh.ARRAY_NORMAL], a[Mesh.ARRAY_COLOR], a[Mesh.ARRAY_INDEX]])

func net_mode() -> void:
	var keep: Array = FormStyle.snapshot()
	for lv in [2, 1, 0]:
		FormStyle.set_all(lv)
		var veg := make_veg()
		for nm in SPECIES:
			var m: ArrayMesh = veg._species_mesh(species_id(nm))
			var r := measure(m)
			var closed := CLOSED.has(nm)
			var ends := ", ".join((r["ends"] as Array).map(func(x: float) -> String: return "%+.2f" % x))
			print("METRIC stufe %d %-6s Anschluss %+.2f m | Blob/Blob %s | Spalt %.2f m | Astenden [%s] m, Astlaenge %.2f m | Versatz %.2f m | Krone y %.2f..%.2f, Stamm bis %.2f | %d Dreiecke" % [
				lv, nm, r["trunk"], ("%+.2f m" % r["blob"]) if r["blob"] < 90.0 else "-", r["gap"], ends, r["len"], r["off"], r["lo"], r["hi"], r["top"], tri_count(m)])
			if closed:
				check("stufe %d %s Anschluss >= %.1f m" % [lv, nm, MIN_TRUNK], r["trunk"] >= MIN_TRUNK, "%+.2f" % r["trunk"])
				check("stufe %d %s Blobs ueberlappen >= %.1f m" % [lv, nm, MIN_BLOB], r["blob"] >= MIN_BLOB, "%+.2f" % r["blob"] if r["blob"] < 90.0 else "ein Teil")
				check("stufe %d %s Spalt <= %.1f m" % [lv, nm, MAX_GAP], r["gap"] <= MAX_GAP, "%.2f" % r["gap"])
				check("stufe %d %s Ast-Enden im Laub" % [lv, nm], r["end_max"] < 0.0, "[%s]" % ends)
				check("stufe %d %s kahl nur Stummel <= %.1f m" % [lv, nm, MAX_STUB], r["len"] <= MAX_STUB + 0.005 and r["branches"] >= 3, "%d Aeste, laengster %.2f" % [r["branches"], r["len"]])
				check("stufe %d %s Versatz <= %.1f m" % [lv, nm, MAX_OFF], r["off"] <= MAX_OFF, "%.2f" % r["off"])
		for nm in OTHERS:
			var m: ArrayMesh = veg._species_mesh(species_id(nm))
			print("METRIC fest stufe %d %s %d Dreiecke, Netz-Hash %d" % [lv, nm, tri_count(m), mesh_hash(m)])
		veg.free()
	FormStyle.restore(keep)

# ------------------------------------------------------------------ Bild

const SEASONS := {"sommer": 4.5, "herbst": 7.5, "spaetherbst": 10.0, "winter": 10.5}

func image_mode(out: String) -> void:
	await process_frame   # vorher haengt `root` noch nicht im Baum (look_at schlaegt fehl)
	var holder := Node3D.new()
	root.add_child(holder)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1.0, 0.0, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	env.ambient_light_energy = 0.6
	var we := WorldEnvironment.new()
	we.environment = env
	holder.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	holder.add_child(sun)
	var cam := Camera3D.new()
	holder.add_child(cam)
	cam.current = true
	cam.fov = 75.0
	var mi := MeshInstance3D.new()
	holder.add_child(mi)
	var keep: Array = FormStyle.snapshot()
	FormStyle.set_all(2)   # Standard der Baeume seit T346
	var veg := make_veg()
	var info: Script = load("res://scripts/tree_species.gd")
	var weather: Script = load("res://scripts/weather.gd")
	for nm in SPECIES:
		var sp := species_id(nm)
		var full: ArrayMesh = veg._species_mesh(sp)
		var crown := leaf_only(full, veg.tree_material)
		var top: Vector3 = trunk_top(full)
		mi.set_instance_shader_parameter("leaf_kind", int(info.call("info", sp)["leaf"]))
		var summer_lum := {}
		for sn in SEASONS:
			veg.tree_material.set_shader_parameter("leaf_season", weather.call("leaf_weights", SEASONS[sn]))
			for dist: float in [8.0, 25.0]:
				var holes := 0
				var area := 0
				var lum := 0.0
				var off_worst := 0.0
				var trunk_gap := 0.0
				for az in 4:
					var yaw := az * PI * 0.5 + 0.2
					cam.position = Vector3(sin(yaw) * dist, 1.7, cos(yaw) * dist)
					cam.look_at(Vector3(0.0, 5.0, 0.0))
					mi.mesh = crown
					var leaf_img: Image = await grab()
					mi.mesh = full
					var full_img: Image = await grab()
					if out != "" and az == 0:
						full_img.save_png("%s/%s_%s_%dm.png" % [out, nm.to_lower(), sn, int(dist)])
					var w := leaf_img.get_width()
					var h := leaf_img.get_height()
					var m_per_px: float = 2.0 * dist * tan(deg_to_rad(cam.fov * 0.5)) / h
					# T354: Projekt streckt die Leinwand (canvas_items): unproject liefert Leinwand-, nicht Bildpunkte
					var top_px: float = cam.unproject_position(top).x * w / root.get_visible_rect().size.x
					var sx := 0.0
					var sc := 0
					for x in w:
						var run := 0
						var above := false
						for y in h:
							var c := leaf_img.get_pixel(x, y)
							if is_bg(c):
								run += 1
								continue
							if above:
								holes += run
							run = 0
							above = true
							lum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
							sx += x
							sc += 1
					area += sc
					if sc > 0:
						off_worst = maxf(off_worst, absf(sx / sc - top_px) * m_per_px)
					# Stammachse: groesste Luecke von der untersten Laubstelle nach unten bis zum Stamm (Bild mit Stamm)
					var ax := clampi(int(top_px), 0, w - 1)
					var low := -1
					for y in h:
						if not is_bg(leaf_img.get_pixel(ax, y)):
							low = y
					if low >= 0:
						var y := low + 1
						while y < h and is_bg(full_img.get_pixel(ax, y)):
							y += 1
						if y < h:
							trunk_gap = maxf(trunk_gap, (y - low - 1) * m_per_px)
				var share := 100.0 * holes / maxi(area + holes, 1)
				var l := lum / maxi(area, 1)
				if sn == "sommer":
					summer_lum[dist] = l
				print("METRIC bild %-6s %-11s %2d m: Durchblick %5.2f %%, Luecke Stamm-Krone %.2f m, Schwerpunkt %.2f m, Laubhelligkeit %.3f, Laubflaeche %d px" % [nm, sn, int(dist), share, trunk_gap, off_worst, l, area])
				if CLOSED.has(nm) and (sn == "sommer" or sn == "herbst"):
					check("bild %s %s %d m Durchblick <= 3 %%" % [nm, sn, int(dist)], share <= 3.0 and area > 200, "%.2f %%" % share)
					check("bild %s %s %d m Stamm schliesst an" % [nm, sn, int(dist)], trunk_gap <= MAX_GAP, "%.2f m" % trunk_gap)
					check("bild %s %s %d m Schwerpunkt <= %.1f m" % [nm, sn, int(dist), MAX_OFF], off_worst <= MAX_OFF, "%.2f" % off_worst)
				if CLOSED.has(nm) and sn == "herbst":
					check("bild %s %d m Herbstlaub nicht dunkler als Sommer -25 %%" % [nm, int(dist)], l >= 0.75 * summer_lum[dist], "%.3f / %.3f" % [l, summer_lum[dist]])
	veg.free()
	FormStyle.restore(keep)

func grab() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func is_bg(c: Color) -> bool:
	return c.r > 0.9 and c.g < 0.1 and c.b > 0.9

func leaf_only(m: ArrayMesh, mat: Material) -> ArrayMesh:
	var a := m.surface_get_arrays(0)
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := PackedInt32Array()
	for t in range(0, ix.size(), 3):
		if c[ix[t]].a > 0.05 or c[ix[t + 1]].a > 0.05 or c[ix[t + 2]].a > 0.05:
			out.append_array([ix[t], ix[t + 1], ix[t + 2]])
	a[Mesh.ARRAY_INDEX] = out
	var r := ArrayMesh.new()
	r.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	r.surface_set_material(0, mat)
	return r

## Mitte der Stamm-Oberkante (Holz, Alpha 0, auf der Achse).
func trunk_top(m: ArrayMesh) -> Vector3:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var top := 0.0
	for k in v.size():
		if c[k].a <= 0.05 and Vector2(v[k].x, v[k].z).length() < 0.9:
			top = maxf(top, v[k].y)
	var s := Vector3.ZERO
	var n := 0
	for k in v.size():
		if c[k].a <= 0.05 and v[k].y > top - 0.1 and Vector2(v[k].x, v[k].z).length() < 0.9:
			s += v[k]
			n += 1
	return Vector3(s.x / maxi(n, 1), top, s.z / maxi(n, 1))

# ------------------------------------------------------------------ Bildzeit

## Ungünstigster Fall: reiner Laubwald (900 Baeume, Eiche/Birke/Buche/Weide), Sommer, Blick aus Augenhoehe; Median ueber 60 Bilder.
func time_mode() -> void:
	await process_frame
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.7, 0.75, 0.85)
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50.0, 30.0, 0.0)
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 75.0
	root.add_child(cam)
	cam.current = true
	cam.position = Vector3(0.0, 1.7, 0.0)
	cam.look_at(Vector3(0.0, 5.0, -20.0))
	FormStyle.set_all(2)
	var veg := make_veg()
	var info: Script = load("res://scripts/tree_species.gd")
	var rng := RandomNumberGenerator.new()
	rng.seed = 354
	var mms: Array[MultiMesh] = []
	for nm in CLOSED:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = veg._species_mesh(species_id(nm))
		mm.instance_count = 225
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		root.add_child(mmi)
		mmi.set_instance_shader_parameter("leaf_kind", int(info.call("info", species_id(nm))["leaf"]))
		mms.append(mm)
	for k in 900:
		var x := (k % 30 - 14.5) * 6.0 + rng.randf_range(-2.0, 2.0)
		var z := -(k / 30) * 6.0 - 7.0 + rng.randf_range(-2.0, 2.0)
		mms[(k * 7) % 4].set_instance_transform(k / 4, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), Vector3(x, 0.0, z)))
	for i in 10:
		await RenderingServer.frame_post_draw
	var ts: Array[float] = []
	var t0 := Time.get_ticks_usec()
	for i in 60:
		await RenderingServer.frame_post_draw
		var t1 := Time.get_ticks_usec()
		ts.append((t1 - t0) / 1000.0)
		t0 = t1
	ts.sort()
	print("METRIC zeit Laubwald Median %.1f ms" % ts[30])
	veg.free()
