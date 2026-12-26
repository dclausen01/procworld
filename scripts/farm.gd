class_name Farm
extends Node

## T383: Korn -> Muehle -> Backofen -> Brot. Feld, Muehlen und Ofen sind Bau-Module; ihr Zustand steht am Modul ("grow" bzw. "in"/"out"/"work")
## und wandert mit in den Spielstand. Korn, Mehl, Brot und Saatgut sind Gueter im Gepaeck. Alles laeuft lokal.
##   Feld     E mit Saatgut saet; nach GROW_H Spielstunden reif (vorher mit 1 Torf geduengt FERT_X-mal so schnell, T555; im Winter kein Wachstum, keine Ernte); E erntet 3-5 Korn.
##   Muehle   E legt alles Korn ein und nimmt fertiges Mehl; je Korn MILL_S s, nur bei Wind (Windmuehle) bzw. fliessendem Wasser (Wassermuehle).
##   Schmelzofen (T418 Teil C) E legt je 3 Eisenerz + 1 Holz ein und nimmt Eisenbarren; je Barren SMELT_S s, hoechstens SMELT_CAP im Ofen (eingelegt + fertig); kein Feuer noetig (das Holz ist der Brennstoff).
##   Backofen E legt Mehl 2 + Wasser 1 je Schub ein und nimmt Brot; je Schub BAKE_S s, nur mit brennendem Feuer in FIRE_R m.
const KINDS := {&"field": &"field", &"windmill": &"wind", &"watermill": &"water", &"bakeoven": &"oven", &"smelter": &"smelt"}
const GROW_H := 48.0          ## 2 Spieltage
const FERT_X := 1.3           ## T555: mit 1 Torf geduengt waechst das Korn 30 % schneller (reif nach 37 statt 48 Spielstunden) ...
const FERT_GRAIN := 1         ## ... und gibt so viel Korn mehr
const YIELD_MIN := 3
const YIELD_MAX := 5
const MILL_S := 20.0
const BAKE_S := 30.0
const SMELT_S := 45.0
const SMELT_CAP := 5
const SMELT_ORE := 3
const EMBER_HEAT := 20   ## T551 (vorher 4): ein Glutstein heizt wie 20 Holz = 2 Torf; er ist selten und wird erst verheizt, wenn Torf und Holz nicht reichen
const PEAT_HEAT := 10   ## T551 (vorher 2): ein Torf heizt so viel wie 10 Holz (= 10 Barren); der Rest bleibt als "heat" im Ofen
const WIND_MIN := 0.45
const FIRE_R := 3.0
const REACH := 2.8
const WINTER := 3
const MAX_SLOPE_DEG := 20.0
const HILL_R := 40.0          ## Huegel: so viel hoeher als das Mittel im Umkreis HILL_R ...
const HILL_M := 3.0           ## ... mindestens
const RIVER_R := 4.0

signal notice(text: String)

## T380 liefert die Fluesse: Funktion (Vector3) -> Abstand zum naechsten fliessenden Wasser in m. Bis dahin leer = kein Fluss.
static var river_distance := Callable()

var hand: HandTool   ## T239: am Schmelzofen aufwerten (setzt die Welt)
var builder: Builder
var inventory: Inventory
var player: Node3D
var weather: Node
var tod: TimeOfDay
var message := ""
var _last_h := -1.0
var _acc := 0.0
var _crops := {}              ## uid -> {node, mat, stage}

func _init() -> void:
	name = "Farm"

static func river_at(p: Vector3) -> float:
	return float(river_distance.call(p)) if river_distance.is_valid() else INF

## Hoechster Gelaendepunkt unter der Feldflaeche (2 x 2 m): dort liegt das Feld auf, sonst verschwindet am Hang die obere Ecke im Boden.
static func field_height(p: Vector3, t: HeightField) -> float:
	var top := -INF
	for dx: float in [-1.0, 0.0, 1.0]:
		for dz: float in [-1.0, 0.0, 1.0]:
			top = maxf(top, t.plan_height_at(p.x + dx, p.z + dz))
	return top

