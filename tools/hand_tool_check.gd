extends SceneTree

## T357: Axt in der Hand. Teile (Argument):
##   masse: Klingendicke, Kopfvolumen, Bildflaeche, Flaechenversatz, Nahebene, Boden, Durchschein-Pixel (10 Ansichtswinkel x 6 Schwungphasen)
##   bild:  Formstufe 1/2, Bildzeit gegen die Axt vor T357 (40 Kopien, damit der Unterschied messbar wird), 6 Renderbilder ohne HUD
## "Teile" = die MeshInstance3D des Axtmodells; Stiel = das lange Teil, alles andere = Kopf. Masse in Metern am Bildschirm (Modell x 0,75).
## Durchschein-Pixel: Kennfarben-Bild (Stiel magenta, Kopf gruen) mit dem Stiel wie er ist und mit 1 mm schmalerem Stiel; was dann vom Stiel
## zum Kopf wird (Flecken, nicht 1-px-Kanten), lag nur auf der Kopfflaeche und flimmert durch.
## Hand und Arm gibt es im Ansichtsmodell nicht; geprueft werden Nahebene und Boden.
var fails := 0
var w: Node
var hand: HandTool
var cam: Camera3D
var axe: Node3D

const SCALE := 0.75
const PHASES := [0.0, 0.2, 0.35, 0.5, 0.65, 0.8]
const LAYER := 1 << 19
## Axt vor T357 (Stiel, Kopf, Bund): Referenz fuer Volumen und Bildzeit
const OLD_PARTS := [[Vector3(0, 0.0, 0), Vector3(0.05, 0.62, 0.05), Color(0.45, 0.30, 0.16)],
	[Vector3(0, 0.27, 0), Vector3(0.05, 0.16, 0.3), Color(0.55, 0.57, 0.60)],
	[Vector3(0, 0.2, 0.0), Vector3(0.07, 0.05, 0.09), Color(0.30, 0.30, 0.32)]]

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

func parts(node: Node3D) -> Array:
	return node.find_children("*", "MeshInstance3D", true, false)

## Huelle eines Teils im Modellraum der Axt.
func box_of(mi: MeshInstance3D) -> AABB:
	return mi.transform * mi.mesh.get_aabb()

func handle_of(node: Node3D) -> MeshInstance3D:
	for mi: MeshInstance3D in parts(node):
		if box_of(mi).size.y > 0.5:
			return mi
	return null

func head_of(node: Node3D) -> Array:
	var h := handle_of(node)
	return parts(node).filter(func(mi): return mi != h)

## Ebenen eines konvexen Teils (Normale nach aussen, Abstand), im Modellraum.
func planes_of(mi: MeshInstance3D) -> Array:
	var faces := mi.mesh.get_faces()
	var mid := box_of(mi).get_center()
	var out := {}
	for i in range(0, faces.size(), 3):
		var a := mi.transform * faces[i]
		var b := mi.transform * faces[i + 1]
		var c := mi.transform * faces[i + 2]
		var n := (b - a).cross(c - a)
		if n.length() < 1e-10:
			continue
		n = n.normalized()
		var d := n.dot(a)
		if n.dot(mid) > d:
			n = -n
			d = -d
		out[[snappedf(n.x, 0.001), snappedf(n.y, 0.001), snappedf(n.z, 0.001), snappedf(d, 0.0002)]] = Plane(n, d)
	return out.values()

## Dicke (cm am Bildschirm) eines Teils in der Mitte seiner Huelle, quer zur Klinge (x). So zaehlt bei einem Keil nicht der dickste Ruecken.
func thickness_mid(mi: MeshInstance3D) -> float:
	var c := box_of(mi).get_center()
	var lo := -1e9
	var hi := 1e9
	for pl: Plane in planes_of(mi):
		var rest: float = pl.d - pl.normal.y * c.y - pl.normal.z * c.z
		if pl.normal.x > 0.3:
			hi = minf(hi, rest / pl.normal.x)
		elif pl.normal.x < -0.3:
			lo = maxf(lo, rest / pl.normal.x)
	return (hi - lo) * SCALE * 100.0

