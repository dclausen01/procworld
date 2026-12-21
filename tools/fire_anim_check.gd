extends SceneTree

## T385: Feuer bewegt sich. Lagerfeuer und Kamin auf einer freien Flaeche, nachts, mit Fenster. Rauch und Niederschlag werden ausgeblendet,
## damit nur die Flamme Pixel aendert. Flammenflaeche = helle warme Pixel im Ausschnitt um das Feuer.
## (1) zwei Bilder 0,4 s (Echtzeit) auseinander: >= 3 % der Flammenflaeche veraendert; in 5 s mehrere Formen. (2) Licht ueber 10 s: Streuung 6-12 %.
## (3) Wind 1,0: 8-12 Grad in Windrichtung (auch im Bild: Schwerpunkt der Spitze wandert), Wind 0: <= 1 Grad. (4) letzte 20 % Brennzeit: <= 60 %
## Groesse; Kamin im Regen: 0 bewegte Pixel, Licht 0. (5) gleiche Zeit -> gleiches Bild (<= 2 %). Kosten je Feuer und Bild.
## Gegenprobe Stand 2941: keine Bewegung, Licht konstant.
var fails := 0
var w: Node
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_texture().get_image()

func warm(c: Color) -> bool:
	return c.r > 0.85 and c.g > 0.12 and c.r - c.b > 0.35   # T396: weisser Kern und rote Spitze zaehlen mit

func mask(img: Image) -> Dictionary:
	var m := {}
	for y in range(100, 640):
		for x in range(340, 940):
			if warm(img.get_pixel(x, y)):
				m[Vector2i(x, y)] = true
	return m

## Anteil veraenderter Pixel an der Flammenflaeche (Vereinigung beider Masken).
func changed(a: Image, b: Image) -> float:
	var ma := mask(a)
	var mb := mask(b)
	var all := ma.duplicate()
	all.merge(mb)
	if all.is_empty():
		return 0.0
	var n := 0
	for k in all:
		var ca := a.get_pixelv(k)
		var cb := b.get_pixelv(k)
		if ma.has(k) != mb.has(k) or absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
			n += 1
	return float(n) / float(all.size())

## Nur die Flamme selbst: Pixel, die sich beim Ausblenden der Lappen aendern.
func flame_only(fa: Node) -> Dictionary:
	var on: Image = await shot()
	fa._tilt.visible = false
	var off: Image = await shot()
	fa._tilt.visible = true
	var m := {}
	for y in range(100, 640):
		for x in range(340, 940):
			var a := on.get_pixel(x, y)
			var b := off.get_pixel(x, y)
			if warm(a) and absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.08:   # nur Flammenfarbe: das Wasser dahinter bewegt sich
				m[Vector2i(x, y)] = true
	return m

func top_x(m: Dictionary) -> float:
	var top := 100000
	for k: Vector2i in m:
		top = mini(top, k.y)
	var sum := 0.0
	var n := 0
	for k: Vector2i in m:
		if k.y < top + 12:
			sum += k.x
			n += 1
	return sum / float(maxi(n, 1))

func height_of(m: Dictionary) -> int:
	var lo := 100000
	var hi := -1
	for k: Vector2i in m:
		lo = mini(lo, k.y)
		hi = maxi(hi, k.y)
	return maxi(hi - lo, 0)

func node_of(uid: int) -> Node3D:
	return w.builder._nodes[uid]

func flame(uid: int) -> Node:
	var f := node_of(uid).get_node_or_null("Flame")
	if f != null:
		f.set("spark_near_override", 40.0)   # T396: Funken gehoeren nicht zur Flammenform dieser Pruefung (eigene Pruefung: fire_look_check)
	return f

func hide_smoke(uid: int) -> void:
	var s := node_of(uid).get_node_or_null("Smoke") as Node3D
	if s != null:
		s.visible = false
		s.set_process(false)

