class_name Vegetation
extends Node3D

## Bäume und Gras als je ein MultiMesh (ein Draw-Call pro Typ).
## Verteilung deterministisch aus world_seed: Jitter-Raster, dann Filter nach
## Höhe (Schneegrenze), Neigung, Wassernähe und Feuchte; Baumgruppen entstehen
## über ein niederfrequentes Cluster-Rauschen.

const TREE_SPACING := 7.0
const GRASS_SPACING := 3.5
const TREE_MAX_H := 140.0
const GRASS_MAX_H := 120.0
const TREE_MAX_SLOPE := 0.35
const GRASS_MAX_SLOPE := 0.5
const SHORE_MARGIN := 1.5
## Stammradius am Boden im Baum-Mesh (vor Skalierung); Kollision nutzt ihn.
const TRUNK_RADIUS := 0.35
const GRID_CELL := 8.0
## Nah-Gras: dichtes Raster um den Spieler, deterministisch aus Weltkoordinaten.
const NEAR_RADIUS := 40.0
const NEAR_SPACING := 1.1
const NEAR_SNAP := 8.0
const NEAR_MAX := 6000
const ROCK_SPACING := 10.0
const ROCK_MIN_SLOPE := 0.3
const ROCK_MAX_H := 170.0
const BUSH_SPACING := 8.0
## T22: Felsen liegen in Haufen, Büsche in kleinen Gruppen abseits der Bäume.
## Ein Haufen = Mittelpunkt + Satelliten im Ring; Wahrscheinlichkeit gilt je Haufen.
const ROCK_CLUSTER_P := 0.12
const ROCK_SAT_MIN := 2
const ROCK_SAT_MAX := 4
const ROCK_SAT_R0 := 1.4
const ROCK_SAT_R1 := 3.5
const BUSH_CLUSTER_P := 0.30
const BUSH_SAT_MAX := 3
const BUSH_SAT_R0 := 1.5
const BUSH_SAT_R1 := 3.5
## Mindestabstand Busch <-> Baumstamm (Kronenradius bis ~3,7 m).
const BUSH_TREE_MIN := 6.0
## T17: Ausrichtung an der Geländenormal. Anteil der Hangneigung, dem die Instanz
## folgt, und harte Obergrenze der Kippung (Grad) je Typ.
const TREE_ALIGN := 0.4
const GRASS_ALIGN := 0.5
const BUSH_ALIGN := 1.0
const ROCK_ALIGN := 1.0
const ROCK_MAX_TILT_DEG := 65.0
## Radius des Felsfußes im Mesh (vor Skalierung); das Eingraben prüft diesen Ring.
const ROCK_BASE_R := 0.9
const ROCK_SINK := 0.1
## T18: Formvarianten je Typ (Bäume, Felsen, Büsche) und zusätzlicher Größenfaktor
## aus dem Positions-Hash (kein weiterer Zufallsstrom): Faktor 0,85 .. 1,20.
const VARIANTS := 2
const SIZE_JITTER_MIN := 0.85
const SIZE_JITTER_MAX := 1.20

var terrain: HeightField
var tree_xf: Array[Transform3D] = []
var grass_xf: Array[Transform3D] = []
var trees: MultiMeshInstance3D
var grass: MultiMeshInstance3D
var grass_near: MultiMeshInstance3D
var near_xf: Array[Transform3D] = []
## Sammelbare Knoten: Felsbrocken (Hang) und Büsche (feuchtes Flachland).
var rock_xf: Array[Transform3D] = []
var bush_xf: Array[Transform3D] = []
var rocks: MultiMeshInstance3D
var bushes: MultiMeshInstance3D
## Variante je Instanz und Index innerhalb des MultiMesh der Variante (je Typ).
## `trees`/`rocks`/`bushes` sind die Variante 0; alle Varianten in `variant_nodes`.
var _var := {&"wood": PackedInt32Array(), &"stone": PackedInt32Array(), &"fiber": PackedInt32Array()}
var _loc := {&"wood": PackedInt32Array(), &"stone": PackedInt32Array(), &"fiber": PackedInt32Array()}
var variant_nodes := {&"wood": [], &"stone": [], &"fiber": []}
## T27: Wind-Shader fuer Fern- und Nah-Gras (ein Material, beide MultiMeshes).
var grass_material: ShaderMaterial
## T48: Baeume und Buesche (Schneekappe oben, Uniform snow_cover).
var tree_material: ShaderMaterial
var near_enabled := true
## T43: Grundflaechen gebauter Boeden. Gras darin ist ausgeblendet (Fern-Gras: Nullskala; Nah-Gras: nicht erzeugt).
var blocked: Array[Rect2] = []
var _hidden := {}   ## Index im Fern-Gras -> true
## Wird dieser Node gesetzt, folgt das Nah-Gras ihm (Spieler).
var follow: Node3D
var _near_key := Vector2i(1 << 30, 1 << 30)
var _tree_grid := {}   ## Zelle -> PackedInt64Array von Baum-Handles ((Kachel << 24) | Index; Kachel 0 = ganze Welt, eager)
var _tree_radius := PackedFloat32Array()

## Sperrzonen (x = Mitte x, y = Radius, z = Mitte z): dort entstehen keine Baeume, Felsen, Buesche und kein Gras (z. B. Ruinen, T33).
## Muss vor build() gesetzt werden. Die Zufallszahlen eines Kandidaten werden vorher gezogen: ausserhalb der Zonen bleibt alles wie ohne Zonen.
var avoid: Array[Vector3] = []
var path_cells := {}   ## T426: Zellen der Pfade (Paths.clear_cells): dort waechst nichts; vor build() setzen

func _avoided(x: float, z: float) -> bool:
	if not path_cells.is_empty() and path_cells.has(Vector2i(floori(x / Paths.CLEAR_CELL), floori(z / Paths.CLEAR_CELL))):
		return true
	for a in avoid:
		if (x - a.x) * (x - a.x) + (z - a.z) * (z - a.z) < a.y * a.y:
			return true
	return false

## T85: Vielfalt fuer wenig Geld. `variety` schaltet (Vergleichsrender "before") Instanzfarben und geglaettete Normalen aus. Je Instanz eine multiplikative Tonung:
## Helligkeit +-TINT_BRIGHT (8 %), Farbton +-~4 Grad (angenaehert durch warm/kalt: Rot-Anteil +-TINT_WARM, Blau-Anteil gegenlaeufig; auf Gruen wirkt das als Verschiebung
## Richtung Gelb bzw. Tuerkis). Deterministisch aus Seed und Position (Zelle 12,5 cm), je Art mit eigenem Salz.
static var variety := true
const TINT_BRIGHT := 0.08
const TINT_WARM := 0.035

func instance_tint(origin: Vector3, salt: int) -> Color:
	var ci := floori(origin.x * 8.0)
	var cj := floori(origin.z * 8.0)
	var sd := terrain.config.world_seed
	var b := 1.0 + (_cell_rand(ci, cj, salt, sd) * 2.0 - 1.0) * TINT_BRIGHT
	var w := (_cell_rand(ci, cj, salt + 101, sd) * 2.0 - 1.0) * TINT_WARM
	return Color(b * (1.0 + w), b, b * (1.0 - w), 1.0)

func build(field: HeightField) -> void:
	terrain = field
	_take_form()
	grass_material = ShaderMaterial.new()
	grass_material.shader = load("res://shaders/grass.gdshader")
	tree_material = ShaderMaterial.new()
	tree_material.shader = load("res://shaders/tree.gdshader")
	_scatter()
	# T39: KEINE visibility_range an kartenweiten MultiMeshes: sie misst zur AABB-Mitte des ganzen MultiMesh, nicht zur Instanz;
	# weiter als die Sichtweite von der Kartenmitte waere sonst alles weg. Schatten bleiben aus (Kosten wie bisher).
	# Das Nah-Gras (Ring um den Spieler, folgt ihm) behaelt seine Sichtweite: dort ist die AABB-Mitte der Spieler.
	grass = _make_instance("Grass", _grass_mesh(), grass_xf, 0.0, true)
	grass_near = _make_instance("GrassNear", _grass_mesh(), near_xf, 70.0)
	trees = _make_variants(&"wood", "Trees", _wood_meshes(), tree_xf, 0.0)
	rocks = _make_variants(&"stone", "Rocks", [_rock_mesh(0), _rock_mesh(1)], rock_xf, 0.0, true)
	bushes = _make_variants(&"fiber", "Bushes", [_bush_mesh(0), _bush_mesh(1)], bush_xf, 0.0, true)
	_build_tree_grid()

## Variante deterministisch aus der Weltposition (Zelle 12,5 cm), gleichverteilt.
func variant_at(p: Vector3, salt: int) -> int:
	return mini(int(_cell_rand(floori(p.x * 8.0), floori(p.z * 8.0), salt, terrain.config.world_seed) * VARIANTS), VARIANTS - 1)

## T302: Baumarten nur in Welten mit Inseltypen (gen.islands); alte Welten behalten die zwei Fichten-Varianten.
## T547: Schwellen fuer Baumstandorte je Inseltyp (IslandShapes); vor dem Verteilen aus der Konfiguration.
var clump_lim := IslandShapes.CLUMP
var moist_lim := IslandShapes.MOIST
func _take_form() -> void:
	var form := IslandShapes.of(terrain.config)
	clump_lim = form.get("clump", IslandShapes.CLUMP)
	moist_lim = form.get("moist", IslandShapes.MOIST)

func species_mode() -> bool:
	return terrain != null and terrain.config != null and terrain.config.islands != ""

## T302: Art (Variante) eines Holzknotens an p: Anteile des Inseltyps (TreeSpecies.MIX), Ufer-Arten nur nahe am Wasser.
func wood_variant(p: Vector3) -> int:
	if not species_mode():
		return variant_at(p, 21)
	var u := _cell_rand(floori(p.x * 8.0), floori(p.z * 8.0), 21, terrain.config.world_seed)
	var above := p.y + 0.2 - terrain.water_surface_at(p.x, p.z)
	return TreeSpecies.pick(terrain.config.island_type, u, above)

## T302: Stammradius (Massstab 1) einer Holz-Variante.
func trunk_radius(v: int) -> float:
	return float(TreeSpecies.info(v)["r"]) if species_mode() else TRUNK_RADIUS

## T302: Art eines Holzknotens (Handle wie in der Ernte); alte Welten: 0/1 = Fichte/Tanne.
func species_of(idx: int) -> int:
	if idx >> TILE_SHIFT != 0:
		var tile: Dictionary = _by_idx.get(idx >> TILE_SHIFT, {})
		return (tile["var"][&"wood"] as PackedInt32Array)[idx & HANDLE_MASK] if not tile.is_empty() else 0
	return _var[&"wood"][idx] if idx < (_var[&"wood"] as PackedInt32Array).size() else 0

var _wood_cache: Array = []
## T302: Meshes aller Holz-Varianten (einmal je Vegetation gebaut, fuer Gesamtaufbau und Kacheln gleich).
func _wood_meshes() -> Array:
	if not _wood_cache.is_empty():
		return _wood_cache
	if not species_mode():
		_wood_cache = [_tree_mesh(0), _tree_mesh(1)]
	else:
		for v in TreeSpecies.count():
			_wood_cache.append(_species_mesh(v))
	return _wood_cache

## T341: Formstufe gewechselt: neue Netze (einmal gebaut, fuer alle Knoten gleich) in alle MultiMeshes des Gesamtaufbaus und aller Kacheln.
## T346: `only` = Arten (trees/rocks/bushes), die neu gebaut werden; leer = alle. Die anderen behalten ihr Netz unberuehrt.
func apply_form_style(only: Array = []) -> void:
	var by_kind := {}
	if only.is_empty() or only.has(FormStyle.TREES):
		_wood_cache = []
		by_kind[&"wood"] = _wood_meshes()
	if only.is_empty() or only.has(FormStyle.ROCKS):
		by_kind[&"stone"] = [_rock_mesh(0), _rock_mesh(1)]
	if only.is_empty() or only.has(FormStyle.BUSHES):
		by_kind[&"fiber"] = [_bush_mesh(0), _bush_mesh(1)]
	for kind in by_kind:
		var ms: Array = by_kind[kind]
		var nodes: Array = variant_nodes[kind]
		for v in mini(nodes.size(), ms.size()):
			((nodes[v] as MultiMeshInstance3D).multimesh as MultiMesh).mesh = ms[v]
		for tile in _by_idx.values():
			var tn: Array = tile.get("nodes_" + String(kind), [])
			for v in mini(tn.size(), ms.size()):
				((tn[v] as MultiMeshInstance3D).multimesh as MultiMesh).mesh = ms[v]

