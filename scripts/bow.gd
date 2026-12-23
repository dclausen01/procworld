class_name Bow
extends Node3D

## T152: Bogen. Linke Maustaste halten spannt (DRAW_S bis zur vollen Spannung), Loslassen schiesst. Der Pfeil fliegt mit SPEED (voll gespannt) und faellt
## mit ARROW_G; ungespannt hat er die halbe Reichweite (Tempo * sqrt(0,5)). Schaden linear zur Spannung: 3 voll, 1,5 halb (mindestens 0,5).
## Treffer entscheidet der Schuetze (wie das Inventar): Kreatur -> lokal Creatures.hit, mit Hub `hit_request` (arrow_hit, der Hub fuehrt die Lebenspunkte);
## Pony -> Zutraulichkeit wie ein Hieb; Reh/Hase -> flieht (Wildtiere haben kein Leben: kein Tod, kein Loot). Im Koop sehen andere den Flug ueber `shot`
## (Startpunkt + Geschwindigkeit), ihre Pfeile pruefen keine Treffer. PICK_P der eigenen Pfeile bleiben am Einschlagort liegen (fester Seed),
## hoechstens MAX_LYING; aufgesammelt wird im Vorbeigehen (PICK_R).
const DRAW_S := 1.2
const SPEED := 35.0
const ARROW_G := 17.5            ## Fallbeschleunigung des Pfeils (m/s^2): damit liegt die Reichweite bei 15 Grad bei ~40 m (mit 9,81 waeren es ~64 m)
const DMG_FULL := 3.0
const MAX_LYING := 12
const PICK_P := 0.5
const PICK_R := 1.4
const MAX_FLIGHT_S := 6.0
const PER_CRAFT := 4
const CRAFT_COST := {&"wood": 2, &"fiber": 1}
## T241: Explosivpfeile (Munition, keine Werkzeugstufe). F schaltet um; Aufprall auf Kreatur, Boden oder Modul -> Explosion.
const EXPL_COST := {&"sulfur": 1, &"coal": 1, &"fiber": 2}
const EXPL_R := 3.0
const EXPL_DMG := 4
const FLASH_S := 0.25
const SMOKE_S := 2.0
const BANG_M := 25.0            ## so weit ist der Knall zu hoeren
const LAUNCH_FWD := 0.4          ## Startpunkt: so weit vor der Kamera
const HIT_R_CREATURE := 0.55
const HIT_R_ANIMAL := 0.45

signal shot(start: Vector3, vel: Vector3)                 ## eigener Schuss (an den Hub)
signal hit_request(i: int, damage: float)                 ## Treffer auf Kreatur i im Hub-Betrieb (arrow_hit)
signal notice(msg: String)
signal exploded(pos: Vector3, ids: Array)                 ## T241: eigene Explosion (an den Hub): Einschlag und die nicht durch Module gedeckten Kreaturen im Radius
signal landed(pos: Vector3, what: String, lying: bool)    ## Einschlag eines eigenen Pfeils (what: ground/creature/pony/animal)

var inventory: Inventory
var terrain: HeightField
var creatures: Creatures
var ponies: Ponies
var wildlife: Wildlife
var camera: Camera3D
var player: Node3D
var builder: Builder   ## T241: Explosivpfeile schlagen an Modulen auf
var explosive := false   ## T241: Pfeilart (F)
var pvp: Pvp   ## T477: trifft eigene Pfeile auch Mitspieler (nur wenn beide PvP an haben)
var fx: Array[Dictionary] = []   ## T241: laufende Effekte {node, light, t}

var drawing := false
var draw_t := 0.0
var flights: Array[Dictionary] = []   ## {pos, vel, t, own, dmg, node, start}
var lying: Array[Dictionary] = []     ## {pos, node}
var rng := RandomNumberGenerator.new()
var _bag: Array[bool] = []   ## je zwei Pfeile bleibt genau einer liegen; welcher, entscheidet der Seed (so sind es genau PICK_P = 50 %)
var shots := 0
var log: Array[Dictionary] = []       ## Einschlaege (Pruefstand): {what, i, dmg, pos, lying}

