extends Node3D

## Setzt die Welt zusammen: Höhenfeld, Wasser, Licht, Kamera.
## Startet mit `godot --path .` — mit `-- --render <ordner>` rendert sie
## stattdessen feste Kameraposen als PNG und beendet sich.

@export var config: WorldConfig

var terrain: HeightField
var camera: Camera3D
var sun: DirectionalLight3D
var water: MeshInstance3D
var lakes_node: Node3D
var player: PlayerController
var env: Environment
var sky_mat: ProceduralSkyMaterial
var time_of_day: TimeOfDay
var moon: DirectionalLight3D
var vegetation: Vegetation
var inventory := Inventory.new()
var gathering: Gathering
var hud_label: Label
var builder: Builder

## T24: Nebel- und Sonnenparameter (Meter, Grad). 0,0011/m: bei 500 m ~42 %, bei 1 km ~67 % Dunst.
const FOG_DENSITY := 0.0011
const FOG_AERIAL := 0.35
const FOG_SUN_SCATTER := 0.25
const FOG_SKY_AFFECT := 0.35
## Scheinbare Sonnengröße (Grad Winkeldurchmesser des Lichts) und Hof (sky_mat.sun_angle_max).
const SUN_DISC_DEG := 2.0
const SUN_GLOW_DEG := 25.0
const SUN_CURVE := 0.04

func _ready() -> void:
	if config == null:
		config = WorldConfig.new()

	terrain = HeightField.new()
	terrain.name = "HeightField"
	add_child(terrain)
	terrain.generate(config)

	_build_water()
	_build_lakes()
	vegetation = Vegetation.new()
	vegetation.name = "Vegetation"
	add_child(vegetation)
	vegetation.build(terrain)
	_build_environment()
	_build_sun()
	_build_camera()
	_build_moon()
	_build_time_of_day()

	var args := OS.get_cmdline_user_args()
	var at := args.find("--render")
	if at < 0:
		_spawn_player()
	else:
		var out := "res://renders"
		if args.size() > at + 1:
			out = args[at + 1]
		var only := args.find("--only")
		if only >= 0 and args.size() > only + 1:
			await _render_only(out, args[only + 1])
		else:
			await _render_all(out)

## Normalmodus: Spieler auf Land nahe der Kartenmitte, eigene Kamera aktiv.
func _spawn_player() -> void:
	var best := Vector2.ZERO
	var best_d := 1e18
	var n := config.resolution
	for j in range(4, n - 4, 2):
		for i in range(4, n - 4, 2):
			var h := terrain.heights[j * n + i]
			if h < terrain.water_level + 4.0 or h > terrain.water_level + 60.0:
				continue
			var p := Vector2((i - n * 0.5) * terrain.cell, (j - n * 0.5) * terrain.cell)
			if p.length_squared() < best_d:
				best_d = p.length_squared()
				best = p
	player = PlayerController.new()
	player.name = "Player"
	add_child(player)
	player.setup(terrain, vegetation)
	player.swim_eye_above_water = clampf(config.swim_eye_above_water, 0.02, 0.12)
	player.place_at(best.x, best.y)
	vegetation.follow = player
	gathering = Gathering.new()
	gathering.name = "Gathering"
	add_child(gathering)
	gathering.setup(vegetation, inventory)
	gathering.player = player
	builder = Builder.new()
	builder.name = "Builder"
	add_child(builder)
	builder.setup(terrain, inventory, player.camera)
	player.builder = builder
	_build_hud()
	player.camera.current = true

## HUD oben links: Inventar als Text.
func _build_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "Hud"
	add_child(layer)
	hud_label = Label.new()
	hud_label.position = Vector2(16, 12)
	hud_label.add_theme_font_size_override("font_size", 20)
	hud_label.add_theme_color_override("font_outline_color", Color.BLACK)
	hud_label.add_theme_constant_override("outline_size", 6)
	layer.add_child(hud_label)

func _process(_delta: float) -> void:
	if hud_label != null:
		hud_label.text = inventory.hud_text() + "\n[E] ernten   " + builder.hud_text()