func size_jitter(x: float, z: float, salt: int) -> float:
	return lerpf(SIZE_JITTER_MIN, SIZE_JITTER_MAX, _cell_rand(floori(x * 8.0), floori(z * 8.0), salt, terrain.config.world_seed))

## Je Variante ein MultiMesh; Reihenfolge der Instanzen je Variante = Reihenfolge in `xf`.
func _make_variants(kind: StringName, node_name: String, meshes: Array, xf: Array[Transform3D], vis_end: float, shadow_off := false) -> MultiMeshInstance3D:
	var tint_salt := {&"wood": 41, &"stone": 43, &"fiber": 47}.get(kind, -1) as int
	var groups: Array = []
	for v in meshes.size():
		groups.append([] as Array[Transform3D])
	var vars := PackedInt32Array()
	var locs := PackedInt32Array()
	for k in xf.size():
		var v := wood_variant(xf[k].origin) if kind == &"wood" else variant_at(xf[k].origin, 21)
		vars.append(v)
		locs.append(groups[v].size())
		groups[v].append(xf[k])
	_var[kind] = vars
	_loc[kind] = locs
	var nodes: Array = []
	for v in meshes.size():
		nodes.append(_make_instance(node_name if v == 0 else "%s%d" % [node_name, v + 1], meshes[v], groups[v], vis_end, shadow_off, tint_salt))
		if kind == &"wood" and species_mode():
			(nodes[-1] as GeometryInstance3D).set_instance_shader_parameter("leaf_kind", int(TreeSpecies.info(v)["leaf"]))   # T304
			(nodes[-1] as Node3D).visible = (groups[v] as Array).size() > 0   # T302: Arten, die hier nicht wachsen, zeichnen nichts
	variant_nodes[kind] = nodes
	return nodes[0]

func _process(_delta: float) -> void:
	if follow != null:
		step_near_grass(follow.global_position)
		if tiled:
			update_tiles(follow.global_position)
	if tiled:
		_poll_tile_tasks()

## Stammkreise in ein Raster (Zelle -> Baumindizes): billige Kollision ohne Physik-Nodes.
func _build_tree_grid() -> void:
	_tree_grid.clear()
	_tree_radius.resize(tree_xf.size())
	for k in tree_xf.size():
		var o := tree_xf[k].origin
		_tree_radius[k] = trunk_radius(_var[&"wood"][k]) * tree_xf[k].basis.x.length()
		var key := Vector2i(floori(o.x / GRID_CELL), floori(o.z / GRID_CELL))
		if not _tree_grid.has(key):
			_tree_grid[key] = PackedInt64Array()
		_tree_grid[key].append(k)

## Schiebt einen Kreis (Mittelpunkt p, Radius r) aus allen Stämmen heraus.
func push_out(p: Vector2, r: float) -> Vector2:
	var cx := floori(p.x / GRID_CELL)
	var cz := floori(p.y / GRID_CELL)
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var key := Vector2i(cx + dx, cz + dz)
			if not _tree_grid.has(key):
				continue
			for h: int in _tree_grid[key]:
				var k := h & HANDLE_MASK
				var tile: Dictionary = {} if h >> TILE_SHIFT == 0 else _by_idx.get(h >> TILE_SHIFT, {})
				if h >> TILE_SHIFT != 0 and tile.is_empty():
					continue
				var o: Vector3 = tree_xf[k].origin if h >> TILE_SHIFT == 0 else (tile["xf"][&"wood"] as Array)[k].origin
				var rad: float = _tree_radius[k] if h >> TILE_SHIFT == 0 else (tile["radius"] as PackedFloat32Array)[k]
				var d := p - Vector2(o.x, o.z)
				var need := rad + r
				var len2 := d.length_squared()
				if rad <= 0.0:
					continue  # geerntet: kein Stamm mehr
				if len2 < need * need:
					var len := sqrt(len2)
					var dir := d / len if len > 1e-5 else Vector2(1, 0)
					p = Vector2(o.x, o.z) + dir * need
	return p

static func _cell_rand(i: int, j: int, salt: int, seed_v: int) -> float:
	var h := (i * 73856093) ^ (j * 19349663) ^ (salt * 83492791) ^ (seed_v * 2654435761)
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0

## Baut das Nah-Gras um `center` neu, sobald sich der 8-m-Rasterpunkt ändert.
## Positionen hängen nur von Weltkoordinaten ab, nicht von der Bewegungshistorie.
## T476: Nah-Gras. Ein Neuaufbau prueft rund 5000 Grasplaetze (gemessen 38 ms im Mittel, bis 70 ms) und lief beim Laufen alle 8 m auf einmal: die Vegetations-
## Spitze (82 ms im Knotenprofil). Jetzt rechnet _process in Zeilenscheiben (hoechstens NEAR_SLICE_MS je Bild); die alten Halme bleiben stehen, bis die neuen fertig
## sind. update_near_grass bleibt "alles sofort" (erster Aufbau, Bauen, Pruefungen) - derselbe Rechenweg, also dieselben Halme.
const NEAR_SLICE_MS := 2.0
var _near_job := {}

## T476: Bauen/Abriss. Frueher hier der komplette Neuaufbau (hier 56 ms; im Hub bei jeder Modul-Bestaetigung ueber 100 ms). Jetzt: gesperrte Halme verschwinden
## sofort (nur filtern), der Neuaufbau - er holt nach einem Abriss Halme zurueck - laeuft in Scheiben. Ohne `follow` wie bisher beim naechsten update_near_grass.
var _near_stale := false

func _near_blocked_changed() -> void:
	_near_job = {}
	if follow == null:
		_near_key = Vector2i(1 << 30, 1 << 30)
		return
	var keep: Array[Transform3D] = []
	for x in near_xf:
		if not Builder.covered(blocked, x.origin.x, x.origin.z):
			keep.append(x)
	if keep.size() != near_xf.size():
		near_xf.assign(keep)
		var mm := grass_near.multimesh
		mm.instance_count = near_xf.size()
		for k in near_xf.size():
			mm.set_instance_transform(k, near_xf[k])
	_near_stale = true

func _near_cell(center: Vector3) -> Vector2i:
	return Vector2i(roundi(center.x / NEAR_SNAP), roundi(center.z / NEAR_SNAP))

func update_near_grass(center: Vector3) -> void:
	_near_job = {}   # ein laufender Scheiben-Aufbau ist damit ueberholt
	var key := _near_cell(center)
	if _near_stale:   # nach Bauen/Abriss: auch in derselben Zelle neu rechnen
		_near_stale = false
		_near_key = Vector2i(1 << 30, 1 << 30)
	if key == _near_key or not near_enabled:
		return
	var job := _near_begin(key)
	while not _near_row(job):
		pass
	_near_commit(job)

## Aus _process: hoechstens NEAR_SLICE_MS (mindestens eine Zeile) je Bild. Der allererste Aufbau laeuft sofort.
func step_near_grass(center: Vector3) -> void:
	if not near_enabled:
		_near_job = {}
		return
	if _near_job.is_empty():
		var key := _near_cell(center)
		if key == _near_key and not _near_stale:
			return
		_near_stale = false
		if _near_key == Vector2i(1 << 30, 1 << 30):
			update_near_grass(center)
			return
		_near_job = _near_begin(key)
	var t0 := Time.get_ticks_usec()
	while true:
		if _near_row(_near_job):
			_near_commit(_near_job)
			_near_job = {}
			return
		if (Time.get_ticks_usec() - t0) / 1000.0 >= NEAR_SLICE_MS:
			return

func _near_begin(key: Vector2i) -> Dictionary:
	var c := Vector2(key.x, key.y) * NEAR_SNAP
	return {"key": key, "c": c, "seed": terrain.config.world_seed, "i0": floori((c.x - NEAR_RADIUS) / NEAR_SPACING), "i1": ceili((c.x + NEAR_RADIUS) / NEAR_SPACING),
		"j": floori((c.y - NEAR_RADIUS) / NEAR_SPACING), "j1": ceili((c.y + NEAR_RADIUS) / NEAR_SPACING), "half": terrain.config.size_m * 0.5 - 8.0,
		"out": [] as Array[Transform3D]}

## Eine Zeile rechnen; true, wenn der Aufbau fertig ist.
func _near_row(job: Dictionary) -> bool:
	var j: int = job["j"]
	if j > int(job["j1"]):
		return true
	var c: Vector2 = job["c"]
	var seed_v: int = job["seed"]
	var half: float = job["half"]
	var out: Array[Transform3D] = job["out"]
	for i in range(int(job["i0"]), int(job["i1"]) + 1):
		var x := (i + _cell_rand(i, j, 1, seed_v)) * NEAR_SPACING
		var z := (j + _cell_rand(i, j, 2, seed_v)) * NEAR_SPACING
		if absf(x) > half or absf(z) > half or Vector2(x, z).distance_squared_to(c) > NEAR_RADIUS * NEAR_RADIUS:
			continue
		if _avoided(x, z) or Builder.covered(blocked, x, z):
			continue
		var h := terrain.plan_height_at(x, z)
		if h < terrain.water_surface_at(x, z) + SHORE_MARGIN or h > GRASS_MAX_H:
			continue
		var m := terrain.moisture_at(x, z)
		if m < 0.3 or _cell_rand(i, j, 3, seed_v) > smoothstep(0.3, 0.6, m) * 0.9:
			continue
		var g := _grad_at(x, z)
		if g.length() > GRASS_MAX_SLOPE:
			continue
		var sc := 1.0 + _cell_rand(i, j, 4, seed_v) * 0.8
		var yaw := _cell_rand(i, j, 5, seed_v) * TAU
		out.append(Transform3D(aligned_basis(g, yaw, Vector3(sc, sc, sc), GRASS_ALIGN), Vector3(x, terrain.height_at(x, z) - 0.05, z)))   # T560: Auswahl nach Rechenhoehe, Fuss auf dem gezeichneten Boden
		if out.size() >= NEAR_MAX:
			break
	job["j"] = j + 1
	return j + 1 > int(job["j1"]) or out.size() >= NEAR_MAX

func _near_commit(job: Dictionary) -> void:
	_near_key = job["key"]
	near_xf.assign(job["out"])
	var mm := grass_near.multimesh
	mm.instance_count = near_xf.size()
	for k in near_xf.size():
		mm.set_instance_transform(k, near_xf[k])

## T43: neue Bodenflaechen setzen. Betrifft nur Instanzen im `dirty`-Bereich; beim Abriss kommen sie zurueck.
func apply_blocked(rects: Array[Rect2], dirty: Rect2) -> void:
	blocked = rects
	if tiled:
		for t: Dictionary in _by_idx.values():
			_tile_apply_blocked(t, rects, dirty)
		_near_blocked_changed()
		return
	var mm := grass.multimesh
	for k in grass_xf.size():
		var o := grass_xf[k].origin
		if not dirty.has_point(Vector2(o.x, o.z)):
			continue
		var hide := Builder.covered(rects, o.x, o.z)
		if hide == _hidden.has(k):
			continue
		if hide:
			_hidden[k] = true
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), o))
		else:
			_hidden.erase(k)
			mm.set_instance_transform(k, grass_xf[k])
	_near_blocked_changed()

func hidden_far_count() -> int:
	var n := _hidden.size()
	for t: Dictionary in _by_idx.values():
		n += (t["hidden"] as Dictionary).size()
	return n

