extends SceneTree
## T451: Ego-Koerper am Hang (Fuesse folgen der Bodennormale) und Haende in der Ego-Sicht (leer, Werkzeuge, Bogen, Schwimmen).
## Echter Weg: Welt-Szene, Player.step, Mausklicks ueber Input.parse_input_event (hand.force_captured), Bilder aus dem gerenderten Frame (Pixel mit/ohne Hand).
## Laeuft auch am alten Stand (Gegenprobe): fehlende Knoten zaehlen als 0 Pixel/FAIL. Fenstergroesse kommt vom Aufrufer (xvfb --resolution).
var fails := 0
const REACH_MAX := 92.0   ## Faustradius + Fingerhoehe ueber dem Griff im 720p-Bild; die offene Hand (Finger 10 cm) reicht weiter
const TIP_SPAN_T463 := 87.0   ## gemessen mit dieser Pruefung am Stand vor T465, 1280x720
var w
var win := Vector2i(1280, 720)
var k_area := 1.0   ## Flaechenfaktor der Pixelschwellen gegen 1280x720

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func click(btn: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = down
	ev.position = Vector2(win) * 0.5
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func shot() -> Image:
	await frames(2)
	return root.get_texture().get_image()

## Pixel, die verschwinden, wenn `n` unsichtbar wird (Bild mit/ohne), und die Pixel im Fadenkreuzbereich (Mitte +- 4 px)
func px_of(n: Node3D) -> Dictionary:
	if n == null:
		return {"px": 0, "cross": 0, "rect": Rect2i()}
	var a := await shot()
	var was := n.visible
	n.visible = false
	var b := await shot()
	n.visible = was
	var cnt := 0
	var cross := 0
	var x0 := win.x
	var y0 := win.y
	var x1 := 0
	var y1 := 0
	var c := win / 2
	var mask := PackedByteArray()   # T463: 1 = Pixel gehoert zu `n`
	mask.resize(win.x * win.y)
	var sum := Vector3.ZERO
	var edge := 0                   # T463: Pixel an der rechten oder unteren Bildkante (12 px breit)
	for y in win.y:
		for x in win.x:
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				cnt += 1
				mask[y * win.x + x] = 1
				sum += Vector3(p.r, p.g, p.b)
				if x >= win.x - 12 or y >= win.y - 12:
					edge += 1
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
				if absi(x - c.x) <= 4 and absi(y - c.y) <= 4:
					cross += 1
	return {"px": cnt, "cross": cross, "rect": Rect2i(x0, y0, maxi(x1 - x0 + 1, 0), maxi(y1 - y0 + 1, 0)), "edge": edge, "mask": mask, "col": sum / maxf(cnt, 1.0)}

## T463: groesste Zahl getrennter Stuecke (>= 2 px breit) in einer Pixelzeile der oberen Haelfte = sichtbare Fingerspitzen.
func finger_runs(m: Dictionary) -> int:
	var mask: PackedByteArray = m.get("mask", PackedByteArray())
	var r: Rect2i = m["rect"]
	var best := 0
	for y in range(r.position.y, r.position.y + r.size.y / 2):
		var runs := 0
		var run := 0
		for x in range(r.position.x, r.end.x + 1):
			if x < r.end.x and mask[y * win.x + x] == 1:
				run += 1
			else:
				if run >= 2:
					runs += 1
				run = 0
		best = maxi(best, runs)
	return best

## T463: kommt ein Pixel von `a` einem Pixel von `b` naeher als r? (statt umschliessender Rechtecke: die schraegen Unterarme ueberschneiden deren Flaechen)
func touches(a: Dictionary, b: Dictionary, r: int) -> bool:
	var ma: PackedByteArray = a.get("mask", PackedByteArray())
	var mb: PackedByteArray = b.get("mask", PackedByteArray())
	if ma.is_empty() or mb.is_empty():
		return true
	var zone: Rect2i = (b["rect"] as Rect2i).grow(r).intersection(a["rect"])
	for y in range(zone.position.y, zone.end.y):
		for x in range(zone.position.x, zone.end.x):
			if ma[y * win.x + x] == 0:
				continue
			for dy in range(maxi(y - r, 0), mini(y + r + 1, win.y)):
				for dx in range(maxi(x - r, 0), mini(x + r + 1, win.x)):
					if mb[dy * win.x + dx] == 1:
						return true
	return false

## T465: Spanne der Fingerspitzen = Breite der Hand in den obersten 24 Zeilen (bei 720p; dort sind nur Finger, der Daumen liegt tiefer).
func tip_span(m: Dictionary) -> int:
	var mask: PackedByteArray = m.get("mask", PackedByteArray())
	var r: Rect2i = m["rect"]
	var x0 := win.x
	var x1 := -1
	for y in range(r.position.y, mini(r.position.y + int(24.0 * sqrt(k_area)), r.end.y)):
		for x in range(r.position.x, r.end.x):
			if mask[y * win.x + x] == 1:
				x0 = mini(x0, x)
				x1 = maxi(x1, x)
	return maxi(x1 - x0 + 1, 0)

func on(m: Dictionary, p: Vector2) -> bool:
	var mask: PackedByteArray = m.get("mask", PackedByteArray())
	var x := int(round(p.x))
	var y := int(round(p.y))
	return not mask.is_empty() and x >= 0 and y >= 0 and x < win.x and y < win.y and mask[y * win.x + x] == 1

## Abstand (px) von `p` zum naechsten Pixel der Maske, hoechstens `lim`.
func dist_to(m: Dictionary, p: Vector2, lim: int = 40) -> float:
	var best := float(lim)
	for dy in range(-lim, lim + 1):
		for dx in range(-lim, lim + 1):
			var q := p + Vector2(dx, dy)
			if Vector2(dx, dy).length() < best and on(m, q):
				best = Vector2(dx, dy).length()
	return best

## T465: Griff um den Stiel. Stielachse aus der Projektion (Modell +Y durch `grip`). Liefert:
## both = [links, rechts] Handpixel in der besten Querzeile, deren Mitte Stiel ist; tips = getrennte Handstuecke (>= 8 px) auf der Gegenseite
## (links) des Stiels; thumb = Handpixel links des Stiels oberhalb von `thumb_h`.
func grip_of(model: Node3D, grip: Vector3, hand_px: Dictionary, stem_px: Dictionary, thumb_h: float, tip_side: float = -1.0) -> Dictionary:
	var cam: Camera3D = w.player.camera
	var at := func(h: float) -> Vector2:
		return cam.unproject_position(model.to_global(grip + Vector3(0, h, 0))) * Vector2(win) / root.get_visible_rect().size
	var both := [0, 0]
	var row_h := 0.0
	var half := 0.0
	var h := -0.02
	while h <= 0.09:
		var c: Vector2 = at.call(h)
		var d: Vector2 = ((at.call(h + 0.01) as Vector2) - c).normalized()
		var nr := Vector2(-d.y, d.x)
		if nr.x < 0.0:
			nr = -nr
		h += 0.003
		if not on(stem_px, c):
			continue
		var side := [0, 0]
		for k in 2:
			var sg := -1.0 if k == 0 else 1.0
			for i in range(1, 45):
				if on(hand_px, c + nr * sg * i):
					side[k] += 1
		if mini(side[0], side[1]) > mini(both[0], both[1]):
			both = side
			row_h = h
	# Stielhalbbreite im Bild an der besten Zeile
	var c0: Vector2 = at.call(row_h)
	var d0: Vector2 = ((at.call(row_h + 0.01) as Vector2) - c0).normalized()
	var n0 := Vector2(-d0.y, d0.x)
	if n0.x < 0.0:
		n0 = -n0
	while half < 30.0 and on(stem_px, c0 + n0 * tip_side * (half + 1.0)):
		half += 1.0
	half = maxf(half, 3.0)
	var mask: PackedByteArray = hand_px.get("mask", PackedByteArray())
	var seen := {}
	var tips := 0
	var thumb := 0
	var r: Rect2i = hand_px["rect"]
	var top: Vector2 = at.call(thumb_h)
	var g0: Vector2 = at.call(0.0)
	var reach := 0.0   # weitester Handpixel auf der Gegenseite oberhalb der Griffzeile (offene Finger stehen weit ab)
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var i := y * win.x + x
			if mask[i] != 1 or (Vector2(x, y) - c0).dot(n0) * tip_side < half:
				continue
			if (Vector2(x, y) - g0).dot(d0) > 0.0:
				reach = maxf(reach, (Vector2(x, y) - g0).length())
			if (Vector2(x, y) - top).dot(d0) > 0.0:
				thumb += 1
			if seen.has(i):
				continue
			var stack := [Vector2i(x, y)]
			seen[i] = true
			var size := 0
			while not stack.is_empty():
				var q: Vector2i = stack.pop_back()
				size += 1
				for o in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nq: Vector2i = q + o
					var j := nq.y * win.x + nq.x
					if r.has_point(nq) and mask[j] == 1 and not seen.has(j) and (Vector2(nq) - c0).dot(n0) * tip_side >= half:
						seen[j] = true
						stack.append(nq)
			if size >= 8:
				tips += 1
	return {"both": both, "tips": tips, "thumb": thumb, "h": row_h, "reach": reach}

func stem_of(id: StringName) -> Node3D:
	var model: Node3D = w.hand._models[id]
	if id == &"axe":
		return model.get_node("Handle")
	return model.get_child(3 if id == &"bow" else 0)

func check_fist(id: StringName, label: String, hand_node: Node3D, grip: Vector3, thumb_h: float) -> void:
	var hp: Dictionary = await px_of(hand_node)
	var sp: Dictionary = await px_of(stem_of(id))
	if id == &"bow":   # die Faust umschliesst das Mittelstueck: der Stab ist erst im Nachbarteil darueber zu sehen
		var up: Dictionary = await px_of(w.hand._models[id].get_child(4))
		var um: PackedByteArray = up["mask"]
		var sm: PackedByteArray = sp["mask"]
		for i in sm.size():
			sm[i] = maxi(sm[i], um[i])
		sp["mask"] = sm
	var tip_side := 1.0 if id == &"bow" else -1.0   # T478: die Bogenhand ist die linke, ihre Kuppen liegen rechts
	var side_name := "rechts" if tip_side > 0.0 else "links"
	var g := grip_of(w.hand._models[id], grip, hp, sp, thumb_h, tip_side)
	var k := sqrt(k_area)
	check("T465 %s: kein Finger steht ab (Handpixel auf der Gegenseite oberhalb des Griffs hoechstens %d px vom Griff)" % [label, int(REACH_MAX * k)], g["reach"] <= REACH_MAX * k, "%d px" % int(g["reach"]))
	check("T465 %s: Faust um den Stiel (Handpixel links und rechts des Stiels je >= %d, Stiel dazwischen)" % [label, int(8 * k)], g["both"][0] >= 8 * k and g["both"][1] >= 8 * k, "links %d, rechts %d" % [g["both"][0], g["both"][1]])
	if "bilder" in OS.get_cmdline_user_args():
		var img := await shot()
		var cut := img.get_region((hp["rect"] as Rect2i).grow(10).intersection(Rect2i(Vector2i.ZERO, win)))
		cut.resize(cut.get_width() * 3, cut.get_height() * 3, Image.INTERPOLATE_NEAREST)
		cut.save_png("res://renders/t467_t465_%s_%d.png" % [id, win.y])
	check("T465 %s: Fingerkuppen auf der Gegenseite (>= 2 getrennte Stuecke %s des Stiels)" % [label, side_name], g["tips"] >= 2, "%d Stuecke" % g["tips"])
	check("T465 %s: Daumen quer (>= %d Handpixel %s des Stiels ueber dem obersten Finger)" % [label, int(20 * k_area), side_name], g["thumb"] >= 20 * k_area, "%d Pixel" % g["thumb"])

## T478: Handruecken-Pixel links/rechts der Stabachse. Die Flaechen in Handruecken-Farbe werden fuer das Bild gruen gefaerbt.
func back_of_hand(hn: MeshInstance3D, model: Node3D) -> Array:
	var cam: Camera3D = w.player.camera
	var back := HandTool.HAND_COL.lightened(0.12).srgb_to_linear()
	var old: Mesh = hn.mesh
	var arr := old.surface_get_arrays(0)
	var cols: PackedColorArray = arr[Mesh.ARRAY_COLOR]
	for i in cols.size():
		var c := cols[i]
		if absf(c.r - back.r) + absf(c.g - back.g) + absf(c.b - back.b) < 0.03 and c.a > 0.9:
			cols[i] = Color(0.0, 1.0, 0.0, 1.0)
	arr[Mesh.ARRAY_COLOR] = cols
	var painted := ArrayMesh.new()
	painted.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	hn.mesh = painted
	var img := await shot()
	hn.mesh = old
	var scale := Vector2(win) / root.get_visible_rect().size
	var c0: Vector2 = cam.unproject_position(model.to_global(Vector3(0, 0.03, 0))) * scale
	var d: Vector2 = (cam.unproject_position(model.to_global(Vector3(0, 0.06, 0))) * scale - c0).normalized()
	var nr := Vector2(-d.y, d.x)
	if nr.x < 0.0:
		nr = -nr
	var side := [0, 0]
	for y in win.y:
		for x in win.x:
			var q := img.get_pixel(x, y)
			if q.g > 0.15 and q.g > q.r * 2.0 and q.g > q.b * 2.0:
				var at := Vector2(x, y) - c0
				if at.length() < 90.0 * sqrt(k_area):   # nur die Hand, nicht Gruen im Gelaende
					side[0 if at.dot(nr) < 0.0 else 1] += 1
	return side

func draw_calls() -> int:
	return int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))

