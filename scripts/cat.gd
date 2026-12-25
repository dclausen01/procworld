class_name Cat
extends Node3D

## T480: Katze auf der Heimatinsel. Tags folgt ihre Bahn allein aus Seed und Spielzeit (im Koop dieselbe Stelle, kein Hub): sie streift um den
## Heimathafen (Startpunkt) und bleibt alle CYCLE_S kurz stehen. Ab 19 Uhr setzt sie sich an das naechste brennende Feuer in FIRE_R; bei Regen
## bleibt sie, wo sie ist. Keine Kollision, kein Schaden, nicht jagbar.

signal notice(text: String)

const HEIGHT := 0.28
const RING_M := 20.0            ## Bahnpunkte um diesen Abstand vom Hafen, +-JITTER
const JITTER_M := 7.0
const CYCLE_S := 34.0           ## Gehen + Stehen (Sekunden Spielablauf)
const SECONDS_PER_HOUR := 150.0 ## Tag = 60 min
const SPEED := 1.3
const JUMP_H := 0.2             ## Zeitsprung (Schlafen, Laden): neu auf die Bahn setzen, nicht quer ueber die Insel laufen
const FIRE_R := 25.0
const SIT_M := 1.3              ## Abstand zur Feuermitte
const FROM_H := 19.0
const TO_H := 6.0
const REACH := 1.5
const PURR_S := 5.0

var terrain: HeightField
var tod: TimeOfDay
var player: Node3D
var builder: Builder
var weather: Node
var seed_v := 0
var home := Vector2.ZERO
var present := false
var sitting := false
var fire_uid := -1
var _purr := 0.0
var _hours := 0.0
var _body: MeshInstance3D
var _sit: MeshInstance3D

## Ruhe-Stelle n der Bahn: auf trockenem Boden (sonst Richtung Hafen gezogen).
static func waypoint(t: HeightField, sd: int, harbor: Vector2, n: int) -> Vector2:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([sd, n, 480])
	var a := float(n) * 0.6 + rng.randf_range(-0.2, 0.2)
	var p := harbor + Vector2(cos(a), sin(a)) * RING_M + Vector2(rng.randf_range(-JITTER_M, JITTER_M), rng.randf_range(-JITTER_M, JITTER_M))
	return _dry(t, harbor, p)

static func _dry(t: HeightField, harbor: Vector2, p: Vector2) -> Vector2:
	for k in 20:
		var q := p.lerp(harbor, float(k) / 20.0)
		if t.plan_height_at(q.x, q.y) > t.water_surface_at(q.x, q.y) + 0.2:
			return q
	return harbor

## Tagesbahn zur Spielzeit `hours` (Stunden seit Spielbeginn): {pos: Vector2, walking}.
static func wander(t: HeightField, sd: int, harbor: Vector2, hours: float) -> Dictionary:
	var s := hours * SECONDS_PER_HOUR
	var n := floori(s / CYCLE_S)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([sd, n, 481])
	var walk_s := CYCLE_S - rng.randf_range(3.0, 6.0)
	var u := (s - float(n) * CYCLE_S) / walk_s
	var a := waypoint(t, sd, harbor, n)
	var b := waypoint(t, sd, harbor, n + 1)
	var via := _via(t, harbor, a, b)
	var d1 := a.distance_to(via)
	var total := d1 + via.distance_to(b)
	var m := clampf(u, 0.0, 1.0) * total
	var p := a.move_toward(via, m) if m <= d1 else via.move_toward(b, m - d1)
	return {"pos": p, "walking": u < 1.0}

static func _dry_line(t: HeightField, a: Vector2, b: Vector2) -> bool:
	var n := ceili(a.distance_to(b))
	for i in n + 1:
		var q := a.lerp(b, float(i) / float(maxi(n, 1)))
		if t.plan_height_at(q.x, q.y) <= t.water_surface_at(q.x, q.y):
			return false
	return true

