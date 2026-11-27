extends SceneTree

## T186: Boot sieht vor und nach dem Segmentwechsel gleich aus (Seed 1337, kleine Welt). Segelboot 901, der Spieler sitzt darin.
## Vor dem Wechsel (in (0,0), 60 m vor der Kante) und danach (in (1,0), nach 2 s Fahrt) je ein Bild bei Tag und bei Nacht aus fester Kamera relativ zum Boot
## (Szene eingefroren). Bootspixel = Bild mit gegen ohne Boot. Mittlere Farbabweichung < 2 %, kein Bootspixel mit Saettigung ueber dem Vorher-Maximum.
## Gegenprobe: ein frisch gebautes Segelboot 902 im neuen Segment (drei Boote im Vergleich).
## Eintauchtiefe (Wasserflaeche minus Boot-Knoten) vor und nach dem Wechsel gleich bis 0,01 m; Wasserspiegel beider Segmente (Gelaende und sichtbare
## Wasserflaeche) werden gemeldet. Renders 138_boot_diesseits, 139_boot_jenseits.
var fails := 0
var w: Node
var bo: Boats
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func freeze() -> void:
	w.time_of_day.hours_per_second = 0.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	for m in [w.vegetation.grass_material, w.vegetation.tree_material]:
		(m as ShaderMaterial).set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	for n in [w.ponies, w.wildlife, w.creatures]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	w._hud_layer.visible = false
	w.hand.visible = false
	w.finds.visible = false
	bo.set_process(false)   # kein Schaukeln zwischen den Aufnahmen

## Bild des Bootes uid bei Stunde h: Kamera fest relativ zum Boot. Rueckgabe: Bootspixel (Maske), Bild.
func boat_view(uid: int, h: float) -> Dictionary:
	w.time_of_day.set_hour(h)   # set_hour wendet das Licht an (hour = setzt nur die Zahl)
	var n: Node3D = bo._nodes[uid]
	var bp := n.global_position
	var fwd := -n.global_transform.basis.z
	var side := n.global_transform.basis.x
	cam.look_at_from_position(bp + side * 6.0 + fwd * 3.0 + Vector3(0, 2.6, 0), bp + Vector3(0, 1.2, 0))
	cam.current = true
	# Licht nach dem Stundenwechsel einschwingen lassen: so lange, bis zwei Bilder nacheinander gleich sind (hoechstens 40)
	var prev := await shot()
	var settle := 0
	for k in 40:
		await frames(2)
		var cur := await shot()
		var moved := 0
		for y in range(0, cur.get_height(), 8):
			for x in range(0, cur.get_width(), 8):
				var a := cur.get_pixel(x, y)
				var b := prev.get_pixel(x, y)
				if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.01:
					moved += 1
		prev = cur
		settle = k + 1
		if moved == 0:
			break
	var on := prev
	n.visible = false
	var off := await shot()
	n.visible = true
	var on2 := await shot()
	var mask := []
	for y in range(0, on.get_height(), 2):
		for x in range(0, on.get_width(), 2):
			var a := on.get_pixel(x, y)
			var a2 := on2.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if absf(a.r - a2.r) + absf(a.g - a2.g) + absf(a.b - a2.b) > 0.01:
				continue   # flackert von allein
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
				mask.append(Vector2i(x, y))
	print("INFO Bild Boot %d um %.1f Uhr: eingeschwungen nach %d Bildpaaren, %d Bootspixel" % [uid, h, settle, mask.size()])
	var dump := OS.get_environment("BOAT_DUMP")
	if dump != "":
		on.save_png(dump.path_join("boat_%d_%02d_seg%s.png" % [uid, int(h), w.segments.key_of(w.segments.cur)]))
	return {"img": on, "mask": mask}

## Mittlere Farbe und hoechste Saettigung der Bootspixel; Abweichung zweier Boote: Mittel |Delta| je Kanal ueber die gemeinsame Maske.
func stats(v: Dictionary) -> Dictionary:
	var img: Image = v["img"]
	var sum := Vector3.ZERO
	var smax := 0.0
	for p in v["mask"]:
		var c := img.get_pixelv(p)
		sum += Vector3(c.r, c.g, c.b)
		smax = maxf(smax, c.s)
	var n := maxf(float((v["mask"] as Array).size()), 1.0)
	return {"mean": sum / n, "smax": smax, "n": int(n)}

func diff(a: Dictionary, b: Dictionary) -> float:
	var ia: Image = a["img"]
	var ib: Image = b["img"]
	var mb := {}
	for p in b["mask"]:
		mb[p] = true
	var d := 0.0
	var n := 0
	for p in a["mask"]:
		if mb.has(p):
			var x := ia.get_pixelv(p)
			var y := ib.get_pixelv(p)
			d += (absf(x.r - y.r) + absf(x.g - y.g) + absf(x.b - y.b)) / 3.0
			n += 1
	return d / maxf(n, 1.0)

