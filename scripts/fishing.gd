class_name Fishing
extends Node3D

## T412: Fischernetz als Werkzeug (Pilotfall des Gegenstands-Systems, data/items.gd). Q waehlt das Netz (HandTool), am Wasser wirft LMB es aus:
##   Auswerfen  0,6 s im Bogen, das Netz oeffnet sich im Flug (Radius 0,3 -> 1,4 m), landet mit Ring-Spritzern, ein Schwimmer sitzt auf dem Wasser.
##   Warten     das Netz liegt auf dem Wasser, der Schwimmer wippt (2 px ~ 0,02 m, 1 Hz). Nach CATCH_S (20 s ab LMB) ist ein Fisch im Inventar.
##   Einholen   die Leine zieht, das Netz schliesst sich ueber 0,8 s (1,4 -> 0,3 m) und kommt zur Hand zurueck; mit Fang zappelt der Fisch 0,5 s, dann ins Inventar.
## LMB waehrend des Wartens holt das Netz sofort ein - leer ("Nichts im Netz"). Weg vom Wasser (Werkzeug gewechselt, Schwimmen, > LEASH_BREAK m versetzt) bricht ab: leer.
## Animation und Fang sind lokal (kein Netzpaket); Mitspieler sehen nichts davon.

signal notice(msg: String)
signal caught   ## T322: ein Fisch ist im Gepaeck

enum S { IDLE, CAST, WAIT, HAUL, FLOP }
const CAST_S := 0.6
const HAUL_S := 0.8
const FLOP_S := 0.5
const CATCH_P := 0.75           ## T498: so viele Wuerfe bringen einen Fisch (die uebrigen: "Nichts im Netz")
const CATCH_S := 20.0          ## von LMB bis der Fisch im Inventar liegt
const R_CLOSED := 0.3
const R_OPEN := 1.4
const ARC_H := 1.2
const REACH_MIN := 9.0         ## naeher landet das Netz unter dem Bildrand (Augenhoehe, Blick waagerecht)
const REACH_MAX := 14.0
const MIN_DEPTH := 0.3         ## so tief muss das Wasser am Landepunkt sein
const LEASH_HOLD := 12.0       ## T432: im Zustand "Netz im Wasser" haelt die Leine den Spieler bei dieser Entfernung (weich gestoppt wie an einer Wand); liegt der Wurf weiter weg (Wurfweite bis 14 m), gilt die Wurfentfernung
const LEASH_BREAK := 14.0      ## Notfall: wer weiter versetzt wird (Kreatur, Teleport), dem reisst die Leine (leerer Fang); mindestens 2 m ueber der Haltegrenze
const HAND_TAU := 0.12         ## Glaettung des Handpunkts (s)
const LINE_SEGS := 6
const LINE_SAG := 0.12         ## m Durchhang in der Mitte (Ticket >= 0,10)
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
var world_seed := 0             ## T498: Welt-Seed (von der Welt gesetzt); mit dem Wurfzaehler legt er fest, ob ein Wurf trifft
var rolled := true              ## T498: Ergebnis des Wurfs, der gerade laeuft (gilt nach CATCH_S)
var radius := R_CLOSED
var _from := Vector3.ZERO
var _net: MeshInstance3D
var _float: MeshInstance3D
var _line: Node3D               ## T432: Leine = LINE_SEGS kurze Stuecke mit Durchhang (Kinder von _line)
var _segs: Array[MeshInstance3D] = []
var _hs := Vector3.ZERO         ## geglaetteter Handpunkt
var _hs_ok := false
var _line_a := Vector3.ZERO
var _line_b := Vector3.ZERO
var _line_on := false
var _line_acc := 0.0
var line_sets := 0              ## wie oft die Leine neu gesetzt wurde (Pruefung: <= 30/s)
var hold_r := LEASH_HOLD
var _taut_said := false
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
	_line = Node3D.new()
	_line.name = "Line"
	add_child(_line)
	var line_mat := _mat(Color(0.95, 0.92, 0.82))
	for i in LINE_SEGS:
		var seg := MeshInstance3D.new()
		seg.name = "Seg%d" % i
		seg.mesh = bx
		seg.material_override = line_mat
		_line.add_child(seg)
		_segs.append(seg)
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
	_line_on = false

## Das Netz ist aus der Hand (Modell in der Hand ausblenden).
func in_hand() -> bool:
	return state == S.IDLE

func busy() -> bool:
	return state != S.IDLE

## Geglaetteter Handpunkt (Zeitkonstante HAND_TAU, im Spielerrahmen): die Leine zittert nicht mit dem Geh-Bob. Vor dem ersten Glaetten der rohe Punkt.
func hand_smooth() -> Vector3:
	if not _hs_ok or player == null:
		return hand_pos()
	return player.global_transform * _hs   # _hs liegt im Koordinatensystem des Spielers: Gehen/Drehen folgt sofort, nur der Bob (Kamera hebt/senkt sich) wird geglaettet

func _smooth_hand(delta: float) -> void:
	if camera == null:
		return
	if player == null:
		return
	var raw: Vector3 = player.global_transform.affine_inverse() * hand_pos()
	if not _hs_ok:
		_hs = raw
		_hs_ok = true
	else:
		_hs = _hs.lerp(raw, 1.0 - exp(-delta / HAND_TAU))

