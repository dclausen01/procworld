class_name WaterSkin
extends Node

## T191: Wasser ist ein Material, kein Strafbalken (Dennis: KEIN Durst - kein Zaehler, keine Meldung, keine Tempobremse).
## Wasserschlauch im Gepaeck mit hoechstens CAP Einheiten (Material &"water", liegt im Inventar und damit im Spielstand). Fuellen mit E am See
## (Suesswasser, nicht das Meer; im Winter durch ein Loch im Eis), am Brunnen oder an der Zisterne (Bauteile aus T190, Rezept-ids in SOURCES):
## ein E fuellt bis CAP. Verarbeitet wird im Tab-Menue (Bereich "Verarbeiten"), ueberall, wie die Pfeile:
##   Gerben         Wolfsfell + 1 Wasser      -> 1 Leder
##   Eintopf        1 Wasser + 1 Pilz + 1 Honig -> 1 Eintopf (im Gepaeck "Essen": heilt 1 Herz ueber 20 s, Vitals.heal_over); T352: nur am Feuer, 8 s (Cooking)
##   Lehm anruehren 2 Wasser + 2 Stein         -> 1 Lehm
##   Flachs roesten 3 Faser + 1 Wasser         -> 2 Roestflachs (nicht der Pony-"Flachs" = Faser)
## Das Angebot am See ist "schwach" (Interact: verliert gegen jedes andere Angebot, z. B. Boot oder Ernten am Ufer).

signal notice(text: String)

const WATER := &"water"
const STEW := &"stew"
const CAP := 3
const SOURCES: Array[StringName] = [&"well", &"cistern"]   ## T190: Brunnen, Zisterne
const SOURCE_R := 2.6        ## Reichweite am Brunnen/an der Zisterne (waagerecht)
const LAKE_REACH := 6.0      ## so weit vor dem Spieler wird nach Seewasser gesucht (T370: 2,8 reichte an flachen Ufern nicht)
const LAKE_STEP := 0.4       ## Abstand der Suchpunkte
const SEA_REACH := 6.0       ## T370: so nah muss das Meer (und Land) fuer den Hinweis sein
const SEA_ABOVE := 3.0       ## ... und man hoechstens so weit ueber der Wasserlinie
const SEA_TEXT := "Meerwasser ist salzig - trinkbar: Seen und Brunnen"
const LAKE_MIN_DEPTH := 0.05
const POND_MIN_DEPTH := 0.10   ## T377: Tuempel auf Meereshoehe (nicht in der LakeMap) zaehlt erst ab dieser Tiefe als Wasserstelle (keine Pfuetze)
const SEA_TIGHT := 0.05        ## T377: Wasserzelle fuer die Verbindungssuche: Gelaende hoechstens so weit ueber dem Meeresspiegel
const SEA_OPEN_R := 250.0      ## T377: reicht zusammenhaengendes Wasser so weit von seinem Ausgangspunkt, gilt es als offenes Meer
const FRESH_ABOVE := 0.5       ## T377: Schnellpruefung: Wasserflaeche so weit ueber dem Meer ist sofort Binnengewaesser
const SEA_BAND := 0.35         ## ... zwischen SEA_BAND und FRESH_ABOVE ist es unklar: weder Angebot noch Meerwasser-Hinweis
const STEW_QUARTERS := 4     ## 1 Herz
const STEW_S := 20.0

## T321: Kraeuter-Eintoepfe (am Feuer mit Topf, Ergebnis ins Gepaeck): 1 Wasser oder Kokosnuss + 1 Pilz + 2 gleiche Kraeuter.
const HERB_STEWS := {&"stew_rosemary": [&"rosemary", 480.0, "ein Herz mehr, 8 min"], &"stew_sage": [&"sage", 360.0, "halber Kaelteschaden, 6 min"],
	&"stew_thyme": [&"thyme", 600.0, "Herzen erholen sich im Sitzen doppelt so schnell - 10 min"], &"stew_mugwort": [&"mugwort", 600.0, "doppelter Wasserschlauch, 10 min"]}

