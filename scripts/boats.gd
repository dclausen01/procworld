class_name Boats
extends Node3D
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## T74: Ruderboote (Zweig ERKUNDUNG). Ein Boot ist kein Bau-Modul, sondern eine bewegliche Einheit {uid, pos (auf der Wasserflaeche), yaw}.
## Es wird ueber das Rezept `boat` (Builder, `vehicle`) am Ufer abgesetzt. Einsteigen (E in Reichweite) nur, wenn es im Wasser liegt; Rudern
## (WASD, PlayerController) nur auf Wasser; Aussteigen (E) setzt den Spieler an Land oder ins seichte Wasser, nie in die Tiefe.

const ROW_SPEED := 5.0        ## m/s auf dem Wasser (Schwimmen 2,0)
## T174 Etappe 3: Segelboot = Ruderboot + Segel (SAIL_COST, im Gepaeck angebracht). Faehrt SAIL_SPEED (1,5 km in 167 s); Wind spielt keine Rolle.
const SAIL_SPEED := 9.0
const SAIL_COST := {&"fiber": 3, &"wood": 2}
var sails := {}               ## uid -> true: Boot mit Segel (auch das getragene)
const REACH := 3.5            ## Einsteigen: hoechstens so weit waagerecht
const MIN_DEPTH := 0.4        ## Mindesttiefe unter dem Boot (m)
const SHORE_SPOT_R := 8.0     ## Absetzen: Wasser hoechstens so weit vom Zielpunkt
const EXIT_MAX_DEPTH := 0.6   ## Aussteigen: hoechstens so tief (Waten), darunter Schwimmtiefe
const EXIT_SEARCH_R := 10.0
const STROKE_RATE := 1.8      ## T90: Ruderschlaege je Sekunde bei voller Fahrt (skaliert mit der Fahrt)
const SWAY_AMP := 0.03        ## T90: Wiegen: Hoehe +-3 cm
const SWAY_PERIOD := 1.2      ## s
const SWAY_RATE := 2.0        ## Ein-/Ausblenden der Amplitude je Sekunde (Stand: nach 0,5 s ruhig)

signal stroke(uid: int, pos: Vector3)   ## T90: ein Ruderschlag (Ton)

var terrain: HeightField
var boats: Array[Dictionary] = []
var _nodes := {}
## T105: getragenes Boot (uid, -1 = keins). Nur eins gleichzeitig; Shift+E nimmt auf, Tab-Menue (Gepaeck) setzt es ins Wasser.
var carried := -1
const PLACE_AHEAD := 3.0      ## T105: Absetzen: Zielpunkt so weit vor dem Spieler, dann naechste Wasserstelle (spot_near)

func setup(field: HeightField) -> void:
	terrain = field
	name = "Boats"

# ---------------------------------------------------------------- Wasser

func depth_at(x: float, z: float) -> float:
	return terrain.water_surface_at(x, z) - terrain.height_at(x, z)

func in_water(x: float, z: float) -> bool:
	return depth_at(x, z) >= MIN_DEPTH and terrain.ice_at(x, z) == -INF   # T175: auf Eis kein Boot

## Absetzpunkt: Wasserpunkt nahe `aim` (naechster, Ringe von 0 bis SHORE_SPOT_R). {pos: Vector3 auf der Wasserflaeche} oder leer.
func spot_near(aim: Vector3) -> Dictionary:
	if in_water(aim.x, aim.z):
		return {"pos": Vector3(aim.x, terrain.water_surface_at(aim.x, aim.z), aim.z)}
	var r := 1.0
	while r <= SHORE_SPOT_R:
		for k in 16:
			var a := float(k) / 16.0 * TAU
			var x := aim.x + cos(a) * r
			var z := aim.z + sin(a) * r
			if depth_at(x, z) >= MIN_DEPTH + 0.3:
				return {"pos": Vector3(x, terrain.water_surface_at(x, z), z)}
		r += 1.0
	return {}

