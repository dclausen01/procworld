class_name Ponies
extends Node3D

## T130: Pony-Herden. Kleine Herden weiden in der Landschaft; wer ruhig in der Naehe bleibt, darf naeher heran. Gebaut auf Wildlife (Lebensraum, Grasen, Flucht).
## Lebensraum: Gras ueber dem Wasser, unter der Baumgrenze, Neigung < 12 Grad, >= 40 m von Ruinen, >= 120 m vom Start, kein Wald; 3-6 Ponys je Herde, Herden >= 150 m auseinander
## (in der 1,1-km-Welt 2-4, sonst mit der Flaeche, hoechstens MAX_HERDS wegen der Hub-Grenze von 64 Ponys).
## Verhalten: grasen (Kopf unten), umherwandern im Heimradius HOME_R, fliehen (Zutraulichkeit < FLEE_TRUST und Spieler schneller als FLEE_SPEED innerhalb FLEE_R),
## zutraulich (ab FLEE_TRUST: bleibt stehen, laesst bis ~1,5 m heran).
## Zutraulichkeit je Pony 0..1 (Start 0,30, im Spielstand): +0,15/min bei < 8 m und Tempo < 2,5 m/s, -0,30 bei Sprint innerhalb 5 m (Abklingzeit 3 s), -0,50 bei Treffer mit einem
## Werkzeug, -0,10 je 60 s jenseits 20 m. Ohne Fuettern hoechstens 0,65. Dieselben Zahlen rechnet im Mehrspielerbetrieb der Hub (procworld-server/pony_sim.py): hub_mode = nur Anzeige.

signal hit_landed(i: int, pos: Vector3)
signal feed_request(i: int)   ## T131: im Hub-Betrieb: Futter beim Hub anfragen

const HOME_R := 20.0
const MIN_RUIN := 40.0
const MIN_SPAWN := 120.0
const MAX_SLOPE := 0.2126            ## tan(12 Grad)
const MIN_ABOVE_WATER := 2.0
const HERD_SEP := 150.0
const MAX_HERDS := 12                ## 12 x 5 = 60 <= 64 (Hub-Grenze)
const BODY_R := 0.6              ## T148: groesserer Rumpf (1,9 x 0,7 m)
const MID_H := 0.95              ## T148: Mitte des Ponys ueber dem Boden (Trefferpruefung/Zielen)
const HIT_RAD := 0.42            ## T148: Abstand der Mitte von der Blicklinie, bis zu dem ein Hieb trifft (auf Kniehoehe daneben)
const HERD_GAP := 2.6            ## T148: Mindestabstand der Tiere einer Herde beim Aufstellen
const SHOULDER_H := 1.05
const HEAD_H := 1.50
const STEP_SLOPE := 0.9
const TRUST_START := 0.30
const TRUST_CAP_UNFED := 0.65
const TRUST_RATE_NEAR := 0.30 / 15.0   ## T169: 0,30 -> 0,60 in 15 s ruhiger Naehe (vorher 0,15/min = 120 s)
const TAME_AT := 0.60                   ## T169: wer das einmal erreicht, macht das Pony dauerhaft zahm (`tame`, im Spielstand/Hub-Stand)
const SHY_S := 60.0                     ## T169: ein Werkzeugtreffer erschreckt auch ein zahmes Pony so lange (tritt zur Seite), `tame` bleibt
const SHY_R := 6.0                      ## ... und haelt dabei so viel Abstand
const FEED_MAX := 5                     ## T169: Futterzaehler 0..5 (Deckel)
const FEED_DECAY_S := 600.0             ## T169: der Zaehler verfaellt um 1 je 10 min
const MOUNT_MIN_FEEDS := 3              ## T169: Aufsteigen ab 3 (wenn `rideable`)
const NEAR_R := 8.0
const NEAR_SPEED := 2.5
const SPRINT_R := 5.0
const SPRINT_SPEED := 6.5
const SPRINT_DROP := 0.30
const SPRINT_COOLDOWN := 3.0
const HIT_DROP := 0.50
const FAR_R := 20.0
const FAR_RATE := 0.10 / 60.0
const FLEE_TRUST := 0.6
const FLEE_R := 16.0
const FLEE_SPEED := 3.0
const FLEE_PACE := 5.0
const WANDER_PACE := 0.8
const ACTIVE_R := 120.0              ## nur Ponys in diesem Abstand zum Spieler werden fortgeschrieben (lokal)
const FEED_REACH := 2.5          ## T131: E am Pony
const FEED_MIN_TRUST := 0.55   ## vor T169; heute setzt Fuettern `tame` voraus
const FEED_GAIN := 0.10
const CHOICE_FEEDS := 5          ## ab so vielen Gaben: E oeffnet die Wahl Fuettern / Aufsteigen
const AIM_COS := 0.85
const HIT_REACH := 2.6
const HIT_COS := 0.80
const HUB_SPEED := 6.0
const HUB_SPEED_RIDDEN := 16.0    ## ein geritttenes Pony (7 m/s) darf der Hub-Stellung nicht hinterherhinken
const GRID_N := 19
const GRID_CELL := 2.0

static var test_only := -1   ## Pruefstand (T167-Nachtrag): >= 0 zeichnet nur dieses Pony (die anderen mit Massstab 0)
static var test_start_trust := -1.0   ## Pruefstand: >= 0 ersetzt die Start-Zutraulichkeit neu erzeugter Ponys (z. B. fuer Fuetterungstests ohne Wartezeit)
var terrain: HeightField
var vegetation: Vegetation
var builder: Builder
var ruins: Ruins
var player: Node3D
var hub_mode := false
var herder: Node3D   ## T483: Huetehund; Ponys in HERD_R gehen ohne Panik von ihm weg
const HERD_R := 12.0
const HERD_PACE := 1.4
var list: Array[Dictionary] = []     ## je Pony: {home: Vector3, pos, yaw, state, trust, feeds, rider, t, cd, rng, color, head, grazing}
var herds: Array[Dictionary] = []    ## {home: Vector3, first, count}
var _body: MultiMeshInstance3D
var _head: MultiMeshInstance3D
var _saddle: MultiMeshInstance3D   ## T168: Sattel und Zuegel, nur beim Reiten
var _pspeed := 0.0
var _plast := Vector3(INF, 0, INF)
var _hidden := false

