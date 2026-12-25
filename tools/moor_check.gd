extends SceneTree

## T547: Moorinsel - flach, Tuempel, dichterer Wald, eigene Farben. Aufruf ueber tools/moor_check.sh. Teile: daten | bild
## daten (kopflos): 20 Seeds, 10-km-Segmente: jede Moorinsel gegen dasselbe Segment als Mischwald; Tuempel (Zahl, Lage, Tiefe, Flaeche, begehbar),
##   Hoehe, Kuestenlinie, Baeume je 200 x 200 m, Determinismus, alte Welt (shapes = 0) unveraendert.
## bild (xvfb, kleine Welt): gleiche Kamera, 12 Uhr klar: Moor gegen Mischwald; Tuempel im Bild; Waten auf dem echten Spielweg.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func cfg_for(sd: int, t: StringName, shapes := 1) -> WorldConfig:
	var c := WorldConfig.new()
	c.apply_preset(&"archipel_gross")
	c.world_seed = sd
	c.island_type = t
	c.set("shapes", shapes)
	return c

## Feld wie im Spiel. `like`: Ruinen eines gleichen Felds uebernehmen (die Suche kostet 17 s je Insel); `decor`: mit Pfaden und Kleinkram
func field(sd: int, t: StringName, shapes := 1, like: HeightField = null, decor := false) -> HeightField:
	var f := HeightField.new()
	f.data_only = true
	f.generate(cfg_for(sd, t, shapes))
	var ru: Ruins = like.get_meta("ruins") if like != null else Ruins.new()
	if like == null:
		ru.with_decor = decor
		ru.generate(f, sd)
	if ru.has_method("pond_block"):
		f.callv("make_lakes", [ru.lake_avoid(), ru.call("pond_block", f)])
	else:
		f.make_lakes(ru.lake_avoid())
	f.set_meta("ruins", ru)
	f.set_meta("avoid", ru.lake_avoid())
	return f

func ponds_of(f: HeightField) -> Array:
	return f.rivers.get("ponds").list if f.rivers != null and f.rivers.get("ponds") != null else []

## hoechste Erhebung ueber dem Meer: grobes Raster + Gipfelsuche
func top_of(f: HeightField) -> float:
	var s := f.summits(f.water_level + 5.0, 400.0, 3)
	return (float(s[0]["h"]) - f.water_level) if not s.is_empty() else 0.0

## Kueste: [Punkte, an denen Land und Meer getauscht sind, groesste Hoehe ueber oder unter dem Meer im alten Gelaende dort (m)]
func coast_diff(a: HeightField, b: HeightField) -> Array:
	var d := 0
	var off := 0.0
	for j in 60:
		for i in 60:
			var x := -4500.0 + i * 150.0
			var z := -4500.0 + j * 150.0
			var old := b.base_height_at(x, z) - b.water_level
			if (a.base_height_at(x, z) > a.water_level) != (old > 0.0):
				d += 1
				off = maxf(off, absf(old))
	return [d, off]

## Baeume je Quadrat von 200 m (jede Vegetationskachel hat vier), dieselben Kacheln fuer beide Felder
func trees(f: HeightField, keys: Array) -> PackedInt32Array:
	var v := Vegetation.new()
	v.build_tiled(f)
	var out := PackedInt32Array()
	for key: Vector2i in keys:
		var n := PackedInt32Array([0, 0, 0, 0])
		var o := v.tile_rect(key).position
		for t: Transform3D in v.generate_tile(key)[&"wood"]:
			n[clampi(int((t.origin.x - o.x) / 200.0), 0, 1) + 2 * clampi(int((t.origin.z - o.y) / 200.0), 0, 1)] += 1
		out.append_array(n)
	v.free()
	return out

