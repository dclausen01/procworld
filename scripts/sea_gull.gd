class_name SeaGull
extends Node3D

## T485: die Moewe eines Briefs. Nur Anblick: fliegt in einem Bogen von A nach B und verschwindet. Jeder Client zeigt seine eigene
## (Absender beim "mail_sent", Empfaenger beim "mail"), ueber das Netz geht nur der Brief.

const SPEED := 12.0
const MIN_S := 2.0
const MAX_S := 8.0

var from := Vector3.ZERO
var to := Vector3.ZERO
var dur := MIN_S
var age := 0.0
var _wings: Array[Node3D] = []

static func make(a: Vector3, b: Vector3) -> SeaGull:
	var g := SeaGull.new()
	g.from = a
	g.to = b
	g.dur = clampf(a.distance_to(b) / SPEED, MIN_S, MAX_S)
	g.position = a
	g._model()
	return g

func _box(parent: Node3D, c: Vector3, s: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.position = c
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true   # auch abends als weisser Vogel erkennbar
	m.emission = col
	m.emission_energy_multiplier = 0.25
	mi.material_override = m
	parent.add_child(mi)

## Spannweite 1,3 m, Kopf nach -Z, gelber Schnabel.
func _model() -> void:
	var white := Color(0.95, 0.95, 0.95)
	_box(self, Vector3.ZERO, Vector3(0.18, 0.16, 0.50), white)
	_box(self, Vector3(0, 0.07, -0.30), Vector3(0.13, 0.13, 0.15), white)
	_box(self, Vector3(0, 0.05, -0.42), Vector3(0.045, 0.04, 0.10), Color(0.95, 0.70, 0.10))
	_box(self, Vector3(0, -0.02, 0.33), Vector3(0.16, 0.04, 0.18), white)
	for side: float in [-1.0, 1.0]:
		var w := Node3D.new()
		w.position = Vector3(side * 0.09, 0.03, 0.0)
		_box(w, Vector3(side * 0.24, 0, 0), Vector3(0.48, 0.035, 0.24), white)
		_box(w, Vector3(side * 0.53, 0, 0.02), Vector3(0.12, 0.03, 0.17), Color(0.25, 0.26, 0.28))
		add_child(w)
		_wings.append(w)

func at(u: float) -> Vector3:
	return from.lerp(to, u) + Vector3(0, sin(u * PI) * clampf(from.distance_to(to) * 0.2, 1.5, 8.0), 0)

func _process(delta: float) -> void:
	age += delta
	var u := age / dur
	if u >= 1.0:
		queue_free()
		return
	position = at(u)
	var d := at(minf(u + 0.02, 1.0)) - position
	if Vector2(d.x, d.z).length() > 0.001:
		rotation.y = atan2(-d.x, -d.z)
	for i in _wings.size():
		_wings[i].rotation.z = (1.0 if i == 0 else -1.0) * -sin(age * 9.0) * 0.55
