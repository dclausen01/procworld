class_name Wildlife
extends Node3D

## T58: Wildtiere (Rehe und Hasen). Rein atmosphaerisch: kein Kampf, kein Loot, keine Kollision mit dem Spieler.
## Verteilung deterministisch aus Seed und Gelaende: Raster zu CELL m, je Zelle Wuerfel aus (Seed, Zelle) fuer Art, Gruppe und Versatz;
## Lebensraum = Land mit MIN_ABOVE_WATER m ueber dem Wasser, unter der Baumgrenze, flach (MAX_SLOPE). Rehe an Waldraendern (Baeume im
## 3x3-Zellblock), Hasen auf offenen Wiesen. Verhalten: Grasen (Stehen), langsames Umherlaufen im Revier, Flucht vor dem Spieler.
## Gezeichnet als je ein MultiMesh pro Art (zwei Draw-Calls insgesamt), ohne Sichtweite (Lehre aus T39: alle Tiere sind ueberall zu sehen).
## Alle Tiere werden simuliert, auch weit vom Spieler (Kosten gering, siehe Bericht); die Zeit laeuft nur ueber advance(dt, spieler).

const CELL := 30.0
const MIN_ABOVE_WATER := 3.0     ## Lebensraum: mindestens so hoch ueber dem Wasser
const MAX_ABOVE_WATER := 90.0    ## ... und hoechstens so hoch (Schneegipfel, Fels bleiben frei)
const MAX_SLOPE := 0.45          ## Lebensraum: Hangneigung (Hoehe je Meter, Abstand 2 m)
const STEP_SLOPE := 0.9          ## ein Schritt darf hoechstens so steil sein
const WATER_MARGIN := 0.8        ## Tiere betreten nur Boden mit dieser Hoehe ueber dem Wasser (kein Waten)
const BODY_R := 0.3              ## T148: kleinere Form (Schulter 0,72 m)
const SPECIES := {
	&"deer": {"walk": 1.4, "flee": 9.0, "flee_r": 16.0, "calm_r": 28.0, "home_r": 14.0, "hop": 0.0, "scale": 1.0},
	&"hare": {"walk": 1.0, "flee": 7.5, "flee_r": 10.0, "calm_r": 20.0, "home_r": 9.0, "hop": 0.22, "scale": 1.0},
}
## T481: Tiere im Umkreis `r` werden LURE_S lang aufmerksam (Floete).
func lure(at: Vector3, r := 12.0, secs := 10.0) -> void:
	for a in animals:
		var q: Vector3 = a["pos"]
		if Vector2(q.x - at.x, q.z - at.z).length() <= r:
			a["lure"] = secs

## T86: Weiche Bewegung. `facing` dreht gedaempft zur Laufrichtung (TURN_RATE rad/s; bei 60 Bildern/s ~4,8 Grad je Bild), gelaufen wird entlang `facing`.
## Beim Laufen hebt und senkt sich der Koerper (BOB m, Hase: `hop`) und neigt sich leicht (PITCH rad) im Schritttakt `phase`; `bob` blendet in BOB_BLEND s ein/aus, im Stand ist alles 0.
## Takt (Schritte je Sekunde) = Phasenrate / PI (|sin| hat die Periode PI): Gehen 8 rad/s, Flucht 14 rad/s.
const TURN_RATE := 5.0
const BOB := {&"deer": 0.05, &"hare": 0.0}
const PITCH := {&"deer": 0.05, &"hare": 0.0}
const BOB_BLEND := 0.25
const GAIT_WALK := 8.0
const GAIT_FLEE := 14.0
const LOD_DIST := 120.0          ## weiter vom Spieler entfernte Tiere werden nur jedes LOD_EVERY-te Mal fortgeschrieben (mit der gesammelten Zeit)
const LOD_EVERY := 4
const FLEE_ANGLES := [0.0, 0.6, -0.6, 1.2, -1.2, 1.8, -1.8, 2.4, -2.4]   ## Ausweichwinkel (rad) um die Wegrichtung
## T178: Rehe wanderten ans Wasser und blieben dort. (1) Nach einer Flucht wird das Revier nur noch neu gesetzt, wenn der Punkt mindestens HOME_SHORE_M vom
## Wasser liegt (sonst bleibt das alte) - vorher rueckte es bei jeder Flucht zum See hin weiter (Ratsche). (2) Laufen mit Zielpunkt im Revier auf Land
## (above_water_at >= TARGET_ABOVE) statt einer Blickrichtung; scheitert ein Schritt, werden WALK_DODGE probiert, erst dann ein neues Ziel gewuerfelt
## (vorher: 1,9 rad Drehung in jedem Bild = Kreisen am Ufer).
const HOME_SHORE_M := 25.0
const TARGET_ABOVE := 1.0
const WALK_DODGE := [0.0, 0.5236, -0.5236, 1.0472, -1.0472, 1.5708]   ## gerade + 5 Ausweichwinkel (+-30, +-60, 90 Grad)
const ARRIVE_M := 0.8