func grass_total() -> int:
	var n := grass_xf.size() + near_xf.size()
	for t: Dictionary in _by_idx.values():
		n += (t["xf"][&"grass"] as Array).size()
	return n

func slope_at(x: float, z: float) -> float:
	return _grad_at(x, z).length()

func _grad_at(x: float, z: float) -> Vector2:
	var e := 1.5
	var dx := terrain.plan_height_at(x + e, z) - terrain.plan_height_at(x - e, z)
	var dz := terrain.plan_height_at(x, z + e) - terrain.plan_height_at(x, z - e)
	return Vector2(dx, dz) / (2.0 * e)

## Geländenormal aus demselben Gradienten wie slope_at.
func normal_at(x: float, z: float) -> Vector3:
	var g := _grad_at(x, z)
	return Vector3(-g.x, 1.0, -g.y).normalized()

## Basis mit Gierung `yaw` und lokaler Skalierung `sc`, deren Hochachse dem
## Gelände folgt: `align` = Anteil der Hangneigung, begrenzt auf `max_tilt_deg`.
func aligned_basis(grad: Vector2, yaw: float, sc: Vector3, align: float, max_tilt_deg: float = 90.0) -> Basis:
	var n := Vector3(-grad.x, 1.0, -grad.y).normalized()
	var ang := minf(acos(clampf(n.y, -1.0, 1.0)) * align, deg_to_rad(max_tilt_deg))
	var axis := Vector3.UP.cross(n)
	var tilt := Basis()
	if axis.length_squared() > 1e-10 and ang > 1e-6:
		tilt = Basis(axis.normalized(), ang)
	return tilt * Basis(Vector3.UP, yaw) * Basis.from_scale(sc)

## Fels eingraben: Fußring (8 Punkte) darf nirgends über dem Gelände schweben.
func rock_origin(x: float, z: float, b: Basis) -> Vector3:
	var y0 := INF
	for k in 8:
		var a := float(k) / 8.0 * TAU
		var o := b * Vector3(cos(a) * ROCK_BASE_R, 0.0, sin(a) * ROCK_BASE_R)
		y0 = minf(y0, terrain.height_at(x + o.x, z + o.z) - o.y)
	return Vector3(x, y0 - ROCK_SINK, z)

func _scatter() -> void:
	tree_xf.clear()
	grass_xf.clear()
	var seed_v := terrain.config.world_seed
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 17
	var clump := FastNoiseLite.new()
	clump.seed = seed_v + 4242
	clump.frequency = 0.012
	clump.fractal_type = FastNoiseLite.FRACTAL_FBM
	var half := terrain.config.size_m * 0.5 - 8.0
	_scatter_type(rng, clump, TREE_SPACING, true, half)
	_scatter_type(rng, clump, GRASS_SPACING, false, half)
	_scatter_nodes(seed_v, half)

## Felsen und Büsche aus eigenem Zufallsstrom: Baum- und Grasverteilung bleiben unverändert.
func _scatter_nodes(seed_v: int, half: float) -> void:
	rock_xf.clear()
	bush_xf.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 104729 + 31
	var steps := int(half * 2.0 / ROCK_SPACING)
	# T88: Zeilenbaender wie _scatter_type; je Felszelle 22 Ziehungen = 44 RNG-Schritte (immer gleich viele)
	var rres := ParScatter.run(rng, steps, steps, 44, func(r: RandomNumberGenerator, j0: int, j1: int, out: Dictionary) -> void:
		_rock_band(r, half, steps, j0, j1, out))
	for out: Dictionary in rres:
		for t: Transform3D in out.get("xf", []):
			rock_xf.append(t)
	_tree_cells()
	steps = int(half * 2.0 / BUSH_SPACING)
	var bres := ParScatter.run(rng, steps, steps, 36, func(r: RandomNumberGenerator, j0: int, j1: int, out: Dictionary) -> void:
		_bush_band(r, half, steps, j0, j1, out))
	for out: Dictionary in bres:
		for t: Transform3D in out.get("xf", []):
			bush_xf.append(t)

func _rock_band(rng: RandomNumberGenerator, half: float, steps: int, j0: int, j1: int, out: Dictionary) -> void:
	var xfs: Array[Transform3D] = []
	for j in range(j0, j1):
		for i in steps:
			_rock_cell(rng, half, i, j, xfs)
	out["xf"] = xfs

## Eine Felszelle: 22 Ziehungen (44 RNG-Schritte), Satelliten gehoeren zur Zelle des Mittelpunkts.
func _rock_cell(rng: RandomNumberGenerator, half: float, i: int, j: int, xfs: Array[Transform3D]) -> void:
	var x := -half + (i + rng.randf()) * ROCK_SPACING
	var z := -half + (j + rng.randf()) * ROCK_SPACING
	var roll := rng.randf()
	var yaw := rng.randf() * TAU
	var sc := rng.randf_range(0.8, 1.5)
	# Satelliten-Zufall immer in gleicher Menge ziehen (stabile Reihenfolge).
	var n_sat := ROCK_SAT_MIN + int(rng.randf() * float(ROCK_SAT_MAX - ROCK_SAT_MIN + 1))
	var sats: Array[Vector4] = []
	for q in ROCK_SAT_MAX:
		sats.append(Vector4(rng.randf() * TAU, lerpf(ROCK_SAT_R0, ROCK_SAT_R1, rng.randf()), rng.randf() * TAU, rng.randf_range(0.6, 1.3)))
	if roll > ROCK_CLUSTER_P or _avoided(x, z) or not _rock_ok(x, z):
		return
	xfs.append(_rock_xf(x, z, yaw, sc))
	for q in n_sat:
		var s4 := sats[q]
		var sx := x + cos(s4.x) * s4.y
		var sz := z + sin(s4.x) * s4.y
		if absf(sx) < half and absf(sz) < half and not _avoided(sx, sz) and _rock_ok(sx, sz):
			xfs.append(_rock_xf(sx, sz, s4.z, s4.w))

func _bush_band(rng: RandomNumberGenerator, half: float, steps: int, j0: int, j1: int, out: Dictionary) -> void:
	var xfs: Array[Transform3D] = []
	for j in range(j0, j1):
		for i in steps:
			_bush_cell(rng, half, i, j, xfs, _bush_tree_cells)
	out["xf"] = xfs

## Eine Buschzelle: 18 Ziehungen (36 RNG-Schritte). `tree_cells`: Baumstandorte in 8-m-Zellen fuer den Abstandstest.
func _bush_cell(rng: RandomNumberGenerator, half: float, i: int, j: int, xfs: Array[Transform3D], tree_cells: Dictionary) -> void:
	var x := -half + (i + rng.randf()) * BUSH_SPACING
	var z := -half + (j + rng.randf()) * BUSH_SPACING
	var roll := rng.randf()
	var yaw := rng.randf() * TAU
	var sc := rng.randf_range(0.8, 1.3)
	var n_sat := 1 + int(rng.randf() * float(BUSH_SAT_MAX))
	var sats: Array[Vector4] = []
	for q in BUSH_SAT_MAX:
		sats.append(Vector4(rng.randf() * TAU, lerpf(BUSH_SAT_R0, BUSH_SAT_R1, rng.randf()), rng.randf() * TAU, rng.randf_range(0.7, 1.2)))
	if _avoided(x, z) or not _bush_ok(x, z, tree_cells):
		return
	var m := terrain.moisture_at(x, z)
	if roll > smoothstep(0.4, 0.6, m) * BUSH_CLUSTER_P:
		return
	xfs.append(_bush_xf(x, z, yaw, sc))
	for q in n_sat:
		var s4 := sats[q]
		var sx := x + cos(s4.x) * s4.y
		var sz := z + sin(s4.x) * s4.y
		if absf(sx) < half and absf(sz) < half and not _avoided(sx, sz) and _bush_ok(sx, sz, tree_cells):
			xfs.append(_bush_xf(sx, sz, s4.z, s4.w))

func _rock_ok(x: float, z: float) -> bool:
	var h := terrain.plan_height_at(x, z)
	if h < terrain.water_surface_at(x, z) + SHORE_MARGIN or h > ROCK_MAX_H:
		return false
	if not rock_dry(x, z):
		return false
	return slope_at(x, z) >= ROCK_MIN_SLOPE

## T442: Felsen werden umflossen, nicht durchstochen: im Umkreis ROCK_DRY_R um den Mittelpunkt (9 Punkte) weder Flussbett/Becken noch Binnensee.
## (Meer: schon ueber SHORE_MARGIN geregelt; der Zufallsstrom bleibt gleich, nur diese Felsen entfallen.)
const ROCK_DRY_R := 0.5
static var rocks_dry := true   ## T442: nur fuer die Gegenprobe der Pruefung abschaltbar
func rock_dry(x: float, z: float) -> bool:
	if not rocks_dry:
		return true
	for k in 9:
		var p := Vector2(x, z)
		if k > 0:
			var a := TAU * float(k - 1) / 8.0
			p += Vector2(cos(a), sin(a)) * ROCK_DRY_R
		if terrain.rivers != null and terrain.rivers.wet(p.x, p.y):
			return false
		if terrain.lake_id_at(p.x, p.y) >= 0 and terrain.plan_height_at(p.x, p.y) < terrain.standing_water_at(p.x, p.y):
			return false
	return true

func _rock_xf(x: float, z: float, yaw: float, sc0: float) -> Transform3D:
	var sc := sc0 * size_jitter(x, z, 31)
	var rb := aligned_basis(_grad_at(x, z), yaw, Vector3(sc, sc * 0.8, sc), ROCK_ALIGN, ROCK_MAX_TILT_DEG)
	return Transform3D(rb, rock_origin(x, z, rb))

func _bush_ok(x: float, z: float, tree_cells: Dictionary) -> bool:
	var h := terrain.plan_height_at(x, z)
	if h < terrain.water_surface_at(x, z) + SHORE_MARGIN or h > TREE_MAX_H:
		return false
	if terrain.moisture_at(x, z) < 0.4 or slope_at(x, z) > 0.4:
		return false
	return not _near_tree(x, z, BUSH_TREE_MIN, tree_cells)

func _bush_xf(x: float, z: float, yaw: float, sc0: float) -> Transform3D:
	var sc := sc0 * size_jitter(x, z, 32)
	return Transform3D(aligned_basis(_grad_at(x, z), yaw, Vector3(sc, sc, sc), BUSH_ALIGN), Vector3(x, terrain.height_at(x, z) - 0.05, z))

## Baumstandorte in 8-m-Zellen für den Abstandstest der Büsche.
var _bush_tree_cells := {}
func _tree_cells() -> void:
	_bush_tree_cells.clear()
	for t in tree_xf:
		var key := Vector2i(floori(t.origin.x / GRID_CELL), floori(t.origin.z / GRID_CELL))
		if not _bush_tree_cells.has(key):
			_bush_tree_cells[key] = []
		_bush_tree_cells[key].append(Vector2(t.origin.x, t.origin.z))

func _near_tree(x: float, z: float, r: float, tree_cells: Dictionary) -> bool:
	var cx := floori(x / GRID_CELL)
	var cz := floori(z / GRID_CELL)
	var rr := r * r
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			for o: Vector2 in tree_cells.get(Vector2i(cx + dx, cz + dz), []):
				if o.distance_squared_to(Vector2(x, z)) < rr:
					return true
	return false

## Knoten ein-/ausblenden (Ernte/Nachwachsen): Instanz auf Nullgröße schrumpfen
## bzw. Originaltransform zurücksetzen; geerntete Bäume haben keinen Stamm mehr.
func set_node_active(kind: StringName, idx: int, active: bool) -> void:
	if idx >> TILE_SHIFT != 0:
		_tile_set_active(kind, idx, active)
		return
	var xf: Array[Transform3D]
	match kind:
		&"wood":
			xf = tree_xf
			_tree_radius[idx] = trunk_radius(_var[&"wood"][idx]) * tree_xf[idx].basis.x.length() if active else 0.0
		&"stone":
			xf = rock_xf
		_:
			kind = &"fiber"
			xf = bush_xf
	var slot := slot_of(kind, idx)
	var t := xf[idx]
	if not active:
		t = Transform3D(Basis().scaled(Vector3.ZERO), t.origin)
	slot[0].multimesh.set_instance_transform(slot[1], t)