## Kosten des Kraeuter-Eintopfs: ohne Wasser tritt eine Kokosnuss an seine Stelle.
func herb_cost(id: StringName) -> Dictionary:
	var wet: StringName = COCONUT if inventory != null and inventory.count(WATER) < 1 and inventory.count(COCONUT) > 0 else WATER
	return {wet: 1, &"mushroom": 1, HERB_STEWS[id][0]: 2}

static func herb_stew_name(id: StringName) -> String:
	return "%s-Eintopf" % Herbs.NAMES[HERB_STEWS[id][0]]

## Wasserschlauch: mit Beifuss doppelt so viel.
func cap() -> int:
	return CAP * 2 if vitals != null and vitals.buff == &"mugwort" else CAP

func eat_herb_stew(id: StringName) -> String:
	if inventory == null or vitals == null or inventory.count(id) <= 0:
		return _say("Kein %s im Gepaeck" % herb_stew_name(id))
	var herb: StringName = HERB_STEWS[id][0]
	var old := vitals.buff
	inventory.items[id] = inventory.count(id) - 1
	vitals.set_buff(herb, HERB_STEWS[id][1])
	if satiety != null:
		satiety.meal(STEW)
	var tail := " - ersetzt %s" % Herbs.NAMES[old] if old != &"" and old != herb else ""
	return _say("%s: %s%s" % [herb_stew_name(id), HERB_STEWS[id][2], tail])

const RECIPES := [
	{"id": &"tan", "name": "Gerben", "cost": {&"wolf_pelt": 1, &"water": 1}, "out": {&"leather": 1}},
	{"id": &"stew", "name": "Eintopf", "cost": {&"water": 1, &"mushroom": 1, &"honey": 1}, "out": {&"stew": 1}},
	{"id": &"smoked_fish", "name": "Räucherfisch", "cost": {&"fish": 1, &"peat": 1}, "out": {&"smoked_fish": 1}},   # T553: am brennenden Feuer, 8 s, ohne Topf
	{"id": &"clay", "name": "Lehm anruehren", "cost": {&"water": 2, &"stone": 2}, "out": {&"clay": 1}},
	{"id": &"flax", "name": "Flachs roesten", "cost": {&"fiber": 3, &"water": 1}, "out": {&"retted_flax": 2}},
	{"id": &"gunpowder", "name": "Schiesspulver mischen", "cost": {&"sulfur": 1, &"coal": 1}, "out": {&"gunpowder": 1}},   # T353: nur Zuender (Lagerfeuer)
	{"id": &"pot", "name": "Topf formen", "cost": {&"clay": 2, &"stone": 1}, "out": {&"pot": 1}},   # T353/T373: aus dem Gepaeck aufs Feuer stellen
	{"id": &"rope", "name": "Tau drehen", "cost": {&"fiber": 2}, "out": {&"rope": 1}},   # T403: auch als Fund im Wrack
]

var player: Node3D
var terrain: HeightField
var builder: Builder
var inventory: Inventory
var vitals: Vitals
var mediated := false
var message := ""
var weather: Node   ## T210: Regen fuer die Zisterne (Weather.rain)
var cooking: Cooking   ## T352: Eintopf nur am Feuer (Kochzeit, Abbruch); null = alter Weg (sofort, ueberall), nur Pruefstaende

## T210: Zisterne fuellt Brunnen im Umkreis CISTERN_R nach: je CISTERN_EVERY s Regen (rain >= RAIN_MIN) +1 Vorrat ("stock" am Brunnen-Modul,
## im Spielstand), hoechstens WELL_CAP. Ein Brunnen zaehlt einmal, auch mit zwei Zisternen. Der Brunnen bleibt Wasserstelle wie bisher (Grundwasser);
## der Vorrat steht im Angebot am Brunnen.
const CISTERN_R := 8.0
const CISTERN_EVERY := 120.0
const WELL_CAP := 6
const RAIN_MIN := 0.1
var rain_t := 0.0   ## gesammelte Regenzeit seit dem letzten Nachfuellen