# ---------------------------------------------------------------- Boote

func add(uid: int, pos: Vector3, yaw: float = 0.0) -> void:
	boats.append({"uid": uid, "pos": pos, "yaw": yaw, "stroke": 0.0, "sway": 0.0, "sway_t": 0.0})
	_spawn(boats[boats.size() - 1])

func by_uid(uid: int) -> Dictionary:
	for b in boats:
		if b["uid"] == uid:
			return b
	return {}

func remove(uid: int) -> void:
	for i in boats.size():
		if boats[i]["uid"] == uid:
			boats.remove_at(i)
			break
	if _nodes.has(uid):
		(_nodes[uid] as Node3D).queue_free()
		_nodes.erase(uid)

## Naechstes Boot in REACH (waagerecht), -1 sonst.
func nearest(p: Vector3) -> int:
	var best := -1
	var best_d := REACH * REACH
	for b in boats:
		var d := Vector2(b["pos"].x - p.x, b["pos"].z - p.z).length_squared()
		if d <= best_d:
			best_d = d
			best = b["uid"]
	return best

## Liegt das Boot im Wasser? (sonst: kein Einsteigen, kein Rudern)
func afloat(uid: int) -> bool:
	var b := by_uid(uid)
	return not b.is_empty() and in_water(b["pos"].x, b["pos"].z)

## Rudert um `wish` (waagerechter Weltvektor, Laenge 0..1) ueber dt Sekunden. Nur auf Wasser: ein Schritt an Land wird verworfen
## (erst die ganze Bewegung, dann je Achse). Gibt die neue Position.
func row(uid: int, wish: Vector2, dt: float) -> Vector3:
	var b := by_uid(uid)
	if b.is_empty() or not afloat(uid) or wish.length() < 1e-4:
		if not b.is_empty():
			_settle(b, dt, false)
		return b.get("pos", Vector3.ZERO)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var d := wish * (SAIL_SPEED if sails.has(uid) else ROW_SPEED) * dt
	var p: Vector3 = b["pos"]
	var moved := false
	for cand: Vector2 in [d, Vector2(d.x, 0.0), Vector2(0.0, d.y)]:
		if cand.length() < 1e-6:
			continue
		var nx := p.x + cand.x
		var nz := p.z + cand.y
		if in_water(nx, nz):
			b["pos"] = Vector3(nx, terrain.water_surface_at(nx, nz), nz)
			b["yaw"] = lerp_angle(float(b["yaw"]), atan2(-cand.x, -cand.y), minf(1.0, 6.0 * dt))
			moved = true
			break
	_settle(b, dt, moved)
	if moved:
		b["stroke"] += STROKE_RATE * wish.length() * dt
		if b["stroke"] >= 1.0:
			b["stroke"] = fposmod(b["stroke"], 1.0)
			stroke.emit(uid, b["pos"])
	_sync(b)
	return b["pos"]

## T90: Wiegen ein-/ausblenden (rudernd an, stehend aus); beim Stehen ruht auch der Schlagtakt.
func _settle(b: Dictionary, dt: float, rowing: bool) -> void:
	b["sway"] = move_toward(float(b["sway"]), 1.0 if rowing else 0.0, SWAY_RATE * dt)
	if rowing:
		b["sway_t"] = fposmod(float(b["sway_t"]) + dt, SWAY_PERIOD)
	else:
		b["stroke"] = 0.0
	_sync(b)

## T90: aktueller Hoehenversatz durch das Wiegen (m).
func sway_offset(uid: int) -> float:
	var b := by_uid(uid)
	if b.is_empty():
		return 0.0
	return SWAY_AMP * float(b["sway"]) * sin(TAU * float(b["sway_t"]) / SWAY_PERIOD)

