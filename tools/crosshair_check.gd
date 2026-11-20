extends SceneTree

## T54: Fadenkreuz in der echten Szene (Xvfb/Vulkan, HUD an). Bild mit/ohne Kreuz (Differenz) liefert Lage und Groesse:
## Schwerpunkt muss auf der Bildmitte liegen (2 px), 'Ziel' unterscheidet sich von 'kein Ziel', Panel auf -> kein Kreuz.
## Aufruf ueber tools/crosshair_check.sh. Schreibt renders/38_crosshair.png (Ziel) und 38_crosshair_idle.png.
var fails := 0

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

## Pixel, die sich zwischen a und b unterscheiden: {n, cx, cy, mean_r, mean_g, mean_b (in b), minx, maxx}
func diff_stats(a: Image, b: Image) -> Dictionary:
	var n := 0
	var sx := 0.0
	var sy := 0.0
	var minx := 9999
	var maxx := -1
	var col := Vector3.ZERO
	for y in range(330, 390):   # nur Fenster um die Mitte: ausserhalb bewegt sich die Szene (Gras, Laub) zwischen zwei Bildern
		for x in range(610, 670):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.04:
				n += 1
				sx += x + 0.5
				sy += y + 0.5
				minx = mini(minx, x)
				maxx = maxi(maxx, x)
				col += Vector3(cb.r, cb.g, cb.b)
	if n == 0:
		return {"n": 0}
	return {"n": n, "cx": sx / n, "cy": sy / n, "minx": minx, "maxx": maxx, "col": col / n}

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
	w.flowers.visible = false
	var g: Gathering = w.gathering
	var player: PlayerController = w.player
	var f: HeightField = w.terrain
	var ch: Crosshair = w.crosshair
	# Busch in Reichweite suchen und davor stellen
	var bush := -1
	for id in g.kinds.size():
		if g.kinds[id] == &"fiber" and g.positions[id].y > f.water_level + 3.0:
			bush = id
			break
	var bp := g.positions[bush]
	player.place_at(bp.x + 2.0, bp.z)
	var cam: Camera3D = player.camera
	cam.look_at(bp + Vector3(0, 0.3, 0))
	await frames(4)
	ch.state = ch.compute_state()
	# Zustand 'Ziel'
	check("T54 Busch in Reichweite -> Zustand harvest", ch.compute_state() == &"harvest", str(ch.compute_state()))
	ch.modulate.a = 1.0
	var target_with: Image = await shot()
	ch.modulate.a = 0.0
	var target_without: Image = await shot()
	ch.modulate.a = 1.0
	target_with.save_png("res://renders/38_crosshair.png")
	var st := diff_stats(target_without, target_with)
	# Busch weiter in Reichweite, aber Blick zur Seite: Kreuz neutral (T54-Nachtrag)
	cam.look_at(player.global_position + Vector3(0, 1.7, 6.0))
	await frames(4)
	check("T54-N Busch seitlich/hinten, Blick weg -> neutral", ch.compute_state() == &"none" and g.nearest_ready(player.global_position) >= 0, "%s, Busch in Umkreis %s" % [ch.compute_state(), g.nearest_ready(player.global_position) >= 0])
	(await shot()).save_png("res://renders/38_crosshair_side.png")
	cam.look_at(bp + Vector3(0, 0.3, 0))
	await frames(2)
	# Zustand 'kein Ziel': Spieler weit weg von allem Erntbaren
	var spot := Vector2(player.position.x, player.position.z)
	for k in 300:
		var cand := Vector2(bp.x + 30.0 + k * 2.0, bp.z)
		player.place_at(cand.x, cand.y)
		await process_frame
		if g.nearest_ready(player.global_position) < 0:
			spot = cand
			break
	cam.look_at(player.global_position + Vector3(10, 0.5, 0))
	await frames(4)
	check("T54 ohne Ziel -> Zustand none", ch.compute_state() == &"none", str(ch.compute_state()))
	var idle_with: Image = await shot()
	ch.modulate.a = 0.0
	var idle_without: Image = await shot()
	ch.modulate.a = 1.0
	idle_with.save_png("res://renders/38_crosshair_idle.png")
	var si := diff_stats(idle_without, idle_with)
	check("T54 Kreuz sichtbar (Ziel / kein Ziel)", st["n"] > 20 and si["n"] > 20, "%d / %d Pixel" % [st["n"], si["n"]])
	if st["n"] > 0 and si["n"] > 0:
		var cx := 640.0
		var cy := 360.0
		check("T54 Kreuz mittig (Toleranz 2 px)", absf(st["cx"] - cx) <= 2.0 and absf(st["cy"] - cy) <= 2.0 and absf(si["cx"] - cx) <= 2.0 and absf(si["cy"] - cy) <= 2.0, "Ziel (%.1f, %.1f), kein Ziel (%.1f, %.1f), Soll (640, 360)" % [st["cx"], st["cy"], si["cx"], si["cy"]])
		var wt: int = st["maxx"] - st["minx"]
		var wi: int = si["maxx"] - si["minx"]
		check("T54 Ziel-Kreuz messbar groesser", wt >= wi + 4 and st["n"] > si["n"] * 1.3, "Breite %d gegen %d px, Pixel %d gegen %d" % [wt, wi, st["n"], si["n"]])
		var c1: Vector3 = st["col"]
		var c2: Vector3 = si["col"]
		check("T54 Ziel-Kreuz anders gefaerbt (warm)", c1.x - c1.z > c2.x - c2.z + 0.05, "Rot-Blau %.2f gegen %.2f" % [c1.x - c1.z, c2.x - c2.z])
	# Panel offen -> aus
	w.ui.open_panel()
	await frames(4)
	var panel_state := ch.compute_state()
	check("T54 Rezeptpanel offen -> Kreuz aus", panel_state == &"off" and not ch.visible, "%s sichtbar=%s" % [panel_state, ch.visible])
	w.ui.close_panel()
	await frames(2)
	check("T54 Panel zu -> Kreuz wieder da", ch.visible, str(ch.visible))
	quit(1 if fails > 0 else 0)