## Volumen der Vereinigung (cm^3 am Bildschirm), Raster 2 mm im Modell.
func volume_cm3(list: Array) -> float:
	var step := 0.002
	var boxes := list.map(box_of)
	var planes := list.map(planes_of)
	var all: AABB = boxes[0]
	for b: AABB in boxes:
		all = all.merge(b)
	var n := 0
	var x := all.position.x + step * 0.5
	while x < all.end.x:
		var y := all.position.y + step * 0.5
		while y < all.end.y:
			var z := all.position.z + step * 0.5
			while z < all.end.z:
				var p := Vector3(x, y, z)
				for k in list.size():
					if not (boxes[k] as AABB).has_point(p):
						continue
					var inside := true
					for pl: Plane in planes[k]:
						if pl.normal.dot(p) > pl.d + 1e-6:
							inside = false
							break
					if inside:
						n += 1
						break
				z += step
			y += step
		x += step
	return n * pow(step * SCALE * 100.0, 3.0)

func old_axe(parent: Node3D) -> Node3D:
	var node := Node3D.new()
	node.name = "AxeAlt"
	parent.add_child(node)
	for p in OLD_PARTS:
		hand._box(node, p[0], p[1], p[2])
	return node

func pose(phase: float) -> void:
	hand._swing_t = -1.0 if phase <= 0.0 else phase * HandTool.SWING_S
	hand._pose()

# ---------------------------------------------------------------- Kennfarben

var _id_mats := {}
func id_mat(col: Color) -> ShaderMaterial:
	if not _id_mats.has(col):
		var sh := Shader.new()
		sh.code = (load("res://shaders/hand_view.gdshader") as Shader).code.replace("render_mode cull_back;", "render_mode cull_back, unshaded, fog_disabled;")
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("albedo_color", col)
		_id_mats[col] = m
	return _id_mats[col]

## Nur die Axt zeichnen (eigene Ebene): schnell und ohne Welt dahinter.
## T451: Die Haende (eigene Hautfarben-Meshes am Werkzeug und die leere Hand) gehoeren nicht zur Axt-Probe: Axtpixel werden ueber Farbklassen gezaehlt.
func strip_hands() -> void:
	for id in hand._models:
		var hn := (hand._models[id] as Node).get_node_or_null("Hand")
		if hn != null:
			hn.free()
	var eh = hand.get("_empty_hand")
	if eh != null:
		eh.visible = false
	if w.player.get("ego_body") != null:
		w.player.ego_body.visible = false   # der eigene Koerper (T447) zaehlt in den Farbklassen mit und gehoert nicht zur Axt-Probe

func id_mode(node: Node3D, on: bool, saved: Dictionary) -> void:
	var h := handle_of(node)
	for mi: MeshInstance3D in parts(node):
		if on:
			saved[mi] = [mi.material_override, mi.layers]
			mi.material_override = id_mat(Color(1, 0, 1) if mi == h else Color(0, 1, 0))
			mi.layers = LAYER
		elif saved.has(mi):
			mi.material_override = saved[mi][0]
			mi.layers = saved[mi][1]
	cam.cull_mask = LAYER if on else 0xFFFFF

## 1 = Stiel, 2 = Kopf, 0 = sonst.
func classify(img: Image) -> PackedByteArray:
	var d := img.duplicate() as Image
	d.convert(Image.FORMAT_RGB8)
	var raw := d.get_data()
	var out := PackedByteArray()
	out.resize(raw.size() / 3)
	for i in out.size():
		var r := raw[i * 3]
		var g := raw[i * 3 + 1]
		var b := raw[i * 3 + 2]
		if r > 90 and b > 90 and g * 2 < r:
			out[i] = 1
		elif g > 90 and r * 2 < g and b * 2 < g:
			out[i] = 2
	return out

func count(m: PackedByteArray, v: int) -> int:
	return m.count(v)

# ---------------------------------------------------------------- Aufbau

func setup_world() -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w._hud_layer.visible = false
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	for n in [w.creatures, w.ponies, w.wildlife]:
		if n != null:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	hand = w.hand
	cam = w.player.camera
	return true

