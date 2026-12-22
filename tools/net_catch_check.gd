extends SceneTree

## T498: Fischernetz fängt mit 75 %, grosse Meldung bei einem Fang. Teil 1: 20 000 Wuerfe ohne Wartezeit (Quote, Reproduzierbarkeit, Seeds).
## Teil 2: echter Spielweg (LMB wirft aus, die Wartezeit wird bis kurz vor den Fang uebersprungen): Fisch, Zeile, Quest-Signal je Treffer/Fehlwurf, und die Meldung im
## gerenderten Bild (1280x720). Neues nur ueber get()/has_method(), damit der alte Stand rot wird statt nicht zu starten.

var fails := 0
var w: Node
var msgs: Array[String] = []
var caught_n := 0
var net: Variant = load("res://scripts/fishing.gd")   ## als Skript, damit der alte Stand (ohne catch_roll) noch startet

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame
		await process_frame

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = Vector2(640, 360)
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await process_frame

func shot() -> Image:
	await process_frame   # nicht physics_frame: bei angehaltener Zeit kommt keiner
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func find_shore() -> Dictionary:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	for r in range(10, 700, 6):
		for k in 36:
			var d := Vector2.from_angle(TAU * k / 36.0)
			var p := c0 + d * float(r)
			var ab := f.above_water_at(p.x, p.y)
			if ab > 0.4 and ab < 1.6 and f.height_at(p.x, p.y) > f.water_level + 0.2:
				for kk in 24:
					var dd := Vector2.from_angle(TAU * kk / 24.0)
					var ok := true
					for dist in [9.0, 10.5, 12.0, 14.0]:
						var q: Vector2 = p + dd * dist
						if w.fishing.water_depth(q.x, q.y) < 0.5:
							ok = false
					if ok:
						return {"pos": p, "dir": dd}
	return {}

func face_water(shore: Dictionary) -> void:
	var p: Vector2 = shore["pos"]
	var d: Vector2 = shore["dir"]
	w.player.place_at(p.x, p.y)
	w.player.yaw = atan2(-d.x, -d.y)
	w.player.rotation.y = w.player.yaw