## Eine Welt s auswerten.
func insel(s: int) -> Dictionary:
	var moore := 0
	var bad := {"zahl": [], "lage": [], "hoehe": [], "gleich": [], "misch": [], "alt": [], "tiefe": [], "pfad": []}
	var tm := 0
	var tw := 0
	var ratios := PackedFloat32Array()
	var areas := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var glades := 0
	var woods := 0
	var coast_n := 0
	var coast_off := 0.0
	var squares := 0
	var types := IslandTypes.all_types(s)
	var seg := ""
	for k: String in types:
		if types[k] == &"moor":
			seg = k
			break
	if seg == "":   # Welt ohne Moorinsel: das Segment (1,1) als Moor rechnen, damit alle 20 Seeds zaehlen
		seg = "1_1"
	moore += 1
	var sd := Segments.segment_seed(s, int(seg.get_slice("_", 0)), int(seg.get_slice("_", 1)))
	var f := field(sd, &"moor", 1, null, s <= 5)
	var w := field(sd, &"mischwald", 1, f)
	var ps := ponds_of(f)
	if ps.size() < 6 or ps.size() > 16:
		bad["zahl"].append("%d: %d" % [s, ps.size()])
	for p: Dictionary in ps:
		var c: Vector2 = p["pos"]
		var above := f.base_height_at(c.x, c.y) - f.water_level
		var near := INF
		for o: Vector2 in f.get_meta("avoid"):
			near = minf(near, o.distance_to(c))
		# Neigung ueber die Tuempelbreite aus dem Gelaende ohne Tuempel (nicht aus der Formel des Tuempels)
		var g := Vector2(f.base_height_at(c.x + 8.0, c.y) - f.base_height_at(c.x - 8.0, c.y), f.base_height_at(c.x, c.y + 8.0) - f.base_height_at(c.x, c.y - 8.0)) / 16.0
		if above > 25.0 or above <= 0.0 or rad_to_deg(atan(g.length())) > 12.0 or near < 20.0 or c.distance_to(f.find_spawn()) < 40.0:
			bad["lage"].append("%d: %.1f m, %.1f Grad, Ruine %.0f m" % [s, above, rad_to_deg(atan(g.length())), near])
		# Wasser aus der Abfrage des Spiels: 0,25-m-Raster
		var wet := 0
		var deep := 0.0
		for b in range(-44, 45):
			for a in range(-44, 45):
				var q := c + Vector2(a, b) * 0.25
				if q.distance_to(c) > 10.0:   # groesster Tuempelradius 9,3 m; weiter weg kann schon das Meer liegen
					continue
				var dep := f.water_surface_at(q.x, q.y) - f.height_at(q.x, q.y)
				if dep > 0.0:
					wet += 1
					deep = maxf(deep, dep)
		areas.append(wet / 16.0)
		for path: Dictionary in (f.get_meta("ruins") as Ruins).paths:
			for q: Vector2 in path["points"]:
				if f.water_surface_at(q.x, q.y) > f.height_at(q.x, q.y) and q.distance_to(c) < 12.0:
					bad["pfad"].append("%d: %s" % [s, str(q)])
		for tr in (f.get_meta("ruins") as Ruins).trinkets:
			if Vector2(tr["pos"].x, tr["pos"].z).distance_to(c) < 9.0 and f.water_surface_at(tr["pos"].x, tr["pos"].z) > f.height_at(tr["pos"].x, tr["pos"].z):
				bad["pfad"].append("%d: Kleinkram %s" % [s, str(tr["pos"])])
		if deep < 0.2 or deep > 1.01 or wet / 16.0 < 4.0 or wet / 16.0 > 205.0:
			bad["tiefe"].append("%d: %.2f m, %.0f m2" % [s, deep, wet / 16.0])
	var t := top_of(f)
	tops.append(t)
	if t > 70.0 or t < 25.0:
		bad["hoehe"].append("%d: %.0f m" % [s, t])
	var cd := coast_diff(f, w)
	coast_n += int(cd[0])
	coast_off = maxf(coast_off, float(cd[1]))
	if not ponds_of(w).is_empty():
		bad["misch"].append(s)
	if s <= 5:
		var f2 := field(sd, &"moor", 1, f)
		if str(ponds_of(f2)) != str(ps) or absf(f2.height_at(123.0, -321.0) - f.height_at(123.0, -321.0)) > 0.001:
			bad["gleich"].append(s)
		f2.free()
		var alt := field(sd, &"moor", 0, f)   # alte Welt: Gelaende wie Mischwald, keine Tuempel
		var off := 0
		for i in 400:
			var x := -4000.0 + (i % 20) * 400.0
			var z := -4000.0 + (i / 20) * 400.0
			off += int(alt.height_at(x, z) != w.height_at(x, z))
		if off > 0 or not ponds_of(alt).is_empty():
			bad["alt"].append("%d: %d" % [s, off])
		alt.free()
	# Quadrate um den Startpunkt und verstreut, Land in beiden Feldern
	var spots: Array = []
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	for i in 400:
		var key := Vector2i(rng.randi_range(-10, 9), rng.randi_range(-10, 9))
		var land := 0
		for q in 16:
			var at := (Vector2(key) + Vector2(q % 4 + 0.5, q / 4 + 0.5) / 4.0) * Vegetation.TILE_M
			land += int(w.base_height_at(at.x, at.y) > w.water_level + 3.0)
		if land >= 12 and not spots.has(key):
			spots.append(key)
		if spots.size() >= 6:
			break
	var a := trees(f, spots)
	var b := trees(w, spots)
	var sa := 0
	var sb := 0
	for i in a.size():
		sa += a[i]
		sb += b[i]
		squares += 1
		glades += int(a[i] < 10)
		woods += int(a[i] >= 50)
	tm += sa
	tw += sb
	ratios.append(float(sa) / maxf(sb, 1.0))
	print("METRIC Seed %d (%s): %d Tuempel, hoechste Erhebung %.0f m (Mischwald %.0f), Baeume je 200x200 m: Moor %.0f, Mischwald %.0f" % [s, seg, ps.size(), t, top_of(w), float(sa) / a.size(), float(sb) / b.size()])
	f.free()
	w.free()
	return {"moore": moore, "bad": bad, "tm": tm, "tw": tw, "ratios": ratios, "areas": areas, "tops": tops, "glades": glades, "woods": woods, "coast_n": coast_n, "coast_off": coast_off, "squares": squares}

