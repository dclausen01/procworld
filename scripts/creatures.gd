class_name Creatures
extends Node3D

## T60: Der erste Gegner, die "Wicht"-Kreatur. An ein Revier gebunden (Radius REVIER_R um eine Ruine; die Tutorial-Ruine bleibt frei),
## tagsueber traege (langsam, grosse Ruhezeiten, bemerkt den Spieler erst auf 5 m), nachts aktiv (schneller, kurze Ruhe, Sicht 22 m,
## verfolgt und greift im Nahkampf an). Meidet Licht: um jede brennende Fackel (gebaut oder in der Hand) bleibt ein Radius frei, in den
## sie nicht tritt und aus dem sie weicht; im Licht greift sie nicht an. Der Spieler hat Herzen (Vitals); drei Treffer mit Axt oder Fackel
## erledigen die Kreatur, ohne Werkzeug kein Schaden. Verlust der Herzen -> Ohnmacht (siehe Vitals, World), kein Tod, kein Materialverlust.
## Die Kreatur kommt nach RESPAWN_S im Revier wieder. Alles deterministisch aus dem Seed; Zeit nur ueber advance().
## Gezeichnet als ein MultiMesh (Koerper + leuchtende Augen).

const REVIER_R := 18.0
const HP := 6                    ## Trefferpunkte (Axt 2, Fackel 1 je Treffer: drei Axt- oder sechs Fackeltreffer)
const FLASH_S := 0.15            ## T61: Aufblitzen nach einem Treffer
const BAR_R := 8.0               ## T61: Lebensanzeige ueber der Kreatur, solange der Spieler naeher ist
const BAR_W := 1.0
const BAR_H := 0.14
const SIGHT_NIGHT := 22.0        ## nachts: Sichtweite
const SIGHT_DAY := 5.0           ## tags: bemerkt den Spieler erst hier
const LOSE := 30.0               ## Verfolgung endet jenseits davon
const SPEED_DAY := 0.7
const SPEED_NIGHT := 1.8
const SPEED_CHASE_NIGHT := 3.4   ## Spieler geht 5 m/s: man kann weglaufen
const SPEED_CHASE_DAY := 1.4
const ATTACK_R := 1.7
const ATTACK_CD := 1.3
const STUN_S := 0.6
## T100: Angriff in drei Phasen: Ausholen (Vorwarnung, Modell lehnt sich zurueck), Zuschlagen (der Treffer faellt am Ende des Ausholens, Modell
## schnellt nach vorn und streckt sich), Erholen. Ein Treffer des Spielers (Stun) oder Licht bricht den Angriff ab.
const WINDUP_S := 0.5
const STRIKE_S := 0.12
const RECOVER_S := 0.25
const LEAN_BACK := 0.5           ## Neigung (rad) am Ende des Ausholens (Kopf nach hinten)
const LEAN_FWD := 0.75           ## Neigung (rad) am Ende des Zuschlagens (nach vorn)
const STRETCH := 0.14            ## Streckung (Anteil der Hoehe) beim Zuschlagen
const STRIKE_REACH := 1.3        ## Treffer gilt, wenn der Spieler im Moment des Schlags hoechstens ATTACK_R * das entfernt ist
const KNOCKBACK := 1.5
const LIGHT_R := 5.4             ## Lichtradius (m) einer Fackel; Kerzen kleiner (aus der Lampenreichweite)
const REACH := 2.6               ## Spieler-Hieb: Reichweite
const REACH_COS := 0.80          ## Spieler-Hieb: halber Winkel (cos 37 Grad)
const RESPAWN_S := 300.0
const BODY_R := 0.45
## T150: Steinlaeufer (zweite Art, `kind` = &"runner"): lebt am Felshang, springt an. Alle Zahlen stehen auch im Hub (creature_sim.py).
const R_HP := 10
const R_SPEED_DAY := 1.5          ## Verfolgung tags
const R_SPEED_NIGHT := 3.0        ## ... nachts
const R_SIGHT_DAY := 10.0
const R_SIGHT_NIGHT := 22.0
const R_REVIER := 25.0
const R_WINDUP_S := 0.4           ## Ducken vor dem Sprung (Ziel steht erst an dessen Ende fest)
const R_JUMP_S := 0.5             ## Sprungdauer
const R_JUMP_DIST := 3.5          ## Sprungweite
const R_JUMP_FROM := 4.0          ## springt aus hoechstens so viel Abstand an; landet nach min(Abstand, R_JUMP_DIST)
const R_JUMP_ARC := 1.1           ## Scheitelhoehe des Sprungs (nur Anzeige)
const R_HIT_R := 1.6              ## Treffer, wenn der Spieler bei der Landung hoechstens so weit vom Landepunkt steht
const R_DAMAGE := 2
const R_RECOVER_S := 1.2          ## Erholung nach der Landung: verwundbar, weicht nicht aus
const R_CD := 1.0
const R_DODGE := 0.4              ## Wahrscheinlichkeit, einem Hieb auszuweichen (ausser in Erholung/Benommenheit)
const R_LOSE_S := 8.0             ## auf ebenem Boden verliert er den Spieler nach so vielen Sekunden
const R_FLAT_DEG := 8.0
const R_HABITAT_DEG := 20.0
const R_HOME_MIN := 100.0         ## mindestens so weit vom Start
const R_BAND_LO := 400.0
const R_BAND_HI := 700.0
const SHIELD_HALF_DEG := 15.0    ## T149: das Schild blockt nur den Kegel von vorn (halber Winkel)
const NIGHT_ACTIVE := 0.5        ## ab dieser Dunkelheit (0..1) gilt "Nacht"

