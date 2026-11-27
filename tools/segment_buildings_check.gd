extends SceneTree

## T196: Ein Haus aus der Heimat darf auf der neuen Insel weder zu sehen noch zu beruehren sein (Einzelspieler, kleine Welt, Seed 1337).
## (0, 0): Haus bauen (Boden, Waende, Kamin mit Licht und Rauch, Fackel, Lagerkiste), alle seine Knoten auf Renderebene 20 legen und ihre Instanzen merken.
## Nach (1, 0): an derselben lokalen Stelle Blick aufs Haus nur mit Ebene 20 (schwarzer Hintergrund) = Pixel ueberlebender Heimat-Knoten (Soll 0),
## gemerkte Instanzen noch gueltig (Soll 0), Modulknoten im Baum = nur die eigenen, Kollision (push_out in der Wand) frei.
## Zurueck nach (0, 0): Haus wieder da (Pixel), Kollision da, Kisten-Lagerbonus und Holz unveraendert. Zweiter Besuch in (1, 0): weiter 0.
## Gegenrichtung: Haus in (1, 0) bauen, in (0, 0) an seiner lokalen Stelle 0 Pixel / 0 Kollision. Render 146_fremdes_haus_weg.
const MARK := 1 << 19   ## Renderebene 20
var fails := 0
var w: Node
var cam: Camera3D
var vp: SubViewport   ## eigene Bildflaeche ohne Spieloberflaeche (HUD), gleiche 3D-Welt
var black: Environment

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func flat_site(from: Vector2) -> Vector2:
	var r := 0.0
	while r <= 400.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var ang := TAU * k / steps
			var x := from.x + cos(ang) * r
			var z := from.y + sin(ang) * r
			var ok: bool = true
			for gx in [-4.0, 0.0, 4.0]:
				for gz in [-4.0, 0.0, 4.0]:
					var h: float = w.terrain.height_at(x + gx, z + gz)
					if h < w.terrain.water_level + 1.5 or absf(h - w.terrain.height_at(x, z)) > 1.2:
						ok = false
			if ok:
				return Vector2(snappedf(x, 2.0), snappedf(z, 2.0))
		r += 6.0
	return from

## Haus an (x, z): Boden, drei Waende, Kamin, Fackel, Lagerkiste. Gibt {uids, wall: Wand-Mitte, y}.
func build_house(at: Vector2) -> Dictionary:
	var b: Builder = w.builder
	b.funde[&"zimmermannsplan"] = true
	w.inventory.base_cap = 200
	w.inventory.items = {&"wood": 120, &"stone": 120, &"fiber": 60}
	var uids := []
	var y: float = w.terrain.height_at(at.x, at.y)
	w.player.place_at(at.x + 1.0, at.y + 4.0)   # Werkbank-Sachen: der Spieler steht in Reichweite der Werkbank
	var wb: int = b.place(&"workbench", Vector3(at.x + 5.0, w.terrain.height_at(at.x + 5.0, at.y + 2.0), at.y + 2.0), 0)
	uids.append(wb)
	var fl: int = b.place(&"floor", Vector3(at.x, y, at.y), 0)
	uids.append(fl)
	var fy: float = (b.piece_by_uid(fl).get("pos", Vector3(0, y, 0)) as Vector3).y if fl >= 0 else y
	var walls := []
	for spec in [[Vector3(0, 0, -2), 0], [Vector3(-2, 0, 0), 1], [Vector3(2, 0, 0), 1]]:
		var u: int = b.place(&"wall", Vector3(at.x, fy, at.y) + spec[0], spec[1])
		uids.append(u)
		if u >= 0:
			walls.append(u)
	uids.append(b.place(&"fireplace", Vector3(at.x, fy, at.y - 1.0), 0))
	uids.append(b.place(&"torch", Vector3(at.x + 1.0, fy, at.y + 1.0), 0))
	uids.append(b.place(&"chest", Vector3(at.x - 1.0, fy, at.y + 1.0), 0))
	var wall_c := Vector3(at.x, fy, at.y - 2.0)
	if not walls.is_empty():
		wall_c = b.piece_by_uid(walls[0])["pos"]
	print("INFO Hausteile ", uids)
	return {"uids": uids, "wall": wall_c, "y": fy, "msg": b.message}

func mark(n: Node, ids: Array) -> void:
	ids.append(n.get_instance_id())
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = MARK
	for c in n.get_children():
		mark(c, ids)

func alive(ids: Array) -> int:
	return ids.filter(func(i): return is_instance_id_valid(i)).size()

## Modulknoten im Baum unter dem Builder (ohne Bau-Geist): Soll = Zahl der Module des Segments.
func module_nodes() -> int:
	var n := 0
	for c in w.builder.get_children():
		if c != w.builder._ghost and c != w.builder._old_ghost and not c.is_queued_for_deletion():
			n += 1
	return n

