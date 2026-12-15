extends SceneTree

## T406: Kornfeld als Beet (Erde mit niedriger Einfassung), nicht als Holzkasten. Welt "klein", Seed 1337, mit Fenster.
## Bild: senkrechter Blick (Orthokamera) auf das Beet, daneben ein Zaun als Holz-Referenz. Farbton/Helligkeit der Referenz werden im selben Bild
## gemessen (kein fester Sollwert). Saeen ueber die echte Taste E, Wachstum ueber die Spieluhr (Farm._process), Gehen ueber echte Tasten (W).
## Gegenprobe: dieselbe Pruefung am alten Stand (origin/master vor T406) muss rot sein; Pixelproben mit ausgeblendetem Beet zeigen 0 Erdpixel.
var fails := 0
var w: Node
var farm: Node
var b: Builder
var t: HeightField
var p: Node3D
var cam: Camera3D
const HALF := 1.0   ## halbe Kantenlaenge des Moduls (2 x 2 m)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func secs(s: float) -> void:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while Time.get_ticks_msec() < end:
		await process_frame

func key(k: Key, hold := 0) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2 if (down == false or hold == 0) else hold)

func stock() -> void:
	for m: StringName in [&"wood", &"stone", &"fiber", &"clay"]:
		w.inventory.items[m] = 60

## Hoehenunterschied des Gelaendes im Quadrat |dx|,|dz| <= half um (x, z).
func relief(x: float, z: float, half: float) -> float:
	var lo := INF
	var hi := -INF
	for dx in [-half, 0.0, half]:
		for dz in [-half, 0.0, half]:
			var h := t.height_at(x + dx, z + dz)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo

## Ebener Platz (Gelaende im Umkreis von 3 m hoechstens 25 cm uneben): die Messung soll das Beet zeigen, nicht den Hang.
func put(id: StringName, c: Vector3, from_r := 6, to_r := 400) -> int:
	for r in range(from_r, to_r, 5):
		for k in 24:
			var q := Vector2.from_angle(TAU * k / 24.0) * float(r)
			var at := Vector3(c.x + q.x, 0.0, c.z + q.y)
			at.y = t.height_at(at.x, at.z)
			if at.y <= t.water_level + 0.5 or relief(at.x, at.z, 3.0) > 0.25:
				continue
			stock()
			var uid: int = b.place(id, at, 0)
			if uid > 0:
				return uid
	return -1

func shot() -> Image:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Bildpunkt (Pixel des Screenshots) eines Weltpunktes.
func px(img: Image, wp: Vector3) -> Vector2:
	var s := float(img.get_width()) / float(root.get_visible_rect().size.x)
	return cam.unproject_position(wp) * s

func median(a: Array) -> float:
	a.sort()
	return float(a[a.size() / 2]) if a.size() > 0 else 0.0

## Median von Farbton (Grad), Helligkeit und Saettigung in einem Fleck um (cx, cy).
func patch(img: Image, c: Vector2, r: int) -> Dictionary:
	var hs := []
	var vs := []
	var ss := []
	for y in range(int(c.y) - r, int(c.y) + r + 1):
		for x in range(int(c.x) - r, int(c.x) + r + 1):
			var col := img.get_pixel(x, y)
			hs.append(col.h * 360.0)
			vs.append(col.v)
			ss.append(col.s)
	return {"h": median(hs), "v": median(vs), "s": median(ss)}

static func hue_dist(a: float, b2: float) -> float:
	var d := absf(a - b2)
	return minf(d, 360.0 - d)