func _init() -> void:
	name = "Bow"
	rng.seed = 152

func set_seed(s: int) -> void:
	rng.seed = hash([s, 152])
	_bag.clear()

func _stays() -> bool:
	if _bag.is_empty():
		_bag = [true, false]
		if iron_tips:   # T325: 3 von 4 bleiben
			_bag = [true, true, true, false]
			var k := rng.randi_range(0, 3)
			_bag[3] = _bag[k]
			_bag[k] = false
		elif rng.randf() < 0.5:
			_bag.reverse()
	return _bag.pop_front()

# ---------------------------------------------------------------- Spannen und Schiessen

var draw_s := DRAW_S        ## T325: Echsengriff
var speed_full := SPEED     ## T325: Befiederung
var iron_tips := false      ## T325: Eisenspitzen
var frost := false          ## T325: Frostsehne
var feathers := false       ## T540: Befiederung (nur Aussehen; das Tempo steht in speed_full)

static func draw_frac_of(t: float, full_s: float = DRAW_S) -> float:
	return clampf(t / full_s, 0.0, 1.0)

func draw_frac() -> float:
	return draw_frac_of(draw_t, draw_s) if drawing else 0.0

const SPEED_MIN_SQ := 0.443     ## ungespannt: Tempo^2-Anteil, so dass die Reichweite auf ebenem Boden (Abschuss aus 1,6 m, 15 Grad) genau halb so gross ist

static func speed_of(frac: float, full: float = SPEED) -> float:
	return full * sqrt(lerpf(SPEED_MIN_SQ, 1.0, clampf(frac, 0.0, 1.0)))

var dmg_full := DMG_FULL   ## T239: Schaden beim vollen Zug je nach Stufe des Bogens (setzt HandTool.sync_levels)

static func damage_of(frac: float, full: float = DMG_FULL) -> float:
	return maxf(0.5, snappedf(full * clampf(frac, 0.0, 1.0), 0.5))

## Inventarname der eingestellten Pfeilart.
func ammo() -> StringName:
	return &"explosive_arrow" if explosive else &"arrow"

func arrows() -> int:
	if inventory == null:
		return 0
	if explosive and inventory.count(&"explosive_arrow") <= 0:
		explosive = false   # T241: aufgebraucht -> zurueck auf Normal
	return inventory.count(ammo())

## T241: Pfeilart umschalten; ohne Explosivpfeile bleibt es bei Normal.
func toggle_ammo() -> void:
	if explosive:
		explosive = false
	elif inventory != null and inventory.count(&"explosive_arrow") > 0:
		explosive = true
	else:
		notice.emit("Keine Explosivpfeile")
		return
	notice.emit("Pfeile: %s" % ammo_label())

func ammo_label() -> String:
	arrows()   # faellt bei 0 zurueck
	return "Explosiv (%d)" % inventory.count(&"explosive_arrow") if explosive else "Normal"

## Spannen beginnen. Ohne Pfeile: Meldung, kein Spannen.
func press() -> bool:
	if arrows() <= 0:
		notice.emit("Keine Pfeile")
		return false
	drawing = true
	draw_t = 0.0
	return true

func cancel() -> void:
	drawing = false
	draw_t = 0.0

## Loslassen: schiesst aus der Kamera in Blickrichtung mit der erreichten Spannung.
func release() -> bool:
	if not drawing:
		return false
	var frac := draw_frac()
	cancel()
	if camera == null:
		return false
	var dir := -camera.global_transform.basis.z
	return fire(camera.global_position + dir * LAUNCH_FWD, dir, frac)

