extends SceneTree

## T67: Jahreszeitwechsel und Schneedecke in der echten Szene. Winter (Decke 1) -> Herbst: nach 5 und 10 Spielminuten Decke und
## Weissanteil im Bild; Herbst -> Winter: nach 10 und 20 Spielminuten. Der Weissanteil muss der Zahl folgen.
## Schreibt renders/49_season_switch_{winter,autumn5,autumn10,winter10,winter20}.png. Aufruf ueber tools/season_switch_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

## Anteil heller, farbarmer Pixel (Schnee) in der unteren Bildhaelfte
func white_frac(img: Image) -> float:
	var n := 0
	var tot := 0
	for y in range(img.get_height() / 2, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			var mx := maxf(c.r, maxf(c.g, c.b))
			var mn := minf(c.r, minf(c.g, c.b))
			tot += 1
			if mn > 0.72 and mx - mn < 0.12:
				n += 1
	return float(n) / tot

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	var td: TimeOfDay = w.time_of_day
	var wt: Weather = w.weather
	td.hour = 12.0
	td.hours_per_second = 1.0   # Spielzeit laeuft; wir treiben sie von Hand (1 Schritt von 1/60 s = 1 Spielminute)
	td.set_process(false)
	wt.set_process(false)
	wt.follow_time = false
	wt.force(&"clear", 1.0)
	wt.clock_running = false
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	var player: PlayerController = w.player
	var sp: Vector2 = Vector2(w.terrain.find_spawn())
	player.place_at(sp.x, sp.y)
	player.yaw = 0.6
	player.pitch = 0.05
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	td.day = 9    # Wintermitte (T147)
	wt._process(0.0)
	wt.set_cover(1.0)
	await frames(4)
	var rows := []
	var shot := func(tag: String) -> void:
		await frames(4)
		var img: Image = root.get_viewport().get_texture().get_image()
		img.save_png("res://renders/49_season_switch_%s.png" % tag)
		rows.append([tag, wt.snow_cover, white_frac(img)])
	await shot.call("winter")
	td.day = 6    # Herbst (T147)
	for m in 5:
		wt._process(1.0 / 60.0)
	await shot.call("autumn5")
	for m in 5:
		wt._process(1.0 / 60.0)
	await shot.call("autumn10")
	td.day = 9    # zurueck in den Winter
	for m in 10:
		wt._process(1.0 / 60.0)
	await shot.call("winter10")
	for m in 10:
		wt._process(1.0 / 60.0)
	await shot.call("winter20")
	for r in rows:
		print("INFO T67 %s: Schneedecke %.2f, Weissanteil %.1f %%" % [r[0], r[1], r[2] * 100.0])
	var by := {}
	for r in rows:
		by[r[0]] = r
	check("T67 Winter: Decke 1, Weissanteil sichtbar", by["winter"][1] == 1.0 and by["winter"][2] > 0.10, "%.1f %%" % (by["winter"][2] * 100.0))
	check("T67 Herbst nach 5 min: Decke < 0,1, kaum Weiss", by["autumn5"][1] < 0.1 and by["autumn5"][2] < by["winter"][2] * 0.15, "%.1f %%" % (by["autumn5"][2] * 100.0))
	check("T67 Herbst nach 10 min: Decke 0, Weissanteil minimal", by["autumn10"][1] == 0.0 and by["autumn10"][2] <= by["autumn5"][2] + 0.002, "%.1f %%" % (by["autumn10"][2] * 100.0))
	check("T67 Winter nach 10 min: Decke und Weiss dazwischen", by["winter10"][1] > 0.3 and by["winter10"][1] < 0.9 and by["winter10"][2] > by["autumn10"][2] and by["winter10"][2] < by["winter"][2], "Decke %.2f, %.1f %%" % [by["winter10"][1], by["winter10"][2] * 100.0])
	check("T67 Winter nach 20 min: wieder voll", by["winter20"][1] > 0.99 and by["winter20"][2] > by["winter"][2] * 0.8, "Decke %.2f, %.1f %%" % [by["winter20"][1], by["winter20"][2] * 100.0])
	quit(1 if fails > 0 else 0)