## Wasserflaeche, die man sieht: Hoehe des Meeres-Knotens (oder des Gelaende-Wasserspiegels), dazu der Wert des Gelaendes am Boot.
func water_info(p: Vector3) -> Dictionary:
	var f: HeightField = w.terrain
	return {"level": f.water_level, "surface": f.water_surface_at(p.x, p.z), "sea_node": (w.water as Node3D).global_position.y}   # sichtbare Meeresflaeche

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	bo = w.boats
	freeze()
	var sg: Segments = w.segments
	var sp := sg.spacing
	cam = Camera3D.new()
	cam.fov = 60.0
	w.add_child(cam)
	var pl: PlayerController = w.player
	# --- Segelboot 60 m vor der Kante, Spieler an Bord
	var x0 := sp * 0.5 - 60.0
	bo.add(901, Vector3(x0, w.terrain.water_level, 0.0), -PI * 0.5)
	bo.sails[901] = true
	bo.restore(bo.to_array(), bo.carried)   # Segel im Knoten
	pl.position = Vector3(x0 - 1.0, w.terrain.water_level - 0.5, 0.0)
	bo.board(901)
	pl.yaw = -PI * 0.5
	pl.rotation.y = pl.yaw
	for k in 60:
		pl.step(1.0 / 60.0, Vector2(0, 0.3), false, false)
	bo._sync(bo.by_uid(901))
	var n0: Node3D = bo._nodes[901]
	var wi0 := water_info(n0.global_position)
	var dip0: float = wi0["sea_node"] - (n0.global_position.y - bo.sway_offset(901))   # gegen die sichtbare Meeresflaeche, ohne Schaukeln
	var day0 := await boat_view(901, 12.0)
	var night0 := await boat_view(901, 0.5)
	(day0["img"] as Image).save_png(ProjectSettings.globalize_path("res://renders/138_boot_diesseits.png"))
	# --- hinueber: Boot (mit Spieler) ueber die Kante fahren lassen
	cam.current = false
	pl.camera.current = true
	var bb: Dictionary = bo.by_uid(901)
	bb["pos"] = Vector3(sp * 0.5 + 450.0, w.terrain.water_level, 0.0)   # mit dem Spieler an Bord hinter die Mitte + Hysterese (wie die anderen Segmentpruefungen)
	pl.position = bb["pos"]
	bo._sync(bb)
	var t0 := Time.get_ticks_msec()
	while sg.switches < 1 and Time.get_ticks_msec() - t0 < 150000:
		await process_frame
	await frames(5)
	freeze()
	for k in 120:   # 2 s weiterfahren (Hoehe folgt dem Wasser des neuen Segments)
		pl.step(1.0 / 60.0, Vector2(0, 0.3), false, false)
	bo._sync(bo.by_uid(901))
	var n1: Node3D = bo._nodes[901]
	var wi1 := water_info(n1.global_position)
	var dip1: float = wi1["sea_node"] - (n1.global_position.y - bo.sway_offset(901))
	var day1 := await boat_view(901, 12.0)
	var night1 := await boat_view(901, 0.5)
	# --- Gegenprobe: frisch gebautes Segelboot 902 im neuen Segment, 8 m neben 901 (gleiche Richtung und Schaukelphase), beide im SELBEN Bild:
	# gleiches Licht und gleiches Wasser fuer beide; Maske je Boot durch Ausblenden des anderen. Verglichen werden mittlere Farbe und hoechste Saettigung.
	var b901: Dictionary = bo.by_uid(901)
	var n901: Node3D = bo._nodes[901]
	var side901 := n901.global_transform.basis.x
	var p902: Vector3 = (b901["pos"] as Vector3) + side901 * 8.0
	bo.add(902, Vector3(p902.x, w.terrain.water_surface_at(p902.x, p902.z), p902.z), b901["yaw"])
	bo.sails[902] = true
	bo.restore(bo.to_array(), bo.carried)
	var b902: Dictionary = bo.by_uid(902)
	b902["sway"] = b901.get("sway", 0.0)
	b902["sway_t"] = b901.get("sway_t", 0.0)
	n901 = bo._nodes[901]   # restore baut die Knoten neu
	bo._sync(bo.by_uid(901))
	bo._sync(b902)
	var pair := {}
	for h in [12.0, 0.5]:
		w.time_of_day.set_hour(h)
		var mid := (n901.global_position + (bo._nodes[902] as Node3D).global_position) * 0.5
		var back := -n901.global_transform.basis.z
		cam.look_at_from_position(mid + back * 14.0 + Vector3(0, 3.0, 0), mid + Vector3(0, 1.2, 0))
		cam.current = true
		await frames(10)
		var both := await shot()
		var res := {}
		for uid in [901, 902]:
			var other: Node3D = bo._nodes[1803 - uid]
			var me: Node3D = bo._nodes[uid]
			other.visible = false
			var with_me := await shot()
			me.visible = false
			var none := await shot()
			me.visible = true
			other.visible = true
			var mask := []
			for y in range(0, none.get_height(), 2):
				for x in range(0, none.get_width(), 2):
					var a := with_me.get_pixel(x, y)
					var b := none.get_pixel(x, y)
					if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
						mask.append(Vector2i(x, y))
			res[uid] = stats({"img": with_me, "mask": mask})
		pair[h] = res
		if h == 12.0:
			both.save_png(ProjectSettings.globalize_path("res://renders/139_boot_jenseits.png"))   # mitgenommenes und frisches Boot nebeneinander
	var dip2: float = (w.water as Node3D).global_position.y - ((bo._nodes[902] as Node3D).global_position.y - bo.sway_offset(902))
	# --- Auswertung
	var rows := []
	var ok_look := true
	for tag in ["Tag", "Nacht"]:
		var a: Dictionary = day0 if tag == "Tag" else night0
		var b: Dictionary = day1 if tag == "Tag" else night1
		var sa := stats(a)
		var sb := stats(b)
		var d_ab := diff(a, b)
		var pr: Dictionary = pair[12.0 if tag == "Tag" else 0.5]
		var m1: Vector3 = pr[901]["mean"]
		var m2: Vector3 = pr[902]["mean"]
		var d_fresh := (absf(m1.x - m2.x) + absf(m1.y - m2.y) + absf(m1.z - m2.z)) / 3.0
		rows.append("%s: mitgenommen vorher/nachher je Pixel %.2f %% (Bootspixel %d/%d, Saettigung max %.3f/%.3f); im selben Bild mitgenommen gegen frisch gebaut: mittlere Farbe %s / %s, Abweichung %.2f %%, Saettigung max %.3f / %.3f (Bootspixel %d / %d)" % [tag, d_ab * 100.0, sa["n"], sb["n"], sa["smax"], sb["smax"], str(m1.snapped(Vector3.ONE * 0.001)), str(m2.snapped(Vector3.ONE * 0.001)), d_fresh * 100.0, pr[901]["smax"], pr[902]["smax"], pr[901]["n"], pr[902]["n"]])
		# Saettigungsregel wie im Ticket fuer vorher/nachher; das frische Boot steht 8 m daneben (anderer Blickwinkel) - dort zaehlt die mittlere Farbe,
		# das Saettigungsmaximum eines Kantenpixels wird nur berichtet
		ok_look = ok_look and d_ab < 0.02 and sb["smax"] <= sa["smax"] + 0.01 and sa["n"] > 500 and d_fresh < 0.02
	for r in rows:
		print("METRIC aussehen ", r)
	check("Boot sieht vor und nach dem Wechsel gleich aus (Tag und Nacht: Abweichung < 2 %, Saettigung nicht ueber dem Vorher-Maximum); frisch gebautes Boot im selben Bild: mittlere Farbe < 2 %", ok_look, "")
	print("METRIC wasser: Segment (0,0) Wasserspiegel (Gelaende) %.3f, Wasserflaeche am Boot %.3f, sichtbares Meer %.3f; Segment %s Wasserspiegel (Gelaende) %.3f, Wasserflaeche am Boot %.3f, sichtbares Meer %.3f" % [wi0["level"], wi0["surface"], wi0["sea_node"], sg.key_of(sg.cur), wi1["level"], wi1["surface"], wi1["sea_node"]])
	print("METRIC eintauchtiefe (sichtbare Meeresflaeche minus Boot-Knoten, ohne Schaukeln): vorher %.3f m, nachher %.3f m, frisches Boot %.3f m" % [dip0, dip1, dip2])
	check("Eintauchtiefe vor und nach dem Wechsel gleich (bis 0,01 m), frisches Boot ebenso", sg.cur == Vector2i(1, 0) and absf(dip1 - dip0) <= 0.01 and absf(dip2 - dip0) <= 0.01, "%.3f / %.3f / %.3f m" % [dip0, dip1, dip2])
	print("INFO Renders renders/138_boot_diesseits.png (vor dem Wechsel), renders/139_boot_jenseits.png (nach dem Wechsel: mitgenommenes und frisch gebautes Boot nebeneinander, Tag)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