## Zwischenstelle: die Mitte, wenn der gerade Weg trocken ist, sonst so weit zum Hafen gezogen, bis beide Haelften trocken sind.
static func _via(t: HeightField, harbor: Vector2, a: Vector2, b: Vector2) -> Vector2:
	var mid := a.lerp(b, 0.5)
	for k in 11:
		var v := mid.lerp(harbor, float(k) / 10.0)
		if _dry_line(t, a, v) and _dry_line(t, v, b):
			return v
	return harbor

static func is_evening(hour: float) -> bool:
	return hour >= FROM_H or hour < TO_H

## Heimatsegment betreten (on = true) oder verlassen.
func rebuild(t: HeightField, sd: int, on: bool) -> void:
	terrain = t
	seed_v = sd
	present = on
	sitting = false
	fire_uid = -1
	visible = on
	if not on:
		return
	home = t.find_spawn()
	if _body == null:
		_make_model()
	_hours = tod.total_hours() if tod != null else 0.0
	_place(wander(terrain, seed_v, home, _hours)["pos"])

func _place(p: Vector2) -> void:
	position = Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

func _burning_fire(uid: int) -> Dictionary:
	if builder == null:
		return {}
	var pc := builder.piece_by_uid(uid)
	return pc if not pc.is_empty() and Cooking.is_burning(pc, builder, weather) else {}

func _nearest_fire() -> int:
	var best := -1
	var bd := FIRE_R
	for pc: Dictionary in (builder.pieces if builder != null else []):
		if not (StringName(pc["id"]) in Cooking.FIRE_IDS):
			continue
		var q: Vector3 = pc["pos"]
		var d := Vector2(q.x - position.x, q.z - position.z).length()
		if d <= bd and Cooking.is_burning(pc, builder, weather):
			bd = d
			best = int(pc["uid"])
	return best

func raining() -> bool:
	return weather != null and float(weather.get("rain")) > 0.05

func _process(delta: float) -> void:
	if not present or terrain == null or tod == null:
		return
	_purr = maxf(_purr - delta, 0.0)
	var here := Vector2(position.x, position.z)
	var jumped := absf(tod.total_hours() - _hours) > JUMP_H
	_hours = tod.total_hours()
	if jumped:
		here = wander(terrain, seed_v, home, _hours)["pos"]
		position = Vector3(here.x, terrain.height_at(here.x, here.y), here.y)
		fire_uid = -1
	var target := here
	sitting = false
	var evening := is_evening(tod.hour)
	if evening and raining():
		fire_uid = -1          # bleibt, wo sie ist
		sitting = true
	elif evening and (not _burning_fire(fire_uid).is_empty() or (_set_fire() and not _burning_fire(fire_uid).is_empty())):
		var pc := _burning_fire(fire_uid)
		var f := Vector2((pc["pos"] as Vector3).x, (pc["pos"] as Vector3).z)
		var off := here - f
		target = f + (off.normalized() if off.length() > 0.01 else Vector2.RIGHT) * SIT_M
		if here.distance_to(target) < 0.15:
			sitting = true
			_face(f - here, delta)
	else:
		fire_uid = -1
		target = wander(terrain, seed_v, home, tod.total_hours())["pos"]
	var next := here.move_toward(target, SPEED * delta)
	if next.distance_to(here) > 0.001:
		_face(next - here, delta)
	_place(next)
	_pose()

func _set_fire() -> bool:
	fire_uid = _nearest_fire()
	return fire_uid >= 0

func _face(d: Vector2, delta: float) -> void:
	if d.length() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(-d.x, -d.y), minf(delta * 6.0, 1.0))   # Kopf zeigt nach -Z

func _pose() -> void:
	_body.visible = not sitting
	_sit.visible = sitting

func offers() -> Array:
	if not present or player == null:
		return []
	var p := player.global_position
	if Vector2(p.x - position.x, p.z - position.z).length() > REACH:
		return []
	return [{"text": "Katze streicheln", "key": &"e", "pos": global_position + Vector3(0, 0.2, 0), "reach": REACH + 1.8, "target": self, "act": func(): pet()}]

func pet() -> void:
	if _purr > 0.0:
		return
	_purr = PURR_S
	notice.emit("Miau — die Katze schnurrt.")