func take_axe() -> void:
	hand.owned[&"axe"] = true
	hand.force_captured = true
	for pressed in [true, false]:   # echte Taste Q
		var ev := InputEventKey.new()
		ev.keycode = KEY_Q
		ev.physical_keycode = KEY_Q
		ev.pressed = pressed
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
	await frames(3)
	check("Q nimmt die Axt in die Hand (Spielweg)", hand.current == &"axe", str(hand.current))
	var click := InputEventMouseButton.new()   # echter Hieb
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.parse_input_event(click)
	Input.flush_buffered_events()
	var peak := 0.0
	var until := Time.get_ticks_msec() + 6000
	while Time.get_ticks_msec() < until:
		await process_frame
		peak = maxf(peak, hand.swing_angle())
		if peak > 0.0 and not hand.is_swinging():
			break
	check("Linke Maustaste schlaegt (Ausschlag > 0, kehrt zurueck)", peak > 0.0 and not hand.is_swinging(), "%.2f rad" % peak)
	hand.set_process(false)
	axe = hand._models[&"axe"]
	strip_hands()
	pose(0.0)

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	if not await setup_world():
		return
	await take_axe()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0 and args[0] == "bild":
		await picture_part()
	else:
		await measure_part()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func measure_part() -> void:
	var head := head_of(axe)
	var handle := handle_of(axe)
	# ---------------- Masse
	var front: MeshInstance3D = head[0]
	for mi: MeshInstance3D in head:
		if box_of(mi).position.z < box_of(front).position.z:
			front = mi
	var thick := thickness_mid(front)
	var thinnest := 1e9
	for mi: MeshInstance3D in head:
		thinnest = minf(thinnest, box_of(mi).size.x * SCALE * 100.0)
	var ref := old_axe(hand._pivot)
	ref.visible = false
	var thick_old := OLD_PARTS[1][1].x * SCALE * 100.0 as float
	var vol := volume_cm3(head)
	var vol_old := volume_cm3(head_of(ref))
	print("METRIC Klingendicke %.2f cm (alt %.2f), duennstes Kopfteil %.2f cm; Kopfvolumen %.0f cm3 (alt %.0f, %+.0f %%); %d Teile" % [thick, thick_old, thinnest, vol, vol_old, (vol / vol_old - 1.0) * 100.0, parts(axe).size()])
	check("Klingendicke >= 2,2 cm und +25 % gegen vorher", thick >= 2.2 and thick >= thick_old * 1.249 and thinnest >= 2.2, "%.2f cm (%+.0f %%)" % [thick, (thick / thick_old - 1.0) * 100.0])
	check("Kopfvolumen +20 bis +40 %", vol >= vol_old * 1.20 and vol <= vol_old * 1.40, "%+.0f %%" % ((vol / vol_old - 1.0) * 100.0))
	if hand.has_method("apply_form_style"):   # auch die beiden anderen Formstufen (am alten Stand gibt es keine)
		var before: int = FormStyle.of(FormStyle.CREATURES)
		var per := []
		var ok := true
		for lv in [0, 1, 2]:
			FormStyle.put(FormStyle.CREATURES, lv)
			hand.apply_form_style()
			var gain := volume_cm3(head_of(axe)) / vol_old - 1.0
			per.append("Stufe %d %+.0f %%" % [lv, gain * 100.0])
			ok = ok and gain >= 0.20 and gain <= 0.40
		FormStyle.put(FormStyle.CREATURES, before)
		hand.apply_form_style()
		check("Kopfvolumen +20 bis +40 % in jeder Formstufe", ok, ", ".join(per))
	# ---------------- Versatz: gleich gerichtete Huellflaechen ueberlappender Teile >= 2 mm auseinander
	var all := parts(axe)
	var close := []
	var smallest := 1e9
	for i in all.size():
		for j in range(i + 1, all.size()):
			var a := box_of(all[i])
			var b := box_of(all[j])
			if not a.grow(0.001).intersects(b):
				continue
			for ax in 3:
				for side in [[a.position[ax], b.position[ax]], [a.end[ax], b.end[ax]]]:
					var d: float = absf(side[0] - side[1]) * SCALE * 1000.0
					smallest = minf(smallest, d)
					if d < 2.0 - 1e-3:
						close.append("%d/%d Achse %s %.1f mm" % [i, j, "xyz"[ax], d])
	check("Teile mindestens 2 mm versetzt (kein Z-Fighting)", close.is_empty(), "kleinster Versatz %.1f mm; %s" % [smallest, str(close.slice(0, 4))])
	# ---------------- Nahebene: alle Punkte vor der Kamera, ueber den ganzen Hieb
	var nearest := 1e9
	var verts := []
	for mi: MeshInstance3D in all:
		for v in mi.mesh.get_faces():
			verts.append([mi, v])
	for k in 41:
		pose(float(k) / 40.0)
		for e in verts:
			var p: Vector3 = cam.global_transform.affine_inverse() * ((e[0] as MeshInstance3D).global_transform * (e[1] as Vector3))
			nearest = minf(nearest, -p.z)
	pose(0.0)
	check("Nichts schneidet die Nahebene (naechster Punkt > 3 x near)", nearest > cam.near * 3.0, "%.3f m, near %.3f" % [nearest, cam.near])
	# ---------------- Durchscheinen, 10 Ansichtswinkel x 6 Phasen
	var saved := {}
	id_mode(axe, true, saved)
	await frames(3)
	var total := 0
	var worst := 0
	var worst_at := ""
	var images := 0
	var W := 0
	for a in 10:
		for ph: float in PHASES:
			axe.rotation.y = 0.0
			pose(ph)   # setzt ggf. die Drehung des Spiels; der Pruefwinkel kommt obendrauf
			axe.rotation.y += a * TAU / 10.0
			var ma := classify(await shot())
			handle.scale = Vector3((0.05 - 0.002 / SCALE) / 0.05, 1.0, (0.05 - 0.002 / SCALE) / 0.05)
			var mb := classify(await shot())
			handle.scale = Vector3.ONE
			W = root.get_viewport().get_texture().get_width()
			var n := 0
			for i in range(W, ma.size() - W):
				if ma[i] == 1 and mb[i] == 2 and ma[i - 1] == 1 and mb[i - 1] == 2 and ma[i + 1] == 1 and mb[i + 1] == 2 and ma[i - W] == 1 and mb[i - W] == 2 and ma[i + W] == 1 and mb[i + W] == 2:
					n += 1
			images += 1
			total += n
			if n > worst:
				worst = n
				worst_at = "Winkel %d Grad, Phase %.2f" % [a * 36, ph]
			if images % 15 == 0:
				print("INFO %d Bilder, %d Durchschein-Pixel (t = %d s)" % [images, total, Time.get_ticks_msec() / 1000])
	axe.rotation.y = 0.0
	pose(0.0)
	print("METRIC Durchschein-Pixel in %d Bildern: %d, schlimmstes Bild %d (%s)" % [images, total, worst, worst_at])
	check("Durchscheinen: 0 Pixel in 60 Bildern", images == 60 and total == 0, str(total))
	# ---------------- Bildflaeche in der Spielhaltung ueber den Hieb; Boden
	# Dennis will den Kopf massiver SEHEN: Kopfpixel in Ruhe gegen die Axt vor T357 (gleiche Haltung, ohne Hieb)
	pose(0.0)
	var now_px := count(classify(await shot()), 2)
	id_mode(axe, false, saved)   # zurueck auf Ebene 1 = fuer die Kamera unsichtbar (visible reicht nicht: die Welt zeigt die Axt je Bild neu)
	ref.visible = true
	var ref_saved := {}
	id_mode(ref, true, ref_saved)
	await frames(2)
	var ref_px := count(classify(await shot()), 2)
	id_mode(ref, false, ref_saved)
	ref.visible = false
	id_mode(axe, true, saved)
	await frames(2)
	check("Kopf in Ruhe sichtbar groesser als vorher (>= +10 % Bildflaeche)", ref_px > 1000 and now_px >= ref_px * 1.10, "%d px, vorher %d (%+.0f %%)" % [now_px, ref_px, (float(now_px) / maxi(ref_px, 1) - 1.0) * 100.0])
	var share := 0.0
	var head_px := 0
	for ph: float in PHASES:
		pose(ph)
		var m := classify(await shot())
		share = maxf(share, float(count(m, 1) + count(m, 2)) / m.size())
		head_px = maxi(head_px, count(m, 2))
	pose(0.0)
	check("Bildflaeche der Axt <= 12 % (ganzer Hieb)", share > 0.005 and share <= 0.12, "%.1f %% (Kopf bis %d px)" % [share * 100.0, head_px])
	cam.cull_mask = 0xFFFFF
	for mi: MeshInstance3D in all:
		mi.layers = 1
	var px := []
	for pitch in [0.0, -1.5]:   # zum Boden schauen: die Axt darf nicht im Gelaende verschwinden
		w.player.pitch = pitch
		cam.rotation.x = pitch
		await frames(6)
		var m := classify(await shot())
		px.append(count(m, 1) + count(m, 2))
	w.player.pitch = 0.0
	cam.rotation.x = 0.0
	check("Boden schneidet die Axt nicht (Blick nach unten gleich viele Axtpixel, +-1 %)", px[0] > 1000 and absf(px[1] - px[0]) <= 0.01 * px[0], str(px))
	id_mode(axe, false, saved)

