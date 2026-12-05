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
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.html(color)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.3
	cap.height = 1.4
	body.mesh = cap
	body.material_override = mat
	body.position.y = 0.7
	body.name = "Body"
	root.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.2
	sph.height = 0.4
	head.mesh = sph
	head.material_override = mat
	head.position.y = 1.55
	head.name = "Head"
	root.add_child(head)
	var nose := MeshInstance3D.new()   # zeigt die Blickrichtung (lokal -z)
	var nb := BoxMesh.new()
	nb.size = Vector3(0.08, 0.08, 0.2)
	nose.mesh = nb
	nose.material_override = mat
	nose.position = Vector3(0, 1.55, -0.22)
	nose.name = "Nose"
	root.add_child(nose)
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
