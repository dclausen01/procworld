class_name Feedback
extends Node3D

## Ernte-Rueckmeldung (Partikel, Popup, Kamerawackeln) und Ton (Wind, Schritte, Ernte).
## Logik ist von den Nodes getrennt: advance_steps(), shake_offset() und surface_at() sind rein und testbar.

const STRIDE_WALK := 2.4        ## m je Schritt bis 6 m/s
const STRIDE_SPRINT := 3.2
const STRIDE_SWIM := 1.8
const SHAKE_S := 0.22
const SHAKE_AMP := 0.03         ## m (Frustum-Versatz der Kamera)
const POPUP_S := 1.1
const POPUP_RISE := 1.0
const WIND_DB := -16.0
const WAVE_DB_MAX := -18.0   ## T449: Bugwelle bei voller Fahrt (Segel); bei Stillstand aus
const WAVE_DB_OFF := -80.0
const NAMES := {&"frost_crystal": "Frostkristall", &"peat": "Torf", &"obsidian": "Obsidian", &"coconut": "Kokosnuss", &"bamboo": "Bambus", &"wood": "Holz", &"stone": "Stein", &"fiber": "Faser", &"fund": "Fundstueck", &"wax": "Wachs", &"resin": "Harz", &"honey": "Honig", &"mushroom": "Pilz", &"ice": "Eiskristall"}
const COLORS := {&"wood": Color(0.45, 0.30, 0.15), &"stone": Color(0.55, 0.55, 0.57), &"fiber": Color(0.35, 0.62, 0.25), &"fund": Color(0.95, 0.78, 0.25), &"wax": Color(0.95, 0.80, 0.30), &"resin": Color(0.85, 0.55, 0.15), &"honey": Color(1.0, 0.72, 0.10), &"mushroom": Color(0.72, 0.45, 0.30), &"ice": Color(0.65, 0.88, 1.0)}

var terrain: HeightField
var player: PlayerController
var vegetation: Vegetation
var _stride_acc := 0.0
var _last_pos := Vector3.ZERO
var _have_last := false
var _shake_t := 1e9
var _shake_seed := 0.0
var _variant := 0
var _step_players: Array[AudioStreamPlayer] = []
var _step_next := 0
var _harvest_player := AudioStreamPlayer.new()
var _hit_player := AudioStreamPlayer.new()
var hits_played := 0
var strokes_played := 0
var _row_streams: Array[AudioStreamWAV] = []
var _row_players: Array[AudioStreamPlayer] = []
var _row_next := 0
var _wind_player := AudioStreamPlayer.new()
var _wave_player := AudioStreamPlayer.new()   ## T449
var wave_db := -80.0                          ## T449: aktuelle Lautstaerke der Bugwelle (Pruefstand)
var _steps := {}     ## Untergrund -> Array[AudioStreamWAV]
var _harvests := {}  ## Sorte -> AudioStreamWAV
## Faktor auf die Partikelzeit (1 = normal). Der Render drosselt ihn, weil ein Server-Frame sekundenlang dauern kann
## und ein Ausbruch (Lebensdauer 0,8 s) sonst zwischen zwei Aufnahmen komplett abgelaufen waere.
var particle_speed := 1.0
var steps_played := 0
var last_surface: StringName = &""

func setup(p: PlayerController, field: HeightField, veg: Vegetation, gathering: Gathering) -> void:
	player = p
	terrain = field
	vegetation = veg
	gathering.harvested.connect(on_harvest)
	_build_audio()