var terrain: HeightField
var vegetation: Vegetation
var builder: Builder
var ruins: Ruins
var player: Node3D   ## optional: Spieler (sonst Kamera minus Augenhoehe)
var seed_value := 0
## Je Tier: {sp, pos: Vector3, yaw (rad, Laufrichtung in der xz-Ebene), state (&"idle"/&"walk"/&"flee"), t (Restzeit des Zustands s),
##   home: Vector2, rng, phase (Hopsphase)}
var animals: Array[Dictionary] = []
var _tree_cells := {}
var _tick := 0
var _mm := {}   ## Art -> MultiMeshInstance3D
var _idx := {}  ## Art -> Array von Tier-Indizes

func setup(field: HeightField, veg: Vegetation = null, bld: Builder = null, ru: Ruins = null) -> void:
	terrain = field
	vegetation = veg
	builder = bld
	ruins = ru

## T152: Pfeiltreffer: das Tier flieht vor `from` (Wildtiere haben kein Leben: kein Tod, kein Loot). Gibt true, wenn es das Tier gibt.
var scared := 0   ## Zahl der Pfeiltreffer (Pruefstand)
const SCARE_S := 4.0   ## so lange flieht ein getroffenes Tier vom Schuetzen weg, auch wenn der weit weg steht
func scare(i: int, from: Vector3) -> bool:
	if i < 0 or i >= animals.size():
		return false
	var a: Dictionary = animals[i]
	a["state"] = &"flee"
	a["scared_t"] = SCARE_S
	a["scared_from"] = Vector2(from.x, from.z)
	scared += 1
	return true

# ---------------------------------------------------------------- Verteilung

static func _h(seed_v: int, a: int, b: int, salt: int) -> float:
	var h := (seed_v * 2654435761) ^ (a * 73856093) ^ (b * 19349663) ^ (salt * 83492791)
	h = (h ^ (h >> 15)) * 2246822519
	h = (h ^ (h >> 13)) * 3266489917
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0

func _slope(x: float, z: float) -> float:
	var dx := terrain.plan_height_at(x + 1.0, z) - terrain.plan_height_at(x - 1.0, z)
	var dz := terrain.plan_height_at(x, z + 1.0) - terrain.plan_height_at(x, z - 1.0)
	return Vector2(dx, dz).length() * 0.5

## Geeigneter Lebensraum an (x, z)?
func habitat(x: float, z: float) -> bool:
	var half := terrain.config.size_m * 0.5 - 6.0
	if absf(x) > half or absf(z) > half:
		return false
	var aw := terrain.above_water_at(x, z)
	if aw < MIN_ABOVE_WATER or terrain.plan_height_at(x, z) > terrain.water_level + MAX_ABOVE_WATER:
		return false
	return _slope(x, z) <= MAX_SLOPE

