extends SceneTree

## T538: Raum am Hang (15 bis 17 Grad: bis dort legt T388 ein 2 x 2-Deck auf eine Hoehe): 2 x 2 Holzboeden, Waende ringsum, Tuerrahmen an der Seite. Begangen mit echten Tasten: hinein, in alle vier Ecken,
## gegen die Bergwand, wieder hinaus. Standhoehe = Plattenoberkante, draussen Gelaende. Bildprobe von innen gegen dieselbe Ansicht ohne Gelaende und
## Erdstreifen. Grenzfaelle: Spielstand auf der alten Hoehe, Stuhl im Raum, Bergwand entfernt (Erdstreifen bleibt), Abriss,
## steilerer Hang (rund 20 Grad): zwei Platten mit Stufe, unter der hoeheren schaut kein Gelaende heraus.
var fails := 0
var w: Node
var p: PlayerController
var f: HeightField
var b: Builder
var c := Vector2.ZERO
var up := Vector2.RIGHT
var side := Vector2.DOWN
var top := 0.0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

func play(s: float) -> void:
	var to := Engine.get_physics_frames() + int(s * Engine.physics_ticks_per_second)
	while Engine.get_physics_frames() < to:
		await physics_frame

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

## Raumkoordinaten: u bergauf, v zur Seite, Mitte = (0, 0), Raum -4..4.
func at(u: float, v: float) -> Vector2:
	return c + up * u + side * v

func here() -> Vector2:
	return Vector2(p.position.x, p.position.z)

func uv() -> Vector2:
	return Vector2((here() - c).dot(up), (here() - c).dot(side))

func look(tgt: Vector2, pitch := 0.0) -> void:
	p.yaw = atan2(-(tgt.x - p.position.x), -(tgt.y - p.position.z))
	p.rotation.y = p.yaw
	p.pitch = pitch
	p.camera.rotation.x = pitch

## Zu Fuss nach tgt; [angekommen, groesste Abweichung von der Plattenoberkante unterwegs im Raum].
func walk(tgt: Vector2, secs := 5.0) -> Array:
	var to := Engine.get_physics_frames() + int(secs * Engine.physics_ticks_per_second)
	key(KEY_W, true)
	var ok := false
	var dev := 0.0
	while Engine.get_physics_frames() < to and not ok:
		look(tgt)
		await physics_frame
		ok = here().distance_to(tgt) < 0.25
		if maxf(absf(uv().x), absf(uv().y)) < 3.7:
			dev = maxf(dev, absf(p.position.y - top))
	key(KEY_W, false)
	await play(0.3)
	return [ok, dev]

func find_site(lo: float, hi: float) -> bool:
	for gx in range(-400, 400, 4):
		for gz in range(-400, 400, 4):
			if f.above_water_at(gx, gz) < 4.0:
				continue
			var g := Vector2(f.height_at(gx + 4, gz) - f.height_at(gx - 4, gz), f.height_at(gx, gz + 4) - f.height_at(gx, gz - 4)) / 8.0
			var a := maxf(absf(g.x), absf(g.y))
			if a < lo or a > hi or minf(absf(g.x), absf(g.y)) > 0.06:
				continue
			c = Vector2(gx, gz)
			up = Vector2(signf(g.x), 0) if absf(g.x) > absf(g.y) else Vector2(0, signf(g.y))
			side = up.orthogonal()
			var ok := true
			for u in range(-7, 8):
				for v in range(-7, 8):
					var q := at(u, v)
					# gleichmaessiger Hang, keine Baeume, keine Ruine
					if absf(f.height_at(q.x, q.y) - f.height_at(gx, gz) - a * u) > 0.6 or w.vegetation.push_out(q, 0.6).distance_to(q) > 0.01:
						ok = false
			for s in w.ruins.sites:
				ok = ok and c.distance_to(Vector2(s["pos"].x, s["pos"].z)) > 40.0
			if ok:
				print("INFO Hang bei %s, %.1f Grad" % [str(c), rad_to_deg(atan(a))])
				return true
	return false