func _init() -> void:
	name = "WaterSkin"

func _process(delta: float) -> void:
	advance(delta)
	if player != null and player.is_inside_tree():
		tell_full()

## Zeit fortschreiben (Pruefstand: von Hand). Gibt die Zahl der Brunnen zurueck, die gerade nachgefuellt wurden.
func advance(dt: float) -> int:
	if weather == null or builder == null or float(weather.get("rain")) < RAIN_MIN:
		return 0
	rain_t += dt
	var n := 0
	while rain_t >= CISTERN_EVERY:
		rain_t -= CISTERN_EVERY
		n += refill_wells()
	return n

## Brunnen mit einer Zisterne im Umkreis CISTERN_R: Vorrat +1 (bis WELL_CAP). Gibt die Zahl der gefuellten Brunnen zurueck.
func refill_wells() -> int:
	var n := 0
	for w: Dictionary in builder.pieces:
		if w["id"] != &"well" or int(w.get("stock", 0)) >= WELL_CAP:
			continue
		var wp: Vector3 = w["pos"]
		for c: Dictionary in builder.pieces:
			if c["id"] == &"cistern" and Vector2(c["pos"].x - wp.x, c["pos"].z - wp.z).length() <= CISTERN_R and absf(c["pos"].y - wp.y) < 4.0:
				w["stock"] = int(w.get("stock", 0)) + 1
				n += 1
				break
	return n

static func well_stock(pc: Dictionary) -> int:
	return int(pc.get("stock", 0))

func water() -> int:
	return inventory.count(WATER) if inventory != null else 0

static func recipe(id: StringName) -> Dictionary:
	for r: Dictionary in RECIPES:
		if r["id"] == id:
			return r
	return {}

func _say(t: String) -> String:
	message = t
	notice.emit(t)
	return t

## Seewasser an (x, z): Seezelle (nicht Meer) mit Wasser ueber dem Grund. Gefroren zaehlt auch (Loch ins Eis).
func is_lake(x: float, z: float) -> bool:
	return terrain != null and terrain.lake_id_at(x, z) >= 0 and terrain.water_surface_at(x, z) > terrain.height_at(x, z) + LAKE_MIN_DEPTH

## T377: Trinkwasser an (x, z): Seewasser ODER ein Tuempel auf Meereshoehe, der keine Verbindung zum offenen Meer hat (eingeschlossene Mulde).
## Unterschieden wird nach der Verbindung, nicht nach der Hoehe; die Hoehe ist nur die Schnellpruefung (>= FRESH_ABOVE ueber dem Meer: sofort Binnenwasser).
func is_fresh(x: float, z: float) -> bool:
	if terrain == null:
		return false
	if is_lake(x, z):
		return true
	var surf := terrain.water_surface_at(x, z)
	var depth := surf - terrain.height_at(x, z)
	if depth < POND_MIN_DEPTH:
		return false
	var above := surf - terrain.water_level
	if above >= FRESH_ABOVE:
		return true
	if above > SEA_BAND:
		return false   # unklar: stumm
	return not is_open_sea(x, z)

var _sea_terrain: HeightField = null   ## Zwischenspeicher gilt fuer genau dieses Gelaende (Segmentwechsel: neues Objekt)
var _sea_cache := {}                   ## Gitterzelle -> true (offenes Meer) / false (eingeschlossen)

func reset_sea_cache() -> void:
	_sea_cache.clear()

