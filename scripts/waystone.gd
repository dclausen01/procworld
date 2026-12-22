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

var bindings: Array = []     ## [{seg: Vector2i, uid: int, pos: Vector3 (lokal im Segment), rot: int, name: String}] - T192: beliebig viele Ziele
var target := 0              ## T192: Index des Ziels des laufenden/letzten Sprungs
var menu_open := false       ## T192: Auswahlmenue (mehrere Ziele), meldet sich bei Modals an
var menu_sel := 0
var cooldown := 0.0          ## Restsekunden
var whirl_t := -1.0          ## laufender Wirbel (Sekunden seit Beginn), -1 = keiner
var _whirl: Node3D
var _whirl_from := Vector3.ZERO
var _glow_t := 0.0
var fade_t := -1.0            ## T208: Sekunden seit der Ankunft (Ausblenden des Bildschirmwirbels), -1 = keins
var _veil_layer: CanvasLayer
var _veil: ColorRect
var _veil_mat: ShaderMaterial
var _veil_q := PackedFloat32Array()   ## Quantile der Mittenabstaende (Bildformat), damit der Flaechenanteil genau stimmt
var _veil_aspect := 0.0

func _init() -> void:
	name = "Waystone"

func has_shard() -> bool:
	return inventory != null and inventory.count(SHARD) > 0

func bound() -> Dictionary:
	return bindings[clampi(target, 0, bindings.size() - 1)] if not bindings.is_empty() else {}

## T192: Segment als Text ("Heimat", sonst "Archipel i / j").
static func seg_label(ij: Vector2i) -> String:
	return "Heimat" if ij == Vector2i.ZERO else "Archipel %d / %d" % [ij.x, ij.y]

## T192: Entfernung (m, waagerecht, ueber Segmentgrenzen) vom Spieler zum gebundenen Stein i.
func distance_to(i: int) -> float:
	var b: Dictionary = bindings[i]
	var sp := segments.spacing if segments != null else 0.0
	var me := Vector2(player.global_position.x, player.global_position.z) + Vector2(_cur_seg()) * sp
	var st := Vector2(b["pos"].x, b["pos"].z) + Vector2(b["seg"]) * sp
	return me.distance_to(st)

## T192: Menuezeile "Heimstein Heimat #1 · Heimat · 1 840 m".
func entry_text(i: int) -> String:
	var b: Dictionary = bindings[i]
	var m := roundi(distance_to(i))
	var ms := str(m) if m < 1000 else "%d %03d" % [m / 1000, m % 1000]
	return "%s · %s · %s m" % [str(b.get("name", "Heimstein")), seg_label(b["seg"]), ms]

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
	var n := 1   # T192: weitere Ziele dazu, Name "Heimstein <Segment> #<n>"
	for b in bindings:
		if b["seg"] == _cur_seg():
			n += 1
	var nm := "Heimstein %s #%d" % [seg_label(_cur_seg()), n]
	bindings.append({"seg": _cur_seg(), "uid": uid, "pos": pc["pos"], "rot": int(pc["rot"]), "name": nm})
	return _say("%s gebunden (%d Ziel%s)" % [nm, bindings.size(), "" if bindings.size() == 1 else "e"])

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
	if player.riding >= 0 or player.riding_pony >= 0 or player.gliding or player.sledding >= 0:
		return "Erst absteigen bzw. landen"
	if player.on_ladder >= 0:
		return "Erst von der Leiter steigen"   # T506
	if player.sitting_on >= 0:
		return "Erst aufstehen"   # T203
	if builder != null and builder.active:
		return "Nicht im Baumodus"
	if in_combat():
		return "Nicht im Kampf"
	return ""

## T192: Ziel i noch da? ("" = ja)
func target_reason(i: int) -> String:
	var b: Dictionary = bindings[i]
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
	if bindings.size() > 1:   # T192: mehrere Ziele - Auswahlmenue; ein Ziel - sofort
		open_menu()
		return ""
	return jump_to(0)

