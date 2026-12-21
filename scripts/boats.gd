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
## T320: Floss: langsamer als das Ruderboot, kein Segel. uid -> true (auch das getragene).
const RAFT_SPEED := 3.5
var rafts := {}
var sleds := {}               ## T456: uid -> true: Schlitten statt Boot (gleiche Liste, damit Spielstand und Segmentablage mitlaufen)
const REACH := 3.5            ## Einsteigen: hoechstens so weit waagerecht
const MIN_DEPTH := 0.4        ## Mindesttiefe unter dem Boot (m)
const SHORE_SPOT_R := 8.0     ## Absetzen: Wasser hoechstens so weit vom Zielpunkt
const EXIT_MAX_DEPTH := 0.6   ## Aussteigen: hoechstens so tief (Waten), darunter Schwimmtiefe
const EXIT_SEARCH_R := 10.0
const STROKE_MIN := 0.4      ## T449: Grenzen des Schlagtakts (Schlaege/s)
const STROKE_MAX := 2.0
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
	boats.append({"uid": uid, "pos": pos, "yaw": yaw, "stroke": 0.0, "speed": 0.0, "sway": 0.0, "sway_t": 0.0})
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
		if sleds.has(int(b["uid"])):
			continue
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
			b["speed"] = 0.0
			_settle(b, dt, false)
		return b.get("pos", Vector3.ZERO)
	if wish.length() > 1.0:
		wish = wish.normalized()
	var d := wish * (SAIL_SPEED if sails.has(uid) else (RAFT_SPEED if rafts.has(uid) else ROW_SPEED)) * dt
	var p: Vector3 = b["pos"]
	var moved := false
	b["speed"] = 0.0
	for cand: Vector2 in [d, Vector2(d.x, 0.0), Vector2(0.0, d.y)]:
		if cand.length() < 1e-6:
			continue
		var nx := p.x + cand.x
		var nz := p.z + cand.y
		if in_water(nx, nz):
			b["speed"] = cand.length() / maxf(dt, 1e-6)   # T449: tatsaechliche Fahrt (m/s), nicht der Wunsch
			b["pos"] = Vector3(nx, terrain.water_surface_at(nx, nz), nz)
			b["yaw"] = lerp_angle(float(b["yaw"]), atan2(-cand.x, -cand.y), minf(1.0, 6.0 * dt))
			moved = true
			break
	_settle(b, dt, moved)
	if moved and not sails.has(uid):   # T449: mit Segel rudert niemand - kein Ruderschlag (statt dessen Bugwelle, Feedback)
		# Takt an der Fahrt: STROKE_RATE * (Fahrt / ROW_SPEED), begrenzt auf STROKE_MIN..STROKE_MAX
		b["stroke"] += clampf(STROKE_RATE * float(b["speed"]) / ROW_SPEED, STROKE_MIN, STROKE_MAX) * dt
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

## T449: tatsaechliche Fahrt des Boots im letzten Schritt (m/s), 0 im Stand oder blockiert.
func speed_of(uid: int) -> float:
	var b := by_uid(uid)
	return 0.0 if b.is_empty() else float(b.get("speed", 0.0))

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
			auto = {}   # T229: aussteigen beendet die Zielfahrt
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
	if rafts.has(carried):
		notice.emit("Ein Floss traegt kein Segel")
		return "Ein Floss traegt kein Segel"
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
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == COURSE_KEY and player != null and player.riding >= 0 \
			and not player.ui_blocked:
		if course_key():   # T376: am Steuer haelt P den Kurs (Autopilot auf hoher See)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_T and player != null and player.riding >= 0 \
			and not player.ui_blocked:
		if autopilot_key():   # T229: am Steuer startet T den Autopiloten (statt des Chats)
			get_viewport().set_input_as_handled()
		return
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
		var ap := ""   # T376: Hinweis auf den Autopiloten (Taste P), solange er etwas bewirken kann
		var bb := by_uid(player.riding)
		if course_active():
			ap = "   -   P: Autopilot an/aus (an)"
		elif not bb.is_empty() and open_sea(bb["pos"].x, bb["pos"].z):
			ap = "   -   P: Autopilot an/aus"
		return [{"text": "Aussteigen" + ap, "key": &"e", "force": true, "act": interact}, {"text": "Aussteigen", "key": &"shift_e", "force": true, "act": interact}]
	if player.gliding or player.riding_pony >= 0:
		return []
	var out := []
	for b in boats:
		if sleds.has(int(b["uid"])):
			continue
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
		if rafts.has(int(b["uid"])):
			e["raft"] = true   # T320
		if sleds.has(int(b["uid"])):
			e["sled"] = true   # T456
			var sv: Vector2 = b.get("vel", Vector2.ZERO)
			e["vel"] = [sv.x, sv.y]
		out.append(e)
	return out

