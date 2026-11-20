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
const HP := 3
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
const KNOCKBACK := 1.5
const LIGHT_R := 5.4             ## Lichtradius (m) einer Fackel; Kerzen kleiner (aus der Lampenreichweite)
const REACH := 2.6               ## Spieler-Hieb: Reichweite
const REACH_COS := 0.80          ## Spieler-Hieb: halber Winkel (cos 37 Grad)
const RESPAWN_S := 300.0
const BODY_R := 0.45
const NIGHT_ACTIVE := 0.5        ## ab dieser Dunkelheit (0..1) gilt "Nacht"

var terrain: HeightField
var vegetation: Vegetation
var builder: Builder
var ruins: Ruins
var vitals: Vitals
var player: Node3D
var hand: HandTool               ## fuer die Fackel in der Hand (Lichtquelle)
var night := 0.0                 ## Dunkelheit 0 (Tag) .. 1 (Nacht), von der Welt gesetzt
## Je Kreatur: {home: Vector3, pos: Vector3, yaw, state (&"rest"/&"patrol"/&"chase"/&"stun"/&"dead"), t (Restzeit), cd (Angriffspause), hp, rng, respawn, moved (Bewegung gesamt), hit_by_light}
var list: Array[Dictionary] = []
var _mi: MultiMeshInstance3D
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
			list.append({"home": home, "pos": p, "yaw": a, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": HP, "rng": rng, "respawn": 0.0, "moved": 0.0})
	_rebuild()
	return list.size()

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
	if off.length() > REVIER_R:
		p = Vector2(home.x, home.z) + off.normalized() * REVIER_R   # am Rand des Reviers entlang gleiten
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
	var is_night := night >= NIGHT_ACTIVE
	for cr in list:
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
				continue
		if cr["state"] == &"stun":
			cr["t"] -= dt
			if cr["t"] <= 0.0:
				cr["state"] = &"rest"
				cr["t"] = 1.0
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
				if vitals.damage(1):
					cr["cd"] = ATTACK_CD
				else:
					cr["cd"] = 0.3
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

func _revive(cr: Dictionary) -> void:
	var home: Vector3 = cr["home"]
	cr["pos"] = Vector3(home.x + 5.0, terrain.height_at(home.x + 5.0, home.z), home.z)
	cr["hp"] = HP
	cr["state"] = &"rest"
	cr["t"] = 2.0
	cr["cd"] = 1.0

## Alle Kreaturen beruhigen (nach Ohnmacht).
func calm() -> void:
	for cr in list:
		if cr["state"] != &"dead":
			cr["state"] = &"rest"
			cr["t"] = 3.0
			cr["cd"] = 2.0

# ---------------------------------------------------------------- Kampf

## Treffer auf Kreatur i. Gibt true, wenn sie dadurch erledigt wurde. damage <= 0 (leere Hand) bewirkt nichts.
func hit(i: int, damage: int, from: Vector3 = Vector3(INF, 0, INF)) -> bool:
	var cr := list[i]
	if damage <= 0 or cr["state"] == &"dead":
		return false
	cr["hp"] -= damage
	if cr["hp"] <= 0:
		cr["state"] = &"dead"
		cr["respawn"] = RESPAWN_S
		_sync()
		return true
	# zurueckgestossen und kurz benommen
	var away := Vector2(cr["pos"].x - from.x, cr["pos"].z - from.z) if is_finite(from.x) else Vector2.ZERO
	var ang: float = atan2(away.y, away.x) if away.length() > 0.01 else float(cr["yaw"]) + PI
	_walk(cr, ang, KNOCKBACK)
	cr["state"] = &"stun"
	cr["t"] = STUN_S
	return false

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
		var c: Vector3 = (cr["pos"] as Vector3) + Vector3(0, 0.8, 0)
		var to := c - origin
		var d := to.length()
		if d > best_d or d < 0.01:
			continue
		if to.normalized().dot(dir) < REACH_COS:
			continue
		best = i
		best_d = d
	if best >= 0:
		hit(best, damage, origin)
	return best

# ---------------------------------------------------------------- Zeichnen

func _rebuild() -> void:
	if _mi != null:
		_mi.queue_free()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _mesh()
	mm.instance_count = list.size()
	_mi = MultiMeshInstance3D.new()
	_mi.name = "Creatures"
	_mi.multimesh = mm
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	add_child(_mi)
	_sync()

func _sync() -> void:
	if _mi == null:
		return
	var mm := _mi.multimesh
	for i in list.size():
		var cr := list[i]
		if cr["state"] == &"dead":
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY.scaled(Vector3.ZERO), cr["pos"]))
			continue
		var ang: float = cr["yaw"]
		var theta := atan2(-cos(ang), -sin(ang))
		var sway := sin(float(Time.get_ticks_msec()) * 0.004 + float(i)) * 0.04 if cr["state"] == &"patrol" or cr["state"] == &"chase" else 0.0
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, theta) * Basis(Vector3.BACK, sway), cr["pos"]))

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
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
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
