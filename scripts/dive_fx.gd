class_name DiveFx
extends Node

## T394: Was man vom Sprung ins Wasser sieht und hoert: Platschen und Spritzer auf der Oberflaeche (beim Aufschlag und beim Auftauchen) und ein blauer
## Schleier, dessen Wasserlinie ueber die Sicht wandert, solange das Auge an oder unter der Flaeche ist. Nur lokal.
const LIFE := 0.9            ## s
const DROPS := 28
const VEIL_COLOR := Color(0.08, 0.30, 0.50, 0.55)
const LINE_BAND := 0.15      ## m: auf dieser Strecke wandert die Wasserlinie ueber das ganze Bild

var world: Node
var splashes := 0            ## Zahl der ausgeloesten Spritzer (Pruefstand)
var veil: ColorRect
var _live: Array = []        ## {node, t, parts: Array[{node, vel}], ring}

func _init() -> void:
	name = "DiveFx"

func _ready() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 0
	add_child(layer)
	veil = ColorRect.new()
	veil.name = "WaterVeil"
	veil.color = VEIL_COLOR
	veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	veil.visible = false
	layer.add_child(veil)

func on_dived(pos: Vector3, height: float) -> void:
	splash(pos, clampf(height / 5.0, 0.5, 1.6))

func on_surfaced(pos: Vector3) -> void:
	splash(pos, 1.0)

func splash(pos: Vector3, strength: float) -> void:
	splashes += 1
	if world.feedback != null:
		world.feedback.on_stroke(-1, pos)   # Platschen (Klang des Ruderschlags)
	var root := Node3D.new()
	root.name = "Splash"
	add_child(root)
	root.global_position = pos
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(0.92, 0.97, 1.0)
	var ball := SphereMesh.new()
	ball.radius = 0.06
	ball.height = 0.12
	ball.radial_segments = 6
	ball.rings = 3
	var parts := []
	for i in DROPS:
		var a := TAU * i / DROPS + 0.4 * sin(i * 7.0)
		var mi := MeshInstance3D.new()
		mi.mesh = ball
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(mi)
		var out := (0.7 + 0.9 * fposmod(i * 0.618, 1.0)) * strength
		mi.position = Vector3(cos(a), 0.0, sin(a)) * 0.35
		parts.append({"node": mi, "vel": Vector3(cos(a) * out, (1.6 + 1.8 * fposmod(i * 0.382, 1.0)) * strength, sin(a) * out)})
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.9
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 4
	ring.mesh = tm
	ring.material_override = mat
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position.y = 0.03
	ring.scale = Vector3(0.4, 0.15, 0.4)
	root.add_child(ring)
	_live.append({"node": root, "t": 0.0, "parts": parts, "ring": ring, "k": strength})

## Effekte um dt weiterfuehren (Pruefstaende rufen es mit fester Zeit auf).
func advance(dt: float) -> void:
	for s: Dictionary in _live.duplicate():
		s["t"] += dt
		var t: float = s["t"]
		if t >= LIFE:
			(s["node"] as Node).queue_free()
			_live.erase(s)
			continue
		for p: Dictionary in s["parts"]:
			var v: Vector3 = p["vel"]
			v.y -= 9.8 * dt
			p["vel"] = v
			var n: MeshInstance3D = p["node"]
			n.position += v * dt
			n.visible = n.position.y > -0.02
		var r := 0.4 + 2.2 * t * float(s["k"])
		(s["ring"] as MeshInstance3D).scale = Vector3(r, 0.15, r)

func _process(delta: float) -> void:
	advance(delta)
	update_veil()

## Anteil des Bildes unter der Wasserlinie (0 = keiner).
func update_veil() -> void:
	var cam := get_viewport().get_camera_3d()
	var f := 0.0
	if cam != null and world.terrain != null and world.player != null and (world.player.swimming or world.player.dive_t >= 0.0):
		var p := cam.global_position
		if world.terrain.ice_at(p.x, p.z) <= -INF:
			var surface: float = world.terrain.water_surface_at(p.x, p.z)
			if world.terrain.height_at(p.x, p.z) < surface:
				f = clampf((surface - p.y) / LINE_BAND, 0.0, 1.0)
	veil.visible = f > 0.0
	veil.anchor_top = 1.0 - f
	veil.offset_top = 0.0
