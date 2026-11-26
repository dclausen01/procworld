extends SceneTree

## T131: Render 89_pony_fuettern: Pony nah, Aktion im HUD ("Pony: 3/5 gefuettert" und "E: Pony fuettern (1 Flachs)").
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func _initialize() -> void:
	ToolGuard.watch(self, 200.0)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var po: Ponies = w.ponies
	po.set_process(false)
	var p0: Dictionary = po.list[0]
	p0["trust"] = 0.7
	p0["tame"] = true   # T169: Fuettern setzt zahm voraus
	p0["feeds"] = 3
	w.inventory.items[&"fiber"] = 6
	var pp: Vector3 = p0["pos"]
	w.player.place_at(pp.x + 2.0, pp.z)
	w.player.yaw = PI * 0.5
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(0.8 - 1.7, 2.0)
	w.player.camera.rotation.x = w.player.pitch
	w.vegetation.update_tiles(w.player.position, true, 60.0)
	po.advance(0.1, Vector3(INF, 0, INF))
	w.pony_interact._process(0.0)
	await frames(6)
	var img: Image = root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	img.save_png("res://renders/89_pony_fuettern.png")
	var lab: Label = w.pony_interact._label
	var white := 0
	for y in range(380, 460):
		for x in range(640, 960):
			var c := img.get_pixel(x, y)
			if c.r > 0.9 and c.g > 0.9 and c.b > 0.9:
				white += 1
	print("METRIC hud_text '%s' weisse_pixel_im_hud_fenster %d" % [lab.text.replace("\n", " | "), white])
	w.interact.resolve()
	check("HUD zeigt den Zaehler, der Hinweis des Vermittlers die Aktion (T171: nur ein Hinweis)", lab.visible and lab.text == "Pony: 3/5 gefuettert" and w.interact.hint == "E — Pony fuettern (1 Flachs)", "%s / %s" % [lab.text.replace("\n", " | "), w.interact.hint])
	check("Text ist im Bild (weisse Pixel im HUD-Fenster)", white >= 150, "%d" % white)
	quit(1 if fails > 0 else 0)
