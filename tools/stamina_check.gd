extends SceneTree

## T400: Ausdauer (kleine Welt, Seed 1337). Echte Tasten (Shift, W, Leertaste), echte Physikschritte; Zeiten in Physik-Ticks gezaehlt.
## Die Sollzahlen stehen hier wie im Ticket, nicht aus Stamina gelesen. HUD im gerenderten Bild (mit und ohne Balkenknoten).
## Gegenprobe (Stand 2956): Dauersprint bleibt bei 9 m/s, es gibt keine Ausdauer.

const HZ := 60.0
var fails := 0
var w: Node
var p: Node
var st                      ## p.stamina (untypisiert: im alten Stand gibt es die Klasse nicht)
var tick := 0
var way := 0.0              ## zurueckgelegter Weg (m), Ruecksetzungen zaehlen nicht
var home := Vector3.ZERO    ## Anfang der Laufbahn; wer 15 m weg ist, wird zurueckgesetzt
var _last := Vector3.INF
var tired := 0              ## Meldungen "ausser Atem"
var zero_tick := -1         ## erster Tick mit Wert 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func _on_tick() -> void:
	tick += 1
	if p == null or not is_instance_valid(p):
		return
	var at: Vector3 = p.position
	if _last != Vector3.INF:
		var d := Vector2(at.x - _last.x, at.z - _last.z).length()
		if d < 1.0:
			way += d
	if home != Vector3.ZERO and Vector2(at.x - home.x, at.z - home.z).length() > 15.0:
		p.position = home
		p.velocity = Vector3.ZERO
	_last = p.position
	if st != null and st.value <= 0.0 and zero_tick < 0:
		zero_tick = tick

func wait_s(s: float) -> void:
	var until := tick + int(round(s * HZ))
	while tick < until:
		await physics_frame

## Mittleres Tempo (m/s) ueber die naechsten s Sekunden.
func speed_over(s: float) -> float:
	var t0 := tick
	var w0 := way
	await wait_s(s)
	return (way - w0) / ((tick - t0) / HZ)

## Aenderung des Werts je Sekunde ueber die naechsten s Sekunden.
func rate_over(s: float) -> float:
	var t0 := tick
	var v0: float = st.value
	await wait_s(s)
	return (st.value - v0) / ((tick - t0) / HZ)

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func release_all() -> void:
	for k in [KEY_W, KEY_SHIFT, KEY_SPACE]:
		key(k, false)

func stand(at: Vector3, yaw: float) -> void:
	release_all()
	home = Vector3.ZERO
	p.on_ladder = -1
	p.position = at
	p.velocity = Vector3.ZERO
	p.yaw = yaw
	p.rotation.y = yaw
	_last = Vector3.INF
	await wait_s(0.5)
	home = p.position

## Ebene, trockene Bahn: von hier 25 m nach -z hoechstens 0,8 m Hoehenunterschied.
func runway() -> Vector3:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	var best := Vector3.ZERO
	var bs := 1e9
	for dx in range(-150, 151, 10):
		for dz in range(-150, 151, 10):
			var c := c0 + Vector2(dx, dz)
			var h := f.height_at(c.x, c.y)
			var lo := h
			var hi := h
			var dry := true
			for k in range(-3, 26):
				for gx in [-1.0, 0.0, 1.0]:
					var y := f.height_at(c.x + gx, c.y - k)
					lo = minf(lo, y)
					hi = maxf(hi, y)
					dry = dry and f.above_water_at(c.x + gx, c.y - k) > 0.5
			if dry and hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, h, c.y)
	print("INFO Laufbahn bei (%.0f, %.0f), Hoehenunterschied %.2f m" % [best.x, best.z, bs])
	return best

## Tiefes Wasser: 25 m nach -z ueberall mindestens 2,5 m tief.
func deep_water() -> Vector3:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	for r in range(20, 900, 10):
		for k in 48:
			var c := c0 + Vector2.from_angle(TAU * k / 48.0) * r
			var ok := true
			for m in range(-3, 26, 2):
				var s := f.water_surface_at(c.x, c.y - m)
				ok = ok and s - f.height_at(c.x, c.y - m) > 2.5 and f.ice_at(c.x, c.y - m) == -INF
			if ok:
				return Vector3(c.x, f.water_surface_at(c.x, c.y) - 1.1, c.y)
	return Vector3.INF