func _build_audio() -> void:
	for s in Sfx.SURFACES:
		var arr: Array[AudioStreamWAV] = []
		for v in Sfx.STEP_VARIANTS:
			arr.append(Sfx.to_stream(Sfx.step(s, v)))
		_steps[s] = arr
	for k in Sfx.HARVESTS:
		_harvests[k] = Sfx.to_stream(Sfx.harvest(k))
	for i in 3:
		var sp := AudioStreamPlayer.new()
		sp.volume_db = -8.0
		add_child(sp)
		_step_players.append(sp)
	_harvest_player.volume_db = -4.0
	add_child(_harvest_player)
	for v in Sfx.ROW_VARIANTS:
		_row_streams.append(Sfx.to_stream(Sfx.row_stroke(v)))
	for i in 2:
		var rp := AudioStreamPlayer.new()
		rp.volume_db = -6.0
		add_child(rp)
		_row_players.append(rp)
	_hit_player.stream = Sfx.to_stream(Sfx.hit())
	_hit_player.volume_db = -3.0
	add_child(_hit_player)
	_wind_player.stream = Sfx.to_stream(Sfx.wind(1), true)
	_wind_player.volume_db = WIND_DB
	add_child(_wind_player)
	_wind_player.play()
	_wave_player.stream = Sfx.to_stream(Sfx.bow_wave(1), true)
	_wave_player.volume_db = WAVE_DB_OFF
	add_child(_wave_player)
	_wave_player.play()

# ---------------------------------------------------------------- reine Logik

## Strecke in Metern seit dem letzten Aufruf -> Anzahl faelliger Schritte. Nur am Boden (nicht Luft).
## Die Reststrecke bleibt erhalten; in der Luft wird sie weder gezaehlt noch geloescht.
func advance_steps(dist: float, grounded: bool, stride: float) -> int:
	if not grounded:
		return 0
	_stride_acc += maxf(dist, 0.0)
	var n := 0
	while _stride_acc >= stride:
		_stride_acc -= stride
		n += 1
	return n

## Untergrund an (x, z): Wasser beim Waten, Sand an der Kueste, Fels am Steilhang, sonst Gras.
static func surface_at(field: HeightField, veg: Vegetation, x: float, z: float, in_water: bool) -> StringName:
	if in_water:
		return &"water"
	var h := field.height_at(x, z)
	if h < field.water_level + 2.0:
		return &"sand"
	if veg != null and veg.slope_at(x, z) >= Vegetation.ROCK_MIN_SLOPE:
		return &"rock"
	return &"grass"

## Wackeln: Frustum-Versatz in Metern t Sekunden nach der Ernte. Ab SHAKE_S exakt Null.
static func shake_offset(t: float, seed_v: float = 0.0) -> Vector2:
	if t < 0.0 or t >= SHAKE_S:
		return Vector2.ZERO
	var k := 1.0 - t / SHAKE_S
	k *= k
	return Vector2(sin(t * 70.0 + seed_v), sin(t * 53.0 + seed_v * 1.7)) * SHAKE_AMP * k

static func popup_text(kind: StringName, amount: int) -> String:
	return "+%d %s" % [amount, NAMES.get(kind, str(kind))]

# ---------------------------------------------------------------- Ernte

func on_harvest(_id: int, kind: StringName, amount: int, pos: Vector3) -> void:
	_burst(kind, pos)
	_popup(kind, amount, pos)
	_shake_t = 0.0
	_shake_seed += 1.3
	var snd: StringName = kind if _harvests.has(kind) else &"stone"  # Fundstueck klingt wie Stein
	if _harvests.has(snd):
		_harvest_player.stream = _harvests[snd]
		_harvest_player.pitch_scale = 0.95 + 0.1 * fposmod(_shake_seed * 7.1, 1.0)
		_harvest_player.play()

## T90: Ruderschlag-Ton (Boats.stroke), leicht wechselnde Variante und Tonhoehe.
func on_stroke(_uid: int, _pos: Vector3) -> void:
	strokes_played += 1
	var rp := _row_players[_row_next]
	_row_next = (_row_next + 1) % _row_players.size()
	rp.stream = _row_streams[strokes_played % _row_streams.size()]
	rp.pitch_scale = 0.94 + 0.12 * fposmod(float(strokes_played) * 0.618, 1.0)
	rp.play()

## T61: Trefferklang (Kreatur getroffen).
func on_creature_hit(_i: int, killed: bool, _pos: Vector3) -> void:
	hits_played += 1
	_hit_player.pitch_scale = 0.8 if killed else 1.0 + 0.1 * fposmod(float(hits_played) * 0.37, 1.0)
	_hit_player.play()
	_shake_t = 0.0
	_shake_seed += 0.7

