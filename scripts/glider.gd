class_name Glider
extends Node
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## T140: Flugdrachen. Gepaeckstueck `drachen` (Rezept `glider`). E startet von erhoehtem Grund (>= MIN_HEIGHT m ueber der Umgebung); sonst "Zu niedrig zum Starten".
## Der Flug selbst ist PlayerController._step_glide. Hier: Start, Windabdrift aus dem Wettersystem, Gleitzahl mit Windstein (T139), Landung / Wasser / Absturz,
## liegengebliebene Drachen (Pois.glider_drops, im Spielstand) und E zum Wiederaufnehmen.

signal crashed
signal notice(text: String)

const ITEM := &"drachen"
const MIN_HEIGHT := 8.0        ## Start: Gelaende unter dem Spieler mindestens so hoch ueber dem niedrigsten Punkt im Umkreis
const RING_R := 30.0
const WIND_DRIFT := 3.0        ## m/s Abdrift bei Windstaerke 1,0 (Stufe 3)
const PICK_R := 3.0             ## T173: Shift+E nimmt einen liegenden Drachen bis 3 m auf
const PLACE_AHEAD := 1.5        ## T173: Auslegen aus dem Gepaeck: so weit vor dem Spieler
const PLACE_MAX_SLOPE := 0.4663 ## tan(25 Grad)

var player: PlayerController
var inventory: Inventory
var weather: Weather
var terrain: HeightField
var pois: Pois
var aim_blocked := false        ## von aussen: E gehoert gerade etwas anderem
var blocked := false
var _drops: Array[Node3D] = []
var _label: Label

func setup(layer: CanvasLayer) -> void:
	player.glide_ended.connect(_on_ended)
	_label = Label.new()
	_label.name = "GlideInfo"
	_label.add_theme_font_size_override("font_size", 20)
	_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	_label.add_theme_constant_override("outline_size", 6)
	_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_label.position = Vector2(20, 560)
	_label.visible = false
	layer.add_child(_label)
	for g in pois.glider_drops:
		_spawn_drop(g)

## Hoehe des Gelaendes unter p ueber dem niedrigsten Gelaende im Ring RING_R (12 Proben): "ueber der Umgebung".
func height_over_surroundings(p: Vector3) -> float:
	var here := terrain.height_at(p.x, p.z)
	var low := here
	for k in 12:
		var a := TAU * k / 12.0
		low = minf(low, terrain.height_at(p.x + cos(a) * RING_R, p.z + sin(a) * RING_R))
	return here - low

func can_start(p: Vector3) -> bool:
	return height_over_surroundings(p) >= MIN_HEIGHT

## E: Start (mit Drachen im Gepaeck), sonst nichts. Gibt true, wenn E verbraucht wurde.
func try_start() -> bool:
	if player == null or player.gliding or player.riding >= 0 or player.riding_pony >= 0 or inventory.count(ITEM) <= 0:
		return false
	if not can_start(player.position):
		notice.emit("Zu niedrig zum Starten")
		return true
	inventory.items[ITEM] = 0
	player.start_glide()
	notice.emit("Flug: A/D kurven, W schneller, S bremsen")
	return true

## E: einen liegengebliebenen Drachen in Reichweite aufnehmen.
func try_pick(p: Vector3) -> bool:
	if inventory.count(ITEM) > 0:
		return false
	for i in _drops.size():
		var d := _drops[i]
		if Vector2(d.position.x - p.x, d.position.z - p.z).length() <= PICK_R and absf(d.position.y - p.y) <= 3.0:
			inventory.items[ITEM] = 1
			d.queue_free()
			_drops.remove_at(i)
			pois.glider_drops.remove_at(i)
			notice.emit("Drachen aufgenommen")
			return true
	return false

func _on_ended(kind: StringName, pos: Vector3) -> void:
	pois.glider_drops.append(pos)
	_spawn_drop(pos)
	match kind:
		&"landed":
			notice.emit("Gelandet - Shift+E nimmt den Drachen auf")
		&"water":
			notice.emit("Auf dem Wasser gelandet - der Drachen treibt, Shift+E nimmt ihn auf")
		&"crashed":
			notice.emit("Absturz!")
			crashed.emit()

