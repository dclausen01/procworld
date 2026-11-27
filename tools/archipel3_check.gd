extends SceneTree

## T174 Etappe 3 (ohne Koop-Teil, der steht in segment_group_check): Segelboot, Spielstand-Format, Karte. Kleine Welt, Seed 1337.
## Segelboot: Ruderboot im Gepaeck + 3 Faser + 2 Holz (Knopf im Tab-Gepaeck) -> Segel; 1,5 km Meer geradeaus in 167 s +-10 (Gegenprobe Ruderboot 5 m/s);
## Segel sichtbar (Pixelprobe, Render 125_segelboot).
## Spielstand: Modul in A, hinueber nach B, Modul und Fundstueck in B, speichern (Version 3: Heimat oben, B unter segments), neu laden -> der Spieler steht
## in B mit dem Modul aus B; zurueck nach A -> Modul aus A da. Alter Spielstand (Version 2) laedt unveraendert in die Heimat.
## Karte: Archipel-Uebersicht (Mausrad raus) zeigt die acht Nachbarn als blasse Umrisse (Pixelprobe), dort keine Aufdeckung (keine Gelaendefarben).
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func new_world(pending := {}) -> Node:
	var nw = load("res://scenes/world.tscn").instantiate()
	nw.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not pending.is_empty():
		nw.pending_save = pending
	root.add_child(nw)
	if not await ToolGuard.await_world(self, nw):
		return nw
	nw.player.set_physics_process(false)
	nw.time_of_day.hours_per_second = 0.0
	nw.time_of_day.hour = 12.0
	nw.finds.visible = false
	return nw

func wait_switch(n: int, max_s := 120.0) -> void:
	var t0 := Time.get_ticks_msec()
	while w.segments.switches < n and Time.get_ticks_msec() - t0 < max_s * 1000.0:
		await process_frame

func sea_at(x: float, z: float) -> void:
	w.player.position = Vector3(x, w.terrain.water_level - 0.6, z)
	w.player.velocity = Vector3.ZERO
	await frames(3)