func restore(list: Array, carried_uid: int = -1) -> void:
	var keep_carried_sail := carried_uid >= 0 and sails.has(carried_uid)   # das getragene Boot behaelt sein Segel (Segmentwechsel)
	sails.clear()
	if keep_carried_sail:
		sails[carried_uid] = true
	var keep_carried_raft := carried_uid >= 0 and rafts.has(carried_uid)
	rafts.clear()
	if keep_carried_raft:
		rafts[carried_uid] = true
	sleds.clear()
	for e in list:
		if bool(e.get("raft", false)):
			rafts[int(e["uid"])] = true
		if bool(e.get("sled", false)):
			sleds[int(e["uid"])] = true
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
		if sleds.has(int(e["uid"])):
			var ev: Array = e.get("vel", [0.0, 0.0])
			by_uid(int(e["uid"]))["vel"] = Vector2(float(ev[0]), float(ev[1]))   # T456

# ---------------------------------------------------------------- Ansicht

func _spawn(b: Dictionary) -> void:
	var n := Node3D.new()
	n.name = "Boat_%d" % b["uid"]
	if sleds.has(int(b["uid"])):
		n.name = "Sled_%d" % b["uid"]
		n.add_child(Sleds.model())
		add_child(n)
		_nodes[b["uid"]] = n
		_sync(b)
		return
	if rafts.has(int(b["uid"])):
		_raft(n)
		add_child(n)
		_nodes[b["uid"]] = n
		_sync(b)
		return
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
	_apply_mast(int(b["uid"]), int(b["uid"]) == _mast_faded)   # T244: neu gebauter Knoten (Segel, Segmentwechsel) behaelt den Zustand

## T320: Floss: sieben Bambushalme laengs, zwei Querhoelzer.
func _raft(n: Node3D) -> void:
	for k in 7:
		_box(n, Vector3(-0.78 + 0.26 * float(k), 0.16, 0), Vector3(0.22, 0.2, 2.6 - 0.12 * float(k % 2)), Color(0.70, 0.68, 0.30) if k % 2 == 0 else Color(0.58, 0.60, 0.24))
	for z in [-0.85, 0.85]:
		_box(n, Vector3(0, 0.29, float(z)), Vector3(1.9, 0.08, 0.16), Color(0.45, 0.32, 0.14))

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
	rig.get_child(-1).name = "Mast"
	_box(rig, Vector3(0, 0.75, 0.25), Vector3(0.06, 0.06, 1.5), Color(0.50, 0.36, 0.20))    # Baum
	rig.get_child(-1).name = "Boom"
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

## T244: Sitzt der LOKALE Spieler in einem Boot, werden Mast und Baum dieses Boots halbtransparent (Segeltuch bleibt deckend). Rein lokal:
## `player` ist der eigene Spieler, Mitspieler-Boote und Stand daneben bleiben deckend; nichts davon geht ueber das Netz.
const MAST_ALPHA := 0.35
var _mast_faded := -1   ## uid des Boots mit halbtransparentem Mast (-1 = keins)

## T376: Anzeige: Symbol, Peilung und Kurslinie (Strich = Kurs relativ zur Blickrichtung) oben in der Mitte, solange der Kurs gehalten wird.
var _course_box: Control

func setup_hud(hud: CanvasLayer) -> void:
	_course_box = Control.new()
	_course_box.name = "CourseHud"
	_course_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_course_box.size = Vector2(240.0, 44.0)
	_course_box.anchor_left = 0.5
	_course_box.anchor_right = 0.5
	_course_box.offset_left = -120.0
	_course_box.offset_right = 120.0
	_course_box.offset_top = 96.0
	_course_box.offset_bottom = 140.0
	_course_box.visible = false
	_course_box.draw.connect(_draw_course)
	hud.add_child(_course_box)

