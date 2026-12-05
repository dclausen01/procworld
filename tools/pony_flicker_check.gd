extends SceneTree

## T167: Pony flackert beim Reiten. Misst erst, dann prueft es den Fix.
## (1) Geometrie aus den echten Netzen (Ponies._body_mesh/_head_mesh, Kopf am HEAD_PIVOT, Kopf oben und beim Grasen): Ueberlappung Hals/Rumpf in z,
##     Flaechenpaare (parallel, gleiche Achse, ueberdeckend) mit Abstand < 2 mm.
## (2) Flackerprobe: 20 Bilder aus der Reitkamera bei stillstehender Kamera; Pony-Pixel (Bild gegen Bild ohne Pony), Anteil, der zwischen zwei Bildern die
##     Farbe um mehr als 10 % aendert.
## (3) Ritt: je gezeichnetem Bild Abstand des gezeichneten Ponys (Instanz-Transform) zur Reiterposition (xz) und Blickabweichung - lokal und mit Hub
##     (`--hub` in den Argumenten). Ein Pony, das zwischen Reiter- und Hub-Stellung hin und her springt, flackert.
## Ausgabe als METRIC; mit FLICKER_STRICT=1 Abnahme-Pruefungen (nach dem Fix). Render 119 (vier Bilder aus der Reitkamera).
var fails := 0
var strict := OS.get_environment("FLICKER_STRICT") == "1"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func wait_until(cond: Callable, timeout_s := 8.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

## Quader eines Netzes aus Ruins._add_box: je 24 Ecken ein Quader -> [min, max] in lokalen Koordinaten.
static func boxes_of(m: ArrayMesh, xf: Transform3D) -> Array:
	var v: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	var out := []
	for b in range(0, v.size(), 24):
		var pts := []
		for k in 24:
			pts.append(xf * v[b + k])
		out.append(pts)
	return out

## Flaechen (Vierecke) aller Quader in Weltlage: [normale, mittelpunkt, ecken]
static func faces_of(boxes: Array, tag: String) -> Array:
	var out := []
	for bi in boxes.size():
		var pts: Array = boxes[bi]
		for f in 6:
			var q := [pts[f * 4], pts[f * 4 + 1], pts[f * 4 + 2], pts[f * 4 + 3]]
			var n: Vector3 = ((q[1] as Vector3) - (q[0] as Vector3)).cross((q[2] as Vector3) - (q[0] as Vector3)).normalized()
			var c: Vector3 = ((q[0] as Vector3) + (q[1] as Vector3) + (q[2] as Vector3) + (q[3] as Vector3)) * 0.25
			out.append({"n": n, "c": c, "q": q, "id": "%s%d.%d" % [tag, bi, f]})
	return out

## Paare paralleler Flaechen (|n·n'| > 0,999) mit Ebenenabstand < 2 mm, die sich in der Ebene ueberdecken (Projektion der Ecken ueberlappt).
static func close_pairs(faces: Array) -> Array:
	var out := []
	for i in faces.size():
		for j in range(i + 1, faces.size()):
			var a: Dictionary = faces[i]
			var b: Dictionary = faces[j]
			if a["id"].get_slice(".", 0) == b["id"].get_slice(".", 0):
				continue   # derselbe Quader
			if absf((a["n"] as Vector3).dot(b["n"])) < 0.999:
				continue
			var dist := absf((a["n"] as Vector3).dot((b["c"] as Vector3) - (a["c"] as Vector3)))
			if dist >= 0.002:
				continue
			# Ueberdeckung in der Ebene: Achsen der Flaeche a
			var u: Vector3 = ((a["q"][1] as Vector3) - (a["q"][0] as Vector3)).normalized()
			var w: Vector3 = (a["n"] as Vector3).cross(u)
			var ra := _range(a["q"], u, w)
			var rb := _range(b["q"], u, w)
			var ov_u: float = minf(ra[1], rb[1]) - maxf(ra[0], rb[0])
			var ov_w: float = minf(ra[3], rb[3]) - maxf(ra[2], rb[2])
			if ov_u > 0.001 and ov_w > 0.001:
				out.append("%s~%s %.4f m (%.2f x %.2f m)" % [a["id"], b["id"], dist, ov_u, ov_w])
	return out

static func _range(q: Array, u: Vector3, w: Vector3) -> Array:
	var r := [1e9, -1e9, 1e9, -1e9]
	for p: Vector3 in q:
		r[0] = minf(r[0], p.dot(u))
		r[1] = maxf(r[1], p.dot(u))
		r[2] = minf(r[2], p.dot(w))
		r[3] = maxf(r[3], p.dot(w))
	return r

func geometry() -> void:
	# T255: Kaesten sind gerundet (Ruins._add_rbox), ihre Huelle ist aber der alte Quader. Die Huellen-Messung (24 Ecken je Quader) laeuft auf den Quadern.
	var was := Ruins.round_boxes
	Ruins.round_boxes = false
	var bm := Ponies._body_mesh()
	var hm := Ponies._head_mesh()
	Ruins.round_boxes = was
	var body := boxes_of(bm, Transform3D.IDENTITY)
	var rump: Array = body[0]
	var rz := [1e9, -1e9]
	for p: Vector3 in rump:
		rz[0] = minf(rz[0], p.z)
		rz[1] = maxf(rz[1], p.z)
	for pitch_k in [0.0, 1.0]:
		var pitch: float = float(pitch_k) * 0.95
		var hx := Transform3D(Basis.IDENTITY, Ponies.HEAD_PIVOT) * Transform3D(Basis(Vector3.RIGHT, -pitch), Vector3.ZERO)
		var head := boxes_of(hm, hx)
		var neck: Array = head[0]
		var nz := [1e9, -1e9]
		var ny := [1e9, -1e9]
		for p: Vector3 in neck:
			nz[0] = minf(nz[0], p.z)
			nz[1] = maxf(nz[1], p.z)
			ny[0] = minf(ny[0], p.y)
			ny[1] = maxf(ny[1], p.y)
		var overlap: float = nz[1] - rz[0]   # Hals-Hinterkante hinter der Rumpf-Vorderkante (positiv = steckt drin)
		var pairs := close_pairs(faces_of(body, "R") + faces_of(head, "K"))
		print("METRIC geometrie %s: Rumpf z %.3f..%.3f, Hals z %.3f..%.3f (y %.2f..%.2f), Ueberlappung Hals/Rumpf %+.3f m, Flaechenpaare < 2 mm: %d %s" % [
			"Kopf oben" if pitch_k == 0.0 else "grasend", rz[0], rz[1], nz[0], nz[1], ny[0], ny[1], overlap, pairs.size(), str(pairs)])
		if strict:
			check("T167 Hals ueberlappt den Rumpf um mindestens 0,05 m (%s)" % ("Kopf oben" if pitch_k == 0.0 else "grasend"), overlap >= 0.05, "%+.3f m" % overlap)
			check("T167 keine Flaechenpaare mit Abstand < 2 mm (%s)" % ("Kopf oben" if pitch_k == 0.0 else "grasend"), pairs.is_empty(), str(pairs))

func new_world(args: PackedStringArray) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = args
	root.add_child(w)
	await ToolGuard.await_world(self, w)
	# T167-Nachtrag: lokal steht die Uhr (ruhiges Bild). Mit Hub NICHT: der Hub laesst die Spielzeit weiterlaufen und stellt die angehaltene lokale Uhr alle
	# ~1,5 s um 0,01 h nach - Sonne und Schatten sprangen dann und erzeugten 100 % der Wechsel auf dem gerittenen Pony. Im Spiel laeuft die Uhr im Hub-Tempo mit.
	w.time_of_day.hours_per_second = 24.0 / TimeOfDay.DAY_SECONDS if args.has("--hub") else 0.0
	w.time_of_day.hour = 15.0
	return w

## Pony-Pixel und Flackern: 20 Bilder bei stillstehender Kamera. Alles, was sich von selbst bewegt (Gras im Wind, Wasser, grasende Herde,
## Wildtiere, Tageszeit), steht still - sonst zaehlen Grashalme vor dem Pony als "Flackern".
## T167-Nachtrag: Zuordnung der Wechsel. Maske "geritten" = Pixel, die nur das gerittene Pony zeigt (Bild mit nur diesem Pony gegen Bild ohne Ponys);
## Maske "alle" = alle Ponys. Wechsel werden getrennt gezaehlt (auf dem gerittenen Pony / auf den anderen). Gibt [Anteil gerittenes Pony, Anteil alle, Details].
func still_probe(w: Node, label: String, ridden: int) -> Array:
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.ponies.set_process(false)
	w.wildlife.set_process(false)
	w.creatures.set_process(false)
	await frames(6)
	w.ponies.set_shown(false)
	await frames(4)
	var bg: Image = root.get_viewport().get_texture().get_image()
	w.ponies.set_shown(true)
	Ponies.test_only = ridden
	w.ponies._sync()
	await frames(4)
	var only: Image = root.get_viewport().get_texture().get_image()
	Ponies.test_only = -1
	w.ponies._sync()
	await frames(4)
	var imgs := []
	var hours := []
	for k in 20:
		await frames(1)
		imgs.append(root.get_viewport().get_texture().get_image())
		hours.append(w.time_of_day.total_hours())
	var mask_r := []
	var mask_o := []
	var ref: Image = imgs[0]
	for y in range(0, ref.get_height(), 2):
		for x in range(0, ref.get_width(), 2):
			var q := bg.get_pixel(x, y)
			var o := only.get_pixel(x, y)
			var p := ref.get_pixel(x, y)
			if absf(o.r - q.r) + absf(o.g - q.g) + absf(o.b - q.b) > 0.15:
				mask_r.append(Vector2i(x, y))
			elif absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				mask_o.append(Vector2i(x, y))
	var ch_r := 0
	var ch_o := 0
	var ch_r_jump := 0   # Wechsel auf dem gerittenen Pony in Bildpaaren, zwischen denen die Uhr sprang (Hub-Zeitabgleich)
	var jumps := 0
	for k in range(1, imgs.size()):
		var a: Image = imgs[k - 1]
		var b: Image = imgs[k]
		var jumped: bool = absf(float(hours[k]) - float(hours[k - 1])) > 0.008   # Nachstellen durch den Hub (0,01 h); gleichmaessiges Laufen ist ~0,004 h je Bild
		jumps += 1 if jumped else 0
		var before_r := ch_r
		for m in mask_r:
			var pa := a.get_pixelv(m)
			var pb := b.get_pixelv(m)
			if maxf(absf(pa.r - pb.r), maxf(absf(pa.g - pb.g), absf(pa.b - pb.b))) > 0.1:
				ch_r += 1
		if jumped:
			ch_r_jump += ch_r - before_r
		for m in mask_o:
			var pa2 := a.get_pixelv(m)
			var pb2 := b.get_pixelv(m)
			if maxf(absf(pa2.r - pb2.r), maxf(absf(pa2.g - pb2.g), absf(pa2.b - pb2.b))) > 0.1:
				ch_o += 1
	w.ponies.set_process(true)
	w.wildlife.set_process(true)
	w.creatures.set_process(true)
	var fr := float(ch_r) / maxf(float(mask_r.size() * 19), 1.0)
	var fa := float(ch_r + ch_o) / maxf(float((mask_r.size() + mask_o.size()) * 19), 1.0)
	var near := 0
	for i in w.ponies.list.size():
		if i != ridden and (w.ponies.list[i]["pos"] as Vector3).distance_to(w.player.global_position) < 25.0:
			near += 1
	print("METRIC uhr %s: %d von 19 Bildpaaren mit Uhrsprung > 0,008 h (%.4f -> %.4f h), davon Wechsel auf dem gerittenen Pony %d von %d" % [label, jumps, float(hours[0]), float(hours[-1]), ch_r_jump, ch_r])
	print("METRIC flackerprobe %s: gerittenes Pony %d Pixel, %d Wechsel = %.3f %%; andere Ponys %d Pixel (%d in 25 m), %d Wechsel; alle zusammen %.3f %% (19 Bildpaare, jedes 2. Pixel)" % [label, mask_r.size(), ch_r, fr * 100.0, mask_o.size(), near, ch_o, fa * 100.0])
	return [fr, fa]

## Ritt (35 Bilder, die ersten 5 zaehlen nicht): je gezeichnetem Bild gezeichnete Ponystellung gegen Reiter. [groesste Abweichung m, Anteil Bilder > 5 cm, groesste Blickabweichung rad]
func ride_probe(w: Node, i: int, secs: float, label: String) -> Array:
	var pl: PlayerController = w.player
	pl.set_physics_process(false)
	var worst := 0.0
	var bad := 0
	var n := 0
	var worst_yaw := 0.0
	var t0 := Time.get_ticks_msec()
	var last := t0
	var k := 0
	while k < int(secs):   # secs = Zahl der Bilder (die ersten 5 zaehlen nicht: Anfahren)
		k += 1
		await process_frame
		var now := Time.get_ticks_msec()
		pl.step(minf(float(now - last) / 1000.0, 0.05), Vector2(0, 1), false, false)
		last = now
		await RenderingServer.frame_post_draw
		var xf: Transform3D = w.ponies._body.multimesh.get_instance_transform(i)
		var d := Vector2(xf.origin.x - pl.global_position.x, xf.origin.z - pl.global_position.z).length()
		var fwd := -xf.basis.z
		var want := Vector2(-sin(pl.ride_heading), -cos(pl.ride_heading))
		var dy := absf(Vector2(fwd.x, fwd.z).normalized().angle_to(want))
		if k > 5:
			worst = maxf(worst, d)
			worst_yaw = maxf(worst_yaw, dy)
			bad += 1 if d > 0.05 else 0
			n += 1
	print("METRIC ritt %s: %d Bilder, gezeichnetes Pony bis %.3f m neben dem Reiter, %d Bilder > 5 cm (%.1f %%), Blick bis %.3f rad daneben" % [label, n, worst, bad, 100.0 * bad / maxf(n, 1.0), worst_yaw])
	return [worst, float(bad) / maxf(n, 1.0), worst_yaw]

func _initialize() -> void:
	ToolGuard.watch(self, 880.0)
	await process_frame
	geometry()
	var args := OS.get_cmdline_user_args()
	var hub := args.has("--hub")
	Ponies.test_start_trust = 1.0
	var w: Node = await new_world(args if hub else PackedStringArray(["--seed", "1337"]))
	if hub:
		await wait_until(func(): return w.ponies.hub_mode, 10.0)
	var pi := 0
	var pp: Vector3 = w.ponies.list[pi]["pos"]
	w.player.place_at(pp.x + 1.5, pp.z)
	await frames(10)
	if hub:
		w.inventory.items = {&"fiber": 8}
		var tries := 0
		while int(w.ponies.list[pi]["feeds"]) < 5 and tries < 12:   # bis der Hub 5 Gaben bestaetigt hat (Abklingzeit, 10-Hz-Stellung)
			tries += 1
			var before := int(w.ponies.list[pi]["feeds"])
			w.player.place_at(w.ponies.list[pi]["pos"].x + 1.5, w.ponies.list[pi]["pos"].z)
			await frames(20)
			w.pony_interact.feed(pi)
			await wait_until(func(): return int(w.ponies.list[pi]["feeds"]) > before, 4.0)
		for attempt in 3:   # pmount -> pride (mit 10-Hz-Stellung: notfalls nachfassen)
			w.player.place_at(w.ponies.list[pi]["pos"].x + 1.5, w.ponies.list[pi]["pos"].z)
			await frames(20)
			w._ride_request(pi)
			if await wait_until(func(): return w.player.riding_pony == pi, 5.0):
				break
		print("METRIC hub-weg: nach %d Gaben ueber pfeed reitbar %s (zahm %s)" % [int(w.ponies.list[pi]["feeds"]), str(w.ponies.list[pi].get("rideable", false)), str(w.ponies.list[pi].get("tame", false))])
		check("T169-Nachtrag Hub-Weg: fuenf Gaben ueber pfeed setzen reitbar", bool(w.ponies.list[pi].get("rideable", false)), "")
	else:
		# T169-Nachtrag: wie im Spiel fuettern (PonyInteract.feed -> Ponies.feed_local, mit Flachs-Abzug), nicht das Feld schreiben
		w.inventory.items = {&"fiber": 5}
		for k in 4:
			w.pony_interact.feed(pi)
		w._ride_request(pi)
		var refused4: bool = w.player.riding_pony < 0
		var msg4: String = w.ui._flash
		print("METRIC lokal: 4 Gaben -> Flachs %d, Zaehler %d, reitbar %s, Aufsteigen abgelehnt %s ('%s')" % [w.inventory.count(&"fiber"), int(w.ponies.list[pi]["feeds"]), str(w.ponies.list[pi].get("rideable", false)), str(refused4), msg4])
		check("T169-Nachtrag Gegenprobe: vier Gaben -> Aufsteigen abgelehnt (noch nie fuenf Gaben, nicht reitbar)", refused4 and not bool(w.ponies.list[pi].get("rideable", false)) and "traut dir noch nicht genug (4/5" in msg4, msg4)
		w.pony_interact.feed(pi)
		print("METRIC lokal: 5 Gaben -> Flachs %d, Zaehler %d, reitbar %s" % [w.inventory.count(&"fiber"), int(w.ponies.list[pi]["feeds"]), str(w.ponies.list[pi].get("rideable", false))])
		check("T169-Nachtrag fuenf Gaben ueber feed_local: reitbar, Flachs 5 -> 0", bool(w.ponies.list[pi].get("rideable", false)) and w.inventory.count(&"fiber") == 0, "")
		w._ride_request(pi)
	check("im Sattel (%s)" % ("Hub" if hub else "lokal"), w.player.riding_pony == pi, "Gaben %d, Zutraulichkeit %.2f, Reiter %s, Meldung '%s'" % [int(w.ponies.list[pi]["feeds"]), float(w.ponies.list[pi]["trust"]), str(w.ponies.list[pi].get("rider", "-")), w.ui._flash])
	if w.player.riding_pony != pi:
		print("ZUSAMMENFASSUNG ", fails, " Fehler")
		quit(1)
		return
	var label := "hub" if hub else "lokal"
	# Kamera still: Pony steht
	w.player.yaw = 0.3
	w.player.ride_heading = 0.3
	w.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
	await frames(30)
	var sp1: Array = await still_probe(w, label + " (stehend)", pi)
	var still: float = sp1[1]   # vorerst: alle Ponys (wie bisher)
	var shots := [root.get_viewport().get_texture().get_image()]
	var r := await ride_probe(w, pi, 35.0, label)
	shots.append(root.get_viewport().get_texture().get_image())
	# nach dem Ritt: stehen bleiben, noch einmal still
	for k in 30:
		w.player.step(1.0 / 60.0, Vector2.ZERO, false, false)
		await process_frame
	await frames(20)
	var sp2: Array = await still_probe(w, label + " (nach dem Ritt stehend)", pi)
	var still2: float = sp2[1]
	shots.append(root.get_viewport().get_texture().get_image())
	w.player.pitch = -0.45
	w.player.camera.rotation.x = w.player.pitch
	await frames(6)
	shots.append(root.get_viewport().get_texture().get_image())
	var cam_y: float = w.player.camera.global_position.y - w.player.global_position.y
	print("METRIC reitkamera %.2f m ueber dem Boden" % cam_y)
	if strict:
		check("T167 Flackerprobe %s stehend: < 0,2 %% der Pony-Pixel wechseln" % label, still < 0.002 and still2 < 0.002, "%.3f %% / %.3f %%" % [still * 100.0, still2 * 100.0])
		check("T167 Ritt %s: gezeichnetes Pony bleibt unter dem Reiter (< 5 cm in jedem Bild, Blick < 0,05 rad)" % label, r[0] < 0.05 and r[2] < 0.05, "%.3f m, %.3f rad" % [r[0], r[2]])
		check("Reitkamera 2,0 m (unveraendert)", absf(cam_y - 2.0) < 0.05, "%.2f m" % cam_y)
	if not hub:
		var out := Image.create(1280, 720, false, Image.FORMAT_RGB8)
		for k in 4:
			var im: Image = (shots[k] as Image).duplicate()
			im.convert(Image.FORMAT_RGB8)
			im.resize(640, 360, Image.INTERPOLATE_BILINEAR)
			out.blit_rect(im, Rect2i(0, 0, 640, 360), Vector2i((k % 2) * 640, (k / 2) * 360))
		out.save_png(ProjectSettings.globalize_path("res://renders/119_pony_reitperspektive.png"))
		print("INFO Render renders/119_pony_reitperspektive.png (stehend, im Ritt, nach dem Ritt, Blick nach unten)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
