extends SceneTree

## T457: Ein Hieb trifft nur bei freier Sicht. Gebaut wird ueber Builder.place, geschlagen per Linksklick (Input) mit der Axt; die Kreatur steht still.
## Lage je Fall relativ zur Wandmitte (x laengs der Wand, +z vor der Wand, Hoehe ueber dem Wandfuss). Laeuft auch am alten Stand (Gegenprobe).

var fails := 0
var w: Node
var b: Builder
var cs: Creatures
var cr: Dictionary
var idx := -1
var hits := 0
var requests := 0
var pony_hits := 0
var pony_requests := 0
var wall := Vector3.ZERO   ## Wandfuss, Mitte

func check(name: String, ok: bool, value: Variant = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func wait(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(s * 1000.0):
		await process_frame

## Flachen Platz suchen, einebnen, Bodenplatte setzen; `wall` = Fuss der Nordwand.
func setup_world() -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.solo_path = "user://strike_sight_check.save"
	root.add_child(w)
	current_scene = w
	if not await ToolGuard.await_world(self, w):
		return false
	b = w.builder
	cs = w.creatures
	w.set_process(false)
	w.player.set_physics_process(false)
	w.player.set_process(false)
	w.time_of_day.hour = 12.0
	cs.set_process(false)
	w.ponies.set_process(false)
	var f: HeightField = w.terrain
	var base := Vector2(w.player.position.x, w.player.position.z)
	var best := base
	var span := 1e9
	for r in range(20, 260, 8):
		for k in 24:
			var p := base + Vector2.from_angle(TAU * k / 24.0) * float(r)
			var lo := 1e9
			var hi := -1e9
			for j in range(-2, 3):
				for i in range(-2, 3):
					var h := f.height_at(p.x + i * 4.0, p.y + j * 4.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if lo > f.water_level + 1.0 and hi - lo < span and w.ruins.sites.all(func(s): return Vector2(s["pos"].x - p.x, s["pos"].z - p.y).length() > 40.0):
				span = hi - lo
				best = Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
	flatten(best, snappedf(f.height_at(best.x, best.y), 0.25))
	var y := f.height_at(best.x, best.y)
	w.inventory.items = {&"wood": 900, &"stone": 900, &"fiber": 900}
	b.active = true
	b.funde[&"verwitterter_plan"] = true
	b.place(&"floor", Vector3(best.x, y, best.y), 0)
	wall = Vector3(best.x, b.pieces[0]["pos"].y + 0.25, best.y - 2.0)
	if b.place(&"workbench", Vector3(best.x + 5.0, y, best.y + 5.0), 0) <= 0:   # Fenster brauchen eine Werkbank in der Naehe
		print("METRIC Werkbank: ", b.message)
	w.player.position = Vector3(best.x, y, best.y)
	for i in cs.list.size():
		if Creatures.kind_of(cs.list[i]) == &"" and idx < 0:
			idx = i
		cs.list[i]["state"] = &"hidden"
	cr = cs.list[idx]
	cs.hit_landed.connect(func(_i, _k, _p): hits += 1)
	cs.strike_request.connect(func(_i, _d): requests += 1)
	w.ponies.hit_landed.connect(func(_i, _p): pony_hits += 1)
	w.ponies.strike_request.connect(func(_i): pony_requests += 1)
	w.hand.owned[&"axe"] = true
	w.hand.select(&"axe")
	w.hand.force_captured = true
	for p: Dictionary in w.ponies.list:
		p["pos"] = Vector3(best.x + 500.0, 0.0, best.y)
	return true

func flatten(at: Vector2, y: float) -> void:
	var f: HeightField = w.terrain
	var n := f.config.resolution
	for j in n:
		for i in n:
			var q := Vector2((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell)
			if absf(q.x - at.x) < 16.0 and absf(q.y - at.y) < 16.0:
				f.heights[j * n + i] = y

## Wandstueck an der Nordkante neu setzen: &"wall", &"window", &"door" (zu), &"door_open", &"" (nichts).
func build(kind: StringName) -> bool:
	for p in b.pieces.duplicate():
		if not (p["id"] in [&"floor", &"workbench"]):
			b.remove(p["uid"])
	b.active = true
	if kind == &"":
		return true
	var at := wall + Vector3(0, 0, 0)
	var base: StringName = &"stonewall" if kind == &"archwindow" else &"wall"
	var uid := b.place(base, at, 0)
	if kind in [&"window", &"archwindow"]:
		uid = b.place(kind, at + Vector3(0, 1.5, 0), 0)
	elif kind in [&"door", &"door_open"]:
		b.place(&"door", at + Vector3(0, 1.5, 0), 0)
		uid = b.place(&"doorleaf", at + Vector3(0, 1.5, 0), 0)
		if kind == &"door_open" and uid > 0:
			b.toggle_door(uid)
	if uid <= 0:
		print("METRIC Bau %s misslungen: %s" % [kind, b.message])
	return uid > 0

func put_camera(eye: Vector3, at: Vector3) -> void:
	b.active = false
	w.player.position = wall + Vector3(eye.x, 0.0, eye.z)
	var cam: Camera3D = w.player.camera
	cam.global_position = wall + eye
	cam.look_at(at)

## Kreatur an `c` (x, z relativ zur Wand) stellen; liefert ihre Treffmitte.
func put_creature(c: Vector2) -> Vector3:
	cr["pos"] = Vector3(wall.x + c.x, w.terrain.height_at(wall.x + c.x, wall.z + c.y), wall.z + c.y)
	cr["home"] = cr["pos"]   # sonst zieht die Revierleine sie beim Rueckstoss zum alten Lagerplatz
	cr["state"] = &"rest"
	cr["hp"] = float(cs.max_hp(cr))
	cr["cd"] = 99.0
	cr["flash"] = 0.0
	cr.erase("path")
	return (cr["pos"] as Vector3) + Vector3(0, 0.8, 0)

func click() -> void:
	await wait(0.5)   # voriger Hieb ist zu Ende
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await wait(0.8)

## Ein Schlag aus `eye` auf die Kreatur an `c`; `want` = soll treffen.
func strike(label: String, c: Vector2, eye: Vector3, want: bool) -> void:
	var mid := put_creature(c)
	put_camera(eye, mid)
	var hp: float = cr["hp"]
	var h0 := hits
	await click()
	var dist := (wall + eye).distance_to(mid)
	var got: bool = float(cr["hp"]) < hp
	check("%s: %s" % [label, "Treffer" if want else "kein Treffer (Leben gleich, kein Treffersignal)"], dist <= Creatures.REACH and got == want and (hits > h0) == want,
		"Abstand %.2f m, Leben %s -> %s, Signale %d" % [dist, hp, cr["hp"], hits - h0])

const INSIDE := Vector3(0, 1.4, 0.8)   ## Auge 0,8 m vor der Wand, Hoehe Scheibe
const BEHIND := Vector2(0, -1.5)       ## Kreatur 1,5 m hinter der Wand

func logik() -> void:
	if not await setup_world():
		return
	for kind: StringName in [&"window", &"archwindow", &"wall", &"door"]:
		check("Aufbau %s" % kind, build(kind), "")
		await strike("Kreatur hinter %s" % {&"window": "Fenster", &"archwindow": "Rundbogen-Fenster", &"wall": "Holzwand", &"door": "geschlossener Tuere"}[kind], BEHIND, INSIDE, false)
	build(&"window")
	await strike("Kreatur vor dem Fenster (Scheibe dahinter)", Vector2(0, 0.9), Vector3(0, 1.4, 2.7), true)
	build(&"door_open")
	await strike("Kreatur hinter offener Tuere", BEHIND, INSIDE, true)
	build(&"wall")
	await strike("Kreatur neben der Wand, freie Sicht", Vector2(3.6, -1.0), Vector3(3.6, 1.4, 1.0), true)
	await strike("Kreatur knapp hinter der Wandecke (Blick trifft noch die Wand)", Vector2(1.6, -1.2), Vector3(1.6, 1.4, 0.8), false)

	# Erde: die Kreatur steckt 2 m unter dem Gelaende
	build(&"")
	var mid := put_creature(Vector2(0, 2.0))
	cr["pos"] = (cr["pos"] as Vector3) - Vector3(0, 1.6, 0)
	put_camera(Vector3(0, 0.6, 3.2), (cr["pos"] as Vector3) + Vector3(0, 0.8, 0))
	var hp: float = cr["hp"]
	await click()
	check("Erde dazwischen: kein Treffer", float(cr["hp"]) == hp, "Leben %s -> %s" % [hp, cr["hp"]])

	# Platte im Hang: das Gelaende innerhalb der Platte ist ausgeschnitten und darf nicht verdecken
	var f: HeightField = w.terrain
	var ground := f.height_at(wall.x, wall.z + 2.0)
	flatten(Vector2(wall.x, wall.z + 2.0), ground + 1.0)
	mid = put_creature(Vector2(0, 2.0))
	cr["pos"] = Vector3(cr["pos"].x, wall.y, cr["pos"].z)
	put_camera(Vector3(0, 0.9, 3.6), (cr["pos"] as Vector3) + Vector3(0, 0.8, 0))
	hp = cr["hp"]
	await click()
	check("auf der in den Hang geschnittenen Platte: Treffer trotz Gelaende ueber der Platte", float(cr["hp"]) < hp, "Leben %s -> %s" % [hp, cr["hp"]])
	flatten(Vector2(wall.x, wall.z + 2.0), ground)

	# die naehere Kreatur ist verdeckt, eine weiter entfernte sichtbar: sie wird getroffen. Auge 0,3 m vor der Wand, Blick schraeg an ihr entlang.
	build(&"wall")
	var other: Dictionary = cs.list[(idx + 1) % cs.list.size()]
	mid = put_creature(Vector2(1.6, 0.35))   # vor der Wand, weiter weg
	other["pos"] = Vector3(wall.x - 0.1, w.terrain.height_at(wall.x - 0.1, wall.z - 0.7), wall.z - 0.7)   # hinter der Wand, naeher
	other["state"] = &"rest"
	other["hp"] = float(cs.max_hp(other))
	var eye := Vector3(-0.3, 1.0, 0.45)
	var near_d := (wall + eye).distance_to((other["pos"] as Vector3) + Vector3(0, 0.8, 0))
	var far_d := (wall + eye).distance_to(mid)
	put_camera(eye, mid.lerp((other["pos"] as Vector3) + Vector3(0, 0.8, 0), 0.45))
	hp = cr["hp"]
	var ohp: float = other["hp"]
	await click()
	check("sichtbare Kreatur vor der Wand wird getroffen, die naehere verdeckte nicht", near_d < far_d and float(cr["hp"]) < hp and float(other["hp"]) == ohp, "naeher %.2f m: %s -> %s, weiter %.2f m: %s -> %s" % [near_d, ohp, other["hp"], far_d, hp, cr["hp"]])
	other["state"] = &"hidden"

	# Pony: hinter der Wand bleibt die Zutraulichkeit, davor sinkt sie
	if not w.ponies.list.is_empty():
		cr["state"] = &"hidden"
		var pony: Dictionary = w.ponies.list[0]
		for side in [[BEHIND, INSIDE, false], [Vector2(0, 0.9), Vector3(0, 1.4, 2.7), true]]:
			var c: Vector2 = side[0]
			pony["pos"] = Vector3(wall.x + c.x, w.terrain.height_at(wall.x + c.x, wall.z + c.y), wall.z + c.y)
			pony["tame"] = false
			pony["trust"] = 1.0
			put_camera(side[1], (pony["pos"] as Vector3) + Vector3(0, Ponies.MID_H, 0))
			var before: float = pony["trust"]
			await click()
			check("Pony %s: %s" % ["vor der Wand" if side[2] else "hinter der Wand", "getroffen" if side[2] else "nicht getroffen"], (float(pony["trust"]) < before) == side[2], "Zutraulichkeit %.2f -> %.2f" % [before, pony["trust"]])
		# Koop-Attrappe fuer das Pony
		w.ponies.hub_mode = true
		pony["pos"] = Vector3(wall.x, w.terrain.height_at(wall.x, wall.z - 1.5), wall.z - 1.5)
		put_camera(INSIDE, (pony["pos"] as Vector3) + Vector3(0, Ponies.MID_H, 0))
		var pr0 := pony_requests
		await click()
		check("Koop: verdecktes Pony - kein strike_request", pony_requests == pr0, "%d" % (pony_requests - pr0))
		w.ponies.hub_mode = false
		pony["pos"] = Vector3(wall.x + 500.0, 0.0, wall.z)
	else:
		check("Pony vorhanden", false, "keins")

	# Koop-Attrappe: verdeckt geht nichts hinaus, frei genau eine Anfrage
	cs.hub_mode = true
	for case in [[&"window", 0], [&"door", 0], [&"door_open", 1]]:
		build(case[0])
		var m := put_creature(BEHIND)
		put_camera(INSIDE, m)
		var r0 := requests
		await click()
		check("Koop, %s: %d strike_request" % [case[0], case[1]], requests - r0 == case[1], "%d" % (requests - r0))
	cs.hub_mode = false

## Bild: ein Treffer laesst die Kreatur aufblitzen und zeigt die Lebensanzeige. Durch die Scheibe darf sich nichts aendern.
func bild() -> void:
	if not await setup_world():
		return
	w.vegetation.visible = false
	w.flowers.visible = false
	w._hud_layer.visible = false
	w.hand.visible = false
	for n in [w.wildlife, w.livestock]:
		if n != null:
			n.visible = false
	if w.water != null:
		w.water.visible = false
	var env: Environment = w.env
	env.background_mode = Environment.BG_COLOR   # ziehende Wolken wuerden zwischen den Aufnahmen als Aenderung zaehlen
	env.background_color = Color(0.5, 0.65, 0.85)
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	for river in w.find_children("Rivers*", "", true, false):   # fliessendes Wasser bewegt sich zwischen den Aufnahmen
		(river as Node3D).visible = false
	for case in [["durch das Fenster", BEHIND, INSIDE, false], ["vor dem Fenster", Vector2(0, 0.9), Vector3(0, 1.4, 2.7), true]]:
		build(&"window")
		var m := put_creature(case[1])
		put_camera(case[2], m)
		cs.list[idx] = cr
		cs._sync()
		cs._update_bars(w.player.position)   # die Lebensanzeige steht im Spiel ab 8 m immer: sie gehoert in beide Aufnahmen
		var box := creature_rect(cr["pos"])   # nur hier zaehlen: am Himmel ziehen Wolken
		var before := await shot()
		var cam: Camera3D = w.player.camera
		var seen_px := 0
		cr["state"] = &"hidden"
		cs._sync()
		seen_px = differ(before, await shot(), box)
		cr["state"] = &"rest"
		cs._sync()
		var at: Vector3 = cr["pos"]
		await click()
		cr["pos"] = at   # Rueckstoss zuruecknehmen: verglichen wird nur Aufblitzen und Lebensanzeige
		cs._sync()
		cs._update_bars(w.player.position)
		put_camera(case[2], m)
		var after := await shot()
		var changed := differ(before, after, box)
		var still := differ(after, await shot(), box)
		check("Bild %s: Messruhe (zwei Aufnahmen ohne Hieb <= 50 Pixel)" % case[0], still <= 50, "%d" % still)
		check("Bild %s: die Kreatur ist zu sehen (>= 500 Pixel)" % case[0], seen_px >= 500, "%d" % seen_px)
		if case[3]:
			check("Bild %s: Hieb zeigt Aufblitzen/Lebensanzeige (>= 500 Pixel geaendert)" % case[0], changed >= 500, "%d" % changed)
		else:
			check("Bild %s: Hieb aendert nichts am Bild (<= 50 Pixel)" % case[0], changed <= 50, "%d" % changed)

func shot() -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Bildausschnitt der Kreatur mit Lebensanzeige: Fuesse bis 2,6 m, 0,9 m zu jeder Seite.
func creature_rect(feet: Vector3) -> Rect2i:
	var cam: Camera3D = w.player.camera
	var side := cam.global_transform.basis.x * 0.9
	var r := Rect2(cam.unproject_position(feet + side), Vector2.ZERO)
	for q: Vector3 in [feet - side, feet + side + Vector3(0, 2.6, 0), feet - side + Vector3(0, 2.6, 0)]:
		r = r.expand(cam.unproject_position(q))
	return Rect2i(r).intersection(Rect2i(0, 0, 1280, 720))

func differ(a: Image, c: Image, box: Rect2i) -> int:
	var n := 0
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var p := a.get_pixel(x, y)
			var q := c.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				n += 1
	return n

func _initialize() -> void:
	ToolGuard.watch(self, 390.0)
	await process_frame
	if OS.get_cmdline_user_args().has("bild"):
		await bild()
	else:
		await logik()
	print("METRIC fails=", fails)
	quit(1 if fails > 0 else 0)
