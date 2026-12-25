class_name Donkey
extends Node3D

## T486: Packesel auf der Heimatinsel. E in 2 m oeffnet den Beutel (SLOTS Faecher, je eine Warenart bis SLOT_MAX); "1" wechselt Folge mir / Bleib.
## Folgend laeuft er auf 4 m nach, nicht ins Wasser und nicht ueber Haenge ueber 30 Grad; ueber CALL_M Abstand kehrt er an seinen Platz zurueck.
## Der Beutel gehoert dem Spieler (Spielstand "esel"), kein Hub.

signal notice(text: String)

const SLOTS := 8
const SLOT_MAX := Inventory.BASE_CAP / 2   ## halbe normale Spielerkapazitaet (ohne Lagerkisten)
const REACH := 2.0
const FOLLOW := 4.0
const CALL_M := 40.0
const MAX_SPEED := 9.5
const BODY_R := 0.45
const STEEP := 0.5774                      ## tan(30 Grad)
const MODAL := &"donkey"

var terrain: HeightField
var player: Node3D
var builder: Builder
var vegetation: Vegetation
var inventory: Inventory
var present := false
var follow := false
var open := false
var status := ""
var bag: Array = []          ## je Fach [id: StringName, Menge: int], in Reihenfolge des Einlegens
var _panel: PanelContainer
var _box: VBoxContainer
var _mouse := Input.MOUSE_MODE_CAPTURED

## Platz des Esels: die dem Hafen naechste trockene, flache Stelle (der Startpunkt selbst kann auf Fels liegen: Seed 1337 Neigung 1,99).
static func place_of(t: HeightField) -> Vector2:
	var h := t.find_spawn()
	for i in range(3, 60):
		for k in 32:
			var q := h + Vector2.from_angle(float(k) * TAU / 32.0 + PI) * (i * 2.0)
			if _dry(t, q) and slope(t, q) <= STEEP * 0.6:
				return q
	return h

static func _dry(t: HeightField, q: Vector2) -> bool:
	return t.plan_height_at(q.x, q.y) > t.water_surface_at(q.x, q.y) + 0.15

static func slope(t: HeightField, q: Vector2) -> float:
	return Vector2(t.plan_height_at(q.x + 0.5, q.y) - t.plan_height_at(q.x - 0.5, q.y), t.plan_height_at(q.x, q.y + 0.5) - t.plan_height_at(q.x, q.y - 0.5)).length()

func rebuild(t: HeightField, on: bool, saved := {}) -> void:
	terrain = t
	present = on
	visible = on
	close()
	if not saved.is_empty():
		bag.clear()
		for e: Array in saved.get("bag", []):
			if bag.size() < SLOTS and int(e[1]) > 0:
				bag.append([StringName(str(e[0])), int(e[1])])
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
	return {"bag": bag.map(func(e: Array) -> Array: return [str(e[0]), e[1]]), "follow": follow, "x": snappedf(position.x, 0.01), "z": snappedf(position.z, 0.01)}

func _place(p: Vector2) -> void:
	position = Vector3(p.x, terrain.height_at(p.x, p.y), p.y)

func _try(from: Vector2, to: Vector2) -> Vector2:
	var q := to
	var y := terrain.height_at(from.x, from.y)
	if builder != null:
		q = builder.push_out(q, y, BODY_R, 1.2, 0.4)
	if vegetation != null:
		q = vegetation.push_out(q, BODY_R)
	if not _dry(terrain, q):
		return Vector2.INF
	var s := slope(terrain, q)
	if s > STEEP and s >= slope(terrain, from):   # aus einem steilen Fleck heraus darf er, hinein nicht
		return Vector2.INF
	return q

func _walk(dir: Vector2, dist: float) -> void:
	var from := Vector2(position.x, position.z)
	for a: float in [0.0, 0.6, -0.6, 1.2, -1.2]:
		var q := _try(from, from + dir.rotated(a) * dist)
		if q != Vector2.INF:
			var d := q - from
			if d.length() > 0.0001:
				rotation.y = atan2(-d.x, -d.y)
			_place(q)
			return

