extends SceneTree

## T184: Treppe statt Fall durchs Treppenloch (Seed 1337, kleine Welt). Ein Geschoss: Boden, vier Waende, Decke mit Treppenloch, Treppe darunter
## (wie im Turm, T142/T143). Der Spieler laeuft mit festen Schritten (1/60 s, Gehen).
## Hinunter: vom oberen Randstreifen in Treppenrichtung durch die Oeffnung - Hoehe nimmt je Bild hoechstens 0,4 m ab, kein Bild ueber 0,6 m,
## Senkrechtgeschwindigkeit <= 1,5 m/s, Ankunft im Erdgeschoss, Dauer >= 1,5 s. Dazu seitlich mitten ins Loch (ueber einer halbhohen Stufe).
## Wieder hinauf: gleiche Strecke zurueck, Endhoehe = oberes Geschoss +-0,05 m. Gegenprobe ohne Treppe: Fall (T220: > 3,0 m/s, < 1,0 s bis unten).
## Render 136_treppe_abstieg (Blick von oben in den Treppenschacht).
var fails := 0
var w: Node
var b: Builder
var pl: PlayerController

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func flat_site() -> Vector3:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	var best := Vector3(c0.x, f.height_at(c0.x, c0.y), c0.y)
	var bs := 1e9
	for dx in range(-80, 81, 8):
		for dz in range(-80, 81, 8):
			var c := c0 + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 5:
				for k in 5:
					var h := f.height_at(c.x - 2.5 + i * 1.25, c.y - 2.5 + k * 1.25)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, f.height_at(c.x, c.y), c.y)
	return best

func house(cx: float, cz: float, gy: float, with_stairs: bool) -> void:
	var y0 := gy + 0.25
	var ps: Array[Dictionary] = [
		{"uid": 1, "id": &"floor", "pos": Vector3(cx, gy, cz), "rot": 0, "supported": true},
		{"uid": 2, "id": &"wall", "pos": Vector3(cx, y0, cz - 2.0), "rot": 0, "supported": true},
		{"uid": 3, "id": &"wall", "pos": Vector3(cx, y0, cz + 2.0), "rot": 0, "supported": true},
		{"uid": 4, "id": &"wall", "pos": Vector3(cx + 2.0, y0, cz), "rot": 1, "supported": true},
		{"uid": 5, "id": &"wall", "pos": Vector3(cx - 2.0, y0, cz), "rot": 1, "supported": true},
		{"uid": 6, "id": &"ceiling_hole", "pos": Vector3(cx, y0 + 3.0, cz), "rot": 0, "supported": true},
	]
	if with_stairs:
		ps.append({"uid": 7, "id": &"stairs", "pos": Vector3(cx, y0, cz), "rot": 0, "supported": true})
	b.restore(ps, 10)

func stand(p: Vector3, yaw: float) -> void:
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	pl.rotation.y = yaw
	for i in 5:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)

## Laeuft geradeaus (Blick yaw) bis `stop` true ist oder max Bilder; Hoehe je Bild.
func walk(max_frames: int, stop: Callable) -> Array:
	var ys := [pl.position.y]
	for i in max_frames:
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		ys.append(pl.position.y)
		if stop.call():
			break
	return ys

