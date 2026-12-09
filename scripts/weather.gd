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
const SNOW_GROW := 2.4          ## Schneedecke je Spielstunde bei Schnee 1.0 (T63: vorher 0,5; nach 20 Spielminuten ca. 0,8)
const SNOW_MELT := 0.04         ## Grundtauen je Spielstunde
const RAIN_MELT := 0.15         ## zusaetzliches Tauen je Spielstunde bei Regen 1.0
const SWITCH_MELT := 12.0       ## T67: Schneedecke je Spielstunde beim Abtauen nach Jahreszeitsprung (1 -> 0 in 5 Spielminuten)
const SWITCH_GROW := 4.0        ## T67: Aufbau beim Sprung in den Winter (0 -> 1 in 15 Spielminuten)
const SWITCH_JUMP_DAYS := 0.5   ## T67: Aenderung des Jahrestags in einem Bild, ab der von einem Sprung (Debug-Menue, Zeitsprung) die Rede ist
const STEP_H := 0.05            ## groesster Fortschreibungsschritt der Schneedecke (Spielstunden)
const FOG_RAIN := 260.0         ## Nebelende (m) bei Regen 1.0; klar: Basiswert der Umgebung
const FOG_SNOW := 360.0
const RAIN_N := 5000
const SNOW_N := 2000            ## T63: vorher 4000 (bessere Sicht)
const SNOW_FALL := 0.9          ## T63: Fallgeschwindigkeit der Flocken in m/s, vorher 1,3
const BOX := Vector3(36.0, 22.0, 36.0)   ## Niederschlagsquader um die Kamera
const CLOUD_Y := 900.0
const CLOUD_SPEED_MIN := 4.0     ## T51: Wolkenzug in m/s bei Windstaerke 0 ...
const CLOUD_SPEED_WIND := 56.0   ## ... plus dieser Wert mal Windstaerke (Echtzeit, nicht Spielzeit: ein Spieltag dauert nur 1 Stunde)
const CLOUD_DIR := Vector2(0.95, 0.31)
const BUILDUP_H := 6.0           ## T51: so viele Spielstunden vor Niederschlag verdichten sich die Wolken
const BUILDUP_MAX := 0.9         ## Anteil des Wegs zur Bewoelkung des Niederschlagsabschnitts, der bis zu dessen Beginn erreicht ist

var seed_value := 0
var tod: TimeOfDay
var env: Environment
var terrain_material: ShaderMaterial
var grass_material: ShaderMaterial
var tree_material: ShaderMaterial   ## T48: Baeume/Buesche (Schneekappe)
var flowers: Flowers
## Erzwungene Jahreszeit (Jahrestag), wenn die Zeit steht (Tests/Renders). 3 = neutral (Mitte Fruehling, alle Effekte aus).
var season_forced := Seasons.START_OFFSET
var season_day := 3.0           ## aktueller Jahrestag (aus der Spielzeit oder erzwungen)
var temperature := 10.0         ## Grad am Standort der Kamera
var snow_cover := 0.0
## T67: Nach einem Jahreszeitsprung treibt die Decke zum Zielwert der neuen Jahreszeit: -1 abtauen, +1 aufbauen (Winter), 0 = normale
## Wetterdynamik. Der Modus endet von selbst (Decke bei 0 bzw. 1) oder beim naechsten Sprung; Schneefall bleibt davon unabhaengig.
var cover_mode := 0
var _last_sd := NAN
var cloud := 0.0
var island_type: StringName = &"heimat"   ## T301: Inseltyp des aktuellen Segments (Klima)
var island_seed := 0                       ## T301: Segment-Seed (Farbton-Versatz)
var rain := 0.0
var snow := 0.0
## Windstaerke 0..1 (T51): treibt den Wolkenzug. Aus dem Modell, solange die Zeit laeuft und das Wetter frei ist; sonst `forced_wind`.
var wind := 0.3
## T177: Windrichtung (x, z, Einheitsvektor) - eine Quelle fuer Wolken, Drachen, Windpfeil und Rauchfahne. Fest wie bisher (CLOUD_DIR); Pruefstaende drehen sie.
var wind_dir := CLOUD_DIR.normalized()
var forced_wind := 0.3
var cloud_offset := Vector2.ZERO   ## Wolkenmuster-Verschiebung in m (Echtzeit-Zug)
## Erzwungener Zustand, wenn die Zeit steht (Tests/Renders). Standard: klar.
var forced := {"cloud": 0.0, "rain": 0.0, "snow": 0.0}
var follow_time := true          ## false: immer der erzwungene Zustand (Tests)
var show_precip := true          ## false: Regen/Schnee nicht zeichnen (Vergleichsbilder)
var clock_running := true        ## false: Niederschlag steht (Vergleichsbilder)
## T53: Abdeckung. Hoehenkarte (COVER_N x COVER_N Zellen zu COVER_CELL m um die Kamera) der obersten Dach-/Fensterflaeche;
## Niederschlag unterhalb dieser Hoehe wird nicht gezeichnet. Quellen: Builder (Daecher, Boeden, Fenster) und Ruins (Mauerkronen).
const COVER_N := 80
const COVER_CELL := 0.5
const COVER_NONE := -1000.0
var cover_builder: Builder
var cover_ruins: Ruins
var cover_enabled := true        ## false: Niederschlag faellt durch alles (Vergleichsbilder)
var _cover_img: Image
var _cover_tex: ImageTexture
var _cover_origin := Vector2(1e9, 1e9)
var _cover_rev := -1
## T389: Wasserkarte (WATER_N x WATER_N Zellen zu WATER_CELL m um die Kamera): R = Hoehe der Wasser-/Eisflaeche (an Land: Meeresspiegel),
## G = 0 Land / 1 offenes Wasser / 2 zugefrorener See. Der Niederschlag endet dort (shaders/precip.gdshader); unter Wasser entfaellt er.
const WATER_N := 40
const WATER_CELL := 2.0
var terrain: HeightField
var splash_enabled := true       ## false: Regen ohne Spritzer (Vergleichsbilder)
var _water_img: Image
var _water_tex: ImageTexture
var _water_origin := Vector2(1e9, 1e9)
var _water_terrain: HeightField
var _water_frozen := false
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