var terrain: HeightField
var vegetation: Vegetation
var builder: Builder
var ruins: Ruins
var vitals: Vitals
var player: Node3D
var hand: HandTool               ## fuer die Fackel in der Hand (Lichtquelle)
var shield_up := false           ## T149: Schild des Spielers oben (setzt die Welt je Bild)
var player_yaw := 0.0
var night := 0.0                 ## Dunkelheit 0 (Tag) .. 1 (Nacht), von der Welt gesetzt
## Je Kreatur: {home: Vector3, pos: Vector3, yaw, state (&"rest"/&"patrol"/&"chase"/&"stun"/&"dead"), t (Restzeit), cd (Angriffspause), hp, rng, respawn, moved (Bewegung gesamt), hit_by_light}
var list: Array[Dictionary] = []
var _mi: MultiMeshInstance3D
var _mr: MultiMeshInstance3D     ## T150: Steinlaeufer (eigenes Netz)
signal attack_started(i: int)                ## T100: Ausholen beginnt
signal attack_struck(i: int, hit: bool)      ## T100: Schlag; hit = Spieler getroffen (Herz abgezogen)
signal dodged(i: int)                        ## T150: Steinlaeufer ist einem Hieb ausgewichen
signal hit_landed(i: int, killed: bool, pos: Vector3)   ## T61: Treffer (fuer Klang)

## T133: Hub-Betrieb. Ist der Hub verbunden und fuehrt die Kreaturen (hub_mode), laeuft die KI im Hub (revierweise, 10 Hz); der Client zeigt nur an: er gleitet
## zu den gemeldeten Stellen (HUB_SPEED m/s hoechstens), setzt die Hoehe aus dem Gelaende und spielt die Angriffsanimation nach. Zuhauen wird beim Hub angefragt.
signal strike_request(i: int, damage: int)
const HUB_SPEED := 6.0
var hub_mode := false
var _dmg_ts := {}           ## i -> Zeit (ms) der letzten cdamage-Meldung (kann dem Zustandsstrom um einen Takt vorauslaufen)
var _strike_pending := {}   ## i -> Sekunden seit Beginn des Schlags ohne cdamage (dann "daneben")
var _bars: Array[MeshInstance3D] = []
var _ppos := Vector3(INF, 0, INF)   ## Spielerposition des letzten advance (fuer die Lebensanzeige nach einem Treffer)
var _sources: Array = []         ## Lichtquellen des letzten Bildes: [{pos: Vector3, r: float}]

func setup(field: HeightField, veg: Vegetation = null, bld: Builder = null, ru: Ruins = null, vit: Vitals = null) -> void:
	terrain = field
	vegetation = veg
	builder = bld
	ruins = ru
	vitals = vit

## Pro Ruine (ausser der Tutorial-Ruine) eine Kreatur. Gibt die Zahl zurueck.
func generate(seed_v: int) -> int:
	list.clear()
	if ruins != null:
		for i in ruins.sites.size():
			var site: Dictionary = ruins.sites[i]
			if site.get("tutorial", false):
				continue
			var home: Vector3 = site["pos"]
			var rng := RandomNumberGenerator.new()
			rng.seed = hash([seed_v, i, 60])
			var a := rng.randf() * TAU
			var p := home + Vector3(cos(a) * 5.0, 0, sin(a) * 5.0)
			p.y = terrain.height_at(p.x, p.z)
			list.append({"home": home, "pos": p, "yaw": a, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": HP, "rng": rng, "respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0})
	_rebuild()
	return list.size()

static func kind_of(cr: Dictionary) -> StringName:
	return cr.get("kind", &"")

static func is_runner(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"runner"

static func max_hp(cr: Dictionary) -> int:
	return R_HP if cr.get("kind", &"") == &"runner" else HP

## Neigung des Gelaendes bei (x, z) in Grad (groesste Steigung aus Mittendifferenzen ueber 2 m).
static func slope_deg(f: HeightField, x: float, z: float) -> float:
	var gx := (f.height_at(x + 1.0, z) - f.height_at(x - 1.0, z)) / 2.0
	var gz := (f.height_at(x, z + 1.0) - f.height_at(x, z - 1.0)) / 2.0
	return rad_to_deg(atan(sqrt(gx * gx + gz * gz)))

## T150: Steinlaeufer an Felshaengen (Neigung > R_HABITAT_DEG, Land), im Ring R_BAND_LO..R_BAND_HI um den Start, sonst (zu kleine Welt) ab R_HOME_MIN.
## Hoechstens `count`, je mindestens 90 m voneinander. Haengt sie hinter die Ruinen-Kreaturen an (Indizes bleiben stabil). Gibt die Zahl zurueck.
func generate_runners(seed_v: int, start: Vector2, count: int = 4) -> int:
	var cands: Array[Vector2] = []
	var extent := 560.0
	var step := 14.0
	var ox := -extent
	while ox <= extent:
		var oz := -extent
		while oz <= extent:
			var d := Vector2(ox - start.x, oz - start.y).length()
			if d >= R_HOME_MIN and terrain.above_water_at(ox, oz) >= 2.0 and slope_deg(terrain, ox, oz) >= R_HABITAT_DEG + 2.0 and slope_deg(terrain, ox, oz) <= 38.0:
				cands.append(Vector2(ox, oz))
			oz += step
		ox += step
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_v, 150])
	var pool: Array[Vector2] = []
	for c in cands:
		var d := (c - start).length()
		if d >= R_BAND_LO and d <= R_BAND_HI:
			pool.append(c)
	if pool.size() < count:
		pool = cands
	var chosen: Array[Vector2] = []
	var tries := 0
	while chosen.size() < count and not pool.is_empty() and tries < 400:
		tries += 1
		var c: Vector2 = pool[rng.randi() % pool.size()]
		var ok := true
		for o in chosen:
			if o.distance_to(c) < 90.0:
				ok = false
		if ok and ruins != null:
			for site in ruins.sites:
				if Vector2(site["pos"].x - c.x, site["pos"].z - c.y).length() < 40.0:
					ok = false
		if ok:
			chosen.append(c)
	for k in chosen.size():
		var c := chosen[k]
		var home := Vector3(c.x, terrain.height_at(c.x, c.y), c.y)
		var r2 := RandomNumberGenerator.new()
		r2.seed = hash([seed_v, 151, k])
		list.append({"kind": &"runner", "home": home, "pos": home, "yaw": r2.randf() * TAU, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": R_HP, "rng": r2, "respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "flat_t": 0.0, "lx": 0.0, "lz": 0.0, "jx": 0.0, "jz": 0.0})
	_rebuild()
	return chosen.size()