## Anteil der Axtpixel, die sich zwischen zwei Bildern sichtbar unterscheiden.
func changed_share(a: Image, b: Image, mask: PackedByteArray) -> float:
	var W := a.get_width()
	var n := 0
	var d := 0
	for i in mask.size():
		if mask[i] == 0:
			continue
		n += 1
		var ca := a.get_pixel(i % W, i / W)
		var cb := b.get_pixel(i % W, i / W)
		if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
			d += 1
	return float(d) / maxf(n, 1)

func mask_now() -> PackedByteArray:
	var saved := {}
	id_mode(axe, true, saved)
	await frames(2)
	var m := classify(await shot())
	id_mode(axe, false, saved)
	await frames(2)
	return m

func picture_part() -> void:
	var out := OS.get_environment("T357_BILDER")
	if out == "":
		out = ProjectSettings.globalize_path("res://renders")
	DirAccess.make_dir_recursive_absolute(out)
	var before: int = FormStyle.of(FormStyle.CREATURES)
	var imgs := {}
	var masks := {}
	for lv in [1, 2]:
		w.set_form_kind(FormStyle.CREATURES, lv)   # Weg des F1-Menues
		await frames(4)
		axe = hand._models[&"axe"]
		strip_hands()
		pose(0.0)
		check("Stufe %d: Axt bleibt in der Hand" % lv, hand.current == &"axe" and axe.visible, str(hand.current))
		imgs[lv] = await shot()
		if lv == 1:   # Leerprobe: dieselbe Stufe zweimal darf fast nichts aendern, sonst misst der Vergleich nur Rauschen
			var noise := changed_share(imgs[1], await shot(), await mask_now())
			check("Leerprobe: gleiche Stufe zweimal <= 1 % der Axtpixel anders", noise <= 0.01, "%.2f %%" % (noise * 100.0))
		masks[lv] = await mask_now()
	var both: PackedByteArray = masks[1].duplicate()
	for i in both.size():
		both[i] = 1 if masks[1][i] != 0 or masks[2][i] != 0 else 0
	var d := changed_share(imgs[1], imgs[2], both)
	check("Formstufe wirkt: Stufe 1 gegen 2 >= 5 % der Axtpixel anders", d >= 0.05, "%.1f %%" % (d * 100.0))
	w.set_form_kind(FormStyle.CREATURES, before)
	await frames(4)
	axe = hand._models[&"axe"]
	strip_hands()
	pose(0.0)
	# ---------------- Bildzeit: 40 Kopien vorher/nachher abwechselnd
	var copies := {"neu": [], "alt": []}
	for k in 40:
		var n := axe.duplicate() as Node3D
		hand._pivot.add_child(n)
		copies["neu"].append(n)
		copies["alt"].append(old_axe(hand._pivot))
	var times := {"neu": PackedFloat32Array(), "alt": PackedFloat32Array()}
	axe.visible = false
	for round_i in 8:
		for which in (["neu", "alt"] if round_i % 2 == 0 else ["alt", "neu"]):
			for key in copies:
				for n: Node3D in copies[key]:
					n.visible = key == which
			var last := Time.get_ticks_usec()
			for i in 12:
				await process_frame
				var now := Time.get_ticks_usec()
				if i >= 3:
					times[which].append((now - last) / 1000.0)
				last = now
	for key in copies:
		for n: Node3D in copies[key]:
			n.free()
	axe.visible = true
	var med := {}
	for key in times:
		var t: PackedFloat32Array = times[key]
		t.sort()
		med[key] = t[t.size() / 2]
	var ratio: float = 1.0 + (med["neu"] - med["alt"]) / 40.0 / med["alt"]
	print("METRIC Bildzeit mit 40 Kopien: neu %.0f ms, alt %.0f ms; je einer Axt Verhaeltnis %.4f (roh 40 Kopien %.3f)" % [med["neu"], med["alt"], ratio, med["neu"] / med["alt"]])
	check("Bildzeit je Axt <= +2 %", ratio <= 1.02, "%.4f" % ratio)
	# ---------------- Bilder: 6 Kamerawinkel, ohne HUD
	var k := 0
	for view in [[0.0, 0.0], [1.6, -0.15], [3.14, -0.15], [4.7, -0.15], [0.0, -1.0], [0.0, 0.6]]:
		w.player.yaw = view[0]
		w.player.rotation.y = view[0]
		w.player.pitch = view[1]
		cam.rotation.x = view[1]
		await frames(8)
		pose(0.0 if k < 5 else 0.35)
		(await shot()).save_png(out.path_join("t357_%d.png" % (k + 1)))
		k += 1
	print("INFO 6 Bilder in ", out)