## Zustand eines Abschnitts: {kind (clear/overcast/precip), cloud, precip}. Die Feuchte der Jahreszeit (T47) verschiebt den
## Anteil der Niederschlagsabschnitte; ob Regen oder Schnee faellt, entscheidet erst `at` aus der Temperatur.
static func segment(seed_v: int, k: int, wet := 0.0) -> Dictionary:
	var m := Seasons.moisture_shift(Seasons.season_day((float(k) + 0.5) * SEG_H)) + wet   # T301: wet = Feuchte des Inseltyps
	var roll := _h(seed_v, k, 1)
	var s := 0.5 + 0.5 * _h(seed_v, k, 2)
	var c := _h(seed_v, k, 3)
	if roll < 0.50 - 0.8 * m:
		return {"kind": &"clear", "cloud": 0.0, "precip": 0.0}
	if roll < 0.65 - 0.8 * m:
		return {"kind": &"overcast", "cloud": 0.7 + 0.2 * c, "precip": 0.0}
	return {"kind": &"precip", "cloud": 0.85 + 0.15 * c, "precip": s}

## Wetter zur Spielzeit `th` (Spielstunden seit Beginn) auf `height` m Hoehe: {cloud, rain, snow}. Reine Funktion von
## (seed, th, height). Regen oder Schnee nach Temperatur (Seasons.temperature, Schneeregen 0..2 Grad).
## T301: `temp` (Grad) und `wet` aus IslandClimate verschieben Temperatur und Niederschlagsanteil des Inseltyps (0 = wie vorher).
static func at(seed_v: int, th: float, height: float = 0.0, temp := 0.0, wet := 0.0) -> Dictionary:
	var k := floori(th / SEG_H)
	var u := (th - float(k) * SEG_H) / TRANS_H
	var b := segment(seed_v, k, wet)
	var cloud_v: float = _cloud_ahead(seed_v, k, (float(k + 1) * SEG_H - th))
	var precip_v: float = b["precip"]
	if u < 1.0:
		var a := segment(seed_v, k - 1, wet)
		var w := smoothstep(0.0, 1.0, u)
		# T51: Der Vorgaenger endete schon verdichtet (Verdichtung am Ende des Abschnitts k-1, t_to = 0): stetiger Uebergang
		cloud_v = lerpf(_cloud_ahead(seed_v, k - 1, 0.0), cloud_v, w)
		precip_v = lerpf(a["precip"], b["precip"], w)
	var f := Seasons.snow_fraction(Seasons.temperature(Seasons.season_day(th), height) + temp)
	return {"cloud": cloud_v, "rain": precip_v * (1.0 - f), "snow": precip_v * f}

