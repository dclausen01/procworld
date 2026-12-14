class_name RemotePlayers
extends Node3D
## T110: Figuren der Mitspieler mit Namensschild. Position/Blick kommen mit `pos` (10 Hz) und werden geglaettet.

const SMOOTH := 14.0
var figures := {}   # id -> {node, target, yaw, name}
var terrain: HeightField
var frozen := false   ## Tests: keine Positionsupdates und kein Glaetten (Figur gezielt verdecken)
var my_seg := [0, 0]:   ## T188a: eigenes Segment; Mitspieler in anderen Segmenten sind nicht zu sehen (ihre Koordinaten gelten dort)
	set(v):
		my_seg = v
		for id in figures:
			figures[id]["node"].visible = figures[id].get("seg", [0, 0]) == my_seg

static func _seg_of(p: Dictionary) -> Array:
	var s: Variant = p.get("seg", [0, 0])
	return [int(s[0]), int(s[1])] if s is Array and (s as Array).size() == 2 else [0, 0]

## T188a: Ist Mitspieler `id` im selben Segment (sichtbar)?
func same_seg(id: int) -> bool:
	return figures.has(id) and figures[id].get("seg", [0, 0]) == my_seg

func set_roster(players: Array, my_id: int) -> void:
	var keep := {}
	for p in players:
		var id := int(p["id"])
		if id == my_id:
			continue
		keep[id] = true
		if not figures.has(id):
			_make(id, str(p["name"]), str(p.get("color", "#ffffff")))
		var sg := _seg_of(p)
		if not figures[id].has("seg") or figures[id]["seg"] != sg:   # nur beim Wechsel umschalten (andere Ausblendungen bleiben unberuehrt)
			figures[id]["seen"] = false   # neues Segment: beim naechsten pos ohne Gleiten hinsetzen
			figures[id]["seg"] = sg
			figures[id]["node"].visible = sg == my_seg
	for id in figures.keys():
		if not keep.has(id):
			figures[id]["node"].queue_free()
			figures.erase(id)

func _make(id: int, pname: String, color: String) -> void:
	var root := Node3D.new()
	root.name = "Remote%d" % id
	var body := MeshInstance3D.new()
	body.position.y = 0.7
	body.name = "Body"
	root.add_child(body)
	var head := MeshInstance3D.new()
	head.position.y = 1.55
	head.name = "Head"
	root.add_child(head)
	var nose := MeshInstance3D.new()   # zeigt die Blickrichtung (lokal -z)
	nose.position = Vector3(0, 1.55, -0.22)
	nose.name = "Nose"
	root.add_child(nose)
	_look(root, color)
	var tag := Label3D.new()
	tag.name = "Nametag"
	tag.text = pname
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = false
	tag.pixel_size = 0.009
	tag.font_size = 48
	tag.outline_size = 12
	tag.position.y = 2.0
	root.add_child(tag)
	add_child(root)
	figures[id] = {"node": root, "target": Vector3.ZERO, "yaw": 0.0, "name": pname, "seen": false, "state": "walk", "tag": tag, "color": color}

## T342: Aussehen der Figur nach Formstufe. Stufe 1: Kastenfigur mit Facettenraster (Rumpf 3x3, Kopf 2x2, Beine 1x3) und Oberflaechen-Shader in der Spielerfarbe
## (Vertexfarbe); sonst wie bisher Kapsel und Kugel. Masse wie vorher: Koerper 1,4 m um den Ursprung (Haltung sitzend staucht ihn), Kopf und Nase auf 1,55 m.
static func _look(root: Node3D, color: String) -> void:
	var col := Color.html(color) if Color.html_is_valid(color) else Color.WHITE
	CreatureSurface.sync()
	var body := root.get_node("Body") as MeshInstance3D
	var head := root.get_node("Head") as MeshInstance3D
	var nose := root.get_node("Nose") as MeshInstance3D
	if CreatureSurface.active():
		col = col.srgb_to_linear() * 1.2   # Vertexfarben gehen roh in den Shader (kein sRGB-Abgleich wie bei albedo_color); +20 %: Rauschen, Rand und Seitenschatten dunkeln im Mittel um etwa so viel ab, die Spielerfarbe soll erkennbar bleiben
		body.mesh = _figure_mesh([[Vector3(0, 0.2, 0), Vector3(0.6, 0.84, 0.4)], [Vector3(-0.15, -0.37, 0), Vector3(0.26, 0.66, 0.28)], [Vector3(0.15, -0.37, 0), Vector3(0.26, 0.66, 0.28)],
			[Vector3(-0.42, 0.18, 0), Vector3(0.18, 0.72, 0.24)], [Vector3(0.42, 0.18, 0), Vector3(0.18, 0.72, 0.24)]], col)
		head.mesh = _figure_mesh([[Vector3.ZERO, Vector3(0.38, 0.4, 0.38)]], col.lightened(0.05))
		nose.mesh = _figure_mesh([[Vector3.ZERO, Vector3(0.1, 0.1, 0.2)]], col.darkened(0.15))
		body.material_override = CreatureSurface.material(CreatureSurface.plain_shader(), &"player")
		head.material_override = CreatureSurface.material(CreatureSurface.plain_shader(), &"player")
		nose.material_override = head.material_override
		return
	var smat := StandardMaterial3D.new()
	smat.albedo_color = col
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.4
	body.mesh = cap
	var sph := SphereMesh.new()
	sph.radius = 0.2
	sph.height = 0.4
	head.mesh = sph
	var nb := BoxMesh.new()
	nb.size = Vector3(0.08, 0.08, 0.2)
	nose.mesh = nb
	for mi in [body, head, nose]:
		(mi as MeshInstance3D).material_override = smat

