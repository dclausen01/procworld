class_name Cooking
extends Node

## T352: Eintopf kochen nur am Feuer. Das Rezept (WaterSkin.RECIPES "stew") ist im Tab-Fenster nur frei, wenn ein Kamin hoechstens REACH (2,6 m,
## wie der Brunnen) entfernt steht; sonst steht dort "Kochen braucht einen Kamin". Kochen dauert COOK_S (8 s) mit Fortschritt ueber dem Feuer.
## Zutaten werden beim Start entnommen, der Eintopf am Ende ausgegeben. Abbruch (Zutaten zurueck, Meldung mit Grund): weiter als REACH weg,
## Schaden (Vitals.hit_taken), Feuer weg oder aus. Feuer aus = Kamin im Freien (kein Boden/Dach darueber, Builder.sheltered) bei Regen
## (Weather.rain >= WaterSkin.RAIN_MIN) - die bestehende Dach-Regel, keine neue. Jeder Spieler kocht lokal fuer sich (Inventar ist lokal):
## zwei Spieler am selben Kamin haben zwei unabhaengige Fortschritte.
## T373: der Topf ist ein getragenes Gut wie Boot und Drache (Tab - Gepaeck - Auslegen, Shift+E nimmt ihn auf). Fuellstaende getragener Toepfe
## stehen als Warteschlange in einer Zahl (QUEUE, Basis 4, niedrigste Stelle = naechster Topf), so reisen sie mit dem Inventar durch Spielstand und Hub.
## T372: der Topf haengt auf dem Feuer und zeigt Fuellstand, Kochen (Dampf, Blubbern, Ring) und den naechsten Schritt (PotView).
## T353: Feuer ist auch das Lagerfeuer (brennt bis zum Verloeschen, Regen loescht es nicht). Ohne Topf am Feuer (Modul "Topf" hoechstens REACH vom
## Feuer) kein Eintopf: "Kochen braucht einen Topf am Feuer".
## T541: Jeder fertige Eintopf (auch mit Kraeutern) geht direkt ins Gepaeck, der Topf ist nur noch Kochgeraet. Eintopf, der in alten Spielstaenden noch
## im Topf liegt (bis POT_CAP = 3), bleibt dort abholbar: E am Topf nimmt einen heraus, Shift+E nimmt den Topf auf (Gut "pot" zurueck, Inhalt in CARRIED); beim naechsten eigenen
## Abstellen kommt der Inhalt (bis POT_CAP) wieder hinein. Inhalt lokal beim Besitzer: Feld "stew" am eigenen Modul-Eintrag (allein im Spielstand),
## am Hub zusaetzlich _net_pots, falls der Hub-Stand die Eintraege neu laedt.

const FIRE_IDS: Array[StringName] = [&"fireplace", &"campfire"]
const POT_ID := &"pot"
const POT_CAP := 3
const CARRIED := &"pot_stew"   ## Altbestand vor T373: Summe des Eintopfs aller getragenen Toepfe
const QUEUE := &"pot_queue"    ## T373: Fuellstand je getragenem Topf (Basis 4)
const HINT_REACH := 4.0        ## T372: so nah steht man "davor"
const POT_REACH := 2.4         ## Angebot am Topf (E / Shift+E)
const REACH := 2.6
const COOK_S := 8.0
const STEW := &"stew"
const SMOKED := &"smoked_fish"   ## T553: Räucherfisch: braucht nur das brennende Feuer, keinen Topf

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
		builder.piece_taken.connect(_on_taken)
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
	return is_burning(pc, builder, weather)

static func is_burning(pc: Dictionary, b: Builder, w: Node) -> bool:
	if pc.is_empty():
		return false
	if Recipes.find(pc["id"]).has("burns"):
		return float(pc.get("burn", 1.0)) > 0.0
	var rain := float(w.get("rain")) if w != null else 0.0
	return not (rain >= WaterSkin.RAIN_MIN and not b.sheltered((pc["pos"] as Vector3) + Vector3(0, 0.1, 0)))

