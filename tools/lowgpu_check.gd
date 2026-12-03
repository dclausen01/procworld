extends SceneTree

## T235: schwache GPU. Ein Lauf je Aufruf (der Renderer ist je Prozess fest); tools/lowgpu_check.sh ruft ihn mehrfach und vergleicht.
##   mode=measure n=30  : Bildzeit (Median), Himmelanteil (Uebersichtspunkt), Schatten-Pixel (Pruefstelle mit Block), Zustand des Presets.
##                        Das Preset kommt aus der Spieler-Datei (PW_CFG_PATH, gfx_low).
##   mode=force         : Geraeteverlust erzwingen (--force-device-lost): Meldung im Fenster, Spielstand vorher geschrieben, Ende mit Rueckgabewert 3 (setzt der Guard).
var args := {}
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func img() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() == 2 else "1"
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	print("INFO Renderer: %s / %s, Preset gfx_low=%s, MSAA %d, max_fps %d, Fernebene %.0f, Nebelanfang %.0f" % [
		RenderingServer.get_current_rendering_driver_name(), RenderingServer.get_current_rendering_method(), str(Graphics.low()), root.msaa_3d, Engine.max_fps,
		root.get_camera_3d().far, w.env.fog_depth_begin])
	if args.get("mode", "") == "force":
		await _force()
	else:
		await _measure()

