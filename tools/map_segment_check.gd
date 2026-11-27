extends SceneTree

## T185: Karte ohne falschen "Rand der Welt" (Seed 1337, kleine Welt: Segmentabstand 4,1 km, Gitter -2..+2).
## In (0,0) an der Kante zu (1,0): 0 Schraffur-Pixel im Kartenbild, "Rand der Welt" nicht sichtbar, Randlinie nicht im Bild; Meer dort unschraffiert.
## Echt hinueber nach (1,0): gleicher Massstab (px/m bei 1x und in der Uebersicht), die Uebersicht zeigt das neue Landquadrat und die alte Insel als
## blassen Umriss. Weiter nach (2,0), Spieler vor der wahren Aussengrenze (Gitterende): Schraffur und "Rand der Welt" sind da (Gegenprobe).
## Aufdeckung unveraendert: im Landquadrat ist das Bild mit Segmentgrenzen pixelgleich zum Bild mit der alten Grenze (Landquadrat).
## Render 137_karte_archipel (Karte an der Kante (0,0)/(1,0) mit dem Nachbarumriss).
var fails := 0
var w: Node
var mv: MapView

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func sea_at(x: float, z: float) -> void:
	w.player.position = Vector3(x, w.terrain.water_level - 0.6, z)
	w.player.velocity = Vector3.ZERO
	await frames(3)

func wait_switch(n: int, max_s := 150.0) -> void:
	var t0 := Time.get_ticks_msec()
	while w.segments.switches < n and Time.get_ticks_msec() - t0 < max_s * 1000.0:
		await process_frame

## Karte offen bei 1x (oder Zoom z), frisch gerechnet; Zahl der Schraffur-Pixel im Kartenbild, Etikett sichtbar, Randlinie im Bild.
## Farbgleich bis auf die 8-Bit-Rundung des Kartenbilds.
static func same_col(a: Color, b: Color) -> bool:
	return absf(a.r - b.r) < 0.006 and absf(a.g - b.g) < 0.006 and absf(a.b - b.b) < 0.006

