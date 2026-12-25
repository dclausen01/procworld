class_name Livestock
extends Node3D

## T419: Tierzucht - Huhn, Ziege, Schaf. KEIN Schlachten: Zucht gibt Ei, Milch und Wolle (geschoren), kein Fleisch, kein Fell (Entscheidung Dennis, 12.12.2026).
## Wilde Tiere stehen aus dem Seed an heimischen Inseltypen (LivestockTable.at_isle), Raster CELL m, Wuerfel je Zelle. Mit Korn in der Hand (E) laeuft ein Tier bis
## FOLLOW_M m hinter dem Spieler her. Steht es ein paar Sekunden in einem GESCHLOSSENEN Gehege (Pens.region), gilt es als gezaehmt: ein Datensatz im Register
## (Art tame_animal, hub-autoritativ) haelt Art, Revier, Futter, Hunger und Ertrag; es bleibt hinter den Zaeunen (Pens.free_at) und wandert im Gehege.
## Ertrag: je Spieltag LivestockTable.ertrag.je_tag (Winter und Regen weniger), hoechstens `max` im Tier (dann stagniert es), E am Tier nimmt alles. Futter: 1 Korn je
## FUTTER_TAGE Spieltage aus dem Trog im selben Gehege; ohne Futter nach HUNGER_TAGE Spieltagen kein Ertrag mehr und das Tier wird sichtbar duenner (kein Tod).
## Die Zeit rechnet in Spielstunden aus dem Zeitstempel (`last`): auch lange Abwesenheit oder Zeitraffer holen alles nach (in 1-Stunden-Schritten).

signal notice(text: String)

const CELL := 60.0
const WINDOW_R := 160.0
const DESPAWN_R := 240.0
const P_CELL := 0.55
const MIN_ABOVE_WATER := 3.0
const MAX_SLOPE := 0.35
const STEP_SLOPE := 0.9
const WATER_MARGIN := 0.8
const WILD_HOME_R := 7.0
const TAME_HOME_R := 6.0
const REACH := 3.5
const TROUGH_REACH := 2.8
const STAND_OFF := 2.0
const TAME_PEN_S := 2.0
const TICK_H := 0.05               ## Ertrag/Futter hoechstens alle 0,05 Spielstunden (3 Spielminuten) fortschreiben
const WALK_DODGE := [0.0, 0.5236, -0.5236, 1.0472, -1.0472, 1.5708, -1.5708]

var terrain: HeightField
var builder: Builder
var player: Node3D
var objects: WorldObjects
var inventory: Inventory
var tod: TimeOfDay
var weather: Node
var seg := "0_0"
var isle: StringName = &"heimat"
var seed_value := 0
var hub_mode := false
var animals: Array[Dictionary] = []     ## {key, k, pos, yaw, home: Vector2, mode (&"wild"/&"follow"/&"tame"), follow_t, t, tgt, node, oid, pen_t, phase}
var escapes := 0                        ## Pruefstand: Schritte eines gezaehmten Tiers ueber eine Sperrzelle (soll 0 bleiben)
var _scan_t := 0.0
var _rng := RandomNumberGenerator.new()
var _mesh_cache := {}

func _init() -> void:
	name = "Livestock"

static func _h(seed_v: int, a: int, b: int, salt: int) -> float:
	var h := (seed_v * 2654435761) ^ (a * 73856093) ^ (b * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 15)) * 2246822519
	h = (h ^ (h >> 13)) * 3266489917
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0

func now_h() -> float:
	return tod.total_hours() if tod != null else 0.0

