class_name Villagers
extends Node3D

## T324: Vier Bewohner je Welt (Nord, Moor, Tropen, Fels), jeder auf genau einer Insel: der seines Typs, die dem Heimathafen (0,0) am
## naechsten liegt. Die Stelle folgt nur aus dem Segment-Seed und dem Gelaende (kein Hub, keine Kollision, unverwundbar).
## E in REACH oeffnet ein nicht-modales Dialogfeld unten mit drei Tausch-Angeboten (je einmal je Spieltag, neu um 06:00).

signal notice(text: String)

const REACH := 2.0
const CLOSE_M := 3.0
const NAME_M := 6.0
const TURN_M := 4.0
const WATER_M := 8.0
const MAX_DEG := 20.0
const SITE_M := 30.0
const HERB_R := 150.0
const HERB_N := 5
const CAVE_R := 600.0
const NAME_DIST := 3            ## Inselnamen so viele Segmente weit (Chebyshev)
const SALT := 0x324
const KINDS: Array[StringName] = [&"nord", &"moor", &"tropen", &"fels"]
const HERB_GROUP: Array[StringName] = [&"rosemary", &"thyme", &"sage", &"mugwort", &"herbs"]
const KRAUT := &"kraeuter"      ## Angebotsware: irgendwelche Kraeuter, auch gemischt

const DEFS := {
	&"nord": {"name": "Jorin", "role": "Fallensteller", "color": Color(0.55, 0.36, 0.22),
		"greet": "Kalt heute. Zeig her, was du hast - ich tausche.",
		"offers": [[&"wool", 2, &"rope", 1], [&"wolf_pelt", 1, &"barren", 2], [&"feather", 5, &"arrow", 5]]},
	&"moor": {"name": "Wenke", "role": "Kraeuterfrau", "color": Color(0.34, 0.52, 0.28),
		"greet": "Tritt leise, das Moor hoert mit. Brauchst du etwas?",
		"offers": [[KRAUT, 3, &"stew", 1], [&"mushroom", 2, &"salt", 1], [KRAUT, 5, &"honey", 1]]},
	&"tropen": {"name": "Ole", "role": "Leuchtturmwaerter", "color": Color(0.20, 0.45, 0.72),
		"greet": "Ahoi! Von oben sieht man weit. Was fuehrt dich her?",
		"offers": [[&"coconut", 2, &"salt", 1], [&"fish", 3, &"barren", 1], [&"old_coin", 1, &"crystal", 1]]},
	&"fels": {"name": "Bran", "role": "Steinmetz-Geselle", "color": Color(0.52, 0.50, 0.55),
		"greet": "Guter Stein, gute Arbeit. Hast du Vorrat dabei?",
		"offers": [[&"stone", 5, &"barren", 1], [&"stone_shard", 2, &"crystal", 1], [&"coal", 5, &"barren", 1]]},
}

var terrain: HeightField
var player: Node3D
var tod: TimeOfDay
var inventory: Inventory
var segments: Segments          ## null = Welt ohne Inseln (Pruefstand): kind_override bestimmt den Bewohner
var caves_fn := Callable()      ## -> Array der Hoehlen des Segments
var sites_fn := Callable()      ## -> Array der Orte (Ruinen usw.) mit "pos"
var herbs: Herbs

var used := {}                  ## "kind:i" -> Spieltag, an dem das Angebot i genommen wurde
var talked := {}                ## kind -> Spieltag des letzten Gespraechs
var tips := {}                  ## "i_j" -> [{k: "herb"|"cave", x, z}]
var named := {}                 ## "i_j" -> true: Inselname auf der Karte bekannt, ohne betreten zu sein

var kind: StringName = &""      ## Bewohner dieses Segments ("" = keiner)
var figure: BodyFigure
var tag: Label3D
var open := false
var status := ""
var _panel: PanelContainer
var _box: VBoxContainer
var _layer: CanvasLayer

# ---------------------------------------------------------------- Wo

## kind -> Segment (Vector2i) der naechsten Insel dieses Typs; fehlt der Typ in der Welt, fehlt der Eintrag.
static func homes(base: int, islands: String) -> Dictionary:
	var out := {}
	if islands != IslandTypes.VERSION and islands != IslandTypes.LEGACY:
		return out
	var best := {}
	var types := IslandTypes.all_types(base, islands)
	for i in range(-Segments.MAX_IJ, Segments.MAX_IJ + 1):
		for j in range(-Segments.MAX_IJ, Segments.MAX_IJ + 1):
			var t: StringName = types.get("%d_%d" % [i, j], &"heimat")
			var d := i * i + j * j
			if t in KINDS and (not best.has(t) or d < int(best[t])):
				best[t] = d
				out[t] = Vector2i(i, j)
	if not out.has(&"moor"):
		out[&"moor"] = Vector2i(1, 0)   # rund 4 % der Welten haben kein Moor: die Kraeuterfrau wohnt dann auf der Mischwaldinsel (1,0)
	return out