## Aussteigepunkt: naechster Punkt (Ringe 1,5 .. EXIT_SEARCH_R) an Land oder mit Wassertiefe <= EXIT_MAX_DEPTH, sonst leer.
func exit_spot(pos: Vector3) -> Dictionary:
	var r := 1.5
	while r <= EXIT_SEARCH_R:
		for k in 24:
			var a := float(k) / 24.0 * TAU
			var x := pos.x + cos(a) * r
			var z := pos.z + sin(a) * r
			if depth_at(x, z) <= EXIT_MAX_DEPTH:
				return {"x": x, "z": z}
		r += 0.5
	return {}

# ---------------------------------------------------------------- Eingabe

var player: PlayerController
signal notice(msg: String)

## E: im Boot = aussteigen; sonst das Boot vor dem Spieler (in Reichweite, Blickrichtung) besteigen. true, wenn E verbraucht wurde.
func interact() -> bool:
	if player == null:
		return false
	if player.riding >= 0:
		if player.leave_boat():
			notice.emit("Ausgestiegen")
		else:
			notice.emit("Zu weit vom Ufer: im tiefen Wasser kein Aussteigen")
		return true
	var uid := nearest(player.global_position)
	if uid < 0:
		return false
	var fwd := -player.global_transform.basis.z
	var b := by_uid(uid)
	var to := Vector3(b["pos"].x - player.global_position.x, 0, b["pos"].z - player.global_position.z)
	if to.length() > 1.0 and fwd.dot(to.normalized()) < 0.2:
		return false
	if player.board_boat(uid):
		notice.emit("Im Boot: WASD rudert, E steigt aus")
	else:
		notice.emit("Das Boot liegt nicht im Wasser")
	return true

## T105: Shift+E: das Boot neben dem Spieler aufnehmen (nur zu Fuss). true, wenn die Taste verbraucht wurde (sonst darf z. B. das Ernten greifen).
func pick_up() -> bool:
	if player == null or player.riding >= 0:
		return false
	var uid := nearest(player.global_position)
	if uid < 0:
		return false
	if carried >= 0:
		notice.emit("Du traegst schon ein Boot")
		return true
	remove(uid)
	carried = uid
	notice.emit("Boot aufgenommen (Tab: Gepaeck - Ins Wasser setzen)")
	return true

## T105: Getragenes Boot an der naechsten Wasserstelle vor dem Spieler absetzen (Tab-Menue, Gepaeck). false mit Meldung, wenn kein Wasser in Reichweite ist.
func place_carried() -> bool:
	if carried < 0 or player == null:
		return false
	var fwd := -player.global_transform.basis.z
	var aim := player.global_position + Vector3(fwd.x, 0.0, fwd.z).normalized() * PLACE_AHEAD
	var spot := spot_near(aim)
	if spot.is_empty():
		notice.emit("Kein Wasser in Reichweite - das Boot bleibt im Gepaeck")
		return false
	add(carried, spot["pos"], player.yaw)
	carried = -1
	notice.emit("Boot abgesetzt")
	return true

## T174 Etappe 3: Segel an das getragene Boot (Tab - Gepaeck). "" bei Erfolg, sonst der Grund.
func rig_sail(inv: Inventory) -> String:
	if carried < 0:
		return "Kein Boot im Gepaeck"
	if sails.has(carried):
		return "Das Boot hat schon ein Segel"
	var miss := []
	for k in SAIL_COST:
		if inv.count(k) < int(SAIL_COST[k]):
			miss.append("%s %d" % [GameUi.MAT_NAMES.get(k, str(k)), int(SAIL_COST[k]) - inv.count(k)])
	if not miss.is_empty():
		notice.emit("Fuer ein Segel fehlt: " + ", ".join(miss))
		return "Fuer ein Segel fehlt: " + ", ".join(miss)
	for k in SAIL_COST:
		inv.items[k] = inv.count(k) - int(SAIL_COST[k])
	sails[carried] = true
	notice.emit("Segel angebracht - das Boot faehrt jetzt 9 m/s")
	return ""

func has_sail(uid: int) -> bool:
	return sails.has(uid)