## T51: Bewoelkung des Abschnitts k, `t_to` Spielstunden vor dessen Ende. Folgt ein Niederschlagsabschnitt, ziehen die Wolken in den
## letzten BUILDUP_H Stunden zu (weich, bis BUILDUP_MAX des Wegs zur Bewoelkung des Nachfolgers).
static func _cloud_ahead(seed_v: int, k: int, t_to: float) -> float:
	var cur: float = segment(seed_v, k)["cloud"]
	var nxt := segment(seed_v, k + 1)
	if nxt["precip"] <= 0.0 or t_to >= BUILDUP_H:
		return cur
	var w := BUILDUP_MAX * smoothstep(0.0, 1.0, 1.0 - t_to / BUILDUP_H)
	return lerpf(cur, maxf(cur, nxt["cloud"]), w)

## T51: Windstaerke 0..1 zur Spielzeit `th`: gleitendes Rauschen (Periode ~4 h) plus ein Zuschlag bei Bewoelkung (Fronten bringen Wind).
static func wind_at(seed_v: int, th: float, cloud_v: float = 0.0) -> float:
	var x := th / 4.0
	var i := floori(x)
	var w := smoothstep(0.0, 1.0, x - float(i))
	var n := lerpf(_h(seed_v, i, 11), _h(seed_v, i + 1, 11), w)
	return clampf(0.10 + 0.55 * n + 0.35 * cloud_v, 0.0, 1.0)

## Wolkenmuster um `dt` Echtsekunden weiterziehen (Windstaerke `wind`).
func advance_clouds(dt: float) -> void:
	cloud_offset += wind_dir * (CLOUD_SPEED_MIN + CLOUD_SPEED_WIND * wind) * dt

func force_wind(v: float) -> void:
	forced_wind = clampf(v, 0.0, 1.0)
	wind = forced_wind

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

## T67: Decke im Sprungmodus (mode -1 abtauen, +1 aufbauen) ueber `hours` Spielstunden fortschreiben; Wetter bleibt ausser Acht.
static func advance_switch(cover: float, mode: int, hours: float) -> float:
	if mode < 0:
		return clampf(cover - SWITCH_MELT * hours, 0.0, 1.0)
	if mode > 0:
		return clampf(cover + SWITCH_GROW * hours, 0.0, 1.0)
	return cover

## Schneedecke ueber `hours` Spielstunden fortschreiben (reine Funktion, Schritte <= STEP_H).
static func advance_cover(cover: float, rain_v: float, snow_v: float, hours: float, melt_scale: float = 1.0) -> float:
	var left := hours
	while left > 1e-9:
		var dt := minf(left, STEP_H)
		cover += (SNOW_GROW * snow_v - SNOW_MELT * melt_scale - RAIN_MELT * rain_v) * dt
		cover = clampf(cover, 0.0, 1.0)
		left -= dt
	return cover

# ---------------------------------------------------------------- Knoten

## T301: Inseltyp und Segment-Seed des aktuellen Segments setzen (nach jedem Segmentaufbau) und sofort anwenden.
func set_island(t: StringName, seg_seed: int) -> void:
	island_type = t
	island_seed = seg_seed
	_apply()

## T304: Gewichte (Fruehling, Sommer, Herbst, Winter) der Jahreszeit fuer das Laub, linear zwischen den Jahreszeitmitten (Seasons._blend_idx).
static func leaf_weights(sd: float) -> Vector4:
	var b := Seasons._blend_idx(sd)
	var w := [0.0, 0.0, 0.0, 0.0]
	w[int(b[0])] += 1.0 - float(b[2])
	w[int(b[1])] += float(b[2])
	return Vector4(w[0], w[1], w[2], w[3])

## T301: Schneegrenze der Jahreszeit fuer den aktuellen Inseltyp (Heimat/Mischwald: Seasons.snow_line).
func snow_line_now() -> float:
	return IslandClimate.snow_line(island_type, season_day)