func _draw_course() -> void:
	var c := _course_box
	var f := ThemeDB.fallback_font
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, 0.45))
	c.draw_string(f, Vector2(8.0, 18.0), "\u25B2 Autopilot - Kurs %03d" % course_bearing(), HORIZONTAL_ALIGNMENT_LEFT, -1.0, 16, Color(1.0, 0.95, 0.80))
	c.draw_line(Vector2(10.0, 34.0), Vector2(230.0, 34.0), Color(1, 1, 1, 0.5), 2.0)
	var dir: Vector2 = course.get("dir", Vector2.UP)
	var yaw := float(player.get("yaw")) if player != null else 0.0
	var fw := Vector2(-sin(yaw), -cos(yaw))
	var rt := Vector2(cos(yaw), -sin(yaw))
	var diff := atan2(dir.dot(rt), dir.dot(fw))
	var x := 120.0 + clampf(diff / (PI * 0.5), -1.0, 1.0) * 100.0
	c.draw_line(Vector2(x, 26.0), Vector2(x, 42.0), Color(1.0, 0.85, 0.25), 3.0)
	c.draw_line(Vector2(120.0, 30.0), Vector2(120.0, 38.0), Color(1, 1, 1, 0.9), 1.0)

func _process(_delta: float) -> void:
	if _course_box != null:
		_course_box.visible = course_active()
		if _course_box.visible:
			_course_box.queue_redraw()
	if course_active() and (player == null or player.riding < 0 or int(course["uid"]) != player.riding):
		course_off("Boot verlassen")
	update_mast()

func update_mast() -> void:
	var want: int = player.riding if player != null and is_instance_valid(player) else -1
	if want == _mast_faded:
		return
	var old := _mast_faded
	_mast_faded = want
	_apply_mast(old, false)
	_apply_mast(want, true)

func _apply_mast(uid: int, faded: bool) -> void:
	if uid < 0 or not _nodes.has(uid):
		return
	for part in ["Sail/Mast", "Sail/Boom"]:
		var mi := (_nodes[uid] as Node3D).get_node_or_null(part) as MeshInstance3D
		if mi == null:
			continue
		var m := mi.material_override as StandardMaterial3D
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if faded else BaseMaterial3D.TRANSPARENCY_DISABLED
		m.albedo_color.a = MAST_ALPHA if faded else 1.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if faded else GeometryInstance3D.SHADOW_CASTING_SETTING_ON

## Deckkraft eines Rigg-Teils ("Mast", "Boom", "Cloth") von Boot uid; -1 wenn es das Teil nicht gibt (Pruefstand).
func rig_alpha(uid: int, part: String) -> float:
	if not _nodes.has(uid):
		return -1.0
	var mi := (_nodes[uid] as Node3D).get_node_or_null("Sail/" + part) as MeshInstance3D
	if mi == null:
		return -1.0
	var m := mi.material_override as StandardMaterial3D
	return m.albedo_color.a if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else 1.0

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
		if sleds.has(int(b["uid"])):   # T456: der Schlitten liegt auf dem Schnee, nicht im Wasser
			n.position = b["pos"]
			n.rotation.y = b["yaw"]
			return
		n.position = Vector3(b["pos"].x, b["pos"].y - 0.12 + sway_offset(b["uid"]), b["pos"].z)
		n.rotation.y = b["yaw"]