## T192: Sprung zum Ziel i (Einzelreise: nur dieser Spieler).
func jump_to(i: int) -> String:
	var why := block_reason()
	if why == "" and (i < 0 or i >= bindings.size()):
		why = "Kein Heimstein gebunden"
	if why == "":
		why = target_reason(i)
	if why != "":
		return _say(why)
	target = i
	whirl_t = 0.0
	_whirl_from = player.global_position
	_make_whirl()
	return ""

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_R and event.shift_pressed:
		if player != null and not player.ui_blocked and not menu_open:
			start_jump()
			get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- T192: Auswahlmenue (modal wie T155)

var _menu_layer: CanvasLayer
var _menu_box: VBoxContainer
var menu_labels: Array[Label] = []
var entry_text_cached: Array[String] = []

func open_menu() -> void:
	menu_open = true
	menu_sel = clampi(target, 0, bindings.size() - 1)
	Modals.open(&"waystone_menu")
	if _menu_layer == null:
		_menu_layer = CanvasLayer.new()
		_menu_layer.name = "WaystoneMenu"
		_menu_layer.layer = 12
		add_child(_menu_layer)
		var panel := PanelContainer.new()
		panel.name = "Panel"
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.08, 0.09, 0.12, 0.92)
		st.set_corner_radius_all(8)
		st.set_content_margin_all(14)
		st.border_color = Color(0.70, 0.55, 0.95)
		st.set_border_width_all(2)
		panel.add_theme_stylebox_override("panel", st)
		panel.set_anchors_preset(Control.PRESET_CENTER)
		_menu_layer.add_child(panel)
		_menu_box = VBoxContainer.new()
		_menu_box.add_theme_constant_override("separation", 6)
		panel.add_child(_menu_box)
	_menu_layer.visible = true
	_fill_menu()

var menu_builds := 0      ## T192-Nachtrag 3: wie oft die Zielliste aufgebaut wurde (einmal je Oeffnen, nie waehrend sie offen ist)
var menu_build_us := 0    ## Dauer des letzten Aufbaus (Mikrosekunden)

## Zielliste einmal je Oeffnen aufbauen; die Auswahl faerbt danach nur um (_mark_sel), nichts wird neu erzeugt.
func _fill_menu() -> void:
	var t0 := Time.get_ticks_usec()
	for c in _menu_box.get_children():
		_menu_box.remove_child(c)
		c.queue_free()
	menu_labels.clear()
	var head := Label.new()
	head.name = "Head"
	head.text = "Heimkehr - wohin?   (Pfeile, Enter, Esc)"
	head.add_theme_font_size_override("font_size", 18)
	head.add_theme_color_override("font_color", Color(0.80, 0.70, 1.0))
	_menu_box.add_child(head)
	entry_text_cached.clear()
	for i in bindings.size():
		entry_text_cached.append(entry_text(i))
		var l := Label.new()
		l.name = "Entry_%d" % i
		l.text = ("> " if i == menu_sel else "   ") + entry_text_cached[i]
		l.add_theme_font_size_override("font_size", 18)
		l.add_theme_color_override("font_color", Color(1, 1, 1) if i == menu_sel else Color(0.70, 0.72, 0.78))
		_menu_box.add_child(l)
		menu_labels.append(l)
	var panel := _menu_box.get_parent() as Control
	panel.reset_size()
	var vs := panel.get_viewport_rect().size
	panel.position = (vs - panel.get_combined_minimum_size()) * 0.5
	menu_builds += 1
	menu_build_us = Time.get_ticks_usec() - t0

func _mark_sel() -> void:
	for i in menu_labels.size():
		var l := menu_labels[i]
		l.text = ("> " if i == menu_sel else "   ") + entry_text_cached[i]
		l.add_theme_color_override("font_color", Color(1, 1, 1) if i == menu_sel else Color(0.70, 0.72, 0.78))

func close_menu() -> void:
	menu_open = false
	Modals.close(&"waystone_menu")
	if _menu_layer != null:
		_menu_layer.visible = false

## Taste im Menue (Pruefstand: direkt aufrufbar). true = verbraucht.
func menu_key(k: int) -> bool:
	if not menu_open:
		return false
	if k == KEY_UP:
		menu_sel = posmod(menu_sel - 1, bindings.size())
	elif k == KEY_DOWN:
		menu_sel = posmod(menu_sel + 1, bindings.size())
	elif k == KEY_ENTER or k == KEY_KP_ENTER:
		var i := menu_sel
		close_menu()
		jump_to(i)
		return true
	elif k == KEY_ESCAPE:
		if Modals.top() != &"waystone_menu":
			return false
		close_menu()
		return true
	else:
		return k >= KEY_1 and k <= KEY_9   # Ziffern gehoeren dem Menue (keine Hotbar dahinter)
	_mark_sel()
	return true