## T377: Haengt das Wasser an (x, z) ueber Wasserzellen (Gelaende <= Meeresspiegel + SEA_TIGHT, 4er-Nachbarn) mit dem offenen Meer zusammen?
## Lokal: eine Flut-Fuellung vom Punkt aus, die den Kartenrand oder SEA_OPEN_R Abstand erreicht, gilt als offen; erschoepft sie sich vorher, ist es eine
## eingeschlossene Mulde. Tiefensuche (im offenen Meer nach ~70 Zellen fertig); Ergebnisse je Zelle gemerkt.
func is_open_sea(x: float, z: float) -> bool:
	if terrain == null:
		return false
	if terrain != _sea_terrain:
		_sea_terrain = terrain
		_sea_cache.clear()
	var cell := terrain.cell
	var n := terrain.config.resolution
	var half := terrain.config.size_m * 0.5
	var start := Vector2i(roundi(x / cell + n * 0.5), roundi(z / cell + n * 0.5))
	var key0 := start.y * n + start.x
	if _sea_cache.has(key0):
		return _sea_cache[key0]
	var lim := terrain.water_level + SEA_TIGHT
	var origin := Vector2((start.x - n * 0.5) * cell, (start.y - n * 0.5) * cell)
	var seen := {key0: true}
	var stack: Array[Vector2i] = [start]
	var open := false
	while not stack.is_empty():
		var c: Vector2i = stack.pop_back()
		var wx := (c.x - n * 0.5) * cell
		var wz := (c.y - n * 0.5) * cell
		if absf(wx) >= half - cell or absf(wz) >= half - cell or Vector2(wx, wz).distance_to(origin) >= SEA_OPEN_R:
			open = true
			break
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q := c + d
			var k := q.y * n + q.x
			if seen.has(k):
				continue
			seen[k] = true
			if _sea_cache.has(k):
				if _sea_cache[k]:
					open = true
					break
				continue   # bekannte eingeschlossene Mulde gehoert nicht zu diesem Wasser
			if terrain.height_at((q.x - n * 0.5) * cell, (q.y - n * 0.5) * cell) <= lim:
				stack.append(q)
		if open:
			break
	if open:
		_sea_cache[key0] = true   # nur der Ausgangspunkt (die Suche im offenen Meer ist billig)
	else:
		for k: int in seen:
			_sea_cache[k] = false      # ganze Mulde ist eingeschlossen
	return open

## Naechster Brunnen/Zisterne in Reichweite (uid, sonst -1).
func source_near(p: Vector3) -> int:
	if builder == null:
		return -1
	var best := -1
	var bd := SOURCE_R
	for pc: Dictionary in builder.pieces:
		if pc["id"] in SOURCES:
			var q: Vector3 = pc["pos"]
			var d := Vector2(q.x - p.x, q.z - p.z).length()
			if d <= bd and absf(q.y - p.y) < 3.0:
				bd = d
				best = int(pc["uid"])
	return best

## Seepunkt vor dem Spieler (Blickrichtung waagerecht, Faecher +-40 Grad, 1,2..LAKE_REACH m); Vector3.INF wenn keiner.
func lake_point() -> Vector3:
	if player == null or terrain == null:
		return Vector3.INF
	var pp := player.global_position
	var yaw := float(player.get("yaw"))
	var cam = player.get("camera")
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	if cam is Camera3D and (cam as Camera3D).is_inside_tree():
		var cf := -(cam as Camera3D).global_transform.basis.z
		if Vector2(cf.x, cf.z).length() > 0.05:
			fwd = Vector2(cf.x, cf.z).normalized()
	for deg: float in [0.0, 20.0, -20.0, 40.0, -40.0]:
		var dir := fwd.rotated(deg_to_rad(deg))
		var d := 1.2
		while d <= LAKE_REACH + 0.001:
			var x := pp.x + dir.x * d
			var z := pp.z + dir.y * d
			if is_fresh(x, z):
				return Vector3(x, terrain.water_surface_at(x, z), z)
			d += LAKE_STEP
	return Vector3.INF

func _busy() -> bool:
	return player == null or int(player.get("riding")) >= 0 or int(player.get("riding_pony")) >= 0 or bool(player.get("gliding"))

