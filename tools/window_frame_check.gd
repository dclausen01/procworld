extends SceneTree

## T194: Fenster in der Art seiner Wand (Seed 1337, kleine Welt, ebener Grund). Drei Waende (Holz, Stein, Fachwerk), je ein Fenster ueber Builder.place
## (ersetzt die Wand), dazu je eine Vergleichswand derselben Art; eine Turmwand (5 m) mit Fenster.
## Rahmenfarbe (Sturzband ueber der Scheibe): drei verschiedene (> 15 % Helligkeit auseinander), jede im Farbton ihrer Wand am naechsten.
## Scheibe: Ausschnitt in der Scheibe aus gleicher Kamera-Lage je Fenster - 0 Pixel sichtbar verschieden; Scheiben-Box und -Material in allen gleich.
## Regen: 0 nasse Zellen unter jedem Fenster (Abdeckungskarte). Kein Durchgehen (Spieler bleibt vor dem Fenster). Turmwand: Rahmen mittig in der Wand,
## bis zu deren Oberkante (5 m). Alter Stand ohne Wandart: Holz. Render 143_fenster_drei.
var fails := 0
var w: Node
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

static func mean(img: Image, r: Rect2i) -> Color:
	var s := Color(0, 0, 0)
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			s += img.get_pixel(x, y)
			n += 1
	return s / maxf(n, 1.0)

## Ebener Platz: Punkt, um den 40 m entlang x und 6 m in z kaum Hoehenunterschied ist.
func flat_row(near: Vector2) -> Vector2:
	var f: HeightField = w.terrain
	var best := near
	var bs := 1e9
	for dx in range(-150, 151, 10):
		for dz in range(-150, 151, 10):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var h0 := f.height_at(c.x, c.y)
			var span := 0.0
			for k in 9:
				for z in [-4.0, 0.0, 4.0]:
					span = maxf(span, absf(f.height_at(c.x + k * 6.0, c.y + z) - h0))
			if span < bs:
				bs = span
				best = c
	return best

