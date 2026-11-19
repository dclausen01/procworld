extends SceneTree

## T43: Bodenplatte im Gras in der echten Szene (Xvfb/Vulkan). Vergleicht drei Bilder derselben Ansicht:
##  A = Boden, Gras/Blumen mit der Sperre (Spielzustand)   B = Boden, Sperre aufgehoben (der alte Fehler)
##  C = Boden, Gras und Blumen komplett ausgeblendet (Referenz "kein Halm")
## A muss in der Plattenflaeche pixelgleich zu C sein, B muss davon abweichen (sonst waere der Test aussagelos).
## Aufruf ueber tools/floor_check.sh. Schreibt renders/28_floor_grass.png (A) und 28_floor_grass_old.png (B).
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

func diff_in(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				n += 1
	return n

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
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var fl: Flowers = w.flowers
	var veg: Vegetation = w.vegetation
	var player: PlayerController = w.player
	w.inventory.add(&"wood", 50)
	# Blumenreiche, flache Stelle mit viel Gras darum
	var best := Vector3.ZERO
	var best_n := -1
	for k in range(0, fl.xf.size(), 7):
		var o := fl.xf[k].origin
		var near_ruin := false
		for s in w.ruins.sites:
			if Vector2(o.x - s["pos"].x, o.z - s["pos"].z).length() < 60.0:
				near_ruin = true
		if near_ruin or absf(o.x) > 300.0 or absf(o.z) > 300.0:
			continue
		var n := 0
		for q in range(0, fl.xf.size(), 3):
			if Vector2(fl.xf[q].origin.x - o.x, fl.xf[q].origin.z - o.z).length() < 4.0:
				n += 1
		var span := absf(f.height_at(o.x + 2, o.z) - f.height_at(o.x - 2, o.z)) + absf(f.height_at(o.x, o.z + 2) - f.height_at(o.x, o.z - 2))
		if span < 0.6 and n > best_n:
			best_n = n
			best = o
	var uid := b.place(&"floor", Vector3(best.x, f.height_at(best.x, best.z), best.z), 0)
	check("T43 Boden gesetzt", uid > 0, "bei %s, %d Blumen im 4-m-Umkreis" % [str(best), best_n])
	var P: Vector3 = b.piece_by_uid(uid)["pos"]
	var rect: Rect2 = b.floor_rects(0.0)[0]
	# Kamera: Spielerkamera, schraeg von oben auf die Platte
	player.place_at(P.x, P.z + 8.0)
	veg.update_near_grass(P)
	var cam: Camera3D = player.camera
	cam.global_position = P + Vector3(0, 9.0, 6.0)   # Blick von oben, damit kein Halm im Vordergrund die Platte verdeckt
	cam.look_at(P + Vector3(0, 0.2, 0))
	await frames(3)
	var pts := []
	for c in [Vector2(rect.position.x, rect.position.y), Vector2(rect.end.x, rect.position.y), Vector2(rect.end.x, rect.end.y), Vector2(rect.position.x, rect.end.y)]:
		pts.append(cam.unproject_position(Vector3(c.x, f.height_at(c.x, c.y) + 0.1, c.y)))
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.y))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.y))
	# Nur das Innere: halbe Grundflaeche, Mitte (der Plattenrand ist perspektivisch unscharf, Wandkanten liegen ausserhalb)
	var mid := (lo + hi) * 0.5
	var half := (hi - lo) * 0.25
	var area := Rect2i(Vector2i(mid - half), Vector2i(half * 2.0))
	check("T43 Messflaeche im Bild", Rect2i(0, 0, 1280, 720).encloses(area) and area.size.x > 60 and area.size.y > 20, str(area))
	var a: Image = await shot()
	a.save_png("res://renders/28_floor_grass.png")
	# B: Sperre aufheben (alter Zustand)
	var none: Array[Rect2] = []
	var all_map := Rect2(-1e5, -1e5, 2e5, 2e5)
	veg.apply_blocked(none, all_map)
	fl.apply_blocked(none, all_map)
	var bimg: Image = await shot()
	bimg.save_png("res://renders/28_floor_grass_old.png")
	# C: alles Gras/Blumen aus
	veg.grass.visible = false
	veg.grass_near.visible = false
	fl.visible = false
	var cimg: Image = await shot()
	var d_ac := diff_in(a, cimg, area)
	var d_bc := diff_in(bimg, cimg, area)
	check("T43 Platte ohne Halm (Bild mit Sperre == Bild ohne Gras)", d_ac == 0, "%d abweichende Pixel in %s (%d Pixel)" % [d_ac, str(area), area.get_area()])
	check("T43 Test nicht aussagelos (ohne Sperre stehen Halme durch die Platte)", d_bc > 20, "%d abweichende Pixel ohne Sperre" % d_bc)
	# Rand: ausserhalb der Platte bleibt Gras
	var outside := Rect2i(Vector2i(lo.x - 200, lo.y - 60), Vector2i(150, 120)).intersection(Rect2i(0, 0, 1280, 720))
	var d_out := diff_in(a, cimg, outside)
	check("T43 neben der Platte waechst weiter Gras", d_out > 200, "%d Pixel Unterschied zum Bild ohne Gras in %s" % [d_out, str(outside)])
	quit(1 if fails > 0 else 0)
