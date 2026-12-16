extends SceneTree
## T461: Die Wassermuehle ist im Baumenue, laesst sich nur am Fluss setzen (echte Fluesse aus T380, nichts nachgestellt), mahlt und dreht.
## Eingaben ueber den echten Weg: Tab, Klick auf die Zeile, B, linke Maustaste, E.
## Argument nach "--": logik (kopflos) | bild (xvfb).

var w: Node
var b: Builder
var p: PlayerController
var t: HeightField
var fails := 0

func check(name: String, ok: bool, val: String = "") -> void:
	print("CHECK %s %s %s" % [name, "OK" if ok else "FAIL", val])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func send(e: InputEvent) -> void:
	Input.parse_input_event(e)
	Input.flush_buffered_events()
	await process_frame

func key(code: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = code
		e.physical_keycode = code
		e.pressed = down
		await send(e)
	await frames(2)

func button(pos: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = pos
		e.global_position = pos
		await send(e)
	await frames(2)

## Spieler `back` m suedlich von `at` hinstellen und auf den Bodenpunkt sehen.
func look(at: Vector3, back := 4.0) -> void:
	p.position = Vector3(at.x, t.height_at(at.x, at.z + back), at.z + back)
	p.velocity = Vector3.ZERO
	p.yaw = 0.0
	p.rotation.y = 0.0
	p.reset_fall()
	await frames(2)
	var eye := p.camera.global_position
	p.camera.rotation.x = -atan2(eye.y - at.y, Vector2(eye.x - at.x, eye.z - at.z).length())
	await frames(2)

## Abstand zum Wasserrand laut Flussnetz (grosse Zahl: kein Fluss in Reichweite).
func edge(q: Vector3) -> float:
	return t.rivers.nearest(q.x, q.z).x - Rivers.WET_HALF

## Flacher, trockener Uferpunkt mit Wasserrand-Abstand zwischen `lo` und `hi`, an dem der Plan `want` sagt.
func bank(lo: float, hi: float, want: String, flat := INF) -> Vector3:
	for r: Dictionary in t.rivers.list:
		var pts: PackedVector2Array = r["points"]
		for m in range(2, pts.size() - 2, 2):
			var tang := (pts[m + 1] - pts[m - 1]).normalized()
			for side: float in [1.0, -1.0]:
				var off := 1.0
				while off < 8.0:
					var q2 := pts[m] + Vector2(-tang.y, tang.x) * side * off
					off += 0.25
					var q := Vector3(snappedf(q2.x, Builder.FREE_GRID), 0, snappedf(q2.y, Builder.FREE_GRID))
					q.y = t.height_at(q.x, q.z)
					var d := edge(q)
					var pond := t.standing_water_at(q.x, q.z)
					for k in 16:   # auch die Umgebung: Uferzellen eines Sees melden den See nicht immer
						var n := Vector2.from_angle(TAU * k / 16.0) * (3.0 if k % 2 == 0 else 6.0)
						pond = maxf(pond, t.standing_water_at(q.x + n.x, q.z + n.y))
					if pond > q.y - 0.5:
						continue   # trockenes Ufer, kein See und kein Meer
					if d < lo or d > hi or q.y < t.water_level + 0.5 or absf(t.height_at(q.x, q.z + 4.0) - q.y) > 1.2:
						continue
					var rough := 0.0
					for k in 8:
						var n := Vector2.from_angle(TAU * k / 8.0) * 3.0
						rough = maxf(rough, absf(t.height_at(q.x + n.x, q.z + n.y) - q.y))
					if rough > flat:
						continue
					var plan := b._plan(&"watermill", q, 0)
					if (want == "" and plan["ok"]) or (want != "" and str(plan["message"]).contains(want)):
						return q
	return Vector3.INF

func mills() -> Array:
	return b.pieces.filter(func(q): return q["id"] == &"watermill")

func setup() -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	current_scene = w
	if not await ToolGuard.await_world(self, w):
		return false
	b = w.builder
	p = w.player
	t = w.terrain
	p.set_physics_process(false)
	b.force_captured = true
	w.hand.force_captured = true
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.weather.force_wind(0.0)
	var list := []
	for i in 2 * 6:   # Wissensstufe 2, nicht mehr
		list.append("probe:%d" % i)
	w.knowledge.restore(list)
	w.inventory.items = {&"wood": 12, &"stone": 6}
	await frames(5)
	return true

## Baumenue oeffnen; liefert die Zeile der Wassermuehle (null: nicht da), sichtbar gescrollt.
func open_row() -> Control:
	await key(KEY_TAB)
	var row := w.find_child("Row_watermill", true, false) as Control
	if row == null:
		return null
	var at: Node = row.get_parent()
	while at != null and not (at is ScrollContainer):
		at = at.get_parent()
	if at != null:
		(at as ScrollContainer).ensure_control_visible(row)
	await frames(3)
	return row

func pick_row(row: Control) -> void:
	var pos: Vector2 = root.get_final_transform() * row.get_global_rect().get_center()
	var mv := InputEventMouseMotion.new()
	mv.position = pos
	mv.global_position = pos
	await send(mv)
	await button(pos)

func _initialize() -> void:
	var mode: String = OS.get_cmdline_user_args()[0]
	ToolGuard.watch(self, 390.0)
	await process_frame
	if not await setup():
		return
	var row := await open_row()
	check("Wassermuehle steht im Baumenue (Wissensstufe 2)", row != null and row.is_visible_in_tree())
	if row == null or t.rivers == null:
		print("METRIC fails=%d" % fails)
		quit(1)
		return
	if mode == "bild":
		await bild(row)
	else:
		await logik(row)
	print("METRIC fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func logik(row: Control) -> void:
	await pick_row(row)
	if w.ui.panel_open:
		await key(KEY_TAB)
	if not b.active:
		await key(KEY_B)
	check("Klick auf die Zeile waehlt die Wassermuehle, B baut", b.selected == &"watermill" and b.active, "%s, Bauen %s" % [b.selected, b.active])
	# --- weit weg vom Fluss
	var far := Vector3.INF
	var best := 0.0
	var half := t.config.resolution * t.cell * 0.5
	var x := -half + 40.0
	while x < half - 40.0:
		var z := -half + 40.0
		while z < half - 40.0:
			var y := t.height_at(x, z)
			if y > t.water_level + 1.0 and absf(t.height_at(x, z + 4.0) - y) < 0.5:
				var near := INF
				for r: Dictionary in t.rivers.list:
					for q: Vector2 in r["points"]:
						near = minf(near, q.distance_to(Vector2(x, z)))
				if near > best:
					best = near
					far = Vector3(x, y, z)
			z += 40.0
		x += 40.0
	var msg := [""]
	b.notice.connect(func(s: String): msg[0] = s)
	await look(far)
	await button(Vector2(640, 360))
	check("%.0f m vom Fluss: Klick setzt nichts, Ansage nennt den Fluss, Kosten bleiben" % best, best >= 300.0 and mills().is_empty() and str(b.message).contains("Fluss") and w.inventory.count(&"wood") == 12, "'%s' / '%s'" % [b.message, msg[0]])
	var outside := bank(4.4, 4.3 + 1.0, "Fluss")
	check("Knapp ausser Reichweite (Wasserrand 4,4 bis 5,3 m): abgelehnt", outside != Vector3.INF, "%.2f m" % (edge(outside) if outside != Vector3.INF else -1.0))
	var inside := b._plan(&"watermill", Vector3.ZERO, 0)   # Platzhalter fuer den Typ
	var wet: Vector2 = t.rivers.list[0]["points"][t.rivers.list[0]["points"].size() / 2]
	inside = b._plan(&"watermill", Vector3(wet.x, t.height_at(wet.x, wet.y), wet.y), 0)
	check("Mitten im Fluss: abgelehnt", not inside["ok"], str(inside["message"]))
	var river := t.rivers
	t.rivers = null
	var dry := Farm.site_problem(&"river", Vector3(wet.x + 2.5, 0, wet.y), t)
	t.rivers = river
	check("Welt ohne Fluesse (alter Stand): abgelehnt statt Fehler", dry.contains("Fluss"), dry)
	# --- am Fluss
	var at := bank(2.0, 3.8, "")
	check("Uferplatz gefunden (Wasserrand hoechstens 4 m)", at != Vector3.INF)
	if at == Vector3.INF:
		return
	await look(at)
	await button(Vector2(640, 360))
	var mine := mills()
	check("Am Fluss: Klick setzt die Muehle, Kosten Holz 12 + Stein 6", mine.size() == 1 and w.inventory.count(&"wood") == 0 and w.inventory.count(&"stone") == 0,
		"%d Muehlen, Wasserrand %.2f m, Holz %d, Stein %d, '%s'" % [mine.size(), edge(mine[0]["pos"]) if mine.size() == 1 else -1.0, w.inventory.count(&"wood"), w.inventory.count(&"stone"), b.message])
	if mine.size() != 1:
		return
	var uid := int(mine[0]["uid"])
	await key(KEY_B)
	# --- mahlen mit E
	w.inventory.items = {&"grain": 2}
	var q: Vector3 = mine[0]["pos"]
	await look(q + Vector3(0, 0.9, 0.8), 1.2)
	p.position.y = q.y + 0.15
	await frames(3)
	var said := [""]
	w.farm.notice.connect(func(s: String): said[0] = s)
	await key(KEY_E)
	check("E an der Muehle fuellt das Korn ein", w.inventory.count(&"grain") == 0 and int(b.piece_by_uid(uid).get("in", 0)) == 2 and said[0].contains("Korn 2 eingefuellt"), "'%s'" % said[0])
	var rotor: Node3D = b.call("rotor_of", uid)
	var last: Vector3 = rotor.basis * Vector3.UP
	var total := 0.0
	var sum := 0.0
	var first := -1.0
	while sum < 45.0 and int(b.piece_by_uid(uid).get("out", 0)) < 2:
		await process_frame
		sum += root.get_process_delta_time()
		var now: Vector3 = rotor.basis * Vector3.UP
		total += last.angle_to(now)
		last = now
		if first < 0.0 and int(b.piece_by_uid(uid).get("out", 0)) >= 1:
			first = sum
	check("Mehl entsteht wie bei der Windmuehle (1 je 20 s), auch bei Flaute", absf(first - 20.0) <= 2.0 and int(b.piece_by_uid(uid).get("out", 0)) == 2 and absf(sum - 40.0) <= 2.0, "erstes nach %.1f s, zweites nach %.1f s" % [first, sum])
	check("Rad dreht dabei mit 0,20 U/s (+-0,02)", absf(total / TAU / sum - 0.2) <= 0.02, "%.3f U/s" % (total / TAU / sum))
	await key(KEY_E)
	check("E holt 2 Mehl ins Gepaeck", w.inventory.count(&"flour") == 2, str(w.inventory.items))
	# --- Winter
	var day: int = w.time_of_day.day
	while Seasons.index(Seasons.season_day(w.time_of_day.total_hours())) != 3 and w.time_of_day.day < day + 24:
		w.time_of_day.day += 1
	w.inventory.items = {&"grain": 1}
	await key(KEY_E)
	for i in 300:
		await process_frame
	check("Winter: Ansage Frost, kein Mehl, Rad laeuft aus", said[0].contains("Frost") and int(b.piece_by_uid(uid).get("out", 0)) == 0 and float(rotor.get("speed")) < 0.2, "'%s', %.3f U/s" % [said[0], float(rotor.get("speed"))])

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func differ(a: Image, c: Image, box: Rect2i) -> int:
	var n := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var m := a.get_pixel(x, y)
			var q := c.get_pixel(x, y)
			if absf(m.r - q.r) + absf(m.g - q.g) + absf(m.b - q.b) > 0.15:
				n += 1
	return n

func bild(row: Control) -> void:
	var rect := Rect2i(root.get_final_transform() * row.get_global_rect()).intersection(Rect2i(0, 0, 1280, 720))
	var with := await shot()
	with.save_png("user://watermill_menu.png")
	row.modulate.a = 0.0
	var without := await shot()
	row.modulate.a = 1.0
	var px := differ(with, without, rect)
	check("Bild: die Zeile der Wassermuehle steht sichtbar in der Liste (>= 500 Pixel)", px >= 500, "%d Pixel, %s" % [px, rect.size])
	await pick_row(row)
	if w.ui.panel_open:
		await key(KEY_TAB)
	if not b.active:
		await key(KEY_B)
	var at := bank(2.0, 3.8, "", 0.9)   # flaches Ufer, damit kein Hang vor der Kamera steht
	if at == Vector3.INF:
		check("Bild: Uferplatz gefunden", false)
		return
	await look(at)
	await button(Vector2(640, 360))
	await key(KEY_B)
	var mine := mills()
	check("Bild: am Fluss gesetzt", mine.size() == 1, b.message)
	if mine.size() != 1:
		return
	w._hud_layer.visible = false
	w.hand.visible = false
	w.vegetation.visible = false
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.global_position = mine[0]["pos"] + Vector3(6.0, 4.0, 5.0)
	cam.look_at(mine[0]["pos"] + Vector3(0, 1.0, 0))
	cam.current = true
	with = await shot()
	with.save_png("user://watermill_fluss.png")
	var node := b._nodes[int(mine[0]["uid"])] as Node3D
	node.visible = false
	without = await shot()
	node.visible = true
	px = differ(with, without, Rect2i(320, 100, 640, 520))
	check("Bild: die Muehle ist am Ufer zu sehen (>= 3000 Pixel)", px >= 3000, "%d Pixel" % px)
	print("METRIC bilder: %s" % ProjectSettings.globalize_path("user://"))