func _trees_near(x: float, z: float) -> bool:
	var cx := floori(x / CELL)
	var cz := floori(z / CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if _tree_cells.has(Vector2i(cx + dx, cz + dz)):
				return true
	return false

## Verteilt die Tiere neu (loescht vorhandene). Gibt die Zahl zurueck.
## T93: `window_r` > 0 (grosse Welten): nur Zellen im Umkreis um `center` (xz); Tiere ausserhalb gibt es erst, wenn der Spieler dort hinkommt
## (Wildlife._process zentriert das Fenster neu, sobald der Spieler WINDOW_RECENTER vom Mittelpunkt entfernt ist).
const WINDOW_RECENTER := 700.0
var window_center := Vector2.ZERO
var window_r := 0.0

var _home_memo := {}   ## T178 Nachtrag: Vector3i(cx, cz, k) -> Reh-Reviermitte (INF: keine), gilt fuer _memo_seed
var _memo_seed := 0
var _memo_terrain: HeightField = null

func generate(seed_v: int, center := Vector2.ZERO, radius := 0.0) -> int:
	if seed_v != _memo_seed or terrain != _memo_terrain:
		_home_memo.clear()
		_memo_seed = seed_v
		_memo_terrain = terrain
	seed_value = seed_v
	window_center = center
	window_r = radius
	animals.clear()
	_tree_cells.clear()
	if vegetation != null:
		for t in vegetation.tree_xf:
			_tree_cells[Vector2i(floori(t.origin.x / CELL), floori(t.origin.z / CELL))] = true
	var n := int(floor(terrain.config.size_m / CELL))
	var c0 := -n / 2
	var zr := Vector2i(c0, c0 + n)
	var xr := Vector2i(c0, c0 + n)
	if radius > 0.0:
		xr = Vector2i(maxi(c0, floori((center.x - radius) / CELL)), mini(c0 + n, ceili((center.x + radius) / CELL)))
		zr = Vector2i(maxi(c0, floori((center.y - radius) / CELL)), mini(c0 + n, ceili((center.y + radius) / CELL)))
	for cz in range(zr.x, zr.y):
		for cx in range(xr.x, xr.y):
			var x := (float(cx) + _h(seed_v, cx, cz, 1)) * CELL
			var z := (float(cz) + _h(seed_v, cx, cz, 2)) * CELL
			if not habitat(x, z):
				continue
			var forest := _trees_near(x, z)
			var roll := _h(seed_v, cx, cz, 3)
			var sp: StringName = &""
			if forest:
				sp = &"deer" if roll < 0.35 else (&"hare" if roll < 0.50 else &"")
			else:
				sp = &"hare" if roll < 0.40 else (&"deer" if roll < 0.46 else &"")
			if sp == &"":
				continue
			var group := 1 + int(_h(seed_v, cx, cz, 4) * (3.0 if sp == &"deer" else 2.0))
			for k in group:
				var gx := x + (_h(seed_v, cx, cz, 10 + k) - 0.5) * 6.0 * (1.0 if k > 0 else 0.0)
				var gz := z + (_h(seed_v, cx, cz, 20 + k) - 0.5) * 6.0 * (1.0 if k > 0 else 0.0)
				if not habitat(gx, gz):
					continue
				if sp == &"deer":   # T178 Nachtrag: Reh-Revier nicht am Ufer anlegen (Ergebnis je Zelle gemerkt: das Fenster der grossen Welt erzeugt dieselben Zellen neu)
					var key := Vector3i(cx, cz, k)
					if not _home_memo.has(key):
						_home_memo[key] = Vector2(gx, gz) if _dry_around(gx, gz) else _inland_home(gx, gz)
					var moved: Vector2 = _home_memo[key]
					if moved == Vector2(INF, INF):
						continue
					gx = moved.x
					gz = moved.y
				var rng := RandomNumberGenerator.new()
				rng.seed = hash([seed_v, cx, cz, k])
				animals.append({"sp": sp, "pos": Vector3(gx, terrain.plan_height_at(gx, gz), gz), "yaw": rng.randf() * TAU, "state": &"idle", "t": 1.0 + rng.randf() * 4.0,
					"home": Vector2(gx, gz), "rng": rng, "phase": rng.randf() * TAU})
	_rebuild_multimeshes()
	return animals.size()

func count(sp: StringName) -> int:
	var c := 0
	for a in animals:
		if a["sp"] == sp:
			c += 1
	return c

# ---------------------------------------------------------------- Verhalten

## T178: Abstand zum naechsten Wasser (Land mit weniger als WATER_MARGIN ueber dem Wasser) in Ringen von 2 m bis `max_r`; max_r + 1, wenn keins in Reichweite.
func shore_dist(x: float, z: float, max_r := HOME_SHORE_M + 5.0) -> float:
	if terrain.above_water_at(x, z) < WATER_MARGIN:
		return 0.0
	var r := 2.0
	while r <= max_r:
		var n := maxi(12, int(r * 1.2))   # T178 Nachtrag: dichter (hoechstens ~5 m Bogen), sonst schluepften schmale Buchten durch
		for k in n:
			var a := TAU * k / n
			if terrain.above_water_at(x + cos(a) * r, z + sin(a) * r) < WATER_MARGIN:
				return r
		r += 2.0
	return max_r + 1.0

## T178: taugt (x, z) als Reviermitte? Auf Land und mindestens HOME_SHORE_M vom Wasser.
func home_ok(x: float, z: float) -> bool:
	return terrain.above_water_at(x, z) >= TARGET_ABOVE and shore_dist(x, z, HOME_SHORE_M) > HOME_SHORE_M

## T178 Nachtrag: naechster Lebensraum-Punkt mit mindestens HOME_SHORE_M Uferabstand (Ringe zu 6 m bis 60 m, 12 Richtungen, fest) oder INF.
## Vorher lagen Reh-Reviere ab Erzeugung 4-7 m vom Wasser (habitat verlangt nur Hoehe ueber dem Wasser); die Rehe kehrten nach jeder Flucht dorthin zurueck.
## Beim Erzeugen guenstig (Segmentwechsel im Hauptthread): _dry_around statt shore_dist; ein Punkt im Abstand r vom Ausgangspunkt hat hoechstens
## d0 + r Uferabstand, die Suche beginnt daher erst bei r >= HOME_SHORE_M - d0 (d0 grob, in 5-m-Ringen).
## Nur die fuenf Richtungen vom Wasser weg (Gegenrichtung des ersten Wassertreffers, +-30, +-60 Grad); erster Ring 5 m ueber der Schranke (d0 ist ein 5-m-Ringwert).
func _inland_home(x: float, z: float) -> Vector2:
	var d0 := _shore_coarse(x, z)
	var away := _water_ang + PI
	var r := maxf(6.0, ceilf((HOME_SHORE_M + 5.0 - d0) / 6.0) * 6.0)
	while r <= 60.0:
		for k in 5:
			var step := (k + 1) / 2 * (1 if k % 2 == 1 else -1)   # 0, +1, -1, +2, -2, ...
			var p := Vector2(x, z) + Vector2.from_angle(away + step * TAU / 12.0) * r
			if habitat(p.x, p.y) and _dry_around(p.x, p.y):
				return p
		r += 6.0
	return Vector2(INF, INF)

## T178 Nachtrag: kein Wasser bis HOME_SHORE_M? Fuenf Ringe zu 5 m, versetzt, Bogenabstand hoechstens ~7 m (kleinste Seen ~14 m breit, LakeMap.MIN_AREA_M2,
## keine Fluesse): 70 Abfragen statt ~300 fuer shore_dist.
const _DRY_RINGS := [[5.0, 6], [10.0, 10], [15.0, 14], [20.0, 18], [25.0, 22]]
func _dry_around(x: float, z: float) -> bool:
	return terrain.above_water_at(x, z) >= TARGET_ABOVE and _shore_coarse(x, z) > HOME_SHORE_M

## Grober Uferabstand in 5-m-Ringen (0 im Wasser, HOME_SHORE_M + 5 ohne Wasser bis 25 m); _water_ang = Richtung des ersten Wassertreffers.
var _water_ang := 0.0
static var _dry_off := PackedVector2Array()   ## Versaetze der Ringpunkte (einmal berechnet)
static var _dry_r := PackedFloat32Array()
func _shore_coarse(x: float, z: float) -> float:
	if _dry_off.is_empty():
		for ri in _DRY_RINGS.size():
			var n: int = _DRY_RINGS[ri][1]
			for k in n:
				_dry_off.append(Vector2.from_angle(TAU * (k + 0.5 * float(ri % 2)) / n) * float(_DRY_RINGS[ri][0]))
				_dry_r.append(_DRY_RINGS[ri][0])
	if terrain.above_water_at(x, z) < WATER_MARGIN:
		return 0.0
	for i in _dry_off.size():
		var o := _dry_off[i]
		if terrain.above_water_at(x + o.x, z + o.y) < WATER_MARGIN:
			_water_ang = o.angle()
			return _dry_r[i]
	return HOME_SHORE_M + 5.0

## T178: Zielpunkt im Revier auf Land (bis 8 Versuche), sonst die Reviermitte.
func _pick_target(a: Dictionary, spec: Dictionary) -> Vector2:
	var rng: RandomNumberGenerator = a["rng"]
	var home: Vector2 = a["home"]
	for k in 8:
		var p := home + Vector2.from_angle(rng.randf() * TAU) * sqrt(rng.randf()) * float(spec["home_r"])
		if terrain.above_water_at(p.x, p.y) >= TARGET_ABOVE:
			return p
	return home

## Kann ein Tier von `from` nach `to` (xz) gehen? Wasser, zu steile Schritte, Waende, Ruinenmauern und Staemme sperren;
## Waende/Staemme schieben das Tier heraus (Gleiten). Gibt die tatsaechliche Zielposition (xz) oder Vector2(INF, INF).
func try_step(from: Vector3, to: Vector2) -> Vector2:
	var p := to
	var y := terrain.height_at(to.x, to.y)
	if builder != null:
		p = builder.push_out(p, from.y, BODY_R, 0.9, 0.3)
	if ruins != null:
		p = ruins.push_out(p, from.y, BODY_R, 0.9, 0.3)
	if vegetation != null:
		p = vegetation.push_out(p, BODY_R)
	var h := terrain.height_at(p.x, p.y)
	var d := Vector2(p.x - from.x, p.y - from.z).length()
	if terrain.above_water_at(p.x, p.y) < WATER_MARGIN or absf(h - from.y) > maxf(d, 0.05) * STEP_SLOPE + 0.05 or h > terrain.water_level + MAX_ABOVE_WATER + 20.0 or (terrain.in_big_lake(p.x, p.y) and not terrain.in_big_lake(from.x, from.z)):
		return Vector2(INF, INF)
	if absf(y - h) > 5.0:
		return Vector2(INF, INF)
	return p

## Laeuft in Richtung `ang` (xz-Winkel) `dist` m; gibt true, wenn der Schritt moeglich war.
## T86: `ang` ist die gewuenschte Richtung; der Schritt geht entlang `facing`, das hoechstens um TURN_RATE * dt dorthin dreht.
func _walk(a: Dictionary, ang: float, dist: float, dt: float = 0.0) -> bool:
	var pos: Vector3 = a["pos"]
	var facing: float = a.get("facing", a["yaw"])
	var use := facing
	if dt > 0.0:
		use = facing + clampf(angle_difference(facing, ang), -TURN_RATE * dt, TURN_RATE * dt)
	else:
		use = ang
	var q := try_step(pos, Vector2(pos.x + cos(use) * dist, pos.z + sin(use) * dist))
	if q.x == INF:
		return false
	a["pos"] = Vector3(q.x, terrain.height_at(q.x, q.y), q.y)
	a["yaw"] = ang if dt <= 0.0 else a["yaw"]
	a["facing"] = use
	return true

## Zeit um dt Sekunden fortschreiben; `player` = Fusspunkt des Spielers (INF = kein Spieler).
func advance(dt_frame: float, player: Vector3) -> void:
	_tick += 1
	for i in animals.size():
		var a: Dictionary = animals[i]
		var spec: Dictionary = SPECIES[a["sp"]]
		var pos: Vector3 = a["pos"]
		var to_pl := Vector2(player.x - pos.x, player.z - pos.z)
		var dist := to_pl.length() if is_finite(player.x) else 1e9
		var dt := dt_frame
		if dist > LOD_DIST:
			a["acc"] = a.get("acc", 0.0) + dt_frame
			if (_tick + i) % LOD_EVERY != 0:
				continue
			dt = a["acc"]
			a["acc"] = 0.0
		else:
			a["acc"] = 0.0
		var state: StringName = a["state"]
		var scared_now: bool = float(a.get("scared_t", 0.0)) > 0.0
		if not scared_now and float(a.get("lure", 0.0)) > 0.0:   # T481: aufmerksam: stehen und zur Floete schauen
			a["lure"] = float(a["lure"]) - dt
			a["state"] = &"idle"
			a["t"] = 1.0
			a["yaw"] = atan2(to_pl.y, to_pl.x)
			a["bob"] = 0.0
			continue
		if scared_now:   # T152: vom Pfeil getroffen: weg vom Schuetzen
			a["scared_t"] = float(a["scared_t"]) - dt
			var sf: Vector2 = a["scared_from"]
			to_pl = sf - Vector2(pos.x, pos.z)
			state = &"flee"
		elif dist < spec["flee_r"]:
			state = &"flee"
		elif state == &"flee" and dist > spec["calm_r"]:
			state = &"idle"
			a["t"] = 1.0
			if home_ok(pos.x, pos.z):   # T178: neues Revier nur fern vom Wasser, sonst bleibt das alte (keine Ratsche zum Ufer)
				a["home"] = Vector2(pos.x, pos.z)
				a["home_moves"] = int(a.get("home_moves", 0)) + 1
			else:
				a["home_kept"] = int(a.get("home_kept", 0)) + 1
		a["state"] = state
		var moving_now := state == &"flee" or state == &"walk"
		a["bob"] = move_toward(float(a.get("bob", 0.0)), 1.0 if moving_now else 0.0, dt / BOB_BLEND)
		if state == &"flee":
			var away := atan2(-to_pl.y, -to_pl.x)
			var moved := false
			for off in FLEE_ANGLES:
				if _walk(a, away + off, spec["flee"] * dt, dt):
					moved = true
					break
			if moved:
				a["phase"] += dt * GAIT_FLEE
		else:
			a["t"] -= dt
			if a["t"] <= 0.0:
				var rng: RandomNumberGenerator = a["rng"]
				if state == &"idle":
					a["state"] = &"walk"
					a["t"] = 2.0 + rng.randf() * 3.0
					var home: Vector2 = a["home"]
					var off_home := Vector2(pos.x, pos.z) - home
					a["target"] = home if off_home.length() > spec["home_r"] else _pick_target(a, spec)   # T178: Ziel statt Richtung
				else:
					a["state"] = &"idle"
					a["t"] = 2.0 + rng.randf() * 5.0
			if a["state"] == &"walk":
				var hm: Vector2 = a["home"]
				var p2 := Vector2(pos.x, pos.z)
				if (p2 - hm).length() > spec["home_r"]:
					a["target"] = hm   # Revier verlassen: zurueck zur Mitte
				var tgt: Vector2 = a.get("target", hm)
				var tv := tgt - p2
				if tv.length() <= ARRIVE_M:
					a["state"] = &"idle"   # angekommen
					a["t"] = 2.0 + (a["rng"] as RandomNumberGenerator).randf() * 5.0
				else:
					var ang := atan2(tv.y, tv.x)
					a["yaw"] = ang
					var ok := false
					for off in WALK_DODGE:   # T178: bis zu 5 Ausweichwinkel, dann ein neues Ziel (kein Kreisen)
						if _walk(a, ang + off, spec["walk"] * dt, dt):
							ok = true
							break
					if not ok:
						a["target"] = _pick_target(a, spec)
						a["rerolls"] = int(a.get("rerolls", 0)) + 1
					a["phase"] += dt * GAIT_WALK
	_sync()

# ---------------------------------------------------------------- Zeichnen

## T341: Formstufe gewechselt: neue Netze in die vorhandenen MultiMeshes, ab dem naechsten Bild sichtbar.
func apply_form_style() -> void:
	for sp in _mm:
		((_mm[sp] as MultiMeshInstance3D).multimesh as MultiMesh).mesh = _mesh_for(sp)

func _rebuild_multimeshes() -> void:
	for sp in _mm:
		(_mm[sp] as Node).queue_free()
	_mm.clear()
	for sp in _mm_far:
		(_mm_far[sp] as Node).queue_free()
	_mm_far.clear()
	_idx.clear()
	for sp in SPECIES:
		_idx[sp] = []
	for i in animals.size():
		_idx[animals[i]["sp"]].append(i)
	for sp in SPECIES:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _mesh_for(sp)
		mm.instance_count = _idx[sp].size()
		var mi := MultiMeshInstance3D.new()
		mi.name = "Wild_%s" % sp
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))   # kein Sichtweiten-Fehler wie in T39
		add_child(mi)
		_mm[sp] = mi
		# T257: Fernstufe - dieselbe Form aus eckigen Kaesten (Stand vor T255), ab LOD_M Abstand zur Kamera
		var was: int = FormStyle.of(FormStyle.CREATURES)   # T346: genaue Stufe merken (ein bool machte aus Mittel Glatt)
		FormStyle.put(FormStyle.CREATURES, FormStyle.BLOCKS)
		var fm := MultiMesh.new()
		fm.transform_format = MultiMesh.TRANSFORM_3D
		fm.mesh = _mesh_for(sp)
		FormStyle.put(FormStyle.CREATURES, was)
		fm.instance_count = _idx[sp].size()
		var fi := MultiMeshInstance3D.new()
		fi.name = "WildFar_%s" % sp
		fi.multimesh = fm
		fi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		fi.custom_aabb = mi.custom_aabb
		add_child(fi)
		_mm_far[sp] = fi
	_sync()