func daten() -> void:
	var moore := 0
	var bad := {"zahl": [], "lage": [], "hoehe": [], "gleich": [], "misch": [], "alt": [], "tiefe": [], "pfad": []}
	var tm := 0
	var tw := 0
	var ratios := PackedFloat32Array()
	var areas := PackedFloat32Array()
	var tops := PackedFloat32Array()
	var glades := 0
	var woods := 0
	var coast_n := 0
	var coast_off := 0.0
	var squares := 0
	var last := 20   # "bis=3": kurzer Lauf mit weniger Inseln
	for a in OS.get_cmdline_user_args():
		if a.begins_with("bis="):
			last = int(a.substr(4))
	for s in range(1, last + 1):
		var r := insel(s)
		for n: String in bad:
			bad[n].append_array(r["bad"][n])
		moore += r["moore"]
		tm += r["tm"]
		tw += r["tw"]
		ratios.append_array(r["ratios"])
		areas.append_array(r["areas"])
		tops.append_array(r["tops"])
		glades += r["glades"]
		woods += r["woods"]
		coast_n += r["coast_n"]
		coast_off = maxf(coast_off, r["coast_off"])
		squares += r["squares"]
	ratios.sort()
	areas.sort()
	tops.sort()
	check("%d Moorinseln: je 6 bis 16 Tuempel" % last, moore == last and bad["zahl"].is_empty(), str(bad["zahl"]))
	check("Tuempel im Flachland (<= 25 m, <= 12 Grad), frei von Start (40 m) und Ruinen (20 m)", areas.size() > 0 and bad["lage"].is_empty(), str(bad["lage"]))
	check("kein Tuempel auf Pfad oder Kleinkram (Seeds 1 bis 5)", areas.size() > 0 and bad["pfad"].is_empty(), str(bad["pfad"]))
	check("Tuempel 0,2 bis 1,0 m tief, 4 bis 200 m2 (Wasserabfrage des Spiels)", areas.size() > 0 and bad["tiefe"].is_empty(), "%s; Flaeche %.0f bis %.0f m2" % [str(bad["tiefe"]), areas[0] if areas.size() > 0 else 0.0, areas[-1] if areas.size() > 0 else 0.0])
	check("hoechste Erhebung 25 bis 70 m ueber dem Meer", bad["hoehe"].is_empty(), "%.0f bis %.0f m %s" % [tops[0], tops[-1], str(bad["hoehe"])])
	check("Kuestenlinie wie vorher: getauscht nur, wo das Gelaende schon vorher hoechstens 0,5 m vom Meeresspiegel lag, <= 0,5 % der Punkte", coast_off <= 0.5 and coast_n <= 18 * last, "%d von %d Punkten, hoechstens %.2f m" % [coast_n, 3600 * last, coast_off])
	check("Mischwald: keine Tuempel", bad["misch"].is_empty(), str(bad["misch"]))
	check("zweimal gebaut = gleich (Seeds 1 bis 5)", bad["gleich"].is_empty(), str(bad["gleich"]))
	check("alte Welt (shapes 0): Gelaende unveraendert, keine Tuempel (Seeds 1 bis 5)", bad["alt"].is_empty(), str(bad["alt"]))
	check("Baeume Moor / Mischwald >= 1,5", tm >= 1.5 * tw and tw > 0, "%.2f gesamt, je Insel %.2f bis %.2f" % [float(tm) / maxf(tw, 1.0), ratios[0], ratios[-1]])
	check("Waldstuecke (>= 50 Baeume je 200x200 m) und Lichtungen (< 10): je >= 8 % der Quadrate", glades >= squares * 0.08 and woods >= squares * 0.08, "%d Lichtungen, %d Waldstuecke von %d" % [glades, woods, squares])

