extends SceneTree

## T53: Regen/Schnee unter Dach in der echten Szene (Xvfb/Vulkan). Huette mit Dach, Kamera von vorn: im Innenraum (Rechteck vor
## der Rueckwand) duerfen keine Teilchen erscheinen, im Freien daneben schon. Vergleich: gleiches Bild mit/ohne Niederschlag
## (Zeit und Uhr stehen), je mit Abdeckung an und aus. Aufruf ueber tools/rain_cover_check.sh. Schreibt renders/37_rain_under_roof.png.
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

## Anteil der Pixel in r, die sich zwischen a und b merklich unterscheiden.
func diff_frac(a: Image, b: Image, r: Rect2i) -> float:
	var n := 0
	var tot := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			tot += 1
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.03:
				n += 1
	return float(n) / float(maxi(tot, 1))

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
	w._hud_layer.visible = false
	w.flowers.visible = false
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var player: PlayerController = w.player
	var wt: Weather = w.weather
	w.inventory.items = {&"wood": 80, &"stone": 30, &"fiber": 20}
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-160, 161, 8):
		for ox in range(-160, 161, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-10, 11, 2):
				for qx in range(-10, 11, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			var near_ruin := false
			for s in w.ruins.sites:
				if Vector2(s["pos"].x - px, s["pos"].z - pz).length() < 40.0:
					near_ruin = true
			if hi - lo < best_span and lo > f.water_level + 3.0 and not near_ruin:
				best_span = hi - lo
				best = Vector2(px, pz)
	var h := f.height_at(best.x, best.y)
	player.place_at(best.x, best.y + 9.0)
	var uf := b.place(&"floor", Vector3(best.x, h, best.y), 0)
	var F: Vector3 = b.piece_by_uid(uf)["pos"]
	var top := F.y + 0.25
	b.place(&"wall", Vector3(F.x, top, F.z - 2.0), 0)
	b.place(&"wall", Vector3(F.x - 2.0, top, F.z), 1)
	b.place(&"wall", Vector3(F.x + 2.0, top, F.z), 1)
	var ur := b.place(&"roof", Vector3(F.x, top + 3.0, F.z - 1.7), 0)
	check("T53 Huette steht", uf > 0 and ur > 0, "Boden %d, Dach %d (%s)" % [uf, ur, b.message])
	var cam: Camera3D = player.camera
	# Kamera steht im Innenraum nahe der offenen Vorderseite: nach hinten sieht sie nur Innenraum, nach vorn nur Freiland
	cam.global_position = Vector3(F.x, top + 1.7, F.z + 1.6)
	wt.follow_time = false
	wt.clock_running = false
	wt.forced_wind = 0.0
	# Bildbereich: Mitte des Bildes, einmal nach innen, einmal nach aussen
	var inner := Rect2i(240, 150, 800, 400)
	for kind in [&"rain", &"snow"]:
		wt.force(kind, 1.0)
		var res := {}
		for dir in ["in", "out"]:
			if dir == "in":
				cam.look_at(Vector3(F.x, top + 1.4, F.z - 2.0))
			else:
				cam.look_at(Vector3(F.x, top + 0.2, F.z + 8.0))
			wt.cover_enabled = true
			wt.refresh_cover(cam.global_position, true)
			wt.show_precip = false
			await frames(3)
			var dry: Image = await shot()
			wt.show_precip = true
			var on: Image = await shot()
			wt.cover_enabled = false
			wt.refresh_cover(cam.global_position, true)
			var off: Image = await shot()
			wt.cover_enabled = true
			wt.refresh_cover(cam.global_position, true)
			res[dir] = [diff_frac(dry, on, inner), diff_frac(dry, off, inner)]
			if kind == &"rain" and dir == "in":
				on.save_png("res://renders/37_rain_under_roof.png")
			if kind == &"rain" and dir == "out":
				on.save_png("res://renders/37_rain_under_roof_outside.png")
		var in_on: float = res["in"][0]
		var in_off: float = res["in"][1]
		var out_on: float = res["out"][0]
		var out_off: float = res["out"][1]
		check("T53 %s: Innenraum ohne Abdeckung nass (Kontrolle)" % kind, in_off > (0.003 if kind == &"rain" else 0.0001), "%.4f" % in_off)
		check("T53 %s: Innenraum mit Abdeckung trocken" % kind, in_on < 0.1 * in_off + 0.0005, "%.4f gegen %.4f" % [in_on, in_off])
		check("T53 %s: Freiland unveraendert" % kind, out_on > (0.003 if kind == &"rain" else 0.0015) and absf(out_on - out_off) < 0.25 * out_off, "%.4f gegen %.4f" % [out_on, out_off])
	print("INFO T53 Bildbereich ", inner)
	quit(1 if fails > 0 else 0)