## Zeile z, auf der das Meer ab der Landkante nach Osten 1,6 km frei ist (keine Insel im Weg).
func open_line() -> float:
	var half: float = w.terrain.config.size_m * 0.5
	for k in 40:
		var z := (k / 2) * 60.0 * (1 if k % 2 == 0 else -1)
		var ok := true
		var x := half + 10.0
		while x < half + 1610.0:
			if w.terrain.height_at(x, z) > w.terrain.water_level - 1.0:
				ok = false
				break
			x += 20.0
		if ok:
			return z
	return 0.0

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = await new_world()
	var half: float = w.terrain.config.size_m * 0.5
	# ================= Segelboot =================
	var bo: Boats = w.boats
	bo.carried = 901
	w.inventory.items = {&"fiber": 3, &"wood": 2}
	w.ui.open_panel()
	await frames(4)
	var sbtn: Button = w.ui._panel.find_child("LuggageBtn_sail", true, false) as Button
	var had_btn := sbtn != null and not sbtn.disabled and sbtn.text.begins_with("Segel anbringen")
	if sbtn != null:
		sbtn.pressed.emit()
	await frames(4)
	var lab_seg: Node = w.ui._panel.find_child("Luggage_boat", true, false)
	var lab_text := ""
	if lab_seg != null:
		for c in lab_seg.find_children("*", "Label", true, false):   # T182: Name steht in der Zeile (verschachtelt)
			if (c as Label).text in ["Boot", "Segelboot"]:
				lab_text = (c as Label).text
	w.ui.close_panel()
	print("METRIC segel: Knopf '%s' da %s; danach Segel %s, Faser %d, Holz %d, Gepaeck '%s'" % [sbtn.text if sbtn != null else "-", str(had_btn), str(bo.has_sail(901)), w.inventory.count(&"fiber"), w.inventory.count(&"wood"), lab_text])
	check("Segel im Gepaeck: Ruderboot + 3 Faser + 2 Holz ergibt ein Segelboot", had_btn and bo.has_sail(901) and w.inventory.count(&"fiber") == 0 and w.inventory.count(&"wood") == 0 and lab_text == "Segelboot", "")
	var zl := open_line()
	var x0 := half + 10.0
	bo.carried = -1
	bo.add(901, Vector3(x0, w.terrain.water_level, zl), -PI * 0.5)
	var pl: PlayerController = w.player
	pl.position = Vector3(x0 - 1.0, w.terrain.water_level - 0.5, zl)   # neben dem Boot (Einsteigen nur in Reichweite)
	bo.board(901)
	check("Ins Segelboot eingestiegen", pl.riding == 901, "riding %d" % pl.riding)
	pl.yaw = -PI * 0.5
	pl.rotation.y = pl.yaw
	var dt := 1.0 / 60.0
	var t := 0.0
	while bo.by_uid(901)["pos"].x < x0 + 1500.0 and t < 400.0:
		pl.step(dt, Vector2(0, 1), false, false)
		t += dt
	var x_end: float = bo.by_uid(901)["pos"].x
	# Gegenprobe Ruderboot: 30 s ohne Segel
	bo.sails.erase(901)
	var xr0: float = bo.by_uid(901)["pos"].x
	for k in 1800:
		pl.step(dt, Vector2(0, 1), false, false)
	var v_row: float = (bo.by_uid(901)["pos"].x - xr0) / 30.0
	bo.sails[901] = true
	print("METRIC ueberfahrt: 1,5 km Meer (Zeile z = %.0f) mit Segel in %.1f s (%.2f m/s); Gegenprobe Ruderboot %.2f m/s -> 1,5 km in %.0f s" % [zl, t, 1500.0 / t, v_row, 1500.0 / maxf(v_row, 0.01)])
	check("Ueberfahrt 1,5 km mit dem Segelboot in 167 s +-10", x_end >= x0 + 1500.0 and absf(t - 167.0) <= 10.0, "%.1f s" % t)
	check("Gegenprobe: ohne Segel rudert das Boot 5 m/s", absf(v_row - Boats.ROW_SPEED) < 0.05, "%.2f m/s" % v_row)
	# Segel sichtbar + Render 125
	pl.riding = -1
	var bp: Vector3 = bo.by_uid(901)["pos"]
	var cam := Camera3D.new()
	w.add_child(cam)
	cam.look_at_from_position(bp + Vector3(7.0, 3.0, 6.0), bp + Vector3(0, 1.4, 0))
	cam.current = true
	w._hud_layer.visible = false
	var rig: Node3D = bo._nodes[901].get_node_or_null("Sail")
	var img_sail := await shot()
	var px_sail := 0
	if rig != null:
		rig.visible = false
		var img_no := await shot()
		rig.visible = true
		for y in range(0, img_sail.get_height(), 2):
			for x in range(0, img_sail.get_width(), 2):
				var a := img_sail.get_pixel(x, y)
				var b := img_no.get_pixel(x, y)
				if absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > 0.1:
					px_sail += 4
	print("METRIC segel sichtbar: Mast/Baum/Tuch-Knoten %s, %d Pixel" % [str(rig != null), px_sail])
	check("Segel sichtbar (Pixelprobe Segel an/aus)", rig != null and px_sail > 2000, "%d Pixel" % px_sail)
	img_sail.save_png(ProjectSettings.globalize_path("res://renders/125_segelboot.png"))
	cam.queue_free()
	w.player.camera.current = true
	w._hud_layer.visible = true
	bo.remove(901)
	bo.sails.erase(901)
	# ================= Spielstand =================
	var sg: Segments = w.segments
	var sp: Vector2 = w.terrain.find_spawn()
	pl.place_at(sp.x, sp.y)
	w.inventory.items = {&"wood": 40}
	var uid_a: int = w.builder.place(&"floor", Vector3(sp.x + 6.0, w.terrain.height_at(sp.x + 6.0, sp.y), sp.y), 0)
	await sea_at(sg.spacing * 0.5 + 450.0, 0.0)
	await wait_switch(1)
	var sb: Vector2 = w.terrain.find_spawn()
	pl.place_at(sb.x, sb.y)
	w.inventory.items = {&"wood": 40}
	var uid_b: int = w.builder.place(&"floor", Vector3(sb.x + 6.0, w.terrain.height_at(sb.x + 6.0, sb.y), sb.y), 0)
	var site_b := {}
	for s in w.ruins.all_sites():
		if s["fund"] != &"" and not w.pois.is_looted(s["id"]):
			site_b = s
			break
	var took_b: StringName = w.pois.try_loot(site_b["relic"]) if not site_b.is_empty() else &""
	var pos_b: Vector3 = pl.position
	var ok_save: bool = w.save_game(false)
	var parsed := Savegame.read(w._local_save_path())
	var d: Dictionary = parsed["data"] if parsed["ok"] else {}
	var segs: Dictionary = d.get("segments", {})
	var top_uids: Array = (d.get("builder", {}).get("pieces", []) as Array).map(func(p): return int(p["uid"]))
	var b_entry: Dictionary = segs.get("1_0", {})
	var b_uids: Array = (b_entry.get("module", {}).get("pieces", []) as Array).map(func(p): return int(p["uid"]))
	print("METRIC spielstand: Version %d, segment %s, oben (Heimat) Module %s, segments %s, 1_0: seed %d, Module %s, funde %s" % [int(d.get("version", -1)), str(d.get("segment")), str(top_uids), str(segs.keys()), int(b_entry.get("seed", -1)), str(b_uids), str(b_entry.get("funde", []))])
	var seg_saved: Array = (d.get("segment", []) as Array).map(func(v): return int(v))   # JSON liefert Gleitkomma
	check("Spielstand Version 3: Spieler in 1_0, Heimat-Module oben, B unter segments (seed, module, funde, poi)", ok_save and int(d.get("version", -1)) == 3 and seg_saved == [1, 0] and top_uids == [uid_a] and b_uids == [uid_b] and int(b_entry.get("seed", -1)) == Segments.segment_seed(1337, 1, 0) and (b_entry.get("funde", []) as Array).has(str(took_b)) and b_entry.has("poi"), "")
	# neu laden
	w.queue_free()
	await frames(3)
	var reparsed := Savegame.parse(Savegame.to_text(d))
	w = await new_world(reparsed["data"])
	sg = w.segments
	pl = w.player
	var b_here: bool = w.builder.piece_by_uid(uid_b).is_empty() == false
	var a_here: bool = w.builder.piece_by_uid(uid_a).is_empty() == false
	var looted_b: bool = w.pois.is_looted(took_b)
	print("METRIC geladen: Segment %s, Seed %d, Spieler bei %s (gespeichert %s), Modul B da %s, Modul A da %s, Fundstueck B genommen %s" % [sg.key_of(sg.cur), w.terrain.config.world_seed, str(pl.position.snapped(Vector3.ONE * 0.1)), str(pos_b.snapped(Vector3.ONE * 0.1)), str(b_here), str(a_here), str(looted_b)])
	check("Neu geladen: der Spieler steht in B (Seed von B), Modul und Fundstueck aus B da, Modul aus A nicht", sg.cur == Vector2i(1, 0) and w.terrain.config.world_seed == Segments.segment_seed(1337, 1, 0) and b_here and not a_here and looted_b and pl.position.distance_to(pos_b) < 0.5, "")
	await sea_at(-sg.spacing * 0.5 - 450.0, 0.0)
	await wait_switch(1)
	var a_back: bool = w.builder.piece_by_uid(uid_a).is_empty() == false
	print("METRIC zurueck nach A: Segment %s, Modul A da %s, Modul B da %s" % [sg.key_of(sg.cur), str(a_back), str(not w.builder.piece_by_uid(uid_b).is_empty())])
	check("Modul in A bleibt nach Hinueber, Speichern/Laden und Zurueck erhalten", sg.cur == Vector2i.ZERO and a_back and w.builder.piece_by_uid(uid_b).is_empty(), "")
	# alter Spielstand (Version 2)
	var old := d.duplicate(true)
	old.erase("segment")
	old.erase("segments")
	old.erase("boat_sails")
	old["version"] = 2
	old["player"]["pos"] = [sp.x, w.terrain.height_at(sp.x, sp.y), sp.y]
	var op := Savegame.parse(Savegame.to_text(old))
	w.queue_free()
	await frames(3)
	w = await new_world(op["data"])
	var old_uids: Array = w.builder.pieces.map(func(p): return int(p["uid"]))
	print("METRIC alter spielstand (v2): gelesen %s, gehoben auf Version %d, segment %s; Segment %s, Module %s, Spieler bei %s" % [str(op["ok"]), int(op["data"].get("version", -1)), str(op["data"].get("segment")), w.segments.key_of(w.segments.cur), str(old_uids), str(w.player.position.snapped(Vector3.ONE * 0.1))])
	check("Alter Spielstand laedt unveraendert in die Heimat (0_0, Module, Position)", op["ok"] and w.segments.cur == Vector2i.ZERO and old_uids == [uid_a] and Vector2(w.player.position.x, w.player.position.z).distance_to(sp) < 0.5, "")
	# ================= Karte =================
	w.pois.funde[&"verwitterte_karte"] = true
	w._hud_layer.visible = true
	w.toggle_map()
	await frames(3)
	var mv: MapView = w.map_view
	mv.zoom_step(-1)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await frames(5)
		var ready := true
		for di in range(-1, 2):
			for dj in range(-1, 2):
				if (di != 0 or dj != 0) and w.segments.outline_mask(Vector2i(di, dj)).is_empty():
					ready = false
		if ready:
			break
	mv.refresh()
	await frames(4)
	var img := await shot()
	var fr := Rect2i(Vector2i(mv._frame_pos), Vector2i(MapView.VIEW, MapView.VIEW))
	var pale := 0
	var terrainish := 0
	var land_half: float = w.config.size_m * 0.5
	for di in range(-1, 2):
		for dj in range(-1, 2):
			if di == 0 and dj == 0:
				continue
			var c: Vector2 = Vector2(di, dj) * float(w.segments.spacing)
			var a := mv.world_to_view(c.x - land_half, c.y - land_half)
			var b := mv.world_to_view(c.x + land_half, c.y + land_half)
			for y in range(int(a.y), int(b.y)):
				for x in range(int(a.x), int(b.x)):
					var px := img.get_pixel(fr.position.x + x, fr.position.y + y)
					if absf(px.r - 0.80) < 0.07 and absf(px.g - 0.83) < 0.07 and absf(px.b - 0.88) < 0.07:
						pale += 1
					if px.g > px.r + 0.08 and px.g > px.b + 0.04:   # Gruen der aufgedeckten Karte (Wiese/Wald)
						terrainish += 1
	print("METRIC karte uebersicht: Zoom %.3f, Umriss-Zellen %d, blasse Umriss-Pixel in den Nachbarfeldern %d, Gelaendefarben dort %d" % [mv.zoom, mv.outline_px, pale, terrainish])
	check("Karte: Archipel-Uebersicht zeigt die Nachbar-Umrisse (Pixelprobe)", mv.zoom < 1.0 and mv.outline_px > 0 and pale > 200, "%d Pixel" % pale)
	check("Karte: dort keine Aufdeckung (keine Gelaendefarben)", terrainish == 0, "%d" % terrainish)
	img.save_png(ProjectSettings.globalize_path("res://renders/125_karte_archipele.png"))
	w.toggle_map()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
