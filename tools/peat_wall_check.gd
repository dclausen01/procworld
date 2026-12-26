extends SceneTree

## T554: Torfsoden-Wand. allein: Freischaltung (Tab-Fenster, Mausklick), Bauen mit Linksklick, 3 Torf hin und zurueck, Spielstand, und die Daemmung:
## Zeit bis zum ersten Frostschaden auf einer Nordinsel im Winter, gleiche Stelle, unter Dach mit Holz- gegen Torfwand (dazu 2, 3 Waende, 3,5 m weg, ohne Dach).
## hub1/hub2: im Hub gebaut, in einer neuen Sitzung noch da, Abbau gibt 3 Torf zurueck. bild: Torf- neben Holzwand (Farbe, Fugen), Bildzeit.

var fails := 0
var w: Node
var p: Node
var mode := "allein"
const ID := &"peatwall"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func click(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	await frames(2)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func peat() -> int:
	return w.inventory.count(&"peat")

## Rezeptkarte im Tab-Fenster anklicken; Meldung zurueck.
func pick(id: StringName) -> String:
	w.ui._flash = ""
	await tap(KEY_TAB)
	await frames(4)
	var b: Button = w.ui._row_buttons.get(id)
	if b != null:
		var sc: Node = b.get_parent()
		while sc != null and not sc is ScrollContainer:
			sc = sc.get_parent()
		if sc != null:
			(sc as ScrollContainer).ensure_control_visible(b)
			await frames(3)
			b = w.ui._row_buttons.get(id)
		await click(root.get_final_transform() * b.get_global_rect().get_center())
	var t: String = w.ui._flash if b != null else "keine Karte"
	if w.ui.panel_open:
		await tap(KEY_TAB)
	return t

## Mit Linksklick rundum bauen, bis eine Wand steht. uid oder -1.
func build_by_click() -> int:
	w.builder.force_captured = true   # kopflos gibt es keinen Mausfang
	var n: int = w.builder.pieces.size()
	for k in 24:
		p.yaw = TAU * k / 24.0
		p.rotation.y = p.yaw
		p.pitch = -0.5
		p.camera.rotation.x = -0.5
		await frames(4)
		await click(root.get_visible_rect().size * 0.5)
		for i in 60:   # am Hub kommt die Bestaetigung erst nach dem Umlauf
			if w.builder.pieces.size() > n or not w.builder.net_active:
				break
			await process_frame
		if w.builder.pieces.size() > n:
			return int(w.builder.pieces.back()["uid"])
	return -1

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	for m in ["hub1", "hub2", "bild"]:
		if args.has("--" + m):
			mode = m
	if Recipes.find(ID).is_empty():
		check("Baumodul peatwall vorhanden", false, "alter Stand: kein Modul")
		quit(1)
		return
	w = load("res://scenes/world.tscn").instantiate()
	if not mode.begins_with("hub"):
		w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w._autosave_t = -1e12
	match mode:
		"allein": await solo()
		"bild": await look()
		_: await hub()
	print("TORFWAND %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)

func solo() -> void:
	w.inventory.items = {&"wood": 40}
	w.inventory.seen = {}
	var t := await pick(ID)
	check("ohne Torf gesperrt", not w.builder.active and t.contains("Torf"), t)
	w.inventory.add(&"peat", 5)
	t = await pick(ID)
	check("nach dem ersten Torf waehlbar", w.builder.selected == ID and w.builder.active, t)
	var uid := await build_by_click()
	check("Linksklick baut, 3 Torf weg", uid > 0 and peat() == 2, "uid %d, Torf %d, %s" % [uid, peat(), w.builder.message])
	if uid <= 0:
		return
	var low: Dictionary = w.builder.piece_by_uid(uid).duplicate()
	var side := Basis(Vector3.UP, int(low["rot"]) * PI * 0.5) * Vector3(0, 0, 2.0)
	w.inventory.items = {&"peat": 2, &"wood": 40, &"fiber": 40, &"stone": 40}
	w.builder.pieces.append({"uid": 900, "id": &"workbench", "pos": p.position - side * 0.5, "rot": 0, "supported": true})   # nur Freischaltung der Decke
	var deck: int = w.builder.place(&"ceiling", (low["pos"] as Vector3) + side * 0.05 + Vector3(0, 3.0, 0), 0)
	check("traegt eine Decke wie die Holzwand", deck > 0, w.builder.message)
	var aim: Vector3 = (low["pos"] as Vector3) + Vector3(0, 3.25, 0)
	check("mit 2 Torf keine zweite, Grund genannt", w.builder.place(ID, aim, int(low["rot"])) < 0 and peat() == 2 and w.builder.message.begins_with("Fehlt: Torf 1"), w.builder.message)
	w.inventory.add(&"peat", 1)
	var top: int = w.builder.place(ID, aim, int(low["rot"]))
	check("naechstes Geschoss: Torfwand 3,25 m hoeher", top > 0 and peat() == 0 and absf(w.builder.piece_by_uid(top).get("pos", Vector3.ZERO).y - low["pos"].y - 3.25) < 0.01, w.builder.message)
	var d: Dictionary = JSON.parse_string(JSON.stringify(w.save_dict()))
	var n := 0
	for pc in Savegame.pieces_of(d["builder"]["pieces"]):
		n += int(str(pc["id"]) == "peatwall")
	check("Spielstand traegt beide Waende", n == 2, str(n))
	w.builder.remove(top)
	w.builder.remove(deck)
	w.builder.pieces = w.builder.pieces.filter(func(x): return int(x["uid"]) != 900)
	w.builder.remove(uid)
	check("Abbau gibt je 3 Torf zurueck", peat() == 6, str(peat()))
	w.inventory.items = {&"peat": 3, &"wood": 20, &"fiber": 20}
	uid = w.builder.place(ID, low["pos"], int(low["rot"]))
	var door: int = w.builder.place(&"door", low["pos"], int(low["rot"]))
	check("Tuer-Rahmen passt hinein, der Torf kommt zurueck", uid > 0 and door > 0 and w.builder.pieces.size() == 1 and peat() == 3, "%s, Torf %d" % [w.builder.message, peat()])
	await cold()

## Zeit (Spielzeit) bis zum ersten Viertel Schaden mit diesen Modulen.
func first_bite(list: Array) -> float:
	var typed: Array[Dictionary] = []
	for i in list.size():
		var e: Array = list[i]
		typed.append({"uid": 10 + i, "id": e[0], "pos": spot + (e[1] as Vector3), "rot": 0, "supported": true})
	w.builder.restore(typed, 100)
	p.position = spot + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	w.vitals.restore()
	w.satiety.left = 0.0
	w.frost._bite = 0.0
	w.frost._wait = 0.0
	w.frost.update()
	var full: int = w.vitals.quarters
	var t := 0.0
	Engine.time_scale = 10.0
	while t < 130.0 and w.vitals.quarters == full:
		await process_frame
		t += root.get_process_delta_time()
	Engine.time_scale = 1.0
	print("METRIC %s: %.1f s, gefuehlt %.1f, Stufe %d" % [str(list.map(func(e): return "%s %s" % [e[0], e[1]])), t, w.frost.felt, w.frost.stage])
	return t

var spot := Vector3.ZERO

func cold() -> void:
	for i in range(-2, 3):
		for j in range(-2, 3):
			if w.segments.cur == Vector2i.ZERO and w.segments.island_type(Vector2i(i, j)) == &"nord":
				w.segments.force_switch(Vector2i(i, j))
	await frames(20)
	w.segments.process_mode = Node.PROCESS_MODE_DISABLED
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.time_of_day.hour = 0.0
	w.weather.force(&"clear", 1.0)
	w.weather.forced_wind = 1.0
	w.weather.wind = 1.0
	w.weather.force_season(10.5)
	var sp: Vector2 = w.terrain.find_spawn()
	var best := INF
	for dx in range(-60, 61, 5):
		for dz in range(-60, 61, 5):
			var h: float = w.terrain.height_at(sp.x + dx, sp.y + dz)
			if h < w.terrain.water_level + 1.0:
				continue
			var d := 0.0
			for q: Vector2 in [Vector2(2, 0), Vector2(-2, 0), Vector2(0, 2), Vector2(0, -2)]:
				d = maxf(d, absf(w.terrain.height_at(sp.x + dx + q.x, sp.y + dz + q.y) - h))
			if d < best:
				best = d
				spot = Vector3(sp.x + dx, h, sp.y + dz)
	var roof := [&"floor", Vector3(0, 3.0, 0)]
	var a := Vector3(0, 0, 2.0)
	var b := Vector3(0, 0, -2.0)
	var wood := await first_bite([roof, [&"wall", a]])
	check("Dach + Holzwand: erster Schaden nach 40 s (+-2)", w.weather.island_type == &"nord" and w.frost.stage == 3 and absf(wood - 40.0) <= 2.0, "%.1f s" % wood)
	var one := await first_bite([roof, [ID, a]])
	check("Dach + 1 Torfwand: 1,8- bis 2,1-mal so lang", one / wood >= 1.8 and one / wood <= 2.1, "%.1f s = x%.2f" % [one, one / wood])
	var two := await first_bite([roof, [ID, a], [ID, b]])
	var three := await first_bite([roof, [ID, a], [ID, b], [ID, a + Vector3(0, 3, 0)]])
	check("2 und 3 Torfwaende bringen nichts dazu", absf(two - one) <= 2.0 and absf(three - one) <= 2.0, "%.1f / %.1f / %.1f s" % [one, two, three])
	var edge := await first_bite([roof, [ID, Vector3(0, 0, 2.9)]])
	var far := await first_bite([roof, [ID, Vector3(0, 0, 3.5)]])
	check("Grenze 3 m: 2,8 m daemmt, 3,4 m nicht", edge / wood >= 1.8 and absf(far - wood) <= 2.0, "%.1f / %.1f s" % [edge, far])
	var open := await first_bite([[ID, a], [ID, b]])
	check("ohne Dach wie bisher", absf(open - wood) <= 2.0, "%.1f s" % open)

func hub() -> void:
	var t0 := Time.get_ticks_msec()
	while (w.hub == null or not w.hub.online) and Time.get_ticks_msec() - t0 < 40000:
		await process_frame
	check("am Hub", w.hub != null and w.hub.online)
	await frames(20)
	if mode == "hub1":
		w.inventory.items = {&"peat": 3}
		w.inventory.known()
		await pick(ID)
		var uid := await build_by_click()
		await frames(60)
		check("Hub nimmt die Wand an, 3 Torf weg", uid >= 0 and w.builder.piece_by_uid(uid).get("id", &"") == ID and peat() == 0, "uid %d, Torf %d, %s" % [uid, peat(), w.builder.message])
	else:
		var walls: Array = w.builder.pieces.filter(func(x): return x["id"] == ID)
		check("neue Sitzung: die Wand steht noch", walls.size() == 1, "%d Module" % w.builder.pieces.size())
		if walls.size() == 1:
			var before := peat()
			w.builder.remove(int(walls[0]["uid"]))
			t0 = Time.get_ticks_msec()
			while w.builder.pieces.size() > 0 and Time.get_ticks_msec() - t0 < 8000:
				await process_frame
			await frames(10)
			check("Abbau am Hub: weg, 3 Torf zurueck", w.builder.pieces.is_empty() and peat() == before + 3, "%d Module, Torf %d -> %d" % [w.builder.pieces.size(), before, peat()])

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func frame_ms() -> float:
	RenderingServer.force_draw(false)
	RenderingServer.texture_2d_get(root.get_texture().get_rid())
	var t0 := Time.get_ticks_usec()
	RenderingServer.force_draw(false)
	RenderingServer.texture_2d_get(root.get_texture().get_rid())
	return (Time.get_ticks_usec() - t0) / 1000.0

## [mittlere Farbe, waagerechte Lagen (mittlerer Helligkeitssprung ueber 5 Zeilen, relativ), Anteil dunkler Fugen] eines Bildausschnitts.
static func stats(img: Image, r: Rect2i) -> Array:
	var sum := Color(0, 0, 0)
	var ls: Array[float] = []
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			sum += c
			ls.append((c.r + c.g + c.b) / 3.0)
	var n := float(ls.size())
	var mean := (sum.r + sum.g + sum.b) / 3.0 / n
	var step := 0.0
	var wide := r.size.x
	for i in ls.size() - 5 * wide:
		step += absf(ls[i] - ls[i + 5 * wide])
	var dark := 0
	for l in ls:
		dark += int(l < 0.75 * mean)
	return [Color(sum.r / n, sum.g / n, sum.b / n), step / (n - 5.0 * wide) / mean, dark / n]

## Netze und Materialien eines Bauteils ohne Farbe und Textur: gleich heisst gleicher Aufwand je Bildpunkt und gleich viele Zeichenaufrufe.
func build_of(uid: int) -> Array:
	var out := []
	for m: MeshInstance3D in w.builder._nodes[uid].find_children("*", "MeshInstance3D", true, false):
		var mat := m.get_active_material(0) as StandardMaterial3D
		out.append([m.mesh.get_surface_count(), m.get_aabb().size, mat.transparency, mat.shading_mode, mat.uv1_triplanar, mat.albedo_texture != null and mat.albedo_texture.get_size() == Vector2(PieceMaterial.SIZE, PieceMaterial.SIZE), mat.normal_enabled])
	return out

func walls(ids: Array) -> void:
	var typed: Array[Dictionary] = []
	for i in ids.size():
		typed.append({"uid": 10 + i, "id": ids[i], "pos": spot + Vector3((i % 2) * 4.0 - 2.0, 3.0 * (i / 2), 0), "rot": 0, "supported": true})
	w.builder.restore(typed, 100)

func look() -> void:
	w.weather.force(&"clear", 1.0)
	w._hud_layer.visible = false
	var sp: Vector2 = w.terrain.find_spawn()
	var best := INF
	for dx in range(-120, 121, 4):   # ebener Platz, Kamera 6 m davor ueber der Erde
		for dz in range(-120, 121, 4):
			var h: float = w.terrain.height_at(sp.x + dx, sp.y + dz)
			var d := 0.0
			for q in [Vector2(-4, 0), Vector2(-2, 0), Vector2(2, 0), Vector2(4, 0), Vector2(0, 3), Vector2(0, 6)]:
				d = maxf(d, absf(w.terrain.height_at(sp.x + dx + q.x, sp.y + dz + q.y) - h))
			if h > w.terrain.water_level + 1.0 and d < best:
				best = d
				spot = Vector3(sp.x + dx, h, sp.y + dz)
	print("METRIC Platz: %.2f m uneben" % best)
	w.vegetation.visible = false
	var cam := Camera3D.new()
	cam.fov = 60.0
	root.add_child(cam)
	cam.global_position = spot + Vector3(0, 1.6, 6.0)
	cam.look_at(spot + Vector3(0, 1.5, 0))
	cam.make_current()
	p.visible = false
	walls([&"wall", ID])
	await frames(10)
	var img := await shot()
	img.save_png("renders/t554_wand.png")
	var res := []
	for x in [-2.0, 2.0]:
		var a := root.get_final_transform() * cam.unproject_position(spot + Vector3(x - 1.4, 2.6, 0.125))
		var b := root.get_final_transform() * cam.unproject_position(spot + Vector3(x + 1.4, 0.8, 0.125))
		res.append(stats(img, Rect2i(Rect2(a, b - a))))
	print("METRIC Holz: Farbe %s, Lagen %.3f, dunkel %.1f %% | Torf: Farbe %s, Lagen %.3f, dunkel %.1f %%" % [res[0][0], res[0][1], res[0][2] * 100.0, res[1][0], res[1][1], res[1][2] * 100.0])
	var lw: float = res[0][0].get_luminance()
	var lt: float = res[1][0].get_luminance()
	check("Torf deutlich dunkler als Holz (hoechstens 70 %)", lt <= 0.7 * lw, "%.3f gegen %.3f" % [lt, lw])
	check("Soden sichtbar: waagerechte Lagen mindestens 3-mal so stark wie bei Brettern, 5 bis 45 % dunkle Fugen", res[1][1] >= 3.0 * res[0][1] and res[1][2] >= 0.05 and res[1][2] <= 0.45, "%.3f gegen %.3f, Fugen %.1f %%" % [res[1][1], res[0][1], res[1][2] * 100.0])
	var parts := [build_of(10), build_of(11)]
	check("Zeichenaufwand wie die Holzwand: gleiche Netze, gleiche Materialart", not (parts[0] as Array).is_empty() and parts[0] == parts[1], str(parts))
	check("beide Waende stehen (keine rot getoente)", w.builder.pieces.all(func(x): return x["supported"]))
	# Bildzeit: 8 Torf- gegen 8 Holzwaende an derselben Stelle, bildfuellend, im Wechsel eingeblendet; die Welt steht
	var typed: Array[Dictionary] = []
	for i in 16:
		typed.append({"uid": 10 + i, "id": ID if i < 8 else &"wall", "pos": spot + Vector3((i % 2) * 4.0 - 2.0, 0.0, -0.3 * (i % 8 / 2)), "rot": 0, "supported": true})
	w.builder.restore(typed, 100)
	await frames(4)
	w.process_mode = Node.PROCESS_MODE_DISABLED
	cam.global_position = spot + Vector3(0, 1.5, 3.2)
	var diff: Array[float] = []
	var base: Array[float] = []
	for k in 12:
		var t := {}
		for peatw: bool in ([true, false] if k % 2 == 0 else [false, true]):
			for i in 16:
				(w.builder._nodes[10 + i] as Node3D).visible = (i < 8) == peatw
			t[peatw] = minf(frame_ms(), frame_ms())
		base.append(t[false])
		diff.append(t[true] - t[false])
	base.sort()
	diff.sort()
	var pct := (diff[5] + diff[6]) * 0.5 / base[6] * 100.0
	print("METRIC Bildzeit 8 Torf- gegen 8 Holzwaende: %.0f ms, %+.2f %% (mittlere Haelfte %+.2f bis %+.2f)" % [base[6], pct, diff[3] / base[6] * 100.0, diff[8] / base[6] * 100.0])
