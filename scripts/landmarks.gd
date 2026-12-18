class_name Landmarks
extends Node3D

## T323: ein Bauwerk je Insel. Leuchtturm (Tropen/Nord): nachts dreht sich der Lichtkegel, und jeder Leuchtturm der Welt ist aus jedem Segment als
## Lichtpunkt zu sehen. Aussichtsturm (Mischwald/Fels): Leiter hinauf, oben E deckt REVEAL_M auf der Karte auf.

signal notice(text: String)

const LIGHT_ID := &"lighthouse"
const LOOKOUT_ID := &"lookout"
const LAMP_Y := 10.9           ## Hoehe der Lampe ueber dem Fuss
const BEAM_M := 400.0
const BEAM_SPEED := 0.6        ## rad/s
const NIGHT_BELOW := 0.25      ## Tageslicht darunter: es leuchtet
const POINT_NEAR := 80.0       ## naeher braucht es keinen Fernpunkt (die Laterne selbst ist zu sehen)
const POINT_FAR := 7000.0      ## weiter weg: in dieser Entfernung in Richtung des Turms gezeichnet (Sichtweite der Kamera 8000 m)
const POINT_SIZE := 0.012      ## Bildgroesse (entfernungsunabhaengig)
const BEHIND := 1200.0         ## ab hier nicht mehr hinter Gelaende verstecken (die grobe Silhouette verdeckt sonst die Lampe)
const REVEAL_M := 600.0
const DECK_Y := 8.8            ## Plattform des Aussichtsturms (Oberkante)

var world: Node
var hub_lights: Array = []     ## Hub: [[i, j, x, y, z]] aller Leuchttuerme der Welt
var beams: Array[Node3D] = []
var points: Array[MeshInstance3D] = []
var _beam_sig := ""
var _angle := 0.0

func _ready() -> void:
	name = "Landmarks"

## Alle Leuchttuerme: {ij: Vector2i, pos: Vector3 (lokal in ij)}. Das geladene Segment zaehlt aus dem Bauer, die anderen aus Ablage bzw. Hub.
func lighthouses() -> Array:
	var out := []
	var cur: Vector2i = world.segments.cur if world.segments != null else Vector2i.ZERO
	if world.builder != null:
		for p: Dictionary in world.builder.pieces:
			if p["id"] == LIGHT_ID:
				out.append({"ij": cur, "pos": p["pos"]})
	if world.hub != null:
		for e: Array in hub_lights:
			var ij := Vector2i(int(e[0]), int(e[1]))
			if ij != cur:
				out.append({"ij": ij, "pos": Vector3(float(e[2]), float(e[3]), float(e[4]))})
	elif world.segments != null:
		for key: String in world.segments.store:
			var ij := Segments._ij_of(key)
			if ij == cur:
				continue
			for p: Dictionary in (world.segments.store[key] as Dictionary).get("pieces", []):
				if str(p["id"]) == str(LIGHT_ID):
					var v: Variant = p["pos"]
					out.append({"ij": ij, "pos": v if v is Vector3 else Vector3(float(v[0]), float(v[1]), float(v[2]))})
	return out

## Ziele des Boot-Autopiloten: Segment -> Lage des Leuchtturms (global x/z).
func beacons() -> Dictionary:
	var out := {}
	var sp: float = world.segments.spacing if world.segments != null else 0.0
	for l: Dictionary in lighthouses():
		out[l["ij"]] = Vector2(l["pos"].x, l["pos"].z) + Vector2(l["ij"]) * sp
	return out

func dark() -> bool:
	return world.time_of_day.daylight() < NIGHT_BELOW