## Auswertung einer Hoehenreihe (1/60 s je Bild): groesster Abfall je Bild, Zahl der Bilder > 0,4 / > 0,6 m, groesste Sinkgeschwindigkeit,
## Dauer vom ersten Absinken bis zur Ankunft (Hoehe <= ziel + 0,02).
func stats(ys: Array, top: float, goal: float) -> Dictionary:
	var drop := 0.0
	var n04 := 0
	var n06 := 0
	var t_start := -1
	var t_end := -1
	for i in range(1, ys.size()):
		var d: float = ys[i - 1] - ys[i]
		drop = maxf(drop, d)
		if d > 0.4:
			n04 += 1
		if d > 0.6:
			n06 += 1
		if t_start < 0 and ys[i] < top - 0.02:
			t_start = i
		if t_end < 0 and ys[i] <= goal + 0.02:
			t_end = i
	return {"drop": drop, "v": drop * 60.0, "n04": n04, "n06": n06, "dur": (t_end - t_start) / 60.0 if t_start >= 0 and t_end >= 0 else -1.0, "end": ys[-1]}

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	b = w.builder
	pl = w.player
	pl.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	var site := flat_site()
	var cx := site.x
	var cz := site.z
	var gy: float = snappedf(site.y, 0.25)
	var y0 := gy + 0.25
	var top := y0 + 3.25
	house(cx, cz, gy, true)
	await frames(2)
	print("INFO Bauplatz (%.0f, %.0f), Erdgeschoss %.2f, Obergeschoss %.2f" % [cx, cz, y0, top])
	# --- hinunter: vom hinteren Randstreifen (z +1,75) in Treppenrichtung (-z) durch die Oeffnung
	stand(Vector3(cx, top, cz + 1.75), 0.0)
	var start_ok: bool = absf(pl.position.y - top) < 0.05
	var ys := walk(600, func(): return pl.position.z < cz - 1.45)
	# am Fuss der Treppe (unterste Stufe vor der Wand) seitlich hinunter ins Erdgeschoss
	pl.yaw = -PI * 0.5
	pl.rotation.y = pl.yaw
	ys.append_array(walk(200, func(): return pl.position.x > cx + 1.1 and pl.position.y <= y0 + 0.02).slice(1))
	var s := stats(ys, top, y0)
	print("METRIC hinunter (Treppenrichtung): Start auf dem Obergeschoss %s, groesster Abfall je Bild %.3f m, Bilder > 0,4 m: %d, > 0,6 m: %d, Sinkgeschwindigkeit hoechstens %.2f m/s, Dauer %.2f s, Endhoehe %.2f (Erdgeschoss %.2f)" % [str(start_ok), s["drop"], s["n04"], s["n06"], s["v"], s["dur"], s["end"], y0])
	check("Hinunter: je Bild <= 0,4 m, kein Bild > 0,6 m, <= 1,5 m/s, Ankunft im Erdgeschoss, Dauer >= 1,5 s", start_ok and s["n04"] == 0 and s["n06"] == 0 and s["v"] <= 1.5 + 1e-3 and absf(float(s["end"]) - y0) <= 0.05 and float(s["dur"]) >= 1.5, "%.3f m, %.2f m/s, %.2f s" % [s["drop"], s["v"], s["dur"]])
	# --- seitlich mitten ins Loch (vom Seitenstreifen x +1,5 nach -x, ueber der Stufe bei z +0,3)
	stand(Vector3(cx + 1.6, top, cz + 0.3), PI * 0.5)
	# bis mittig auf die Treppe (danach liefe man auf der Gegenseite unter der Decke seitlich von der Stufe - das ist Absteigen neben der Treppe, nicht das Loch)
	var ys2 := walk(400, func(): return pl.position.x < cx + 0.1 and pl._stair_lag <= 0.0)
	var on_step := pl.position.y - y0
	var s2 := stats(ys2, top, -INF)
	print("METRIC seitlich ins Loch (bis mittig auf die Treppe): groesster Abfall je Bild %.3f m, Bilder > 0,4 m: %d, > 0,6 m: %d, Sinkgeschwindigkeit hoechstens %.2f m/s, steht auf der Stufe %.2f m ueber dem Erdgeschoss (Stufe bei z +0,3: 2,00 m)" % [s2["drop"], s2["n04"], s2["n06"], s2["v"], on_step])
	check("Seitlich ins Loch: auf die Treppe gesetzt statt Fall (je Bild <= 0,4 m, <= 1,5 m/s, steht auf der Stufe)", s2["n04"] == 0 and s2["v"] <= 1.5 + 1e-3 and absf(on_step - 2.0) <= 0.05, "%.3f m, Stufe %.2f" % [s2["drop"], on_step])
	# --- wieder hinauf: vom Fuss der Treppe (z -1,6) Richtung +z bis zum hinteren Randstreifen
	stand(Vector3(cx, y0, cz - 1.75), PI)
	var ys3 := walk(900, func(): return pl.position.z > cz + 1.7)
	var up_end := pl.position.y
	var up_max := 0.0
	for i in range(1, ys3.size()):
		up_max = maxf(up_max, float(ys3[i]) - float(ys3[i - 1]))
	print("METRIC hinauf: Endhoehe %.3f (Obergeschoss %.2f, Abw. %+.3f), z am Ende %+.2f, groesster Anstieg je Bild %.2f m, Bilder %d" % [up_end, top, up_end - top, pl.position.z - cz, up_max, ys3.size() - 1])
	check("Wieder hinauf ohne Steckenbleiben: Endhoehe = Obergeschoss +-0,05 m", absf(up_end - top) <= 0.05 and pl.position.z > cz + 1.7, "%+.3f m" % (up_end - top))
	# --- Render 136: Blick von oben in den Schacht, der Spieler halb unten auf der Treppe
	stand(Vector3(cx, top, cz + 1.75), 0.0)
	walk(70, func(): return false)
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = Vector3(cx + 1.4, top + 2.6, cz + 2.6)
	cam.look_at(Vector3(cx, y0 + 0.8, cz - 0.4))
	cam.current = true
	await frames(4)
	for i in 3:
		await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/136_treppe_abstieg.png"))
	print("INFO Render renders/136_treppe_abstieg.png (von oben in den Treppenschacht, Spieler auf dem Weg hinunter bei Y %.2f)" % pl.position.y)
	cam.current = false
	pl.camera.current = true
	# --- Gegenprobe ohne Treppe: dasselbe Loch ergibt einen Fall
	house(cx, cz, gy, false)
	await frames(2)
	stand(Vector3(cx, top, cz + 1.75), 0.0)
	var ys4 := walk(300, func(): return pl.position.y <= y0 + 0.02)
	var s4 := stats(ys4, top, y0)
	print("METRIC gegenprobe ohne treppe: groesster Abfall je Bild %.3f m (%.1f m/s), Dauer %.2f s, Endhoehe %.2f" % [s4["drop"], s4["v"], s4["dur"], s4["end"]])
	# T220: ein Fall ist kein Sprung mehr (vorher: > 1,0 m in einem Bild - das war der T220-Fehler). Fall = schneller als die Treppe (> 2 x STAIR_DESCENT)
	# und in weniger als 1,0 s unten (die Treppe braucht >= 1,5 s).
	check("Gegenprobe ohne Treppe: das Loch bleibt Loch (Fall: > 3,0 m/s, < 1,0 s bis unten)", float(s4["v"]) > 2.0 * PlayerController.STAIR_DESCENT and float(s4["dur"]) > 0.0 and float(s4["dur"]) < 1.0 and absf(float(s4["end"]) - y0) <= 0.05, "%.1f m/s, %.2f s" % [s4["v"], s4["dur"]])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
