class_name Pois
extends Node3D
## T171: true, sobald der Vermittler (Interact) E vergibt; ohne ihn (eigenstaendig, Unit-Tests) gilt die eigene E-Behandlung wie bisher.
var mediated := false

## Laufzeit der POIs (T33): Ruinen als Meshes, Fundstueck einsammeln (Taste E), Entdecken per Naehe.
## Ein Fundstueck ist kein Material (docs/tech-tree.md): es steht in `funde`, nicht im Inventar. Es wird nur
## eingesammelt; es schaltet in T33 nichts frei.

signal discovered(poi_id: StringName)
signal looted(poi_id: StringName, fund_id: StringName, pos: Vector3)
signal goods_taken(poi_id: StringName, goods: Array, pos: Vector3)   ## T403: Vorraete eines neuen Ortes genommen (die Welt legt sie ins Gepaeck)
signal empty_ruin_near(poi_id: StringName)   ## T136: erstmals nahe an einer Ruine ohne Fundstueck (einmal je Ruine und Sitzung)

const LOOT_REACH := 2.5
const TRINKET_TEXT := {&"camp": "Asche durchsuchen", &"nest": "Nest ansehen", &"rest": "Rastplatz absuchen"}   # T426
const DISCOVER_R := 20.0
const EMPTY_R := 12.0
var _told_empty := {}      ## Ruinen-ID -> true: der Hinweis "hier ist nichts" kam in dieser Sitzung schon (nicht gespeichert)

var ruins: Ruins
var ruin_material: StandardMaterial3D   ## T79: gemeinsames Material aller POI-Meshes (Maserung ein-/ausschaltbar)
var terrain: HeightField
var player: Node3D
var blocked := false
var funde := {}            ## Fundstueck-ID -> true (einmalig, dauerhaft)
var discovered_ids := {}
## T174: Segmentkennung ("i_j") und genommene Fundstellen je Segment ("i_j:ruinen_id" -> true). Im Heimatsegment 0_0 gilt weiter `funde` (Spielstaende,
## Pruefstaende); in jedem anderen Segment zaehlt nur `taken` - ein dort genommenes Fundstueck taucht nie im falschen Archipel als genommen auf.
var segment := "0_0"
var taken := {}
var segs: Segments          ## T198: aktuelles Segment und Abstand (Hinweis ueber die Inselgrenze); null = nur das eigene Segment
var remote: Array = []      ## T198: Fundstellen aller Segmente [{fund, id, pos (lokal in seg), seg}] (Welt, Hintergrund-Thread)
var glider_drops: Array[Vector3] = []   ## T140: liegengebliebene Flugdrachen (landen/Wasser/Absturz), im Spielstand
var glider_yaw := {}   ## T226: Drehung (rad) eines liegenden Drachen, Schluessel = seine Position; fehlt = 0 (Nase nach -Z). Im Spielstand als 4. Wert.

func glider_yaw_of(pos: Vector3) -> float:
	return float(glider_yaw.get(pos, 0.0))

## T226: Eintrag aus dem Spielstand ([x, y, z] oder [x, y, z, yaw]) anhaengen.
func add_glider_entry(g: Variant) -> void:
	if typeof(g) != TYPE_ARRAY or (g as Array).size() < 3:
		return
	var pos := Vector3(float(g[0]), float(g[1]), float(g[2]))
	glider_drops.append(pos)
	if (g as Array).size() >= 4 and float(g[3]) != 0.0:
		glider_yaw[pos] = float(g[3])

func glider_entries() -> Array:
	var gl := []
	for g in glider_drops:
		var e := [snappedf(g.x, 0.01), snappedf(g.y, 0.01), snappedf(g.z, 0.01)]
		if glider_yaw.has(g):
			e.append(snappedf(float(glider_yaw[g]), 0.001))
		gl.append(e)
	return gl
