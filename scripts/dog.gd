class_name Dog
extends Node3D

## T483: Huetehund auf der Heimatinsel. E in 2 m wechselt "Folge mir" / "Bleib". Folgend haelt er 3-5 m, meidet Wasser und steile Haenge wie ein Pony,
## treibt Ponys (Ponies.herder) und knurrt bei Raubtieren (Kreaturentabelle: verhalten == jagend). Keine Kollision, nicht jagbar. Laeuft nur lokal (kein Hub).

signal notice(text: String)
signal barked(pos: Vector3)

const HEIGHT := 0.55          ## Schulter
const REACH := 2.0
const FAR := 5.0
const MAX_SPEED := 10.0
const STEP_SLOPE := 0.9       ## wie Ponies.STEP_SLOPE
const BODY_R := 0.3
const JUMP_M := 15.0          ## Sprung des Spielers in einem Bild (Heimstein): der Hund kommt mit
const FIRE_R := 25.0
const SIT_M := 1.3
const WARN_R := 25.0
const HEAR_R := 60.0          ## weiter weg hoert man ihn nicht
const WARN_S := 15.0

var terrain: HeightField
var player: Node3D
var builder: Builder
var weather: Node
var vegetation: Vegetation
var creatures: Creatures
var present := false
var follow := false
var at_fire := false
var warnings := 0
var _cd := 0.0
var _last := Vector2.INF

## Platz neben dem Heimathafen (trocken).
static func place_of(t: HeightField) -> Vector2:
	var h := t.find_spawn()
	for r: float in [6.0, 4.0, 8.0, 2.0]:
		for k in 8:
			var q := h + Vector2.from_angle(float(k) * TAU / 8.0 + 0.4) * r
			if _dry(t, q):
				return q
	return h

static func _dry(t: HeightField, q: Vector2) -> bool:
	return t.plan_height_at(q.x, q.y) > t.water_surface_at(q.x, q.y) + 0.15

static func is_predator(cr: Dictionary) -> bool:
	return CreatureTable.row(Creatures.kind_of(cr)).get("verhalten", &"") == &"jagend" and not (cr["state"] in [&"dead", &"hidden"])

## Heimatsegment betreten (on = true) oder verlassen. `saved` = Stand aus dem Spielstand ({} = Anfang: Bleib am Platz).
func rebuild(t: HeightField, on: bool, saved := {}) -> void:
	terrain = t
	present = on
	visible = on
	at_fire = false
	_last = Vector2.INF
	if not on:
		return
	if get_child_count() == 0:
		_make_model()
	follow = bool(saved.get("follow", false))
	var p := place_of(t)
	if saved.has("x"):
		var q := Vector2(float(saved["x"]), float(saved["z"]))
		if _dry(t, q):
			p = q
	_place(p)

func state() -> Dictionary:
	return {"follow": follow, "x": snappedf(position.x, 0.01), "z": snappedf(position.z, 0.01)}

func _place(p: Vector2) -> void:
	position = Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

## Ein Schritt nach `to`; INF = dort geht es nicht (Wasser, Hang).
func _try(from: Vector2, to: Vector2) -> Vector2:
	var y := terrain.height_at(from.x, from.y)
	var q := to
	if builder != null:
		q = builder.push_out(q, y, BODY_R, 0.8, 0.4)
	if vegetation != null:
		q = vegetation.push_out(q, BODY_R)
	if not _dry(terrain, q) or absf(terrain.height_at(q.x, q.y) - y) > maxf(q.distance_to(from), 0.05) * STEP_SLOPE + 0.05:
		return Vector2.INF
	return q

func _walk(dir: Vector2, dist: float) -> void:
	var from := Vector2(position.x, position.z)
	for a: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var q := _try(from, from + dir.rotated(a) * dist)
		if q != Vector2.INF:
			_face(q - from)
			_place(q)
			return

func _face(d: Vector2) -> void:
	if d.length() > 0.0001:
		rotation.y = atan2(-d.x, -d.y)   # Kopf zeigt nach -Z

func _process(delta: float) -> void:
	if not present or terrain == null or player == null:
		return
	var pl := Vector2(player.global_position.x, player.global_position.z)
	var here := Vector2(position.x, position.z)
	var jumped := _last != Vector2.INF and pl.distance_to(_last) > JUMP_M
	_last = pl
	var to := pl - here
	var d := to.length()
	if follow:
		if jumped:
			at_fire = false
			_join(pl)
		elif at_fire and d <= FAR + 3.0:
			pass   # steht am Feuer, solange der Spieler dort bleibt
		elif d > 4.2:
			at_fire = false
			_walk(to / d, minf(clampf(3.0 + (d - 4.0) * 6.0, 1.5, MAX_SPEED) * delta, d - 4.0))
		# naeher als 3 m weicht er nicht aus: du kannst hingehen und "Bleib" sagen
	_warn(delta, pl)