## T370: Hinweis ohne Taste an der Kueste ("" = keiner): knapp ueber dem Meer, Meerwasser UND Land in der Naehe (auf hoher See nichts).
func sea_hint() -> String:
	if _busy() or terrain == null:
		return ""
	var pp := player.global_position
	var above := pp.y - terrain.water_level
	if above > SEA_ABOVE or above < -2.0 or source_near(pp) >= 0 or lake_point() != Vector3.INF:
		return ""
	var sea := false
	var land := terrain.height_at(pp.x, pp.z) > terrain.water_level
	for k in 8:
		var dir := Vector2.from_angle(k * TAU / 8.0)
		for d: float in [1.5, 3.0, 4.5, SEA_REACH]:
			var x := pp.x + dir.x * d
			var z := pp.z + dir.y * d
			var h := terrain.height_at(x, z)
			if h > terrain.water_level:
				land = true
			elif h < terrain.water_level - LAKE_MIN_DEPTH and terrain.lake_id_at(x, z) < 0 and is_open_sea(x, z):   # T377: eingeschlossene Mulde ist kein Meer
				sea = true
	return SEA_TEXT if sea and land else ""

var _full_told := false   ## T370: "voll" nur einmal je Betreten der Reichweite

## Voller Schlauch an See, Brunnen oder Zisterne: einmal sagen, warum kein Angebot kommt.
func tell_full() -> void:
	var here := not _busy() and inventory != null and (source_near(player.global_position) >= 0 or lake_point() != Vector3.INF)
	if here and water() >= cap() and not _full_told:
		_say("Wasserschlauch voll (%d/%d)" % [cap(), cap()])
	_full_told = here and (_full_told or water() >= cap())

## T171: E-Angebote (nur, wenn der Schlauch nicht voll ist).
func offers() -> Array:
	if _busy() or inventory == null or water() >= cap():
		return []
	var uid := source_near(player.global_position)
	if uid >= 0:
		var pc := builder.piece_by_uid(uid)
		var nm: String = Recipes.find(pc["id"]).get("name", "Brunnen")
		var extra := " · Vorrat %d/%d" % [well_stock(pc), WELL_CAP] if pc["id"] == &"well" else ""   # T210
		return [{"text": "Wasser schoepfen am %s (%d/%d)%s" % [nm, water(), cap(), extra], "key": &"e", "pos": (pc["pos"] as Vector3) + Vector3(0, 0.6, 0), "reach": SOURCE_R + 0.4, "target": "water%d" % uid, "act": func(): fill(&"source")}]
	var lp := lake_point()
	if lp == Vector3.INF:
		return []
	var t := "Loch ins Eis hacken, Wasser schoepfen (%d/%d)" % [water(), cap()] if terrain.ice_at(lp.x, lp.z) > -INF else "Wasser schoepfen (%d/%d)" % [water(), cap()]
	return [{"text": t, "key": &"e", "pos": lp, "reach": LAKE_REACH + 0.3, "target": "lake", "weak": true, "act": func(): fill(&"lake")}]

## Fuellt den Schlauch bis cap(). `where`: &"lake" oder &"source" (der Ort wurde vom Angebot geprueft; ohne Angebot prueft fill selbst).
func fill(where: StringName = &"") -> String:
	if inventory == null:
		return ""
	if where == &"":
		if source_near(player.global_position) >= 0:
			where = &"source"
		elif lake_point() != Vector3.INF:
			where = &"lake"
		else:
			return _say("Hier gibt es kein Wasser (See, Brunnen oder Zisterne)")
	if water() >= cap():
		return _say("Der Wasserschlauch ist voll (%d/%d)" % [cap(), cap()])
	var got := cap() - water()
	inventory.items[WATER] = cap()
	_full_told = true   # T370: gerade selbst gefuellt - nicht gleich noch "voll" melden
	var lp := lake_point() if where == &"lake" else Vector3.INF
	if where == &"lake" and terrain != null and lp != Vector3.INF and terrain.ice_at(lp.x, lp.z) > -INF:
		return _say("Loch ins Eis gehackt: %d Wasser geschoepft (%d/%d)" % [got, cap(), cap()])
	return _say("%d Wasser geschoepft (%d/%d)" % [got, cap(), cap()])

