extends SceneTree

## T375: offenes Meer auf der Karte (ExploreMap.render_region): Farbton und Helligkeit gegen die Kuestenfarbe, drei Tiefenstufen mit weichem
## Uebergang, kein schwarzes Feld, Symbolkontrast und -lage, Weltkarte gleiche Farbe, Zeit. Alles an den gerenderten Kartenbildern gemessen.
## Aufruf ueber tools/map_sea_check.sh. Laeuft auch gegen den alten Stand (untypisiert): dort rot = Gegenprobe.
var fails := 0
var f: HeightField
var cfg: WorldConfig

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func luma(c: Color) -> float:
	return 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b

static func lin(c: float) -> float:
	return c / 12.92 if c <= 0.04045 else pow((c + 0.055) / 1.055, 2.4)

static func rel_lum(c: Color) -> float:
	return 0.2126 * lin(c.r) + 0.7152 * lin(c.g) + 0.0722 * lin(c.b)

static func contrast(a: Color, b: Color) -> float:
	var la := rel_lum(a)
	var lb := rel_lum(b)
	return (maxf(la, lb) + 0.05) / (minf(la, lb) + 0.05)

func hue_of(c: Color) -> float:
	return c.h * 360.0

func is_land_at(x: float, z: float) -> bool:
	var h := cfg.size_m * 0.5
	return f.height_at(clampf(x, -h, h), clampf(z, -h, h)) > f.water_level and absf(x) <= h and absf(z) <= h

## Abstand zum naechsten Land, unabhaengig von der Umsetzung (Ringsuche, 32-m-Raster)
func dist_to_land(x: float, z: float, maxd: float) -> float:
	if is_land_at(x, z):
		return 0.0
	var r := 32.0
	while r <= maxd:
		var n := maxi(int(TAU * r / 32.0), 8)
		for k in n:
			var a := TAU * float(k) / float(n)
			if is_land_at(x + cos(a) * r, z + sin(a) * r):
				return r
		r += 32.0
	return maxd + 1.0

## Meerstelle mit Landabstand in [lo, hi]
func find_sea(lo: float, hi: float, inside := false) -> Vector2:
	var half := cfg.size_m * 0.5 + 3000.0
	if inside:
		half = cfg.size_m * 0.5 - 100.0
	var best := Vector2(INF, INF)
	var bd := 1e18
	for z in range(-int(half), int(half) + 1, 64 if inside else 256):
		for x in range(-int(half), int(half) + 1, 64 if inside else 256):
			if is_land_at(x, z):
				continue
			var d := dist_to_land(x, z, hi + 32.0)
			if d >= lo and d <= hi:
				var dd := float(x * x + z * z)
				if dd < bd:
					bd = dd
					best = Vector2(x, z)
	return best

func fresh_map() -> ExploreMap:
	return ExploreMap.new(cfg.size_m)

func render(m: ExploreMap, c: Vector2, extent: float, marks: Array[Dictionary] = []) -> Image:
	return m.render_region(f, c, extent, 512, marks, Rect2(-cfg.size_m, -cfg.size_m, cfg.size_m * 2.0, cfg.size_m * 2.0))

func px_of(c: Vector2, extent: float, p: Vector2) -> Vector2:
	return Vector2(((p.x - c.x) / extent + 0.5) * 512.0, ((p.y - c.y) / extent + 0.5) * 512.0)