func _slope(x: float, z: float) -> float:
	var dx := terrain.plan_height_at(x + 1.0, z) - terrain.plan_height_at(x - 1.0, z)
	var dz := terrain.plan_height_at(x, z + 1.0) - terrain.plan_height_at(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5

func habitat(x: float, z: float) -> bool:
	var half := terrain.config.size_m * 0.5 - 8.0
	if absf(x) > half or absf(z) > half:
		return false
	return terrain.above_water_at(x, z) >= MIN_ABOVE_WATER and _slope(x, z) <= MAX_SLOPE

# ---------------------------------------------------------------- Verteilung

## Wilde Tiere einer Zelle (rein aus Seed und Zelle): [{key, k, pos, home}].
func cell_animals(cx: int, cz: int) -> Array:
	var out := []
	if _h(seed_value, cx, cz, 11) > P_CELL:
		return out
	var kinds := LivestockTable.at_isle(isle)
	if kinds.is_empty():
		return out
	var k: StringName = kinds[mini(int(_h(seed_value, cx, cz, 12) * kinds.size()), kinds.size() - 1)]
	var g: Array = LivestockTable.row(k)["gruppe"]
	var n: int = int(g[0]) + mini(int(_h(seed_value, cx, cz, 13) * (int(g[1]) - int(g[0]) + 1)), int(g[1]) - int(g[0]))
	var hx := (float(cx) + 0.2 + 0.6 * _h(seed_value, cx, cz, 14)) * CELL
	var hz := (float(cz) + 0.2 + 0.6 * _h(seed_value, cx, cz, 15)) * CELL
	if not habitat(hx, hz):
		return out
	for i in n:
		var a := TAU * (float(i) / float(n)) + _h(seed_value, cx, cz, 16)
		var x := hx + cos(a) * 1.6
		var z := hz + sin(a) * 1.6
		if not habitat(x, z):
			continue
		out.append({"key": "%d_%d_%d" % [cx, cz, i], "k": k, "pos": Vector3(x, terrain.plan_height_at(x, z), z), "home": Vector2(hx, hz)})
	return out

func _oid(key: String) -> StringName:
	return StringName("tame_animal:%s:lv_%s" % [seg, key])

func _has_animal(key: String) -> bool:
	for a in animals:
		if a["key"] == key:
			return true
	return false

## Tiere um `center` herum aufstellen, ferne wilde Tiere abbauen. Gezaehmte Tiere stehen immer da.
func refresh(center: Vector3) -> void:
	if terrain == null:
		return
	var c0 := Vector2i(floori((center.x - WINDOW_R) / CELL), floori((center.z - WINDOW_R) / CELL))
	var c1 := Vector2i(floori((center.x + WINDOW_R) / CELL), floori((center.z + WINDOW_R) / CELL))
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			for e: Dictionary in cell_animals(cx, cz):
				if _has_animal(e["key"]) or (objects != null and objects.objects.has(_oid(e["key"]))):
					continue
				_add(e["key"], e["k"], e["pos"], e["home"], &"wild", &"")
	for i in range(animals.size() - 1, -1, -1):
		var a: Dictionary = animals[i]
		if a["mode"] == &"wild" and Vector2(a["pos"].x - center.x, a["pos"].z - center.z).length() > DESPAWN_R:
			_free(i)

## Gezaehmte Tiere dieses Segments aus dem Register holen (nach Laden oder Segmentwechsel).
func load_tamed() -> void:
	if objects == null:
		return
	for o: Dictionary in objects.query(seg, &"tame_animal"):
		var st: Dictionary = o["state"]
		var key := str(st.get("key", ""))
		if key == "" or _has_animal(key):
			continue
		var p := Vector3(float(st["x"]), 0.0, float(st["z"]))
		p.y = terrain.height_at(p.x, p.z)
		_add(key, StringName(str(st["k"])), p, Vector2(float(st["home_x"]), float(st["home_z"])), &"tame", o["id"])

## T504: nach dem Auflegen eines Spielstands. Die wilden Tiere stehen dann schon; wer im Register gezaehmt ist, wird nicht doppelt gefuehrt:
## erst das wilde Tier derselben Kennung abbauen, dann das gezaehmte aufstellen.
func reload_tamed() -> void:
	if objects == null:
		return
	for i in range(animals.size() - 1, -1, -1):
		if animals[i]["mode"] != &"tame" and objects.objects.has(_oid(animals[i]["key"])):
			_free(i)
	load_tamed()

func _add(key: String, k: StringName, pos: Vector3, home: Vector2, mode: StringName, oid: StringName) -> void:
	var node := MeshInstance3D.new()
	node.mesh = _mesh(k)
	node.material_override = _material()
	node.name = "Tier_%s" % key
	add_child(node)
	var a := {"key": key, "k": k, "pos": pos, "yaw": _h(seed_value, hash(key) & 0xFFFF, 3, 5) * TAU, "home": home, "mode": mode, "follow_t": 0.0, "t": _rng.randf_range(0.5, 3.0),
		"tgt": Vector2(pos.x, pos.z), "node": node, "oid": oid, "pen_t": 0.0, "phase": 0.0, "walking": false}
	animals.append(a)
	_place(a)

func _free(i: int) -> void:
	var a: Dictionary = animals[i]
	(a["node"] as Node).queue_free()
	animals.remove_at(i)

func clear_all() -> void:
	for i in range(animals.size() - 1, -1, -1):
		_free(i)

# ---------------------------------------------------------------- Bewegung

func _step_ok(a: Dictionary, np: Vector3) -> bool:
	if builder != null and not Pens.free_at(builder, np.x, np.z):
		return false
	if terrain.above_water_at(np.x, np.z) < WATER_MARGIN:
		return false
	var op: Vector3 = a["pos"]
	var dxz := Vector2(np.x - op.x, np.z - op.z).length()
	return dxz < 0.0001 or absf(terrain.height_at(np.x, np.z) - op.y) / dxz <= STEP_SLOPE

## Ein Schritt Richtung `dir` (waagerecht) mit Ausweichwinkeln; false = versperrt.
func _walk(a: Dictionary, dir: Vector2, speed: float, dt: float) -> bool:
	if dir.length() < 0.0001:
		return false
	var d := dir.normalized()
	var op: Vector3 = a["pos"]
	for ang: float in WALK_DODGE:
		var dd := d.rotated(ang)
		var np := Vector3(op.x + dd.x * speed * dt, 0.0, op.z + dd.y * speed * dt)
		np.y = terrain.height_at(np.x, np.z)
		if _step_ok(a, np):
			if a["mode"] == &"tame" and builder != null and Pens.blocked(builder).has(Pens.cell_of(np.x, np.z)):
				escapes += 1
			a["pos"] = np
			a["yaw"] = lerp_angle(float(a["yaw"]), atan2(dd.x, dd.y), minf(1.0, 6.0 * dt))
			a["phase"] = float(a["phase"]) + 8.0 * dt
			return true
	return false

func _place(a: Dictionary) -> void:
	var n: MeshInstance3D = a["node"]
	var bob := 0.0
	if a["walking"]:
		bob = 0.03 * absf(sin(float(a["phase"])))
	n.position = (a["pos"] as Vector3) + Vector3(0, bob, 0)
	n.rotation.y = float(a["yaw"])
	var th := thin_of(a)
	n.scale = Vector3(lerpf(1.0, LivestockTable.MAGER, th), 1.0, lerpf(1.0, LivestockTable.MAGER, th))

## Magerkeit 0..1: ab 2 Spieltagen ohne Futter wird das Tier duenner, nach HUNGER_TAGE ganz.
func thin_of(a: Dictionary) -> float:
	if a["mode"] != &"tame" or objects == null:
		return 0.0
	var st: Dictionary = objects.get_obj(a["oid"]).get("state", {})
	var lo := (LivestockTable.HUNGER_TAGE - 2.0) * LivestockTable.SPIELTAG_H
	var hi := LivestockTable.HUNGER_TAGE * LivestockTable.SPIELTAG_H
	return clampf((float(st.get("starve_h", 0.0)) - lo) / (hi - lo), 0.0, 1.0)

func _tame_target(a: Dictionary) -> Vector2:
	var home: Vector2 = a["home"]
	var reg := Pens.region(builder, home.x, home.y) if builder != null else {"closed": false}
	if reg["closed"]:
		var keys: Array = (reg["cells"] as Dictionary).keys()
		for tries in 8:
			var c: Vector2i = keys[_rng.randi() % keys.size()]
			var m := Pens.center_of(c)
			if m.distance_to(home) <= 8.0 and Pens.free_at(builder, m.x, m.y):
				return m
		return home
	return home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, TAME_HOME_R)