# ---------------------------------------------------------------- T229 Autopilot zu bekannten Inseln
## Am Steuer T: Ziel = naechstes BETRETENES Archipel (Segments.visited: Heimat immer, sonst ein Segment, auf dessen Land der Spieler stand; im
## Spielstand "segments"[k]["betreten"]). Kandidaten: das eigene Segment und Nachbarn, deren Landquadrat hoechstens AUTO_RANGE entfernt ist (Sichtweite der
## Silhouette), nach Entfernung sortiert; erneutes T nimmt das naechste. Zielpunkt im eigenen Segment: naechstes Ufer (echtes Gelaende, gerade Linie nur ueber
## Wasser); beim Nachbarn grob die naechste Landzelle seiner Kartenmaske, nach dem Segmentwechsel am echten Ufer nachgefuehrt.
## Das Boot faehrt volle Fahrt (Ruder 5, Segel 9 m/s) geradeaus zum Zielpunkt, ab AUTO_ARRIVE vor dem Ziel langsamer und haelt an.
## A/D/W/S uebernimmt sofort (Autopilot aus, Meldung). Nur auf offener See (nicht auf einem See).
const AUTO_RANGE := 3500.0     ## Nachbarn: Landquadrat hoechstens so weit (Segments.SIL_R)
const AUTO_ARRIVE := 40.0      ## ab hier langsamer
const AUTO_STOP := 1.5         ## Zielpunkt erreicht
const AUTO_MIN_FAC := 0.08     ## kleinste Fahrt beim Anlegen (Anteil der vollen)
const AUTO_COAST_MAX := 6000.0 ## Ufersuche im eigenen Segment: so weit
const NO_TARGET := "Kein Ziel — noch keine Insel besucht"
const AUTO_TAKEOVER := "Autopilot aus — Hand am Ruder"
const AUTO_NOT_SEA := "Autopilot nur auf offener See"
var segments: Segments
var auto := {}                 ## laufende Zielfahrt: {ij, name, aim_g (global x/z), refined, still}
var auto_runs := 0             ## Zahl der begonnenen Zielfahrten (Pruefstand)
var beacons := Callable()      ## T323: () -> {Segment: Lage (global)} der Leuchttuerme - auch unbesucht und beliebig weit ein Ziel
var auto_last_ij := Vector2i(99, 99)

func auto_active() -> bool:
	return not auto.is_empty() or not course.is_empty()

# ---------------------------------------------------------------- T376: Kurshalten auf hoher See (Taste P)

const COURSE_AHEAD := 40.0     ## Land oder Untiefe in dieser Entfernung voraus (Kurslinie) schaltet ab
const COURSE_STEP := 8.0       ## Abtastabstand auf der Kurslinie
const COURSE_SHALLOW := 1.0    ## Wassertiefe darunter gilt als Untiefe
const COURSE_ENEMY_R := 20.0   ## Gegner naeher als das schaltet ab
const COURSE_KEY := KEY_P
var course := {}               ## laufender Kurs: {dir: Vector2 (Welt x/z, Laenge 1), uid, q0 (Herzviertel beim Einschalten)}
var course_runs := 0           ## Zahl der Einschaltungen (Pruefstand)
var vitals: Vitals
var creatures: Creatures

func course_active() -> bool:
	return not course.is_empty()

## Grund, warum der Kurs hier nicht mehr gehalten werden darf ("" = frei). b = das gefahrene Boot.
func course_violation(b: Dictionary) -> String:
	var p := Vector2(b["pos"].x, b["pos"].z)
	var dir: Vector2 = course["dir"]
	var r := COURSE_STEP
	while r <= COURSE_AHEAD + 0.01:
		var q := p + dir * r
		if not in_water(q.x, q.y):
			return "Land voraus"
		if depth_at(q.x, q.y) < COURSE_SHALLOW:
			return "Untiefe voraus"
		r += COURSE_STEP
	if segments != null and segments.enabled and not segments.local_limits().has_point(p + dir * COURSE_AHEAD):   # T452: die Segmentgrenze ist kein Abbruchgrund mehr, nur der Rand der Welt
		return "Rand der Welt erreicht"
	if vitals != null and vitals.quarters < int(course["q0"]):
		return "Schaden"
	if creatures != null:
		for cr in creatures.list:
			if cr["state"] == &"dead" or cr["state"] == &"hidden":
				continue
			var cp: Vector3 = cr["pos"]
			if Vector2(cp.x - p.x, cp.z - p.y).length() < COURSE_ENEMY_R:
				return "Gegner in der Naehe"
	return ""

func course_off(why: String) -> void:
	if course.is_empty():
		return
	course = {}
	course_paused = false
	notice.emit("Autopilot aus: " + why)