## `look` = Weltpunkt, auf den die Kartenmitte gelegt wird (wie Verschieben mit den Pfeiltasten; die Karte haelt den Spieler weiter im Bild).
func map_state(z := 1.0, look := Vector2.INF) -> Dictionary:
	if not mv.is_open:
		mv.open()
	mv.set_zoom(z)
	if look != Vector2.INF:
		mv.center = look
	mv.keep_player_in_view()
	if z < 0.99:   # Uebersicht: die Nachbarmasken rechnet ein Thread - warten, bis alle acht da sind
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 60000:
			var ready := true
			for di in range(-1, 2):
				for dj in range(-1, 2):
					if (di != 0 or dj != 0) and w.segments.outline_mask(w.segments.cur + Vector2i(di, dj)).is_empty() and w.segments._in_grid(w.segments.cur + Vector2i(di, dj)):
						ready = false
			if ready:
				break
			await frames(5)
	mv.refresh()
	await frames(3)
	var img: Image = (mv._tex.texture as ImageTexture).get_image()
	var hatch := 0
	for y in img.get_height():
		for x in img.get_width():
			if same_col(img.get_pixel(x, y), ExploreMap.HATCH):
				hatch += 1
	var lim := mv.limits()
	var a := mv.world_to_view(lim.position.x, lim.position.y)
	var b := mv.world_to_view(lim.end.x, lim.end.y)
	var line_in := false
	for v in [a.x, b.x, a.y, b.y]:
		if v >= 0.0 and v <= MapView.VIEW:
			line_in = true
	return {"hatch": hatch, "label": mv._edge_label.visible, "line": line_in, "ppm": mv.px_per_m(), "img": img, "outline": mv.outline_px, "dbg": "Mitte %s, Spieler px %s, Grenze px %s..%s" % [str(mv.center.snapped(Vector2.ONE)), str(mv.player_px().snapped(Vector2.ONE)), str(a.snapped(Vector2.ONE)), str(b.snapped(Vector2.ONE))]}

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	mv = w.map_view
	var sg: Segments = w.segments
	var sp := sg.spacing
	var half: float = w.explore_map.size_m * 0.5
	print("INFO Segmentabstand %.0f m, Landquadrat +-%.0f m, Gitter -%d..+%d" % [sp, half, Segments.MAX_IJ, Segments.MAX_IJ])
	# --- Aufdeckung unveraendert: Landquadrat mit Segmentgrenzen = mit alter Grenze
	var em: ExploreMap = w.explore_map
	var reg_new := em.render_region(w.terrain, Vector2.ZERO, w.explore_map.size_m * 1.2, 240, [], sg.local_limits())
	var reg_old := em.render_region(w.terrain, Vector2.ZERO, w.explore_map.size_m * 1.2, 240, [])
	var same := 0
	var inside := 0
	var hatch_old := 0
	var hatch_new := 0
	for y in 240:
		for x in 240:
			var wx: float = ((x + 0.5) / 240.0 - 0.5) * w.explore_map.size_m * 1.2
			var wz: float = ((y + 0.5) / 240.0 - 0.5) * w.explore_map.size_m * 1.2
			if absf(wx) <= half and absf(wz) <= half:
				inside += 1
				if reg_new.get_pixel(x, y) == reg_old.get_pixel(x, y):
					same += 1
			elif same_col(reg_old.get_pixel(x, y), ExploreMap.HATCH):
				hatch_old += 1
			if same_col(reg_new.get_pixel(x, y), ExploreMap.HATCH):
				hatch_new += 1
	print("METRIC aufdeckung: Landquadrat %d von %d Pixeln gleich; Meer ums Landquadrat schraffiert: alte Grenze %d Pixel, mit Segmentgitter %d" % [same, inside, hatch_old, hatch_new])
	check("Aufdeckung unveraendert (Landquadrat pixelgleich), Meer um die Insel jetzt unschraffiert (vorher schraffiert)", same == inside and inside > 0 and hatch_old > 0 and hatch_new == 0, "%d/%d, %d -> %d" % [same, inside, hatch_old, hatch_new])
	# --- (0,0) an der Kante zu (1,0)
	await sea_at(sp * 0.5 - 150.0, 0.0)
	var s0 := await map_state(1.0, Vector2(sp * 0.5, 0.0))   # Kartenmitte auf der Kante (0,0)/(1,0)
	print("METRIC (0,0) an der Kante zu (1,0) (Spieler bei x %.0f, Kante %.0f): Schraffur %d Pixel, 'Rand der Welt' sichtbar %s, Randlinie im Bild %s, Nachbarumriss %d Zellen, %.4f px/m" % [w.player.position.x, sp * 0.5, s0["hatch"], str(s0["label"]), str(s0["line"]), s0["outline"], s0["ppm"]])
	check("(0,0) an der Kante zu (1,0): 0 Schraffur-Pixel, kein 'Rand der Welt', keine Randlinie", s0["hatch"] == 0 and not s0["label"] and not s0["line"], "%d Pixel" % s0["hatch"])
	var ov0 := await map_state(mv.overview_zoom())
	await frames(4)
	for i in 3:
		await RenderingServer.frame_post_draw
	var shot_ov := root.get_viewport().get_texture().get_image().get_region(Rect2i(Vector2i(mv._frame_pos), Vector2i(MapView.VIEW, MapView.VIEW)))
	mv.close()
	print("METRIC (0,0) Uebersicht: Nachbarumrisse %d Zellen, Schraffur %d Pixel, %s" % [ov0["outline"], ov0["hatch"], ov0["dbg"]])
	check("(0,0) Uebersicht: Nachbarfelder als blasse Umrisse, Meer ohne Schraffur", ov0["outline"] > 0 and ov0["hatch"] == 0, "%d Zellen, %d Pixel" % [ov0["outline"], ov0["hatch"]])
	# --- hinueber nach (1,0)
	w.player.position = Vector3(sp * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	await wait_switch(1)
	await frames(5)
	await sea_at(-sp * 0.5 + 150.0, 0.0)
	var s1 := await map_state(1.0, Vector2(-sp * 0.5, 0.0))   # Kanten-Mitte (1,0)/(0,0)
	var ov1 := await map_state(mv.overview_zoom())
	# in der Uebersicht: das neue Landquadrat (verdeckt oder aufgedeckt, keine Schraffur) und die alte Insel als Umriss
	var hidden_land := 0
	var im1: Image = ov1["img"]
	for y in im1.get_height():
		for x in im1.get_width():
			var wp := mv.view_to_world(Vector2(x + 0.5, y + 0.5) * float(MapView.VIEW) / im1.get_width())
			if absf(wp.x) <= half and absf(wp.y) <= half and same_col(im1.get_pixel(x, y), ExploreMap.HIDDEN):
				hidden_land += 1
	mv.close()
	print("METRIC (1,0) nach dem Uebersetzen (Segment %s): an der Kante zu (0,0) Schraffur %d, Etikett %s, Randlinie %s; Massstab 1x %.4f px/m (vorher %.4f), Uebersicht %.5f (vorher %.5f); Uebersicht: neues Landquadrat %d Pixel, Umriss der alten Insel %d Zellen" % [sg.key_of(sg.cur), s1["hatch"], str(s1["label"]), str(s1["line"]), s1["ppm"], s0["ppm"], ov1["ppm"], ov0["ppm"], hidden_land, ov1["outline"]])
	check("Nach dem Uebersetzen: gleicher Massstab, neue Insel im Bild, alte als Umriss, an der Kante zu (0,0) kein Rand", sg.cur == Vector2i(1, 0) and is_equal_approx(s1["ppm"], s0["ppm"]) and is_equal_approx(ov1["ppm"], ov0["ppm"]) and hidden_land > 0 and ov1["outline"] > 0 and s1["hatch"] == 0 and not s1["label"], "")
	# --- weiter nach (2,0): wahre Aussengrenze bei lokal x = +0,5 Abstand
	w.player.position = Vector3(sp * 0.5 + 450.0, w.terrain.water_level - 0.6, 0.0)
	await wait_switch(2)
	await frames(5)
	await sea_at(sp * 0.5 - 150.0, 0.0)
	var s2 := await map_state(1.0, Vector2(sp * 0.5, 0.0))   # Kartenmitte auf der wahren Aussengrenze
	await frames(4)
	for i in 3:
		await RenderingServer.frame_post_draw
	var shot_edge := root.get_viewport().get_texture().get_image().get_region(Rect2i(Vector2i(mv._frame_pos), Vector2i(MapView.VIEW, MapView.VIEW)))
	mv.close()
	# Render 137: links die Uebersicht in (0,0) (Insel, Nachbarumrisse, Meer ohne Schraffur), rechts (2,0) an der wahren Aussengrenze (Schraffur, Rand der Welt)
	var out := Image.create(1040, 532, false, Image.FORMAT_RGBA8)
	out.fill(Color(0.05, 0.05, 0.07))
	shot_ov.convert(Image.FORMAT_RGBA8)
	shot_edge.convert(Image.FORMAT_RGBA8)
	out.blit_rect(shot_ov, Rect2i(0, 0, MapView.VIEW, MapView.VIEW), Vector2i(8, 10))
	out.blit_rect(shot_edge, Rect2i(0, 0, MapView.VIEW, MapView.VIEW), Vector2i(520, 10))
	out.save_png(ProjectSettings.globalize_path("res://renders/137_karte_archipel.png"))
	print("INFO Render renders/137_karte_archipel.png (links: Uebersicht in (0,0) mit Nachbarumrissen, Meer offen; rechts: (2,0) an der wahren Aussengrenze)")
	print("METRIC (2,0) vor der Aussengrenze (Segment %s, Grenze bei x %.0f): Schraffur %d Pixel, 'Rand der Welt' sichtbar %s, Randlinie im Bild %s (%s)" % [sg.key_of(sg.cur), mv.limits().end.x, s2["hatch"], str(s2["label"]), str(s2["line"]), s2["dbg"]])
	check("Gegenprobe (2,0) an der wahren Aussengrenze: Schraffur und 'Rand der Welt' vorhanden", sg.cur == Vector2i(2, 0) and s2["hatch"] > 0 and s2["label"] and s2["line"], "%d Pixel" % s2["hatch"])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
