extends SceneTree

## T80: Schneefreie Flecken im Winter. Draufsicht (Ortho, 0,5 m je Pixel) auf Gebirge, Schneedecke 1, Winter. Gelaende-Shader im Debugmodus 3 (RGB = Schneeanteil,
## Normale.y, Hoehe ueber Wasser/100), also ohne Licht und Nebel. Gemessen auf Landpixeln mit Hang < 53 Grad (Normale.y >= 0,60): Anteil schneefrei (Schnee < 0,5), zusammenhaengende
## schneefreie Flaechen (>= 20 Pixel) mit mittlerer Kantenlaenge, Uebergangsbreite (10-90 % des Schneeanteils entlang von Zeilen), vor (snow_legacy) und nach T80, bei Schneedecke 1,0 / 0,85 / 0,7.
## Schreibt renders/62_snow_patches_before.png und 62_snow_patches_after.png (normale Bilder aus derselben Pose). Aufruf ueber tools/snow_patch_check.sh.
var fails := 0
const MPP := 0.5

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

## {free_share, patches, mean_edge_m, mean_area_m2, width_m (Median), n_edges}
func analyse(img: Image) -> Dictionary:
	var w := img.get_width()
	var h := img.get_height()
	var snow := PackedFloat32Array()
	var ok_px := PackedByteArray()
	snow.resize(w * h)
	ok_px.resize(w * h)
	var land := 0
	var free := 0
	for y in h:
		for x in w:
			var c := img.get_pixel(x, y)
			snow[y * w + x] = c.r
			var above := c.b * 100.0
			var is_land := above > 8.0 and c.g > 0.01   # mindestens 8 m ueber Wasser, Normale vorhanden (Gelaende)
			if is_land and c.g >= 0.60:
				ok_px[y * w + x] = 1
				land += 1
				if c.r < 0.5:
					free += 1
	# zusammenhaengende schneefreie Flaechen (4er-Nachbarschaft) unter den auswertbaren Pixeln
	var seen := PackedByteArray()
	seen.resize(w * h)
	var patches := 0
	var edge_total := 0
	var area_total := 0
	for y in h:
		for x in w:
			var k := y * w + x
			if seen[k] != 0 or ok_px[k] == 0 or snow[k] >= 0.5:
				continue
			var stack := [k]
			seen[k] = 1
			var area := 0
			var edge := 0
			while not stack.is_empty():
				var q: int = stack.pop_back()
				area += 1
				var qx := q % w
				var qy := q / w
				for d in [[1, 0], [-1, 0], [0, 1], [0, -1]]:
					var nx: int = qx + d[0]
					var ny: int = qy + d[1]
					if nx < 0 or ny < 0 or nx >= w or ny >= h:
						continue
					var nk := ny * w + nx
					if ok_px[nk] != 0 and snow[nk] < 0.5:
						if seen[nk] == 0:
							seen[nk] = 1
							stack.append(nk)
					elif ok_px[nk] != 0:
						edge += 1   # Grenze zu Schnee
			if area >= 20:
				patches += 1
				edge_total += edge
				area_total += area
	# Uebergangsbreite: entlang jeder Zeile Stellen, an denen der Schneeanteil von < 0,1 auf > 0,9 (oder umgekehrt) monoton laeuft
	var widths: Array[float] = []
	for y in range(0, h, 3):
		var x := 1
		while x < w - 1:
			var a := snow[y * w + x]
			if ok_px[y * w + x] != 0 and (a < 0.1 or a > 0.9):
				var from_low := a < 0.1
				var x2 := x + 1
				var mono := true
				while x2 < w and ok_px[y * w + x2] != 0:
					var b := snow[y * w + x2]
					if (from_low and b > 0.9) or (not from_low and b < 0.1):
						break
					if (from_low and b < snow[y * w + x2 - 1] - 0.05) or (not from_low and b > snow[y * w + x2 - 1] + 0.05):
						mono = false
					if from_low and b < 0.1 and x2 > x + 60:
						break
					x2 += 1
					if x2 - x > 120:
						break
				if x2 < w and ok_px[y * w + x2] != 0 and mono and x2 - x < 120:
					var b2 := snow[y * w + x2]
					if (from_low and b2 > 0.9) or (not from_low and b2 < 0.1):
						widths.append(float(x2 - x) * MPP)
				x = x2 if x2 > x else x + 1
			else:
				x += 1
	widths.sort()
	var med := widths[widths.size() / 2] if not widths.is_empty() else 0.0
	return {"free_share": float(free) / maxf(float(land), 1.0), "land": land, "patches": patches, "mean_edge_m": float(edge_total) * MPP / maxf(float(patches), 1.0),
		"mean_area_m2": float(area_total) * MPP * MPP / maxf(float(patches), 1.0), "width_m": med, "n_edges": widths.size()}

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	w.flowers.visible = false
	w.vegetation.visible = false
	var f: HeightField = w.terrain
	var wt: Weather = w.weather
	wt.force_season(Seasons.mid(3))
	wt.set_cover(1.0)
	wt.clock_running = false
	var tm: ShaderMaterial = f.terrain_material
	# Gebirgsausschnitt (640 x 360 m, ganz im Gelaende) ohne Seen (Seebetten und -raender tragen eigene Faerbung): hoechste mittlere Hoehe unter den seefreien Fenstern
	var peak := Vector2.ZERO
	var best := -1.0
	var n := f.config.resolution
	for wy in range(-330 + 180, 330 - 180 + 1, 40):
		for wx in range(-330 + 320, 330 - 320 + 1, 40):
			var lakes := 0
			var hsum := 0.0
			var cnt := 0
			var hmax := 0.0
			for gz in range(wy - 190, wy + 191, 10):
				for gx in range(wx - 330, wx + 331, 10):
					var ii := clampi(roundi(float(gx) / f.cell + n * 0.5), 0, n - 1)
					var jj := clampi(roundi(float(gz) / f.cell + n * 0.5), 0, n - 1)
					if f.lake_map.lake_id[jj * n + ii] >= 0 or f.heights[jj * n + ii] <= f.water_level + 1.0:
						lakes += 1
					hsum += f.heights[jj * n + ii]
					hmax = maxf(hmax, f.heights[jj * n + ii])
					cnt += 1
			if hsum / cnt > best:
				best = hsum / cnt
				peak = Vector2(wx, wy)
	print("INFO T80 Ausschnitt um %s, mittlere Hoehe %.0f m, seefrei" % [str(peak), best])
	var cam: Camera3D = w.player.camera
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 360.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.far = 4000.0
	cam.global_position = Vector3(peak.x, 600.0, peak.y)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	w.env.fog_enabled = false
	w.env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	w.env.adjustment_enabled = false
	w.env.glow_enabled = false
	print("INFO T80 Zustand: snow_cover %.2f, Shader %s, season_snow_line %s" % [wt.snow_cover, str(tm.get_shader_parameter("snow_cover")), str(tm.get_shader_parameter("season_snow_line"))])
	w.water.visible = false   # Wasser- und Seeflaechen blenden sonst ueber das Debugbild
	w.lakes_node.visible = false
	var res := {}
	for cover in [1.0, 0.85, 0.7]:
		wt.set_cover(cover)
		for tag in ["before", "after"]:
			tm.set_shader_parameter("snow_legacy", tag == "before")
			tm.set_shader_parameter("debug_mode", 3)
			await frames(5)
			var dbg: Image = root.get_viewport().get_texture().get_image()
			if cover == 0.85:
				dbg.save_png("res://renders/62_debug_%s.png" % tag)
			res["%s_%.2f" % [tag, cover]] = analyse(dbg)
			tm.set_shader_parameter("debug_mode", 0)
	wt.set_cover(0.85)
	# normale Bilder aus einer Schraegpose (gleiche Pose fuer vorher/nachher)
	cam.projection = Camera3D.PROJECTION_PERSPECTIVE
	cam.fov = 70.0
	w.env.fog_enabled = true
	w.env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	w.vegetation.visible = true
	cam.global_position = Vector3(peak.x - 140.0, best + 80.0, peak.y + 160.0)
	cam.look_at(Vector3(peak.x, best, peak.y))
	for tag in ["before", "after"]:
		tm.set_shader_parameter("snow_legacy", tag == "before")
		await frames(5)
		root.get_viewport().get_texture().get_image().save_png("res://renders/62_snow_patches_%s.png" % tag)
	for key in res:
		var r: Dictionary = res[key]
		print("INFO T80 %s: Landpixel (Hang < 53 Grad) %d, schneefrei %.2f %%, %d schneefreie Flaechen (>= 20 px), mittlere Kantenlaenge %.0f m, mittlere Flaeche %.0f m2, Uebergangsbreite Median %.1f m (%d Kanten)" % [key, r["land"], r["free_share"] * 100.0, r["patches"], r["mean_edge_m"], r["mean_area_m2"], r["width_m"], r["n_edges"]])
	for cover in ["1.00", "0.85", "0.70"]:
		var bb: Dictionary = res["before_" + cover]
		var aa: Dictionary = res["after_" + cover]
		check("T80 Schneedecke %s: Uebergangsbreite nachher mindestens 3 m" % cover, aa["width_m"] >= 3.0, "%.1f m (vorher %.1f m)" % [aa["width_m"], bb["width_m"]])
		check("T80 Schneedecke %s: unter 53 Grad hoechstens 2 %% schneefrei (nachher)" % cover, aa["free_share"] <= 0.02, "%.2f %% (vorher %.2f %%)" % [aa["free_share"] * 100.0, bb["free_share"] * 100.0])
	check("T80 vorher waren die Kanten hart (Median < 3 m bei Decke 0,7)", res["before_0.70"]["width_m"] < 3.0, "%.1f m" % res["before_0.70"]["width_m"])
	quit(1 if fails > 0 else 0)