## P am Steuer: Kurs halten an/aus. true, wenn die Taste verbraucht wurde.
func course_key() -> bool:
	if player == null or player.riding < 0:
		return false
	if course_active():
		course_off("Taste")
		return true
	var b := by_uid(player.riding)
	if b.is_empty():
		return false
	var from := Vector2(b["pos"].x, b["pos"].z)
	if not open_sea(from.x, from.y):
		notice.emit(AUTO_NOT_SEA)
		return true
	auto = {}   # eine Zielfahrt (T) wird durch den Kurs abgeloest
	var yaw_b := float(b["yaw"])
	var dir := Vector2(-sin(yaw_b), -cos(yaw_b))   # Bug des Bootes (row(): yaw = atan2(-x, -z))
	course = {"dir": dir, "uid": player.riding, "q0": vitals.quarters if vitals != null else 0}
	var why := course_violation(b)
	if why != "":
		course = {}
		notice.emit("Kein Autopilot: " + why)
		return true
	course_runs += 1
	course_paused = false
	notice.emit("Autopilot an: Kurs %03d (P: aus)" % course_bearing())
	return true

## Peilung des gehaltenen Kurses in Grad (0 = Nord = -z, im Uhrzeigersinn).
func course_bearing() -> int:
	if course.is_empty():
		return 0
	var d: Vector2 = course["dir"]
	return int(round(fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0))) % 360

## T452: Ueberfahrt unter Autopilot. COURSE_CROSS_M vor der Grenze wird das Nachbarsegment angefordert; waehrend des Ladens (hoechstens COURSE_LOAD_S)
## fahrt das Boot mit halber Fahrt weiter, danach pausiert der Autopilot und faehrt nach dem Laden weiter.
const COURSE_CROSS_M := 30.0
const COURSE_PREP_M := 1500.0   ## so weit voraus wird das Nachbarsegment in Fahrtrichtung schon vorgebaut
const COURSE_LOAD_S := 3.0
const COURSE_HALF := 0.5
const MSG_CROSSED := "Neues Archipel - Kurs laeuft weiter"
const MSG_PAUSED := "Segment laedt noch - Autopilot pausiert"
const MSG_NO_WATER := "Kein Wasser voraus"
var course_crossings := 0      ## Zahl der Uebergaenge unter Autopilot (Pruefstand)
var course_paused := false     ## wartet auf das Segment (Pruefstand)

func _on_seg_switched(_from: Vector2i, _to: Vector2i) -> void:
	if course.is_empty():
		return
	course["crossed"] = true
	course["wait"] = 0.0
	course_paused = false
	course_crossings += 1
	notice.emit(MSG_CROSSED)

func _course_wish(uid: int, hand: Vector2, dt: float) -> Vector2:
	if hand.length() > 0.1:
		course_off("Hand am Ruder")
		return Vector2.ZERO
	var b := by_uid(uid)
	if b.is_empty() or uid != int(course["uid"]):
		course = {}
		return Vector2.ZERO
	var p := Vector2(b["pos"].x, b["pos"].z)
	if segments != null and not segments.switched.is_connected(_on_seg_switched):
		segments.switched.connect(_on_seg_switched)
	if course.get("crossed", false):   # erster Schritt im neuen Segment: steht das Boot im Nichts, zurueck an die letzte Wasserstelle
		course["crossed"] = false
		if not in_water(p.x, p.y):
			var lw: Vector2 = _to_local(course.get("last_water_g", _to_global(p)))
			b["pos"] = Vector3(lw.x, terrain.water_surface_at(lw.x, lw.y), lw.y)
			_sync(b)
			course_off(MSG_NO_WATER)
			return Vector2.ZERO
	if in_water(p.x, p.y):
		course["last_water_g"] = _to_global(p)
	var why := course_violation(b)
	if why != "":
		course_off(why)
		return Vector2.ZERO
	var fac := 1.0
	if segments != null and segments.enabled:
		segments.prepare_ahead(p + (course["dir"] as Vector2) * COURSE_PREP_M)
		var st := segments.cross_ahead(p + (course["dir"] as Vector2) * COURSE_CROSS_M)
		if st.begins_with("blocked"):
			course_off("Ueberfahrt nicht moeglich - " + st.substr(9))
			return Vector2.ZERO
		if st == "switched":
			return course["dir"]   # _on_seg_switched hat gemeldet; das Boot steht jetzt im neuen Segment
		if st == "loading":
			course["wait"] = float(course.get("wait", 0.0)) + dt
			if float(course["wait"]) > COURSE_LOAD_S:
				if not course_paused:
					course_paused = true
					notice.emit(MSG_PAUSED)
				return Vector2.ZERO
			fac = COURSE_HALF
		else:
			course["wait"] = 0.0
	return (course["dir"] as Vector2) * fac

