class_name Fishing
extends Node3D

## T412: Fischernetz als Werkzeug (Pilotfall des Gegenstands-Systems, data/items.gd). Q waehlt das Netz (HandTool), am Wasser wirft LMB es aus:
##   Auswerfen  0,6 s im Bogen, das Netz oeffnet sich im Flug (Radius 0,3 -> 1,4 m), landet mit Ring-Spritzern, ein Schwimmer sitzt auf dem Wasser.
##   Warten     das Netz liegt auf dem Wasser, der Schwimmer wippt (2 px ~ 0,02 m, 1 Hz). Nach CATCH_S (20 s ab LMB) ist ein Fisch im Inventar.
##   Einholen   die Leine zieht, das Netz schliesst sich ueber 0,8 s (1,4 -> 0,3 m) und kommt zur Hand zurueck; mit Fang zappelt der Fisch 0,5 s, dann ins Inventar.
## LMB waehrend des Wartens holt das Netz sofort ein - leer ("Nichts im Netz"). Weg vom Wasser (Werkzeug gewechselt, Schwimmen, > LEASH m) bricht ab: leer.
## Animation und Fang sind lokal (kein Netzpaket); Mitspieler sehen nichts davon.

signal notice(msg: String)

enum S { IDLE, CAST, WAIT, HAUL, FLOP }
const CAST_S := 0.6
const HAUL_S := 0.8
const FLOP_S := 0.5
const CATCH_S := 20.0          ## von LMB bis der Fisch im Inventar liegt
const R_CLOSED := 0.3
const R_OPEN := 1.4
const ARC_H := 1.2
const REACH_MIN := 9.0         ## naeher landet das Netz unter dem Bildrand (Augenhoehe, Blick waagerecht)
const REACH_MAX := 14.0
const MIN_DEPTH := 0.3         ## so tief muss das Wasser am Landepunkt sein
const LEASH := 22.0
const BOB_AMP := 0.02
const FISH := &"fish"
const HAND_OFFSET := Vector3(0.34, -0.32, -0.6)
const NET_COL := Color(0.45, 0.78, 0.80)   ## nur noch Altwert (T431: Blob); die Masche nimmt MESH_COL
## T431: Netzstruktur statt Blob. Alles in Einheiten des offenen Netzes (Radius 1 = R_OPEN), Knoten-Skalierung (r, r/R_OPEN, r).
const ROPE_COL := Color(0.72, 0.66, 0.52)      ## Tau, sandbeige
const MESH_COL := Color(0.45, 0.72, 0.80)      ## Masche, schwach wasserblau
const MESH_ALPHA := 0.16                        ## Ticket: hoechstens 0,20
const SINK_COL := Color(0.16, 0.15, 0.14)
const ROPE_W := 0.03                            ## m bei offenem Netz
const SAG := 0.18                               ## m, Mitte haengt durch (Trichter)
const SPOKES := 8
const RING_FRACS := [1.0, 0.7, 0.4]
const SINKERS := 6
const SINK_R := 0.04
const NET_PRIO := 5                            ## nach dem Wasser (depth_draw_never) zeichnen: der durchhaengende Teil bleibt sichtbar, nicht unter der Wasserflaeche versteckt

var player: Node3D
var camera: Camera3D
var terrain: HeightField
var inventory: Inventory
var hand: HandTool
var state := S.IDLE
var t := 0.0                    ## Sekunden im Zustand
var since_cast := 0.0           ## Sekunden seit LMB (Auswerfen + Warten)
var target := Vector3.ZERO      ## Landepunkt auf der Wasserflaeche
var catches := 0                ## gefangene Fische (Pruefung)
var casts := 0
var will_catch := true
var radius := R_CLOSED
var _from := Vector3.ZERO
var _net: MeshInstance3D
var _float: MeshInstance3D
var _line: MeshInstance3D
var _fish: MeshInstance3D
var _rings: Array[MeshInstance3D] = []