## T133: Daten fuer den Hub (creature_init): je Kreatur Heimat, Startpunkt, Blick und ein Begehbarkeitsraster (19 x 19 Zellen a 2 m um die Heimat: Land ueber Wasser,
## ebenes Gelaende, nicht in Ruinenmauern). Der Hub kennt kein Gelaende und bewegt die Kreaturen darauf.
const GRID_N := 19
const GRID_CELL := 2.0

func export_for_hub() -> Array:
	var out := []
	for cr in list:
		var home: Vector3 = cr["home"]
		var pos: Vector3 = cr["pos"]
		var e := {"hx": snappedf(home.x, 0.01), "hz": snappedf(home.z, 0.01), "x": snappedf(pos.x, 0.01), "z": snappedf(pos.z, 0.01), "yaw": snappedf(float(cr["yaw"]), 0.001), "grid": _walk_grid(home, is_runner(cr))}
		if is_runner(cr):
			e["kind"] = "runner"
		out.append(e)
	return out

func _walk_grid(home: Vector3, runner: bool = false) -> String:
	var s := ""
	for cz in GRID_N:
		for cx in GRID_N:
			var x := home.x + (float(cx) + 0.5 - GRID_N / 2.0) * GRID_CELL
			var z := home.z + (float(cz) + 0.5 - GRID_N / 2.0) * GRID_CELL
			var ok := terrain.above_water_at(x, z) >= 0.5
			if ok:
				var h := terrain.height_at(x, z)
				for d in [Vector2(GRID_CELL, 0), Vector2(-GRID_CELL, 0), Vector2(0, GRID_CELL), Vector2(0, -GRID_CELL)]:
					if absf(terrain.height_at(x + d.x, z + d.y) - h) > GRID_CELL * 1.0:
						ok = false   # steiler als 45 Grad
						break
			if ok and ruins != null:
				var q := ruins.push_out(Vector2(x, z), terrain.height_at(x, z), BODY_R, 1.0, 0.3)
				ok = q.distance_to(Vector2(x, z)) < 0.01
			# T150: beim Steinlaeufer bedeutet "2" begehbar und geneigt (>= R_FLAT_DEG), "1" begehbar und eben
			s += ("2" if runner and ok and slope_deg(terrain, x, z) >= R_FLAT_DEG else "1") if ok else "0"
	return s

## T133: Stand vom Hub: Eintraege [i, x, z, yaw, state, atk, hp]. `full`: alle sofort an die Stelle setzen (Beitritt, Wiederverbinden); sonst gleiten.
func apply_hub(entries: Array, full: bool = false) -> void:
	for e in entries:
		var i := int(e[0])
		if i < 0 or i >= list.size():
			continue
		var cr := list[i]
		var st := StringName(str(e[4]))
		var atk := StringName(str(e[5]))
		cr["tx"] = float(e[1])
		cr["tz"] = float(e[2])
		cr["yaw"] = float(e[3])
		if e.size() >= 9:   # T150: Landepunkt des Sprungs
			cr["lx"] = float(e[7])
			cr["lz"] = float(e[8])
		if atk != cr["atk"]:
			cr["at"] = 0.0
			if is_runner(cr) and atk == &"jump":
				cr["jx"] = float(e[9]) if e.size() >= 11 else cr["pos"].x   # Startpunkt vom Hub (gleich fuer alle Clients)
				cr["jz"] = float(e[10]) if e.size() >= 11 else cr["pos"].z
			if atk == &"windup":
				attack_started.emit(i)
			elif atk == &"strike" and Time.get_ticks_msec() - int(_dmg_ts.get(i, -10000)) > 400:
				_strike_pending[i] = 0.0
		cr["state"] = st
		cr["atk"] = atk
		cr["hp"] = int(e[6])
		if full or st == &"dead":
			cr["pos"] = Vector3(float(e[1]), terrain.height_at(float(e[1]), float(e[2])), float(e[2]))
	_sync()

## T133: Treffer-Ergebnis vom Hub (an alle in der Naehe): HP uebernehmen, Aufblitzen und Klang.
func on_hub_hit(i: int, hp: int, killed: bool, x: float, z: float, ducked: bool = false) -> void:
	if i < 0 or i >= list.size():
		return
	var cr := list[i]
	if ducked:   # T150: ausgewichen, nichts passiert
		cr["flash"] = 0.0
		dodged.emit(i)
		return
	cr["hp"] = hp
	cr["flash"] = FLASH_S
	if killed:
		cr["state"] = &"dead"
		cr["atk"] = &""
	else:
		cr["state"] = &"stun"
		cr["atk"] = &""
	cr["tx"] = x
	cr["tz"] = z
	_sync()
	_update_bars(_ppos)
	hit_landed.emit(i, killed, Vector3(x, terrain.height_at(x, z), z))

## T133: Der Hub meldet: Kreatur i hat MICH getroffen. Herz abziehen (Licht und Lebenspunkte kennt nur der Client).
func on_hub_damage(i: int, ppos: Vector3) -> void:
	_strike_pending.erase(i)
	_dmg_ts[i] = Time.get_ticks_msec()
	var blocked := i >= 0 and i < list.size() and shield_blocks(shield_up, player_yaw, ppos, list[i]["pos"])   # T149: die Entscheidung liegt beim Hub; das hier faengt nur eine Meldung ab, die vor dem Heben unterwegs war
	var amount := R_DAMAGE if i >= 0 and i < list.size() and is_runner(list[i]) else 1
	var hurt: bool = vitals != null and not blocked and not _in_light(Vector2(ppos.x, ppos.z)) and vitals.damage(amount)
	attack_struck.emit(i, hurt)

## T149: Blockt das Schild den Schlag einer Kreatur an `cpos`? Nur mit Schild oben und nur im Kegel vor dem Spieler (Blick = -Z, um yaw gedreht).
static func shield_blocks(up: bool, yaw: float, ppos: Vector3, cpos: Vector3) -> bool:
	if not up:
		return false
	var d := Vector2(cpos.x - ppos.x, cpos.z - ppos.z)
	if d.length() < 0.001:
		return true
	var f := Vector2(-sin(yaw), -cos(yaw))
	return d.normalized().dot(f) >= cos(deg_to_rad(SHIELD_HALF_DEG))