func setup(field: HeightField, veg: Vegetation = null, bld: Builder = null, ru: Ruins = null) -> void:
	terrain = field
	vegetation = veg
	builder = bld
	ruins = ru

# ---------------------------------------------------------------- Verteilung

func _slope(x: float, z: float) -> float:
	var dx := terrain.plan_height_at(x + 1.0, z) - terrain.plan_height_at(x - 1.0, z)
	var dz := terrain.plan_height_at(x, z + 1.0) - terrain.plan_height_at(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5

func _tree_close(x: float, z: float, r: float) -> bool:
	if vegetation == null:
		return false
	for t in vegetation.tree_xf:
		if absf(t.origin.x - x) < r and absf(t.origin.z - z) < r:
			return true
	return false

## Lebensraum an (x, z) fuer die Herdenmitte? `spawn` = Startpunkt (xz).
func habitat(x: float, z: float, spawn: Vector2) -> bool:
	var half := terrain.config.size_m * 0.5 - 40.0
	if absf(x) > half or absf(z) > half:
		return false
	var h := terrain.plan_height_at(x, z)
	if terrain.above_water_at(x, z) < MIN_ABOVE_WATER or h > Vegetation.TREE_MAX_H:
		return false
	if _slope(x, z) > MAX_SLOPE:
		return false
	if Vector2(x - spawn.x, z - spawn.y).length() < MIN_SPAWN:
		return false
	if ruins != null:
		for s in ruins.core_sites():
			if Vector2(x - s["pos"].x, z - s["pos"].z).length() < MIN_RUIN:
				return false
	return not _tree_close(x, z, 14.0)

## Verteilt die Herden neu (deterministisch aus Seed und Gelaende). `radius` > 0 (grosse Welten): nur im Umkreis um `center`. Gibt die Zahl der Ponys.
## T509: `center` muss fuer dieselbe Welt immer derselbe Punkt sein (Startpunkt) - der Spielstand verlaesst sich auf dieselben Herden.
func generate(seed_v: int, spawn: Vector2, center := Vector2.ZERO, radius := 0.0) -> int:
	list.clear()
	herds.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 130])
	var span := terrain.config.size_m if radius <= 0.0 else radius * 2.0
	var area_km2 := (span / 1000.0) * (span / 1000.0)
	var target := clampi(2 + rng.randi() % 3 if span <= 1500.0 else roundi(3.0 * area_km2 / 1.21), 2, MAX_HERDS)
	var x0 := -terrain.config.size_m * 0.5 if radius <= 0.0 else center.x - radius
	var z0 := -terrain.config.size_m * 0.5 if radius <= 0.0 else center.y - radius
	var attempts := 0
	while herds.size() < target and attempts < 2500:
		attempts += 1
		var x := x0 + rng.randf() * span
		var z := z0 + rng.randf() * span
		if not habitat(x, z, spawn):
			continue
		var ok := true
		for hd in herds:
			if Vector2(x - hd["home"].x, z - hd["home"].z).length() < HERD_SEP:
				ok = false
				break
		if not ok:
			continue
		var home := Vector3(x, terrain.plan_height_at(x, z), z)
		var n := 3 + rng.randi() % 4
		var first := list.size()
		for k in n:
			var a := rng.randf() * TAU
			var d := 2.0 + rng.randf() * 5.0
			var px := x + cos(a) * d
			var pz := z + sin(a) * d
			for _try in 12:   # T148: groessere Ponys duerfen sich nicht ueberlappen (Mindestabstand HERD_GAP in der Herde)
				var clash := false
				for j in range(first, list.size()):
					if Vector2(px - list[j]["pos"].x, pz - list[j]["pos"].z).length() < HERD_GAP:
						clash = true
						break
				if not clash:
					break
				a = rng.randf() * TAU
				d = 2.0 + rng.randf() * 6.0
				px = x + cos(a) * d
				pz = z + sin(a) * d
			if terrain.above_water_at(px, pz) < 0.8 or _slope(px, pz) > MAX_SLOPE * 1.8:
				px = x
				pz = z
			var pr := RandomNumberGenerator.new()
			pr.seed = hash([seed_v, 130, herds.size(), k])
			list.append({"home": home, "herd": Vector2(home.x, home.z), "nr": k, "pos": Vector3(px, terrain.plan_height_at(px, pz), pz), "yaw": pr.randf() * TAU, "state": &"graze", "trust": TRUST_START if test_start_trust < 0.0 else test_start_trust, "feeds": 0,
				"tame": test_start_trust >= TAME_AT, "rideable": false, "fd_t": 0.0, "shy": 0.0,
				"rider": 0, "t": 1.0 + pr.randf() * 4.0, "cd": 0.0, "rng": pr, "color": _coat(pr), "head": 1.0, "tx": INF, "tz": INF})
		herds.append({"home": home, "first": first, "count": n})
	_rebuild()
	return list.size()

static func _coat(r: RandomNumberGenerator) -> Color:
	var coats := [Color(0.42, 0.28, 0.16), Color(0.55, 0.40, 0.25), Color(0.20, 0.17, 0.15), Color(0.72, 0.66, 0.55), Color(0.50, 0.50, 0.50), Color(0.62, 0.36, 0.20)]
	return coats[r.randi() % coats.size()]

# ---------------------------------------------------------------- Bewegung