func _initialize() -> void:
	cfg = WorldConfig.new()
	cfg.apply_preset(&"archipel_gross")
	cfg.world_seed = 1337
	f = HeightField.new()
	f.generate(cfg)
	var coast_pt := find_sea(60.0, 130.0)
	var o500 := find_sea(480.0, 560.0)
	var o2k := find_sea(1900.0, 2200.0)
	print("INFO Welt %.0f m, Land bei Mitte: %s" % [cfg.size_m, str(is_land_at(0, 0))])
	check("Meerstellen gefunden (Kueste 60-130 m, offen ~500 m, offen ~2 km)", coast_pt.x < 1e8 and o500.x < 1e8 and o2k.x < 1e8, "%s %s %s" % [str(coast_pt), str(o500), str(o2k)])
	if coast_pt.x > 1e8 or o500.x > 1e8 or o2k.x > 1e8:
		quit(1)
		return
	# Bezugsfarbe: Kuestenwasser (tief, aufgedeckt) im Kartenbild der Kueste
	var mc := fresh_map()
	mc.cells.fill(1)
	var ext := 1200.0
	var img_c := render(mc, coast_pt, ext)
	var ref := _deep_coast_color(img_c)
	print("METRIC Bezugsfarbe Kuestenwasser (aus dem Kartenbild): %s, Farbton %.1f Grad" % [str(ref), hue_of(ref)])
	img_c.save_png("res://renders/t375_kueste.png")
	# offenes Meer, ungesehen (Spielerpunkt deckt nur 45 m auf)
	var m5 := fresh_map()
	m5.reveal(o500.x, o500.y)
	var img5 := render(m5, o500, ext)
	img5.save_png("res://renders/t375_offen_500.png")
	var m2 := fresh_map()
	m2.reveal(o2k.x, o2k.y)
	var img2 := render(m2, o2k, 3000.0)
	img2.save_png("res://renders/t375_offen_2km.png")
	var s5 := _sea_pixels(img5, ref, 256, 256, 60.0)
	var s2 := _sea_pixels(img2, ref, 256, 256, 60.0)
	print("METRIC Offenes Meer ~500 m: %d Pixel, mittlere Farbe %s, Helligkeit %.1f %% der Kuestenfarbe, Farbton-Abstand %.1f Grad" % [s5["n"], str(s5["mean"]), 100.0 * luma(s5["mean"]) / luma(ref), absf(hue_of(s5["mean"]) - hue_of(ref))])
	print("METRIC Offenes Meer ~2 km: %d Pixel, mittlere Farbe %s, Helligkeit %.1f %% der Kuestenfarbe, Farbton-Abstand %.1f Grad" % [s2["n"], str(s2["mean"]), 100.0 * luma(s2["mean"]) / luma(ref), absf(hue_of(s2["mean"]) - hue_of(ref))])
	check("Offenes Meer ~500 m: gruen-blau wie die Kueste (Farbton <= 12 Grad) und Helligkeit 85 %% +-5 %%", int(s5["n"]) > 2000 and absf(hue_of(s5["mean"]) - hue_of(ref)) <= 12.0 and absf(luma(s5["mean"]) / luma(ref) - 0.85) <= 0.05, "%.1f %%" % (100.0 * luma(s5["mean"]) / luma(ref)) if int(s5["n"]) > 0 else "kein Meer im Bild")
	check("Offenes Meer weit draussen (ab 1000 m): 70 %% +-5 %% der Kuestenfarbe", int(s2["n"]) > 2000 and absf(luma(s2["mean"]) / luma(ref) - 0.70) <= 0.05, "%.1f %%" % (100.0 * luma(s2["mean"]) / luma(ref)) if int(s2["n"]) > 0 else "kein Meer im Bild")
	# kein schwarzes Feld: Pixel < 5 % Helligkeit, und im 2-km-Bild kein Nebelpixel mehr
	var dark := 0
	var fog := 0
	for im in [img_c, img5, img2]:
		for y in 512:
			for x in 512:
				var c: Color = im.get_pixel(x, y)
				if luma(c) < 0.05:
					dark += 1
	for y in 512:
		for x in 512:
			if (absf(img2.get_pixel(x, y).r - 0.10) < 0.012 and absf(img2.get_pixel(x, y).g - 0.10) < 0.012 and absf(img2.get_pixel(x, y).b - 0.12) < 0.012):
				fog += 1
	print("METRIC Nebel/Schwarz: Pixel < 5 %% Helligkeit in den drei Bildern: %d; Nebelfarbe im 2-km-Bild: %d" % [dark, fog])
	check("Kein schwarzes Feld (0 Pixel unter 5 %% Helligkeit) und im offenen 2-km-Bild kein Nebel mehr (0 Pixel)", dark == 0 and fog == 0, "%d / %d" % [dark, fog])
	# ungesehenes Meer INNERHALB der Welt: ab ~170 m vom Land Meerfarbe (85 %), nahe der Kueste bleibt Nebel (Umrisse unentdeckter Inseln bleiben geheim)
	var in300 := find_sea(200.0, 400.0, true)
	print("INFO Stelle ungesehen innen: ", in300)
	var mi := fresh_map()
	var inside_ok := false
	if in300.x < 1e8 and absf(in300.x) < cfg.size_m * 0.5 and absf(in300.y) < cfg.size_m * 0.5:
		var imi := render(mi, in300, 800.0)
		var cs: Color = imi.get_pixel(256, 256)
		var fogc := Color(0.10, 0.10, 0.12)
		var near_fog := 0
		var far_sea := 0
		for y in range(0, 512, 4):
			for x in range(0, 512, 4):
				var wp := Vector2(in300.x + ((float(x) + 0.5) / 512.0 - 0.5) * 800.0, in300.y + ((float(y) + 0.5) / 512.0 - 0.5) * 800.0)
				if absf(wp.x) > cfg.size_m * 0.5 or absf(wp.y) > cfg.size_m * 0.5:
					continue
				var dtl := dist_to_land(wp.x, wp.y, 400.0)
				var c: Color = imi.get_pixel(x, y)
				if dtl > 0.0 and dtl <= 100.0 and (absf(c.r - fogc.r) < 0.012 and absf(c.g - fogc.g) < 0.012 and absf(c.b - fogc.b) < 0.012):
					near_fog += 1
				if dtl >= 190.0 and absf(luma(c) / luma(ref) - 0.85) <= 0.05:
					far_sea += 1
		imi.save_png("res://renders/t375_ungesehen_300.png")
		print("METRIC Ungesehenes Meer innerhalb der Welt (Stelle %s, Landabstand 200-400 m): Mittelpixel Helligkeit %.1f %% der Kuestenfarbe; Pixel nahe Land (<= 100 m) als Nebel %d; Pixel ab 200 m Landabstand als Meer (85 %%) %d" % [str(in300), 100.0 * luma(cs) / luma(ref), near_fog, far_sea])
		inside_ok = absf(luma(cs) / luma(ref) - 0.85) <= 0.05 and near_fog > 50 and far_sea > 100
	check("Ungesehenes Meer in der Welt: ab 190 m Landabstand Meerfarbe, nahe Land (<= 100 m) Nebel", inside_ok)
	# Abstufung entlang eines Strahls vom Land hinaus (vollstaendig aufgedeckt): drei Stufen, weicher Uebergang
	var prof := _profile()
	check("Drei Tiefenstufen messbar (~100 / 85 / 70 %%) entlang eines Strahls", prof.has("p1") and absf(prof["p1"] - 1.0) <= 0.06 and absf(prof["p2"] - 0.85) <= 0.05 and absf(prof["p3"] - 0.70) <= 0.05, "%.2f / %.2f / %.2f" % [prof.get("p1", 0.0), prof.get("p2", 0.0), prof.get("p3", 0.0)] if prof.has("p1") else "kein Strahl")
	check("Uebergang ueber >= 30 m (keine Kante), beide Stufen", prof.has("w1") and prof["w1"] >= 30.0 and prof["w2"] >= 30.0, "%.0f m / %.0f m" % [prof.get("w1", 0.0), prof.get("w2", 0.0)] if prof.has("w1") else "")
	# Symbole: Kontrast zum Meer, Lage
	var marks: Array[Dictionary] = [{"kind": &"poi", "pos": o500 + Vector2(-120, 0)}, {"kind": &"build", "pos": o500 + Vector2(120, 0)}]
	var imgm := render(m5, o500, ext, marks)
	var worst := 99.0
	var offs := 0.0
	for mk in marks:
		var p := px_of(o500, ext, mk["pos"])
		var fill: Color = imgm.get_pixel(int(p.x), int(p.y))
		var sea: Color = img5.get_pixel(int(p.x), int(p.y))
		worst = minf(worst, contrast(fill, sea))
		# Schwerpunkt der Symbolpixel (Fuellfarbe) gegen die erwartete Lage
		var sx := 0.0
		var sy := 0.0
		var n := 0
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var q := imgm.get_pixel(int(p.x) + dx, int(p.y) + dy)
				if q.is_equal_approx(fill):
					sx += float(dx)
					sy += float(dy)
					n += 1
		offs = maxf(offs, maxf(absf(sx / maxf(n, 1.0) + float(int(p.x)) - p.x), absf(sy / maxf(n, 1.0) + float(int(p.y)) - p.y)))
	print("METRIC Symbole auf offenem Meer: kleinster Kontrast %.2f:1, groesste Lageabweichung %.2f px" % [worst, offs])
	check("Symbole lesbar (Kontrast >= 4,5:1) und Lage +-1 px", worst >= 4.5 and offs <= 1.0, "%.2f:1, %.2f px" % [worst, offs])
	# Weltkarte: dieselbe Wasserfarbe wie das offene Meer der Inselkarte
	var mv: Variant = load("res://scripts/map_view.gd")
	var ww: Color = mv.get("WORLD_WATER") if mv != null and mv.get("WORLD_WATER") != null else Color(0, 0, 0)
	check("Weltkarte (T374): Wasserfarbe = offenes Meer der Inselkarte (+-3/255)", absf(ww.r - s5["mean"].r) < 3.0 / 255.0 + 0.004 and absf(ww.g - s5["mean"].g) < 3.0 / 255.0 + 0.004 and absf(ww.b - s5["mean"].b) < 3.0 / 255.0 + 0.004, "%s gegen %s" % [str(ww), str(s5["mean"])])
	# Zeit: Kartenbild mit / ohne offenes Meer (abwechselnd, Median)
	var rs := []
	for k in 9:
		var t0 := Time.get_ticks_usec()
		for r in 3:
			render(m5, o500, ext)
		var a := Time.get_ticks_usec() - t0
		if m5.get("open_sea") != null:
			m5.set("open_sea", false)
		t0 = Time.get_ticks_usec()
		for r in 3:
			render(m5, o500, ext)
		var b := Time.get_ticks_usec() - t0
		if m5.get("open_sea") != null:
			m5.set("open_sea", true)
		rs.append(float(a) / float(b))
	rs.sort()
	print("METRIC Kartenbild neu/ohne offenes Meer je Paar %s, Median %.3f" % [str(rs.map(func(v): return snappedf(v, 0.001))), rs[4]])
	check("Bildzeit der Karte <= +5 %% (Median von 9 Paaren)", rs[4] <= 1.05, "%.3f" % rs[4])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

