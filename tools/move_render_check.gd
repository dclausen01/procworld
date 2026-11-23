extends SceneTree

## T141: Render 96_modul_verschoben: Geist am Fadenkreuz (gruen), altes Modul als gelber Umriss. Pixelprobe: gruene und gelbe Geisterpixel.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

## Naechster ebener Grund (alle Proben im Quadrat unter 8 Grad, ueber dem Wasser), damit Geist und Wand sichtbar auf dem Boden stehen.
func flat_site(w: Node, from: Vector2) -> Vector3:
	var r := 0.0
	while r <= 400.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var ang := TAU * k / steps
			var x := from.x + cos(ang) * r
			var z := from.y + sin(ang) * r
			var ok: bool = w.terrain.height_at(x, z) > w.terrain.water_level + 1.5
			for gx in [-2.0, 4.0, 10.0]:
				for gz in [-2.0, 4.0, 10.0]:
					var dx: float = (w.terrain.height_at(x + gx + 1.0, z + gz) - w.terrain.height_at(x + gx - 1.0, z + gz)) * 0.5
					var dz: float = (w.terrain.height_at(x + gx, z + gz + 1.0) - w.terrain.height_at(x + gx, z + gz - 1.0)) * 0.5
					if rad_to_deg(atan(sqrt(dx * dx + dz * dz))) > 16.0 or w.terrain.height_at(x + gx, z + gz) < w.terrain.water_level + 1.5:
						ok = false
			if ok:
				return Vector3(x, 0.0, z)
		r += 6.0
	return Vector3(from.x, 0.0, from.y)

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var b: Builder = w.builder
	b.force_captured = true
	b.active = true
	w.inventory.items = {&"wood": 60, &"stone": 60, &"fiber": 60}
	var sp: Vector2 = w.terrain.find_spawn()
	var fs := flat_site(w, sp)
	print("INFO ebener Grund bei (%.0f, %.0f), Hoehe %.1f, Start (%.0f, %.0f)" % [fs.x, fs.z, w.terrain.height_at(fs.x, fs.z), sp.x, sp.y])
	var x0 := snappedf(fs.x, 2.0)
	var z0 := snappedf(fs.z, 2.0)
	var uid: int = b.place(&"wall", Vector3(x0, w.terrain.height_at(x0, z0), z0), 0)
	b.begin_move(uid)
	# Blick auf einen Punkt 4 m neben der Wand, aus 9 m Entfernung
	var target := Vector3(x0 + 4.0, w.terrain.height_at(x0 + 4.0, z0), z0)
	var from := Vector2(x0 + 2.0, z0 + 9.0)
	w.player.place_at(from.x, from.y)
	var d := Vector2(target.x - from.x, target.z - from.y)
	w.player.yaw = atan2(-d.x, -d.y)
	var eye_y: float = w.terrain.height_at(from.x, from.y) + 1.7
	w.player.pitch = atan2(target.y - eye_y, d.length())
	w.player.rotation.y = w.player.yaw
	w.player.camera.rotation.x = w.player.pitch
	w.vegetation.update_tiles(w.player.position, true, 60.0)
	b._process(0.0)
	await frames(6)
	var img: Image = root.get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	img.save_png("res://renders/96_modul_verschoben.png")
	var green := 0
	var yellow := 0
	for y in range(100, 600):
		for x in img.get_width():
			if y < 240 and x < 460:
				continue
			var c := img.get_pixel(x, y)
			if c.g > 0.55 and c.g > c.r * 1.25 and c.g > c.b * 1.25 and c.h > 0.26 and c.h < 0.42 and c.s > 0.45 and c.v > 0.5:
				green += 1
			if c.r > 0.7 and c.g > 0.6 and c.b < 0.45 and c.r - c.b > 0.35:
				yellow += 1
	print("METRIC geist_gruen_pixel %d umriss_gelb_pixel %d" % [green, yellow])
	check("Geist am Fadenkreuz sichtbar (gruene Pixel)", green >= 300, "%d" % green)
	check("altes Modul als gelber Umriss sichtbar", yellow >= 100, "%d" % yellow)
	check("das echte Modul ist beim Tragen ausgeblendet, der Datensatz steht am alten Platz", not (b._nodes[uid] as Node3D).visible and absf(b.piece_by_uid(uid)["pos"].x - x0) < 0.6, "")
	quit(1 if fails > 0 else 0)