## Schuss aus `origin` in Richtung `dir` mit Spannung `frac` (0..1). Zieht einen Pfeil ab; ohne Pfeil: false und Meldung.
func fire(origin: Vector3, dir: Vector3, frac: float) -> bool:
	if arrows() <= 0:
		notice.emit("Keine Pfeile")
		return false
	var left := arrows()
	var boom := explosive
	inventory.items[ammo()] = left - 1
	arrows()   # der letzte Explosivpfeil stellt zurueck
	var vel := dir.normalized() * speed_of(frac, speed_full)
	flights.append({"pos": origin, "start": origin, "vel": vel, "t": 0.0, "own": true, "boom": boom, "dmg": damage_of(frac, dmg_full), "node": _arrow_node(feathers, iron_tips)})
	shots += 1
	shot.emit(origin, vel)
	return true

## Flug eines fremden Pfeils (vom Hub): nur Anzeige, keine Treffer, bleibt nicht liegen.
func spawn_remote(start: Vector3, vel: Vector3) -> void:
	flights.append({"pos": start, "start": start, "vel": vel, "t": 0.0, "own": false, "dmg": 0.0, "node": _arrow_node()})

## Stellt PER_CRAFT Pfeile her (CRAFT_COST). Nur mit Bogen im Besitz. {ok, reason}.
static func craft_state(inv: Inventory, has_bow: bool) -> Dictionary:
	if not has_bow:
		return {"ok": false, "reason": "Erst einen Bogen herstellen"}
	var miss := []
	for m: StringName in CRAFT_COST:
		if inv.count(m) < CRAFT_COST[m]:
			miss.append("%s %d" % [GameUi.MAT_NAMES[m], CRAFT_COST[m] - inv.count(m)])
	if not miss.is_empty():
		return {"ok": false, "reason": "Fehlt: " + ", ".join(miss)}
	return {"ok": true, "reason": ""}

static func craft_arrows(inv: Inventory, has_bow: bool) -> bool:
	if not craft_state(inv, has_bow)["ok"]:
		return false
	for m: StringName in CRAFT_COST:
		inv.items[m] = inv.count(m) - CRAFT_COST[m]
	inv.add(&"arrow", PER_CRAFT)
	return true

# ---------------------------------------------------------------- Flug

func advance(dt: float) -> void:
	if drawing:
		draw_t += dt
	var keep: Array[Dictionary] = []
	for f in flights:
		if _step(f, dt):
			keep.append(f)
		elif f["node"] != null:
			(f["node"] as Node3D).queue_free()
	flights = keep
	_fx_step(dt)
	_pickup()

## Ein Flugschritt (in Teilschritten <= 1/60 s). false = Pfeil ist angekommen.
func _step(f: Dictionary, dt: float) -> bool:
	var left := dt
	while left > 1e-6:
		var h := minf(left, 1.0 / 60.0)
		left -= h
		var p0: Vector3 = f["pos"]
		var v: Vector3 = f["vel"]
		v.y -= ARROW_G * h
		var p1 := p0 + v * h
		f["vel"] = v
		f["t"] += h
		var hit := _hit_test(p0, p1, int(f.get("skip", -1)))
		var boom: bool = f.get("boom", false)
		if pvp != null and f["own"]:
			var ph := pvp.arrow_test(p0, p1, f["start"])
			if not ph.is_empty() and (hit.is_empty() or p0.distance_to(ph["pos"]) < p0.distance_to(hit["pos"])):
				hit = {"what": "player", "i": ph["id"], "pos": ph["pos"]}
		if boom:
			var wall := _module_hit(p0, hit["pos"] if not hit.is_empty() else p1)
			if not wall.is_empty():
				_explode(wall["pos"])   # vor der Wand
				return false
			if not hit.is_empty():
				_explode(hit["pos"])
				return false
		if not hit.is_empty():
			if f["own"]:
				if hit["what"] == "creature" and not creatures.hub_mode and creatures.arrow_hit(hit["i"], f["dmg"], f["start"]) == &"dodged":
					f["skip"] = hit["i"]   # T161: ausgewichen, der Pfeil fliegt weiter (hoechstens ein Ausweichen je Pfeil: dieselbe Kreatur trifft er nicht mehr)
					log.append({"what": "dodged", "i": hit["i"], "dmg": 0.0, "pos": hit["pos"], "lying": false})
					f["pos"] = p1
					continue
				if frost and hit["what"] == "creature" and not creatures.hub_mode:
					creatures.list[hit["i"]]["slow"] = Veredelung.SLOW_S   # T325: Frostsehne
				_impact(f, hit)
			return false   # fremder Pfeil: bleibt zur Anzeige am Koerper stecken, ohne Wirkung (den Treffer meldet der Schuetze)
		if terrain != null and p1.y <= terrain.height_at(p1.x, p1.z):
			var g := Vector3(p1.x, terrain.height_at(p1.x, p1.z), p1.z)
			if boom:
				_explode(g)
			elif f["own"]:
				_impact(f, {"what": "ground", "pos": g, "i": -1})
			return false
		f["pos"] = p1
		if f["t"] > MAX_FLIGHT_S:
			return false
	_place(f["node"], f["pos"], f["vel"])
	return true

