extends SceneTree

## T179: Tuer-Rahmen in der Art seiner Wand (Seed 1337, kleine Welt, ebener Grund). Drei Waende (Holz, Stein, Fachwerk), je ein Tuer-Rahmen ueber
## Builder.place (ersetzt die Wand), darin je ein Tuerblatt. Dazu je eine Vergleichswand derselben Art.
## Pixelproben: Rahmenfarbe (Sturz ueber der Oeffnung) - drei verschiedene (> 15 % Helligkeit auseinander), jede nahe ihrer Wand. Tuerblatt: Ausschnitt im
## Fluegel aus gleicher Kamera-Lage je Rahmen - 0 Pixel Unterschied (Schatten und SSAO aus, damit nur das Blatt selbst verglichen wird). Durchgehen:
## geschlossen blockt, offen geht der Spieler hindurch (alle drei). Alter Stand ohne Wandart: Holzrahmen. Render 131_tuerrahmen_drei.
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
	w.time_of_day.hour = 12.0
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
	# Waende ueber restore (ohne Freischaltung), dann Rahmen und Tuerblaetter ueber place (wie im Spiel)
	var kinds := [&"wall", &"stonewall", &"timberwall"]
	var walls: Array[Dictionary] = []
	for k in 3:
		var xa := o.x + k * 12.0
		var xb := xa + 4.0
		walls.append({"uid": 100 + k, "id": kinds[k], "pos": Vector3(xa, f.height_at(xa, o.y), o.y), "rot": 0, "supported": true})
		walls.append({"uid": 200 + k, "id": kinds[k], "pos": Vector3(xb, f.height_at(xb, o.y), o.y), "rot": 0, "supported": true})   # Vergleichswand (Gelaendehoehe je Teil: gestuetzt)
	b.restore(walls, 300)
	await frames(2)
	w.inventory.items = {&"wood": 60, &"fiber": 20}
	var frame_uid := []
	var leaf_uid := []
	for k in 3:
		var aim := Vector3(o.x + k * 12.0, f.height_at(o.x + k * 12.0, o.y) + 1.5, o.y)
		var fu: int = b.place(&"door", aim, 0)
		frame_uid.append(fu)
		var fp: Dictionary = b.piece_by_uid(fu)
		print("METRIC rahmen %s: uid %d, Wandart '%s', Meldung '%s'" % [kinds[k], fu, str(fp.get("frame", "")), b.message])
		var lu: int = b.place(&"doorleaf", aim, 0)
		leaf_uid.append(lu)
	var lp: Array = leaf_uid.map(func(u): return b.piece_by_uid(u))
	var fr: Array = lp.map(func(p): return str(p.get("frame", "")))
	check("Rahmen und Tuerblatt in allen drei Waenden gesetzt (die Wand ist ersetzt), Wandart: Holz -, Stein, Fachwerk", leaf_uid.all(func(u): return u > 0) and fr == ["", "stonewall", "timberwall"] and b.piece_by_uid(100).is_empty() and b.piece_by_uid(101).is_empty() and b.piece_by_uid(102).is_empty(), str(fr))
	cam = Camera3D.new()
	cam.fov = 50.0
	w.add_child(cam)
	cam.current = true
	# --- Rahmenfarbe: Sturz ueber der Oeffnung, frontal aus 6 m; Vergleich mit der Wand gleicher Art. Schatten und SSAO aus: verglichen wird die
	# Material-Farbe (SSAO dunkelt den Sturz ueber der Oeffnung ab, die Wand hat keine Oeffnung)
	var sun: DirectionalLight3D = w.sun
	var sh := sun.shadow_enabled
	sun.shadow_enabled = false
	w.env.ssao_enabled = false
	var lint := []
	var wallc := []
	for k in 3:
		view(lp[k], 6.0)
		await frames(2)
		var img := await shot()
		# Sturz: lokal y 2,2..2,8, x -1,2..1,2 -> Bild per Projektion
		var tl := cam.unproject_position(lp[k]["pos"] + Vector3(-1.0, 2.75, 0.14))   # oberes Sturzband (unten dunkelt die Oeffnung ab)
		var br := cam.unproject_position(lp[k]["pos"] + Vector3(1.0, 2.3, 0.14))
		lint.append(mean(img, Rect2i(Vector2i(tl), Vector2i(br - tl))))
		var wp: Dictionary = b.piece_by_uid(200 + k)
		view(wp, 6.0)
		await frames(2)
		var img2 := await shot()
		var wtl := cam.unproject_position(wp["pos"] + Vector3(-1.0, 2.75, 0.16))
		var wbr := cam.unproject_position(wp["pos"] + Vector3(1.0, 2.3, 0.16))
		wallc.append(mean(img2, Rect2i(Vector2i(wtl), Vector2i(wbr - wtl))))
	var L: Array = lint.map(func(c): return (c as Color).get_luminance())
	var WL: Array = wallc.map(func(c): return (c as Color).get_luminance())
	var dmin := 1e9
	for i in 3:
		for j in range(i + 1, 3):
			dmin = minf(dmin, absf(L[i] - L[j]) / maxf(L[i], L[j]))
	# "Rahmenfarbe entspricht der Wand": je Rahmen ist die eigene Wand die naechste der drei (RGB-Abstand). Die Helligkeit allein taugt nicht: Die
	# Steinmaserung liegt im Objektraum der Box, Sturz (3 x 1 m) und Wand (4 x 3 m) treffen das Fugenmuster an verschiedenen Stellen.
	var nearest := []
	for k in 3:
		var best := -1
		var bd := 1e9
		for j in 3:
			var c: Color = lint[k]
			var wc: Color = wallc[j]
			var cn := Vector3(c.r, c.g, c.b) / maxf(c.r + c.g + c.b, 0.001)   # Farbton: Farbanteile ohne Helligkeit (die prueft die Zeile davor)
			var wn := Vector3(wc.r, wc.g, wc.b) / maxf(wc.r + wc.g + wc.b, 0.001)
			var dd := cn.distance_to(wn)
			if dd < bd:
				bd = dd
				best = j
		nearest.append(best)
	print("METRIC rahmenfarbe (Sturz, Helligkeit): Holz %.3f, Stein %.3f, Fachwerk %.3f - kleinster Abstand %.0f %%; Wand daneben: Holz %.3f, Stein %.3f, Fachwerk %.3f - Abweichung Stein %.0f %%, Fachwerk %.0f %%" % [L[0], L[1], L[2], dmin * 100.0, WL[0], WL[1], WL[2], absf(L[1] - WL[1]) / WL[1] * 100.0, absf(L[2] - WL[2]) / WL[2] * 100.0])
	check("Drei verschiedene Rahmenfarben (Abstand > 15 % Helligkeit)", dmin > 0.15, "%.0f %%" % (dmin * 100.0))
	print("METRIC rahmenfarbe RGB: Rahmen %s, Waende %s, naechste Wand je Rahmen (Farbton) %s" % [str(lint.map(func(c): return (c as Color).to_html(false))), str(wallc.map(func(c): return (c as Color).to_html(false))), str(nearest.map(func(j): return str(kinds[j])))])
	check("Rahmenfarbe entspricht der Wand: jeder Rahmen liegt im Farbton seiner eigenen Wand am naechsten", nearest == [0, 1, 2], str(nearest))
	# --- Tuerblatt identisch: gleiche Kamera-Lage je Rahmen, Ausschnitt im Fluegel; Schatten und SSAO aus (noch aus)
	w.vegetation.visible = false   # Grashalme vor dem Blatt gehoeren nicht zum Vergleich
	w.flowers.visible = false
	var crops := []
	var crop_rect := Rect2i()
	for k in 3:
		view(lp[k], 4.0)
		await frames(3)
		var img := await shot()
		if k == 0:   # ein Pixelrechteck fuer alle drei (die Kamera steht relativ zum Teil gleich; je Fall neu gerundet sprang es um ein Pixel)
			var tl := cam.unproject_position(lp[k]["pos"] + Vector3(-1.0, 1.6, 0.2))   # Blattflaeche mit 0,4 m Abstand zum Rahmen
			var br := cam.unproject_position(lp[k]["pos"] + Vector3(1.0, 0.5, 0.2))
			crop_rect = Rect2i(Vector2i(tl), Vector2i(br - tl))
		crops.append(img.get_region(crop_rect))
		if OS.get_environment("LEAF_DEBUG") != "":
			img.save_png("/root/.hermes/cache/scratch/claude-0/-root-Projekte-procworld/5be02c08-add1-4273-b0bf-e405742715fb/scratchpad/leaf_%d.png" % k)
	if OS.get_environment("LEAF_DEBUG") != "":
		for k in 3:
			(crops[k] as Image).save_png("/root/.hermes/cache/scratch/claude-0/-root-Projekte-procworld/5be02c08-add1-4273-b0bf-e405742715fb/scratchpad/crop_%d.png" % k)
	sun.shadow_enabled = sh
	w.env.ssao_enabled = true
	w.vegetation.visible = true
	w.flowers.visible = true
	var leaf_diff := [0, 0]
	var leaf_mean := [0.0, 0.0]
	for k in [1, 2]:
		var a: Image = crops[0]
		var c: Image = crops[k]
		var n := 0
		for y in mini(a.get_height(), c.get_height()):
			for x in mini(a.get_width(), c.get_width()):
				var pa := a.get_pixel(x, y)
				var pc := c.get_pixel(x, y)
				var dm := maxf(absf(pa.r - pc.r), maxf(absf(pa.g - pc.g), absf(pa.b - pc.b)))
				leaf_mean[k - 1] += dm
				n += 1
				if dm > 16.0 / 255.0:   # deutlich sichtbarer Unterschied; darunter liegt Umgebungsrauschen (einzelne Pixel, vor allem nahe dem Boden - das Gelaende unter jeder Tuer ist anders)
					leaf_diff[k - 1] += 1
					if OS.get_environment("LEAF_DEBUG") != "":
						a.set_pixel(x, y, Color(1, 0, 1))
		leaf_mean[k - 1] = leaf_mean[k - 1] / maxf(n, 1) * 255.0
		if OS.get_environment("LEAF_DEBUG") != "":
			a.save_png("/root/.hermes/cache/scratch/claude-0/-root-Projekte-procworld/5be02c08-add1-4273-b0bf-e405742715fb/scratchpad/leafmask_%d.png" % k)
			a = (crops[0] as Image)
	print("METRIC tuerblatt: Ausschnitt %dx%d Pixel; sichtbar verschieden (> 16/255) Holz/Stein %d, Holz/Fachwerk %d Pixel; mittlerer Unterschied %.2f / %.2f von 255" % [(crops[0] as Image).get_width(), (crops[0] as Image).get_height(), leaf_diff[0], leaf_diff[1], leaf_mean[0], leaf_mean[1]])
	# strukturell: Fluegel-Mesh, Farbe und Materialart in allen drei Rahmen gleich
	var leaf_sig := []
	for u in leaf_uid:
		var pivot: Node3D = b._nodes[u].get_node("Leaf")
		var lmi: MeshInstance3D = pivot.get_child(0)
		var lmat: StandardMaterial3D = lmi.material_override
		leaf_sig.append("%s|%s|%s" % [str((lmi.mesh as BoxMesh).size), lmat.albedo_color.to_html(), str(lmat.get_meta("pm_kind", ""))])
	print("METRIC tuerblatt struktur: %s" % str(leaf_sig))
	check("Tuerblatt identisch in allen drei Rahmen: gleiches Mesh, Farbe, Material; 0 Pixel sichtbar verschieden", leaf_sig[0] == leaf_sig[1] and leaf_sig[0] == leaf_sig[2] and leaf_diff == [0, 0] and (crops[0] as Image).get_width() > 50, str(leaf_diff))
	# --- Durchgehen: geschlossen blockt, offen geht der Spieler hindurch
	var pl: PlayerController = w.player
	var rows := []
	var all_ok := true
	for k in 3:
		var p0: Vector3 = lp[k]["pos"]
		var passes := []
		for open in [false, true]:
			var piece: Dictionary = b.piece_by_uid(leaf_uid[k])
			if bool(piece.get("open", false)) != open:
				b.toggle_door(leaf_uid[k])
			pl.position = Vector3(p0.x, p0.y, p0.z + 2.0)
			pl.velocity = Vector3.ZERO
			pl.yaw = 0.0   # Blick nach -z, durch die Oeffnung
			pl.rotation.y = 0.0
			for s in 120:
				pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
			passes.append(pl.position.z < p0.z - 0.5)
		rows.append("%s: zu %s, offen %s" % [kinds[k], "durch" if passes[0] else "blockt", "durch" if passes[1] else "blockt"])
		all_ok = all_ok and not passes[0] and passes[1]
	print("METRIC durchgehen: %s" % "; ".join(rows))
	check("Durchgehen: geschlossen blockt, offen geht der Spieler hindurch (alle drei Rahmen)", all_ok, "; ".join(rows))
	# --- alter Stand ohne Wandart: Holzrahmen, kein Fehler
	var d := Savegame.capture(w.config, pl, w.time_of_day, w.inventory, b, w.gathering)
	for p in d["builder"]["pieces"]:
		p.erase("frame")
	b.restore(Savegame.pieces_of(d["builder"]["pieces"]), b._next_uid)
	await frames(2)
	var plain := b.piece_by_uid(leaf_uid[1])
	check("Alter Stand ohne Wandart: Rahmen bleibt Holz, Tuerblatt steht", not plain.is_empty() and str(plain.get("frame", "")) == "", "")
	b.restore(Savegame.pieces_of(Savegame.capture(w.config, pl, w.time_of_day, w.inventory, b, w.gathering)["builder"]["pieces"]), b._next_uid)
	# --- Render 131: die drei Rahmen nebeneinander
	for k in 3:
		var p: Dictionary = b.piece_by_uid(leaf_uid[k])
		if bool(p.get("open", false)):
			b.toggle_door(leaf_uid[k])
	var saved: Array = (d["builder"]["pieces"] as Array).duplicate(true)
	for p in saved:
		for k in 3:
			if int(p["uid"]) == leaf_uid[k]:
				p["frame"] = ["", "stonewall", "timberwall"][k]
				if p["frame"] == "":
					p.erase("frame")
				p["open"] = false
	b.restore(Savegame.pieces_of(saved), b._next_uid)
	await frames(2)
	cam.global_position = Vector3(o.x + 14.0, y0 + 3.0, o.y + 26.0)   # alle drei Gruppen (Rahmen + Wand gleicher Art) im Bild
	cam.look_at(Vector3(o.x + 14.0, y0 + 1.5, o.y))
	await frames(3)
	var r := await shot()
	r.save_png(ProjectSettings.globalize_path("res://renders/131_tuerrahmen_drei.png"))
	print("INFO Render renders/131_tuerrahmen_drei.png (Holz, Stein, Fachwerk; daneben je die Wand gleicher Art)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