static func _figure_mesh(parts: Array, col: Color) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	for p in parts:
		CreatureSurface.grid_box(v, n, c, ix, p[0], p[1], col)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

## T411: getragene Kleidung eines Mitspielers (Register-Code der pos-Nachricht). EIN Mesh "Clothes" an der Figur; gleiche Kennung = nichts zu tun.
func set_wear(id: int, code: String) -> void:
	if not figures.has(id) or str(figures[id].get("wear", "")) == code:
		return
	figures[id]["wear"] = code
	var root: Node3D = figures[id]["node"]
	var mi := root.get_node_or_null("Clothes") as MeshInstance3D
	if mi == null:
		mi = MeshInstance3D.new()
		mi.name = "Clothes"
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mi.material_override = mat
		root.add_child(mi)
	mi.mesh = Clothing.look_mesh(Clothing.parse_code(code))

## Formstufe gewechselt: Aussehen aller Figuren neu.
func apply_form_style() -> void:
	for id in figures:
		_look(figures[id]["node"], str(figures[id]["color"]))

func apply_pos(p: Dictionary) -> void:
	if frozen:
		return
	var id := int(p["id"])
	if not figures.has(id) or (p.has("seg") and _seg_of(p) != my_seg):
		return
	var f: Dictionary = figures[id]
	f["target"] = Vector3(float(p["x"]), float(p["y"]), float(p["z"]))
	f["yaw"] = float(p.get("yaw", 0.0))
	f["state"] = str(p.get("st", "walk"))
	set_wear(id, str(p.get("wr", "")))   # T411
	if not f["seen"]:
		f["seen"] = true
		f["node"].position = f["target"]   # erstes Mal: kein Fliegen von (0,0,0)
		f["node"].rotation.y = f["yaw"]

func _process(delta: float) -> void:
	if frozen:
		return
	var k := 1.0 - exp(-SMOOTH * delta)
	for id in figures:
		var f: Dictionary = figures[id]
		if not f["seen"]:
			continue
		var n: Node3D = f["node"]
		n.position = n.position.lerp(f["target"], k)
		n.rotation.y = lerp_angle(n.rotation.y, f["yaw"], k)
		n.get_node("Nametag").visible = true
		_pose(n, str(f["state"]))

## T203: Haltung der Figur - sitzend: Rumpf gestaucht und tiefer (Kopf auf 1,0 m statt 1,55 m).
static func _pose(n: Node3D, state: String) -> void:
	var sit := state == "sit"
	var body := n.get_node_or_null("Body") as Node3D
	if body == null:
		return
	body.scale.y = 0.6 if sit else 1.0
	body.position.y = 0.45 if sit else 0.7
	(n.get_node("Head") as Node3D).position.y = 1.0 if sit else 1.55
	(n.get_node("Nose") as Node3D).position.y = 1.0 if sit else 1.55
	(n.get_node("Nametag") as Node3D).position.y = 1.45 if sit else 2.0

## T238: Mitspieler fuer Karte und Minimap: [{id, name, color: Color, pos: Vector2 (x, z), same: im eigenen Segment}]. Im eigenen Segment nur mit
## bekannter Position (erstes `pos` angekommen); Mitspieler in anderen Segmenten zaehlen nur (ihre Koordinaten gelten dort).
func map_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in figures:
		var f: Dictionary = figures[id]
		var same := same_seg(id)
		if same and not f["seen"]:
			continue
		var gp: Vector3 = (f["node"] as Node3D).global_position if (f["node"] as Node3D).is_inside_tree() else (f["node"] as Node3D).position
		out.append({"id": id, "name": f["name"], "color": Color.html(f["color"]) if Color.html_is_valid(f["color"]) else Color.WHITE, "pos": Vector2(gp.x, gp.z), "same": same})
	return out

## T238: Mitspielerpunkte gedrosselt (hoechstens 1 / MAP_DT je Sekunde); `updates` zaehlt die Neuberechnungen fuer Pruefstaende.
const MAP_DT := 0.1
class MapFeed:
	var remote: RemotePlayers
	var list: Array = []
	var updates := 0
	var _t := INF
	func tick(delta: float) -> void:
		_t += delta
		if _t < MAP_DT:
			return
		_t = 0.0
		list = remote.map_entries() if remote != null and is_instance_valid(remote) else []
		updates += 1
	func others() -> int:
		var n := 0
		for e in list:
			if not e["same"]:
				n += 1
		return n

func position_of(id: int) -> Vector3:
	return figures[id]["node"].position if figures.has(id) else Vector3(INF, INF, INF)

func id_by_name(pname: String) -> int:
	for id in figures:
		if figures[id]["name"] == pname:
			return id
	return -1
