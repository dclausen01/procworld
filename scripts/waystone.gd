class_name Waystone
extends Node

## T187: Heimkehr-Stein. Das Bauteil (Rezept `waystone`, Kosten: die drei Trophaeen aus T166 + 6 Stein) baut der Builder; dieser Knoten macht daraus
## den Teleporter: am Stein (E) den Splitter herstellen (1 Schattenzahn, 2 Faser, 1 Holz; einmalig, liegt im Gepaeck) und ihn binden; mit dem Splitter
## springt man per Shift+R oder im Tab-Gepaeck zurueck - 1,5 s Wirbel, dann steht man 1,5 m vor dem Steinring. Auch ueber Segmente hinweg (der Sprung
## wechselt per Segments.switch_to). Nicht im Kampf (jagende Kreatur <= 30 m, wie die Ueberfahrt-Regel des Hubs), nicht schwimmend; Abklingzeit 60 s;
## der Splitter verbraucht sich nicht. Ohne Bindung: "Kein Heimstein gebunden". Im Koop springt nur der Ausloeser; ueber Segmente erst mit T188a/T193
## (bis dahin faehrt die Gruppe gemeinsam). Bindungen als Liste (`bindings`), damit T192 (mehrere Steine) darauf aufbauen kann; T187 nutzt eine.
signal notice(text: String)
signal jumped(from_seg: Vector2i, to_seg: Vector2i)

const RECIPE := &"waystone"
const SHARD := &"waystone_shard"
const SHARD_COST := {&"shadow_tooth": 1, &"fiber": 2, &"wood": 1}
const COOLDOWN_S := 60.0
const WHIRL_S := 1.5
const FRONT_M := 1.5         ## Abstand vor dem Steinring ...
const RING_R := 1.0          ## ... dessen Radius (Ring 2 x 2 m): Zielpunkt 2,5 m vor der Mitte
const USE_R := 2.6           ## Reichweite von E am Stein
const COMBAT_R := 30.0       ## wie SEG_COMBAT_R im Hub

var player: PlayerController
var builder: Builder
var inventory: Inventory
var segments: Segments
var creatures: Creatures
var online := func() -> bool: return false   ## Koop am Hub?
var mediated := false

var bindings: Array = []     ## [{seg: Vector2i, uid: int, pos: Vector3 (lokal im Segment), rot: int}]
var cooldown := 0.0          ## Restsekunden
var whirl_t := -1.0          ## laufender Wirbel (Sekunden seit Beginn), -1 = keiner
var _whirl: Node3D
var _whirl_from := Vector3.ZERO
var _glow_t := 0.0

func _init() -> void:
	name = "Waystone"

func has_shard() -> bool:
	return inventory != null and inventory.count(SHARD) > 0

func bound() -> Dictionary:
	return bindings[0] if not bindings.is_empty() else {}

## Text fuer das Gepaeck: bereit / 42 s / Kein Heimstein gebunden.
func status_text() -> String:
	if bindings.is_empty():
		return "Kein Heimstein gebunden"
	if cooldown > 0.0:
		return "%d s" % ceili(cooldown)
	return "bereit"

# ---------------------------------------------------------------- am Stein (E)

func stone_near(p: Vector3) -> int:
	if builder == null:
		return -1
	var best := -1
	var bd := USE_R
	for pc in builder.pieces:
		if pc["id"] != RECIPE:
			continue
		var d := Vector2(pc["pos"].x - p.x, pc["pos"].z - p.z).length()
		if d <= bd and absf(pc["pos"].y - p.y) <= 2.0:
			bd = d
			best = int(pc["uid"])
	return best

func offers() -> Array:
	if player == null or whirl_t >= 0.0 or player.riding >= 0 or player.gliding:
		return []
	var uid := stone_near(player.global_position)
	if uid < 0:
		return []
	var pos: Vector3 = builder.piece_by_uid(uid)["pos"]
	var text := ""
	if not has_shard():
		text = "Splitter herstellen (1 Schattenzahn, 2 Faser, 1 Holz)"
	elif not is_bound_to(uid):
		text = "Splitter an den Heimstein binden"
	else:
		text = "Heimstein (gebunden)"
	return [{"text": text, "key": &"e", "pos": pos + Vector3(0, 0.5, 0), "reach": USE_R + 0.5, "target": "waystone%d" % uid, "act": func(): use_stone(uid)}]

