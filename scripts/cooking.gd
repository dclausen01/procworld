class_name Cooking
extends Node

## T352: Eintopf kochen nur am Feuer. Das Rezept (WaterSkin.RECIPES "stew") ist im Tab-Fenster nur frei, wenn ein Kamin hoechstens REACH (2,6 m,
## wie der Brunnen) entfernt steht; sonst steht dort "Kochen braucht einen Kamin". Kochen dauert COOK_S (8 s) mit Fortschritt ueber dem Feuer.
## Zutaten werden beim Start entnommen, der Eintopf am Ende ausgegeben. Abbruch (Zutaten zurueck, Meldung mit Grund): weiter als REACH weg,
## Schaden (Vitals.hit_taken), Feuer weg oder aus. Feuer aus = Kamin im Freien (kein Boden/Dach darueber, Builder.sheltered) bei Regen
## (Weather.rain >= WaterSkin.RAIN_MIN) - die bestehende Dach-Regel, keine neue. Jeder Spieler kocht lokal fuer sich (Inventar ist lokal):
## zwei Spieler am selben Kamin haben zwei unabhaengige Fortschritte.
## T353: Feuer ist auch das Lagerfeuer (brennt bis zum Verloeschen, Regen loescht es nicht). Ohne Topf am Feuer (Modul "Topf" hoechstens REACH vom
## Feuer) kein Eintopf: "Kochen braucht einen Topf am Feuer". Der fertige Eintopf kommt in den Topf (POT_CAP = 3); ein voller Topf lehnt ab (Meldung,
## nichts verbraucht). E am Topf nimmt einen Eintopf heraus, Shift+E nimmt den Topf auf (Gut "pot" zurueck, Inhalt in CARRIED); beim naechsten eigenen
## Abstellen kommt der Inhalt (bis POT_CAP) wieder hinein. Inhalt lokal beim Besitzer: Feld "stew" am eigenen Modul-Eintrag (allein im Spielstand),
## am Hub zusaetzlich _net_pots, falls der Hub-Stand die Eintraege neu laedt.

const FIRE_IDS: Array[StringName] = [&"fireplace", &"campfire"]
const POT_ID := &"pot"
const POT_CAP := 3
const CARRIED := &"pot_stew"   ## Eintopf in mitgetragenen Toepfen (Gepaeck-Zaehler ohne Anzeige)
const POT_REACH := 2.4         ## Angebot am Topf (E / Shift+E)
const REACH := 2.6
const COOK_S := 8.0
const STEW := &"stew"

var player: Node3D
var builder: Builder
var inventory: Inventory
var vitals: Vitals
var weather: Node
var water_skin: WaterSkin

## Laufender Kochvorgang: {fire: uid, pot: uid, left: s, cost: {Material: n}}; leer = keiner.
var active := {}
var _bar: Label3D
var _net_pots := {}   ## "seg:uid" -> Eintopf (Hub: Inhalt lokal, ueberlebt ein Neuladen des Hub-Stands)

func _init() -> void:
	name = "Cooking"

func _ready() -> void:
	if builder != null:
		builder.piece_placed.connect(_on_placed)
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

## Brennt das Feuer? Ein Kamin im Freien geht bei Regen aus (unter Boden/Dach bleibt er an). T353: ein Lagerfeuer ("burns") brennt, solange
## Restbrennzeit da ist - Regen loescht es nicht.
func burning(pc: Dictionary) -> bool:
	if pc.is_empty():
		return false
	if Recipes.find(pc["id"]).has("burns"):
		return float(pc.get("burn", 1.0)) > 0.0
	var rain := float(weather.get("rain")) if weather != null else 0.0
	return not (rain >= WaterSkin.RAIN_MIN and not builder.sheltered((pc["pos"] as Vector3) + Vector3(0, 0.1, 0)))

## Zustand fuer die Rezeptzeile im Tab-Fenster: {ok, reason}. Kalter Kamin bleibt waehlbar und meldet beim Start "Feuer ist aus".
func state() -> Dictionary:
	if not active.is_empty():
		return {"ok": false, "reason": "Es kocht schon (%d s)" % ceili(float(active["left"]))}
	if player == null or fire_near(player.global_position) < 0:
		return {"ok": false, "reason": "Kochen braucht einen Kamin"}
	if pot_near(fire_near(player.global_position)) < 0:
		return {"ok": false, "reason": "Kochen braucht einen Topf am Feuer"}
	return {"ok": true, "reason": ""}