func _try_step(p: Dictionary, to: Vector2) -> Vector2:
	var from: Vector3 = p["pos"]
	var home: Vector3 = p["home"]
	var q := to
	if builder != null:
		q = builder.push_out(q, from.y, BODY_R, 1.2, 0.4)
	if ruins != null:
		q = ruins.push_out(q, from.y, BODY_R, 1.2, 0.4)
	if vegetation != null:
		q = vegetation.push_out(q, BODY_R)
	var off := q - Vector2(home.x, home.z)
	# T509: wer weiter draussen steht (abgestellt), wird nur gebremst, nicht in einem Schritt an den Heimatkreis gesetzt
	var reach := maxf(HOME_R, Vector2(from.x - home.x, from.z - home.z).length())
	if off.length() > reach:
		q = Vector2(home.x, home.z) + off.normalized() * reach
	var h := terrain.height_at(q.x, q.y)
	var d := Vector2(q.x - from.x, q.y - from.z).length()
	if terrain.above_water_at(q.x, q.y) < 0.8 or absf(h - from.y) > maxf(d, 0.05) * STEP_SLOPE + 0.05 or (terrain.in_big_lake(q.x, q.y) and not terrain.in_big_lake(from.x, from.z)):
		return Vector2(INF, INF)
	return q

func _walk(p: Dictionary, ang: float, dist: float) -> bool:
	var pos: Vector3 = p["pos"]
	var q := _try_step(p, Vector2(pos.x + cos(ang) * dist, pos.z + sin(ang) * dist))
	if q.x == INF:
		return false
	p["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	p["yaw"] = ang
	return true

func _cap(p: Dictionary) -> float:
	return 1.0 if int(p["feeds"]) > 0 or bool(p.get("rideable", false)) else TRUST_CAP_UNFED

## T169: Futterzaehler verfaellt um 1 je FEED_DECAY_S (fuer alle Ponys, auch fern vom Spieler). Die Uhr laeuft nur, solange der Zaehler ueber 0 ist.
func _decay_feeds(p: Dictionary, dt: float) -> void:
	if int(p["feeds"]) <= 0:
		p["fd_t"] = 0.0
		return
	p["fd_t"] = float(p.get("fd_t", 0.0)) + dt
	while float(p["fd_t"]) >= FEED_DECAY_S and int(p["feeds"]) > 0:
		p["fd_t"] = float(p["fd_t"]) - FEED_DECAY_S
		p["feeds"] = int(p["feeds"]) - 1

## T169: Grund, warum nicht aufgestiegen werden kann ("" = geht).
func mount_block(i: int) -> String:
	var p := list[i]
	if player != null and terrain != null and terrain.ice_at(player.global_position.x, player.global_position.z) > -INF:
		return ICE_REFUSE   # T175
	if not bool(p.get("rideable", false)):
		return "Das Pony traut dir noch nicht genug (%d/%d gefuettert)" % [mini(int(p["feeds"]), FEED_MAX), FEED_MAX]
	if int(p["feeds"]) < MOUNT_MIN_FEEDS:
		return "Das Pony braucht erst einen Flachs"
	return ""

## T481: Floetenton bei `at`: Ponys im Umkreis LURE_R kommen bis LURE_STOP heran und bleiben LURE_S nach dem letzten Ton.
const LURE_R := 12.0
const LURE_S := 10.0
const LURE_STOP := 4.0
const LURE_PACE := 1.4

func lure(at: Vector3) -> void:
	for p in list:
		var q: Vector3 = p["pos"]
		if p["state"] != &"ridden" and Vector2(q.x - at.x, q.z - at.z).length() <= LURE_R:
			p["lure"] = LURE_S

## Zeit fortschreiben. `ppos` = Fusspunkt des Spielers (INF = keiner); `pspeed` >= 0 setzt das Tempo des Spielers vor (Tests), sonst wird es aus der Bewegung gemessen.
const ICE_REFUSE := "Das Pony traut dem Eis nicht"   ## T175

func advance(dt: float, ppos: Vector3, pspeed := -1.0) -> void:
	if pspeed >= 0.0:
		_pspeed = pspeed
	elif is_finite(ppos.x) and is_finite(_plast.x) and dt > 0.0:
		_pspeed = clampf(0.6 * Vector2(ppos.x - _plast.x, ppos.z - _plast.z).length() / dt + 0.4 * _pspeed, 0.0, 30.0)
	_plast = ppos
	if hub_mode:
		_advance_hub(dt)
		return
	for p in list:
		_decay_feeds(p, dt)
		if p.has("slide"):   # T355: angestupst (auch ein eben verlassenes Pony, dessen Zustand noch "ridden" ist)
			_step_slide(p, dt)
			continue
		if p["state"] == &"ridden":
			continue
		var pos: Vector3 = p["pos"]
		var to_pl := Vector2(ppos.x - pos.x, ppos.z - pos.z)
		var dist := to_pl.length() if is_finite(ppos.x) else 1e9
		if dist > ACTIVE_R:
			continue
		_step(p, dt, to_pl, dist)
	_sync()

func _step(p: Dictionary, dt: float, to_pl: Vector2, dist: float) -> void:
	p["cd"] = maxf(float(p["cd"]) - dt, 0.0)
	var v: float = p["trust"]
	var tame: bool = p.get("tame", false)
	if dist < NEAR_R and _pspeed < NEAR_SPEED:
		v += TRUST_RATE_NEAR * dt
	if not tame:   # T169: ein zahmes Pony verliert durch Sprint und Weggehen nichts mehr
		if p["cd"] <= 0.0 and dist < SPRINT_R and _pspeed > SPRINT_SPEED:
			v -= SPRINT_DROP
			p["cd"] = SPRINT_COOLDOWN
		if dist > FAR_R and dist < 1e8:
			v -= FAR_RATE * dt
	p["trust"] = clampf(v, 0.0, _cap(p))
	if not tame and float(p["trust"]) >= TAME_AT - 1e-6:
		p["tame"] = true   # einmal erreicht: dauerhaft
		tame = true
	if float(p.get("shy", 0.0)) > 0.0:   # T169: erschreckt (Werkzeugtreffer): tritt zur Seite und haelt Abstand, bleibt zahm
		p["shy"] = maxf(float(p["shy"]) - dt, 0.0)
		p["state"] = &"shy"
		p["head"] = move_toward(float(p["head"]), 0.0, dt * 2.0)
		if dist < SHY_R:
			_walk(p, atan2(-to_pl.y, -to_pl.x), FLEE_PACE * 0.6 * dt)
		return
	if float(p.get("lure", 0.0)) > 0.0:   # T481: aufmerksam: herankommen, Kopf oben
		p["lure"] = float(p["lure"]) - dt
		p["state"] = &"calm"
		p["head"] = move_toward(float(p["head"]), 0.0, dt * 2.0)
		if dist > LURE_STOP and dist < 1e8:
			_walk(p, atan2(to_pl.y, to_pl.x), minf(LURE_PACE * dt, dist - LURE_STOP))
	if herder != null and herder.visible and _herded(p, dt):
		return
	if not tame and float(p["trust"]) < FLEE_TRUST and dist < FLEE_R and _pspeed > FLEE_SPEED:
		p["state"] = &"flee"
		p["head"] = 1.0
		_walk(p, atan2(-to_pl.y, -to_pl.x), FLEE_PACE * dt)
		return
	if tame or float(p["trust"]) >= FLEE_TRUST:
		if p["state"] != &"calm":
			p["state"] = &"calm"
		p["head"] = move_toward(float(p["head"]), 0.0, dt * 2.0)   # zutraulich: Kopf oben
		return
	p["t"] -= dt
	var rng: RandomNumberGenerator = p["rng"]
	if p["t"] <= 0.0:
		if p["state"] == &"wander":
			p["state"] = &"graze"
			p["t"] = 4.0 + rng.randf() * 6.0
		else:
			p["state"] = &"wander"
			p["t"] = 2.0 + rng.randf() * 3.0
			var off := Vector2(p["pos"].x - p["home"].x, p["pos"].z - p["home"].z)
			p["yaw"] = atan2(-off.y, -off.x) if off.length() > HOME_R * 0.8 else rng.randf() * TAU
	if p["state"] == &"wander":
		p["head"] = move_toward(float(p["head"]), 0.0, dt * 2.0)
		if not _walk(p, p["yaw"], WANDER_PACE * dt):
			p["yaw"] += 1.9
	else:
		p["head"] = move_toward(float(p["head"]), 1.0, dt * 2.0)   # grasen: Kopf unten

## T483: Abstand zum Hund vergroessern (gerade weg, am Heimradius oder Hindernis schraeg). Zutraulichkeit bleibt.
func _herded(p: Dictionary, dt: float) -> bool:
	var pos: Vector3 = p["pos"]
	var away := Vector2(pos.x - herder.position.x, pos.z - herder.position.z)
	var d := away.length()
	if d >= HERD_R:
		return false
	p["state"] = &"wander"
	p["t"] = 2.0
	p["head"] = move_toward(float(p["head"]), 0.0, dt * 2.0)
	var step := HERD_PACE * dt
	for a: float in [0.0, 0.7, -0.7, 1.4, -1.4]:
		var ang := away.angle() + a
		var q := _try_step(p, Vector2(pos.x, pos.z) + Vector2.from_angle(ang) * step)
		if q.x != INF and q.distance_to(Vector2(herder.position.x, herder.position.z)) > d + step * 0.1:
			p["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
			p["yaw"] = ang
			break
	return true

# ---------------------------------------------------------------- T355: anstupsen

const NUDGE_MAX := 5.0      ## so weit rutscht ein angestupstes Pony hoechstens
const NUDGE_SPEED := 4.0
signal nudge_request(i: int, to: Vector2)   ## Hub-Betrieb: der Hub kennt kein Gelaende, der Client nennt das Ziel

## Steht Pony i (ohne Reiter) auf Grund, der fuer das Reiten zu steil ist? Der Zustand `state` taugt dafuer nicht: nach dem Absteigen
## bleibt er lokal "ridden" (und im Koop, solange der Hub fern der Heimat nichts mehr schickt) - massgeblich ist, ob jemand darauf sitzt.
func is_steep(i: int) -> bool:
	var p := list[i]
	if terrain == null or ridden_by_me(i) or int(p.get("rider", 0)) != 0:
		return false
	return _slope(p["pos"].x, p["pos"].z) > PlayerController.PONY_MAX_SLOPE

## Wohin rutscht es: in der Falllinie bergab, bis der Grund begehbar ist, hoechstens NUDGE_MAX m, nicht ins Wasser.
func slide_target(i: int) -> Vector2:
	var q := Vector2(list[i]["pos"].x, list[i]["pos"].z)
	var gone := 0.0
	while gone < NUDGE_MAX - 1e-3 and _slope(q.x, q.y) > PlayerController.PONY_MAX_SLOPE * 0.98:
		var g := Vector2(terrain.height_at(q.x + 1.0, q.y) - terrain.height_at(q.x - 1.0, q.y), terrain.height_at(q.x, q.y + 1.0) - terrain.height_at(q.x, q.y - 1.0))
		var n := q - g.normalized() * 0.25
		if g.length() < 1e-6 or terrain.height_at(n.x, n.y) >= terrain.height_at(q.x, q.y) or terrain.above_water_at(n.x, n.y) < 0.0 or terrain.water_surface_at(n.x, n.y) - terrain.height_at(n.x, n.y) > PlayerController.PONY_MAX_DEPTH:
			break
		q = n
		gone += 0.25
	return q

## false: es kann nirgends hin.
func nudge(i: int) -> bool:
	var to := slide_target(i)
	if to.distance_to(Vector2(list[i]["pos"].x, list[i]["pos"].z)) < 0.01:
		return false
	if hub_mode:
		nudge_request.emit(i, to)
	else:
		list[i]["slide"] = to
	return true

func _step_slide(p: Dictionary, dt: float) -> void:
	var at := Vector2(p["pos"].x, p["pos"].z)
	var q := at.move_toward(p["slide"], NUDGE_SPEED * dt)
	p["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	if q.is_equal_approx(p["slide"]):
		p.erase("slide")

## Treffer mit einem Werkzeug (Hieb): -0,50. Gibt den Index des getroffenen Ponys oder -1. Im Hub-Betrieb wird `strike_request` gesendet.
signal strike_request(i: int)

func player_strike(origin: Vector3, dir: Vector3, damage: int) -> int:
	if damage <= 0:
		return -1
	var best := -1
	var best_d := HIT_REACH
	for i in list.size():
		var c: Vector3 = (list[i]["pos"] as Vector3) + Vector3(0, MID_H, 0)
		var to := c - origin
		var d := to.length()
		if d > best_d or d < 0.01 or to.normalized().dot(dir) < HIT_COS or (to - dir * to.dot(dir)).length() > HIT_RAD:
			continue
		if builder != null and not builder.sees_body(origin, list[i]["pos"], MID_H):
			continue   # T457: kein Hieb durch Waende und Scheiben
		best = i
		best_d = d
	if best >= 0:
		if hub_mode:
			strike_request.emit(best)
		else:
			_hit_local(list[best])
			hit_landed.emit(best, list[best]["pos"])
	return best

## T169: Treffer ohne Hub. Zahm: erschrickt SHY_S (tritt zur Seite), Zutraulichkeit und `tame` bleiben. Sonst -HIT_DROP wie bisher.
func _hit_local(p: Dictionary) -> void:
	if bool(p.get("tame", false)):
		p["shy"] = SHY_S
	else:
		p["trust"] = clampf(float(p["trust"]) - HIT_DROP, 0.0, _cap(p))

## T152: Pfeiltreffer auf Pony i: wirkt wie ein Hieb (Zutraulichkeit -HIT_DROP); im Hub-Betrieb entscheidet der Hub (phit).
func arrow_hit(i: int) -> void:
	if i < 0 or i >= list.size():
		return
	if hub_mode:
		strike_request.emit(i)
		return
	_hit_local(list[i])
	hit_landed.emit(i, list[i]["pos"])

# ---------------------------------------------------------------- Fuettern (T131)

## Pony unter dem Fadenkreuz in Reichweite `reach` (m) und im Winkel (AIM_COS), sonst -1.
func aimed(origin: Vector3, dir: Vector3, reach: float) -> int:
	var best := -1
	var best_d := reach
	for i in list.size():
		var c: Vector3 = (list[i]["pos"] as Vector3) + Vector3(0, MID_H, 0)
		var to := c - origin
		var d := to.length()
		if d > best_d or d < 0.01 or to.normalized().dot(dir) < AIM_COS:
			continue
		best = i
		best_d = d
	return best

## "" = Fuettern moeglich, sonst der Grund (ohne Pony-/Flachs-Pruefung: die macht der Aufrufer).
func feed_block(i: int) -> String:
	if not bool(list[i].get("tame", false)):   # T169: Fuettern setzt `tame` voraus
		return "Das Pony traut dir noch nicht"
	if float(list[i].get("shy", 0.0)) > 0.0:
		return "Das Pony ist erschrocken"
	return ""

## Lokale Gabe (ohne Hub): Futterzaehler +1, Zutraulichkeit +0,10 (der Deckel 0,65 entfaellt mit der ersten Gabe). Das Flachs zieht der Aufrufer ab.
func feed_local(i: int) -> void:
	var p := list[i]
	if int(p["feeds"]) <= 0:
		p["fd_t"] = 0.0
	p["feeds"] = mini(int(p["feeds"]) + 1, FEED_MAX)   # T169: Deckel 5
	if int(p["feeds"]) >= FEED_MAX:
		p["rideable"] = true   # T169: fuenf Gaben schalten das Reiten dauerhaft frei
	p["trust"] = clampf(float(p["trust"]) + FEED_GAIN, 0.0, _cap(p))

## Gabe vom Hub bestaetigt (an alle in der Naehe): Zaehler und Zutraulichkeit uebernehmen.
func on_hub_feed(i: int, feeds: int, trust: float, rideable := false) -> void:
	if i >= 0 and i < list.size():
		list[i]["feeds"] = feeds
		list[i]["trust"] = trust
		list[i]["tame"] = true
		if rideable or feeds >= FEED_MAX:
			list[i]["rideable"] = true

## T509: Pony i steht frei an seiner Stelle: hier ist ab jetzt seine Heimat (Abstellort nach dem Absteigen).
func settle(i: int) -> void:
	var p := list[i]
	p["home"] = p["pos"]
	if p["state"] == &"ridden":
		p["state"] = &"calm"
	p["rider"] = 0
	p["tx"] = p["pos"].x
	p["tz"] = p["pos"].z

## T509: Meldung an den Hub beim Absteigen: Abstellort und Begehbarkeit ringsum (der Hub kennt kein Gelaende).
func dismount_msg(i: int) -> Dictionary:
	var pos: Vector3 = list[i]["pos"]
	return {"t": "pdismount", "x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01), "grid": _walk_grid(pos)}

# ---------------------------------------------------------------- Spielstand

const MAX_PONIES := 64      ## Grenze des Hubs
const STRAY_R := 6.0        ## so weit ausserhalb des Heimatkreises gilt ein Pony als abgestellt (Anstupsen schiebt bis 5 m)

## Pony ohne eigene Herde (abgestellt, dessen Herde es hier nicht gibt; oder nur dem Hub bekannt).
func _stray(x: float, z: float) -> Dictionary:
	var pr := RandomNumberGenerator.new()
	pr.seed = hash([roundi(x), roundi(z), 509])
	var at := Vector3(x, terrain.height_at(x, z), z)
	return {"home": at, "herd": Vector2(x, z), "nr": -1, "pos": at, "yaw": pr.randf() * TAU, "state": &"graze", "trust": TRUST_START, "feeds": 0,
		"tame": false, "rideable": false, "fd_t": 0.0, "shy": 0.0, "rider": 0, "t": 1.0 + pr.randf() * 4.0, "cd": 0.0, "rng": pr, "color": _coat(pr), "head": 1.0, "tx": INF, "tz": INF}

func _home_if_far(p: Dictionary) -> void:
	if Vector2(p["pos"].x - p["home"].x, p["pos"].z - p["home"].z).length() > HOME_R + STRAY_R:
		p["home"] = p["pos"]

func to_dict() -> Dictionary:
	var out := []
	for p in list:
		out.append({"herd": [snappedf(p["herd"].x, 0.01), snappedf(p["herd"].y, 0.01)], "nr": int(p["nr"]), "hx": snappedf(p["home"].x, 0.01), "hz": snappedf(p["home"].z, 0.01),
			"x": snappedf(p["pos"].x, 0.01), "z": snappedf(p["pos"].z, 0.01), "trust": snappedf(float(p["trust"]), 0.0001), "feeds": int(p["feeds"]),
			"tame": bool(p.get("tame", false)), "rideable": bool(p.get("rideable", false)), "fd_t": snappedf(float(p.get("fd_t", 0.0)), 0.1)})
	return {"list": out}

## Nach generate(): gespeicherte Zutraulichkeit, Futter und Stellen auf die erzeugten Ponys legen. T509: Zuordnung ueber Herde und Nummer, nicht ueber
## die Stelle in der Liste. Staende davor kennen die Herde nicht: dort zaehlt der Platz in der Liste, wenn er passt, sonst die Naehe zur Herde.
## Ein Pony mit Futter oder Zahmheit, dessen Herde es hier nicht gibt (10-km-Welt vor T509), bleibt an seiner Stelle erhalten.
func restore(d: Dictionary) -> void:
	var saved: Array = d.get("list", [])
	var used := {}
	var left: Array[Dictionary] = []
	for i in saved.size():
		var s: Dictionary = saved[i]
		var k := _match_saved(s, i, saved.size(), used)
		if k >= 0:
			used[k] = true
			_apply_saved(list[k], s)
		else:
			left.append(s)
	var grown := false
	for s in left:
		var cared := bool(s.get("tame", float(s.get("trust", 0.0)) >= TAME_AT)) or bool(s.get("rideable", false)) or int(s.get("feeds", 0)) > 0
		if not cared or not s.has("x") or not s.has("z") or list.size() >= MAX_PONIES:
			continue
		var p := _stray(float(s["x"]), float(s["z"]))
		_apply_saved(p, s)
		if s.has("herd"):
			p["herd"] = Vector2(float(s["herd"][0]), float(s["herd"][1]))
			p["nr"] = int(s.get("nr", -1))
		list.append(p)
		grown = true
	if grown:
		_rebuild()
	_sync()

func _match_saved(s: Dictionary, i: int, count: int, used: Dictionary) -> int:
	if s.has("herd"):
		var h := Vector2(float(s["herd"][0]), float(s["herd"][1]))
		for k in list.size():
			if not used.has(k) and int(list[k]["nr"]) == int(s.get("nr", -1)) and (list[k]["herd"] as Vector2).distance_to(h) < 0.5:
				return k
		return -1
	var at := Vector2(float(s.get("x", INF)), float(s.get("z", INF)))
	if count == list.size() and not terrain.lazy and not used.has(i):
		return i   # kleine Welten: die Herden waren immer dieselben, auch ein weit abgestelltes Pony gehoert an seinen Platz
	for k in list.size():
		if not used.has(k) and (list[k]["herd"] as Vector2).distance_to(at) <= HOME_R + STRAY_R:
			return k
	return -1

func _apply_saved(p: Dictionary, s: Dictionary) -> void:
	p["trust"] = clampf(float(s.get("trust", TRUST_START)), 0.0, 1.0)
	p["feeds"] = mini(int(s.get("feeds", 0)), FEED_MAX)
	# T169: aeltere Spielstaende ohne Felder: zahm, wer schon 0,60 hatte; reitbar, wer schon 5 Gaben hatte
	p["tame"] = bool(s.get("tame", float(p["trust"]) >= TAME_AT))
	p["rideable"] = bool(s.get("rideable", int(s.get("feeds", 0)) >= FEED_MAX))
	p["fd_t"] = float(s.get("fd_t", 0.0))
	var x := float(s.get("x", p["pos"].x))
	var z := float(s.get("z", p["pos"].z))
	p["pos"] = Vector3(x, terrain.height_at(x, z), z)
	if s.has("hx") and s.has("hz"):
		var hx := float(s["hx"])
		var hz := float(s["hz"])
		p["home"] = Vector3(hx, terrain.height_at(hx, hz), hz)
	_home_if_far(p)

# ---------------------------------------------------------------- Mehrspieler (T134-Protokoll)

func export_for_hub() -> Array:
	var out := []
	for p in list:
		var home: Vector3 = p["home"]
		var pos: Vector3 = p["pos"]
		out.append({"hx": snappedf(home.x, 0.01), "hz": snappedf(home.z, 0.01), "x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01), "yaw": snappedf(float(p["yaw"]), 0.001),
			"trust": snappedf(float(p["trust"]), 0.0001), "feeds": int(p["feeds"]), "tame": bool(p.get("tame", false)), "rideable": bool(p.get("rideable", false)),
			"grid": _walk_grid(home)})
	return out

func _walk_grid(home: Vector3) -> String:
	var s := ""
	var hs := terrain.height_patch(Vector2(home.x, home.z), GRID_N, GRID_CELL)   # T363
	var m := GRID_N + 2
	var near: Array[Dictionary] = ruins.sites_near(Vector2(home.x, home.z), GRID_N * GRID_CELL * 0.75 + 10.0) if ruins != null else ([] as Array[Dictionary])
	for cz in GRID_N:
		for cx in GRID_N:
			var x := home.x + (float(cx) + 0.5 - GRID_N / 2.0) * GRID_CELL
			var z := home.z + (float(cz) + 0.5 - GRID_N / 2.0) * GRID_CELL
			var k := (cz + 1) * m + cx + 1
			var h := hs[k]
			var ok := (h - terrain.water_level if terrain.lazy else terrain.above_water_at(x, z)) >= 0.8 and not terrain.in_big_lake(x, z)
			if ok:
				for d: int in [1, -1, m, -m]:
					if absf(hs[k + d] - h) > GRID_CELL * 1.0:
						ok = false
						break
			if ok and not near.is_empty():
				ok = ruins.push_out(Vector2(x, z), h, BODY_R, 1.2, 0.4, near).distance_to(Vector2(x, z)) < 0.01
			s += "1" if ok else "0"
	return s

## Stand vom Hub: [i, x, z, yaw, state, trust, feeds, rider]. `full`: sofort an die Stelle.
## T509: Ein voller Stand bestimmt auch, WELCHE Ponys es gibt (Nummern des Hubs): ueberzaehlige gehen, fehlende kommen dazu.
func apply_hub(entries: Array, full: bool = false) -> void:
	if full and not entries.is_empty() and entries.size() != list.size():
		if player != null and int(player.get("riding_pony")) >= entries.size():
			player.call("dismount_pony")
		while list.size() > entries.size():
			list.pop_back()
		while list.size() < entries.size():
			var e: Array = entries[list.size()]
			list.append(_stray(float(e[1]), float(e[2])))
		_rebuild()
	for e in entries:
		var i := int(e[0])
		if i < 0 or i >= list.size():
			continue
		var p := list[i]
		if ridden_by_me(i):
			# T167: mein eigenes Pony fuehrt mein Physikschritt; die Hub-Stellung ist aelter (10 Hz + Netz) und wuerde es in jedem Bild
			# zurueckziehen und verdrehen (gemessen bis 0,16 m / 1,7 rad) - das war das Flackern beim Reiten. Zustandsdaten (Zutraulichkeit, Gaben, Reiter) gelten weiter.
			p["trust"] = float(e[5])
			p["feeds"] = int(e[6])
			p["rider"] = int(e[7])
			if e.size() >= 10:
				p["tame"] = bool(e[8])
				p["rideable"] = bool(e[9])
			continue
		p["tx"] = float(e[1])
		p["tz"] = float(e[2])
		p["yaw"] = float(e[3])
		p["state"] = StringName(str(e[4]))
		p["trust"] = float(e[5])
		p["feeds"] = int(e[6])
		p["rider"] = int(e[7])
		if e.size() >= 10:   # T169
			p["tame"] = bool(e[8])
			p["rideable"] = bool(e[9])
		if full:
			p["pos"] = Vector3(float(e[1]), terrain.height_at(float(e[1]), float(e[2])), float(e[2]))
			_home_if_far(p)   # T509: sonst zoege die lokale Simulation es nach einem Abriss zur alten Heimat
	_sync()

## T167: Sitze ich selbst auf Pony i? Dann bestimmt nur mein Schritt (PlayerController._step_pony) Stellung und Blick.
func ridden_by_me(i: int) -> bool:
	if player == null:
		return false
	var r: Variant = player.get("riding_pony")
	return r != null and int(r) == i

func _advance_hub(dt: float) -> void:
	for k in list.size():
		var p := list[k]
		if ridden_by_me(k):
			p["head"] = move_toward(float(p["head"]), 0.0, dt * 2.0)
			continue
		if p["tx"] != INF:
			var pos: Vector3 = p["pos"]
			var to := Vector2(float(p["tx"]) - pos.x, float(p["tz"]) - pos.z)
			if to.length() > 0.001:
				var q := Vector2(pos.x, pos.z) + to.normalized() * minf(to.length(), (HUB_SPEED_RIDDEN if p["state"] == &"ridden" else HUB_SPEED) * dt)
				p["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
		var grazing: bool = p["state"] == &"graze"
		p["head"] = move_toward(float(p["head"]), 1.0 if grazing else 0.0, dt * 2.0)
	_sync()

# ---------------------------------------------------------------- Zeichnen

func set_shown(on: bool) -> void:
	_hidden = not on
	_sync()

## T341: Formstufe gewechselt: neue Netze in die vorhandenen MultiMeshes (Material wie beim Aufbau), ab dem naechsten Bild sichtbar.
func apply_form_style() -> void:
	if _body == null:
		return
	var ms := [_body_mesh(), _head_mesh(), _saddle_mesh()]
	var nodes := [_body, _head, _saddle]
	for part in 3:
		(ms[part] as ArrayMesh).surface_set_material(0, _material(&"pony"))
		(nodes[part] as MultiMeshInstance3D).multimesh.mesh = ms[part]

## T342: Material der Ponys. Formstufe 1: Shader mit Oberflaeche und Dunkelrand (Vertexfarbe mal Instanzfarbe), sonst wie bisher.
static func _material(kind: StringName = &"pony") -> Material:
	CreatureSurface.sync()
	if CreatureSurface.active():
		return CreatureSurface.material(CreatureSurface.plain_shader(), kind)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	return mat

func _rebuild() -> void:
	if _body != null:
		_body.queue_free()
		_head.queue_free()
		_saddle.queue_free()
	for part in 3:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = [_body_mesh(), _head_mesh(), _saddle_mesh()][part]
		mm.mesh.surface_set_material(0, _material(&"pony"))
		mm.instance_count = list.size()
		var mi := MultiMeshInstance3D.new()
		mi.name = ["PonyBody", "PonyHead", "PonySaddle"][part]
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.custom_aabb = AABB(Vector3(-1e5, -1e3, -1e5), Vector3(2e5, 2e3, 2e5))
		add_child(mi)
		if part == 0:
			_body = mi
		elif part == 1:
			_head = mi
		else:
			_saddle = mi
	_sync()

const HEAD_PIVOT := Vector3(0.0, 0.95, -0.80)   ## Ansatz des Halses am Koerper (lokal, Pony blickt nach -Z)

func _sync() -> void:
	if _body == null:
		return
	var mb := _body.multimesh
	var mh := _head.multimesh
	var ms := _saddle.multimesh
	for i in list.size():
		var p := list[i]
		var none := Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), p["pos"])
		if _hidden or (test_only >= 0 and i != test_only):
			mb.set_instance_transform(i, none)
			mh.set_instance_transform(i, none)
			ms.set_instance_transform(i, none)
			continue
		var theta := atan2(-cos(float(p["yaw"])), -sin(float(p["yaw"])))   # Blickrichtung (xz-Winkel yaw) -> Drehung um Y, Pony schaut nach -Z
		var tb := Transform3D(Basis(Vector3.UP, theta), p["pos"])
		mb.set_instance_transform(i, tb)
		mb.set_instance_color(i, p["color"])
		var pitch := float(p["head"]) * 0.95    # 1 = Kopf unten (grasen), 0 = Kopf oben
		var th := tb * Transform3D(Basis.IDENTITY, HEAD_PIVOT) * Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3.ZERO)
		mh.set_instance_transform(i, th)
		mh.set_instance_color(i, p["color"])
		ms.set_instance_transform(i, tb if p["state"] == &"ridden" else none)
		ms.set_instance_color(i, Color(1, 1, 1))

static func _body_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var white := Color(1, 1, 1)
	var dark := Color(0.55, 0.55, 0.55)
	var hoof := Color(0.22, 0.20, 0.19)
	# T148: Schulterhoehe 1,05 m (Oberkante Rumpf). T168: Rumpf etwas hoeher angesetzt (Bauch 0,53 m), dafuer laengere, duennere Beine mit
	# abgesetzten Hufen; Brust und Hinterhand als eigene Kaestchen (Kontur statt Kiste), Schweif in drei Segmenten. Keine Flaeche deckungsgleich (T167).
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.79, 0), Vector3(0.68, 0.52, 1.80), white)              # Rumpf (erstes Kaestchen: T167-Messung)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.74, -0.81), Vector3(0.66, 0.58, 0.42), white)         # Brust
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.79, 0.61), Vector3(0.76, 0.50, 0.56), white)          # Hinterhand (breiter)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.485, 0.02), Vector3(0.64, 0.15, 1.40), white.darkened(0.08))   # Bauch (Unterkante 0,43 wie vorher)
	for lx in [-0.21, 0.21]:
		for lz in [-0.66, 0.66]:
			CreatureSurface.part(verts, norms, cols, idx, Vector3(lx, 0.385, lz), Vector3(0.155, 0.57, 0.165), dark)           # Beine
			CreatureSurface.part(verts, norms, cols, idx, Vector3(lx, 0.06, lz), Vector3(0.175, 0.12, 0.185), hoof)             # Hufe
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.935, 0.98), Vector3(0.16, 0.11, 0.22), dark, Basis(Vector3.RIGHT, 0.5))    # Schweif 1
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.82, 1.08), Vector3(0.17, 0.25, 0.13), dark, Basis(Vector3.RIGHT, 0.25))  # Schweif 2
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.60, 1.11), Vector3(0.15, 0.30, 0.12), dark)                               # Schweif 3
	return _mesh_of(verts, norms, cols, idx)

