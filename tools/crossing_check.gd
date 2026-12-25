extends SceneTree

## T174 Etappe 2: Ueberfahrt nach Osten zum Nachbarn (1, 0) in der echten Welt (Seed 1337, Welt aus SEG_WORLD). Der Spieler faehrt Bild fuer Bild ueber das Meer
## (Physik steht, die Welt laeuft), jede Bildzeit wird gemessen.
## Proben: (1) 3,5 km vor dem Nachbarland ist die Silhouette sichtbar: >= 200 Pixel ueber dem Horizont (Bild mit gegen ohne Silhouette), <= 2048 Dreiecke.
## (2) Bei 1,2 km ist sie durch die echte Kueste ersetzt: Silhouette aus, Gelaende des Nachbarn haengt in der Welt und zeichnet Pixel; Kacheln grob zuerst,
## Bau-Budget 8 ms je Bild. (3) Der alte Strand steht bis 400 m hinter der Mitte (Blick zurueck vor dem Wechsel: Gelaende zu sehen), danach 0 Pixel
## Geisterkueste (Blick zurueck: ueber dem Horizont nur Himmel, verglichen mit einem Bild ganz ohne Szene). (4) Laengste Bildpause der ganzen Fahrt < 250 ms.
## Render 126 (Silhouette 3,5 km, 1,3 km, echte Kueste 1,2 km, Blick zurueck nach dem Wechsel).
var fails := 0
var w: Node
var sg: Segments
var dt_max := 0.0
var dt_where := ""
var dts: Array[float] = []
var frames_log: Array = []   ## [dt, Segmentcode ms, Ort]
var poll_max := 0.0
var _last := 0
var HZ := 360            ## Horizont-Zeile (Blick waagerecht: halbe Bildhoehe)
const STEP := 25.0       ## m je Bild (schneller als jedes Boot; der Vorbau bekommt so weniger Zeit als im Spiel)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

## Ein Bild laufen lassen und seine Dauer messen.
func tick(where: String) -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	if _last > 0:
		var dt := (now - _last) / 1000.0
		dts.append(dt)
		frames_log.append([dt, float(w.seg_poll_ms), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, where])
		if where != "Silhouette":
			poll_max = maxf(poll_max, float(w.seg_poll_ms))
		if dt > dt_max:
			dt_max = dt
			dt_where = where
	_last = now

## T559: ohne jede Anzeigeebene. _hud_layer allein reicht nicht: die Einblendung FindsBanner (z. B. "Neue Inselaufgabe ...") liegt auf eigener Ebene mitten im Bild,
## und verblasste sie zwischen den beiden Aufnahmen, zaehlte ihre obere Haelfte als rund 6200 Pixel Geisterkueste.
func shot() -> Image:
	for l in root.find_children("*", "CanvasLayer", true, false):
		l.visible = false
	for i in 3:
		await RenderingServer.frame_post_draw
	_last = 0   # Aufnahmen zaehlen nicht als Fahrtbilder
	return root.get_viewport().get_texture().get_image()

## Pixel oberhalb des Horizonts, die sich zwischen zwei Bildern unterscheiden (Summe der Kanaldifferenzen > thr).
## Mittlere Farbe und Rahmen der Pixel, die sich unterscheiden (Bericht).
static func diff_info(a: Image, b: Image, thr := 0.03) -> String:
	var sum := Color(0, 0, 0)
	var sb := Color(0, 0, 0)
	var n := 0
	var r := Rect2i()
	for y in range(0, a.get_height()):
		for x in range(0, a.get_width()):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr:
				sum += ca
				sb += cb
				r = Rect2i(x, y, 1, 1) if n == 0 else r.expand(Vector2i(x, y))
				n += 1
	if n == 0:
		return "keine"
	return "%d Pixel, Rahmen %s, Farbe mit %s, ohne %s" % [n, str(r), str((sum / n)), str((sb / n))]

