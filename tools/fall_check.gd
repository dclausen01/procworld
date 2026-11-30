extends SceneTree

## T220: Wer von einer Decke tritt, faellt. Welt "klein", Seed 1337, kopflos. Zwei frei liegende Decken (Bauteil "ceiling"): oben U, daneben (Osten)
## eine zweite L genau 2,6 m tiefer; das Gelaende liegt weit darunter. W ueber Input.parse_input_event, Spielerschritt 1/60 s mit read_move.
## (1) Ueber die Ostkante von U: Hoehe sinkt allmaehlich (groesster Sprung <= 0,35 m je Bild), Fallzeit 2,6 m wie die Schwerkraft des Spiels
##     (sqrt(2h/GRAVITY) +-0,05 s), Endpunkt auf L (+-0,05 m), nicht auf dem Gelaende.
## (2) Ueber die Westkante ins Freie: faellt bis aufs Gelaende, genau EINE Landung (on_ground false -> true), dazwischen nie am Boden.
## (3) Regression: im Sprint den steilsten Hang hinab, der Meter fuer Meter begehbar ist (Gefaelle <= MAX_SLOPE = 45 Grad, steiler geht es auch
##     nicht hinauf), bleibt man in jedem Bild am Boden (Bodenhaftung bergab).
## Gegenprobe Stand 2916 (master vor T220): <= 2 Bilder bis zum Boden.
var fails := 0
var w: Node
var b: Builder
var pl: PlayerController

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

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
			for i in 9:
				for k in 5:
					var h := f.height_at(c.x - 8.0 + i * 2.0, c.y - 4.0 + k * 2.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, f.height_at(c.x, c.y), c.y)
	return best

func stand(p: Vector3, yaw: float) -> void:
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	pl.rotation.y = yaw
	pl.on_ground = true
	for i in 5:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)