func _flat_dist() -> float:
	var p := player.global_position
	return Vector2(p.x - position.x, p.z - position.z).length()

func _process(delta: float) -> void:
	if not present or terrain == null or player == null:
		return
	if open and _flat_dist() > REACH + 1.0:
		close()
	if not follow:
		return
	var d := _flat_dist()
	if d > CALL_M:
		follow = false
		_place(place_of(terrain))
		notice.emit("Der Esel ist an seinen Platz zurueckgelaufen.")
	elif d > FOLLOW + 0.2 and not open:
		var p := player.global_position
		_walk((Vector2(p.x, p.z) - Vector2(position.x, position.z)) / d, minf(clampf(3.0 + (d - FOLLOW) * 6.0, 1.5, MAX_SPEED) * delta, d - FOLLOW))

func offers() -> Array:
	if not present or player == null or open or _flat_dist() > REACH:
		return []
	return [{"text": "Esel: Beutel oeffnen", "key": &"e", "pos": global_position + Vector3(0, 0.8, 0), "reach": REACH + 1.8, "target": self, "act": func(): talk()}]

# ---------------------------------------------------------------- Beutel

func amount(id: StringName) -> int:
	for e: Array in bag:
		if e[0] == id:
			return e[1]
	return 0

static func ware_name(id: StringName) -> String:
	return str(GameUi.MAT_NAMES.get(id, Items.get_item(id).get("name", str(id))))

## Gepaeck -> Beutel. Gibt die gelegte Menge zurueck.
func put(id: StringName) -> int:
	var have := inventory.count(id)
	if have <= 0:
		return 0
	var slot := -1
	for i in bag.size():
		if bag[i][0] == id:
			slot = i
	if slot < 0 and bag.size() >= SLOTS:
		status = "Alle %d Faecher sind belegt." % SLOTS
		return 0
	var n := mini(have, SLOT_MAX - amount(id))
	if n <= 0:
		status = "In das Fach passen nur %d." % SLOT_MAX
		return 0
	if slot < 0:
		bag.append([id, n])
	else:
		bag[slot][1] += n
	inventory.items[id] = have - n
	status = ""
	return n

## Fach -> Gepaeck; was wegen des Limits nicht passt, bleibt im Beutel.
func take(slot: int) -> int:
	if slot < 0 or slot >= bag.size():
		return 0
	var n := inventory.add(bag[slot][0], bag[slot][1])
	bag[slot][1] -= n
	status = "" if bag[slot][1] == 0 else "Dein Gepaeck ist voll."
	if bag[slot][1] <= 0:
		bag.remove_at(slot)
	return n

func toggle() -> void:
	follow = not follow
	notice.emit("Der Esel folgt dir." if follow else "Der Esel bleibt hier.")

func talk() -> void:
	if not present or open or _flat_dist() > REACH:
		return
	open = true
	status = ""
	Modals.open(MODAL)
	_mouse = Input.mouse_mode
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_show()

func close() -> void:
	if not open:
		return
	open = false
	Modals.close(MODAL)
	Input.mouse_mode = _mouse
	_panel.visible = false

func _build_panel() -> void:
	_panel = PanelContainer.new()
	_panel.name = "DonkeyPanel"
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.07, 0.06, 0.92)
	bg.set_content_margin_all(14)
	bg.set_corner_radius_all(6)
	_panel.add_theme_stylebox_override("panel", bg)
	_box = VBoxContainer.new()
	_panel.add_child(_box)
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	var center := CenterContainer.new()   # haelt das Fenster mittig, auch wenn sich sein Inhalt aendert
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(center)
	center.add_child(_panel)