## Band ueber dem Horizont: 150 Zeilen (~14 Grad) - eine Kueste in >= 1,2 km mit Bergen bis 240 m reicht hoechstens ~11 Grad hoch.
static func diff_above(a: Image, b: Image, thr := 0.03) -> int:
	var hz := a.get_height() / 2
	var n := 0
	for y in range(maxi(hz - 150 * a.get_height() / 720, 0), hz - 3):
		for x in range(0, a.get_width()):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr:
				n += 1
	return n

## Spieler auf das Meer (lokal x, z), Blick nach `yaw` waagerecht.
func at(x: float, z: float, yaw: float) -> void:
	var p: PlayerController = w.player
	p.position = Vector3(x, maxf(w.terrain.height_at(x, z), w.terrain.water_level) + 0.2, z)
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = 0.0
	p.rotation.y = yaw
	p.camera.rotation.x = 0.0

## Standort im Meer mit Abstand `d` zum Land des Nachbarn (1, 0), Sichtlinie zu dessen Mitte ueber offenem Wasser; von Westen her bevorzugt. {pos, yaw}
func clear_spot(d: float) -> Dictionary:
	var c := Vector2(sg.spacing, 0.0)
	var best := {}
	var best_a := INF
	for k in 144:
		var a := PI + (k / 2 + 1) * deg_to_rad(2.5) * (1 if k % 2 == 0 else -1)
		var dir := Vector2(cos(a), sin(a))
		var lo := 0.0
		var hi := sg.spacing * 2.0
		for it in 40:
			var mid := (lo + hi) * 0.5
			if sg.land_dist(c + dir * mid, Vector2i(1, 0)) < d:
				lo = mid
			else:
				hi = mid
		var p := c + dir * hi
		var ok: bool = w.terrain.height_at(p.x, p.y) < w.terrain.water_level - 1.0
		var q := p
		while ok and sg.land_dist(q, Vector2i(1, 0)) > 0.0:
			if w.terrain.height_at(q.x, q.y) > w.terrain.water_level - 1.0 and absf(q.x) <= sg.land_m * 0.5 + 200.0 and absf(q.y) <= sg.land_m * 0.5 + 200.0:
				ok = false
			q += (c - p).normalized() * 25.0
		if ok and absf(a - PI) < best_a:
			best_a = absf(a - PI)
			var v := (c - p).normalized()
			best = {"pos": p, "yaw": atan2(-v.x, -v.y)}
	if best.is_empty():
		best = {"pos": Vector2(sg.spacing - sg.land_m * 0.5 - d, 0.0), "yaw": -PI * 0.5}
	return best

static func status_kb(field: String) -> int:
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	if f == null:
		return -1
	while not f.eof_reached():   # procfs meldet Groesse 0: zeilenweise lesen
		var line := f.get_line()
		if line.begins_with(field + ":"):
			return int(line.split(":")[1].strip_edges().split(" ")[0])
	return -1

static func reset_peak() -> bool:
	var f := FileAccess.open("/proc/self/clear_refs", FileAccess.WRITE)
	if f == null:
		return false
	f.store_string("5")
	f.close()
	return true

func sil_node(key: String) -> MeshInstance3D:
	return sg.sil[key]["node"] if sg.sil.has(key) else null