## T432: haelt den Spieler an der Leine (vom Spieler nach jedem Bewegungsschritt gerufen). true = Position wurde zurueckgesetzt.
func hold(p: Node3D) -> bool:
	if state != S.WAIT:
		return false
	var d := Vector2(p.global_position.x - target.x, p.global_position.z - target.z)
	if d.length() <= hold_r or d.length() > break_r():
		return false   # innerhalb der Leine, oder weit versetzt (Teleport/Kreatur): dann reisst sie, statt den Spieler zurueckzuzerren
	var q := d.normalized() * hold_r
	p.global_position = Vector3(target.x + q.x, p.global_position.y, target.z + q.y)
	if not _taut_said:
		_taut_said = true
		notice.emit("Die Leine ist gespannt - weiter kommst du nicht.")
	return true

func break_r() -> float:
	return maxf(LEASH_BREAK, hold_r + 2.0)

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
			rolled = catch_roll(world_seed, casts + 1)   # casts zaehlt unten hoch: der erste Wurf ist Nr. 1
			_taut_said = false
			hold_r = LEASH_HOLD
			_hs_ok = false
			casts += 1
			radius = R_CLOSED
			notice.emit("Netz ausgeworfen")
		S.WAIT:
			_start_haul(false)
		_:
			pass   # Wurf und Einholen laufen durch

## T498: trifft Wurf Nr. n (ab 1)? Reine Funktion von Seed und Nummer: gleiche Welt = gleiche Folge, kein Zeit-Zufall, andere Faenge bleiben unberuehrt.
static func catch_roll(seed_value: int, n: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([seed_value, n, "netz"])
	return rng.randf() < CATCH_P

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
	if (state == S.CAST or state == S.WAIT) and player != null and Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length() > break_r():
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
			_show_line(hand_smooth(), p)
			_float.visible = false
			if t >= CAST_S:
				state = S.WAIT
				t = 0.0
				hold_r = maxf(LEASH_HOLD, Vector2(player.global_position.x - target.x, player.global_position.z - target.z).length()) if player != null else LEASH_HOLD
				_splash()
		S.WAIT:
			radius = R_OPEN
			var bob := BOB_AMP * sin(TAU * t)
			var p := target + Vector3(0, 0.015, 0)
			_show_net(p)
			_float.visible = true
			_float.global_position = p + Vector3(0, 0.07 + bob, 0)
			_show_line(hand_smooth(), _float.global_position)
			if since_cast >= CATCH_S - HAUL_S - FLOP_S:
				_start_haul(rolled)
		S.HAUL:
			var s := clampf(t / HAUL_S, 0.0, 1.0)
			radius = lerpf(R_OPEN, R_CLOSED, s)   # die Leine zieht, das Netz schliesst sich an Ort und Stelle und hebt sich aus dem Wasser
			var p := target + Vector3(0, 0.015 + 0.3 * s, 0)
			_show_net(p)
			_float.visible = s < 0.5
			_float.global_position = p + Vector3(0, 0.07, 0)
			_show_line(hand_smooth(), p)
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
			var hp := hand_smooth()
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
				if got > 0:
					caught.emit()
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
	if state != S.IDLE:
		_smooth_hand(delta)
	_acc += delta
	var fast := state == S.CAST or state == S.HAUL or state == S.FLOP
	if fast or _acc >= 1.0 / SLOW_HZ:
		var d := _acc
		_acc = 0.0
		advance(d)
		_ring_anim(d)
	if state == S.WAIT and _line_on:
		_apply_line()   # nach advance, jedes Bild: bei 30 Hz haengt das Handende jedes zweite Bild hinter der Kamera her (gemessen 55 px Sprung bei 4 m/s)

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
	_line_on = true
	_line_a = a
	_line_b = b
	if state != S.WAIT or not _line.visible:
		_apply_line()   # Wurf, Einholen, Fang: jedes Bild; Warten: ueber _process jedes Bild

## Leine als Kette kurzer Stuecke mit Durchhang (Parabel, LINE_SAG in der Mitte); Anfang = geglaetteter Handpunkt.
func _apply_line() -> void:
	_line_acc = 0.0
	var a := hand_smooth() if state != S.IDLE else _line_a
	var b := _line_b
	if a.distance_to(b) < 0.01:
		_line.visible = false
		return
	line_sets += 1
	_line.visible = true
	var prev := a
	for i in LINE_SEGS:
		var t1 := float(i + 1) / LINE_SEGS
		var nxt := a.lerp(b, t1) + Vector3.DOWN * LINE_SAG * 4.0 * t1 * (1.0 - t1)
		var seg := _segs[i]
		var d := nxt - prev
		var l := d.length()
		seg.visible = l > 0.001
		if l > 0.001:
			seg.global_position = (prev + nxt) * 0.5
			seg.scale = Vector3(1, 1, l)
			var up := Vector3.UP if absf(d.normalized().dot(Vector3.UP)) < 0.99 else Vector3.RIGHT
			seg.global_transform.basis = Basis.looking_at(d.normalized(), up).scaled_local(Vector3(1, 1, l))
		prev = nxt

## Endpunkte der Leine in der Welt (Pruefung): [Hand, Mitte, Netz]
func line_points() -> PackedVector3Array:
	var out := PackedVector3Array()
	if not _line.visible:
		return out
	out.append(_segs[0].global_position + _segs[0].global_transform.basis.z * 0.5)   # Hand (-z zeigt zum Netz, +z * halbe Laenge = Anfang)
	out.append(_segs[LINE_SEGS / 2].global_position + _segs[LINE_SEGS / 2].global_transform.basis.z * 0.5)
	var last := _segs[LINE_SEGS - 1]
	out.append(last.global_position - last.global_transform.basis.z * 0.5)
	return out
