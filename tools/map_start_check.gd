extends SceneTree

## T415: Karte ab Start, Verwitterte Karte = Heimatinsel ganz. Fenster 1280x720 (Xvfb). Eingaben ueber den echten Weg (Input.parse_input_event fuer M).
var fails := 0
const FIXTURE := "res://tools/fixtures/save_2965.json"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key(code: Key) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await frames(4)

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

func diff_px(a: Image, b: Image, r: Rect2i, thr := 0.05) -> int:
	var n := 0
	var rr := r.intersection(Rect2i(0, 0, a.get_width(), a.get_height()))
	for y in range(rr.position.y, rr.end.y):
		for x in range(rr.position.x, rr.end.x):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > thr:
				n += 1
	return n

func rect_px(c: Control) -> Rect2i:
	var t := root.get_final_transform()
	var r := c.get_global_rect()
	return Rect2i(Vector2i(t * r.position), Vector2i(t * r.end - t * r.position))

func open_world(pending := {}) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.pending_save = pending
	w.solo_path = "user://t415_check.json"
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.finds.visible = false
	return w

func tower_relic(w: Node) -> Vector3:
	for site in w.ruins.all_sites():
		if site.get("kind", &"") == &"tower" and site.has("relic"):
			return site["relic"]
	return Vector3.ZERO

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	await teil_neu()
	await teil_alt()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func teil_neu() -> void:
	var w := await open_world()
	if w == null:
		check("Welt startet", false, "")
		return
	await frames(10)
	var em = w.explore_map
	var total := ExploreMap.N * ExploreMap.N
	var sp: Vector3 = w.player.global_position
	var c0 = em.revealed_count()
	var cs = em.size_m / ExploreMap.N
	var far0 := 0
	for j in ExploreMap.N:
		for i in ExploreMap.N:
			var cx = (float(i) + 0.5) * cs - em.size_m * 0.5
			var cz = (float(j) + 0.5) * cs - em.size_m * 0.5
			if em.cells[j * ExploreMap.N + i] != 0 and Vector2(cx - sp.x, cz - sp.z).length() > ExploreMap.REVEAL_R + 1.0:
				far0 += 1
	check("Neue Welt ohne Fund: Karte verfuegbar (has_map), %d Zellen = %.2f %% aufgedeckt (nur der Kreis von %d m um den Start; 0 ausserhalb: %d)" % [c0, 100.0 * c0 / total, int(ExploreMap.REVEAL_R), far0], w.has_map() and c0 > 0 and c0 < total * 0.02 and far0 == 0 and not w.pois.funde.has(&"verwitterte_karte"), "")
	# Minikarte und M im Bild
	var mm: Control = w.minimap
	var with_mm := await shot()
	var mm_vis := mm.visible
	mm.modulate = Color(1, 1, 1, 0)   # visible setzt die Welt jedes Bild selbst
	var without_mm := await shot()
	mm.modulate = Color(1, 1, 1, 1)
	var n_mm := diff_px(with_mm, without_mm, rect_px(mm))
	check("Anzeige 1: Minikarte ab dem ersten Bild sichtbar (visible %s), %d Pixel im Bild (Fenster %dx%d)" % [mm_vis, n_mm, with_mm.get_width(), with_mm.get_height()], mm_vis and n_mm > 800, "")
	var closed := await shot()
	w.ui._flash = ""
	await key(KEY_M)
	var opened := await shot()
	var n_map := diff_px(closed, opened, Rect2i(0, 0, opened.get_width(), opened.get_height()))
	check("Anzeige 2: M oeffnet die Karte ohne Fund (offen %s), %d Pixel Unterschied, kein Sperrhinweis ('%s')" % [w.map_view.is_open, n_map, w.ui._flash], w.map_view.is_open and n_map > 100000 and not ("fehlt" in w.ui._flash), "")
	await key(KEY_M)
	check("M schliesst die Karte wieder", not w.map_view.is_open, "")
	# 200 m laufen
	var path := []
	var x0 := sp.x
	for k in 21:
		var px := clampf(x0 + 10.0 * k, -500.0, 500.0)
		path.append(Vector2(px, sp.z))
		w.player.place_at(px, sp.z)
		await frames(2)
	var c1 = em.revealed_count()
	var off := 0
	for j in ExploreMap.N:
		for i in ExploreMap.N:
			if em.cells[j * ExploreMap.N + i] == 0:
				continue
			var cp := Vector2((float(i) + 0.5) * cs - em.size_m * 0.5, (float(j) + 0.5) * cs - em.size_m * 0.5)
			var near := false
			for q in path:
				if cp.distance_to(q) <= ExploreMap.REVEAL_R + 1.0:
					near = true
					break
			if not near:
				off += 1
	var corners: int = int(em.cells[0]) + int(em.cells[ExploreMap.N - 1]) + int(em.cells[total - ExploreMap.N]) + int(em.cells[total - 1])
	check("Nach 200 m Laufen: %.2f %% -> %.2f %% aufgedeckt (> Start), Zellen ausserhalb der Wegstrecke +-%d m: %d, Eckzellen aufgedeckt: %d" % [100.0 * c0 / total, 100.0 * c1 / total, int(ExploreMap.REVEAL_R), off, corners], c1 > c0 and off == 0 and corners == 0 and c1 < total * 0.1, "")
	# Verwitterte Karte am Turm (echter Spielweg: try_loot)
	var relic := tower_relic(w)
	w.player.place_at(relic.x, relic.z)
	await frames(3)
	var toasts := 0
	var seen_msg := false
	var got: StringName = w.pois.try_loot(relic)
	for i in 40:
		await frames(1)
		var has: bool = "vollstaendig verzeichnet" in w.ui._flash and w.ui._flash_t > 0.0
		if has and not seen_msg:
			toasts += 1
		seen_msg = has
		if i == 3:
			await frames(2)
			var img_on := await shot()
			var msg_txt: String = w.ui._flash
			var lab: Control = w.ui._status
			var rr := rect_px(lab)
			w.ui._flash_t = 0.0
			w.ui._flash = ""
			w.ui._refresh(true)
			var img_off := await shot()
			var n_msg := diff_px(img_on, img_off, Rect2i(rr.position - Vector2i(20, 10), rr.size + Vector2i(40, 30)))
			check("Anzeige 3: Meldung im Bild lesbar: %d Schriftpixel (>= 100), Fenster %dx%d" % [n_msg, img_on.get_width(), img_on.get_height()], n_msg >= 100 and "vollstaendig verzeichnet" in msg_txt, msg_txt)
	var all = em.revealed_count()
	var seg_key: String = w.segments.cur_key()
	check("Fund '%s' am Turm: %d von %d Zellen = %.1f %% der Heimatinsel aufgedeckt, Segment %s, Meldung %dx" % [str(got), all, total, 100.0 * all / total, seg_key, toasts], all == total and bool(em.get("all_known")) and seg_key == "0_0" and toasts == 1, "")
	var marks := ExploreMap.markers(w.ruins, w.pois.discovered_ids, [], w.player.global_position, em)
	var poi_marks := marks.filter(func(m): return m["kind"] == &"poi")
	var named := poi_marks.filter(func(m): return str(m.get("name", "")) != "")
	var sites: int = w.ruins.all_sites().size()
	check("POIs und Namen: %d von %d Orten markiert, %d mit Namen (entdeckt davon: %d)" % [poi_marks.size(), sites, named.size(), w.pois.discovered_ids.size()], poi_marks.size() == sites and named.size() == sites and w.pois.discovered_ids.size() < sites, "")
	# Meldung nur einmal: Frames weiterlaufen, nichts neues
	var later := false
	w.ui._flash = ""
	w.ui._flash_t = 0.0
	await frames(30)
	later = "vollstaendig verzeichnet" in w.ui._flash
	check("Meldung genau einmal: 30 Bilder spaeter keine zweite", not later, "")
	# Nachbarsegment: Karte bleibt unberuehrt (Regel am echten Bildpfad: anderes Segment, eigene Karte)
	var home_map = w.explore_map
	var other = ExploreMap.new(home_map.size_m)
	w.explore_map = other
	w.segments.cur = Vector2i(1, 0)
	await frames(6)
	var other_n := other.revealed_count()
	var other_all = other.get("all_known")
	w.segments.cur = Vector2i.ZERO
	w.explore_map = home_map
	check("Nachbarsegment (1_0): nicht aufgedeckt (%d Zellen = nur der Kreis um den Spieler, all_known %s)" % [other_n, str(other_all)], not bool(other_all) and other_n < total * 0.02, "")
	# Speichern -> Neustart: weiter 100 %
	var d: Dictionary = w.save_dict()
	check("Spielstand traegt karte_alles (%s)" % str(d.get("karte_alles", false)), bool(d.get("karte_alles", false)), "")
	var parsed := Savegame.parse(JSON.stringify(d))
	root.remove_child(w)
	w.queue_free()
	await frames(10)
	var w2 := await open_world(parsed["data"])
	if w2 == null:
		return
	await frames(10)
	var c2: int = w2.explore_map.revealed_count()
	check("Nach Neustart (Spielstand geladen): weiter %d von %d Zellen = %.1f %%, karte_alles %s" % [c2, total, 100.0 * c2 / total, str(w2.get("karte_alles"))], c2 == total and bool(w2.get("karte_alles")), "")
	root.remove_child(w2)
	w2.queue_free()
	await frames(10)

func teil_alt() -> void:
	var fx: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FIXTURE))
	var saved_cells := Marshalls.base64_to_raw(str(fx.get("map", ""))).size()
	var saved_n := 0
	for b in Marshalls.base64_to_raw(str(fx.get("map", ""))):
		if b != 0:
			saved_n += 1
	var r := Savegame.parse(JSON.stringify(fx))
	var w := await open_world(r["data"])
	if w == null:
		check("Alter Spielstand (2965) laedt", false, "")
		return
	await frames(15)
	var n: int = w.explore_map.revealed_count()
	check("Alter Spielstand (2965): laedt ohne Absturz, Aufdeckung %d Zellen (gespeichert %d von %d), karte_alles %s - nicht ueberschrieben" % [n, saved_n, saved_cells, str(w.get("karte_alles"))], n >= saved_n and not bool(w.get("karte_alles")) and n < ExploreMap.N * ExploreMap.N * 0.5 and w.has_map(), "")