# ---------------------------------------------------------------- Bild
var w: Node

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func calm() -> void:
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.season_day = 7.5   # Sommer
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.creatures.visible = false
	w._hud_layer.visible = false
	w.hand.visible = false

## Harter Wechsel, Spieler noch vor dem naechsten Bild auf der Zielinsel: sonst steht er neben einer dritten Insel, deren Vorbau startet, und das
## Zeichnen kann dabei stehenbleiben (auch in b3045).
func go(to: Vector2i) -> void:
	w.segments.force_switch(to)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)

func wood(on: bool) -> void:
	w.vegetation.visible = on
	w.flowers.visible = on

## Mittlere Bodenfarbe: untere Bildhaelfte ohne Pflanzen
func ground(at: Vector2, yaw: float) -> Color:
	wood(false)   # vor dem Zeichnen: spart Bildzeit
	await stand(at, yaw, -0.35, 5)
	var img := root.get_texture().get_image()
	wood(true)
	var acc := Vector3.ZERO
	var n := 0
	for y in range(img.get_height() / 2, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var c := img.get_pixel(x, y)
			acc += Vector3(c.r, c.g, c.b)
			n += 1
	return Color(acc.x / n, acc.y / n, acc.z / n)

func stand(at: Vector2, yaw: float, pitch: float, n := 12) -> void:
	w.player.place_at(at.x, at.y)
	w.player.yaw = yaw
	w.player.camera.rotation.x = pitch
	w.player.set("pitch", pitch)
	for i in 4:
		await physics_frame
	w.vegetation.process_mode = Node.PROCESS_MODE_INHERIT
	await frames(n)

func key_w(down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_W
	ev.physical_keycode = KEY_W
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func bild() -> void:
	var sd := 0
	var ij := Vector2i.ZERO
	for s in range(1, 60):   # erste Welt mit Moorinsel
		var types := IslandTypes.all_types(s)
		for k: String in types:
			if types[k] == &"moor" and sd == 0:
				sd = s
				ij = Vector2i(int(k.get_slice("_", 0)), int(k.get_slice("_", 1)))
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", str(sd)])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	calm()
	go(ij)
	await frames(20)
	calm()
	check("Welt %d, Segment %s ist die Moorinsel" % [sd, str(ij)], w.terrain.config.island_type == &"moor")
	var ps := ponds_of(w.terrain)
	var sp: Vector2 = w.terrain.find_spawn()
	var spots: Array = []   # Bodenproben: um den Startpunkt, trocken und flach
	for k in 40:
		var q := sp + Vector2.from_angle(k * 2.4) * (30.0 + 14.0 * k)
		var above: float = w.terrain.base_height_at(q.x, q.y) - w.terrain.water_level
		if above > 6.0 and above < 60.0 and w.terrain.water_surface_at(q.x, q.y) < w.terrain.height_at(q.x, q.y):
			spots.append(q)
		if spots.size() >= 6:
			break
	var moor: Array = []
	for q: Vector2 in spots:
		moor.append(await ground(q, 0.0))
	await stand(sp, 0.0, 0.0)
	root.get_texture().get_image().save_png("res://renders/t547_moor.png")
	# --- Tuempel im Bild und zu Fuss
	check("Tuempel auch in der kleinen Welt (6 bis 16)", ps.size() >= 6 and ps.size() <= 16, "%d" % ps.size())
	if not ps.is_empty():
		var p: Dictionary = ps[0]
		var c: Vector2 = p["pos"]
		var from := c + Vector2(0, float(p["reach"]) + 4.0)
		await stand(from, 0.0, -0.25)
		var with := root.get_texture().get_image()
		with.save_png("res://renders/t547_tuempel.png")
		var disc: Node3D = w.find_child("LakePond0", true, false)
		disc.visible = false
		await frames(3)
		var without := root.get_texture().get_image()
		disc.visible = true
		var px := 0
		for y in range(0, with.get_height(), 2):
			for x in range(0, with.get_width(), 2):
				var a := with.get_pixel(x, y)
				var b := without.get_pixel(x, y)
				px += 4 * int(absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.06)
		check("Tuempel im Bild sichtbar (>= 3000 Pixel Wasser aus %.0f m)" % from.distance_to(c), px >= 3000, "%d Pixel" % px)
		w.vegetation.visible = false
		var wet := 0
		var swam := false
		var deepest := 0.0
		key_w(true)
		var z_end: float = c.y - float(p["reach"]) - 1.0
		for i in 1200:
			await physics_frame
			var pp: Vector3 = w.player.position
			wet += int(w.player.in_water)
			swam = swam or w.player.swimming
			deepest = maxf(deepest, w.terrain.water_surface_at(pp.x, pp.z) - pp.y)
			if pp.z < z_end:
				break
		key_w(false)
		w.vegetation.visible = true
		check("mit W durch den Tuempel gewatet: nass, nie geschwommen, drueben wieder heraus", wet >= 20 and not swam and w.player.position.z < z_end + 1.0, "%d Schritte nass, tiefste Stelle %.2f m, z %.1f (Ziel %.1f)" % [wet, deepest, w.player.position.z, z_end])
		var full: Vector3 = w.player.position
		check("am anderen Ufer auf dem Boden", absf(full.y - w.terrain.height_at(full.x, full.z)) < 0.4, "%.2f m" % (full.y - w.terrain.height_at(full.x, full.z)))
	# --- dasselbe Segment mit dem Klima und Gelaende des Mischwalds (neutrale Werte: Heimat-Typ)
	w.segments.islands = ""
	go(Vector2i.ZERO)
	await frames(6)
	go(ij)
	await frames(20)
	calm()
	check("Vergleichsinsel hat dieselben neutralen Klimawerte wie der Mischwald", IslandClimate.params(w.terrain.config.island_type) == IslandClimate.params(&"mischwald"))
	var lm := 0.0
	var lw := 0.0
	var dist := 0.0
	for i in spots.size():
		var g: Color = await ground(spots[i], 0.0)
		var m: Color = moor[i]
		lm += m.get_luminance()
		lw += g.get_luminance()
		dist += Vector3(m.r - g.r, m.g - g.g, m.b - g.b).length()
		print("METRIC Boden %d: Moor %s, Mischwald %s" % [i, m.to_html(false), g.to_html(false)])
	await stand(sp, 0.0, 0.0)
	root.get_texture().get_image().save_png("res://renders/t547_mischwald.png")
	check("Moorboden dunkler: Luma <= 0,85 x Mischwald", spots.size() >= 4 and lm <= 0.85 * lw, "%.2f (%d Stellen)" % [lm / maxf(lw, 0.001), spots.size()])
	check("Farbabstand Moor / Mischwald >= 0,06", dist / maxf(spots.size(), 1) >= 0.06, "%.3f" % (dist / maxf(spots.size(), 1)))

func _initialize() -> void:
	await process_frame
	if "bild" in OS.get_cmdline_user_args():
		ToolGuard.watch(self, 1400.0)
		await bild()
	else:
		daten()
	print("ERGEBNIS %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
