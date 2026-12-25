class_name Waterfalls
extends RefCounted

## T351: Wasserfaelle an steilen Seeueberlaeufen. Die Lage kommt aus LakeMap.falls (reine Ableitung aus dem Gelaende, nichts im Spielstand,
## alte Welten bekommen sie automatisch). Hier entsteht nur das Netz: je Wasserfall ein Band von der Ueberlaufkante (Oberkante = Seespiegel,
## buendig) bis zur Sohle am Fuss und ein Gischtring (0,6 .. 1,2 m) auf der Sohle. Keine Kollision (der Spieler stoesst sich nur an Baeumen,
## Modulen und Ruinen), keine Physik; die Bewegung steckt nur in der Textur (shaders/waterfall.gdshader).
## Knoten: Node3D "Waterfalls" unter dem Seen-Knoten des Segments, darin je Wasserfall ein MeshInstance3D "Waterfall<n>".

const NODE_NAME := "Waterfalls"
const WIDTH := 2.0        ## Bandbreite (m)
const SEGMENTS := 10      ## Abschnitte entlang des Bandes
const LIFT := 0.25        ## so weit liegt das Band mindestens ueber dem Hang (m)
const RING_IN := 0.6
const RING_OUT := 1.2
const RING_UP := 0.05     ## Gischtring knapp ueber der Sohle
## T365: Zufluss-Rinne vom offenen Seewasser zur Ueberlaufzelle (LakeMap.falls[..]["inflow"]). Sie liegt IN_LIFT ueber dem Wasser/Boden (hoechstens
## IN_LIFT ueber dem Seespiegel), beginnt buendig im See (IN_START ueber dem Spiegel, eingeblendet) und geht ohne Naht ins Band ueber; das Band
## beginnt dann an der Ueberlaufschwelle statt frei hinter ihr. Wo ein Stamm oder ein Modul steht, fehlt die Rinne (refresh).
const IN_LIFT := 0.15
const IN_START := 0.01
const IN_RAMP := 2.0       ## Laenge, auf der die Rinne von IN_START auf IN_LIFT steigt (m)
const IN_FADE := 1.5       ## Laenge, auf der sie am See eingeblendet wird (m)
const IN_STEP := 0.5       ## Zeilenabstand (m)
const IN_HALF_LAKE := 1.5  ## halbe Breite am See; am Ueberlauf WIDTH / 2
const IN_COLS := 5         ## Eckpunkte quer
const IN_TREE_R := 0.4     ## Freiraum um die Mitte eines Rinnenfelds zu Staemmen (halbe Felddiagonale, m)

## T417: Kaskaden (LakeMap.cascades): nur das Band, kein Gischtring, kein Saum (Lip), kein Becken. Eigener Knoten "Cascades" (Gruppe "cascade").
const CASCADE_NODE := "Cascades"

static func build_cascades(field: HeightField) -> Node3D:
	if field == null or field.lake_map == null or field.lake_map.cascades.is_empty():
		return null
	var node := Node3D.new()
	node.name = CASCADE_NODE
	node.add_to_group("cascade")
	var k := 0
	for f: Dictionary in field.lake_map.cascades:
		var mi := MeshInstance3D.new()
		mi.name = "Cascade%d" % k
		mi.mesh = fall_mesh(field, f, PackedByteArray(), false)
		mi.set_meta("fall", f)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		k += 1
	return node

## Netz aller Wasserfaelle eines Hoehenfelds; null, wenn es keine gibt.
static func build(field: HeightField) -> Node3D:
	if field == null or field.lake_map == null or field.lake_map.falls.is_empty():
		return null
	var node := Node3D.new()
	node.name = NODE_NAME
	node.add_to_group("waterfall")
	var k := 0
	for f: Dictionary in field.lake_map.falls:
		var mi := MeshInstance3D.new()
		mi.name = "Waterfall%d" % k
		mi.mesh = fall_mesh(field, f)
		mi.set_meta("fall", f)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		if field.rivers != null:
			mi.add_child(_lip(field, f))   # T381: weicher Uebergang oben (nur neue Welten)
		k += 1
	return node

const LIP_OVERLAP := 0.22   ## T381: so weit reicht das Wasser ueber die Schwelle zurueck in den See (dort ganz durchsichtig)
const LIP_FOAM := 0.3       ## Breite der Gischtkante an der Schwelle
const LIP_UP := 0.015

