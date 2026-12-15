extends SceneTree

## T447: Echte Koerper. Alles im gerenderten Bild (Pixelvergleich mit/ohne Figur) und ueber die echten Wege: Mitspieler entstehen ueber RemotePlayers._make/apply_pos
## (die pos-Nachricht des Hubs, Felder st/wr), die Zeit laeuft ueber _process mit festem dt. Erwartungen aus den Quellen (BodyFigure, Clothing), nicht aus Festwerten.
## Aufruf ueber tools/body_check.sh.
var fails := 0
var w: Node
var rp: RemotePlayers
## Knochen-Nummern wie in BodyFigure (hier als Zahlen, damit die Pruefung auch am Stand ohne die Klasse laeuft und dort rot wird)
const B_HIPS := 0
const B_SPINE := 1
const B_HEAD := 2
const B_UARM_L := 3
const B_LARM_L := 4
const B_UARM_R := 5
const B_LARM_R := 6
const B_THIGH_L := 7
const B_SHIN_L := 8
const B_THIGH_R := 9
const B_SHIN_R := 10
const DT := 1.0 / 30.0

func tri_count(m: Mesh) -> int:
	var n := 0
	for s in m.get_surface_count():
		n += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return n

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	if rp != null:
		for fid in rp.figures:
			(rp.figures[fid]["tag"] as Node3D).visible = false   # das Namensschild gehoert nicht zur Silhouette
	await frames(3)
	return root.get_viewport().get_texture().get_image()