func _build_water() -> void:
	var plane := PlaneMesh.new()
	plane.size = Vector2(config.size_m * 14.0, config.size_m * 14.0)  # T24: bis zum Dunsthorizont, keine sichtbare Kante
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.28, 0.38, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic = 0.1
	water = MeshInstance3D.new()
	water.name = "Water"
	water.mesh = plane
	water.material_override = mat
	water.position = Vector3(0, terrain.water_level, 0)
	add_child(water)

## Je See eine eigene Fläche auf dessen Überlaufhöhe: ein Quad pro Seezelle.
func _build_lakes() -> void:
	lakes_node = Node3D.new()
	lakes_node.name = "Lakes"
	add_child(lakes_node)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.10, 0.30, 0.36, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.roughness = 0.08
	mat.metallic = 0.1
	var n := config.resolution
	var half := terrain.cell * 0.5
	var k := 0
	for lake in terrain.lake_map.lakes:
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var idxs := PackedInt32Array()
		var y: float = lake["level"]
		for c: int in lake["cells"]:
			var x := ((c % n) - n * 0.5) * terrain.cell
			var z := ((c / n) - n * 0.5) * terrain.cell
			var b := verts.size()
			verts.append_array([Vector3(x - half, y, z - half), Vector3(x + half, y, z - half),
				Vector3(x - half, y, z + half), Vector3(x + half, y, z + half)])
			for q in 4:
				norms.append(Vector3.UP)
			idxs.append_array([b, b + 1, b + 2, b + 1, b + 3, b + 2])
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_NORMAL] = norms
		arrays[Mesh.ARRAY_INDEX] = idxs
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.name = "Lake%d" % k
		mi.mesh = mesh
		mi.material_override = mat
		lakes_node.add_child(mi)
		k += 1

func _build_environment() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.25, 0.45, 0.75)
	sky_mat.sky_horizon_color = Color(0.70, 0.78, 0.86)
	sky_mat.ground_horizon_color = Color(0.62, 0.66, 0.70)
	sky_mat.sun_angle_max = SUN_GLOW_DEG
	sky_mat.sun_curve = SUN_CURVE
	var sky := Sky.new()
	sky.sky_material = sky_mat

	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	# T24: Distanzdunst. Exponentialer Nebel (Dichte je Meter), Himmelsfarbe am Horizont mischt
	# sich mit ein (aerial perspective), Sonnenseite hellt auf (sun scatter).
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_light_color = Color(0.70, 0.76, 0.84)
	env.fog_density = FOG_DENSITY
	env.fog_aerial_perspective = FOG_AERIAL
	env.fog_sun_scatter = FOG_SUN_SCATTER
	env.fog_sky_affect = FOG_SKY_AFFECT
	env.ssao_enabled = true

	var node := WorldEnvironment.new()
	node.name = "Environment"
	node.environment = env
	add_child(node)

func _build_sun() -> void:
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.rotation_degrees = Vector3(-32, -125, 0)
	sun.light_energy = 1.2
	sun.light_color = Color(1.0, 0.96, 0.88)
	sun.shadow_enabled = true
	sun.light_angular_distance = SUN_DISC_DEG
	add_child(sun)

func _build_moon() -> void:
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_energy = 0.0
	moon.light_color = Color(0.55, 0.68, 1.0)
	add_child(moon)

func _build_time_of_day() -> void:
	time_of_day = TimeOfDay.new()
	time_of_day.name = "TimeOfDay"
	add_child(time_of_day)
	time_of_day.setup(sun, env, sky_mat, moon)

func _build_camera() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 58.0
	camera.far = 8000.0
	add_child(camera)
	camera.position = _overview_position()
	camera.look_at(Vector3(0, 40, 0))
	camera.current = true

func _overview_position() -> Vector3:
	var s := config.size_m
	return Vector3(0.39 * s, 0.24 * s, 0.43 * s)

## Sucht eine flache Stelle knapp über dem Wasser — für eine Küstenansicht.
func _coast_point() -> Vector3:
	var n := config.resolution
	var best := Vector3.ZERO
	var best_score := 1e9
	for j in range(4, n - 4, 3):
		for i in range(4, n - 4, 3):
			var h := terrain.heights[j * n + i]
			if h < terrain.water_level + 2.0 or h > terrain.water_level + 14.0:
				continue
			var x := (i - n * 0.5) * terrain.cell
			var z := (j - n * 0.5) * terrain.cell
			var slope := absf(terrain.heights[j * n + i + 1] - terrain.heights[j * n + i - 1])
			var score := slope + absf(h - (terrain.water_level + 6.0)) * 0.1
			if score < best_score:
				best_score = score
				best = Vector3(x, h, z)
	return best