## Kamera schraeg vor die Stelle `p` (lokal), Blickhoehe ueber Gelaende/Wasser.
func aim_at(p: Vector3, from_dir: Vector2) -> void:
	var fx := p.x + from_dir.x * 11.0
	var fz := p.z + from_dir.y * 11.0
	var ground: float = maxf(w.terrain.height_at(fx, fz), w.terrain.water_level)
	cam.position = Vector3(fx, maxf(ground, p.y) + 4.0, fz)
	cam.look_at(p + Vector3(0, 1.2, 0), Vector3.UP)
	w.player.place_at(fx, fz)

## Pixel nur der markierten Knoten (Ebene 20 vor Schwarz).
var shot := 0
func marked_px() -> int:
	cam.cull_mask = MARK
	cam.environment = black
	await frames(4)
	await RenderingServer.frame_post_draw
	var img: Image = vp.get_texture().get_image()
	cam.cull_mask = 0xFFFFF
	cam.environment = null
	shot += 1
	if OS.get_environment("T196_DEBUG") != "":
		img.save_png("res://renders/_t196_mask%d.png" % shot)
		print("INFO Maske %d: Ebene 20: %s" % [shot, layer_users()])
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 0.03:
				n += 4
	return n

## Pruefstand: welche Knoten liegen auf Ebene 20?
func layer_users() -> String:
	var out := []
	var st := [w]
	while not st.is_empty():
		var n: Node = st.pop_back()
		if n is VisualInstance3D and ((n as VisualInstance3D).layers & MARK) != 0 and (n as VisualInstance3D).is_visible_in_tree():
			out.append(str(n.get_path()).replace(str(w.get_path()), ""))
		st.append_array(n.get_children())
	return "%d: %s" % [out.size(), str(out.slice(0, 8))]

func blocked(p: Vector3) -> bool:
	var q: Vector2 = w.builder.push_out(Vector2(p.x, p.z), p.y + 0.1, 0.35, 1.5, 0.4)
	return q.distance_to(Vector2(p.x, p.z)) > 0.05