## T381: oberer Anschluss als eigenes Kind "Lip": ein Streifen, der hinter der Schwelle durchsichtig in der Seefarbe beginnt, und darauf
## ein heller Saum. Liegt am Beginn des Bandes (mit Zufluss-Rinne: an deren Ende).
static func _lip(field: HeightField, f: Dictionary) -> MeshInstance3D:
	var top: float = f["top"]
	var start: Vector2 = f["edge"]
	var y := top
	if not inflow_rows(field, f).is_empty():
		var way: PackedVector2Array = f["inflow"]
		start = way[way.size() - 1]
		y = top + IN_LIFT
	var dir := ((f["foot"] as Vector2) - start).normalized()
	var side := Vector2(-dir.y, dir.x) * WIDTH * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# [von, bis] entlang der Fliessrichtung, Alpha am Anfang/Ende, Gischtanteil, Hoehe. Die Ueberlappung laeuft sanft an (zwei Stuecke).
	for part: Array in [[-LIP_OVERLAP, -0.12, 0.0, 0.15, 0.0, LIP_UP], [-0.12, 0.0, 0.15, 1.0, 0.0, LIP_UP], [-0.05, -0.05 + LIP_FOAM, 1.0, 1.0, 1.0, LIP_UP + 0.01], [-0.05, -0.05 + LIP_FOAM, 1.0, 1.0, 1.0, LIP_UP + 0.02]]:   # Gischt zweilagig: deckt auf hellem Wasser
		var corners := []
		for e in 2:
			var c: Vector2 = start + dir * float(part[e])
			for side_s: float in [-1.0, 1.0]:
				# UV.y klein halten: der Gischt-Teil des Shaders wird mit UV.y durchsichtiger
				corners.append([Vector3(c.x + side.x * side_s, y + float(part[5]), c.y + side.y * side_s), Vector2((side_s + 1.0) * 0.5, (float(part[e]) - float(part[0])) * 0.3), float(part[2 + e])])
		for q: int in [0, 2, 1, 1, 2, 3]:   # Vorderseite oben (Uhrzeigersinn), sonst im Bild dunkel
			st.set_color(Color(part[4], 0, 0, corners[q][2]))
			st.set_uv(corners[q][1])
			st.set_normal(Vector3.UP)
			st.add_vertex(corners[q][0])
	var mi := MeshInstance3D.new()
	mi.name = "Lip"
	mi.sorting_offset = 1.0   # nach dem Band zeichnen (beide durchsichtig), sonst deckt es den Saum wieder zu
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi

## Sohle am Fuss: Wasserflaeche (See/Meer) oder Gelaende, je nachdem, was hoeher liegt (Hoehenfeld-Abfrage wie beim Spieler).
static func sole(field: HeightField, p: Vector2) -> float:
	return maxf(field.plan_height_at(p.x, p.y), field.water_surface_at(p.x, p.y))

## Was die Rinne bei (x, z) traegt: das Gelaende, oder der Seespiegel, wo laut Hydrologie Wasser steht (alle Ecken des Gelaendedreiecks mit
## filled >= Spiegel; auch die flachen Stellen unter MIN_DEPTH, die die Seeflaeche nicht zeichnet). Hinter der Schwelle gilt nur das Gelaende.
static func support(field: HeightField, p: Vector2, top: float) -> float:
	var ground := field.plan_height_at(p.x, p.y)
	var lm := field.lake_map
	var n := lm.n
	var fx := p.x / lm.cell + n * 0.5
	var fz := p.y / lm.cell + n * 0.5
	var i := clampi(int(floor(fx)), 0, n - 2)
	var j := clampi(int(floor(fz)), 0, n - 2)
	var far := 0 if (fx - i) + (fz - j) <= 1.0 else 1
	var standing := minf(lm.filled_at(i + far, j + far), minf(lm.filled_at(i + 1, j), lm.filled_at(i, j + 1))) >= top - 0.001
	return maxf(ground, top) if standing else ground