## Echte Seezelle nahe dem Schwerpunkt (Schwerpunkt kann bei Ringseen an Land liegen).
func _lake_anchor(lake: Dictionary) -> Vector3:
	var n := config.resolution
	var sum := Vector2.ZERO
	for c: int in lake["cells"]:
		sum += Vector2((c % n) - n * 0.5, (c / n) - n * 0.5)
	sum /= float(lake["cells"].size())
	var best := Vector2.ZERO
	var best_d := 1e18
	for c: int in lake["cells"]:
		var p := Vector2((c % n) - n * 0.5, (c / n) - n * 0.5)
		var d := p.distance_squared_to(sum)
		if d < best_d:
			best_d = d
			best = p
	return Vector3(best.x * terrain.cell, lake["level"], best.y * terrain.cell)

## Größter See (>2000 m²) mit freier Kamerasicht: [Ziel, Kamera].
func _lake_shot() -> Array:
	var order: Array = terrain.lake_map.lakes.duplicate()
	order.sort_custom(func(a, b): return a["area"] > b["area"])
	for lake in order:
		if lake["area"] < 2000.0:
			break
		var anchor := _lake_anchor(lake)
		var cam := _lake_camera(anchor)
		if cam.y < anchor.y + 250.0:
			return [anchor, cam]
	var fallback := _lake_anchor(order[0])
	return [fallback, fallback + Vector3(0, 300, 1)]

## Kamera über dem See: probiert Richtung/Abstand/Höhe durch und nimmt die
## erste Pose mit freier Sichtlinie zum Seezentrum (Gelände immer darunter).
func _lake_camera(lake: Vector3) -> Vector3:
	for dist in [90.0, 140.0, 200.0]:
		for up in [45.0, 80.0, 120.0]:
			for a in 16:
				var ang := float(a) / 16.0 * TAU
				var p := lake + Vector3(cos(ang) * dist, up, sin(ang) * dist)
				if p.y < terrain.height_at(p.x, p.z) + 15.0:
					continue
				var clear := true
				for k in range(1, 20):
					var q := p.lerp(lake + Vector3(0, 2, 0), float(k) / 20.0)
					if q.y < terrain.height_at(q.x, q.z) + 3.0:
						clear = false
						break
				if clear:
					return p
	return lake + Vector3(0, 300, 1)

## Baumgruppe mit den meisten Nachbarn im Umkreis: [Ziel, Kamera].
func _forest_shot() -> Array:
	var xf := vegetation.tree_xf
	if xf.is_empty():
		return [Vector3.ZERO, Vector3(0, 100, 100)]
	var best := 0
	var best_n := -1
	for k in range(0, xf.size(), maxi(1, xf.size() / 300)):
		var c := 0
		for t in xf:
			if t.origin.distance_squared_to(xf[k].origin) < 1600.0:
				c += 1
		if c > best_n:
			best_n = c
			best = k
	var target: Vector3 = xf[best].origin + Vector3(0, 5, 0)
	for a in 16:
		var ang := float(a) / 16.0 * TAU
		var p := target + Vector3(cos(ang) * 55.0, 0, sin(ang) * 55.0)
		p.y = terrain.height_at(p.x, p.z) + 14.0
		if p.y > terrain.height_at(p.x, p.z) + 8.0 and terrain.height_at(p.x, p.z) > terrain.water_level:
			return [target, p]
	return [target, target + Vector3(40, 25, 40)]

