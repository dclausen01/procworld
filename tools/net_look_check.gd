extends SceneTree

## T431: Fischernetz als Netz erkennbar. Buehne: ruhige Wasserflaeche (ungeschattete Ebene, Wasserfarbe), Kamera 6 m schraeg von oben, 1280x720;
## das Netz ist der echte Fishing-Knoten (Fishing._build / _show_net / advance), nicht ein Nachbau. Gemessen wird im gerenderten Bild:
## Offenheit, groesste einfarbige Flaeche, Farbton, Speichen und Ringe (Scan entlang der projizierten Kurven), Schliessen, Durchhang.
## Alter Stand (Zylinderscheibe): Offenheit ~0 %, eine Flaeche > 20000 Pixel -> rot.

var fails := 0
const WATER := Color(0.12, 0.30, 0.46)
const LEVEL := 0.0
const SPOKES := 8   # Ticket T431, unabhaengig vom Code (der alte Stand laeuft mit derselben Pruefung)
const SAG := 0.18

static func sag_at(rho: float) -> float:
	return -SAG * (1.0 - rho * rho)

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func dist(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)

## true, wenn der Pixel nicht mehr nach reinem Wasser aussieht
func is_net(c: Color) -> bool:
	return dist(c, WATER) > 0.30   # Seil oder Senker; die schwache Masche (Deckkraft 0,16) zaehlt als Wasser

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	root.size = Vector2i(1280, 720)
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = WATER
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment = e
	root.add_child(env)
	var plane := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(80, 80)
	plane.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(WATER.r, WATER.g, WATER.b, 0.7)   # wie das Spielwasser: durchscheinend, schreibt keine Tiefe
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	wm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	plane.material_override = wm
	plane.position.y = LEVEL
	root.add_child(plane)
	var cam := Camera3D.new()
	cam.fov = 70.0
	root.add_child(cam)
	var cpos := Vector3(0, 6.0 * sin(deg_to_rad(40)), 6.0 * cos(deg_to_rad(40)))   # 6 m Abstand, 40 Grad ueber dem Wasser
	cam.global_transform = Transform3D(Basis.looking_at(-cpos, Vector3.UP), cpos)
	cam.current = true
	var f := Fishing.new()
	root.add_child(f)
	f.camera = cam
	f.set_process(false)   # die Zeit laeuft von Hand (advance), nicht nebenher
	f._build()
	await frames(3)
	var centre := Vector3(0, 0.015, 0)
	f.radius = Fishing.R_OPEN
	f._show_net(centre)
	await frames(8)
	var img := await shot()
	DirAccess.make_dir_recursive_absolute("res://docs/bilder/t431")
	img.save_png("res://docs/bilder/t431/t431_netz.png")
	# Netzflaeche im Bild: Ellipse um die Projektion des Randes
	var cpx := cam.unproject_position(centre)
	var rim: Array = []
	var minx := 99999
	var maxx := -1
	var miny := 99999
	var maxy := -1
	for k in 72:
		var a := TAU * k / 72.0
		var q := cam.unproject_position(centre + Vector3(cos(a), 0, sin(a)) * Fishing.R_OPEN)
		rim.append(q)
		minx = mini(minx, int(q.x))
		maxx = maxi(maxx, int(q.x))
		miny = mini(miny, int(q.y))
		maxy = maxi(maxy, int(q.y))
	var rx := (maxx - minx) * 0.5
	var ry := (maxy - miny) * 0.5
	var inside := func(x: int, y: int) -> bool:
		var dx := (x - (minx + maxx) * 0.5) / rx
		var dy := (y - (miny + maxy) * 0.5) / ry
		return dx * dx + dy * dy <= 0.92
	var n_in := 0
	var n_open := 0
	var n_hue := 0
	var n_cyan := 0
	var hs := 0.0
	var ss := 0.0
	var n_rope := 0
	var qmap := {}
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			if not inside.call(x, y):
				continue
			n_in += 1
			var c := img.get_pixel(x, y)
			if not is_net(c):
				n_open += 1
			else:
				n_rope += 1
				if c.s > 0.45 and c.h * 360.0 >= 170.0 and c.h * 360.0 <= 200.0:
					n_cyan += 1
				if dist(c, Color(0.72, 0.66, 0.52)) < 0.5 or c.v < 0.35:
					hs += c.h * 360.0
					ss += c.s
					n_hue += 1
			var key := Vector3i(int(img.get_pixel(x, y).r * 31), int(img.get_pixel(x, y).g * 31), int(img.get_pixel(x, y).b * 31))
			qmap[Vector2i(x, y)] = key
	var open_pct := 100.0 * n_open / maxf(n_in, 1)
	check("Offenheit: >= 45 %% der Pixel im Netzrechteck sind Wasser (durch das Netz sichtbar), %.1f %% (%d von %d)" % [open_pct, n_open, n_in], open_pct >= 45.0, "")
	# groesste zusammenhaengende Flaeche gleicher Farbe (5 Bit je Kanal) im Netzrechteck, Wasser ausserhalb nicht mitgezaehlt
	var seen := {}
	var biggest := 0
	var biggest_col := Vector3i.ZERO
	for pk in qmap.keys():
		if seen.has(pk):
			continue
		var col: Vector3i = qmap[pk]
		var stack := [pk]
		seen[pk] = true
		var sz := 0
		while not stack.is_empty():
			var cur: Vector2i = stack.pop_back()
			sz += 1
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var nb: Vector2i = cur + d
				if qmap.has(nb) and not seen.has(nb) and qmap[nb] == col:
					seen[nb] = true
					stack.append(nb)
		if sz > biggest:
			biggest = sz
			biggest_col = col
	check("Keine grosse einfarbige Flaeche: groesste zusammenhaengende Flaeche gleicher Farbe %d Pixel (< 4000)" % biggest, biggest < 4000, "")
	var mh := hs / maxf(n_hue, 1)
	var ms := ss / maxf(n_hue, 1)
	# mittlerer Farbton der Seil-Pixel (hellere, nicht Senker): nur Pixel, die Seilfarbe nahekommen
	var hues := []
	var sats := []
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			if inside.call(x, y):
				var c := img.get_pixel(x, y)
				if c.v > 0.65 and is_net(c):
					hues.append(c.h * 360.0)
					sats.append(c.s)
	hues.sort()
	sats.sort()
	var nr := hues.size()
	var mhue: float = hues[nr / 2] if nr > 0 else -1.0
	var msat: float = sats[nr / 2] if nr > 0 else -1.0
	check("Farbe: Median-Farbton der hellen Netz-Pixel gelblich-beige (30-60 Grad, Saettigung <= 0,45): %.1f Grad, S %.2f (%d Pixel)" % [mhue, msat, nr], nr > 30 and mhue >= 30.0 and mhue <= 60.0 and msat <= 0.45, "")
	var cy := _cyan_pixels(img, inside, minx, maxx, miny, maxy)
	check("Kein altes Tuerkis: Netz-Pixel mit Farbton 170-200 Grad, Saettigung > 0,45 und Helligkeit > 0,5 (Wasserfarbe ausgenommen): %d" % cy, cy == 0, "")
	# Struktur: Speichen = Seil-Treffer auf der Kurve rho 0,85 (8 Unterbrechungen), Ringe = Treffer entlang eines Strahls zwischen zwei Speichen
	var spokes := _runs_on(img, cam, centre, func(t: float): return Vector3(cos(TAU * t), 0, sin(TAU * t)) * 0.85 * Fishing.R_OPEN + Vector3(0, sag_at(0.85) , 0), 720)
	check("Speichen sichtbar: >= 8 Seil-Unterbrechungen auf dem Kreis bei 85 %% Radius: %d" % spokes, spokes >= 8, "")
	var ang := TAU * 0.5 / SPOKES   # mitten zwischen zwei Speichen
	var ring_pos := _ray_hits(img, cam, centre, ang)
	var want := [0.4, 0.7, 1.0]
	var ok_r := ring_pos.size() >= 3
	var txt := ""
	for wv in want:
		var hit := false
		for rp in ring_pos:
			if absf(rp - wv) <= 0.15 * wv + 0.02:
				hit = true
		ok_r = ok_r and hit
	for rp in ring_pos:
		txt += "%.2f " % rp
	check("Ringe sichtbar: Seil-Treffer entlang eines Strahls zwischen zwei Speichen bei 40/70/100 %% (+-15 %%): [%s]" % txt.strip_edges(), ok_r, "")
	# Durchhang und Rand
	var aabb: AABB = f._net.mesh.get_aabb()
	var sag: float = -aabb.position.y * f._net.scale.y
	check("Durchhang 0,18 +-0,03 m: %.3f m (tiefster Punkt unter dem Knoten)" % sag, absf(sag - 0.18) <= 0.03, "")
	check("Rand liegt auf der Wasseroberflaeche (+-0,05 m): Knoten %.3f m ueber dem Wasser, Rand = Knotenhoehe" % (f._net.global_position.y - LEVEL), absf(f._net.global_position.y - LEVEL) <= 0.05, "")
	var mat: Material = f._net.material_override
	if mat == null:
		mat = (f._net.mesh as Mesh).surface_get_material(0)
	var alpha: float = (mat as BaseMaterial3D).albedo_color.a
	check("Deckkraft der Masche <= 0,20: %.2f" % alpha, alpha <= 0.20, "")
	# Schliessen: echter Ablauf (advance im Zustand HAUL), Radius und Seile im Bild
	f.state = Fishing.S.HAUL
	f.t = 0.0
	f.target = centre - Vector3(0, 0.015, 0)
	f.will_catch = false
	var r0: float = f.radius
	var t_total := 0.0
	while f.state == Fishing.S.HAUL and t_total < 2.0:
		f.advance(1.0 / 60.0)
		t_total += 1.0 / 60.0
		if t_total > 0.78 - 1.0 / 60.0:
			break
	var r_end: float = f.radius
	f._line.visible = false
	f._float.visible = false
	f.radius = Fishing.R_CLOSED
	f._show_net(centre + Vector3(0, 0.3, 0))
	f.radius = Fishing.R_CLOSED
	f._show_net(centre + Vector3(0, 0.3, 0))
	# Netz in jeder Schliess-Stufe im Bild (Radius 1,4 / 1,0 / 0,6 / 0,3 m): Seil-/Senkerpixel je Stufe
	# Nach der langen CPU-Auswertung oben bleibt das erste Bild leer (Renderthread haengt hinterher): ein Probebild verwerfen, danach sind alle Stufen gueltig
	f.radius = Fishing.R_OPEN
	f._show_net(centre)
	await frames(8)
	await shot()
	var steps_px := []
	for rr in [1.4, 1.0, 0.6, Fishing.R_CLOSED]:
		f._line.visible = false
		f._float.visible = false
		f.radius = rr
		f._show_net(centre + Vector3(0, 0.3 * (1.0 - (rr - Fishing.R_CLOSED) / (Fishing.R_OPEN - Fishing.R_CLOSED)), 0))
		await frames(8)
		var tm := await shot()
		var c2 := 0
		for yy in range(0, 720):
			for xx in range(0, 1280):
				if is_net(tm.get_pixel(xx, yy)):
					c2 += 1
		steps_px.append(c2)
	check("Schliess-Stufen: Seil-Pixel im Bild bei Radius 1,4 / 1,0 / 0,6 / 0,3 m = %s (jede Stufe > 40, Seile bleiben sichtbar)" % str(steps_px), steps_px.min() > 40, "")
	f.radius = Fishing.R_CLOSED
	f._show_net(centre + Vector3(0, 0.3, 0))
	await frames(8)
	var closed := await shot()
	closed.save_png("res://docs/bilder/t431/t431_geschlossen.png")
	var px_closed := 0
	var cp := cam.unproject_position(centre + Vector3(0, 0.3, 0))
	var near := cam.unproject_position(centre + Vector3(0.3, 0.3, 0)).distance_to(cp)
	for y in range(int(cp.y - near * 1.3), int(cp.y + near * 1.3)):
		for x in range(int(cp.x - near * 1.3), int(cp.x + near * 1.3)):
			if is_net(closed.get_pixel(x, y)):
				px_closed += 1
	check("Schliessen: Radius %.2f -> %.2f m in %.2f s (Zustand Einholen, echte advance-Schritte), Netz bleibt im Bild (%d Pixel, Speichen/Ringe nicht zum Punkt kollabiert)" % [r0, r_end, t_total, px_closed], r_end <= 0.35 and px_closed >= 80, "")
	print(("NET-LOOK OK" if fails == 0 else "NET-LOOK ROT (%d)" % fails))
	quit(1 if fails > 0 else 0)

