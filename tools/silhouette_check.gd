extends SceneTree

## T174 Etappe 2, Nachtrag: visuelle Abnahme der Silhouette (Seed 1337, Welt aus SEG_WORLD, Vorgabe 10 km). Zwei Laeufe (silhouette_check.sh):
## SIL_MODE=render (Vulkan/llvmpipe, 1280x720) - Pixelproben und Renders; SIL_MODE=timing (--headless, ohne Rasterung) - Bildzeit dt je Bild ueber die Ueberfahrt.
## Proben (Nachtrag): (1) 3,5 km: Bilddifferenz mit/ohne Silhouette >= 200 Pixel (dazu Maske: wirklich sichtbare Silhouetten-Pixel); Dreiecke aus dem Mesh <= 2048.
## (2) 1,2 km: echte Kueste steht, Differenz zur Szene ohne Silhouette 0 Pixel. (3) Geisterkueste 0 Pixel Differenz zur leeren See: (a) Nachbar entladen (zurueck
## auf 4 km, Vorbau verworfen), Gegenprobe bei 3,5 km; (b) nach dem Wechsel Blick zurueck auf das alte Segment (Silhouetten aus). (4) dt je Bild, laengste Pause
## waehrend des Wechsels < 250 ms. Renders 129_silhouette (3,5 km) und 130_kueste_echt (1,2 km).
var fails := 0
var w: Node
var sg: Segments
var mode := "render"
var dts: Array = []          ## [dt ms, Ort, Segmentcode ms]
var _last := 0
const STEP := 25.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func tick(where: String) -> void:
	await process_frame
	var now := Time.get_ticks_usec()
	if _last > 0:
		dts.append([(now - _last) / 1000.0, where, float(w.seg_poll_ms)])
	_last = now

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	_last = 0   # Aufnahmen zaehlen nicht als Fahrtbilder
	return root.get_viewport().get_texture().get_image()

## Pixel im Band 150 Zeilen ueber dem Horizont (Blick waagerecht: Horizont = halbe Bildhoehe), die sich um mehr als thr (Summe RGB) unterscheiden.
static func diff_band(a: Image, b: Image, thr := 0.03) -> int:
	var hz := a.get_height() / 2
	var n := 0
	for y in range(hz - 150, hz - 3):
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr:
				n += 1
	return n

func at(x: float, z: float, yaw: float) -> void:
	var p: PlayerController = w.player
	p.position = Vector3(x, maxf(w.terrain.height_at(x, z), w.terrain.water_level) + 0.2, z)
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.pitch = 0.0
	p.rotation.y = yaw
	p.camera.rotation.x = 0.0

func sil_node(key: String) -> MeshInstance3D:
	return sg.sil[key]["node"] if sg.sil.has(key) else null

## Bild mit pausiertem Segments-Knoten (er setzt sonst die Sichtbarkeit zurueck); `hide` wird fuer die Aufnahme ausgeblendet.
func shot_without(hide: Array) -> Image:
	sg.enabled = false
	var was := []
	for n in hide:
		was.append((n as Node3D).visible)
		(n as Node3D).visible = false
	var img := await shot()
	for k in hide.size():
		(hide[k] as Node3D).visible = was[k]
	sg.enabled = true
	return img

## "Leere See": dieselbe Ansicht, nur Meer, Himmel, Licht (alle anderen 3D-Knoten der Welt und alle Silhouetten/Vorbauten ausgeblendet).
func empty_sea() -> Image:
	var hide := []
	for c in w.get_children():
		if c is Node3D and c.visible and not (c.name in ["Water", "Player"]) and not (c is Light3D) and not (c is Camera3D):
			hide.append(c)
	for c in sg.get_children():
		if c is Node3D and c.visible:
			hide.append(c)
	return await shot_without(hide)