## Wiese mit viel Nah-Gras: [Kamera auf Augenhöhe, Ziel].
func _meadow_shot() -> Array:
	var best := Vector2.ZERO
	var best_n := -1
	var tries := 0
	for j in range(-400, 401, 50):
		for i in range(-400, 401, 50):
			var h := terrain.height_at(i, j)
			if h < terrain.water_level + 3.0 or h > 60.0 or vegetation.slope_at(i, j) > 0.15:
				continue
			var n := 0
			for k in range(0, 10):
				var a := float(k) / 10.0 * TAU
				var x := i + cos(a) * 12.0
				var z := j + sin(a) * 12.0
				if terrain.moisture_at(x, z) > 0.6 and vegetation.slope_at(x, z) < 0.3:
					n += 1
			if n > best_n:
				best_n = n
				best = Vector2(i, j)
	var cam := Vector3(best.x, terrain.height_at(best.x, best.y) + 1.7, best.y)
	var tgt := Vector3(best.x + 30.0, cam.y - 3.5, best.y + 10.0)
	return [cam, tgt]

## Mittlere Grünigkeit g - (r+b)/2 im unteren Bilddrittel (0..1). Ein reiner
## Grün-Anteil sättigt auf Wiesen bei 1,0 (das Gelände ist selbst grün) und
## unterscheidet nicht; die mittlere Grünigkeit steigt mit sattem Gras.
func _greenness_lower_third(img: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(img.get_height() * 2 / 3, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			sum += c.g - (c.r + c.b) * 0.5
			n += 1
	return sum / float(n)

## Hütte im Render: meldet jedes abgelehnte Modul samt Grund.
func _hut_place(bld: Builder, id: StringName, aim: Vector3, rotation: int = 0) -> void:
	var uid := bld.place(id, aim, rotation)
	if uid < 0:
		print("HUT_REJECT ", id, " aim ", aim, " grund ", bld.message, " snap ", bld.snap(id, aim, 0))
	else:
		print("HUT_OK ", id, " ", bld.piece_by_uid(uid)["pos"], " rot ", bld.piece_by_uid(uid)["rot"])

func _render_extra(out_dir: String) -> void:
	# T7: Wiese auf Augenhöhe, mit und ohne Gras.
	var meadow := _meadow_shot()
	camera.position = meadow[0]
	camera.look_at(meadow[1])
	vegetation.update_near_grass(meadow[0])
	var shares := []
	for with_grass in [true, false]:
		vegetation.grass.visible = with_grass
		vegetation.grass_near.visible = with_grass
		for i in 8:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		shares.append(_greenness_lower_third(img))
		if with_grass:
			img.save_png(out_dir.path_join("10_meadow_grass.png"))
			print("DRAWCALLS 10_meadow_grass ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		else:
			img.save_png(out_dir.path_join("10_meadow_nograss.png"))
			print("DRAWCALLS 10_meadow_nograss ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	vegetation.grass.visible = true
	vegetation.grass_near.visible = true
	print("GREENNESS_LOWER_THIRD mit_gras %.4f ohne_gras %.4f" % [shares[0], shares[1]])
	print("GRASS_INSTANCES fern ", vegetation.grass_xf.size(), " nah ", vegetation.near_xf.size(), " gesamt ", vegetation.grass_total())
	# T11: Schwimm-Augenposition.
	var sw := _swim_shot()
	camera.position = sw[0]
	camera.look_at(sw[1])
	for i in 8:
		await RenderingServer.frame_post_draw
	var img3 := get_viewport().get_texture().get_image()
	img3.save_png(out_dir.path_join("12_swim.png"))
	print("RENDER ", out_dir.path_join("12_swim.png"), " Auge ueber Wasser ", swim_eye())
	# Felsendichte: Hang mit den meisten Felsbrocken.
	var rs := _rock_shot()
	camera.position = rs[0]
	camera.look_at(rs[1])
	for i in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("13_rocks.png"))
	print("RENDER ", out_dir.path_join("13_rocks.png"), " Felsen in 40 m: ", rs[2], " gesamt ", vegetation.rock_xf.size())
	# T13: kleine Hütte aus Bau-Modulen (Boden 2x2, Wände, Tür, Dach), Blick von schräg vorn.
	var inv := Inventory.new()
	for m in [&"wood", &"stone", &"fiber"]:
		inv.add(m, 100)
	var bld := Builder.new()
	add_child(bld)
	bld.setup(terrain, inv)
	bld.active = true
	var base: Vector3 = meadow[0]
	# Flachste 8x8-Fläche in der Nähe der Wiese suchen.
	var bx := snappedf(base.x, 2.0)
	var bz := snappedf(base.z, 2.0)
	var flat_best := 1e9
	for oz in range(-40, 41, 4):
		for ox in range(-40, 41, 4):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.z + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-2, 11, 2):
				for qx in range(-2, 11, 2):
					var hh := terrain.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < flat_best and lo > terrain.water_level + 2.0:
				flat_best = hi - lo
				bx = px
				bz = pz
	var by := terrain.height_at(bx, bz)
	for dx in [0.0, 4.0]:
		for dz in [0.0, 4.0]:
			_hut_place(bld, &"floor", Vector3(bx + dx, by, bz + dz))
	var fy: float = bld.pieces[0]["pos"].y + 0.25
	for dx in [0.0, 4.0]:
		_hut_place(bld, &"wall", Vector3(bx + dx, fy, bz + 6.0))
		# Dach: auf die Wandoberkante zielen, Innenseite der Hütte.
		_hut_place(bld, &"roof", Vector3(bx + dx, fy + 3.0, bz + 5.7))
	_hut_place(bld, &"wall", Vector3(bx - 2.0, fy, bz + 2.0))
	_hut_place(bld, &"wall", Vector3(bx + 6.0, fy, bz))
	_hut_place(bld, &"door", Vector3(bx + 6.0, fy + 1.0, bz))
	camera.position = Vector3(bx - 9.0, terrain.height_at(bx - 9.0, bz - 9.0) + 4.0, bz - 9.0)
	camera.look_at(Vector3(bx + 2.0, by + 1.5, bz + 2.0))
	for i in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("14_build.png"))
	print("RENDER ", out_dir.path_join("14_build.png"), " Module ", bld.pieces.size())
	# T23: vier Daecher in vier Ausrichtungen (Drehung 0..3) nebeneinander, Boden darunter.
	var rx := bx + 14.0
	var rz := bz + 2.0
	for k in 4:
		bld.rot = k
		bld.select(&"floor")
		var fx := rx + 8.0 * k
		_hut_place(bld, &"floor", Vector3(fx, terrain.height_at(fx, rz), rz))
		var fl := bld.pieces[bld.pieces.size() - 1]
		bld.select(&"roof")
		_hut_place(bld, &"roof", Vector3(fx, fl["pos"].y + 0.25, rz), k)
		print("ROOF Drehung ", k, " rot ", bld.pieces[bld.pieces.size() - 1]["rot"], " pos ", bld.pieces[bld.pieces.size() - 1]["pos"])
	bld.rot = 0
	vegetation.grass.visible = false  # Gras verdeckt die Dachkanten
	vegetation.grass_near.visible = false
	camera.position = Vector3(rx + 12.0, terrain.height_at(rx + 12.0, rz - 24.0) + 12.0, rz - 24.0)
	camera.look_at(Vector3(rx + 12.0, terrain.height_at(rx + 12.0, rz) + 1.0, rz))
	for i in 8:
		await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("15_roof.png"))
	print("RENDER ", out_dir.path_join("15_roof.png"))
	vegetation.grass.visible = true
	vegetation.grass_near.visible = true
	# T10: Baum von unten.
	if not vegetation.tree_xf.is_empty():
		var t: Vector3 = vegetation.tree_xf[vegetation.tree_xf.size() / 2].origin
		camera.position = t + Vector3(2.5, 0.3, 2.5)
		camera.look_at(t + Vector3(0, 6.0, 0))
		vegetation.update_near_grass(t)
		for i in 8:
			await RenderingServer.frame_post_draw
		var img2 := get_viewport().get_texture().get_image()
		img2.save_png(out_dir.path_join("11_tree_below.png"))
		print("RENDER ", out_dir.path_join("11_tree_below.png"))