# ---------------------------------------------------------------- T241: Explosion

## Erster Modulpunkt auf der Strecke p0 -> p1: {pos = letzter freier Punkt} oder {}.
func _module_hit(p0: Vector3, p1: Vector3) -> Dictionary:
	if builder == null:
		return {}
	var steps := maxi(ceili(p0.distance_to(p1) / 0.05), 1)
	var prev := p0
	for k in range(1, steps + 1):
		var q := p0.lerp(p1, float(k) / steps)
		if builder._piece_at_point(q) >= 0:
			return {"pos": prev}
		prev = q
	return {}

## Koerperhoehe einer Kreatur fuer die Treffer (Mitte der unteren/oberen Kugel haengt daran) und Trefferradius.
static func body_of(cr: Dictionary) -> Vector2:
	match Creatures.kind_of(cr):
		&"runner", &"wolf", &"frostwolf", &"alpha", &"ember":
			return Vector2(0.5, HIT_R_CREATURE)
		&"crab", &"lizard":
			return Vector2(0.3, HIT_R_CREATURE)
		&"eagle":
			return Vector2(0.25, 0.6)   # T333: Spannweite
		&"guard":
			return Vector2(1.2, HIT_R_CREATURE * 1.4)
		&"giant":
			return Vector2(2.2, HIT_R_CREATURE * 2.2)
		&"dragon":
			return Vector2(1.6, Dragon.BODY)   # T335
	return Vector2(0.9, HIT_R_CREATURE)

## Kreaturen im Explosionsradius (Abstand zur Koerperachse), die kein Modul deckt.
func blast_targets(pos: Vector3) -> Array:
	var out := []
	if creatures == null:
		return out
	for i in creatures.list.size():
		var cr: Dictionary = creatures.list[i]
		if cr["state"] == &"dead" or cr["state"] == &"hidden":
			continue
		var foot: Vector3 = cr["pos"]
		var near := Vector3(foot.x, clampf(pos.y, foot.y, foot.y + body_of(cr).x * 1.4), foot.z)
		if near.distance_to(pos) <= EXPL_R and not creatures.walled(cr, pos):
			out.append(i)
	return out

## Eigene Explosion: Schaden nur an Kreaturen (nie am Schuetzen oder an Mitspielern), alle Getroffenen sind gereizt und suchen an der Einschlagstelle.
func _explode(pos: Vector3) -> void:
	var ids := blast_targets(pos)
	if creatures != null and not creatures.hub_mode:
		for i: int in ids:
			if not creatures.hit(i, EXPL_DMG, pos, false, false):
				creatures.provoke(i, pos)
	if wildlife != null:
		for i in wildlife.animals.size():
			if (wildlife.animals[i]["pos"] as Vector3).distance_to(pos) <= EXPL_R * 3.0:
				wildlife.scare(i, pos)
	log.append({"what": "blast", "i": -1, "dmg": float(EXPL_DMG), "pos": pos, "lying": false, "ids": ids})
	show_blast(pos)
	exploded.emit(pos, ids)