## Pixel, die sich zwischen a und b unterscheiden (Summe der Kanalunterschiede > thr), als Maske ueber das Rechteck
func mask(a: Image, b: Image, r: Rect2i, thr := 0.12) -> Array:
	var m := []
	for y in range(r.position.y, r.end.y):
		var row := []
		for x in range(r.position.x, r.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			row.append(absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > thr)
		m.append(row)
	return m

func count(m: Array) -> int:
	var n := 0
	for row in m:
		for v in row:
			if v:
				n += 1
	return n

## Laeufe (von, bis) zusammenhaengender Pixel in einer Zeile
func runs(row: Array, gap := 1) -> Array:
	var out := []
	var start := -1
	var last := -10
	for x in row.size():
		if row[x]:
			if start < 0:
				start = x
			elif x - last > gap:
				out.append([start, last])
				start = x
			last = x
	if start >= 0:
		out.append([start, last])
	return out

func bbox(m: Array) -> Rect2i:
	var x0 := 1 << 30
	var y0 := 1 << 30
	var x1 := -1
	var y1 := -1
	for y in m.size():
		for x in (m[y] as Array).size():
			if m[y][x]:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
				y0 = mini(y0, y)
				y1 = maxi(y1, y)
	return Rect2i(x0, y0, x1 - x0 + 1, y1 - y0 + 1) if x1 >= 0 else Rect2i()

func lp(fig, bone: int, local := Vector3.ZERO) -> Vector3:
	return fig.skeleton.get_bone_global_pose(bone) * local   # Raum der Figur (Fuesse bei y 0)

func rot_x(fig, bone: int) -> float:
	return fig.skeleton.get_bone_global_pose(bone).basis.get_euler().x

## Zeit laufen lassen: apply_pos wie der Hub (10 Hz) mit Zustand st, Ziel bewegt sich mit v m/s in -z der Figur (yaw = PI: schaut zur Kamera, geht auf sie zu)
func run_pos(id: int, st: String, secs: float, v: float, base: Vector3, dir: Vector3, extra := {}) -> Vector3:
	var pos: Vector3 = rp.figures[id]["target"]
	var n := int(secs / DT)
	for i in n:
		if i % 3 == 0:
			pos += dir * v * DT * 3.0
			var msg := {"id": id, "x": pos.x, "y": pos.y, "z": pos.z, "yaw": PI, "st": st, "seg": [0, 0]}
			msg.merge(extra)
			rp.apply_pos(msg)
		rp._process(DT)
	return pos

func place(id: int, at: Vector3, st := "walk", extra := {}) -> void:
	var msg := {"id": id, "x": at.x, "y": at.y, "z": at.z, "yaw": PI, "st": st, "seg": [0, 0]}
	msg.merge(extra)
	rp.figures[id]["seen"] = false
	rp.apply_pos(msg)
	rp._process(DT)

func extrema(sig: Array, dead := 0.02) -> int:
	var n := 0
	var dir := 0
	var last: float = sig[0]
	var ref: float = sig[0]
	for v in sig:
		if dir >= 0 and v < ref - dead:
			if dir == 1:
				n += 1
			dir = -1
		elif dir <= 0 and v > ref + dead:
			if dir == -1:
				n += 1
			dir = 1
		if (dir == 1 and v > ref) or (dir == -1 and v < ref) or dir == 0:
			ref = v
		last = v
	return n

func _initialize() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	for i in 4:
		await process_frame
	var p: PlayerController = w.player
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var f: HeightField = w.terrain
	# ebener Platz, gut 10 m im Quadrat (Hoehenunterschied klein), weg von Wasser
	var base := Vector2(p.position.x, p.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-150, 151, 6):
		for ox in range(-150, 151, 6):
			var px := base.x + ox
			var pz := base.y + oz
			var lo := 1e9
			var hi := -1e9
			for qz in range(-6, 7, 2):
				for qx in range(-6, 7, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < best_span and lo > f.water_level + 3.0:
				best_span = hi - lo
				best = Vector2(px, pz)
	var gy := f.height_at(best.x, best.y)
	print("INFO Platz (%.0f, %.0f) Hoehe %.1f, Gefaelle im 12-m-Quadrat %.2f m" % [best.x, best.y, gy, best_span])
	# ======== A. Eigener Koerper in Ego-Sicht
	var sun: DirectionalLight3D = w.find_children("*", "DirectionalLight3D", true, false)[0]
	var full := Rect2i(0, 0, 1280, 720)
	p.place_at(best.x, best.y)
	p.yaw = 0.0
	p.rotation.y = 0.0
	for i in 30:
		p.step(DT, Vector2.ZERO, false, false)
	await frames(2)
	var cam: Camera3D = p.camera
	check("Ego: Kamerahoehe weiter 1,700 m +- 0,005 (kein Kamera-Umbau)", absf(cam.position.y - 1.7) <= 0.005 and absf(cam.global_position.y - p.global_position.y - 1.7) <= 0.005, "%.4f m, Fov %.0f" % [cam.position.y, cam.fov])
	if p.get("ego_body") != null:
		var eb = p.ego_body
		check("Ego: Koerper am Spieler vorhanden, ohne Kopf und Arme (Mesh bis 1,50 m, kein Kopfpixel im Modell)", eb != null and eb.figure.mesh_instance.mesh.get_aabb().end.y <= 1.50, "Mesh-Oberkante %.2f m, %d Dreiecke" % [eb.figure.mesh_instance.mesh.get_aabb().end.y if eb else -1.0, tri_count(eb.figure.mesh_instance.mesh) if eb else 0])
		w._hud_layer.visible = false
		if w.get("hand") != null:
			w.hand.visible = false   # T451: die Haende (HandTool) gehoeren nicht zur Koerperprobe
		print("INFO Ego-Figur: Neigung %.2f Grad, Basis %s, Position %s, on_ground %s" % [rad_to_deg(float(eb.get("tilt"))) if eb.get("tilt") != null else -1.0, str(eb.basis), str(eb.position), str(p.on_ground)])
		if eb.has_method("_tilt_to_ground"):   # T451: die Hangneigung prueft ego_hands_check; hier steht die Figur senkrecht (Koerperprobe auf ebenem Grund)
			eb.set_process(false)
			eb.basis = Basis.IDENTITY
		p.pitch = -1.35   # Neigung so, dass Fuesse und Beine im Bild sind
		cam.rotation.x = p.pitch
		eb.visible = true
		var img_on := await shot()
		var img_on2 := await shot()
		eb.visible = false
		var img_off := await shot()
		eb.visible = true
		var noise := count(mask(img_on, img_on2, full))
		var mk := mask(img_on, img_off, full)
		var n_body := count(mk)
		var legs: Array = []
		var rr: Array = []
		for yy in range(560, 720, 8):   # unter dem Bildrandmittel: die Zeile mit den meisten getrennten Saeulen
			var r2 := runs(mk[yy], 3).filter(func(r): return r[1] - r[0] >= 6)
			if r2.size() > legs.size():
				legs = r2
				rr = r2
		# Farbklassen der Koerperpixel: Hose (blaeulich) und Schuh/Haut (braeunlich)
		var blue := 0
		var brown := 0
		var skin := 0
		for y in range(360, 720):
			for x in range(1280):
				if mk[y][x]:
					var c := img_on.get_pixel(x, y)
					if c.b > c.r * 1.12 and c.b > 0.03:
						blue += 1    # Hose
					elif c.get_luminance() < 0.20:
						brown += 1   # dunkle Schuhe
					if c.v > 0.45 and c.h >= 0.06 and c.h <= 0.12 and c.s >= 0.25 and c.s <= 0.65:
						skin += 1   # Hautton (Farbton 22-43 Grad, hell); das Hemd ist rot (Farbton ~3 Grad)
		print("METRIC Ego: %d Koerperpixel (Rauschen %d), Spalten unten %s, blau %d, braun %d, hautfarben %d (Schuhe = dunkel)" % [n_body, noise, str(rr), blue, brown, skin])
		check("Ego: bei Blick nach unten mindestens 2 Beine/Fuesse als eigene Pixelspalten unter der Bildmitte, Hose und Schuhe verschiedenfarbig", n_body - noise >= 1500 and legs.size() >= 2 and blue >= 200 and brown >= 50, "%d Pixel, %d Spalten (%s), blau %d, braun %d" % [n_body, legs.size(), str(legs), blue, brown])
		check("Ego: kein Kopf in der Ego-Sicht (hautfarbene Koerperpixel 0)", skin == 0 and count(mask(img_on, img_off, Rect2i(0, 0, 1280, 200))) == 0, "%d hautfarben, %d Pixel im oberen Bildrand" % [skin, count(mask(img_on, img_off, Rect2i(0, 0, 1280, 200)))])
		img_on.save_png("res://renders/t447_ego.png")
		# Blick geradeaus: der Koerper steht nicht im Bild
		p.pitch = 0.0
		cam.rotation.x = 0.0
		eb.visible = true
		var ah_on := await shot()
		eb.visible = false
		var ah_off := await shot()
		eb.visible = true
		var n_ahead := count(mask(ah_on, ah_off, full))
		check("Ego: beim Blick geradeaus bleibt der Koerper unsichtbar (<= %d Rauschpixel)" % noise, n_ahead <= maxi(noise, 20), "%d Pixel" % n_ahead)
		# Ego beim Gehen: Beinstellung wechselt (echte Physikschritte, Tempo)
		p.pitch = -1.35
		cam.rotation.x = p.pitch
		var sig := []
		for i in 40:
			p.step(DT, Vector2(0, -1), false, false)
			eb._process(DT)
			sig.append(eb.figure.skeleton.get_bone_global_pose(B_SHIN_L).origin.z + eb.figure.skeleton.get_bone_global_pose(B_THIGH_L).basis.get_euler().x)
		check("Ego: beim Gehen (Physik) schwingen die Beine (Umkehrpunkte >= 2 in 1,3 s)", extrema(sig, 0.02) >= 2, "%d Umkehrpunkte, Tempo %.1f m/s" % [extrema(sig, 0.02), Vector2(p.velocity.x, p.velocity.z).length()])
		for i in 30:
			p.step(DT, Vector2.ZERO, false, false)
			eb._process(DT)
	else:
		check("Ego: eigener Koerper (EgoBody) am Spieler", false, "fehlt (alter Stand: Kapsel, kein Koerper/Skelett)")
	# ======== B. Mitspieler-Figur
	rp = RemotePlayers.new()
	rp.terrain = f
	w.add_child(rp)
	rp.set_process(false)   # die Zeit laeuft von Hand (fester dt)
	rp._make(77, "Test", "#cc4040")
	var node: Node3D = rp.figures[77]["node"]
	var fig = rp.figures[77].get("fig")   # alter Stand: nicht vorhanden
	p.pitch = 0.0
	cam.rotation.x = 0.0
	p.yaw = 0.0
	p.rotation.y = 0.0
	if p.get("ego_body") != null:
		p.ego_body.visible = false
	await frames(2)
	var fwd := Vector3(0, 0, -1)
	var at := Vector3(p.position.x, gy, p.position.z) + fwd * 4.0
	at.y = f.height_at(at.x, at.z)
	place(77, at)
	for i in 30:
		rp._process(DT)
	await frames(2)
	sun.shadow_enabled = false   # Silhouette und Kleidungspixel ohne Schattenwurf messen (Draw Calls unten mit Schatten)
	var rect := full
	node.visible = true
	var im_f := await shot()
	node.visible = false
	var im_n := await shot()
	node.visible = true
	var fm := mask(im_f, im_n, rect, 0.30)   # kraeftiger Unterschied: weiche Bodenabdunklung unter den Fuessen zaehlt nicht zur Silhouette
	var bb := bbox(fm)
	var p_feet := cam.unproject_position(node.global_position)
	var p_top := cam.unproject_position(node.global_position + Vector3(0, 1.0, 0))
	var scale_m := absf(p_feet.y - p_top.y)   # Pixel je Meter in der Figurtiefe
	var h_m := bb.size.y / scale_m
	# Hoehe im Bild: Silhouette gegen die Projektion der Modellpunkte (Schuhspitzen liegen naeher an der Kamera und erscheinen tiefer)
	var verts: PackedVector3Array = fig.mesh_instance.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] if fig != null else PackedVector3Array()
	var py0 := 1e9
	var py1 := -1e9
	for vtx in verts:
		var sp := cam.unproject_position(node.global_transform * vtx)
		py0 = minf(py0, sp.y)
		py1 = maxf(py1, sp.y)
	var model_h: float = fig.mesh_instance.mesh.get_aabb().size.y if fig != null else h_m
	var dy_top := absf(float(bb.position.y) - py0) if fig != null else 99.0
	var dy_bot := absf(float(bb.end.y) - py1) if fig != null else 99.0
	print("DBG feet_px %s top1m_px %s bbox %s expected head_px %.1f foot_px %.1f cam %s node %s" % [str(p_feet), str(p_top), str(bb), p_feet.y - 1.8 * scale_m, p_feet.y, str(cam.global_position), str(node.global_position)])
	var aabb: AABB = fig.mesh_instance.mesh.get_aabb() if fig != null else AABB(Vector3.ZERO, Vector3(0.6, 1.4, 0.6))
	var contact := node.global_position.y + aabb.position.y - f.height_at(node.global_position.x, node.global_position.z)
	var tris: int = tri_count(fig.mesh_instance.mesh) if fig != null else 0
	print("METRIC Mitspieler: Silhouette %s, %.1f px je m, Hoehe %.3f m, Schulterbreite im Modell %.3f m, Bodenkontakt %.4f m, %d Dreiecke" % [str(bb), scale_m, h_m, aabb.size.x, contact, tris])
	check("Mitspieler 4 m vor dem Spieler: Figur 1,80 m +- 0,05 hoch (Modell) und im Bild deckungsgleich mit der Projektion (+- 4 px oben und unten)", absf(model_h - 1.8) <= 0.05 and dy_top <= 4.0 and dy_bot <= 4.0, "Modell %.3f m, Bild %d px (%.3f m an der Kopf-Fuss-Achse), Abweichung oben %.1f px, unten %.1f px" % [model_h, bb.size.y, h_m, dy_top, dy_bot])
	check("Mitspieler: Fusssohlen beruehren den Boden (0,00 m +- 0,02), Schulterbreite 0,45 m +- 0,02", absf(contact) <= 0.02 and absf(aabb.size.x - 0.45) <= 0.02, "Kontakt %.4f m, Breite %.3f m" % [contact, aabb.size.x])
	# Beine: Zwischenraum in 0,30 m Hoehe
	var y30 := int(cam.unproject_position(node.global_position + Vector3(0, 0.3, 0)).y) - bb.position.y
	var rr2 := runs(fm[bb.position.y + y30], 1).filter(func(r): return r[1] - r[0] >= 3)
	var gap: int = (rr2[1][0] - rr2[0][1] - 1) if rr2.size() >= 2 else 0
	check("Mitspieler hat Beine: in 0,30 m Hoehe zwei getrennte Beine, Zwischenraum >= 8 Pixel Hintergrund", rr2.size() >= 2 and gap >= 8, "%d Laeufe, Luecke %d px" % [rr2.size(), gap])
	# Scheitel nicht rund (Kapsel): Zeilen von oben, deren Breite < 50 % der Kopfbreite sind
	var head_w := 0
	for y in range(bb.position.y, bb.position.y + int(bb.size.y * 0.12)):
		var cnt := (fm[y] as Array).count(true)
		head_w = maxi(head_w, cnt)
	var round_rows := 0
	for y in range(bb.position.y, bb.position.y + int(bb.size.y * 0.12)):
		if (fm[y] as Array).count(true) < head_w * 0.5:
			round_rows += 1
		else:
			break
	var share := float(round_rows) / float(bb.size.y)
	check("Mitspieler ist keine Kapsel mehr: Scheitelrundung (Zeilen unter halber Kopfbreite) < 6 % der Figurhoehe", share < 0.06, "%d Zeilen = %.1f %% (Kopfbreite %d px)" % [round_rows, share * 100.0, head_w])
	im_f.save_png("res://renders/t447_mitspieler.png")
	# Farbe: Spielerfarbe am Torso im Bild
	var torso_c := cam.unproject_position(node.global_position + Vector3(0, 1.30, 0))
	var accent := 0
	var want := Color.html("#cc4040")
	for y in range(int(torso_c.y) - 12, int(torso_c.y) + 12):
		for x in range(int(torso_c.x) - 20, int(torso_c.x) + 20):
			var c := im_f.get_pixel(x, y)
			if c.r > c.g + 0.2 and c.r > c.b + 0.2:
				accent += 1
	check("Mitspieler: Spielerfarbe am Torso sichtbar (Torso-Akzent)", accent >= 150, "%d Pixel" % accent)
	var pos := at
	if fig != null:
		# ======== C. Posen aus dem Zustand
		# Gehen: 2 m, Beinstellung wechselt periodisch
		var sig2 := []
		var walked := 0.0
		pos = run_pos(77, "walk", 0.5, 3.0, at, Vector3(1, 0, 0))   # Einlauf (seitlich, bleibt im Bild)
		var start := pos
		for i in 30:
			pos = run_pos(77, "walk", DT * 3.0, 3.0, at, Vector3(1, 0, 0))
			var sl: float = lp(fig, B_SHIN_L, Vector3(0, -0.3, 0)).z
			sig2.append(sl)
		walked = start.distance_to(pos)
		check("Gehen (st walk, %.1f m): Beinstellung wechselt periodisch, >= 2 Umkehrpunkte in 1 s" % walked, extrema(sig2, 0.03) >= 2 and walked >= 2.0, "%d Umkehrpunkte, Schrittweite %.2f" % [extrema(sig2, 0.03), (sig2.max() - sig2.min())])
		# Stand: kein T-Pose; ruhig
		pos = at
		place(77, pos, "walk")
		for i in 60:
			rp._process(DT)
		var wrist: Vector3 = lp(fig, B_LARM_L, Vector3(0, -0.27, 0))
		check("Stand: kein T-Pose (Handgelenke unter der Huefte, Arme am Koerper)", wrist.y < lp(fig, B_HIPS).y and absf(wrist.x) < 0.30, "Handgelenk y %.2f, Huefte y %.2f, x %.2f" % [wrist.y, lp(fig, B_HIPS).y, wrist.x])
		await frames(2)
		var s0 := await shot()
		for i in 15:
			rp._process(DT)
		var s1 := await shot()
		node.visible = false
		var s_n := await shot()
		node.visible = true
		var sil := count(mask(s0, s_n, full))
		var chg := count(mask(s0, s1, full))
		check("Stand: in 0,5 s keine Abweichung > 2 % (Atmung < 1 %)", float(chg) / maxf(sil, 1.0) < 0.02, "%d von %d Silhouettenpixeln (%.2f %%)" % [chg, sil, 100.0 * chg / maxf(sil, 1.0)])
		# Hieb: Arm aendert Winkel innerhalb 0,25 s, 0,5 s spaeter wieder in Ruhe
		var a0 := rot_x(fig, B_UARM_R)
		rp.swing(77)
		for i in 4:
			rp._process(DT)   # 0,13 s
		var a_mid := rot_x(fig, B_UARM_R)
		for i in 3:
			rp._process(DT)
		for i in 12:
			rp._process(DT)   # insgesamt 0,63 s
		var a_end := rot_x(fig, B_UARM_R)
		check("Hieb (Mausklick mit Werkzeug): Arm schwingt innerhalb 0,25 s (Winkel +%.2f rad) und ist 0,5 s danach wieder in Ruhe" % (a_mid - a0), absf(a_mid - a0) >= 0.3 and absf(a_end - a0) <= 0.05 and not fig.is_swinging(), "Ruhe %.2f, Mitte %.2f, Ende %.2f rad" % [a0, a_mid, a_end])
		# Zustaende nach 0,2 s
		var ref = fig.get_script().create(Color.WHITE)
		ref.visible = false
		rp.add_child(ref)   # im Baum, sonst bleibt der Gelenk-Zwischenspeicher des Skeletts stehen
		var results := []
		var ok_all := true
		for st in ["sit", "swim", "boat", "glide", "walk"]:
			place(77, pos, "walk")
			for i in 15:
				rp._process(DT)
			rp.apply_pos({"id": 77, "x": pos.x, "y": pos.y, "z": pos.z, "yaw": PI, "st": st, "seg": [0, 0]})
			for i in 6:
				rp._process(DT)   # 0,2 s
			ref.snap(st, 0.0)
			var dmax := 0.0
			for bone in [B_HIPS, B_HEAD, B_THIGH_L, B_SHIN_L, B_THIGH_R, B_SHIN_R]:
				var dd := lp(fig, bone).distance_to(lp(ref, bone))
				print("DBG ", st, " ", bone, " ", dd, " fig ", lp(fig, bone), " ref ", lp(ref, bone), " state ", fig.state, " speed ", fig.speed)
				dmax = maxf(dmax, dd)
			results.append("%s %.3f m" % [st, dmax])
			ok_all = ok_all and dmax <= 0.12
		check("Zustandswechsel: nach 0,2 s zeigt die Figur die Pose (Gelenke <= 0,12 m von der Zielpose): " + ", ".join(results), ok_all, "")
		# Sitzen
		place(77, pos, "sit")
		for i in 20:
			rp._process(DT)
		var hip := lp(fig, B_HIPS)
		var knee := lp(fig, B_SHIN_L)
		var ankle := lp(fig, B_SHIN_L, Vector3(0, -0.40, 0))
		check("Sitzen: Knie ueber der Fusssohle, Oberschenkel waagerecht (+-0,05 m), Unterschenkel senkrecht", knee.y > 0.30 and absf(knee.y - hip.y) <= 0.05 and absf(ankle.x - knee.x) <= 0.05 and absf(ankle.z - knee.z) <= 0.05, "Knie y %.2f, Huefte y %.2f, Knoechel dx %.2f dz %.2f" % [knee.y, hip.y, ankle.x - knee.x, ankle.z - knee.z])
		# Schwimmen
		place(77, pos, "swim")
		for i in 20:
			rp._process(DT)
		var sh_mid := (lp(fig, B_UARM_L) + lp(fig, B_UARM_R)) * 0.5
		var hp := lp(fig, B_HIPS)
		var axis := sh_mid - hp
		var foot := lp(fig, B_SHIN_L, Vector3(0, -0.40, 0))
		var headp := lp(fig, B_HEAD, Vector3(0, 0.2, 0))
		var tilt := rad_to_deg(asin(clampf(absf(axis.y) / axis.length(), 0.0, 1.0)))
		check("Schwimmen: Figur liegt waagerecht (Rumpfachse %.0f Grad ueber der Waagerechten, <= 20), Kopf ueber den Fuessen" % tilt, tilt <= 20.0 and headp.y >= foot.y - 0.05, "Rumpfachse %.0f Grad, Kopf y %.2f, Fuss y %.2f" % [tilt, headp.y, foot.y])
		# Boot: Arme rudern abwechselnd
		place(77, pos, "boat")
		var la := []
		var ra := []
		for i in 60:
			rp._process(DT)
			la.append(rot_x(fig, B_UARM_L))
			ra.append(rot_x(fig, B_UARM_R))
		var corr := 0.0
		for i in la.size():
			corr += (la[i] - la[0]) * (ra[i] - ra[0])
		check("Boot: sitzend, die Arme rudern gegenlaeufig (Winkelbereich %.2f rad, Korrelation < 0)" % (la.max() - la.min()), la.max() - la.min() >= 0.5 and corr < 0.0 and lp(fig, B_HIPS).y < 0.6, "Korrelation %.2f, Huefte y %.2f" % [corr, lp(fig, B_HIPS).y])
		# Drachenflug: Haengepose
		place(77, pos, "glide")
		for i in 20:
			rp._process(DT)
		var hand := lp(fig, B_LARM_L, Vector3(0, -0.27, 0))
		check("Drachenflug: Arme ueber dem Kopf, Beine nach hinten", hand.y > fig.head_top() - 0.1 and lp(fig, B_SHIN_L, Vector3(0, -0.4, 0)).z > lp(fig, B_HIPS).z + 0.05, "Hand y %.2f, Scheitel %.2f" % [hand.y, fig.head_top()])
		# nicht vorhandene Zustaende: Figur steht einfach
		var st_ok := true
		var st_info := []
		for st in ["ride", "climb", "dance", ""]:
			place(77, pos, st)
			for i in 15:
				rp._process(DT)
			var standing: bool = absf(lp(fig, B_HIPS).y - 0.90) <= 0.02 and fig.state == "stand"
			st_ok = st_ok and standing
			st_info.append("%s:%s" % [st, "steht" if standing else "pose"])
		check("Reiten, Klettern, unbekannter Zustand (Vorversion ohne st): Figur steht einfach, kein Absturz", st_ok, ", ".join(st_info))
		# Namensschild
		place(77, pos, "walk")
		for i in 20:
			rp._process(DT)
		var tag := node.get_node("Nametag") as Label3D
		check("Namensschild 0,15 m ueber dem Scheitel", absf(tag.position.y - (fig.head_top() + 0.15)) <= 0.01, "Schild y %.3f, Scheitel %.3f" % [tag.position.y, fig.head_top()])
	else:
		check("Posen: Figur mit Skelett (Gehen, Stand, Hieb, Sitzen, Schwimmen, Boot, Drachen, Namensschild)", false, "fehlt (alter Stand: Kapsel, kein Koerper/Skelett)")
	# ======== D. Kleidung im Bild
	var im_plain := await shot()
	place(77, pos, "walk")
	var clothes_code := "wool_coat,fur_cap,wool_gloves"
	rp.set_wear(77, clothes_code)
	for i in 20:
		rp._process(DT)
	var im_worn := await shot()
	var f_nodes := cam
	var hd := cam.unproject_position(node.global_position + Vector3(0, 1.78, 0))
	var tr := cam.unproject_position(node.global_position + Vector3(0, 1.15, 0))
	var hl := cam.unproject_position(node.global_position + Vector3(-0.18, 0.82, 0))
	var hr := cam.unproject_position(node.global_position + Vector3(0.18, 0.82, 0))
	var sc := scale_m
	var r_head := Rect2i(int(hd.x - 0.2 * sc), int(hd.y - 0.1 * sc), int(0.4 * sc), int(0.2 * sc))
	var r_torso := Rect2i(int(tr.x - 0.26 * sc), int(tr.y - 0.30 * sc), int(0.52 * sc), int(0.60 * sc))
	var r_hand_l := Rect2i(int(hl.x - 0.1 * sc), int(hl.y - 0.1 * sc), int(0.2 * sc), int(0.2 * sc))
	var r_hand_r := Rect2i(int(hr.x - 0.1 * sc), int(hr.y - 0.1 * sc), int(0.2 * sc), int(0.2 * sc))
	var n_cap := count(mask(im_plain, im_worn, r_head))
	var n_coat := count(mask(im_plain, im_worn, r_torso))
	var n_glove := count(mask(im_plain, im_worn, r_hand_l)) + count(mask(im_plain, im_worn, r_hand_r))
	# Spielerfarbe am Torso: mit Mantel mindestens 1/3 der Akzentpixel ohne Mantel
	var acc_plain := 0
	var acc_worn := 0
	for y in range(r_torso.position.y, r_torso.end.y):
		for x in range(r_torso.position.x, r_torso.end.x):
			var c1 := im_plain.get_pixel(x, y)
			var c2 := im_worn.get_pixel(x, y)
			if c1.r > c1.g + 0.2 and c1.r > c1.b + 0.2:
				acc_plain += 1
			if c2.r > c2.g + 0.2 and c2.r > c2.b + 0.2:
				acc_worn += 1
	print("METRIC Kleidung: Muetze %d, Mantel %d, Handschuhe %d Pixel; Torso-Akzent %d -> %d" % [n_cap, n_coat, n_glove, acc_plain, acc_worn])
	check("Kleidung: Muetze bringt >= 400 Pixel auf Kopfhoehe", n_cap >= 400, "%d Pixel" % n_cap)
	check("Kleidung: Mantel bringt >= 600 Pixel am Rumpf", n_coat >= 600, "%d Pixel" % n_coat)
	check("Kleidung: Handschuhe bringen >= 150 Pixel an den Haenden", n_glove >= 150, "%d Pixel" % n_glove)
	check("Kleidung: Spielerfarbe am Torso bleibt (mindestens 1/3 des Torso-Akzents)", acc_worn * 3 >= acc_plain and acc_plain > 0, "%d von %d Pixeln" % [acc_worn, acc_plain])
	im_worn.save_png("res://renders/t447_mitspieler_wolle.png")
	# ======== E. Kosten
	var body_tris := 0
	var cloth_tris := 0
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		if (mi as Node).name == "Clothes":
			cloth_tris += tri_count((mi as MeshInstance3D).mesh)
		else:
			body_tris += tri_count((mi as MeshInstance3D).mesh)
	check("Kosten: Dreiecke je Figur <= 700 (Figur %d + Kleidung %d), Figur ~500-700" % [body_tris, cloth_tris], body_tris + cloth_tris <= 700 and body_tris >= 450, "%d" % (body_tris + cloth_tris))
	var meshes_of_fig := node.find_children("*", "MeshInstance3D", true, false).size()
	check("Kosten: Meshes je Figur <= 2 (ein Mesh Figur + ein Mesh Kleidung; alt: Kapsel, Kugel, Nase, Kleidung = 4)", meshes_of_fig <= 2, "%d Meshes" % meshes_of_fig)
	sun.shadow_enabled = true   # Draw Calls mit Schattenwurf zaehlen (alles, was die Figur im Bild kostet); das Namensschild (Text) zaehlt nicht zur Figur
	node.visible = false
	var ids := []
	for k in 10:
		var id := 200 + k
		rp._make(id, "M%d" % k, "#40a0cc")
		rp.set_wear(id, clothes_code)
		var pp := at + Vector3(-2.0 + 0.45 * k, 0, 2.0)
		pp.y = f.height_at(pp.x, pp.z)
		place(id, pp)
		ids.append(id)
	var dcs := {}
	for mode in ["ohne Figuren", "bekleidet", "nackt"]:
		for id in ids:
			rp.figures[id]["node"].visible = mode != "ohne Figuren"
			rp.set_wear(id, clothes_code if mode == "bekleidet" else "")
		await shot()   # blendet die Namensschilder aus
		dcs[mode] = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var per_clothed := float(dcs["bekleidet"] - dcs["ohne Figuren"]) / 10.0
	var per_bare := float(dcs["nackt"] - dcs["ohne Figuren"]) / 10.0
	print("METRIC Draw Calls je Bild: ohne Figuren %d, 10 bekleidet %d, 10 nackt %d" % [dcs["ohne Figuren"], dcs["bekleidet"], dcs["nackt"]])
	check("Kosten: 10 Mitspieler nebeneinander (Schatten eingerechnet): je Figur <= 4 Draw Calls bekleidet (%.1f), <= 2 nackt (%.1f); +%d bzw. +%d insgesamt" % [per_clothed, per_bare, dcs["bekleidet"] - dcs["ohne Figuren"], dcs["nackt"] - dcs["ohne Figuren"]], per_clothed <= 4.0 and per_bare <= 2.0, "")
	print("INFO fails %d" % fails)
	quit(1 if fails > 0 else 0)