func slope_deg(x: float, z: float) -> float:
	return rad_to_deg(atan(PlayerController.slope_of(w.terrain, x, z)))

func find_spot(lo: float, hi: float, flat_around := false) -> Vector2:
	var t: HeightField = w.terrain
	for gx in range(-480, 481, 6):
		for gz in range(-480, 481, 6):
			var x := float(gx)
			var z := float(gz)
			if t.height_at(x, z) < t.water_level + 3.0:
				continue
			var d := slope_deg(x, z)
			if d < lo or d > hi:
				continue
			# gleichmaessig: Nachbarn in 1 m Abstand haben fast dieselbe Neigung (kein Grat)
			var ok := true
			for o in [Vector2(1.5, 0), Vector2(-1.5, 0), Vector2(0, 1.5), Vector2(0, -1.5)]:
				if absf(slope_deg(x + o.x, z + o.y) - d) > (1.0 if not flat_around else 1.5):
					ok = false
			if ok:
				return Vector2(x, z)
	return Vector2(INF, INF)

## Bodennormale unabhaengig vom Spielcode aus der Hoehenkarte (Mittel ueber 0,3 m)
func normal_at(x: float, z: float) -> Vector3:
	var t: HeightField = w.terrain
	var gx := (t.height_at(x + 0.3, z) - t.height_at(x - 0.3, z)) / 0.6
	var gz := (t.height_at(x, z + 0.3) - t.height_at(x, z - 0.3)) / 0.6
	return Vector3(-gx, 1.0, -gz).normalized()

func stand_at(p: Vector2, yaw: float) -> void:
	var pl: PlayerController = w.player
	pl.swimming = false
	pl.place_at(p.x, p.y)
	pl.yaw = yaw
	pl.rotation.y = yaw
	for i in 30:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	await frames(8)

## Sohlenpunkte (Zehen/Ferse, innen/aussen beider Fuesse) in Weltkoordinaten; Abstand zur Hoehenkarte darunter: [kleinster, groesster]
func sole_gap() -> Array:
	var eb = w.player.get("ego_body")
	if eb == null:
		return [-9.9, -9.9]
	var fig = eb.figure
	var lo := 99.0
	var hi := -99.0
	for bone in [8, 10]:   # Knochen SHIN_L / SHIN_R (BodyFigure)
		for dx in [-0.0475, 0.0475]:
			for dz in [-0.175, 0.095]:
				var wp: Vector3 = fig.bone_point(bone, Vector3(dx, -0.48, dz))
				var d: float = wp.y - w.terrain.height_at(wp.x, wp.z)
				lo = minf(lo, d)
				hi = maxf(hi, d)
	return [lo, hi]

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()

func look(deg: float) -> void:
	w.player.pitch = deg_to_rad(deg)
	w.player.camera.rotation.x = w.player.pitch
	await frames(4)

## Koerperpixel: Bild mit und ohne die Figur (nicht den EgoBody selbst - dessen Sichtbarkeit setzt das Spiel je Bild)
func body_px() -> int:
	var eb = w.player.get("ego_body")
	if eb == null:
		return 0
	return int((await px_of(eb.figure))["px"])

## Wasserstelle mit Tiefe (Wasserspiegel - Grund) zwischen lo und hi Metern.
func water_spot(lo: float, hi: float) -> Vector2:
	var t: HeightField = w.terrain
	for gx in range(-700, 701, 3):
		for gz in range(-700, 701, 3):
			var x := float(gx)
			var z := float(gz)
			var d := t.water_surface_at(x, z) - t.height_at(x, z)
			if d >= lo and d <= hi and t.ice_at(x, z) == -INF:
				return Vector2(x, z)
	return Vector2(INF, INF)

## Spieler an der Stelle ins Wasser setzen; ob er schwimmt, entscheidet allein pl.step (kein Setzen von Hand).
func put_water(p: Vector2) -> void:
	var pl: PlayerController = w.player
	pl.swimming = false
	pl.velocity = Vector3.ZERO
	pl.position = Vector3(p.x, w.terrain.water_surface_at(p.x, p.y) - 0.3, p.y)
	for i in 90:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	await frames(30)   # die Figur blendet in ihre Pose

## T479: beim Schwimmen 0 Pixel des eigenen Koerpers, im flachen Wasser und an Land bleibt er.
func t479(flat: Vector2) -> void:
	var pl: PlayerController = w.player
	w.hand.current = &""
	w.hand._apply()
	w.hand._pose()
	var deep := water_spot(2.5, 8.0)
	var shallow := water_spot(0.3, 0.6)
	check("T479 Stellen: tiefes und flaches Wasser gefunden", deep.x < 1e8 and shallow.x < 1e8, "%s / %s" % [str(deep), str(shallow)])
	await put_water(deep)
	var px: Array = []
	for deg in [-10.0, -15.0, -21.0, -30.0, -60.0]:
		await look(deg)
		px.append(await body_px())
		if deg == -30.0:
			(await shot()).save_png("res://renders/t479_schwimmen.png")
	var share := 100.0 * float(px.max()) / float(win.x * win.y)
	check("T479 Schwimmen, Blick 10/15/21/30/60 Grad nach unten: 0 Koerperpixel", pl.swimming and px.max() == 0, "schwimmt %s, Pixel %s, groesster Anteil %.1f %%" % [str(pl.swimming), str(px), share])
	await put_water(shallow)
	await look(-60.0)
	var wade := await body_px()
	check("T479 Grenzfall flaches Wasser (waten): Koerper weiter im Bild", pl.in_water and not pl.swimming and wade >= 300.0 * k_area, "im Wasser %s, schwimmt %s, %d Pixel" % [str(pl.in_water), str(pl.swimming), wade])
	await stand_at(flat, 0.0)
	await frames(30)
	await look(-60.0)
	var land := await body_px()
	check("T479 wieder an Land: Koerper zurueck", not pl.swimming and land >= 1000.0 * k_area, "%d Pixel" % land)
	await look(0.0)

