extends SceneTree

## T64: Wasser ohne Hash-Gitter. Rendert eine Wasserflaeche (Draufsicht, Ortho 1000 m, feste Wellenzeit) bei 0 m und 2000 m
## Abstand zur Kartenmitte mit dem neuen und dem alten Shader (Hash fract(p*123.34)). Kennzahl: Periodizitaet der Helligkeit bei 125 m
## (Gitterabstand des Rauschens: Hash-Periode 50 Zellen bei Skala 0,40), Autokorrelation minus Kontrolle bei 90 m. Schreibt renders/47_water_near.png und 47_water_far.png. Aufruf ueber tools/water_check.sh.
var fails := 0
const OLD_HASH := "p = fract(p * vec2(123.34, 456.21));\n\tp += dot(p, p + 45.32);\n\treturn fract(p.x * p.y);"

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

## Test-Variante: Farbe = reine Wellenhoehe h0 (Kontrast sichtbar), optional mit dem alten Hash.
func variant(old: bool) -> Shader:
	var src: String = (load("res://shaders/water.gdshader") as Shader).code
	src = src.replace("col *= 1.0 + (h0 - 0.5) * 0.35;", "col = vec3(h0);")
	if not old:
		var t := Shader.new()
		t.code = src
		return t
	var a := src.find("float hash21(vec2 p) {")
	var b := src.find("float vnoise")
	var s := Shader.new()
	s.code = src.substr(0, a) + "float hash21(vec2 p) {\n\t" + OLD_HASH + "\n}\n\n" + src.substr(b)
	return s

func shot(shader: Shader, cx: float) -> Image:
	var holder := Node3D.new()
	root.add_child(holder)
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("time_override", 3.0)
	m.set_shader_parameter("debug_mode", 3)
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(1400, 1400)
	mi.mesh = q
	mi.material_override = m
	mi.position = Vector3(cx, 0, 0)
	holder.add_child(mi)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1000.0 * 720.0 / 1280.0
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.position = Vector3(cx, 50, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	holder.add_child(cam)
	cam.current = true
	for i in 5:
		await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	holder.queue_free()
	await process_frame
	return img

## Periodizitaet: Korrelation des Bildes mit sich selbst bei Verschiebung um 125 m (Gitterabstand des Rauschens, Skala 0,40)
## minus Korrelation bei 90 m (Kontrolle, kein Gitterabstand). Zufaelliges Rauschen: ~0; Kacheln: deutlich > 0.
func lum_grid(img: Image) -> PackedFloat32Array:
	var g := PackedFloat32Array()
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			g.append(0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b)
	return g

func shift_corr(g: PackedFloat32Array, w: int, h: int, dx: int) -> float:
	var n := 0
	var sa := 0.0
	var sb := 0.0
	var saa := 0.0
	var sbb := 0.0
	var sab := 0.0
	for y in range(0, h, 2):
		for x in range(0, w - dx):
			var a := g[y * w + x]
			var b := g[y * w + x + dx]
			n += 1
			sa += a
			sb += b
			saa += a * a
			sbb += b * b
			sab += a * b
	var cov := sab / n - (sa / n) * (sb / n)
	var va := saa / n - (sa / n) * (sa / n)
	var vb := sbb / n - (sb / n) * (sb / n)
	return cov / sqrt(maxf(va * vb, 1e-12))

func grid_contrast(img: Image, _cx: float) -> float:
	var g := lum_grid(img)
	var w := img.get_width()
	var h := img.get_height()
	var px_per_m := float(w) / 1000.0
	return shift_corr(g, w, h, roundi(125.0 * px_per_m)) - shift_corr(g, w, h, roundi(90.0 * px_per_m))

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("res://renders")
	root.size = Vector2i(1280, 720)
	var news := variant(false)
	var olds := variant(true)
	var res := {}
	for cx: float in [0.0, 2000.0]:
		for tag: String in ["neu", "alt"]:
			var img: Image = await shot(news if tag == "neu" else olds, cx)
			res[[tag, cx]] = grid_contrast(img, cx)
			if true:
				img.save_png("res://renders/47_water_%s%s.png" % ["near" if cx == 0.0 else "far", "" if tag == "neu" else "_old"])
	for cx: float in [0.0, 2000.0]:
		print("INFO T64 Abstand %d m: Periodizitaet (Korrelation bei 125 m minus 90 m) neu %.3f, alt %.3f" % [int(cx), res[["neu", cx]], res[["alt", cx]]])
		check("kein Gitter bei %d m" % int(cx), res[["neu", cx]] < 0.05, "%.3f (Grenze 0.05)" % res[["neu", cx]])
	quit(1 if fails > 0 else 0)
