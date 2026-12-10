extends SceneTree

## T394: Sprung ins Wasser. Welt "klein", Seed 1337, mit Fenster. Der Spieler wird ueber die Stelle gesetzt und faellt ueber echte Physikschritte
## (PlayerController.step, 60 Hz). (1) 5 m, tief: Auge >= 0,5 m unter Wasser fuer >= 0,3 s, nach <= 1,5 s wieder oben, kein Schaden.
## (2) 1 m: Auge bleibt oben (0,1 m). 2 m: kurzes Eintauchen ohne Untertauchen. (3) flach (< 1,2 m): 5 m = 1 Herz, 8 m = 2 Herzen.
## (4) danach schwimmt man so schnell wie vorher (+-5 %). (5) Hoehe ohne Spruenge (<= 0,25 m je Schritt, das sieht der Mitspieler).
## (6) Bild: Spritzer beim Auftauchen >= 40 Pixel; Schleier unter Wasser. Gegenprobe Stand 2944: kein Eintauchen.
var fails := 0
var w: Node
var p: PlayerController
const DT := 1.0 / 60.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func eye() -> float:
	return p.position.y + p.camera.position.y

## Tiefster Punkt in der Welt, dessen Wassertiefe in [lo, hi] liegt und rundum aehnlich ist.
func find_water(lo: float, hi: float) -> Vector2:
	var t: HeightField = w.terrain
	for r in range(20, 700, 3):
		for k in 90:
			var q := Vector2.from_angle(TAU * k / 90.0) * float(r)
			var good := true
			for o: Vector2 in [Vector2.ZERO, Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
				var s := t.water_surface_at(q.x + o.x, q.y + o.y)
				var d := s - t.height_at(q.x + o.x, q.y + o.y)
				if d < lo or d > hi or absf(s - t.water_level) > 0.05:
					good = false
					break
			if good:
				return q
	return Vector2.INF

## Aus `h` Metern ueber der Flaeche fallen lassen; Verlauf ueber `secs` Sekunden.
func jump(q: Vector2, h: float, secs := 4.0) -> Dictionary:
	var surf: float = w.terrain.water_surface_at(q.x, q.y)
	w.vitals.quarters = w.vitals.max_quarters()
	w.vitals.invuln = 0.0
	p.position = Vector3(q.x, surf + h, q.y)
	p.velocity = Vector3.ZERO
	p.eye_height = PlayerController.EYE_HEIGHT
	p.camera.position.y = PlayerController.EYE_HEIGHT
	p.on_ground = false
	p.swimming = false
	p.in_water = false
	p.reset_fall()
	var entry := -1.0
	var under := 0.0
	var min_eye := 99.0
	var back := -1.0
	var max_step := 0.0
	var t := 0.0
	var prev := p.position.y
	while t < secs:
		p.step(DT, Vector2.ZERO, false, false)
		t += DT
		var rel := eye() - surf
		if entry < 0.0 and p.position.y < surf:
			entry = t
		if entry >= 0.0:
			min_eye = minf(min_eye, rel)
			if rel <= -0.5:
				under += DT
			if rel < -0.05:
				back = -1.0
			elif back < 0.0:
				back = t
			max_step = maxf(max_step, absf(p.position.y - prev))
		prev = p.position.y
	return {"entry": entry, "under": under, "min_eye": min_eye, "back": back - entry if back >= 0.0 else -1.0, "max_step": max_step,
		"lost": w.vitals.max_quarters() - w.vitals.quarters, "swimming": p.swimming, "rel": eye() - surf}

func swim_speed(secs := 2.0) -> float:
	p.set("_gait_phase", 0.0)   # gleicher Schwimmrhythmus bei jeder Messung
	var a := Vector2(p.position.x, p.position.z)
	var t := 0.0
	while t < secs:
		p.step(DT, Vector2(0, 1), false, false)
		t += DT
	return Vector2(p.position.x, p.position.z).distance_to(a) / secs

func _initialize() -> void:
	ToolGuard.watch(self, 450.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	await frames(3)
	var deep := find_water(4.0, 60.0)
	var flat := find_water(0.4, 1.1)
	check("Tiefe und flache Wasserstelle gefunden", deep != Vector2.INF and flat != Vector2.INF, "%s / %s" % [str(deep), str(flat)])
	if deep == Vector2.INF or flat == Vector2.INF:
		quit(1)
		return
	var a := jump(deep, 5.0)
	check("5 m: Auge >= 0,5 m unter Wasser fuer >= 0,3 s", a["under"] >= 0.3, "%.2f s, tiefstes Auge %.2f m" % [a["under"], a["min_eye"]])
	check("5 m: danach wieder oben, Ablauf <= 1,5 s, schwimmt, kein Schaden", a["back"] >= 0.0 and a["back"] <= 1.5 and a["rel"] > -0.05 and a["swimming"] and a["lost"] == 0, "oben nach %.2f s, Auge %.2f m, Schaden %d" % [a["back"], a["rel"], a["lost"]])
	check("Hoehe ohne Spruenge nach dem Aufschlag (<= 0,25 m je Schritt)", a["max_step"] <= 0.25, "%.3f m" % a["max_step"])
	var one := jump(deep, 1.0)
	check("1 m: kein Untertauchen (Auge hoechstens 0,1 m unter der Flaeche)", one["min_eye"] >= -0.1 and one["swimming"], "%.2f m" % one["min_eye"])
	var two := jump(deep, 2.0)
	check("2 m: kurzes Eintauchen ohne Unterwassersicht", two["min_eye"] >= -0.1 and two["lost"] == 0, "%.2f m" % two["min_eye"])
	var high := jump(deep, 14.0)
	check("14 m in tiefes Wasser: hoechstens 2,5 m tief, kein Schaden", high["min_eye"] >= -2.55 and high["min_eye"] <= -2.0 and high["lost"] == 0, "%.2f m, Schaden %d" % [high["min_eye"], high["lost"]])
	var f5 := jump(flat, 5.0)
	var f8 := jump(flat, 8.0)
	var f12 := jump(flat, 12.0)
	check("Flaches Wasser: 5 m = 1 Herz, 8 m = 2 Herzen, 12 m ebenfalls 2 (kein Landschaden obendrauf)", f5["lost"] == 4 and f8["lost"] == 8 and f12["lost"] == 8, "%d / %d / %d Viertel" % [f5["lost"], f8["lost"], f12["lost"]])
	jump(deep, 0.3)
	var v0 := swim_speed()
	jump(deep, 5.0)
	var v1 := swim_speed()
	check("Schwimmen danach wie vorher (+-5 %)", v0 > 1.0 and absf(v1 / v0 - 1.0) <= 0.05, "%.2f / %.2f m/s" % [v0, v1])
	# Bild: Spritzer beim Auftauchen, Schleier unter Wasser
	var fx: Node = w.get_node_or_null("DiveFx")
	if fx == null:
		check("Spritzer und Schleier vorhanden", false, "fehlt")
		print("RESULT fails=", fails)
		quit(1)
		return
	var surf: float = w.terrain.water_surface_at(deep.x, deep.y)
	w.set_process(false)
	w._set_water("time_override", 0.0)
	w.weather.set_process(false)
	fx.set_process(false)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = Vector3(deep.x, surf + 1.6, deep.y + 4.0)
	cam.look_at(Vector3(deep.x, surf + 0.3, deep.y))
	cam.current = true
	w._hud_layer.visible = false
	fx.advance(2.0)
	await frames(6)
	await RenderingServer.frame_post_draw
	var before := root.get_texture().get_image()
	var n0: int = fx.splashes
	p.surfaced.emit(Vector3(deep.x, surf, deep.y))
	fx.advance(0.2)
	await frames(4)
	await RenderingServer.frame_post_draw
	var after := root.get_texture().get_image()
	after.save_png("res://renders/t394_spritzer.png")
	var white := 0
	for y in range(0, after.get_height()):
		for x in range(0, after.get_width()):
			var c := after.get_pixel(x, y)
			var o := before.get_pixel(x, y)
			if c.r > 0.82 and c.g > 0.88 and c.b > 0.9 and absf(c.r - o.r) + absf(c.g - o.g) + absf(c.b - o.b) > 0.15:
				white += 1
	check("Spritzer beim Auftauchen im Bild (>= 40 Pixel)", fx.splashes == n0 + 1 and white >= 40, "%d Pixel" % white)
	# Schleier: mitten im Sprung durch die Spieler-Kamera
	cam.current = false
	p.camera.current = true
	w.weather.force(&"rain", 1.0)
	var worst := {}
	jump(deep, 5.0, 0.0)
	var t := 0.0
	while t < 2.0:
		p.step(DT, Vector2.ZERO, false, false)
		t += DT
		if eye() - surf < -0.8:
			break
	w.weather.set_process(true)
	await frames(4)
	fx.update_veil()
	await frames(2)
	await RenderingServer.frame_post_draw
	var under := root.get_texture().get_image()
	under.save_png("res://renders/t394_unter_wasser.png")
	var blue := 0
	for y in range(0, 720, 4):
		for x in range(0, 1280, 4):
			var c := under.get_pixel(x, y)
			if c.b > c.r + 0.08 and c.b >= c.g - 0.02:
				blue += 1
	var share := float(blue) / float((720 / 4) * (1280 / 4))
	check("Unter Wasser: blauer Schleier ueber dem Bild (>= 80 %) und kein Niederschlag", fx.veil.visible and share >= 0.8 and not w.weather._rain_mi.visible, "blau %.0f %%, Auge %.2f m, Regen sichtbar %s" % [100.0 * share, eye() - surf, str(w.weather._rain_mi.visible)])
	t = 0.0
	while t < 2.0:
		p.step(DT, Vector2.ZERO, false, false)
		t += DT
	fx.update_veil()
	check("Wieder oben: kein Schleier", not fx.veil.visible, "Auge %.2f m" % (eye() - surf))
	# Bildzeit: Codeanteil je Bild (llvmpipe rauscht staerker als die geforderten 2 %)
	var t0 := Time.get_ticks_usec()
	for n in 2000:
		fx.advance(0.0)
		fx.update_veil()
		p.call("_check_water_entry", p.position.y)
	var us := float(Time.get_ticks_usec() - t0) / 2000.0
	check("Mehraufwand je Bild <= 2 % von 16,7 ms (333 us)", us <= 333.0, "%.1f us" % us)
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