func alive_count() -> int:
	var c := 0
	for cr in list:
		if cr["state"] != &"dead":
			c += 1
	return c

# ---------------------------------------------------------------- Bewegung

func _in_light(p: Vector2) -> bool:
	for s in _sources:
		if Vector2(s["pos"].x - p.x, s["pos"].z - p.y).length() < s["r"]:
			return true
	return false

## Schritt von `from` nach `to` (xz): Revier, Licht, Wasser, Waende, Ruinenmauern, Staemme. Gibt die Zielposition oder (INF, INF).
func _try_step(cr: Dictionary, to: Vector2) -> Vector2:
	var from: Vector3 = cr["pos"]
	var home: Vector3 = cr["home"]
	var p := to
	if builder != null:
		p = builder.push_out(p, from.y, BODY_R, 1.0, 0.3)
	if ruins != null:
		p = ruins.push_out(p, from.y, BODY_R, 1.0, 0.3)
	if vegetation != null:
		p = vegetation.push_out(p, BODY_R)
	var off := p - Vector2(home.x, home.z)
	var rr := R_REVIER if is_runner(cr) else REVIER_R
	if off.length() > rr:
		p = Vector2(home.x, home.z) + off.normalized() * rr   # am Rand des Reviers entlang gleiten
	if _in_light(p) and not _in_light(Vector2(from.x, from.z)):
		return Vector2(INF, INF)   # nicht ins Licht hinein
	var h := terrain.height_at(p.x, p.y)
	var d := Vector2(p.x - from.x, p.y - from.z).length()
	if terrain.above_water_at(p.x, p.y) < 0.5 or absf(h - from.y) > maxf(d, 0.05) * 1.0 + 0.05:
		return Vector2(INF, INF)
	return p