func _advance_one(a: Dictionary, dt: float) -> void:
	var pp := Vector2(player.global_position.x, player.global_position.z) if player != null else Vector2(1e9, 1e9)
	var pos := Vector2((a["pos"] as Vector3).x, (a["pos"] as Vector3).z)
	a["walking"] = false
	if a["mode"] == &"follow":
		a["follow_t"] = float(a["follow_t"]) - dt
		var dist := pos.distance_to(pp)
		if float(a["follow_t"]) <= 0.0 or dist > LivestockTable.FOLLOW_M:
			a["mode"] = &"wild"   # verliert das Interesse (zu weit weg oder zu lange)
			a["follow_t"] = 0.0
			a["pen_t"] = 0.0
		elif dist > STAND_OFF:
			a["walking"] = _walk(a, pp - pos, float(LivestockTable.row(a["k"])["folgen"]), dt)
			a["t"] = 0.0
		a["pen_t"] = float(a["pen_t"]) + dt if _in_closed_pen(a) else 0.0
		if float(a["pen_t"]) >= TAME_PEN_S:
			tame(a)
		return
	a["t"] = float(a["t"]) - dt
	if a.get("go", false):
		var tgt: Vector2 = a["tgt"]
		if pos.distance_to(tgt) > 0.5 and float(a["t"]) > 0.0:
			a["walking"] = _walk(a, tgt - pos, float(LivestockTable.row(a["k"])["tempo"]), dt)
			if not a["walking"]:
				a["go"] = false
				a["t"] = _rng.randf_range(1.0, 3.0)
		else:
			a["go"] = false
			a["t"] = _rng.randf_range(2.0, 6.0)
	elif float(a["t"]) <= 0.0:
		a["go"] = true
		a["t"] = _rng.randf_range(4.0, 10.0)
		if a["mode"] == &"tame":
			a["tgt"] = _tame_target(a)
		else:
			var home: Vector2 = a["home"]
			a["tgt"] = home + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(0.0, WILD_HOME_R)