func _cur_ij() -> Vector2i:
	return segments.cur if segments != null else Vector2i.ZERO

func _to_local(g: Vector2) -> Vector2:
	return g - Vector2(_cur_ij()) * (segments.spacing if segments != null else 0.0)

func _to_global(l: Vector2) -> Vector2:
	return l + Vector2(_cur_ij()) * (segments.spacing if segments != null else 0.0)

## Offene See: Wasser des Meeres (kein See darueber).
func open_sea(x: float, z: float) -> bool:
	return in_water(x, z) and terrain.lake_id_at(x, z) < 0 and absf(terrain.water_surface_at(x, z) - terrain.water_level) < 0.05

## Zielpunkt am naechsten Ufer im geladenen Segment (lokal), Vector2.INF wenn keins in AUTO_COAST_MAX. Grob (40 m) suchen, dann fein,
## danach die gerade Linie ab `from` pruefen: der Zielpunkt liegt vor der ersten Stelle, an der das Boot nicht mehr fahren kann.
func coast_aim(from: Vector2) -> Vector2:
	var hit := Vector2.INF
	var r := 40.0
	while r <= AUTO_COAST_MAX and hit == Vector2.INF:
		var n := clampi(int(TAU * r / 40.0), 16, 1024)
		var best := INF
		for k in n:
			var a := TAU * k / n
			var q := from + Vector2(cos(a), sin(a)) * r
			if not in_water(q.x, q.y):
				var d := q.distance_to(from)
				if d < best:
					best = d
					hit = q
		r += 40.0
	if hit == Vector2.INF:
		return hit
	# fein: um die grobe Fundrichtung +-1 Zelle, Radius in 2-m-Schritten
	var a0 := (hit - from).angle()
	var r0 := from.distance_to(hit)
	var best_r := r0
	var best_a := a0
	for k in range(-20, 21):
		var a := a0 + k * (2.0 / maxf(r0, 1.0))
		var rr := maxf(r0 - 42.0, 0.0)
		while rr <= best_r:
			var q := from + Vector2(cos(a), sin(a)) * rr
			if not in_water(q.x, q.y):
				best_r = rr
				best_a = a
				break
			rr += 2.0
	var dir := Vector2(cos(best_a), sin(best_a))
	var s := 0.0
	var last_ok := from
	while s < best_r:
		var q := from + dir * s
		if not in_water(q.x, q.y):
			break
		last_ok = q
		s += 1.0
	return last_ok

## Grober Zielpunkt beim Nachbarn ij (lokal): naechste Landzelle seiner Kartenmaske; solange sie rechnet, der naechste Punkt seines Landquadrats.
func mask_aim(from: Vector2, ij: Vector2i) -> Vector2:
	var c := Vector2(ij - _cur_ij()) * segments.spacing
	var half := segments.land_m * 0.5
	var mask := segments.outline_mask(ij)
	if mask.size() != Silhouette.GRID * Silhouette.GRID:
		return Vector2(clampf(from.x, c.x - half, c.x + half), clampf(from.y, c.y - half, c.y + half))
	var best := Vector2.INF
	for j in Silhouette.GRID:
		for i in Silhouette.GRID:
			if mask[j * Silhouette.GRID + i] == 1:
				var q := c + Vector2(-half + float(i) / (Silhouette.GRID - 1) * segments.land_m, -half + float(j) / (Silhouette.GRID - 1) * segments.land_m)
				if q.distance_squared_to(from) < best.distance_squared_to(from):
					best = q
	return best