func put(id: StringName, q: Vector2, y: float, rot := 0) -> int:
	var u: int = b.place(id, Vector3(q.x, y, q.y), rot)
	if u < 0:
		print("INFO %s nicht gesetzt: %s" % [id, b.message])
	return u

## Bildpunkte (jeder dritte), deren Blickstrahl im Raum endet (Boden, Waende bis 2,8 m, ohne Tueroeffnung), an denen sich a und d unterscheiden. [anders, gesamt]
func inside_diff(a: Image, d: Image) -> Array:
	var cam := p.camera
	var k := root.get_visible_rect().size / Vector2(a.get_size())
	var n := 0
	var all := 0
	for y in range(0, a.get_height(), 3):
		for x in range(0, a.get_width(), 3):
			var o := cam.global_position
			var r := cam.project_ray_normal(Vector2(x, y) * k)
			var ou := (Vector2(o.x, o.z) - c)
			var o2 := Vector2(ou.dot(up), ou.dot(side))
			var r2 := Vector2(Vector2(r.x, r.z).dot(up), Vector2(r.x, r.z).dot(side))
			var t := 1e9
			if r2.x != 0.0:
				t = minf(t, (signf(r2.x) * 3.8 - o2.x) / r2.x)
			if r2.y != 0.0:
				t = minf(t, (signf(r2.y) * 3.8 - o2.y) / r2.y)
			if r.y < 0.0:
				t = minf(t, (top - o.y) / r.y)
			var h := o.y + r.y * t - top
			var e := o2 + r2 * t
			if h > 2.8 or (e.y > 3.7 and e.x < 0.0):   # ueber der Wand; Wandfeld mit dem Tuerrahmen
				continue
			all += 1
			var ca := a.get_pixel(x, y)
			var cd := d.get_pixel(x, y)
			if absf(ca.r - cd.r) + absf(ca.g - cd.g) + absf(ca.b - cd.b) > 0.15:
				n += 1
	return [n, all]

