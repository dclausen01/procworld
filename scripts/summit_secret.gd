class_name SummitSecret
extends Node3D
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## T138: Gipfelgeheimnis. Auf dem hoechsten Gipfel der Welt liegt genau ein Fernrohr (Steinhaufen mit einem glaesernen Aufsatz, der in der Sonne glitzert).
## Platz deterministisch aus dem Seed: hoechster Gipfel (je Massiv einer), mindestens MIN_ABOVE_TREE m ueber der Baumgrenze und MIN_SPAWN_DIST m vom Start.
## Gibt es keinen solchen Gipfel, gibt es kein Fernrohr (kleine Welten). Aufnehmen mit E; das Fernrohr steht dann als `gipfelfernrohr` im Inventar (Spielstand).
## Keine Markierung, kein Hinweis. Je Spieler lokal (wie die uebrigen Fundstuecke).

signal picked

const ITEM := &"gipfelfernrohr"
const WIND_ITEM := &"windstein"
const MIN_ABOVE_TREE := 40.0
const MIN_SPAWN_DIST := 250.0
const WIND_ABOVE_TREE := 30.0       ## T139: Windstein
const WIND_MIN_SPAWN_DIST := 200.0
const WIND_MIN_FROM_SCOPE := 300.0   ## Abstand zum Fernrohr-Gipfel
const SEP := 250.0           ## Abstand zwischen zwei Massiven (Nicht-Maximum-Unterdrueckung)
const PICK_R := 2.5
const PICK_DY := 3.0

var terrain: HeightField
var inventory: Inventory
var player: Node3D
var blocked := false
var kind := &"telescope"     ## oder &"windstone" (T139)
var item := ITEM
var site := {}               ## {pos, h} oder leer
var _glint: MeshInstance3D
var _glass: MeshInstance3D
var _time := 0.0

## Gipfelwahl ohne Szene (Tests): {pos, h} des Fernrohrs oder leer.
static func pick(field: HeightField, spawn: Vector2) -> Dictionary:
	return pick_pair(field, spawn)["telescope"]

## T139: Fernrohr UND Windstein: {telescope: {pos, h} | {}, windstone: {pos, h} | {}}. Das Fernrohr liegt auf dem hoechsten zulaessigen Gipfel, der Windstein auf dem
## naechsthoeheren zulaessigen (>= 30 m ueber der Baumgrenze, >= 200 m vom Start, >= 300 m vom Fernrohr-Gipfel). Gibt es kein Fernrohr, nimmt der Windstein den hoechsten zulaessigen.
static func pick_pair(field: HeightField, spawn: Vector2) -> Dictionary:
	var out := {"telescope": {}, "windstone": {}}
	var all := field.summits(Vegetation.TREE_MAX_H + WIND_ABOVE_TREE, SEP, 12)   # absteigend nach Hoehe
	for s: Dictionary in all:
		if s["h"] >= Vegetation.TREE_MAX_H + MIN_ABOVE_TREE and Vector2(s["pos"].x, s["pos"].z).distance_to(spawn) >= MIN_SPAWN_DIST:
			out["telescope"] = s
			break
	for s: Dictionary in all:
		if not out["telescope"].is_empty():
			if s["pos"] == out["telescope"]["pos"] or Vector2(s["pos"].x, s["pos"].z).distance_to(Vector2(out["telescope"]["pos"].x, out["telescope"]["pos"].z)) < WIND_MIN_FROM_SCOPE:
				continue
		if Vector2(s["pos"].x, s["pos"].z).distance_to(spawn) >= WIND_MIN_SPAWN_DIST:
			out["windstone"] = s
			break
	return out

func setup(field: HeightField, inv: Inventory, p: Node3D, what: StringName = &"telescope") -> void:
	terrain = field
	inventory = inv
	player = p
	kind = what
	item = WIND_ITEM if what == &"windstone" else ITEM
	site = pick_pair(field, field.find_spawn())[what]
	if site.is_empty():
		set_process(false)
		return
	_build(site["pos"])
	visible = inventory.count(item) == 0

## T174: Segmentwechsel: alten Gipfelfund abbauen, auf dem Gelaende des neuen Segments neu waehlen (schon im Gepaeck: unsichtbar wie bisher).
func rebuild(field: HeightField, pair := {}) -> void:   ## pair: vorab im Thread berechnetes pick_pair (T174 Etappe 2), leer = hier rechnen
	for c in get_children():
		remove_child(c)
		c.free()
	_glint = null
	_glass = null
	position = Vector3.ZERO
	terrain = field
	site = (pair if not pair.is_empty() else pick_pair(field, field.find_spawn()))[kind]
	set_process(not site.is_empty())
	if site.is_empty():
		visible = false
		return
	_build(site["pos"])
	visible = inventory.count(item) == 0

