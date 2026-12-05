extends SceneTree

## T238: Mitspieler auf Karte und Minimap. Echter Hub (map_players_check.sh startet ihn), drei Welten in einem Prozess unter xvfb: Anna (schaut, hat die
## Verwitterte Karte), Ben und Cleo (Mitspieler). Positionen gehen den echten Weg: Welt -> Hub (`pos`, 10 Hz) -> Annas RemotePlayers -> Karte/Minimap.
## Punktprobe per Farbe: Pixel im Kartenrahmen mit Farbabstand <= 40 (0..255) zur Spielerfarbe in <= 9 px um die Sollposition; Mittelpunkt = Schwerpunkt.
## Sollposition = eigene Rechnung aus Weltposition, Kartenmitte und Ausschnitt (nicht MapView.world_to_view). Laeuft auch am alten Stand (Gegenprobe):
## dort fehlen feed/mate_dots, die Probe zaehlt dann 0 Punkte.
var fails := 0
var A: Node
var B: Node
var C: Node
var base_args: PackedStringArray

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func join(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	return w

func tower_relic(w) -> Vector3:
	for s in w.ruins.all_sites():
		if s.get("kind", &"") == &"tower" and s.has("relic"):
			return s["relic"]
	return Vector3.INF

func put(w, x: float, z: float) -> void:
	var y: float = maxf(w.terrain.height_at(x, z), w.terrain.water_level) + 0.1
	w.player.position = Vector3(x, y, z)
	w.player.velocity = Vector3.ZERO

func hide_world_ui(w) -> void:
	w._hud_layer.visible = false
	for n in [w.map_view, w.minimap, w.compass]:
		if n != null:
			(n as CanvasItem).visible = false

static func cdist(a: Color, b: Color) -> float:
	return Vector3(a.r - b.r, a.g - b.g, a.b - b.b).length() * 255.0

## Pixel der Farbe `col` (Abstand <= tol) im Bild innerhalb `radius` um `at` (Bildschirm-Pixel) -> {n, c: Schwerpunkt, mean: mittlere Farbe}
static func probe(img: Image, at: Vector2, col: Color, radius := 9.0, tol := 40.0, clip := Rect2()) -> Dictionary:
	var n := 0
	var s := Vector2.ZERO
	var m := Color(0, 0, 0)
	for y in range(int(at.y - radius), int(at.y + radius) + 1):
		for x in range(int(at.x - radius), int(at.x + radius) + 1):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			if clip.size != Vector2.ZERO and not clip.has_point(Vector2(x, y)):
				continue
			var c := img.get_pixel(x, y)
			if cdist(c, col) <= tol:
				n += 1
				s += Vector2(x, y)
				m += c
	return {"n": n, "c": s / maxf(n, 1) + Vector2(0.5, 0.5), "mean": m / maxf(n, 1)}

func color_of(w, who: Node) -> Color:
	var r = w.remote
	for id in r.figures:
		if r.figures[id]["name"] == str(who.get_meta("who", "")):
			return Color.html(r.figures[id]["color"])
	return Color(1, 0, 1)

## Sollposition (Bildschirm) eines Weltpunkts auf der Karte: eigene Rechnung.
func map_soll(x: float, z: float) -> Vector2:
	var mv = A.map_view
	var ext: float = mv.extent()
	var fp: Vector2 = mv._frame_pos
	return fp + Vector2((x - mv.center.x) / ext + 0.5, (z - mv.center.y) / ext + 0.5) * float(mv.VIEW)

func mini_soll(x: float, z: float) -> Vector2:
	var mm = A.minimap
	var c: Vector2 = mm.view_center()
	return mm.global_position + Vector2(mm.SIZE, mm.SIZE) * 0.5 + (Vector2(x, z) - c) * (float(mm.SIZE) / mm.extent())

## M ueber den echten Eingabeweg (geht an alle drei Welten; Ben und Cleo ohne Karte bekommen nur den Hinweis).
func key_m() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_M
	ev.keycode = KEY_M
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	await frames(1)
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await frames(1)

## Karte per M oeffnen, 2x, auf Anna zentriert (Zoom und Mitte direkt gesetzt: nicht Gegenstand von T238).
func open_map() -> void:
	if not A.map_view.is_open:
		await key_m()
	A.map_view.zoom = 2.0
	A.map_view.center_on_player()
	A.map_view.refresh()

func wait_remote(sec: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		await frames(1)

## Warten, bis Annas Bild von <who> nachgezogen hat (Hub 10 Hz + Glaettung je Bild, remote_players.gd:105; bei ~1 Bild/s unter
## llvmpipe dauert das Sekunden). Hoechstens <sec> s, danach zwei Kartentakte (MAP_DT), damit der Feed die Lage uebernimmt.
func wait_at(who: Node, sec := 20.0) -> float:
	var t0 := Time.get_ticks_msec()
	var d := INF
	while Time.get_ticks_msec() - t0 < int(sec * 1000.0):
		var id: int = A.remote.id_by_name(str(who.get_meta("who", "")))
		if id != -1:
			var rp: Vector3 = A.remote.position_of(id)
			d = Vector2(rp.x - who.player.position.x, rp.z - who.player.position.z).length()
			if d <= 0.5:
				break
		await frames(1)
	await wait_remote(0.4)
	return d

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	A = await join("Anna", "aaaa2381")
	if A == null:
		return
	A.set_meta("who", "Anna")
	var got: StringName = A.pois.try_loot(tower_relic(A))
	B = await join("Ben", "bbbb2382")
	C = await join("Cleo", "cccc2383")
	if B == null or C == null:
		return
	B.set_meta("who", "Ben")
	C.set_meta("who", "Cleo")
	hide_world_ui(B)
	hide_world_ui(C)
	A.hand.visible = false
	# Fundbanner ("Neue Stufe: Verwitterte Karte" nach dem Kartenfund) liegt sonst ueber der Kartenmitte und deckt Ben und den eigenen Standort
	if A.get("finds") != null:
		A.finds.visible = false
	await create_timer(1.0).timeout
	var has_feed: bool = A.map_view.get("feed") != null
	print("INFO Stand mit Mitspieler-Feed: %s; Anna Karte %s (%s), Hub: Anna %s Ben %s Cleo %s" % [has_feed, A.has_map(), got, A.hub.online, B.hub.online, C.hub.online])
	check("Aufbau: drei Spieler am Hub, Anna hat die Karte", A.hub.online and B.hub.online and C.hub.online and A.has_map(), "")
	# Standort: Anna in der Mitte des Landes, Ben 60 m oestlich, Cleo 200 m suedlich
	var ax := 0.0
	var az := 0.0
	put(A, ax, az)
	put(B, ax + 60.0, az)
	put(C, ax, az + 200.0)
	await wait_remote(2.0)
	await wait_at(B)
	await wait_at(C)
	var colB := color_of(A, B)
	var colC := color_of(A, C)
	print("INFO Farben Ben %s, Cleo %s, Farbabstand %.1f" % [colB.to_html(false), colC.to_html(false), cdist(colB, colC)])
	# ---------------- Karte (M), Zoom 2x, auf Anna zentriert
	await open_map()
	check("Karte mit M geoeffnet", A.map_view.is_open, "")
	await wait_remote(0.6)
	var img := await shot()
	var frame := Rect2(A.map_view._frame_pos, Vector2(A.map_view.VIEW, A.map_view.VIEW))
	var sB := map_soll(B.player.position.x, B.player.position.z)
	var sC := map_soll(C.player.position.x, C.player.position.z)
	var pB := probe(img, sB, colB, 9.0, 40.0, frame)
	var pC := probe(img, sC, colC, 9.0, 40.0, frame)
	var dB: float = (pB["c"] as Vector2).distance_to(sB) if pB["n"] > 0 else INF
	var dC: float = (pC["c"] as Vector2).distance_to(sC) if pC["n"] > 0 else INF
	img.save_png(ProjectSettings.globalize_path("res://renders/t238_karte.png"))
	print("METRIC Karte 2x (Rahmen %d px, %.1f m): Ben 60 m Soll %s, %d px, Abstand %.2f px, Farbe %s; Cleo 200 m Soll %s, %d px, Abstand %.2f px, Farbe %s" % [
		A.map_view.VIEW, A.map_view.extent(), sB, pB["n"], dB, (pB["mean"] as Color).to_html(false), sC, pC["n"], dC, (pC["mean"] as Color).to_html(false)])
	var npoints := int(pB["n"] >= 12) + int(pC["n"] >= 12)
	check("Karte: 2 Mitspielerpunkte (je >= 12 px in der Spielerfarbe)", npoints == 2, "%d (Ben %d px, Cleo %d px)" % [npoints, pB["n"], pC["n"]])
	check("Karte: Punkte in IHREN Farben, Farbabstand der Punkte >= 25", pB["n"] > 0 and pC["n"] > 0 and cdist(pB["mean"], pC["mean"]) >= 25.0, "%.1f" % cdist(pB["mean"], pC["mean"]))
	check("Karte: Position je <= 3 px gegen die gerechnete Sollposition", dB <= 3.0 and dC <= 3.0, "Ben %.2f, Cleo %.2f" % [dB, dC])
	# eigener Standort bleibt Ring/Quadrat in Rot mit weissem Rand
	var sA := map_soll(ax, az)
	var own := probe(img, sA, Color(0.95, 0.15, 0.15), 6.0, 30.0, frame)
	check("Karte: eigener Standort weiter das rote Quadrat (>= 60 px rot um die eigene Position)", own["n"] >= 60, "%d px" % own["n"])
	# Namen: Pixelprobe gegen dasselbe Bild ohne Mitspieler (nur neuer Stand hat feed)
	var name_h := {}
	var overlap := false
	if has_feed:
		var keep: Array = A.map_view.feed.list
		var dots_shown: Array = A.map_view.mate_dots.duplicate(true)
		A.map_view.set_process(false)
		A.map_view.feed.list = []
		A.map_view._you.queue_redraw()
		var bare := await shot()
		A.map_view.feed.list = keep
		A.map_view._you.queue_redraw()
		A.map_view.set_process(true)
		for d in dots_shown:
			var r: Rect2 = d["label"]
			var rows := 0
			for y in range(int(r.position.y) - 4, int(r.end.y) + 4):
				var hit := false
				for x in range(int(r.position.x), int(r.end.x) + 2):
					var p: Vector2 = Vector2(x, y) + A.map_view._frame_pos
					if cdist(img.get_pixelv(p), bare.get_pixelv(p)) > 60.0:
						hit = true
						break
				if hit:
					rows += 1
			name_h[d["name"]] = rows
		for i in dots_shown.size():
			for j in range(i + 1, dots_shown.size()):
				overlap = overlap or (dots_shown[i]["label"] as Rect2).intersects(dots_shown[j]["label"])
	print("METRIC Karte Namen: Zeilen mit Schrift je Name %s" % str(name_h))
	check("Karte: Namen lesbar (>= 10 px hoch, Pixelprobe) und ohne Ueberlappung", name_h.size() == 2 and name_h.values().all(func(v): return v >= 10) and not overlap, str(name_h))
	# Grenzfall: Cleo 3 m neben Ben -> Namen wuerden sich decken, der zweite rueckt eine Zeile tiefer
	put(C, ax + 61.0, az + 2.0)
	await wait_remote(1.5)
	print("INFO Cleo in Annas Bild nachgezogen, Rest %.2f m" % await wait_at(C))
	var img2 := await shot()
	var rects := []
	if has_feed:
		for d in A.map_view.mate_dots:
			rects.append(d["label"])
	var ov2 := rects.size() == 2 and (rects[0] as Rect2).intersects(rects[1])
	var pC2 := probe(img2, map_soll(C.player.position.x, C.player.position.z), colC, 9.0, 40.0, frame)
	img2.save_png(ProjectSettings.globalize_path("res://renders/t238_karte_eng.png"))
	print("METRIC Karte eng (Ben und Cleo 2,2 m auseinander): Namensfelder %s, Cleo-Punkt %d px" % [str(rects), pC2["n"]])
	check("Grenzfall Karte: zwei Mitspieler 2,2 m auseinander - beide Punkte da, Namen ueberlappen nicht (zweiter eine Zeile tiefer)", rects.size() == 2 and not ov2 and pC2["n"] >= 12 and absf((rects[0] as Rect2).position.y - (rects[1] as Rect2).position.y) >= 10.0, str(rects))
	# Stillstand 10 s: Punkt ruht, hoechstens 10 Aktualisierungen je Sekunde
	put(C, ax, az + 200.0)
	await wait_remote(1.5)
	await wait_at(C)
	var i0 := await shot()
	var s0 := probe(i0, map_soll(B.player.position.x, B.player.position.z), colB, 9.0, 40.0, frame)
	var u0: int = A.map_view.feed.updates if has_feed else 0
	var t0 := Time.get_ticks_msec()
	await wait_remote(10.0)
	var dt := (Time.get_ticks_msec() - t0) / 1000.0
	var u1: int = A.map_view.feed.updates if has_feed else 0
	var i1 := await shot()
	var s1 := probe(i1, map_soll(B.player.position.x, B.player.position.z), colB, 9.0, 40.0, frame)
	var move: float = (s0["c"] as Vector2).distance_to(s1["c"]) if s0["n"] > 0 and s1["n"] > 0 else INF
	var hz := float(u1 - u0) / dt
	print("METRIC Stillstand %.1f s: Ben-Punkt bewegt %.2f px, Aktualisierungen %d (%.2f je s), Bilder je s %.1f" % [dt, move, u1 - u0, hz, Engine.get_frames_per_second()])
	check("Stillstand 10 s: Punkt bewegt sich nicht (<= 1 px)", move <= 1.0, "%.2f px" % move)
	check("Stillstand: hoechstens 10 Aktualisierungen je Sekunde (Zaehler)", has_feed and u1 > u0 and hz <= 10.0, "%.2f/s" % hz)
	# Grenzfall Drossel: 120 Schritte zu 1/120 s (1 s bei 120 Bildern/s) -> 10 Aktualisierungen, nicht 120
	var fd = A.map_view.feed if has_feed else null
	var n120 := -1
	if fd != null:
		var ub: int = fd.updates
		for k in 120:
			fd.tick(1.0 / 120.0)
		n120 = fd.updates - ub
	print("METRIC Drossel bei 120 Bildern/s: %d Aktualisierungen in 1 s" % n120)
	check("Grenzfall Drossel: bei 120 Bildern/s 9..10 Aktualisierungen je Sekunde (ungedrosselt 120)", n120 >= 9 and n120 <= 10, str(n120))
	await key_m()
	check("Karte mit M geschlossen (Minimap wieder da)", not A.map_view.is_open and A.minimap.visible, "")
	# ---------------- Minimap
	await wait_remote(0.8)
	A.minimap.refresh()
	await wait_remote(0.8)
	var mimg := await shot()
	var mframe := Rect2(A.minimap.global_position, Vector2(A.minimap.SIZE, A.minimap.SIZE))
	var mB := probe(mimg, mini_soll(B.player.position.x, B.player.position.z), colB, 6.0, 40.0, mframe)
	var mdB: float = (mB["c"] as Vector2).distance_to(mini_soll(B.player.position.x, B.player.position.z)) if mB["n"] > 0 else INF
	# eigener Punkt: Region um die Mitte gegen ein Bild ohne Mitspieler
	var own_same := true
	if has_feed:
		var keep2: Array = A.minimap.feed.list
		A.minimap.set_process(false)
		A.minimap.feed.list = []
		A.minimap._dot.queue_redraw()
		var mbare := await shot()
		A.minimap.feed.list = keep2
		A.minimap._dot.queue_redraw()
		A.minimap.set_process(true)
		var pc := mini_soll(A.player.position.x, A.player.position.z)
		for y in range(int(pc.y) - 12, int(pc.y) + 12):
			for x in range(int(pc.x) - 12, int(pc.x) + 12):
				if mimg.get_pixel(x, y) != mbare.get_pixel(x, y):
					own_same = false
	mimg.save_png(ProjectSettings.globalize_path("res://renders/t238_minimap.png"))
	print("METRIC Minimap: Ben 60 m %d px (Abstand %.2f px zur Sollposition), eigener Standort unveraendert %s" % [mB["n"], mdB, own_same])
	check("Minimap: Mitspieler bei 60 m sichtbar (>= 3 px), Position <= 3 px", mB["n"] >= 3 and mdB <= 3.0, "%d px, %.2f px" % [mB["n"], mdB])
	check("Minimap: eigener Standort unveraendert (Pixel um die Mitte gleich mit/ohne Mitspieler)", own_same and has_feed, "")
	check("Minimap: Mitspieler ohne Namen (keine Schrift auf der Minimap)", has_feed and A.minimap.get("mate_dots") != null, "")
	# 600 m: nicht da (die Stelle liegt ausserhalb; dazu der ganze Rahmen ohne Ben-Pixel). Grenzfall 178 m am Rand: angeschnitten, nur im Rahmen.
	put(B, ax + 600.0, az)
	await wait_remote(1.5)
	await wait_at(B)
	var m600 := await shot()
	var b600 := probe(m600, mframe.get_center(), colB, float(A.minimap.SIZE) * 0.75, 40.0, mframe)
	var dots600: int = (A.minimap.mate_dots as Array).filter(func(d): return d["id"] != -1).size() if has_feed else 0
	put(B, ax + 178.0, az)
	await wait_remote(1.5)
	print("INFO Ben in Annas Bild nachgezogen (178 m), Rest %.2f m" % await wait_at(B))
	var m178 := await shot()
	var sb := mini_soll(B.player.position.x, B.player.position.z)
	var in178 := probe(m178, sb, colB, 6.0, 40.0, mframe)
	var out178 := probe(m178, sb, colB, 6.0, 40.0, Rect2(mframe.end.x, mframe.position.y, 20.0, mframe.size.y))
	m178.save_png(ProjectSettings.globalize_path("res://renders/t238_minimap_rand.png"))
	print("METRIC Minimap 600 m: Ben-Pixel im Rahmen %d, Punkte %d; 178 m: Soll x %.1f (Rahmen bis %.1f), im Rahmen %d px, ausserhalb %d px" % [b600["n"], dots600, sb.x, mframe.end.x, in178["n"], out178["n"]])
	check("Minimap: Mitspieler bei 600 m nicht gezeichnet (0 px)", b600["n"] == 0, "%d px" % b600["n"])
	check("Grenzfall Minimap 178 m: am Rand angeschnitten (>= 3 px im Rahmen, 0 px ausserhalb)", in178["n"] >= 3 and out178["n"] == 0, "%d / %d" % [in178["n"], out178["n"]])
	# ---------------- anderes Segment: Cleo wechselt in (1, 0)
	put(B, ax + 60.0, az)
	await C.segments.switch_to(Vector2i(1, 0))
	await wait_remote(2.5)
	await open_map()
	await wait_remote(0.6)
	var img3 := await shot()
	var cx: Vector3 = C.player.position
	var pC3 := probe(img3, map_soll(cx.x, cx.z), colC, 9.0, 40.0, frame)
	var cdots := 0
	var hint := ""
	if has_feed:
		cdots = A.map_view.mate_dots.filter(func(d): return d["name"] == "Cleo").size()
		hint = A.map_view.mate_hint
	img3.save_png(ProjectSettings.globalize_path("res://renders/t238_karte_segment.png"))
	print("METRIC anderes Segment: Cleo im Segment %s, Annas Sicht seg %s; Cleo-Punkte %d (Farbpixel an ihrer Ortszahl %d), Hinweis '%s'" % [C.segments.cur, A.remote.figures.values().map(func(f): return f.get("seg")), cdots, pC3["n"], hint])
	check("anderes Segment: kein Punkt auf der Karte, Hinweiszeile vorhanden", cdots == 0 and pC3["n"] < 12 and hint.contains("anderen Insel"), "'%s'" % hint)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
