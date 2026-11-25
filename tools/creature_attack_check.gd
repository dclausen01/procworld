extends SceneTree

## T100: Render 79_creature_attack: Kreatur im Moment der Ausholbewegung (Seitenansicht, Nacht) gegen Ruhe; Differenz im Fenster um die Kreatur.
## Zeit von Hand (fester Schritt). Aufruf ueber tools/creature_attack_check.sh.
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

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 22.0
	w._hud_layer.visible = false
	w.wildlife.set_process(false)
	w.flowers.visible = false
	var cs: Creatures = w.creatures
	cs.set_process(false)
	cs.night = 1.0
	w.hand.set_process(false)
	var f: HeightField = w.terrain
	var cr: Dictionary = cs.list[0]
	var home: Vector3 = cr["home"]
	var cp := Vector3(home.x + 9.0, f.height_at(home.x + 9.0, home.z), home.z)
	cr["pos"] = cp
	cr["state"] = &"rest"
	cr["t"] = 99.0
	cr["cd"] = 0.0
	# Spieler 1,4 m weiter (Osten); Kamera von Sueden, 4 m, Seitenansicht
	var pp := Vector3(cp.x + 1.4, f.height_at(cp.x + 1.4, cp.z), cp.z)
	w.player.place_at(pp.x - 5.0, pp.z + 5.0)   # Spielerkoerper aus dem Bild
	var cam: Camera3D = w.player.camera
	cam.global_position = Vector3(cp.x + 0.7, cp.y + 1.2, cp.z + 4.0)
	cam.look_at(cp + Vector3(0.7, 1.0, 0.0))
	cs._sync()
	await frames(3)
	var calm: Image = await shot()
	calm.save_png("res://renders/79_creature_calm.png")
	cr["state"] = &"chase"
	var fired := []
	cs.attack_started.connect(func(i): fired.append("start"))
	cs.attack_struck.connect(func(i, hit): fired.append("strike"))
	var t := 0.0
	while t < 0.45:
		cs.advance(1.0 / 60.0, pp, [])
		w.vitals.advance(1.0 / 60.0)
		t += 1.0 / 60.0
	var pose := cs.attack_pose(0)
	var wind: Image = await shot()
	wind.save_png("res://renders/79_creature_attack.png")
	var s := cam.unproject_position(cp + Vector3(0, 1.0, 0))
	var win := Rect2i(int(s.x) - 140, int(s.y) - 170, 280, 300).intersection(Rect2i(0, 0, 1280, 720))
	var n := 0
	for y in range(win.position.y, win.end.y):
		for x in range(win.position.x, win.end.x):
			var a := calm.get_pixel(x, y)
			var b := wind.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.05:
				n += 1
	check("T100 Ausholen im Bild (Differenz zu Ruhe im Fenster)", n > 300 and fired == ["start"], "%d Pixel, Ereignisse %s, Neigung %.2f rad, Streckung %.2f" % [n, str(fired), pose.x, pose.y])
	quit(1 if fails > 0 else 0)