func setup(seed_v: int, time_node: TimeOfDay, environment: Environment, terrain_mat: ShaderMaterial, grass_mat: ShaderMaterial, flowers_node: Flowers = null, tree_mat: ShaderMaterial = null) -> void:
	seed_value = seed_v
	tod = time_node
	env = environment
	terrain_material = terrain_mat
	grass_material = grass_mat
	flowers = flowers_node
	tree_material = tree_mat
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

## Jahreszeit erzwingen (Jahrestag): gilt, solange die Zeit steht.
func force_season(sd: float) -> void:
	season_forced = sd
	_update_season()
	_apply()

func _update_season() -> void:
	var running := tod != null and tod.hours_per_second > 0.0
	season_day = Seasons.season_day(tod.total_hours()) if running else season_forced
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	temperature = Seasons.temperature(season_day, maxf(0.0, cam.global_position.y) if cam != null else 0.0)
	# T67: Sprung in eine andere Jahreszeit (Debug-Menue, Zeitsprung): Decke zum Zielwert der neuen Jahreszeit treiben.
	# Die normale Jahreszeitenfolge (stetiger Fortgang) loest das nicht aus.
	if not is_nan(_last_sd):
		var d := fposmod(season_day - _last_sd + Seasons.YEAR_DAYS * 0.5, Seasons.YEAR_DAYS) - Seasons.YEAR_DAYS * 0.5
		if absf(d) > SWITCH_JUMP_DAYS and Seasons.index(season_day) != Seasons.index(_last_sd):
			cover_mode = 1 if Seasons.index(season_day) == 3 else -1
	_last_sd = season_day

func set_cover(c: float) -> void:
	snow_cover = clampf(c, 0.0, 1.0)
	_apply()

func _process(delta: float) -> void:
	if clock_running:
		_clock += delta
	var running := tod != null and tod.hours_per_second > 0.0
	_update_season()
	if running and follow_time:
		var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
		var ip := IslandClimate.params(island_type)
		_set_state(at(seed_value, tod.total_hours(), maxf(0.0, cam.global_position.y) if cam != null else 0.0, float(ip["temp"]), float(ip["wet"])))
		wind = wind_at(seed_value, tod.total_hours(), cloud)
	else:
		wind = forced_wind
		_set_state(forced)   # Zeit steht oder Zustand erzwungen: der erzwungene Zustand gilt (Standard klar), kein altes Modellwetter
	if running and clock_running:
		advance_clouds(delta)   # Echtzeit-Zug; steht die Zeit (Tests, Renders), stehen auch die Wolken
	if running and cover_mode != 0:
		snow_cover = advance_switch(snow_cover, cover_mode, tod.hours_per_second * delta)
		if (cover_mode < 0 and snow_cover <= 0.0) or (cover_mode > 0 and snow_cover >= 1.0):
			cover_mode = 0
	elif running:
		snow_cover = advance_cover(snow_cover, rain, snow, tod.hours_per_second * delta, clampf(0.4 + temperature / 10.0, 0.2, 3.0))
	_apply()

## Schreibt den Zustand in Licht, Nebel, Wolken, Niederschlag und Shader.
## T235: Nebelende neu setzen (Preset Sparsam umgeschaltet).
func refresh_fog() -> void:
	_apply()