func is_bound_to(uid: int) -> bool:
	for b in bindings:
		if int(b["uid"]) == uid and b["seg"] == _cur_seg():
			return true
	return false

## E am Stein: ohne Splitter herstellen, mit Splitter binden.
func use_stone(uid: int) -> String:
	if not has_shard():
		return craft_shard()
	if is_bound_to(uid):
		return _say("Der Splitter ist schon an diesen Heimstein gebunden")
	return bind(uid)

func craft_shard() -> String:
	if has_shard():
		return _say("Du hast schon einen Splitter")
	var miss := []
	for m: StringName in SHARD_COST:
		if inventory.count(m) < int(SHARD_COST[m]):
			miss.append("%s %d" % [GameUi.MAT_NAMES.get(m, str(m)), int(SHARD_COST[m]) - inventory.count(m)])
	if not miss.is_empty():
		return _say("Fehlt: " + ", ".join(miss))
	for m: StringName in SHARD_COST:
		inventory.items[m] = inventory.count(m) - int(SHARD_COST[m])
	inventory.items[SHARD] = 1
	return _say("Splitter hergestellt (Gepaeck)")

func bind(uid: int) -> String:
	var pc := builder.piece_by_uid(uid)
	if pc.is_empty() or pc["id"] != RECIPE:
		return _say("Kein Heimstein")
	if not has_shard():
		return _say("Dafuer brauchst du den Splitter")
	bindings = [{"seg": _cur_seg(), "uid": uid, "pos": pc["pos"], "rot": int(pc["rot"])}]   # T187: genau eine Bindung (T192: Liste)
	return _say("Splitter an den Heimstein gebunden")

# ---------------------------------------------------------------- Heimsprung

## Warum gerade nicht gesprungen werden kann ("" = frei).
func block_reason() -> String:
	if not has_shard():
		return "Du hast keinen Splitter"
	if bindings.is_empty():
		return "Kein Heimstein gebunden"
	if whirl_t >= 0.0:
		return "Der Wirbel laeuft schon"
	if cooldown > 0.0:
		return "Der Heimstein ruht noch (%d s)" % ceili(cooldown)
	if player.swimming:
		return "Nicht im Wasser"
	if player.riding >= 0 or player.riding_pony >= 0 or player.gliding:
		return "Erst absteigen bzw. landen"
	if builder != null and builder.active:
		return "Nicht im Baumodus"
	if in_combat():
		return "Nicht im Kampf"
	var b := bound()
	if b["seg"] != _cur_seg() and online.call():
		return "Im Koop springt der Heimstein nur im selben Archipel"   # ueber Segmente erst mit T188a/T193
	if b["seg"] == _cur_seg() and builder.piece_by_uid(int(b["uid"])).is_empty():
		return "Der Heimstein steht nicht mehr"
	return ""

func in_combat() -> bool:
	if creatures == null or player == null:
		return false
	var p := player.global_position
	for cr in creatures.list:
		if cr.get("state", &"") == &"chase" and Vector2(cr["pos"].x - p.x, cr["pos"].z - p.z).length() <= COMBAT_R:
			return true
	return false

## Shift+R oder Gepaeck: Heimsprung beginnen. "" bei Beginn, sonst der Grund (auch als Meldung).
func start_jump() -> String:
	var why := block_reason()
	if why != "":
		return _say(why)
	whirl_t = 0.0
	_whirl_from = player.global_position
	_make_whirl()
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R and event.shift_pressed:
		if player != null and not player.ui_blocked:
			start_jump()
			get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	advance(delta)

## Zeit fortschreiben (Pruefstand: von Hand).
func advance(dt: float) -> void:
	cooldown = maxf(cooldown - dt, 0.0)
	_glow_t += dt
	_glow()
	if whirl_t < 0.0:
		return
	whirl_t += dt
	player.position = _whirl_from   # waehrend des Wirbels steht man still
	player.velocity = Vector3.ZERO
	_whirl_step()
	if whirl_t >= WHIRL_S:
		_arrive()