## Warum darf das Modul nicht dorthin? "" = geht.
static func site_problem(site: StringName, p: Vector3, t: HeightField) -> String:
	if t == null:
		return ""
	match site:
		&"field":
			var dx := (t.plan_height_at(p.x + 1.0, p.z) - t.plan_height_at(p.x - 1.0, p.z)) * 0.5
			var dz := (t.plan_height_at(p.x, p.z + 1.0) - t.plan_height_at(p.x, p.z - 1.0)) * 0.5
			if rad_to_deg(atan(Vector2(dx, dz).length())) > MAX_SLOPE_DEG:
				return "Zu steil fuer ein Feld (max. 20 Grad)"
		&"hill":
			var sum := 0.0
			for k in 8:
				var q := Vector2.from_angle(TAU * k / 8.0) * HILL_R
				sum += maxf(t.plan_height_at(p.x + q.x, p.z + q.y), t.water_level)
			if t.plan_height_at(p.x, p.z) - sum / 8.0 < HILL_M:
				return "Windmuehle: freie Lage auf einem Huegel noetig"
		&"river":
			if river_at(p) > RIVER_R:
				return "Wassermuehle: Fluss in 4 m noetig"
	return ""

func _winter() -> bool:
	return tod != null and Seasons.index(Seasons.season_day(tod.total_hours())) == WINTER

## Warum arbeitet Muehle/Ofen gerade nicht? "" = arbeitet.
func stopped(pc: Dictionary) -> String:
	match KINDS.get(pc["id"], &""):
		&"wind":
			var w := float(weather.get("wind")) if weather != null else 0.0
			if w < WIND_MIN:
				return "Muehle steht - zu wenig Wind (%.2f < %.2f)" % [w, WIND_MIN]
		&"water":
			if river_at(pc["pos"]) > RIVER_R:
				return "Muehle steht - kein fliessendes Wasser"
			if _winter():
				return "Muehle steht - Frost, Wasser fliesst nicht"
		&"oven":
			if not has_fire(pc["pos"]):
				return "Backofen kalt - Feuer in 3 m noetig"
	return ""

func has_fire(p: Vector3) -> bool:
	for f: Dictionary in builder.pieces:
		if not (StringName(f["id"]) in Cooking.FIRE_IDS):
			continue
		var q: Vector3 = f["pos"]
		if Vector2(q.x - p.x, q.z - p.z).length() <= FIRE_R and absf(q.y - p.y) < 3.0 and Cooking.is_burning(f, builder, weather):
			return true
	return false

## `dt` Echtsekunden (Muehle, Ofen) und `hours` Spielstunden (Feld) weiterfuehren.
func advance(dt: float, hours: float) -> void:
	if builder == null:
		return
	var winter := _winter()
	for pc: Dictionary in builder.pieces:
		var kind: StringName = KINDS.get(pc["id"], &"")
		if kind == &"":
			continue
		if kind == &"field":
			var g := float(pc.get("grow", -1.0))
			if g >= 0.0 and g < GROW_H and not winter and hours > 0.0:
				pc["grow"] = minf(GROW_H, g + hours * (FERT_X if pc.get("fert", false) else 1.0))
			continue
		if int(pc.get("in", 0)) <= 0 or stopped(pc) != "":
			continue
		var each := SMELT_S if kind == &"smelt" else (BAKE_S if kind == &"oven" else MILL_S)
		var work := float(pc.get("work", 0.0)) + dt
		while work >= each - 0.0001 and int(pc.get("in", 0)) > 0:
			work -= each
			pc["in"] = int(pc["in"]) - 1
			pc["out"] = int(pc.get("out", 0)) + (2 if kind == &"oven" else 1)   # Schmelzofen: 1 Barren je Schub
		pc["work"] = maxf(work, 0.0) if int(pc["in"]) > 0 else 0.0