func _box(parent: Node3D, c: Vector3, s: Vector3, rot_y: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.95
	mi.material_override = m
	mi.position = c
	mi.rotation.y = rot_y
	parent.add_child(mi)

func _build(pos: Vector3) -> void:
	position = pos
	# Steinhaufen: ein paar grau-braune Bloecke, leicht verdreht
	_box(self, Vector3(0.0, 0.18, 0.0), Vector3(0.9, 0.36, 0.7), 0.3, Color(0.46, 0.44, 0.42))
	_box(self, Vector3(0.35, 0.12, 0.25), Vector3(0.5, 0.26, 0.45), -0.5, Color(0.40, 0.39, 0.38))
	_box(self, Vector3(-0.3, 0.10, -0.3), Vector3(0.45, 0.22, 0.4), 0.9, Color(0.52, 0.49, 0.45))
	_box(self, Vector3(0.0, 0.42, 0.0), Vector3(0.5, 0.2, 0.4), -0.2, Color(0.43, 0.42, 0.41))
	# glaeserner Aufsatz: Fernrohr = kleines Rohr, Windstein = sechseckiger Quarz; hell, glaenzend
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.75, 0.9, 1.0, 0.85) if kind == &"telescope" else Color(0.85, 0.95, 0.9, 0.85)
	glass_mat.metallic = 0.9
	glass_mat.roughness = 0.08
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(0.8, 0.95, 1.0)
	glass_mat.emission_energy_multiplier = 1.6
	_glass = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	if kind == &"windstone":
		cm.top_radius = 0.02
		cm.bottom_radius = 0.13
		cm.height = 0.55
		cm.radial_segments = 6
		_glass.position = Vector3(0.0, 0.7, 0.0)
		_glass.rotation = Vector3(0.0, 0.0, deg_to_rad(12.0))
	else:
		cm.top_radius = 0.07
		cm.bottom_radius = 0.1
		cm.height = 0.7
		_glass.position = Vector3(0.0, 0.62, 0.0)
		_glass.rotation = Vector3(0.0, 0.0, deg_to_rad(68.0))
	_glass.mesh = cm
	_glass.material_override = glass_mat
	add_child(_glass)
	# Glitzern: kleiner heller Stern (Billboard, ungeschattet), pulsiert; auf 40 m als heller Punkt zu sehen
	_glint = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(3.2, 3.2)
	_glint.mesh = qm
	var gm := StandardMaterial3D.new()
	gm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	gm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	gm.albedo_texture = _star_texture()
	gm.albedo_color = Color(1.0, 1.0, 0.95, 1.0)
	gm.no_depth_test = false
	_glint.material_override = gm
	_glint.position = Vector3(0.0, 0.75, 0.0)
	_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glint)

## Stern: heller Kern mit vier Strahlen (Alpha), erzeugt im Speicher.
static func _star_texture() -> ImageTexture:
	var n := 64
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var dx := (x + 0.5) / n * 2.0 - 1.0
			var dy := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var core := clampf(1.0 - r * 2.2, 0.0, 1.0)
			var ray := clampf(1.0 - absf(dx) * 9.0, 0.0, 1.0) * clampf(1.0 - absf(dy), 0.0, 1.0) + clampf(1.0 - absf(dy) * 9.0, 0.0, 1.0) * clampf(1.0 - absf(dx), 0.0, 1.0)
			var a := clampf(core + ray * 0.8, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

func _process(delta: float) -> void:
	_time += delta
	if _glint != null and visible:
		var k := 0.65 + 0.35 * sin(_time * 3.1)
		(_glint.material_override as StandardMaterial3D).albedo_color = Color(1, 1, 0.95, k)

## Nimmt das Fernrohr mit, wenn p (Spieler) nah genug ist (PICK_R horizontal, PICK_DY vertikal). Gibt true bei Erfolg.
func try_pick(p: Vector3) -> bool:
	if site.is_empty() or inventory.count(item) > 0:
		return false
	var sp: Vector3 = site["pos"]
	if Vector2(sp.x - p.x, sp.z - p.z).length() > PICK_R or absf(sp.y - p.y) > PICK_DY:
		return false
	inventory.items[item] = 1
	visible = false
	picked.emit()
	return true

func _unhandled_input(event: InputEvent) -> void:
	if not mediated and player != null and not blocked and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		try_pick(player.global_position)

## T171: Angebot fuer den Vermittler (Fernrohr bzw. Windstein auf dem Gipfel).
func offers() -> Array:
	if player == null or site.is_empty() or inventory.count(item) > 0 or not visible:
		return []
	var sp: Vector3 = site["pos"]
	if absf(sp.y - player.global_position.y) > PICK_DY:
		return []
	return [{"text": "Fernrohr nehmen" if item == ITEM else "Windstein nehmen", "key": &"e", "pos": sp, "reach": PICK_R, "target": "summit" + str(item), "act": func(): try_pick(Vector3(sp.x, player.global_position.y, sp.z))}]
