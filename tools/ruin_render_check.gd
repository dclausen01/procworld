extends SceneTree

## T136: Sichtbarkeit im Bild: Ruine ohne und mit Fundstueck, je aus 5 m. Zaehlt goldene Pixel (Fundstueck) im Bild; schreibt renders/91_ruine_leer.png und 92_ruine_mit_fund.png.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(6)
	return root.get_viewport().get_texture().get_image()

func gold_pixels(img: Image) -> int:
	var n := 0
	for y in range(100, 590):
		for x in img.get_width():
			if y < 240 and x < 460:
				continue   # Aufgabenliste und Zaehler (HUD) nicht mitzaehlen
			var c := img.get_pixel(x, y)
			if c.h > 0.11 and c.h < 0.18 and c.s > 0.55 and c.v > 0.93:
				n += 1
	return n

## Blickrichtung (8 Windrichtungen), aus der 5 m vor dem Sockel keine Mauer im Weg steht.
func free_dir(s: Dictionary) -> float:
	var rel: Vector3 = s["relic"]
	for k in 8:
		var ang := TAU * float(k) / 8.0
		var dirv := Vector2(cos(ang), sin(ang))
		var blocked := false
		for wl: Dictionary in s["walls"]:
			var c: Vector3 = wl["c"]
			var sz: Vector3 = wl["s"]
			for t in [1.0, 2.0, 3.0, 4.0, 5.0]:
				var q: Vector2 = Vector2(rel.x, rel.z) + dirv * t
				if absf(q.x - c.x) <= sz.x * 0.5 + 0.5 and absf(q.y - c.z) <= sz.z * 0.5 + 0.5 and rel.y - 1.0 < c.y + sz.y * 0.5:
					blocked = true
		if not blocked:
			return ang
	return 0.0

func look_at_site(w: Node, s: Dictionary) -> void:
	var rel: Vector3 = s["relic"]
	var ang := free_dir(s)
	var p := Vector2(rel.x, rel.z) + Vector2(cos(ang), sin(ang)) * 5.0   # 5 m vom Sockel, Blick auf ihn
	w.player.place_at(p.x, p.y)
	# Yaw 0 blickt nach -Z, positive Yaw dreht nach links (-Z -> -X): Blickrichtung zum Sockel = -(cos, sin)
	var look := Vector2(-cos(ang), -sin(ang))
	w.player.yaw = atan2(-look.x, -look.y)
	w.player.pitch = -0.1
	w.player.rotation.y = w.player.yaw
	w.player.camera.rotation.x = w.player.pitch

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 10.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var sites: Array[Dictionary] = w.ruins.all_sites()
	var full: Dictionary = {}
	var empty: Dictionary = {}
	for s in sites:
		if s["id"] == &"ruin_0":
			full = s
		if empty.is_empty() and s["kind"] == &"ruin" and s["fund"] == &"":
			empty = s
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	look_at_site(w, empty)
	w.vegetation.update_tiles(w.player.position, true, 60.0)
	var img_e := await shot()
	img_e.save_png("res://renders/91_ruine_leer.png")
	look_at_site(w, full)
	w.vegetation.update_tiles(w.player.position, true, 60.0)
	var img_f := await shot()
	img_f.save_png("res://renders/92_ruine_mit_fund.png")
	var ge := gold_pixels(img_e)
	var gf := gold_pixels(img_f)
	print("METRIC gold_pixel_leer ", ge, " gold_pixel_mit_fund ", gf)
	check("Ruine %s (leer, 5 m): kaum Gold im Bild" % empty["id"], ge < 30, "%d Pixel" % ge)
	check("Ruine ruin_0 (Fundstueck, 5 m): goldenes Fundstueck klar sichtbar", gf >= 150 and gf > ge * 5, "%d Pixel" % gf)
	quit(1 if fails > 0 else 0)