func _in_closed_pen(a: Dictionary) -> bool:
	if builder == null:
		return false
	var p: Vector3 = a["pos"]
	return bool(Pens.region(builder, p.x, p.z)["closed"])

## Ein Tier gilt als gezaehmt: Datensatz im Register (Revier = aktueller Ort, Gehege-Kennung).
func tame(a: Dictionary) -> void:
	if a["mode"] == &"tame":
		return
	var p: Vector3 = a["pos"]
	var reg := Pens.region(builder, p.x, p.z)
	var st := {"k": a["k"], "own": "", "x": p.x, "z": p.z, "home_x": p.x, "home_z": p.z, "pen": reg["id"], "last": now_h(), "born": now_h(), "key": a["key"]}
	if hub_mode:
		tame_requested.emit(a["key"], a["k"], p, str(reg["id"]))   # Teil C: der Hub legt den Datensatz an
		a["pen_t"] = -4.0
		return
	var id := objects.spawn(&"tame_animal", seg, p, st, "lv_%s" % a["key"])
	if id == &"":
		return
	a["oid"] = id
	a["mode"] = &"tame"
	a["home"] = Vector2(p.x, p.z)
	notice.emit("%s gezaehmt - es bleibt im Gehege" % LivestockTable.row(a["k"])["name"])

signal tame_requested(key: String, k: StringName, pos: Vector3, pen: String)

# ---------------------------------------------------------------- Ertrag und Futter

func tame_state(a: Dictionary) -> Dictionary:
	if objects == null or a["oid"] == &"":
		return {}
	return objects.get_obj(a["oid"]).get("state", {})

## Trog im Gehege des Tiers mit Korn: Bauteil oder {}.
func trough_for(a: Dictionary) -> Dictionary:
	if builder == null:
		return {}
	var p: Vector3 = a["pos"]
	var reg := Pens.region(builder, p.x, p.z)
	for pc: Dictionary in builder.pieces:
		if pc["id"] != &"trough" or int(pc.get("korn", 0)) <= 0:
			continue
		var q: Vector3 = pc["pos"]
		if reg["closed"]:
			if (reg["cells"] as Dictionary).has(Pens.cell_of(q.x, q.z)):
				return pc
		elif Vector2(q.x - p.x, q.z - p.z).length() <= 4.0:
			return pc
	return {}