const NECK_TILT := -0.45   ## T168: Hals leicht nach vorn geneigt (rad um X)

static func _head_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var white := Color(1, 1, 1)
	var dark := Color(0.55, 0.55, 0.55)
	# lokal um den Halsansatz (0,0,0), Pony blickt nach -Z. T148: Kopf oben >= 1,45 m. T168: schraeger Hals, Kopf mit abgesetzter Schnauze und
	# Nuestern, zwei Ohren, Maehne als Kamm aus fuenf Kaestchen plus Stirnlocke.
	var tilt := Basis(Vector3.RIGHT, NECK_TILT)
	var nc := Vector3(0, 0.30, -0.16)
	CreatureSurface.part(verts, norms, cols, idx, nc, Vector3(0.40, 0.82, 0.52), white, tilt)                        # Hals (erstes Kaestchen: T167-Messung)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.63, -0.45), Vector3(0.30, 0.29, 0.36), white)          # Schaedel
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.555, -0.69), Vector3(0.24, 0.22, 0.30), white)          # Schnauze
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.51, -0.845), Vector3(0.20, 0.08, 0.025), dark.darkened(0.4))   # Nuestern
	for ex in [-0.085, 0.085]:
		CreatureSurface.part(verts, norms, cols, idx, Vector3(ex * 1.05, 0.81, -0.37), Vector3(0.085, 0.17, 0.065), white, Basis(Vector3.BACK, -signf(ex) * 0.25))   # Ohren
	for k in 5:
		var mc: Vector3 = nc + tilt * Vector3(0, -0.28 + 0.14 * k, 0.24)
		CreatureSurface.part(verts, norms, cols, idx, mc, Vector3(0.13 - 0.007 * k, 0.17, 0.19 - 0.006 * k), dark.darkened(0.35), tilt)   # Maehnenkamm (je Kaestchen eigene Masse: keine gemeinsamen Ebenen)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 0.785, -0.31), Vector3(0.11, 0.09, 0.11), dark.darkened(0.35))        # Stirnlocke
	return _mesh_of(verts, norms, cols, idx)