## Blitz 0,25 s, Rauchwolke 2 s, Knall bis 25 m (auch fuer Explosionen der Mitspieler).
func show_blast(pos: Vector3) -> void:
	var node := Node3D.new()
	node.name = "Blast"
	add_child(node)
	node.position = pos
	var light := OmniLight3D.new()
	light.omni_range = 9.0
	light.light_color = Color(1.0, 0.72, 0.35)
	light.light_energy = 6.0
	light.position = Vector3(0, 0.6, 0)
	node.add_child(light)
	var ball := MeshInstance3D.new()
	ball.name = "Flash"
	var sm := SphereMesh.new()
	sm.radius = 0.9
	sm.height = 1.8
	sm.radial_segments = 10
	sm.rings = 5
	ball.mesh = sm
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.albedo_color = Color(1.0, 0.78, 0.30)
	ball.material_override = fm
	ball.position = Vector3(0, 0.6, 0)
	node.add_child(ball)
	var sr := RandomNumberGenerator.new()
	sr.seed = hash([pos.snapped(Vector3.ONE * 0.1), 241])
	var smoke := StandardMaterial3D.new()
	smoke.albedo_color = Color(0.30, 0.29, 0.28, 0.75)
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	var puffs := Node3D.new()
	puffs.name = "Smoke"
	node.add_child(puffs)
	for k in 9:
		var p := MeshInstance3D.new()
		p.mesh = sm
		p.material_override = smoke
		p.scale = Vector3.ONE * sr.randf_range(0.45, 0.8)
		p.position = Vector3(sr.randf_range(-1.1, 1.1), sr.randf_range(0.2, 1.4), sr.randf_range(-1.1, 1.1))
		puffs.add_child(p)
	if DisplayServer.get_name() != "headless":
		var a := AudioStreamPlayer3D.new()
		a.stream = _bang()
		a.max_distance = BANG_M
		a.unit_size = 8.0
		node.add_child(a)
		a.play()
	fx.append({"node": node, "light": light, "ball": ball, "smoke": puffs, "mat": smoke, "t": 0.0})

func _fx_step(dt: float) -> void:
	var keep: Array[Dictionary] = []
	for e in fx:
		e["t"] += dt
		var t: float = e["t"]
		(e["light"] as OmniLight3D).visible = t < FLASH_S
		(e["ball"] as Node3D).visible = t < FLASH_S
		(e["smoke"] as Node3D).position.y = t * 0.5
		(e["smoke"] as Node3D).scale = Vector3.ONE * (1.0 + t * 0.35)
		(e["mat"] as StandardMaterial3D).albedo_color.a = 0.75 * clampf((SMOKE_S - t) / 0.8, 0.0, 1.0)
		if t >= SMOKE_S:
			(e["node"] as Node).queue_free()
		else:
			keep.append(e)
	fx = keep

static var _bang_stream: AudioStreamWAV

## Knall: abklingendes Rauschen, 0,6 s.
static func _bang() -> AudioStreamWAV:
	if _bang_stream == null:
		var rate := 22050
		var data := PackedByteArray()
		var r := RandomNumberGenerator.new()
		r.seed = 241
		var low := 0.0
		for k in int(rate * 0.6):
			low = lerpf(low, r.randf_range(-1.0, 1.0), 0.18)
			var v := int(clampf(low * 2.4 * exp(-float(k) / (rate * 0.12)), -1.0, 1.0) * 32000.0)
			data.append(v & 0xff)
			data.append((v >> 8) & 0xff)
		_bang_stream = AudioStreamWAV.new()
		_bang_stream.format = AudioStreamWAV.FORMAT_16_BITS
		_bang_stream.mix_rate = rate
		_bang_stream.data = data
	return _bang_stream

## Zustand der Herstellung: nur mit Bogen und Werkbank in der Naehe. {ok, reason}.
static func explosive_state(inv: Inventory, has_bow: bool, near_bench: bool) -> Dictionary:
	if not has_bow:
		return {"ok": false, "reason": "Erst einen Bogen herstellen"}
	if not near_bench:
		return {"ok": false, "reason": "Werkbank noetig"}
	var miss := []
	for m: StringName in EXPL_COST:
		if inv.count(m) < EXPL_COST[m]:
			miss.append("%s %d" % [GameUi.MAT_NAMES[m], EXPL_COST[m] - inv.count(m)])
	if not miss.is_empty():
		return {"ok": false, "reason": "Fehlt: " + ", ".join(miss)}
	return {"ok": true, "reason": ""}