## T464: Ego-Koerper nur beim Blick nach unten, am Hang nicht im Blick, bei Menue/Spickzettel weg, oben mit Kragen.
func t464(flat: Vector2) -> void:
	var pl: PlayerController = w.player
	var eb = pl.get("ego_body")
	var hand = w.hand
	hand.current = &""
	hand._apply()
	hand._pose()
	await stand_at(flat, 0.0)
	await look(0.0)
	var p0 := await body_px()
	await look(20.0)
	var pu := await body_px()
	check("T464 eben, Blick geradeaus und 20 Grad hoch: 0 Koerperpixel", p0 == 0 and pu == 0, "%d / %d" % [p0, pu])
	await look(-19.0)
	var v19: bool = eb.is_visible_in_tree()
	await look(-21.0)
	var v21: bool = eb.is_visible_in_tree()
	check("T464 Schwelle 20 Grad: bei -19 ausgeblendet, bei -21 sichtbar", not v19 and v21, "%s / %s" % [str(v19), str(v21)])
	await look(-77.0)
	var down := await body_px()
	check("T464 eben, Blick 77 Grad nach unten: Koerper im Bild (>= %d Pixel)" % int(1500.0 * k_area), down >= 1500.0 * k_area, "%d Pixel" % down)
	(await shot()).save_png("res://renders/t464_unten.png")
	# 25-Grad-Hang in vier Richtungen: die Neigung darf den Rumpf nicht in den Blick schieben
	var s25 := find_spot(24.0, 27.0)
	var worst0 := 0
	var worst25 := 0
	var worst_down := 99999999
	var most_down := 0
	for yaw in [0.0, PI * 0.5, PI, PI * 1.5]:
		await stand_at(s25, yaw)
		await look(0.0)
		worst0 = maxi(worst0, await body_px())
		await look(-25.0)
		worst25 = maxi(worst25, await body_px())
		await look(-77.0)
		var d := await body_px()
		worst_down = mini(worst_down, d)
		most_down = maxi(most_down, d)
	check("T464 25-Grad-Hang, vier Richtungen: geradeaus 0 Koerperpixel", s25.x < 1e8 and worst0 == 0, "Hang %.1f Grad, groesste Zahl %d" % [slope_deg(s25.x, s25.y), worst0])
	check("T464 25-Grad-Hang, vier Richtungen: bei 25 Grad nach unten 0 Koerperpixel (wie auf ebenem Grund)", worst25 == 0, "groesste Zahl %d" % worst25)
	check("T464 25-Grad-Hang, Blick 77 Grad nach unten: Koerper in jeder Richtung im Bild und hoechstens doppelt so gross wie eben", worst_down >= 300.0 * k_area and most_down <= 2 * down, "%d .. %d Pixel, eben %d" % [worst_down, most_down, down])
	# Pausenmenue (Esc) und Spickzettel (F1): echte Tasten, ohne die Tafel selbst gemessen
	await stand_at(flat, 0.0)
	await look(-77.0)
	for spec in [["Pausenmenue (Esc)", KEY_ESCAPE, w.pause_menu], ["Spickzettel (F1)", KEY_F1, w.cheat]]:
		var hand_mi: Node3D = hand.get("_empty_hand").get_node("Hand")
		var h_before: int = (await px_of(hand_mi))["px"]
		var b_before := await body_px()
		key(spec[1])
		await frames(6)
		var menu: CanvasLayer = spec[2]
		var opened: bool = menu.is_open
		menu.visible = false
		await frames(3)
		var b_open := await body_px()
		var h_open: int = (await px_of(hand_mi))["px"]
		menu.visible = true
		key(spec[1])
		await frames(6)
		for i in 60:
			pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
		await frames(4)
		var b_after := await body_px()
		var h_after: int = (await px_of(hand_mi))["px"]
		check("T464 %s offen: Koerper und Hand weg, danach wie vorher" % spec[0], opened and not menu.is_open and b_open == 0 and h_open == 0 and b_after >= b_before * 0.9 and h_after >= h_before * 0.9 and b_before > 0 and h_before > 0, "offen %s, Koerper %d -> %d -> %d, Hand %d -> %d -> %d" % [str(opened), b_before, b_open, b_after, h_before, h_open, h_after])
	# Abschluss oben: aus der Ego-Sicht nie im Bild (ueber 1,33 m), deshalb eine Hilfskamera schraeg von vorn
	var side := Camera3D.new()
	root.add_child(side)
	side.fov = 30.0
	side.position = pl.global_position + Vector3(0, 2.2, -1.6)
	side.look_at(pl.global_position + Vector3(0, 1.35, 0.22))
	side.current = true
	var fm: Dictionary = await px_of(eb.figure)
	var img := await shot()
	img.save_png("res://renders/t464_kragen.png")
	var mask: PackedByteArray = fm["mask"]
	var r: Rect2i = fm["rect"]
	var rows := maxi(r.size.y / 40, 3)
	var red := 0
	var all := 0
	for y in range(r.position.y, r.position.y + rows):
		for x in range(r.position.x, r.end.x):
			if mask[y * win.x + x] == 1:
				all += 1
				var c := img.get_pixel(x, y)
				if c.r > 0.35 and c.r > c.g * 1.8:
					red += 1
	check("T464 Abschluss oben: die obersten Koerperzeilen sind nicht die offene rote Schnittflaeche (Kragen/Hals, Rot-Anteil < 30 %)", all > 0 and red < all * 0.3, "%d von %d rot" % [red, all])
	side.current = false
	side.queue_free()
	pl.camera.current = true
	await look(0.0)

# ---- T471: Schwimmen ohne Hand, Schwingen beim Gehen, Faust an der Maehne

