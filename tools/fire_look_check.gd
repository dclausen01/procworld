extends SceneTree

## T396: Feuer-Optik. Lagerfeuer nachts auf einer grauen Bodenplatte, Fenster 1280x720.
## (1) Farbverlauf der Flamme im Bild: unteres, mittleres, oberes Drittel der Flammenpixel (Pixel, die sich beim Ausblenden der Kegel aendern):
##     unten heller/weisslicher als Mitte, Mitte gelber als oben, oben roetlicher - je Schritt >= 8 % Farbabstand (Summe |dr|+|dg|+|db| / 3 >= 0,08).
## (2) Funken: bei Kamera <= 15 m mindestens 2 Funkenpixelgruppen im Bild (Bildunterschied zu "Funken aus"), bei 40 m keine und kein Knoten sichtbar; Funken steigen (Hoehe wechselt).
## (3) Bodenlicht: Fleck 1,5 m vor dem Feuer mit Licht >= 8 % heller als ohne Licht (gleiches Bild, Lichtknoten aus).
## (4) Glutbett: das Kernstueck im Feuer ist nicht mehr gelb (Rotanteil dominiert, Gruen <= 60 % von Rot).
## Gegenprobe Stand b3016: Verlauf fehlt (alle Kegel einfarbig-orange), keine Funken.
var fails := 0
var w: Node
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_texture().get_image()