func _walk(cr: Dictionary, ang: float, dist: float) -> bool:
	var pos: Vector3 = cr["pos"]
	var q := _try_step(cr, Vector2(pos.x + cos(ang) * dist, pos.z + sin(ang) * dist))
	if q.x == INF:
		return false
	cr["moved"] += Vector2(q.x - pos.x, q.y - pos.z).length()
	cr["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	cr["yaw"] = ang
	return true

## Zeit fortschreiben. `ppos` = Fusspunkt des Spielers (INF = kein Spieler), `sources` = Lichtquellen [{pos, r}].
func advance(dt: float, ppos: Vector3, sources: Array = []) -> void:
	_sources = sources
	_ppos = ppos
	if hub_mode:
		_advance_hub(dt, ppos)
		return
	var is_night := night >= NIGHT_ACTIVE
	for cr in list:
		cr["flash"] = maxf(float(cr["flash"]) - dt, 0.0)
		if cr["state"] == &"dead":
			cr["respawn"] -= dt
			if cr["respawn"] <= 0.0:
				_revive(cr)
			continue
		var pos: Vector3 = cr["pos"]
		cr["cd"] = maxf(cr["cd"] - dt, 0.0)
		var to_pl := Vector2(ppos.x - pos.x, ppos.z - pos.z)
		var dist := to_pl.length() if is_finite(ppos.x) else 1e9
		# aus dem Licht weichen (hat Vorrang vor allem)
		var here := Vector2(pos.x, pos.z)
		if _in_light(here):
			var best := Vector2.ZERO
			for s in _sources:
				var away := here - Vector2(s["pos"].x, s["pos"].z)
				if away.length() < s["r"]:
					best += away.normalized() if away.length() > 0.01 else Vector2.RIGHT
			if best != Vector2.ZERO:
				cr["pos"] = Vector3(pos.x + best.normalized().x * 3.0 * dt, pos.y, pos.z + best.normalized().y * 3.0 * dt)
				cr["pos"].y = terrain.height_at(cr["pos"].x, cr["pos"].z)
				cr["state"] = &"rest"
				cr["t"] = 0.5
				cr["atk"] = &""
				continue
		if cr["state"] == &"stun":
			cr["t"] -= dt
			if cr["t"] <= 0.0:
				cr["state"] = &"rest"
				cr["t"] = 1.0
			continue
		if is_runner(cr):
			_runner_step(i_of(cr), cr, dt, ppos, is_night, dist, to_pl)   # T150
			continue
		if cr["atk"] != &"":
			_attack_step(i_of(cr), cr, dt, ppos)
			continue
		var sight := SIGHT_NIGHT if is_night else SIGHT_DAY
		var chasing: bool = cr["state"] == &"chase"
		if dist < sight or (chasing and dist < LOSE):
			if cr["state"] != &"chase":
				cr["state"] = &"chase"
			var ang := atan2(to_pl.y, to_pl.x)
			cr["yaw"] = ang
			var spd := SPEED_CHASE_NIGHT if is_night else SPEED_CHASE_DAY
			if dist > ATTACK_R * 0.9:
				var moved := false
				for off in [0.0, 0.7, -0.7, 1.4, -1.4]:
					if _walk(cr, ang + off, spd * dt):
						moved = true
						break
			elif cr["cd"] <= 0.0 and vitals != null and not _in_light(Vector2(ppos.x, ppos.z)):
				cr["atk"] = &"windup"   # T100: erst Ausholen, der Treffer kommt am Ende
				cr["at"] = 0.0
				attack_started.emit(i_of(cr))
			continue
		if chasing:
			cr["state"] = &"rest"
			cr["t"] = 1.5
		# Streifen / Ruhen
		cr["t"] -= dt
		var rng: RandomNumberGenerator = cr["rng"]
		if cr["t"] <= 0.0:
			if cr["state"] == &"patrol":
				cr["state"] = &"rest"
				cr["t"] = (1.0 + rng.randf() * 2.0) if is_night else (6.0 + rng.randf() * 6.0)
			else:
				cr["state"] = &"patrol"
				cr["t"] = 2.0 + rng.randf() * 3.0
				var home: Vector3 = cr["home"]
				var off_home := here - Vector2(home.x, home.z)
				cr["yaw"] = atan2(-off_home.y, -off_home.x) if off_home.length() > REVIER_R * 0.8 else rng.randf() * TAU
		if cr["state"] == &"patrol":
			var sp := SPEED_NIGHT if is_night else SPEED_DAY
			if not _walk(cr, cr["yaw"], sp * dt):
				cr["yaw"] += 1.9
	_sync()
	_update_bars(ppos)

## T150: Ein Schritt des Steinlaeufers (lokale KI; der Hub spiegelt das in creature_sim.py). Ablauf: Verfolgen -> Ducken (R_WINDUP_S, zielt) -> Sprung
## (R_JUMP_S, feste Strecke min(Abstand, R_JUMP_DIST), Treffer bei der Landung) -> Erholung (R_RECOVER_S, verwundbar) -> Pause. Auf ebenem Boden
## (< R_FLAT_DEG) verliert er den Spieler nach R_LOSE_S und kehrt ins Revier zurueck (&"return").
func _runner_step(i: int, cr: Dictionary, dt: float, ppos: Vector3, is_night: bool, dist: float, to_pl: Vector2) -> void:
	var pos: Vector3 = cr["pos"]
	match cr["atk"]:
		&"windup":
			cr["at"] += dt
			if is_finite(ppos.x):
				cr["yaw"] = atan2(to_pl.y, to_pl.x)
			if cr["at"] >= R_WINDUP_S:
				var reach := minf(dist, R_JUMP_DIST) if is_finite(ppos.x) else R_JUMP_DIST
				var ang: float = cr["yaw"]
				cr["jx"] = pos.x
				cr["jz"] = pos.z
				cr["lx"] = pos.x + cos(ang) * reach
				cr["lz"] = pos.z + sin(ang) * reach
				cr["atk"] = &"jump"
				cr["at"] = 0.0
			return
		&"jump":
			cr["at"] += dt
			var t := clampf(float(cr["at"]) / R_JUMP_S, 0.0, 1.0)
			var x := lerpf(float(cr["jx"]), float(cr["lx"]), t)
			var z := lerpf(float(cr["jz"]), float(cr["lz"]), t)
			cr["pos"] = Vector3(x, terrain.height_at(x, z), z)
			if cr["at"] >= R_JUMP_S:
				var land := Vector3(float(cr["lx"]), 0.0, float(cr["lz"]))
				var near: bool = is_finite(ppos.x) and Vector2(ppos.x - land.x, ppos.z - land.z).length() <= R_HIT_R and not _in_light(Vector2(ppos.x, ppos.z))
				var blocked: bool = near and shield_blocks(shield_up, player_yaw, ppos, land)
				var hurt: bool = near and not blocked and vitals != null and vitals.damage(R_DAMAGE)
				cr["atk"] = &"recover"
				cr["at"] = 0.0
				cr["cd"] = R_CD
				attack_struck.emit(i, hurt)
			return
		&"recover":
			cr["at"] += dt
			if cr["at"] >= R_RECOVER_S:
				cr["atk"] = &""
				cr["at"] = 0.0
			return
	var home: Vector3 = cr["home"]
	var here := Vector2(pos.x, pos.z)
	var to_home := Vector2(home.x - pos.x, home.z - pos.z)
	if cr["state"] == &"return":
		if to_home.length() < 3.0:
			cr["state"] = &"rest"
			cr["t"] = 2.0
			cr["flat_t"] = 0.0
		else:
			_walk(cr, atan2(to_home.y, to_home.x), (R_SPEED_NIGHT if is_night else R_SPEED_DAY) * dt)
		return
	var sight := R_SIGHT_NIGHT if is_night else R_SIGHT_DAY
	var chasing: bool = cr["state"] == &"chase"
	if dist < sight or (chasing and dist < LOSE):
		cr["state"] = &"chase"
		var ang := atan2(to_pl.y, to_pl.x)
		cr["yaw"] = ang
		if slope_deg(terrain, pos.x, pos.z) < R_FLAT_DEG:
			cr["flat_t"] += dt
			if cr["flat_t"] >= R_LOSE_S:
				cr["state"] = &"return"   # verliert den Spieler auf glattem Boden
				cr["flat_t"] = 0.0
				return
		else:
			cr["flat_t"] = 0.0
		if dist <= R_JUMP_FROM:
			if cr["cd"] <= 0.0 and vitals != null and not _in_light(Vector2(ppos.x, ppos.z)):
				cr["atk"] = &"windup"
				cr["at"] = 0.0
				attack_started.emit(i)
			return
		var spd := R_SPEED_NIGHT if is_night else R_SPEED_DAY
		for off in [0.0, 0.7, -0.7, 1.4, -1.4]:
			if _walk(cr, ang + off, spd * dt):
				break
		return
	if chasing:
		cr["state"] = &"rest"
		cr["t"] = 1.5
	cr["flat_t"] = 0.0
	cr["t"] -= dt
	var rng: RandomNumberGenerator = cr["rng"]
	if cr["t"] <= 0.0:
		if cr["state"] == &"patrol":
			cr["state"] = &"rest"
			cr["t"] = (1.0 + rng.randf() * 2.0) if is_night else (6.0 + rng.randf() * 6.0)
		else:
			cr["state"] = &"patrol"
			cr["t"] = 2.0 + rng.randf() * 3.0
			cr["yaw"] = atan2(to_home.y, to_home.x) if to_home.length() > R_REVIER * 0.8 else rng.randf() * TAU
	if cr["state"] == &"patrol":
		if not _walk(cr, cr["yaw"], (SPEED_NIGHT if is_night else SPEED_DAY) * dt):
			cr["yaw"] += 1.9

## T133: Anzeige im Hub-Betrieb: zu den vom Hub gemeldeten Stellen gleiten (kein Sprung groesser als HUB_SPEED * dt), Angriffsphasen laufen mit.
func _advance_hub(dt: float, ppos: Vector3) -> void:
	for i in list.size():
		var cr := list[i]
		cr["flash"] = maxf(float(cr["flash"]) - dt, 0.0)
		if cr["state"] == &"dead":
			continue
		if is_runner(cr) and cr["atk"] == &"jump":   # T150: Sprung aus Start und Landepunkt (vom Hub), nicht gleiten
			cr["at"] += dt
			var jt := clampf(float(cr["at"]) / R_JUMP_S, 0.0, 1.0)
			var jx := lerpf(float(cr["jx"]), float(cr["lx"]), jt)
			var jz := lerpf(float(cr["jz"]), float(cr["lz"]), jt)
			cr["pos"] = Vector3(jx, terrain.height_at(jx, jz), jz)
			continue
		if cr.has("tx"):
			var pos: Vector3 = cr["pos"]
			var to := Vector2(float(cr["tx"]) - pos.x, float(cr["tz"]) - pos.z)
			var step := minf(to.length(), HUB_SPEED * dt)
			if to.length() > 0.001:
				var q := Vector2(pos.x, pos.z) + to.normalized() * step
				cr["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
		if cr["atk"] != &"":
			cr["at"] += dt
	for i in _strike_pending.keys():
		_strike_pending[i] += dt
		if _strike_pending[i] > 0.25:   # der Hub hat keinen Treffer auf mich gemeldet: daneben (oder ein anderer Spieler war das Ziel)
			_strike_pending.erase(i)
			attack_struck.emit(i, false)
	_sync()
	_update_bars(ppos)

func i_of(cr: Dictionary) -> int:
	return list.find(cr)

## T100: Angriffsphasen fortschreiben. Ausholen: der Gegner bleibt stehen und dreht sich zum Spieler; am Ende faellt der Schlag (Treffer nur, wenn der
## Spieler dann noch in Reichweite und nicht im Licht ist). Danach Zuschlagen (Nachschwung) und Erholen, dann Angriffspause.
func _attack_step(i: int, cr: Dictionary, dt: float, ppos: Vector3) -> void:
	cr["at"] += dt
	match cr["atk"]:
		&"windup":
			if is_finite(ppos.x):
				cr["yaw"] = atan2(ppos.z - cr["pos"].z, ppos.x - cr["pos"].x)
			if cr["at"] >= WINDUP_S:
				var near: bool = is_finite(ppos.x) and Vector2(ppos.x - cr["pos"].x, ppos.z - cr["pos"].z).length() <= ATTACK_R * STRIKE_REACH and not _in_light(Vector2(ppos.x, ppos.z))
				var blocked := near and shield_blocks(shield_up, player_yaw, ppos, cr["pos"])   # T149
				var hurt: bool = near and not blocked and vitals != null and vitals.damage(1)
				cr["atk"] = &"strike"
				cr["at"] = 0.0
				cr["cd"] = ATTACK_CD
				attack_struck.emit(i, hurt)
		&"strike":
			if cr["at"] >= STRIKE_S:
				cr["atk"] = &"recover"
				cr["at"] = 0.0
		&"recover":
			if cr["at"] >= RECOVER_S:
				cr["atk"] = &""
				cr["at"] = 0.0

## Neigung (rad um die Querachse; + = Kopf nach hinten, - = nach vorn) und Streckung der Kreatur i im Angriff.
func attack_pose(i: int) -> Vector2:
	var cr := list[i]
	var at: float = cr["at"]
	match cr["atk"]:
		&"windup":
			return Vector2(LEAN_BACK * smoothstep(0.0, 1.0, at / WINDUP_S), 0.0)
		&"strike":
			var k := clampf(at / STRIKE_S, 0.0, 1.0)
			return Vector2(lerpf(LEAN_BACK, -LEAN_FWD, k), STRETCH * k)
		&"recover":
			var k2 := smoothstep(0.0, 1.0, clampf(at / RECOVER_S, 0.0, 1.0))
			return Vector2(lerpf(-LEAN_FWD, 0.0, k2), STRETCH * (1.0 - k2))
	return Vector2.ZERO

func _revive(cr: Dictionary) -> void:
	var home: Vector3 = cr["home"]
	var off := 0.0 if is_runner(cr) else 5.0
	cr["pos"] = Vector3(home.x + off, terrain.height_at(home.x + off, home.z), home.z)
	cr["hp"] = max_hp(cr)
	cr["flash"] = 0.0
	cr["state"] = &"rest"
	cr["atk"] = &""
	cr["t"] = 2.0
	cr["cd"] = 1.0

## Alle Kreaturen beruhigen (nach Ohnmacht).
func calm() -> void:
	for cr in list:
		if cr["state"] != &"dead":
			cr["state"] = &"rest"
			cr["atk"] = &""
			cr["t"] = 3.0
			cr["cd"] = 2.0

# ---------------------------------------------------------------- Kampf

## Treffer auf Kreatur i. Gibt true, wenn sie dadurch erledigt wurde. damage <= 0 (leere Hand) bewirkt nichts.
func hit(i: int, damage: int, from: Vector3 = Vector3(INF, 0, INF)) -> bool:
	var cr := list[i]
	if damage <= 0 or cr["state"] == &"dead":
		return false
	if is_runner(cr) and cr["atk"] != &"recover" and cr["state"] != &"stun" and (cr["rng"] as RandomNumberGenerator).randf() < R_DODGE:
		dodged.emit(i)   # T150: ausgewichen (nur in Erholung oder benommen trifft jeder Hieb)
		return false
	cr["hp"] -= damage
	cr["flash"] = FLASH_S
	if cr["hp"] <= 0:
		cr["state"] = &"dead"
		cr["atk"] = &""
		cr["respawn"] = RESPAWN_S
		_sync()
		hit_landed.emit(i, true, cr["pos"])
		return true
	# zurueckgestossen und kurz benommen
	var before: Vector3 = cr["pos"]
	var away := Vector2(cr["pos"].x - from.x, cr["pos"].z - from.z) if is_finite(from.x) else Vector2.ZERO
	var ang: float = atan2(away.y, away.x) if away.length() > 0.01 else float(cr["yaw"]) + PI
	_walk(cr, ang, KNOCKBACK)
	cr["state"] = &"stun"
	cr["atk"] = &""   # T100: ein Treffer unterbricht den Angriff
	cr["t"] = STUN_S
	cr["kb"] = Vector2(cr["pos"].x - before.x, cr["pos"].z - before.z).length()   # tatsaechlicher Rueckstoss (m)
	_sync()
	_update_bars(_ppos)
	hit_landed.emit(i, false, cr["pos"])
	return false

## Aufhellung 0..1 (1 = gerade getroffen) fuer das Zeichnen.
func flash_level(i: int) -> float:
	return clampf(float(list[i]["flash"]) / FLASH_S, 0.0, 1.0)

## Lebensanzeige sichtbar? (lebt und Spieler naeher als BAR_R)
func bar_visible(i: int) -> bool:
	return i < _bars.size() and _bars[i].visible

func _update_bars(ppos: Vector3) -> void:
	for i in list.size():
		if i >= _bars.size():
			break
		var cr := list[i]
		var b := _bars[i]
		var near: bool = cr["state"] != &"dead" and is_finite(ppos.x) and Vector2(ppos.x - cr["pos"].x, ppos.z - cr["pos"].z).length() <= BAR_R
		b.visible = near
		if near:
			b.position = (cr["pos"] as Vector3) + Vector3(0, 1.5 if is_runner(cr) else 2.35, 0)
			(b.material_override as ShaderMaterial).set_shader_parameter("frac", clampf(float(cr["hp"]) / max_hp(cr), 0.0, 1.0))

## Hieb des Spielers aus `origin` in Richtung `dir` (normiert): trifft die naechste Kreatur in REACH und im Winkel. Gibt deren Index oder -1.
func player_strike(origin: Vector3, dir: Vector3, damage: int) -> int:
	if damage <= 0:
		return -1   # leere Hand: kein Schaden
	var best := -1
	var best_d := REACH
	for i in list.size():
		var cr := list[i]
		if cr["state"] == &"dead":
			continue
		var c: Vector3 = (cr["pos"] as Vector3) + Vector3(0, 0.5 if is_runner(cr) else 0.8, 0)
		var to := c - origin
		var d := to.length()
		if d > best_d or d < 0.01:
			continue
		if to.normalized().dot(dir) < REACH_COS:
			continue
		best = i
		best_d = d
	if best >= 0:
		if hub_mode:
			strike_request.emit(best, damage)   # T133: der Hub entscheidet (Reichweite, Schaden) und verteilt HP und Erlegen an alle
		else:
			hit(best, damage, origin)
	return best

# ---------------------------------------------------------------- Zeichnen

func _rebuild() -> void:
	if _mi != null:
		_mi.queue_free()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh()
	mm.use_custom_data = true
	mm.instance_count = list.size()
	_mi = MultiMeshInstance3D.new()
	_mi.name = "Creatures"
	_mi.multimesh = mm
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	add_child(_mi)
	if _mr != null:
		_mr.queue_free()
	var mr := MultiMesh.new()   # T150: Steinlaeufer mit eigenem Netz
	mr.transform_format = MultiMesh.TRANSFORM_3D
	mr.mesh = _runner_mesh()
	mr.use_custom_data = true
	mr.instance_count = list.size()
	_mr = MultiMeshInstance3D.new()
	_mr.name = "Runners"
	_mr.multimesh = mr
	_mr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mr.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	add_child(_mr)
	for b in _bars:
		b.queue_free()
	_bars.clear()
	for i in list.size():
		var q := QuadMesh.new()
		q.size = Vector2(BAR_W, BAR_H)
		var bi := MeshInstance3D.new()
		bi.name = "Bar%d" % i
		bi.mesh = q
		var sm := ShaderMaterial.new()
		sm.shader = _bar_shader()
		sm.set_shader_parameter("segs", float(max_hp(list[i])) / 2.0)   # ein Abschnitt = ein Axttreffer
		bi.material_override = sm
		bi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bi.visible = false
		add_child(bi)
		_bars.append(bi)
	_sync()

func _sync() -> void:
	if _mi == null:
		return
	var mm := _mi.multimesh
	var mr := _mr.multimesh if _mr != null else null
	var zero := Basis.IDENTITY.scaled(Vector3.ZERO)
	for i in list.size():
		var cr := list[i]
		var fl := Color(clampf(float(cr["flash"]) / FLASH_S, 0.0, 1.0), 0, 0, 0)
		mm.set_instance_custom_data(i, fl)
		if mr != null:
			mr.set_instance_custom_data(i, fl)
		var runner := is_runner(cr)
		if cr["state"] == &"dead":
			mm.set_instance_transform(i, Transform3D(zero, cr["pos"]))
			if mr != null:
				mr.set_instance_transform(i, Transform3D(zero, cr["pos"]))
			continue
		var ang: float = cr["yaw"]
		var theta := atan2(-cos(ang), -sin(ang))
		if runner:
			mm.set_instance_transform(i, Transform3D(zero, cr["pos"]))
			var squash := 1.0
			var lift := 0.0
			match cr["atk"]:
				&"windup":
					squash = lerpf(1.0, 0.65, clampf(float(cr["at"]) / R_WINDUP_S, 0.0, 1.0))
				&"jump":
					var jt := clampf(float(cr["at"]) / R_JUMP_S, 0.0, 1.0)
					lift = R_JUMP_ARC * 4.0 * jt * (1.0 - jt)
					squash = 1.12
				&"recover":
					squash = lerpf(0.8, 1.0, clampf(float(cr["at"]) / R_RECOVER_S, 0.0, 1.0))
			if mr != null:
				mr.set_instance_transform(i, Transform3D(Basis(Vector3.UP, theta) * Basis.from_scale(Vector3(1.0, squash, 1.0)), (cr["pos"] as Vector3) + Vector3(0, lift, 0)))
			continue
		if mr != null:
			mr.set_instance_transform(i, Transform3D(zero, cr["pos"]))
		var sway := sin(float(Time.get_ticks_msec()) * 0.004 + float(i)) * 0.04 if cr["state"] == &"patrol" or cr["state"] == &"chase" else 0.0
		var pose := attack_pose(i)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.BACK, sway) * Basis(Vector3.RIGHT, pose.x) * Basis.from_scale(Vector3(1.0, 1.0 + pose.y, 1.0)), cr["pos"]))