## T63-Nachtrag: Knoten `idx` kippt um `angle` (rad) um eine waagrechte Achse (Richtung `dir`, xz) durch den Fusspunkt (Wackeln beim Ernten).
## angle 0 stellt die Ruhelage wieder her. Gibt true, wenn der Knoten aktiv war.
func set_node_wobble(kind: StringName, idx: int, angle: float, dir: Vector2 = Vector2.RIGHT) -> bool:
	if idx >> TILE_SHIFT != 0:
		return _tile_wobble(kind, idx, angle, dir)
	var xf: Array[Transform3D]
	match kind:
		&"wood":
			xf = tree_xf
		&"stone":
			xf = rock_xf
		_:
			kind = &"fiber"
			xf = bush_xf
	var t := xf[idx]
	if angle != 0.0:
		var axis := Vector3(-dir.y, 0.0, dir.x).normalized()
		t.basis = Basis(axis, angle) * t.basis
	var slot := slot_of(kind, idx)
	slot[0].multimesh.set_instance_transform(slot[1], t)
	return true

## [MultiMeshInstance3D der Variante, Index darin] für Knoten `idx` (Ernte).
func slot_of(kind: StringName, idx: int) -> Array:
	return [variant_nodes[kind][_var[kind][idx]], _loc[kind][idx]]

func _scatter_type(rng: RandomNumberGenerator, clump: FastNoiseLite, spacing: float, is_tree: bool, half: float) -> void:
	var steps := int(half * 2.0 / spacing)
	# T88: Zeilenbaender auf mehreren Kernen (ParScatter), 5 Ziehungen = 10 RNG-Schritte je Zelle; Ergebnis bitgleich zur sequentiellen Version
	var res := ParScatter.run(rng, steps, steps, 10, func(r: RandomNumberGenerator, j0: int, j1: int, out: Dictionary) -> void:
		_type_band(r, clump, spacing, is_tree, half, steps, j0, j1, out))
	for out: Dictionary in res:
		for t: Transform3D in out.get("xf", []):
			if is_tree:
				tree_xf.append(t)
			else:
				grass_xf.append(t)

func _type_band(rng: RandomNumberGenerator, clump: FastNoiseLite, spacing: float, is_tree: bool, half: float, steps: int, j0: int, j1: int, out: Dictionary) -> void:
	var xfs: Array[Transform3D] = []
	for j in range(j0, j1):
		for i in steps:
			_type_cell(rng, clump, spacing, is_tree, half, i, j, xfs)
	out["xf"] = xfs

## Eine Rasterzelle: 5 Ziehungen (10 RNG-Schritte), haengt hoechstens eine Instanz an.
func _type_cell(rng: RandomNumberGenerator, clump: FastNoiseLite, spacing: float, is_tree: bool, half: float, i: int, j: int, xfs: Array[Transform3D]) -> void:
	# Zufallszahlen immer in gleicher Reihenfolge ziehen -> deterministisch.
	var x := -half + (i + rng.randf()) * spacing
	var z := -half + (j + rng.randf()) * spacing
	var roll := rng.randf()
	var yaw := rng.randf() * TAU
	var sc := rng.randf_range(0.8, 1.4)
	if _avoided(x, z):
		return
	var h := terrain.plan_height_at(x, z)
	var surface := terrain.water_surface_at(x, z)
	var in_water := false
	if h < surface + SHORE_MARGIN:
		# T303: Mangroven stehen im Flachwasser 0..0,5 m tief (nur auf Inseln mit Mangroven); sonst keine Baeume am/im Wasser
		if not (is_tree and _mangrove_water(h, surface)):
			return
		in_water = true
	var m := 1.0 if in_water else terrain.moisture_at(x, z)
	var cl := clump.get_noise_2d(x, z) * 0.5 + 0.5
	var sl := slope_at(x, z)
	if is_tree:
		if h > TREE_MAX_H or sl > TREE_MAX_SLOPE or m < moist_lim.x:
			return
		# Gruppen: Cluster-Rauschen und Feuchte bestimmen die Dichte.
		if roll > smoothstep(clump_lim.x, clump_lim.y, cl) * smoothstep(moist_lim.x, moist_lim.y, m):
			return
		if species_mode() and _cell_rand(floori(x * 8.0), floori(z * 8.0), 57, terrain.config.world_seed) > TreeSpecies.density(terrain.config.island_type):
			return   # T302: lichter Wald auf Fels- und Vulkaninseln (eigener Zufall, die RNG-Folge bleibt gleich)
		var tsc := sc * size_jitter(x, z, 33)
		var b := aligned_basis(_grad_at(x, z), yaw, Vector3(tsc, tsc * rng_height(roll), tsc), TREE_ALIGN)
		xfs.append(Transform3D(b, Vector3(x, terrain.height_at(x, z) - 0.2, z)))
	else:
		if h > GRASS_MAX_H or sl > GRASS_MAX_SLOPE or m < 0.3:
			return
		if roll > smoothstep(0.3, 0.6, m) * 0.85:
			return
		var b := aligned_basis(_grad_at(x, z), yaw, Vector3(sc, sc, sc), GRASS_ALIGN)
		xfs.append(Transform3D(b, Vector3(x, terrain.height_at(x, z) - 0.05, z)))

## T303: Standort im Flachwasser fuer eine Mangrove (Wassertiefe 0..MANGROVE_DEPTH, Inseltyp mit Mangroven).
func _mangrove_water(h: float, surface: float) -> bool:
	if not species_mode() or not TreeSpecies.has_species(terrain.config.island_type, TreeSpecies.MANGROVE):
		return false
	var depth := surface - h
	return depth >= 0.0 and depth <= TreeSpecies.MANGROVE_DEPTH

func rng_height(roll: float) -> float:
	return 0.9 + 0.3 * fposmod(roll * 13.0, 1.0)

func _make_instance(node_name: String, mesh: Mesh, xforms: Array[Transform3D], vis_end: float, shadow_off := false, tint_salt := -1) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var tinted := variety and tint_salt >= 0
	mm.use_colors = tinted
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for k in xforms.size():
		mm.set_instance_transform(k, xforms[k])
		if tinted:
			mm.set_instance_color(k, instance_tint(xforms[k].origin, tint_salt))
	var inst := MultiMeshInstance3D.new()
	inst.name = node_name
	inst.multimesh = mm
	if vis_end > 0.0:
		inst.set_meta(Graphics.META_VIS, vis_end)
		inst.visibility_range_end = vis_end * Graphics.view_scale()   # T235
	if vis_end > 0.0 or shadow_off:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inst)
	return inst

func _material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.9
	return mat

## T255: runde Formen (Vergleich: `round_shapes = false` liefert die Kegel vor T255).
## T341: Ansicht auf FormStyle.level: lesen = Stufe >= 1 (gerundeter Umriss), setzen = Stufe 2 (true, Stand T255) bzw. 0 (false, Stand vor T255).
static var round_shapes: bool:
	get:
		return FormStyle.of(FormStyle.TREES) >= FormStyle.MID   # T346: je Art siehe _round(kind); Setzen gilt fuer Baeume, Steine und Buesche
	set(v):
		for k in [FormStyle.TREES, FormStyle.ROCKS, FormStyle.BUSHES]:
			FormStyle.put(k, FormStyle.SMOOTH if v else FormStyle.BLOCKS)

## T346: Stufe >= 1 (gerundeter Umriss) fuer eine Art.
static func _round(kind: StringName) -> bool:
	return FormStyle.of(kind) >= FormStyle.MID
const ROUND_SIDES := 10   ## Seiten der gedrehten Profile (vorher 5..8); 12 kostete zu viel Bildzeit
const SMALL_SIDES := 8    ## Busch und Fels (Tausende Instanzen): Bildzeit vor Seitenzahl
const CROWN_NY := 0.1     ## Hoehenanteil der Kronen-Normalen (siehe _lathe)
const CROWN_NY_FOOT := -0.9   ## Normale am Kronenfuss schraeg nach unten (Kegel: Mittel aus Mantel und Bodenkappe)
const CROWN_NY_TIP := 0.3
const PEBBLE_NY := 0.5    ## Kiesel: Hoehenanteil der Normalen gedaempft (wie CROWN_NY), sonst leuchten sie am Hang weiss wie Schnee
const PEBBLE_DIM := 0.8   ## Kiesel-Farbe x Faktor: Helligkeit wie die Kegelfelsen vor T255 (gemessen im Vergleichsrender)
const CROWN_DIM := 1.0    ## Kronenfarbe x Faktor: gleiche Gruen-Helligkeit im Waldblick wie vor T255 (gemessen, siehe TICKETS T255)

## Stamm + zwei Kronenstufen in einem Mesh (Vertex-Farben), ca. 9 m hoch.
func _tree_mesh(variant: int = 0) -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	if _round(FormStyle.TREES):
		# T255: gleiche Hoehen und Radien wie die Kegel, aber Stufen mit gewoelbtem Mantel und leicht haengendem Saum.
		if variant == 1:
			_trunk(d, 0.0, 2.0, 0.35, 0.28, Color(0.34, 0.22, 0.12))
			_crown(d, 1.4, 3.0, 2.8, Color(0.14, 0.34, 0.12), 6)
			_crown(d, 3.0, 3.0, 2.2, Color(0.18, 0.38, 0.14), 6)
			_crown(d, 4.8, 3.2, 1.4, Color(0.22, 0.42, 0.16), 6)
			return _veg_commit(d)
		_trunk(d, 0.0, 2.6, 0.35, 0.28, Color(0.30, 0.20, 0.12))
		_crown(d, 2.0, 4.6, 2.2, Color(0.12, 0.30, 0.13), 8)
		_crown(d, 4.4, 4.6, 1.6, Color(0.15, 0.36, 0.15), 8)
		return _veg_commit(d)
	if variant == 1:
		# Breite, buschigere Fichte: kürzerer Stamm, drei flache Stufen, 7 Seiten.
		_cone(d, 0.0, 2.0, 0.35, 0.28, 6, Color(0.34, 0.22, 0.12), 0.0)
		_cone(d, 1.4, 3.0, 2.8, 0.0, 7, Color(0.14, 0.34, 0.12), 1.0)
		_cone(d, 3.0, 3.0, 2.2, 0.0, 7, Color(0.18, 0.38, 0.14), 1.0)
		_cone(d, 4.8, 3.2, 1.4, 0.0, 7, Color(0.22, 0.42, 0.16), 1.0)
		return _veg_commit(d)
	_cone(d, 0.0, 2.6, 0.35, 0.28, 6, Color(0.30, 0.20, 0.12), 0.0)
	_cone(d, 2.0, 4.6, 2.2, 0.0, 8, Color(0.12, 0.30, 0.13), 1.0)
	_cone(d, 4.4, 4.6, 1.6, 0.0, 8, Color(0.15, 0.36, 0.15), 1.0)
	return _veg_commit(d)