## Schwimm-Pose: Auge auf Schwimmhöhe im tiefsten Punkt des grössten Sees,
## Blick in die Richtung mit dem höchsten Gelände (Ufer/Berge über der Wasserlinie).
func _swim_shot() -> Array:
	var order: Array = terrain.lake_map.lakes.duplicate()
	order.sort_custom(func(a, b): return a["area"] > b["area"])
	var anchor := _lake_anchor(order[0])
	var surface := terrain.water_surface_at(anchor.x, anchor.z)
	var eye := Vector3(anchor.x, surface + swim_eye(), anchor.z)
	var best_dir := Vector3.FORWARD
	var best_score := -1e9
	for a in 36:
		var ang := float(a) / 36.0 * TAU
		var dir := Vector3(cos(ang), 0, sin(ang))
		var shore := 400.0
		var h := 0.0
		for d in range(10, 600, 10):
			var g := terrain.height_at(eye.x + dir.x * d, eye.z + dir.z * d) - surface
			if g > 0.0 and shore > 399.0:
				shore = float(d)
			h = maxf(h, g)
		# Freies Wasser davor (>= 60 m bis zum Ufer), dahinter möglichst hohes Gelände.
		var score := h - (1000.0 if shore < 60.0 else 0.0) - shore * 0.2
		if score > best_score:
			best_score = score
			best_dir = dir
	return [eye, eye + best_dir * 100.0 + Vector3(0, 8.0, 0)]