var _relic_nodes := {}     ## Ruinen-ID -> Node3D (nur Ruinen mit Fundstueck)
## T403: Vorraete der neuen Orte (Places). Genommen wird je Spieler lokal: "seg:id" -> true (einmalige Gueter) und "seg:id" -> Spieltag (nachwachsende Gueter).
var objects: WorldObjects   ## T421: Weltobjekt-Register - der Zustand der Orte (got/regrow) lebt dort, nicht mehr in eigenen Listen
var tod: TimeOfDay          ## T403: Spieltag fuer das Nachwachsen (die Welt setzt ihn); null = Tag 0
var dark := 0.0             ## T403: Dunkelheit 0..1 (die Welt setzt sie): Signalstein-Feuer leuchtet erst im Dunkeln
var _goods_nodes := {}      ## Ort-ID -> Node3D (Vorratskorb/Kiste, nur sichtbar solange etwas zu holen ist)
var _fires := {}            ## Ort-ID -> {light: OmniLight3D, flame: MeshInstance3D}
const FIRE_RANGE := 8.0
const FIRE_DARK := 0.25
var _time := 0.0
var _poll := 0.0
const POLL_S := 0.5

func setup(field: HeightField, r: Ruins) -> void:
	terrain = field
	ruins = r
	if objects != null:
		for s: Dictionary in r.places:   # T421: jeder Ort ist ein Objekt im Register (bleibt mit seinem Zustand, wenn das Segment verlassen wird)
			objects.ensure(&"place", segment, s["pos"], {"id": s["id"], "pk": s["kind"]}, str(s["id"]))
	var stone := StandardMaterial3D.new()
	stone.vertex_color_use_as_albedo = true
	stone.roughness = 0.95
	PieceMaterial.apply(stone, PieceMaterial.STONE)   # T79: dieselbe zurueckhaltende Maserung wie die Bauteile (Objekt-Triplanar, Vertexfarben bleiben)
	ruin_material = stone
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.95, 0.78, 0.25)
	gold.emission_enabled = true
	gold.emission = Color(1.0, 0.75, 0.2)
	gold.emission_energy_multiplier = 0.8
	gold.metallic = 0.6
	gold.roughness = 0.35
	_build_trinkets()
	_build_paths()
	for s in ruins.all_sites():
		var mi := MeshInstance3D.new()
		mi.name = str(s["id"])
		mi.mesh = _ready_meshes[str(mi.name)] if _ready_meshes.has(str(mi.name)) else Ruins.build_mesh(s)
		mi.material_override = stone
		mi.position = s["pos"]
		add_child(mi)
		_make_beacon(mi, s)
		if not (s.get("goods", []) as Array).is_empty():
			_make_goods_node(s)
		if s.has("fire"):
			_make_fire(s)
		if s["fund"] == &"":
			continue
		var rm := MeshInstance3D.new()
		rm.name = str(s["id"]) + "_relic"
		if Funde.find(s["fund"]).get("heart", false):   # T159: Bernsteinherz - Herzform aus Kloetzen, bernsteinfarben, leuchtet von innen
			rm.mesh = _heart_mesh()
			var amber := StandardMaterial3D.new()
			amber.albedo_color = Color(0.95, 0.55, 0.08)
			amber.emission_enabled = true
			amber.emission = Color(1.0, 0.5, 0.1)
			amber.emission_energy_multiplier = 1.4
			amber.roughness = 0.2
			rm.material_override = amber
		else:
			var bm := BoxMesh.new()
			bm.size = Vector3(0.32, 0.5, 0.12)
			rm.mesh = bm
			rm.material_override = gold
		rm.position = s["relic"]
		add_child(rm)
		_relic_nodes[s["id"]] = rm

## T557: die Netze des Nachbarsegments schon im Vorbau rechnen (Knotenname -> Netz, ohne Material und ohne Szenenbaum); im Wechselbild kosteten sie 117 ms.
var _ready_meshes := {}
static func prebuild_meshes(t: HeightField, r: Ruins) -> Dictionary:
	var out := {}
	for s in r.all_sites():
		out[str(s["id"])] = Ruins.build_mesh(s)
	var tr := {}
	for s: Dictionary in r.trinkets:
		var k := _tile_of(s["pos"].x, s["pos"].z)
		if not tr.has(k):
			tr[k] = []
		(tr[k] as Array).append(s)
	for k: Vector2i in tr:
		out["Kleinkram_%d_%d" % [k.x, k.y]] = Trinkets.build_mesh(tr[k], t, _tile_origin(k))
	var pt := _path_tiles(r)
	for k: Vector2i in pt:
		out["Pfad_%d_%d" % [k.x, k.y]] = Paths.build_mesh(pt[k], t, _tile_origin(k))
	return out

static func _tile_of(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / Trinkets.CELL), floori(z / Trinkets.CELL))