## T429: Solldrehzahl des Rads in Umdrehungen/s. Die Wassermuehle steht, wann immer sie nicht mahlen kann (kein Fluss, Frost).
func rotor_speed(pc: Dictionary) -> float:
	if KINDS.get(pc["id"], &"") == &"wind":
		return MillRotor.wind_speed(float(weather.get("wind")) if weather != null else 0.0)
	return MillRotor.WATER_SPEED if stopped(pc) == "" else 0.0

## Raeder jedes Bild weiterdrehen.
func spin(delta: float) -> void:
	for pc: Dictionary in builder.pieces:
		var kind: StringName = KINDS.get(pc["id"], &"")
		if kind != &"wind" and kind != &"water":
			continue
		var rotor := builder.rotor_of(int(pc["uid"]))
		if rotor != null:
			rotor.drive(rotor_speed(pc), delta)

func _process(delta: float) -> void:
	if builder == null or tod == null:
		return
	spin(delta)
	_acc += delta
	if _acc < 0.25:
		return
	var th := tod.total_hours()
	var dh := th - _last_h if _last_h >= 0.0 else 0.0
	_last_h = th
	advance(_acc, maxf(dh, 0.0))
	_acc = 0.0
	refresh_crops()

# ---------------------------------------------------------------- Bedienen

func _say(t: String) -> String:
	message = t
	notice.emit(t)
	return t

## Was zeigt der Hinweis an diesem Modul?
func hint(pc: Dictionary) -> String:
	var kind: StringName = KINDS.get(pc["id"], &"")
	if kind == &"field":
		var g := float(pc.get("grow", -1.0))
		if g < 0.0:
			var sow := "besaeen (1 Saatgut, du hast %d)" % inventory.count(&"seed")
			if pc.get("fert", false):
				return "Geduengtes Feld %s" % sow
			return "Feld duengen (1 Torf, du hast %d)" % inventory.count(&"peat") if inventory.count(&"peat") > 0 else "Feld %s" % sow
		if _winter():
			return "Im Winter waechst nichts - Ernte erst im Fruehling"
		if g < GROW_H:
			return "Korn waechst%s (%d %%)" % [" geduengt" if pc.get("fert", false) else "", int(100.0 * g / GROW_H)]
		return "Korn ernten"
	var what := "Schmelzofen" if kind == &"smelt" else ("Backofen" if kind == &"oven" else "Muehle")
	var thing := "Barren" if kind == &"smelt" else ("Brot" if kind == &"oven" else "Mehl")
	var t := "%s: %d %s fertig, %d wartet" % [what, int(pc.get("out", 0)), thing, int(pc.get("in", 0))]
	var why := stopped(pc)
	return t if why == "" else "%s\n%s" % [t, why]   # T544: zweite Zeile

