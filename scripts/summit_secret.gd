class_name SummitSecret
extends Node3D

## T138: Gipfelgeheimnis. Auf dem hoechsten Gipfel der Welt liegt genau ein Fernrohr (Steinhaufen mit einem glaesernen Aufsatz, der in der Sonne glitzert).
## Platz deterministisch aus dem Seed: hoechster Gipfel (je Massiv einer), mindestens MIN_ABOVE_TREE m ueber der Baumgrenze und MIN_SPAWN_DIST m vom Start.
## Gibt es keinen solchen Gipfel, gibt es kein Fernrohr (kleine Welten). Aufnehmen mit E; das Fernrohr steht dann als `gipfelfernrohr` im Inventar (Spielstand).
## Keine Markierung, kein Hinweis. Je Spieler lokal (wie die uebrigen Fundstuecke).

signal picked

const ITEM := &"gipfelfernrohr"
const MIN_ABOVE_TREE := 40.0
const MIN_SPAWN_DIST := 250.0
const SEP := 250.0           ## Abstand zwischen zwei Massiven (Nicht-Maximum-Unterdrueckung)
const PICK_R := 2.5
const PICK_DY := 3.0

var terrain: HeightField
var inventory: Inventory
var player: Node3D
var blocked := false
var site := {}               ## {pos, h} oder leer
var _glint: MeshInstance3D
var _glass: MeshInstance3D
var _time := 0.0

## Gipfelwahl ohne Szene (Tests): {pos, h} oder leer.
static func pick(field: HeightField, spawn: Vector2) -> Dictionary:
	var min_h := Vegetation.TREE_MAX_H + MIN_ABOVE_TREE
	for s: Dictionary in field.summits(min_h, SEP, 8):
		if Vector2(s["pos"].x, s["pos"].z).distance_to(spawn) >= MIN_SPAWN_DIST:
			return s
	return {}

func setup(field: HeightField, inv: Inventory, p: Node3D) -> void:
	terrain = field
	inventory = inv
	player = p
	site = pick(field, field.find_spawn())
	if site.is_empty():
		set_process(false)
		return
	_build(site["pos"])
	visible = inventory.count(ITEM) == 0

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
	# glaeserner Aufsatz: kleines Rohr (Fernrohr), liegt schraeg auf dem Haufen; hell, glaenzend
	var glass_mat := StandardMaterial3D.new()
	glass_mat.albedo_color = Color(0.75, 0.9, 1.0, 0.85)
	glass_mat.metallic = 0.9
	glass_mat.roughness = 0.08
	glass_mat.emission_enabled = true
	glass_mat.emission = Color(0.8, 0.95, 1.0)
	glass_mat.emission_energy_multiplier = 1.6
	_glass = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.07
	cm.bottom_radius = 0.1
	cm.height = 0.7
	_glass.mesh = cm
	_glass.material_override = glass_mat
	_glass.position = Vector3(0.0, 0.62, 0.0)
	_glass.rotation = Vector3(0.0, 0.0, deg_to_rad(68.0))
	add_child(_glass)
	# Glitzern: kleiner heller Stern (Billboard, ungeschattet), pulsiert; auf 40 m als heller Punkt zu sehen
	_glint = MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(2.4, 2.4)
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
	if site.is_empty() or inventory.count(ITEM) > 0:
		return false
	var sp: Vector3 = site["pos"]
	if Vector2(sp.x - p.x, sp.z - p.z).length() > PICK_R or absf(sp.y - p.y) > PICK_DY:
		return false
	inventory.items[ITEM] = 1
	visible = false
	picked.emit()
	return true

func _unhandled_input(event: InputEvent) -> void:
	if player != null and not blocked and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		try_pick(player.global_position)