## Pixel im Quadrat |dx|,|dz| <= half um `center` (Weltpunkt in Hoehe y), die `pred` erfuellen; gibt [Anzahl, Gesamt].
func count_in(img: Image, center: Vector3, half: float, pred: Callable) -> Array:
	var a := px(img, center + Vector3(-half, 0, -half))
	var c := px(img, center + Vector3(half, 0, half))
	var n := 0
	var tot := 0
	for y in range(int(minf(a.y, c.y)), int(maxf(a.y, c.y)) + 1):
		for x in range(int(minf(a.x, c.x)), int(maxf(a.x, c.x)) + 1):
			tot += 1
			if pred.call(img.get_pixel(x, y)):
				n += 1
	return [n, tot]

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	farm = w.get_node_or_null("Farm")
	b = w.builder
	t = w.terrain
	p = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force_wind(0.5)
	var knowledge_list := []
	for i in 36:
		knowledge_list.append("probe:%d" % i)
	w.knowledge.restore(knowledge_list)
	var home: Vector3 = p.position
	await frames(5)

	# ---- Beet und Zaun setzen
	var field := put(&"field", home)
	check("Feld laesst sich setzen", field > 0, b.message)
	if field <= 0:
		quit(1)
		return
	var fp: Vector3 = b.piece_by_uid(field)["pos"]
	# Zaun ueber die Spielstand-Schiene setzen (das Bauen braucht eine Werkbank; hier zaehlt nur das Holz als Farbreferenz)
	var fence := 9100
	var fx := fp.x + 2.6
	var keep0: Array[Dictionary] = []
	for pc: Dictionary in b.pieces:
		keep0.append(pc)
	var fpc: Dictionary = (b.piece_by_uid(field) as Dictionary).duplicate(true)   # gleiche Felder wie ein echt gesetztes Teil (supported usw.)
	fpc["uid"] = fence
	fpc["id"] = &"fence"
	fpc["pos"] = Vector3(fx, t.height_at(fx, fp.z), fp.z)
	fpc.erase("grow")
	keep0.append(fpc)
	b.restore(keep0, 9101)
	await frames(4)
	check("Zaun als Holz-Referenz daneben gesetzt", b.piece_by_uid(fence).size() > 0, "")
	var zp: Vector3 = b.piece_by_uid(fence)["pos"]

	# ---- Netz: Einfassung und Flaeche (Maße aus den echten Netzen des gesetzten Moduls)
	var node: Node3D = b._nodes[field]
	var soil_top := -INF
	var boards := []
	for ch in node.get_children():
		if ch is MeshInstance3D and ch.name != "Clods" and (ch as MeshInstance3D).mesh != null:
			var sz: Vector3 = ((ch as MeshInstance3D).mesh as Mesh).get_aabb().size
			var c: Vector3 = (ch as MeshInstance3D).position
			if sz.x >= 1.99 and sz.z >= 1.99:
				soil_top = c.y + sz.y * 0.5
			else:
				boards.append({"c": c, "s": sz})
	# Brett = alles ausser der grossen Platte; die beiden langen Bretter (2,0 m) und die kurzen (1,9 m) zaehlen alle
	var long_boards := boards.filter(func(e): return maxf((e["s"] as Vector3).x, (e["s"] as Vector3).z) >= 1.5)
	check("Beet hat eine Erdplatte 2 x 2 m und Einfassung aus 4 Brettern", soil_top > -INF and long_boards.size() == 4, "Erdoberkante %.3f m, %d Bretter" % [soil_top, long_boards.size()])
	var hmin := INF
	var hmax := -INF
	var tmin := INF
	var tmax := -INF
	var inward := INF
	for e in long_boards:
		var s: Vector3 = e["s"]
		var c: Vector3 = e["c"]
		var vis := c.y + s.y * 0.5 - soil_top
		hmin = minf(hmin, vis)
		hmax = maxf(hmax, vis)
		var th := minf(s.x, s.z)
		tmin = minf(tmin, th)
		tmax = maxf(tmax, th)
		# innere Kante: Abstand von der Mitte bis zur Innenseite des Brettes quer zur Laenge
		var lateral := absf(c.x) if s.z > s.x else absf(c.z)
		inward = minf(inward, lateral - th * 0.5)
	check("Einfassung 6-10 cm hoch (sichtbar ueber der Erde, Toleranz 1 cm)", hmin >= 0.05 and hmax <= 0.11, "%.1f-%.1f cm" % [hmin * 100.0, hmax * 100.0])
	check("Einfassung 4-6 cm dick (Toleranz 1 cm)", tmin >= 0.03 and tmax <= 0.07, "%.1f-%.1f cm" % [tmin * 100.0, tmax * 100.0])
	check("Einfassung nur am Rand (innere Kante >= 0,9 m von der Mitte)", inward >= 0.9, "%.3f m" % inward)

	# ---- Bild von oben
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 3.6
	cam.near = 36.0   # nur Dinge bis 4 m ueber dem Beet: kein Baumkronen-Schatten im Messfeld
	cam.far = 200.0
	root.add_child(cam)
	cam.global_position = Vector3(fp.x + 0.5, fp.y + 40.0, fp.z)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.current = true
	for ch in w.get_children():   # Bedienflaeche aus: gemessen wird die Welt, nicht HUD-Text und Fadenkreuz
		if ch is CanvasLayer:
			(ch as CanvasLayer).visible = false
	for n2: Node in [w.vegetation, w.flowers, w.wildgrain, w.gathering]:   # Baeume, Blumen, Wildkorn, Sammelpflanzen aus: freie Sicht auf das Beet
		if n2 is Node3D:
			(n2 as Node3D).visible = false
	await frames(8)
	var base := await shot()
	base.save_png("res://renders/field_look_base.png")
	var top_y := fp.y + soil_top
	var zref := patch(base, px(base, zp + Vector3(0.45, 0.9, 0)), 2)   # Latte zwischen den Pfosten
	var zpost := patch(base, px(base, zp + Vector3(0.0, 1.1, 0)), 3)
	var wood_h: float = (zref["h"] + zpost["h"]) * 0.5
	var wood_v: float = (zref["v"] + zpost["v"]) * 0.5
	print("INFO Zaunbretter im Bild: Farbton %.1f / %.1f Grad, Helligkeit %.2f / %.2f" % [zref["h"], zpost["h"], zref["v"], zpost["v"]])
	var ctr := Vector3(fp.x, top_y, fp.z)
	var inner := 0.86   # Innenflaeche (Einfassung und 2 cm Rand ausgenommen)
	var is_soil := func(c: Color) -> bool: return hue_dist(c.h * 360.0, wood_h) >= 25.0 and c.v <= 0.6 * wood_v and c.s >= 0.15 and not (c.h * 360.0 >= 75.0 and c.h * 360.0 <= 170.0)   # nicht Holz, dunkel, nicht gruen (Gras)
	var is_wood := func(c: Color) -> bool: return hue_dist(c.h * 360.0, wood_h) <= 15.0 and c.v >= 0.55 * wood_v and c.s >= 0.3
	var bp := patch(base, px(base, ctr + Vector3(0.3, 0.19, -0.975)), 1)
	print("INFO Brett der Einfassung im Bild: Farbton %.1f Grad, Helligkeit %.2f, Saettigung %.2f" % [bp["h"], bp["v"], bp["s"]])
	var soil := count_in(base, ctr, inner, is_soil)
	var wood_in := count_in(base, ctr, inner, is_wood)
	var ring_out := count_in(base, ctr + Vector3(0, 0.07, 0), 1.0, is_wood)
	var ring_in := count_in(base, ctr + Vector3(0, 0.07, 0), 0.95, is_wood)
	var ring_n: int = ring_out[0] - ring_in[0]
	var ring_tot: int = ring_out[1] - ring_in[1]
	print("METRIC Erdpixel %d von %d (%.1f %%), Holzpixel in der Flaeche %d (%.1f %%), Holz auf der Einfassung %d von %d (%.1f %%)" % [soil[0], soil[1], 100.0 * soil[0] / soil[1], wood_in[0], 100.0 * wood_in[0] / wood_in[1], ring_n, ring_tot, 100.0 * ring_n / ring_tot])
	check("Beetflaeche: Erdpixel >= 70 %", soil[0] >= 0.70 * soil[1], "%.1f %%" % (100.0 * soil[0] / soil[1]))
	check("Beetflaeche: Holzpixel <= 8 %", wood_in[0] <= 0.08 * wood_in[1], "%.1f %%" % (100.0 * wood_in[0] / wood_in[1]))
	check("Einfassung sichtbar: Holzpixel im 7-cm-Rand >= 60 %", ring_n >= 0.60 * ring_tot, "%.1f %%" % (100.0 * ring_n / maxi(ring_tot, 1)))
	var sp := patch(base, px(base, ctr), 20)
	print("INFO Erde im Bild: Farbton %.1f Grad, Helligkeit %.2f, Saettigung %.2f" % [sp["h"], sp["v"], sp["s"]])
	check("Erde: Farbton-Abstand zu den Zaunbrettern >= 25 Grad", hue_dist(sp["h"], wood_h) >= 25.0, "%.1f Grad (Erde %.1f, Holz %.1f)" % [hue_dist(sp["h"], wood_h), sp["h"], wood_h])
	check("Erde: Helligkeit <= 60 %% der Zaunbretter", sp["v"] <= 0.6 * wood_v, "%.0f %% (%.2f / %.2f)" % [100.0 * sp["v"] / wood_v, sp["v"], wood_v])
	# Unebenheit: Helligkeit der Erde schwankt (Schollen), eine glatte Flaeche waere ~einfarbig
	var vs := []
	var a := px(base, ctr + Vector3(-0.8, 0, -0.8))
	var c2 := px(base, ctr + Vector3(0.8, 0, 0.8))
	for y in range(int(minf(a.y, c2.y)), int(maxf(a.y, c2.y)), 2):
		for x in range(int(minf(a.x, c2.x)), int(maxf(a.x, c2.x)), 2):
			vs.append(base.get_pixel(x, y).v)
	var mean := 0.0
	for v: float in vs:
		mean += v
	mean /= vs.size()
	var varsum := 0.0
	for v: float in vs:
		varsum += (v - mean) * (v - mean)
	var sd := sqrt(varsum / vs.size())
	check("Erde ist unregelmaessig (Helligkeits-Streuung / Mittel >= 6 %)", sd / mean >= 0.06, "%.1f %%" % (100.0 * sd / mean))

	# Gegenprobe im Bild: ohne Beet keine Erdpixel
	node.visible = false
	await frames(3)
	var off := await shot()
	var soil_off := count_in(off, ctr, inner, is_soil)
	check("Gegenprobe: Beet ausgeblendet -> Erdpixel < 5 %", soil_off[0] < 0.05 * soil_off[1], "%.1f %%" % (100.0 * soil_off[0] / soil_off[1]))
	node.visible = true
	await frames(3)

	# ---- Wachstumsstufen: saeen mit E (echter Spielweg), Zeit ueber die Spieluhr
	p.position = Vector3(fp.x - 0.4, fp.y + 0.15, fp.z + 1.7)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.camera.rotation.x = -0.5
	p.reset_fall()
	await frames(6)
	w.inventory.items = {&"seed": 1}
	await key(KEY_E)
	check("E saet (Saatgut verbraucht, grow 0)", float(b.piece_by_uid(field).get("grow", -1.0)) >= 0.0 and w.inventory.count(&"seed") == 0, str(b.piece_by_uid(field).get("grow")))
	await secs(0.6)
	cam.current = true
	await frames(4)
	var tod: TimeOfDay = w.time_of_day
	var green := func(c: Color) -> bool: return c.s >= 0.4 and c.v >= 0.2 and c.h * 360.0 >= 75.0 and c.h * 360.0 <= 150.0
	var gold := func(c: Color) -> bool: return c.s >= 0.55 and c.v >= 0.55 and c.h * 360.0 >= 38.0 and c.h * 360.0 <= 62.0 and hue_dist(c.h * 360.0, wood_h) >= 8.0
	var img1 := await shot()
	var g1 := count_in(img1, ctr, inner, green)
	var th0 := tod.total_hours()
	tod.day = int((th0 + 24.0) / 24.0)
	tod.hour = fposmod(th0 + 24.0, 24.0)
	await secs(0.8)
	var img2 := await shot()
	var g2 := count_in(img2, ctr, inner, green)
	var gr2 := float(b.piece_by_uid(field).get("grow", -1.0))
	var th1 := tod.total_hours()
	tod.day = int((th1 + 24.5) / 24.0)
	tod.hour = fposmod(th1 + 24.5, 24.0)
	await secs(0.8)
	var img3 := await shot()
	img3.save_png("res://renders/field_look_reif.png")
	img2.save_png("res://renders/field_look_halb.png")
	img1.save_png("res://renders/field_look_gesaet.png")
	var g3 := count_in(img3, ctr, inner, gold)
	var g3g := count_in(img3, ctr, inner, green)
	var f1: float = 100.0 * g1[0] / g1[1]
	var f2: float = 100.0 * g2[0] / g2[1]
	var f3: float = 100.0 * g3[0] / g3[1]
	print("METRIC Stufen: gesaet %.1f %% gruen, halb (grow %.1f) %.1f %% gruen, reif %.1f %% gold (%.1f %% gruen)" % [f1, gr2, f2, f3, 100.0 * g3g[0] / g3g[1]])
	check("Stufe gesaet: 10-20 % Gruenflaeche", f1 >= 10.0 and f1 <= 20.0, "%.1f %%" % f1)
	check("Stufe halbhoch: 40-60 % Gruenflaeche", f2 >= 40.0 and f2 <= 60.0, "%.1f %% bei grow %.1f" % [f2, gr2])
	check("Stufe reif: >= 85 % Goldflaeche", f3 >= 85.0, "%.1f %%" % f3)
	check("Stufen unterscheidbar: je >= 200 Pixel mehr als die Vorstufe", g2[0] - g1[0] >= 200 and g3[0] - g2[0] >= 200, "%d -> %d -> %d" % [g1[0], g2[0], g3[0]])
	# Einfassung bleibt auch bei reifem Korn sichtbar (Pixel im Rand)
	var ring3 := count_in(img3, ctr + Vector3(0, 0.07, 0), 1.0, is_wood)
	var ring3i := count_in(img3, ctr + Vector3(0, 0.07, 0), 0.95, is_wood)
	check("Einfassung bei reifem Korn weiter sichtbar (Holzpixel im Rand >= 40 %)", (ring3[0] - ring3i[0]) >= 0.4 * (ring3[1] - ring3i[1]), "%.1f %%" % (100.0 * (ring3[0] - ring3i[0]) / (ring3[1] - ring3i[1])))

	# ---- Ernte ueber E: Ertrag unveraendert (Grenzen aus Farm, nicht aus diesem Check)
	w.inventory.items = {}
	await key(KEY_E)
	var got: int = w.inventory.count(&"grain")
	check("E erntet das reife Korn: Ertrag in den Grenzen von Farm", got >= Farm.YIELD_MIN and got <= Farm.YIELD_MAX and float(b.piece_by_uid(field).get("grow", 0.0)) < 0.0, "%d Korn (Farm %d-%d)" % [got, Farm.YIELD_MIN, Farm.YIELD_MAX])
	await secs(0.5)
	var after := await shot()
	var g_after := count_in(after, ctr, inner, green)
	var gold_after := count_in(after, ctr, inner, gold)
	check("Nach der Ernte: Halme weg, wieder Erde (Erdpixel >= 70 %, Gruen/Gold < 5 %)", count_in(after, ctr, inner, is_soil)[0] >= 0.70 * soil[1] and g_after[0] + gold_after[0] < 0.05 * soil[1], "")

	# ---- Gehen: Beet bleibt begehbar (gleiche Kollision), echte Taste W
	cam.current = false
	var yaw_east := -PI * 0.5
	p.position = Vector3(fp.x - 2.4, t.height_at(fp.x - 2.4, fp.z) + 0.1, fp.z)
	p.velocity = Vector3.ZERO
	p.yaw = yaw_east
	p.rotation.y = yaw_east
	p.camera.rotation.x = 0.0
	p.reset_fall()
	p.set_physics_process(true)
	await frames(10)
	var x0: float = p.position.x
	Input.action_release("sprint")
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	var maxy := -INF
	var crossed := false
	for i in 480:
		await physics_frame
		if absf(p.position.x - fp.x) <= 0.9 and absf(p.position.z - fp.z) <= 0.9:
			maxy = maxf(maxy, p.position.y)
		if p.position.x > fp.x + 1.3:
			crossed = true
			break
	print("INFO Gehtest: Ende x %.2f z %.2f y %.2f (Boden %.2f, Erdoberkante %.2f), Boden unter x-Rand %.2f / Beetmitte %.2f" % [p.position.x - fp.x, p.position.z - fp.z, p.position.y, t.height_at(p.position.x, p.position.z), top_y, t.height_at(fp.x - 1.4, fp.z), t.height_at(fp.x, fp.z)])
	ev.pressed = false
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await frames(4)
	check("Beet laesst sich mit W ueberqueren (kein Hindernis durch die Einfassung), man steht dabei auf der Erde", crossed and maxy >= top_y - 0.02 and maxy <= top_y + 0.10, "x %.2f -> %.2f, hoechster Punkt auf der Erde %.2f m ueber der Erdoberkante" % [x0 - fp.x, p.position.x - fp.x, maxy - top_y])
	p.set_physics_process(false)

	# ---- Rezept: gleiche Grundflaeche und gleiche Erdbox wie vorher, nur Einfassung innerhalb
	var rec := Recipes.find(&"field")
	var reach := 0.0
	var top := -INF
	for bx: Dictionary in rec["boxes"]:
		reach = maxf(reach, maxf(absf(bx["c"].x) + bx["s"].x * 0.5, absf(bx["c"].z) + bx["s"].z * 0.5))
		top = maxf(top, bx["c"].y + bx["s"].y * 0.5)
	check("Grundflaeche unveraendert 2 x 2 m (kein Teil ragt ueber 1,0 m), Rezept Faser 3", reach <= HALF + 0.001 and rec["cost"] == {&"fiber": 3}, "Reichweite %.3f m, Oberkante %.3f m" % [reach, top])

	# ---- alter Spielstand: Feld mit grow aus dem Stand vor T406 laedt und zeigt das Beet
	var old_pc: Dictionary = (b.piece_by_uid(field) as Dictionary).duplicate(true)
	old_pc["uid"] = 9001
	old_pc["pos"] = Vector3(fp.x + 12.0, t.height_at(fp.x + 12.0, fp.z), fp.z)
	old_pc["grow"] = 20.0
	var keep: Array[Dictionary] = []
	for pc: Dictionary in b.pieces:
		keep.append(pc)
	keep.append(old_pc)
	b.restore(keep, 9002)
	await frames(6)
	farm.refresh_crops()
	await frames(4)
	var n2: Node3D = b._nodes.get(9001)
	var has_clods := n2 != null and n2.get_node_or_null("Clods") != null
	check("Alter Spielstand (Feld mit grow 20) laedt ohne Absturz: Beet mit Schollen und Halmen", has_clods and farm._crops.has(9001), "Schollen %s, Halme %s" % [str(has_clods), str(farm._crops.has(9001))])

	# ---- Bildzeit: 12 reife Beete im Blick, sichtbar gegen ausgeblendet (je 3 Runden zu 40 Bildern). Delta = Kosten der Beete; Vergleich neu/alt ueber dasselbe Skript.
	for ch in w.get_children():
		if ch is CanvasLayer:
			(ch as CanvasLayer).visible = true
	for n3: Node in [w.vegetation, w.flowers, w.wildgrain, w.gathering]:
		if n3 is Node3D:
			(n3 as Node3D).visible = true
	var many: Array[Dictionary] = []
	for pc: Dictionary in b.pieces:
		many.append(pc)
	var uids := []
	var base_pc: Dictionary = (b.piece_by_uid(field) as Dictionary)
	for i in 12:
		var q := Dictionary(base_pc.duplicate(true))
		var gx := fp.x + 6.0 + 2.5 * float(i % 4)
		var gz := fp.z - 3.75 + 2.5 * float(i / 4)
		q["uid"] = 9300 + i
		q["pos"] = Vector3(gx, Farm.field_height(Vector3(gx, 0, gz), t), gz)
		q["grow"] = float(Farm.GROW_H)
		many.append(q)
		uids.append(9300 + i)
	b.restore(many, 9400)
	await frames(6)
	farm.refresh_crops()
	p.position = Vector3(fp.x - 2.0, t.height_at(fp.x - 2.0, fp.z) + 0.15, fp.z)
	p.velocity = Vector3.ZERO
	p.yaw = -PI * 0.5
	p.rotation.y = p.yaw
	p.camera.rotation.x = -0.2
	p.reset_fall()
	await frames(10)
	var on_ms := []
	var off_ms := []
	for round in 3:
		for vis in [true, false]:
			for u: int in uids:
				(b._nodes[u] as Node3D).visible = vis
				if farm._crops.has(u):
					(farm._crops[u]["node"] as Node3D).visible = vis
			await frames(6)
			var ts := []
			for i in 40:
				var t0 := Time.get_ticks_usec()
				await RenderingServer.frame_post_draw
				ts.append(float(Time.get_ticks_usec() - t0) / 1000.0)
			ts.sort()
			(on_ms if vis else off_ms).append(ts[ts.size() / 2])
	on_ms.sort()
	off_ms.sort()
	var d: float = float(on_ms[1]) - float(off_ms[1])
	print("METRIC Bildzeit: 12 Beete sichtbar %.1f ms, ausgeblendet %.1f ms: Kosten der Beete %.2f ms = %.2f %% (Median aus 3 Runden)" % [on_ms[1], off_ms[1], d, 100.0 * d / float(off_ms[1])])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