## Steilhang (Steigung 1,25..1,9 ueber 4 m): [Fusspunkt, Blickrichtung bergauf]
func steep_slope() -> Array:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	for r in range(10, 700, 6):
		for k in 64:
			var c := c0 + Vector2.from_angle(TAU * k / 64.0) * r
			var h := f.height_at(c.x, c.y)
			if f.above_water_at(c.x, c.y) < 1.0:
				continue
			for a in 8:
				var yaw := TAU * a / 8.0
				var fwd := Vector2(-sin(yaw), -cos(yaw))
				var ok := true
				var prev := h
				for m in range(1, 9):
					var q := c + fwd * m * 0.5
					var y := f.height_at(q.x, q.y)
					ok = ok and (y - prev) / 0.5 > 1.25 and (y - prev) / 0.5 < 1.9
					prev = y
				if ok:
					return [Vector3(c.x, h, c.y), yaw]
	return []

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Bildpunkte, die der Balken im Bild ausmacht (mit gegen ohne Knoten): [Anzahl, Rechteck der Punkte]
func bar_pixels() -> Array:
	var bar: Control = w.ui.get_node("Stamina")
	var with_img := await shot()
	bar.visible = false
	var without := await shot()
	bar.visible = true
	var r: Rect2i = Rect2i((root.get_final_transform() * bar.get_global_rect()).grow(10.0)).intersection(Rect2i(Vector2i.ZERO, with_img.get_size()))
	var n := 0
	var box := Rect2i()
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var a := with_img.get_pixel(x, y)
			var b := without.get_pixel(x, y)
			if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.15:
				box = Rect2i(x, y, 1, 1) if n == 0 else box.merge(Rect2i(x, y, 1, 1))
				n += 1
	return [n, box]

func new_world(saved: Dictionary) -> Node:
	var n = load("res://scenes/world.tscn").instantiate()
	n.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not saved.is_empty():
		n.pending_save = saved
	root.add_child(n)
	if not await ToolGuard.await_world(self, n):
		return n
	n.time_of_day.hours_per_second = 0.0
	n.time_of_day.hour = 12.0
	n._autosave_t = -1e12
	return n

