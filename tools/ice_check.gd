extends SceneTree

## T175: Wintereis in der echten Welt (Seed 1337, kleine Welt - die 10-km-Welt hat keine Binnenseen). Jahreszeit ueber weather.force_season (Zeit steht).
## Zufrieren bei 10,5 und Auftauen bei 12,0: Pixelprobe der Seeflaeche (feste Kamera) bei 10,49 / 10,51 / 11,99 / 12,00. Begehbar: Spieler steht auf dem Eis, schwimmt
## nicht. Rutschen: volle Gehgeschwindigkeit, Taste los -> 2,0..3,0 m; aus dem Stand 0,0 m; Drehen traege. Kein Kaelteschaden: 30 s auf dem Eis Herzen unveraendert,
## Gegenprobe 30 s im offenen See im Winter (9,5) kostet Herzen. Meer bleibt offen. Pony: Aufsteigen auf dem Eis abgelehnt, Reiten aufs Eis gesperrt (Meldung).
## Render 127_eis (vorher offen / zugefroren mit Bruchlinie / Blick vom Eis).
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

## Jahrestag stellen und die Welt ein paar Bilder laufen lassen (sie wendet den Eiszustand an).
func season(sd: float) -> void:
	w.weather.force_season(sd)
	await frames(3)

## Mittlere Farbe und Anteil "eisfarbener" Pixel (hell, kaum gesaettigt) im Bildausschnitt r.
static func probe(img: Image, r: Rect2i) -> Dictionary:
	var sum := Color(0, 0, 0)
	var icy := 0
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var c := img.get_pixel(x, y)
			sum += c
			n += 1
			if c.get_luminance() > 0.62 and c.s < 0.22:
				icy += 1
	return {"col": sum / n, "icy": float(icy) / n}

