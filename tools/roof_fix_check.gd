extends SceneTree

## T427: Haeuser werden wie im Spiel gebaut (Boeden, Waende, Schraegen auf die Wandkrone); das letzte Dachteil und der Abriss gehen per Mausklick.
## Gemessen wird am gezeichneten Netz (Knoten "Roofs") und im Bild. Alles ueber has_method()/get_node_or_null(), damit dieselbe Pruefung den alten
## Stand misst (Gegenprobe). Argument nach "--": logik | bild.

const SAVE := "user://roof_fix_check.save"
const FLOOR_H := 0.25
const WALL_H := 3.0
const PITCH_DEG := 20.556   ## atan(1,5 / 4): die heutige Schraege (data/recipes.gd "roof": 4 m tief, 1,5 m hoch)
const EPS := 0.02

const HOUSE := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(2, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(2, 1), Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2)]

var fails := 0
var w: Node
var b: Builder
var org := Vector3.ZERO   ## Mitte von Feld (0, 0), y = Oberkante der Bodenplatten

func check(name: String, ok: bool, value: Variant = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func block(w_: int, d: int) -> Array:
	var out := []
	for j in d:
		for i in w_:
			out.append(Vector2i(i, j))
	return out

# ---------------------------------------------------------------- Welt

func open_world(pending := {}) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	if not pending.is_empty():
		w.config = WorldConfig.new()
		w.call("_adopt_save", pending)
	else:
		var cfg := WorldConfig.new()
		cfg.apply_preset(&"klein")
		cfg.world_seed = 1337
		w.config = cfg
	w.solo_path = SAVE
	root.add_child(w)
	current_scene = w
	if not await ToolGuard.await_world(self, w):
		return false
	b = w.builder
	b.force_captured = true
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	return true

## Flachster Platz abseits der Ruinen; das Gelaende darunter wird eingeebnet, damit alle Bodenplatten dieselbe Hoehe bekommen.
func find_spot() -> bool:
	var f: HeightField = w.terrain
	var base := Vector2(w.player.position.x, w.player.position.z)
	var best := Vector2.INF
	var best_span := 1e9
	for r in range(0, 300, 8):
		for k in 32:
			var p := base + Vector2.from_angle(TAU * k / 32.0) * float(r)
			var x := snappedf(p.x, 4.0)
			var z := snappedf(p.y, 4.0)
			var lo := 1e9
			var hi := -1e9
			for j in range(-1, 6):
				for i in range(-1, 7):
					var h := f.height_at(x + i * 4.0, z + j * 4.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			var free: bool = w.ruins.sites.all(func(s): return Vector2(s["pos"].x - x, s["pos"].z - z).length() > 45.0)
			if free and lo > f.water_level + 1.0 and hi - lo < best_span:
				best_span = hi - lo
				best = Vector2(x, z)
	if best == Vector2.INF:
		return false
	var y := snappedf(f.height_at(best.x + 8.0, best.y + 8.0), 0.25)
	var n := f.config.resolution
	for j in n:
		for i in n:
			var at := Vector2((i - n * 0.5) * f.cell, (j - n * 0.5) * f.cell)
			if at.x > best.x - 12.0 and at.x < best.x + 32.0 and at.y > best.y - 12.0 and at.y < best.y + 28.0:
				f.heights[j * n + i] = y
	org = Vector3(best.x, y + FLOOR_H, best.y)
	print("METRIC Bauplatz %s, Gefaelle vorher %.2f m" % [str(best), best_span])
	return [Vector2(0, 0), Vector2(16, 16), Vector2(8, 4)].all(func(q): return absf(b._floor_height_at(org.x + q.x, org.z + q.y) - y) < 0.01)

func centre(c: Vector2i) -> Vector3:
	return org + Vector3(c.x * 4.0, 0.0, c.y * 4.0)

func sides(cells: Array, c: Vector2i) -> Array:
	return [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)].filter(func(s): return not cells.has(c + s))

func reset() -> void:
	var none: Array[Dictionary] = []
	b.restore(none, 1)
	w.inventory.items = {&"wood": 900, &"stone": 900, &"fiber": 900}
	b.active = true
	b.rot_manual = false

func floors_walls(cells: Array) -> int:
	for c: Vector2i in cells:
		b.place(&"floor", centre(c) - Vector3(0, FLOOR_H, 0), 0)
	var n := 0
	for c: Vector2i in cells:
		for s: Vector2i in sides(cells, c):
			if b.place(&"wall", centre(c) + Vector3(s.x * 2.0, 0, s.y * 2.0), 0 if s.x == 0 else 1) > 0:
				n += 1
	return n

## Zielpunkt auf der Wandkrone, Innenseite des Feldes (s = Aussenseite).
func crown(c: Vector2i, s: Vector2i) -> Vector3:
	return centre(c) + Vector3(s.x * 1.9, WALL_H, s.y * 1.9)

## Dachteil auf Feld c; die erste Aussenseite bestimmt die Richtung (wie beim Spieler: er zielt auf diese Wand).
func roof(cells: Array, c: Vector2i, id := &"roof") -> int:
	b.select(id)
	var open := sides(cells, c)
	if open.is_empty():
		return -1
	return b.primary_click(crown(c, open[0]))

## Ring (alle Felder mit Aussenseite) ausser `skip` decken.
func cover(cells: Array, skip: Array = [], id := &"roof") -> int:
	var n := 0
	for c: Vector2i in cells:
		if not skip.has(c) and not sides(cells, c).is_empty() and roof(cells, c, id) > 0:
			n += 1
	return n

## Echter Mausklick: Kamera von ausserhalb auf `target`, Taste ueber Input.
func click(target: Vector3, from: Vector3, button: MouseButton) -> void:
	w.player.position = from - Vector3(0, 1.6, 0)
	var cam: Camera3D = w.player.camera
	await process_frame
	cam.global_position = from
	cam.look_at(target)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = button
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()
	await frames(2)

# ---------------------------------------------------------------- Messen am Netz

func groups() -> Array:
	return b.call("roof_groups") if b.has_method("roof_groups") else []

func roof_nodes() -> Array:
	var r := b.get_node_or_null("Roofs")
	return [] if r == null else r.get_children()

func slope_uids() -> Array:
	return b.pieces.filter(func(p): return Recipes.find(p["id"])["shape"] == &"slope").map(func(p): return int(p["uid"]))

func loose_visible() -> int:
	return slope_uids().filter(func(u): return (b._nodes[u] as Node3D).visible).size()

## Dreiecke je Netzknoten: {v: [a, b, c] (Welt), n (Sichtseite)}.
func tris(node: MeshInstance3D) -> Array:
	var out := []
	var arr: Array = node.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var idx: Variant = arr[Mesh.ARRAY_INDEX]
	var n := v.size() if idx == null or (idx as PackedInt32Array).is_empty() else (idx as PackedInt32Array).size()
	for i in range(0, n, 3):
		var t := []
		for k in 3:
			t.append(node.global_transform * v[(i + k) if idx == null or (idx as PackedInt32Array).is_empty() else idx[i + k]])
		out.append({"v": t, "n": (t[2] - t[0]).cross(t[1] - t[0]).normalized()})
	return out

## Zahl der nach oben zeigenden Dachflaechen senkrecht ueber (x, z), ueber alle Netze.
func layers(x: float, z: float) -> int:
	var n := 0
	var p := Vector2(x, z)
	for node in roof_nodes():
		for t: Dictionary in tris(node):
			if t["n"].y > 0.3:
				var a: Vector3 = t["v"][0]
				var c: Vector3 = t["v"][1]
				var d: Vector3 = t["v"][2]
				if Geometry2D.point_is_inside_triangle(p, Vector2(a.x, a.z), Vector2(c.x, c.z), Vector2(d.x, d.z)):
					n += 1
	return n

## Aussenflaeche der Waende (Welt-Rechteck) aus ihren Boxen.
func wall_extent() -> Rect2:
	var r := Rect2()
	var first := true
	for p in b.pieces:
		if p["id"] != &"wall":
			continue
		for box: Array in Builder._world_boxes(Recipes.find(&"wall"), p["pos"], p["rot"]):
			var part := Rect2(box[0].x, box[0].z, box[1].x - box[0].x, box[1].z - box[0].z)
			r = part if first else r.merge(part)
			first = false
	return r

func roof_extent(node: MeshInstance3D) -> Rect2:
	var bb: AABB = node.global_transform * node.mesh.get_aabb()
	return Rect2(bb.position.x, bb.position.z, bb.size.x, bb.size.z)

## Neigungen der Dachflaechen (Grad) und ihre Fallrichtungen.
func pitches(node: MeshInstance3D) -> Dictionary:
	var lo := 999.0
	var hi := -999.0
	var dirs := {}
	for t: Dictionary in tris(node):
		var n: Vector3 = t["n"]
		if n.y > 0.3:
			var deg := rad_to_deg(acos(clampf(n.y, -1.0, 1.0)))
			lo = minf(lo, deg)
			hi = maxf(hi, deg)
			dirs[Vector2i(roundi(n.x * 2.9), roundi(n.z * 2.9))] = true
	return {"lo": lo, "hi": hi, "dirs": dirs.size()}

## First: Mitte und Ausdehnung der hoechsten Netzpunkte.
func ridge(node: MeshInstance3D) -> Dictionary:
	var top := -INF
	for t: Dictionary in tris(node):
		for v: Vector3 in t["v"]:
			top = maxf(top, v.y)
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for t: Dictionary in tris(node):
		for v: Vector3 in t["v"]:
			if v.y > top - 0.005:
				lo = lo.min(Vector2(v.x, v.z))
				hi = hi.max(Vector2(v.x, v.z))
	return {"mid": (lo + hi) * 0.5, "len": hi - lo, "y": top}

## Punktraster ueber den Traufrechtecken: [ohne Flaeche, mehrfach ueberdeckt, Punkte].
func coverage() -> Array:
	var holes := 0
	var over := 0
	var total := 0
	var rects := roof_nodes().map(func(n): return roof_extent(n).grow(-0.02))
	var all := Rect2()
	for i in rects.size():
		all = rects[i] if i == 0 else all.merge(rects[i])
	var x := all.position.x + 0.1337
	while x < all.end.x:
		var z := all.position.y + 0.0713
		while z < all.end.y:
			if rects.any(func(r): return r.has_point(Vector2(x, z))):
				var n := layers(x, z)
				total += 1
				holes += int(n == 0)
				over += int(n > 1)
			z += 0.61
		x += 0.53
	return [holes, over, total]

func check_hip(label: String, cw: int, cd: int) -> void:
	var cells := block(cw, cd)
	reset()
	floors_walls(cells)
	var ring := cover(cells)
	await frames(3)
	var g := groups()
	check("%s: genau 1 Walmdach-Gruppe aus %d Schraegen" % [label, ring], g.size() == 1 and g[0]["kind"] == &"hip" and g[0]["uids"].size() == ring, "%d Gruppen" % g.size())
	check("%s: 0 lose Schraegen sichtbar" % label, loose_visible() == 0, "%d" % loose_visible())
	if roof_nodes().size() != 1:
		check("%s: ein Dachnetz" % label, false, "%d" % roof_nodes().size())
		return
	var node: MeshInstance3D = roof_nodes()[0]
	var p := pitches(node)
	check("%s: vier Flaechen mit Neigung %.1f +-1 Grad" % [label, PITCH_DEG], p["dirs"] == 4 and absf(p["lo"] - PITCH_DEG) <= 1.0 and absf(p["hi"] - PITCH_DEG) <= 1.0, "%d Richtungen, %.2f..%.2f Grad" % [p["dirs"], p["lo"], p["hi"]])
	var r := ridge(node)
	var mid := Vector2(org.x + (cw - 1) * 2.0, org.z + (cd - 1) * 2.0)
	var want := Vector2(maf(cw - cd) * 4.0, maf(cd - cw) * 4.0)
	check("%s: First in der Mitte (+-0,05 m), laengs der laengeren Seite %.0f m" % [label, absf(cw - cd) * 4.0], (r["mid"] as Vector2).distance_to(mid) <= 0.05 and (r["len"] as Vector2).distance_to(want) <= 0.05, "Abstand %.3f m, Laenge %s" % [(r["mid"] as Vector2).distance_to(mid), str(r["len"])])
	var we := wall_extent()
	var re := roof_extent(node)
	var over := [we.position.x - re.position.x, we.position.y - re.position.y, re.end.x - we.end.x, re.end.y - we.end.y]
	check("%s: Ueberstand 0,30 m +-0,02 an allen vier Seiten" % label, over.all(func(o): return absf(o - 0.30) <= EPS), str(over.map(func(o): return snappedf(o, 0.001))))
	var cv := coverage()
	check("%s: ueber jedem Rasterpunkt genau eine Dachflaeche" % label, cv[0] == 0 and cv[1] == 0 and cv[2] > 200, "%d Loecher, %d doppelt, %d Punkte" % [cv[0], cv[1], cv[2]])
	print("METRIC %s: Firsthoehe %.2f m ueber der Wand" % [label, r["y"] - (org.y + WALL_H)])

func maf(v: int) -> float:
	return float(maxi(v, 0))

# ---------------------------------------------------------------- Logik

func logik() -> void:
	if not await open_world():
		return
	check("ebener Bauplatz gefunden", find_spot(), str(org))

	# --- 3x3: letztes Teil per Mausklick -------------------------------------------------------------------------------
	reset()
	var cells := HOUSE
	var nw := floors_walls(cells)
	var last := Vector2i(1, 2)   # Suedseite
	var ring := cover(cells, [last])
	await frames(3)
	check("3x3 offen (7 von 8 Schraegen): 0 Gruppen, alle sichtbar", nw == 12 and ring == 7 and groups().is_empty() and loose_visible() == 7, "%d Waende, %d Schraegen, %d Gruppen" % [nw, ring, groups().size()])
	b.select(&"roof")
	var before := b.pieces.size()
	await click(crown(last, Vector2i(0, 1)), centre(last) + Vector3(0, 6.5, 6.0), MOUSE_BUTTON_LEFT)
	check("3x3: Mausklick setzt das letzte Dachteil", b.pieces.size() == before + 1, "%d -> %d (%s)" % [before, b.pieces.size(), b.message])
	check("3x3: genau 1 Walmdach-Gruppe", groups().size() == 1 and groups()[0]["uids"].size() == 8, "%d" % groups().size())
	check("3x3: 0 lose Schraegen sichtbar", loose_visible() == 0, "%d" % loose_visible())

	# --- Regen, Windschutz, Kaminschacht ueber der leeren Mitte --------------------------------------------------------
	var mid := centre(Vector2i(1, 1))
	var img := Image.create(64, 64, false, Image.FORMAT_RF)
	img.fill(Color(-1000, 0, 0))
	b.rain_cover_into(img, Vector2(mid.x - 16.0, mid.z - 16.0), 0.5)
	var cover_y := img.get_pixel(32, 32).r
	check("Regenkarte: die leere Mitte ist gedeckt (ueber der Wandkrone)", cover_y >= org.y + WALL_H, "Hoehe %.2f, Wandkrone %.2f" % [cover_y, org.y + WALL_H])
	check("Windschutz: die leere Mitte gilt als ueberdacht", b.sheltered(mid), str(b.sheltered(mid)))
	var top := b.cover_top_over(Vector2(mid.x - 0.3, mid.z - 0.3), Vector2(mid.x + 0.3, mid.z + 0.3), org.y + 1.0)
	check("Kaminschacht rechnet mit dem Walmdach (Mitte hoeher als eine lose Schraege, 1,5 m)", top > org.y + WALL_H + 1.5, "%.2f m ueber der Wandkrone" % (top - org.y - WALL_H))

	# --- Rueckbau und Wiederaufbau per Maus ----------------------------------------------------------------------------
	var n_roofs := slope_uids().size()
	var n_all := b.pieces.size()
	var wall_at := centre(Vector2i(1, 2)) + Vector3(0, 1.5, 2.0)
	await click(wall_at, wall_at + Vector3(0, 0.3, 4.0), MOUSE_BUTTON_RIGHT)
	check("Rueckbau: rechte Maustaste nimmt eine Wand weg", b.pieces.size() == n_all - 1, "%d -> %d" % [n_all, b.pieces.size()])
	check("Rueckbau: 0 Gruppen, wieder %d sichtbare Einzelteile, 0 verloren" % n_roofs, groups().is_empty() and roof_nodes().is_empty() and slope_uids().size() == n_roofs and loose_visible() == n_roofs, "%d Gruppen, %d Schraegen, %d sichtbar" % [groups().size(), slope_uids().size(), loose_visible()])
	b.select(&"wall")
	b.place(&"wall", centre(Vector2i(1, 2)) + Vector3(0, 0, 2.0), 0)
	await frames(3)
	check("Wand wieder gesetzt: wieder genau 1 Gruppe", groups().size() == 1 and loose_visible() == 0, "%d" % groups().size())

	# --- Speichern / 3x Laden ------------------------------------------------------------------------------------------
	var n_pieces := b.pieces.size()
	var n_objects := b.objects.count() if b.objects.has_method("count") else -1
	var seen := []
	for i in 3:
		check("Speichern %d" % (i + 1), w.save_game(false), "")
		var d: Dictionary = Savegame.read(SAVE)["data"]
		w.queue_free()
		await frames(3)
		if not await open_world(d):
			return
		await frames(5)
		seen.append([groups().size(), b.pieces.size(), loose_visible(), roof_nodes().size()])
	check("3x Laden: je 1 Gruppe, %d Module, 0 lose Schraegen" % n_pieces, seen.all(func(s): return s == [1, n_pieces, 0, 1]), str(seen))

	# --- Masse: Quadrat und Rechteck (laengs x und laengs z) ------------------------------------------------------------
	await check_hip("3x3", 3, 3)
	await check_hip("4x3", 4, 3)
	await check_hip("3x5", 3, 5)

	# --- L-Form 5x3 mit fehlender 2x2-Ecke -------------------------------------------------------------------------------
	cells = block(5, 3).filter(func(c): return not (c.x >= 3 and c.y >= 1))
	reset()
	floors_walls(cells)
	var lring := 0
	for c: Vector2i in cells:
		if not sides(cells, c).is_empty() and roof(cells, c) > 0:
			lring += 1
	await frames(3)
	var g := groups()
	var parts: Array = [] if g.size() != 2 else [g[0]["uids"].size(), g[1]["uids"].size()]
	check("L 5x3: 2 Satteldach-Gruppen, zusammen alle %d Schraegen" % lring, g.size() == 2 and g[0]["kind"] == &"gable" and g[1]["kind"] == &"gable" and parts[0] + parts[1] == lring and loose_visible() == 0, "%d Gruppen %s, %d lose" % [g.size(), str(parts), loose_visible()])
	if roof_nodes().size() == 2:
		var deg := []
		var ridges := []
		for node: MeshInstance3D in roof_nodes():
			var p := pitches(node)
			deg.append([p["lo"], p["hi"]])
			ridges.append(ridge(node))
		check("L: beide Daecher %.1f +-1 Grad" % PITCH_DEG, deg.all(func(d): return absf(d[0] - PITCH_DEG) <= 1.0 and absf(d[1] - PITCH_DEG) <= 1.0), str(deg))
		check("L: 2 Firste quer zueinander", (ridges[0]["len"] as Vector2).x > 3.0 and (ridges[0]["len"] as Vector2).y < 0.05 and (ridges[1]["len"] as Vector2).y > 3.0 and (ridges[1]["len"] as Vector2).x < 0.05, "%s / %s" % [str(ridges[0]["len"]), str(ridges[1]["len"])])
		var cv := coverage()
		check("L: keine Luecke (auch Kehle) und keine ueberlappenden Flaechen", cv[0] == 0 and cv[1] == 0 and cv[2] > 300, "%d Loecher, %d doppelt, %d Punkte" % [cv[0], cv[1], cv[2]])
	else:
		check("L: zwei Dachnetze", false, "%d" % roof_nodes().size())

	# --- Grenzfaelle: nichts wird zusammengefasst -------------------------------------------------------------------------
	cells = block(5, 5).filter(func(c): return not (c in [Vector2i(0, 0), Vector2i(4, 0), Vector2i(0, 4), Vector2i(4, 4)]))
	await none("Rundbau 5x5 ohne Ecken", cells, [], {})
	await none("zu klein (4x2)", block(4, 2), [], {})
	await none("3x3 mit einer Luecke", HOUSE, [Vector2i(0, 0)], {})
	await none("3x3 mit einer nach innen gedrehten Schraege", HOUSE, [], {Vector2i(1, 0): &"innen"})
	await none("3x3 mit einem Schieferteil zwischen Holz", HOUSE, [], {Vector2i(1, 0): &"slateroof"})

	# --- Koop: die Teile kommen als Hub-Meldungen in anderer Reihenfolge -------------------------------------------------
	reset()
	floors_walls(HOUSE)
	cover(HOUSE)
	await frames(2)
	var mine: Array = [] if groups().size() != 1 else groups()[0]["uids"]
	var msgs: Array = b.pieces.duplicate(true)
	msgs.reverse()
	reset()
	for m: Dictionary in msgs:
		b.apply_net_place(m, false)
		b.apply_net_place(m, false)   # doppelte Meldung
	await frames(2)
	check("Koop-Weg (apply_net_place, umgekehrte Reihenfolge, doppelt): 1 Gruppe mit denselben Teilen", groups().size() == 1 and groups()[0]["uids"] == mine and roof_nodes().size() == 1, "%d Gruppen, %d Netze" % [groups().size(), roof_nodes().size()])

## `special`: Feld -> &"innen" (Traufe nach innen) oder andere Teile-id.
func none(label: String, cells: Array, skip: Array, special: Dictionary) -> void:
	reset()
	floors_walls(cells)
	var n := cover(cells, skip + special.keys())
	for c: Vector2i in special:
		if special[c] == &"innen":
			var s: Vector2i = sides(cells, c)[0]
			b.select(&"roof")
			for k in 4:
				if Builder.roof_outward_dir(k).distance_to(-Vector2(s)) < 0.1:
					n += int(b.place(&"roof", crown(c, s), k) > 0)
		else:
			w.funde_unlock_for_test() if w.has_method("funde_unlock_for_test") else null
			b.funde[&"verwitterter_plan"] = true
			n += int(roof(cells, c, special[c]) > 0)
	await frames(2)
	var want := cells.filter(func(c): return not sides(cells, c).is_empty()).size() - skip.size()
	check("%s: 0 Gruppen, %d Einzelteile bleiben sichtbar" % [label, want], n == want and groups().is_empty() and loose_visible() == n, "%d gesetzt, %d Gruppen, %d sichtbar (%s)" % [n, groups().size(), loose_visible(), b.message])

# ---------------------------------------------------------------- Bild

const SKY := Color(1.0, 0.0, 1.0)

func shot() -> Image:
	for i in 4:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func changed(a: Image, c: Image, x: int, y: int) -> bool:
	var p := a.get_pixel(x, y)
	var q := c.get_pixel(x, y)
	return absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15

func differ(a: Image, c: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var p := a.get_pixel(x, y)
			var q := c.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.15:
				n += 1
	return n

func sky_pixels(img: Image) -> int:
	var n := 0
	var c := img.get_size() / 2
	for dy in range(-6, 7):
		for dx in range(-6, 7):
			var p := img.get_pixel(c.x + dx, c.y + dy)
			n += int(p.r > 0.8 and p.b > 0.8 and p.g < 0.2)
	return n

func look_up(cam: Camera3D, at: Vector2) -> int:
	cam.global_position = Vector3(at.x, org.y + 1.6, at.y)
	cam.rotation = Vector3(PI * 0.5, 0, 0)
	return sky_pixels(await shot())

func bild() -> void:
	if not await open_world():
		return
	check("ebener Bauplatz gefunden", find_spot(), str(org))
	w.set_process(false)
	w._hud_layer.visible = false
	w.flowers.visible = false
	w.vegetation.visible = false
	for n in [w.wildlife, w.livestock]:
		if n != null:
			n.visible = false
	var env: Environment = w.env
	env.background_mode = Environment.BG_COLOR
	env.background_color = SKY
	env.fog_enabled = false
	env.volumetric_fog_enabled = false
	env.glow_enabled = false
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	Engine.time_scale = 0.0

	# 3x3: 20 Messpunkte von innen nach oben
	reset()
	floors_walls(HOUSE)
	cover(HOUSE)
	b.active = false
	await frames(3)
	var pts := []
	for j in 4:
		for i in 5:
			pts.append(Vector2(org.x - 1.2 + i * 2.6, org.z - 1.2 + j * 3.45))
	var worst := 0
	var open := 0
	for q: Vector2 in pts:
		var s := await look_up(cam, q)
		worst = maxi(worst, s)
		open += int(s > 0)
	check("3x3 von unten: 0 Himmelspixel an %d Messpunkten" % pts.size(), open == 0 and pts.size() == 20, "%d Punkte mit Himmel, schlimmster %d Pixel" % [open, worst])
	var probe := await look_up(cam, Vector2(org.x - 12.0, org.z))
	check("Sichtprobe: ausserhalb des Hauses zeigt derselbe Blick Himmel", probe > 150, "%d Pixel" % probe)

	# aussen: 10 Aufnahmen, je zweimal mit 0,5 mm Versatz (Z-Fighting flimmert dabei)
	var mid := centre(Vector2i(1, 1)) + Vector3(0, WALL_H + 1.0, 0)
	var flicker := 0
	var worst_all := 0
	var seen := 0
	for k in 10:
		var a := TAU * k / 10.0
		var from := mid + Vector3(cos(a) * 17.0, 7.0 + (k % 3) * 3.0, sin(a) * 17.0)
		cam.global_position = from
		cam.look_at(mid)
		var one := await shot()
		var roofs := b.get_node_or_null("Roofs")
		var mask := one
		if roofs != null:
			roofs.visible = false
			mask = await shot()
			roofs.visible = true
		cam.global_position = from + cam.global_transform.basis.z * 0.0005
		var two := await shot()
		var on_roof := 0
		var all := 0
		var mark: Image = one.duplicate()
		for y in one.get_height():
			for x in one.get_width():
				if changed(one, two, x, y):
					all += 1
					mark.set_pixel(x, y, Color(0, 1, 1))
					# nur Pixel, die ganz im Dach liegen (Umgebung 3 x 3 gehoert zum Dach): Umrisskanten zaehlen nicht
					var inner := x > 0 and y > 0 and x < one.get_width() - 1 and y < one.get_height() - 1
					for dy in range(-1, 2):
						for dx in range(-1, 2):
							inner = inner and changed(one, mask, x + dx, y + dy)
					on_roof += int(inner)
		worst_all = maxi(worst_all, all)
		if on_roof >= flicker:
			flicker = on_roof
			mark.save_png("res://renders/427_flimmern.png")
		if k == 1:
			one.save_png("res://renders/427_walm.png")
			seen = differ(one, mask)
	print("METRIC flimmern: hoechstens %d Pixel im ganzen Bild, davon im Dach %d" % [worst_all, flicker])
	# Kontrolle der Messung: ein zweites, andersfarbiges Dach 0,05 mm darueber MUSS flimmern
	var fight := 0
	if roof_nodes().size() == 1:
		var twin: MeshInstance3D = roof_nodes()[0].duplicate()
		var red := StandardMaterial3D.new()
		red.albedo_color = Color(0.1, 0.9, 0.2)
		twin.material_override = red
		twin.position.y += 0.00005
		root.add_child(twin)
		for k in 4:
			var a := TAU * k / 4.0 + 0.3
			var from := mid + Vector3(cos(a) * 17.0, 9.0, sin(a) * 17.0)
			cam.global_position = from
			cam.look_at(mid)
			var one := await shot()
			cam.global_position = from + cam.global_transform.basis.z * 0.0005
			fight = maxi(fight, differ(one, await shot()))
		twin.queue_free()
	check("Kontrolle: die Messung sieht Z-Fighting (zweites Dach 0,05 mm darueber: >= 500 Pixel)", fight >= 500, "%d Pixel" % fight)
	check("10 Aufnahmen aussen: in der Dachflaeche <= 10 umschaltende Pixel (nur Kantenraster, keine Flecken)", flicker <= 10 and seen > 0, "schlimmste Aufnahme %d (Kontrolle %d)" % [flicker, fight])
	check("das Walmdach ist im Bild (>= 5000 Pixel)", seen >= 5000, "%d" % seen)

	# Bildlast: ein Netz statt der Einzelteile
	cam.global_position = mid + Vector3(14.0, 8.0, 14.0)
	cam.look_at(mid)
	await shot()
	var with_group := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	var roofs2 := b.get_node_or_null("Roofs")
	if roofs2 != null:
		roofs2.visible = false
	for u: int in slope_uids():
		(b._nodes[u] as Node3D).visible = true
	await shot()
	var loose := int(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
	check("Zeichenaufrufe mit Gruppe <= Einzelteile + 1 %", with_group <= int(loose * 1.01), "%d gegen %d" % [with_group, loose])
	if roofs2 != null:
		roofs2.visible = true

	# L: Kehle von unten
	var cells := block(5, 3).filter(func(c): return not (c.x >= 3 and c.y >= 1))
	reset()
	floors_walls(cells)
	for c: Vector2i in cells:
		if not sides(cells, c).is_empty():
			roof(cells, c)
	b.active = false
	await frames(3)
	# Kehle: von der Innenecke (bei Feld (2,0)/(2,1)) schraeg zur Mitte des breiten Fluegels
	var corner := Vector2(org.x + 10.0, org.z + 2.0)
	var into := Vector2(org.x + 4.0, org.z + 4.0)
	var valley_open := 0
	for k in 10:
		var q := corner.lerp(into, (k + 0.5) / 10.0 * 0.95)
		valley_open += int(await look_up(cam, q) > 0)
	check("L von unten: 0 Himmelspixel an 10 Punkten der Kehle", valley_open == 0, "%d Punkte mit Himmel" % valley_open)
	var lc := centre(Vector2i(2, 1)) + Vector3(0, WALL_H, 0)
	cam.global_position = lc + Vector3(17.0, 12.0, 15.0)
	cam.look_at(lc)
	(await shot()).save_png("res://renders/427_l.png")
	Engine.time_scale = 1.0

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	if OS.get_cmdline_user_args().has("bild"):
		await bild()
	else:
		await logik()
	print("METRIC fails=", fails)
	quit(1 if fails > 0 else 0)
