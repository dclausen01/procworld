class_name Loot
extends Node3D
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## T166: Beute der Gegner. Je Art genau eine Beute (TABLE), sie erscheint nach dem Aufloesen (Creatures.FX_S) an der Todesstelle LIFT m ueber dem Boden
## und wird mit E aufgenommen (REACH m). Hoechstens MAX_LYING liegen je Welt, die aelteste verschwindet. Ohne Hub nimmt man sofort; mit Hub entscheidet der
## Hub (loot_take): nur einer bekommt sie, ein zweiter Versuch meldet "schon genommen". Die Kennung kommt dann aus der Todesmeldung (chit loot).
## Freiwillig: kein Rezept ausser den Trophaeen und dem Raeucherwerk haengt daran. Keine Beute von Wildtieren.
const TABLE := {&"": [CreatureTable.ROWS[&""]["beute"][0][0], CreatureTable.ROWS[&""]["beute"][0][1]], &"wolf": [CreatureTable.ROWS[&"wolf"]["beute"][0][0], CreatureTable.ROWS[&"wolf"]["beute"][0][1]],
	&"runner": [CreatureTable.ROWS[&"runner"]["beute"][0][0], CreatureTable.ROWS[&"runner"]["beute"][0][1]], &"guard": [CreatureTable.ROWS[&"guard"]["beute"][0][0], CreatureTable.ROWS[&"guard"]["beute"][0][1]],
	&"giant": [CreatureTable.ROWS[&"giant"]["beute"][0][0], CreatureTable.ROWS[&"giant"]["beute"][0][1]], &"crab": [CreatureTable.ROWS[&"crab"]["beute"][0][0], CreatureTable.ROWS[&"crab"]["beute"][0][1]],
	&"frostwolf": [CreatureTable.ROWS[&"frostwolf"]["beute"][0][0], CreatureTable.ROWS[&"frostwolf"]["beute"][0][1]], &"alpha": [CreatureTable.ROWS[&"alpha"]["beute"][0][0], CreatureTable.ROWS[&"alpha"]["beute"][0][1]],
	&"lizard": [CreatureTable.ROWS[&"lizard"]["beute"][0][0], CreatureTable.ROWS[&"lizard"]["beute"][0][1]],
	&"eagle": [CreatureTable.ROWS[&"eagle"]["beute"][0][0], CreatureTable.ROWS[&"eagle"]["beute"][0][1]],
	&"ember": [CreatureTable.ROWS[&"ember"]["beute"][0][0], CreatureTable.ROWS[&"ember"]["beute"][0][1]],
	&"dragon": [CreatureTable.ROWS[&"dragon"]["beute"][0][0], CreatureTable.ROWS[&"dragon"]["beute"][0][1]]}   ## T425: aus data/creatures.gd (beute, Untergrenze); Verhalten gilt ueber CreatureTable.row
const MAX_LYING := 20
const REACH := 2.0
const LIFT := 0.2

signal notice(msg: String)
signal take_request(id: String)   ## Hub-Betrieb: an den Hub (loot_take)
signal taken(item: StringName, n: int)

var inventory: Inventory
var terrain: HeightField
var player: Node3D
var creatures: Creatures   ## Hub-Betrieb wie die Kreaturen (creatures.hub_mode)
var blocked := false
var drops: Array[Dictionary] = []   ## {id, item, n, pos, wait (s bis sichtbar), node, pending}
var _seq := 0
var _t := 0.0

func _init() -> void:
	name = "Loot"

## T425: [item, n] aus der Beutezeile der Art (erste Zeile; min..max und chance aus dem Zufall der Kennung), [] = diesmal nichts.
static func _roll(kind: StringName, id: String) -> Array:
	var b: Array = CreatureTable.row(kind)["beute"]
	if b.is_empty():
		return []
	var z: Array = b[0]
	var n := int(z[1])
	if int(z[2]) > n or float(z[3]) < 1.0:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash([id, str(kind), 425])
		n = rng.randi_range(int(z[1]), int(z[2]))
		if rng.randf() >= float(z[3]):
			return []
	return [z[0], n]

static func item_name(item: StringName) -> String:
	return GameUi.MAT_NAMES.get(item, str(item))

## Beute der Art `kind` an der Todesstelle `pos` (Fusspunkt) anlegen; erscheint nach `delay` s. `id` leer = lokale Kennung.
func drop(kind: StringName, pos: Vector3, id: String = "", delay: float = Creatures.FX_S) -> Dictionary:
	var e: Array = _roll(kind, id)   # T425: Beute aus der Tabellenzeile (item, min..max, chance)
	if e.is_empty():
		return {}
	if id == "":
		_seq += 1
		id = "l%d" % _seq
	var g := pos
	if terrain != null:
		g.y = terrain.height_at(pos.x, pos.z)
	var d := {"id": id, "item": e[0], "n": int(e[1]), "pos": g + Vector3(0, LIFT, 0), "wait": delay, "node": _node(e[0], g + Vector3(0, LIFT, 0)), "pending": false}
	drops.append(d)
	while drops.size() > MAX_LYING:
		_free(drops.pop_front())
	return d

func _free(d: Dictionary) -> void:
	if d["node"] != null:
		(d["node"] as Node).queue_free()
		d["node"] = null

## T174: Segmentwechsel: liegende Beute des alten Segments verschwindet.
func clear_all() -> void:
	for d in drops:
		_free(d)
	drops.clear()

func remove(id: String) -> void:
	for k in drops.size():
		if drops[k]["id"] == id:
			_free(drops[k])
			drops.remove_at(k)
			return

