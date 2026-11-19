class_name Weather
extends Node3D

## T46: Wetter. Zwei Teile:
##  - Modell (statisch, rein): at(seed, spielstunden) -> {cloud, rain, snow}, je 0..1. Abschnitte von SEG_H Spielstunden,
##    Zustand aus Hash(seed, Abschnitt), in der ersten Stunde ein weicher Uebergang vom Vorgaenger. Kein randf().
##  - Knoten: setzt Licht/Himmel (TimeOfDay.overcast), Nebelweite, Wolkenebene, Regen/Schnee (MultiMesh im Vertex-Shader)
##    und die Schneedecke (Zustand `snow_cover`, Shader-Uniform in Gelaende und Gras).
## Das Wetter laeuft nur, solange die Zeit laeuft; steht sie (Tests, Renders), gilt der erzwungene Zustand (Standard klar).
## Wetter beeinflusst keine Spielmechanik.

const SEG_H := 6.0              ## Spielstunden je Wetterabschnitt
const TRANS_H := 1.0            ## Uebergang am Abschnittsanfang
const SNOW_GROW := 0.5          ## Schneedecke je Spielstunde bei Schnee 1.0
const SNOW_MELT := 0.04         ## Grundtauen je Spielstunde
const RAIN_MELT := 0.15         ## zusaetzliches Tauen je Spielstunde bei Regen 1.0
const STEP_H := 0.05            ## groesster Fortschreibungsschritt der Schneedecke (Spielstunden)
const FOG_RAIN := 260.0         ## Nebelende (m) bei Regen 1.0; klar: Basiswert der Umgebung
const FOG_SNOW := 360.0
const RAIN_N := 5000
const SNOW_N := 4000
const BOX := Vector3(36.0, 22.0, 36.0)   ## Niederschlagsquader um die Kamera
const CLOUD_Y := 900.0

var seed_value := 0
var tod: TimeOfDay
var env: Environment
var terrain_material: ShaderMaterial
var grass_material: ShaderMaterial
var snow_cover := 0.0
var cloud := 0.0
var rain := 0.0
var snow := 0.0
## Erzwungener Zustand, wenn die Zeit steht (Tests/Renders). Standard: klar.
var forced := {"cloud": 0.0, "rain": 0.0, "snow": 0.0}
var follow_time := true          ## false: immer der erzwungene Zustand (Tests)
var show_precip := true          ## false: Regen/Schnee nicht zeichnen (Vergleichsbilder)
var clock_running := true        ## false: Niederschlag steht (Vergleichsbilder)
var _base_fog_end := 700.0
var _clock := 0.0
var _cloud_mi: MeshInstance3D
var _rain_mi: MultiMeshInstance3D
var _snow_mi: MultiMeshInstance3D
var _cloud_mat: ShaderMaterial
var _rain_mat: ShaderMaterial
var _snow_mat: ShaderMaterial

# ---------------------------------------------------------------- Modell

## Gleichverteilte Zahl 0..1 aus (Seed, Abschnitt, Salz), reine Ganzzahl-Mischung.
static func _h(seed_v: int, k: int, salt: int) -> float:
	var h := (seed_v * 2654435761) ^ (k * 73856093) ^ (salt * 19349663)
	h = (h ^ (h >> 15)) * 2246822519
	h = (h ^ (h >> 13)) * 3266489917
	h = h ^ (h >> 16)
	return float(h & 0xFFFFFF) / 16777216.0

## Zustand eines Abschnitts: {kind, cloud, rain, snow}.
static func segment(seed_v: int, k: int) -> Dictionary:
	var roll := _h(seed_v, k, 1)
	var s := 0.5 + 0.5 * _h(seed_v, k, 2)
	var c := _h(seed_v, k, 3)
	if roll < 0.50:
		return {"kind": &"clear", "cloud": 0.0, "rain": 0.0, "snow": 0.0}
	if roll < 0.65:
		return {"kind": &"overcast", "cloud": 0.7 + 0.2 * c, "rain": 0.0, "snow": 0.0}
	if roll < 0.85:
		return {"kind": &"rain", "cloud": 0.85 + 0.15 * c, "rain": s, "snow": 0.0}
	return {"kind": &"snow", "cloud": 0.85 + 0.15 * c, "rain": 0.0, "snow": s}

## Wetter zur Spielzeit `th` (Spielstunden seit Beginn): {cloud, rain, snow}. Reine Funktion von (seed, th).
static func at(seed_v: int, th: float) -> Dictionary:
	var k := floori(th / SEG_H)
	var u := (th - float(k) * SEG_H) / TRANS_H
	var b := segment(seed_v, k)
	if u >= 1.0:
		return {"cloud": b["cloud"], "rain": b["rain"], "snow": b["snow"]}
	var a := segment(seed_v, k - 1)
	var w := smoothstep(0.0, 1.0, u)
	return {"cloud": lerpf(a["cloud"], b["cloud"], w), "rain": lerpf(a["rain"], b["rain"], w), "snow": lerpf(a["snow"], b["snow"], w)}

## Beschriftung des Zustands (vorherrschende Grösse).
static func kind_of(w: Dictionary) -> StringName:
	if w["rain"] > 0.1 and w["rain"] >= w["snow"]:
		return &"rain"
	if w["snow"] > 0.1:
		return &"snow"
	return &"overcast" if w["cloud"] > 0.5 else &"clear"

## Zustandsprofil fuer force(): klar, bedeckt, Regen, Schnee (Staerke 0..1).
static func profile(kind: StringName, strength: float = 1.0) -> Dictionary:
	match kind:
		&"overcast":
			return {"cloud": 0.8, "rain": 0.0, "snow": 0.0}
		&"rain":
			return {"cloud": 0.95, "rain": strength, "snow": 0.0}
		&"snow":
			return {"cloud": 0.95, "rain": 0.0, "snow": strength}
	return {"cloud": 0.0, "rain": 0.0, "snow": 0.0}