## Zustand eines Rezepts: {ok, reason}.
func craft_state(id: StringName) -> Dictionary:
	var r: Dictionary = {"cost": herb_cost(id)} if HERB_STEWS.has(id) else recipe(id)
	if r.is_empty() or inventory == null:
		return {"ok": false, "reason": "?"}
	if id == SMOKED and cooking != null:   # T553
		var ss := cooking.state(SMOKED)
		if not ss["ok"]:
			return ss
	if (id == STEW or HERB_STEWS.has(id)) and cooking != null:   # T352: erst das Feuer (Hinweis statt stillem Ausblenden), dann die Zutaten
		var cs := cooking.state()
		if not cs["ok"]:
			return cs
	var miss := {}
	for m: StringName in r["cost"]:
		var need := int(r["cost"][m])
		if inventory.count(m) < need:
			miss[m] = need - inventory.count(m)
	if not miss.is_empty():
		return {"ok": false, "reason": "Fehlt: " + CraftHints.text(miss, inventory)}   # T369/T386: mit Herkunft
	return {"ok": true, "reason": ""}

func craft(id: StringName) -> String:
	var st := craft_state(id)
	if not st["ok"]:
		return _say(st["reason"])
	if HERB_STEWS.has(id):   # T321
		var cost := herb_cost(id)
		if cooking != null:
			return cooking.start(cost, id)
		for m: StringName in cost:
			inventory.items[m] = inventory.count(m) - int(cost[m])
		inventory.add(id, 1)
		return _say("%s gekocht" % herb_stew_name(id))
	var r := recipe(id)
	if id == STEW and cooking != null:   # T352: kochen dauert, Zutaten beim Start, Eintopf am Ende
		return cooking.start(r["cost"])
	if id == SMOKED and cooking != null:   # T553
		return cooking.start(r["cost"], SMOKED)
	for m: StringName in r["cost"]:
		inventory.items[m] = inventory.count(m) - int(r["cost"][m])
	var parts := []
	for m: StringName in r["out"]:
		inventory.add(m, int(r["out"][m]))
		parts.append("%d %s" % [int(r["out"][m]), GameUi.MAT_NAMES.get(m, str(m))])
	return _say("%s: %s" % [r["name"], ", ".join(parts)])

## Text fuer die Zeile im Bereich Verarbeiten: Kosten -> Ergebnis.
static func recipe_text(id: StringName) -> String:
	var r := recipe(id)
	var a := []
	for m: StringName in r["cost"]:
		a.append("%d %s" % [int(r["cost"][m]), GameUi.MAT_NAMES.get(m, str(m))])
	var b := []
	for m: StringName in r["out"]:
		b.append("%d %s" % [int(r["out"][m]), GameUi.MAT_NAMES.get(m, str(m))])
	return "%s -> %s" % [", ".join(a), ", ".join(b)]

const BREAD := &"bread"
const BREAD_QUARTERS := 1    ## T384: Brot heilt wenig, haelt aber doppelt so lange satt und wird geteilt
var satiety: Satiety         ## T384; null = Verhalten wie vor T384 (Pruefstaende)
signal bread_eaten           ## T384: die Welt meldet es dem Hub (geteilte Mahlzeit)

## T384: Bei vollen Herzen lohnt Essen nur, wenn man nicht mehr satt ist.
func _no_use() -> String:
	if vitals.quarters < vitals.max_quarters():
		return ""
	if satiety == null:
		return "Deine Herzen sind voll"
	return "Du bist noch satt" if satiety.full() else ""

## Eintopf essen: 1 Herz ueber 20 s (nicht sofort) und 10 min satt. Abgelehnt, solange ein Eintopf noch heilt.
func eat_stew() -> String:
	if inventory == null or inventory.count(STEW) <= 0:
		return _say("Kein Eintopf im Gepaeck")
	if vitals == null:
		return ""
	if vitals.heal_left > 0:
		return _say("Der Eintopf wirkt noch")
	var why := _no_use()
	if why != "":
		return _say(why)
	inventory.items[STEW] = inventory.count(STEW) - 1
	vitals.heal_over(STEW_QUARTERS, STEW_S, true)
	if satiety != null:
		satiety.meal(STEW)
	return _say("Eintopf gegessen: 1 Herz in 20 s")