## Tiefes Kuestenwasser im Bild der Kueste: haeufigste Farbe mit Blau > 0,45 und Rot < 0,2 (Tiefe >= 8 m)
func _deep_coast_color(img: Image) -> Color:
	var cnt := {}
	for y in range(0, 512, 2):
		for x in range(0, 512, 2):
			var c := img.get_pixel(x, y)
			if c.b > 0.45 and c.r < 0.2 and c.g < 0.4 and c.b - c.r > 0.3:
				var k := c.to_html(false)
				cnt[k] = int(cnt.get(k, 0)) + 1
	var best := ""
	var bn := 0
	for k in cnt:
		if cnt[k] > bn:
			bn = cnt[k]
			best = k
	return Color.html(best) if best != "" else Color(0, 0, 0)

## Meerpixel (blau-dominant, nicht Nebel) mit Abstand >= `margin` px vom Mittelpunkt (dort liegt die aufgedeckte Stelle); Mittel
func _sea_pixels(img: Image, _ref: Color, cx: int, cy: int, margin: float) -> Dictionary:
	var sum := Color(0, 0, 0)
	var n := 0
	for y in range(0, 512, 2):
		for x in range(0, 512, 2):
			if Vector2(x - cx, y - cy).length() < margin:
				continue
			var c := img.get_pixel(x, y)
			if c.b - c.r > 0.25 and c.b > 0.3:
				sum += c
				n += 1
	return {"n": n, "mean": (sum / float(maxi(n, 1)))}