## T354: _blob nimmt c als BODEN der Kugel (nicht als Mitte) - die Krone muss mindestens 0,5 m unter der Stamm-Oberkante beginnen.
## T302/T303: Mesh einer Baumart (TreeSpecies-Index). Fichte/Tanne = die Varianten von vorher, die anderen aus runden Primitiven (T255-Helfer).
## Vertex-Alpha: Stamm und Aeste 0, Laub >= 0,15 (Schneegewicht); der Baum-Shader erkennt daran das Laub (T304).
func _species_mesh(v: int) -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	match v:
		TreeSpecies.FICHTE:
			return _tree_mesh(0)
		TreeSpecies.TANNE:
			return _tree_mesh(1)
		TreeSpecies.EICHE:   # kurzer dicker Stamm, Krone aus drei Kugeln, ca. 9,5 m
			_trunk(d, 0.0, 4.8, 0.45, 0.36, Color(0.33, 0.24, 0.15))
			_stubs(d, 4.4, 0.37, 0.10, Color(0.33, 0.24, 0.15))
			_blob(d, Vector3(0.0, 4.1, 0.0), 2.6, 5.4, Color(0.16, 0.32, 0.12), Color(0.24, 0.42, 0.16))
			_blob(d, Vector3(1.35, 4.3, 0.55), 1.9, 3.0, Color(0.15, 0.31, 0.11), Color(0.22, 0.40, 0.15))
			_blob(d, Vector3(-1.35, 4.3, -0.55), 1.9, 3.0, Color(0.17, 0.33, 0.12), Color(0.24, 0.43, 0.16))
		TreeSpecies.BIRKE:   # weisser Stamm mit dunklen Ringen, schmale ovale Krone, ca. 9 m
			_trunk(d, 0.0, 2.0, 0.22, 0.20, Color(0.86, 0.85, 0.80))
			_trunk(d, 2.0, 0.25, 0.20, 0.20, Color(0.12, 0.12, 0.12))
			_trunk(d, 2.25, 2.2, 0.20, 0.16, Color(0.88, 0.87, 0.82))
			_trunk(d, 4.45, 0.2, 0.16, 0.15, Color(0.12, 0.12, 0.12))
			_trunk(d, 4.65, 1.6, 0.15, 0.10, Color(0.88, 0.87, 0.82))
			_stubs(d, 4.4, 0.17, 0.06, Color(0.80, 0.79, 0.74))
			_blob(d, Vector3(0.0, 3.4, 0.0), 1.6, 5.6, Color(0.22, 0.40, 0.14), Color(0.34, 0.52, 0.20))
		TreeSpecies.BUCHE:   # glatter grauer Stamm, hohe ovale Krone aus drei Kugeln, ca. 12,5 m
			_trunk(d, 0.0, 5.4, 0.38, 0.30, Color(0.46, 0.45, 0.42))
			_stubs(d, 4.9, 0.31, 0.09, Color(0.46, 0.45, 0.42))
			_blob(d, Vector3(0.0, 4.5, 0.0), 2.5, 5.3, Color(0.14, 0.30, 0.11), Color(0.22, 0.40, 0.15))
			_blob(d, Vector3(0.0, 8.0, 0.0), 2.0, 4.4, Color(0.16, 0.33, 0.12), Color(0.25, 0.44, 0.17))
			_blob(d, Vector3(0.9, 6.4, 0.7), 1.6, 3.0, Color(0.15, 0.31, 0.11), Color(0.23, 0.41, 0.15))
		TreeSpecies.KIEFER:   # hoher kahler Stamm, Schirmkrone aus zwei flachen Ellipsoiden, ca. 11,5 m
			_trunk(d, 0.0, 8.4, 0.30, 0.22, Color(0.45, 0.28, 0.16))
			_blob(d, Vector3(0.0, 8.2, 0.0), 2.4, 1.8, Color(0.10, 0.26, 0.12), Color(0.16, 0.34, 0.15))
			_blob(d, Vector3(0.7, 9.5, 0.3), 1.7, 1.6, Color(0.11, 0.28, 0.13), Color(0.18, 0.36, 0.16))
		TreeSpecies.WEIDE:   # Stamm bis in die haengende Krone (Kegel nach unten), ca. 7 m
			_trunk(d, 0.0, 4.8, 0.35, 0.26, Color(0.36, 0.30, 0.22))
			_stubs(d, 4.35, 0.27, 0.08, Color(0.36, 0.30, 0.22))
			_drape(d, 6.8, 3.2, 5.0, Color(0.30, 0.44, 0.18), Color(0.40, 0.54, 0.24))
		TreeSpecies.PALME:   # gebogener Stamm aus 6 Segmenten, 7 Wedel, ca. 8,5 m
			var top := Vector3.ZERO
			for k in 6:
				var nxt := Vector3(0.14 * float(k + 1) * float(k + 1) * 0.12, 1.35 * float(k + 1), 0.0)
				_segment(d, top, nxt, 0.25 - 0.015 * k, Color(0.52, 0.40, 0.26) if k % 2 == 0 else Color(0.46, 0.35, 0.22))
				top = nxt
			for k in 7:
				_frond(d, top, float(k) / 7.0 * TAU, 3.4, Color(0.18, 0.42, 0.14))
			_blob(d, top + Vector3(0.0, -0.35, 0.0), 0.35, 0.5, Color(0.40, 0.30, 0.14), Color(0.48, 0.36, 0.18), 0.0)   # Kokosnuesse (kein Laub)
		TreeSpecies.MANGROVE:   # Stelzwurzeln, runde Krone, ca. 5 m
			for k in 5:
				var a := float(k) / 5.0 * TAU
				_segment(d, Vector3(cos(a) * 1.0, 0.0, sin(a) * 1.0), Vector3(0.0, 1.4, 0.0), 0.07, Color(0.32, 0.26, 0.18))
			_trunk(d, 1.2, 1.8, 0.30, 0.24, Color(0.34, 0.28, 0.20))
			_blob(d, Vector3(0.0, 2.6, 0.0), 2.2, 2.6, Color(0.12, 0.30, 0.12), Color(0.20, 0.40, 0.16))
		TreeSpecies.BAMBUS:   # Horst aus 5 Halmen mit Knoten, 5..8 m
			for k in 5:
				var a := float(k) / 5.0 * TAU + 0.3
				var rr := 0.15 + 0.35 * fposmod(float(k) * 0.618, 1.0)
				var hgt := 5.0 + 3.0 * fposmod(float(k) * 0.381, 1.0)
				var base_p := Vector3(cos(a) * rr, 0.0, sin(a) * rr)
				var lean := Vector3(cos(a) * 0.5, 0.0, sin(a) * 0.5)
				_segment(d, base_p, base_p + lean + Vector3(0.0, hgt, 0.0), 0.06, Color(0.50, 0.58, 0.24))
				if k % 2 == 0:   # Laubbuesche an drei der fuenf Halme (Budget)
					_blob(d, base_p + lean + Vector3(0.0, hgt - 0.6, 0.0), 0.55, 1.4, Color(0.22, 0.44, 0.14), Color(0.32, 0.54, 0.18))
		TreeSpecies.FARN:   # kurzer Stamm, 8 Wedel, 2..3 m
			_trunk(d, 0.0, 1.6, 0.15, 0.12, Color(0.30, 0.22, 0.14))
			for k in 8:
				_frond(d, Vector3(0.0, 1.6, 0.0), float(k) / 8.0 * TAU, 1.6, Color(0.18, 0.40, 0.14))
		TreeSpecies.TOTBAUM:   # Stamm mit drei Aststummeln, dunkelgrau, ca. 6,5 m
			_trunk(d, 0.0, 6.4, 0.30, 0.12, Color(0.30, 0.29, 0.28))
			_segment(d, Vector3(0.0, 3.2, 0.0), Vector3(1.4, 4.6, 0.3), 0.09, Color(0.30, 0.29, 0.28))
			_segment(d, Vector3(0.0, 4.2, 0.0), Vector3(-1.1, 5.4, -0.6), 0.08, Color(0.28, 0.27, 0.26))
			_segment(d, Vector3(0.0, 5.0, 0.0), Vector3(0.4, 6.0, -1.2), 0.06, Color(0.30, 0.29, 0.28))
	return _veg_commit(d)

## Verschiebt die seit `base` angehaengten Eckpunkte um `off`.
static func _shift(d: Dictionary, base: int, off: Vector3) -> void:
	var vs: PackedVector3Array = d["v"]
	for k in range(base, vs.size()):
		vs[k] += off
	d["v"] = vs

## Runde Laubkugel (Ellipsoid) um `c` (Mitte des Bodens); Normalen wie _crown gedaempft (sonst weisslich, siehe T255). snow_a = Schnee-/Laubgewicht oben.
func _blob(d: Dictionary, c: Vector3, r: float, h: float, c0: Color, c1: Color, leaf := 1.0) -> void:
	var base: int = d["v"].size()
	var prof := []
	var cols := []
	var adds := []
	var n := 6   # T302: Budget Baum <= 350 Dreiecke (T255), daher 6 Ringe x SMALL_SIDES je Kugel (ca. 80 Dreiecke)
	for k in n + 1:
		var a := -PI * 0.5 + float(k) / float(n) * PI
		prof.append(Vector2(r * cos(a) if k > 0 and k < n else 0.0, h * 0.5 + h * 0.5 * sin(a)))
		var f := float(k) / float(n)
		var col := c0.darkened(0.2).lerp(c1, f)
		col.a = lerpf(0.15, 1.0, f) * leaf if leaf > 0.0 else 0.0
		cols.append(col)
		adds.append(lerpf(CROWN_NY_FOOT, CROWN_NY_TIP, f))
	_lathe(d, prof, cols, SMALL_SIDES, CROWN_NY, adds)
	_shift(d, base, c - Vector3(0.0, 0.0, 0.0))

## Haengende Krone (Weide): Kuppel oben bei `top`, Saum `drop` m tiefer, Radius r.
func _drape(d: Dictionary, top: float, drop: float, r: float, c0: Color, c1: Color) -> void:
	var prof := [Vector2(0.0, top - drop + 0.6), Vector2(r * 0.85, top - drop), Vector2(r, top - drop * 0.55), Vector2(r * 0.8, top - drop * 0.15), Vector2(r * 0.4, top - 0.1), Vector2(0.0, top)]
	var cols := []
	var adds := []
	for k in prof.size():
		var f := float(k) / float(prof.size() - 1)
		var col := c0.lerp(c1, f)
		col.a = lerpf(0.15, 1.0, f)
		cols.append(col)
		adds.append(lerpf(CROWN_NY_FOOT, CROWN_NY_TIP, f))
	_lathe(d, prof, cols, ROUND_SIDES, CROWN_NY, adds)

## T354: drei Aststummel (0,6 m, Stammfarbe, Alpha 0) knapp unter y0 aus dem Stamm (Radius rt dort). Sie liegen im Laub und sind nur im
## kahlen Winter zu sehen (T304). Vorher lange Aeste, deren Enden frei neben der Krone standen.
func _stubs(d: Dictionary, y0: float, rt: float, r: float, col: Color) -> void:
	for k in 3:
		var a := float(k) / 3.0 * TAU + 0.5
		var out := Vector3(cos(a), 0.0, sin(a))
		var from := out * rt * 0.7 + Vector3(0.0, y0 - 0.15 * k, 0.0)
		_segment(d, from, from + (out + Vector3(0.0, 0.8, 0.0)).normalized() * 0.6, r, col)

