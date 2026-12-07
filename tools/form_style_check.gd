extends SceneTree

## T341: Mittelweg bei den Formen (form_style 0 Kloetzchen / 1 Mittel / 2 glatt). Drei Modi, ein Skript (Aufruf ueber tools/form_style_check.sh):
##   mode=geometry  (kopflos) Dreieckszahlen je Art, Anteil geglaetteter Normalen, Streuung, Facetten, Grenzfaelle, Stufe 0 und 2 unveraendert.
##   mode=world     (kopflos) echte Welt: Standard Stufe 1, F1-Auswahl schaltet sofort um, Zustand in der Spieler-Datei, Neustart, kaputte Datei.
##   mode=images    Bildvergleich aus den Ordnern in FORM_DIR (n0 n1 n2 live r0 r2): Kantenanteil, Reproduktion der alten Stufen (r0/r2 = Stand master vor T341).
## "Geglaettet" = Eckpunkt-Normale weicht um >= 10 Grad von der Flaechennormale ihres Dreiecks ab (Ticket T341 schreibt "< 10 Grad" und meint dasselbe: flach = 0 Grad).
var fails := 0
var args := {}

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

# ---------------------------------------------------------------- Messhelfer
static func tris(m: Mesh) -> int:
	var t := 0
	for s in m.get_surface_count():
		t += (m.surface_get_arrays(s)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	return t

static func smooth_share(m: Mesh, deg := 10.0) -> float:
	var smooth := 0
	var all := 0
	for s in m.get_surface_count():
		var a := m.surface_get_arrays(s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		for t in range(0, ix.size(), 3):
			var fn := FormStyle.face_normal(v[ix[t]], v[ix[t + 1]], v[ix[t + 2]])
			if fn == Vector3.ZERO:
				continue
			for q in 3:
				all += 1
				if rad_to_deg(fn.angle_to(n[ix[t + q]])) >= deg:
					smooth += 1
	return float(smooth) / float(maxi(all, 1))

## [entartet, Kanten nicht 2x, Wicklung uneinheitlich, Volumen] (wie tools/round_shapes_check.gd)
static func closed(m: Mesh) -> Array:
	var arr := m.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var und := {}
	var dir := {}
	var vol := 0.0
	var deg := 0
	for t in range(0, idx.size(), 3):
		var ks := []
		for q in 3:
			var p := verts[idx[t + q]]
			ks.append("%d,%d,%d" % [roundi(p.x * 1000.0), roundi(p.y * 1000.0), roundi(p.z * 1000.0)])
		if ks[0] == ks[1] or ks[1] == ks[2] or ks[0] == ks[2]:
			deg += 1
		vol += verts[idx[t]].dot(verts[idx[t + 1]].cross(verts[idx[t + 2]])) / 6.0
		for e in 3:
			var a: String = ks[e]
			var b: String = ks[(e + 1) % 3]
			var u: String = a + "|" + b if a < b else b + "|" + a
			und[u] = int(und.get(u, 0)) + 1
			dir[a + ">" + b] = int(dir.get(a + ">" + b, 0)) + 1
	var bad := 0
	for u in und:
		if und[u] != 2:
			bad += 1
	var bd := 0
	for x in dir:
		if dir[x] != 1:
			bd += 1
	return [deg, bad, bd, vol]

static func box_mesh(c: Vector3, s: Vector3, rot: Basis) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var ix := PackedInt32Array()
	Ruins._add_rbox(v, n, col, ix, c, s, Color.WHITE, rot)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_COLOR] = col
	a[Mesh.ARRAY_INDEX] = ix
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	return m

## Flaechen einer Netzes: [Normale, Helligkeit (Luma der Farbe), Mittelpunkt]
static func faces(m: Mesh) -> Array:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var out := []
	for t in range(0, ix.size(), 3):
		var fn := FormStyle.face_normal(v[ix[t]], v[ix[t + 1]], v[ix[t + 2]])
		var col: Color = c[ix[t]]
		out.append([fn, 0.3 * col.r + 0.59 * col.g + 0.11 * col.b, (v[ix[t]] + v[ix[t + 1]] + v[ix[t + 2]]) / 3.0])
	return out

## Flaechengewichtetes Mittel der Vertexfarben (Stufe 1 hat mehr Ecken je Flaeche: ein Mittel ueber Ecken waere verzerrt).
static func mean_color(m: Mesh) -> Vector3:
	var a := m.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var c: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var s := Vector3.ZERO
	var area := 0.0
	for t in range(0, ix.size(), 3):
		var ar := (v[ix[t + 1]] - v[ix[t]]).cross(v[ix[t + 2]] - v[ix[t]]).length() * 0.5
		for q in 3:
			s += Vector3(c[ix[t + q]].r, c[ix[t + q]].g, c[ix[t + q]].b) * ar / 3.0
		area += ar
	return s / maxf(area, 1e-9)

func meshes(level: int, veg: Vegetation) -> Dictionary:
	FormStyle.set_all(level)
	var items := {"baum0": veg._tree_mesh(0), "baum1": veg._tree_mesh(1), "busch0": veg._bush_mesh(0), "busch1": veg._bush_mesh(1),
		"fels0": veg._rock_mesh(0), "fels1": veg._rock_mesh(1), "pony_koerper": Ponies._body_mesh(), "pony_kopf": Ponies._head_mesh(),
		"reh": Wildlife._mesh_for(&"deer"), "hase": Wildlife._mesh_for(&"hare")}
	for k in [&"", &"runner", &"guard", &"wolf", &"giant"]:
		items["gegner_" + (str(k) if k != &"" else "nacht")] = Creatures._kind_mesh(k)
	return items

# ---------------------------------------------------------------- Geometrie
func geometry() -> void:
	var veg := Vegetation.new()
	veg.tree_material = ShaderMaterial.new()
	var m0 := meshes(0, veg)
	var m1 := meshes(1, veg)
	var m2 := meshes(2, veg)
	# Ist-Werte (T341, vor dem Umbau gemessen): Stufe 0 und 2 duerfen sich nicht aendern
	var want0 := {"baum0": 56, "baum1": 66, "busch0": 48, "busch1": 36, "fels0": 42, "fels1": 30, "pony_koerper": 180, "reh": 312, "hase": 132, "gegner_guard": 180}
	var want2 := {"baum0": 224, "baum1": 324, "busch0": 80, "busch1": 80, "fels0": 48, "fels1": 48, "pony_koerper": 1620, "reh": 984, "hase": 708, "gegner_guard": 1428}
	for k in want0:
		check("Stufe 0 %s unveraendert %d Dreiecke" % [k, want0[k]], tris(m0[k]) == want0[k], str(tris(m0[k])))
		check("Stufe 2 %s unveraendert %d Dreiecke" % [k, want2[k]], tris(m2[k]) == want2[k], str(tris(m2[k])))
	# Stufe 1: Baender des Tickets
	for k in 2:
		var tb := tris(m1["baum%d" % k])
		check("Stufe 1 Baum %d: 60..140 Dreiecke" % k, tb >= 60 and tb <= 140, str(tb))
		var bb := tris(m1["busch%d" % k])
		check("Stufe 1 Busch %d: 20..45 Dreiecke" % k, bb >= 20 and bb <= 45, str(bb))
		var fb := tris(m1["fels%d" % k])
		check("Stufe 1 Fels %d: 20..45 Dreiecke" % k, fb >= 20 and fb <= 45, str(fb))
	# geglaettete Normalen
	var worst := 0.0
	var line := ""
	for k in m1:
		var s1 := smooth_share(m1[k])
		worst = maxf(worst, s1)
		line += " %s %.0f%%" % [k, s1 * 100.0]
	print("METRIC Stufe 1 geglaettete Normalen:", line)
	check("Stufe 1: geglaettete Normalen <= 20 % bei jeder Art (Ticket)", worst <= 0.20, "hoechstens %.1f %%" % (worst * 100.0))
	var s2 := smooth_share(m2["baum0"])
	var s2f := smooth_share(m2["fels0"])
	check("Messung kann rot werden: Stufe 2 Baum/Fels >= 80 % geglaettet", s2 >= 0.80 and s2f >= 0.80, "%.0f %% / %.0f %%" % [s2 * 100.0, s2f * 100.0])
	var s0p := smooth_share(m0["baum0"])
	print("METRIC Stufe 0: Baum %.0f %% geglaettet (T85 verschweisst die Kegelnormalen), Gegner Wächter %.0f %%" % [s0p * 100.0, smooth_share(m0["gegner_guard"]) * 100.0])
	# Streuung auf einer Baumkrone: Verhaeltnis zu einem Netz ohne Streuung
	FormStyle.set_all(1)
	var with_j: Array = faces(veg._tree_mesh(0))
	FormStyle.jitter_amp = 0.0
	var no_j: Array = faces(veg._tree_mesh(0))
	FormStyle.jitter_amp = FormStyle.JITTER
	var ratios := {}
	var maxdev := 0.0
	for i in with_j.size():
		var r: float = float(with_j[i][1]) / maxf(float(no_j[i][1]), 1e-6)
		maxdev = maxf(maxdev, absf(r - 1.0))
		ratios[roundi(r * 200.0)] = true
	check("Streuung: >= 6 unterscheidbare Helligkeitsflaechen je Baumkrone", ratios.size() >= 6, "%d Stufen (0,5 %%)" % ratios.size())
	check("Streuung: Unterschied <= 8 %% (kein Fleckenmuster)", maxdev <= 0.08, "%.1f %%" % (maxdev * 100.0))
	# flache Sonne 20 Grad: Zahl unterscheidbarer Helligkeiten (3 %-Klassen) auf der Krone
	var sun := Vector3(cos(deg_to_rad(20.0)), sin(deg_to_rad(20.0)), 0.0)
	var cls := {}
	for f in with_j:
		var lit: float = float(f[1]) * (0.35 + 0.65 * maxf((f[0] as Vector3).dot(sun), 0.0))
		cls[roundi(lit / 0.012)] = true
	check("Streuung bei flacher Sonne (20 Grad): >= 6 Helligkeitsklassen auf der Krone", cls.size() >= 6, "%d Klassen" % cls.size())
	# Gegenprobe: ohne Streuung ist die Messung rot
	FormStyle.jitter_amp = 0.0
	var flatj := {}
	var a_no: Array = faces(veg._tree_mesh(0))
	for i in a_no.size():
		flatj[roundi(float(a_no[i][1]) / maxf(float(no_j[i][1]), 1e-6) * 200.0)] = true
	FormStyle.jitter_amp = FormStyle.JITTER
	check("Gegenprobe: ohne Streuung nur 1 Stufe (Messung faellt auf < 6)", flatj.size() < 6, "%d Stufe" % flatj.size())
	# Determinismus
	var again: Array = faces(veg._tree_mesh(0))
	var same := again.size() == with_j.size()
	for i in mini(again.size(), with_j.size()):
		same = same and is_equal_approx(float(again[i][1]), float(with_j[i][1]))
	check("Streuung deterministisch (zweimal gebaut: gleiche Helligkeiten)", same, "")
	# Schneegewicht (Vertex-Alpha): Stamm 0, Laub bis 1 wie in Stufe 2
	var a1: PackedColorArray = m1["baum0"].surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var a2: PackedColorArray = m2["baum0"].surface_get_arrays(0)[Mesh.ARRAY_COLOR]
	var mx1 := 0.0
	var mx2 := 0.0
	var z1 := 0
	var z2 := 0
	for c in a1:
		mx1 = maxf(mx1, c.a)
		z1 += 1 if c.a == 0.0 else 0
	for c in a2:
		mx2 = maxf(mx2, c.a)
		z2 += 1 if c.a == 0.0 else 0
	check("Schneegewicht (Vertex-Alpha) bleibt: Laub bis 1,0, Stamm 0", is_equal_approx(mx1, mx2) and z1 > 0, "max %.2f / %.2f, Stamm-Ecken %d" % [mx1, mx2, z1])
	# Hoehe und Radius des Baums wie Stufe 2
	var b1: AABB = m1["baum0"].get_aabb()
	var b2: AABB = m2["baum0"].get_aabb()
	check("Baumhoehe Stufe 1 gleich Stufe 2 (+-0,05 m)", absf(b1.end.y - b2.end.y) <= 0.05, "%.2f / %.2f" % [b1.end.y, b2.end.y])
	check("Kronenradius Stufe 1 gleich Stufe 2 (+-0,25 m: weniger Seiten)", absf(b1.size.x - b2.size.x) <= 0.25, "%.2f / %.2f" % [b1.size.x, b2.size.x])
	# Tiere: Huelle der alten Quader, Facetten, Farbabstand
	for k in ["pony_koerper", "reh", "hase", "gegner_nacht", "gegner_runner", "gegner_guard", "gegner_wolf", "gegner_giant"]:
		var hull: AABB = (m0[k] as Mesh).get_aabb().grow(0.001)
		var cur: AABB = (m1[k] as Mesh).get_aabb()
		var cl: Array = closed(m1[k])
		check("Stufe 1 %s: in der Huelle der Quader und geschlossen" % k, hull.encloses(cur) and cl[0] == 0 and cl[1] == 0 and cl[2] == 0 and cl[3] < 0.0, "%s Kanten %d Wicklung %d Vol %.3f" % [str(hull.encloses(cur)), cl[1], cl[2], cl[3]])
	var rb := box_mesh(Vector3.ZERO, Vector3(0.5, 0.45, 1.1), Basis.IDENTITY)
	var ring := {}
	var seen := {}
	var view := Vector3(sin(deg_to_rad(30.0)), 0.0, cos(deg_to_rad(30.0)))
	for f in faces(rb):
		var n: Vector3 = f[0]
		if n == Vector3.ZERO or absf(n.y) > 0.1:
			continue
		var key := roundi(rad_to_deg(Vector2(n.x, n.z).angle()) / 5.0)
		ring[key] = true
		if n.dot(view) > 0.05:
			seen[key] = true
	check("Rumpf: Querschnitt 12 flache Richtungen (4 Seiten + 8 Fasenflaechen), davon 4..6 aus der 3/4-Ansicht sichtbar", ring.size() == 12 and seen.size() >= 4 and seen.size() <= 6, "%d rundum, %d sichtbar" % [ring.size(), seen.size()])
	var kinds := ["gegner_nacht", "gegner_runner", "gegner_guard", "gegner_wolf", "gegner_giant", "pony_koerper", "reh", "hase"]
	var dmin1 := 1e9
	var dmin2 := 1e9
	var dev := 0.0
	for i in kinds.size():
		dev = maxf(dev, (mean_color(m1[kinds[i]]) - mean_color(m2[kinds[i]])).length() / maxf(mean_color(m2[kinds[i]]).length(), 1e-6))
		for j in range(i + 1, kinds.size()):
			dmin1 = minf(dmin1, (mean_color(m1[kinds[i]]) - mean_color(m1[kinds[j]])).length())
			dmin2 = minf(dmin2, (mean_color(m2[kinds[i]]) - mean_color(m2[kinds[j]])).length())
	check("Tiere bleiben unterscheidbar: kleinster Farbabstand Stufe 1 >= 95 % von Stufe 2", dmin1 >= 0.95 * dmin2, "%.4f / %.4f" % [dmin1, dmin2])
	check("Tierfarbe im Mittel wie Stufe 2 (+-3 %)", dev <= 0.03, "%.2f %%" % (dev * 100.0))
	# Grenzfaelle der Kaesten in Stufe 1
	FormStyle.set_all(1)
	var thin := box_mesh(Vector3(0.3, 0.5, 0.1), Vector3(0.05, 0.8, 1.2), Basis(Vector3.RIGHT, 0.4))
	check("Grenzfall duenner Kasten (0,05 m < ROUND_MIN) bleibt Quader (12 Dreiecke, geschlossen)", tris(thin) == 12 and closed(thin)[1] == 0, "%d" % tris(thin))
	var flat := box_mesh(Vector3.ZERO, Vector3(0.08, 2.0, 2.0), Basis(Vector3.UP, 0.7) * Basis(Vector3.FORWARD, 0.3))
	var cf := closed(flat)
	check("Grenzfall flacher, gedrehter Kasten geschlossen (Stufe 1)", cf[0] == 0 and cf[1] == 0 and cf[2] == 0 and cf[3] < 0.0, str(cf))
	var fo := closed(box_mesh(Vector3.ZERO, Vector3(0.08, 2.0, 2.0), Basis.IDENTITY))
	check("Grenzfall flacher Kasten: Volumen >= 95 % des Quaders", absf(fo[3]) >= 0.95 * 0.32, "%.4f m3" % absf(fo[3]))
	# Kastenbau gleichzeitig im Thread und im Hauptprozess (Segment-Vorbau baut im Thread): gleiche Zahl, die Stufe wird dabei nie umgeschaltet
	var res := [0]
	var th := Thread.new()
	th.start(func():
		for i in 200:
			res[0] += box_tris())
	var main_sum := 0
	for i in 200:
		main_sum += box_tris()
	th.wait_to_finish()
	check("Kastenbau gleichzeitig in zwei Threads: je 200 x 108 Dreiecke, Stufe bleibt 1", res[0] == 21600 and main_sum == 21600 and FormStyle.level == 1, "%d / %d, Stufe %d" % [res[0], main_sum, FormStyle.level])
	veg.free()

static func box_tris() -> int:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var ix := PackedInt32Array()
	Ruins._add_rbox(v, n, c, ix, Vector3.ZERO, Vector3(0.5, 0.4, 0.9), Color.WHITE, Basis.IDENTITY)
	return ix.size() / 3

# ---------------------------------------------------------------- Welt
func world_mode() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	var cfg := PlayerSettings.path()
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	PlayerSettings.reload()
	FormStyle.set_all(0)   # Pruefstand: Voreinstellung der Klasse bewusst falsch, die Welt muss selbst auf 1 kommen
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	check("Standard ohne Spieler-Datei: Stufe 1", FormStyle.level == 1, str(FormStyle.level))
	var opt: OptionButton = w.cheat.find_child("FormStyleOption", true, false)
	check("F1 > Grafik hat den Schnellumschalter \"Alle auf ...\" (T346: 3 Stufen + Platzhalter)", opt != null and opt.item_count == 4, "" if opt == null else str(opt.item_count))
	if opt == null:
		quit(1)
		return
	opt.item_selected.emit(2)   # T346: Standard ist je Art verschieden; dieses Pruefstueck gilt der gemeinsamen Stufe 1
	await process_frame
	var cs: Creatures = w.creatures
	var guard_tris := func(): return tris((cs._mms[&"guard"].multimesh as MultiMesh).mesh)
	var tree_tris := func(): return tris(((w.vegetation as Vegetation).variant_nodes[&"wood"][0].multimesh as MultiMesh).mesh)
	check("Stufe 1 in der Welt: Waechter 600..1428 Dreiecke (T342: Facettenraster statt Rundhuelle), Fichte 60..140", guard_tris.call() >= 600 and guard_tris.call() <= 1428 and tree_tris.call() >= 60 and tree_tris.call() <= 140, "%d / %d" % [guard_tris.call(), tree_tris.call()])
	var expect := [[0, 180, 56], [2, 1428, 224], [1, 1096, -1]]   # Stufe 1: T342 Facettenraster (1072 + 24 Augen)
	for e in expect:
		opt.item_selected.emit(e[0] + 1)
		var immediate: int = guard_tris.call()   # gleich nach dem Umschalten, ohne Bild dazwischen
		await process_frame
		var gt: int = guard_tris.call()
		var tt: int = tree_tris.call()
		var file := FileAccess.get_file_as_string(PlayerSettings.path())
		check("Auswahl %d: Netze sofort/naechstes Bild gewechselt (Waechter %d Dreiecke), Datei gesichert" % [e[0], e[1]], immediate == e[1] and gt == e[1] and (e[2] < 0 or tt == e[2]) and file.contains("\"form_style\": %d" % e[0]) and FormStyle.level == e[0], "%d / %d / Baum %d, Stufe %d" % [immediate, gt, tt, FormStyle.level])
	# Neustart: Zustand aus der Datei
	opt.item_selected.emit(1)
	await process_frame
	FormStyle.set_all(1)
	PlayerSettings.reload()
	FormStyle.load_from_settings()
	check("Neustart: Stufe 0 aus der Spieler-Datei wiederhergestellt", FormStyle.level == 0, str(FormStyle.level))
	# Grenzfaelle der Datei
	var cases := [["{\"form_style\": 7}", 1, "zu gross -> Vorgabe 1 (T346: kaputt = Standard)"], ["{\"form_style\": -3}", 1, "negativ -> Vorgabe 1"], ["{\"form_style\": \"glatt\"}", 1, "Text -> Standard 1"], ["{kaputt", 1, "kaputtes JSON -> Standard 1"], ["{\"form_style\": 1.0}", 1, "Zahl als Gleitkomma -> 1"]]
	for c in cases:
		var f := FileAccess.open(PlayerSettings.path(), FileAccess.WRITE)
		f.store_string(c[0])
		f.close()
		PlayerSettings.reload()
		FormStyle.load_from_settings()
		check("Spieler-Datei %s (%s)" % [c[0], c[2]], FormStyle.level == c[1], str(FormStyle.level))
	# Spielbetrieb nach dem Umschalten: Segmentwechsel und Tiere duerfen nicht abstuerzen (zwei Sekunden weiterlaufen)
	opt.item_selected.emit(2)
	for i in 120:
		await process_frame
	check("nach dem Umschalten 2 s weitergelaufen ohne Absturz, Welt vollstaendig", ToolGuard.world_problem(w) == "", "")

# ---------------------------------------------------------------- Bilder
static func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

static func edge_share(img: Image, th := 0.06) -> float:
	var n := 0
	var tot := 0
	for y in range(0, img.get_height() - 1):
		for x in range(0, img.get_width() - 1):
			var l := luma(img.get_pixel(x, y))
			var g := absf(luma(img.get_pixel(x + 1, y)) - l) + absf(luma(img.get_pixel(x, y + 1)) - l)
			tot += 1
			if g > th:
				n += 1
	return float(n) / float(tot)

static func pix_diff(a: Color, b: Color) -> float:
	return (absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)) / 3.0