func _initialize() -> void:
	ToolGuard.watch(self, 500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var pl: PlayerController = w.player
	pl.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w._hud_layer.visible = false
	w.hand.visible = false
	var f: HeightField = w.terrain
	# groesster See und darin der Punkt mit dem meisten Eis ringsum (Laufbahn fuer die Rutschprobe)
	var lakes: Array = f.lake_map.lakes
	var big := 0
	for k in lakes.size():
		if float(lakes[k]["area"]) > float(lakes[big]["area"]):
			big = k
	var level: float = lakes[big]["level"]
	var n := f.config.resolution
	var best := Vector2.ZERO
	var best_run := -1.0
	var best_dir := Vector2.RIGHT
	var cells: PackedInt32Array = lakes[big]["cells"]
	for ci in range(0, cells.size(), maxi(1, cells.size() / 400)):
		var c: int = cells[ci]
		var p := Vector2((c % n - n * 0.5) * f.cell, (c / n - n * 0.5) * f.cell)
		for a in 8:
			var d := Vector2.from_angle(a * TAU / 8.0)
			var run := 0.0
			while run < 40.0 and f.lake_map.lake_id[clampi(roundi((p.y + d.y * run) / f.cell + n * 0.5), 0, n - 1) * n + clampi(roundi((p.x + d.x * run) / f.cell + n * 0.5), 0, n - 1)] == big:
				run += 1.0
			if run > best_run:
				best_run = run
				best = p
				best_dir = d
	print("INFO See %d: Flaeche %.0f m2, Spiegel %.1f m; Laufbahn %.0f m ab (%.0f, %.0f)" % [big, lakes[big]["area"], level, best_run, best.x, best.y])
	# --- Zufrieren und Auftauen: Pixelprobe mit fester Kamera ueber der Laufbahn
	var cam := Camera3D.new()
	w.add_child(cam)
	var mid := best + best_dir * best_run * 0.5
	cam.look_at_from_position(Vector3(mid.x - best_dir.x * 14.0, level + 9.0, mid.y - best_dir.y * 14.0), Vector3(mid.x, level, mid.y))
	cam.current = true
	var r := Rect2i(440, 300, 400, 220)
	var rows := []
	var shots := {}
	for sd in [10.49, 10.51, 11.99, 12.0]:
		await season(sd)
		var img := await shot()
		var pr := probe(img, r)
		shots[sd] = img
		rows.append([sd, f.lakes_frozen, pr["icy"], pr["col"]])
		print("METRIC jahrestag %.2f: zugefroren %s, Eisanteil der Seeflaeche %.0f %%, Farbe %s" % [sd, str(f.lakes_frozen), pr["icy"] * 100.0, str(pr["col"])])
	check("Zufrieren bei 10,5: 10,49 offen, 10,51 Eis (Pixelprobe der Seeflaeche)", not rows[0][1] and rows[1][1] and rows[0][2] < 0.2 and rows[1][2] > 0.6, "%.0f %% -> %.0f %%" % [rows[0][2] * 100.0, rows[1][2] * 100.0])
	check("Auftauen bei 12,0: 11,99 Eis, 12,00 offen (Pixelprobe)", rows[2][1] and not rows[3][1] and rows[2][2] > 0.6 and rows[3][2] < 0.2, "%.0f %% -> %.0f %%" % [rows[2][2] * 100.0, rows[3][2] * 100.0])
	# --- Begehbar und Rutschen
	await season(10.8)
	cam.current = false
	pl.camera.current = true
	var start := best + best_dir * 2.0
	pl.position = Vector3(start.x, level, start.y)
	pl.velocity = Vector3.ZERO
	pl.yaw = atan2(-best_dir.x, -best_dir.y)
	pl.rotation.y = pl.yaw
	var dt := 1.0 / 60.0
	for k in 60:   # 1 s stehen: aus dem Stand
		pl.step(dt, Vector2.ZERO, false, false)
	var still := Vector2(pl.position.x, pl.position.z).distance_to(start)
	var stand_y := pl.position.y
	check("Eis traegt: der Spieler steht auf dem Eis (Hoehe = Seespiegel), schwimmt nicht", pl.on_ice and not pl.swimming and not pl.in_water and absf(stand_y - level) < 0.01, "y %.2f, Spiegel %.2f, schwimmt %s" % [stand_y, level, str(pl.swimming)])
	var t_full := -1.0
	for k in 150:   # 2,5 s volles Gehtempo
		pl.step(dt, Vector2(0, 1), false, false)
		if t_full < 0.0 and Vector2(pl.velocity.x, pl.velocity.z).length() >= PlayerController.WALK_SPEED - 0.01:
			t_full = k * dt
	var v_rel := Vector2(pl.velocity.x, pl.velocity.z).length()
	var rel := Vector2(pl.position.x, pl.position.z)
	var slide_t := 0.0
	for k in 300:
		pl.step(dt, Vector2.ZERO, false, false)
		if Vector2(pl.velocity.x, pl.velocity.z).length() < 1e-4:
			break
		slide_t += dt
	var slide := Vector2(pl.position.x, pl.position.z).distance_to(rel)
	# Drehen traege: 90 Grad Richtungswechsel bei vollem Tempo - nach 0,3 s laeuft man noch ueberwiegend in die alte Richtung
	for k in 90:
		pl.step(dt, Vector2(0, 1), false, false)
	var dir0 := Vector2(pl.velocity.x, pl.velocity.z).normalized()
	for k in 18:
		pl.step(dt, Vector2(1, 0), false, false)
	var turn := rad_to_deg(dir0.angle_to(Vector2(pl.velocity.x, pl.velocity.z).normalized()))
	print("METRIC rutschen: volles Gehtempo %.2f m/s nach %.2f s erreicht, Taste los -> %.2f m in %.2f s; aus dem Stand %.3f m; Richtungswechsel 90 Grad nach 0,3 s erst %.0f Grad" % [v_rel, t_full, slide, slide_t, still, absf(turn)])
	check("Rutschen beim Loslassen 2,0..3,0 m bei vollem Gehtempo", v_rel >= PlayerController.WALK_SPEED - 0.05 and slide >= 2.0 and slide <= 3.0, "%.2f m" % slide)
	check("Aus dem Stand 0,0 m", still < 0.001, "%.3f m" % still)
	check("Drehen ist traege (nach 0,3 s < 60 Grad der 90 Grad)", absf(turn) < 60.0, "%.0f Grad" % absf(turn))
	# --- kein Kaelteschaden auf dem Eis, Gegenprobe im offenen See
	var vit: Vitals = w.vitals
	vit.restore()
	pl.position = Vector3(mid.x, level, mid.y)
	pl.velocity = Vector3.ZERO
	var h0: int = vit.hearts
	for k in 300:
		pl.step(0.1, Vector2.ZERO, false, false)
		w.cold.advance(0.1)
	var h_ice: int = vit.hearts
	await season(9.5)   # Winter, See noch offen
	vit.restore()
	pl.position = Vector3(mid.x, level - 1.0, mid.y)
	pl.velocity = Vector3.ZERO
	var h1: int = vit.hearts
	for k in 300:
		pl.step(0.1, Vector2.ZERO, false, false)
		w.cold.advance(0.1)
	var h_water: int = vit.hearts
	print("METRIC kaelte: 30 s auf dem Eis %d -> %d Herzen (Winter, %s); Gegenprobe 30 s im offenen See %d -> %d (schwimmt %s, Winter %s)" % [h0, h_ice, Seasons.season_name(10.8), h1, h_water, str(pl.swimming), str(w.cold.is_winter())])
	check("Kein Kaelteschaden auf dem Eis (Herzen nach 30 s unveraendert), Gegenprobe offenes Wasser kostet Herzen", h_ice == h0 and h_water < h1, "%d -> %d / %d -> %d" % [h0, h_ice, h1, h_water])
	vit.restore()
	# --- Meer bleibt offen
	await season(10.8)
	var sea := Vector2.ZERO
	var half := f.config.size_m * 0.5 - 20.0
	for k in 200:
		var q := Vector2(randf_range(-half, half), randf_range(-half, half))
		if f.lake_map.lake_id[clampi(roundi(q.y / f.cell + n * 0.5), 0, n - 1) * n + clampi(roundi(q.x / f.cell + n * 0.5), 0, n - 1)] < 0 and f.water_level - f.height_at(q.x, q.y) > 4.0:
			sea = q
			break
	pl.position = Vector3(sea.x, f.water_level - 1.0, sea.y)
	pl.velocity = Vector3.ZERO
	for k in 30:
		pl.step(dt, Vector2.ZERO, false, false)
	var sea_mat: Material = w.water.material_override
	print("METRIC meer bei 10,8: Eis dort %s, Spieler schwimmt %s, Meer-Material %s" % [str(f.ice_at(sea.x, sea.y) > -INF), str(pl.swimming), sea_mat.resource_path if sea_mat.resource_path != "" else (sea_mat as ShaderMaterial).shader.resource_path])
	check("Meer bleibt offen (kein Eis, man schwimmt, Wasser-Material)", f.ice_at(sea.x, sea.y) == -INF and pl.swimming and (sea_mat as ShaderMaterial).shader.resource_path.ends_with("water.gdshader"), "")
	# --- Pony
	var po: Ponies = w.ponies
	po.list[0]["rideable"] = true
	po.list[0]["feeds"] = Ponies.FEED_MAX
	pl.position = Vector3(mid.x, level, mid.y)
	var on_ice_msg: String = po.mount_block(0)
	var shore := Vector2(po.list[0]["pos"].x, po.list[0]["pos"].z)
	pl.position = Vector3(shore.x + 1.0, f.height_at(shore.x + 1.0, shore.y), shore.y)
	var shore_msg: String = po.mount_block(0)
	var got := []
	pl.notice.connect(func(t): got.append(t))
	pl._ice_note_t = -100.0
	var blocked: bool = pl._pony_blocked(mid.x, mid.y)
	print("METRIC pony: Aufsteigen auf dem Eis -> '%s', am Land -> '%s'; Reiten aufs Eis gesperrt %s, Meldung %s" % [on_ice_msg, shore_msg, str(blocked), str(got)])
	check("Pony: auf dem Eis kein Aufsteigen, Reiten aufs Eis gesperrt, Meldung 'Das Pony traut dem Eis nicht'; am Land erlaubt", on_ice_msg == Ponies.ICE_REFUSE and shore_msg == "" and blocked and got.has("Das Pony traut dem Eis nicht"), "")
	# --- Render 127: vorher offen, zugefroren (gleiche Kamera), Blick vom Eis
	w.finds.visible = false   # Banner "Eiskaltes Wasser!" aus der Gegenprobe gehoert nicht ins Bild
	var edge: MeshInstance3D = w.lakes_node.get_node_or_null("IceEdge")
	var edge_tris: int = (edge.mesh.surface_get_array_len(0) / 3) if edge != null and edge.mesh.get_surface_count() > 0 else 0
	var lake_tris := 0
	for mi in w.lakes_node.get_children():
		if mi.name.begins_with("Lake"):
			lake_tris += (mi as MeshInstance3D).mesh.surface_get_array_index_len(0) / 3
	print("METRIC bruchlinie: %d Dreiecke (2 je Randkante) bei %d Dreiecken Seeflaeche" % [edge_tris, lake_tris])
	check("Bruchlinie nur an der Uferkante (deutlich weniger Kanten als die Seeflaeche Dreiecke hat)", edge_tris > 0 and edge_tris < lake_tris, "%d / %d" % [edge_tris, lake_tris])
	pl.position = Vector3(start.x, level, start.y)
	pl.yaw = atan2(best_dir.x, best_dir.y)   # Blick zurueck zum Ufer
	pl.rotation.y = pl.yaw
	pl.pitch = -0.12
	pl.camera.rotation.x = pl.pitch
	await frames(2)
	var fp := await shot()
	var out := Image.create(1290, 300, false, Image.FORMAT_RGB8)
	var parts := [shots[10.49], shots[10.51], fp]
	for k in 3:
		var im: Image = (parts[k] as Image).duplicate()
		im.convert(Image.FORMAT_RGB8)
		im.resize(426, 240, Image.INTERPOLATE_BILINEAR)
		out.blit_rect(im, Rect2i(0, 0, 426, 240), Vector2i(5 + k * 428, 30))
	out.save_png(ProjectSettings.globalize_path("res://renders/127_eis.png"))
	print("INFO Render renders/127_eis.png (Jahrestag 10,49 offen, 10,51 zugefroren, Blick vom Eis zum Ufer)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