## Zylinderstueck von a nach b (Radius r, 6 Seiten, Alpha 0 = kein Laub, kein Schnee).
func _segment(d: Dictionary, a: Vector3, b: Vector3, r: float, col: Color) -> void:
	var axis := b - a
	var up := axis.normalized()
	var side := up.cross(Vector3.FORWARD if absf(up.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	var side2 := up.cross(side)
	col.a = 0.0
	var base: int = d["v"].size()
	var sides := 6
	for k in sides + 1:
		var ang := float(k) / float(sides) * TAU
		var nn := side * cos(ang) + side2 * sin(ang)
		d["v"].append(a + nn * r)
		d["n"].append(nn)
		d["c"].append(col)
		d["v"].append(b + nn * r * 0.8)
		d["n"].append(nn)
		d["c"].append(col)
	for k in sides:
		var i0 := base + k * 2
		d["i"].append_array([i0, i0 + 1, i0 + 2, i0 + 1, i0 + 3, i0 + 2])

## Palm-/Farnwedel: flaches, durchhaengendes Blatt von `top` in Richtung `ang`, Laenge len_m (beidseitig sichtbar).
func _frond(d: Dictionary, top: Vector3, ang: float, len_m: float, col: Color) -> void:
	var dir := Vector3(cos(ang), 0.0, sin(ang))
	var side := Vector3(-dir.z, 0.0, dir.x)
	var pts := [top, top + dir * len_m * 0.35 + Vector3(0, 0.35, 0), top + dir * len_m * 0.7 + Vector3(0, 0.1, 0), top + dir * len_m + Vector3(0, -0.7, 0)]
	var wid := [0.05, len_m * 0.16, len_m * 0.12, 0.02]
	var base: int = d["v"].size()
	for k in pts.size():
		var c := col.lerp(col.lightened(0.25), float(k) / 3.0)
		c.a = lerpf(0.3, 1.0, float(k) / 3.0)
		for sgn in [-1.0, 1.0]:
			d["v"].append(pts[k] + side * wid[k] * sgn)
			d["n"].append(Vector3.UP)
			d["c"].append(c)
	for k in pts.size() - 1:
		var i0 := base + k * 2
		d["i"].append_array([i0, i0 + 2, i0 + 1, i0 + 1, i0 + 2, i0 + 3])   # oben
		d["i"].append_array([i0, i0 + 1, i0 + 2, i0 + 1, i0 + 3, i0 + 2])   # unten

## Felsbrocken: flacher, geschlossener Stumpfkegel in zwei Graustufen.
func _rock_mesh(variant: int = 0) -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array(), "dim": FormStyle.DIM_ROCK, "kind": FormStyle.ROCKS}
	if _round(FormStyle.ROCKS):
		# T255: gerundeter Kiesel (verformte Kugel), gleiche Grundflaeche und Hoehe wie der Kegel; unten 0,15 m im Boden.
		if variant == 1:
			_pebble(d, 0.9, 1.5, Color(0.46, 0.43, 0.40), Color(0.54, 0.51, 0.47), 2)
		else:
			_pebble(d, 0.9, 1.05, Color(0.42, 0.41, 0.40), Color(0.50, 0.49, 0.47), 1)
		return _commit(d)
	if variant == 1:
		# Hoher, schmaler Brocken, wärmeres Grau, 5 Seiten.
		_cone(d, 0.0, 1.1, 0.9, 0.45, 5, Color(0.46, 0.43, 0.40))
		_cone(d, 1.1, 0.4, 0.45, 0.0, 5, Color(0.54, 0.51, 0.47))
		return _commit(d)
	_cone(d, 0.0, 0.7, 0.9, 0.55, 7, Color(0.42, 0.41, 0.40))
	_cone(d, 0.7, 0.35, 0.55, 0.0, 7, Color(0.50, 0.49, 0.47))
	return _commit(d)

## Busch: breiter, niedriger Kegel in dunklem Grün.
func _bush_mesh(variant: int = 0) -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array(), "dim": FormStyle.DIM_BUSH, "kind": FormStyle.BUSHES}
	if _round(FormStyle.BUSHES):
		# T255: Kuppel bzw. Ei statt Kegel, gleiche Hoehe und Breite.
		if variant == 1:
			_dome(d, 0.55, 1.5, 0.75, Color(0.20, 0.34, 0.10), Color(0.30, 0.46, 0.14))
		else:
			_dome(d, 0.72, 1.1, 0.55, Color(0.16, 0.28, 0.08), Color(0.22, 0.38, 0.10))
		return _veg_commit(d)
	if variant == 1:
		# Hoher, spitzer Strauch in hellerem Grün.
		_cone(d, 0.0, 0.7, 0.55, 0.45, 6, Color(0.20, 0.34, 0.10), 1.0)
		_cone(d, 0.7, 0.8, 0.45, 0.0, 6, Color(0.30, 0.46, 0.14), 1.0)
		return _veg_commit(d)
	_cone(d, 0.0, 0.5, 0.7, 0.55, 8, Color(0.16, 0.28, 0.08), 1.0)
	_cone(d, 0.5, 0.6, 0.55, 0.0, 8, Color(0.22, 0.38, 0.10), 1.0)
	return _veg_commit(d)

## T255: Drehkoerper aus einem Profil (Liste Vector2(radius, hoehe), unten nach oben), Normalen aus dem Profil (glatt),
## Farbe und Schneegewicht je Profilpunkt (Listen gleicher Laenge). Radius 0 am Ende schliesst zur Spitze, am Anfang zum Boden.
## `ny_k` daempft den Hoehenanteil der Normalen (1 = echt): die Kegel vor T255 hatten waagrechte Normalen; echte Normalen machen
## die Kronen mittags deutlich heller (Waldblick +45 % Gruen-Helligkeit); Ausgleich ueber CROWN_NY und CROWN_DIM.
## `ny_add` (je Profilpunkt, optional) verschiebt den Hoehenanteil danach: Kronen wie die Kegel unten dunkler (Normale schraeg nach unten).
func _lathe(d: Dictionary, prof: Array, cols: Array, sides: int, ny_k := 1.0, ny_add: Array = []) -> void:
	var m := prof.size()
	var nrm := []
	for k in m:
		var a: Vector2 = prof[maxi(k - 1, 0)]
		var b: Vector2 = prof[mini(k + 1, m - 1)]
		var tg := (b - a).normalized()
		nrm.append(Vector2(tg.y, -tg.x))   # nach aussen (Profil laeuft aufwaerts)
	var base: int = d["v"].size()
	for s in sides + 1:
		var ang := float(s) / float(sides) * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		for k in m:
			var p: Vector2 = prof[k]
			var nn: Vector2 = nrm[k]
			d["v"].append(dir * p.x + Vector3(0, p.y, 0))
			var add: float = ny_add[k] if k < ny_add.size() else 0.0
			d["n"].append((dir * nn.x + Vector3(0, nn.y * ny_k + add, 0)).normalized())
			d["c"].append(cols[k])
	for s in sides:
		for k in m - 1:
			var a0 := base + s * m + k
			var b0 := base + (s + 1) * m + k
			# Wicklung wie _cone: von aussen im Uhrzeigersinn. An Polen (Radius 0) faellt je ein Dreieck weg (sonst entartet).
			if (prof[k] as Vector2).x > 1e-4:
				d["i"].append_array([a0, b0, a0 + 1])
			if (prof[k + 1] as Vector2).x > 1e-4:
				d["i"].append_array([b0, b0 + 1, a0 + 1])

func _trunk(d: Dictionary, y0: float, h: float, r0: float, r1: float, col: Color) -> void:
	var sides := 5 if FormStyle.of(FormStyle.TREES) == FormStyle.MID else 6   # T341
	var dark := col.darkened(0.25)
	dark.a = 0.0
	col.a = 0.0
	_lathe(d, [Vector2(0.0, y0), Vector2(r0, y0), Vector2(r1, y0 + h), Vector2(0.0, y0 + h)], [dark, dark, col, col], sides)

## Kronenstufe: Saum bei y0 + 0,25 m haengt ueber, Unterseite schliesst nach innen, Mantel gewoelbt (Ogive) bis zur Spitze.
func _crown(d: Dictionary, y0: float, h: float, r: float, col: Color, mid_sides := 8) -> void:
	col = Color(col.r * CROWN_DIM, col.g * CROWN_DIM, col.b * CROWN_DIM)
	var dark := col.darkened(0.25)   # Kegel: Fuss 0,25 dunkler, dazu Schatten aus der Fuss-Normalen (schraeg nach unten); hier in der Farbe
	# 7 Profilpunkte (Bildzeit: 9 Punkte und 12 Seiten kosteten im Spielszenen-Test +17 %)
	var prof := [Vector2(0.0, y0 + 0.4), Vector2(r * 0.96, y0 + 0.02), Vector2(r, y0 + 0.14),
		Vector2(r * 0.86, y0 + h * 0.33), Vector2(r * 0.56, y0 + h * 0.64), Vector2(r * 0.2, y0 + h * 0.9), Vector2(0.0, y0 + h)]
	var sides := ROUND_SIDES
	if FormStyle.of(FormStyle.TREES) == FormStyle.MID:   # T341: 5 Profilpunkte, 6 Dreiecke je Seite (flach schattiert), 6..8 Seiten
		prof = [Vector2(0.0, y0 + 0.4), Vector2(r * 0.98, y0 + 0.08), Vector2(r * 0.84, y0 + h * 0.36), Vector2(r * 0.42, y0 + h * 0.72), Vector2(0.0, y0 + h)]
		sides = mid_sides
	var cols := []
	var adds := []
	for k in prof.size():
		var f := clampf(((prof[k] as Vector2).y - y0) / h, 0.0, 1.0)
		var c := dark.lerp(col, f)
		c.a = lerpf(0.15, 1.0, f)   # T48: Schneegewicht wie _cone (Fuss 0,15, Spitze 1)
		cols.append(c)
		adds.append(lerpf(CROWN_NY_FOOT, CROWN_NY_TIP, f))
	_lathe(d, prof, cols, sides, CROWN_NY, adds)

## Kuppel/Ei: Halbellipse Radius r, Hoehe h, Bauch bei `belly` (0..1) der Hoehe; Boden leicht eingezogen.
func _dome(d: Dictionary, r: float, h: float, belly: float, c0: Color, c1: Color) -> void:
	var prof := [Vector2(0.0, 0.0), Vector2(r * 0.8, 0.0)]
	var n := 4   # 1879 Buesche je Welt: wenige Ringe, glatte Normalen tragen die Rundung
	var sides := SMALL_SIDES
	if FormStyle.of(FormStyle.BUSHES) == FormStyle.MID:   # T341: 6 Seiten, 2 Ringe = 36 Dreiecke
		n = 2
		sides = 6
	for k in range(1, n + 1):
		var t := float(k) / float(n)   # 0 Bauch .. 1 Spitze
		var a := t * PI * 0.5
		prof.append(Vector2(r * cos(a) if k < n else 0.0, h * belly * 0.5 + (h - h * belly * 0.5) * sin(a)))
	prof.insert(2, Vector2(r, h * belly * 0.5))
	var cols := []
	for k in prof.size():
		var f := clampf((prof[k] as Vector2).y / h, 0.0, 1.0)
		var c := c0.darkened(0.25).lerp(c1, f)
		c.a = lerpf(0.15, 1.0, f)
		cols.append(c)
	_lathe(d, prof, cols, sides)

## Kiesel: Kugel (8 x 4) mit Radius r, Hoehe h, je Ecke leicht ausgebeult (fester Hash je Variante), unten abgeflacht.
func _pebble(d: Dictionary, r: float, h: float, c0: Color, c1: Color, salt: int) -> void:
	var sides := SMALL_SIDES   # 3306 Felsen je Welt: 8 x 4 = 48 Dreiecke
	var rings := 4
	if FormStyle.of(FormStyle.ROCKS) == FormStyle.MID:   # T341: 7 x 3 = 28 Dreiecke, flach schattiert
		sides = 7
		rings = 3
	var base: int = d["v"].size()
	for s in sides + 1:
		var ang := float(s % sides) / float(sides) * TAU
		for k in rings + 1:
			var phi := float(k) / float(rings) * PI   # 0 unten .. PI oben
			var bump := 1.0 + 0.16 * (_rhash(s % sides, k, salt) - 0.5) if k > 0 and k < rings else 1.0
			var jit := 0.10 * (_rhash(s % sides, k, salt + 7) - 0.5) if k < rings else 0.0   # Pol bleibt ein Punkt (geschlossene Huelle)
			var y := (0.5 - 0.5 * cos(phi)) * h * (1.0 + jit) - 0.15
			y = maxf(y, -0.15)
			var rr := sin(phi) * r * bump
			if k == 1:
				rr = maxf(rr, r * 0.75)   # breiter Fuss, liegt auf
			d["v"].append(Vector3(cos(ang) * rr, y, sin(ang) * rr))
			d["n"].append(Vector3(cos(ang) * sin(phi), -cos(phi) * PEBBLE_NY, sin(ang) * sin(phi)).normalized())
			var pc := c0.lerp(c1, float(k) / float(rings))
			d["c"].append(Color(pc.r * PEBBLE_DIM, pc.g * PEBBLE_DIM, pc.b * PEBBLE_DIM))
	for s in sides:
		for k in rings:
			var a0 := base + s * (rings + 1) + k
			var b0 := base + (s + 1) * (rings + 1) + k
			if k > 0:
				d["i"].append_array([a0, b0, a0 + 1])
			if k < rings - 1:
				d["i"].append_array([b0, b0 + 1, a0 + 1])