func _init() -> void:
	name = "Fishing"
	top_level = true

func setup(p: Node3D, cam: Camera3D, f: HeightField, inv: Inventory, h: HandTool) -> void:
	player = p
	camera = cam
	terrain = f
	inventory = inv
	hand = h
	hand.fishing = self
	_build()

static func _mat(col: Color, alpha := 1.0, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(col.r, col.g, col.b, alpha)
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # billig: kein Licht, keine Schatten je Pixel
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if alpha < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if emit > 0.0:
		m.albedo_color = Color(minf(col.r * (1.0 + emit * 0.5), 1.0), minf(col.g * (1.0 + emit * 0.5), 1.0), minf(col.b * (1.0 + emit * 0.5), 1.0), alpha)   # ungeschattet: Leuchten als hellere Farbe
	return m

func _build() -> void:
	_net = MeshInstance3D.new()
	_net.name = "Net"
	_net.mesh = build_net_mesh()
	_net.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # ungeschattet: im Wasser nie schwarz
	add_child(_net)
	var sph := SphereMesh.new()
	sph.radius = 0.09
	sph.height = 0.18
	_float = MeshInstance3D.new()
	_float.name = "Float"
	_float.mesh = sph
	_float.material_override = _mat(Color(0.95, 0.20, 0.15), 1.0, 0.4)
	add_child(_float)
	var bx := BoxMesh.new()
	bx.size = Vector3(0.012, 0.012, 1.0)
	_line = MeshInstance3D.new()
	_line.name = "Line"
	_line.mesh = bx
	_line.material_override = _mat(Color(0.95, 0.92, 0.82))
	add_child(_line)
	var fb := BoxMesh.new()
	fb.size = Vector3(0.10, 0.08, 0.34)
	_fish = MeshInstance3D.new()
	_fish.name = "Fish"
	_fish.mesh = fb
	_fish.material_override = _mat(Color(0.80, 0.86, 0.92), 1.0, 0.25)
	add_child(_fish)
	for i in 3:
		var tor := TorusMesh.new()
		tor.inner_radius = 0.88
		tor.outer_radius = 1.0
		tor.rings = 20
		tor.ring_segments = 3
		var r := MeshInstance3D.new()
		r.name = "Ring%d" % i
		r.mesh = tor
		r.material_override = _mat(Color(0.96, 0.99, 1.0), 0.9, 0.6)
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(r)
		_rings.append(r)
	_hide_all()

## Hoehe der Netzflaeche bei Einheitsradius rho (0 = Mitte, 1 = Rand): Trichter, Rand auf der Oberflaeche.
static func sag_at(rho: float) -> float:
	return -SAG * (1.0 - rho * rho)

## Ein Mesh, drei Flaechenteile (Masche, Seile, Senker), einmal gebaut; je Bild aendert sich nur die Skalierung des Knotens.
static func build_net_mesh() -> ArrayMesh:
	var am := ArrayMesh.new()
	# 0: Masche - Fan aus 4 Ringen x 32 Segmenten
	var mv := PackedVector3Array()
	var mi := PackedInt32Array()
	var seg := 32
	var rings := 4
	mv.append(Vector3(0, sag_at(0.0), 0))
	for ri in range(1, rings + 1):
		var rho := float(ri) / rings
		for k in seg:
			var a := TAU * k / seg
			mv.append(Vector3(cos(a) * rho, sag_at(rho), sin(a) * rho))
	for k in seg:
		mi.append_array([0, 1 + k, 1 + (k + 1) % seg])
	for ri in range(1, rings):
		var o0 := 1 + (ri - 1) * seg
		var o1 := 1 + ri * seg
		for k in seg:
			var k2 := (k + 1) % seg
			mi.append_array([o0 + k, o1 + k, o1 + k2, o0 + k, o1 + k2, o0 + k2])
	_add_surface(am, mv, mi, _mat(MESH_COL, MESH_ALPHA))
	# 1: Seile als flache Baender (Breite ROPE_W bei offenem Netz), 0,006 ueber der Masche
	var rv := PackedVector3Array()
	var ruv := PackedVector2Array()
	var ri2 := PackedInt32Array()
	var hw := ROPE_W * 0.5   # Meter; der Shader teilt durch den Knotenradius, damit die Seilstaerke beim Schliessen 0,03 m bleibt
	for sp in SPOKES:
		var a := TAU * sp / SPOKES
		var dir := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-dir.z, 0, dir.x) * hw
		var n := 8
		for j in n + 1:
			var rho := float(j) / n
			var c := dir * rho + Vector3(0, sag_at(rho) + 0.006, 0)
			rv.append(c)
			rv.append(c)
			ruv.append(Vector2(-side.x, -side.z))
			ruv.append(Vector2(side.x, side.z))
		var base := rv.size() - 2 * (n + 1)
		for j in n:
			var q := base + 2 * j
			ri2.append_array([q, q + 1, q + 2, q + 1, q + 3, q + 2])
	for f in RING_FRACS:
		var n2 := 48
		var base2 := rv.size()
		for k in n2 + 1:
			var a := TAU * k / n2
			var dir := Vector3(cos(a), 0, sin(a))
			var c := dir * float(f) + Vector3(0, sag_at(f) + 0.007, 0)
			rv.append(c)
			rv.append(c)
			ruv.append(Vector2(-dir.x, -dir.z) * hw)
			ruv.append(Vector2(dir.x, dir.z) * hw)
		for k in n2:
			var q := base2 + 2 * k
			ri2.append_array([q, q + 1, q + 2, q + 1, q + 3, q + 2])
	_add_surface(am, rv, ri2, _rope_mat(), ruv)
	# 2: Senker - kleine Kugeln (6 x 4) am Rand
	var sv := PackedVector3Array()
	var si := PackedInt32Array()
	var sr := SINK_R / R_OPEN
	for k in SINKERS:
		var a := TAU * (k + 0.5) / SINKERS
		var ctr := Vector3(cos(a), sag_at(1.0), sin(a))
		var b0 := sv.size()
		for lat in range(0, 5):
			var th := PI * lat / 4.0
			for lon in 6:
				var ph := TAU * lon / 6.0
				sv.append(ctr + Vector3(sin(th) * cos(ph), cos(th), sin(th) * sin(ph)) * sr)
		for lat in 4:
			for lon in 6:
				var i0 := b0 + lat * 6 + lon
				var i1 := b0 + lat * 6 + (lon + 1) % 6
				si.append_array([i0, i0 + 6, i1, i1, i0 + 6, i1 + 6])
	_add_surface(am, sv, si, _mat(SINK_COL, 1.0))
	return am