## Fortschreibung eines gezaehmten Tiers bis `now` (Spielstunden): Futter, Hunger, Ertrag - in Schritten von 1 h, auch nach langer Abwesenheit.
func advance_state(a: Dictionary, now: float, rain: bool) -> void:
	var st: Dictionary = tame_state(a)
	if st.is_empty():
		return
	var row: Dictionary = LivestockTable.row(a["k"])
	var e: Dictionary = row["ertrag"]
	var last := float(st["last"])
	var dt := now - last
	if dt <= 0.0:
		if dt < 0.0:
			objects.set_state(a["oid"], {"last": now}, _who())   # Zeit zurueckgestellt: neu aufsetzen
		return
	var fed_h := float(st["fed_h"])
	var starve := float(st["starve_h"])
	var acc := float(st["acc"])
	var stock := int(st["stock"])
	var t := last
	var cap: int = int(e["max"])
	var steps := 0
	while t < now - 0.00001 and steps < 24 * 40:
		steps += 1
		var step := minf(1.0, now - t)
		if fed_h <= 0.0:
			var tr := trough_for(a)
			if not tr.is_empty():
				tr["korn"] = int(tr["korn"]) - 1
				fed_h = LivestockTable.FUTTER_TAGE * LivestockTable.SPIELTAG_H
		if fed_h > 0.0:
			fed_h = maxf(fed_h - step, 0.0)
			starve = 0.0
		else:
			starve += step
		if starve < LivestockTable.HUNGER_TAGE * LivestockTable.SPIELTAG_H and stock < cap:
			var f := LivestockTable.yield_factor(a["k"], Seasons.index(Seasons.season_day(t + step * 0.5)), rain and now - t < 2.0)
			acc += float(e["je_tag"]) / LivestockTable.SPIELTAG_H * f * step
			while acc >= 1.0 - 1e-6 and stock < cap:
				stock += 1
				acc -= 1.0
		if stock >= cap:
			acc = 0.0
		t += step
	objects.set_state(a["oid"], {"last": now, "fed_h": fed_h, "starve_h": starve, "acc": acc, "stock": stock}, _who())

func _who() -> StringName:
	return &"hub" if hub_mode else &"solo"

func _raining() -> bool:
	return weather != null and float(weather.get("rain")) >= 0.1

## E am Tier: alles Gesammelte nehmen (Ei, Milch, Wolle; das Schaf wird geschoren). Gibt die Meldung.
func collect(a: Dictionary) -> String:
	var st := tame_state(a)
	var n := int(st.get("stock", 0))
	var row: Dictionary = LivestockTable.row(a["k"])
	if hub_mode:
		collect_requested.emit(str(a["key"]))   # T419: der Hub gibt den Bestand genau einmal heraus (unser Wissen kann bis zu 15 s alt sein)
		return ""
	if n <= 0:
		var msg := "%s: noch nichts zu holen" % row["name"]
		notice.emit(msg)
		return msg
	var item: StringName = row["ertrag"]["item"]
	inventory.add(item, n)
	objects.set_state(a["oid"], {"stock": 0}, _who())
	var msg2 := "%s: +%d %s" % [row["name"], n, GameUi.MAT_NAMES.get(item, str(item))]
	notice.emit(msg2)
	return msg2

signal collect_requested(key: String)
signal sync_requested

## Korn aus der Hand an ein wildes Tier: es folgt (bis FOLLOW_M m, FOLLOW_S s).
func lure(a: Dictionary) -> String:
	if inventory.count(&"grain") <= 0:
		var m0 := "Kein Korn - %s laesst sich nicht anlocken" % LivestockTable.row(a["k"])["name"]
		notice.emit(m0)
		return m0
	inventory.items[&"grain"] = inventory.count(&"grain") - 1
	a["mode"] = &"follow"
	a["follow_t"] = LivestockTable.FOLLOW_S
	a["pen_t"] = 0.0
	var m := "%s folgt dir (bis %d m) - fuehre es in ein Gehege" % [LivestockTable.row(a["k"])["name"], int(LivestockTable.FOLLOW_M)]
	notice.emit(m)
	return m

## E am Trog: Korn einfuellen (hoechstens TROUGH_CAP).
func fill_trough(uid: int) -> String:
	var pc := builder.piece_by_uid(uid)
	if pc.is_empty():
		return ""
	var have := int(pc.get("korn", 0))
	var room := LivestockTable.TROUGH_CAP - have
	var n := mini(inventory.count(&"grain"), room)
	if n <= 0:
		var m := "Trog voll (%d/%d)" % [have, LivestockTable.TROUGH_CAP] if room <= 0 else "Kein Korn zum Fuellen"
		notice.emit(m)
		return m
	if hub_mode:
		feed_requested.emit(uid, n)
		return ""
	inventory.items[&"grain"] = inventory.count(&"grain") - n
	pc["korn"] = have + n
	var m2 := "Trog: %d/%d Korn" % [have + n, LivestockTable.TROUGH_CAP]
	notice.emit(m2)
	return m2

signal feed_requested(uid: int, n: int)

# ---------------------------------------------------------------- Angebote