## T553: Räucherfisch essen: sofort alle Herzen voll und 10 min satt (kuerzt eine laengere Mahlzeit nie). Geht auch, waehrend ein Eintopf noch
## heilt; bei vollen Herzen bleibt er im Gepaeck, auch wenn man nicht mehr satt ist.
const SMOKED := Cooking.SMOKED
func eat_smoked() -> String:
	if inventory == null or inventory.count(SMOKED) <= 0:
		return _say("Kein Räucherfisch im Gepaeck")
	if vitals == null:
		return ""
	if vitals.quarters >= vitals.max_quarters():
		return _say("Deine Herzen sind voll")
	inventory.items[SMOKED] = inventory.count(SMOKED) - 1
	vitals.quarters = vitals.max_quarters()
	vitals.changed.emit()
	if satiety != null:
		satiety.meal(SMOKED)
	return _say("Räucherfisch gegessen: alle Herzen voll, 10 min satt")

## T384: Brot essen: 1 Viertel ueber 20 s, 20 min satt - und wer im Koop daneben steht, wird mit satt.
func eat_bread() -> String:
	if inventory == null or inventory.count(BREAD) <= 0:
		return _say("Kein Brot im Gepaeck")
	if vitals == null or satiety == null:
		return ""
	if vitals.heal_left > 0:
		return _say("Die letzte Mahlzeit wirkt noch")
	var why := _no_use()
	if why != "":
		return _say(why)
	inventory.items[BREAD] = inventory.count(BREAD) - 1
	vitals.heal_over(BREAD_QUARTERS, STEW_S)
	satiety.meal(BREAD)
	bread_eaten.emit()
	return _say("Brot gegessen: 20 min satt")

## T384: Ein Mitspieler hat in der Naehe Brot gegessen.
func shared_bread(from: String) -> void:
	if vitals == null or satiety == null:
		return
	satiety.meal(BREAD)
	if vitals.heal_left == 0:
		vitals.heal_over(BREAD_QUARTERS, STEW_S)
	_say("%s teilt Brot mit dir: 20 min satt" % from)

## T403: Kraeuterbuendel essen: 1 Viertel sofort (Fund der Einsiedlerhuette, 3 Stueck). Bei vollen Herzen wird nichts verbraucht.
const HERBS := &"herbs"
func eat_herbs() -> String:
	if inventory == null or inventory.count(HERBS) <= 0:
		return _say("Kein Kraeuterbuendel im Gepaeck")
	if vitals == null or vitals.quarters >= vitals.max_quarters():
		return _say("Deine Herzen sind voll")
	inventory.items[HERBS] = inventory.count(HERBS) - 1
	vitals.quarters += 1
	vitals.changed.emit()
	return _say("Kraeuterbuendel gegessen: 1 Viertel Herz")

## T303: Kokosnuss essen: 1 Viertel sofort, die Schale gibt 2 Faser (Entscheid Dennis 05.12.2026). Auch bei vollen Herzen (Faser lohnt sich).
const COCONUT := &"coconut"
func eat_coconut() -> String:
	if inventory == null or inventory.count(COCONUT) <= 0:
		return _say("Keine Kokosnuss im Gepaeck")
	inventory.items[COCONUT] = inventory.count(COCONUT) - 1
	inventory.add(&"fiber", 2)
	if vitals != null and vitals.quarters < vitals.max_quarters():
		vitals.quarters += 1
		vitals.changed.emit()
	return _say("Kokosnuss gegessen: +1 Viertel Herz, +2 Faser")

func status_text() -> String:
	if vitals != null and vitals.heal_left > 0:
		return "%d im Gepaeck - wirkt noch (%d Viertel)%s" % [inventory.count(STEW), vitals.heal_left, ", Ausdauer bleibt" if vitals.stew_works() else ""]
	return "%d im Gepaeck - heilt 1 Herz in 20 s" % inventory.count(STEW)

func _unhandled_input(event: InputEvent) -> void:
	if mediated:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E and not event.shift_pressed:
		if offers().size() > 0:
			fill()
			get_viewport().set_input_as_handled()