static func craft_explosive(inv: Inventory, has_bow: bool, near_bench: bool) -> bool:
	if not explosive_state(inv, has_bow, near_bench)["ok"]:
		return false
	for m: StringName in EXPL_COST:
		inv.items[m] = inv.count(m) - EXPL_COST[m]
	inv.add(&"explosive_arrow", PER_CRAFT)
	return true

static func _seg_dist(p0: Vector3, p1: Vector3, c: Vector3) -> Array:
	var d := p1 - p0
	var l2 := d.length_squared()
	var u := clampf((c - p0).dot(d) / l2, 0.0, 1.0) if l2 > 1e-9 else 0.0
	return [(p0 + d * u).distance_to(c), u]

## Naechster Treffer auf der Strecke p0 -> p1: {what, i, pos} oder {}.
func _hit_test(p0: Vector3, p1: Vector3, skip: int = -1) -> Dictionary:
	var best := {}
	var best_u := 2.0
	if creatures != null:
		for i in creatures.list.size():
			var cr: Dictionary = creatures.list[i]
			if i == skip or cr["state"] == &"dead" or cr["state"] == &"hidden":
				continue
			var hgt := 0.9
			var r := HIT_R_CREATURE
			match Creatures.kind_of(cr):
				&"dragon":
					hgt = 1.6
					r = Dragon.BODY
				&"runner", &"wolf", &"frostwolf", &"alpha":
					hgt = 0.5
				&"crab", &"lizard":
					hgt = 0.3
				&"ember":
					hgt = 0.5
				&"eagle":
					hgt = 0.25
					r = 0.6   # T333: Spannweite
				&"guard":
					hgt = 1.2
					r *= 1.4
				&"giant":
					hgt = 2.2
					r *= 2.2
			for k in 2:   # Koerper als zwei Kugeln (unten/oben)
				var c: Vector3 = (cr["pos"] as Vector3) + Vector3(0, hgt * (0.6 + 0.8 * k), 0)
				var sd := _seg_dist(p0, p1, c)
				if sd[0] <= r and sd[1] < best_u:
					best_u = sd[1]
					best = {"what": "creature", "i": i, "pos": p0.lerp(p1, sd[1])}
	if ponies != null:
		var own_pony: int = int(player.get("riding_pony")) if player != null and player.get("riding_pony") != null else -1
		for i in ponies.list.size():
			if i == own_pony:
				continue   # T227: das eigene Reittier trifft der Reiter nicht
			var c2: Vector3 = (ponies.list[i]["pos"] as Vector3) + Vector3(0, Ponies.MID_H, 0)
			var sd2 := _seg_dist(p0, p1, c2)
			if sd2[0] <= 0.6 and sd2[1] < best_u:
				best_u = sd2[1]
				best = {"what": "pony", "i": i, "pos": p0.lerp(p1, sd2[1])}
	if wildlife != null:
		for i in wildlife.animals.size():
			var a: Dictionary = wildlife.animals[i]
			var c3: Vector3 = (a["pos"] as Vector3) + Vector3(0, 0.5 if a["sp"] == &"deer" else 0.2, 0)
			var sd3 := _seg_dist(p0, p1, c3)
			if sd3[0] <= (HIT_R_ANIMAL if a["sp"] == &"deer" else 0.25) and sd3[1] < best_u:
				best_u = sd3[1]
				best = {"what": "animal", "i": i, "pos": p0.lerp(p1, sd3[1])}
	return best