## Mit gehaltenem W (Sprint optional) bis `stop` oder max Bilder; je Bild [y, on_ground].
func walk(max_frames: int, stop: Callable, sprint := false) -> Array:
	var out := [[pl.position.y, pl.on_ground]]
	key(KEY_W, true)
	for i in max_frames:
		pl.step(1.0 / 60.0, pl.read_move(), false, sprint)
		out.append([pl.position.y, pl.on_ground])
		if stop.call():
			break
	key(KEY_W, false)
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 380.0)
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
	var site := flat_site()
	var cx := site.x
	var cz := site.z
	var gy := site.y
	var u_y := gy + 8.0
	b.restore([{"uid": 1, "id": &"ceiling", "pos": Vector3(cx, u_y, cz), "rot": 0, "supported": true}], 10)
	var u_top := b.surface_at(cx, cz, u_y + 5.0)
	var l_y := u_y - 2.6
	var ps: Array[Dictionary] = [{"uid": 1, "id": &"ceiling", "pos": Vector3(cx, u_y, cz), "rot": 0, "supported": true},
		{"uid": 2, "id": &"ceiling", "pos": Vector3(cx + 4.0, l_y, cz), "rot": 0, "supported": true}]
	b.restore(ps, 10)
	var l_top := b.surface_at(cx + 4.0, cz, l_y + 5.0)
	var terr_e: float = w.terrain.height_at(cx + 4.5, cz)
	print("INFO Bauplatz %s; Decke oben %.2f m, Decke darunter %.2f m (%.2f m tiefer), Gelaende darunter %.2f m" % [str(site.snapped(Vector3.ONE * 0.01)), u_top, l_top, u_top - l_top, terr_e])
	# ---------------- (1) ueber die Ostkante auf die tiefere Decke
	stand(Vector3(cx, u_top, cz), -PI * 0.5)   # Blick nach +x
	var on_top := absf(pl.position.y - u_top) < 0.01 and pl.on_ground
	var ys := walk(240, func(): return pl.on_ground and pl.position.y < u_top - 0.5 and pl.position.x > cx + 2.0)
	var big := 0.0
	var i0 := -1
	var i1 := -1
	for i in range(1, ys.size()):
		big = maxf(big, float(ys[i - 1][0]) - float(ys[i][0]))
		if i0 < 0 and float(ys[i][0]) < u_top - 0.01:
			i0 = i - 1   # letztes Bild auf der oberen Decke
		if i0 >= 0 and i1 < 0 and bool(ys[i][1]) and float(ys[i][0]) < u_top - 0.5:
			i1 = i
	var t_fall := (i1 - i0) / 60.0 if i0 >= 0 and i1 >= 0 else -1.0
	var h := u_top - l_top
	var t_theo := sqrt(2.0 * h / PlayerController.GRAVITY)
	var end_y: float = ys[-1][0]
	print("METRIC Kante: oben %s; groesster Sprung %.3f m/Bild, Bilder bis zum Boden %d, Fallzeit %.3f s (Schwerkraft %.1f m/s^2: %.3f s; Ticket-Fenster 0,60..0,90 setzt 9,8 voraus: %.3f s), Endhoehe %.3f (Decke %.3f, Gelaende %.3f)" % [
		str(on_top), big, i1 - i0, t_fall, PlayerController.GRAVITY, t_theo, sqrt(2.0 * h / 9.8), end_y, l_top, terr_e])
	check("Gang ueber die Deckenkante: Hoehe sinkt allmaehlich (groesster Sprung <= 0,35 m/Bild)", on_top and big <= 0.35, "%.3f m" % big)
	check("Fallzeit 2,6 m = Schwerkraft des Spiels (sqrt(2h/g) +-0,05 s)", t_fall > 0.0 and absf(t_fall - t_theo) <= 0.05, "%.3f s gegen %.3f s" % [t_fall, t_theo])
	check("Endpunkt auf der Decke darunter (+-0,05 m), nicht auf dem Gelaende", absf(end_y - l_top) <= 0.05, "%.3f gegen %.3f" % [end_y, l_top])
	# ---------------- (2) ueber die Westkante ins Freie
	stand(Vector3(cx, u_top, cz), PI * 0.5)   # Blick nach -x
	var ys2 := walk(300, func(): return pl.on_ground and pl.position.y < u_top - 0.5)
	var landings := 0
	var left := -1
	for i in range(1, ys2.size()):
		if not bool(ys2[i - 1][1]) and bool(ys2[i][1]):
			landings += 1
		if left < 0 and not bool(ys2[i][1]):
			left = i
	for i in 20:   # weiterspielen: liegt man ruhig am Boden
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)
	var terr_w: float = w.terrain.height_at(pl.position.x, pl.position.z)
	print("METRIC frei: Bilder in der Luft %d, Landungen %d, Endhoehe %.3f, Gelaende %.3f, am Boden %s" % [ys2.size() - 1 - maxi(left, 0), landings, pl.position.y, terr_w, str(pl.on_ground)])
	check("Sprung ins Freie: faellt bis aufs Gelaende, genau eine Landung", landings == 1 and absf(pl.position.y - terr_w) <= 0.05 and pl.on_ground and left > 0, "%d Landungen, %.3f gegen %.3f" % [landings, pl.position.y, terr_w])
	b.restore([], 10)
	# ---------------- (3) Hang bergab im Sprint
	var f: HeightField = w.terrain
	var best := {}
	var c0: Vector2 = f.find_spawn()
	for dx in range(-200, 201, 10):
		for dz in range(-200, 201, 10):
			for k in 8:
				var d := Vector2.from_angle(TAU * k / 8.0)
				var p0 := c0 + Vector2(dx, dz)
				if f.above_water_at(p0.x, p0.y) < 1.0 or f.above_water_at(p0.x + d.x * 20.0, p0.y + d.y * 20.0) < 1.0:
					continue
				var s := (f.height_at(p0.x, p0.y) - f.height_at(p0.x + d.x * 20.0, p0.y + d.y * 20.0)) / 20.0
				if s <= float(best.get("s", 0.0)):
					continue
				var ok := true   # Meter fuer Meter begehbar (Gefaelle <= MAX_SLOPE): steiler kommt man auch nicht hinauf
				for m in 20:
					var a := p0 + d * m
					var c := a + d
					if f.height_at(a.x, a.y) - f.height_at(c.x, c.y) > PlayerController.MAX_SLOPE or f.height_at(c.x, c.y) > f.height_at(a.x, a.y) + 0.05:
						ok = false
						break
				if ok:
					best = {"s": s, "p": p0, "d": d}
	var off := 0
	var slope_s := float(best.get("s", 0.0))
	if not best.is_empty():
		var p0: Vector2 = best["p"]
		var d: Vector2 = best["d"]
		stand(Vector3(p0.x, f.height_at(p0.x, p0.y), p0.y), atan2(-d.x, -d.y))
		var ys3 := walk(120, func(): return Vector2(pl.position.x, pl.position.z).distance_to(p0) >= 18.0, true)
		for e in ys3:
			if not bool(e[1]):
				off += 1
	print("METRIC Hang bergab: Gefaelle %.2f (20 m), Sprint, Bilder ohne Boden %d" % [slope_s, off])
	check("Hang bergab im Sprint: in jedem Bild am Boden (Bodenhaftung)", slope_s >= 0.6 and off == 0, "Gefaelle %.2f, %d Bilder" % [slope_s, off])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