## E an Feld, Muehle oder Ofen.
func use(uid: int) -> String:
	var pc := builder.piece_by_uid(uid)
	if pc.is_empty() or inventory == null:
		return ""
	var kind: StringName = KINDS.get(pc["id"], &"")
	if kind == &"field":
		var g := float(pc.get("grow", -1.0))
		if g < 0.0:
			# T555: erst duengen (1 Torf je Aussaat), das naechste E saet
			if not pc.get("fert", false) and inventory.count(&"peat") > 0:
				inventory.items[&"peat"] = inventory.count(&"peat") - 1
				pc["fert"] = true
				return _say("Feld geduengt: 30 % schneller reif, +1 Korn")
			if inventory.count(&"seed") <= 0 and pc.get("fert", false):
				return _say("Feld ist schon geduengt - jetzt fehlt Saatgut\n(faellt beim Ernten von Faser ab)")
			if inventory.count(&"seed") <= 0:
				return _say("Kein Saatgut - es faellt beim Ernten von Faser ab")
			inventory.items[&"seed"] = inventory.count(&"seed") - 1
			pc["grow"] = 0.0
			refresh_crops()
			return _say("Korn gesaet: reif in 1,5 Tagen (geduengt)" if pc.get("fert", false) else "Korn gesaet: reif in 2 Tagen")
		if _winter():
			return _say("Im Winter waechst nichts - Ernte erst im Fruehling")
		if g < GROW_H:
			return _say("Das Korn ist noch nicht reif (%d %%)" % int(100.0 * g / GROW_H))
		var n := randi_range(YIELD_MIN, YIELD_MAX) + (FERT_GRAIN if pc.get("fert", false) else 0)
		pc.erase("fert")
		inventory.add(&"grain", n)
		pc["grow"] = -1.0
		refresh_crops()
		return _say("+%d Korn" % n)
	var thing: StringName = &"barren" if kind == &"smelt" else (&"bread" if kind == &"oven" else &"flour")
	var parts: Array[String] = []
	var out := int(pc.get("out", 0))
	if out > 0:
		inventory.add(thing, out)
		pc["out"] = 0
		parts.append("+%d %s" % [out, GameUi.MAT_NAMES[thing]])
	if kind == &"smelt":
		var room := SMELT_CAP - int(pc.get("in", 0)) - int(pc.get("out", 0))
		var heat := int(pc.get("heat", 0))
		var sb := mini(mini(inventory.count(&"iron_ore") / SMELT_ORE, heat + PEAT_HEAT * inventory.count(&"peat") + inventory.count(&"wood") + EMBER_HEAT * inventory.count(&"ember_stone")), maxi(room, 0))
		if sb > 0:
			# T320: erst die Restwaerme, dann Torf, dann Holz
			var from_heat := mini(sb, heat)
			var peat := mini(ceili(float(sb - from_heat) / PEAT_HEAT), inventory.count(&"peat"))
			var from_peat := mini(sb - from_heat, PEAT_HEAT * peat)
			var wood := mini(sb - from_heat - from_peat, inventory.count(&"wood"))
			var stones := ceili(float(sb - from_heat - from_peat - wood) / EMBER_HEAT)
			var from_stone := mini(sb - from_heat - from_peat - wood, EMBER_HEAT * stones)
			# T551: heat_e = Anteil der Restwaerme aus Glutstein (Torfwaerme geht zuerst), damit beim Abbau Glutstein nicht als Torf zurueckkommt
			var heat_e := mini(int(pc.get("heat_e", heat if pc.has("ember_in") else 0)), heat)
			var from_e := maxi(0, from_heat - (heat - heat_e))
			pc["heat"] = heat - from_heat + PEAT_HEAT * peat - from_peat + EMBER_HEAT * stones - from_stone
			pc["heat_e"] = heat_e - from_e + EMBER_HEAT * stones - from_stone
			pc["ember_in"] = mini(int(pc.get("ember_in", 0)), int(pc.get("in", 0))) + from_e + from_stone
			inventory.items[&"ember_stone"] = inventory.count(&"ember_stone") - stones
			pc["wood_in"] = mini(int(pc.get("wood_in", pc.get("in", 0))), int(pc.get("in", 0))) + wood
			inventory.items[&"iron_ore"] = inventory.count(&"iron_ore") - SMELT_ORE * sb
			inventory.items[&"wood"] = inventory.count(&"wood") - wood
			inventory.items[&"peat"] = inventory.count(&"peat") - peat
			pc["in"] = int(pc.get("in", 0)) + sb
			var fuel: Array[String] = []
			if peat > 0:
				fuel.append("Torf %d" % peat)
			if stones > 0:
				fuel.append("Glutstein %d" % stones)
			if wood > 0 or fuel.is_empty():
				fuel.append("Holz %d" % wood)
			parts.append("eingelegt: Eisenerz %d, %s" % [SMELT_ORE * sb, ", ".join(fuel)])
		elif room <= 0:
			parts.append("Ofen voll (max. %d)" % SMELT_CAP)
	elif kind == &"oven":
		var batches := mini(inventory.count(&"flour") / 2, inventory.count(&"water"))
		if batches > 0:
			inventory.items[&"flour"] = inventory.count(&"flour") - 2 * batches
			inventory.items[&"water"] = inventory.count(&"water") - batches
			pc["in"] = int(pc.get("in", 0)) + batches
			parts.append("eingeschoben: Mehl %d, Wasser %d" % [2 * batches, batches])
	elif inventory.count(&"grain") > 0:
		var g2 := inventory.count(&"grain")
		inventory.items[&"grain"] = 0
		pc["in"] = int(pc.get("in", 0)) + g2
		parts.append("Korn %d eingefuellt" % g2)
	var why := stopped(pc)
	if why != "":
		parts.append(why)
	if parts.is_empty():
		if int(pc.get("in", 0)) > 0:
			return _say(hint(pc))
		if kind == &"smelt":
			return _say("Schmelzofen: 3 Eisenerz + 1 Holz\n1 Torf = %d Barren, 1 Glutstein = %d Barren" % [PEAT_HEAT, EMBER_HEAT])
		return _say("Backofen: 2 Mehl + 1 Wasser" if kind == &"oven" else "Muehle: Korn noetig")
	return _say(", ".join(parts))