## T150: Steinlaeufer: niedriger, langer Vierbeiner aus grauem Fels, Kopf vorn (-Z), gelbe Augen.
static func _runner_mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var rock := Color(0.42, 0.41, 0.40)
	var dark := Color(0.28, 0.27, 0.27)
	Ruins._add_box(verts, norms, cols, idx, Vector3(0, 0.62, 0.05), Vector3(0.62, 0.55, 1.15), rock)
	Ruins._add_box(verts, norms, cols, idx, Vector3(0, 0.95, 0.15), Vector3(0.44, 0.16, 0.8), rock.lightened(0.12))   # Rueckenplatte
	Ruins._add_box(verts, norms, cols, idx, Vector3(0, 0.72, -0.72), Vector3(0.38, 0.36, 0.42), rock.darkened(0.08))   # Kopf
	for lx in [-0.24, 0.24]:
		for lz in [-0.35, 0.45]:
			Ruins._add_box(verts, norms, cols, idx, Vector3(lx, 0.17, lz), Vector3(0.16, 0.34, 0.16), dark)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = _body_shader()
	m.surface_set_material(0, mat)
	var ev := PackedVector3Array()
	var en := PackedVector3Array()
	var ec := PackedColorArray()
	var ei := PackedInt32Array()
	for ex in [-0.1, 0.1]:
		Ruins._add_box(ev, en, ec, ei, Vector3(ex, 0.78, -0.94), Vector3(0.07, 0.06, 0.04), Color(1.0, 0.85, 0.2))
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = ev
	arr2[Mesh.ARRAY_NORMAL] = en
	arr2[Mesh.ARRAY_COLOR] = ec
	arr2[Mesh.ARRAY_INDEX] = ei
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.vertex_color_use_as_albedo = true
	m.surface_set_material(1, emat)
	return m