func flat_site(near: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3(near.x, 0, near.y)
	var bs := 1e9
	for dx in range(-400, 401, 8):
		for dz in range(-400, 401, 8):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 6.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 9:
				for k in 9:
					var h := f.height_at(c.x - 20.0 + i * 5.0, c.y - 20.0 + k * 5.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
					if f.above_water_at(c.x - 20.0 + i * 5.0, c.y - 20.0 + k * 5.0) < 2.0:
						hi = 1e9
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, (lo + hi) * 0.5, c.y)
	return best

func _measure() -> void:
	var cam: Camera3D = root.get_camera_3d()
	Engine.max_fps = int(args.get("fps", str(Engine.max_fps)))   # Pruefstand: Deckel nur fuer die Bildzeit, siehe unten
	await frames(3)
	var ts := []
	var bad := 0
	for i in int(args.get("n", "30")):
		var t0 := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		ts.append((Time.get_ticks_usec() - t0) / 1000.0)
	ts.sort()
	print("METRIC Bildzeit Median %.1f ms (min %.1f, max %.1f, %d Bilder) gfx_low=%s" % [ts[ts.size() / 2], ts[0], ts[-1], ts.size(), str(Graphics.low())])
	print("MEDIAN %.2f" % ts[ts.size() / 2])
	print("FRAMES %d" % ts.size())
	if args.has("nosky"):
		quit(0)
		return
	# --- Himmelanteil: Pixel gleich dem Bild ohne Gelaende (cull_mask 0 = nur Himmel). Zwei Standpunkte: Uebersicht und erhoehter Spieler ---
	var cam_pos := cam.global_position
	var cam_rot := cam.global_rotation
	var pp: Vector3 = w.player.global_position
	var inward := (Vector3(0, pp.y, 0) - pp).normalized()
	var views := {"SKY": [pp + Vector3(0, 30, 0), pp + Vector3(0, 30, 0) + inward * 100.0]}   # erhoehter Standpunkt im Inselinneren, Blick ueber das Land
	for k in views:
		cam.global_position = views[k][0]
		cam.look_at(views[k][1])
		var scene := await img()
		var m: int = cam.cull_mask
		cam.cull_mask = 0
		var sky := await img()
		cam.cull_mask = m
		var same := 0
		var total := 0
		for y in range(0, scene.get_height(), 4):
			for x in range(0, scene.get_width(), 4):
				var a := scene.get_pixel(x, y)
				var b := sky.get_pixel(x, y)
				total += 1
				if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) < float(args.get("tol", "0.3")):
					same += 1
		print("METRIC Himmelanteil %s: %.2f %%" % [k, 100.0 * same / total])
		print("%s %.4f" % [k, 100.0 * same / total])
	# --- Schatten: Block auf dem Boden; Bild mit und ohne Schattenwurf des Blocks, Differenz = Schatten-Pixel ---
	var p: Vector3 = flat_site(Vector2(w.player.global_position.x, w.player.global_position.z))
	print("INFO Pruefstelle fuer den Schatten: %s (Land %.1f m ueber Wasser)" % [str(p), w.terrain.above_water_at(p.x, p.z)])
	for n in ["vegetation", "flowers", "wildlife", "creatures", "ponies"]:   # nur Gelaende und Block: Wind und Tiere duerfen die Probe nicht verrauschen
		var nd: Variant = w.get(n)
		if nd is Node3D:
			(nd as Node3D).visible = false
	var blk := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(10, 14, 10)
	blk.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.8, 0.3, 0.3)
	blk.material_override = mat
	var gh: float = w.terrain.height_at(p.x + 14.0, p.z)
	blk.global_position = Vector3(p.x + 14.0, gh + 7.0, p.z)
	w.add_child(blk)
	var ld: Vector3 = -w.sun.global_transform.basis.z   # Richtung des Lichts; der Schatten faellt in ihre waagerechte Richtung
	var sd := Vector3(ld.x, 0, ld.z).normalized()
	var perp := Vector3(-sd.z, 0, sd.x)
	var ctr := Vector3(p.x + 14.0, gh, p.z) + sd * 9.0   # Mitte des erwarteten Schattens
	cam.global_position = ctr + perp * 38.0 + Vector3(0, 26.0, 0)
	cam.look_at(ctr)
	print("INFO Sonne: Hoehe %.1f Grad, Schattenrichtung %s" % [rad_to_deg(asin(-ld.y)), str(sd)])
	# Reihenfolge Block mit Schatten (A), ohne (B), mit (A2): Schatten = dunkler als B in BEIDEN A-Bildern (Drift der Zeit/Wind zaehlt so nicht)
	blk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	await frames(2)
	var ia := await img()
	blk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	await frames(2)
	var ib := await img()
	blk.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	await frames(2)
	var ia2 := await img()
	if args.has("dump"):
		ia.save_png(str(args["dump"]) + "_a.png")
		ib.save_png(str(args["dump"]) + "_b.png")
	var dark := 0
	var drift := 0
	var dmin := Vector2(1e9, 1e9)
	var dmax := Vector2(-1, -1)
	var c0 := cam.unproject_position(blk.global_position)
	for y in range(maxi(0, int(c0.y) - 260), mini(ia.get_height(), int(c0.y) + 260), 2):
		for x in range(maxi(0, int(c0.x) - 320), mini(ia.get_width(), int(c0.x) + 320), 2):
			var la := ia.get_pixel(x, y)
			var lb := ib.get_pixel(x, y)
			var la2 := ia2.get_pixel(x, y)
			if la.r > la.g * 1.3 + 0.03 or lb.r > lb.g * 1.3 + 0.03 or la2.r > la2.g * 1.3 + 0.03:
				continue   # der rote Block selbst zaehlt nicht, nur das Gelaende daneben
			var sb := lb.r + lb.g + lb.b
			if sb - (la.r + la.g + la.b) > 0.15 and sb - (la2.r + la2.g + la2.b) > 0.15:
				dark += 1
			if absf((la.r + la.g + la.b) - (la2.r + la2.g + la2.b)) > 0.15:
				drift += 1
				dmin = Vector2(minf(dmin.x, x), minf(dmin.y, y))
				dmax = Vector2(maxf(dmax.x, x), maxf(dmax.y, y))
	print("METRIC Unruhe zweier Bilder mit Schatten: %d Pixel in %s .. %s" % [drift, str(dmin), str(dmax)])
	print("METRIC Schatten-Pixel des Blocks (Stichprobe 1 von 4): %d, Sonne an: %s" % [dark, str(w.sun.shadow_enabled)])
	print("SHADOW %d" % dark)
	blk.queue_free()
	cam.global_position = cam_pos
	cam.global_rotation = cam_rot
	# --- Haken im F1-Menue schaltet das Preset sofort um (und wieder zurueck), in der Spieler-Datei gesichert ---
	var was_low := Graphics.low()
	var tick: CheckBox = w.cheat._gfx_check
	check("F1-Menue hat den Haken 'Grafik sparsam' und den Hinweis auf ProcWorld-OpenGL.bat", tick != null and tick.text == CheatSheet.TICK_GFX and tick.button_pressed == was_low and CheatSheet.GFX_HINT.contains("ProcWorld-OpenGL.bat") and w.cheat.find_child("GfxHint", true, false) != null, "")
	tick.button_pressed = not was_low
	await process_frame
	var flipped_ok := Graphics.low() == (not was_low) and root.msaa_3d == (Viewport.MSAA_DISABLED if not was_low else Viewport.MSAA_4X) and root.get_camera_3d().far == (4800.0 if not was_low else 8000.0) and Engine.max_fps == (60 if not was_low else 0)
	check("Haken umgelegt: Preset wirkt sofort (MSAA, Fernebene, Bildrate) ohne Neustart", flipped_ok, "gfx_low %s, MSAA %d, far %.0f, fps %d" % [str(Graphics.low()), root.msaa_3d, root.get_camera_3d().far, Engine.max_fps])
	check("Haken in der Spieler-Datei gesichert", FileAccess.get_file_as_string(PlayerSettings.path()).contains("\"gfx_low\": " + ("true" if not was_low else "false")), "")
	tick.button_pressed = was_low
	await process_frame
	check("Haken zurueck: Ausgangszustand wieder da (Gegenrichtung)", Graphics.low() == was_low and root.msaa_3d == (Viewport.MSAA_DISABLED if was_low else Viewport.MSAA_4X) and root.get_camera_3d().far == (4800.0 if was_low else 8000.0), "")
	print("CHECKS-FAILS %d" % fails)
	quit(0 if fails == 0 else 1)