## Zustand fuer die Rezeptzeile im Tab-Fenster: {ok, reason}. Kalter Kamin bleibt waehlbar und meldet beim Start "Feuer ist aus".
func state(out: StringName = &"") -> Dictionary:
	if not active.is_empty():
		if active["out"] == SMOKED:
			return {"ok": false, "reason": "Es räuchert schon (%d s)" % ceili(float(active["left"]))}
		return {"ok": false, "reason": "Es kocht schon (%d s)" % ceili(float(active["left"]))}
	if out == SMOKED:   # T553: ohne Topf, aber das Feuer muss brennen
		var f := fire_near(player.global_position) if player != null else -1
		if f < 0:
			return {"ok": false, "reason": "Räuchern braucht ein Feuer (Kamin, Lagerfeuer)"}
		return {"ok": true, "reason": ""} if burning(builder.piece_by_uid(f)) else {"ok": false, "reason": "Feuer ist aus"}
	if player == null or fire_near(player.global_position) < 0:
		return {"ok": false, "reason": "Kochen braucht einen Kamin"}
	if pot_near(fire_near(player.global_position)) < 0:
		return {"ok": false, "reason": "Kochen braucht einen Topf am Feuer"}
	return {"ok": true, "reason": ""}

## Kochen beginnen (Zutaten des Rezepts werden hier entnommen). Zutaten prueft WaterSkin.craft_state vorher.
func start(cost: Dictionary, out: StringName = &"") -> String:   # T321: out = Kraeuter-Eintopf, leer = der normale
	var st := state(out)
	if not st["ok"]:
		return _say(st["reason"])
	var uid := fire_near(player.global_position)
	if not burning(builder.piece_by_uid(uid)):
		return _say("Feuer ist aus")
	var pot := -1 if out == SMOKED else pot_near(uid)
	for m: StringName in cost:
		if inventory.count(m) < int(cost[m]):
			return _say("Fehlt: %s" % GameUi.MAT_NAMES.get(m, str(m)))
	for m: StringName in cost:
		inventory.items[m] = inventory.count(m) - int(cost[m])
	active = {"fire": uid, "pot": pot, "left": COOK_S, "cost": cost.duplicate(), "out": out}
	_show_bar()
	return _say("%s %s (%d s)" % [dish_name(out), "räuchert" if out == SMOKED else "kocht", int(COOK_S)])

## T541: Name des Gerichts (leer = der normale Eintopf).
static func dish_name(out: StringName) -> String:
	if out == SMOKED:
		return "Räucherfisch"
	return "Eintopf" if out == &"" else WaterSkin.herb_stew_name(out)

## Abbruch: Zutaten zurueck, Meldung mit Grund.
func abort(reason: String) -> String:
	if active.is_empty():
		return ""
	var cost: Dictionary = active["cost"]
	var smoking: bool = active["out"] == SMOKED
	for m: StringName in cost:
		inventory.items[m] = inventory.count(m) + int(cost[m])
	active = {}
	_hide_bar()
	if smoking:
		return _say("Räuchern abgebrochen: %s - Fisch und Torf zurück" % reason)
	return _say("Kochen abgebrochen: %s - Zutaten zurueck" % reason)

func _process(delta: float) -> void:
	advance(delta)
	refresh_views()

## T372: alle Toepfe zeigen ihren Zustand.
func refresh_views() -> void:
	if builder == null or player == null:
		return
	var pp := player.global_position
	for pc: Dictionary in builder.pieces:
		if StringName(pc["id"]) != POT_ID:
			continue
		var uid := int(pc["uid"])
		var view := builder.pot_view(uid)
		if view == null:
			continue
		var cooking := not active.is_empty() and int(active["pot"]) == uid
		view.set_content(content(pc), cooking)
		view.set_ring(progress() if cooking else -1.0)
		var q: Vector3 = pc["pos"]
		var near := Vector2(q.x - pp.x, q.z - pp.z).length() <= HINT_REACH and absf(q.y - pp.y) < 3.0
		view.set_hint(pot_hint(pc) if near else "")