## Neben den Spieler setzen (trocken), sonst bleibt er, wo er ist.
func _join(pl: Vector2) -> void:
	for k in 8:
		var q := pl + Vector2.from_angle(float(k) * TAU / 8.0) * 4.0
		if _dry(terrain, q):
			_place(q)
			return

## Der Spieler hat geschlafen: folgt der Hund, steht er am naechsten brennenden Feuer.
func on_sleep() -> void:
	if not present or not follow or player == null or builder == null:
		return
	var pl := player.global_position
	var best := {}
	var bd := FIRE_R
	for pc: Dictionary in builder.pieces:
		if not (StringName(pc["id"]) in Cooking.FIRE_IDS):
			continue
		var q: Vector3 = pc["pos"]
		var dist := Vector2(q.x - pl.x, q.z - pl.z).length()
		if dist <= bd and Cooking.is_burning(pc, builder, weather):
			bd = dist
			best = pc
	if best.is_empty():
		return
	var f := Vector2((best["pos"] as Vector3).x, (best["pos"] as Vector3).z)
	for k in 8:
		var q := f + Vector2.from_angle(float(k) * TAU / 8.0) * SIT_M
		if _dry(terrain, q):
			_place(q)
			_face(f - q)
			at_fire = true
			return

func _warn(delta: float, pl: Vector2) -> void:
	_cd = maxf(_cd - delta, 0.0)
	if _cd > 0.0 or creatures == null or pl.distance_to(Vector2(position.x, position.z)) > HEAR_R:
		return
	for cr: Dictionary in creatures.list:
		var q: Vector3 = cr["pos"]
		if Vector2(q.x - position.x, q.z - position.z).length() <= WARN_R and is_predator(cr):
			_cd = WARN_S
			warnings += 1
			_face(Vector2(q.x - position.x, q.z - position.z))
			barked.emit(global_position)
			notice.emit("Der Hund knurrt — da ist etwas!")
			return

func offers() -> Array:
	if not present or player == null:
		return []
	var p := player.global_position
	if Vector2(p.x - position.x, p.z - position.z).length() > REACH:
		return []
	return [{"text": "Hund: Bleib" if follow else "Hund: Folge mir", "key": &"e", "pos": global_position + Vector3(0, 0.45, 0), "reach": REACH + 1.8, "target": self, "act": func(): toggle()}]

func toggle() -> void:
	follow = not follow
	at_fire = false
	notice.emit("Der Hund folgt dir." if follow else "Der Hund bleibt hier.")

## Braun mit hellem Fang und heller Brust; Schulterhoehe HEIGHT.
func _make_model() -> void:
	var fur := Color(0.36, 0.20, 0.08)
	var light := Color(0.82, 0.68, 0.46)
	var black := Color(0.04, 0.03, 0.03)
	var boxes := [
		[Vector3(0, 0.43, 0.02), Vector3(0.24, 0.24, 0.58), fur],
		[Vector3(0, 0.40, -0.275), Vector3(0.20, 0.20, 0.02), light],
		[Vector3(0, 0.66, -0.33), Vector3(0.22, 0.21, 0.22), fur],
		[Vector3(0, 0.615, -0.50), Vector3(0.12, 0.10, 0.14), light],
		[Vector3(0, 0.645, -0.575), Vector3(0.06, 0.045, 0.02), black],
		[Vector3(-0.055, 0.705, -0.443), Vector3(0.03, 0.03, 0.01), black], [Vector3(0.055, 0.705, -0.443), Vector3(0.03, 0.03, 0.01), black],
		[Vector3(-0.09, 0.80, -0.30), Vector3(0.06, 0.10, 0.05), fur], [Vector3(0.09, 0.80, -0.30), Vector3(0.06, 0.10, 0.05), fur],
		[Vector3(0, 0.55, -0.25), Vector3(0.14, 0.16, 0.14), fur],
		[Vector3(0, 0.62, 0.34), Vector3(0.07, 0.28, 0.07), fur], [Vector3(0, 0.78, 0.34), Vector3(0.075, 0.06, 0.075), light]]
	for x: float in [-0.085, 0.085]:
		for z: float in [-0.20, 0.24]:
			boxes.append([Vector3(x, 0.155, z), Vector3(0.07, 0.31, 0.07), fur])
			boxes.append([Vector3(x, 0.025, z - 0.01), Vector3(0.08, 0.05, 0.095), light])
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
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = m
	mi.material_override = mat
	add_child(mi)
