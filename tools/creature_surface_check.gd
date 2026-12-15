extends SceneTree

## T342: Oberflaeche der Kreaturen (Facettenraster, Rauschen, Dunkelrand). Aufruf ueber tools/creature_surface_check.sh. Modi:
##   mode=geometry  (kopflos) Raster je Seite (Rumpf 6-10, Kopf 4-6, Bein 3-4), Dreiecke nicht mehr als am Stand 2924, Wicklung, Grenzfaelle, Stufen 0/2 unveraendert,
##                  Shader-Staerken je Stufe, Rauschbild (Groesse, Mittel, kein Zeitparameter im Shader), Kampfkonstanten (Hash).
##   mode=images    a=<Ordner> f=<Ordner> n=<Ordner>: Bilder von RenderRound.creature_shots (Albedo-Ansicht; a = voll, f = ohne Streuung/Oberflaeche/Rand, n = ohne Rand).
##                  Streuung = Standardabweichung/Mittel des Verhaeltnisses a/f je Pixel ueber der Koerperflaeche (Maske: Pixel, die sich gegen das Leerbild aendern,
##                  2 Pixel (8 m) bzw. 1 Pixel (40 m) abgetragen). Helligkeit = Luma der Anzeigewerte (sRGB), wie im Bild gesehen.
var fails := 0
var args := {}

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

static func tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		t += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return t

