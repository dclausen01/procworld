extends SceneTree

## T389: Regen und Schnee enden an der Wasseroberflaeche. Alles wird im gerenderten Bild gemessen (CLAUDE.md: sichtbare Zusage = Pixel):
## Hoehenmessung ueber eine Seitenansicht mit orthogonaler Kamera (Bildzeile = Welthoehe, 22 m auf 720 Zeilen), Streifenpixel =
## Pixel, die sich gegenueber demselben Bild ohne Niederschlag aendern. Vergleichsbild "alt" = gleiches Bild mit abgeschalteter Wasserkarte
## (sea_level = -1000: der Shader verhaelt sich exakt wie bis Stand 2941). Aufruf ueber tools/precip_water_check.sh.
var fails := 0
const SIZE := 22.0
const PPM := 720.0 / SIZE
const R := 8.0          ## halbe Kantenlaenge des ausgewerteten Wasserquadrats (m)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

var w
var wt
var f: HeightField
var cam: Camera3D

func prop(o, name: String, v) -> void:
	o.set(name, v)   # untypisiert: laeuft auch gegen den alten Stand (dort ohne Wirkung)

func mat_param(name: String, v) -> void:
	wt._rain_mat.set_shader_parameter(name, v)
	wt._snow_mat.set_shader_parameter(name, v)

func changed(a: Image, b: Image, x: int, y: int) -> bool:
	var ca := a.get_pixel(x, y)
	var cb := b.get_pixel(x, y)
	return absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.04

## Anzahl veraenderter Pixel in Zeilen [y0, y1) und Spalten [x0, x1)
func diff_count(a: Image, b: Image, y0: int, y1: int, x0: int, x1: int) -> int:
	var n := 0
	for y in range(maxi(y0, 0), mini(y1, 720)):
		for x in range(x0, x1):
			if changed(a, b, x, y):
				n += 1
	return n

func row_of(y_world: float) -> int:
	return int(round(360.0 + (cam.global_position.y - y_world) * PPM))

func over_sea(x: float, z: float) -> bool:
	for a in range(-4, 5):
		for b in range(-4, 5):
			if f.height_at(x + a * R / 4.0, z + b * R / 4.0) > f.water_level - 0.6:
				return false
	return true

func find_sea() -> Vector2:
	var half := f.config.size_m * 0.5
	var best := Vector2(INF, INF)
	var bd := 1e18
	for oz in range(-int(half), int(half) + 1, 24):
		for ox in range(-int(half), int(half) + 1, 24):
			var d := float(ox * ox + oz * oz)
			if d < bd and over_sea(ox, oz):
				bd = d
				best = Vector2(ox, oz)
	return best

func find_land() -> Vector2:
	var best := Vector2(INF, INF)
	var bd := 1e18
	for oz in range(-300, 301, 20):
		for ox in range(-300, 301, 20):
			var d := float(ox * ox + oz * oz)
			if d < bd and f.height_at(ox, oz) > f.water_level + 3.0:
				bd = d
				best = Vector2(ox, oz)
	return best

## Mitte und halbe Seite des groessten Sees, dessen Quadrat (+-R) ganz See ist
func find_lake() -> Dictionary:
	var n := f.config.resolution
	for l: Dictionary in f.lake_map.lakes:
		for c: int in l["cells"]:
			var cx: float = (c % n - n * 0.5) * f.cell
			var cz: float = (c / n - n * 0.5) * f.cell
			var ok := true
			for a in range(-4, 5):
				for b in range(-4, 5):
					if f.lake_id_at(cx + a * R / 4.0, cz + b * R / 4.0) != f.lake_id_at(cx, cz) or f.lake_id_at(cx, cz) < 0:
						ok = false
			if ok:
				return {"pos": Vector2(cx, cz), "level": float(l["level"])}
	return {}

## Seitenansicht (orthogonal) auf die Quadratmitte (cx, cz): Bildzeile = Hoehe, Spalten = z, Tiefenscheibe = x in [cx-R, cx+R]
func side_cam(cx: float, surf: float, cz: float) -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = SIZE
	cam.near = 0.05
	cam.far = 2.0 * R
	cam.global_position = Vector3(cx - R, surf + 3.0, cz)
	cam.rotation = Vector3(0.0, -PI * 0.5, 0.0)

