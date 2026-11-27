class_name Scope
extends Node

## T138: Fernrohr. Mit dem Fundstueck `gipfelfernrohr` im Inventar haelt die Taste R (gehalten) es vors Auge: Blickwinkel 70 -> 22 Grad (0,2 s weich),
## Zielentfernung wird eingeblendet. Waehrend des Zielens: kein Bauen/Ernten/Schlagen, nur Gehtempo (kein Sprint), Maus langsamer. Nicht im Baumodus (dort dreht R).

const FOV_NORMAL := 70.0
const FOV_ZOOM := 22.0
const BLEND_S := 0.2
const MAX_RANGE := 8000.0

var player: PlayerController
var inventory: Inventory
var builder: Builder
var gathering: Gathering
var hand: HandTool
var pois: Pois
var secret: SummitSecret
var secret2: SummitSecret   ## T139: auch der Windstein wird beim Zielen gesperrt
var aiming := false
var distance := -1.0          ## Zielentfernung (m), -1 = nichts getroffen
var _t := 0.0                 ## Blende 0..1
var _label: Label
var _ring: TextureRect
var _poll := 0.0

func setup(layer: CanvasLayer) -> void:
	_ring = TextureRect.new()
	_ring.name = "ScopeRing"
	_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ring.stretch_mode = TextureRect.STRETCH_SCALE   # Groesse/Lage: _fit_ring (Quadrat, damit der Ausschnitt ein Kreis ist, kein Oval)
	var gt := GradientTexture2D.new()   # Dunkel bis zum Rand, offene Mitte: Sicht "durch das Rohr"
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 256
	gt.height = 256
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.92), Color(0, 0, 0, 1)])
	g.offsets = PackedFloat32Array([0.0, 0.62, 0.78, 1.0])
	gt.gradient = g
	_ring.texture = gt
	_ring.visible = false
	layer.add_child(_ring)
	_label = Label.new()
	_label.name = "ScopeDistance"
	_label.add_theme_font_size_override("font_size", 22)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.set_anchors_preset(Control.PRESET_CENTER)
	_label.position += Vector2(40, 40)
	_label.visible = false
	layer.add_child(_label)

func _fit_ring() -> void:
	var vs := _ring.get_viewport().get_visible_rect().size
	var side := maxf(vs.x, vs.y)
	_ring.size = Vector2(side, side)
	_ring.position = (vs - _ring.size) * 0.5

func has_scope() -> bool:
	return inventory != null and inventory.count(SummitSecret.ITEM) > 0

func wants_aim() -> bool:
	return has_scope() and Input.is_physical_key_pressed(KEY_R) and not Input.is_physical_key_pressed(KEY_SHIFT) and not builder.active and not player.ui_blocked   # T187: Shift+R ist der Heimsprung

## Entfernung bis zum Gelaende (oder Bau) entlang des Blicks; -1 = nichts bis MAX_RANGE.
func ray_distance() -> float:
	var o := player.camera.global_position
	var d := -player.camera.global_transform.basis.z
	var t := 2.0
	while t < MAX_RANGE:
		var p := o + d * t
		if p.y <= player.terrain.height_at(p.x, p.z):
			# letzten Schritt verfeinern
			var lo := maxf(t - maxf(2.0, t * 0.01), 0.0)
			var hi := t
			for k in 8:
				var mid := (lo + hi) * 0.5
				var q := o + d * mid
				if q.y <= player.terrain.height_at(q.x, q.z):
					hi = mid
				else:
					lo = mid
			return hi
		t += maxf(2.0, t * 0.01)
	return -1.0

func set_aim(on: bool) -> void:
	if on == aiming:
		return
	aiming = on
	player.scoping = on
	for n in [gathering, builder, hand, pois, secret, secret2]:
		if n != null:
			n.blocked = on or player.ui_blocked

func _process(delta: float) -> void:
	if player == null or inventory == null:
		return
	set_aim(wants_aim())
	var target := 1.0 if aiming else 0.0
	_t = move_toward(_t, target, delta / BLEND_S)
	player.camera.fov = lerpf(FOV_NORMAL, FOV_ZOOM, _t)
	_ring.visible = _t > 0.01
	if _ring.visible:
		_fit_ring()
	_ring.modulate.a = _t
	if aiming:
		_poll += delta
		if _poll >= 0.1:
			_poll = 0.0
			distance = ray_distance()
		_label.visible = true
		_label.text = "%d m" % roundi(distance) if distance >= 0.0 else "-"
	else:
		_label.visible = false