func _spawn_drop(pos: Vector3) -> void:
	var n := Node3D.new()
	n.name = "GliderDrop"
	var wing := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.2, 0.06, 1.4)
	wing.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.85, 0.75, 0.55)
	wing.material_override = m
	wing.position = Vector3(0, 0.12, 0)
	n.add_child(wing)
	var mast := MeshInstance3D.new()
	var cm := BoxMesh.new()
	cm.size = Vector3(0.08, 0.8, 0.08)
	mast.mesh = cm
	mast.material_override = m
	mast.position = Vector3(0, 0.45, 0)
	n.add_child(mast)
	n.position = pos
	add_child(n)
	_drops.append(n)

func _process(_delta: float) -> void:
	if player == null:
		return
	if player.gliding:
		# Windabdrift und Gleitzahl (Windstein 1,5x) laufend setzen
		var drift := Weather.CLOUD_DIR.normalized() * WIND_DRIFT * (weather.wind if weather != null else 0.0)
		player.glide_wind = drift
		player.glide_sink_factor = 1.0 / WindGauge.glide_factor(inventory)
		_label.visible = true
		_label.text = "Drachen  %.0f m/s   sinkt %.1f m/s   Hoehe %.0f m" % [player.glide_speed, player.glide_sink, player.position.y - terrain.height_at(player.position.x, player.position.z)]
	else:
		player.glide_wind = Vector2.ZERO
		_label.visible = false

func _unhandled_input(event: InputEvent) -> void:
	if mediated or player == null or blocked or player.ui_blocked:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		# eigenstaendig (ohne Vermittler): T173 Shift+E nimmt auf, E startet aus dem Gepaeck
		var done := try_pick(player.global_position) if (event as InputEventKey).shift_pressed else (not aim_blocked and try_start())
		if done:
			get_viewport().set_input_as_handled()

## T171/T173: Angebote fuer den Vermittler. Liegender Drache in PICK_R: nur Shift+E "Drachen aufnehmen" (E tut dort nichts); zu Fuss, nicht im Wasser,
## nicht im Sattel, nicht im Flug. Mit Drachen im Gepaeck: E "Losfliegen" ohne Ort (zaehlt nur, wenn sonst nichts angeboten wird).
func offers() -> Array:
	if player == null or player.gliding or player.riding >= 0 or player.riding_pony >= 0 or bool(player.get("swimming")):
		return []
	var out := []
	for i in _drops.size():
		out.append({"text": "Drachen aufnehmen", "key": &"shift_e", "pos": _drops[i].position, "reach": PICK_R, "target": "glider%d" % i, "act": pick_index.bind(i)})
	if inventory.count(ITEM) > 0:
		out.append({"text": "Losfliegen (Flugdrache)", "key": &"e", "act": func(): try_start()})
	return out

## T173: liegenden Drachen i aufnehmen (Shift+E).
func pick_index(i: int) -> bool:
	if i < 0 or i >= _drops.size():
		return false
	if inventory.count(ITEM) > 0:
		notice.emit("Du hast schon einen Flugdrachen")
		return false
	inventory.items[ITEM] = 1
	_drops[i].queue_free()
	_drops.remove_at(i)
	pois.glider_drops.remove_at(i)
	notice.emit("Drachen aufgenommen (Tab: Gepaeck - Auslegen)")
	return true

## T173: Drachen aus dem Gepaeck 1,5 m vor dem Spieler auslegen (Tab-Menue). Nicht im Wasser und nicht an Haengen ueber 25 Grad.
func place_carried() -> bool:
	if player == null or inventory.count(ITEM) <= 0 or player.gliding:
		return false
	var fwd := Vector2(-sin(player.yaw), -cos(player.yaw))
	var x := player.global_position.x + fwd.x * PLACE_AHEAD
	var z := player.global_position.z + fwd.y * PLACE_AHEAD
	var gx := (terrain.height_at(x + 0.5, z) - terrain.height_at(x - 0.5, z))
	var gz := (terrain.height_at(x, z + 0.5) - terrain.height_at(x, z - 0.5))
	if terrain.above_water_at(x, z) < 0.05 or Vector2(gx, gz).length() > PLACE_MAX_SLOPE:
		notice.emit("Hier nicht auslegbar")
		return false
	var pos := Vector3(x, terrain.height_at(x, z), z)
	inventory.items[ITEM] = 0
	pois.glider_drops.append(pos)
	_spawn_drop(pos)
	notice.emit("Drachen ausgelegt (Shift+E nimmt ihn wieder auf)")
	return true