## Bild mit und ohne einen Knoten (Segments pausiert, damit es die Sichtbarkeit nicht zuruecksetzt).
func toggle_diff(node: Node3D, thr := 0.03) -> Array:
	sg.enabled = false
	var was := node.visible
	node.visible = true
	var on := await shot()
	node.visible = false
	var off := await shot()
	node.visible = was
	sg.enabled = true
	return [diff_above(on, off, thr), on, off]

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	var preset := OS.get_environment("SEG_WORLD") if OS.get_environment("SEG_WORLD") != "" else "klein"
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", preset])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.hand.visible = false
	w._hud_layer.visible = false   # Proben ohne HUD (Questtext oben links rauscht in der 0,01-Schwelle)
	sg = w.segments
	var half: float = sg.spacing * 0.5
	var land_half: float = sg.land_m * 0.5
	var nb_edge := sg.spacing - land_half          # Westkante des Nachbarlands (lokal x)
	# Fahrlinie: eine Zeile z, auf der die eigene Kueste im Osten offenes Wasser hat (freie Sicht zum Nachbarn)
	var zline := 0.0
	for k in 60:
		var z := (k / 2 + 1) * 80.0 * (1 if k % 2 == 0 else -1)
		var open := true
		var x := nb_edge - 3600.0
		while x <= land_half:
			if w.terrain.height_at(x, z) > w.terrain.water_level - 1.0:
				open = false
				break
			x += 20.0
		if open:
			zline = z
			break
	print("INFO Welt %s: Land %.0f m, Abstand %.0f m, Nachbarland ab x = %.0f, Mitte %.0f, Wechsel bei %.0f, Fahrlinie z = %.0f" % [preset, sg.land_m, sg.spacing, nb_edge, half, half + Segments.HYST_M, zline])
	var east := -PI * 0.5
	var west := PI * 0.5
	# ---------------- (1) Silhouette bei 3,5 km: Standort auf dem 3,5-km-Ring um das Nachbarland, im Meer, freie Sicht (die eigene Insel verdeckt nichts)
	var spot := clear_spot(3499.0)
	var x35: float = spot["pos"].x
	var z35: float = spot["pos"].y
	at(x35, z35, spot["yaw"])
	var t0 := Time.get_ticks_msec()
	while sil_node("1_0") == null and Time.get_ticks_msec() - t0 < 60000:
		await tick("Silhouette")
	var sn := sil_node("1_0")
	var tris: int = sg.sil["1_0"].get("tris", -1) if sg.sil.has("1_0") else -1
	var sil_px := -1
	var contrast := -1.0
	var img35: Image = null
	if sn != null:
		await tick("Silhouette")
		var r := await toggle_diff(sn)
		img35 = r[1]
		# Maske: Silhouette kurz rein magenta (unbeleuchtet, ohne Nebel) - gezaehlt wird, was nach dem Tiefentest sichtbar ist
		sg.enabled = false
		var keep := sn.material_override
		var mag := StandardMaterial3D.new()
		mag.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mag.disable_fog = true
		mag.cull_mode = BaseMaterial3D.CULL_DISABLED
		mag.albedo_color = Color(1, 0, 1)
		sn.material_override = mag
		var mask := await shot()
		sn.material_override = keep
		sg.enabled = true
		var hz := mask.get_height() / 2
		var sum := 0.0
		sil_px = 0
		for y in range(hz - 150, hz - 3):
			for x in mask.get_width():
				var c := mask.get_pixel(x, y)
				if c.r > 0.8 and c.b > 0.8 and c.g < 0.25:
					sil_px += 1
					var ca: Color = (r[1] as Image).get_pixel(x, y)
					var cb: Color = (r[2] as Image).get_pixel(x, y)
					sum += absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b)
		contrast = sum / maxf(sil_px, 1.0)
	print("METRIC silhouette 3,5 km: Standort (%.0f, %.0f), Abstand %.0f m, sichtbar %s, %d Dreiecke, %d Pixel ueber dem Horizont (Maske), Kontrast zum Hintergrund %.3f (Summe RGB), Schatten %s" % [
		x35, z35, sg.land_dist(Vector2(x35, z35), Vector2i(1, 0)), str(sn != null and sn.visible), tris, sil_px, contrast, str(sn.cast_shadow) if sn != null else "-"])
	check("Silhouette bei 3,5 km sichtbar: >= 200 Pixel ueber dem Horizont (Maske), deutlich vom Himmel abgesetzt (>= 0,10), hoechstens 2048 Dreiecke, kein Schatten",
		sn != null and sn.visible and sil_px >= 200 and contrast >= 0.10 and tris > 0 and tris <= 2048 and sn.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF, "%d Pixel, Kontrast %.3f, %d Dreiecke" % [sil_px, contrast, tris])
	at(nb_edge - 3600.0, zline, east)
	await tick("Silhouette")
	await tick("Silhouette")
	check("Silhouette jenseits 3,5 km aus (3,6 km)", sn != null and not sn.visible, "")
	# ---------------- Fahrt bis 1,3 km (Vorbau startet bei 1,8 km); Speicher: Spitze der ganzen Fahrt (A voll + B im Vorbau, dann Wechsel)
	var rss_start := status_kb("VmRSS")
	var peak_ok := reset_peak()
	var x := nb_edge - 3500.0
	_last = 0
	var img13: Image = null
	while sg.land_dist(Vector2(x, zline), Vector2i(1, 0)) > 1300.0:
		x += STEP
		at(x, zline, east)
		await tick("Fahrt")
	img13 = await shot()
	print("METRIC vorbau: %s bei %.0f m Abstand" % [sg.prebuild_state(), sg.land_dist(Vector2(x, zline), Vector2i(1, 0))])
	# ---------------- (2) echte Kueste bei 1,2 km
	var wait0 := Time.get_ticks_msec()
	var x12 := nb_edge - 1200.0 + 1.0
	while x < x12:
		x = minf(x + STEP, x12)
		at(x, zline, east)
		await tick("Fahrt")
	while not sg.pre.get("attached", false) and Time.get_ticks_msec() - wait0 < 300000:
		at(x, zline, east)
		await tick("Warten auf Vorbau")
	var waited := (Time.get_ticks_msec() - wait0) / 1000.0
	var attached: bool = sg.pre.get("attached", false)
	print("METRIC vorbau fertig: %s, Thread %.0f ms (im Vorbau gemessen %.0f ms), gewartet bei 1,2 km %.1f s" % [sg.prebuild_state(), sg.prep_ms, float(sg.pre.get("parts", {}).get("ms", -1.0)), waited])
	var terr: HeightField = sg.pre["parts"]["terrain"] if attached else null
	for k in 40:   # Kacheln laden (grob zuerst, Budget)
		await tick("Kueste laedt")
	var real_px := -1
	var img12: Image = null
	if attached:
		var r2 := await toggle_diff(sg.pre["anchor"], 0.01)
		real_px = r2[0]
		img12 = r2[1]
	var sil_off: bool = sn != null and not sn.visible
	var sil_px12 := -1
	if sn != null:
		sg.enabled = false
		var a := await shot()
		sil_px12 = diff_above(a, a)   # Silhouette aus: Bild ohne sie
		var was := sn.visible
		sn.visible = false
		var b := await shot()
		sil_px12 = diff_above(a, b)   # Pixel, die die Silhouette im laufenden Bild noch beitraegt
		sn.visible = was
		sg.enabled = true
	var ch: TerrainChunks = terr.chunks if terr != null else null
	var lods: Dictionary = ch.lod_counts() if ch != null else {}
	print("METRIC kueste 1,2 km: Gelaende eingehaengt %s, %d Pixel echte Kueste (Schwelle 0,01, Nebel 95 %%), Silhouette sichtbar %s, Silhouette-Pixel %d; Kacheln gebaut %d, Stufen %s, laengste Kachel-Aktualisierung %.1f ms (Budget %.0f ms)" % [
		str(attached), real_px, str(not sil_off), sil_px12, ch.tiles_built if ch != null else -1, str(lods), ch.built_ms_max if ch != null else -1.0, Segments.BUILD_MS])
	check("Bei 1,2 km durch die echte Kueste ersetzt: Silhouette aus (0 Pixel), Gelaende des Nachbarn im Bild (> 0 Pixel)", attached and sil_off and sil_px12 == 0 and real_px > 0, "%d / %d" % [sil_px12, real_px])
	if ch != null and ch.lazy:
		check("Kacheln grob zuerst, Bau-Budget 8 ms je Bild (+ hoechstens eine Kachel)", ch.tiles_built > 0 and ch.built_ms_max <= Segments.BUILD_MS + 12.0, "%.1f ms" % ch.built_ms_max)
	# ---------------- (3) alter Strand bis 400 m hinter der Mitte
	var xsw := half + Segments.HYST_M
	while x < xsw - 30.0:
		x = minf(x + STEP, xsw - 30.0)
		at(x, zline, east)
		await tick("Fahrt")
	at(x, zline, west)
	sg.enabled = false
	for k in sg.sil:
		if sg.sil[k]["node"] != null:
			(sg.sil[k]["node"] as Node3D).visible = false
	var back_before := await shot()
	var cam: Camera3D = w.player.camera
	cam.cull_mask = 0
	var sky_before := await shot()
	cam.cull_mask = 0xFFFFF
	sg.enabled = true
	var old_px := diff_above(back_before, sky_before, 0.01)
	print("METRIC alter strand 30 m vor dem Wechsel (Blick zurueck, Silhouetten aus): %d Pixel Gelaende ueber dem Horizont, Segment %s" % [old_px, sg.key_of(sg.cur)])
	check("Alter Strand steht bis 400 m hinter der Mitte (Gegenprobe der Geisterkuesten-Messung: Gelaende sichtbar)", sg.cur == Vector2i.ZERO and old_px > 0, "%d Pixel" % old_px)
	# ---------------- Wechsel (im Fahren)
	_last = 0
	var sw0 := sg.switches
	at(x, zline, east)
	await tick("Fahrt")
	while sg.switches == sw0 and x < xsw + 400.0:
		x += STEP
		at(x, zline, east)
		await tick("Wechsel")
		if sg.switches != sw0:
			x -= sg.spacing
	for k in 20:   # weiter nach B
		x += STEP
		at(x, zline, east)
		await tick("nach dem Wechsel")
	print("METRIC wechsel: Segment %s, im Wechselbild %.1f ms (Segments.switch_to), Schritte %s" % [sg.key_of(sg.cur), sg.last_switch_us / 1000.0, str(w.seg_prof)])
	check("Gewechselt nach (1, 0)", sg.cur == Vector2i(1, 0), sg.key_of(sg.cur))
	var hwm := status_kb("VmHWM")
	print("METRIC speicher ueberfahrt: RSS vor der Fahrt %.1f MB, Spitze bis nach dem Wechsel %.1f MB (%.2fx), jetzt %.1f MB (%s)" % [rss_start / 1024.0, hwm / 1024.0, float(hwm) / float(rss_start), status_kb("VmRSS") / 1024.0, "VmHWM nach clear_refs" if peak_ok else "keine Spitzenmessung"])
	check("RSS-Spitze der Ueberfahrt (Vorbau + Wechsel) hoechstens 1,6x", peak_ok and rss_start > 0 and float(hwm) / float(rss_start) <= 1.6, "%.2fx" % (float(hwm) / float(rss_start)))
	# ---------------- (3b) keine Geisterkueste
	at(x, zline, west)
	sg.enabled = false
	for k in sg.sil:
		if sg.sil[k]["node"] != null:
			(sg.sil[k]["node"] as Node3D).visible = false
	# Gegenproben (PW_PROBE): text = eine Einblendung laeuft waehrend der ersten Aufnahme (muss 0 Pixel bleiben), rest = der Umriss der alten Insel bleibt stehen (muss rot werden)
	var probe := OS.get_environment("PW_PROBE")
	if probe == "text":
		w.finds.notify("Neue Inselaufgabe: Probe mit einer langen Zeile quer ueber das Bild - Belohnung: 3 Stein")
	elif probe == "rest" and sil_node("0_0") != null:
		sil_node("0_0").visible = true
	var back_after := await shot()
	if probe == "text":
		w.finds._process(10.0)
	cam.cull_mask = 0
	var sky_after := await shot()
	cam.cull_mask = 0xFFFFF
	sg.enabled = true
	var ghost := diff_above(back_after, sky_after, 0.01)
	print("INFO geister-pixel (Band ueber dem Horizont): ", diff_info(back_after.get_region(Rect2i(0, HZ - 150, 1280, 147)), sky_after.get_region(Rect2i(0, HZ - 150, 1280, 147)), 0.01))
	print("INFO Einblendungen waehrend der Fahrt: ", w.finds.log)
	var hf := 0
	for c in w.get_children():
		if c is HeightField:
			hf += 1
	await tick("nach dem Wechsel")
	await tick("nach dem Wechsel")
	var back_sil := await shot()
	print("METRIC geisterkueste nach dem Entladen (Blick zurueck, %.0f m vom alten Land, Silhouetten aus): %d Pixel; Hoehenfelder in der Welt %d; Silhouette des alten Segments jetzt: %s" % [
		sg.land_dist(Vector2(x, zline), Vector2i(0, 0)), ghost, hf, str(sg.visible_silhouettes())])
	check("Keine Geisterkueste nach dem Entladen (0 Pixel)", ghost == 0 and hf == 1, "%d Pixel" % ghost)
	# ---------------- (4) Bildpausen
	dts.sort()
	var p99 := dts[int(dts.size() * 0.99)] if not dts.is_empty() else -1.0
	var med: float = dts[dts.size() / 2]
	frames_log.sort_custom(func(a, b): return a[0] > b[0])
	var top := []
	for k in mini(6, frames_log.size()):
		top.append("%.0f ms (Segmentcode %.1f ms, alle Skripte %.0f ms, %s)" % frames_log[k])
	var sw_frames := frames_log.filter(func(f): return f[3] == "Wechsel")
	var sw_dt := 0.0
	var sw_code := 0.0
	for f in sw_frames:
		if f[1] > sw_code:
			sw_code = f[1]
			sw_dt = f[0]
	var procs: Array = frames_log.map(func(f): return f[2])
	procs.sort()
	var by_where := {}
	for f in frames_log:
		var e: Array = by_where.get(f[3], [0, 0.0, 0.0])
		by_where[f[3]] = [e[0] + 1, e[1] + f[0], e[2] + f[2]]
	var wl := []
	for k in by_where:
		wl.append("%s: %d Bilder, Mittel %.0f ms, Skripte %.0f ms" % [k, by_where[k][0], by_where[k][1] / by_where[k][0], by_where[k][2] / by_where[k][0]])
	print("METRIC bildzeiten je Abschnitt: %s; Skripte Median %.0f ms" % ["; ".join(wl), procs[procs.size() / 2]])
	print("METRIC bildzeiten (llvmpipe, 1280x720): %d Bilder, Median %.1f ms, 99 %% %.1f ms; laengste: %s" % [dts.size(), med, p99, "; ".join(top)])
	var after: Array = frames_log.filter(func(f): return f[3] == "nach dem Wechsel").map(func(f): return f[0])
	after.sort()
	var med_after: float = after[after.size() / 2] if not after.is_empty() else med
	print("METRIC wechselbild: %.1f ms gesamt, davon Segmentcode %.1f ms; Bilder danach (gleiche Szene) Median %.1f ms -> Pause durch den Wechsel %.1f ms; ueber dem Gesamtmedian %.1f ms; laengster Segmentcode in einem Fahrtbild %.1f ms" % [
		sw_dt, sw_code, med_after, sw_dt - med_after, sw_dt - med, poll_max])
	check("Laengste Bildpause durch den Segmentcode unter 250 ms (Fahrt mit Vorbau, echter Kueste und Wechsel)", poll_max < 250.0, "%.1f ms" % poll_max)
	check("Wechselbild hoechstens 250 ms laenger als die Bilder danach (gleiche Szene; llvmpipe zeichnet ein Bild hier in ~%.0f ms)" % med_after, sw_dt - med_after < 250.0, "%.1f ms" % (sw_dt - med_after))
	# ---------------- Render 126
	var out := Image.create(1280, 720, false, Image.FORMAT_RGB8)
	var parts := [img35, img13, img12, back_sil]
	for k in 4:
		if parts[k] == null:
			continue
		var im: Image = (parts[k] as Image).duplicate()
		im.convert(Image.FORMAT_RGB8)
		im.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i((k % 2) * 640, (k / 2) * 360))
	out.save_png(ProjectSettings.globalize_path("res://renders/126_ueberfahrt_silhouette%s.png" % ("" if preset == "archipel_gross" else "_" + preset)))
	print("INFO Render renders/126_ueberfahrt_silhouette (3,5 km, 1,3 km, echte Kueste 1,2 km, Blick zurueck nach dem Wechsel)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