func _process(delta: float) -> void:
	if world == null or world.player == null or world.builder == null:
		return
	var night := dark()
	var list := lighthouses()
	var cur: Vector2i = world.segments.cur if world.segments != null else Vector2i.ZERO
	var sp: float = world.segments.spacing if world.segments != null else 0.0
	# Kegel: nur im geladenen Segment
	var here := list.filter(func(l): return l["ij"] == cur)
	var sig := str(here.map(func(l): return l["pos"]))
	if sig != _beam_sig:
		_beam_sig = sig
		for b in beams:
			b.queue_free()
		beams.clear()
		for l: Dictionary in here:
			beams.append(_make_beam(l["pos"] + Vector3(0, LAMP_Y, 0)))
	_angle = fmod(_angle + BEAM_SPEED * delta, TAU)
	for b in beams:
		b.visible = night
		b.rotation.y = _angle
	# Fernpunkte
	while points.size() < list.size():
		points.append(_make_point())
	var cam: Camera3D = get_viewport().get_camera_3d()
	for i in points.size():
		var m := points[i]
		if i >= list.size() or not night or cam == null:
			m.visible = false
			continue
		var l: Dictionary = list[i]
		var d := Vector2(l["ij"] - cur) * sp
		var at: Vector3 = l["pos"] + Vector3(d.x, LAMP_Y, d.y)
		var to := at - cam.global_position
		var dist := to.length()
		m.visible = dist > POINT_NEAR
		m.global_position = cam.global_position + to.normalized() * minf(dist, POINT_FAR)
		(m.material_override as StandardMaterial3D).no_depth_test = dist > BEHIND

func _make_beam(at: Vector3) -> Node3D:
	var pivot := Node3D.new()
	pivot.position = at
	var cone := CylinderMesh.new()
	cone.top_radius = 0.4
	cone.bottom_radius = 12.0
	cone.height = BEAM_M
	cone.radial_segments = 16
	cone.cap_top = false
	cone.cap_bottom = false
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.albedo_color = Color(1.0, 0.92, 0.62, 0.07)
	var m := MeshInstance3D.new()
	m.name = "Kegel"
	m.mesh = cone
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.rotation.x = PI * 0.5            # Zylinderachse waagerecht: schmales Ende (oben) an der Lampe
	m.position.z = -BEAM_M * 0.5
	pivot.add_child(m)
	var spot := SpotLight3D.new()
	spot.spot_range = BEAM_M
	spot.spot_angle = 4.0
	spot.light_energy = 8.0
	spot.light_color = Color(1.0, 0.92, 0.66)
	spot.spot_attenuation = 0.4
	pivot.add_child(spot)
	add_child(pivot)
	return pivot

func _make_point() -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(POINT_SIZE, POINT_SIZE)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.fixed_size = true
	mat.disable_fog = true
	mat.albedo_color = Color(1.0, 0.95, 0.70)
	var m := MeshInstance3D.new()
	m.name = "Fernlicht"
	m.mesh = q
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	add_child(m)
	return m

## Aussichtsturm, auf dessen Plattform `at` steht (leer = keiner).
func deck_at(at: Vector3) -> Dictionary:
	for p: Dictionary in world.builder.pieces:
		if p["id"] == LOOKOUT_ID and absf(at.y - (p["pos"].y + DECK_Y)) <= 0.4 and Vector2(at.x - p["pos"].x, at.z - p["pos"].z).length() <= 1.9:
			return p
	return {}

func offers() -> Array:
	if world == null or world.player == null or world.builder == null or world.player.on_ladder >= 0:
		return []
	var p := deck_at(world.player.position)
	if p.is_empty():
		return []
	return [{"id": "lookout", "text": "E - Ausschau halten", "key": &"e", "force": true, "priority": 2, "target": "lookout", "action": look_out.bind(p["pos"])}]

func look_out(at: Vector3) -> void:
	var fresh: int = world.explore_map.reveal(at.x, at.z, REVEAL_M)
	notice.emit("Ausschau gehalten - die Gegend ist auf der Karte verzeichnet" if fresh > 0 else "Ausschau gehalten - hier ist schon alles verzeichnet")