static func _rhash(x: int, y: int, salt: int) -> float:
	var hh: int = (x * 73856093) ^ (y * 19349663) ^ (salt * 83492791)
	hh = (hh ^ (hh >> 13)) * 1274126177
	return float((hh ^ (hh >> 16)) & 0xFFFF) / 65535.0

## Grasbüschel: fünf schmale Halm-Dreiecke, jeweils Vorder- und Rückseite mit
## gleicher Aufwärtsnormale (sonst wird die Rückseite schwarz); Backface-Culling bleibt an.
func _grass_mesh() -> ArrayMesh:
	var d := {"v": PackedVector3Array(), "n": PackedVector3Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	var base := Color(0.04, 0.12, 0.02)
	var tip := Color(0.12, 0.30, 0.03)
	for k in 5:
		var a := float(k) / 5.0 * PI
		var dx := cos(a) * 0.14
		var dz := sin(a) * 0.14
		var lean := Vector3(sin(a * 3.0) * 0.10, 0.0, cos(a * 3.0) * 0.10)
		var h := 0.65 + 0.15 * float(k % 3)
		var l := Vector3(-dx, 0, -dz)
		var r := Vector3(dx, 0, dz)
		var t := Vector3(0, h, 0) + lean
		_tri(d, [l, t, r], [Vector3.UP, Vector3.UP, Vector3.UP], [base, tip, base])
		_tri(d, [l, r, t], [Vector3.UP, Vector3.UP, Vector3.UP], [base, base, tip])
	var mesh := _commit(d)
	mesh.surface_set_material(0, grass_material)
	return mesh

## Geschlossener Kegel(stumpf): Mantel, Bodenkappe und (bei r1 > 0) Deckelkappe.
## Wicklung wie Godot sie erwartet (im Uhrzeigersinn von aussen).
func _cone(d: Dictionary, y0: float, h: float, r0: float, r1: float, sides: int, col: Color, snow_w := -1.0) -> void:
	var apex := r1 <= 0.0
	for s in sides:
		var n := (s + 1) % sides
		var a0 := float(s) / float(sides) * TAU
		var a1 := float(n) / float(sides) * TAU
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var bs := d0 * r0 + Vector3(0, y0, 0)
		var bn := d1 * r0 + Vector3(0, y0, 0)
		var ts := d0 * r1 + Vector3(0, y0 + h, 0)
		var tn := d1 * r1 + Vector3(0, y0 + h, 0)
		var dark := col.darkened(0.25)
		# T48: Vertex-Alpha = Schneegewicht (snow_w >= 0: Spitze snow_w, Fuss 0,15 * snow_w; Kronenstufen 1, Stamm 0); Felsen bleiben unberuehrt
		if snow_w >= 0.0:
			col.a = snow_w
			dark.a = 0.15 * snow_w   # Kronenfuss: etwas Gewicht, damit Schnee auch auf dem Absatz unter der naechsten Stufe liegt
		if apex:
			_tri(d, [bs, bn, ts], [d0, d1, (d0 + d1).normalized()], [dark, dark, col])
		else:
			_tri(d, [bs, bn, ts], [d0, d1, d0], [dark, dark, col])
			_tri(d, [bn, tn, ts], [d1, d1, d0], [dark, col, col])
			var top := Vector3(0, y0 + h, 0)
			_tri(d, [top, ts, tn], [Vector3.UP, Vector3.UP, Vector3.UP], [col, col, col])
		var bottom := Vector3(0, y0, 0)
		_tri(d, [bottom, bn, bs], [Vector3.DOWN, Vector3.DOWN, Vector3.DOWN], [dark, dark, dark])

func _tri(d: Dictionary, p: Array, n: Array, c: Array) -> void:
	var b: int = d["v"].size()
	for q in 3:
		d["v"].append(p[q])
		d["n"].append(n[q])
		d["c"].append(c[q])
	d["i"].append_array([b, b + 1, b + 2])

## T48: Baum-/Buschmesh mit Schnee-Shader (Vertex-Alpha = Schneegewicht).
func _veg_commit(d: Dictionary) -> ArrayMesh:
	var mesh := _commit(d)
	mesh.surface_set_material(0, tree_material)
	return mesh

## T85: Normalen an gemeinsamen Eckpunkten mitteln (Smooth-Shading statt flacher Facetten), ohne Polygonzahl zu aendern.
static func _smooth_normals(d: Dictionary) -> void:
	var acc := {}
	var verts: PackedVector3Array = d["v"]
	var norms: PackedVector3Array = d["n"]
	for k in verts.size():
		var key := Vector3i(roundi(verts[k].x * 1000.0), roundi(verts[k].y * 1000.0), roundi(verts[k].z * 1000.0))
		acc[key] = (acc[key] if acc.has(key) else Vector3.ZERO) + norms[k]
	for k in verts.size():
		var key := Vector3i(roundi(verts[k].x * 1000.0), roundi(verts[k].y * 1000.0), roundi(verts[k].z * 1000.0))
		var sum: Vector3 = acc[key]
		norms[k] = sum.normalized() if sum.length() > 1e-3 else Vector3.UP   # gegenlaeufige Flaechen (Summe ~0): nach oben
	d["n"] = norms

func _commit(d: Dictionary) -> ArrayMesh:
	if FormStyle.of(d.get("kind", FormStyle.TREES)) == FormStyle.MID:
		FormStyle.flatten(d, FormStyle.FLAT_NY, float(d.get("dim", FormStyle.DIM_TREE)), FormStyle.SAT_TREE)   # T341: flache Normalen und Flaechenstreuung statt Glaettung
	elif variety:
		_smooth_normals(d)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = d["v"]
	arrays[Mesh.ARRAY_NORMAL] = d["n"]
	arrays[Mesh.ARRAY_COLOR] = d["c"]
	arrays[Mesh.ARRAY_INDEX] = d["i"]
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _material())
	return mesh

# ---------------------------------------------------------------- T93: Kachelmodus (Laden/Entladen nach Spielerposition)
## Statt einer Liste/einem MultiMesh fuer die ganze Karte entsteht die Vegetation kachelweise (TILE_M) um den Spieler: Baeume, Felsen, Buesche,
## Fern-Gras und Blumen je Kachel, erzeugt aus demselben Jitter-Raster (Zellursprung in der Kachel; RNG-Sprung je Zeile): alle Kacheln zusammen
## ergeben exakt die Instanzen des Gesamtaufbaus. Knoten-Handles: (Kachel << 24) | Index; Kachel 0 ist der Gesamtaufbau (Spielstand-/Testkompatibel).
const TILE_M := 400.0
const TILE_MIN_WORLD := 2000.0   ## ab dieser Weltkante baut die Welt automatisch im Kachelmodus (kleinere: Schalter --veg-tiles)
const TILE_SHIFT := 24
const HANDLE_MASK := (1 << 24) - 1
const TREE_MARGIN_CELLS := 3   ## Baeume der Nachbarschaft fuer den Busch-Abstandstest (Busch + Satellit liegen bis ~12 m ausserhalb der Kachel)
signal tile_loaded(tile: Dictionary)
signal tile_unloaded(tile: Dictionary)

var tiled := false
var flowers: Flowers
var load_radius := 800.0     ## Kacheln, deren naechster Punkt naeher liegt, werden geladen (Nebelende 700 m)
var unload_radius := 950.0   ## und erst jenseits davon entladen (Hysterese)
var max_pending := 4
var _by_idx := {}            ## Kachelnummer -> Kachel
var _by_key := {}            ## Vector2i -> Kachel
var _next_idx := 1
var _pending := {}           ## Vector2i -> Task-ID
var _pending_data := {}
var tiles_generated := 0

## Rasterzellen [lo, hi) mit Ursprung -half + i*sp im Intervall [a0, a1).
static func cell_range(a0: float, a1: float, half: float, sp: float, steps: int) -> Vector2i:
	return Vector2i(clampi(ceili((a0 + half) / sp), 0, steps), clampi(ceili((a1 + half) / sp), 0, steps))

func build_tiled(field: HeightField, flowers_node: Flowers = null) -> void:
	terrain = field
	_take_form()
	tiled = true
	flowers = flowers_node
	grass_material = ShaderMaterial.new()
	grass_material.shader = load("res://shaders/grass.gdshader")
	tree_material = ShaderMaterial.new()
	tree_material.shader = load("res://shaders/tree.gdshader")
	grass_near = _make_instance("GrassNear", _grass_mesh(), near_xf, 70.0)

func tile_range() -> Vector4i:
	var half := terrain.config.size_m * 0.5
	return Vector4i(floori(-half / TILE_M), floori(-half / TILE_M), floori((half - 0.001) / TILE_M), floori((half - 0.001) / TILE_M))

func tile_rect(key: Vector2i) -> Rect2:
	return Rect2(key.x * TILE_M, key.y * TILE_M, TILE_M, TILE_M)

func tile_distance(key: Vector2i, p: Vector3) -> float:
	var r := tile_rect(key)
	var dx := maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0)
	var dz := maxf(maxf(r.position.y - p.z, p.z - r.end.y), 0.0)
	return sqrt(dx * dx + dz * dz)

func loaded_tiles() -> Array:
	return _by_key.keys()

func pending_tiles() -> int:
	return _pending.size()

## Reine Erzeugung einer Kachel (kein Zugriff auf Szenenbaum, thread-sicher): {wood, stone, fiber, grass: Transform3D-Listen, flowers_xf, flowers_ci}.
func generate_tile(key: Vector2i) -> Dictionary:
	var seed_v := terrain.config.world_seed
	var half := terrain.config.size_m * 0.5 - 8.0
	var rect := tile_rect(key)
	var x0 := rect.position.x
	var x1 := rect.end.x
	var z0 := rect.position.y
	var z1 := rect.end.y
	var clump := FastNoiseLite.new()
	clump.seed = seed_v + 4242
	clump.frequency = 0.012
	clump.fractal_type = FastNoiseLite.FRACTAL_FBM
	var rng := RandomNumberGenerator.new()
	var base := RandomNumberGenerator.new()
	base.seed = seed_v * 7919 + 17
	var out := {}
	# Baeume (Stream beginnt bei base), Gras (Stream beginnt nach allen Baumzellen)
	var st := int(half * 2.0 / TREE_SPACING)
	var sg := int(half * 2.0 / GRASS_SPACING)
	var grass_base := ParScatter.jump(base.state, st * st * 10)
	out[&"wood"] = _tile_type(rng, base.state, clump, TREE_SPACING, true, half, st, x0, x1, z0, z1)
	out[&"grass"] = _tile_type(rng, grass_base, clump, GRASS_SPACING, false, half, sg, x0, x1, z0, z1)
	# Felsen und Buesche: eigener Strom (Felsen zuerst, Buesche danach)
	var rbase := RandomNumberGenerator.new()
	rbase.seed = seed_v * 104729 + 31
	var sr := int(half * 2.0 / ROCK_SPACING)
	var sb := int(half * 2.0 / BUSH_SPACING)
	var bush_base := ParScatter.jump(rbase.state, sr * sr * 44)
	var rocks: Array[Transform3D] = []
	var rr := cell_range(x0, x1, half, ROCK_SPACING, sr)
	var rq := cell_range(z0, z1, half, ROCK_SPACING, sr)
	for j in range(rq.x, rq.y):
		rng.state = ParScatter.jump(rbase.state, (j * sr + rr.x) * 44)
		for i in range(rr.x, rr.y):
			_rock_cell(rng, half, i, j, rocks)
	out[&"stone"] = rocks
	# Baeume der Nachbarschaft (Rand von TREE_MARGIN_CELLS Zellen) fuer den Abstandstest der Buesche
	var m := TREE_MARGIN_CELLS * TREE_SPACING
	var near_trees := _tile_type(rng, base.state, clump, TREE_SPACING, true, half, st, x0 - m, x1 + m, z0 - m, z1 + m)
	var cells := {}
	for t in near_trees:
		var ck := Vector2i(floori(t.origin.x / GRID_CELL), floori(t.origin.z / GRID_CELL))
		if not cells.has(ck):
			cells[ck] = []
		cells[ck].append(Vector2(t.origin.x, t.origin.z))
	var bushes: Array[Transform3D] = []
	var br := cell_range(x0, x1, half, BUSH_SPACING, sb)
	var bq := cell_range(z0, z1, half, BUSH_SPACING, sb)
	for j in range(bq.x, bq.y):
		rng.state = ParScatter.jump(bush_base, (j * sb + br.x) * 36)
		for i in range(br.x, br.y):
			_bush_cell(rng, half, i, j, bushes, cells)
	out[&"fiber"] = bushes
	if flowers != null:
		var f := flowers.gen_rect(x0, z0, x1, z1)
		out["flowers_xf"] = f["xf"]
		out["flowers_ci"] = f["ci"]
	return out