static func slope_deg(t: HeightField, x: float, z: float) -> float:
	var dx := (t.plan_height_at(x + 1.0, z) - t.plan_height_at(x - 1.0, z)) * 0.5
	var dz := (t.plan_height_at(x, z + 1.0) - t.plan_height_at(x, z - 1.0)) * 0.5
	return rad_to_deg(atan(Vector2(dx, dz).length()))

static func dry(t: HeightField, x: float, z: float) -> bool:
	return t.plan_height_at(x, z) > t.water_surface_at(x, z) + 0.3

static func far_from_water(t: HeightField, x: float, z: float) -> bool:
	for r in [2.0, 4.0, 6.0, WATER_M, WATER_M + 1.0]:
		for k in 24:
			var a := float(k) * TAU / 24.0
			if not dry(t, x + cos(a) * r, z + sin(a) * r):
				return false
	return true

static func site_ok(t: HeightField, x: float, z: float, caves: Array, sites: Array) -> bool:
	var half := t.config.size_m * 0.5 - 30.0
	if absf(x) > half or absf(z) > half or not dry(t, x, z) or slope_deg(t, x, z) >= MAX_DEG - 1.0:
		return false
	if not far_from_water(t, x, z):
		return false
	for c: Dictionary in caves:
		if Vector2(x - c["mouth"].x, z - c["mouth"].z).length() < SITE_M:
			return false
	for s: Dictionary in sites:
		if Vector2(x - s["pos"].x, z - s["pos"].z).length() < SITE_M:
			return false
	return true

## Deterministische Stelle. Zuerst mit Wunsch (Fels: Hoehle in CAVE_R; Moor: genug Kraeuterplaetze in HERB_R), sonst ohne.
static func spot(t: HeightField, k: StringName, caves: Array, sites: Array) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([t.config.world_seed, KINDS.find(k), SALT])
	var half := t.config.size_m * 0.5
	var patch := Herbs.patch_noise(t.config.world_seed)
	var fallback := Vector3.INF
	for n in 1500:
		var reach := half * (0.45 if n < 900 else 0.9)
		var x := rng.randf_range(-reach, reach)
		var z := rng.randf_range(-reach, reach)
		if not site_ok(t, x, z, caves, sites):
			continue
		var p := Vector3(x, t.plan_height_at(x, z), z)
		if fallback == Vector3.INF:
			fallback = p
		if n > 1200 or _wished(t, patch, k, p, caves):
			return p
	return fallback

static func _wished(t: HeightField, patch: FastNoiseLite, k: StringName, p: Vector3, caves: Array) -> bool:
	if k == &"fels":
		return caves.is_empty() or caves.any(func(c): return Vector2(p.x - c["mouth"].x, p.z - c["mouth"].z).length() <= CAVE_R - 50.0)
	if k == &"moor":
		return herb_cells(t, patch, p, []).size() >= HERB_N * 3
	return true

## Kraeuterplaetze (Herbs.cell_member) im Umkreis HERB_R um p.
static func herb_cells(t: HeightField, patch: FastNoiseLite, p: Vector3, avoid: Array[Vector3], seg := "0_0") -> Array:
	var out := []
	var c := Herbs.CELL
	for j in range(floori((p.z - HERB_R) / c), floori((p.z + HERB_R) / c) + 1):
		for i in range(floori((p.x - HERB_R) / c), floori((p.x + HERB_R) / c) + 1):
			var m := Herbs.cell_member(t, patch, seg, i, j, avoid)
			if not m.is_empty() and Vector2(m["pos"].x - p.x, m["pos"].z - p.z).length() <= HERB_R:
				out.append(m)
	return out

# ---------------------------------------------------------------- Aufbau

func seg_key() -> String:
	return segments.cur_key() if segments != null else "0_0"

## Bewohner des aktuellen Segments (neu) aufstellen.
func rebuild(t: HeightField, kind_override: StringName = &"") -> void:
	close()
	terrain = t
	if figure != null:
		figure.free()
		figure = null
		tag = null
	kind = kind_override
	if kind == &"" and segments != null:
		var h := homes(segments.base_seed, segments.islands)
		for k: StringName in h:
			if h[k] == segments.cur:
				kind = k
	if kind == &"":
		return
	var p := spot(t, kind, caves_fn.call() if caves_fn.is_valid() else [], sites_fn.call() if sites_fn.is_valid() else [])
	if p == Vector3.INF:
		kind = &""
		return
	var d: Dictionary = DEFS[kind]
	figure = BodyFigure.create(d["color"])
	figure.name = "Villager_%s" % kind
	add_child(figure)
	figure.position = p
	tag = Label3D.new()
	tag.name = "Nametag"
	tag.text = "%s, %s" % [d["name"], d["role"]]
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 40
	tag.outline_size = 10
	tag.pixel_size = 0.0025
	tag.position.y = BodyFigure.HEIGHT + 0.3
	tag.visible = false
	figure.add_child(tag)