static func body_tris(m: Mesh) -> int:
	return (m.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3

## Flaechen je Seite: Dreiecke, deren Normale die Seitenachse (+/-) um weniger als 45 Grad trifft, durch 2.
static func faces_on_side(v: PackedVector3Array, ix: PackedInt32Array, axis: Vector3) -> int:
	var n := 0
	for t in range(0, ix.size(), 3):
		var fn := FormStyle.face_normal(v[ix[t]], v[ix[t + 1]], v[ix[t + 2]])
		if fn.dot(axis) > 0.7:
			n += 1
	return n / 2

func build_box(s: Vector3, rot: Basis = Basis.IDENTITY, c: Vector3 = Vector3.ZERO) -> Array:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var cl := PackedColorArray()
	var ix := PackedInt32Array()
	CreatureSurface.grid_box(v, n, cl, ix, c, s, Color(0.5, 0.5, 0.5), rot)
	return [v, n, cl, ix]

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.contains("="):
			args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	var mode: String = args.get("mode", "geometry")
	match mode:
		"geometry":
			geometry()
		"images":
			images()
	print("CREATURE-SURFACE ", mode, " ", "OK" if fails == 0 else "ROT (%d)" % fails)
	quit(0 if fails == 0 else 1)

# ---------------------------------------------------------------- geometry
func geometry() -> void:
	FormStyle.set_all(FormStyle.MID)
	CreatureSurface.sync()
	# Raster je Seite: Rumpf (Wolf), Kopf (Wolf), Bein (Wolf), Sattelgurt
	var torso := build_box(Vector3(0.36, 0.38, 1.1))
	var head := build_box(Vector3(0.28, 0.3, 0.36))
	var leg := build_box(Vector3(0.1, 0.44, 0.1))
	for ax in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var nt := faces_on_side(torso[0], torso[3], ax)
		check("Rumpf Seite %s 6-10 Flaechen" % ax, nt >= 6 and nt <= 10, "%d" % nt)
		var nh := faces_on_side(head[0], head[3], ax)
		check("Kopf Seite %s 4-6 Flaechen" % ax, nh >= 4 and nh <= 6, "%d" % nh)
	# Bein: lange Seiten 3-4 Flaechen, Kappen 1 (Ober-/Unterseite zaehlt nicht als Seite)
	for ax in [Vector3.RIGHT, Vector3.LEFT, Vector3.BACK, Vector3.FORWARD]:
		var nl := faces_on_side(leg[0], leg[3], ax)
		check("Bein Seite %s 3-4 Flaechen" % ax, nl >= 3 and nl <= 4, "%d" % nl)
	check("Rumpf 108 Dreiecke", (torso[3] as PackedInt32Array).size() / 3 == 108, "%d" % ((torso[3] as PackedInt32Array).size() / 3))
	# Flach: je Dreieck eine Normale; Wicklung nach aussen; keine entarteten; Streuung nur nach unten
	var bad_out := 0
	var bad_flat := 0
	var jit_max := 0.0
	for b in [torso, head, leg, build_box(Vector3(0.5, 0.2, 0.9), Basis(Vector3(1, 2, 3).normalized(), 0.9), Vector3(3, 1, -2))]:
		var v: PackedVector3Array = b[0]
		var nn: PackedVector3Array = b[1]
		var ix: PackedInt32Array = b[3]
		var cl: PackedColorArray = b[2]
		var mid := Vector3.ZERO
		for p in v:
			mid += p
		mid /= v.size()
		for t in range(0, ix.size(), 3):
			var fn := FormStyle.face_normal(v[ix[t]], v[ix[t + 1]], v[ix[t + 2]])
			if fn.dot(((v[ix[t]] + v[ix[t + 1]] + v[ix[t + 2]]) / 3.0) - mid) <= 0.0:
				bad_out += 1
			for q in 3:
				if nn[ix[t + q]].distance_to(fn) > 1e-4:
					bad_flat += 1
				jit_max = maxf(jit_max, cl[ix[t + q]].r)
	check("Wicklung: Normale zeigt nach aussen", bad_out == 0, "%d verkehrt" % bad_out)
	check("flach: Eckpunkt-Normale = Flaechennormale", bad_flat == 0, "%d abweichend" % bad_flat)
	check("Streuung nur nach unten (Farbe <= Grundfarbe 0,5 * Anhebung)", jit_max <= 0.5 * CreatureSurface.GAIN + 1e-4, "max %.4f" % jit_max)
	# Streuung: Verteilung der Dreiecksfarben im Rumpf
	var cl: PackedColorArray = torso[2]
	var vals := {}
	for q in range(0, cl.size(), 3):
		vals[snappedf(cl[q].r, 0.001)] = true
	check("Rumpf: mindestens 20 verschiedene Flaechenfarben", vals.size() >= 20, "%d" % vals.size())
	# Raender: Kanten und Ecken Gewicht 1, Flaechenmitte 0
	var wmax := 0.0
	var wmin := 1.0
	var ones := 0
	for q in cl.size():
		wmax = maxf(wmax, cl[q].a)
		wmin = minf(wmin, cl[q].a)
		if cl[q].a > 0.99:
			ones += 1
	check("Randgewicht 0 in der Flaechenmitte, 1 an Kanten", wmin < 0.01 and wmax > 0.99 and ones > 0, "min %.2f max %.2f (%d Ecken mit 1)" % [wmin, wmax, ones])
	# Grenzfaelle: zu kleiner Kasten (Zahn) bleibt 12 Dreiecke; duenner Streifen; gedrehter Kasten; Wuerfel; Tiefe 0,07 an der Grenze
	var tooth := build_box(Vector3(0.025, 0.05, 0.025))
	check("Grenzfall Zahn (< 0,07 m): 12 Dreiecke", (tooth[3] as PackedInt32Array).size() / 3 == 12, "%d" % ((tooth[3] as PackedInt32Array).size() / 3))
	var strap := build_box(Vector3(0.07, 0.07, 0.5))
	var st := (strap[3] as PackedInt32Array).size() / 3
	check("Grenzfall Streifen 0,07 x 0,07 x 0,5 (genau an der Grenze): Raster, keine Luecke", st > 12 and st <= 108, "%d Dreiecke" % st)
	var cube := build_box(Vector3(0.3, 0.3, 0.3))
	check("Grenzfall Wuerfel 0,3: Kopfraster (4 je Seite)", faces_on_side(cube[0], cube[3], Vector3.UP) == 4, "%d" % faces_on_side(cube[0], cube[3], Vector3.UP))
	var nan := false
	for b in [torso, head, leg, tooth, strap, cube]:
		for p in (b[0] as PackedVector3Array):
			if is_nan(p.x) or is_nan(p.y) or is_nan(p.z):
				nan = true
		for p in (b[1] as PackedVector3Array):
			if is_nan(p.x) or p.length() < 0.99:
				nan = true
	check("keine NaN, Normalen Laenge 1", not nan)
	# Geschlossen: Netz ohne Luecken (jede Kante genau zweimal), auch mit Verschiebung
	var holes := 0
	for b in [torso, head, leg, cube]:
		var edges := {}
		var v: PackedVector3Array = b[0]
		var ix: PackedInt32Array = b[3]
		for t in range(0, ix.size(), 3):
			var ks := []
			for q in 3:
				ks.append("%d,%d,%d" % [roundi(v[ix[t + q]].x * 10000.0), roundi(v[ix[t + q]].y * 10000.0), roundi(v[ix[t + q]].z * 10000.0)])
			for e in 3:
				var k: String = ks[e] + ">" + ks[(e + 1) % 3]
				var kr: String = ks[(e + 1) % 3] + ">" + ks[e]
				if edges.has(kr):
					edges.erase(kr)
				else:
					edges[k] = true
		holes += edges.size()
	check("Kasten geschlossen (keine offene Kante)", holes == 0, "%d offene Kanten" % holes)
	# Dreiecke je Art nicht mehr als am Stand 2924 (Ticket: Ist-Werte)
	var ist := {&"wolf": 1128, &"giant": 1080, &"guard": 1404, &"runner": 972, &"": 648}
	for k in ist:
		var t := body_tris(Creatures._kind_mesh(k))
		check("Dreiecke %s <= %d (Stand 2924)" % [k, ist[k]], t <= ist[k], "%d" % t)
	var pb := tris(Ponies._body_mesh())
	var ph := tris(Ponies._head_mesh())
	check("Pony Rumpf <= 1620, Kopf <= 1008 (Stand 2924)", pb <= 1620 and ph <= 1008, "%d / %d" % [pb, ph])
	# Spielerfigur: Teile und Masse
	var rp := RemotePlayers.new()
	root.add_child(rp)
	rp._make(1, "A", "#d08040")
	var fig: Node3D = rp.figures[1]["node"]
	var fbody := fig.get_node("Figure/Skel/Body") as MeshInstance3D   # T447: eine Figur mit Skelett statt Kapsel, Kugel und Nase
	var pt := tris(fbody.mesh)
	check("Spielerfigur (T447): ein Mesh, 500-700 Dreiecke, weniger als Kapsel+Kugel (7692)", pt < 7692 and pt >= 500 and pt <= 700, "%d" % pt)
	var aabb := fbody.mesh.get_aabb()
	check("Spielerfigur Hoehe 1,80 m, Schulterbreite 0,45 m (T447)", absf(aabb.size.y - 1.8) < 0.05 and absf(aabb.size.x - 0.45) < 0.03, "%s" % aabb.size)
	check("Spielerfigur: Material mit Oberflaeche (Stufe 1)", fbody.material_override is ShaderMaterial)
	# Stufen 0 und 2: Staerken 0, Netz wie vorher (Pony 1620/1008 bzw. Rumpf 12 Dreiecke je Kasten)
	for lvl in [FormStyle.BLOCKS, FormStyle.SMOOTH]:
		FormStyle.set_all(lvl)
		CreatureSurface.sync()
		check("Stufe %d: cs_amp = 0 und cs_edge = 0" % lvl, is_zero_approx(CreatureSurface.cur_amp) and is_zero_approx(CreatureSurface.cur_edge))
		var wt := body_tris(Creatures._kind_mesh(&"wolf"))
		check("Stufe %d: Wolf wie vor T342 (%s)" % [lvl, "168" if lvl == FormStyle.BLOCKS else "1128"], wt == (168 if lvl == FormStyle.BLOCKS else 1128), "%d" % wt)
		var ft := RemotePlayers.new()
		root.add_child(ft)
		ft._make(2, "B", "#ffffff")
		var fb2 := (ft.figures[2]["node"] as Node3D).get_node("Figure/Skel/Body") as MeshInstance3D
		check("Stufe %d: Spielerfigur ohne Oberflaechen-Shader (Vertexfarben, StandardMaterial)" % lvl, fb2.material_override is StandardMaterial3D and not (fb2.material_override is ShaderMaterial))
	FormStyle.set_all(FormStyle.MID)
	CreatureSurface.sync()
	check("Stufe 1: cs_amp = %.2f, cs_edge = %.4f" % [CreatureSurface.AMP, CreatureSurface.EDGE], is_equal_approx(CreatureSurface.cur_amp, CreatureSurface.AMP) and is_equal_approx(CreatureSurface.cur_edge, CreatureSurface.EDGE))
	# Shader: keine Zeit
	var sh_code := Creatures._body_shader().code + CreatureSurface.plain_shader().code
	check("Shader ohne TIME", not sh_code.contains("TIME"))
	check("Shader: Rauschbild + triplanar", sh_code.contains("cs_noise") and sh_code.contains("cs_p.yz") or sh_code.contains("p.yz"))
	# Rauschbild: Groesse, Mittel, Streuung, deterministisch, nahtlos
	var tex := CreatureSurface.noise_tex()
	var img := tex.get_image()
	var sum := 0.0
	var sq := 0.0
	for y in img.get_height():
		for x in img.get_width():
			var r := img.get_pixel(x, y).r
			sum += r
			sq += r * r
	var cnt := float(img.get_width() * img.get_height())
	var mean := sum / cnt
	var sd := sqrt(maxf(sq / cnt - mean * mean, 0.0))
	check("Rauschbild 128x128 (bei Weitem unter 64 KB)", img.get_width() == 128 and img.get_height() == 128)
	check("Rauschbild nutzt die Spanne (Mittel 0,3-0,7, Streuung >= 0,15)", mean > 0.3 and mean < 0.7 and sd >= 0.15, "Mittel %.2f Streuung %.2f" % [mean, sd])
	var seam := 0.0
	var inner_jump := 0.0
	for k in 128:
		seam = maxf(seam, absf(img.get_pixel(0, k).r - img.get_pixel(127, k).r))
		for x in 127:
			inner_jump = maxf(inner_jump, absf(img.get_pixel(x, k).r - img.get_pixel(x + 1, k).r))
	check("Rauschbild nahtlos (Sprung ueber die Kante <= groesster Sprung im Bild + 0,02)", seam <= inner_jump + 0.02, "Kante %.3f, im Bild %.3f" % [seam, inner_jump])
	var a1 := CreatureSurface.seed_of(&"wolf")
	var a2 := CreatureSurface.seed_of(&"giant")
	check("feste Seeds je Art verschieden", a1 != a2 and a1 == CreatureSurface.seed_of(&"wolf"))
	# Kampf: Treffer-/HP-Konstanten gleich Hash am Stand 2924 (siehe tools/creature_surface_check.sh, mode=consts)

# ---------------------------------------------------------------- images
static func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

func load_img(dir: String, name: String) -> Image:
	var img := Image.load_from_file(dir.path_join(name + ".png"))
	if img == null:
		check("Bild " + name, false, "fehlt in " + dir)
		return null
	img.convert(Image.FORMAT_RGB8)
	return img

## Maske: Pixel, die sich gegen das Leerbild um mehr als 0,06 (Summe RGB) aendern; Rueckgabe als Bytefeld 0/1.
func mask_of(img: Image, empty: Image) -> PackedByteArray:
	var w := img.get_width()
	var h := img.get_height()
	var m := PackedByteArray()
	m.resize(w * h)
	for y in h:
		for x in w:
			var a := img.get_pixel(x, y)
			var b := empty.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06:
				m[y * w + x] = 1
	return m

static func erode(m: PackedByteArray, w: int, h: int, n: int) -> PackedByteArray:
	var cur := m
	for _i in n:
		var nx := PackedByteArray()
		nx.resize(w * h)
		for y in range(1, h - 1):
			for x in range(1, w - 1):
				var i := y * w + x
				if cur[i] == 1 and cur[i - 1] == 1 and cur[i + 1] == 1 and cur[i - w] == 1 and cur[i + w] == 1:
					nx[i] = 1
		cur = nx
	return cur

func images() -> void:
	var da: String = args.get("a", "")
	var df: String = args.get("f", "")
	var dn: String = args.get("n", da)
	var names := {"wolf": "Wolf", "giant": "Riese", "pony": "Pony", "player": "Spielerfigur"}
	for dist in [8, 40]:
		var empty := load_img(da, "kr_leer_%dm" % dist)
		if empty == null:
			continue
		for k in names:
			var ia := load_img(da, "kr_%s_%dm" % [k, dist])
			var iff := load_img(df, "kr_%s_%dm" % [k, dist])
			var inn := load_img(dn, "kr_%s_%dm" % [k, dist])
			if ia == null or iff == null or inn == null:
				continue
			var w := ia.get_width()
			var h := ia.get_height()
			var m := mask_of(iff, empty)   # Maske aus der flachen Referenz: gleiche Gestalt in allen Varianten
			var inner := erode(m, w, h, 2 if dist == 8 else 1)
			var rim_in := erode(m, w, h, 1)
			var rim_in2 := erode(m, w, h, 2 if dist == 8 else 2)
			var sum := 0.0
			var sq := 0.0
			var cnt := 0
			var rmin := 1e9
			var rmax := -1e9
			var ra := 0.0
			var rn := 0.0
			var rc := 0
			for y in h:
				for x in w:
					var i := y * w + x
					if inner[i] == 1:
						var r := luma(ia.get_pixel(x, y)) / maxf(luma(iff.get_pixel(x, y)), 1e-4)
						sum += r
						sq += r * r
						cnt += 1
						rmin = minf(rmin, r)
						rmax = maxf(rmax, r)
					if rim_in[i] == 1 and rim_in2[i] == 0:
						ra += luma(ia.get_pixel(x, y))
						rn += luma(inn.get_pixel(x, y))
						rc += 1
			var label: String = "%s %d m" % [names[k], dist]
			if cnt < 30 or rc < 10:
				check("%s: Maske gross genug" % label, false, "%d Koerper-, %d Randpixel" % [cnt, rc])
				continue
			var mean := sum / cnt
			var sd := sqrt(maxf(sq / cnt - mean * mean, 0.0)) / mean
			var drop := 1.0 - ra / maxf(rn, 1e-6)
			var min_sd := 0.03 if dist == 8 else 0.015
			print("METRIC ", label, " Streuung ", "%.2f %%" % (sd * 100.0), " min ", "%.2f" % rmin, " max ", "%.2f" % rmax, " Rand ", "%.2f %%" % (drop * 100.0), " (", cnt, " Pixel, Rand ", rc, ")")
			check("%s: Streuung >= %.1f %%" % [label, min_sd * 100.0], sd >= min_sd, "%.2f %%" % (sd * 100.0))
			check("%s: kein Pixel unter 40 %% der Grundfarbe" % label, rmin >= 0.40, "min %.2f" % rmin)
			check("%s: kein Pixel ueber 100 %% der Grundfarbe (+1 %% Rauschen)" % label, rmax <= 1.01, "max %.2f" % rmax)
			var lo := 0.05 if dist == 8 else 0.025
			check("%s: Randabfall %.1f-8 %%" % [label, lo * 100.0], drop >= lo and drop <= 0.08 + 0.005, "%.2f %%" % (drop * 100.0))