func look_at_fire(uid: int) -> void:
	var p: Vector3 = w.builder.piece_by_uid(uid)["pos"]
	cam.global_position = p + Vector3(0.0, 0.95, 2.6)
	cam.look_at(p + Vector3(0.0, 0.65, 0.0))

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 23.0
	w.time_of_day.set_process(false)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	var wt: Weather = w.weather
	wt.force(&"clear")
	wt.show_precip = false
	wt.set_process(false)
	var t: HeightField = w.terrain
	var spot = t.find_spawn()
	var sx: float = spot.x
	var sz: float = spot.z if spot is Vector3 else spot.y
	var at := Vector3(sx, t.height_at(sx, sz) + 12.0, sz)   # in der Luft: nichts steht davor
	var b: Builder = w.builder
	b.pieces.append({"uid": 8801, "id": &"campfire", "pos": at, "rot": 0, "supported": true, "burn": 600.0})
	b.pieces.append({"uid": 8802, "id": &"fireplace", "pos": at + Vector3(14.0, 0.0, 0.0), "rot": 0, "supported": true})
	for uid in [8801, 8802]:
		b._spawn_node(b.piece_by_uid(uid))
	b.set_daylight(0.0)
	cam = Camera3D.new()
	cam.fov = 45.0
	w.add_child(cam)
	cam.current = true
	await frames(8)
	for uid in [8801, 8802]:
		var nm := "Lagerfeuer" if uid == 8801 else "Kamin"
		hide_smoke(uid)
		look_at_fire(uid)
		wt.wind = 0.3
		await frames(8)
		var a: Image = await shot()
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 400:
			await process_frame
		var c: Image = await shot()
		a.save_png("res://renders/t385_%s_a.png" % nm.to_lower())
		c.save_png("res://renders/t385_%s_b.png" % nm.to_lower())
		var area := mask(a).size()
		var ch := changed(a, c)
		check("%s: zwei Bilder (>= 0,4 s) - >= 3 %% der Flammenflaeche veraendert" % nm, area > 200 and ch >= 0.03, "Flaeche %d px, veraendert %.1f %%" % [area, 100.0 * ch])
		var fa := flame(uid)
		if fa == null:
			check("%s: Flamme vorhanden (Formen, Flackern, Wind, Erloeschen)" % nm, false, "fehlt")
			continue
		var forms: Array = []
		for ts in [10.0, 10.55, 11.8, 13.1, 14.6]:
			fa.time_override = ts
			var img: Image = await shot()
			var new_form := true
			for other: Image in forms:
				if changed(img, other) < 0.03:
					new_form = false
			if new_form:
				forms.append(img)
		check("%s: in 5 s mehrere verschiedene Formen (>= 2)" % nm, forms.size() >= 2, "%d von 5" % forms.size())
		fa.time_override = 20.0
		var d1: Image = await shot()
		fa.time_override = 23.3
		await frames(3)
		fa.time_override = 20.0
		var d2: Image = await shot()
		check("%s: gleiche Zeit - gleiche Form (Abweichung <= 2 %%)" % nm, changed(d1, d2) <= 0.02, "%.2f %%" % (100.0 * changed(d1, d2)))
		fa.set_process(false)
		var es := []
		for i in 200:
			fa.apply(30.0 + i * 0.05)
			es.append(b.light_energy(uid))
		var mean := 0.0
		for e: float in es:
			mean += e / es.size()
		var sd := 0.0
		for e: float in es:
			sd += (e - mean) * (e - mean) / es.size()
		sd = sqrt(sd) / maxf(mean, 0.001)
		check("%s: Licht flackert ueber 10 s mit 6-12 %% Streuung um den Mittelwert (heute 0)" % nm, sd >= 0.06 and sd <= 0.12, "Mittel %.2f, Streuung %.1f %%, %.2f..%.2f" % [mean, 100.0 * sd, es.min(), es.max()])
		wt.wind = 0.0
		fa.apply(20.0)
		var still_deg: float = fa.tilt_deg()
		var x0 := top_x(await flame_only(fa))
		wt.wind = 1.0
		wt.wind_dir = Vector2(1.0, 0.0)
		fa.apply(20.0)
		var deg: float = fa.tilt_deg()
		var dirv: Vector2 = fa.tilt_dir()
		var x1 := top_x(await flame_only(fa))
		check("%s: Wind 0 <= 1 Grad, Wind 1,0 8-12 Grad in Windrichtung (Spitze wandert im Bild nach rechts)" % nm, still_deg <= 1.0 and deg >= 8.0 and deg <= 12.0 and dirv.x > 0.1 and absf(dirv.y) < 0.02 and x1 > x0 + 3.0, "%.2f / %.2f Grad, Spitze %.0f -> %.0f px" % [still_deg, deg, x0, x1])
		wt.wind = 0.3
		fa.time_override = 40.0
		fa.set_process(true)
	# Erloeschen: Lagerfeuer in den letzten 20 %
	var fc := flame(8801)
	if fc != null:
		look_at_fire(8801)
		fc.time_override = 40.0
		var full: Dictionary = await flame_only(fc)
		b.piece_by_uid(8801)["burn"] = 110.0
		var low: Dictionary = await flame_only(fc)
		var hr := float(height_of(low)) / float(maxi(height_of(full), 1))
		check("Letzte 20 Prozent der Brennzeit: Flamme <= 60 Prozent der Vollgroesse (Faktor und Bild)", fc.size <= 0.6 and low.size() <= 0.6 * full.size() and hr <= 0.75, "Faktor %.2f, Bildhoehe %d -> %d px, Flaeche %d -> %d" % [fc.size, height_of(full), height_of(low), full.size(), low.size()])
		# Kamin im Regen: aus
		var fk := flame(8802)
		look_at_fire(8802)
		fk.time_override = -1.0
		wt.force(&"rain", 1.0)
		await frames(6)
		var r1: Image = await shot()
		var t1 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t1 < 400:
			await process_frame
		var r2: Image = await shot()
		var moved := 0
		for y in range(240, 520):
			for x in range(480, 800):
				var p1 := r1.get_pixel(x, y)
				var p2 := r2.get_pixel(x, y)
				if absf(p1.r - p2.r) + absf(p1.g - p2.g) + absf(p1.b - p2.b) > 0.08:
					moved += 1
		check("Erloschen (Kamin im Regen): keine Flamme, Licht 0, keine bewegten Pixel", not fk.visible and b.light_energy(8802) == 0.0 and moved == 0, "sichtbar %s, Licht %.2f, %d Pixel" % [str(fk.visible), b.light_energy(8802), moved])
		wt.force(&"clear")
		var t2 := Time.get_ticks_usec()
		for i in 2000:
			fc.apply(float(i) * 0.016)
		var us := float(Time.get_ticks_usec() - t2) / 2000.0
		check("Kosten je Feuer und Bild <= 2 Prozent eines 60-Hz-Bildes (333 us)", us <= 333.0, "%.1f us" % us)
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