static func _mesh() -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var skin := Color(0.06, 0.06, 0.09)
	Ruins._add_box(verts, norms, cols, idx, Vector3(0, 0.95, 0), Vector3(0.7, 1.1, 0.45), skin)
	Ruins._add_box(verts, norms, cols, idx, Vector3(0, 1.72, -0.05), Vector3(0.42, 0.42, 0.42), skin.lightened(0.05))
	Ruins._add_box(verts, norms, cols, idx, Vector3(-0.47, 0.85, 0.0), Vector3(0.16, 1.0, 0.16), skin)
	Ruins._add_box(verts, norms, cols, idx, Vector3(0.47, 0.85, 0.0), Vector3(0.16, 1.0, 0.16), skin)
	for lx in [-0.18, 0.18]:
		Ruins._add_box(verts, norms, cols, idx, Vector3(lx, 0.2, 0.0), Vector3(0.22, 0.4, 0.25), skin)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := ShaderMaterial.new()
	mat.shader = _body_shader()
	m.surface_set_material(0, mat)
	# Augen: leuchtend, unbeleuchtet (zweite Flaeche)
	var ev := PackedVector3Array()
	var en := PackedVector3Array()
	var ec := PackedColorArray()
	var ei := PackedInt32Array()
	for ex in [-0.1, 0.1]:
		Ruins._add_box(ev, en, ec, ei, Vector3(ex, 1.76, -0.27), Vector3(0.08, 0.06, 0.04), Color(1.0, 0.6, 0.15))
	var arr2 := []
	arr2.resize(Mesh.ARRAY_MAX)
	arr2[Mesh.ARRAY_VERTEX] = ev
	arr2[Mesh.ARRAY_NORMAL] = en
	arr2[Mesh.ARRAY_COLOR] = ec
	arr2[Mesh.ARRAY_INDEX] = ei
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
	var emat := StandardMaterial3D.new()
	emat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	emat.vertex_color_use_as_albedo = true
	m.surface_set_material(1, emat)
	return m