func _impact(f: Dictionary, hit: Dictionary) -> void:
	var what: String = hit["what"]
	var i: int = hit.get("i", -1)
	var dmg: float = f["dmg"]
	match what:
		"creature":
			if creatures.hub_mode:
				hit_request.emit(i, dmg)   # der Hub entscheidet ueber Ausweichen (T161) und Felswurf und fuehrt die Lebenspunkte
			# ohne Hub: Creatures.arrow_hit schon in _step (Ausweichen dort)
		"player":
			if pvp != null:
				pvp.arrow_hit(i)
		"pony":
			ponies.arrow_hit(i)
		"animal":
			wildlife.scare(i, f["start"])
	var pos: Vector3 = hit["pos"]
	var stays := _stays()
	if stays:
		var g := Vector3(pos.x, terrain.height_at(pos.x, pos.z) if terrain != null else pos.y, pos.z)
		var node := _arrow_node(feathers, iron_tips)
		_place(node, g + Vector3(0, 0.25, 0), Vector3(f["vel"].x * 0.2, -1.0, f["vel"].z * 0.2))   # steckt schraeg im Boden
		lying.append({"pos": g, "node": node})
		while lying.size() > MAX_LYING:
			var old: Dictionary = lying.pop_front()
			if old["node"] != null:
				(old["node"] as Node3D).queue_free()
	log.append({"what": what, "i": i, "dmg": dmg, "pos": pos, "lying": stays})
	landed.emit(pos, what, stays)

func _pickup() -> void:
	if player == null or lying.is_empty():
		return
	var pp := player.global_position
	var keep: Array[Dictionary] = []
	var got := 0
	for a in lying:
		if Vector2(a["pos"].x - pp.x, a["pos"].z - pp.z).length() <= PICK_R and absf(a["pos"].y - pp.y) < 2.5:
			got += 1
			if a["node"] != null:
				(a["node"] as Node3D).queue_free()
		else:
			keep.append(a)
	if got > 0:
		lying = keep
		inventory.add(&"arrow", got)
		notice.emit("Pfeil aufgesammelt" if got == 1 else "%d Pfeile aufgesammelt" % got)

# ---------------------------------------------------------------- Anzeige

## T540: eigene Pfeile zeigen Befiederung (hohe rote Fahne) und Eisenspitze (dunkel, breiter); fremde sind schlicht.
func _arrow_node(plumes := false, iron := false) -> Node3D:
	var n := Node3D.new()
	var shaft := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.03, 0.03, 0.75)
	shaft.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.40, 0.22)
	shaft.material_override = m
	n.add_child(shaft)
	var tip := MeshInstance3D.new()
	var tm := BoxMesh.new()
	tm.size = Vector3(0.06, 0.06, 0.1)
	tip.mesh = tm
	tip.position = Vector3(0, 0, -0.4)
	var m2 := StandardMaterial3D.new()
	m2.albedo_color = Color(0.6, 0.62, 0.66)
	if iron:
		m2.albedo_color = HandTool.IRON_COL
		m2.roughness = 0.25
		tm.size = Vector3(0.09, 0.05, 0.13)
	tip.material_override = m2
	n.add_child(tip)
	var fl := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(0.12, 0.01, 0.14)
	fl.mesh = fm
	fl.position = Vector3(0, 0, 0.32)
	var m3 := StandardMaterial3D.new()
	m3.albedo_color = Color(0.92, 0.92, 0.88)
	fl.material_override = m3
	n.add_child(fl)
	if plumes:
		fm.size = Vector3(0.17, 0.01, 0.18)
		var up := MeshInstance3D.new()
		var um := BoxMesh.new()
		um.size = Vector3(0.012, 0.17, 0.18)
		up.mesh = um
		up.position = fl.position
		var m4 := StandardMaterial3D.new()
		m4.albedo_color = HandTool.FEATHER_B
		up.material_override = m4
		n.add_child(up)
	add_child(n)
	return n

static func _place(n: Node3D, pos: Vector3, vel: Vector3) -> void:
	if n == null:
		return
	n.global_position = pos
	if vel.length() > 0.01:
		var up := Vector3.UP if absf(vel.normalized().y) < 0.99 else Vector3.RIGHT
		n.look_at(pos + vel, up)

func _process(delta: float) -> void:
	advance(delta)
