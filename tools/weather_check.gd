extends SceneTree

## T46: Wetter in der echten Szene (Xvfb/Vulkan, llvmpipe). Kennzahlen je Zustand (klar / Regen / Schnee), Bilder,
## Schneedecke, Bildzeit (Median aus 3 x 15 Bildern, 3 Laeufe, Zustaende abwechselnd) und Spielmechanik unter Regen/Schnee.
## Aufruf ueber tools/weather_check.sh. Schreibt renders/31_weather_*.png und renders/32_snow_cover_*.png.
var fails := 0
const LIFT := 30.0   ## T393: Messkamera so hoch ueber den Augen
## T393, Ist-Werte vom 10.12.2026 (Stand 2942, Messkamera ueber den Kronen): Niederschlagspixel Regen 1,80 % / Schnee 0,31 % / klar 0,02 %;
## Helligkeit Gelaende Regen 92 % von klar; Streuung Bergkette klar 0,106, Regen 0,019. Alte Messung (unter einer Baumkrone): 0,31 % / 0,04 %, 98 %, 0,0015.
const GROUND := Rect2i(0, 390, 1280, 330)     ## untere Haelfte: Land und Wasser, kein Himmel
const FAR := Rect2i(450, 400, 500, 160)       ## Bergkette in einigen hundert Metern

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func luma_of(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func mean_luma(img: Image, r: Rect2i) -> float:
	var sum := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			sum += luma_of(img.get_pixel(x, y))
			n += 1
	return sum / float(maxi(n, 1))

func std_luma(img: Image, r: Rect2i) -> float:
	var m := mean_luma(img, r)
	var s := 0.0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var d := luma_of(img.get_pixel(x, y)) - m
			s += d * d
			n += 1
	return sqrt(s / float(maxi(n, 1)))

func diff_frac(a: Image, b: Image) -> float:
	var n := 0
	var tot := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			tot += 1
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.02:
				n += 1
	return float(n) / float(tot)

func white_frac(img: Image, r: Rect2i) -> float:
	var n := 0
	var tot := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			tot += 1
			if minf(c.r, minf(c.g, c.b)) > 0.55 and maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b)) < 0.14:
				n += 1
	return float(n) / float(tot)

