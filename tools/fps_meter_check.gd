extends SceneTree

## T476: FPS-/Bildzeit-Anzeige. Echte Taste F4, Pixel im Bild (3D aus, nur das HUD), Fenster 1280x720 und 1024x768, Werte gegen eine gedrosselte Bildrate,
## Haken in der F1-Tafel, Speicherung, Ausblenden unter Fenstern. Aufruf ueber tools/fps_meter_check.sh (Xvfb + llvmpipe).
var fails := 0
var w: Node
var meter: FpsMeter

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(code: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		Input.parse_input_event(e)
		await process_frame

func wait_s(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await process_frame

func shot() -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Rechteck der Anzeige in Fensterpixeln.
func px_rect(c: Control) -> Rect2i:
	var t := root.get_viewport().get_final_transform()
	var r := c.get_global_rect()
	var a: Vector2 = t * r.position
	var b: Vector2 = t * r.end
	return Rect2i(Vector2i(a), Vector2i(b - a))

func changed_px(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, a.get_width())):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.3:
				n += 1
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 300.0)
	OS.set_environment("PW_CFG_PATH", "user://fps_meter_check_cfg.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerSettings.path()))
	PlayerSettings.reload()
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	root.disable_3d = true   # nur das HUD: Wasser und Wolken wuerden den Pixelvergleich verfaelschen
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	meter = w.find_child("FpsMeter", true, false)
	check("T476 Anzeige gibt es, Vorgabe aus", meter != null and not meter.visible and not PlayerSettings.get_bool("fps_anzeige"), "")
	if meter == null:
		quit(1)
		return

	for size in [Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = size
		await wait_s(0.5)
		var off := await shot()
		await key(KEY_F4)
		await wait_s(1.3)
		var on := await shot()
		var r := px_rect(meter)
		var n := changed_px(off, on, r)
		check("T476 %dx%d: F4 zeigt Text im Bild (>= 150 Pixel)" % [size.x, size.y], meter.visible and n >= 150 and meter.text.contains("FPS") and meter.text.contains("ms"), "%d Pixel, '%s', Rechteck %s" % [n, meter.text.replace("\n", " / "), str(r)])
		check("T476 %dx%d: Fenster hat wirklich diese Groesse, Anzeige ganz im Bild" % [size.x, size.y], on.get_size() == size and Rect2i(Vector2i.ZERO, on.get_size()).encloses(r), "%s in %s" % [str(r), str(on.get_size())])
		var hit: Array = []
		for other: Control in [w.minimap, w.wind_gauge, w.compass]:
			if other != null and other.visible and px_rect(other).intersects(r):
				hit.append(other.name)
		var mr := Rect2i(px_rect(w.minimap).position, Vector2i(Vector2(Minimap.SIZE, Minimap.SIZE) * root.get_viewport().get_final_transform().get_scale()))
		check("T476 %dx%d: ueberdeckt weder Minikarte noch Windanzeige noch Kompass" % [size.x, size.y], hit.is_empty() and not mr.intersects(r), "%s, Minikarte %s" % [str(hit), str(mr)])
		await key(KEY_F4)
		await wait_s(0.3)
		var off2 := await shot()
		check("T476 %dx%d: zweites F4 nimmt den Text wieder weg (< 20 Pixel)" % [size.x, size.y], not meter.visible and changed_px(off, off2, r) < 20, "%d Pixel" % changed_px(off, off2, r))

	# Werte gegen eine gedrosselte Bildrate (nicht aus der eigenen Formel): 30 Bilder/s
	root.size = Vector2i(1280, 720)
	Engine.max_fps = 30
	await key(KEY_F4)
	await wait_s(2.5)
	var parts := meter.text.replace("\n", " ").split(" ")
	var fps := float(parts[0]) if parts.size() >= 3 else -1.0   # leerer Text (Taste ohne Wirkung) soll rot werden, nicht abstuerzen
	var ms := float(parts[2]) if parts.size() >= 3 else -1.0
	check("T476 bei auf 30 gedrosselter Bildrate: FPS 25..33, Bildzeit 30..40 ms", fps >= 25.0 and fps <= 33.0 and ms >= 30.0 and ms <= 40.0, meter.text.replace("\n", " / "))
	Engine.max_fps = 0
	PlayerSettings.reload()
	check("T476 Einstellung wird gespeichert (nach Neuladen an)", PlayerSettings.get_bool("fps_anzeige"), "")

	# F1-Tafel: Haken sichtbar und schaltet; unter dem Fenster ist die Anzeige weg
	await key(KEY_F1)
	await wait_s(0.3)
	var cs: Node = w.find_child("CheatSheet", true, false)
	var tick: CheckBox = cs.find_child("TickFps", true, false) if cs != null else null
	check("T476 F1-Tafel hat den Haken 'FPS und Bildzeit anzeigen', er ist gesetzt", tick != null and tick.text == "FPS und Bildzeit anzeigen" and tick.button_pressed, "")
	check("T476 unter der F1-Tafel ist die Anzeige ausgeblendet", not meter.visible, "")
	if tick != null:
		tick.button_pressed = false
	check("T476 Haken weg -> Einstellung aus", not PlayerSettings.get_bool("fps_anzeige"), "")
	await key(KEY_F1)
	await wait_s(0.3)
	check("T476 nach dem Schliessen bleibt sie aus", not meter.visible, "")
	quit(1 if fails > 0 else 0)
