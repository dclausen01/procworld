class_name Gathering
extends Node

## Ernte: Taste E erntet den nächsten bereiten Knoten in Reichweite. Der Knoten
## verschwindet und wächst nach RESPAWN_S wieder. Die Zeit läuft nur über
## advance(dt), damit Tests sie simulieren können (deterministisch, kein Zufall).

signal harvested(id: int, kind: StringName, amount: int, pos: Vector3)

const REACH := 3.0
const RESPAWN_S := 90.0
const GRID_CELL := 8.0
## Menge pro Knoten laut docs/building.md.
const YIELD := {&"wood": 3, &"stone": 3, &"fiber": 2}

## UI offen: Taste E erntet nicht.
var blocked := false
var vegetation: Vegetation
var inventory: Inventory
var player: Node3D
## Optional (T38): E gehoert einer Tuer in Reichweite; dann erntet Gathering nicht, egal in welcher Reihenfolge die Knoten E bekommen.
var builder: Builder
var clock := 0.0
## Knoten: Art, Position, Index in der jeweiligen Vegetationsliste.
var kinds: Array[StringName] = []
var positions := PackedVector3Array()
var indices := PackedInt32Array()
var regrow_at := PackedFloat64Array()  # 0 = bereit
var _grid := {}
var _pending: Array[int] = []

func setup(veg: Vegetation, inv: Inventory) -> void:
	vegetation = veg
	inventory = inv
	for k in veg.tree_xf.size():
		_add(&"wood", veg.tree_xf[k].origin, k)
	for k in veg.rock_xf.size():
		_add(&"stone", veg.rock_xf[k].origin, k)
	for k in veg.bush_xf.size():
		_add(&"fiber", veg.bush_xf[k].origin, k)

func _add(kind: StringName, pos: Vector3, idx: int) -> void:
	var id := kinds.size()
	kinds.append(kind)
	positions.append(pos)
	indices.append(idx)
	regrow_at.append(0.0)
	var key := Vector2i(floori(pos.x / GRID_CELL), floori(pos.z / GRID_CELL))
	if not _grid.has(key):
		_grid[key] = PackedInt32Array()
	_grid[key].append(id)

## Nächster bereiter Knoten innerhalb REACH (horizontal), sonst -1.
func nearest_ready(p: Vector3) -> int:
	var cx := floori(p.x / GRID_CELL)
	var cz := floori(p.z / GRID_CELL)
	var best := -1
	var best_d := REACH * REACH
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not _grid.has(key):
				continue
			for id: int in _grid[key]:
				if regrow_at[id] > 0.0:
					continue
				var o := positions[id]
				var d := Vector2(o.x - p.x, o.z - p.z).length_squared()
				if d <= best_d:
					best_d = d
					best = id
	return best

## Erntet am Ort p. Gibt die Knoten-ID zurück oder -1, wenn nichts in Reichweite ist.
func harvest(p: Vector3) -> int:
	var id := nearest_ready(p)
	if id < 0:
		return -1
	var kind := kinds[id]
	inventory.add(kind, YIELD[kind])
	regrow_at[id] = clock + RESPAWN_S
	_pending.append(id)
	vegetation.set_node_active(kind, indices[id], false)
	harvested.emit(id, kind, YIELD[kind], positions[id])
	return id

func is_ready(id: int) -> bool:
	return regrow_at[id] <= 0.0

## Stellt nachwachsende Knoten aus einem Spielstand wieder her: {id: Restzeit in s}. Alle anderen sind bereit.
func restore(remaining: Dictionary) -> void:
	for id in kinds.size():
		if regrow_at[id] > 0.0:
			regrow_at[id] = 0.0
			vegetation.set_node_active(kinds[id], indices[id], true)
	_pending.clear()
	for id: int in remaining:
		if id < 0 or id >= kinds.size():
			continue
		regrow_at[id] = clock + maxf(float(remaining[id]), 0.001)
		_pending.append(id)
		vegetation.set_node_active(kinds[id], indices[id], false)

## Lässt die simulierte Zeit laufen und lässt fällige Knoten nachwachsen.
func advance(dt: float) -> void:
	clock += dt
	var still: Array[int] = []
	for id in _pending:
		if clock >= regrow_at[id]:
			regrow_at[id] = 0.0
			vegetation.set_node_active(kinds[id], indices[id], true)
		else:
			still.append(id)
	_pending = still

func _process(delta: float) -> void:
	advance(delta)

func _unhandled_input(event: InputEvent) -> void:
	if player != null and not blocked and event is InputEventKey and event.pressed and not event.echo \
			and event.physical_keycode == KEY_E:
		if builder != null and builder.nearest_door(player.global_position) >= 0:
			return
		harvest(player.global_position)