## Getigert: grau oder rot, je nach Weltseed. Hoehe HEIGHT (Ohrenspitzen).
func _make_model() -> void:
	var red := posmod(hash([seed_v, 482]), 2) == 1
	var fur := Color(0.55, 0.22, 0.05) if red else Color(0.17, 0.17, 0.19)
	var stripe := fur.darkened(0.55)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	_body = _part("Body", mat, [
		[Vector3(0, 0.13, 0.02), Vector3(0.11, 0.10, 0.24), fur],
		[Vector3(0, 0.182, -0.03), Vector3(0.112, 0.008, 0.03), stripe], [Vector3(0, 0.182, 0.05), Vector3(0.112, 0.008, 0.03), stripe],
		[Vector3(0, 0.19, -0.135), Vector3(0.11, 0.10, 0.09), fur],
		[Vector3(-0.035, 0.26, -0.135), Vector3(0.03, 0.04, 0.02), stripe], [Vector3(0.035, 0.26, -0.135), Vector3(0.03, 0.04, 0.02), stripe],
		[Vector3(-0.025, 0.205, -0.182), Vector3(0.018, 0.015, 0.006), Color(0.6, 0.75, 0.1)], [Vector3(0.025, 0.205, -0.182), Vector3(0.018, 0.015, 0.006), Color(0.6, 0.75, 0.1)],
		[Vector3(-0.038, 0.04, -0.07), Vector3(0.028, 0.08, 0.028), fur], [Vector3(0.038, 0.04, -0.07), Vector3(0.028, 0.08, 0.028), fur],
		[Vector3(-0.038, 0.04, 0.11), Vector3(0.028, 0.08, 0.028), fur], [Vector3(0.038, 0.04, 0.11), Vector3(0.028, 0.08, 0.028), fur],
		[Vector3(0, 0.19, 0.15), Vector3(0.028, 0.12, 0.028), fur], [Vector3(0, 0.26, 0.15), Vector3(0.03, 0.03, 0.03), stripe]])
	# sitzend: Hinterteil am Boden, Brust aufrecht, Vorderbeine gestreckt, Schwanz am Boden um die Seite
	_sit = _part("Sit", mat, [
		[Vector3(0, 0.055, 0.06), Vector3(0.12, 0.11, 0.13), fur], [Vector3(0, 0.113, 0.06), Vector3(0.122, 0.008, 0.03), stripe],
		[Vector3(0, 0.12, -0.015), Vector3(0.11, 0.13, 0.08), fur],
		[Vector3(0, 0.19, -0.05), Vector3(0.11, 0.10, 0.09), fur],
		[Vector3(-0.035, 0.26, -0.05), Vector3(0.03, 0.04, 0.02), stripe], [Vector3(0.035, 0.26, -0.05), Vector3(0.03, 0.04, 0.02), stripe],
		[Vector3(-0.025, 0.205, -0.097), Vector3(0.018, 0.015, 0.006), Color(0.6, 0.75, 0.1)], [Vector3(0.025, 0.205, -0.097), Vector3(0.018, 0.015, 0.006), Color(0.6, 0.75, 0.1)],
		[Vector3(-0.033, 0.03, -0.045), Vector3(0.028, 0.06, 0.028), fur], [Vector3(0.033, 0.03, -0.045), Vector3(0.028, 0.06, 0.028), fur],
		[Vector3(0.072, 0.015, 0.06), Vector3(0.028, 0.03, 0.14), fur], [Vector3(0.072, 0.015, -0.02), Vector3(0.03, 0.03, 0.03), stripe]])
	_sit.visible = false

func _part(n: String, mat: Material, boxes: Array) -> MeshInstance3D:
	var v := PackedVector3Array()
	var no := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	for b: Array in boxes:
		WildGrain._box(v, no, c, ix, b[0], b[1], b[2])
	ix.reverse()   # wie Herbs: sonst sieht man die Rueckseiten
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = no
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.name = n
	mi.mesh = m
	mi.material_override = mat
	add_child(mi)
	return mi