## Pixel, die verschwinden, wenn die Fangmeldung ausgeblendet wird: [Anzahl, Rechteck].
func banner_pixels(which := "catch_banner") -> Array:
	var cb: CanvasLayer = w.get(which)
	if cb == null:
		last = await shot()
		return [0, Rect2i()]
	Engine.time_scale = 0.0   # sonst zaehlt das bewegte Wasser zwischen den beiden Bildern mit
	var a := await shot()
	cb.visible = false
	var b := await shot()
	cb.visible = true
	Engine.time_scale = 1.0
	last = a
	var n := 0
	var x0 := 1 << 20
	var y0 := 1 << 20
	var x1 := -1
	var y1 := -1
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.15:
				n += 1
				x0 = mini(x0, x)
				y0 = mini(y0, y)
				x1 = maxi(x1, x)
				y1 = maxi(y1, y)
	return [n, Rect2i(x0, y0, maxi(x1 - x0 + 1, 0), maxi(y1 - y0 + 1, 0))]

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	var has_roll: bool = (net as GDScript).get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "catch_roll")
	check("Fangwurf ist eine Funktion von Seed und Wurfnummer (Stand b3020: immer Fang)", has_roll)
	teil1(has_roll)
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if await ToolGuard.await_world(self, w):
		await teil2(has_roll)
	print("NET-CATCH %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func teil1(has_roll: bool) -> void:
	if not has_roll:
		return
	var hits := 0
	var seq_a: Array[bool] = []
	var seq_b: Array[bool] = []
	var seq_other: Array[bool] = []
	for n in range(1, 20001):
		var h: bool = net.call("catch_roll", 1337, n)
		seq_a.append(h)
		hits += 1 if h else 0
		seq_b.append(net.call("catch_roll", 1337, n))
		seq_other.append(net.call("catch_roll", 4242, n))
	var rate := float(hits) / 20000.0 * 100.0
	check("20 000 Wuerfe: Fangquote 74,0 bis 76,0 %", rate >= 74.0 and rate <= 76.0, "%.2f %% (%d Treffer)" % [rate, hits])
	check("gleicher Seed, zwei Laeufe: identische Trefferfolge", seq_a == seq_b)
	var differ := 0
	for i in seq_a.size():
		differ += 1 if seq_a[i] != seq_other[i] else 0
	check("anderer Seed: andere Folge (erwartet ~37 % Abweichung)", differ > 5000 and differ < 10000, "%d von 20000 verschieden" % differ)
	var streak := 0
	var longest := 0
	for h in seq_a:
		streak = 0 if h else streak + 1
		longest = maxi(longest, streak)
	check("Fehlwuerfe haeufen sich nicht (laengste Fehlserie <= 12)", longest <= 12, "%d" % longest)

func teil2(has_roll: bool) -> void:
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.forced_wind = 0.0
	w.weather.wind = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.player.vegetation = null
	w._autosave_t = -1e12
	w.hand.force_captured = true
	w.inventory.add(&"fishnet", 1)
	w.hand.select(&"fishnet")
	w.fishing.notice.connect(func(m: String): msgs.append(m))
	w.fishing.caught.connect(func(): caught_n += 1)
	await frames(3)
	var shore := find_shore()
	if shore.is_empty():
		check("Ufer mit tiefem Wasser gefunden", false)
		return
	RenderingServer.render_loop_enabled = false
	var seen_hit := false
	var seen_miss := false
	var all_ok := true
	var log := ""
	for i in 12:
		if seen_hit and seen_miss and i >= 6:
			break
		var n: int = w.fishing.casts + 1
		var want: bool = net.call("catch_roll", 1337, n) if has_roll else true
		face_water(shore)
		await frames(3)
		var fish0: int = w.inventory.count(&"fish")
		var c0 := caught_n
		msgs.clear()
		await click()
		for k in 90:
			await frames(1)
			if w.fishing.state == Fishing.S.WAIT:
				break
		w.fishing.since_cast = Fishing.CATCH_S - Fishing.HAUL_S - Fishing.FLOP_S - 0.3   # Wartezeit ueberspringen
		for k in 600:
			await frames(1)
			if w.fishing.state == Fishing.S.IDLE:
				break
		var got: int = w.inventory.count(&"fish") - fish0
		var ok: bool = w.fishing.state == Fishing.S.IDLE and got == (1 if want else 0) and caught_n - c0 == got
		if want:
			ok = ok and msgs.any(func(m: String): return m.begins_with("Fisch gefangen"))
		else:
			ok = ok and msgs.any(func(m: String): return m == "Nichts im Netz") and not msgs.any(func(m: String): return m.begins_with("Fisch gefangen"))
		all_ok = all_ok and ok
		seen_hit = seen_hit or want
		seen_miss = seen_miss or not want
		log += "%d:%s%d " % [n, "T" if want else "F", got]
		# Bildprobe beim ersten Treffer und beim ersten Fehlwurf
		if want and not shot_hit_done:
			shot_hit_done = true
			await bildprobe_treffer()
		elif not want and not shot_miss_done:
			shot_miss_done = true
			await bildprobe_fehlwurf()
	check("echte Wuerfe (LMB): Treffer = genau 1 Fisch + Quest-Signal + Zeile, Fehlwurf = 0 Fisch, kein Signal, 'Nichts im Netz' (Folge == Vorhersage)", all_ok and seen_hit and seen_miss, log)
	RenderingServer.render_loop_enabled = true

var shot_hit_done := false
var last: Image
var shot_miss_done := false

## Bild: die Meldung nach dem Fang. t = Bilder/60 (fester Takt 60 fps); gemessen bei 0,3 s, 1,3 s, 2,3 s und 3,2 s.
func bildprobe_treffer() -> void:
	var t_now := 0
	var res := {}
	for tt in [0.3, 1.3, 2.3, 3.2]:
		var want_frame := int(round(tt * 60.0))
		RenderingServer.render_loop_enabled = false
		await frames(maxi(want_frame - t_now - 2, 0))
		RenderingServer.render_loop_enabled = true
		await frames(1)
		t_now = want_frame
		res[tt] = await banner_pixels()
		last.save_png("res://renders/t498_%d.png" % int(tt * 10.0))
	RenderingServer.render_loop_enabled = false
	var r03: Rect2i = res[0.3][1]
	var c := Vector2(r03.position) + Vector2(r03.size) * 0.5
	var mid_ok := c.distance_to(Vector2(640, 360)) <= 30.0 or absf(c.x - 640.0) <= 30.0 and absf(c.y - 360.0) <= 30.0
	check("Meldung bei 0,3 s im Bild: Breite >= 380 px, Hoehe >= 44 px, Mitte innerhalb 30 px der Bildmitte", r03.size.x >= 380 and r03.size.y >= 44 and mid_ok, "%s, Mitte %s, %d px" % [str(r03), str(c), res[0.3][0]])
	check("Meldung bei 1,3 s und 2,3 s noch da, bei 3,2 s weg", res[1.3][0] > 500 and res[2.3][0] > 200 and res[3.2][0] < 20, "%d / %d / %d px" % [res[1.3][0], res[2.3][0], res[3.2][0]])
	var cb: CanvasLayer = w.get("catch_banner")
	var fs := 0
	if cb != null:
		fs = (cb.get_node("Text") as Label).get_theme_font_size("font_size")
	check("Schrift mindestens 44 px bei 1280x720", fs >= 44, "%d px" % fs)
	await bildprobe_beide(cb)

## Grenzfall: Fundstueck-Hinweis und Fangmeldung gleichzeitig - beide lesbar, keine deckt die andere.
func bildprobe_beide(cb: CanvasLayer) -> void:
	if cb == null:
		check("Fundstueck-Hinweis und Fangmeldung zugleich: beide im Bild, Rechtecke getrennt", false, "keine Fangmeldung")
		return
	w.finds.notify("Windstein gefunden!")
	cb.call("show_catch")
	await frames(40)
	RenderingServer.render_loop_enabled = true
	await frames(1)
	var a := await banner_pixels()
	last.save_png("res://renders/t498_beide.png")
	var b := await banner_pixels("finds")
	RenderingServer.render_loop_enabled = false
	var ra: Rect2i = a[1]
	var rb: Rect2i = b[1]
	check("Fundstueck-Hinweis und Fangmeldung zugleich: beide im Bild, Rechtecke getrennt", a[0] > 500 and b[0] > 500 and not ra.intersects(rb), "Fang %s, Fund %s" % [str(ra), str(rb)])
	await frames(200)

func bildprobe_fehlwurf() -> void:
	RenderingServer.render_loop_enabled = true
	await frames(2)
	var r := await banner_pixels()
	RenderingServer.render_loop_enabled = false
	check("Fehlwurf: kein Textblock in der Bildmitte", r[0] < 20, "%d px" % r[0])