## Inhalt des eigenen Segments (fuer die Geisterkuesten-Probe ausgeblendet: uebrig bleibt nur, was vom Nachbarn noch in der Szene waere).
func home_nodes() -> Array:
	var out := []
	for n in [w.terrain, w.vegetation, w.flowers, w.lakes_node, w.creatures, w.wildlife, w.ponies, w.pois, w.summit, w.windstone, w.builder, w.boats, w.loot, w.glider]:
		if n != null and is_instance_valid(n) and n is Node3D:
			out.append(n)
	for k in ["Caves", "Livestock", "WildGrain", "Herbs", "IslandGoods", "Villagers", "Cat", "Dog", "Donkey", "SmokePlume"]:   # T559: spaeter dazugekommen; Getreide (92 Pixel), Hoehle, Hund und Esel (8) galten als Geisterkueste
		var n: Node = w.get_node_or_null(k)
		if n is Node3D:
			out.append(n)
	return out

## Lokales x auf der Linie z mit Abstand d zum Nachbarland (westlich davon).
func x_at_dist(d: float, z: float) -> float:
	var dz := maxf(absf(z) - sg.land_m * 0.5, 0.0)
	return sg.spacing - sg.land_m * 0.5 - sqrt(maxf(d * d - dz * dz, 0.0))

func all_silhouettes() -> Array:
	var out := []
	for k in sg.sil:
		if sg.sil[k]["node"] != null:
			out.append(sg.sil[k]["node"])
	return out

## Standort im Meer mit Abstand d zum Land des Nachbarn (1, 0), freie Sicht zu dessen Mitte; von Westen her bevorzugt. {pos, yaw}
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
			var m := (lo + hi) * 0.5
			if sg.land_dist(c + dir * m, Vector2i(1, 0)) < d:
				lo = m
			else:
				hi = m
		var p := c + dir * lo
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
	return best

