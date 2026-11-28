extends SceneTree

## T68: Werkstatt-Ruine und Aussichtsturm in der echten Szene (Xvfb/Vulkan). Je POI: Bild nahe (Gebaeude ueber dem Bild ohne POIs, Fundstueck sichtbar:
## goldene Pixel), E nimmt das Fundstueck mit (einmal), Turm von weitem sichtbar (Pixel gegen Bild ohne POIs in ~220 m).
## Schreibt renders/50_poi_workshop.png und 51_poi_tower.png (+ 51_poi_tower_far.png). Aufruf ueber tools/landmark_check.sh.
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

func diff_count(a: Image, b: Image) -> int:
	var n := 0
	for y in range(0, a.get_height(), 2):
		for x in range(0, a.get_width(), 2):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.25:
				n += 1
	return n * 4

func gold_px(img: Image) -> int:
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r > 0.8 and c.g > 0.55 and c.b < 0.5 and c.r - c.b > 0.4:
				n += 1
	return n * 4

func look(w, cam_pos: Vector3, target: Vector3) -> void:
	var player: PlayerController = w.player
	player.place_at(cam_pos.x, cam_pos.z)
	var cam: Camera3D = player.camera
	cam.global_position = cam_pos
	cam.look_at(target)
	await frames(3)

## Kameraplatz mit freier Sicht (Gelaende darunter) auf `target`: aus 16 Richtungen im Abstand d, hoechstens `lift` ueber dem Boden.
func clear_view(f: HeightField, target: Vector3, d: float, lift: float) -> Vector3:
	var best := Vector3.ZERO
	var best_free := -1.0
	for k in 16:
		var a := float(k) / 16.0 * TAU
		var cp := Vector3(target.x + cos(a) * d, 0, target.z + sin(a) * d)
		if f.height_at(cp.x, cp.z) < f.water_level + 1.0:
			continue
		cp.y = f.height_at(cp.x, cp.z) + lift
		var free := 0.0
		for i in range(1, 40):
			var t := float(i) / 40.0
			var q := cp.lerp(target, t)
			if f.height_at(q.x, q.z) < q.y - 0.5:
				free += 1.0
		if free > best_free:
			best_free = free
			best = cp
	return best

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 10.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	w.flowers.visible = false
	var out := {"workshop": "50_poi_workshop", "tower": "51_poi_tower"}
	var seen := []
	for seg in [Vector2i.ZERO, Vector2i(1, 0)]:   # T198: der Turm steht in der Heimat, die Werkstatt in (1,0)
		if seg != Vector2i.ZERO:
			w.segments.force_switch(seg)
			var sp: Vector2 = w.terrain.find_spawn()
			w.player.place_at(sp.x, sp.y)
			w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
			w.wildlife.visible = false
			w.creatures.visible = false
			w.flowers.visible = false
			await frames(3)
		var pois: Pois = w.pois
		var f: HeightField = w.terrain
		for l: Dictionary in w.ruins.landmarks:
			var kind: StringName = l["kind"]
			if not out.has(str(kind)):
				continue   # T159: das Plateau (Bernsteinherz) prueft amber_check mit eigenem Render 111
			seen.append(str(kind))
			var c: Vector3 = l["pos"]
			var tgt := Vector3(c.x, c.y + (0.8 if kind == &"workshop" else 4.5), c.z)
			var cp := clear_view(f, tgt, 11.0 if kind == &"workshop" else 18.0, 3.2)
			pois.visible = true
			await look(w, cp, tgt)
			var with_img := await shot()
			with_img.save_png("res://renders/%s.png" % out[kind])
			pois.visible = false
			var none_img := await shot()
			pois.visible = true
			var dif := diff_count(with_img, none_img)
			check("T68 %s im Bild (Pixel gegen Bild ohne POIs)" % kind, dif > 6000, "%d Pixel" % dif)
			var gold := gold_px(with_img)
			check("T68 %s: Fundstueck sichtbar (goldene Pixel)" % kind, gold > 20, "%d Pixel" % gold)
			# E am Fundstueck: einmal
			var fund: StringName = l["fund"]
			w.player.global_position = l["relic"] + Vector3(0.5, -1.2, 0)
			var ev := InputEventKey.new()
			ev.physical_keycode = KEY_E
			ev.pressed = true
			Input.parse_input_event(ev)
			await frames(3)
			check("T68 %s: E nimmt %s mit" % [kind, fund], pois.funde.has(fund), str(pois.funde.keys()))
			var n_funde := pois.funde.size()
			Input.parse_input_event(ev)
			await frames(3)
			check("T68 %s: nur einmal einsammelbar" % kind, pois.funde.size() == n_funde and pois.try_loot(l["relic"]) == &"", "Funde %d" % pois.funde.size())
			if kind == &"tower":
				# weithin sichtbar: ~220 m entfernt, Pixel des Turms gegen Bild ohne POIs
				var far := clear_view(f, Vector3(c.x, c.y + 7.0, c.z), 220.0, 8.0)
				print("INFO T68 Turm: Betrachter ", roundi(far.distance_to(Vector3(c.x, c.y + 7.0, c.z))), " m entfernt")
				await look(w, far, Vector3(c.x, c.y + 7.0, c.z))
				var far_img := await shot()
				far_img.save_png("res://renders/51_poi_tower_far.png")
				pois.visible = false
				var far_none := await shot()
				pois.visible = true
				var fd := diff_count(far_img, far_none)
				check("T68 Turm von weitem (220 m) sichtbar", fd > 150, "%d Pixel" % fd)
	check("T68/T198: Werkstatt (in (1,0)) und Turm (Heimat) je einmal geprueft", seen == ["tower", "workshop"], str(seen))
	quit(1 if fails > 0 else 0)