func _label(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	_box.add_child(l)

func _button(to: Container, id: String, text: String, act: Callable, off := false) -> void:
	var b := Button.new()
	b.name = id
	b.text = text
	b.disabled = off
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(190, 0)
	b.pressed.connect(func():
		act.call()
		_show.call_deferred())
	to.add_child(b)

func _grid() -> GridContainer:
	var g := GridContainer.new()
	g.columns = 4
	_box.add_child(g)
	return g

func _show() -> void:
	if not open:
		return
	if _panel == null:
		_build_panel()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	_label("Beutel des Esels (Klick: zurueck ins Gepaeck)", GameUi.COL_SELECT)
	var g := _grid()
	for i in SLOTS:
		if i < bag.size():
			_button(g, "Slot%d" % i, "%s  %d/%d" % [ware_name(bag[i][0]), bag[i][1], SLOT_MAX], func(): take(i))
		else:
			_button(g, "Slot%d" % i, "- leer -", Callable(), true)
	_label("Dein Gepaeck (Klick: in den Beutel)", GameUi.COL_SELECT)
	var mine := _grid()
	for id: StringName in inventory.items:
		if inventory.count(id) > 0:
			_button(mine, "Put_%s" % id, "%s  %d" % [ware_name(id), inventory.count(id)], func(): put(id))
	_button(_box, "Follow", "1: %s" % ("Bleib" if follow else "Folge mir"), toggle)
	_label("E oder Esc: schliessen", GameUi.COL_DIM)
	if status != "":
		_label(status, GameUi.COL_SELECT)
	_panel.visible = true

func _input(event: InputEvent) -> void:
	if not open or not (event is InputEventKey and event.pressed and not event.echo) or Modals.top() != MODAL:
		return
	var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if k == KEY_ESCAPE or k == KEY_E:
		close()
	elif k == KEY_1:
		toggle()
		_show()
	elif not (k >= KEY_2 and k <= KEY_9):
		return
	get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- Figur

## Grau, helles Maul, lange Ohren; Schulterhoehe 0,95 m.
func _make_model() -> void:
	var fur := Color(0.24, 0.23, 0.22)
	var light := Color(0.66, 0.62, 0.56)
	var black := Color(0.04, 0.035, 0.03)
	var boxes := [
		[Vector3(0, 0.74, 0.02), Vector3(0.38, 0.42, 0.95), fur],
		[Vector3(0, 0.63, 0.02), Vector3(0.30, 0.18, 0.80), light],
		[Vector3(0, 0.96, -0.46), Vector3(0.20, 0.34, 0.24), fur],
		[Vector3(0, 1.17, -0.58), Vector3(0.25, 0.24, 0.32), fur],
		[Vector3(0, 1.12, -0.80), Vector3(0.18, 0.17, 0.16), light],
		[Vector3(-0.07, 1.22, -0.745), Vector3(0.035, 0.035, 0.012), black], [Vector3(0.07, 1.22, -0.745), Vector3(0.035, 0.035, 0.012), black],
		[Vector3(-0.085, 1.45, -0.50), Vector3(0.07, 0.34, 0.05), fur], [Vector3(0.085, 1.45, -0.50), Vector3(0.07, 0.34, 0.05), fur],
		[Vector3(-0.085, 1.645, -0.50), Vector3(0.055, 0.07, 0.04), black], [Vector3(0.085, 1.645, -0.50), Vector3(0.055, 0.07, 0.04), black],
		[Vector3(0, 1.08, -0.38), Vector3(0.06, 0.28, 0.14), black],
		[Vector3(0, 0.70, 0.52), Vector3(0.05, 0.42, 0.05), fur], [Vector3(0, 0.46, 0.52), Vector3(0.09, 0.10, 0.09), black],
		[Vector3(-0.235, 0.80, 0.08), Vector3(0.11, 0.30, 0.42), Color(0.40, 0.24, 0.10)], [Vector3(0.235, 0.80, 0.08), Vector3(0.11, 0.30, 0.42), Color(0.40, 0.24, 0.10)],
		[Vector3(0, 0.97, 0.08), Vector3(0.42, 0.06, 0.40), Color(0.55, 0.14, 0.08)]]
	for x: float in [-0.13, 0.13]:
		for z: float in [-0.34, 0.38]:
			boxes.append([Vector3(x, 0.29, z), Vector3(0.10, 0.50, 0.11), fur])
			boxes.append([Vector3(x, 0.025, z), Vector3(0.12, 0.05, 0.13), black])
	var v := PackedVector3Array()
	var no := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	for b: Array in boxes:
		WildGrain._box(v, no, c, ix, b[0], b[1], b[2])
	ix.reverse()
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