func finish() -> void:
	release_all()
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = await new_world({})
	await frames(5)
	p = w.player
	st = p.get("stamina")
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	p.vegetation = null   # kein Baum auf der Bahn
	root.disable_3d = true   # Bewegungsteil: nur das HUD wird gezeichnet
	physics_frame.connect(_on_tick)
	var lane := runway()

	# ---- Dauersprint (laeuft auch im alten Stand)
	await stand(lane, 0.0)
	if st != null:
		st.exhausted.connect(func(): tired += 1)
		check("Start: Wert 100", absf(st.value - 100.0) < 0.001, "%.1f" % st.value)
		var px := await bar_pixels()
		check("HUD: voll = 0 Bildpunkte", px[0] == 0, "%d" % px[0])
		await stand(lane, 0.0)
	zero_tick = -1
	var t0 := tick
	key(KEY_SHIFT, true)
	key(KEY_W, true)
	await wait_s(2.0)
	var fast := await speed_over(4.0)
	check("Sprint: Tempo wie bisher 9 m/s", absf(fast - 9.0) <= 0.5, "%.2f m/s" % fast)
	await wait_s(3.0)   # bis Sekunde 9
	var after := await speed_over(1.4)
	check("Dauersprint: nach 9 s nur noch Gehtempo (5 m/s)", absf(after - 5.0) <= 0.5, "%.2f m/s" % after)
	if st == null:
		check("Ausdauer vorhanden (Gegenprobe: alter Stand hat keine)", false)
		finish()
		return
	var t_empty := (zero_tick - t0) / HZ if zero_tick > 0 else -1.0
	check("Volle Leiste reicht 8,3 s (+-0,3) bis 0", absf(t_empty - 8.333) <= 0.3, "%.2f s" % t_empty)
	await wait_s(8.0)   # Shift bleibt gedrueckt
	var held := await speed_over(2.0)
	check("Shift weiter gehalten: bleibt beim Gehtempo, Meldung genau einmal", tired == 1 and absf(held - 5.0) <= 0.5, "%.2f m/s, %d Meldungen" % [held, tired])

	# ---- Erschoepft
	await stand(lane, 0.0)
	tired = 0
	st.value = 4.0
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait_s(0.1)
	var told := false
	for l in w.find_children("*", "Label", true, false):
		told = told or ((l as Label).is_visible_in_tree() and (l as Label).text.contains("Ausser Atem"))
	var slow := await speed_over(0.5)
	check("Unter 5: kein Sprint, \"Ausser Atem\" steht da, einmal", told and tired == 1 and absf(slow - 5.0) <= 0.5, "%.2f m/s, %d Meldung, sichtbar %s" % [slow, tired, str(told)])
	key(KEY_SHIFT, false)
	await wait_s(0.1)
	st.value = 40.0          # genug Ausdauer: jetzt haelt nur noch die Sperre
	key(KEY_SHIFT, true)     # neuer Druck 0,7 s nach der Erschoepfung
	await wait_s(0.1)
	var during := await speed_over(1.0)   # bis Sekunde 1,8
	check("Innerhalb der 2 s kein Sprint, auch mit Wert 40 und neuem Druck", absf(during - 5.0) <= 0.5, "%.2f m/s" % during)
	key(KEY_SHIFT, false)
	await wait_s(0.5)        # Sekunde 2,3
	key(KEY_SHIFT, true)
	await wait_s(0.2)
	var again := await speed_over(2.0)
	check("Nach 2 s und neuem Druck wird wieder gesprintet", absf(again - 9.0) <= 0.7 and tired == 1, "%.2f m/s" % again)
	await stand(lane, 0.0)
	await wait_s(2.5)
	st.value = 6.0
	tired = 0
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait_s(0.15)
	check("Grenze: mit 6 beginnt der Sprint noch", st.value < 6.0 - 1.0 and tired == 0, "Wert %.2f" % st.value)

	# ---- Was nichts kostet
	await stand(lane, 0.0)
	st.value = 100.0
	key(KEY_W, true)
	await wait_s(3.0)
	var walked: float = st.value
	release_all()
	key(KEY_SHIFT, true)
	await wait_s(2.0)
	check("Gehen und Shift im Stand kosten nichts", walked == 100.0 and st.value == 100.0, "gehen %.1f, Shift im Stand %.1f" % [walked, st.value])

	# ---- Balken nur bei Benutzung (Entscheidung Dennis 11.12.)
	await stand(lane, 0.0)
	await wait_s(2.5)
	st.value = 50.0
	key(KEY_W, true)
	await wait_s(0.5)
	var walking_px: int = (await bar_pixels())[0]
	check("Gehen mit halber Ausdauer: kein Balken", walking_px == 0 and st.value < 100.0, "%d Punkte bei Wert %.1f" % [walking_px, st.value])
	release_all()
	await wait_s(2.5)
	st.value = 3.0
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait_s(0.1)
	var tired_px: int = (await bar_pixels())[0]
	check("Ausser Atem: Balken da", tired_px > 0, "%d Punkte" % tired_px)
	release_all()
	await wait_s(2.5)   # Sperre ablaufen lassen, sonst sprintet der naechste Teil nicht

	# ---- Erholung
	var rates := {}
	for food in [&"", &"stew", &"bread"]:
		for walking in [false, true]:
			await stand(lane, 0.0)
			w.satiety.left = 0.0
			if food != &"":
				w.satiety.meal(food)
			key(KEY_W, true)
			key(KEY_SHIFT, true)
			await wait_s(0.5)
			key(KEY_SHIFT, false)
			if not walking:
				key(KEY_W, false)
			st.value = 20.0
			await wait_s(0.1)
			var v0: float = st.value
			await wait_s(1.25)
			var paused: float = st.value - v0
			await wait_s(0.45)   # 1,8 s nach dem Sprint
			rates[[food, walking]] = await rate_over(3.0)
			if food == &"" and not walking:
				check("Erst nach 1,5 s Pause steigt der Wert", absf(paused) < 0.01 and rates[[food, walking]] > 1.0, "in 1,35 s %+.2f" % paused)
	w.satiety.left = 0.0
	var rest: float = rates[[&"", false]]
	var walk: float = rates[[&"", true]]
	check("Erholung im Stand 8/s (+-0,5)", absf(rest - 8.0) <= 0.5, "%.2f/s" % rest)
	check("Erholung im Gehen 3/s (+-0,3)", absf(walk - 3.0) <= 0.3, "%.2f/s" % walk)
	var x_stew: float = rates[[&"stew", false]] / rest
	var x_bread: float = rates[[&"bread", false]] / rest
	check("Eintopf: +25 % (+-3)", absf(x_stew - 1.25) <= 0.03 and absf(rates[[&"stew", true]] / walk - 1.25) <= 0.03, "Stand x%.3f, Gehen x%.3f" % [x_stew, rates[[&"stew", true]] / walk])
	check("Brot: +50 % (+-3)", absf(x_bread - 1.5) <= 0.03 and absf(rates[[&"bread", true]] / walk - 1.5) <= 0.03, "Stand x%.3f, Gehen x%.3f" % [x_bread, rates[[&"bread", true]] / walk])

	# ---- Sprung
	await stand(lane, 0.0)
	await wait_s(0.5)
	st.value = 100.0
	var y0: float = p.position.y
	key(KEY_SPACE, true)
	await wait_s(0.1)
	key(KEY_SPACE, false)
	var up: float = p.position.y - y0
	await wait_s(0.2)
	check("Ein Sprung kostet 5", up > 0.2 and absf(100.0 - st.value - 5.0) < 0.01, "%.2f (Hoehe nach 0,1 s %.2f m)" % [100.0 - st.value, up])

	# ---- Wasser
	var sea := deep_water()
	if sea == Vector3.ZERO or sea == Vector3.INF:
		check("Tiefes Wasser gefunden", false)
	else:
		await stand(sea, 0.0)
		st.value = 80.0
		key(KEY_W, true)
		key(KEY_SHIFT, true)
		await wait_s(0.5)
		var swim := -await rate_over(4.0)
		check("Schwimm-Sprint kostet 2/s", p.swimming and absf(swim - 2.0) <= 0.2, "%.2f/s, schwimmt %s" % [swim, str(p.swimming)])
		var swim_px: int = (await bar_pixels())[0]
		key(KEY_SHIFT, false)   # ruhig weiterschwimmen
		await wait_s(2.6)
		var calm_px: int = (await bar_pixels())[0]
		check("Balken beim Schwimm-Sprint da, beim ruhigen Schwimmen weg", swim_px > 40 and calm_px == 0 and p.swimming and st.value < 100.0, "%d -> %d Punkte bei Wert %.1f" % [swim_px, calm_px, st.value])
		release_all()
		st.value = 20.0
		await wait_s(1.8)
		var wet := await rate_over(3.0)
		check("Erholung im Wasser 4/s", p.in_water and absf(wet - 4.0) <= 0.3, "%.2f/s" % wet)

	# ---- Klettern: Leiter
	await stand(lane, 0.0)
	var base := Vector3(lane.x, w.terrain.height_at(lane.x, lane.z - 2.0), lane.z - 2.0)
	var pieces: Array[Dictionary] = [{"uid": 1, "id": &"ladder", "pos": base, "rot": 0, "supported": true}]
	w.builder.restore(pieces, 2)
	await stand(base + Vector3(0, 0, 0.7), 0.0)
	st.value = 100.0
	key(KEY_W, true)
	var n := 0
	while p.on_ladder < 0 and n < 120:
		await physics_frame
		n += 1
	await wait_s(0.2)
	var lad := -await rate_over(1.2)
	var on: bool = p.on_ladder >= 0
	check("Leiter hinauf kostet 4/s", on and absf(lad - 4.0) <= 0.3, "%.2f/s, an der Leiter %s" % [lad, str(on)])
	key(KEY_W, false)
	var hang := await rate_over(0.5)
	check("Still an der Leiter kostet nichts", p.on_ladder >= 0 and hang >= 0.0, "%+.2f/s" % hang)
	var ladder_px: int = (await bar_pixels())[0]
	check("Balken beim Klettern da (leuchtet nach)", ladder_px > 40, "%d Punkte" % ladder_px)
	var none: Array[Dictionary] = []
	w.builder.restore(none, 2)
	p.on_ladder = -1

	# ---- Klettern: Steilhang mit Steigeisen
	var slope := steep_slope()
	if slope.is_empty():
		check("Steilhang gefunden", false)
	else:
		w.hand.owned[&"climbing"] = true
		await stand(slope[0], slope[1])
		st.value = 100.0
		key(KEY_W, true)
		await wait_s(0.2)
		var up0: float = p.position.y
		var hill := -await rate_over(1.0)
		check("Steilhang klettern kostet 4/s", p.climbing and p.position.y > up0 + 0.3 and absf(hill - 4.0) <= 0.5, "%.2f/s, %.2f m hoeher" % [hill, p.position.y - up0])
		release_all()

	# ---- HUD im Bild
	DirAccess.make_dir_recursive_absolute("res://docs/bilder/t400")
	for res in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(640, 480)]:
		root.size = res
		await stand(lane, 0.0)
		st.value = 100.0
		await wait_s(2.5)
		var full := await bar_pixels()
		key(KEY_W, true)
		key(KEY_SHIFT, true)
		await wait_s(2.0)
		var run := await bar_pixels()
		var hearts: Rect2 = root.get_final_transform() * (w.ui.get_node("Hearts") as Control).get_global_rect()
		var box: Rect2i = run[1]
		# T409: Die Leiste sitzt jetzt in der Luecke zwischen Thermometer und Herzen, nicht mehr darunter.
		var under: bool = box.end.x <= hearts.position.x + 1.0 and box.position.y >= hearts.position.y - 12.0 and box.end.y <= hearts.end.y + 1.0
		var inside := Rect2i(Vector2i.ZERO, res).encloses(box)
		check("HUD %dx%d: voll 0, beim Sprinten > 40 Punkte, links neben den Herzen (T409), im Fenster" % [res.x, res.y], full[0] == 0 and run[0] > 40 and under and inside, "voll %d, Sprint %d, Balken %s, Herzen bis y %.0f" % [full[0], run[0], str(box), hearts.end.y])
		# T402: Beschriftung "Ausdauer" links neben dem Balken - im Bild gemessen, nicht am Knoten.
		var bar_node: Control = w.ui.get_node("Stamina")
		var bar_ctrl: Rect2i = Rect2i((root.get_final_transform() * bar_node.get_global_rect()))
		var cap: Label = w.ui.get_node("StaminaLabel")
		var cap_rect: Rect2i = Rect2i((root.get_final_transform() * cap.get_global_rect()).grow(2.0)).intersection(Rect2i(Vector2i.ZERO, res))
		var cap_px := 0
		var cap_top := 100000
		var cap_bot := -1
		var with_img := await shot()
		var cap_text := cap.text
		cap.text = ""          # Beschriftung leeren statt ausblenden: _process setzt visible jeden Frame neu
		var without := await shot()
		cap.text = cap_text
		for y in range(cap_rect.position.y, cap_rect.end.y):
			for x in range(cap_rect.position.x, cap_rect.end.x):
				var a := with_img.get_pixel(x, y)
				var b := without.get_pixel(x, y)
				if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.15:
					cap_px += 1
					cap_top = mini(cap_top, y)
					cap_bot = maxi(cap_bot, y)
		check("HUD %dx%d: Beschriftung 'Ausdauer' sichtbar (>= 60 Pixel) und ueber dem Balken (gleiche Spalte)" % [res.x, res.y], cap_px >= 60 and cap_rect.position.x >= bar_ctrl.position.x - 2 and cap_rect.end.x <= bar_ctrl.end.x + 2 and cap_rect.end.y <= bar_ctrl.position.y + 1 and Rect2i(Vector2i.ZERO, res).encloses(cap_rect), "%d Pixel, Beschriftung %s, Balken ab x %d" % [cap_px, str(cap_rect), box.position.x])
		# T413: Thermometer sichtbar halten (gefuehlt kalt, Neumessung gesperrt) und sein Feld im Bild messen (mit gegen ohne Knoten)
		var fr: Frost = w.frost
		fr._wait = 1e9
		fr.felt = -3.0
		fr.shown = true
		await frames(4)
		var fnode: Control = w.ui.get_node("Frost")
		var f_with := await shot()
		fnode.visible = false
		var f_without := await shot()
		fnode.visible = true
		var f_rect: Rect2i = Rect2i((root.get_final_transform() * fnode.get_global_rect()).grow(6.0)).intersection(Rect2i(Vector2i.ZERO, res))
		var f_top := 100000
		for y in range(f_rect.position.y, f_rect.end.y):
			for x in range(f_rect.position.x, f_rect.end.x):
				var fa := f_with.get_pixel(x, y)
				var fb := f_without.get_pixel(x, y)
				if absf(fa.r - fb.r) + absf(fa.g - fb.g) + absf(fa.b - fb.b) > 0.15:
					f_top = mini(f_top, y)
		var sc: float = root.get_final_transform().x.x   # Fensterpixel je Zeichenflaechen-Pixel (Dehnung canvas_items)
		var tol := 1.0 + 0.5 / sc                          # 1 px Toleranz plus eine halbe Bildpunkt-Quantisierung (bei verkleinertem Fenster)
		var bar_h := float(box.size.y) / sc
		var bar_t := float(box.position.y) / sc
		var bar_b := float(box.end.y) / sc
		check("HUD %dx%d (T413): Leiste im Bild 11 px hoch, Oberkante 32, Unterkante 43 (Zeichenflaeche, Toleranz 1 px)" % [res.x, res.y], absf(bar_h - 11.0) <= tol and absf(bar_t - 32.0) <= tol and absf(bar_b - 43.0) <= tol, "Hoehe %.1f, oben %.1f, unten %.1f (Fenster %s, Faktor %.2f)" % [bar_h, bar_t, bar_b, str(box), sc])
		var cap_t := float(cap_top) / sc
		var f_t := float(f_top) / sc
		check("HUD %dx%d (T413): Oberkante der Schrift 'Ausdauer' buendig mit dem Thermometerfeld (+-1 px)" % [res.x, res.y], f_top < 100000 and cap_top < 100000 and absf(cap_t - f_t) <= tol, "Schrift %.1f, Thermometer %.1f" % [cap_t, f_t])
		check("HUD %dx%d (T413): Schrift-Unterkante mindestens 2 px ueber der Leisten-Oberkante" % [res.x, res.y], (bar_t - float(cap_bot + 1) / sc) >= 2.0 - 1.0 / sc, "Abstand %.1f px (Schrift bis %.1f, Leiste ab %.1f)" % [bar_t - float(cap_bot + 1) / sc, float(cap_bot + 1) / sc, bar_t])
		# T409: im Koop darf die Leiste nichts anderes ueberdecken (Temperatur, Herzen, Ressourcenleiste).
		var others := {"Frost": w.ui.get_node_or_null("Frost"), "Hearts": w.ui.get_node("Hearts"), "Ressourcen": w.ui.get_node_or_null("Resources")}
		var hits := []
		for nm in others:
			var nd: Control = others[nm]
			if nd == null or not nd.visible:
				continue
			var rr: Rect2i = Rect2i((root.get_final_transform() * nd.get_global_rect()).grow(-1.0))
			if rr.intersects(box) or rr.intersects(cap_rect):
				hits.append(nm)
		check("HUD %dx%d: Leiste und Beschriftung ueberdecken weder Temperatur, Herzen noch Ressourcen" % [res.x, res.y], hits.is_empty(), "Ueberdeckung: %s" % str(hits))
		root.disable_3d = false
		(await shot()).save_png("res://docs/bilder/t400/t400_%d.png" % res.x)
		root.disable_3d = true
	root.size = Vector2i(1280, 720)
	await stand(lane, 0.0)
	st.value = 100.0
	key(KEY_W, true)
	key(KEY_SHIFT, true)
	await wait_s(1.0)
	release_all()
	await wait_s(1.0)
	var glow := await bar_pixels()
	await wait_s(1.6)
	var gone := await bar_pixels()
	check("Nachleuchten 2 s: nach 1 s noch da, nach 2,6 s weg", glow[0] > 40 and gone[0] == 0 and st.value < 100.0, "%d -> %d Punkte bei Wert %.1f" % [glow[0], gone[0], st.value])

	# ---- Aufwand je Bild
	var probe = load("res://scripts/stamina.gd").new()
	var u0 := Time.get_ticks_usec()
	for i in 100000:
		probe.gate(true, true)
		probe.advance(1.0 / 60.0, 12.0 if probe.value > 50.0 else 0.0, false, true, false)
		probe.visible()
	var us := (Time.get_ticks_usec() - u0) / 100000.0
	check("Aufwand je Schritt unter 20 us (0,12 % von 16,7 ms)", us < 20.0, "%.2f us" % us)

	# ---- Spielstand
	st.value = 30.0
	var saved: Dictionary = JSON.parse_string(JSON.stringify(w.save_dict()))
	var text := JSON.stringify(saved).to_lower()
	physics_frame.disconnect(_on_tick)
	p = null
	st = null
	w.free()
	w = await new_world(saved)
	await frames(5)
	var back = w.player.get("stamina")
	check("Ausdauer steht nicht im Spielstand; nach dem Laden voll", not text.contains("stamina") and not text.contains("ausdauer") and back != null and back.value == 100.0, "Wert nach Laden %.1f" % (back.value if back != null else -1.0))
	finish()
