extends SceneTree

## T101: Handmodell an steilen Flanken. Misst im unteren Drittel die Pixel, die sich von der leeren Hand unterscheiden (= sichtbares Modell), im Freien und
## an einer steilen Flanke (Blick zur Wand, Ruecken zur Wand, entlang der Wand; drei Aufnahmen entlang der Wand). Aufruf ueber tools/hand_wall_check.sh.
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

func bottom_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(480, 720):
		for x in range(0, 1280):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

## Pixel des Modells an Position p, Blickrichtung dir (xz): Bild mit Axt gegen Bild ohne.
func model_pixels(w, p: Vector2, dir: Vector2, tag: String) -> int:
	var hand: HandTool = w.hand
	var player: PlayerController = w.player
	player.place_at(p.x, p.y)
	player.yaw = atan2(-dir.x, -dir.y)
	player.rotation.y = player.yaw
	hand.select(&"axe")
	await frames(40)   # Gelaendekacheln und Vegetation nachladen lassen
	var a: Image = await shot()
	a.save_png("res://renders/80_hand_%s.png" % tag)
	hand.select(&"")
	var b: Image = await shot()
	hand.select(&"axe")
	return bottom_diff(a, b)

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.flowers.visible = false
	w.wildlife.visible = false
	w._hud_layer.visible = false
	w.hand.owned[&"axe"] = true
	var f: HeightField = w.terrain
	var n := f.config.resolution
	# steilste Flanke an Land: Gefaelle >= tan 60, weit vom Wasser; Position = Fuss der Flanke (Hoehe dort ~ 1,7 m unter der Flanke 1 m voraus)
	var best := Vector2.ZERO
	var best_dir := Vector2.ZERO
	var best_g := 0.0
	for j in range(8, n - 8, 2):
		for i in range(8, n - 8, 2):
			var x := (i - n * 0.5) * f.cell
			var z := (j - n * 0.5) * f.cell
			if f.heights[j * n + i] < f.water_level + 8.0:
				continue
			var gx := (f.heights[j * n + i + 1] - f.heights[j * n + i - 1]) / (2.0 * f.cell)
			var gz := (f.heights[(j + 1) * n + i] - f.heights[(j - 1) * n + i]) / (2.0 * f.cell)
			var g := sqrt(gx * gx + gz * gz)
			if g > best_g:
				best_g = g
				best = Vector2(x, z)
				best_dir = Vector2(gx, gz).normalized()   # bergauf
	print("INFO T101: steilste Flanke bei ", best, " Gefaelle ", best_g, " (", rad_to_deg(atan(best_g)), " Grad)")
	var open := Vector2.ZERO
	# Freifeld: flachste Stelle nahe Spawn
	var base: Vector2 = f.find_spawn()
	var flat_best := 1e9
	for oz in range(-120, 121, 8):
		for ox in range(-120, 121, 8):
			var hh := f.height_at(base.x + ox, base.y + oz)
			var s := absf(f.height_at(base.x + ox + 4, base.y + oz) - hh) + absf(f.height_at(base.x + ox, base.y + oz + 4) - hh)
			if s < flat_best and hh > f.water_level + 3.0:
				flat_best = s
				open = Vector2(base.x + ox, base.y + oz)
	var ref := await model_pixels(w, open, Vector2(0, -1), "open")
	var into := await model_pixels(w, best, best_dir, "into")
	var away := await model_pixels(w, best, -best_dir, "away")
	var side := best_dir.rotated(PI * 0.5)
	var along: Array[int] = []
	for k in 3:
		along.append(await model_pixels(w, best + side * (k * 1.5), side, "along%d" % k))
	print("INFO T101: Modellpixel frei %d, zur Wand %d, Ruecken zur Wand %d, entlang %s" % [ref, into, away, str(along)])
	check("T101 frei sichtbar", ref > 3000, str(ref))
	for pair in [["zur Wand", into], ["Ruecken zur Wand", away]]:
		var v: int = pair[1]
		check("T101 Modell an steiler Flanke (%s) wie im Freien (< 20 %% Abweichung)" % pair[0], absf(float(v - ref)) / float(ref) < 0.2, "%d gegen %d" % [v, ref])
	var lo: int = along.min()
	var hi: int = along.max()
	check("T101 kein Flackern entlang der Wand (drei Aufnahmen, gleiche Flaeche)", float(hi - lo) / float(maxi(hi, 1)) < 0.1, str(along))
	quit(1 if fails > 0 else 0)