func _unhandled_input(event: InputEvent) -> void:
	if mediated or not (event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E):
		return
	var done := false
	if (event as InputEventKey).shift_pressed and (player == null or player.riding < 0):
		done = pick_up()   # T105: Shift+E nimmt auf (nicht im Boot)
	elif not (event as InputEventKey).shift_pressed or (player != null and player.riding >= 0):
		done = interact()  # E (im Boot auch mit Shift): ein-/aussteigen
	if done:
		get_viewport().set_input_as_handled()

## T171: Angebote fuer den Vermittler. Im Boot: "Aussteigen" (gewinnt immer, auch mit Shift). Zu Fuss je Boot in Reichweite: E einsteigen, Shift+E aufnehmen.
func offers() -> Array:
	if player == null:
		return []
	if player.riding >= 0:
		return [{"text": "Aussteigen", "key": &"e", "force": true, "act": interact}, {"text": "Aussteigen", "key": &"shift_e", "force": true, "act": interact}]
	if player.gliding or player.riding_pony >= 0:
		return []
	var out := []
	for b in boats:
		var pos: Vector3 = b["pos"]
		out.append({"text": "Boot einsteigen", "key": &"e", "pos": pos, "reach": REACH, "target": "boat%d" % b["uid"], "act": board.bind(int(b["uid"]))})
		out.append({"text": "Boot aufnehmen", "key": &"shift_e", "pos": pos, "reach": REACH, "target": "boat%d" % b["uid"], "act": pick_up_uid.bind(int(b["uid"]))})
	return out

## T171: Boot uid besteigen (vom Vermittler gewaehlt).
func board(uid: int) -> void:
	if player.board_boat(uid):
		notice.emit("Im Boot: WASD rudert, E steigt aus")
	else:
		notice.emit("Das Boot liegt nicht im Wasser")

## T171: Boot uid aufnehmen (Shift+E).
func pick_up_uid(uid: int) -> void:
	if carried >= 0:
		notice.emit("Du traegst schon ein Boot")
		return
	remove(uid)
	carried = uid
	notice.emit("Boot aufgenommen (Tab: Gepaeck - Ins Wasser setzen)")

# ---------------------------------------------------------------- Spielstand

func to_array() -> Array:
	var out := []
	for b in boats:
		var e := {"uid": b["uid"], "pos": [b["pos"].x, b["pos"].y, b["pos"].z], "yaw": b["yaw"]}
		if sails.has(int(b["uid"])):
			e["sail"] = true   # T174 Etappe 3
		out.append(e)
	return out

func restore(list: Array, carried_uid: int = -1) -> void:
	var keep_carried_sail := carried_uid >= 0 and sails.has(carried_uid)   # das getragene Boot behaelt sein Segel (Segmentwechsel)
	sails.clear()
	if keep_carried_sail:
		sails[carried_uid] = true
	for e in list:
		if bool(e.get("sail", false)):
			sails[int(e["uid"])] = true
	carried = carried_uid
	for uid in _nodes.keys():
		(_nodes[uid] as Node3D).queue_free()
	_nodes.clear()
	boats.clear()
	for e in list:
		var p: Array = e["pos"]
		add(int(e["uid"]), Vector3(float(p[0]), float(p[1]), float(p[2])), float(e.get("yaw", 0.0)))

# ---------------------------------------------------------------- Ansicht

func _spawn(b: Dictionary) -> void:
	var n := Node3D.new()
	n.name = "Boat_%d" % b["uid"]
	_box(n, Vector3(0, 0.2, 0), Vector3(1.2, 0.4, 2.6), Color(0.45, 0.30, 0.16))
	_box(n, Vector3(0, 0.45, -1.15), Vector3(0.9, 0.5, 0.3), Color(0.42, 0.28, 0.15))   # Bug
	_box(n, Vector3(0, 0.45, 1.15), Vector3(0.9, 0.3, 0.3), Color(0.42, 0.28, 0.15))
	_box(n, Vector3(0, 0.42, 0.0), Vector3(1.0, 0.06, 0.4), Color(0.62, 0.46, 0.26))    # Ruderbank
	for side in [-1.0, 1.0]:
		_oar(n, side)
	if sails.has(int(b["uid"])):
		_sail(n)
	add_child(n)
	_nodes[b["uid"]] = n
	_sync(b)