func _input(event: InputEvent) -> void:
	if menu_open and event is InputEventKey and event.pressed and not event.echo and menu_key(event.physical_keycode):
		get_viewport().set_input_as_handled()

func _process(delta: float) -> void:
	advance(delta)

## Zeit fortschreiben (Pruefstand: von Hand).
func advance(dt: float) -> void:
	cooldown = maxf(cooldown - dt, 0.0)
	_glow_t += dt
	_glow()
	_veil_step(dt)
	if whirl_t < 0.0:
		return
	whirl_t += dt
	player.position = _whirl_from   # waehrend des Wirbels steht man still
	player.velocity = Vector3.ZERO
	_whirl_step()
	if whirl_t >= WHIRL_S:
		_arrive()

## T506: Wirbel ohne Sprung beenden (Ohnmacht waehrenddessen).
func cancel_whirl() -> void:
	whirl_t = -1.0
	if _whirl != null:
		_whirl.queue_free()
		_whirl = null

var before_jump := Callable()   ## T506: von der Welt: beendet jede Fortbewegung vor dem Versetzen
var last_jump_s := 0.0   ## Dauer des letzten Wirbels (Pruefstand)
func _arrive() -> void:
	last_jump_s = whirl_t
	cancel_whirl()
	if before_jump.is_valid():
		before_jump.call()
	fade_t = 0.0   # T208: der Bildschirmwirbel blendet in FADE_S aus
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
	player.reset_fall()   # T218: Heimsprung ist kein Fall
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

# ---- T208: Bildschirmwirbel. Flaechenanteil (Sollkurve) ueber die 1,5 s: zart <= 25 % bis 0,5 s, anziehend 40-70 % bis 0,9 s, dann voll (die
# Umgebung ist nicht mehr zu sehen). Nach der Ankunft in FADE_S ausblenden. Bunte Spirale (Farben wie die 3D-Spirale), dreht schneller werdend und
# zieht nach oben zusammen. Ein ColorRect mit Shader auf einer eigenen CanvasLayer (unter dem HUD); im Gepaeck/Menue nicht sichtbar.
const FADE_S := 0.4
const VEIL_LAYER := 0
const VEIL_SHADER := """
shader_type canvas_item;
uniform float radius = 0.0;    // Mittenabstand (Bildhoehe = 1) bis zu dem der Wirbel deckt
uniform float alpha = 0.0;     // Deckkraft im Inneren
uniform float spin = 0.0;      // Drehwinkel der Arme
uniform float aspect = 1.7778;
uniform float lift = 0.0;      // Zusammenziehen nach oben
void fragment() {
	vec2 q = vec2((UV.x - 0.5) * aspect, UV.y - 0.5);
	float d = length(q);
	float a = atan(q.y, q.x);
	float edge = 1.0 - smoothstep(radius - 0.02, radius, d);
	float arm = fract(a / 6.2831853 * 3.0 + d * (2.5 + lift * 3.0) - spin);
	vec3 hsv = vec3(fract(arm + d * 0.4 - spin * 0.15), 0.75, 0.75 + 0.25 * sin(arm * 6.2831853));
	vec3 c = clamp(abs(fract(hsv.x + vec3(0.0, 2.0 / 3.0, 1.0 / 3.0)) * 6.0 - 3.0) - 1.0, 0.0, 1.0);
	COLOR = vec4(hsv.z * mix(vec3(1.0), c, hsv.y), alpha * edge);
}
"""

## Sollkurve: Flaechenanteil des Wirbels nach t Sekunden (0,3 s -> 0,15; 0,7 s -> 0,55; ab 0,95 s -> 1,0).
static func veil_cover(t: float) -> float:
	if t < 0.5:
		return 0.20 * t / 0.5
	if t < 0.9:
		return lerpf(0.20, 0.90, (t - 0.5) / 0.4)
	return minf(1.0, lerpf(0.90, 1.0, (t - 0.9) / 0.05))