static func _tile_origin(k: Vector2i) -> Vector3:
	return Vector3((float(k.x) + 0.5) * Trinkets.CELL, 0.0, (float(k.y) + 0.5) * Trinkets.CELL)

## T426: Kleinkram (Welten mit gen.world2): je 200-m-Kachel ein Netz, nur in der Naehe gezeichnet; Stuecke mit Fund stehen im Register (Art place, sparse).
const TRINKET_RANGE := 420.0
var _trinket_goods: Array[Dictionary] = []   ## Stuecke mit Fund (Teilmenge von ruins.trinkets)

func _build_trinkets() -> void:
	_trinket_goods.clear()
	if ruins == null or ruins.trinkets.is_empty():
		return
	var tiles := {}
	for s: Dictionary in ruins.trinkets:
		var k := Vector2i(floori(s["pos"].x / Trinkets.CELL), floori(s["pos"].z / Trinkets.CELL))
		if not tiles.has(k):
			tiles[k] = []
		(tiles[k] as Array).append(s)
		if not (s["goods"] as Array).is_empty():
			_trinket_goods.append(s)
			if objects != null:
				objects.ensure(&"place", segment, s["pos"], {"id": s["id"], "pk": &"trinket"}, str(s["id"]))
	for k: Vector2i in tiles:
		var mi := MeshInstance3D.new()
		mi.name = "Kleinkram_%d_%d" % [k.x, k.y]
		var origin := Vector3((float(k.x) + 0.5) * Trinkets.CELL, 0.0, (float(k.y) + 0.5) * Trinkets.CELL)   # die Sichtweite misst vom Ursprung des Knotens
		mi.position = origin
		mi.mesh = _ready_meshes[str(mi.name)] if _ready_meshes.has(str(mi.name)) else Trinkets.build_mesh(tiles[k], terrain, origin)
		mi.material_override = ruin_material
		mi.visibility_range_end = TRINKET_RANGE
		mi.visibility_range_end_margin = 40.0
		mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
		add_child(mi)

## T426 Etappe 3: Pfade als Baender auf dem Boden, je 200-m-Kachel ein Netz, nur in der Naehe gezeichnet. Kein Koerper (man laeuft auf dem Gelaende).
const PATH_RANGE := 320.0

static func _path_tiles(r: Ruins) -> Dictionary:
	var tiles := {}   # Vector2i -> Array[PackedVector2Array]
	for path: Dictionary in r.paths:
		var pts: PackedVector2Array = path["points"]
		var chunk := PackedVector2Array([pts[0]])
		var k := Vector2i(floori(pts[0].x / Trinkets.CELL), floori(pts[0].y / Trinkets.CELL))
		for i in range(1, pts.size()):
			var kn := Vector2i(floori(pts[i].x / Trinkets.CELL), floori(pts[i].y / Trinkets.CELL))
			chunk.append(pts[i])   # der erste Punkt der naechsten Kachel schliesst die Luecke
			if kn != k or i == pts.size() - 1:
				if not tiles.has(k):
					tiles[k] = []
				(tiles[k] as Array).append(chunk)
				chunk = PackedVector2Array([pts[i]])
				k = kn
	return tiles

func _build_paths() -> void:
	if ruins == null or ruins.paths.is_empty():
		return
	var tiles := _path_tiles(ruins)
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_PER_VERTEX   # billig: das Band liegt flach auf dem Boden und fuellt aus der Naehe viel Bild
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 1.0
	for k: Vector2i in tiles:
		var mi := MeshInstance3D.new()
		mi.name = "Pfad_%d_%d" % [k.x, k.y]
		var origin := Vector3((float(k.x) + 0.5) * Trinkets.CELL, 0.0, (float(k.y) + 0.5) * Trinkets.CELL)
		mi.position = origin
		mi.mesh = _ready_meshes[str(mi.name)] if _ready_meshes.has(str(mi.name)) else Paths.build_mesh(tiles[k], terrain, origin)
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = PATH_RANGE
		mi.visibility_range_end_margin = 40.0
		add_child(mi)

func trinket_available(id: StringName) -> bool:
	return not (objects.get_obj(StringName("place:%s:%s" % [segment, id])).get("state", {}) as Dictionary).get("got", false) if objects != null else true