func cuts(on: bool) -> int:
	var n := 0
	for u in b._nodes:
		var m := (b._nodes[u] as Node3D).get_node_or_null("Cut") as Node3D
		if m != null:
			m.visible = on
			n += 1
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	f = w.terrain
	b = w.builder
	w.set_process(false)
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear", 1.0)
	w.weather.set_process(false)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	for l in root.find_children("*", "DirectionalLight3D", true, false):
		(l as DirectionalLight3D).shadow_enabled = false   # das Vergleichsbild ohne Gelaende haette sonst andere Schatten
	w.inventory.items = {&"wood": 400, &"fiber": 60, &"stone": 60}
	if not find_site(0.27, 0.305):
		check("Hangstelle gefunden", false)
		quit(1)
		return
	# Die erste (untere) Platte setzt sich selbst auf den Hang, die anderen uebernehmen ihre Hoehe (T388) wie im Spiel
	var uids := []
	for q in [Vector2(-2, -2), Vector2(-2, 2), Vector2(2, -2), Vector2(2, 2)]:
		uids.append(put(&"floor", at(q.x, q.y), f.height_at(at(q.x, q.y).x, at(q.x, q.y).y)))
	var tops := uids.map(func(u: int) -> float: return b.piece_by_uid(u)["pos"].y + 0.25)
	top = tops[0]
	var ru := 1 if up.x != 0.0 else 0   # Drehung der Waende quer zum Hang
	var walls := []
	for e in [[4.0, -2.0, ru], [4.0, 2.0, ru], [-4.0, -2.0, ru], [-4.0, 2.0, ru], [-2.0, -4.0, 1 - ru], [2.0, -4.0, 1 - ru], [2.0, 4.0, 1 - ru]]:
		walls.append(put(&"wall", at(e[0], e[1]), top, e[2]))
	put(&"wall", at(-2.0, 4.0), top, 1 - ru)   # der Tuerrahmen ersetzt eine Wand
	var frame := put(&"door", at(-2.0, 4.0), top, 1 - ru)
	var high := -INF
	for v in range(-3, 4):
		high = maxf(high, f.height_at(at(3.5, v).x, at(3.5, v).y) - top)
	check("Aufbau: 4 Boeden, 7 Waende, 1 Tuerrahmen; eine Ebene, Hang bergseits ueber der Platte", tops.max() - tops.min() < 0.01 and uids.min() >= 0 and walls.min() >= 0 and frame >= 0 and high > 1.0, "bis %.2f m, Ebenen %s" % [high, str(tops)])
	w._apply_terrain_clip()
	await play(0.3)

	# (a) hinein, Ecken, Bergwand, hinaus
	p.place_at(at(-2.0, 6.0).x, at(-2.0, 6.0).y)
	await play(0.2)
	var r: Array = await walk(at(-2.0, 2.0))
	check("(a) durch die Tuer hinein (W)", r[0] and absf(p.position.y - top) <= 0.05, "%s, Stand %+.2f m zur Platte" % [str(uv().snapped(Vector2(0.1, 0.1))), p.position.y - top])
	var worst := 0.0
	for q in [Vector2(-3.3, 3.3), Vector2(-3.3, -3.3), Vector2(3.3, -3.3), Vector2(3.3, 3.3)]:
		r = await walk(at(q.x, q.y))
		worst = maxf(worst, r[1])
		check("(a) Ecke %s: Stand auf der Platte (+- 0,05 m)" % str(q), r[0] and absf(p.position.y - top) <= 0.05, "%+.2f m, Gelaende %+.2f m" % [p.position.y - top, f.height_at(p.position.x, p.position.z) - top])
	check("(a) unterwegs im Raum nie von der Platte weg (+- 0,05 m)", worst <= 0.05, "%.2f m" % worst)
	await walk(at(2.0, 0.0))
	r = await walk(at(6.0, 0.0), 1.5)
	check("(c) 1,5 s gegen die Bergwand: bleibt drinnen auf der Platte", uv().x < 4.0 and absf(p.position.y - top) <= 0.05, "%s, %+.2f m" % [str(uv().snapped(Vector2(0.1, 0.1))), p.position.y - top])
	p.place_at(at(6.0, 1.0).x, at(6.0, 1.0).y)
	await play(0.2)
	await walk(at(2.0, 1.0), 1.5)
	check("(c) 1,5 s von aussen gegen die Bergwand: bleibt draussen auf dem Gelaende", uv().x > 4.0 and absf(p.position.y - f.height_at(p.position.x, p.position.z)) < 0.05, "%s" % str(uv().snapped(Vector2(0.1, 0.1))))

	# (c) Wandfuss: Saeule in der Wandebene vom Gelaende bis 2,9 m ueber der Platte lueckenlos (Wand, Platte, Sockel)
	var gap := 0.0
	for e in 4:
		for i in range(-19, 20):
			var s := i * 0.2
			var q: Vector2 = [Vector2(3.885, s), Vector2(-3.885, s), Vector2(s, 3.885), Vector2(s, -3.885)][e]
			if absf(s) > 3.8 or (e == 2 and s < 0.0) or absf(s) < 0.11:   # Stoss der Platten: Bildprobe darunter
				continue
			var xz := at(q.x, q.y)
			var run := 0.0
			var y := minf(f.height_at(xz.x, xz.y), top) + 0.01
			while y < top + 2.9:
				run = 0.0 if b._piece_at_point_in(b.pieces, Vector3(xz.x, y, xz.y)) >= 0 else run + 0.02
				gap = maxf(gap, run)
				y += 0.02
	check("(c) kein Spalt unter den Waenden (<= 0,05 m, berg- und talseits)", gap <= 0.05, "%.2f m" % gap)

	# Talseite: durch den Stoss zweier Platten schaut man nicht unter das Haus (Leuchttafel dahinter, Blick von draussen)
	var lamp := MeshInstance3D.new()
	var quad := BoxMesh.new()
	quad.size = Vector3(0.18, 3.0, 0.18)
	lamp.mesh = quad
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(1, 0, 1)
	lamp.material_override = lm
	w.add_child(lamp)
	p.set_physics_process(false)
	p.position = Vector3(at(-6.5, 0.0).x, f.height_at(at(-6.5, 0.0).x, at(-6.5, 0.0).y) - 0.9, at(-6.5, 0.0).y)
	look(at(0.0, 0.0), 0.0)
	var shown := []
	for u in [-2.0, -4.6]:   # hinter dem Schlitz / zur Kontrolle frei davor
		lamp.position = Vector3(at(u, 0.0).x, top - 0.25 - 1.5, at(u, 0.0).y)
		var im: Image = await shot()
		if u == -2.0:
			im.save_png("res://renders/t538_talseite.png")
		var hit_px := 0
		for y in range(0, im.get_height()):
			for x in range(im.get_width() / 2 - 120, im.get_width() / 2 + 120):
				var cp := im.get_pixel(x, y)
				hit_px += int(cp.r > 0.6 and cp.b > 0.6 and cp.g < 0.4)
		shown.append(hit_px)
	lamp.queue_free()
	p.set_physics_process(true)
	check("(c) talseits kein Schlitz zwischen den Sockeln (0 Bildpunkte der Tafel dahinter, davor > 300)", shown[0] == 0 and shown[1] > 300, "%d / %d" % shown)

	# (b) von innen
	p.place_at(at(-1.0, 0.0).x, at(-1.0, 0.0).y)
	await play(0.6)
	p.set_physics_process(false)
	var eye := Vector3(at(-1.0, 0.0).x, top, at(-1.0, 0.0).y)
	p.position = eye
	var bad := 0
	var all := 0
	for dir in [Vector2(3, 0), Vector2(-3, 0), Vector2(0, 3), Vector2(0, -3)]:
		look(at(-1.0 + dir.x, dir.y), -0.45)
		var a: Image = await shot()
		if dir.x > 0.0:
			a.save_png("res://renders/t538_innen.png")
		f.visible = false
		cuts(false)
		var d: Image = await shot()
		f.visible = true
		cuts(true)
		var n := inside_diff(a, d)
		bad += n[0]
		all += n[1]
	check("(b) von innen kein Gelaende und kein Erdstreifen im Raum (<= 0,1 %)", all > 50000 and bad <= all / 1000, "%d von %d Messpunkten" % [bad, all])
	p.set_physics_process(true)

	# Grenzfaelle
	p.position = Vector3(at(3.0, 0.0).x, f.height_at(at(3.0, 0.0).x, at(3.0, 0.0).y), at(3.0, 0.0).y)
	p.velocity = Vector3.ZERO
	await play(1.2)
	check("Spielstand auf der alten Hoehe: 1,2 s spaeter auf der Platte", absf(p.position.y - top) <= 0.05, "%+.2f m" % (p.position.y - top))
	var s3 := at(2.0, 1.0)
	var o := Vector3(at(-1.0, 1.0).x, top + 1.7, at(-1.0, 1.0).y)
	var hit := b.raycast(o, (Vector3(s3.x, top, s3.y) - o).normalized())
	check("Zielstrahl trifft im Raum den Boden, nicht den Hang", hit["uid"] in uids and absf(hit["point"].y - top) < 0.05, "%+.2f m, uid %d" % [hit["point"].y - top, hit["uid"]])
	var sn := b.snap(&"chair", hit["point"], 0)
	check("Stuhl kommt auf die Platte", absf(sn["pos"].y - top) < 0.02, "%+.2f m" % (sn["pos"].y - top))
	await walk(at(-2.0, 0.0))
	r = await walk(at(-2.0, 6.5))
	check("(a) durch die Tuer hinaus aufs Gelaende", r[0] and absf(p.position.y - f.height_at(p.position.x, p.position.z)) < 0.05, "%s" % str(uv().snapped(Vector2(0.1, 0.1))))

	# Bergwand weg: der Erdstreifen schliesst den Schnitt weiterhin
	b.remove(walls[0])
	b.remove(walls[1])
	p.set_physics_process(false)
	p.position = eye
	look(at(3.0, 0.0), 0.0)
	var a2: Image = await shot()
	a2.save_png("res://renders/t538_ohne_wand.png")
	cuts(false)
	var d2: Image = await shot()
	cuts(true)
	var strip := 0
	for y in range(0, a2.get_height(), 3):
		for x in range(0, a2.get_width(), 3):
			var ca := a2.get_pixel(x, y)
			var cd := d2.get_pixel(x, y)
			strip += int(absf(ca.r - cd.r) + absf(ca.g - cd.g) + absf(ca.b - cd.b) > 0.15)
	check("ohne Bergwand: Erdstreifen schliesst den Hang (>= 1000 Messpunkte)", strip >= 1000, "%d" % strip)
	p.set_physics_process(true)

	# Kosten: Bodenabfrage je Schritt
	var t0 := Time.get_ticks_usec()
	for i in 2000:
		p._ground(eye.x, eye.z)
	print("INFO Bodenabfrage %.1f us (%d Bauteile)" % [(Time.get_ticks_usec() - t0) / 2000.0, b.pieces.size()])

	# Abriss
	for u in walls.slice(2) + [frame] + uids:
		b.remove(u)
	p.place_at(at(3.0, 0.0).x, at(3.0, 0.0).y)
	await play(0.5)
	check("Abriss: wieder auf dem Gelaende", b.pieces.is_empty() and absf(p.position.y - f.height_at(p.position.x, p.position.z)) < 0.05, "%d Teile" % b.pieces.size())

	# Steiler Hang: das Deck stuft (T388). Auf der unteren Platte steht man unten, zwischen ihr und der oberen ist der Schnitt zu.
	if find_site(0.36, 0.42):
		var lowp := put(&"floor", at(-2.0, 0.0), f.height_at(at(-2.0, 0.0).x, at(-2.0, 0.0).y))
		var highp := put(&"floor", at(2.0, 0.0), f.height_at(at(2.0, 0.0).x, at(2.0, 0.0).y))
		top = b.piece_by_uid(lowp)["pos"].y + 0.25
		var bottom: float = b.piece_by_uid(highp)["pos"].y
		w._apply_terrain_clip()
		p.place_at(at(-3.0, 0.0).x, at(-3.0, 0.0).y)
		p.position.y = top   # talseits liegt das Gelaende unter der Platte
		await play(0.3)
		await walk(at(3.0, 0.0), 1.5)
		check("Stufe %.2f m: man bleibt auf der unteren Platte" % (bottom + 0.25 - top), bottom > top + 0.6 and absf(p.position.y - top) <= 0.05 and uv().x < 0.1, "%s, %+.2f m" % [str(uv().snapped(Vector2(0.1, 0.1))), p.position.y - top])
		p.set_physics_process(false)
		p.position = Vector3(at(-3.4, 0.0).x, top, at(-3.4, 0.0).y)
		look(at(3.0, 0.0), -0.2)
		var a3: Image = await shot()
		a3.save_png("res://renders/t538_stufe.png")
		f.visible = false
		var d3: Image = await shot()
		f.visible = true
		var green := 0
		var seen := 0
		var k3 := root.get_visible_rect().size / Vector2(a3.get_size())
		var o3 := p.camera.global_position
		for y in range(0, a3.get_height(), 3):
			for x in range(0, a3.get_width(), 3):
				var rn := p.camera.project_ray_normal(Vector2(x, y) * k3)
				var ru3 := Vector2(rn.x, rn.z).dot(up)
				if ru3 <= 0.0:
					continue
				var q3 := o3 + rn * (-(Vector2(o3.x, o3.z) - c).dot(up) / ru3)   # Ebene der Stosskante
				if absf((Vector2(q3.x, q3.z) - c).dot(side)) > 1.9 or q3.y < top + 0.03 or q3.y > bottom - 0.03:
					continue
				seen += 1
				var ca := a3.get_pixel(x, y)
				var cd := d3.get_pixel(x, y)
				green += int(absf(ca.r - cd.r) + absf(ca.g - cd.g) + absf(ca.b - cd.b) > 0.15)
		check("Stufe: zwischen den Platten kein Gelaende im Bild (<= 0,1 %)", seen > 2000 and green <= seen / 1000, "%d von %d Messpunkten" % [green, seen])
	else:
		check("steile Hangstelle gefunden", false)
	print("SLOPE-ROOM %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