func _tile_type(rng: RandomNumberGenerator, base_state: int, clump: FastNoiseLite, spacing: float, is_tree: bool, half: float, steps: int, x0: float, x1: float, z0: float, z1: float) -> Array[Transform3D]:
	var xfs: Array[Transform3D] = []
	var r := cell_range(x0, x1, half, spacing, steps)
	var q := cell_range(z0, z1, half, spacing, steps)
	for j in range(q.x, q.y):
		rng.state = ParScatter.jump(base_state, (j * steps + r.x) * 10)
		for i in range(r.x, r.y):
			_type_cell(rng, clump, spacing, is_tree, half, i, j, xfs)
	return xfs

## Haupt-Thread: Kachel aus erzeugten Daten aufbauen (MultiMeshes, Kollisionsraster) und melden.
func _finalize_tile(key: Vector2i, data: Dictionary) -> Dictionary:
	var idx := _next_idx
	_next_idx += 1
	var tile := {"idx": idx, "key": key, "xf": {}, "var": {}, "loc": {}, "nodes": [], "hidden": {}, "radius": PackedFloat32Array(), "gids": PackedInt32Array(), "fl_hidden": {}}
	var tag := "_%d_%d" % [key.x, key.y]
	var tint_salt := {&"wood": 41, &"stone": 43, &"fiber": 47}
	var nodes: Array = []
	for kind in [&"wood", &"stone", &"fiber"]:
		var xf: Array[Transform3D] = data[kind]
		tile["xf"][kind] = xf
		var meshes: Array = _wood_meshes() if kind == &"wood" else {&"stone": [_rock_mesh(0), _rock_mesh(1)], &"fiber": [_bush_mesh(0), _bush_mesh(1)]}[kind]
		var groups: Array = []
		for v in meshes.size():
			groups.append([] as Array[Transform3D])
		var vars := PackedInt32Array()
		var locs := PackedInt32Array()
		for k in xf.size():
			var v := wood_variant(xf[k].origin) if kind == &"wood" else variant_at(xf[k].origin, 21)
			vars.append(v)
			locs.append(groups[v].size())
			groups[v].append(xf[k])
		tile["var"][kind] = vars
		tile["loc"][kind] = locs
		var mm_nodes: Array = []
		for v in meshes.size():
			var inst := _make_instance("%s%s%d" % [String(kind), tag, v], meshes[v], groups[v], 0.0, kind != &"wood", tint_salt[kind])
			if kind == &"wood" and species_mode():
				inst.set_instance_shader_parameter("leaf_kind", int(TreeSpecies.info(v)["leaf"]))   # T304
				inst.visible = (groups[v] as Array).size() > 0   # T302
			mm_nodes.append(inst)
			nodes.append(inst)
		tile["nodes_" + String(kind)] = mm_nodes
	var gxf: Array[Transform3D] = data[&"grass"]
	tile["xf"][&"grass"] = gxf
	var gnode := _make_instance("Grass" + tag, _grass_mesh(), gxf, 0.0, true)
	tile["grass_mmi"] = gnode
	nodes.append(gnode)
	tile["nodes"] = nodes
	# Stammkreise
	var wood: Array[Transform3D] = tile["xf"][&"wood"]
	var rad := PackedFloat32Array()
	rad.resize(wood.size())
	for k in wood.size():
		var o := wood[k].origin
		rad[k] = trunk_radius((tile["var"][&"wood"] as PackedInt32Array)[k]) * wood[k].basis.x.length()
		var ck := Vector2i(floori(o.x / GRID_CELL), floori(o.z / GRID_CELL))
		if not _tree_grid.has(ck):
			_tree_grid[ck] = PackedInt64Array()
		_tree_grid[ck].append((idx << TILE_SHIFT) | k)
	tile["radius"] = rad
	if flowers != null and data.has("flowers_xf"):
		tile["fl_xf"] = data["flowers_xf"]
		tile["fl_ci"] = data["flowers_ci"]
		tile["fl_mmi"] = flowers.make_tile_mmi(data["flowers_xf"], data["flowers_ci"], blocked)
	if not blocked.is_empty():
		_tile_apply_blocked(tile, blocked, Rect2(-1.0e9, -1.0e9, 2.0e9, 2.0e9))
	_by_idx[idx] = tile
	_by_key[key] = tile
	tiles_generated += 1
	tile_loaded.emit(tile)
	return tile

func load_tile(key: Vector2i) -> Dictionary:
	if _by_key.has(key):
		return _by_key[key]
	return _finalize_tile(key, generate_tile(key))

func unload_tile(key: Vector2i) -> void:
	if not _by_key.has(key):
		return
	var tile: Dictionary = _by_key[key]
	tile_unloaded.emit(tile)
	var idx: int = tile["idx"]
	var wood: Array = tile["xf"][&"wood"]
	for k in wood.size():
		var o: Vector3 = wood[k].origin
		var ck := Vector2i(floori(o.x / GRID_CELL), floori(o.z / GRID_CELL))
		if _tree_grid.has(ck):
			var arr: PackedInt64Array = _tree_grid[ck]
			var at := arr.find((idx << TILE_SHIFT) | k)
			if at >= 0:
				arr.remove_at(at)
				if arr.is_empty():
					_tree_grid.erase(ck)
				else:
					_tree_grid[ck] = arr
	for n: Node in tile["nodes"]:
		n.queue_free()
	if tile.has("fl_mmi"):
		(tile["fl_mmi"] as Node).queue_free()
	_by_idx.erase(idx)
	_by_key.erase(key)

## Gewuenschte Kacheln um `center`: fehlende laden (im Hintergrund, hoechstens max_pending gleichzeitig), ferne entladen. sync = Kacheln bis sync_radius sofort.
func update_tiles(center: Vector3, sync := false, sync_radius := INF) -> void:
	if not tiled:
		return
	var rng_t := tile_range()
	var want: Array[Vector2i] = []
	var reach := int(ceil(load_radius / TILE_M)) + 1
	var c := Vector2i(floori(center.x / TILE_M), floori(center.z / TILE_M))
	for tz in range(maxi(c.y - reach, rng_t.y), mini(c.y + reach, rng_t.w) + 1):
		for tx in range(maxi(c.x - reach, rng_t.x), mini(c.x + reach, rng_t.z) + 1):
			var key := Vector2i(tx, tz)
			if tile_distance(key, center) <= load_radius:
				want.append(key)
	want.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return tile_distance(a, center) < tile_distance(b, center))
	for key in want:
		if _by_key.has(key) or _pending.has(key):
			continue
		if sync and tile_distance(key, center) <= sync_radius:
			load_tile(key)
		elif _pending.size() < max_pending:
			_pending[key] = BgJobs.add(func() -> void: _pending_data[key] = generate_tile(key))
	for key: Vector2i in _by_key.keys():
		if tile_distance(key, center) > unload_radius:
			unload_tile(key)

func _poll_tile_tasks() -> void:
	for key: Vector2i in _pending.keys():
		if BgJobs.is_done(_pending[key]):
			BgJobs.wait(_pending[key])
			_pending.erase(key)
			var data: Dictionary = _pending_data.get(key, {})
			_pending_data.erase(key)
			if follow == null or tile_distance(key, follow.global_position) <= unload_radius:
				_finalize_tile(key, data)
			break   # eine Kachel je Bild: kein Ruckeln

func _exit_tree() -> void:
	for key: Vector2i in _pending.keys():
		BgJobs.finish(_pending[key])
	_pending.clear()

func _tile_set_active(kind: StringName, handle: int, active: bool) -> void:
	var tile: Dictionary = _by_idx.get(handle >> TILE_SHIFT, {})
	if tile.is_empty():
		return
	var k := handle & HANDLE_MASK
	var kk: StringName = kind if kind == &"wood" or kind == &"stone" else &"fiber"
	var xf: Array = tile["xf"][kk]
	if kk == &"wood":
		var rad: PackedFloat32Array = tile["radius"]   # T514: "(... as PackedFloat32Array)[k] = " aendert nur eine Kopie, der Stamm blieb als unsichtbares Hindernis
		rad[k] = trunk_radius((tile["var"][&"wood"] as PackedInt32Array)[k]) * (xf[k] as Transform3D).basis.x.length() if active else 0.0
		tile["radius"] = rad
	var t: Transform3D = xf[k]
	if not active:
		t = Transform3D(Basis().scaled(Vector3.ZERO), t.origin)
	var v: int = (tile["var"][kk] as PackedInt32Array)[k]
	(tile["nodes_" + String(kk)][v] as MultiMeshInstance3D).multimesh.set_instance_transform((tile["loc"][kk] as PackedInt32Array)[k], t)

func _tile_wobble(kind: StringName, handle: int, angle: float, dir: Vector2) -> bool:
	var tile: Dictionary = _by_idx.get(handle >> TILE_SHIFT, {})
	if tile.is_empty():
		return false
	var k := handle & HANDLE_MASK
	var kk: StringName = kind if kind == &"wood" or kind == &"stone" else &"fiber"
	var t: Transform3D = (tile["xf"][kk] as Array)[k]
	if angle != 0.0:
		var axis := Vector3(-dir.y, 0.0, dir.x).normalized()
		t.basis = Basis(axis, angle) * t.basis
	var v: int = (tile["var"][kk] as PackedInt32Array)[k]
	(tile["nodes_" + String(kk)][v] as MultiMeshInstance3D).multimesh.set_instance_transform((tile["loc"][kk] as PackedInt32Array)[k], t)
	return true

func _tile_apply_blocked(tile: Dictionary, rects: Array[Rect2], dirty: Rect2) -> void:
	var gx: Array = tile["xf"][&"grass"]
	var mm := (tile["grass_mmi"] as MultiMeshInstance3D).multimesh
	var hidden: Dictionary = tile["hidden"]
	for k in gx.size():
		var o: Vector3 = gx[k].origin
		if not dirty.has_point(Vector2(o.x, o.z)):
			continue
		var hide := Builder.covered(rects, o.x, o.z)
		if hide == hidden.has(k):
			continue
		if hide:
			hidden[k] = true
			mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), o))
		else:
			hidden.erase(k)
			mm.set_instance_transform(k, gx[k])
	if tile.has("fl_mmi"):
		var fx: Array = tile["fl_xf"]
		var fm := (tile["fl_mmi"] as MultiMeshInstance3D).multimesh
		var fh: Dictionary = tile["fl_hidden"]
		for k in fx.size():
			var o: Vector3 = fx[k].origin
			if not dirty.has_point(Vector2(o.x, o.z)):
				continue
			var hide := Builder.covered(rects, o.x, o.z)
			if hide == fh.has(k):
				continue
			if hide:
				fh[k] = true
				fm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ZERO), o))
			else:
				fh.erase(k)
				fm.set_instance_transform(k, fx[k])
