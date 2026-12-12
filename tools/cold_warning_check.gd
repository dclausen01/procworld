extends SceneTree

## T410: Kaeltewarnung. Blauer Rand-Flash alle 2 min in "beissend", 1/4 Herz je 40 s, Thermometer pulsiert beim Stufenwechsel, Option "cold_flash".
## Zeit laeuft von Hand in festen 1/60-s-Schritten (Frost, Flash, Vitals, Thermometer), damit 6 Minuten in Sekunden gehen und die 0,35 s des Flashs
## nicht an der Bildzeit von llvmpipe zerbrechen. Die Bilder kommen aus dem echten, gerenderten Frame (3D an) und werden gegen ein Ruhebild verglichen.
## Gegenprobe: im alten Stand (2960) gibt es keinen Flash und der Schaden kommt nach 20 s.

const DT := 1.0 / 60.0
var fails := 0
var w: Node
var p: Node
var fr
var cf
var badge: Control

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func sky(sd: float, wind: float, kind: StringName = &"clear", hour := 0.0) -> void:
	w.time_of_day.hour = hour
	w.weather.force(kind, 1.0)
	w.weather.forced_wind = wind
	w.weather.wind = wind
	w.weather.force_season(sd)

## Gefuehlt `t` Grad (Nacht, voller Wind), wie in frost_check.
func feel(t: float) -> void:
	var c: float = (t + 3.0 - 10.0 + 0.65 * maxf(p.position.y, 0.0) / 100.0) / 14.0
	sky(1.5 + 12.0 * (PI - asin(c)) / TAU, 1.0)
	await frames(2)
	fr.update()

func shot() -> Image:
	await frames(3)   # (Zeit steht waehrend der Bildvergleiche: Engine.time_scale ~ 0, sonst bewegt sich Himmel/Wasser)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Eine Spielsekunde fortschreiben: alles von Hand.
func step(dt: float) -> void:
	fr.advance(dt)
	if cf != null:
		cf.advance(dt)
	w.vitals.advance(dt)

## Flash-Pixel: im Randband (>= 70 % zum Rand) heller Blauanteil gegenueber dem Ruhebild.
static func norm_edge(x: int, y: int, sz: Vector2i) -> float:
	return maxf(absf(x / float(sz.x) - 0.5), absf(y / float(sz.y) - 0.5)) * 2.0

func edge_blue(a: Image, base: Image) -> Array:
	var sz := a.get_size()
	var n := 0
	var hues := []
	var mid := 0
	var mid_n := 0
	for y in range(0, sz.y, 1):
		for x in range(0, sz.x, 1):
			var e := norm_edge(x, y, sz)
			var c := a.get_pixel(x, y)
			var d := base.get_pixel(x, y)
			if e >= 0.7:
				if c.b - d.b >= 0.04 and (c.b - d.b) > (c.r - d.r) + 0.02:
					n += 1
					hues.append(c.h * 360.0)
			elif e <= 0.45:
				mid_n += 1
				if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > 0.03:
					mid += 1
	hues.sort()
	return [n, hues[hues.size() / 2] if hues.size() > 0 else 0.0, mid / maxf(mid_n, 1) * 100.0]

## Flashes in `secs` Sekunden: [Anzahl, Dauern, Startzeiten]
func run_flashes(secs: float) -> Dictionary:
	var starts := []
	var lens := []
	var was := false
	var t := 0.0
	var begin := 0.0
	var n := int(secs / DT)
	for i in n:
		step(DT)
		t += DT
		var vis: bool = cf != null and cf.rect.visible
		if vis and not was:
			starts.append(t)
			begin = t
		if was and not vis:
			lens.append(t - begin)
		was = vis
	return {"n": starts.size(), "lens": lens, "starts": starts}

