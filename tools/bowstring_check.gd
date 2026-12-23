extends SceneTree

## T164: Bogensehne. Eigene Szene: Ansichtsmodell des Bogens freigestellt vor Himmel, von der Seite mit orthografischer Kamera (feste Pixel je Meter),
## ungespannt / halb / voll gespannt. Pixelprobe: ungespannt ist die Sehne eine Gerade zwischen den Nocken (Abweichung < 1 px je 10 px) mit >= 3 px Abstand
## zum Holz in der Mitte; voll gespannt wandert die Mitte >= 0,12 m zum Schuetzen, die Enden bleiben an den Nocken (< 2 px); der Pfeil liegt auf der Sehne
## (<= 2 px) und wandert mit. Dazu der Blick aus dem Auge (Bogenruecken zum Ziel, Sehne zum Schuetzen). Render 115 (2 x 2).
var fails := 0
const W := 1280
const H := 720
const PPM := 900.0   ## Pixel je Meter (orthografisch: size 0,8 m auf 720 px)
var cam: Camera3D
var hand: HandTool
var bowm: Node3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

## Seitenansicht: Kamera auf +X schaut nach -X; Bildspalte waechst mit -z (nach rechts = zum Ziel), Bildzeile mit -y. px -> (z, y) in m.
func to_m(px: Vector2) -> Vector2:
	return Vector2(-(px.x - W / 2.0) / PPM, -(px.y - H / 2.0) / PPM)

func to_px(z: float, y: float) -> Vector2:
	return Vector2(W / 2.0 - z * PPM, H / 2.0 - y * PPM)

static func is_string(c: Color) -> bool:
	return c.r > 0.62 and c.g > 0.62 and absf(c.r - c.g) < 0.1 and c.b > 0.5 and c.b < c.r + 0.05

static func is_brown(c: Color) -> bool:
	return c.r > 0.18 and c.r > c.g + 0.06 and c.g > c.b + 0.03 and c.b < 0.4

## Sehne: je Bildzeile der Schwerpunkt der Sehnenpixel. {rows: {y: x}}
func string_rows(img: Image) -> Dictionary:
	var rows := {}
	for y in H:
		var sx := 0.0
		var n := 0
		var last := -10
		for x in range(W / 2 - 400, W / 2 + 200):   # nur der linke zusammenhaengende Block (rechts davon liegt in der Mitte die Pfeilspitze)
			if is_string(img.get_pixel(x, y)):
				if n > 0 and x - last > 3:
					break
				sx += x
				n += 1
				last = x
		if n > 0:
			rows[y] = sx / n
	return rows

func set_draw(frac: float) -> void:
	hand.bow.drawing = frac > 0.0
	hand.bow.draw_t = frac * Bow.DRAW_S
	hand.advance(0.0)
	bowm.position = Vector3.ZERO
	bowm.rotation = Vector3.ZERO
	(bowm.get_node("NockedArrow") as Node3D).basis = Basis.IDENTITY   # T537: der Pfeil zielt sonst zum Fadenkreuz; wie der Bogen gerade gestellt (Richtung: ego_hands_check)

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

## Auswertung einer Seitenansicht: Enden (oberste/unterste Sehnenzeile), Mitte, Geradheit, Abstand zum Holz, Pfeil.
func analyse(img: Image) -> Dictionary:
	var rows := string_rows(img)
	var ys := rows.keys()
	ys.sort()
	var top: int = ys[0]
	var bot: int = ys[-1]
	var mid := int(round((top + bot) / 2.0))
	var mx: float = float(rows.get(mid, rows[ys[ys.size() / 2]]))
	# Geradheit gegen die Chorda zwischen den Enden
	var p0 := Vector2(rows[top], top)
	var p1 := Vector2(rows[bot], bot)
	var max_dev := 0.0
	for y in ys:
		var u := (float(y) - top) / maxf(bot - top, 1.0)
		max_dev = maxf(max_dev, absf(rows[y] - lerpf(p0.x, p1.x, u)))
	# Holz in der Mittelzeile (+-2 Zeilen): Spalte des Holzpixels, das der Sehne am naechsten liegt (Holz liegt rechts davon, zum Ziel)
	var wood_gap := 1e9
	for y in range(mid - 2, mid + 3):
		for x in range(W / 2 - 400, W / 2 + 200):
			var c := img.get_pixel(x, y)
			if is_brown(c) and absf(float(y) - H / 2.0) > 14.0 - 14.0:   # in der Mittelzeile liegt auch der Pfeil: nur Holz rechts der Sehne zaehlt unten
				pass
	# Holzpixel ausserhalb des Pfeilstreifens (Pfeil: Zeilen |y - Mitte| <= 9 px): Holz in Zeilen 12..30 px ueber der Mitte, naechstes zur Sehne
	for y in range(mid - 30, mid - 12):
		for x in range(W / 2 - 400, W / 2 + 200):
			if is_brown(img.get_pixel(x, y)) and rows.has(y):
				wood_gap = minf(wood_gap, float(x) - rows[y])
	# Pfeil: braune Pixel im Streifen der Mittelzeile, links (zum Schuetzen) bis wohin?
	var arrow_rear := -1.0
	var arrow_front := -1.0
	for y in range(mid - 4, mid + 5):
		for x in range(W / 2 - 400, W / 2 + 400):
			if is_brown(img.get_pixel(x, y)):
				if arrow_rear < 0.0 or x < arrow_rear:
					arrow_rear = x
				arrow_front = maxf(arrow_front, x)
	# Enden auf der Mittellinie: Gerade durch die Zeilen 4..30 px innen, ausgewertet in der Zeile der Nocke (die Ecke des gedrehten Stabs zaehlt nicht)
	var nk := HandTool.bow_nock()
	var ny_top := to_px(nk.z, nk.y).y
	var ny_bot := to_px(nk.z, -nk.y).y
	var e_top := Vector2(_fit_x(rows, top + 4, top + 30, ny_top), ny_top)
	var e_bot := Vector2(_fit_x(rows, bot - 30, bot - 4, ny_bot), ny_bot)
	return {"top": e_top, "bot": e_bot, "nock_top": to_px(nk.z, nk.y), "nock_bot": to_px(nk.z, -nk.y), "mid_x": mx, "mid_y": mid, "dev": max_dev, "len": float(bot - top), "wood_gap": wood_gap, "arrow_rear": arrow_rear, "arrow_front": arrow_front, "n": rows.size()}