func _status(a: Dictionary) -> String:
	var row: Dictionary = LivestockTable.row(a["k"])
	var st := tame_state(a)
	var n := int(st.get("stock", 0))
	var cap: int = int(row["ertrag"]["max"])
	var item: StringName = row["ertrag"]["item"]
	var iname: String = GameUi.MAT_NAMES.get(item, str(item))
	var base := "%s (%d/%d %s)" % [row["name"], n, cap, iname]
	if float(st.get("starve_h", 0.0)) >= LivestockTable.HUNGER_TAGE * LivestockTable.SPIELTAG_H:
		return base + " - hungrig, kein Ertrag: Korn in den Trog"
	if float(st.get("fed_h", 0.0)) <= 0.0:
		return base + " - kein Futter im Trog"
	return base

func offers() -> Array:
	var out := []
	if player == null or inventory == null:
		return out
	var pp := player.global_position
	for a in animals:
		var q: Vector3 = a["pos"]
		if Vector2(q.x - pp.x, q.z - pp.z).length() > REACH or absf(q.y - pp.y) > 2.5:
			continue
		var row: Dictionary = LivestockTable.row(a["k"])
		var key: String = a["key"]
		if a["mode"] == &"tame":
			var n := int(tame_state(a).get("stock", 0))
			var txt: String = ("%s (%d)" % [row["ertrag"]["verb"], n]) if n > 0 else _status(a)
			out.append({"text": "%s: %s" % [row["name"], txt] if n > 0 else txt, "key": &"e", "pos": q + Vector3(0, row["groesse"], 0), "reach": REACH, "target": "lv_%s" % key, "act": func(): collect(a)})
		else:
			var txt2 := "%s anlocken (Korn)" % row["name"] if inventory.count(&"grain") > 0 else "%s - mit Korn anlocken" % row["name"]
			if a["mode"] == &"follow":
				txt2 = "%s folgt dir" % row["name"]
			out.append({"text": txt2, "key": &"e", "pos": q + Vector3(0, row["groesse"], 0), "reach": REACH, "target": "lv_%s" % key, "act": func(): lure(a)})
	if builder != null:
		for pc: Dictionary in builder.pieces:
			if pc["id"] != &"trough":
				continue
			var tq: Vector3 = pc["pos"]
			if Vector2(tq.x - pp.x, tq.z - pp.z).length() > TROUGH_REACH or absf(tq.y - pp.y) > 2.5:
				continue
			var uid := int(pc["uid"])
			var have := int(pc.get("korn", 0))
			var tt := "Trog: %d/%d Korn" % [have, LivestockTable.TROUGH_CAP]
			if inventory.count(&"grain") > 0 and have < LivestockTable.TROUGH_CAP:
				tt += " - E fuellt"
			out.append({"text": tt, "key": &"e", "pos": tq + Vector3(0, 0.6, 0), "reach": TROUGH_REACH, "target": "trough%d" % uid, "act": func(): fill_trough(uid)})
	return out


# ---------------------------------------------------------------- Hub (Koop, T419)

var _sync_t := 15.0

func _entry_state(e: Dictionary) -> Dictionary:
	return {"k": StringName(str(e["k"])), "own": str(e.get("own", "")), "x": float(e["x"]), "z": float(e["z"]), "pen": str(e.get("pen", "")), "last": float(e["last"]), "born": float(e["born"]),
		"acc": float(e["acc"]), "stock": int(e["stock"]), "fed_h": float(e["fed_h"]), "starve_h": float(e["starve_h"]), "key": str(e["key"])}

## Ein Tier des Hubs uebernehmen: Datensatz im Register anlegen oder nachfuehren, Figur zeigen. Der Hub ist massgeblich (Ertrag, Futter, Hunger).
func _apply_entry(e: Dictionary) -> void:
	if objects == null or not e.has("key") or not LivestockTable.kinds().has(StringName(str(e.get("k", "")))):
		return
	var key := str(e["key"])
	var st := _entry_state(e)
	var id := StringName("tame_animal:%s:lv_%s" % [seg, key])
	if objects.get_obj(id).is_empty():
		st["home_x"] = st["x"]
		st["home_z"] = st["z"]
		objects.spawn(&"tame_animal", seg, Vector3(st["x"], 0.0, st["z"]), st, "lv_%s" % key)
	else:
		objects.set_state(id, st, &"hub")
	for a in animals:
		if a["key"] == key:
			if a["mode"] != &"tame":
				a["mode"] = &"tame"
				a["home"] = Vector2(st["x"], st["z"])
			a["oid"] = id
			return
	var p := Vector3(st["x"], 0.0, st["z"])
	p.y = terrain.height_at(p.x, p.z)
	_add(key, StringName(str(e["k"])), p, Vector2(p.x, p.z), &"tame", id)