func lens_ok(lens: Array) -> bool:
	for l: float in lens:
		if l < 0.30 or l > 0.40:
			return false
	return not lens.is_empty()

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	fr = w.get("frost")
	cf = w.get("cold_flash")
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	p.vegetation = null
	p.set_physics_process(false)
	if fr == null:
		check("Kaeltegrenze vorhanden", false)
		quit(1)
		return
	if cf == null:
		# alter Stand: Schaden misst sich trotzdem (nach 20 s statt 40 s)
		await feel(-6.0)
		w.vitals.restore()
		var full0: int = w.vitals.quarters
		var tt := 0.0
		while w.vitals.quarters == full0 and tt < 80.0:
			fr.advance(DT)
			w.vitals.advance(DT)
			tt += DT
		check("Flash vorhanden (Gegenprobe: alter Stand hat keinen)", false, "kein cold_flash, erstes Viertel nach %.1f s statt 40 s" % tt)
		quit(1)
		return
	fr.set_process(false)
	cf.set_process(false)
	badge = w.ui.get_node("Frost")
	badge.set_process(false)
	PlayerSettings.set_bool("cold_flash", true)
	check("Option \"cold_flash\": Standard an", bool(PlayerSettings.DEFAULTS.get("cold_flash", false)), str(PlayerSettings.DEFAULTS.get("cold_flash")))

	# ---- 1. Flash-Takt in "beissend": 6 Minuten
	await feel(-6.0)
	w.vitals.restore()
	fr._flash = 0.0
	var run := await run_flashes(359.9)
	check("Beissend: in 6 Minuten genau 3 Flashes (+-0)", fr.stage == 3 and run["n"] == 3, "%d Flashes bei %s s, Stufe %d" % [run["n"], str(run["starts"].map(func(x): return snappedf(x, 0.01))), fr.stage])
	check("Jeder Flash dauert 0,30-0,40 s", lens_ok(run["lens"]), str(run["lens"].map(func(x): return snappedf(x, 0.001))))
	var gap_ok: bool = run["starts"].size() >= 2
	var gap_min := 1e9
	for i in range(1, run["starts"].size()):
		gap_min = minf(gap_min, run["starts"][i] - run["starts"][i - 1] - 0.35)
	gap_ok = gap_ok and gap_min >= 100.0
	check("Ruhe zwischen zwei Flashes >= 100 s", gap_ok, "kuerzeste Ruhe %.1f s" % gap_min)

	# ---- 2. Bild: Randpixel blau, Mitte unveraendert, Ruhephase 0
	for res in [Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = res
		sky(4.5, 0.0, &"clear", 12.0)   # Windstille, Mittag: kein Schwanken von Gras und Baeumen zwischen den Bildern
		await frames(12)
		Engine.time_scale = 0.0001
		fr._flash = 1e9   # kein Flash dazwischen
		var base := await shot()
		var rest := await shot()
		var rest_cnt: Array = edge_blue(rest, base)
		# Flash zum Gipfel schieben
		cf.fire()
		cf.advance(cf.FLASH_S * 0.3)
		var peak := await shot()
		var pk: Array = edge_blue(peak, base)
		cf.advance(1.0)
		var after := await shot()
		Engine.time_scale = 1.0
		var aft: Array = edge_blue(after, base)
		check("Bild %dx%d: >= 3000 blaue Randpixel im Flash" % [res.x, res.y], pk[0] >= 3000, "%d Pixel" % pk[0])
		check("Bild %dx%d: Farbton der Randpixel 190-250 Grad (Mitte des Wertebereichs)" % [res.x, res.y], pk[1] >= 190.0 and pk[1] <= 250.0, "Median %.0f Grad" % pk[1])
		check("Bild %dx%d: Bildmitte veraendert sich <= 1 %%" % [res.x, res.y], pk[2] <= 1.0, "%.3f %%" % pk[2])
		check("Bild %dx%d: Ruhephase (vor und nach dem Flash) 0 Pixel" % [res.x, res.y], rest_cnt[0] == 0 and aft[0] == 0, "vorher %d, nachher %d, Mitte %.3f %%" % [rest_cnt[0], aft[0], aft[2]])
		if res.x == 1280:
			peak.save_png("res://docs/bilder/t410_flash_peak.png")
	root.size = Vector2i(1280, 720)

	# ---- 3. Schaden: 1/4 Herz je 40 s, Stopp bei 1/4 auch nach 10 Minuten
	await feel(-6.0)
	w.vitals.restore()
	var full: int = w.vitals.quarters
	fr._bite = 0.0
	var t := 0.0
	var drops := []
	var last: int = full
	while t < 130.0:
		step(DT)
		t += DT
		if w.vitals.quarters < last:
			drops.append(t)
			last = w.vitals.quarters
	var d1: float = drops[0] if drops.size() > 0 else -1.0
	var d2: float = (drops[1] - drops[0]) if drops.size() > 1 else -1.0
	check("Beissend: erstes Viertel nach 40 s (+-2), zweites 40 s spaeter (+-2)", absf(d1 - 40.0) <= 2.0 and absf(d2 - 40.0) <= 2.0, "%.1f s, dann %.1f s (Viertel %d -> %d)" % [d1, d2, full, w.vitals.quarters])
	for i in int(600.0 / DT):
		step(DT)
	check("10 Minuten beissend: Stopp bei 1/4 Herz", w.vitals.quarters == 1, "%d Viertel" % w.vitals.quarters)

	# ---- 4. Stufe kalt: kein Flash, kein Herzverlust
	await feel(-2.0)
	w.vitals.restore()
	fr._flash = 0.0
	var q_cold: int = w.vitals.quarters
	var before_n: int = cf.requested
	var cold_run := await run_flashes(359.9)
	check("Stufe kalt (-2 Grad): 0 Flashes in 6 Minuten, kein Herzverlust", fr.stage == 2 and cold_run["n"] == 0 and cf.requested == before_n and w.vitals.quarters == q_cold, "Stufe %d, %d Flashes, gemeldet %d, Viertel %d von %d" % [fr.stage, cold_run["n"], cf.requested - before_n, w.vitals.quarters, q_cold])

	# ---- 5. Option aus: 0 Flashes, Thermometer bleibt
	await feel(-6.0)
	PlayerSettings.set_bool("cold_flash", false)
	fr._flash = 0.0
	var req0: int = cf.requested
	var shown0: int = cf.flashes
	var off_run := await run_flashes(359.9)
	var req1: int = cf.requested
	badge._process(0.0)
	var badge_text: String = badge.text
	var badge_vis := badge.is_visible_in_tree()
	sky(4.5, 0.0, &"clear", 12.0)   # Windstille fuer den Bildvergleich
	await frames(12)
	Engine.time_scale = 0.0001
	var base2: Image = await shot()
	cf.fire()   # gemeldet, aber nicht gezeigt
	cf.advance(0.1)
	var live: Image = await shot()
	Engine.time_scale = 1.0
	var live_cnt: Array = edge_blue(live, base2)
	check("Option aus: 0 Flashes (3 faellig gemeldet, keiner gezeigt), Thermometer bleibt", off_run["n"] == 0 and req1 - req0 == 3 and cf.flashes == shown0 and live_cnt[0] == 0 and not cf.rect.visible and badge_text != "" and badge_vis, "gezeigt %d, gemeldet %d, Randpixel %d, Thermometer '%s'" % [off_run["n"], req1 - req0, live_cnt[0], badge_text])
	PlayerSettings.set_bool("cold_flash", true)
	cf.advance(1.0)

	# ---- 6. Thermometer pulsiert einmal (0,4 s), Meldung nennt die Folge
	await feel(-2.0)   # kalt
	badge._process(0.0)
	badge.pulse = INF
	badge.scale = Vector2.ONE
	var n0: int = badge.pulses
	await feel(-6.0)   # -> beissend
	var told := false
	badge._process(0.0)
	var pulse_t := 0.0
	var peak_scale := 1.0
	var guard := 0
	while badge.pulse != INF and guard < 200:
		badge._process(DT)
		pulse_t += DT
		peak_scale = maxf(peak_scale, badge.scale.x)
		guard += 1
	for i in 120:
		badge._process(DT)
	check("Thermometer pulsiert beim Stufenwechsel einmal, 0,4 s (+-0,05), danach ruhig", badge.pulses == n0 + 1 and absf(pulse_t - 0.4) <= 0.05 and peak_scale > 1.1 and badge.scale == Vector2.ONE, "%d Puls(e), %.2f s, Spitze x%.2f, danach x%.2f" % [badge.pulses - n0, pulse_t, peak_scale, badge.scale.x])
	await feel(15.0)   # warm: Thermometer weg
	await frames(3)
	fr._note = 0.0
	await feel(-6.0)
	for k in 3:
		await process_frame
	for l in w.find_children("*", "Label", true, false):
		told = told or ((l as Label).is_visible_in_tree() and (l as Label).text.contains("Beissende Kaelte - alle 40 s ein Viertel Herz"))
	check("Meldung nennt die Folge: \"Beissende Kaelte - alle 40 s ein Viertel Herz\"", told)

	# ---- 7. Aufwand: Code je Bild, Bildzeit mit Flash
	await feel(-6.0)
	fr._flash = 1e9
	var u0 := Time.get_ticks_usec()
	for i in 6000:
		step(DT)
	var us := (Time.get_ticks_usec() - u0) / 6000.0
	check("Codeanteil je Bild < 167 us (1 % von 16,7 ms)", us < 167.0, "%.1f us" % us)
	var tot_off := []
	var tot_on := []
	for cyc in 5:
		cf.advance(1.0)
		await frames(1)
		var a := Time.get_ticks_usec()
		await frames(6)
		tot_off.append((Time.get_ticks_usec() - a) / 6000.0)
		cf.fire()
		cf.advance(0.1)
		a = Time.get_ticks_usec()
		for i in 6:
			cf.t = 0.1   # Flash bleibt fuer die Messung stehen
			await process_frame
		tot_on.append((Time.get_ticks_usec() - a) / 6000.0)
	cf.advance(1.0)
	tot_off.sort()
	tot_on.sort()
	var off_ms: float = tot_off[2]
	var on_ms: float = tot_on[2]
	var raw := (on_ms - off_ms) / off_ms * 100.0
	var weighted: float = raw * cf.FLASH_S_REL
	check("Bildzeit im Mittel <= +1 %% (Flash zeigt sich 0,35 s je 120 s)", weighted <= 1.0, "Bild %.0f ms ohne / %.0f ms im Flash (%+.1f %%), gewichtet %+.3f %%" % [off_ms, on_ms, raw, weighted])

	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