func down_cam(x: float, y: float, z: float) -> void:
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 4000.0
	cam.global_position = Vector3(x, y, z)
	cam.rotation = Vector3(-PI * 0.5, 0.0, 0.0)

func set_weather(kind: StringName, s: float) -> void:
	wt.force(kind, s)
	await frames(6)

## Streifenmessung in der Seitenansicht: gibt {"below_new", "below_ref", "same", "tot", "bands_new": [..3], "bands_ref": [..3]} ueber 3 Zeitpunkte
func side_measure(surf: float, cx: float, cz: float) -> Dictionary:
	side_cam(cx, surf, cz)
	var xa := int(640.0 - R * 0.9 * PPM)
	var xb := int(640.0 + R * 0.9 * PPM)
	var res := {"below_new": 0, "below_ref": 0, "same": 0, "tot": 0, "bands_new": [0, 0, 0], "bands_ref": [0, 0, 0], "above_new": 0}
	var r_surf_m2 := row_of(surf - 0.2)   # ab hier abwaerts: unter dem Wasser
	var r_end := mini(r_surf_m2 + 160, 720)
	for tt in [1.3, 4.7, 9.1]:
		wt._clock = tt
		wt.show_precip = false
		var none: Image = await shot()
		wt.show_precip = true
		mat_param("sea_level", f.water_level)
		var nw: Image = await shot()
		mat_param("sea_level", -1000.0)
		var ref: Image = await shot()
		mat_param("sea_level", f.water_level)
		res["below_new"] += diff_count(nw, none, r_surf_m2, r_end, xa, xb)
		res["below_ref"] += diff_count(ref, none, r_surf_m2, r_end, xa, xb)
		# oberhalb der Flaeche + Band: Gleichheit der Streifenpixel gegen das Vergleichsbild
		for y in range(maxi(row_of(surf + 8.0), 0), row_of(surf + 0.35)):
			for x in range(xa, xb):
				var in_ref := changed(ref, none, x, y)
				var in_new := changed(nw, none, x, y)
				if in_ref or in_new:
					res["tot"] += 1
					if not changed(nw, ref, x, y):
						res["same"] += 1
		for k in 3:   # Baender 0,25-0,35 / 0,15-0,25 / 0,05-0,15 m ueber der Flaeche (oberstes zuerst)
			var hi := surf + 0.35 - 0.1 * float(k)
			var lo := hi - 0.1
			res["bands_new"][k] += diff_count(nw, none, row_of(hi), row_of(lo), xa, xb)
			res["bands_ref"][k] += diff_count(ref, none, row_of(hi), row_of(lo), xa, xb)
	return res

