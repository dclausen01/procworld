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
	var col := Color.html(color) if Color.html_is_valid(color) else Color.WHITE
	var fig := BodyFigure.create(col)   # T447: eine Figur (ein Mesh, ein Skelett) statt Kapsel, Kugel und Nase
	root.add_child(fig)
	var tag := Label3D.new()
	tag.name = "Nametag"
	tag.text = pname
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.no_depth_test = true
	tag.fixed_size = false
	tag.pixel_size = 0.009
	tag.font_size = 48
	tag.outline_size = 12
	tag.position.y = BodyFigure.HEIGHT + TAG_ABOVE
	root.add_child(tag)
	add_child(root)
	figures[id] = {"node": root, "target": Vector3.ZERO, "yaw": 0.0, "name": pname, "seen": false, "state": "walk", "tag": tag, "color": color, "fig": fig, "speed": 0.0}

const TAG_ABOVE := 0.15   ## T447: Namensschild 0,15 m ueber dem Scheitel

## T411: getragene Kleidung eines Mitspielers (Register-Code der pos-Nachricht). EIN Mesh "Clothes" an der Figur; gleiche Kennung = nichts zu tun.
func set_wear(id: int, code: String) -> void:
	if not figures.has(id) or str(figures[id].get("wear", "")) == code:
		return
	figures[id]["wear"] = code
	(figures[id]["fig"] as BodyFigure).set_wear(code)   # T447: zweites Mesh am selben Skelett

## Formstufe gewechselt: Aussehen aller Figuren neu.
func apply_form_style() -> void:
	for id in figures:
		(figures[id]["fig"] as BodyFigure).rebuild()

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
		var before := n.position
		var yaw_before := n.rotation.y
		n.position = n.position.lerp(f["target"], k)
		n.rotation.y = lerp_angle(n.rotation.y, f["yaw"], k)
		# T447: Tempo aus der geglaetteten Bewegung (kein neues Netzfeld); Pose aus dem Zustand `st`
		var step := Vector2(n.position.x - before.x, n.position.z - before.z).length()
		var spd := 0.0 if step > 3.0 else step / maxf(delta, 1e-4)   # Sprung (Segmentwechsel, erstes pos) ist kein Gehen
		f["speed"] = lerpf(float(f["speed"]), spd, 1.0 - exp(-12.0 * delta))
		var fig := f["fig"] as BodyFigure
		fig.update(delta, _pose_state(str(f["state"])), float(f["speed"]))
		_update_sled(n, str(f["state"]) == "sled", angle_difference(yaw_before, n.rotation.y) / maxf(delta, 1e-4), float(f["speed"]), delta)
		var tag := n.get_node("Nametag") as Node3D
		tag.visible = true
		tag.position.y = fig.head_top() + TAG_ABOVE

## T447: Hieb eines Mitspielers (0,25 s). Das pos-Feld dafuer gibt es noch nicht (Hub unveraendert): bisher nur lokal ausloesbar.
func swing(id: int) -> void:
	if figures.has(id):
		(figures[id]["fig"] as BodyFigure).swing()

## T447: Zustand der pos-Nachricht -> Pose. Nicht vorhandene Zustaende (reiten, klettern) stehen einfach.
static func _pose_state(st: String) -> String:
	if st == "sled":
		return "sit"   # T456: auf dem Schlitten sitzend (der Schlitten selbst haengt als SledModel am Knoten)
	return st if st in ["walk", "sit", "swim", "boat", "glide"] else "stand"

## T456: Schlitten unter dem sitzenden Mitspieler; neigt sich in der Kurve (Gierrate -> Rollwinkel, hoechstens 14 Grad), nur mit Fahrt.
func _update_sled(n: Node3D, on: bool, yaw_rate: float, speed: float, delta: float) -> void:
	var sm := n.get_node_or_null("SledModel") as Node3D
	if on and sm == null:
		sm = Sleds.model()
		n.add_child(sm)
	if sm == null:
		return
	sm.visible = on
	var want := clampf(yaw_rate * minf(speed, 12.0) * 0.03, -0.25, 0.25)
	sm.rotation.z = lerpf(sm.rotation.z, want, 1.0 - exp(-8.0 * delta))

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