## Zeilen der Rinne vom See zur Ueberlaufschwelle: je Zeile {v: PackedVector3Array (IN_COLS quer), dist, a}; leer ohne Rinne.
static func inflow_rows(field: HeightField, f: Dictionary) -> Array:
	var way: PackedVector2Array = f.get("inflow", PackedVector2Array())
	if way.size() < 2:
		return []
	var pts := PackedVector2Array([way[0]])
	for k in range(1, way.size()):
		var steps := maxi(1, ceili(way[k - 1].distance_to(way[k]) / IN_STEP))
		for q in range(1, steps + 1):
			pts.append(way[k - 1].lerp(way[k], float(q) / steps))
	for pass_ in 6:   # Ecken des Gitterwegs runden, Enden fest
		var sm := pts.duplicate()
		for k in range(1, pts.size() - 1):
			sm[k] = (pts[k - 1] + pts[k] * 2.0 + pts[k + 1]) * 0.25
		pts = sm
	var total := 0.0
	for k in range(1, pts.size()):
		total += pts[k - 1].distance_to(pts[k])
	var top: float = f["top"]
	var out_dir: Vector2 = ((f["foot"] as Vector2) - pts[pts.size() - 1]).normalized()
	var rows: Array = []
	var s := 0.0
	for k in pts.size():
		if k > 0:
			s += pts[k - 1].distance_to(pts[k])
		var tang := (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		tang = tang.lerp(out_dir, clampf(1.0 - (total - s) / 2.0, 0.0, 1.0)).normalized()   # am Ende quer wie das Band
		var side := Vector2(-tang.y, tang.x) * lerpf(IN_HALF_LAKE, WIDTH * 0.5, s / total)
		var lift := lerpf(IN_START, IN_LIFT, clampf(s / IN_RAMP, 0.0, 1.0))
		var v := PackedVector3Array()
		for c in IN_COLS:
			var p := pts[k] + side * (2.0 * c / (IN_COLS - 1) - 1.0)
			v.append(Vector3(p.x, minf(top + lift, support(field, p, top) + IN_LIFT), p.y))
		rows.append({"v": v, "dist": s, "a": clampf(s / IN_FADE, 0.0, 1.0)})
	# Zwischen den Eckpunkten darf nichts hohl liegen (Gelaendeknick, Ende der Seeflaeche): betroffene Felder absenken
	for pass_ in 4:
		for r in rows.size() - 1:
			for c in IN_COLS - 1:
				var at := [[r, c], [r, c + 1], [r + 1, c + 1], [r + 1, c]]
				var over := 0.0
				for tri: Array in [[0, 1, 2], [0, 2, 3]]:
					for w: Vector3 in [Vector3(1, 1, 1) / 3.0, Vector3(0.5, 0.5, 0), Vector3(0, 0.5, 0.5), Vector3(0.5, 0, 0.5)]:
						var x := Vector3.ZERO
						for k in 3:
							var e: Array = at[tri[k]]
							x += (rows[e[0]]["v"] as PackedVector3Array)[e[1]] * w[k]
						over = maxf(over, x.y - support(field, Vector2(x.x, x.z), top) - IN_LIFT)
				if over > 0.002:
					for e: Array in at:
						var v: PackedVector3Array = rows[e[0]]["v"]
						var q := v[e[1]]
						v[e[1]] = Vector3(q.x, minf(q.y, maxf(q.y - over, field.plan_height_at(q.x, q.z) + 0.02)), q.z)
						rows[e[0]]["v"] = v
	return rows

## Rinnenfelder (Zeile * (IN_COLS - 1) + Spalte), in denen ein Stamm oder ein Modul steht (1 = auslassen).
static func blocked_mask(rows: Array, veg: Vegetation, builder: Builder) -> PackedByteArray:
	var mask := PackedByteArray()
	if rows.size() < 2:
		return mask
	mask.resize((rows.size() - 1) * (IN_COLS - 1))
	var near: Array = []   # Module im Umkreis
	if builder != null:
		var mid: Vector3 = rows[rows.size() / 2]["v"][IN_COLS / 2]
		for pc: Dictionary in builder.pieces:
			if (pc["pos"] as Vector3).distance_to(mid) < 20.0:
				near.append(pc)
	for r in rows.size() - 1:
		for c in IN_COLS - 1:
			var corners: Array[Vector3] = [rows[r]["v"][c], rows[r]["v"][c + 1], rows[r + 1]["v"][c], rows[r + 1]["v"][c + 1]]
			var m := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
			var q := Vector2(m.x, m.z)
			var hit := veg != null and veg.push_out(q, IN_TREE_R).distance_to(q) > 0.001
			for pc: Dictionary in near:
				if hit:
					break
				var inv := Basis(Vector3.UP, pc["rot"] * PI * 0.5).inverse()
				var quad_box := AABB(inv * (corners[0] - pc["pos"]), Vector3.ZERO)
				for k in range(1, 4):
					quad_box = quad_box.expand(inv * (corners[k] - pc["pos"]))
				quad_box = quad_box.grow(0.02)
				for b: Dictionary in builder.boxes_of(pc):
					if quad_box.intersects(AABB(b["c"] - b["s"] * 0.5, b["s"])):
						hit = true
			mask[r * (IN_COLS - 1) + c] = 1 if hit else 0
	return mask

## Rinnen an Staemme und Module anpassen; baut nur dann ein neues Netz, wenn sich etwas geaendert hat. Gibt die Zahl der neu gebauten Netze zurueck.
static func refresh(node: Node, field: HeightField, veg: Vegetation, builder: Builder) -> int:
	var changed := 0
	for mi in node.get_children():
		if not (mi is MeshInstance3D) or not mi.has_meta("fall"):
			continue
		var f: Dictionary = mi.get_meta("fall")
		if not mi.has_meta("rows"):
			mi.set_meta("rows", inflow_rows(field, f))   # haengt nur am Gelaende: einmal rechnen
		var rows: Array = mi.get_meta("rows")
		if rows.is_empty():
			continue
		var mask := blocked_mask(rows, veg, builder)
		var old: PackedByteArray = mi.get_meta("mask", PackedByteArray())
		if old.is_empty():
			old.resize(mask.size())
		if mask != old:
			(mi as MeshInstance3D).mesh = fall_mesh(field, f, mask)
			mi.set_meta("mask", mask)
			changed += 1
	return changed

static func fall_mesh(field: HeightField, f: Dictionary, mask := PackedByteArray(), ring := true) -> ArrayMesh:
	var top: float = f["top"]
	var edge: Vector2 = f["edge"]
	var foot: Vector2 = f["foot"]
	var bottom := minf(sole(field, foot), top)
	var inflow := inflow_rows(field, f)
	var start := edge
	var start_y := top
	if not inflow.is_empty():   # T365: Band beginnt an der Schwelle, wo die Rinne endet
		var way: PackedVector2Array = f["inflow"]
		start = way[way.size() - 1]
		start_y = top + IN_LIFT
	var dir := (foot - start).normalized() if foot.distance_to(start) > 0.01 else Vector2(1, 0)
	var side := Vector2(-dir.y, dir.x) * WIDTH * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Band: Mittellinie gerade von der Oberkante zum (Fuss, Sohle), wo noetig ueber den Hang gehoben (nie ueber die Oberkante)
	var rows: Array = inflow.duplicate()
	var cols := 2 if inflow.is_empty() else IN_COLS   # ohne Rinne genau das Netz aus T351
	var dist: float = 0.0 if rows.is_empty() else float(rows[rows.size() - 1]["dist"])
	var prev := Vector3(start.x, start_y, start.y)
	for s in range(0 if inflow.is_empty() else 1, SEGMENTS + 1):
		var t := float(s) / SEGMENTS
		var c := start.lerp(foot, t)
		var y := lerpf(start_y, bottom, t)
		if s > 0 and s < SEGMENTS:
			var ground := maxf(sole(field, c), maxf(sole(field, c + side), sole(field, c - side)))
			y = minf(maxf(y, ground + LIFT), start_y)
		var mid := Vector3(c.x, y, c.y)
		dist += prev.distance_to(mid)
		prev = mid
		var v := PackedVector3Array()
		for k in cols:
			var o := side * (2.0 * k / (cols - 1) - 1.0)
			v.append(Vector3(c.x + o.x, y, c.y + o.y))
		rows.append({"v": v, "dist": dist, "a": 1.0})
	for r in rows.size() - 1:
		var a: Dictionary = rows[r]
		var b: Dictionary = rows[r + 1]
		for k in cols - 1:
			var quad_i := r * (cols - 1) + k
			if quad_i < mask.size() and mask[quad_i] == 1:
				continue
			var u0 := float(k) / (cols - 1)
			var u1 := float(k + 1) / (cols - 1)
			var quad := [[a, k, u0], [a, k + 1, u1], [b, k + 1, u1], [a, k, u0], [b, k + 1, u1], [b, k, u0]]
			for q: Array in quad:
				var row: Dictionary = q[0]
				st.set_color(Color(0, 1.0 if r < inflow.size() - 1 else 0.0, 0, row["a"]))   # r = 0: Band/Rinne, g = 1: Rinne, a: Einblendung am See
				st.set_uv(Vector2(q[2], row["dist"]))
				st.set_normal(Vector3(dir.x, 0.0, dir.y))   # Rinne wie Band: gleiche Beleuchtung (nach oben wuerde gedreht, die Oberseite ist die Rueckseite)
				st.add_vertex(row["v"][q[1]])
	if not ring:   # T417: Kaskade - kein Gischtring
		return st.commit()
	# Gischtring auf der Sohle
	var center := Vector3(foot.x, bottom + RING_UP, foot.y)
	var segs := 20
	for q in segs:
		var a0 := TAU * q / segs
		var a1 := TAU * (q + 1) / segs
		var i0 := center + Vector3(cos(a0), 0, sin(a0)) * RING_IN
		var o0 := center + Vector3(cos(a0), 0, sin(a0)) * RING_OUT
		var i1 := center + Vector3(cos(a1), 0, sin(a1)) * RING_IN
		var o1 := center + Vector3(cos(a1), 0, sin(a1)) * RING_OUT
		for v: Array in [[i0, 0.0], [o0, 1.0], [o1, 1.0], [i0, 0.0], [o1, 1.0], [i1, 0.0]]:
			st.set_color(Color(1, 0, 0, 1))   # r = 1: Gischt
			st.set_uv(Vector2(float(q) / segs, v[1]))
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])
	return st.commit()

static func make_material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/waterfall.gdshader")
	return m

static func apply_material(node: Node, mat: Material) -> void:
	for c in node.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).material_override = mat
			apply_material(c, mat)   # T381: Kind "Lip"