func median_frame_ms(n: int) -> float:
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
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	var wt: Weather = w.weather
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	# Wiese mit Fernsicht: flache Stelle, Kamera am Boden, Blick zum Horizont
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-200, 201, 20):
		for ox in range(-200, 201, 20):
			var lo := 1e9
			var hi := -1e9
			for qz in range(-6, 7, 3):
				for qx in range(-6, 7, 3):
					var hh := f.height_at(ox + qx, oz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(s["pos"].x - ox, s["pos"].z - oz).length() < 30.0:
					near_ruin = true
			if hi - lo < best_span and lo > f.water_level + 4.0 and not near_ruin:
				best_span = hi - lo
				best = Vector2(ox, oz)
	player.place_at(best.x, best.y)
	player.yaw = 0.0
	player.pitch = 0.03
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	var eye_cam: Transform3D = player.camera.transform   # Spielansicht, fuer die Kostenmessung wiederherstellen
	player.camera.global_position.y += LIFT   # T393: ueber die Kronen - sonst misst die Pruefung den Baum ueber dem Standort
	await frames(12)   # Zeit steht jetzt: erzwungener Zustand (klar) gilt, Umgebungslicht aus dem Himmel zieht nach
	check("T46 Wetter startet bei stehender Zeit klar", wt.cloud == 0.0 and wt.rain == 0.0 and wt.snow == 0.0 and wt.particle_count() == 0, "cloud %.2f rain %.2f snow %.2f, Teilchen %d" % [wt.cloud, wt.rain, wt.snow, wt.particle_count()])
	var cam_local: Transform3D = eye_cam
	var full := Rect2i(0, 0, 1280, 720)
	var dry := "--trocken" in OS.get_cmdline_user_args()   # T393 Gegenprobe: ueberall klares Wetter (kein Niederschlag) - die drei Wirkungszeilen muessen rot sein
	var imgs := {}
	var info := {}
	for st in [&"clear", &"rain", &"snow"]:
		wt.force(&"clear" if dry else st, 1.0)
		await frames(12)   # Himmel-Umgebungslicht (Radiance-Karte) zieht nach Farbwechseln ueber mehrere Bilder nach
		var img: Image = await shot()
		imgs[st] = img
		img.save_png("res://renders/31_weather_%s.png" % st)
		info[st] = {
			"luma": mean_luma(img, full),
			"far_contrast": 0.0,
			"fog_end": w.env.fog_depth_end,
			"particles": wt.particle_count(),
			"clouds": wt._cloud_mi.visible,
		}
		# Niederschlag aus: Pixelanteil, der durch Striche/Flocken entsteht
		wt.clock_running = false
		wt.show_precip = true
		var still: Image = await shot()
		wt._rain_mat.set_shader_parameter("alpha_scale", 0.0)
		wt._snow_mat.set_shader_parameter("alpha_scale", 0.0)
		var zero: Image = await shot()   # Teilchen vorhanden, aber unsichtbar: zeigt, ob nur ihre Pixel das Bild veraendern
		wt._rain_mat.set_shader_parameter("alpha_scale", 1.0)
		wt._snow_mat.set_shader_parameter("alpha_scale", 1.0)
		wt.show_precip = false
		var noprec: Image = await shot()
		wt.show_precip = true
		print("INFO T46 %s Diagnose: Helligkeit sichtbar %.4f, Teilchen unsichtbar (Alpha 0) %.4f, ohne Teilchen %.4f" % [st, mean_luma(still, full), mean_luma(zero, full), mean_luma(noprec, full)])
		wt.clock_running = true
		info[st]["precip_px"] = diff_frac(still, noprec)
		info[st]["far_contrast"] = std_luma(noprec, FAR)   # ohne Striche/Flocken
		info[st]["ground"] = mean_luma(noprec, GROUND)
		info[st]["luma_with"] = mean_luma(still, full)
		info[st]["luma_without"] = mean_luma(noprec, full)
		if st == &"rain":
			noprec.save_png("res://renders/31_weather_rain_none.png")
			var dimg := Image.create(1280, 720, false, Image.FORMAT_RGB8)
			for yy in 720:
				for xx in 1280:
					var c1 := still.get_pixel(xx, yy)
					var c2 := noprec.get_pixel(xx, yy)
					var dv := clampf((absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b)) * 8.0, 0.0, 1.0)
					dimg.set_pixel(xx, yy, Color(dv, dv, dv))
			dimg.save_png("res://renders/31_weather_rain_diff.png")
		continue
	for st in info:
		print("INFO T46 %s: Helligkeit %.4f, Kontrast Bergkette %.4f, Nebelende %.0f m, Teilchen %d, Wolkenebene %s, Niederschlags-Pixelanteil %.4f, Helligkeit mit/ohne Niederschlag %.4f / %.4f" % [st, info[st]["luma"], info[st]["far_contrast"], info[st]["fog_end"], info[st]["particles"], info[st]["clouds"], info[st]["precip_px"], info[st]["luma_with"], info[st]["luma_without"]])
	var ic: Dictionary = info[&"clear"]
	var ir: Dictionary = info[&"rain"]
	var isn: Dictionary = info[&"snow"]
	check("T46 Teilchen: klar 0, Regen > 0, Schnee > 0", ic["particles"] == 0 and ir["particles"] > 0 and isn["particles"] > 0, "%d / %d / %d" % [ic["particles"], ir["particles"], isn["particles"]])
	check("T393 Niederschlag im Bild sichtbar (Pixelanteil Regen > 0,2 %, Schnee > 0,1 %, klar < 0,05 %)", ir["precip_px"] > 0.002 and isn["precip_px"] > 0.001 and ic["precip_px"] < 0.0005, "klar %.4f, Regen %.4f, Schnee %.4f" % [ic["precip_px"], ir["precip_px"], isn["precip_px"]])
	check("T393 Regen macht das Gelaende dunkler (>= 2 % gegenueber klar)", ir["ground"] <= 0.98 * ic["ground"], "%.4f gegen %.4f (%.1f %%)" % [ir["ground"], ic["ground"], 100.0 * ir["ground"] / ic["ground"]])
	check("T46 Sichtweite Regen < Schnee < klar", ir["fog_end"] < isn["fog_end"] and isn["fog_end"] < ic["fog_end"], "%.0f < %.0f < %.0f m" % [ir["fog_end"], isn["fog_end"], ic["fog_end"]])
	check("T393 Regen nimmt der Ferne den Kontrast (Streuung hoechstens halb so gross wie klar)", ir["far_contrast"] <= 0.5 * ic["far_contrast"], "%.4f gegen %.4f" % [ir["far_contrast"], ic["far_contrast"]])
	if dry:
		quit(1 if fails > 0 else 0)
		return
	var d_cr := diff_frac(imgs[&"clear"], imgs[&"rain"])
	var d_cs := diff_frac(imgs[&"clear"], imgs[&"snow"])
	check("T46 Bilder klar/Regen und klar/Schnee deutlich verschieden (> 5 % der Pixel)", d_cr > 0.05 and d_cs > 0.05, "klar-Regen %.1f %%, klar-Schnee %.1f %%" % [100.0 * d_cr, 100.0 * d_cs])
	# Schneedecke: dieselbe Wiese bei 0 / 0,5 / 1,0
	wt.force(&"clear")
	var whites := []
	player.camera.global_position = Vector3(best.x, f.height_at(best.x, best.y) + 14.0, best.y + 10.0)
	player.camera.look_at(Vector3(best.x, f.height_at(best.x, best.y), best.y - 14.0))
	for c in [0.0, 0.5, 1.0]:
		wt.set_cover(c)
		var img: Image = await shot()
		img.save_png("res://renders/32_snow_cover_%d.png" % int(c * 100.0))
		whites.append(white_frac(img, Rect2i(0, 300, 1280, 420)))
	check("T46 Schneedecke: Weissanteil steigt mit snow_cover", whites[0] < whites[1] and whites[1] < whites[2] and whites[2] > whites[0] + 0.2, "0 / 0,5 / 1,0: %.3f / %.3f / %.3f" % [whites[0], whites[1], whites[2]])
	wt.set_cover(0.0)
	# Spielmechanik unter Wetter: Ernte und Bau liefern in jedem Zustand dasselbe
	var res := {}
	for st in [&"clear", &"rain", &"snow"]:
		wt.force(st, 1.0)
		await frames(2)
		w.inventory.items = {&"wood": 10}
		var g: Gathering = w.gathering
		var id := -1
		for k in g.kinds.size():
			if g.kinds[k] == &"wood" and g.regrow_at[k] <= 0.0 and Vector2(g.positions[k].x - best.x, g.positions[k].z - best.y).length() < 100.0:
				id = k
				break
		var hv := g.harvest(g.positions[id]) if id >= 0 else -1
		var wood_after_harvest: int = w.inventory.count(&"wood")
		var bx := best.x + 40.0
		var bz := best.y + 40.0 + (0.0 if st == &"clear" else (8.0 if st == &"rain" else 16.0))
		var uid: int = w.builder.place(&"floor", Vector3(bx, f.height_at(bx, bz), bz), 0)
		var ok_build: bool = uid > 0
		var wood_after_build: int = w.inventory.count(&"wood")
		var removed: bool = w.builder.remove(uid)
		res[st] = [hv >= 0, wood_after_harvest - 10, ok_build, wood_after_build - wood_after_harvest, removed, w.inventory.count(&"wood") - wood_after_harvest]
	check("T46 Ernte, Bauen, Abriss unter Regen/Schnee wie bei klar", res[&"rain"] == res[&"clear"] and res[&"snow"] == res[&"clear"] and res[&"clear"][0] and res[&"clear"][2], str(res))
	# Kosten: Bildzeit (Median aus 15 Bildern), 3 Laeufe, Zustaende abwechselnd; Kamera wie bei den Kennzahlen
	player.place_at(best.x, best.y)
	player.camera.transform = cam_local
	var ms := {&"clear": [], &"rain": [], &"snow": []}
	for run in 3:
		for st in [&"clear", &"rain", &"snow"]:
			wt.force(st, 1.0)
			await frames(4)
			(ms[st] as Array).append(await median_frame_ms(15))
	var mean_ms := {}
	for st in ms:
		var s := 0.0
		for v in ms[st]:
			s += v
		mean_ms[st] = s / 3.0
		print("INFO T46 Bildzeit %s: Laeufe %s ms, Mittel %.1f ms" % [st, str((ms[st] as Array).map(func(v): return snappedf(v, 0.1))), mean_ms[st]])
	var r_rain: float = mean_ms[&"rain"] / mean_ms[&"clear"]
	var r_snow: float = mean_ms[&"snow"] / mean_ms[&"clear"]
	check("T46 Bildzeit im Regen hoechstens +30 % gegenueber klar (llvmpipe)", r_rain <= 1.30, "Regen %.1f ms gegen klar %.1f ms (%+.1f %%)" % [mean_ms[&"rain"], mean_ms[&"clear"], 100.0 * (r_rain - 1.0)])
	check("T46 Bildzeit im Schnee hoechstens +30 % gegenueber klar", r_snow <= 1.30, "Schnee %.1f ms gegen klar %.1f ms (%+.1f %%)" % [mean_ms[&"snow"], mean_ms[&"clear"], 100.0 * (r_snow - 1.0)])
	# Wetter laeuft mit der Zeit: Zeit anschalten, deterministisch aus dem Seed
	wt.follow_time = true
	w.time_of_day.hours_per_second = 0.0
	var seed_v: int = w.config.world_seed
	var kinds := {}
	for k in 120:
		kinds[Weather.kind_of(Weather.at(seed_v, float(k) * Weather.SEG_H + 3.0))] = true
	# Lebendtest: Zeit laeuft, Weather folgt dem Modell, Schneedecke waechst in einem Schneeabschnitt
	var snow_k := -1
	for k in range(4, 2000):
		if Weather.at(seed_v, float(k) * Weather.SEG_H + 3.0)["snow"] > 0.6:   # T47: Schnee entscheidet die Temperatur, also ein Wintersegment
			snow_k = k
			break
	check("T46 Seed hat einen Schneeabschnitt (Lebendtest)", snow_k > 0, "Abschnitt %d" % snow_k)
	w.time_of_day.day = int(floor(float(snow_k) * Weather.SEG_H / 24.0))
	w.time_of_day.hour = float(snow_k) * Weather.SEG_H - float(w.time_of_day.day) * 24.0 + 1.2
	wt.follow_time = true
	wt.set_cover(0.0)
	w.time_of_day.hours_per_second = 2.0
	var th0: float = w.time_of_day.total_hours()
	await frames(4)
	var th1: float = w.time_of_day.total_hours()
	w.time_of_day.hours_per_second = 0.0
	var model := Weather.at(seed_v, th1)
	check("T46 Zeit laeuft, Weather folgt dem Modell", th1 > th0 + 1.0 and absf(wt.snow - model["snow"]) < 0.25 and wt.snow > 0.5, "Spielzeit %.2f -> %.2f h, snow %.2f (Modell bei Ende %.2f)" % [th0, th1, wt.snow, model["snow"]])
	check("T46 Schneedecke waechst mit laufender Zeit", wt.snow_cover > 0.3, "snow_cover %.2f nach %.1f Spielstunden" % [wt.snow_cover, th1 - th0])
	check("T46 Seed der Welt liefert alle vier Zustaende in 30 Tagen", kinds.size() == 4, str(kinds.keys()))
	quit(1 if fails > 0 else 0)