func visible_drops() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for d in drops:
		if float(d["wait"]) <= 0.0:
			out.append(d)
	return out

## Naechste sichtbare Beute in REACH um p (waagerecht, Hoehe +-2,5 m) oder {}.
func nearest(p: Vector3) -> Dictionary:
	var best := {}
	var bd := REACH
	for d in visible_drops():
		var dd := Vector2(d["pos"].x - p.x, d["pos"].z - p.z).length()
		if dd <= bd and absf(d["pos"].y - p.y) < 2.5 and not d["pending"]:
			bd = dd
			best = d
	return best

## E: naechste Beute aufnehmen. Ohne Hub sofort ins Gepaeck; mit Hub erst die Anfrage. Gibt die Kennung oder "".
func try_take(p: Vector3) -> String:
	var d := nearest(p)
	if d.is_empty():
		return ""
	if creatures != null and creatures.hub_mode:
		d["pending"] = true
		take_request.emit(d["id"])
		return d["id"]
	_give(d["item"], d["n"])
	remove(d["id"])
	return d["id"]

func _give(item: StringName, n: int) -> void:
	if inventory != null:
		inventory.add(item, n)
	taken.emit(item, n)
	notice.emit("%s aufgenommen" % item_name(item) if n == 1 else "%d %s aufgenommen" % [n, item_name(item)])

## Antwort des Hubs auf loot_take.
func on_hub_loot(d: Dictionary) -> void:
	var id := str(d.get("id", ""))
	if bool(d.get("ok", false)):
		_give(StringName(str(d["item"])), int(d["n"]))
		remove(id)
		return
	notice.emit("Schon genommen" if str(d.get("reason", "")) == "schon genommen" else str(d.get("reason", "")))
	if str(d.get("reason", "")) == "schon genommen":
		remove(id)
	else:
		for e in drops:
			if e["id"] == id:
				e["pending"] = false

## Ein anderer (oder ich) hat sie genommen: verschwindet.
func on_hub_gone(id: String) -> void:
	remove(id)

func advance(dt: float) -> void:
	_t += dt
	for d in drops:
		if float(d["wait"]) > 0.0:
			d["wait"] = float(d["wait"]) - dt
		if d["node"] != null:
			var n: Node3D = d["node"]
			n.visible = float(d["wait"]) <= 0.0
			n.rotation.y = _t * 1.2
			n.global_position = (d["pos"] as Vector3) + Vector3(0, 0.05 * sin(_t * 2.5), 0)

func _process(delta: float) -> void:
	advance(delta)

func _unhandled_input(event: InputEvent) -> void:
	if not mediated and player != null and not blocked and not bool(player.get("ui_blocked")) and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		if try_take(player.global_position) != "":
			get_viewport().set_input_as_handled()

## T171: Angebote fuer den Vermittler: je sichtbare Beute "Beute nehmen".
func offers() -> Array:
	var out := []
	for d in visible_drops():
		if d["pending"]:
			continue
		out.append({"text": "Beute nehmen: %s" % item_name(d["item"]), "key": &"e", "pos": d["pos"], "reach": REACH, "target": "loot" + str(d["id"]), "act": take_id.bind(str(d["id"]))})
	return out

## T171: Beute mit Kennung id nehmen (vom Vermittler gewaehlt).
func take_id(id: String) -> void:
	for d in drops:
		if d["id"] == id:
			if creatures != null and creatures.hub_mode:
				d["pending"] = true
				take_request.emit(id)
				return
			_give(d["item"], d["n"])
			remove(id)
			return

## Anzeige: kleiner Gegenstand in der Farbe der Beute, leicht leuchtend (man soll ihn finden).
func _node(item: StringName, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = "Drop_%s" % item
	var col: Color = GameUi.MAT_COLORS.get(item, Color.WHITE)
	var parts := []
	match item:
		&"shadow_tooth":
			parts = [[Vector3(0, 0.1, 0), Vector3(0.07, 0.24, 0.07)], [Vector3(0, -0.04, 0), Vector3(0.1, 0.06, 0.1)]]
		&"wolf_pelt", &"frost_pelt", &"lizard_skin", &"ember_stone", &"dragon_scale":
			parts = [[Vector3.ZERO, Vector3(0.45, 0.05, 0.3)]]
		&"stone_shard":
			parts = [[Vector3(-0.08, 0, 0), Vector3(0.12, 0.16, 0.1)], [Vector3(0.09, -0.02, 0.03), Vector3(0.1, 0.12, 0.1)]]
		&"old_coin":
			parts = [[Vector3.ZERO, Vector3(0.18, 0.18, 0.03)]]
		&"rock_heart":
			parts = [[Vector3.ZERO, Vector3(0.22, 0.22, 0.18)]]
		&"armor_plate":
			parts = [[Vector3.ZERO, Vector3(0.34, 0.07, 0.26)], [Vector3(0, 0.06, -0.06), Vector3(0.22, 0.05, 0.08)]]
	for p in parts:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = p[1]
		mi.mesh = bm
		mi.position = p[0]
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 0.35
		mi.material_override = m
		n.add_child(mi)
	n.visible = false
	add_child(n)
	n.global_position = pos
	return n

## Pruefstand: Objekte (Beute) im Umkreis r um p.
func count_near(p: Vector3, r: float) -> int:
	var c := 0
	for d in drops:
		if Vector2(d["pos"].x - p.x, d["pos"].z - p.z).length() <= r:
			c += 1
	return c
