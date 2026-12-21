extends SceneTree

## T482: Wetterfahne. Echte Welt. Zugriff auf den Pfeil nur ueber den Knoten "Vane" (alter Stand: Rezept unbekannt, rot).

var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func run(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()

func set_wind(deg: float, strength: float) -> void:
	w.weather.wind_dir = Vector2(sin(deg_to_rad(deg)), -cos(deg_to_rad(deg)))   # Kompass: 0 = Norden (-Z), 90 = Osten
	w.weather.wind = strength

## Kompasswinkel eines Vektors in der x/z-Ebene.
func compass(v: Vector2) -> float:
	return fposmod(rad_to_deg(atan2(v.x, -v.y)), 360.0)

func tip(vane: Node3D) -> float:
	var f := -vane.global_transform.basis.z
	return compass(Vector2(f.x, f.z))

func diff(a: float, b: float) -> float:
	return absf(rad_to_deg(angle_difference(deg_to_rad(a), deg_to_rad(b))))

## Abdrift, mit der der Wind den Drachen treibt (vom Drachen-Code selbst gesetzt).
func glide_drift() -> Vector2:
	var pl: PlayerController = w.player
	var was := pl.gliding
	pl.gliding = true
	w.glider._process(0.016)
	var d := pl.glide_wind
	pl.gliding = was
	w.glider._process(0.016)
	return d

func grab() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func changed(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if await ToolGuard.await_world(self, w):
		await body()
	print("VANE %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func body() -> void:
	await frames(5)
	var r := Recipes.find(&"weathervane")
	check("Rezept Wetterfahne bekannt (Stand b3019: nein)", not r.is_empty())
	if r.is_empty():
		return
	check("Kosten 1 Eisenbarren + 1 Holz", r["cost"] == {&"barren": 1, &"wood": 1}, str(r["cost"]))
	var pl: PlayerController = w.player
	var b: Builder = w.builder
	var inv: Inventory = w.inventory
	var f: HeightField = w.terrain
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	w.weather.set_process(false)
	w.creatures.set_process(false)
	var base := pl.position + Vector3(0, 0, -3.0)
	base.y = f.height_at(base.x, base.z)
	inv.items[&"barren"] = 1
	inv.items[&"wood"] = 1
	check("ohne Werkbank nicht baubar, nichts abgezogen", b.place(&"weathervane", base, 0) == -1 and inv.count(&"wood") == 1, b.message)
	b.pieces.append({"uid": 8801, "id": &"workbench", "pos": pl.position + Vector3(3, 0, 0), "rot": 0, "supported": true})
	b._reg_check()
	var uid := b.place(&"weathervane", base, 1)
	check("baubar und platziert, Material weg", uid >= 0 and inv.count(&"wood") == 0 and inv.count(&"barren") == 0, "uid %d %s" % [uid, b.message])
	if uid < 0:
		return
	var node: Node3D = b._nodes[uid]
	var vane := node.get_node_or_null("Vane") as Node3D
	check("Pfeil vorhanden", vane != null)
	if vane == null:
		return
	# drei Richtungen, gegen die Abdrift des Drachen gemessen
	for deg: float in [0.0, 120.0, 240.0]:
		set_wind(deg, 0.6)
		await run(2.0)
		var drift := compass(glide_drift())
		check("Wind %d Grad: Pfeil zeigt wie die Drachen-Abdrift (+-5)" % int(deg), diff(tip(vane), drift) <= 5.0 and diff(drift, deg) <= 5.0 and glide_drift().length() > 0.1, "Pfeil %.1f, Abdrift %.1f (Modul um 90 Grad gedreht)" % [tip(vane), drift])
	# Drehung folgt stetig
	set_wind(60.0, 0.6)
	var t0 := tip(vane)
	await frames(3)
	var t1 := tip(vane)
	await run(2.5)
	check("Winddrehung: der Pfeil dreht sichtbar mit (nicht sprunghaft)", diff(t0, t1) > 0.5 and diff(t1, 60.0) > 5.0 and diff(tip(vane), 60.0) <= 5.0, "%.0f -> %.0f -> %.0f" % [t0, t1, tip(vane)])
	# Flaute: Grenze 0,2
	var still := tip(vane)
	set_wind(200.0, 0.19)
	await run(2.0)
	check("Flaute 0,19: steht still", diff(tip(vane), still) < 0.1, "%.1f -> %.1f" % [still, tip(vane)])
	set_wind(200.0, 0.21)
	await run(2.5)
	check("ab 0,21 dreht er wieder", diff(tip(vane), 200.0) <= 5.0, "%.1f" % tip(vane))
	# Traeger: Boden wie die Fackel; oben auf Zaun, Steinpfeiler und Dach
	var p0 := Vector3(pl.position.x + 2.0, 0, pl.position.z - 3.0)
	p0.y = f.height_at(p0.x, p0.z)
	inv.items[&"barren"] = 1
	inv.items[&"wood"] = 1
	inv.items[&"fiber"] = 1
	var tp: Dictionary = b._plan(&"torch", p0, 0)
	var v: Dictionary = b._plan(&"weathervane", p0, 0)
	check("am Boden wie eine Fackel", tp["ok"] and v["ok"] and (tp["pos"] as Vector3).distance_to(v["pos"]) < 0.01, "%s / %s" % [tp["message"], v["message"]])
	var i := 0
	for support: StringName in [&"fence", &"stonepost", &"roof"]:
		var p := Vector3(pl.position.x - 8.0 + 6.0 * i, 0, pl.position.z - 9.0)
		p.y = f.height_at(p.x, p.z)
		b.pieces.append({"uid": 8810 + i, "id": support, "pos": p, "rot": 0, "supported": true})
		b._reg_check()
		b._spawn_node(b.piece_by_uid(8810 + i))
		var top: float = p.y + {&"fence": 1.1, &"stonepost": 2.6, &"roof": 0.0}[support]
		if support == &"roof":
			top = p.y + 0.75   # Mitte der Schraege (1,5 m hoch)
		inv.items[&"barren"] = 1
		inv.items[&"wood"] = 1
		var got := b.place(&"weathervane", Vector3(p.x, top, p.z), 0)
		var pc: Dictionary = b.piece_by_uid(got) if got >= 0 else {}
		check("auf '%s' oben aufsetzbar und gestuetzt" % support, got >= 0 and absf((pc["pos"] as Vector3).y - top) < 0.15 and bool(pc.get("supported", false)) and top - p.y > 0.5,
			"Traeger oben %.2f m, Fahne %s %s" % [top - p.y, "%.2f m" % ((pc["pos"] as Vector3).y - p.y) if not pc.is_empty() else "-", b.message])
		i += 1
	# Sichtbar aus 40 m
	w._hud_layer.visible = false
	pl.visible = false
	var cam := Camera3D.new()
	cam.fov = 58.0
	w.add_child(cam)
	var away := Vector3.ZERO
	for h: float in [2.5, 5.0, 9.0]:   # moeglichst flacher Blick: die Fahne steht senkrecht
		for k in 32:
			var a := float(k) * TAU / 32.0
			var q := base + Vector3(cos(a), 0, sin(a)) * 40.0
			q.y = maxf(maxf(f.height_at(q.x, q.z), f.water_surface_at(q.x, q.z)) + 1.7, base.y + h)
			if q.y > base.y + h + 0.1:
				continue
			var free := true
			for s in range(1, 40):
				var m := q.lerp(base + Vector3(0, 0.9, 0), s / 40.0)
				if m.y < f.height_at(m.x, m.z) + 0.2 and s < 38:
					free = false
			if free:
				away = q
				break
		if away != Vector3.ZERO:
			break
	cam.look_at_from_position(away, base + Vector3(0, 0.8, 0))
	cam.current = true
	w.vegetation.visible = false
	var side := Vector2(away.x - base.x, away.z - base.z)
	set_wind(compass(side) + 90.0, 0.6)   # Pfeil quer zum Blick
	await run(2.5)
	Engine.time_scale = 0.0
	var with_v := await grab()
	node.visible = false
	var without := await grab()
	node.visible = true
	with_v.save_png("res://renders/t482_fahne_40m.png")
	var px := changed(with_v, without)
	check("aus 40 m im Bild (Pixel, 1280x720)", away != Vector3.ZERO and px >= 60, "%d px" % px)
	cam.look_at_from_position(base + Vector3(2.6, 1.4, 0), base + Vector3(0, 0.8, 0))
	with_v = await grab()
	with_v.save_png("res://renders/t482_fahne_nah.png")
	Engine.time_scale = 1.0
	w.vegetation.visible = true
	cam.queue_free()
	var t := Time.get_ticks_usec()
	for k in 2000:
		vane._process(1.0 / 60.0)
	var us := float(Time.get_ticks_usec() - t) / 2000.0
	check("Bildzeit: Code-Anteil je Fahne und Bild unter 50 us", us < 50.0, "%.1f us" % us)
	var d: Dictionary = w.save_dict()
	check("Spielstand fuehrt die Fahne als normales Modul", JSON.stringify(d).contains("weathervane"))