## Deckkraft im Inneren: zart am Anfang, ab 0,9 s voll.
static func veil_alpha(t: float) -> float:
	return clampf(lerpf(0.55, 1.0, (t - 0.2) / 0.7), 0.55, 1.0)

func _veil_make() -> void:
	if _veil_layer != null:
		return
	_veil_layer = CanvasLayer.new()
	_veil_layer.name = "WhirlVeil"
	_veil_layer.layer = VEIL_LAYER
	add_child(_veil_layer)
	_veil = ColorRect.new()
	_veil.name = "Veil"
	_veil.set_anchors_preset(Control.PRESET_FULL_RECT)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = VEIL_SHADER
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = sh
	_veil.material = _veil_mat
	_veil_layer.add_child(_veil)
	_veil_layer.visible = false

## Radius, bis zu dem der Anteil c des Bildes liegt (Quantil der Mittenabstaende auf einem 96x54-Raster des aktuellen Bildformats).
func veil_radius(c: float) -> float:
	var vs := get_viewport().get_visible_rect().size if is_inside_tree() else Vector2(16, 9)
	var asp := vs.x / maxf(vs.y, 1.0)
	if _veil_q.is_empty() or absf(asp - _veil_aspect) > 1e-3:
		_veil_aspect = asp
		var ds := []
		for y in 54:
			for x in 96:
				ds.append(Vector2(((x + 0.5) / 96.0 - 0.5) * asp, (y + 0.5) / 54.0 - 0.5).length())
		ds.sort()
		_veil_q = PackedFloat32Array(ds)
	if c <= 0.0:
		return 0.0
	if c >= 1.0:
		return _veil_q[_veil_q.size() - 1] + 0.05   # ueber die Ecken hinaus
	return _veil_q[clampi(int(c * _veil_q.size()), 0, _veil_q.size() - 1)] + 0.01   # +0,01: halbe Randbreite

## Bildschirmwirbel fortschreiben (waehrend des Sprungs und FADE_S danach).
func _veil_step(dt: float) -> void:
	var on := whirl_t >= 0.0 or fade_t >= 0.0
	if not on:
		if _veil_layer != null:
			_veil_layer.visible = false
		return
	_veil_make()
	var t := whirl_t if whirl_t >= 0.0 else WHIRL_S
	var a := veil_alpha(t)
	if whirl_t < 0.0:
		fade_t += dt
		if fade_t >= FADE_S - 1e-4:
			fade_t = -1.0
			_veil_layer.visible = false
			return
		a *= 1.0 - fade_t / FADE_S
	var k := clampf(t / WHIRL_S, 0.0, 1.0)
	_veil_mat.set_shader_parameter("radius", veil_radius(veil_cover(t)))
	_veil_mat.set_shader_parameter("alpha", a)
	_veil_mat.set_shader_parameter("spin", t * (0.4 + 1.6 * k))
	_veil_mat.set_shader_parameter("aspect", _veil_aspect)
	_veil_mat.set_shader_parameter("lift", k)
	# im Gepaeck/Menue nicht (die Oberflaeche liegt dann vorn)
	_veil_layer.visible = not (Modals.any_open() or (player != null and player.ui_blocked))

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
		bl.append({"seg": [sv.x, sv.y], "uid": int(b["uid"]), "pos": [p.x, p.y, p.z], "rot": int(b["rot"]), "name": str(b.get("name", ""))})
	return {"bindings": bl, "cooldown": cooldown}

func restore(d: Dictionary) -> void:
	bindings = []
	for b in d.get("bindings", []):
		var s: Array = b.get("seg", [0, 0])
		var p: Array = b.get("pos", [0, 0, 0])
		var sv := Vector2i(int(s[0]), int(s[1]))
		var nm := str(b.get("name", ""))
		if nm == "":   # T187-Spielstand ohne Namen
			nm = "Heimstein %s #%d" % [seg_label(sv), bindings.filter(func(o): return o["seg"] == sv).size() + 1]
		bindings.append({"seg": sv, "uid": int(b.get("uid", -1)), "pos": Vector3(float(p[0]), float(p[1]), float(p[2])), "rot": int(b.get("rot", 0)), "name": nm})
	cooldown = float(d.get("cooldown", 0.0))
