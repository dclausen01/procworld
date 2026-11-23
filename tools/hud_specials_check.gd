extends SceneTree

## T104: Render 81_hud_specials (1120 x 720): Sonderstoffzeile im HUD, ohne und mit Bestand; Pixelpruefung, dass die Zeile im Bild liegt. Aufruf ueber tools/hud_specials_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	var ui: GameUi = w.ui
	w.inventory.items = {&"wood": 12, &"stone": 8, &"fiber": 6}
	await frames(4)
	var none: Image = root.get_viewport().get_texture().get_image()
	none.save_png("res://renders/81_hud_specials_none.png")
	check("T104 ohne Sonderstoffe keine Zeile", not ui._special_bar.visible, "")
	w.inventory.items = {&"wood": 12, &"stone": 8, &"fiber": 6, &"resin": 2, &"honey": 3, &"mushroom": 5, &"ice": 1}
	await frames(4)
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png("res://renders/81_hud_specials.png")
	var vp := root.get_viewport().get_visible_rect().size
	var r := ui._special_bar.get_global_rect()
	check("T104 Sonderzeile im Bild (%dx%d)" % [int(vp.x), int(vp.y)], ui._special_bar.visible and r.end.x <= vp.x and r.size.x > 150.0, "Rechteck %s" % str(r))
	var n := 0
	for y in range(int(r.position.y), int(r.end.y)):
		for x in range(int(r.position.x), mini(int(r.end.x), int(vp.x))):
			var a := none.get_pixel(x, y)
			var b := img.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.1:
				n += 1
	check("T104 Zeile im Bild verschieden vom Bild ohne (Pixel)", n > 300, "%d Pixel" % n)
	quit(1 if fails > 0 else 0)