func _force() -> void:
	var g: DeviceGuard = w.guard
	check("DeviceGuard ist in der Welt", g != null and g.forced, "")
	if g == null:
		quit(1)
		return
	var save_path: String = w._local_save_path()
	var marker := Vector3(w.player.global_position.x + 3.25, w.player.global_position.y, w.player.global_position.z - 2.5)
	w.player.global_position = marker   # der Ort, der vorher gesichert sein muss
	var t0 := Time.get_unix_time_from_system()
	var before_mtime := FileAccess.get_modified_time(save_path) if FileAccess.file_exists(save_path) else 0
	print("INFO Spielstand %s, vorher geaendert %d, jetzt %d" % [save_path, before_mtime, int(t0)])
	var n := 0
	while not g.handled and n < 90:
		await process_frame
		n += 1
	check("Geraeteverlust erkannt (Logger-Meldung angekommen)", g.handled and g.watch.hit, "nach %d Bildern: %s" % [n, g.watch.text])
	await frames(3)
	var shot := await img()
	var vp := shot.get_size()
	var red := 0
	var x0 := int((vp.x - 900) * 0.5)
	for y in range(40, 130, 3):
		for x in range(x0, x0 + 900, 3):
			var c := shot.get_pixel(x, y)
			if c.r > 0.3 and c.g < 0.2 and c.b < 0.2:
				red += 1
	var lbl: Label = g._label
	check("Meldung im Fenster: roter Kasten (Pixelprobe) und Text", red > 500 and lbl != null and lbl.text.contains("ProcWorld-OpenGL.bat"), "%d rote Pixel, Text '%s'" % [red, lbl.text.left(60) if lbl != null else "-"])
	var mt := FileAccess.get_modified_time(save_path) if FileAccess.file_exists(save_path) else 0
	check("Spielstand geschrieben, nach dem Verlust und vor dem Ende (Datei juenger als der Zeitpunkt vorher)", mt >= int(t0) and mt > before_mtime, "mtime %d, Zeitpunkt %d" % [mt, int(t0)])
	var txt := FileAccess.get_file_as_string(save_path)
	var d: Variant = JSON.parse_string(txt)
	var px := -1.0
	if typeof(d) == TYPE_DICTIONARY:
		var pl: Variant = (d as Dictionary).get("player", {})
		if typeof(pl) == TYPE_DICTIONARY:
			var pos: Variant = (pl as Dictionary).get("pos", (pl as Dictionary).get("position", null))
			if typeof(pos) == TYPE_ARRAY and (pos as Array).size() >= 1:
				px = float(pos[0])
	check("Spielstand enthaelt den Ort vor dem Verlust (x %.2f)" % marker.x, absf(px - marker.x) < 0.1, "x in Datei %.2f" % px)
	check("Notiz fuer den naechsten Start liegt da", FileAccess.file_exists(DeviceGuard.NOTE_PATH), "")
	print("CHECKS-FAILS %d" % fails)
	# Ende ueberlaesst der Guard (quit mit 3); haengt er, beendet ToolGuard nach 900 s
	await create_timer(40.0).timeout
	print("CHECK Guard hat das Spiel nicht beendet FAIL")
	quit(1)