func _apply_trough(tr: Dictionary) -> void:
	if builder == null:
		return
	for pc: Dictionary in builder.pieces:
		if pc["id"] == &"trough":
			pc["korn"] = int(tr.get(str(pc["uid"]), 0))

## Stand des Segments vom Hub (seg_state, welcome, lv_list): Tiere und Troege. Tiere, die der Hub nicht kennt, verschwinden aus dem Register.
func on_hub_list(animals_in: Array, trough: Dictionary) -> void:
	var keys := {}
	for e in animals_in:
		if e is Dictionary:
			keys[str(e.get("key", ""))] = true
			_apply_entry(e)
	for i in range(animals.size() - 1, -1, -1):
		var a: Dictionary = animals[i]
		if a["mode"] == &"tame" and not keys.has(a["key"]):
			if a["oid"] != &"":
				objects.remove(a["oid"], &"hub")
			_free(i)
	_apply_trough(trough)

func on_hub_tamed(d: Dictionary) -> void:
	if bool(d.get("ok", false)) and d.get("st") is Dictionary:
		_apply_entry(d["st"])
		for a in animals:
			if a["key"] == str(d.get("key", "")):
				notice.emit("%s gezaehmt - es bleibt im Gehege" % LivestockTable.row(a["k"])["name"])
		return
	for a in animals:
		if a["key"] == str(d.get("key", "")) and a["mode"] != &"tame":
			a["pen_t"] = -6.0   # abgelehnt (z. B. schon gezaehmt): nicht im Sekundentakt neu versuchen, Stand holen
	sync_requested.emit()

func on_hub_state(e: Dictionary) -> void:
	_apply_entry(e)

func on_hub_collected(d: Dictionary) -> void:
	if d.get("st") is Dictionary:
		_apply_entry(d["st"])
	var n := int(d.get("n", 0))
	if bool(d.get("ok", false)) and n > 0:
		var item := StringName(str(d.get("item", "")))
		inventory.add(item, n)
		notice.emit("+%d %s" % [n, GameUi.MAT_NAMES.get(item, str(item))])
	else:
		notice.emit(str(d.get("reason", "noch nichts zu holen")) if str(d.get("reason", "")) != "" else "noch nichts zu holen")

func on_hub_trough(d: Dictionary) -> void:
	var taken := int(d.get("taken", 0))
	if taken > 0:
		inventory.items[&"grain"] = maxi(inventory.count(&"grain") - taken, 0)
	var pc := builder.piece_by_uid(int(d.get("uid", -1))) if builder != null else {}
	if not pc.is_empty() and d.has("korn"):
		pc["korn"] = int(d["korn"])
	notice.emit("Trog: %d/%d Korn" % [int(d.get("korn", 0)), LivestockTable.TROUGH_CAP] if taken > 0 else str(d.get("reason", "Trog voll")))

func on_hub_trough_state(uid: int, korn: int) -> void:
	var pc := builder.piece_by_uid(uid) if builder != null else {}
	if not pc.is_empty():
		pc["korn"] = korn

# ---------------------------------------------------------------- Takt

func _process(delta: float) -> void:
	if terrain == null or player == null:
		return
	_scan_t -= delta
	if _scan_t <= 0.0:
		_scan_t = 2.0
		refresh(player.global_position)
	for a in animals:
		_advance_one(a, delta)
		_place(a)
	if hub_mode:
		_sync_t -= delta
		if _sync_t <= 0.0:
			_sync_t = 15.0
			sync_requested.emit()   # T419: Stand der Tiere vom Hub (er schreibt Futter, Hunger und Ertrag fort)
		return
	var now := now_h()
	var rain := _raining()
	for a in animals:
		if a["mode"] == &"tame" and now - float(tame_state(a).get("last", now)) >= TICK_H:
			advance_state(a, now, rain)

# ---------------------------------------------------------------- Aussehen

func _material() -> StandardMaterial3D:
	if _mesh_cache.has("mat"):
		return _mesh_cache["mat"]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mesh_cache["mat"] = m
	return m

