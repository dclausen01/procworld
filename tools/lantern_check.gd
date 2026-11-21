extends SceneTree

## T72: Handlaterne nachts in der echten Szene: Bild mit und ohne Laterne im Gepaeck (Axt in der Hand), Energie um 22:00 und 13:00.
## Schreibt renders/55_lantern_night.png (mit) und 55_lantern_night_without.png. Aufruf ueber tools/lantern_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(5)
	return root.get_viewport().get_texture().get_image()

## mittlere Helligkeit im Bereich der Axt (rechts unten), die die Laterne anleuchtet
func lum(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(380, 720, 4):
		for x in range(820, 990, 4):
			var c := img.get_pixel(x, y)
			s += 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
			n += 1
	return s / n

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	var td: TimeOfDay = w.time_of_day
	td.hours_per_second = 0.0
	td.hour = 22.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	var hand: HandTool = w.hand
	var player: PlayerController = w.player
	var sp: Vector2 = w.terrain.find_spawn()
	player.place_at(sp.x, sp.y)
	player.pitch = -0.25
	player.camera.rotation.x = player.pitch
	hand.owned[&"axe"] = true
	hand.select(&"axe")
	hand.set_daylight(td.daylight(22.0))
	w.builder.set_daylight(td.daylight(22.0))
	var without: Image = await shot()
	without.save_png("res://renders/55_lantern_night_without.png")
	hand.owned[&"lantern"] = true
	hand.set_daylight(td.daylight(22.0))
	var with_l: Image = await shot()
	with_l.save_png("res://renders/55_lantern_night.png")
	var e_night := hand.lantern_energy()
	check("T72 Laterne leuchtet um 22:00 (Energie > 0)", e_night > 0.0, "Energie %.2f (Fackel %.1f), Reichweite %.0f m (Fackel 9 m)" % [e_night, HandTool.TORCH_ENERGY, HandTool.LANTERN_RANGE])
	var l0 := lum(without)
	var l1 := lum(with_l)
	check("T72 Axt im Bild mit Laterne heller als ohne", l1 > l0 * 1.05, "mittlere Helligkeit der Axt %.3f gegen %.3f ohne" % [l1, l0])
	check("T72 Axt bleibt in der Hand", hand.current == &"axe" and hand._models[&"axe"].visible and hand._lantern.visible, "aktuell %s" % str(hand.current))
	hand.set_daylight(td.daylight(13.0))
	check("T72 tags aus", is_zero_approx(hand.lantern_energy()), "Energie %.2f" % hand.lantern_energy())
	quit(1 if fails > 0 else 0)