## Naechstes Kleinkram-Stueck mit Fund in Reichweite nehmen (einmal). Gibt die ID oder &"".
func try_take_trinket(p: Vector3) -> StringName:
	var best: Dictionary = {}
	var best_d := LOOT_REACH * LOOT_REACH
	for s: Dictionary in _trinket_goods:
		var r: Vector3 = s["pos"]
		var dh := Vector2(r.x - p.x, r.z - p.z).length_squared()
		if dh <= best_d and absf(r.y - p.y) <= 3.0 and trinket_available(s["id"]):
			best_d = dh
			best = s
	if best.is_empty():
		return &""
	objects.set_state(StringName("place:%s:%s" % [segment, best["id"]]), {"got": true}, &"client")
	goods_taken.emit(best["id"], best["goods"], best["pos"] + Vector3(0, 0.3, 0))
	return best["id"]

## T426 Etappe 2 (Welten mit gen.world2): Landmarken aus der Ferne. Bewohnte Huetten (Fischer, Einsiedler) und Signalfeuer tragen eine Rauchsaeule,
## der Aussichtsturm einen Mast mit rotem Banner. Kinder des Ortsnetzes: sie verschwinden mit ihm (Segmentwechsel, yield_to). Kein Licht, keine Kollision.
const BEACON_SMOKE: Array[StringName] = [&"fisher", &"hermit", &"signal"]
const BANNER_MAST := 9.0
const BANNER := Vector2(3.6, 2.4)
var weather: Weather:   ## setzt die Welt (Wind und Tageshelligkeit fuer den Rauch)
	set(v):
		weather = v
		for c in find_children("Rauchsaeule", "Node3D", true, false):
			(c as SmokePlume).weather = v

func _make_beacon(node: Node3D, s: Dictionary) -> void:
	if terrain.config.world2 <= 0:
		return
	var kind: StringName = s.get("kind", &"")
	var base: Vector3 = s["pos"]
	var top := base.y
	for w: Dictionary in s.get("walls", []):
		top = maxf(top, (w["c"] as Vector3).y + (w["s"] as Vector3).y * 0.5)
	if kind in BEACON_SMOKE:
		var sp := SmokePlume.beacon()
		sp.weather = weather
		var foot := Vector3(base.x, top, base.z)
		if kind == &"signal":
			foot = s["fire"]
		elif kind == &"hermit":   # Rauchschlot hinten
			foot = Vector3(base.x, top, base.z - 2.3)
		sp.position = foot - base
		node.add_child(sp)
	elif kind == &"tower":
		var mast := _box_node("Mast", Vector3(0.3, BANNER_MAST, 0.3), Color(0.25, 0.16, 0.09))
		mast.position = Vector3(0, top - base.y + BANNER_MAST * 0.5, 0)
		node.add_child(mast)
		for k in 2:   # zwei gekreuzte Tuecher: aus jeder Richtung zu sehen
			var cloth := _box_node("Banner%d" % k, Vector3(BANNER.x, BANNER.y, 0.08), Color(0.85, 0.08, 0.05))
			cloth.position = Vector3(0, top - base.y + BANNER_MAST - BANNER.y * 0.5, 0)
			cloth.rotation.y = float(k) * PI * 0.5
			node.add_child(cloth)

static func _box_node(node_name: String, size: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.9
	mi.material_override = m
	return mi

## T403: Vorratskorb / Kiste an der Fundstelle (kleiner brauner Kasten mit hellem Deckel), verschwindet, solange nichts zu holen ist.
func _make_goods_node(s: Dictionary) -> void:
	var n := MeshInstance3D.new()
	n.name = str(s["id"]) + "_goods"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 0.45, 0.45)
	n.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.36, 0.17)
	m.roughness = 0.9
	n.material_override = m
	n.position = (s["relic"] as Vector3) - Vector3(0, 0.1, 0)
	add_child(n)
	_goods_nodes[s["id"]] = n
	n.visible = not is_looted(s["id"])