## T168: Sattel und Zuegel (nur beim Reiten sichtbar): Sitz, Sattelblatt links/rechts, zwei Zuegel vom Sattel zur Schnauze (Kopf oben).
static func _saddle_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var leather := Color(0.36, 0.20, 0.10)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 1.08, 0.02), Vector3(0.52, 0.07, 0.50), leather)
	CreatureSurface.part(verts, norms, cols, idx, Vector3(0, 1.125, 0.25), Vector3(0.36, 0.06, 0.08), leather.darkened(0.2))   # Hinterzwiesel
	for sx in [-0.355, 0.355]:
		CreatureSurface.part(verts, norms, cols, idx, Vector3(sx, 0.93, 0.02), Vector3(0.035, 0.27, 0.36), leather.darkened(0.1))
	for sx in [-0.11, 0.11]:
		var from := Vector3(sx * 1.2, 1.13, -0.22)
		var to := Vector3(sx, HEAD_PIVOT.y + 0.555, HEAD_PIVOT.z - 0.64)
		var d := to - from
		CreatureSurface.part(verts, norms, cols, idx, (from + to) * 0.5, Vector3(0.018, 0.018, d.length()), leather.darkened(0.3), Basis.looking_at(d.normalized(), Vector3.UP))
	return _mesh_of(verts, norms, cols, idx)

static func _mesh_of(verts: PackedVector3Array, norms: PackedVector3Array, cols: PackedColorArray, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _process(delta: float) -> void:
	if player == null:
		return
	advance(delta, player.global_position)