func hold(k: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## `n` echte Bewegungsschritte zu 1/60 s (Taste gedrueckt), die Hand laeuft mit.
func play(pl: PlayerController, hand, n: int) -> void:
	for i in n:
		pl._physics_process(1.0 / 60.0)
		hand.advance(1.0 / 60.0)

## Senkrechte Bildlage des Schwerpunkts der Pixel von `node` ueber 2 s (24 Bilder).
func series(pl: PlayerController, hand, node: Node3D) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s in 24:
		play(pl, hand, 5)
		var m: Dictionary = await px_of(node)
		var sum := 0.0
		var mask: PackedByteArray = m.get("mask", PackedByteArray())
		for i in mask.size():
			if mask[i] == 1:
				sum += i / win.x
		out.append(sum / maxf(m["px"], 1.0))
	return out

static func span_of(v: PackedFloat32Array) -> float:
	var lo := INF
	var hi := -INF
	for x in v:
		lo = minf(lo, x)
		hi = maxf(hi, x)
	return hi - lo

static func crossings(v: PackedFloat32Array) -> int:
	var mean := 0.0
	for x in v:
		mean += x / v.size()
	var n := 0
	for i in range(1, v.size()):
		if (v[i] > mean) != (v[i - 1] > mean):
			n += 1
	return n

func t471(pl: PlayerController, hand, flat: Vector2) -> void:
	var thr := 300.0 * k_area
	var f: HeightField = w.terrain
	var sea := Vector2.INF
	for k in range(10, 400):
		var q := flat + Vector2.from_angle(k * 0.7) * (k * 5.0)
		if f.water_level - f.height_at(q.x, q.y) > 3.0:
			sea = q
			break
	# --- Schwimmen
	for tool_id in [&"", &"axe"]:
		var label: String = "mit Axt" if tool_id == &"axe" else "ohne Werkzeug"
		await stand_at(flat, 0.0)
		pl.camera.rotation.x = 0.0
		hand.current = tool_id
		hand._apply()
		play(pl, hand, 40)
		var dry: int = (await px_of(hand))["px"]
		pl.position = Vector3(sea.x, f.water_level - 1.2, sea.y)
		play(pl, hand, 36)
		var wet: int = (await px_of(hand))["px"]
		check("T471 Schwimmen %s: nach 0,6 s im Wasser 0 Pixel von Hand und Werkzeug" % label, pl.swimming and wet == 0, "schwimmt %s, %d Pixel" % [str(pl.swimming), wet])
		await stand_at(flat, 0.0)
		play(pl, hand, 40)
		var back: int = (await px_of(hand))["px"]
		check("T471 wieder an Land %s: Hand zurueck wie vorher" % label, not pl.swimming and hand.current == tool_id and back >= thr and absi(back - dry) <= maxi(dry / 10, 40), "%d -> %d Pixel" % [dry, back])
	# --- Gehen (Blick in den Himmel: kein Hintergrund verschiebt den Schwerpunkt)
	await stand_at(flat, 0.0)
	pl.camera.rotation.x = 0.7
	hand.current = &""
	hand._apply()
	var eh: Node3D = hand.get("_empty_hand")
	play(pl, hand, 30)
	var from := pl.position
	hold(KEY_W, true)
	play(pl, hand, 30)
	var walk := await series(pl, hand, eh)
	hold(KEY_W, false)
	var gone := Vector2(pl.position.x - from.x, pl.position.z - from.z).length()
	check("T471 Gehen (Taste W, 2 s): Hand schwingt senkrecht um >= 6 Pixel Spitze-Spitze", gone > 8.0 and span_of(walk) >= 6.0 * win.y / 720.0, "%.1f px, gelaufen %.1f m" % [span_of(walk), gone])
	check("T471 Gehen: ein Hin und Her je zwei Schritte (2 s -> 4 bis 7 Durchgaenge durch die Mitte)", crossings(walk) >= 4 and crossings(walk) <= 7, "%d" % crossings(walk))
	play(pl, hand, 30)
	var stand := await series(pl, hand, eh)
	check("T471 Stillstand (2 s): <= 1 Pixel", span_of(stand) <= 1.0, "%.2f px" % span_of(stand))
	# --- Pony
	await stand_at(flat, 0.0)
	w.ponies.list[0]["pos"] = pl.position
	pl.mount_pony(0)
	pl.camera.rotation.x = 0.7
	play(pl, hand, 40)
	var mane: Node3D = hand.get("_mane")
	var m_px: int = (await px_of(mane))["px"]
	var rest_px: int = (await px_of(eh))["px"] + (await px_of(hand.get("_pivot")))["px"]
	check("T471 Sattel: 0 Pixel von Werkzeug und leerer Ruhehand, geschlossene Faust >= %d Pixel" % int(800 * k_area), rest_px == 0 and m_px >= 800 * k_area, "Rest %d, Faust %d" % [rest_px, m_px])
	pl.camera.rotation.x = 0.0
	(await shot()).save_png("res://renders/t471_maehne.png")
	pl.camera.rotation.x = 0.7
	var still := await series(pl, hand, mane)
	from = pl.position
	hold(KEY_W, true)
	play(pl, hand, 40)
	var ride := await series(pl, hand, mane)
	hold(KEY_W, false)
	gone = Vector2(pl.position.x - from.x, pl.position.z - from.z).length()
	check("T471 Reiten (2 s): Faust schwingt >= 5 px, im Stand <= 1 px", mane != null and gone > 5.0 and span_of(ride) >= 5.0 * win.y / 720.0 and span_of(still) <= 1.0, "Ritt %.1f px (%.1f m), Stand %.2f px" % [span_of(ride), gone, span_of(still)])
	play(pl, hand, 60)
	pl.camera.rotation.x = 0.0
	hand.current = &"bow"
	hand._apply()
	play(pl, hand, 30)
	var idle: int = (await px_of(mane))["px"]
	click(MOUSE_BUTTON_LEFT, true)
	Input.flush_buffered_events()
	play(pl, hand, 20)
	var drawn: int = (await px_of(mane))["px"]
	var drawing: bool = hand.bow != null and hand.bow.drawing
	click(MOUSE_BUTTON_LEFT, false)
	Input.flush_buffered_events()
	play(pl, hand, 60)
	var after: int = (await px_of(mane))["px"]
	check("T471 Sattel mit Bogen: beim Spannen keine Maehnen-Hand, davor und nach dem Schuss wieder", drawing and idle > 0 and drawn == 0 and after > 0, "Spannen %s: %d / %d / %d Pixel" % [str(drawing), idle, drawn, after])
	(await shot()).save_png("res://renders/t471_bogen.png")
	pl.dismount_pony()
	hand.current = &""
	hand._apply()
	play(pl, hand, 40)
	check("T471 abgestiegen: leere Hand wie gewohnt, keine Maehnen-Hand", (await px_of(eh))["px"] >= thr and (await px_of(mane))["px"] == 0, "")

## T516: im Sattel mit ungespanntem Bogen: Bogen in der linken Hand links der Mitte, rechte Hand an der Maehne. Nach Schuss und Absteigen stimmt es wieder.
func t516(pl: PlayerController, hand, flat: Vector2) -> void:
	win_w = win.x
	var k := float(win.y) / 720.0
	var mid := win.x * 0.5
	var bm: Node3D = hand._models[&"bow"]
	var hb: Node3D = bm.get_node("HandBack")
	var mane: Node3D = hand.get("_mane")
	await stand_at(flat, 0.0)
	pl.camera.rotation.x = 0.0
	hand.current = &"bow"
	hand._apply()
	play(pl, hand, 40)
	var foot := centroid(await px_of(bm))
	check("T516 zu Fuss: ungespannter Bogen bleibt rechts", foot.x > mid + 60 * k, "Schwerpunkt %s, Mitte %d" % [str(foot.round()), int(mid)])
	w.ponies.list[0]["pos"] = pl.position
	pl.mount_pony(0)
	pl.camera.rotation.x = 0.0
	play(pl, hand, 60)
	(await shot()).save_png("res://renders/t516_sattel_%d.png" % win.x)
	var mb := await px_of(bm)
	var mh := await px_of(hb)
	var mm := await px_of(mane)
	var cb := centroid(mb)
	var cm := centroid(mm)
	check("T516 im Sattel: Bogen samt Hand links der Mitte (x <= Mitte - %d px), nichts davon rechts der Mitte" % int(120 * k), mb["px"] > 300 * k_area and cb.x <= mid - 120 * k and (mb["rect"] as Rect2i).end.x <= mid, "Schwerpunkt %s, Mitte %d, %s" % [str(cb.round()), int(mid), str(mb["rect"])])
	check("T516 im Sattel: rechte Faust an der Maehne rechts der Mitte, >= 8 px Luecke zum Bogen", mm["px"] >= 800 * k_area and cm.x > mid and not touches(mb, mm, 8), "%d Pixel, Schwerpunkt %s" % [mm["px"], str(cm.round())])
	check("T516 im Sattel: Fadenkreuz frei, Bogenhand mit Unterarm bis an den Bildrand", mb["cross"] == 0 and mm["cross"] == 0 and mh.get("edge", 0) >= 60 * k and mh["px"] >= 800 * k_area, "Fadenkreuz %d/%d, Rand %d, Hand %d Pixel" % [mb["cross"], mm["cross"], mh.get("edge", 0), mh["px"]])
	await check_fist(&"bow", "bow im Sattel", hb, Vector3.ZERO, 0.075)
	var bs: Array = await back_of_hand(hb, bm)
	check("T516 im Sattel: Handruecken links (>= %d Pixel, mehr als doppelt so viel wie rechts)" % int(100 * k_area), bs[0] >= 100 * k_area and bs[0] > 2 * bs[1], "links %d, rechts %d" % bs)
	click(MOUSE_BUTTON_LEFT, true)
	Input.flush_buffered_events()
	play(pl, hand, 30)
	var drew: bool = hand.bow.drawing
	click(MOUSE_BUTTON_LEFT, false)
	Input.flush_buffered_events()
	play(pl, hand, 90)
	var again := centroid(await px_of(bm))
	check("T516 im Sattel: nach dem Schuss steht der Bogen wieder dort (+- 3 px), Faust wieder an der Maehne", drew and again.distance_to(cb) <= 3.0 and (await px_of(mane))["px"] >= 800 * k_area, "%.1f px daneben" % again.distance_to(cb))
	pl.dismount_pony()
	await stand_at(flat, 0.0)
	play(pl, hand, 60)
	var off := centroid(await px_of(bm))
	check("T516 abgestiegen: Bogen wieder rechts wie vorher (+- 3 px)", off.distance_to(foot) <= 3.0 and (await px_of(mane))["px"] == 0, "%.1f px daneben" % off.distance_to(foot))
	hand.current = &""
	hand._apply()
	play(pl, hand, 40)

static func centroid(m: Dictionary) -> Vector2:
	var sum := Vector2.ZERO
	var n := 0
	var mask: PackedByteArray = m["mask"]
	for i in mask.size():
		if mask[i] == 1:
			sum += Vector2(i % win_w, i / win_w)
			n += 1
	return sum / maxf(n, 1.0)

static var win_w := 1280

## T499: gespannter Bogen (echte Maustaste) steht links der Bildmitte, die Zughand rechts - zu Fuss und im Sattel. Gemessen wird im Bild.
func t499(pl: PlayerController, hand, flat: Vector2) -> void:
	win_w = win.x
	var k := float(win.y) / 720.0
	var mid := win.x * 0.5
	for ort in ["zu Fuss", "im Sattel"]:
		await stand_at(flat, 0.0)
		if ort == "im Sattel":
			w.ponies.list[0]["pos"] = pl.position
			pl.mount_pony(0)
		pl.camera.rotation.x = 0.0
		hand.current = &"bow"
		hand._apply()
		play(pl, hand, 30)
		var bm: Node3D = hand._models[&"bow"]
		var hb: Node3D = bm.get_node("HandBack")
		var hs: Node3D = bm.get_node("HandString")
		click(MOUSE_BUTTON_LEFT, true)
		Input.flush_buffered_events()
		# Grenzfall: waehrend des Spannens (nicht nur am Ende) laeuft keine Hand durchs Fadenkreuz
		var cross := 0
		for i in 8:
			play(pl, hand, 6)
			cross = maxi(cross, maxi((await px_of(hb))["cross"], (await px_of(hs))["cross"]))
		play(pl, hand, 60)
		var full: bool = hand.bow.drawing and hand.bow.draw_frac() >= 1.0
		var mb := await px_of(hb)
		var ms := await px_of(hs)
		(await shot()).save_png("res://renders/t499_%s_%d.png" % ["fuss" if ort == "zu Fuss" else "sattel", win.x])
		var na: Node3D = bm.get_node("NockedArrow")
		var nock_px: Vector2 = pl.camera.unproject_position(bm.to_global(na.position)) * Vector2(win) / root.get_visible_rect().size
		# Stab und Sehne allein: Pfeil und Haende fuer diese Messung ausgeblendet (Netz weg, nicht der Knoten: _pose setzt ihn sonst wieder)
		for n in [hb, hs, na]:
			n.visible = false
		var mw := await px_of(bm)
		# T543: Sehnenpixel am hinteren Pfeilende (ohne Haende und Pfeil)
		var gap := minf(dist_to(await px_of(bm.get_node("StringTop")), nock_px), dist_to(await px_of(bm.get_node("StringBottom")), nock_px))
		for n in [hb, hs, na]:
			n.visible = true
		# T543: Bogenebene aus Stabenden und Griff, Pfeilachse aus dem Pfeilmodell
		var grip_w: Vector3 = (bm.get_child(3) as Node3D).global_position
		var limb_lo: Vector3 = (bm.get_child(0) as Node3D).global_position
		var limb_hi: Vector3 = (bm.get_child(6) as Node3D).global_position
		var normal := (limb_hi - grip_w).cross(limb_lo - grip_w).normalized()
		var axis: Vector3 = (na.to_global(Vector3(0, 0, -0.545)) - na.global_position).normalized()
		var skew := rad_to_deg(asin(clampf(absf(axis.dot(normal)), 0.0, 1.0)))
		var square := rad_to_deg(axis.angle_to(limb_hi - limb_lo))
		check("T543 %s: Pfeil in der Bogenebene (<= 5 Grad), quer zum Stab (90 +- 5 Grad)" % ort, full and skew <= 5.0 and absf(square - 90.0) <= 5.0, "%.1f Grad schraeg, %.1f Grad zum Stab" % [skew, square])
		check("T543 %s: Sehne laeuft durch das hintere Pfeilende (<= 4 px)" % ort, gap <= 4.0 * maxf(k, 0.75), "%.1f px" % gap)
		var cw := centroid(mw)
		var cs := centroid(ms)
		# T543 (Entscheid Dennis, Variante C): der Bogen darf naeher an die Mitte. Der sichtbare Teil (ohne das, was Zughand und Arm verdecken) bleibt klar links.
		var seen := mw.duplicate(true)
		for i in (seen["mask"] as PackedByteArray).size():
			if ms["mask"][i] == 1:
				seen["mask"][i] = 0
		var cv := centroid(seen)
		check("T499/T543 %s: Bogen (Stab + Sehne) links der Bildmitte, sichtbarer Teil >= %d px" % [ort, int(20 * k)], full and mw["px"] > 300 * k_area and cw.x < mid and cv.x <= mid - 20 * k, "Schwerpunkt sichtbar %s, unverdeckt %s, Mitte %d, %d Pixel" % [str(cv.round()), str(cw.round()), int(mid), mw["px"]])
		check("T499 %s: Zughand rechts der Bildmitte (x >= Mitte + %d px) und >= %d px rechts vom Bogen" % [ort, int(30 * k), int(60 * k)], cs.x >= mid + 30 * k and cs.x - cw.x >= 60 * k, "Schwerpunkt %s, Abstand %d px" % [str(cs.round()), int(cs.x - cw.x)])
		var was := 335.0 * k if float(win.x) / win.y > 1.6 else 270.0 * k   # Stand b3039: +335 px bei 1280x720; in 4:3 schneidet der Bildrand den Arm ab (+180 px bei 640x480)
		check("T543 %s: Zughand steht wie bisher (Mitte %+.0f px +- %.0f)" % [ort, was, 40.0 * k], absf(cs.x - mid - was) <= 40.0 * k, "%+.0f px" % (cs.x - mid))
		check("T499 %s: Haende getrennt (Luecke >= 8 px), Fadenkreuz frei beim Spannen und gespannt" % ort, not touches(mb, ms, 8) and mb["cross"] == 0 and ms["cross"] == 0 and mw["cross"] == 0 and cross == 0, "Bogenhand %s, Zughand %s, Fadenkreuz %d/%d/%d, unterwegs %d" % [str(mb["rect"]), str(ms["rect"]), mb["cross"], ms["cross"], mw["cross"], cross])
		check("T499 %s: beide Haende mit Unterarm bis an den Bildrand (je >= %d), je >= %d Pixel" % [ort, int(200 * k), int(200 * k_area)], mb.get("edge", 0) >= 200 * k and ms.get("edge", 0) >= 200 * k and mb["px"] >= 200 * k_area and ms["px"] >= 200 * k_area, "Rand %d / %d, Pixel %d / %d" % [mb.get("edge", 0), ms.get("edge", 0), mb["px"], ms["px"]])
		check("T499 %s: Zughand an der Sehne (<= 3 px)" % ort, dist_to(ms, nock_px) <= 3.0, "%.1f px" % dist_to(ms, nock_px))
		var bs: Array = await back_of_hand(hb, bm)
		check("T499 %s: Handruecken der Bogenhand weiter links (>= %d Pixel, mehr als doppelt so viel wie rechts)" % [ort, int(100 * k_area)], bs[0] >= 100 * k_area and bs[0] > 2 * bs[1], "links %d, rechts %d" % bs)
		if ort == "im Sattel":
			var mane: Node3D = hand.get("_mane")
			check("T499 im Sattel: keine Maehnen-Hand beim Spannen", (await px_of(mane))["px"] == 0, "")
		click(MOUSE_BUTTON_LEFT, false)
		Input.flush_buffered_events()
		play(pl, hand, 60)
		var m2 := await px_of(hb)
		var side := -1.0 if ort == "im Sattel" else 1.0   # T516: im Sattel ruht der Bogen links
		check("T499 %s: nach dem Schuss Bogenhand wieder %s unten, Zughand weg" % [ort, "links" if side < 0.0 else "rechts"], not hand.bow.drawing and not hs.visible and (centroid(m2).x - mid) * side > 60 * k, "Schwerpunkt %s" % str(centroid(m2).round()))
	pl.dismount_pony()
	hand.current = &""
	hand._apply()
	play(pl, hand, 40)

## Hauptachse einer Pixelmaske (Einheitsvektor, zeigt im Bild nach oben).
static func axis_of(m: Dictionary) -> Vector2:
	var c := centroid(m)
	var mask: PackedByteArray = m["mask"]
	var xx := 0.0
	var yy := 0.0
	var xy := 0.0
	for i in mask.size():
		if mask[i] == 1:
			var d := Vector2(i % win_w, i / win_w) - c
			xx += d.x * d.x
			yy += d.y * d.y
			xy += d.x * d.y
	var v := Vector2.from_angle(0.5 * atan2(2.0 * xy, xx - yy))
	return v if v.y < 0.0 else -v

## Wie play, der Bogen laeuft mit (die Welt fuehrt ihn sonst nur in echten Bildern weiter: ohne das bliebe der Zug zwischen zwei Bildern stehen).
func play_bow(pl: PlayerController, hand, n: int) -> void:
	for i in n:
		hand.bow.advance(1.0 / 60.0)
		play(pl, hand, 1)

## T537: der aufgelegte Pfeil zeigt zum Fadenkreuz (echte Maustaste, zu Fuss und im Sattel, frueh losgelassen und voll gezogen).
func t537(pl: PlayerController, hand, flat: Vector2) -> void:
	win_w = win.x
	var k := float(win.y) / 720.0
	var mid := Vector2(win) * 0.5
	var bm: Node3D = hand._models[&"bow"]
	var na: Node3D = bm.get_node("NockedArrow")
	var cam: Camera3D = pl.camera
	var to_px := func(q: Vector3) -> Vector2: return cam.unproject_position(na.to_global(q)) * Vector2(win) / root.get_visible_rect().size
	var tip_at := Vector3(0, 0, -0.545)
	for ort in ["zu Fuss", "im Sattel"]:
		await stand_at(flat, 0.0)
		if ort == "im Sattel":
			w.ponies.list[0]["pos"] = pl.position
			pl.mount_pony(0)
		cam.rotation.x = 0.0
		hand.current = &"bow"
		hand._apply()
		play_bow(pl, hand, 60)
		check("T537 %s: ohne Spannen kein Pfeil im Bild" % ort, (await px_of(na))["px"] == 0, "")
		# Grenzfall: nach 0,3 s losgelassen
		click(MOUSE_BUTTON_LEFT, true)
		Input.flush_buffered_events()
		play_bow(pl, hand, 18)
		var early := await px_of(na)
		var dir: Vector3 = (cam.global_transform.basis.inverse() * (na.to_global(tip_at) - na.global_position)).normalized()
		check("T537 %s, nach 0,3 s: Pfeil im Bild, zeigt nach vorn (<= 20 Grad zur Blickachse) und nicht nach links" % ort, early["px"] >= 60 * k_area and rad_to_deg(dir.angle_to(Vector3.FORWARD)) <= 20.0 and dir.x >= -0.02, "%d Pixel, %.1f Grad, seitlich %+.2f" % [early["px"], rad_to_deg(dir.angle_to(Vector3.FORWARD)), dir.x])
		click(MOUSE_BUTTON_LEFT, false)
		Input.flush_buffered_events()
		play_bow(pl, hand, 90)
		check("T537 %s: nach fruehem Loslassen kein Pfeil mehr im Bild" % ort, not hand.bow.drawing and (await px_of(na))["px"] == 0, "")
		# voll gezogen; ab einem Drittel des Zugs steht der Bogen, danach wandert nur noch die Sehne
		click(MOUSE_BUTTON_LEFT, true)
		Input.flush_buffered_events()
		play_bow(pl, hand, 25)
		var rear0: Vector2 = to_px.call(Vector3.ZERO)
		var z0: float = (cam.global_transform.affine_inverse() * na.global_position).z
		var tip0: Vector2 = to_px.call(tip_at)
		play_bow(pl, hand, 90)
		var full: bool = hand.bow.drawing and hand.bow.draw_frac() >= 1.0
		var rear: Vector2 = to_px.call(Vector3.ZERO)
		var z1: float = (cam.global_transform.affine_inverse() * na.global_position).z
		var tip: Vector2 = to_px.call(tip_at)
		var m := await px_of(na)
		(await shot()).save_png("res://renders/t537_%s_%d.png" % ["fuss" if ort == "zu Fuss" else "sattel", win.x])
		var up := Vector2.UP
		var a_model := rad_to_deg(absf((tip - rear).angle_to(up)))
		var a_px := rad_to_deg(absf(axis_of(m).angle_to(up)))
		check("T537 %s: Schaft senkrecht unter dem Fadenkreuz (Modellenden <= 2 Grad, Pixelachse <= 3 Grad)" % ort, full and m["px"] >= 150 * k_area and a_model <= 2.0 and a_px <= 3.0, "%.1f / %.1f Grad, %d Pixel" % [a_model, a_px, m["px"]])
		var top := Vector2.ZERO   # das vom hinteren Ende entfernteste Pfeilpixel
		var mask: PackedByteArray = m["mask"]
		for i in mask.size():
			var q := Vector2(i % win_w, i / win_w)
			if mask[i] == 1 and (top == Vector2.ZERO or q.distance_to(rear) > top.distance_to(rear)):
				top = q
		check("T537 %s: Spitze am Ziel (< %d px zur Bildmitte, Modell und Pixel), Fadenkreuz frei" % [ort, int(25 * k)], tip.distance_to(mid) < 25 * k and top.distance_to(mid) < 25 * k and m["cross"] == 0, "%.0f / %.0f px, Fadenkreuz %d" % [tip.distance_to(mid), top.distance_to(mid), m["cross"]])
		check("T537 %s: beim Ziehen wandert das hintere Ende (>= %d px, zum Schuetzen), die Spitze bleibt (<= %d px)" % [ort, int(60 * k), int(5 * k)], rear.distance_to(rear0) >= 60 * k and z1 - z0 >= 0.05 and tip.distance_to(tip0) <= 5 * k, "hinten %s -> %s (%.0f px, %.3f m), Spitze %.0f px" % [str(rear0.round()), str(rear.round()), rear.distance_to(rear0), z1 - z0, tip.distance_to(tip0)])
		click(MOUSE_BUTTON_LEFT, false)
		Input.flush_buffered_events()
		play_bow(pl, hand, 60)
	pl.dismount_pony()
	hand.current = &""
	hand._apply()
	play_bow(pl, hand, 40)

func _initialize() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	await frames(2)
	win = root.get_texture().get_image().get_size()   # Fenstergroesse erst nach den ersten Bildern gesetzt
	k_area = pow(float(win.y) / 720.0, 2.0)
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	w.wildlife.visible = false
	w.creatures.visible = false
	var pl: PlayerController = w.player
	print("INFO Fenster ", win, " Flaechenfaktor ", k_area)

	# ======== A. Hang ====================================================================================================================
	var flat := find_spot(0.0, 1.0, true)
	var s20 := find_spot(20.0, 23.0)
	var s30 := find_spot(30.0, 40.0)
	print("INFO Stellen: eben %s (%.1f Grad), 20 Grad %s (%.1f), 30 Grad %s (%.1f)" % [str(flat), slope_deg(flat.x, flat.y), str(s20), slope_deg(s20.x, s20.y), str(s30), slope_deg(s30.x, s30.y)])
	check("Stellen gefunden (eben, 20-23 Grad, >= 30 Grad)", flat.x < 1e8 and s20.x < 1e8 and s30.x < 1e8, "")
	if flat.x > 1e8 or s20.x > 1e8:
		quit(1)
		return
	if "teil=haende" in OS.get_cmdline_user_args():   # nur zum Nachstellen: Abschnitt B allein (die volle Pruefung laeuft ohne)
		await frames(90)
		await haende(flat, s20)
		return
	await stand_at(flat, 0.0)
	var g := sole_gap()
	var eb = pl.get("ego_body")
	check("eben: Sohle liegt 0,00 bis 0,02 m ueber der Oberflaeche (Anhebung klein, kein Raster-Flimmern)", g[0] >= -0.002 and g[1] <= 0.02, "%.4f .. %.4f m" % [g[0], g[1]])
	var cam_h: float = pl.camera.global_position.y - pl.global_position.y
	check("Ego-Kamera unveraendert 1,700 m", absf(cam_h - 1.7) < 0.005, "%.4f" % cam_h)
	var worst_lo := 99.0
	var worst_hi := -99.0
	var tilt_err := 0.0
	var below := 0
	for yaw in [0.0, PI * 0.5, PI, PI * 1.5]:   # Blick bergauf, quer, bergab: die Neigung folgt der Normale in jede Richtung
		await stand_at(s20, yaw)
		var gg := sole_gap()
		worst_lo = minf(worst_lo, gg[0])
		worst_hi = maxf(worst_hi, gg[1])
		var n: Vector3 = normal_at(pl.position.x, pl.position.z)
		var want := rad_to_deg(n.angle_to(Vector3.UP))
		var have := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 0.0
		tilt_err = maxf(tilt_err, absf(want - have))
		print("INFO yaw %.0f: Sohle %.3f .. %.3f m, Normale %.1f Grad, Figur %.1f Grad" % [rad_to_deg(yaw), gg[0], gg[1], want, have])
	check("20-Grad-Hang: beide Fuesse ueber der Oberflaeche, Abstand 0,00 bis 0,05 m (alle vier Blickrichtungen)", worst_lo >= -0.005 and worst_hi <= 0.05, "%.3f .. %.3f m" % [worst_lo, worst_hi])
	check("Neigung der Figur entspricht der Normale (+- 3 Grad)", tilt_err <= 3.0 and eb != null, "groesste Abweichung %.2f Grad" % tilt_err)
	await stand_at(s30, 0.0)
	var n30: Vector3 = normal_at(pl.position.x, pl.position.z)
	var want30 := rad_to_deg(n30.angle_to(Vector3.UP))
	var have30 := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 0.0
	check("30-Grad-Hang (Normale %.1f Grad): Neigung auf 25 Grad begrenzt (+- 3)" % want30, want30 >= 28.0 and absf(have30 - 25.0) <= 3.0, "%.1f Grad" % have30)
	# keine Neigung in den Posen Schwimmen, Gleiten, Sitzen (Hang 20 Grad)
	await stand_at(s20, 0.0)
	var tilt_walk := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 0.0
	pl.swimming = true
	await frames(30)
	var tilt_swim := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 99.0
	pl.swimming = false
	pl.gliding = true
	await frames(30)
	var tilt_glide := rad_to_deg(float(eb.get("tilt"))) if eb != null and eb.get("tilt") != null else 99.0
	pl.gliding = false
	check("Schwimmen und Gleiten: keine Neigung (Gehen am selben Hang %.1f Grad)" % tilt_walk, tilt_walk > 15.0 and tilt_swim < 0.5 and tilt_glide < 0.5, "Schwimmen %.2f, Gleiten %.2f Grad" % [tilt_swim, tilt_glide])
	await stand_at(s20, 0.0)
	# Bild am Hang: Blick nach unten (Beleg, kein Urteil)
	pl.camera.rotation.x = -1.35
	var im := await shot()
	im.save_png("res://renders/t451_hang.png")
	pl.camera.rotation.x = 0.0

	if "nur=t479" in OS.get_cmdline_user_args():   # Kurzlauf nur Koerper im Wasser
		await t479(flat)
		print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
		return
	await t464(flat)
	await t479(flat)
	await haende(flat, s20)

# ======== B. Haende ======================================================================================================================
## T467: Maske der Pixel, die zu `n` gehoeren (mit/ohne), mit kleiner Schwelle - der Hintergrund ist dabei der glatte Himmel.
func mask_of(n: Node3D) -> PackedByteArray:
	var a := await shot()
	n.visible = false
	var b := await shot()
	n.visible = true
	var mask := PackedByteArray()
	mask.resize(win.x * win.y)
	for y in win.y:
		for x in win.x:
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.04:
				mask[y * win.x + x] = 1
	return mask

## T467: eingeschlossene Flaechen (>= 4 Pixel) in der Silhouette von Hand und Werkzeug, die an die Hand grenzen = Durchsicht. Flutung von aussen ueber alles,
## was nicht zu `model` gehoert, im Rechteck um die Hand. Gibt die Groessen; bei Treffern liegt ein vergroesserter Ausschnitt unter renders/t467_<name>.png.
func holes(model: Node3D, hands: Array, name: String) -> Array:
	var full := await mask_of(model)
	# Werkzeugteile ausser Hand und Stiel (Sehne, Pfeil, Blatt, Netz): eine Flaeche, die an sie grenzt, ist kein Loch in der Hand
	var keep := PackedByteArray()
	keep.resize(win.x * win.y)
	var solid: Array = hands.duplicate()
	if name.begins_with("bow") or name.begins_with("bogen"):
		solid.append_array([model.get_child(2), model.get_child(3), model.get_child(4)])
	elif name != "leer":
		solid.append(stem_of(StringName(name.get_slice("_", 0))))
	for part: Node3D in solid:
		var pm := await mask_of(part)
		for i in pm.size():
			if pm[i] == 1:
				keep[i] = 1
	var sizes := []
	var marked := PackedInt32Array()
	var crop := Rect2i()
	for hn: Node3D in hands:
		var hm := await mask_of(hn)
		var r := Rect2i()
		var first := true
		for y in win.y:
			for x in win.x:
				if hm[y * win.x + x] == 1:
					if first:
						r = Rect2i(x, y, 1, 1)
						first = false
					else:
						r = r.expand(Vector2i(x, y))
		if first:
			continue
		r = r.grow(3).intersection(Rect2i(Vector2i.ZERO, win))
		crop = r if crop.size == Vector2i.ZERO else crop.merge(r)
		var seen := PackedByteArray()
		seen.resize(win.x * win.y)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var at := y * win.x + x
				if full[at] == 1 or seen[at] == 1:
					continue
				var stack: Array[Vector2i] = [Vector2i(x, y)]
				seen[at] = 1
				var cells := PackedInt32Array()
				var open := false
				var at_hand := false
				var at_other := false
				while not stack.is_empty():
					var c: Vector2i = stack.pop_back()
					cells.append(c.y * win.x + c.x)
					if c.x == r.position.x or c.y == r.position.y or c.x == r.end.x - 1 or c.y == r.end.y - 1:
						open = true
					for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
						var q := c + d
						if not r.has_point(q):
							continue
						var k := q.y * win.x + q.x
						if hm[k] == 1:
							at_hand = true
						if full[k] == 1 and keep[k] == 0:
							at_other = true
						if full[k] == 0 and seen[k] == 0:
							seen[k] = 1
							stack.append(q)
				if not open and at_hand and not at_other and cells.size() >= 4:
					sizes.append(cells.size())
					marked.append_array(cells)
	if crop.size != Vector2i.ZERO and (not sizes.is_empty() or "bilder" in OS.get_cmdline_user_args()):
		var img := await shot()
		for k in marked:
			img.set_pixel(k % win.x, k / win.x, Color(1, 0, 1))
		var cut := img.get_region(crop)
		cut.resize(cut.get_width() * 3, cut.get_height() * 3, Image.INTERPOLATE_NEAREST)
		cut.save_png("res://renders/t467_%s_%d.png" % [name, win.y])
	return sizes

## T467: Spalt in der Faust. Band laengs des Stiels zwischen kleinem und Zeigefinger (Bildkoordinaten der Stielachse), quer bis knapp ausserhalb der Hand.
## Himmel darin, der seitlich nicht hinausfuehrt (ueber die Enden des Bandes zaehlt nicht), ist Durchsicht. Gibt die Groessen (>= 4 Pixel).
func gap_holes(model: Node3D, hn: Node3D, pose: StringName, name: String) -> Array:
	var spec: Dictionary = HandTool.grip_spec(pose)
	var off: Array = spec["off"]
	var cam: Camera3D = w.player.camera
	var to_px: Transform2D = root.get_final_transform()
	var mid: Vector3 = hn.global_transform * Vector3(0, (float(off[0]) + float(off[3])) * 0.5, 0)
	var p0: Vector2 = to_px * cam.unproject_position(hn.global_transform * Vector3(0, float(off[3]), 0))
	var p1: Vector2 = to_px * cam.unproject_position(hn.global_transform * Vector3(0, float(off[0]), 0))
	var half: float = (to_px * cam.unproject_position(mid + cam.global_transform.basis.x * (float(spec["r"]) + 0.048))).distance_to(to_px * cam.unproject_position(mid))
	var d := p1 - p0
	var u := d.normalized()
	var v := u.orthogonal()
	# nur Hand und Stiel: Sehne, Axtblatt u. a. begrenzen keinen Spalt
	var full := await mask_of(hn)
	var stems: Array = [model.get_child(2), model.get_child(3), model.get_child(4)] if pose == &"bow" else [stem_of(pose)]
	for st: Node3D in stems:
		var sm := await mask_of(st)
		for i in sm.size():
			if sm[i] == 1:
				full[i] = 1
	var inside := func(x: int, y: int) -> bool:
		var q := Vector2(x, y) - p0
		return q.dot(u) >= 0.0 and q.dot(u) <= d.length() and absf(q.dot(v)) <= half
	var box := Rect2(p0, Vector2.ZERO).expand(p1).grow(half + 2.0)
	var r := Rect2i(box).intersection(Rect2i(Vector2i.ZERO, win))
	var seen := {}
	var sizes := []
	var marked: Array[Vector2i] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var start := Vector2i(x, y)
			if seen.has(start) or full[y * win.x + x] == 1 or not inside.call(x, y):
				continue
			var stack: Array[Vector2i] = [start]
			seen[start] = true
			var cells: Array[Vector2i] = []
			var open := false
			while not stack.is_empty():
				var c: Vector2i = stack.pop_back()
				cells.append(c)
				if absf((Vector2(c) - p0).dot(v)) >= half - 1.5 or c.x <= 0 or c.y <= 0 or c.x >= win.x - 1 or c.y >= win.y - 1:   # auch der Bildrand ist draussen
					open = true
				for dd: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var q := c + dd
					if not r.has_point(q) or seen.has(q) or full[q.y * win.x + q.x] == 1 or not inside.call(q.x, q.y):
						continue
					seen[q] = true
					stack.append(q)
			if not open and cells.size() >= 4:
				sizes.append(cells.size())
				marked.append_array(cells)
	if not sizes.is_empty() or "bilder" in OS.get_cmdline_user_args():
		var img := await shot()
		for c in marked:
			img.set_pixelv(c, Color(1, 0, 1))
		var cut := img.get_region(r.grow(20).intersection(Rect2i(Vector2i.ZERO, win)))
		cut.resize(cut.get_width() * 3, cut.get_height() * 3, Image.INTERPOLATE_NEAREST)
		cut.save_png("res://renders/t467_faust_%s_%d.png" % [name, win.y])
	return sizes

## T467: keine durchsichtige Stelle - leere Hand, jedes Werkzeug (Ruhe, Ausholen, Treffer), Bogen (entspannt und gespannt).
func dicht(pl: PlayerController, hand) -> void:
	var pitch: float = pl.camera.rotation.x
	pl.camera.rotation.x = deg_to_rad(65.0)
	hand.current = &""
	hand._apply()
	hand._pose()
	var eh: Node3D = hand.get("_empty_hand")
	if eh != null:
		var s := await holes(eh, [eh.get_node("Hand")], "leer")
		check("keine durchsichtige Stelle: leere Hand", s.is_empty(), "%d eingeschlossene Flaechen %s" % [s.size(), str(s)])
	for id in [&"axe", &"torch", &"pickaxe", &"fishnet", &"bow"]:
		hand.current = id
		hand._apply()
		hand._pose()
		var model: Node3D = hand._models[id]
		var hands: Array = [model.get_node("HandBack" if id == &"bow" else "Hand")]
		var s := await holes(model, hands, str(id))
		s.append_array(await gap_holes(model, hands[0], id, str(id)))
		check("keine durchsichtige Stelle: %s in Ruhe" % id, s.is_empty(), "%d eingeschlossene Flaechen %s" % [s.size(), str(s)])
		if id == &"bow":
			continue
		click(MOUSE_BUTTON_LEFT, true)
		click(MOUSE_BUTTON_LEFT, false)
		for phase in [["Ausholen", 0.10], ["Treffer", 0.10]]:
			hand.advance(float(phase[1]))
			s = await holes(model, hands, "%s_%s" % [id, phase[0]])
			s.append_array(await gap_holes(model, hands[0], id, "%s_%s" % [id, phase[0]]))
			check("keine durchsichtige Stelle: %s im Hieb (%s)" % [id, phase[0]], s.is_empty(), "%d eingeschlossene Flaechen %s" % [s.size(), str(s)])
		for i in 12:
			hand.advance(0.05)
	hand.current = &"bow"
	hand._apply()
	hand._pose()
	var bm: Node3D = hand._models[&"bow"]
	click(MOUSE_BUTTON_LEFT, true)
	for i in 30:
		hand.advance(0.05)
	var s2 := await holes(bm, [bm.get_node("HandBack"), bm.get_node("HandString")], "bogen_gespannt")
	check("keine durchsichtige Stelle: Bogen gespannt", s2.is_empty(), "%d eingeschlossene Flaechen %s" % [s2.size(), str(s2)])
	click(MOUSE_BUTTON_LEFT, false)
	for i in 30:
		hand.advance(0.05)
	pl.camera.rotation.x = pitch

func haende(flat: Vector2, _s20: Vector2) -> void:
	var pl: PlayerController = w.player
	var eb = pl.get("ego_body")
	var hand = w.hand
	await stand_at(flat, 0.0)
	pl.camera.rotation.x = 0.0
	hand.set_process(false)
	hand.force_captured = true
	for id in [&"axe", &"torch", &"pickaxe", &"fishnet", &"bow"]:
		hand.owned[id] = true
	w.inventory.add(&"arrow", 20)
	var thr := 300.0 * k_area
	var thr2 := 200.0 * k_area
	var has_hand: bool = hand.get("_empty_hand") != null
	if "nur=t471" in OS.get_cmdline_user_args():
		await t471(pl, hand, flat)
		print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
		return
	if "nur=t516" in OS.get_cmdline_user_args():   # Kurzlauf nur Bogen im Sattel
		await t516(pl, hand, flat)
		await t499(pl, hand, flat)
		print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
		return
	if "nur=t499" in OS.get_cmdline_user_args():
		await t499(pl, hand, flat)
		await t537(pl, hand, flat)
		print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
		return
	if "nur=t478" in OS.get_cmdline_user_args():   # Kurzlauf nur Bogenhand (zum Abstimmen)
		hand.current = &"bow"
		hand._apply()
		hand._pose()
		var m: Node3D = hand._models[&"bow"]
		await check_fist(&"bow", "bow", m.get_node("HandBack"), Vector3.ZERO, 0.075)
		var sides: Array = await back_of_hand(m.get_node("HandBack"), m)
		print("METRIC Handruecken links %d, rechts %d" % sides)
		var img := await shot()
		img.save_png("res://renders/t478_ruhe.png")
		print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
		return
	if "nur=dicht" in OS.get_cmdline_user_args():
		await dicht(pl, hand)
		print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
		quit(1 if fails > 0 else 0)
		return
	# --- leere Hand
	hand.current = &""
	hand._apply()
	hand._pose()
	var eh: Node3D = hand.get("_empty_hand")
	var m0: Dictionary = await px_of(eh.get_node_or_null("Hand") if eh != null else null)
	check("leere Hand: Handpixel >= %d, Fadenkreuzbereich (Mitte +- 4 px) 0 Handpixel" % int(thr), m0["px"] >= thr and m0["cross"] == 0, "%d Pixel, Fadenkreuz %d, Rechteck %s" % [m0["px"], m0["cross"], str(m0["rect"])])
	var im0 := await shot()
	im0.save_png("res://renders/t451_hand_leer.png")
	# T463: Unterarm bis an den Bildrand, Finger zaehlbar, Aermel in der Kleidungsfarbe
	check("T463 leere Hand: Unterarm reicht an die rechte/untere Bildkante (>= 200 Pixel im 12-px-Rand)", m0.get("edge", 0) >= 200, "%d Pixel" % m0.get("edge", 0))
	check("T463 leere Hand: Finger erkennbar (>= 4 getrennte Fingerspitzen in einer Pixelzeile)", finger_runs(m0) >= 4, "%d Stuecke" % finger_runs(m0))
	var eh_hand: Node3D = eh.get_node_or_null("Hand") if eh != null else null
	w.clothing.owned[&"wool_coat"] = true
	w.clothing.put_on(&"wool_coat")
	var mc: Dictionary = await px_of(eh_hand)
	var bare: Vector3 = m0.get("col", Vector3.ZERO)
	var coat: Vector3 = mc.get("col", Vector3.ZERO)
	(await shot()).save_png("res://renders/t463_mantel.png")
	w.clothing.take_off(&"wool_coat")
	var mc2: Dictionary = await px_of(eh_hand)
	check("T463 Aermel folgt der Kleidung: mit Wollmantel dunkler (mittlere Farbe der Hand), ausgezogen wieder wie vorher", bare.length() > 0.1 and coat.x < bare.x * 0.93 and (mc2.get("col", Vector3.ZERO) as Vector3).distance_to(bare) < 0.02, "Rot %.3f -> %.3f -> %.3f" % [bare.x, coat.x, (mc2.get("col", Vector3.ZERO) as Vector3).x])
	# T465: halb geschlossene leere Hand (T463-Stand: Spanne der Fingerspitzen 0 = Referenzwert unten)
	var span := tip_span(m0)
	var ref := int(TIP_SPAN_T463 * sqrt(k_area))
	check("T465 leere Hand: Finger halb geschlossen (Spanne der Fingerspitzen <= 60 %% von T463 = %d px)" % int(ref * 0.6), span > 0 and span <= ref * 0.6, "%d px (T463: %d)" % [span, ref])
	# --- Werkzeuge: Werkzeug bleibt sichtbar UND Hand zusaetzlich
	for id in [&"axe", &"torch", &"pickaxe", &"fishnet"]:
		hand.current = id
		hand._apply()
		hand._pose()
		var model: Node3D = hand._models[id]
		var hn: Node3D = model.get_node_or_null("Hand")
		var mh: Dictionary = await px_of(hn)
		var mt: Dictionary = await px_of(model)
		var tool_only: int = int(mt["px"]) - int(mh["px"])
		check("T463 %s: Unterarm/Hand laeuft aus dem Bild (>= 200 Pixel an der rechten/unteren Kante)" % id, mh.get("edge", 0) >= 200, "%d Pixel" % mh.get("edge", 0))
		(await shot()).save_png("res://renders/t463_%s.png" % id)
		check("%s: Werkzeug sichtbar (%d Pixel ohne Hand >= %d) und zusaetzlich Hand >= %d Pixel, Fadenkreuz frei" % [id, tool_only, int(thr2), int(thr2)], tool_only >= thr2 and mh["px"] >= thr2 and mh["cross"] == 0 and mt["cross"] == 0, "Hand %d, Fadenkreuz %d" % [mh["px"], mh["cross"]])
	# T465: Faust um den Stiel je Werkzeug und Bogenhand
	for id in [&"axe", &"torch", &"pickaxe", &"fishnet", &"bow"]:
		hand.current = id
		hand._apply()
		hand._pose()
		var hn: Node3D = hand._models[id].get_node_or_null("HandBack" if id == &"bow" else "Hand")
		var grip: Vector3 = Vector3(0, 0.0, 0) if id == &"bow" else HandTool.GRIP[id]
		var thumb_h: float = {&"axe": 0.050, &"pickaxe": 0.050, &"torch": 0.068, &"fishnet": 0.068, &"bow": 0.075}[id]
		await check_fist(id, str(id), hn, grip, thumb_h)
	# --- Hieb: Hand schwingt mit
	hand.current = &"axe"
	hand._apply()
	hand._pose()
	var ah: Node3D = hand._models[&"axe"].get_node_or_null("Hand")
	var q0 := Quaternion(ah.global_transform.basis.orthonormalized()) if ah != null else Quaternion.IDENTITY
	click(MOUSE_BUTTON_LEFT, true)
	click(MOUSE_BUTTON_LEFT, false)
	for i in 4:
		hand.advance(0.05)
	var q1 := Quaternion(ah.global_transform.basis.orthonormalized()) if ah != null else Quaternion.IDENTITY
	check("Hieb (echter Mausklick): nach 0,20 s hat sich die Hand um >= 0,5 rad gedreht", hand.is_swinging() and q0.angle_to(q1) >= 0.5, "%.2f rad" % q0.angle_to(q1))
	for i in 12:
		hand.advance(0.05)
	# T465: Handgelenk beim Hieb (echter Klick); Winkel aus dem Material, Wirkung im Bild = Pixel, die sich mit festgestelltem Gelenk unterscheiden
	var mat: ShaderMaterial = (ah as MeshInstance3D).material_override
	var angle := func() -> float:
		var v = mat.get_shader_parameter("wrist_angle")
		return float(v) if v != null else 0.0
	var seq := [angle.call()]
	click(MOUSE_BUTTON_LEFT, true)
	click(MOUSE_BUTTON_LEFT, false)
	var moved := 0
	var held := [0, 0]
	for step in [0.10, 0.10, 0.25]:
		hand.advance(step)
		seq.append(angle.call())
		if seq.size() == 3:   # Treffermoment
			var bent := await shot()
			mat.set_shader_parameter("wrist_angle", 0.0)
			var straight := await shot()
			mat.set_shader_parameter("wrist_angle", seq[2])
			for y in win.y:
				for x in win.x:
					var a := bent.get_pixel(x, y)
					var b := straight.get_pixel(x, y)
					if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.15:
						moved += 1
			bent.save_png("res://renders/t465_hieb.png")
			var gh := grip_of(hand._models[&"axe"], HandTool.GRIP[&"axe"], await px_of(ah), await px_of(stem_of(&"axe")), 0.05)
			held = gh["both"]
	check("T465 Handgelenk: Ruhe 0, nach 0,10 s >= 0,10 rad zurueck, nach 0,20 s >= 0,25 rad vor, nach 0,45 s < 0,10 rad", absf(seq[0]) < 0.01 and seq[1] <= -0.10 and seq[2] >= 0.25 and absf(seq[3]) < 0.10, "%.2f / %.2f / %.2f / %.2f rad" % seq)
	check("T465 Handgelenk im Bild: im Treffer >= %d Pixel anders als mit steifem Gelenk" % int(1000 * k_area), moved >= 1000 * k_area, "%d Pixel" % moved)
	check("T465 im Treffer bleibt die Faust am Stiel (Hand beidseits)", mini(held[0], held[1]) >= 4 * sqrt(k_area), "links %d, rechts %d" % held)
	for i in 12:
		hand.advance(0.05)
	# --- Bogen: zwei Haende
	hand.current = &"bow"
	hand._apply()
	hand._pose()
	var bm: Node3D = hand._models[&"bow"]
	var hb: Node3D = bm.get_node_or_null("HandBack")
	var hs: Node3D = bm.get_node_or_null("HandString")
	var cam: Camera3D = pl.camera
	var z0 := (cam.global_transform.affine_inverse() * hs.global_position).z if hs != null else 0.0
	click(MOUSE_BUTTON_LEFT, true)
	hand.advance(0.0)
	var nock_of := func() -> Vector2: return cam.unproject_position(bm.to_global(bm.get_node("NockedArrow").position)) * Vector2(win) / root.get_visible_rect().size
	var d_start := dist_to(await px_of(hs), nock_of.call()) if hs != null else 99.0
	for i in 14:
		hand.bow.advance(0.1)
		hand.advance(0.0)
	var z1 := (cam.global_transform.affine_inverse() * hs.global_position).z if hs != null else 0.0
	var mb: Dictionary = await px_of(hb)
	var ms: Dictionary = await px_of(hs)
	var ra: Rect2i = mb["rect"]
	var rb: Rect2i = ms["rect"]
	check("Bogen gespannt: zwei getrennte Haende, je >= %d Pixel (Ruecken %d, Sehne %d), Luecke >= 8 px zwischen ihren Pixeln, Fadenkreuz frei" % [int(thr2), mb["px"], ms["px"]], hand.bow.drawing and mb["px"] >= thr2 and ms["px"] >= thr2 and not touches(mb, ms, 8) and mb["cross"] == 0 and ms["cross"] == 0, "Ruecken %s, Sehne %s, Fadenkreuz %d/%d" % [str(ra), str(rb), mb["cross"], ms["cross"]])
	check("T463 Bogen gespannt: beide Haende mit Unterarm bis an den Bildrand (je >= 200)", mb.get("edge", 0) >= 200 and ms.get("edge", 0) >= 200, "Ruecken %d, Sehne %d Pixel" % [mb.get("edge", 0), ms.get("edge", 0)])
	check("Bogen: Sehnenhand wandert beim Spannen nach hinten (>= 0,05 m)", z1 - z0 >= 0.05, "%.3f m (z %.3f -> %.3f)" % [z1 - z0, z0, z1])
	var d_full := dist_to(ms, nock_of.call())
	check("T465 Zughand klemmt die Sehne: Handpixel <= %d px von der Sehnenmitte, bei Zug 0 und voll" % 3, d_start <= 3.0 and d_full <= 3.0, "%.1f px / %.1f px" % [d_start, d_full])
	var bs: Array = await back_of_hand(hb, bm)
	check("T478 Bogenhand gespannt: Handruecken links (>= %d Pixel und mehr als doppelt so viel wie rechts)" % int(100 * k_area), bs[0] >= 100 * k_area and bs[0] > 2 * bs[1], "links %d, rechts %d" % bs)
	var im1 := await shot()
	im1.save_png("res://renders/t451_bogen.png")
	click(MOUSE_BUTTON_LEFT, false)
	hand.bow.cancel()
	hand._pose()
	var mb2: Dictionary = await px_of(hb)
	check("Bogen entspannt: Bogenhand sichtbar (>= %d), Sehnenhand weg" % int(thr2), mb2["px"] >= thr2 and hs != null and not hs.visible, "%d Pixel, Sehnenhand sichtbar %s" % [mb2["px"], str(hs.visible if hs != null else "-")])
	# --- Schwimmen: Werkzeug weg und (T471, ersetzt T451) auch die leere Hand aus dem Bild
	hand.current = &"axe"
	hand._apply()
	pl.swimming = true
	for i in 12:
		hand.advance(0.05)
	var eh2: Node3D = hand.get("_empty_hand")
	var ms2: Dictionary = await px_of(eh2.get_node_or_null("Hand") if eh2 != null else null)
	var axe_vis: bool = hand._models[&"axe"].visible
	check("Schwimmen: Werkzeug weggesteckt, keine Hand im Bild", hand.current == &"" and not axe_vis and ms2["px"] == 0, "Hand %d Pixel, Axt sichtbar %s, current '%s'" % [ms2["px"], str(axe_vis), str(hand.current)])
	pl.swimming = false
	for i in 12:
		hand.advance(0.05)
	check("an Land: Axt kommt zurueck (Hand am Stiel, leere Hand weg)", hand.current == &"axe" and hand._models[&"axe"].visible and eh2 != null and not eh2.visible, "current '%s'" % str(hand.current))
	# --- Kosten
	var tris := 999
	if hand.has_method("hand_mesh"):
		var hm: ArrayMesh = hand.call("hand_mesh")
		tris = (hm.surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3 if hm.surface_get_arrays(0)[Mesh.ARRAY_INDEX] == null else (hm.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	hand.current = &"axe"
	hand._apply()
	hand._pose()
	await frames(3)
	var d1 := draw_calls()
	if ah != null:
		ah.visible = false
	await frames(3)
	var d0 := draw_calls()
	if ah != null:
		ah.visible = true
	var all_tris := {}
	if hand.has_method("grip_spec"):
		for pose in [&"empty", &"axe", &"pickaxe", &"torch", &"fishnet", &"bow", &"string"]:
			all_tris[pose] = (hand.call("hand_mesh", pose).surface_get_arrays(0)[Mesh.ARRAY_VERTEX] as PackedVector3Array).size() / 3
			tris = maxi(tris, all_tris[pose])
	check("Kosten: Hand <= 140 Dreiecke je Haltung (%s), +1 Draw Call je Hand (Axt mit Hand %d, ohne %d)" % [str(all_tris), d1, d0], tris <= 140 and d1 - d0 == 1, "%+d" % (d1 - d0))
	await dicht(pl, hand)
	await t471(pl, hand, flat)
	await t516(pl, hand, flat)
	await t499(pl, hand, flat)
	await t537(pl, hand, flat)
	print("CHECK Haende vorhanden (leere Hand als Knoten): ", "OK" if has_hand else "FAIL (alter Stand)")
	if not has_hand:
		fails += 1
	print("EGO-HANDS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