func _apply() -> void:
	if tod == null:
		return
	tod.overcast = cloud
	var k := Seasons.day_shift(season_day)
	if not is_equal_approx(tod.day_shift, k):
		tod.day_shift = k
	var tint := Seasons.veg_tint(season_day)
	var it := IslandClimate.veg_tint(island_type, island_seed)   # T301: Gruen des Inseltyps (Heimat/Mischwald 1,0)
	var tint_v := Vector3(tint.r * it.r, tint.g * it.g, tint.b * it.b)
	var ip := IslandClimate.params(island_type)
	var line := snow_line_now()
	if terrain_material != null:
		terrain_material.set_shader_parameter("season_tint", tint_v)
		terrain_material.set_shader_parameter("season_snow_line", line)
		var sc: Color = ip["sand"]
		var rc: Color = ip["rock"]
		terrain_material.set_shader_parameter("sand_color", Vector3(sc.r, sc.g, sc.b))
		terrain_material.set_shader_parameter("sand_height", float(ip["sand_h"]))
		terrain_material.set_shader_parameter("rock_color", Vector3(rc.r, rc.g, rc.b))
	if grass_material != null:
		grass_material.set_shader_parameter("season_tint", tint_v)
	if flowers != null and flowers.material != null:
		flowers.material.set_shader_parameter("bloom", Seasons.bloom(season_day))
		flowers.material.set_shader_parameter("snow_cover", snow_cover)   # T200: Blumen stecken unter dem Schnee
		flowers.material.set_shader_parameter("season_snow_line", line)
	var fog_end := _base_fog_end
	fog_end = lerpf(fog_end, FOG_SNOW, snow)
	fog_end = lerpf(fog_end, FOG_RAIN, rain)
	if env != null:
		env.fog_depth_end = fog_end * Graphics.view_scale()   # T235: Sichtweite im Preset Sparsam
	if terrain_material != null:
		terrain_material.set_shader_parameter("snow_cover", snow_cover)
	if grass_material != null:
		grass_material.set_shader_parameter("snow_cover", snow_cover)
		grass_material.set_shader_parameter("day_light", tod.daylight())   # T251: Halme nachts gedaempft (wie Silhouetten T205)
		if tod.sun != null:
			grass_material.set_shader_parameter("sun_shadow_opacity", tod.sun.shadow_opacity)   # T348: Gras nimmt den Schatten voll
	if tree_material != null:
		tree_material.set_shader_parameter("snow_cover", snow_cover)
		tree_material.set_shader_parameter("leaf_season", leaf_weights(season_day))   # T304
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var cp := cam.global_position if cam != null else Vector3.ZERO
	var light := lerpf(0.10, 1.0, tod.daylight())
	if _cloud_mi != null:
		_cloud_mi.visible = cloud > 0.02
		_cloud_mi.global_position = Vector3(cp.x, CLOUD_Y, cp.z)
		_cloud_mat.set_shader_parameter("coverage", cloud)
		_cloud_mat.set_shader_parameter("brightness", light * (1.0 - 0.35 * maxf(rain, snow)))
		_cloud_mat.set_shader_parameter("offset", cloud_offset)
	refresh_cover(cp)
	refresh_water(cp)
	_precip(_rain_mi, _rain_mat, rain, RAIN_N, cp, light)
	_precip(_snow_mi, _snow_mat, snow, SNOW_N, cp, light)

func _precip(mi: MultiMeshInstance3D, mat: ShaderMaterial, amount: float, n: int, cp: Vector3, light: float) -> void:
	if mi == null:
		return
	var count := int(floor(float(n) * amount)) if show_precip else 0
	if under_water(cp):
		count = 0   # T389: unter Wasser kein Niederschlag, auch nicht als Schleier
	mat.set_shader_parameter("splash_on", 1.0 if splash_enabled else 0.0)
	mi.multimesh.visible_instance_count = count
	mi.visible = count > 0
	mat.set_shader_parameter("t", _clock)
	mat.set_shader_parameter("light", light)
	mat.set_shader_parameter("cover_origin", _cover_origin)
	mat.set_shader_parameter("cover_size", float(COVER_N) * COVER_CELL)

## T53: Abdeckungskarte um `center` neu aufbauen, wenn sich die Kamerazelle oder die Modulmenge geaendert hat (oder `force`).
func refresh_cover(center: Vector3, force: bool = false) -> void:
	if _cover_img == null:
		_cover_img = Image.create(COVER_N, COVER_N, false, Image.FORMAT_RF)
		_cover_tex = ImageTexture.create_from_image(_cover_img)
	var origin := Vector2(snappedf(center.x, COVER_CELL), snappedf(center.z, COVER_CELL)) - Vector2.ONE * float(COVER_N) * COVER_CELL * 0.5
	var rev := cover_builder.revision if cover_builder != null else 0
	if not force and origin == _cover_origin and rev == _cover_rev:
		return
	_cover_origin = origin
	_cover_rev = rev
	_cover_img.fill(Color(COVER_NONE, 0, 0, 0))
	if cover_enabled:
		if cover_builder != null:
			cover_builder.rain_cover_into(_cover_img, origin, COVER_CELL)
		if cover_ruins != null:
			cover_ruins.rain_cover_into(_cover_img, origin, COVER_CELL)
	_cover_tex.update(_cover_img)
	for m in [_rain_mat, _snow_mat]:
		if m != null:
			m.set_shader_parameter("cover", _cover_tex)