var last_jump_s := 0.0   ## Dauer des letzten Wirbels (Pruefstand)
func _arrive() -> void:
	last_jump_s = whirl_t
	whirl_t = -1.0
	if _whirl != null:
		_whirl.queue_free()
		_whirl = null
	var b := bound()
	var from := _cur_seg()
	if b["seg"] != from and segments != null:
		segments.switch_to(b["seg"])
	var pc := builder.piece_by_uid(int(b["uid"]))
	var sp: Vector3 = pc["pos"] if not pc.is_empty() else b["pos"]
	var rot: int = int(pc["rot"]) if not pc.is_empty() else int(b["rot"])
	var target := front_point(sp, rot)
	player.position = Vector3(target.x, maxf(builder.terrain.height_at(target.x, target.z), sp.y), target.z)
	player.velocity = Vector3.ZERO
	player.yaw = rot * PI * 0.5 + PI   # Blick zum Stein
	player.rotation.y = player.yaw
	cooldown = COOLDOWN_S
	jumped.emit(from, _cur_seg())
	_say("Heimgekehrt")

## Zielpunkt: FRONT_M vor dem Steinring, auf der Vorderseite (+z des Steins).
static func front_point(stone: Vector3, rot: int) -> Vector3:
	var fwd := Basis(Vector3.UP, rot * PI * 0.5) * Vector3(0, 0, 1)
	return stone + fwd * (RING_R + FRONT_M)

func _cur_seg() -> Vector2i:
	return segments.cur if segments != null else Vector2i.ZERO

func _say(t: String) -> String:
	notice.emit(t)
	return t

# ---------------------------------------------------------------- Optik: Glimmen am Stein, Wirbel beim Sprung

## Die Spirale in der Mitte glimmt langsam (Emission 0,6 .. 1,4, Periode ~5 s) - kein Leuchtfeuer.
func _glow() -> void:
	if builder == null:
		return
	var e := 1.0 + 0.4 * sin(_glow_t * 1.25)
	for pc in builder.pieces:
		if pc["id"] != RECIPE or not builder._nodes.has(pc["uid"]):
			continue
		for c in (builder._nodes[pc["uid"]] as Node).get_children():
			if c is MeshInstance3D and c.has_meta("emit"):
				var m := (c as MeshInstance3D).material_override as StandardMaterial3D
				if m != null:
					m.emission_energy_multiplier = e

const WHIRL_N := 24
func _make_whirl() -> void:
	_whirl = Node3D.new()
	_whirl.name = "Whirl"
	var quad := QuadMesh.new()
	quad.size = Vector2(0.22, 0.22)
	for i in WHIRL_N:
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color.from_hsv(float(i) / WHIRL_N, 0.75, 1.0, 0.85)   # bunt
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_whirl.add_child(mi)
	player.get_parent().add_child(_whirl)
	_whirl.global_position = _whirl_from
	_whirl_step()

## Spirale um den Spieler: dreht sich, steigt und zieht sich nach oben zusammen (Radius 1,2 -> 0,1 m, Hoehe 0,2 -> 2,6 m).
func _whirl_step() -> void:
	if _whirl == null:
		return
	var k := clampf(whirl_t / WHIRL_S, 0.0, 1.0)
	var r := lerpf(1.2, 0.1, k * k)
	for i in WHIRL_N:
		var mi := _whirl.get_child(i) as MeshInstance3D
		var f := float(i) / WHIRL_N
		var a := TAU * (f * 2.0) + whirl_t * (4.0 + 8.0 * k)
		var h := 0.2 + f * 1.4 + k * 1.2
		mi.position = Vector3(cos(a) * r, h, sin(a) * r)

# ---------------------------------------------------------------- Spielstand

func to_dict() -> Dictionary:
	var bl := []
	for b in bindings:
		var sv: Vector2i = b["seg"]
		var p: Vector3 = b["pos"]
		bl.append({"seg": [sv.x, sv.y], "uid": int(b["uid"]), "pos": [p.x, p.y, p.z], "rot": int(b["rot"])})
	return {"bindings": bl, "cooldown": cooldown}

func restore(d: Dictionary) -> void:
	bindings = []
	for b in d.get("bindings", []):
		var s: Array = b.get("seg", [0, 0])
		var p: Array = b.get("pos", [0, 0, 0])
		bindings.append({"seg": Vector2i(int(s[0]), int(s[1])), "uid": int(b.get("uid", -1)), "pos": Vector3(float(p[0]), float(p[1]), float(p[2])), "rot": int(b.get("rot", 0))})
	cooldown = float(d.get("cooldown", 0.0))
