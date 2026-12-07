class_name Cooking
extends Node

## T352: Eintopf kochen nur am Feuer. Das Rezept (WaterSkin.RECIPES "stew") ist im Tab-Fenster nur frei, wenn ein Kamin hoechstens REACH (2,6 m,
## wie der Brunnen) entfernt steht; sonst steht dort "Kochen braucht einen Kamin". Kochen dauert COOK_S (8 s) mit Fortschritt ueber dem Feuer.
## Zutaten werden beim Start entnommen, der Eintopf am Ende ausgegeben. Abbruch (Zutaten zurueck, Meldung mit Grund): weiter als REACH weg,
## Schaden (Vitals.hit_taken), Feuer weg oder aus. Feuer aus = Kamin im Freien (kein Boden/Dach darueber, Builder.sheltered) bei Regen
## (Weather.rain >= WaterSkin.RAIN_MIN) - die bestehende Dach-Regel, keine neue. Jeder Spieler kocht lokal fuer sich (Inventar ist lokal):
## zwei Spieler am selben Kamin haben zwei unabhaengige Fortschritte.

const FIRE_IDS: Array[StringName] = [&"fireplace"]
const REACH := 2.6
const COOK_S := 8.0
const STEW := &"stew"

var player: Node3D
var builder: Builder
var inventory: Inventory
var vitals: Vitals
var weather: Node
var water_skin: WaterSkin

## Laufender Kochvorgang: {fire: uid, left: s, cost: {Material: n}}; leer = keiner.
var active := {}
var _bar: Label3D

func _init() -> void:
	name = "Cooking"

func _ready() -> void:
	if vitals != null:
		vitals.hit_taken.connect(func(_n: int):
			if not active.is_empty():
				abort("Schaden genommen"))

func _say(t: String) -> String:
	return water_skin._say(t) if water_skin != null else t

## Naechstes Feuer (Kamin) in Reichweite von p (waagerecht <= REACH, Hoehe +-3 m): uid, sonst -1.
func fire_near(p: Vector3) -> int:
	if builder == null:
		return -1
	var best := -1
	var bd := REACH
	for pc: Dictionary in builder.pieces:
		if not (StringName(pc["id"]) in FIRE_IDS):
			continue
		var q: Vector3 = pc["pos"]
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d <= bd and absf(q.y - p.y) < 3.0:
			bd = d
			best = int(pc["uid"])
	return best

## Brennt das Feuer? Ein Kamin im Freien geht bei Regen aus (unter Boden/Dach bleibt er an).
func burning(pc: Dictionary) -> bool:
	if pc.is_empty():
		return false
	var rain := float(weather.get("rain")) if weather != null else 0.0
	return not (rain >= WaterSkin.RAIN_MIN and not builder.sheltered((pc["pos"] as Vector3) + Vector3(0, 0.1, 0)))

## Zustand fuer die Rezeptzeile im Tab-Fenster: {ok, reason}. Kalter Kamin bleibt waehlbar und meldet beim Start "Feuer ist aus".
func state() -> Dictionary:
	if not active.is_empty():
		return {"ok": false, "reason": "Es kocht schon (%d s)" % ceili(float(active["left"]))}
	if player == null or fire_near(player.global_position) < 0:
		return {"ok": false, "reason": "Kochen braucht einen Kamin"}
	return {"ok": true, "reason": ""}

## Kochen beginnen (Zutaten des Rezepts werden hier entnommen). Zutaten prueft WaterSkin.craft_state vorher.
func start(cost: Dictionary) -> String:
	var st := state()
	if not st["ok"]:
		return _say(st["reason"])
	var uid := fire_near(player.global_position)
	if not burning(builder.piece_by_uid(uid)):
		return _say("Feuer ist aus")
	for m: StringName in cost:
		if inventory.count(m) < int(cost[m]):
			return _say("Fehlt: %s" % GameUi.MAT_NAMES.get(m, str(m)))
	for m: StringName in cost:
		inventory.items[m] = inventory.count(m) - int(cost[m])
	active = {"fire": uid, "left": COOK_S, "cost": cost.duplicate()}
	_show_bar()
	return _say("Eintopf kocht (%d s)" % int(COOK_S))

## Abbruch: Zutaten zurueck, Meldung mit Grund.
func abort(reason: String) -> String:
	if active.is_empty():
		return ""
	var cost: Dictionary = active["cost"]
	for m: StringName in cost:
		inventory.items[m] = inventory.count(m) + int(cost[m])
	active = {}
	_hide_bar()
	return _say("Kochen abgebrochen: %s - Zutaten zurueck" % reason)

func _process(delta: float) -> void:
	advance(delta)

## Zeit fortschreiben (Pruefstand: auch von Hand).
func advance(dt: float) -> void:
	if active.is_empty():
		return
	var pc := builder.piece_by_uid(int(active["fire"]))
	if pc.is_empty():
		abort("das Feuer ist weg")
		return
	if not burning(pc):
		abort("Feuer ist aus")
		return
	var q: Vector3 = pc["pos"]
	var pp := player.global_position
	if Vector2(q.x - pp.x, q.z - pp.z).length() > REACH:
		abort("zu weit vom Feuer weg")
		return
	active["left"] = float(active["left"]) - dt
	if float(active["left"]) <= 0.0:
		_finish()
		return
	_update_bar(q)

func _finish() -> void:
	active = {}
	_hide_bar()
	inventory.add(STEW, 1)
	_say("Eintopf ist fertig")

func progress() -> float:
	return 0.0 if active.is_empty() else clampf(1.0 - float(active["left"]) / COOK_S, 0.0, 1.0)

# ------------------------------------------------------------------ Fortschritt ueber dem Feuer

func _show_bar() -> void:
	if _bar == null:
		_bar = Label3D.new()
		_bar.name = "CookProgress"
		_bar.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		_bar.no_depth_test = true
		_bar.fixed_size = true
		_bar.pixel_size = 0.0012
		_bar.font_size = 28
		_bar.outline_size = 8
		_bar.modulate = Color(1.0, 0.86, 0.45)
		add_child(_bar)
	_bar.visible = true
	var pc := builder.piece_by_uid(int(active["fire"]))
	if not pc.is_empty():
		_update_bar(pc["pos"])

func _update_bar(fire_pos: Vector3) -> void:
	if _bar == null:
		return
	var n := 10
	var k := int(round(progress() * n))
	_bar.text = "Eintopf  %s%s  %d s" % ["■".repeat(k), "□".repeat(n - k), ceili(float(active["left"]))]
	_bar.global_position = fire_pos + Vector3(0, 2.3, 0.4)

func _hide_bar() -> void:
	if _bar != null:
		_bar.visible = false