## Kamera frontal vor dem Modul an x (Blick nach -z), Abstand d, Augenhoehe 1,5 m ueber dem Boden des Moduls.
func view(p: Dictionary, d: float) -> void:
	var base: Vector3 = p["pos"]
	cam.global_position = base + Vector3(0, 1.5, d)
	cam.look_at(base + Vector3(0, 1.5, 0))

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w._hud_layer.visible = false
	w.hand.visible = false
	w.finds.visible = false
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	var b: Builder = w.builder
	var f: HeightField = w.terrain
	var o := flat_row(f.find_spawn())
	var y0 := f.height_at(o.x, o.y)
	var kinds := [&"wall", &"stonewall", &"timberwall", &"towerwall"]
	var walls: Array[Dictionary] = []
	for k in 4:
		var xa := o.x + k * 12.0
		var xb := xa + 4.0
		walls.append({"uid": 100 + k, "id": kinds[k], "pos": Vector3(xa, f.height_at(xa, o.y), o.y), "rot": 0, "supported": true})
		walls.append({"uid": 200 + k, "id": kinds[k], "pos": Vector3(xb, f.height_at(xb, o.y), o.y), "rot": 0, "supported": true})
	var benches: Array[Dictionary] = walls.duplicate()
	for k in 4:   # das Fenster braucht eine Werkbank im Umkreis (8 m um den Spieler): je eine 2,5 m hinter der Wand
		var xc := o.x + k * 12.0 + 2.0
		benches.append({"uid": 400 + k, "id": &"workbench", "pos": Vector3(xc, f.height_at(xc, o.y - 2.5), o.y - 2.5), "rot": 0, "supported": true})
	b.restore(benches, 500)
	await frames(2)
	w.inventory.items = {&"wood": 60, &"stone": 20}
	var win := []
	for k in 4:
		var aim := Vector3(o.x + k * 12.0, f.height_at(o.x + k * 12.0, o.y) + 1.5, o.y)
		w.player.position = Vector3(aim.x, f.height_at(aim.x, o.y + 3.0), o.y + 3.0)   # vor dem Fenster, Werkbank in Reichweite
		var u: int = b.place(&"window", aim, 0)
		win.append(u)
		print("METRIC fenster %s: uid %d, Wandart '%s', Meldung '%s'" % [kinds[k], u, str(b.piece_by_uid(u).get("frame", "")), b.message])
	var wp: Array = win.map(func(u): return b.piece_by_uid(u))
	var fr: Array = wp.map(func(p): return str(p.get("frame", "")))
	check("Fenster in allen vier Waenden gesetzt (Wand ersetzt), Wandart: Holz -, Stein, Fachwerk, Turm", win.all(func(u): return u > 0) and fr == ["", "stonewall", "timberwall", "towerwall"] and range(4).all(func(k): return b.piece_by_uid(100 + k).is_empty()), str(fr))
	cam = Camera3D.new()
	cam.fov = 50.0
	w.add_child(cam)
	cam.current = true
	var sun: DirectionalLight3D = w.sun
	var sh := sun.shadow_enabled
	sun.shadow_enabled = false
	w.env.ssao_enabled = false
	# --- Rahmenfarbe: Sturzband (lokal y 2,5..2,9) frontal aus 6 m; Vergleich mit der Wand gleicher Art an derselben Stelle
	var lint := []
	var wallc := []
	for k in 3:
		view(wp[k], 6.0)
		await frames(2)
		var img := await shot()
		var tl := cam.unproject_position(wp[k]["pos"] + Vector3(-1.0, 2.9, 0.13))
		var br := cam.unproject_position(wp[k]["pos"] + Vector3(1.0, 2.5, 0.13))
		lint.append(mean(img, Rect2i(Vector2i(tl), Vector2i(br - tl))))
		var vp: Dictionary = b.piece_by_uid(200 + k)
		view(vp, 6.0)
		await frames(2)
		var img2 := await shot()
		var wtl := cam.unproject_position(vp["pos"] + Vector3(-1.0, 2.9, 0.16))
		var wbr := cam.unproject_position(vp["pos"] + Vector3(1.0, 2.5, 0.16))
		wallc.append(mean(img2, Rect2i(Vector2i(wtl), Vector2i(wbr - wtl))))
	var L: Array = lint.map(func(c): return (c as Color).get_luminance())
	var dmin := 1e9
	for i in 3:
		for j in range(i + 1, 3):
			dmin = minf(dmin, absf(L[i] - L[j]) / maxf(L[i], L[j]))
	var nearest := []
	for k in 3:
		var best := -1
		var bd := 1e9
		for j in 3:
			var c: Color = lint[k]
			var wc: Color = wallc[j]
			var cn := Vector3(c.r, c.g, c.b) / maxf(c.r + c.g + c.b, 0.001)
			var wn := Vector3(wc.r, wc.g, wc.b) / maxf(wc.r + wc.g + wc.b, 0.001)
			if cn.distance_to(wn) < bd:
				bd = cn.distance_to(wn)
				best = j
		nearest.append(best)
	print("METRIC rahmenfarbe (Sturz, Helligkeit): Holz %.3f, Stein %.3f, Fachwerk %.3f - kleinster Abstand %.0f %%; RGB Rahmen %s, Waende %s, naechste Wand je Rahmen %s" % [L[0], L[1], L[2], dmin * 100.0, str(lint.map(func(c): return (c as Color).to_html(false))), str(wallc.map(func(c): return (c as Color).to_html(false))), str(nearest.map(func(j): return str(kinds[j])))])
	check("Drei verschiedene Rahmenfarben (Abstand > 15 % Helligkeit)", dmin > 0.15, "%.0f %%" % (dmin * 100.0))
	check("Jeder Rahmen liegt im Farbton seiner eigenen Wand am naechsten", nearest == [0, 1, 2], str(nearest))
	# --- Scheibe identisch: gleiche Kamera-Lage je Fenster, Ausschnitt in der Scheibe
	w.vegetation.visible = false
	w.flowers.visible = false
	# hinter jede Scheibe dieselbe unbeleuchtete Flaeche (0,6 m dahinter): durch das Glas sieht man sonst Gelaende und Werkbank, die je Platz anders sind
	var glow: bool = w.env.glow_enabled
	w.env.glow_enabled = false   # Glow verwischt die (je Wand andere) Rahmenfarbe ein paar Pixel in die Scheibe - verglichen wird die Scheibe selbst
	var backs := []
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.30, 0.32, 0.36)
	for k in 4:
		var q := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(4.0, 3.0)
		q.mesh = qm
		q.material_override = bm
		w.add_child(q)
		q.global_position = (wp[k]["pos"] as Vector3) + Vector3(0, 1.5, -0.6)
		backs.append(q)
	var crops := []
	var crop_rect := Rect2i()
	for k in 4:
		view(wp[k], 4.0)
		await frames(3)
		var img := await shot()
		if k == 0:
			var tl := cam.unproject_position(wp[k]["pos"] + Vector3(-1.2, 2.25, 0.2))
			var br := cam.unproject_position(wp[k]["pos"] + Vector3(1.2, 1.05, 0.2))
			crop_rect = Rect2i(Vector2i(tl), Vector2i(br - tl))
		crops.append(img.get_region(crop_rect))
		if OS.get_environment("GLASS_DUMP") != "":
			(crops[k] as Image).save_png(OS.get_environment("GLASS_DUMP").path_join("glass_%d.png" % k))
	# Gegenbild je Platz: dasselbe Fenster mit Holzrahmen (ohne Wandart) an genau derselben Stelle, gleiche Kamera - so aendert sich zwischen den
	# beiden Bildern nur die Wandart (zwischen verschiedenen Plaetzen allein weichen schon Holz gegen Holz die obersten Zeilen ab: Gelaende, Licht)
	var keep: Array = b.pieces.duplicate(true)
	var plain_pieces: Array[Dictionary] = []
	for p in keep:
		var q: Dictionary = (p as Dictionary).duplicate(true)
		if win.has(int(q["uid"])):
			q.erase("frame")
		plain_pieces.append(q)
	b.restore(plain_pieces, b._next_uid)
	await frames(2)
	var ctl := []
	for k in 4:
		view(wp[k], 4.0)
		await frames(3)
		var img := await shot()
		ctl.append(img.get_region(crop_rect))
	var typed: Array[Dictionary] = []
	for p in keep:
		typed.append(p)
	b.restore(typed, b._next_uid)
	await frames(2)
	for q in backs:
		q.queue_free()
	w.env.glow_enabled = glow
	sun.shadow_enabled = sh
	w.env.ssao_enabled = true
	w.vegetation.visible = true
	w.flowers.visible = true
	var gdiff := []
	for k in [1, 2, 3]:
		var a: Image = ctl[k]   # derselbe Platz mit Holzrahmen
		var c: Image = crops[k]
		var n := 0
		for y in mini(a.get_height(), c.get_height()):
			for x in mini(a.get_width(), c.get_width()):
				var pa := a.get_pixel(x, y)
				var pc := c.get_pixel(x, y)
				if maxf(absf(pa.r - pc.r), maxf(absf(pa.g - pc.g), absf(pa.b - pc.b))) > 16.0 / 255.0:
					n += 1
		gdiff.append(n)
	var gsig := []
	for u in win:
		for mi in b._nodes[u].get_children():
			if mi is MeshInstance3D and (mi as MeshInstance3D).material_override != null and (mi as MeshInstance3D).material_override.has_meta("glass"):
				var gm: StandardMaterial3D = (mi as MeshInstance3D).material_override
				gsig.append("%s|%s|%s" % [str((mi as MeshInstance3D).position), str(((mi as MeshInstance3D).mesh as Mesh).get_aabb().size.snapped(Vector3.ONE * 0.001)), gm.albedo_color.to_html()])
	print("METRIC scheibe: Ausschnitt %dx%d; sichtbar verschieden (> 16/255) gegen dasselbe Fenster mit Holzrahmen am selben Platz: Stein %d, Fachwerk %d, Turm %d Pixel; Scheiben-Lage/Groesse/Farbe %s" % [(crops[0] as Image).get_width(), (crops[0] as Image).get_height(), gdiff[0], gdiff[1], gdiff[2], str(gsig)])
	check("Scheibe identisch: Holz/Stein/Fachwerk 0 Pixel sichtbar verschieden (je gegen Holzrahmen am selben Platz); in allen vier gleiche Lage, Groesse, Farbe", gdiff[0] == 0 and gdiff[1] == 0 and gsig.size() == 4 and gsig.all(func(t): return t == gsig[0]) and (crops[0] as Image).get_width() > 50, str(gdiff))
	# --- Regen: 0 nasse Zellen unter jedem Fenster (Zellen innerhalb der Fensterflaeche, Abdeckung bis zur Oberkante)
	var wet := []
	for k in 4:
		var p: Vector3 = wp[k]["pos"]
		var img := Image.create(48, 48, false, Image.FORMAT_RF)
		img.fill(Color(-1000, 0, 0))
		var org := Vector2(snappedf(p.x, 0.5) - 12.0, snappedf(p.z, 0.5) - 12.0)
		b.rain_cover_into(img, org, 0.5)
		var nw := 0
		for xx in [-1.5, -0.5, 0.5, 1.5]:
			var c := img.get_pixel(int(floor((p.x + xx - org.x) / 0.5)), int(floor((p.z - org.y) / 0.5))).r
			if c < p.y + 2.9:
				nw += 1
		wet.append(nw)
	print("METRIC regen: nasse Zellen unter dem Fenster (Holz, Stein, Fachwerk, Turm) %s" % str(wet))
	check("Regen bleibt gedeckt: 0 nasse Zellen unter jedem Fenster", wet == [0, 0, 0, 0], str(wet))
	# --- kein Durchgehen
	var pl: PlayerController = w.player
	var rows := []
	var all_block := true
	for k in 4:
		var p0: Vector3 = wp[k]["pos"]
		pl.position = Vector3(p0.x, p0.y, p0.z + 2.0)
		pl.velocity = Vector3.ZERO
		pl.yaw = 0.0
		pl.rotation.y = 0.0
		for s in 120:
			pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		rows.append("%s z %.2f" % [kinds[k], pl.position.z - p0.z])
		all_block = all_block and pl.position.z > p0.z
	print("METRIC durchgehen (vor dem Fenster losgelaufen, z relativ zur Fensterebene): %s" % "; ".join(rows))
	check("Spieler kommt durch kein Fenster", all_block, "; ".join(rows))
	# --- Turmwand: Rahmen mittig, bis zur Oberkante
	var tp: Dictionary = wp[3]
	var tr := b.recipe_of(tp)
	var tw_pos: Vector3 = walls[6]["pos"]
	print("METRIC turm: Fenster bei x %.2f (Turmwand %.2f), Hoehe %.2f m (Turmwand 5,00), Rahmenfarbe %s" % [tp["pos"].x, tw_pos.x, Recipes.height(tr), (tr["color"] as Color).to_html(false)])
	check("Turmwand-Fall: Rahmen mittig in der Wand und bis zur Oberkante (5 m), Turmstein", absf(tp["pos"].x - tw_pos.x) < 0.01 and absf(Recipes.height(tr) - 5.0) < 0.01 and tr["color"] == Recipes.find(&"towerwall")["color"], "")
	# --- alter Stand ohne Wandart: Holz
	var d := Savegame.capture(w.config, pl, w.time_of_day, w.inventory, b, w.gathering)
	var saved: Array = (d["builder"]["pieces"] as Array).duplicate(true)
	for p in d["builder"]["pieces"]:
		p.erase("frame")
	b.restore(Savegame.pieces_of(d["builder"]["pieces"]), b._next_uid)
	await frames(2)
	var plain := b.piece_by_uid(win[1])
	check("Alter Stand ohne Wandart: Fenster bleibt Holz, kein Fehler", not plain.is_empty() and str(plain.get("frame", "")) == "" and b.recipe_of(plain)["color"] == Recipes.find(&"window")["color"], "")
	b.restore(Savegame.pieces_of(saved), b._next_uid)
	await frames(2)
	# --- Render 143
	cam.global_position = Vector3(o.x + 20.0, y0 + 3.5, o.y + 30.0)
	cam.look_at(Vector3(o.x + 20.0, y0 + 2.0, o.y))
	await frames(3)
	var r := await shot()
	r.save_png(ProjectSettings.globalize_path("res://renders/143_fenster_drei.png"))
	print("INFO Render renders/143_fenster_drei.png (Holz, Stein, Fachwerk, Turm; daneben je die Wand gleicher Art)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