func _cyan_pixels(img: Image, inside: Callable, minx: int, maxx: int, miny: int, maxy: int) -> int:
	var n := 0
	for y in range(miny, maxy + 1):
		for x in range(minx, maxx + 1):
			if inside.call(x, y):
				var c := img.get_pixel(x, y)
				var hd := c.h * 360.0
				if dist(c, WATER) > 0.30 and c.s > 0.45 and hd >= 170.0 and hd <= 200.0 and c.v > 0.5:
					n += 1
	return n

## Anzahl der Seil-Laeufe (zusammenhaengende Treffer) entlang einer geschlossenen Kurve t in [0,1)
func _runs_on(img: Image, cam: Camera3D, centre: Vector3, curve: Callable, steps: int) -> int:
	var runs := 0
	var prev := false
	var first := false
	for i in steps:
		var p: Vector3 = centre + curve.call(float(i) / steps)
		var q := cam.unproject_position(p)
		var hit := _rope_near(img, q)
		if i == 0:
			first = hit
		if hit and not prev:
			runs += 1
		prev = hit
	if prev and first and runs > 1:
		runs -= 1
	return runs

func _rope_near(img: Image, q: Vector2) -> bool:
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			var c := img.get_pixel(int(q.x) + dx, int(q.y) + dy)
			if c.v > 0.5 and dist(c, Color(0.72, 0.66, 0.52)) < 0.35 and dist(c, WATER) > 0.25:
				return true
	return false

## Positionen (Anteil am Radius) der Seil-Laeufe auf einem Strahl vom Mittelpunkt zum Rand
func _ray_hits(img: Image, cam: Camera3D, centre: Vector3, ang: float) -> Array:
	var out := []
	var prev := false
	var start := 0.0
	var n := 300
	for i in range(0, n + 1):
		var rho := float(i) / n * 1.08
		var p := centre + Vector3(cos(ang) * rho * Fishing.R_OPEN, sag_at(minf(rho, 1.0)), sin(ang) * rho * Fishing.R_OPEN)
		var hit := _rope_near(img, cam.unproject_position(p))
		if hit and not prev:
			start = rho
		if (not hit) and prev:
			out.append((start + float(i - 1) / n * 1.08) * 0.5)
		prev = hit
	return out