## Koerper: Vertexfarbe, bei einem Treffer (INSTANCE_CUSTOM.x = Aufhellung 0..1) hell und leuchtend.
static func _body_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
varying float flash;
void vertex() { flash = INSTANCE_CUSTOM.x; }
void fragment() {
	ALBEDO = mix(COLOR.rgb, vec3(0.9, 0.75, 0.65), flash * 0.85);
	EMISSION = vec3(1.0, 0.7, 0.55) * flash * 0.7;
	ROUGHNESS = 1.0;
}
"""
	return sh

## Lebensanzeige: Quad, das zur Kamera zeigt; links rot bis `frac`, rechts dunkel, Teilstriche je `segs`.
static func _bar_shader() -> Shader:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled;
uniform float frac = 1.0;
uniform float segs = 3.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float edge = (UV.y < 0.14 || UV.y > 0.86 || UV.x < 0.02 || UV.x > 0.98) ? 1.0 : 0.0;
	float gap = fract(UV.x * segs);
	float tick = (gap < 0.03 || gap > 0.97) ? 1.0 : 0.0;
	vec3 col = UV.x <= frac ? vec3(0.9, 0.12, 0.1) : vec3(0.18, 0.04, 0.04);
	col = mix(col, vec3(0.02), max(edge, tick));
	ALBEDO = col;
}
"""
	return sh

## Lichtquellen aus Spieler (Fackel in der Hand) und gebauten Lampen: [{pos, r}].
static func light_sources(hand: HandTool, ppos: Vector3, bld: Builder) -> Array:
	var out := []
	if hand != null and hand.light_energy() > 0.05:
		out.append({"pos": ppos, "r": LIGHT_R})
	if bld != null:
		for p in bld.pieces:
			var r := Recipes.find(p["id"])
			if r.has("light") and bld.light_energy(p["uid"]) > 0.05:
				out.append({"pos": p["pos"], "r": minf(LIGHT_R, float(r["light"]["range"]) * 0.6)})
	return out

func _process(delta: float) -> void:
	if vitals != null:
		vitals.advance(delta)
	var pp := player.global_position if player != null else Vector3(INF, 0, INF)
	advance(delta, pp, light_sources(hand, pp, builder) if player != null else [])