func _flat_dist() -> float:
	if figure == null or player == null:
		return INF
	var p := player.global_position
	return Vector2(p.x - figure.global_position.x, p.z - figure.global_position.z).length()

func _process(delta: float) -> void:
	if figure == null:
		return
	var d := _flat_dist()
	tag.visible = d < NAME_M
	if d < TURN_M:
		var to := player.global_position - figure.global_position
		figure.rotation.y = lerp_angle(figure.rotation.y, atan2(-to.x, -to.z), minf(delta * 8.0, 1.0))   # die Figur schaut nach -Z
	figure.update(delta, "walk", 0.0)
	if open and d > CLOSE_M:
		close()

func offers() -> Array:
	if figure == null or open:
		return []
	var p := figure.global_position
	return [{"text": "Reden (%s)" % DEFS[kind]["name"], "key": &"e", "pos": p + Vector3(0, 1.3, 0), "reach": REACH + 1.0, "target": figure,
		"act": func(): talk()}] if _flat_dist() <= REACH else []

# ---------------------------------------------------------------- Gespraech

## Spieltag, der um 06:00 beginnt.
func game_day() -> int:
	return floori((tod.total_hours() - 6.0) / 24.0) if tod != null else 0

func talk() -> void:
	if figure == null or open or _flat_dist() > REACH:
		return
	open = true
	status = ""
	Modals.open(&"villager")
	var day := game_day()
	var first := int(talked.get(kind, -99999)) != day
	talked[kind] = day
	match kind:
		&"moor":
			if first:
				_tip_herbs()
		&"tropen":
			_tip_names()
		&"fels":
			_tip_cave()
	_show()

func close() -> void:
	if not open:
		return
	open = false
	Modals.close(&"villager")
	if _panel != null:
		_panel.visible = false

static func ware_name(id: StringName) -> String:
	if id == KRAUT:
		return "Kraeuter"
	return str(GameUi.MAT_NAMES.get(id, Items.get_item(id).get("name", str(id))))

static func offer_text(o: Array) -> String:
	return "%d %s -> %d %s" % [o[1], ware_name(o[0]), o[3], ware_name(o[2])]

func have(id: StringName) -> int:
	if id != KRAUT:
		return inventory.count(id)
	var n := 0
	for h in HERB_GROUP:
		n += inventory.count(h)
	return n

func _pay(id: StringName, n: int) -> void:
	var from: Array[StringName] = HERB_GROUP if id == KRAUT else ([id] as Array[StringName])
	for m in from:
		var k := mini(n, inventory.count(m))
		if k > 0:
			inventory.items[m] = inventory.count(m) - k
			n -= k

func used_today(i: int) -> bool:
	return int(used.get("%s:%d" % [kind, i], -99999)) == game_day()

## Angebot i (0..2) waehlen.
func take(i: int) -> void:
	if not open or i < 0 or i >= (DEFS[kind]["offers"] as Array).size():
		return
	var o: Array = DEFS[kind]["offers"][i]
	if used_today(i):
		status = "Morgen wieder!"
	elif have(o[0]) < int(o[1]):
		status = "Fehlt: %d %s" % [int(o[1]) - have(o[0]), ware_name(o[0])]
	else:
		_pay(o[0], int(o[1]))
		inventory.add(o[2], int(o[3]))
		used["%s:%d" % [kind, i]] = game_day()
		status = "Danke!"
	_show()

func _tip_list() -> Array:
	if not tips.has(seg_key()):
		tips[seg_key()] = []
	return tips[seg_key()]

func _tip_herbs() -> void:
	var p := figure.position
	var avoid: Array[Vector3] = herbs.avoid if herbs != null else ([] as Array[Vector3])
	var found := []
	for m: Dictionary in herb_cells(terrain, Herbs.patch_noise(terrain.config.world_seed), p, avoid, seg_key()):
		if herbs != null and herbs.herb_at(m) != &"":
			found.append(m)
	found.sort_custom(func(a, b): return (a["pos"] as Vector3).distance_squared_to(p) < (b["pos"] as Vector3).distance_squared_to(p))
	var list := _tip_list().filter(func(e): return e["k"] != "herb")
	for m: Dictionary in found.slice(0, HERB_N):
		list.append({"k": "herb", "x": m["pos"].x, "z": m["pos"].z})
	tips[seg_key()] = list
	status = "%d Kraeuterstellen auf deiner Karte." % mini(found.size(), HERB_N) if not found.is_empty() else "Gerade waechst hier nichts."

