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
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(mi)
		k += 1
	return node

## Sohle am Fuss: Wasserflaeche (See/Meer) oder Gelaende, je nachdem, was hoeher liegt (Hoehenfeld-Abfrage wie beim Spieler).
static func sole(field: HeightField, p: Vector2) -> float:
	return maxf(field.height_at(p.x, p.y), field.water_surface_at(p.x, p.y))

static func fall_mesh(field: HeightField, f: Dictionary) -> ArrayMesh:
	var top: float = f["top"]
	var edge: Vector2 = f["edge"]
	var foot: Vector2 = f["foot"]
	var bottom := minf(sole(field, foot), top)
	var dir := (foot - edge).normalized() if foot.distance_to(edge) > 0.01 else Vector2(1, 0)
	var side := Vector2(-dir.y, dir.x) * WIDTH * 0.5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Band: Mittellinie gerade von (Kante, Spiegel) zum (Fuss, Sohle), wo noetig ueber den Hang gehoben (nie ueber den Spiegel)
	var rows: Array = []
	var dist := 0.0
	var prev := Vector3.INF
	for s in SEGMENTS + 1:
		var t := float(s) / SEGMENTS
		var c := edge.lerp(foot, t)
		var y := lerpf(top, bottom, t)
		if s > 0 and s < SEGMENTS:
			var ground := maxf(sole(field, c), maxf(sole(field, c + side), sole(field, c - side)))
			y = minf(maxf(y, ground + LIFT), top)
		var mid := Vector3(c.x, y, c.y)
		if prev != Vector3.INF:
			dist += prev.distance_to(mid)
		prev = mid
		rows.append([Vector3(c.x - side.x, y, c.y - side.y), Vector3(c.x + side.x, y, c.y + side.y), dist])
	for s in SEGMENTS:
		var a: Array = rows[s]
		var b: Array = rows[s + 1]
		var quad := [[a[0], 0.0, a[2]], [a[1], 1.0, a[2]], [b[1], 1.0, b[2]], [a[0], 0.0, a[2]], [b[1], 1.0, b[2]], [b[0], 0.0, b[2]]]
		for v: Array in quad:
			st.set_color(Color(0, 0, 0, 1))   # r = 0: Band
			st.set_uv(Vector2(v[1], v[2]))
			st.set_normal(Vector3(dir.x, 0.0, dir.y))
			st.add_vertex(v[0])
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