static func _rope_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, shadows_disabled;
uniform vec4 col : source_color = vec4(0.72, 0.66, 0.52, 1.0);
uniform float rad = 1.4;   // Knotenradius: Seilbreite in Metern bleibt konstant, egal wie weit das Netz geschlossen ist
void vertex() { VERTEX.xz += UV / max(rad, 0.05); }
void fragment() { ALBEDO = col.rgb; ALPHA = col.a; }   // ALPHA setzen = transparenter Durchgang: wird NACH dem Wasser gezeichnet
"""
	var m := ShaderMaterial.new()
	m.render_priority = NET_PRIO
	m.shader = sh
	m.set_shader_parameter("col", ROPE_COL)
	m.set_shader_parameter("rad", R_OPEN)
	return m

static func _add_surface(am: ArrayMesh, v: PackedVector3Array, idx: PackedInt32Array, m: Material, uv := PackedVector2Array()) -> void:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	if uv.size() > 0:
		arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if m is BaseMaterial3D:
		(m as BaseMaterial3D).render_priority = NET_PRIO
		(m as BaseMaterial3D).transparency = BaseMaterial3D.TRANSPARENCY_ALPHA   # auch die Senker: transparenter Durchgang, sonst unter dem Wasser versteckt
	am.surface_set_material(am.get_surface_count() - 1, m)

func _hide_all() -> void:
	for n: Node3D in [_net, _float, _line, _fish]:
		n.visible = false
	for r in _rings:
		r.visible = false

## Das Netz ist aus der Hand (Modell in der Hand ausblenden).
func in_hand() -> bool:
	return state == S.IDLE

func busy() -> bool:
	return state != S.IDLE

func hand_pos() -> Vector3:
	return camera.global_transform * HAND_OFFSET if camera != null else Vector3.ZERO

func water_depth(x: float, z: float) -> float:
	return terrain.water_surface_at(x, z) - terrain.height_at(x, z)

## Landepunkt vor dem Spieler (Blickrichtung waagerecht): erster Punkt ab REACH_MIN mit Wasser tiefer als MIN_DEPTH; sonst Vector3.INF.
func find_target() -> Vector3:
	if camera == null or terrain == null:
		return Vector3.INF
	var fwd := -camera.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.01:
		return Vector3.INF
	fwd = fwd.normalized()
	var o: Vector3 = player.global_position
	var d := REACH_MIN
	while d <= REACH_MAX + 0.001:
		var x := o.x + fwd.x * d
		var z := o.z + fwd.z * d
		if water_depth(x, z) >= MIN_DEPTH:
			return Vector3(x, terrain.water_surface_at(x, z), z)
		d += 0.5
	return Vector3.INF

## LMB mit dem Netz in der Hand.
func press() -> void:
	match state:
		S.IDLE:
			var tp := find_target()
			if tp == Vector3.INF:
				notice.emit("Kein Wasser in Wurfweite - das Netz braucht tiefes Wasser 9 bis 14 m vor dir")
				return
			if player.get("swimming") == true:
				notice.emit("Im Wasser kann man kein Netz auswerfen")
				return
			target = tp
			_from = hand_pos()
			state = S.CAST
			t = 0.0
			since_cast = 0.0
			will_catch = true
			casts += 1
			radius = R_CLOSED
			notice.emit("Netz ausgeworfen")
		S.WAIT:
			_start_haul(false)
		_:
			pass   # Wurf und Einholen laufen durch

func _start_haul(with_fish: bool) -> void:
	state = S.HAUL
	t = 0.0
	will_catch = with_fish

func cancel() -> void:
	if state == S.IDLE:
		return
	state = S.IDLE
	_hide_all()
	notice.emit("Nichts im Netz")

func advance(dt: float) -> void:
	if state == S.IDLE:
		return
	if hand != null and (hand.current != &"fishnet" or hand.swimming_now):
		cancel()
		return
	if state != S.FLOP and player != null and Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length() > LEASH:
		notice.emit("Die Leine reisst")
		_start_haul(false)
	t += dt
	if state != S.IDLE:
		since_cast += dt
	match state:
		S.CAST:
			var s := clampf(t / CAST_S, 0.0, 1.0)
			var p := _from.lerp(target, s) + Vector3.UP * ARC_H * sin(PI * s)
			radius = lerpf(R_CLOSED, R_OPEN, s)
			_show_net(p)
			_show_line(hand_pos(), p)
			_float.visible = false
			if t >= CAST_S:
				state = S.WAIT
				t = 0.0
				_splash()
		S.WAIT:
			radius = R_OPEN
			var bob := BOB_AMP * sin(TAU * t)
			var p := target + Vector3(0, 0.015, 0)
			_show_net(p)
			_float.visible = true
			_float.global_position = p + Vector3(0, 0.07 + bob, 0)
			_show_line(hand_pos(), _float.global_position)
			if since_cast >= CATCH_S - HAUL_S - FLOP_S:
				_start_haul(true)
		S.HAUL:
			var s := clampf(t / HAUL_S, 0.0, 1.0)
			radius = lerpf(R_OPEN, R_CLOSED, s)   # die Leine zieht, das Netz schliesst sich an Ort und Stelle und hebt sich aus dem Wasser
			var p := target + Vector3(0, 0.015 + 0.3 * s, 0)
			_show_net(p)
			_float.visible = s < 0.5
			_float.global_position = p + Vector3(0, 0.07, 0)
			_show_line(hand_pos(), p)
			if t >= HAUL_S:
				if will_catch:
					state = S.FLOP
					t = 0.0
				else:
					state = S.IDLE
					_hide_all()
					notice.emit("Nichts im Netz")
		S.FLOP:
			# Das geschlossene Netz kommt mit dem Fang zur Hand; der Fisch zappelt (0,5 s), dann liegt er im Inventar
			var hp := hand_pos()
			var s := smoothstep(0.0, 1.0, clampf(t / FLOP_S, 0.0, 1.0))
			radius = R_CLOSED
			var p := (target + Vector3(0, 0.315, 0)).lerp(hp, s)
			_show_net(p)
			_float.visible = false
			_show_line(hp, p)
			_fish.visible = true
			_fish.global_position = p + Vector3(0, 0.10 + 0.03 * sin(TAU * 6.0 * t), 0)
			_fish.global_rotation = Vector3(0, camera.global_rotation.y, 0.5 * sin(TAU * 5.0 * t))
			if t >= FLOP_S:
				var got := inventory.add(FISH, 1)
				catches += got
				state = S.IDLE
				_hide_all()
				notice.emit("Fisch gefangen: %d x Fisch" % got)

var _ring_t := INF

func _splash() -> void:
	_ring_t = 0.0

const SLOW_HZ := 15.0   # Warten und Ringe nur mit 15 Hz fortschreiben (Schwimmer 1 Hz, 2 px - reicht), Wurf/Einholen jedes Bild
var _acc := 0.0

func _process(delta: float) -> void:
	if state == S.IDLE and _ring_t == INF:
		return
	_acc += delta
	var fast := state == S.CAST or state == S.HAUL or state == S.FLOP
	if not fast and _acc < 1.0 / SLOW_HZ:
		return
	var d := _acc
	_acc = 0.0
	advance(d)
	_ring_anim(d)

## Ring-Spritzer: drei Ringe, versetzt um 0,15 s, wachsen in 0,9 s von 0,3 auf 1,9 m und blenden aus.
func _ring_anim(delta: float) -> void:
	if _ring_t == INF:
		return
	_ring_t += delta
	var any := false
	for i in 3:
		var k := (_ring_t - 0.15 * i) / 0.9
		var r := _rings[i]
		if k < 0.0 or k >= 1.0:
			r.visible = false
			continue
		any = true
		r.visible = true
		var rad := lerpf(0.3, 1.9, k)
		r.global_position = target + Vector3(0, 0.03, 0)
		r.scale = Vector3(rad, 1.0, rad)
		(r.material_override as StandardMaterial3D).albedo_color.a = 0.9 * (1.0 - k)
	if not any and _ring_t > 1.2:
		_ring_t = INF

func ring_visible() -> bool:
	return _ring_t != INF

func _show_net(p: Vector3) -> void:
	_net.visible = true
	_net.global_position = p
	_net.scale = Vector3(radius, radius / R_OPEN, radius)   # Durchhang schrumpft mit dem Netz
	var rm := (_net.mesh as ArrayMesh).surface_get_material(1) as ShaderMaterial
	if rm != null:
		rm.set_shader_parameter("rad", radius)

func _show_line(a: Vector3, b: Vector3) -> void:
	_line.visible = true
	var d := b - a
	var l := d.length()
	if l < 0.01:
		_line.visible = false
		return
	_line.global_position = (a + b) * 0.5
	_line.scale = Vector3(1, 1, l)
	if absf(d.normalized().dot(Vector3.UP)) < 0.99:
		_line.look_at(b, Vector3.UP)