## T257: Abstand, ab dem ein Wildtier mit eckigen Kaesten gezeichnet wird (Reh 984 -> 108 Dreiecke). Bei 40 m ist die Rundung
## (Radius <= 0,1 m) kleiner als 2 Pixel (1280 px, 75 Grad Sichtfeld). Ohne Kamera (kopflose Tests): alle nah.
const LOD_M := 40.0
var _mm_far := {}   ## Art -> MultiMeshInstance3D (Fernstufe)
var near_count := {}   ## Art -> Zahl der nah (rund) gezeichneten Tiere im letzten Bild (Pruefung)

func _sync() -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var lod2 := LOD_M * LOD_M
	for sp in _mm:
		var mm := (_mm[sp] as MultiMeshInstance3D).multimesh
		var fm: MultiMesh = (_mm_far[sp] as MultiMeshInstance3D).multimesh if _mm_far.has(sp) else null
		var list: Array = _idx[sp]
		var kn := 0
		var kf := 0
		for k in list.size():
			var a: Dictionary = animals[list[k]]
			var far: bool = fm != null and cam != null and cam.global_position.distance_squared_to(a["pos"]) > lod2
			if far:
				fm.set_instance_transform(kf, pose_of(a))
				kf += 1
			else:
				mm.set_instance_transform(kn, pose_of(a))
				kn += 1
		mm.visible_instance_count = kn   # nur die ersten kn Plaetze werden gezeichnet
		if fm != null:
			fm.visible_instance_count = kf
		near_count[sp] = kn