## T105: Ruder: Dollen auf dem Bootsrand, Schaft vom Griff im Boot (innen ueber der Ruderbank) durch die Dolle schraeg nach aussen unten,
## Blatt am Ende knapp unter der Wasserlinie (Wasserlinie = lokal y 0,12). Gehoert zum Boot (Kindknoten), keine freistehenden Leisten.
const OAR_GRIP := Vector2(0.35, 0.66)    ## (x, y) des Griffs, Seite +1 (Spiegel fuer -1)
const OAR_BLADE := Vector2(1.5, 0.10)    ## Mitte des Blatts
func _oar(parent: Node3D, side: float) -> void:
	var oar := Node3D.new()
	oar.name = "OarR" if side > 0.0 else "OarL"
	var a := Vector3(OAR_GRIP.x * side, OAR_GRIP.y, 0.1)
	var z := Vector3(OAR_BLADE.x * side, OAR_BLADE.y, 0.1)
	var dir := z - a
	var len := dir.length()
	var ang := atan2(-dir.y, absf(dir.x))   # Neigung nach unten (rad)
	var shaft := Node3D.new()
	shaft.name = "Shaft"
	shaft.position = (a + z) * 0.5
	shaft.rotation.z = -ang * side
	oar.add_child(shaft)
	_box(shaft, Vector3.ZERO, Vector3(len + 0.2, 0.05, 0.05), Color(0.55, 0.40, 0.22))      # Schaft (laeuft ueber den Griff hinaus)
	_box(shaft, Vector3((len * 0.5 - 0.12) * side, 0.0, 0.0), Vector3(0.36, 0.035, 0.2), Color(0.62, 0.46, 0.26))   # Blatt am Aussenende
	_box(oar, Vector3(0.62 * side, 0.45, 0.1), Vector3(0.08, 0.1, 0.08), Color(0.3, 0.3, 0.32))   # Dolle am Bootsrand
	oar.set_meta("grip", a)
	oar.set_meta("blade", z)
	parent.add_child(oar)

## T174 Etappe 3: Mast (3 m), Baum und ein dreieckiges Tuch (beidseitig sichtbar), vorne im Boot.
func _sail(parent: Node3D) -> void:
	var rig := Node3D.new()
	rig.name = "Sail"
	_box(rig, Vector3(0, 1.85, -0.45), Vector3(0.09, 3.0, 0.09), Color(0.50, 0.36, 0.20))   # Mast
	_box(rig, Vector3(0, 0.75, 0.25), Vector3(0.06, 0.06, 1.5), Color(0.50, 0.36, 0.20))    # Baum
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var top := Vector3(0.02, 3.25, -0.42)
	var foot := Vector3(0.02, 0.82, -0.42)
	var clew := Vector3(0.02, 0.82, 0.98)
	st.set_normal(Vector3.RIGHT)
	for v in [top, clew, foot]:
		st.add_vertex(v)
	var cloth := MeshInstance3D.new()
	cloth.name = "Cloth"
	cloth.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.93, 0.89, 0.78)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.95
	cloth.material_override = m
	rig.add_child(cloth)
	parent.add_child(rig)

func _box(parent: Node3D, c: Vector3, s: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.position = c
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	PieceMaterial.apply(m, PieceMaterial.WOOD)   # T79
	mi.material_override = m
	parent.add_child(mi)

func _sync(b: Dictionary) -> void:
	if _nodes.has(b["uid"]):
		var n := _nodes[b["uid"]] as Node3D
		n.position = Vector3(b["pos"].x, b["pos"].y - 0.12 + sway_offset(b["uid"]), b["pos"].z)
		n.rotation.y = b["yaw"]