## Einmalig: der naechste Hoehleneingang bis CAVE_R.
func _tip_cave() -> void:
	var list := _tip_list()
	if list.any(func(e): return e["k"] == "cave"):
		return
	var best := {}
	var bd := CAVE_R
	for c: Dictionary in (caves_fn.call() if caves_fn.is_valid() else []):
		var d := Vector2(c["mouth"].x - figure.position.x, c["mouth"].z - figure.position.z).length()
		if d <= bd:
			bd = d
			best = c
	if not best.is_empty():
		list.append({"k": "cave", "x": best["mouth"].x, "z": best["mouth"].z})
		status = "Eine Hoehle - ich habe sie dir auf die Karte gezeichnet."

func _tip_names() -> void:
	if segments == null:
		return
	var n := 0
	for i in range(-Segments.MAX_IJ, Segments.MAX_IJ + 1):
		for j in range(-Segments.MAX_IJ, Segments.MAX_IJ + 1):
			var key := "%d_%d" % [i, j]
			if maxi(absi(i - segments.cur.x), absi(j - segments.cur.y)) <= NAME_DIST and not segments.visited.has(key) and not named.has(key):
				named[key] = true
				n += 1
	if n > 0:
		status = "%d Inselnamen stehen jetzt auf deiner Weltkarte." % n

## Kartenpunkte der Tipps dieses Segments (wie ExploreMap.markers, kind "poi").
func marks() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for e: Dictionary in tips.get(seg_key(), []):
		var cave: bool = e["k"] == "cave"
		out.append({"kind": &"poi", "pos": Vector2(float(e["x"]), float(e["z"])), "id": "tip:%s:%d" % [e["k"], out.size()],
			"poi": &"cave" if cave else &"herbspot", "name": "Hoehle" if cave else "Kraeuter"})
	return out

# ---------------------------------------------------------------- Dialogfeld

func _build_panel() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 55
	add_child(_layer)
	_panel = PanelContainer.new()
	_panel.name = "VillagerDialog"
	var sb := StyleBoxFlat.new()
	sb.bg_color = GameUi.COL_PANEL
	sb.set_corner_radius_all(8)
	sb.set_content_margin_all(14)
	_panel.add_theme_stylebox_override("panel", sb)
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_panel.offset_bottom = -170.0
	_panel.offset_top = -170.0
	_panel.custom_minimum_size.x = 520.0
	_layer.add_child(_panel)
	_box = VBoxContainer.new()
	_panel.add_child(_box)

func _line(text: String, color: Color) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 18)
	l.add_theme_color_override("font_color", color)
	_box.add_child(l)

## Zeilen des offenen Feldes (Pruefstand).
func lines() -> Array[String]:
	var out: Array[String] = []
	if _box != null and open:
		for c in _box.get_children():
			out.append((c as Label).text)
	return out

func _show() -> void:
	if _panel == null:
		_build_panel()
	for c in _box.get_children():
		_box.remove_child(c)
		c.queue_free()
	var d: Dictionary = DEFS[kind]
	_line("%s: %s" % [d["name"], d["greet"]], GameUi.COL_SELECT)
	for i in (d["offers"] as Array).size():
		var done := used_today(i)
		_line("%d: %s%s" % [i + 1, offer_text(d["offers"][i]), "  (morgen wieder)" if done else ""], GameUi.COL_DIM if done else GameUi.COL_TEXT)
	_line("4: Tschuess", GameUi.COL_TEXT)
	if status != "":
		_line(status, GameUi.COL_SELECT)
	_panel.visible = true

func _input(event: InputEvent) -> void:
	if not open or not (event is InputEventKey and event.pressed and not event.echo) or Modals.top() != &"villager":
		return
	var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if k == KEY_ESCAPE or k == KEY_4:
		close()
	elif k >= KEY_1 and k <= KEY_3:
		take(k - KEY_1)
	elif not (k >= KEY_5 and k <= KEY_9):
		return
	get_viewport().set_input_as_handled()

# ---------------------------------------------------------------- Spielstand

func to_dict() -> Dictionary:
	return {"used": used.duplicate(), "talked": talked.duplicate(), "tips": tips.duplicate(true), "named": named.keys()}

func restore(d: Dictionary) -> void:
	used = (d.get("used", {}) as Dictionary).duplicate()
	talked.clear()
	for k in (d.get("talked", {}) as Dictionary):
		talked[StringName(k)] = int(d["talked"][k])
	tips = (d.get("tips", {}) as Dictionary).duplicate(true)
	named.clear()
	for k in d.get("named", []):
		named[str(k)] = true