## T86: Pose eines Tiers: Blickrichtung `facing`, Auf-und-Ab (Hase: hop, Reh: BOB) und leichte Neigung im Schritttakt, mal `bob` (0 im Stand).
static func pose_of(a: Dictionary) -> Transform3D:
	var sp: StringName = a["sp"]
	var ang: float = a.get("facing", a["yaw"])
	var theta := atan2(-cos(ang), -sin(ang))   # lokale -z-Achse zeigt in Laufrichtung
	var bob: float = a.get("bob", 1.0 if a["state"] != &"idle" else 0.0)
	var amp: float = float(SPECIES[sp]["hop"]) + float(BOB[sp])
	var wave: float = absf(sin(a["phase"]))
	var y_off := wave * amp * bob
	var pitch := sin(a["phase"]) * float(PITCH[sp]) * bob
	var pos: Vector3 = a["pos"]
	var basis := Basis(Vector3.UP, theta) * Basis(Vector3.RIGHT, pitch)
	return Transform3D(basis, Vector3(pos.x, pos.y + y_off, pos.z))

static func _mesh_for(sp: StringName) -> ArrayMesh:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	if sp == &"deer":
		var fur := Color(0.30, 0.17, 0.08)
		var belly := Color(0.45, 0.32, 0.20)
		var hoof := Color(0.10, 0.08, 0.07)
		var antler := Color(0.62, 0.54, 0.40)
		var white := Color(0.88, 0.85, 0.78)
		# T148: Schulter 0,72 m, Kopf <= 1,20 m. T168: schlanker Rumpf mit Brust und Keule, laengere duenne Laeufe mit dunklen Hufen, schraeger Hals,
		# schmaler Kopf mit abgesetztem Aeser, Lauscher, Geweih aus 2 x 3 Kaestchen (bleibt unter 1,20 m), heller Spiegel und Wedel.
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.54, 0.02), Vector3(0.33, 0.36, 1.18), fur)                    # Rumpf (Oberkante 0,72)
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.515, -0.48), Vector3(0.33, 0.41, 0.34), fur)                    # Brust
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.53, 0.44), Vector3(0.37, 0.37, 0.40), fur)                     # Keule
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.355, 0.0), Vector3(0.29, 0.12, 0.90), belly)                    # Bauch
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.80, -0.58), Vector3(0.23, 0.47, 0.24), fur, Basis(Vector3.RIGHT, -0.5))   # Hals
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.955, -0.72), Vector3(0.18, 0.18, 0.24), fur)                    # Kopf
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.925, -0.85), Vector3(0.12, 0.11, 0.17), fur.darkened(0.35))  # Aeser
		for sx in [-1.0, 1.0]:
			Ruins._add_rbox(verts, norms, cols, idx, Vector3(sx * 0.095, 1.07, -0.655), Vector3(0.08, 0.13, 0.035), fur, Basis(Vector3.BACK, -sx * 0.5))   # Lauscher
			Ruins._add_rbox(verts, norms, cols, idx, Vector3(sx * 0.05, 1.105, -0.68), Vector3(0.035, 0.15, 0.035), antler, Basis(Vector3.BACK, -sx * 0.18))   # Stange
			Ruins._add_rbox(verts, norms, cols, idx, Vector3(sx * 0.055, 1.12, -0.73), Vector3(0.03, 0.03, 0.11), antler, Basis(Vector3.RIGHT, 0.6))      # Vordersprosse
			Ruins._add_rbox(verts, norms, cols, idx, Vector3(sx * 0.065, 1.16, -0.65), Vector3(0.03, 0.065, 0.03), antler, Basis(Vector3.RIGHT, 0.45))     # Hintersprosse
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.60, 0.65), Vector3(0.24, 0.20, 0.03), white)                   # Spiegel
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.80, -0.70), Vector3(0.12, 0.08, 0.06), white, Basis(Vector3.RIGHT, -0.5))   # heller Kehlfleck
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.69, 0.68), Vector3(0.07, 0.08, 0.05), white)                 # Wedel
		for lx in [-0.08, 0.08]:
			for lz in [-0.42, 0.44]:
				Ruins._add_rbox(verts, norms, cols, idx, Vector3(lx, 0.215, lz), Vector3(0.065, 0.35, 0.07), fur.darkened(0.2))   # Laeufe
				Ruins._add_rbox(verts, norms, cols, idx, Vector3(lx, 0.03, lz), Vector3(0.075, 0.06, 0.085), hoof)             # Hufe
	else:
		var fur2 := Color(0.34, 0.26, 0.17)
		var white2 := Color(0.85, 0.82, 0.75)
		# T168: kleinerer Kopf mit Schnauze, lange Loeffel (leicht nach hinten), kraeftige Hinterlaeufe, duenne Vorderlaeufe, helle Blume, Ruecken gewoelbt.
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.19, 0.02), Vector3(0.20, 0.20, 0.36), fur2)                     # Rumpf
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.27, 0.08), Vector3(0.18, 0.10, 0.24), fur2)                     # Ruecken
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.29, -0.215), Vector3(0.13, 0.13, 0.14), fur2)                   # Kopf
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.265, -0.30), Vector3(0.08, 0.07, 0.05), fur2.darkened(0.25))    # Schnauze
		for sx in [-1.0, 1.0]:
			Ruins._add_rbox(verts, norms, cols, idx, Vector3(sx * 0.035, 0.47, -0.17), Vector3(0.04, 0.26, 0.05), fur2.darkened(0.2), Basis(Vector3.RIGHT, 0.25))   # Loeffel
			Ruins._add_rbox(verts, norms, cols, idx, Vector3(sx * 0.085, 0.075, 0.12), Vector3(0.07, 0.13, 0.26), fur2.darkened(0.15))    # Hinterlaeufe
			Ruins._add_rbox(verts, norms, cols, idx, Vector3(sx * 0.05, 0.07, -0.13), Vector3(0.04, 0.13, 0.04), fur2.darkened(0.15))     # Vorderlaeufe
		Ruins._add_rbox(verts, norms, cols, idx, Vector3(0, 0.22, 0.215), Vector3(0.09, 0.09, 0.07), white2)                  # Blume
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.95
	m.surface_set_material(0, mat)
	return m

func _process(delta: float) -> void:
	if player != null:
		if window_r > 0.0 and Vector2(player.global_position.x, player.global_position.z).distance_to(window_center) > WINDOW_RECENTER:
			generate(seed_value, Vector2(player.global_position.x, player.global_position.z), window_r)   # T93: Fenster folgt dem Spieler
		advance(delta, player.global_position)
		return
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	advance(delta, cam.global_position - Vector3(0, 1.7, 0) if cam != null else Vector3(INF, 0, INF))