## Gerade durch die Sehnen-Schwerpunkte der Zeilen y0..y1 (kleinste Quadrate), ausgewertet bei y.
static func _fit_x(rows: Dictionary, y0: int, y1: int, y: float) -> float:
	var n := 0.0
	var sy := 0.0
	var sx := 0.0
	var syy := 0.0
	var sxy := 0.0
	for r in range(y0, y1 + 1):
		if rows.has(r):
			n += 1.0
			sy += r
			sx += rows[r]
			syy += r * r
			sxy += r * float(rows[r])
	var den := n * syy - sy * sy
	if n < 2.0 or absf(den) < 1e-9:
		return sx / maxf(n, 1.0)
	var k := (n * sxy - sy * sx) / den
	return (sx - k * sy) / n + k * y

func _initialize() -> void:
	ToolGuard.watch(self, 200.0)
	await process_frame
	var scene := Node3D.new()
	root.add_child(scene)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.30, 0.52, 0.92)   # Himmel
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	scene.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.light_energy = 0.6
	scene.add_child(sun)
	sun.look_at_from_position(Vector3(3, 1, 0.5), Vector3.ZERO)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = H / PPM
	scene.add_child(cam)
	cam.look_at_from_position(Vector3(2, 0, 0), Vector3.ZERO)
	cam.current = true
	var inv := Inventory.new()
	inv.items = {&"arrow": 4}
	hand = HandTool.new()
	var b := Bow.new()
	b.inventory = inv
	scene.add_child(b)
	b.set_process(false)
	hand.bow = b
	hand.setup(inv, null, null)
	scene.add_child(hand)
	hand.set_process(false)
	hand.owned[&"bow"] = true
	hand.select(&"bow")
	bowm = hand._models[&"bow"]
	bowm.get_parent().remove_child(bowm)
	scene.add_child(bowm)
	for hn in ["HandBack", "HandString"]:   # T451: die Haende gehoeren nicht zur Sehnenprobe (Pixelmessung der Sehne allein)
		if bowm.get_node_or_null(hn) != null:
			bowm.get_node(hn).free()

	set_draw(0.0)
	var img0: Image = await shot()
	set_draw(0.5)
	var img5: Image = await shot()
	set_draw(1.0)
	var img1: Image = await shot()
	var a0 := analyse(img0)
	var a5 := analyse(img5)
	var a1 := analyse(img1)
	for pair in [["ungespannt", a0], ["halb", a5], ["voll", a1]]:
		var a: Dictionary = pair[1]
		print("METRIC %s: Sehne %d Zeilen, Enden %s / %s px, Mitte x %.1f px (z %.3f m), groesste Abweichung von der Chorda %.2f px auf %.0f px, Abstand Holz %.1f px, Pfeil %s..%s px" % [pair[0], a["n"], str(a["top"]), str(a["bot"]), a["mid_x"], to_m(Vector2(a["mid_x"], 0)).x, a["dev"], a["len"], a["wood_gap"], str(a["arrow_rear"]), str(a["arrow_front"])])
	check("T164 ungespannt: Sehne ist eine Gerade zwischen den Nocken (Abweichung < 1 px je 10 px Laenge)", a0["n"] > 200 and a0["dev"] / a0["len"] * 10.0 < 1.0 and a0["dev"] <= 2.0, "%.2f px auf %.0f px" % [a0["dev"], a0["len"]])
	check("T164 ungespannt: Sehne liegt nicht auf, >= 3 px Abstand zum Holz nahe der Mitte", a0["wood_gap"] >= 3.0 and a0["wood_gap"] < 1e8, "%.1f px" % a0["wood_gap"])
	var pull: float = (float(a0["mid_x"]) - float(a1["mid_x"])) / PPM
	var end_dev: float = maxf((a0["top"] as Vector2).distance_to(a1["top"]), (a0["bot"] as Vector2).distance_to(a1["bot"]))
	var nock_dev: float = 0.0
	for a in [a0, a1]:
		nock_dev = maxf(nock_dev, maxf((a["top"] as Vector2).distance_to(a["nock_top"]), (a["bot"] as Vector2).distance_to(a["nock_bot"])))
	print("METRIC enden auf der mittellinie: ungespannt %s / %s, voll %s / %s px, Nocken %s / %s px, groesste Abweichung zur Nocke %.1f px" % [str(a0["top"]), str(a0["bot"]), str(a1["top"]), str(a1["bot"]), str(a0["nock_top"]), str(a0["nock_bot"]), nock_dev])
	print("METRIC spannen: Mitte wandert %.3f m (%.0f px) zum Schuetzen (halb %.3f m), Enden weichen %.1f px ab" % [pull, a0["mid_x"] - a1["mid_x"], (a0["mid_x"] - a5["mid_x"]) / PPM, end_dev])
	check("T164 voll gespannt: Sehnenmitte >= 0,12 m zum Schuetzen", pull >= 0.12, "%.3f m" % pull)
	check("T164 voll gespannt: Enden bleiben an den Nocken (< 2 px gegenueber ungespannt und gegenueber der Nocke)", end_dev < 2.0 and nock_dev < 2.0, "%.1f / %.1f px" % [end_dev, nock_dev])
	check("T164 gespannt: V-Form (Mitte weiter hinten als die Enden, Abweichung von der Chorda > 20 px)", a1["dev"] > 20.0, "%.1f px" % a1["dev"])
	var touch5: float = absf(a5["arrow_rear"] - a5["mid_x"])
	var touch1: float = absf(a1["arrow_rear"] - a1["mid_x"])
	print("METRIC pfeil: hinteres Ende halb %.0f px / voll %.0f px, Sehnenmitte %.0f / %.0f px, Abstand %.1f / %.1f px" % [a5["arrow_rear"], a1["arrow_rear"], a5["mid_x"], a1["mid_x"], touch5, touch1])
	check("T164 Pfeil liegt auf der Sehne (Abstand <= 2 px, halb und voll) und wandert mit", touch5 <= 2.0 and touch1 <= 2.0 and a1["arrow_rear"] < a5["arrow_rear"] - 30.0, "%.1f / %.1f px" % [touch5, touch1])
	var nock_ok: bool = to_m(a0["mid_x"] * Vector2.RIGHT).x > 0.05
	check("T164 Sehne zum Schuetzen (z > 0), Bogenruecken zum Ziel", nock_ok, "Sehne bei z %.3f m" % to_m(Vector2(a0["mid_x"], 0)).x)

	# --- Blick aus dem Auge ---
	scene.remove_child(bowm)
	hand._pivot.add_child(bowm)
	var eye := Camera3D.new()
	eye.fov = 75.0
	scene.add_child(eye)
	eye.current = true
	hand.get_parent().remove_child(hand)
	eye.add_child(hand)
	bowm.rotation = Vector3(0, 0, 0.35)
	hand.bow.drawing = false
	hand.advance(0.0)
	bowm.rotation.z = 0.35
	var e0: Image = await shot()
	hand.bow.drawing = true
	hand.bow.draw_t = Bow.DRAW_S
	hand.advance(0.0)
	var e1: Image = await shot()
	var out := Image.create(W, H, false, Image.FORMAT_RGB8)
	for pair in [[img0, Vector2i(0, 0)], [img1, Vector2i(W / 2, 0)], [e0, Vector2i(0, H / 2)], [e1, Vector2i(W / 2, H / 2)]]:
		var im: Image = (pair[0] as Image).duplicate()
		im.convert(Image.FORMAT_RGB8)
		im.resize(W / 2, H / 2, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(im, Rect2i(0, 0, W / 2, H / 2), pair[1])
	out.save_png(ProjectSettings.globalize_path("res://renders/115_bogen_sehne.png"))
	print("INFO Render renders/115_bogen_sehne.png (oben Seitenansicht ungespannt / voll gespannt, Schuetze links; unten Blick aus dem Auge)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