func median_ms(n: int) -> float:
	var ts := []
	await RenderingServer.frame_post_draw
	var last := Time.get_ticks_usec()
	for i in n:
		await RenderingServer.frame_post_draw
		var now := Time.get_ticks_usec()
		ts.append(float(now - last) / 1000.0)
		last = now
	ts.sort()
	return ts[n / 2]

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	DirAccess.make_dir_recursive_absolute("res://renders")
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	wt = w.weather
	f = w.terrain
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	wt.clock_running = false
	wt.cover_enabled = false
	var sea := find_sea()
	check("Meeresstelle gefunden (Quadrat +-%d m ganz Meer)" % int(R), sea.x < 1e8, str(sea))
	if sea.x > 1e8:
		quit(1)
		return
	var surf := f.water_level
	# ---- Regen, Seitenansicht ueber dem Meer
	await set_weather(&"rain", 1.0)
	var m: Dictionary = await side_measure(surf, sea.x, sea.y)
	var ratio := float(m["same"]) / float(maxi(int(m["tot"]), 1))
	print("METRIC Regen Meer: Streifenpixel unter water_level-0,2 m: neu %d, alt (Wasserkarte aus) %d; oberhalb +0,35 m: %d von %d Pixeln gleich (%.1f %%)" % [m["below_new"], m["below_ref"], m["same"], m["tot"], 100.0 * ratio])
	check("Regen: Streifenpixel unterhalb water_level - 0,2 m = 0 (alte Darstellung zeigt dort >= 100)", int(m["below_new"]) == 0 and int(m["below_ref"]) >= 100, "%d (alt %d)" % [m["below_new"], m["below_ref"]])
	check("Regen: oberhalb water_level + 0,35 m >= 95 %% gleiche Pixel wie vorher", int(m["tot"]) > 500 and ratio >= 0.95, "%.1f %% von %d" % [100.0 * ratio, m["tot"]])
	var bn: Array = m["bands_new"]
	var br: Array = m["bands_ref"]
	var q := []
	for k in 3:
		q.append(float(bn[k]) / float(maxi(int(br[k]), 1)))
	print("METRIC Regen Ausblendband: Anteil gegen alt je Band (+0,25..0,35 / +0,15..0,25 / +0,05..0,15): %.2f / %.2f / %.2f (Pixel neu %s, alt %s)" % [q[0], q[1], q[2], str(bn), str(br)])
	check("Regen: Ausblendband vorhanden (> 0) und monoton abnehmend nach unten", int(br[2]) > 50 and q[2] > 0.0 and q[2] < q[1] and q[1] < q[0], "%.2f / %.2f / %.2f" % [q[0], q[1], q[2]])
	# ---- Schnee, Seitenansicht
	await set_weather(&"snow", 1.0)
	var ms: Dictionary = await side_measure(surf, sea.x, sea.y)
	print("METRIC Schnee Meer: Flockenpixel unter water_level-0,2 m: neu %d, alt %d" % [ms["below_new"], ms["below_ref"]])
	check("Schnee: Flockenpixel unterhalb water_level - 0,2 m = 0 (alt >= 20)", int(ms["below_new"]) == 0 and int(ms["below_ref"]) >= 20, "%d (alt %d)" % [ms["below_new"], ms["below_ref"]])
	# ---- Kamera unter Wasser
	await set_weather(&"rain", 1.0)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 75.0
	cam.near = 0.05
	cam.far = 4000.0
	cam.global_position = Vector3(sea.x, surf - 1.5, sea.y)
	cam.rotation = Vector3(0.1, 0.0, 0.0)
	await frames(4)
	wt._clock = 2.2
	wt.show_precip = false
	var u0: Image = await shot()
	wt.show_precip = true
	var u1: Image = await shot()
	var inst: int = wt._rain_mi.multimesh.visible_instance_count + wt._snow_mi.multimesh.visible_instance_count
	var ud := diff_count(u1, u0, 0, 720, 0, 1280)
	print("METRIC Unter Wasser (Auge %.1f m unter der Flaeche): Instanzen %d, Teilchen %d, veraenderte Pixel %d von %d" % [1.5, inst, wt.particle_count(), ud, 1280 * 720])
	check("Unter Wasser: 0 Niederschlagsinstanzen, Bild gleich dem ohne Regen (<= 0,05 %%)", inst == 0 and wt.particle_count() == 0 and ud <= 460, "%d Instanzen, %d Pixel" % [inst, ud])
	u1.save_png("res://renders/t389_unter_wasser.png")
	# ---- Spritzer: Blick senkrecht auf die Wasserflaeche, mit/ohne Spritzer
	var splash := {}
	for s in [0.3, 1.0]:
		await set_weather(&"rain", s)
		down_cam(sea.x, surf + 2.5, sea.y)
		var tot := 0
		for tt in [1.3, 4.7, 9.1]:
			wt._clock = tt
			prop(wt, "splash_enabled", true)
			var a: Image = await shot()
			prop(wt, "splash_enabled", false)
			var b: Image = await shot()
			prop(wt, "splash_enabled", true)
			tot += diff_count(a, b, 0, 720, 0, 1280)
			if s == 1.0 and tt == 4.7:
				a.save_png("res://renders/t389_spritzer.png")
		splash[s] = tot
	print("METRIC Spritzer-Pixel (Summe aus 3 Zeitpunkten, Blick senkrecht aus 2,5 m): Regen 0,3: %d, Regen 1,0: %d" % [splash[0.3], splash[1.0]])
	check("Spritzer: >= 20 Pixel bei Regen 1,0 und mehr als bei 0,3", int(splash[1.0]) >= 20 and int(splash[1.0]) > int(splash[0.3]), "%d / %d" % [splash[1.0], splash[0.3]])
	# ---- Land: keine Spritzer, keine Veraenderung
	var land := find_land()
	down_cam(land.x, f.height_at(land.x, land.y) + 2.5, land.y)
	await set_weather(&"rain", 1.0)
	var lt := 0
	for tt in [1.3, 4.7]:
		wt._clock = tt
		prop(wt, "splash_enabled", true)
		var a: Image = await shot()
		prop(wt, "splash_enabled", false)
		var b: Image = await shot()
		prop(wt, "splash_enabled", true)
		lt += diff_count(a, b, 0, 720, 0, 1280)
	check("Land: keine Spritzer", lt == 0, "%d Pixel" % lt)
	# ---- Zugefrorener See: Streifen enden an der Eisflaeche, keine Spritzer
	var lake := find_lake()
	check("See mit ganz-See-Quadrat gefunden", not lake.is_empty())
	if not lake.is_empty():
		var lp: Vector2 = lake["pos"]
		var lv: float = lake["level"]
		await set_weather(&"rain", 1.0)
		w.apply_ice(false)
		await frames(4)
		var sp := {}
		for ice in [false, true]:
			w.apply_ice(ice)
			await frames(4)
			down_cam(lp.x, lv + 2.5, lp.y)
			var t2 := 0
			for tt in [1.3, 4.7, 9.1]:
				wt._clock = tt
				prop(wt, "splash_enabled", true)
				var a: Image = await shot()
				prop(wt, "splash_enabled", false)
				var b: Image = await shot()
				prop(wt, "splash_enabled", true)
				t2 += diff_count(a, b, 0, 720, 0, 1280)
			sp[ice] = t2
		print("METRIC See (Pegel %.1f m): Spritzer-Pixel offen %d, zugefroren %d" % [lv, sp[false], sp[true]])
		check("See offen: Spritzer >= 20 Pixel; zugefroren: keine Spritzer", int(sp[false]) >= 20 and int(sp[true]) == 0, "%d / %d" % [sp[false], sp[true]])
		var mi: Dictionary = await side_measure(lv, lp.x, lp.y)   # zugefroren (Eis liegt auf Seehoehe)
		print("METRIC See zugefroren: Streifenpixel unter Eisflaeche-0,2 m: neu %d, alt %d" % [mi["below_new"], mi["below_ref"]])
		check("Zugefroren: Streifen enden an der Eisflaeche (0 Pixel darunter, alt >= 100)", int(mi["below_new"]) == 0 and int(mi["below_ref"]) >= 100, "%d (alt %d)" % [mi["below_new"], mi["below_ref"]])
		w.apply_ice(false)
	# ---- Bildzeit: Wasserlogik an/aus, abwechselnd, Median der Paare
	await set_weather(&"rain", 1.0)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.global_position = Vector3(sea.x, surf + 2.5, sea.y)
	cam.rotation = Vector3(-0.3, 0.0, 0.0)
	wt.clock_running = true
	await frames(6)
	var rs := []
	var on_ms := []
	var off_ms := []
	for k in 7:
		mat_param("sea_level", f.water_level)
		var a: float = await median_ms(15)
		mat_param("sea_level", -1000.0)
		var b: float = await median_ms(15)
		on_ms.append(a)
		off_ms.append(b)
		rs.append(a / b)
	mat_param("sea_level", f.water_level)
	rs.sort()
	print("METRIC Bildzeit Wasserkarte an/aus je Paar %s, Median %.3f" % [str(rs.map(func(v): return snappedf(v, 0.001))), rs[3]])
	check("Bildzeit mit Wasserbegrenzung <= +1 %% (Median von 7 Paaren)", rs[3] <= 1.01, "%.3f" % rs[3])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