## Fahrt Bild fuer Bild von x bis x_to auf der Linie z (Blick yaw), dt je Bild.
func drive(x: float, x_to: float, z: float, yaw: float, where: String) -> float:
	var s := signf(x_to - x)
	while (x_to - x) * s > 0.0:
		x = x + s * minf(STEP, absf(x_to - x))
		at(x, z, yaw)
		await tick(where)
	return x

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	mode = OS.get_environment("SIL_MODE") if OS.get_environment("SIL_MODE") != "" else "render"
	var preset := OS.get_environment("SEG_WORLD") if OS.get_environment("SEG_WORLD") != "" else "archipel_gross"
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
	w._hud_layer.visible = false
	w.finds.visible = false
	sg = w.segments
	var rendering := mode == "render"
	var spot := clear_spot(3499.0)
	var zl: float = spot["pos"].y
	var yaw: float = spot["yaw"]
	var nb_edge := sg.spacing - sg.land_m * 0.5
	# Fahrlinie: ab dem 3,5-km-Standort geradeaus nach Osten (gleiches z)
	var x: float = spot["pos"].x
	print("INFO Lauf %s, Welt %s: Abstand %.0f m, Nachbarland ab x = %.0f, Mitte %.0f, Wechsel bei %.0f; Standort 3,5 km (%.0f, %.0f)" % [mode, preset, sg.spacing, nb_edge, sg.spacing * 0.5, sg.spacing * 0.5 + Segments.HYST_M, x, zl])
	at(x, zl, yaw)
	var t0 := Time.get_ticks_msec()
	while sil_node("1_0") == null and Time.get_ticks_msec() - t0 < 60000:
		await tick("Silhouette laedt")
	var sn := sil_node("1_0")
	var tris := (sn.mesh as ArrayMesh).surface_get_array_index_len(0) / 3 if sn != null else -1
	check("Dreiecke der Silhouette aus dem Mesh hoechstens 2048", tris > 0 and tris <= 2048, "%d" % tris)
	if rendering:
		await tick("Silhouette")
		# (1) Sichtbarkeit bei 3,5 km
		var img_on := await shot_without([])
		var img_off := await shot_without([sn])
		var px35 := diff_band(img_on, img_off)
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
		var vis := 0
		var hz := mask.get_height() / 2
		for y in range(hz - 150, hz - 3):
			for xx in mask.get_width():
				var c := mask.get_pixel(xx, y)
				if c.r > 0.8 and c.b > 0.8 and c.g < 0.25:
					vis += 1
		var sea35 := await empty_sea()
		var g35 := diff_band(await shot_without(home_nodes()), sea35, 0.01)
		print("METRIC 3,5 km: Abstand %.0f m, Bilddifferenz mit/ohne Silhouette %d Pixel, davon sichtbare Silhouette (Maske) %d Pixel; gegen leere See %d Pixel (Gegenprobe Geisterkueste)" % [
			sg.land_dist(Vector2(x, zl), Vector2i(1, 0)), px35, vis, g35])
		print("INFO Geisterkuesten-Probe: Bild mit ausgeblendetem eigenem Segment gegen die leere See - gezaehlt wird nur, was vom Nachbarn (Silhouette, Vorbau) in der Szene ist")
		check("Silhouette bei 3,5 km: Bilddifferenz mit/ohne >= 200 Pixel (und >= 200 wirklich sichtbare Silhouetten-Pixel)", px35 >= 200 and vis >= 200, "%d / %d" % [px35, vis])
		check("Gegenprobe der Geisterkuesten-Messung: bei 3,5 km unterscheidet sich das Bild von der leeren See", g35 >= 200, "%d Pixel" % g35)
		img_on.save_png(ProjectSettings.globalize_path("res://renders/129_silhouette%s.png" % ("" if preset == "archipel_gross" else "_" + preset)))
	# Fahrt bis 1,2 km (Vorbau ab 1,8 km), dort auf die echte Kueste warten
	_last = 0
	x = await drive(x, x_at_dist(1199.0, zl), zl, yaw, "Fahrt")
	var tw := Time.get_ticks_msec()
	while not sg.pre.get("attached", false) and Time.get_ticks_msec() - tw < 400000:
		await tick("Warten auf Vorbau")
	for k in 30:
		await tick("Kueste laedt")
	var attached: bool = sg.pre.get("attached", false)
	print("METRIC vorbau: %s, %.1f s bei 1,2 km gewartet, Thread %.0f ms" % [sg.prebuild_state(), (Time.get_ticks_msec() - tw) / 1000.0, sg.prep_ms])
	if rendering:
		# (2) Ersetzen bei 1,2 km
		var img_real := await shot_without([])
		var img_nosil := await shot_without(all_silhouettes())
		var px12 := diff_band(img_real, img_nosil)
		var img_noreal: Image = await shot_without([sg.pre["anchor"]]) if attached else img_real
		var real := diff_band(img_real, img_noreal, 0.01)
		print("METRIC 1,2 km: echte Kueste eingehaengt %s, Silhouette sichtbar %s; Differenz zur Szene ohne Silhouette %d Pixel; die echte Kueste selbst %d Pixel (Schwelle 0,01, Nebel ~95 %%)" % [
			str(attached), str(sn.visible), px12, real])
		check("Bei 1,2 km steht die echte Kueste, Differenz zur Szene ohne Silhouette 0 Pixel", attached and not sn.visible and px12 == 0 and real > 0, "%d Pixel (Kueste %d)" % [px12, real])
		img_real.save_png(ProjectSettings.globalize_path("res://renders/130_kueste_echt%s.png" % ("" if preset == "archipel_gross" else "_" + preset)))
		# (3a) Nachbar entladen: zurueck auf 4 km (Vorbau verworfen, Silhouette aus), Blick zum Nachbarn
		var x4 := x_at_dist(4000.0, zl)
		at(x4, zl, yaw)
		for k in 6:
			await tick("zurueck")
		var gone := sg.pre.is_empty()
		var img_far := await shot_without(home_nodes())
		var sea_far := await empty_sea()
		var g4 := diff_band(img_far, sea_far, 0.01)
		print("METRIC geisterkueste (a) Nachbar entladen, 4 km: Vorbau verworfen %s, Silhouette sichtbar %s, Differenz zur leeren See %d Pixel" % [str(gone), str(sn.visible), g4])
		check("Geisterkueste nach dem Entladen des Nachbarn: 0 Pixel Differenz zur leeren See", gone and g4 == 0, "%d Pixel" % g4)
		x = x4
		_last = 0
		x = await drive(x, x_at_dist(1199.0, zl), zl, yaw, "Fahrt")
		tw = Time.get_ticks_msec()
		while not sg.pre.get("attached", false) and Time.get_ticks_msec() - tw < 400000:
			await tick("Warten auf Vorbau")
	# (4) Wechsel im Fahren, dt je Bild
	var sw0 := sg.switches
	var xsw := sg.spacing * 0.5 + Segments.HYST_M
	x = await drive(x, xsw - 100.0, zl, yaw, "Fahrt")
	var i_switch := -1
	while sg.switches == sw0 and x < xsw + 400.0:
		x += STEP
		at(x, zl, yaw)
		await tick("Fahrt")
		if sg.switches != sw0:
			x -= sg.spacing
			i_switch = dts.size() - 1
	for k in 20:
		x += STEP
		at(x, zl, yaw)
		await tick("nach dem Wechsel")
	check("Gewechselt nach (1, 0)", sg.cur == Vector2i(1, 0), sg.key_of(sg.cur))
	var win := dts.slice(maxi(i_switch - 5, 0), mini(i_switch + 6, dts.size()))
	var win_max := 0.0
	var seq := []
	for e in win:
		win_max = maxf(win_max, e[0])
		seq.append("%.0f" % e[0])
	var all_ms: Array = dts.map(func(e): return e[0])
	all_ms.sort()
	var top := dts.duplicate()
	top.sort_custom(func(a, b): return a[0] > b[0])
	print("METRIC laengste bilder: %s" % ", ".join(top.slice(0, 4).map(func(e): return "%.0f ms (%s, Segmentcode %.1f ms)" % [e[0], e[1], e[2]])))
	print("METRIC bildzeiten (%s): %d Bilder, Median %.1f ms, laengste %.1f ms; Wechsel: Segmentcode %.1f ms; dt um den Wechsel (5 davor, Wechselbild, 5 danach): %s; laengste dort %.1f ms" % [
		"llvmpipe 1280x720" if rendering else "ohne Rasterung (--headless)", all_ms.size(), all_ms[all_ms.size() / 2], all_ms[-1], sg.last_switch_us / 1000.0, " ".join(seq), win_max])
	if not rendering:
		check("Laengste Bildpause waehrend des Wechsels unter 250 ms (dt je Bild, ohne Rasterung)", i_switch >= 0 and win_max < 250.0, "%.1f ms" % win_max)
	else:
		# (3b) nach dem Wechsel: Blick zurueck auf das entladene alte Segment, Silhouetten aus, gegen die leere See
		at(x, zl, yaw + PI)
		await tick("nach dem Wechsel")
		var back := await shot_without(all_silhouettes())
		var sea_back := await empty_sea()
		var gb := diff_band(back, sea_back, 0.01)
		var hf := w.get_children().filter(func(c): return c is HeightField).size()
		print("METRIC geisterkueste (b) nach dem Wechsel, Blick zurueck %.0f m vom alten Land (Silhouetten aus): %d Pixel Differenz zur leeren See, Hoehenfelder %d" % [sg.land_dist(Vector2(x, zl), Vector2i(0, 0)), gb, hf])
		check("Geisterkueste nach dem Wechsel (altes Segment entladen): 0 Pixel Differenz zur leeren See", gb == 0 and hf == 1, "%d Pixel" % gb)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
