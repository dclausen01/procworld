class_name Dragon
extends RefCounted

## T335: Drache im Krater der Vulkaninsel (Ablauf ohne Hub und Netze). Gleiche Zahlen wie procworld-server/creature_sim.py (_dragon).

const HP := 750
const SPEED := 4.0
const FLY_SPEED := 14.0
const GROUND_S := 30.0
const FLY_S := 20.0
const GROUND_LOW_S := 20.0
const FLY_LOW_S := 15.0
const LOW := 0.3               ## darunter kuerzere Phasen
const SIGHT := 60.0            ## so nah am Krater beginnt der Kampf
const LOSE := 110.0
const REVIER := 60.0           ## weiter entfernt er sich nie vom Krater
const FIRE_R := 9.0
const WINDUP_S := 1.8
const CD := 5.0
const BEAM_LEN := 15.0
const BEAM_W := 2.0
const BEAM_WINDUP_S := 1.5
const BEAM_CD := 5.0
const ORBIT_R := 22.0
const ALT := 14.0
const CLIMB := 7.0
const HEARTS := 3
const BODY := 2.0              ## Koerperradius fuer Hieb und Pfeil
const FLY_MSG := "Er fliegt - nur der Bogen trifft"
const HOT_MSG := "Der Drache holt Luft - weg!"
const DEAD_KEY := "drache"     ## Pois.taken "<segment>:drache": einmal besiegt, fuer immer
const TAKE_S := 0.5            ## wie Creatures.STRIKE_S / RECOVER_S
const REST_S := 0.6

static func is_dragon(cr: Dictionary) -> bool:
	return cr.get("kind", &"") == &"dragon"

static func make(home: Vector3) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 335
	return {"kind": &"dragon", "home": home, "pos": home, "yaw": 0.0, "state": &"rest", "t": 2.0, "cd": 0.0, "hp": float(HP), "rng": rng,
		"respawn": 0.0, "moved": 0.0, "flash": 0.0, "kb": 0.0, "atk": &"", "at": 0.0, "alt": 0.0, "ph_t": 0.0, "var": 1, "isle": &"heimat",
		"beam": [0.0, 0.0, 0.0, 0.0]}

static func seg_dist(x: float, z: float, beam: Array) -> float:
	var a := Vector2(beam[0], beam[1])
	var b := Vector2(beam[2], beam[3])
	return Vector2(x, z).distance_to(Geometry2D.get_closest_point_to_segment(Vector2(x, z), a, b))

## Trifft der Feuerschlag bzw. der Strahl die Stelle (x, z)?
static func hits(cr: Dictionary, x: float, z: float) -> bool:
	if cr["state"] == &"fly":
		return seg_dist(x, z, cr["beam"]) <= BEAM_W / 2.0
	return Vector2(x - cr["pos"].x, z - cr["pos"].z).length() <= FIRE_R

static func _move(cr: Dictionary, to: Vector2, step: float) -> void:
	var pos: Vector3 = cr["pos"]
	var p := Vector2(pos.x, pos.z).move_toward(to, step)
	var home := Vector2(cr["home"].x, cr["home"].z)
	p = home + (p - home).limit_length(REVIER)
	cr["pos"] = Vector3(p.x, pos.y, p.y)

## Ein Schritt ohne Hub. Gibt &"" | &"windup" (Vorwarnung beginnt) | &"fire" (Feuer jetzt) zurueck.
static func step(cr: Dictionary, dt: float, ppos: Vector3) -> StringName:
	var home := Vector2(cr["home"].x, cr["home"].z)
	var there := Vector2(ppos.x, ppos.z)
	var near: bool = is_finite(ppos.x) and there.distance_to(home) <= LOSE
	if cr["state"] != &"chase" and cr["state"] != &"fly":
		if near and there.distance_to(home) <= SIGHT:
			cr["state"] = &"chase"
			cr["atk"] = &""
			cr["ph_t"] = 0.0
			cr["cd"] = 2.0
		else:
			cr["alt"] = maxf(float(cr["alt"]) - CLIMB * dt, 0.0)
			_move(cr, home, SPEED * dt)
			return &""
	if not near:   # fort (z. B. mit dem Boot): zurueck in den Krater, das Leben bleibt
		cr["state"] = &"rest"
		cr["atk"] = &""
		cr["ph_t"] = 0.0
		return &""
	var here := Vector2(cr["pos"].x, cr["pos"].z)
	var dist := here.distance_to(there)
	var low: bool = float(cr["hp"]) < LOW * HP
	var flying: bool = cr["state"] == &"fly"
	cr["ph_t"] += dt
	cr["cd"] = maxf(float(cr["cd"]) - dt, 0.0)
	var dur := (FLY_LOW_S if low else FLY_S) if flying else (GROUND_LOW_S if low else GROUND_S)
	if float(cr["ph_t"]) >= dur - 1e-6:
		cr["state"] = &"chase" if flying else &"fly"
		cr["atk"] = &""
		cr["ph_t"] = 0.0
		cr["cd"] = 2.0
		return &""
	if flying:
		cr["alt"] = minf(float(cr["alt"]) + CLIMB * dt, ALT)
		var ang := (here - home).angle() + FLY_SPEED * dt / ORBIT_R
		_move(cr, home + Vector2.from_angle(ang) * ORBIT_R, FLY_SPEED * dt)
	else:
		cr["alt"] = maxf(float(cr["alt"]) - CLIMB * dt, 0.0)
	if cr["atk"] != &"":
		cr["at"] += dt
		if cr["atk"] == &"windup":
			if float(cr["at"]) >= (BEAM_WINDUP_S if flying else WINDUP_S) - 1e-6:
				cr["atk"] = &"strike"
				cr["at"] = 0.0
				cr["cd"] = BEAM_CD if flying else CD
				return &"fire"
		elif cr["atk"] == &"strike":
			if float(cr["at"]) >= TAKE_S:
				cr["atk"] = &"recover"
				cr["at"] = 0.0
		elif float(cr["at"]) >= REST_S:
			cr["atk"] = &""
			cr["at"] = 0.0
		return &""
	cr["yaw"] = (there - here).angle()
	if flying:
		if float(cr["cd"]) <= 0.0 and float(cr["alt"]) >= ALT - 1e-6:
			var u := (there - here).normalized() * BEAM_LEN / 2.0
			cr["beam"] = [there.x - u.x, there.y - u.y, there.x + u.x, there.y + u.y]
			cr["atk"] = &"windup"
			cr["at"] = 0.0
			return &"windup"
	elif float(cr["alt"]) <= 0.0:
		if dist > FIRE_R - 2.0:
			_move(cr, there, minf(SPEED * dt, dist - (FIRE_R - 2.0)))
		if dist <= FIRE_R - 1.0 and float(cr["cd"]) <= 0.0:
			cr["atk"] = &"windup"
			cr["at"] = 0.0
			return &"windup"
	return &""