## Schneedecke ueber `hours` Spielstunden fortschreiben (reine Funktion, Schritte <= STEP_H).
static func advance_cover(cover: float, rain_v: float, snow_v: float, hours: float) -> float:
	var left := hours
	while left > 1e-9:
		var dt := minf(left, STEP_H)
		cover += (SNOW_GROW * snow_v - SNOW_MELT - RAIN_MELT * rain_v) * dt
		cover = clampf(cover, 0.0, 1.0)
		left -= dt
	return cover

# ---------------------------------------------------------------- Knoten

func setup(seed_v: int, time_node: TimeOfDay, environment: Environment, terrain_mat: ShaderMaterial, grass_mat: ShaderMaterial) -> void:
	seed_value = seed_v
	tod = time_node
	env = environment
	terrain_material = terrain_mat
	grass_material = grass_mat
	_base_fog_end = env.fog_depth_end
	_build_visuals()
	_apply()

func force(kind: StringName, strength: float = 1.0) -> void:
	forced = profile(kind, strength)
	follow_time = false
	_set_state(forced)

func _set_state(w: Dictionary) -> void:
	cloud = w["cloud"]
	rain = w["rain"]
	snow = w["snow"]

func set_cover(c: float) -> void:
	snow_cover = clampf(c, 0.0, 1.0)
	_apply()

func _process(delta: float) -> void:
	if clock_running:
		_clock += delta
	var running := tod != null and tod.hours_per_second > 0.0
	if running and follow_time:
		_set_state(at(seed_value, tod.total_hours()))
	elif running and not follow_time:
		_set_state(forced)
	if running:
		snow_cover = advance_cover(snow_cover, rain, snow, tod.hours_per_second * delta)
	_apply()

## Schreibt den Zustand in Licht, Nebel, Wolken, Niederschlag und Shader.
func _apply() -> void:
	if tod == null:
		return
	tod.overcast = cloud
	var fog_end := _base_fog_end
	fog_end = lerpf(fog_end, FOG_SNOW, snow)
	fog_end = lerpf(fog_end, FOG_RAIN, rain)
	if env != null:
		env.fog_depth_end = fog_end
	if terrain_material != null:
		terrain_material.set_shader_parameter("snow_cover", snow_cover)
	if grass_material != null:
		grass_material.set_shader_parameter("snow_cover", snow_cover)
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var light := lerpf(0.10, 1.0, tod.daylight())
	if _cloud_mi != null:
		_cloud_mi.visible = cloud > 0.02
		_cloud_mi.global_position = Vector3(cp.x, CLOUD_Y, cp.z)
		_cloud_mat.set_shader_parameter("coverage", cloud)
		_cloud_mat.set_shader_parameter("brightness", light * (1.0 - 0.35 * maxf(rain, snow)))
		_cloud_mat.set_shader_parameter("drift", tod.total_hours() * 900.0)
	_precip(_rain_mi, _rain_mat, rain, RAIN_N, cp, light)
	_precip(_snow_mi, _snow_mat, snow, SNOW_N, cp, light)

func _precip(mi: MultiMeshInstance3D, mat: ShaderMaterial, amount: float, n: int, cp: Vector3, light: float) -> void:
	if mi == null:
		return
	var count := int(floor(float(n) * amount)) if show_precip else 0
	mi.multimesh.visible_instance_count = count
	mi.visible = count > 0
	mat.set_shader_parameter("t", _clock)
	mat.set_shader_parameter("light", light)

## Sichtbare Niederschlagsteilchen (Instanzen) im aktuellen Zustand: Kennzahl fuer Tests und Berichte.
func particle_count() -> int:
	var c := 0
	if _rain_mi != null and _rain_mi.visible:
		c += _rain_mi.multimesh.visible_instance_count
	if _snow_mi != null and _snow_mi.visible:
		c += _snow_mi.multimesh.visible_instance_count
	return c

func _build_visuals() -> void:
	# Wolkenebene
	var plane := PlaneMesh.new()
	plane.size = Vector2(14000.0, 14000.0)
	plane.subdivide_width = 1
	plane.subdivide_depth = 1
	_cloud_mat = ShaderMaterial.new()
	_cloud_mat.shader = load("res://shaders/cloud.gdshader")
	_cloud_mi = MeshInstance3D.new()
	_cloud_mi.name = "Clouds"
	_cloud_mi.mesh = plane
	_cloud_mi.material_override = _cloud_mat
	_cloud_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_cloud_mi.extra_cull_margin = 16000.0
	add_child(_cloud_mi)
	_cloud_mi.visible = false
	# Regen und Schnee
	_rain_mat = ShaderMaterial.new()
	_rain_mat.shader = load("res://shaders/precip.gdshader")
	_rain_mat.set_shader_parameter("rain", true)
	_snow_mat = ShaderMaterial.new()
	_snow_mat.shader = load("res://shaders/precip.gdshader")
	_snow_mat.set_shader_parameter("rain", false)
	_rain_mi = _make_precip("Rain", _rain_mat, RAIN_N)
	_snow_mi = _make_precip("Snow", _snow_mat, SNOW_N)

func _make_precip(node_name: String, mat: ShaderMaterial, n: int) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2(1.0, 1.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = n
	for i in n:
		mm.set_instance_transform(i, Transform3D.IDENTITY)
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-1e5, -1e5, -1e5), Vector3(2e5, 2e5, 2e5))
	add_child(mi)
	mi.visible = false
	return mi