## T389: Wasserkarte um `center` aufbauen (neu, wenn die Kamera weit aus der Mitte ist, das Gelaende wechselt oder die Seen zufrieren/tauen).
func refresh_water(center: Vector3, force: bool = false) -> void:
	if terrain == null:
		return
	var mid := _water_origin + Vector2.ONE * float(WATER_N) * WATER_CELL * 0.5
	var frozen := terrain.lakes_frozen
	if not force and _water_img != null and terrain == _water_terrain and frozen == _water_frozen \
			and absf(center.x - mid.x) < 16.0 and absf(center.z - mid.y) < 16.0:
		return
	if _water_img == null:
		_water_img = Image.create(WATER_N, WATER_N, false, Image.FORMAT_RGF)
		_water_tex = ImageTexture.create_from_image(_water_img)
	_water_terrain = terrain
	_water_frozen = frozen
	_water_origin = Vector2(snappedf(center.x, 8.0), snappedf(center.z, 8.0)) - Vector2.ONE * float(WATER_N) * WATER_CELL * 0.5
	for j in WATER_N:
		for i in WATER_N:
			var x := _water_origin.x + (float(i) + 0.5) * WATER_CELL
			var z := _water_origin.y + (float(j) + 0.5) * WATER_CELL
			var surf := terrain.water_surface_at(x, z)
			var flag := 0.0
			if terrain.height_at(x, z) < surf:
				flag = 2.0 if terrain.ice_at(x, z) > -INF else 1.0
			else:
				surf = terrain.water_level
			_water_img.set_pixel(i, j, Color(surf, flag, 0, 0))
	_water_tex.update(_water_img)
	for m in [_rain_mat, _snow_mat]:
		if m != null:
			m.set_shader_parameter("wmap", _water_tex)
			m.set_shader_parameter("w_origin", _water_origin)
			m.set_shader_parameter("w_size", float(WATER_N) * WATER_CELL)
			m.set_shader_parameter("sea_level", terrain.water_level)

## Wasserzelle an `p`: Color(Flaechenhoehe, Art) oder Color(NAN, 0), wenn ausserhalb der Karte / ohne Gelaende.
func water_cell_at(p: Vector3) -> Color:
	if _water_img == null:
		return Color(NAN, 0, 0, 0)
	var i := int(floor((p.x - _water_origin.x) / WATER_CELL))
	var j := int(floor((p.z - _water_origin.y) / WATER_CELL))
	if i < 0 or j < 0 or i >= WATER_N or j >= WATER_N:
		return Color(NAN, 0, 0, 0)
	return _water_img.get_pixel(i, j)

## T389: Liegt der Punkt (Kamera) unter einer offenen Wasseroberflaeche (kein Eis)?
func under_water(p: Vector3) -> bool:
	var c := water_cell_at(p)
	return not is_nan(c.r) and c.g > 0.5 and c.g < 1.5 and p.y < c.r

## Liegt der Punkt unter einer Abdeckung (Dach, Fenster, Mauerkrone)? Gleiche Karte wie im Shader.
func covered_at(p: Vector3) -> bool:
	if _cover_img == null:
		return false
	var i := int(floor((p.x - _cover_origin.x) / COVER_CELL))
	var j := int(floor((p.z - _cover_origin.y) / COVER_CELL))
	if i < 0 or j < 0 or i >= COVER_N or j >= COVER_N:
		return false
	return p.y < _cover_img.get_pixel(i, j).r

## Position der Teilchen-Instanz `id` zur Zeit `t` (CPU-Spiegel von shaders/precip.gdshader, ohne Schneeschlingern): fuer Zaehltests.
static func particle_pos(id: int, t: float, cam: Vector3, is_rain: bool) -> Vector3:
	var fid := float(id)
	var r := Vector3(_h1(fid + 0.1), _h1(fid * 1.7 + 3.3), _h1(fid * 2.9 + 8.1))
	var fall := 14.0 if is_rain else SNOW_FALL
	var k := 0.4 if is_rain else 1.0
	var vel := Vector3(2.0 * k, -fall, 1.0 * k)
	var q := r * BOX + vel * t - cam
	return Vector3(fposmod(q.x, BOX.x), fposmod(q.y, BOX.y), fposmod(q.z, BOX.z)) - BOX * 0.5 + cam

static func _h1(n: float) -> float:
	var v := sin(n * 12.9898) * 43758.5453
	return v - floorf(v)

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
	_snow_mat.set_shader_parameter("snow_fall", SNOW_FALL)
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