func offers() -> Array:
	var out := []
	if player == null or builder == null or inventory == null:
		return out
	var pp := player.global_position
	for pc: Dictionary in builder.pieces:
		if not KINDS.has(pc["id"]):
			continue
		var q: Vector3 = pc["pos"]
		if Vector2(q.x - pp.x, q.z - pp.z).length() > REACH or absf(q.y - pp.y) > 2.5:
			continue
		var uid := int(pc["uid"])
		out.append({"text": hint(pc), "key": &"e", "pos": q + Vector3(0, 0.6, 0), "reach": REACH, "target": "farm%d" % uid, "act": func(): use(uid)})
		if KINDS[pc["id"]] == &"smelt" and hand != null and hand.upgrade_target() != &"":   # T239: Waffen aufwerten; E bleibt Einlegen/Entnehmen
			var h: HandTool = hand
			out.append({"text": h.upgrade_state(h.upgrade_target())["text"], "key": &"shift_e", "pos": q + Vector3(0, 0.6, 0), "reach": REACH,
				"target": "farm%d" % uid, "act": func(): h.upgrade(h.upgrade_target())})
	return out

## Modul abgebaut: Eingelegtes und Fertiges zurueck ins Gepaeck.
func on_taken(pc: Dictionary) -> void:
	var kind: StringName = KINDS.get(pc.get("id", &""), &"")
	if kind == &"" or inventory == null:
		return
	if kind == &"field":
		if pc.get("fert", false) and float(pc.get("grow", -1.0)) < 0.0:   # T555: noch nicht besaet, der Torf ist unverbraucht
			inventory.add(&"peat", 1)
		return
	var waiting := int(pc.get("in", 0))
	if kind == &"smelt":
		inventory.add(&"iron_ore", SMELT_ORE * waiting)
		var wood := mini(waiting, int(pc.get("wood_in", waiting)))   # T320: was mit Torf geheizt war, kommt als Torf zurueck
		inventory.add(&"wood", wood)
		# T551: Torf und Glutstein getrennt; nur ganze, noch nicht angebrochene Stuecke kommen zurueck
		var heat := int(pc.get("heat", 0))
		var heat_e := mini(int(pc.get("heat_e", heat if pc.has("ember_in") else 0)), heat)
		var ember := mini(waiting - wood, int(pc.get("ember_in", 0)))
		inventory.add(&"ember_stone", (ember + heat_e) / EMBER_HEAT)   # T334: was mit Glutstein geheizt war, kommt als Glutstein zurueck
		inventory.add(&"peat", (waiting - wood - ember + heat - heat_e) / PEAT_HEAT)
		inventory.add(&"barren", int(pc.get("out", 0)))
	elif kind == &"oven":
		inventory.add(&"flour", 2 * waiting)
		inventory.add(&"water", waiting)
		inventory.add(&"bread", int(pc.get("out", 0)))
	else:
		inventory.add(&"grain", waiting)
		inventory.add(&"flour", int(pc.get("out", 0)))