func swim_eye() -> float:
	return clampf(config.swim_eye_above_water, 0.02, 0.12)

## Hang mit den meisten Felsbrocken im Umkreis: [Kamera auf Augenhöhe, Ziel].
func _rock_shot() -> Array:
	var xf := vegetation.rock_xf
	var best := 0
	var best_n := -1
	for k in range(0, xf.size(), maxi(1, xf.size() / 400)):
		var c := 0
		for t in xf:
			if t.origin.distance_squared_to(xf[k].origin) < 1600.0:
				c += 1
		if c > best_n:
			best_n = c
			best = k
	var tgt: Vector3 = xf[best].origin
	for a in 16:
		var ang := float(a) / 16.0 * TAU
		var p := tgt + Vector3(cos(ang) * 30.0, 0, sin(ang) * 30.0)
		var h := terrain.height_at(p.x, p.z)
		if h > terrain.water_level + 2.0 and h < tgt.y + 6.0:
			return [Vector3(p.x, h + 1.7, p.z), tgt + Vector3(0, 1, 0), best_n]
	return [tgt + Vector3(20, 8, 20), tgt, best_n]

## Kennzahlen-Abnahme im Render: "CHECK <name> OK|FAIL <wert>"; ein FAIL gibt Exit-Code 1.
var _render_failures := 0