func dist(a: Color, b: Color) -> float:
	return (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0

func lum(c: Color) -> float:
	return 0.299 * c.r + 0.587 * c.g + 0.114 * c.b

## Pixel, die sich zwischen zwei Bildern aendern.
func diff_px(a: Image, b: Image, thr: float = 0.08) -> Array:
	var out: Array = []
	for y in range(60, 660):
		for x in range(300, 980):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr:
				out.append(Vector2i(x, y))
	return out

func mean_col(img: Image, px: Array) -> Color:
	var r := 0.0
	var g := 0.0
	var b := 0.0
	for k: Vector2i in px:
		var c := img.get_pixelv(k)
		r += c.r
		g += c.g
		b += c.b
	var n := float(maxi(px.size(), 1))
	return Color(r / n, g / n, b / n)

## Zusammenhaengende Gruppen (4er-Nachbarschaft).
func groups(px: Array) -> int:
	var left := {}
	for k in px:
		left[k] = true
	var n := 0
	for k in px:
		if not left.has(k):
			continue
		n += 1
		var stack := [k]
		left.erase(k)
		while not stack.is_empty():
			var c: Vector2i = stack.pop_back()
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1)]:
				var q: Vector2i = c + d
				if left.has(q):
					left.erase(q)
					stack.append(q)
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 23.0
	w.time_of_day.set_process(false)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	var wt: Weather = w.weather
	wt.force(&"clear")
	wt.show_precip = false
	wt.set_process(false)
	wt.wind = 0.0
	var t: HeightField = w.terrain
	var spot = t.find_spawn()
	var sx: float = spot.x
	var sz: float = spot.z if spot is Vector3 else spot.y
	var at := Vector3(sx, t.height_at(sx, sz) + 12.0, sz)
	var b: Builder = w.builder
	var floor_mi := MeshInstance3D.new()
	var fm := BoxMesh.new()
	fm.size = Vector3(40.0, 0.2, 40.0)
	floor_mi.mesh = fm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.5, 0.5, 0.5)
	floor_mi.material_override = mat
	floor_mi.position = at + Vector3(0.0, -0.1, 0.0)
	w.add_child(floor_mi)
	b.pieces.append({"uid": 8901, "id": &"campfire", "pos": at, "rot": 0, "supported": true, "burn": 600.0})
	b._spawn_node(b.piece_by_uid(8901))
	b.set_daylight(0.0)
	cam = Camera3D.new()
	cam.fov = 45.0
	w.add_child(cam)
	cam.current = true
	var node: Node3D = b._nodes[8901]
	var smoke := node.get_node_or_null("Smoke") as Node3D
	if smoke != null:
		smoke.visible = false
		smoke.set_process(false)
	cam.global_position = at + Vector3(0.0, 1.7, 3.6)
	cam.look_at(at + Vector3(0.0, 0.5, 0.6))
	await frames(8)
	var fa := node.get_node_or_null("Flame")
	if fa == null:
		check("Flamme vorhanden", false, "fehlt")
		quit(1)
		return
	fa.time_override = 40.0
	fa.set_process(false)
	fa.set("spark_near_override", 40.0)   # (1) misst nur die Flamme
	fa.apply(40.0)

	# (1) Farbverlauf
	var tilt: Node3D = fa._tilt
	var on: Image = await shot()
	for c in tilt.get_children():
		(c as Node3D).visible = false
	var off: Image = await shot()
	for c in tilt.get_children():
		(c as Node3D).visible = true
	fa.apply(40.0)
	var fl: Array = []
	for k: Vector2i in diff_px(on, off, 0.12):
		var pc := on.get_pixelv(k)
		if pc.r > 0.6 and pc.r > pc.b + 0.15:   # nur Flammenfarbe: das Wasser dahinter rauscht
			fl.append(k)
	var top := 100000
	var bot := -1
	for k: Vector2i in fl:
		top = mini(top, k.y)
		bot = maxi(bot, k.y)
	var h := bot - top
	var band_px: Array = [[], [], []]
	for k: Vector2i in fl:
		var f := float(k.y - top) / float(maxi(h, 1))
		band_px[mini(int(f * 3.0), 2)].append(k)
	# band 0 = oben, 2 = unten
	var cu := mean_col(on, band_px[2])
	var cm := mean_col(on, band_px[1])
	var co := mean_col(on, band_px[0])
	var d_ul := dist(cu, cm)
	var d_mo := dist(cm, co)
	check("Flammenverlauf: unten weisslich-hell, Mitte gelb-orange, oben rot - je Schritt >= 8 %% Farbabstand", fl.size() > 300 and h > 40 and d_ul >= 0.08 and d_mo >= 0.08 and lum(cu) > lum(cm) and lum(cm) > lum(co) and co.r > co.g * 1.5, "Pixel %d, Hoehe %d px, unten %s Mitte %s oben %s, Abstand %.3f / %.3f" % [fl.size(), h, str(cu), str(cm), str(co), d_ul, d_mo])
	on.save_png("res://renders/t396_flamme.png")

	# (2) Funken
	var sparks: Array = fa.get("_sparks") if fa.get("_sparks") != null else []
	var seen := 0
	var heights := {}
	var best := 0
	var prev: Image = null
	for tt in [40.0, 40.35, 40.7, 41.05, 41.4, 41.75]:
		fa.set("spark_near_override", 3.0)
		fa.apply(tt)
		var a: Image = await shot()
		var vis := 0
		for sp: Dictionary in sparks:
			if (sp["node"] as Node3D).visible:
				vis += 1
				heights[snappedf((sp["node"] as Node3D).position.y, 0.05)] = true
		seen = maxi(seen, vis)
		fa.set("spark_near_override", 40.0)
		fa.apply(tt)
		var z: Image = await shot()
		var g := groups(diff_px(a, z, 0.2))
		best = maxi(best, g)
		var vis_far := 0
		for sp: Dictionary in sparks:
			if (sp["node"] as Node3D).visible:
				vis_far += 1
		if vis_far > 0:
			check("Funken bei 40 m Abstand: kein Funkenknoten sichtbar", false, "%d sichtbar" % vis_far)
		if tt == 40.35:
			a.save_png("res://renders/t396_funken.png")
	check("Funken: bei <= 15 m bis zu >= 2 gleichzeitig sichtbar, im Bild >= 2 getrennte Funkenpunkte, Hoehen wechseln", seen >= 2 and best >= 2 and heights.size() >= 4, "Knoten max %d, Bildgruppen max %d, %d Hoehen" % [seen, best, heights.size()])
	fa.set("spark_near_override", -1.0)
	fa.apply(40.0)

	# (3) Bodenlicht: Fleck 1,5 m vor dem Feuer
	var pt: Vector2 = cam.unproject_position(at + Vector3(0.0, 0.0, 1.5))
	var light := node.get_node("Light") as OmniLight3D
	var lit: Image = await shot()
	light.visible = false
	var dark: Image = await shot()
	light.visible = true
	var l1 := 0.0
	var l0 := 0.0
	var n := 0
	for yy in range(int(pt.y) - 15, int(pt.y) + 16):
		for xx in range(int(pt.x) - 15, int(pt.x) + 16):
			l1 += lum(lit.get_pixel(xx, yy))
			l0 += lum(dark.get_pixel(xx, yy))
			n += 1
	l1 /= n
	l0 /= n
	check("Bodenlicht: Fleck 1,5 m vor dem Feuer >= 8 %% heller als ohne Licht", l1 >= l0 * 1.08, "mit %.3f, ohne %.3f (+%.1f %%) bei Bildpunkt %s" % [l1, l0, 100.0 * (l1 / maxf(l0, 0.0001) - 1.0), str(pt)])
	var core: Variant = null
	for c in node.get_children():
		if c is MeshInstance3D and (c as MeshInstance3D).has_meta("emit"):
			var mm := (c as MeshInstance3D).material_override as StandardMaterial3D
			if mm != null and (core == null or (c as MeshInstance3D).mesh.get_aabb().size.y > 0.15):
				core = mm
	var ec: Color = (core as StandardMaterial3D).emission if core != null else Color(1, 1, 0)
	check("Glutbett: Kernstueck rot statt gelb (Emission Gruen <= 40 %% von Rot)", core != null and ec.g <= 0.4 * ec.r, "Emission %s" % str(ec))
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