func switch_to(ij: Vector2i) -> void:
	w.segments.force_switch(ij)
	var sp: Vector2 = w.terrain.find_spawn()
	w.player.place_at(sp.x, sp.y)
	await frames(8)

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	black = Environment.new()
	black.background_mode = Environment.BG_COLOR
	black.background_color = Color.BLACK
	black.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	black.ambient_light_color = Color(0.5, 0.5, 0.5)
	vp = SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	cam = Camera3D.new()
	cam.far = 2000.0
	vp.add_child(cam)
	cam.make_current()
	var sg: Segments = w.segments
	# ---------------- (0, 0): Haus bauen
	var h := flat_site(w.terrain.find_spawn())
	var house := build_house(h)
	var hp := Vector3(h.x, house["y"], h.y)
	var placed: int = (house["uids"] as Array).filter(func(u): return u >= 0).size()
	var n_home: int = w.builder.pieces.size()
	var cap_home: int = w.inventory.cap_bonus
	w.inventory.items[&"wood"] = 150   # ueber dem Grundlimit: nur mit der Kiste erlaubt
	var wood_home: int = w.inventory.count(&"wood")
	print("METRIC (0,0) Haus bei (%.0f, %.1f, %.0f): %d von %d Teilen gesetzt (%s), Module %d, Lagerbonus %d, Holz %d" % [hp.x, hp.y, hp.z, placed, (house["uids"] as Array).size(), house["msg"], n_home, cap_home, wood_home])
	check("Ausgangslage: Haus mit Waenden, Kamin, Fackel und Kiste steht in (0, 0)", placed == (house["uids"] as Array).size() and cap_home > 0, "%d Teile" % placed)
	var ids := []
	mark(w.builder, ids)
	ids.erase(w.builder.get_instance_id())
	aim_at(hp, Vector2(0.6, 0.8))
	var px_home := await marked_px()
	var blk_home := blocked(house["wall"])
	print("METRIC (0,0) Hauspixel %d, Kollision in der Wand %s, Hausknoten %d" % [px_home, str(blk_home), ids.size()])
	check("Vorher: Haus im Bild und Wand blockiert", px_home > 2000 and blk_home, "%d px" % px_home)
	# ---------------- nach (1, 0)
	await switch_to(Vector2i(1, 0))
	aim_at(hp, Vector2(0.6, 0.8))
	var px_b := await marked_px()
	var img_b: Image = null
	await frames(3)
	await RenderingServer.frame_post_draw
	img_b = vp.get_texture().get_image()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://renders"))
	img_b.save_png("res://renders/146_fremdes_haus_weg.png")
	var live_b := alive(ids)
	var blk_b := blocked(house["wall"])
	print("METRIC (1,0) an derselben lokalen Stelle: Hauspixel %d, ueberlebende Hausknoten %d, Kollision %s, Module %d, Modulknoten %d, Gelaende %.1f / Wasser %.1f" % [px_b, live_b, str(blk_b), w.builder.pieces.size(), module_nodes(), w.terrain.height_at(hp.x, hp.z), w.terrain.water_level])
	check("(1, 0): 0 Pixel des Heimathauses", px_b == 0, "%d px" % px_b)
	check("(1, 0): 0 Kollisionen an der Stelle der Wand", not blk_b, "")
	check("(1, 0): kein Knoten des Heimathauses lebt noch, Modulknoten = nur die eigenen (0)", live_b == 0 and w.builder.pieces.is_empty() and module_nodes() == 0, "%d / %d" % [live_b, module_nodes()])
	# ---------------- zurueck nach (0, 0)
	await switch_to(Vector2i.ZERO)
	var ids_back := []
	mark(w.builder, ids_back)
	ids_back.erase(w.builder.get_instance_id())
	aim_at(hp, Vector2(0.6, 0.8))
	var px_back := await marked_px()
	var blk_back := blocked(house["wall"])
	print("METRIC (0,0) zurueck: Hauspixel %d (vorher %d), Kollision %s, Module %d (vorher %d), Modulknoten %d, Lagerbonus %d (vorher %d), Holz %d (vorher %d)" % [px_back, px_home, str(blk_back), w.builder.pieces.size(), n_home, module_nodes(), w.inventory.cap_bonus, cap_home, w.inventory.count(&"wood"), wood_home])
	check("Zurueck in (0, 0): Haus im Bild (wie vorher), Wand blockiert", px_back > 2000 and absf(px_back - px_home) <= px_home * 0.05 and blk_back, "%d / %d px" % [px_back, px_home])
	check("Zurueck in (0, 0): alle Module, Kisten-Lagerbonus und Holz unveraendert", w.builder.pieces.size() == n_home and module_nodes() == n_home and w.inventory.cap_bonus == cap_home and w.inventory.count(&"wood") == wood_home, "")
	# ---------------- zweiter Besuch in (1, 0)
	await switch_to(Vector2i(1, 0))
	aim_at(hp, Vector2(0.6, 0.8))
	var px_b2 := await marked_px()
	var live_b2 := alive(ids) + alive(ids_back)
	print("METRIC (1,0) zweiter Besuch: Hauspixel %d, ueberlebende Hausknoten %d, Kollision %s, Module %d, Modulknoten %d" % [px_b2, live_b2, str(blocked(house["wall"])), w.builder.pieces.size(), module_nodes()])
	check("Zweiter Besuch in (1, 0): weiterhin 0 Fremdmodule (Pixel, Knoten, Kollision)", px_b2 == 0 and live_b2 == 0 and not blocked(house["wall"]) and module_nodes() == 0, "")
	# ---------------- Gegenrichtung: Haus in (1, 0)
	var h2 := flat_site(w.terrain.find_spawn())
	var house2 := build_house(h2)
	var hp2 := Vector3(h2.x, house2["y"], h2.y)
	var n_b: int = w.builder.pieces.size()
	var ids2 := []
	mark(w.builder, ids2)
	ids2.erase(w.builder.get_instance_id())
	var dir2 := Vector2(hp.x - hp2.x, hp.z - hp2.z).normalized() if Vector2(hp.x - hp2.x, hp.z - hp2.z).length() > 1.0 else Vector2(0.6, 0.8)
	aim_at(hp2, dir2)
	var px2_b := await marked_px()
	print("METRIC (1,0) eigenes Haus bei (%.0f, %.1f, %.0f): %d Module, Hauspixel %d, Kollision %s" % [hp2.x, hp2.y, hp2.z, n_b, px2_b, str(blocked(house2["wall"]))])
	check("Gegenrichtung, Ausgangslage: Haus in (1, 0) steht und ist zu sehen", n_b > 0 and px2_b > 2000 and blocked(house2["wall"]), "%d px" % px2_b)
	await switch_to(Vector2i.ZERO)
	aim_at(hp2, dir2)
	var px2_a := await marked_px()
	print("METRIC (0,0) an der Stelle des Hauses aus (1,0): Hauspixel %d, ueberlebende Knoten %d, Kollision %s, Module %d (Soll %d)" % [px2_a, alive(ids2), str(blocked(house2["wall"])), w.builder.pieces.size(), n_home])
	check("Gegenrichtung: das Haus aus (1, 0) erscheint nicht in der Heimat (0 Pixel, 0 Knoten, 0 Kollision)", px2_a == 0 and alive(ids2) == 0 and not blocked(house2["wall"]) and w.builder.pieces.size() == n_home, "%d px" % px2_a)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