# ---------------------------------------------------------------- Netz

## Drache aus Kaesten: Rumpf, Hals, Kopf mit Hoernern, Schwanz, Beine; Fluegel: 0 angelegt, 1 oben, -1 unten.
static func mesh(wing: int) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var red := Color(0.48, 0.07, 0.04)
	var belly := Color(0.86, 0.55, 0.16)
	var horn := Color(0.90, 0.85, 0.70)
	CreatureSurface.part(v, n, c, ix, Vector3(0, 1.6, 0.2), Vector3(1.6, 1.4, 2.8), red)                                   # Rumpf
	CreatureSurface.part(v, n, c, ix, Vector3(0, 1.0, 0.1), Vector3(1.2, 0.4, 2.4), belly)                                 # Bauch
	CreatureSurface.part(v, n, c, ix, Vector3(0, 2.3, -1.5), Vector3(0.7, 1.3, 0.8), red, Basis(Vector3.RIGHT, -0.6))      # Hals
	CreatureSurface.part(v, n, c, ix, Vector3(0, 3.0, -2.3), Vector3(0.9, 0.7, 1.2), red.lightened(0.08))                  # Kopf
	CreatureSurface.part(v, n, c, ix, Vector3(0, 2.75, -2.9), Vector3(0.6, 0.3, 0.6), belly)                               # Schnauze
	for sx in [-1.0, 1.0]:
		CreatureSurface.part(v, n, c, ix, Vector3(0.3 * sx, 3.55, -1.9), Vector3(0.14, 0.6, 0.14), horn, Basis(Vector3.RIGHT, 0.7))   # Hoerner
		for lz in [-0.7, 1.1]:
			CreatureSurface.part(v, n, c, ix, Vector3(0.75 * sx, 0.55, lz), Vector3(0.42, 1.1, 0.5), red.darkened(0.25))   # Beine
			CreatureSurface.part(v, n, c, ix, Vector3(0.75 * sx, 0.08, lz - 0.25), Vector3(0.5, 0.16, 0.6), horn.darkened(0.4))
		if wing == 0:
			CreatureSurface.part(v, n, c, ix, Vector3(0.95 * sx, 2.2, 0.6), Vector3(0.18, 1.0, 2.6), red.darkened(0.3))
		else:
			var lift: float = 0.5 * wing * sx
			CreatureSurface.part(v, n, c, ix, Vector3(2.2 * sx, 2.1 + 0.75 * wing, 0.1), Vector3(2.8, 0.14, 1.9), red.darkened(0.2), Basis(Vector3.BACK, lift))
			CreatureSurface.part(v, n, c, ix, Vector3(4.3 * sx, 2.1 + 1.6 * wing, 0.4), Vector3(1.8, 0.1, 1.3), belly.darkened(0.35), Basis(Vector3.BACK, lift))
	for k in 4:   # Schwanz
		var s := 1.0 - 0.2 * k
		CreatureSurface.part(v, n, c, ix, Vector3(0, 1.5 - 0.22 * k, 2.0 + 0.75 * k), Vector3(0.8 * s, 0.6 * s, 0.9), red.darkened(0.05 * k))
	CreatureSurface.part(v, n, c, ix, Vector3(0, 0.75, 4.9), Vector3(0.6, 0.12, 0.5), horn)                                # Schwanzspitze
	return Creatures._two_surface_mesh(v, n, c, ix, [Vector3(-0.3, 3.15, -2.92), Vector3(0.3, 3.15, -2.92)], Vector3(0.16, 0.14, 0.1), Color(1.0, 0.85, 0.2), &"eagle")