## Landabstand auf 4 m genau (grobe Ringsuche, dann Verfeinerung in der letzten 32-m-Schale)
func dist_fine(x: float, z: float, maxd: float) -> float:
	var dc := dist_to_land(x, z, maxd)
	if dc <= 0.0 or dc > maxd:
		return dc
	var r := maxf(dc - 32.0, 1.0)
	while r <= dc:
		var n := maxi(int(TAU * r / 6.0), 16)
		for k in n:
			var a := TAU * float(k) / float(n)
			if is_land_at(x + cos(a) * r, z + sin(a) * r):
				return r
		r += 4.0
	return dc

## Strahl vom Land ins offene Meer, Karte vollstaendig aufgedeckt: Helligkeit je (unabhaengig gemessenem) Landabstand
func _profile() -> Dictionary:
	var half := cfg.size_m * 0.5
	for z in range(-int(half) + 500, int(half) - 499, 500):
		for x in range(-int(half) + 500, int(half) - 499, 500):
			if not is_land_at(x, z):
				continue
			for a in 4:
				var dir := Vector2.from_angle(TAU * float(a) / 4.0)
				var p := Vector2(x, z)
				var k := 0
				while k < 400 and is_land_at(p.x, p.y):
					p += dir * 16.0
					k += 1
				if k >= 400:
					continue
				var coast := p
				var end := coast + dir * 1500.0
				if dist_to_land(end.x, end.y, 1500.0) < 1450.0:
					continue
				var m := fresh_map()
				m.cells.fill(1)
				var c := coast + dir * 750.0
				var img := m.render_region(f, c, 1700.0, 512, [] as Array[Dictionary], Rect2(-cfg.size_m, -cfg.size_m, cfg.size_m * 2.0, cfg.size_m * 2.0))
				var ds := []
				var ys := []
				for s in range(24, 1500, 8):
					var q := coast + dir * float(s)
					var pp := px_of(c, 1700.0, q)
					ds.append(dist_fine(q.x, q.y, 1600.0))
					ys.append(luma(img.get_pixel(clampi(int(pp.x), 0, 511), clampi(int(pp.y), 0, 511))))
				var p1 := _mean_in(ds, ys, 60.0, 110.0)
				var p2 := _mean_in(ds, ys, 400.0, 800.0) / p1
				var p3 := _mean_in(ds, ys, 1250.0, 1500.0) / p1
				if p1 <= 0.0 or is_nan(p2) or is_nan(p3):
					continue
				var rel := []
				for i in ds.size():
					rel.append([ds[i], ys[i] / p1])
				var w1 := _span_d(rel, 1.0, p2, 100.0, 230.0)
				var w2 := _span_d(rel, p2, p3, 900.0, 1100.0)
				print("METRIC Strahl von (%d, %d) Richtung %d Grad: Stufen 1,00 / %.3f / %.3f, Uebergaenge %.0f m / %.0f m (Landabstand unabhaengig gemessen)" % [coast.x, coast.y, a * 90, p2, p3, w1, w2])
				return {"p1": 1.0, "p2": p2, "p3": p3, "w1": w1, "w2": w2}
	return {}

func _mean_in(ds: Array, ys: Array, lo: float, hi: float) -> float:
	var sum := 0.0
	var n := 0
	for i in ds.size():
		if ds[i] >= lo and ds[i] <= hi:
			sum += ys[i]
			n += 1
	return sum / float(n) if n > 0 else NAN

## Breite (Landabstand in m) des Bereichs, in dem der Wert zwischen 1 % und 99 % des Sprungs von `a` nach `b` liegt (nur Messpunkte im Fenster [lo, hi])
func _span_d(rel: Array, a: float, b: float, lo: float, hi: float) -> float:
	var l := a + (b - a) * 0.01
	var h := a + (b - a) * 0.99
	var dmin := 1e9
	var dmax := -1e9
	for e in rel:
		if e[0] < lo or e[0] > hi:
			continue
		if (e[1] <= l and e[1] >= h) or (e[1] >= l and e[1] <= h):
			dmin = minf(dmin, e[0])
			dmax = maxf(dmax, e[0])
	return maxf(dmax - dmin, 0.0) if dmax > dmin else 0.0