# ---------------------------------------------------------------- Halme auf dem Feld

## T406: Halme je besaetem Feld, sichtbar in drei Stufen. Die Deckung (Anteil der Beetflaeche, von oben gesehen) waechst mit dem Fortschritt:
## gesaet (share 0) ~15 % kleine gruene Spitzen, halbhoch (0,5) ~52 %, reif (1,0) ~90 % goldgelb. Halmhoehe 0,1 bis 0,8 m.
const CROP_N := 144           ## 12 x 12 Halme
const CROP_HALF := 0.9        ## halbes Innenmass der Einfassung (m)
const CROP_AREA := 3.03       ## von den Halmen ueberspannte Flaeche (1,74 m im Quadrat) in m2
const COVER_0 := 0.15
const COVER_1 := 1.00

## Anteil der Beetflaeche, den die Halme bei Fortschritt `share` (0..1) von oben decken.
static func cover_of(share: float) -> float:
	return COVER_0 + (COVER_1 - COVER_0) * pow(clampf(share, 0.0, 1.0), 1.3)   # Mitte der Reifung ~50 %, nicht 57

func refresh_crops() -> void:
	var seen := {}
	for pc: Dictionary in builder.pieces:
		if pc["id"] != &"field" or float(pc.get("grow", -1.0)) < 0.0:
			continue
		var uid := int(pc["uid"])
		seen[uid] = true
		var share := clampf(float(pc["grow"]) / GROW_H, 0.0, 1.0)
		if not _crops.has(uid):
			_crops[uid] = _make_crop()
		var c: Dictionary = _crops[uid]
		var node: Node3D = c["node"]
		node.position = (pc["pos"] as Vector3) + Vector3(0, BedLook.TOP, 0)
		var key := int(round(share * 200.0))
		if c.get("key", -1) != key:   # Halme neu setzen, nur wenn sich der Fortschritt um 0,5 % geaendert hat
			c["key"] = key
			_shape_crop(c["node"], share)
		(c["mat"] as StandardMaterial3D).albedo_color = Color(0.93, 0.76, 0.22) if share >= 1.0 else Color(0.30, 0.62, 0.18)
	for uid in _crops.keys():
		if not seen.has(uid):
			(_crops[uid]["node"] as Node).queue_free()
			_crops.erase(uid)

func _shape_crop(node: MultiMeshInstance3D, share: float) -> void:
	var w := sqrt(cover_of(share) * CROP_AREA / float(CROP_N))   # Kantenlaenge je Halm: Deckung = N * w^2 / Innenflaeche
	var base_h := 0.8 * (0.12 + 0.88 * share)
	var mm := node.multimesh
	var side := int(sqrt(float(CROP_N)))
	var span := 2.0 * (CROP_HALF - w * 0.5 - 0.03)   # Halme und Streuung bleiben innerhalb der Einfassung, die Raender der Flaeche sind immer bepflanzt
	for i in CROP_N:
		var jit := Vector3(0.03 * sin(i * 12.9), 0.0, 0.03 * cos(i * 7.7))
		var hh := base_h * (0.85 + 0.30 * absf(sin(i * 3.1)))
		var p := Vector3(-span * 0.5 + span * float(i % side) / float(side - 1), hh * 0.5, -span * 0.5 + span * float(i / side) / float(side - 1)) + jit
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(w, hh, w)), p))

func _make_crop() -> Dictionary:
	var mat := StandardMaterial3D.new()
	mat.roughness = 1.0
	var stalk := BoxMesh.new()
	stalk.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = stalk
	mm.instance_count = CROP_N
	var mi := MultiMeshInstance3D.new()
	mi.name = "Crop"
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)
	return {"node": mi, "mat": mat}