## T372: naechster Schritt am Topf ("" bei 1/3 und 2/3 mit brennendem Feuer: dort sagt "E - Eintopf nehmen" genug).
func pot_hint(pc: Dictionary) -> String:
	if not active.is_empty() and int(active["pot"]) == int(pc["uid"]):
		return "%s kocht (%d s)" % [dish_name(active.get("out", &"")), ceili(float(active["left"]))]
	var n := content(pc)
	if n >= POT_CAP:
		return "Noch %d Eintopf im Topf — E nimmt ihn heraus" % n   # Altbestand vor T541
	var f := fire_near(pc["pos"])
	if f < 0 or not burning(builder.piece_by_uid(f)):
		return "Feuer ist aus - Topf steht bereit"
	if n == 0:
		return "Topf leer - Zutaten: Wasser, Pilz, Honig\nKochen: Tab, Verarbeiten"
	return ""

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
	if pot.is_empty() and active["out"] != SMOKED:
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

signal cooked   ## T382: ein Eintopf ist fertig
signal meal_done(out: StringName)   ## T322: &"" = Eintopf, sonst der Kraeuter-Eintopf oder der Räucherfisch

func _finish() -> void:
	var out: StringName = active.get("out", &"")
	active = {}
	cooked.emit()
	meal_done.emit(out)
	_hide_bar()
	inventory.add(STEW if out == &"" else out, 1)
	_say("%s ist fertig - im Gepaeck" % dish_name(out))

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

# ------------------------------------------------------------------ T373: getragene Toepfe

## Altbestand (Summe) einmal auf die getragenen Toepfe verteilen.
func _migrate() -> void:
	var left := inventory.count(CARRIED)
	if left <= 0:
		return
	var q := 0
	var place := 1
	while left > 0:
		var n := mini(POT_CAP, left)
		q += n * place
		place *= 4
		left -= n
	inventory.items[QUEUE] = q
	inventory.items.erase(CARRIED)

## Fuellstand des Topfes, der als naechster ausgelegt wird.
func next_fill() -> int:
	_migrate()
	return inventory.count(QUEUE) % 4

## Fuellstaende aller getragenen Toepfe, naechster zuerst.
func carried_fills() -> Array:
	_migrate()
	var out := []
	var q := inventory.count(QUEUE)
	for i in inventory.count(POT_ID):
		out.append(q % 4)
		q /= 4
	return out

func luggage_text() -> String:
	var t := "Topf %d/%d" % [next_fill(), POT_CAP]
	var n := inventory.count(POT_ID)
	return t + " (%d im Gepaeck)" % n if n > 1 else t

## Tab - Gepaeck - Auslegen: der erste Topf kommt auf das Feuer in Reichweite. false mit Meldung (nichts verbraucht).
func place_carried() -> bool:
	if builder == null or player == null or inventory.count(POT_ID) <= 0:
		return false
	if builder.place(POT_ID, player.global_position, 0) < 0:
		_say(builder.message)
		return false
	return true

## Eigenes Abstellen eines Topfes: der Inhalt des ersten getragenen Topfes steht jetzt im Modul.
func _on_placed(id: StringName, uid: int) -> void:
	if id != POT_ID or not builder.last_place_mine:
		return
	var n := next_fill()
	inventory.items[QUEUE] = inventory.count(QUEUE) / 4
	if n > 0:
		set_content(builder.piece_by_uid(uid), n)
	refresh_views()
	_say("Topf steht auf dem Feuer (Shift+E nimmt ihn wieder auf)")   # am Hub erst mit dessen Bestaetigung

## Abgebaut und ins Gepaeck zurueck (Shift+E, im Baumodus Rechtsklick; am Hub erst mit dessen Bestaetigung): Inhalt hinten anstellen.
func _on_taken(pc: Dictionary) -> void:
	if StringName(pc["id"]) != POT_ID:
		return
	_migrate()
	var n := content(pc)
	var slot := maxi(0, inventory.count(POT_ID) - 1)
	if n > 0 and slot < 31:
		inventory.items[QUEUE] = inventory.count(QUEUE) + n * (1 << (2 * slot))
	_net_pots.erase(_pot_key(pc))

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
	if not builder.remove(uid):
		return _say(builder.message if builder.message != "" else "Der Topf laesst sich nicht aufnehmen")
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
	_bar.text = "%s  %s%s  %d s" % [dish_name(active.get("out", &"")), "■".repeat(k), "□".repeat(n - k), ceili(float(active["left"]))]
	_bar.global_position = fire_pos + Vector3(0, 2.3, 0.4)

func _hide_bar() -> void:
	if _bar != null:
		_bar.visible = false