## T403: Signalstein-Feuer: Flamme (leuchtend) und Licht mit 8 m Reichweite, beides erst im Dunkeln.
func _make_fire(s: Dictionary) -> void:
	var flame := Node3D.new()   # drei Kloetze uebereinander, nach oben schmaler und heller (Glut, Flamme, Spitze)
	flame.name = str(s["id"]) + "_flame"
	var tiers := [[Vector3(0.9, 0.45, 0.9), 0.22, Color(1.0, 0.38, 0.06)], [Vector3(0.65, 0.6, 0.65), 0.65, Color(1.0, 0.55, 0.12)], [Vector3(0.32, 0.55, 0.32), 1.18, Color(1.0, 0.85, 0.3)]]
	for t: Array in tiers:
		var mi := MeshInstance3D.new()
		var fm := BoxMesh.new()
		fm.size = t[0]
		mi.mesh = fm
		var m := StandardMaterial3D.new()
		m.albedo_color = t[2]
		m.emission_enabled = true
		m.emission = t[2]
		m.emission_energy_multiplier = 3.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mi.material_override = m
		mi.position = Vector3(0, float(t[1]), 0)
		flame.add_child(mi)
	flame.position = (s["fire"] as Vector3)
	add_child(flame)
	var light := OmniLight3D.new()
	light.name = str(s["id"]) + "_light"
	light.omni_range = FIRE_RANGE
	light.light_color = Color(1.0, 0.62, 0.28)
	light.light_energy = 2.4
	light.position = (s["fire"] as Vector3) + Vector3(0, 0.9, 0)
	add_child(light)
	_fires[s["id"]] = {"light": light, "flame": flame}
	flame.visible = false
	light.visible = false