## Kochen beginnen (Zutaten des Rezepts werden hier entnommen). Zutaten prueft WaterSkin.craft_state vorher.
func start(cost: Dictionary) -> String:
	var st := state()
	if not st["ok"]:
		return _say(st["reason"])
	var uid := fire_near(player.global_position)
	if not burning(builder.piece_by_uid(uid)):
		return _say("Feuer ist aus")
	var pot := pot_near(uid)
	var n := content(builder.piece_by_uid(pot))
	if n >= POT_CAP:
		return _say("Der Topf ist voll (%d/%d) - erst Eintopf herausnehmen (E am Topf)" % [n, POT_CAP])
	for m: StringName in cost:
		if inventory.count(m) < int(cost[m]):
			return _say("Fehlt: %s" % GameUi.MAT_NAMES.get(m, str(m)))
	for m: StringName in cost:
		inventory.items[m] = inventory.count(m) - int(cost[m])
	active = {"fire": uid, "pot": pot, "left": COOK_S, "cost": cost.duplicate()}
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
	var pot := builder.piece_by_uid(int(active["pot"]))
	if pot.is_empty():
		abort("der Topf ist weg")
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
	var pot := builder.piece_by_uid(int(active["pot"]))
	active = {}
	_hide_bar()
	var n := content(pot) + 1
	set_content(pot, n)
	_say("Eintopf ist fertig - im Topf (%d/%d)" % [n, POT_CAP])

# ------------------------------------------------------------------ T353: Topf

## Naechster Topf hoechstens REACH vom Feuer `fire_uid` (waagerecht, Hoehe +-3 m): uid, sonst -1.
func pot_near(fire_uid: int) -> int:
	var fp := builder.piece_by_uid(fire_uid) if builder != null and fire_uid >= 0 else {}
	if fp.is_empty():
		return -1
	var f: Vector3 = fp["pos"]
	var best := -1
	var bd := REACH
	for pc: Dictionary in builder.pieces:
		if StringName(pc["id"]) != POT_ID:
			continue
		var q: Vector3 = pc["pos"]
		var d := Vector2(q.x - f.x, q.z - f.z).length()
		if d <= bd and absf(q.y - f.y) < 3.0:
			bd = d
			best = int(pc["uid"])
	return best

func _pot_key(pc: Dictionary) -> String:
	return "%s:%d" % [str(pc.get("seg", builder.seg)), int(pc["uid"])]

## Eintopf im Topf (0..POT_CAP).
func content(pc: Dictionary) -> int:
	if pc.is_empty():
		return 0
	if pc.has("stew"):
		return int(pc["stew"])
	return int(_net_pots.get(_pot_key(pc), 0))

func set_content(pc: Dictionary, n: int) -> void:
	if pc.is_empty():
		return
	pc["stew"] = n
	if builder.net_active:
		_net_pots[_pot_key(pc)] = n

## Eigenes Abstellen eines Topfes: mitgetragener Inhalt kommt wieder hinein (bis POT_CAP).
func _on_placed(id: StringName, uid: int) -> void:
	if id != POT_ID or not builder.last_place_mine or inventory.count(CARRIED) <= 0:
		return
	var n := mini(POT_CAP, inventory.count(CARRIED))
	inventory.items[CARRIED] = inventory.count(CARRIED) - n
	set_content(builder.piece_by_uid(uid), n)

## Einen Eintopf aus dem Topf ins Gepaeck.
func take_stew(uid: int) -> String:
	var pc := builder.piece_by_uid(uid)
	var n := content(pc)
	if n <= 0:
		return _say("Der Topf ist leer")
	set_content(pc, n - 1)
	inventory.add(STEW, 1)
	return _say("Eintopf genommen (Topf %d/%d)" % [n - 1, POT_CAP])

## Topf aufnehmen: Modul weg (Gut "pot" zurueck wie beim Abriss), Inhalt reist im Gepaeck mit.
func pick_up(uid: int) -> String:
	var pc := builder.piece_by_uid(uid)
	if pc.is_empty():
		return ""
	var n := content(pc)
	set_content(pc, 0)
	if not builder.remove(uid):
		set_content(pc, n)
		return _say(builder.message if builder.message != "" else "Der Topf laesst sich nicht aufnehmen")
	if n > 0:
		inventory.add(CARRIED, n)
	_net_pots.erase(_pot_key(pc))
	return _say("Topf aufgenommen (%d Eintopf darin)" % n)

## Angebote am Topf fuer den Vermittler (E / Shift+E).
func offers() -> Array:
	if builder == null or player == null:
		return []
	var pp := player.global_position
	var out := []
	for pc: Dictionary in builder.pieces:
		if StringName(pc["id"]) != POT_ID:
			continue
		var q: Vector3 = pc["pos"]
		if Vector2(q.x - pp.x, q.z - pp.z).length() > POT_REACH or absf(q.y - pp.y) > 3.0:
			continue
		var uid := int(pc["uid"])
		var n := content(pc)
		var at := q + Vector3(0, 0.3, 0)
		if n > 0:
			out.append({"text": "Eintopf nehmen (%d/%d)" % [n, POT_CAP], "key": &"e", "pos": at, "reach": POT_REACH, "target": "pot%d" % uid, "act": func(): take_stew(uid)})
		out.append({"text": "Topf aufnehmen (%d/%d)" % [n, POT_CAP], "key": &"shift_e", "pos": at, "reach": POT_REACH, "target": "pot%d" % uid, "act": func(): pick_up(uid)})
	return out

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
