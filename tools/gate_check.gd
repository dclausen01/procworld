extends SceneTree

## T458: Gatter im Zaun. Welt "klein", Seed 1337, mit Fenster. Echte Eingaben: B + Linksklick (bauen), E (schalten), W (laufen).
## Laeuft am alten Stand rot (Rezept fehlt).

var fails := 0
var w: Node
var b: Node
var p: Node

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

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff_px(a: Image, c: Image, roi := Rect2i(0, 0, 100000, 100000)) -> int:
	var n := 0
	var r := roi.intersection(Rect2i(0, 0, a.get_width(), a.get_height()))
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

func tp(x: float, z: float) -> void:
	p.position = Vector3(x, w.terrain.height_at(x, z) + 0.15, z)
	p.velocity = Vector3.ZERO
	p.reset_fall()

func face(target: Vector3, from_dist := 0.0) -> void:
	var eye: Vector3 = p.position + Vector3(0, p.eye_height, 0)
	var d: Vector3 = (target - eye).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

## Ebenen Bauplatz suchen: 32 x 18 m (vier Gehege + Werkbank), Hoehenunterschied <= 0,6 m, mindestens 5 m ueber dem Wasser.
func flat_site() -> Vector2:
	var c0 := Vector2(p.position.x, p.position.z)
	for r in range(10, 700, 6):
		for k in 24:
			var c := c0 + Vector2.from_angle(TAU * k / 24.0) * float(r)
			var ok := true
			var lo := 1e9
			var hi := -1e9
			for dx in range(-16, 17, 4):
				for dz in range(-6, 13, 4):
					var hh: float = w.terrain.height_at(c.x + dx, c.y + dz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
					if w.terrain.above_water_at(c.x + dx, c.y + dz) < 2.0:
						ok = false
			if ok and hi - lo <= 2.5:
				return c
	return Vector2.INF

func region_closed(cx: float, cz: float) -> bool:
	return bool(Pens.region(b, cx, cz)["closed"])


func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = root.get_visible_rect().size * 0.5
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

## Echte Physik: W `sec` s gedrueckt, Blick nach -z (yaw 0) bzw. +z (yaw PI).
func walk(yaw: float, sec: float) -> void:
	p.yaw = yaw
	p.rotation.y = yaw
	key(KEY_W, true)
	for i in int(sec * 60.0):
		await physics_frame
	key(KEY_W, false)
	for i in 20:
		await physics_frame

func inv(m: StringName) -> int:
	return w.inventory.count(m)

## Zahmes Tier geradeaus nach +z schieben (dieselbe Bewegungsregel wie im Spiel, Livestock._walk); Ergebnis: erreichtes z.
func animal_south(from: Vector2, sec: float) -> float:
	var a := {"pos": Vector3(from.x, w.terrain.height_at(from.x, from.y), from.y), "mode": &"tame", "yaw": 0.0, "phase": 0.0}
	for i in int(sec * 10.0):
		w.livestock._walk(a, Vector2(0, 1), 1.2, 0.1)
	return (a["pos"] as Vector3).z

func fence_at(x: float, z: float, rot: int) -> int:
	return b.place(&"fence", Vector3(x, w.terrain.height_at(x, z), z), rot)

## Gehege 6 x 6 m; die Mitte der Suedseite (+z) bleibt frei (`gap`) oder bekommt ein Zaunstueck (Rueckgabe: dessen uid).
func pen(cx: float, cz: float, gap: bool) -> int:
	for dx in [-2.0, 0.0, 2.0]:
		fence_at(cx + dx, cz - 3.0, 0)
		if dx != 0.0:
			fence_at(cx + dx, cz + 3.0, 0)
	for dz in [-2.0, 0.0, 2.0]:
		fence_at(cx + 3.0, cz + dz, 1)
		fence_at(cx - 3.0, cz + dz, 1)
	return -1 if gap else fence_at(cx, cz + 3.0, 0)

## Im Baumodus das Gatter waehlen, auf den Boden an (x, z) sehen, linksklicken.
func build_gate(x: float, z: float) -> void:
	tp(x, z - 2.2)
	for i in 30:
		await physics_frame
	face(Vector3(x, w.terrain.height_at(x, z) + 0.05, z))
	key(KEY_B, true)
	key(KEY_B, false)
	await frames(3)
	b.select(&"gate")
	await frames(3)
	await click()
	key(KEY_B, true)
	key(KEY_B, false)
	await frames(5)

func gates() -> Array:
	return b.pieces.filter(func(q): return q["id"] == &"gate")

func press_e() -> void:
	key(KEY_E, true)
	key(KEY_E, false)
	for i in 40:
		await physics_frame
	b.advance_doors(1.0)
	await frames(3)

## Von innen (Norden) vor das Gatter stellen und es ansehen.
func before_gate(q: Dictionary, dist: float) -> void:
	tp(q["pos"].x, q["pos"].z - dist)
	for i in 40:
		await physics_frame
	face(q["pos"] + Vector3(0, 0.6, 0))
	await frames(5)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	b = w.builder
	p = w.player
	b.force_captured = true
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.wildlife.visible = false
	w.weather.force(&"clear", 1.0)
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	var r: Dictionary = Recipes.find(&"gate")
	check("Rezept Gatter: Holz 2 + Eisenbarren 1, Werkbank, frei wie der Zaun", r.get("cost", {}) == {&"wood": 2, &"barren": 1} and r.get("place") == &"free" and r.get("unlock", {}).get("art") == &"werkbank", str(r.get("cost")))
	if r.is_empty():
		print("INFO fails ", fails)
		quit(1)
		return
	var site := flat_site()
	check("ebener Bauplatz gefunden", site != Vector2.INF, str(site))
	if site == Vector2.INF:
		quit(1)
		return
	w.inventory.items = {&"wood": 100, &"stone": 40, &"fiber": 20}
	tp(site.x, site.y + 9.0)
	await frames(3)
	b.place(&"workbench", Vector3(site.x, w.terrain.height_at(site.x, site.y + 9.0), site.y + 9.0), 0)
	await frames(10)
	# Erntbares (Baeume, Faser) am Bauplatz fuer das Zielen ausschalten: sonst gehoert E dem Baum, der zwischen Spieler und Gatter steht
	for i in w.gathering.positions.size():
		if Vector2(w.gathering.positions[i].x - site.x, w.gathering.positions[i].z - site.y).length() < 30.0:
			w.gathering.regrow_at[i] = w.gathering.clock + 1e9
	var cx := snappedf(site.x - 4.0, 0.5)
	var cz := snappedf(site.y + 2.0, 0.5)
	pen(cx, cz, true)
	check("Gehege mit Luecke ist offen", not region_closed(cx, cz), "")
	var gz := cz + 3.0
	# ---------------- bauen
	await build_gate(cx, gz)
	check("ohne Eisenbarren wird nichts gebaut", gates().is_empty(), b.message)
	w.inventory.add(&"barren", 3)
	tp(cx, gz - 2.2)
	for i in 30:
		await physics_frame
	face(Vector3(cx, w.terrain.height_at(cx, gz) + 0.6, gz))
	w._hud_layer.visible = false
	w.hand.set_view_hidden(true) if w.hand.has_method("set_view_hidden") else null
	await frames(5)
	var img_gap := await shot()
	var wood0 := inv(&"wood")
	await build_gate(cx, gz)
	check("Linksklick in die Luecke setzt das Gatter (Holz -2, Barren -1)", gates().size() == 1 and inv(&"wood") == wood0 - 2 and inv(&"barren") == 2, "%d Gatter, Holz %d -> %d, Barren %d; %s" % [gates().size(), wood0, inv(&"wood"), inv(&"barren"), b.message])
	if gates().is_empty():
		print("INFO fails ", fails)
		quit(1)
		return
	var g: Dictionary = gates()[0]
	await before_gate(g, 2.2)
	var img_closed := await shot()
	img_closed.save_png("res://renders/t458_zu.png")
	var px := diff_px(img_gap, img_closed)
	check("geschlossenes Gatter ist im Bild (>= 3000 Pixel gegen die Luecke)", px >= 3000, "%d Pixel" % px)
	check("Gehege mit geschlossenem Gatter ist zu", region_closed(cx, cz), "")
	await walk(PI, 2.5)
	check("geschlossen: Spieler kommt nicht hindurch (2,5 s W)", p.position.z < gz - 0.2, "z %.2f, Gatter %.2f" % [p.position.z, gz])
	var az := animal_south(Vector2(cx, cz), 6.0)
	check("geschlossen: zahmes Tier bleibt drin", az < gz - 0.2, "z %.2f" % az)
	# ---------------- oeffnen
	await before_gate(g, 2.0)
	var offers: Array = w._aim_offers().map(func(o): return o["text"])
	check("Angebot heisst 'Gatter'", offers.has("Gatter") and not offers.has("Tuer"), str(offers))
	var shut := await shot()
	await press_e()
	var open_img := await shot()
	open_img.save_png("res://renders/t458_offen.png")
	check("E oeffnet das Gatter, Fluegel sichtbar geschwenkt (>= 200 Pixel Unterschied)", bool(g.get("open", false)) and absf(b.door_angle(g["uid"])) > 1.4 and diff_px(shut, open_img) >= 200, "offen %s, %.2f rad, %d Pixel" % [str(g.get("open")), b.door_angle(g["uid"]), diff_px(shut, open_img)])
	check("offen: Gehege ist offen", not region_closed(cx, cz), "")
	var az2 := animal_south(Vector2(cx, cz), 6.0)
	check("offen: zahmes Tier kann hinaus", az2 > gz + 0.5, "z %.2f" % az2)
	tp(cx, gz - 2.0)
	for i in 30:
		await physics_frame
	await walk(PI, 1.6)
	check("offen: Spieler laeuft hindurch", p.position.z > gz + 0.5, "z %.2f, Gatter %.2f" % [p.position.z, gz])
	# ---------------- Klemmen (Grenzfall): im Durchgang stehend nicht zumachen
	tp(cx, gz)
	for i in 30:
		await physics_frame
	p.pitch = -1.2
	p.camera.rotation.x = p.pitch
	await frames(3)
	var said := [""]
	var cb := func(t): said[0] = t
	b.notice.connect(cb)
	await press_e()
	check("im Durchgang stehend: Gatter klemmt und bleibt offen", bool(g.get("open", false)) and said[0].begins_with("Gatter klemmt"), "'%s'" % said[0])
	# ---------------- wieder zu, von aussen
	tp(cx, gz + 2.0)
	for i in 40:
		await physics_frame
	p.yaw = 0.0
	face(g["pos"] + Vector3(0, 0.6, 0))
	await frames(5)
	await press_e()
	check("E von aussen: wieder zu und dicht", not bool(g.get("open", true)) and region_closed(cx, cz), "")
	await walk(0.0, 2.5)
	check("wieder zu: Spieler kommt nicht hinein", p.position.z > gz + 0.2, "z %.2f" % p.position.z)
	# ---------------- Speichern/Neuladen und alter Spielstand
	await before_gate(g, 2.0)
	await press_e()
	var d: Dictionary = w.save_dict()
	var saved: Array[Dictionary] = []
	for e in b.heal(Savegame.pieces_of(JSON.parse_string(JSON.stringify(d))["builder"]["pieces"]), b.seg):
		saved.append(e)
	var next: int = b._next_uid
	b.restore(saved, next, b.seg)
	await frames(5)
	check("Spielstand: offenes Gatter bleibt offen, Gehege offen", gates().size() == 1 and bool(gates()[0].get("open", false)) and not region_closed(cx, cz), "%d Gatter" % gates().size())
	var old: Array[Dictionary] = []
	for e in saved:
		var c: Dictionary = e.duplicate()
		c.erase("open")
		old.append(c)
	b.restore(old, next, b.seg)
	await frames(5)
	check("Spielstand ohne Feld open laedt geschlossen", gates().size() == 1 and not bool(gates()[0].get("open", false)) and region_closed(cx, cz), "")
	g = gates()[0]
	# ---------------- Koop mit Attrappe: zweiter Client bekommt dieselben Meldungen wie vom Hub
	var other := Builder.new()
	other.terrain = w.terrain
	other.inventory = Inventory.new()
	other.seg = b.seg
	root.add_child(other)
	other.apply_net_place({"uid": g["uid"], "id": &"gate", "pos": g["pos"], "rot": g["rot"], "open": false}, false)
	var sent := []
	b.net_active = true
	b.net_set_open = func(uid, open): sent.append([uid, open])
	await before_gate(g, 2.0)
	await press_e()
	b.net_active = false
	for s in sent:
		b.apply_net_set(s[0], {"open": s[1]})
		other.apply_net_set(s[0], {"open": s[1]})
	check("Koop: E meldet an den Hub, zweiter Client sieht offen", sent == [[g["uid"], true]] and bool(other.piece_by_uid(g["uid"]).get("open", false)), str(sent))
	other.apply_net_set(g["uid"], {"open": false})
	check("Koop: zweiter Client sieht wieder zu (Kollision wie beim ersten)", not bool(other.piece_by_uid(g["uid"]).get("open", true)) and other.boxes_of(other.piece_by_uid(g["uid"])).size() == 3, "")
	other.queue_free()
	# ---------------- auf ein Zaunstueck gezielt ersetzt
	var cx2 := cx + 9.0
	var mid_fence := pen(cx2, cz, false)
	check("zweites Gehege rundum Zaun", mid_fence > 0 and region_closed(cx2, cz), "")
	w.inventory.items[&"wood"] = 10   # unter der Traglast: sonst verfaellt die Erstattung (bestehendes Verhalten jedes Ersetzens)
	var wood1 := inv(&"wood")
	var n_fence: int = b.pieces.filter(func(q): return q["id"] == &"fence").size()
	await build_gate(cx2, cz + 3.0)
	var n_fence2: int = b.pieces.filter(func(q): return q["id"] == &"fence").size()
	check("auf das Zaunstueck geklickt: es wird durch das Gatter ersetzt (Zaun -1, Holz 1 zurueck - 2 Kosten)", gates().size() == 2 and n_fence2 == n_fence - 1 and inv(&"wood") == wood1 - 1 and region_closed(cx2, cz), "Gatter %d, Zaun %d -> %d, Holz %d -> %d; %s" % [gates().size(), n_fence, n_fence2, wood1, inv(&"wood"), b.message])
	print("INFO fails ", fails)
	print("GATTER %s" % ("OK" if fails == 0 else "ROT"))
	quit(1 if fails > 0 else 0)