func _mesh(k: StringName) -> ArrayMesh:
	if _mesh_cache.has(k):
		return _mesh_cache[k]
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var col: Color = LivestockTable.row(k)["farbe"]
	var boxes := []   # [Mitte, Groesse, Farbe]; Blickrichtung +Z
	match k:
		&"hen":
			boxes = [[Vector3(0, 0.22, 0), Vector3(0.26, 0.24, 0.38), col], [Vector3(0, 0.40, 0.2), Vector3(0.12, 0.16, 0.12), col], [Vector3(0, 0.38, 0.28), Vector3(0.05, 0.04, 0.07), Color(0.95, 0.62, 0.1)],
				[Vector3(0, 0.50, 0.2), Vector3(0.04, 0.06, 0.1), Color(0.8, 0.12, 0.1)], [Vector3(-0.06, 0.07, 0), Vector3(0.04, 0.14, 0.04), Color(0.95, 0.62, 0.1)], [Vector3(0.06, 0.07, 0), Vector3(0.04, 0.14, 0.04), Color(0.95, 0.62, 0.1)],
				[Vector3(0, 0.28, -0.24), Vector3(0.06, 0.2, 0.1), col.darkened(0.15)]]
		&"goat":
			boxes = [[Vector3(0, 0.55, 0), Vector3(0.38, 0.38, 0.8), col], [Vector3(0, 0.82, 0.48), Vector3(0.2, 0.26, 0.24), col.lightened(0.1)], [Vector3(-0.07, 1.0, 0.42), Vector3(0.04, 0.2, 0.04), Color(0.3, 0.25, 0.2)],
				[Vector3(0.07, 1.0, 0.42), Vector3(0.04, 0.2, 0.04), Color(0.3, 0.25, 0.2)], [Vector3(-0.13, 0.2, 0.3), Vector3(0.08, 0.4, 0.08), col.darkened(0.2)], [Vector3(0.13, 0.2, 0.3), Vector3(0.08, 0.4, 0.08), col.darkened(0.2)],
				[Vector3(-0.13, 0.2, -0.3), Vector3(0.08, 0.4, 0.08), col.darkened(0.2)], [Vector3(0.13, 0.2, -0.3), Vector3(0.08, 0.4, 0.08), col.darkened(0.2)]]
		_:   # sheep
			boxes = [[Vector3(0, 0.6, 0), Vector3(0.62, 0.55, 0.9), col], [Vector3(0, 0.72, 0.52), Vector3(0.22, 0.26, 0.26), Color(0.22, 0.2, 0.2)], [Vector3(-0.2, 0.18, 0.3), Vector3(0.09, 0.36, 0.09), Color(0.22, 0.2, 0.2)],
				[Vector3(0.2, 0.18, 0.3), Vector3(0.09, 0.36, 0.09), Color(0.22, 0.2, 0.2)], [Vector3(-0.2, 0.18, -0.3), Vector3(0.09, 0.36, 0.09), Color(0.22, 0.2, 0.2)], [Vector3(0.2, 0.18, -0.3), Vector3(0.09, 0.36, 0.09), Color(0.22, 0.2, 0.2)]]
	for b: Array in boxes:
		_add_box(v, n, c, ix, b[0], b[1], b[2])
	var mesh := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mesh_cache[k] = mesh
	return mesh

static func _add_box(v: PackedVector3Array, n: PackedVector3Array, c: PackedColorArray, ix: PackedInt32Array, ctr: Vector3, size: Vector3, col: Color) -> void:
	var h := size * 0.5
	var faces := [[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)], [Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)],
		[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)], [Vector3(0, -1, 0), Vector3(0, 0, -1), Vector3(1, 0, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)], [Vector3(0, 0, -1), Vector3(-1, 0, 0), Vector3(0, 1, 0)]]
	for f in faces:
		var nrm: Vector3 = f[0]
		var u: Vector3 = f[1]
		var w: Vector3 = f[2]
		var base := v.size()
		var cc := ctr + nrm * (h * nrm.abs()).length()
		for s in [[-1, -1], [1, -1], [1, 1], [-1, 1]]:
			v.append(cc + u * (h * u.abs()).length() * s[0] + w * (h * w.abs()).length() * s[1])
			n.append(nrm)
			c.append(col)
		ix.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
