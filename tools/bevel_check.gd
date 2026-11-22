extends SceneTree

## T85/Fase: Huette (Boden, drei Waende, Tuer, Dach) mit und ohne angefaste Kantenschattierung aus derselben Pose. Pruefung: gleiche Silhouette (Maske der Module gegen das Bild ohne Module),
## Helligkeit +-5 %, Draw-Calls gleich, Randzonen-Kontrast der Module steigt. Schreibt renders/71_bevel_before.png und 71_bevel_after.png. Aufruf ueber tools/bevel_check.sh.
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

func lum(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	w.vegetation.visible = false
	w.flowers.visible = false
	var f: HeightField = w.terrain
	var b: Builder = w.builder
	var sp: Vector2 = f.find_spawn()
	var best := sp
	var best_span := 1e9
	for gx in range(-120, 121, 6):
		for gz in range(-120, 121, 6):
			var lo := 1e9
			var hi := -1e9
			for qx in range(-6, 7, 2):
				for qz in range(-6, 7, 2):
					var hh := f.height_at(sp.x + gx + qx, sp.y + gz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < best_span and lo > f.water_surface_at(sp.x + gx, sp.y + gz) + 4.0:
				best_span = hi - lo
				best = Vector2(sp.x + gx, sp.y + gz)
	var ox := snappedf(best.x, 2.0)
	var oz := snappedf(best.y, 2.0)
	var h := f.height_at(ox, oz)
	var cam: Camera3D = w.player.camera
	w.player.place_at(ox + 9.0, oz + 11.0)
	cam.global_position = Vector3(ox + 9.0, h + 5.0, oz + 11.0)
	cam.look_at(Vector3(ox, h + 1.5, oz))
	await frames(3)
	var empty: Image = await shot()
	var imgs := {}
	var calls := {}
	for tag in ["before", "after"]:
		Builder.bevel = tag == "after"
		w.inventory.items = {&"wood": 200, &"fiber": 20, &"stone": 20}
		var uf := b.place(&"floor", Vector3(ox, h, oz), 0)
		var P: Vector3 = b.piece_by_uid(uf)["pos"]
		var top := P.y + 0.25
		b.place(&"wall", Vector3(P.x, top, P.z - 2.0), 0)
		b.place(&"wall", Vector3(P.x - 2.0, top, P.z), 1)
		b.place(&"wall", Vector3(P.x + 2.0, top, P.z), 1)
		b.place(&"door", Vector3(P.x, top, P.z + 2.0), 0)
		b.place(&"roof", Vector3(P.x, top + 3.0, P.z), 0)
		await frames(3)
		var img: Image = await shot()
		img.save_png("res://renders/71_bevel_%s.png" % tag)
		imgs[tag] = img
		calls[tag] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
		for p in b.pieces.duplicate():
			b.remove(p["uid"])
		await frames(2)
	Builder.bevel = true
	# Masken und Kennzahlen
	var mask := {"before": 0, "after": 0}
	var both := 0
	var sum := {"before": 0.0, "after": 0.0}
	var edge := {"before": 0.0, "after": 0.0}
	var n_edge := 0
	var dsum := 0.0
	var changed := 0
	for y in range(1, 719):
		for x in range(1, 1279):
			var e := empty.get_pixel(x, y)
			var cb: Color = imgs["before"].get_pixel(x, y)
			var ca: Color = imgs["after"].get_pixel(x, y)
			var mb := absf(e.r - cb.r) + absf(e.g - cb.g) + absf(e.b - cb.b) > 0.12
			var ma := absf(e.r - ca.r) + absf(e.g - ca.g) + absf(e.b - ca.b) > 0.12
			if mb:
				mask["before"] += 1
			if ma:
				mask["after"] += 1
			if mb and ma:
				both += 1
				sum["before"] += lum(cb)
				sum["after"] += lum(ca)
				var cb2: Color = imgs["before"].get_pixel(x + 1, y)
				var ca2: Color = imgs["after"].get_pixel(x + 1, y)
				edge["before"] += absf(lum(cb) - lum(cb2))
				edge["after"] += absf(lum(ca) - lum(ca2))
				var dl := absf(lum(ca) - lum(cb))
				dsum += dl
				if dl > 0.02:
					changed += 1
				n_edge += 1
	var sym := float(abs(mask["before"] - mask["after"])) / maxf(float(mask["before"]), 1.0)
	var bright: float = sum["after"] / maxf(sum["before"], 1e-9)
	print("INFO Fase: Maske %d / %d Pixel (Differenz %.2f %%), Helligkeit %.3f gegen %.3f, mittlere Pixel-zu-Pixel-Helligkeitsaenderung %.4f -> %.4f, Draw-Calls %d / %d" % [mask["before"], mask["after"], sym * 100.0, sum["after"] / maxf(both, 1), sum["before"] / maxf(both, 1), edge["before"] / maxf(n_edge, 1), edge["after"] / maxf(n_edge, 1), calls["before"], calls["after"]])
	check("Fase: gleiche Silhouette (Maske der Module)", sym < 0.01, "%.2f %% Unterschied bei %d Pixeln" % [sym * 100.0, mask["before"]])
	check("Fase: Gesamthelligkeit der Module +-5 %", absf(bright - 1.0) <= 0.05, "%+.1f %%" % ((bright - 1.0) * 100.0))
	check("Fase: Draw-Calls gleich", calls["before"] == calls["after"], "%d / %d" % [calls["before"], calls["after"]])
	var share := float(changed) / maxf(float(n_edge), 1.0)
	print("INFO Fase: %.1f %% der Modulpixel aendern ihre Helligkeit um mehr als 0,02 (mittlere Aenderung %.4f)" % [share * 100.0, dsum / maxf(n_edge, 1)])
	check("Fase wirkt (mehr als 3 % der Modulpixel veraendert) und bleibt dezent (weniger als 35 %, mittlere Aenderung < 0,03)", share > 0.03 and share < 0.35 and dsum / maxf(n_edge, 1) < 0.03, "%.1f %%, mittlere Aenderung %.4f" % [share * 100.0, dsum / maxf(n_edge, 1)])
	quit(1 if fails > 0 else 0)