func images() -> void:
	var dir := OS.get_environment("FORM_DIR")
	for pic in ["wald", "reihe"]:
		var im := {}
		for k in ["n0", "n1", "n2", "live", "r0", "r2"]:
			im[k] = Image.load_from_file("%s/%s/formen_%s.png" % [dir, k, pic])
			if im[k] == null:
				check("Bild %s/%s vorhanden" % [k, pic], false, "")
				return
		var e0 := edge_share(im["n0"])
		var e1 := edge_share(im["n1"])
		var e2 := edge_share(im["n2"])
		print("METRIC %s Kantenanteil: Stufe 0 %.4f, Stufe 1 %.4f, Stufe 2 %.4f" % [pic, e0, e1, e2])
		check("%s: Kantendichte Stufe 1 weicht von Stufe 0 um <= 25 %% ab" % pic, absf(e1 - e0) / e0 <= 0.25, "%.1f %%" % (absf(e1 - e0) / e0 * 100.0))
		check("%s: Kantendichte Stufe 1 weicht von Stufe 2 um <= 25 %% ab" % pic, absf(e1 - e2) / e2 <= 0.25, "%.1f %%" % (absf(e1 - e2) / e2 * 100.0))
		# Maske: Pixel, die von der Form abhaengen (Stufe 0 gegen 2 oder Stufe 1 gegen 2 verschieden); Wellen und Gras (Zeitanimation) bleiben draussen
		var w := (im["r0"] as Image).get_width()
		var h := (im["r0"] as Image).get_height()
		var mask := []
		for y in h:
			for x in w:
				var r2: Color = (im["r2"] as Image).get_pixel(x, y)
				if pix_diff(r2, (im["r0"] as Image).get_pixel(x, y)) > 0.05 or pix_diff(r2, (im["n1"] as Image).get_pixel(x, y)) > 0.05:
					mask.append(Vector2i(x, y))
		var dev := {}
		for pair in [["n0", "r0"], ["n2", "r2"], ["live", "n1"], ["n1", "r2"], ["n1", "r0"], ["live", "n2"]]:
			var s := 0.0
			for p in mask:
				s += pix_diff((im[pair[0]] as Image).get_pixel(p.x, p.y), (im[pair[1]] as Image).get_pixel(p.x, p.y))
			dev[pair[0] + pair[1]] = s / float(maxi(mask.size(), 1))
		print("METRIC %s Maske %.1f %% der Pixel; Abweichung in der Maske: n0/r0 %.2f %%, n2/r2 %.2f %%, live/n1 %.2f %%, n1/r2 %.2f %%, n1/r0 %.2f %%, live/n2 %.2f %%" % [
			pic, 100.0 * mask.size() / float(w * h), dev["n0r0"] * 100.0, dev["n2r2"] * 100.0, dev["liven1"] * 100.0, dev["n1r2"] * 100.0, dev["n1r0"] * 100.0, dev["liven2"] * 100.0])
		check("%s: Stufe 0 gibt das alte Bild wieder (<= 2 %%)" % pic, dev["n0r0"] <= 0.02, "%.2f %%" % (dev["n0r0"] * 100.0))
		check("%s: Stufe 2 gibt das alte Bild wieder (<= 2 %%)" % pic, dev["n2r2"] <= 0.02, "%.2f %%" % (dev["n2r2"] * 100.0))
		check("%s: Umschalten zur Laufzeit (Start Stufe 2, dann 1) zeigt das Stufe-1-Bild (<= 2 %%)" % pic, dev["liven1"] <= 0.02, "%.2f %%" % (dev["liven1"] * 100.0))
		check("Gegenprobe %s: Stufe 1 ist von Stufe 2 und 0 deutlich verschieden (> 5 %% in der Maske)" % pic, dev["n1r2"] > 0.05 and dev["n1r0"] > 0.05, "%.1f / %.1f %%" % [dev["n1r2"] * 100.0, dev["n1r0"] * 100.0])
		check("Gegenprobe %s: das Laufzeit-Bild ist nicht das Stufe-2-Bild (> 5 %%)" % pic, dev["liven2"] > 0.05, "%.1f %%" % (dev["liven2"] * 100.0))

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		args[kv[0]] = kv[1] if kv.size() == 2 else "1"
	var mode: String = args.get("mode", "geometry")
	match mode:
		"geometry":
			geometry()
		"world":
			await world_mode()
		"images":
			images()
	print("FORM-STYLE %s %s" % [mode, "OK" if fails == 0 else "ROT (%d)" % fails])
	quit(1 if fails > 0 else 0)