## T159: Herz aus Kloetzen (zwei Boegen oben, Spitze unten), etwa 0,6 m breit.
static func _heart_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	var w := Color.WHITE
	for sx in [-0.14, 0.14]:
		Ruins._add_box(v, n, c, ix, Vector3(sx, 0.12, 0), Vector3(0.26, 0.22, 0.16), w)
	Ruins._add_box(v, n, c, ix, Vector3(0, -0.02, 0), Vector3(0.5, 0.14, 0.16), w)
	Ruins._add_box(v, n, c, ix, Vector3(0, -0.13, 0), Vector3(0.34, 0.1, 0.15), w)
	Ruins._add_box(v, n, c, ix, Vector3(0, -0.22, 0), Vector3(0.16, 0.1, 0.14), w)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	arr[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func _process(delta: float) -> void:
	_time += delta
	if not _fires.is_empty():
		var lit := dark >= FIRE_DARK
		for id in _fires:
			var e: Dictionary = _fires[id]
			(e["light"] as OmniLight3D).visible = lit
			(e["flame"] as Node3D).visible = lit
			if lit:
				(e["light"] as OmniLight3D).light_energy = 2.4 + sin(_time * 9.0 + float(hash(id) % 7)) * 0.35
				(e["flame"] as Node3D).scale = Vector3(1.0, 1.0 + sin(_time * 11.0 + float(hash(id) % 5)) * 0.12, 1.0)
	for id in _relic_nodes:
		var n: MeshInstance3D = _relic_nodes[id]
		if n.visible:
			n.rotation.y = _time * 1.2
			n.position.y = _site(id)["relic"].y + sin(_time * 1.6) * 0.06
	if player != null:
		_poll += delta
		if _poll >= POLL_S:
			_poll = 0.0
			poll_discovery(player.global_position)
			poll_empty(player.global_position)
			_refresh_goods()

func _site(id: StringName) -> Dictionary:
	for s in ruins.all_sites():
		if s["id"] == id:
			return s
	return {}

func is_looted(ruin_id: StringName) -> bool:
	var f: StringName = _site(ruin_id).get("fund", &"")
	return f == &"" or taken.has(taken_key(ruin_id)) or funde.has(f)   # T198: jedes Fundstueck liegt einmal pro Welt - Besitz gilt in jedem Segment

## T174: Schluessel einer Fundstelle im aktuellen Segment.
func taken_key(ruin_id: StringName) -> String:
	return "%s:%s" % [segment, ruin_id]

## T174: Ruinen-Meshes und Fundstuecke des alten Segments abbauen (Segmentwechsel). `funde` (Besitz) und `taken` bleiben.
func clear_world() -> void:
	for c in get_children():
		remove_child(c)
		c.free()
	_relic_nodes.clear()
	_goods_nodes.clear()
	_fires.clear()
	_told_empty.clear()
	discovered_ids.clear()
	glider_drops.clear()
	glider_yaw.clear()
	ruins = null

## T174: Ruinen des neuen Segments aufbauen; schon genommene Fundstuecke (Schluessel mit Segmentkennung) bleiben weg.
func load_world(field: HeightField, r: Ruins, seg: String, discovered: Array, gliders: Array, meshes := {}) -> void:   # meshes: prebuild_meshes (T557)
	segment = seg
	_ready_meshes = meshes
	setup(field, r)
	_ready_meshes = {}
	for id in discovered:
		if not _site(StringName(id)).is_empty():
			discovered_ids[StringName(id)] = true
	for g in gliders:
		add_glider_entry(g)
	for s in ruins.all_sites():
		if s["fund"] != &"" and is_looted(s["id"]) and _relic_nodes.has(s["id"]):
			(_relic_nodes[s["id"]] as Node3D).visible = false

## T363: Zusatzpunkte, auf deren Grundflaeche Module stehen, abbauen (Mesh und Eintrag).
func yield_to(pieces: Array) -> void:
	if ruins == null:
		return
	for id in ruins.drop_extras_under(pieces):
		if objects != null:
			objects.remove(StringName("place:%s:%s" % [segment, id]))   # T421: der Ort weicht den Modulen, sein Objekt auch
		discovered_ids.erase(id)
		var n := get_node_or_null(NodePath(str(id)))
		if n != null:
			remove_child(n)
			n.free()
		for extra: Variant in [_goods_nodes.get(id), (_fires[id]["light"] if _fires.has(id) else null), (_fires[id]["flame"] if _fires.has(id) else null)]:   # T403
			if extra != null and is_instance_valid(extra):
				remove_child(extra as Node)
				(extra as Node).free()
		_goods_nodes.erase(id)
		_fires.erase(id)

## Meldet jede Ruine einmal, wenn p (XZ) innerhalb DISCOVER_R ihrer Mitte liegt.
func poll_discovery(p: Vector3) -> Array[StringName]:
	var out: Array[StringName] = []
	for s in ruins.all_sites():
		var id: StringName = s["id"]
		if discovered_ids.has(id):
			continue
		if Vector2(s["pos"].x, s["pos"].z).distance_to(Vector2(p.x, p.z)) <= DISCOVER_R:
			discovered_ids[id] = true
			out.append(id)
			discovered.emit(id)
	return out

## T136: Ruinen OHNE Fundstueck (Kulisse) innerhalb EMPTY_R: melden, jede nur einmal je Sitzung. Gibt die neu gemeldeten IDs.
func poll_empty(p: Vector3) -> Array[StringName]:
	var out: Array[StringName] = []
	for s in ruins.all_sites():
		var id: StringName = s["id"]
		if s["fund"] != &"" or _told_empty.has(id) or not (s.get("goods", []) as Array).is_empty():   # T403: Orte mit Vorraeten sind nicht leer
			continue
		if Vector2(s["pos"].x, s["pos"].z).distance_to(Vector2(p.x, p.z)) <= EMPTY_R:
			_told_empty[id] = true
			out.append(id)
			empty_ruin_near.emit(id)
	return out

## Nimmt das naechste Fundstueck in Reichweite mit (einmal). Gibt die Ruinen-ID oder &"".
func try_loot(p: Vector3) -> StringName:
	var best: StringName = &""
	var best_d := LOOT_REACH * LOOT_REACH
	for s in ruins.all_sites():
		if is_looted(s["id"]):
			continue
		var dh := Vector2(s["relic"].x - p.x, s["relic"].z - p.z).length_squared()
		if dh <= best_d and absf(s["relic"].y - p.y) <= 3.0:
			best_d = dh
			best = s["id"]
	if best == &"":
		return try_take_goods(p)   # T403
	var site := _site(best)
	_take(site["fund"], best)
	looted.emit(best, site["fund"], site["relic"])
	return best

# ---------------------------------------------------------------- T403: Vorraete der neuen Orte

func now_days() -> float:
	return float(tod.day) + tod.hour / 24.0 if tod != null else 0.0

## Was am Ort `id` jetzt zu holen ist: einmalige Gueter, solange nie genommen; nachwachsende (`regrow` Tage), wenn nie genommen oder die Frist um ist.
func goods_available(id: StringName) -> Array:
	var out := []
	var site := _site(id)
	var st: Dictionary = _pstate(id)
	for g: Dictionary in site.get("goods", []):
		if g.has("regrow"):
			if float(st.get("regrow", -1.0)) < 0.0 or now_days() - float(st["regrow"]) >= float(g["regrow"]):
				out.append(g)
		elif not st.get("got", false):
			out.append(g)
	return out

func _oid(id: StringName) -> StringName:
	return StringName("place:%s:%s" % [segment, id])

## Zustand des Ortes im Register ({} = kein Objekt)
func _pstate(id: StringName) -> Dictionary:
	return objects.get_obj(_oid(id)).get("state", {}) if objects != null else {}

## Nimmt die Vorraete des naechsten Ortes in Reichweite (Quader der Fundstelle, LOOT_REACH). Gibt die Orts-ID oder &"".
func try_take_goods(p: Vector3) -> StringName:
	if ruins == null:
		return &""
	var best: StringName = &""
	var best_d := LOOT_REACH * LOOT_REACH
	for s in ruins.places:
		var r: Vector3 = s["relic"]
		var dh := Vector2(r.x - p.x, r.z - p.z).length_squared()
		if dh <= best_d and absf(r.y - p.y) <= 3.0 and not goods_available(s["id"]).is_empty():
			best_d = dh
			best = s["id"]
	if best == &"":
		return &""
	var got := goods_available(best)
	for g: Dictionary in got:
		if g.has("regrow"):
			objects.set_state(_oid(best), {"regrow": now_days()}, &"client")
		else:
			objects.set_state(_oid(best), {"got": true}, &"client")
	_refresh_goods()
	goods_taken.emit(best, got, _site(best)["relic"])
	return best

## Vorratskorb nur zeigen, solange etwas zu holen ist (auch nach dem Nachwachsen wieder).
func _refresh_goods() -> void:
	for id in _goods_nodes:
		(_goods_nodes[id] as Node3D).visible = not goods_available(id).is_empty()

## Nur noch eine Sicht aufs Register (Pruefungen): {"got": ["seg:id", ...], "regrow": {"seg:id": Tag}}
func places_state() -> Dictionary:
	var got := []
	var rg := {}
	for e in objects.to_save_kind(&"place"):
		var key: String = str(e["id"]).trim_prefix("place:")
		if e["state"].get("got", false):
			got.append(key)
		if float(e["state"].get("regrow", -1.0)) >= 0.0:
			rg[key] = snappedf(float(e["state"]["regrow"]), 0.001)
	got.sort()
	return {"got": got, "regrow": rg}

## Alte Spielstaende (vor T421, Schluessel "orte"): in das Register uebernehmen.
func restore_places(d: Dictionary) -> void:
	var legacy := []
	for k in d.get("got", []):
		legacy.append({"id": "place:%s" % str(k), "kind": "place", "seg": str(k).get_slice(":", 0), "pos": [0, 0, 0], "state": {"got": true}, "owner": "client"})
	var rg: Dictionary = d.get("regrow", {})
	for k in rg:
		legacy.append({"id": "place:%s" % str(k), "kind": "place", "seg": str(k).get_slice(":", 0), "pos": [0, 0, 0], "state": {"regrow": float(rg[k])}, "owner": "client"})
	objects.from_save(legacy)
	_refresh_goods()

func _take(fund: StringName, ruin_id: StringName) -> void:
	funde[fund] = true
	taken[taken_key(ruin_id)] = true   # T174
	if _relic_nodes.has(ruin_id):
		(_relic_nodes[ruin_id] as Node3D).visible = false

func _unhandled_input(event: InputEvent) -> void:
	if not mediated and player != null and not blocked and event is InputEventKey and event.pressed and not event.echo and event.physical_keycode == KEY_E:
		try_loot(player.global_position)

## T171: Angebote fuer den Vermittler: Fundstueck auf dem Sockel in Reichweite.
func offers() -> Array:
	var out := []
	if player == null:
		return out
	for s in ruins.all_sites():
		if is_looted(s["id"]) or s.get("fund", &"") == &"":
			continue
		var r: Vector3 = s["relic"]
		if absf(r.y - player.global_position.y) > 3.0:
			continue
		out.append({"text": "Fundstueck nehmen", "key": &"e", "pos": r, "reach": LOOT_REACH, "target": "relic" + str(s["id"]), "act": func(): try_loot(Vector3(r.x, player.global_position.y, r.z))})
	for s in ruins.places:   # T403: Vorraete der neuen Orte
		if goods_available(s["id"]).is_empty():
			continue
		var r: Vector3 = s["relic"]
		if absf(r.y - player.global_position.y) > 3.0:
			continue
		out.append({"text": "Vorraete nehmen", "key": &"e", "pos": r, "reach": LOOT_REACH, "target": "goods" + str(s["id"]), "act": func(): try_take_goods(Vector3(r.x, player.global_position.y, r.z))})
	for s: Dictionary in _trinket_goods:   # T426: Kleinkram mit Fund
		var r: Vector3 = s["pos"]
		if absf(r.y - player.global_position.y) > 3.0 or not trinket_available(s["id"]):
			continue
		out.append({"text": TRINKET_TEXT[s["kind"]], "key": &"e", "pos": r + Vector3(0, 0.3, 0), "reach": LOOT_REACH, "target": "trinket" + str(s["id"]), "act": func(): try_take_trinket(Vector3(r.x, player.global_position.y, r.z))})
	return out

## Naechste unentdeckte Ruine MIT noch nicht eingesammeltem Fundstueck: {id, dist, dir (Text), pos} oder leer. Norden = -Z, Osten = +X.
## T136: Ruinen ohne Fundstueck (Kulisse) und schon geleerte werden uebersprungen (`is_looted`), sonst schickt der Hinweis zur falschen Ruine.
func hint_from(p: Vector3) -> Dictionary:
	var best := {}
	var best_d := 1e18
	for s in ruins.all_sites():
		if discovered_ids.has(s["id"]) or is_looted(s["id"]):
			continue
		var d := Vector2(s["pos"].x - p.x, s["pos"].z - p.z)
		if d.length() < best_d:
			best_d = d.length()
			best = {"id": s["id"], "dist": d.length(), "dir": compass(d), "pos": s["pos"]}
	if segs != null:   # T198: noch nicht gefundene Fundstuecke in anderen Archipelen (Lage in lokale Koordinaten dieses Segments umgerechnet)
		for e: Dictionary in remote:
			if str(e["seg"]) == segment or funde.has(e["fund"]):
				continue
			var off := Vector2(Segments._ij_of(str(e["seg"])) - segs.cur) * segs.spacing
			var q: Vector3 = e["pos"] + Vector3(off.x, 0.0, off.y)
			var d := Vector2(q.x - p.x, q.z - p.z)
			if d.length() < best_d:
				best_d = d.length()
				best = {"id": e["id"], "dist": d.length(), "dir": compass(d), "pos": q, "seg": e["seg"]}
	return best

## Himmelsrichtung eines XZ-Vektors (Norden = -Z, Osten = +X).
static func compass(d: Vector2) -> String:
	var names := ["Norden", "Nordosten", "Osten", "Suedosten", "Sueden", "Suedwesten", "Westen", "Nordwesten"]
	var a := atan2(d.x, -d.y)  # 0 = Norden, wachsend nach Osten
	var k := int(roundf(fposmod(a, TAU) / (TAU / 8.0))) % 8
	return names[k]

# ---------------------------------------------------------------- Spielstand

func funde_ids() -> Array:
	var l := []
	for id in funde:
		l.append(str(id))
	l.sort()
	return l

func to_dict() -> Dictionary:
	var d := []
	for id in discovered_ids:
		d.append(str(id))
	d.sort()
	return {"discovered": d, "gliders": glider_entries()}

## Unbekannte IDs (andere Welt, andere Fundstueck-Liste) werden ignoriert.
func restore(d: Dictionary, funde_list: Array) -> void:
	discovered_ids.clear()
	glider_drops.clear()
	glider_yaw.clear()
	for g in d.get("gliders", []):
		add_glider_entry(g)
	funde.clear()
	for n in _relic_nodes:
		(_relic_nodes[n] as Node3D).visible = true
	for id in d.get("discovered", []):
		var key := StringName(id)
		if not _site(key).is_empty():
			discovered_ids[key] = true
	for id in funde_list:
		var f := StringName(id)
		if Funde.find(f).is_empty():
			continue
		funde[f] = true
		if segment != "0_0":
			continue   # T174: Besitz markiert Fundstellen nur im Heimatsegment (fremde Segmente: Pois.taken aus dem Spielstand)
		for s in ruins.all_sites():
			if s["fund"] == f:
				_take(f, s["id"])