## Ziele ab der lokalen Position `from`, nach Entfernung: [{ij, name, aim_g, dist, refined}].
func autopilot_targets(from: Vector2) -> Array:
	var out := []
	var known: Dictionary = segments.visited if segments != null else {"0_0": true}
	var lit: Dictionary = beacons.call() if beacons.is_valid() else {}
	var ijs: Array = known.keys().map(func(k): return Segments._ij_of(str(k)))
	for l in lit:
		if not ijs.has(l):
			ijs.append(l)
	for ij: Vector2i in ijs:
		var aim := Vector2.INF
		var refined := ij == _cur_ij()
		if refined:
			aim = coast_aim(from)
		elif segments != null and segments.enabled and segments.land_dist(from, ij) <= AUTO_RANGE:
			aim = mask_aim(from, ij)
		if aim == Vector2.INF and not refined and lit.has(ij):
			aim = _to_local(lit[ij])   # Leuchtturm: direkt ansteuern, am Ufer wird nach dem Wechsel nachgefuehrt
		if aim != Vector2.INF:
			out.append({"ij": ij, "name": Waystone.seg_label(ij), "aim_g": _to_global(aim), "dist": from.distance_to(aim), "refined": refined})
	out.sort_custom(func(a, b): return a["dist"] < b["dist"])
	return out

## T am Steuer: Zielfahrt beginnen bzw. zum naechsten Ziel wechseln. true, wenn die Taste verbraucht wurde.
func autopilot_key() -> bool:
	if player == null or player.riding < 0:
		return false
	course = {}   # T376: die Zielfahrt loest einen gehaltenen Kurs ab
	var b := by_uid(player.riding)
	if b.is_empty():
		return false
	var from := Vector2(b["pos"].x, b["pos"].z)
	if not open_sea(from.x, from.y):
		auto = {}
		notice.emit(AUTO_NOT_SEA)
		return true
	var list := autopilot_targets(from)
	if list.is_empty():
		auto = {}
		notice.emit(NO_TARGET)
		return true
	var pick: Dictionary = list[0]
	if auto_active():   # erneutes T: das naechste Ziel nach dem laufenden (reihum)
		for i in list.size():
			if list[i]["ij"] == auto["ij"]:
				pick = list[(i + 1) % list.size()]
				break
	auto = {"ij": pick["ij"], "name": pick["name"], "aim_g": pick["aim_g"], "refined": pick["refined"], "still": 0.0, "last": from}
	auto_runs += 1
	notice.emit("Autopilot: %s (%.0f m) — A/D/W/S uebernimmt" % [pick["name"], pick["dist"]])
	return true

func autopilot_off(msg: String) -> void:
	if auto_active():
		auto = {}
		notice.emit(msg)

## Je Bootsschritt (PlayerController._step_boat): Wunschrichtung des Autopiloten (Welt x/z, Laenge = Anteil der vollen Fahrt), ZERO = steht.
## `hand` = Eingabe des Spielers (A/D/W/S): uebernimmt sofort.
func autopilot_wish(uid: int, hand: Vector2, dt: float) -> Vector2:
	if course_active():
		return _course_wish(uid, hand, dt)
	if not auto_active():
		return Vector2.ZERO
	if hand.length() > 0.1:
		autopilot_off(AUTO_TAKEOVER)
		return Vector2.ZERO
	var b := by_uid(uid)
	if b.is_empty():
		auto = {}
		return Vector2.ZERO
	var p := Vector2(b["pos"].x, b["pos"].z)
	if not auto["refined"] and auto["ij"] == _cur_ij():   # Nachbar ist jetzt das geladene Segment: am echten Ufer nachfuehren
		var a := coast_aim(p)
		if a != Vector2.INF:
			auto["aim_g"] = _to_global(a)
		auto["refined"] = true
	var aim := _to_local(auto["aim_g"])
	var d := p.distance_to(aim)
	# steht das Boot (Ufer, Untiefe) 1 s lang, ist hier Schluss
	if p.distance_to(auto["last"]) < 0.01:
		auto["still"] = float(auto["still"]) + dt
	else:
		auto["still"] = 0.0
	auto["last"] = p
	if d <= AUTO_STOP or (d <= AUTO_ARRIVE and (not auto["refined"] or float(auto["still"]) >= 1.0)):
		var n: String = auto["name"]
		auto = {}
		notice.emit("Angekommen — %s" % n)
		return Vector2.ZERO
	if float(auto["still"]) >= 1.0:
		autopilot_off("Autopilot aus — Weg versperrt")
		return Vector2.ZERO
	return (aim - p).normalized() * clampf(d / AUTO_ARRIVE, AUTO_MIN_FAC, 1.0)