func _check(check_name: String, ok: bool, value: String) -> void:
	print("CHECK ", check_name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		_render_failures += 1

func _shot(pos: Vector3, target: Vector3, frames := 10) -> Image:
	camera.position = pos
	camera.look_at(target)
	for i in frames:
		await RenderingServer.frame_post_draw
	return get_viewport().get_texture().get_image()

static func _luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

## Mittlere Luma eines Rechtecks (Pixel).
static func _rect_luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			sum += _luma(img.get_pixel(x, y))
			n += 1
	return sum / float(maxi(n, 1))

## Luma-Spanne (95. minus 5. Perzentil) eines Rechtecks.
static func _rect_span(img: Image, r: Rect2i) -> float:
	var v: Array[float] = []
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			v.append(_luma(img.get_pixel(x, y)))
	v.sort()
	return v[int(v.size() * 0.95)] - v[int(v.size() * 0.05)]

## Einzelne Abnahmeserien: `godot ... -- --render <ordner> --only <name>`.
func _render_only(out_dir: String, which: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	time_of_day.hours_per_second = 0.0
	match which:
		"t24":
			await _render_t24(out_dir)
		_:
			printerr("unbekannte Serie: ", which)
			_render_failures += 1
	get_tree().quit(1 if _render_failures > 0 else 0)

func _render_all(out_dir: String) -> void:
	DirAccess.make_dir_recursive_absolute(out_dir)
	var s := config.size_m
	var coast := _coast_point()
	var shot := _lake_shot()
	var forest := _forest_shot()
	time_of_day.hours_per_second = 0.0
	time_of_day.hour = 9.0
	var poses := [
		["01_overview", _overview_position(), Vector3(0, 40, 0)],
		["02_summit", terrain.peak + Vector3(0.14 * s, 25.0, 0.14 * s),
			Vector3(terrain.peak.x * 0.15, 25.0, terrain.peak.z * 0.15)],
		["03_coast", coast + Vector3(55, 30, 70), coast + Vector3(0, 12, 0)],
		["04_lakes", shot[1], shot[0]],
		["08_forest", forest[1], forest[0]],
	]
	for pose in poses:
		camera.position = pose[1]
		camera.look_at(pose[2])
		for i in 10:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		print("POSE ", pose[0], " cam ", pose[1], " ziel ", pose[2], " gelaende_unter_ziel ", terrain.height_at(pose[2].x, pose[2].z))
		print("DRAWCALLS ", pose[0], " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		vegetation.visible = false
		for i in 3:
			await RenderingServer.frame_post_draw
		print("DRAWCALLS_OHNE_VEGETATION ", pose[0], " ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		vegetation.visible = true
		for i in 3:
			await RenderingServer.frame_post_draw
		var path := out_dir.path_join(pose[0] + ".png")
		img.save_png(path)
		print("RENDER ", path, " ", img.get_size())
	# T3: gleiche Pose, drei Tageszeiten. Mittlere Pixelhelligkeit je Bild als Zahl.
	time_of_day.hours_per_second = 0.0
	camera.position = _overview_position()
	camera.look_at(Vector3(0, 40, 0))
	var lumas := {}
	for t in [[8.0, "05_time_0800"], [13.0, "06_time_1300"], [21.0, "07_time_2100"], [2.0, "09_night_0200"]]:
		time_of_day.hour = t[0]
		for i in 10:
			await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		var luma := _mean_luma(img)
		lumas[t[1]] = luma
		print("TIME ", t[1], " stunde ", t[0], " sonnenfarbe ", time_of_day.sun_color(), " energie ", time_of_day.sun_energy(), " MEAN_LUMA ", "%.4f" % luma)
		var path := out_dir.path_join(t[1] + ".png")
		img.save_png(path)
		print("RENDER ", path, " ", img.get_size())
	time_of_day.hour = 12.0
	await _render_extra(out_dir)
	await _render_t24(out_dir)
	get_tree().quit(1 if _render_failures > 0 else 0)

func _mean_luma(img: Image) -> float:
	var sum := 0.0
	var n := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			sum += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return sum / float(n)


## Sicht ueber dem Land: Kamerapunkt mit freier Sonnenlinie bei Sonnenhoehe `sun_dir` (Einheitsvektor).
func _sun_view_point(sun_dir: Vector3) -> Vector3:
	var best := Vector3(0, 0, 0)
	var best_h := -1e9
	for j in range(-400, 401, 50):
		for i in range(-400, 401, 50):
			var h := terrain.height_at(i, j)
			if h < terrain.water_level + 3.0 or h > 60.0:
				continue
			var p := Vector3(i, h + 4.0, j)
			var clear := true
			for d in range(20, 1500, 20):
				var q := p + sun_dir * float(d)
				if absf(q.x) < 550.0 and absf(q.z) < 550.0 and q.y < terrain.height_at(q.x, q.z) + 5.0:
					clear = false
					break
			if clear and h > best_h:
				best_h = h
				best = p
	return best

## Blick ueber das Land auf die Berge (Cam auf einer Seite des Gipfels, 400-500 m Abstand).
func _haze_shot() -> Array:
	var peak := terrain.peak
	var best := [peak + Vector3(450, 30, 0), peak]
	var best_d := -1.0
	for a in 24:
		var ang := float(a) / 24.0 * TAU
		var d := 520.0
		while d >= 250.0:
			var p := peak + Vector3(cos(ang) * d, 0, sin(ang) * d)
			if absf(p.x) < 540.0 and absf(p.z) < 540.0 and terrain.height_at(p.x, p.z) > terrain.water_level + 3.0:
				if d > best_d:
					best_d = d
					best = [Vector3(p.x, terrain.height_at(p.x, p.z) + 25.0, p.z), Vector3(peak.x, peak.y * 0.55, peak.z)]
				break
			d -= 30.0
	return best

## T24: Distanzdunst (mit/ohne Nebel) und Sonnenscheibe (Tag/Nacht).
func _render_t24(out_dir: String) -> void:
	time_of_day.hour = 9.0
	var hz := _haze_shot()
	var fog_on := await _shot(hz[0], hz[1])
	fog_on.save_png(out_dir.path_join("16_haze.png"))
	env.fog_enabled = false
	var fog_off := await _shot(hz[0], hz[1])
	fog_off.save_png(out_dir.path_join("16_haze_nofog.png"))
	env.fog_enabled = true
	var far := Rect2i(440, 230, 400, 120)
	var near := Rect2i(20, 560, 200, 150)  # naechstes Gelaende (Bergflanke unten links, ~50 m)
	var span_on := _rect_span(fog_on, far)
	var span_off := _rect_span(fog_off, far)
	var ratio := span_on / maxf(span_off, 1e-4)
	_check("T24 Fernkontrast (mit/ohne Nebel)", ratio <= 0.70, "%.3f (Spanne %.3f / %.3f, Grenze 0.70)" % [ratio, span_on, span_off])
	var nl_on := _rect_luma(fog_on, near)
	var nl_off := _rect_luma(fog_off, near)
	var dn := absf(nl_on - nl_off) / maxf(nl_off, 1e-4)
	_check("T24 Nahbereich unveraendert", dn < 0.08, "%.1f %% (Luma %.3f / %.3f)" % [dn * 100.0, nl_on, nl_off])
	# Sonne: Stunde 17, Kamera mit freier Sonnenlinie, Sonne im oberen Bilddrittel.
	time_of_day.hour = 17.0
	var sd := time_of_day.sun_direction()
	var cp := _sun_view_point(sd)
	var flat := Vector3(sd.x, 0, sd.z).normalized()
	# Blickrichtung 10 Grad unter der Sonne: Sonne liegt im oberen Bilddrittel.
	var sun_elev := asin(sd.y)
	var look_dir := (flat * cos(sun_elev - deg_to_rad(10.0)) + Vector3.UP * sin(sun_elev - deg_to_rad(10.0))).normalized()
	var sun_img := await _shot(cp, cp + look_dir * 100.0)
	sun_img.save_png(out_dir.path_join("17_sun.png"))
	var sun_px := camera.unproject_position(cp + sd * 1000.0)
	var off_dir := sd.rotated(Vector3.UP, deg_to_rad(12.0))
	var off_px := camera.unproject_position(cp + off_dir * 1000.0)
	var inside := Rect2(Vector2.ZERO, Vector2(sun_img.get_size())).has_point(sun_px) and Rect2(Vector2.ZERO, Vector2(sun_img.get_size())).has_point(off_px)
	_check("T24 Sonne im Bild", inside, "Pixel %s, Vergleich %s" % [sun_px, off_px])
	if inside:
		var c_sun := sun_img.get_pixelv(Vector2i(sun_px))
		var c_off := sun_img.get_pixelv(Vector2i(off_px))
		var dist := Vector3(c_sun.r - c_off.r, c_sun.g - c_off.g, c_sun.b - c_off.b).length()
		_check("T24 Sonnenzentrum hebt sich ab", dist >= 0.12, "Farbabstand %.3f zu 12 Grad daneben (Zentrum %s, daneben %s)" % [dist, c_sun, c_off])
		# Scheibenradius: Pixel nach rechts, solange die Farbe dem Zentrum nahe bleibt (< 0,05).
		var rad := 0
		for dx in range(0, 200):
			var x := int(sun_px.x) + dx
			if x >= sun_img.get_width():
				break
			var cx := sun_img.get_pixel(x, int(sun_px.y))
			if Vector3(cx.r - c_sun.r, cx.g - c_sun.g, cx.b - c_sun.b).length() > 0.05:
				break
			rad = dx
		var deg_per_px := camera.fov / float(sun_img.get_height())
		print("INFO Sonnenscheibe: Halbmesser ", rad, " px = ", "%.2f" % (rad * deg_per_px), " Grad")
		_check("T24 Scheibenradius 1-4 Grad", rad * deg_per_px >= 1.0 and rad * deg_per_px <= 4.0, "%.2f Grad" % (rad * deg_per_px))
		time_of_day.hour = 2.0
		var night := await _shot(cp, cp + look_dir * 100.0)
		night.save_png(out_dir.path_join("17_sun_night.png"))
		var l_night := _rect_luma(night, Rect2i(Vector2i(sun_px) - Vector2i(2, 2), Vector2i(5, 5)))
		_check("T24 Nachts keine Scheibe", l_night < 0.2, "Luma %.3f an der Stelle der 17-Uhr-Sonne" % l_night)
	time_of_day.hour = 12.0