func _burst(kind: StringName, pos: Vector3) -> void:
	var p := CPUParticles3D.new()
	var m := BoxMesh.new()
	m.size = Vector3(0.12, 0.12, 0.12)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = COLORS.get(kind, Color.WHITE)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.material = mat
	p.mesh = m
	p.amount = 16
	p.lifetime = 0.8
	p.one_shot = true
	p.speed_scale = particle_speed
	# Lokale Koordinaten: im globalen Modus erschienen die Partikel nicht am Knoten, sobald dieser weit vom Ursprung lag
	# (Probe in der Spielwelt: 127 statt 8155 Pixel). Der Knoten bewegt sich nicht, daher kein Nachteil.
	p.local_coords = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 55.0
	p.initial_velocity_min = 2.0
	p.initial_velocity_max = 4.0
	p.gravity = Vector3(0, -9.8, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.4
	add_child(p)
	p.global_position = pos + Vector3(0, 0.8, 0)
	p.emitting = true
	p.finished.connect(p.queue_free)

func _popup(kind: StringName, amount: int, pos: Vector3) -> void:
	var l := Label3D.new()
	l.text = popup_text(kind, amount)
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.006
	l.font_size = 64
	l.outline_size = 12
	l.modulate = Color(1, 1, 1, 1)
	add_child(l)
	l.global_position = pos + Vector3(0, 1.4, 0)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y + POPUP_RISE, POPUP_S)
	tw.tween_property(l, "modulate:a", 0.0, POPUP_S).set_delay(POPUP_S * 0.4)
	tw.chain().tween_callback(l.queue_free)

# ---------------------------------------------------------------- Takt

func _process(delta: float) -> void:
	if player == null:
		return
	if _shake_t < SHAKE_S + 1.0:
		_shake_t += delta
		var o := shake_offset(_shake_t, _shake_seed)
		player.camera.h_offset = o.x
		player.camera.v_offset = o.y
	var pos := player.position
	if _have_last:
		var d := Vector2(pos.x - _last_pos.x, pos.z - _last_pos.z).length()
		var speed := d / maxf(delta, 0.0001)
		var stride := STRIDE_SWIM if player.swimming else (STRIDE_SPRINT if speed > 6.0 else STRIDE_WALK)
		var n := advance_steps(d, player.on_ground or player.swimming, stride)
		for i in mini(n, 1):
			_play_step(pos)
	_last_pos = pos
	_have_last = true
	var hi := clampf((pos.y - terrain.water_level) / 120.0, 0.0, 1.0)
	_wind_player.volume_db = WIND_DB + 6.0 * hi
	wave_db = wave_db_for(player.boats, player.riding)
	_wave_player.volume_db = wave_db

## T449: Bugwelle: nur im Segelboot, Pegel steigt mit der Fahrt (Stillstand aus, volle Fahrt WAVE_DB_MAX).
static func wave_db_for(boats: Boats, riding: int) -> float:
	if boats == null or riding < 0 or not boats.has_sail(riding):
		return WAVE_DB_OFF
	var k := clampf(boats.speed_of(riding) / Boats.SAIL_SPEED, 0.0, 1.0)
	return WAVE_DB_OFF if k <= 0.001 else lerpf(-60.0, WAVE_DB_MAX, k)

func _play_step(pos: Vector3) -> void:
	var surf := surface_at(terrain, vegetation, pos.x, pos.z, player.in_water)
	last_surface = surf
	steps_played += 1
	var sp := _step_players[_step_next]
	_step_next = (_step_next + 1) % _step_players.size()
	_variant = (_variant + 1 + (steps_played * 7) % 3) % Sfx.STEP_VARIANTS
	sp.stream = (_steps[surf] as Array)[_variant]
	sp.pitch_scale = 0.95 + 0.1 * fposmod(steps_played * 0.6180339, 1.0)
	sp.play()

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_N:   # T71: M gehoert der Karte, Ton aus/an liegt jetzt auf N
		var bus := AudioServer.get_bus_index("Master")
		AudioServer.set_bus_mute(bus, not AudioServer.is_bus_mute(bus))
