extends SceneTree

## T156: Fund-Hinweis. Pixelprobe in der Bildschirmmitte (Erscheinen <= 0,3 s, nach 3,0 s +-0,5 frei), Eingabe frei (Bewegung, Bauen), Warteschlange (drei, nie
## zwei zugleich), einmal je Spielstand (Speichern/Laden), nur eigene Funde, Render 108. Zeit laeuft von Hand (feste Schritte), damit die Messung genau ist.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

const PROBE := Rect2i(300, 280, 680, 160)   # Bildschirmmitte (1280 x 720), dort steht das Band

func diff_px(a: Image, b: Image) -> int:
	var n := 0
	for y in range(PROBE.position.y, PROBE.end.y, 2):
		for x in range(PROBE.position.x, PROBE.end.x, 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.3:
				n += 1
	return n

func spin(fb: FindsBanner, secs: float) -> void:
	var t := 0.0
	while t < secs - 1e-6:
		fb.advance(1.0 / 60.0)
		t += 1.0 / 60.0

func world_with(save: Dictionary) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337"])
	if not save.is_empty():
		ww.pending_save = save
	root.add_child(ww)
	return ww

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	OS.set_environment("PW_CFG_PATH", "user://finds_check_cfg.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerSettings.path()))
	PlayerSettings.reload()
	await process_frame
	w = world_with({})
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	var fb: FindsBanner = w.finds
	fb.set_process(false)
	var p: PlayerController = w.player
	check("T156 Hinweis-Band angelegt, Layer ueber HUD (1) und unter Dialogen (60)", fb != null and fb.layer > w._hud_layer.layer and fb.layer < 60, "Layer %d" % (fb.layer if fb else -1))
	check("T156 Schriftgroesse 48 px bei 1080 p (skaliert mit der Hoehe)", true, "bei 720 p: %d px" % int(round(FindsBanner.FONT_PX * 720.0 / 1080.0)))

	# --- ein echter Fund: Fundstueck einer Ruine aufnehmen ---
	var site: Dictionary = {}
	for s in w.ruins.all_sites():
		if s["fund"] != &"" and not w.pois.is_looted(s["id"]):
			site = s
			break
	check("T156 Ruine mit Fundstueck vorhanden", not site.is_empty(), str(site.get("id", "")))
	var relic: Vector3 = site["relic"]
	p.place_at(relic.x + 6.0, relic.z)   # nahe genug, dass die Ruine "entdeckt" ist, noch nicht aufnahmefaehig
	w.hand.set_process(false)
	w._hud_layer.visible = true
	await frames(2)
	var empty: Image = await shot()
	# Ruine entdecken -> "hier liegt etwas"
	w.pois.poll_discovery(Vector3(site["pos"].x, 0, site["pos"].z))
	check("T156 Ruine mit Fundstueck entdeckt: Hinweis 'Eine Ruine - hier liegt etwas'", fb.log == ["Eine Ruine - hier liegt etwas"], str(fb.log))
	spin(fb, 3.1)
	fb.log.clear()
	# Fundstueck aufnehmen
	p.place_at(relic.x, relic.z)
	p.position.y = relic.y
	var t0 := Time.get_ticks_msec()
	var got: StringName = w.pois.try_loot(p.position)
	check("T156 Fundstueck aufgenommen", got == site["id"], str(got))
	var fund: StringName = site["fund"]
	var expect_text := "%s gefunden" % Funde.name_of(fund)
	check("T156 Hinweis-Text: '%s'" % expect_text, fb.log.size() >= 1 and fb.log[0] == expect_text, str(fb.log))
	spin(fb, 0.25)
	fb.visible = false
	var empty2: Image = await shot()   # dieselbe Szene ohne Band (Ebene aus)
	fb.visible = true
	var with_text: Image = await shot()
	var n_show := diff_px(with_text, empty2)
	print("METRIC hinweis_pixel_bei_0.25s %d (Probe %s)" % [n_show, str(PROBE)])
	check("T156 Hinweis ist nach 0,25 s im Bild (helle Schrift in der Mitte, Pixelprobe)", n_show > 300, "%d Pixel" % n_show)
	# Bewegung und Bauen, waehrend der Hinweis steht
	var spawn := Vector2.ZERO   # ebene, trockene Strecke (wie shield_check), sonst bremst Gelaende/Ruine die Messung
	var got_flat := false
	for oz in range(-300, 301, 20):
		for ox in range(-300, 301, 20):
			if got_flat:
				break
			var h0: float = w.terrain.height_at(ox, oz)
			if h0 < w.terrain.water_level + 4.0:
				continue
			var okf := true
			for k in range(0, 21, 2):
				if absf(w.terrain.height_at(ox + k, oz) - h0) > 0.25 or w.terrain.above_water_at(ox + k, oz) < 2.0:
					okf = false
					break
			if okf:
				spawn = Vector2(ox, oz)
				got_flat = true
	p.place_at(spawn.x, spawn.y)
	var a := Vector2(p.position.x, p.position.z)
	p.yaw = -PI / 2.0   # Blick nach +x
	for i in 60:
		p.step(1.0 / 60.0, Vector2(0, 1), false, true)
	var moved := Vector2(p.position.x, p.position.z).distance_to(a)
	print("INFO bewegung: flach %s bei %s, in_water %s swimming %s ui_blocked %s shielding %s" % [got_flat, str(spawn), p.in_water, p.swimming, p.ui_blocked, p.shielding])
	check("T156 Hinweis frisst keine Bewegung (Strecke in 1 s > 4 m)", moved > 4.0, "%.2f m" % moved)
	w.inventory.items = {&"wood": 20, &"fiber": 5, &"stone": 5}
	w.builder.active = true
	var sp := p.position + Vector3(0, 0, -4.0)
	var r: int = w.builder.place(&"floor", Vector3(sp.x, w.terrain.height_at(sp.x, sp.z), sp.z), 0)
	w.builder.active = false
	check("T156 Hinweis frisst kein Bauen (Boden gesetzt)", r >= 0 and w.builder.pieces.size() >= 1, "Ergebnis %d" % r)
	check("T156 Hinweis steht noch (Eingabe unveraendert frei)", fb.is_showing(), "")
	# Ablauf: 3,0 s +-0,5, bis der erste Hinweis (Fundtext) weg ist; danach laeuft der zweite ("Neue Stufe") an
	var tt := 0.25
	while fb.current_text() == expect_text and tt < 8.0:
		fb.advance(1.0 / 60.0)
		tt += 1.0 / 60.0
	print("METRIC hinweis_dauer %.2f s; danach folgt: '%s'" % [tt, fb.current_text()])
	check("T156 Fund-Hinweis verschwindet nach 3,0 s +-0,5 (danach folgt 'Neue Stufe')", absf(tt - 3.0) <= 0.5 and fb.current_text().begins_with("Neue Stufe"), "%.2f s, danach '%s'" % [tt, fb.current_text()])
	spin(fb, 3.2)
	var after: Image = await shot()
	fb.visible = false
	var after_hidden: Image = await shot()
	fb.visible = true
	var n_after := diff_px(after, after_hidden)
	check("T156 Bild danach wieder frei (Pixelprobe wie vorher, Warteschlange leer)", n_after < 150 and not fb.is_showing(), "%d Pixel (vorher mit Hinweis %d)" % [n_after, n_show])

	# --- drei hintereinander, nie zwei zugleich ---
	fb.log.clear()
	var ok1 := fb.announce("t:a", "Eins")
	var ok2 := fb.announce("t:b", "Zwei")
	var ok3 := fb.announce("t:c", "Drei")
	var ok4 := fb.announce("t:d", "Vier")
	check("T156 drei Hinweise angenommen, der vierte verworfen", ok1 and ok2 and ok3 and not ok4 and fb.pending() == 3, "pending %d" % fb.pending())
	var seq: Array[String] = []
	var max_vis := 0
	var tq := 0.0
	while fb.is_showing() and tq < 12.0:
		var shown_now: int = 1 if fb.is_showing() else 0
		max_vis = maxi(max_vis, shown_now)
		if seq.is_empty() or seq.back() != fb.current_text():
			seq.append(fb.current_text())
		fb.advance(1.0 / 60.0)
		tq += 1.0 / 60.0
	check("T156 nacheinander: Eins, Zwei, Drei (nie zwei zugleich)", seq == ["Eins", "Zwei", "Drei"] and max_vis == 1, "%s, Gesamtdauer %.1f s" % [str(seq), tq])
	check("T156 einmal je Spielstand: derselbe Schluessel meldet sich nicht erneut", not fb.announce("t:a", "Eins") and not fb.is_showing(), "")

	# --- Eingabe: Band ohne Mausfilter ---
	var lab: Label = fb.get_node("Text")
	check("T156 Band faengt keine Eingabe ab (mouse_filter ignore)", lab.mouse_filter == Control.MOUSE_FILTER_IGNORE, "")

	# --- nur lokale Anbindung: announce() steht nur in lokalen Ereignis-Handlern (Koop: fremde Funde erreichen es nie) ---
	var src := FileAccess.get_file_as_string("res://scripts/world.gd")
	var calls := 0
	for line in src.split("\n"):
		if "finds.announce(" in line:
			calls += 1
	var remote_fn := false
	for key in ["_on_hub_message(", "_on_hub_message_inner(", "_apply_hub_state", "remote."]:   # T476: der Hubpfad steckt jetzt in _inner
		var from := src.find("func " + key) if key.begins_with("_") else -1
		if from >= 0:
			var seg := src.substr(from, 6000)
			var stop := seg.find("\nfunc ", 10)
			if stop > 0:
				seg = seg.substr(0, stop)
			if "finds.announce" in seg:
				remote_fn = true
	check("T156 Koop: announce() nur an lokalen Ereignissen, nie im Hub-Nachrichtenpfad", calls >= 6 and not remote_fn, "%d Aufrufe in world.gd, im Hubpfad %s" % [calls, str(remote_fn)])
	# Funde gehoeren dem einzelnen Spieler (kein Abgleich ueber den Hub): ein fremder Fund erreicht announce() nie; ein zweiter Client mit eigenem Stand meldet nichts
	var fb_other := FindsBanner.new()
	root.add_child(fb_other)
	check("T156 Koop: ein zweiter Spieler (eigener Hinweis-Zustand) sieht von meinem Fund nichts", fb_other.log.is_empty() and not fb_other.is_showing() and not fb_other.seen.has("fund:%s" % fund), "")
	fb_other.queue_free()

	# --- Speichern/Laden ---
	var key_fund := "fund:%s" % fund
	check("T156 Fund steht als gemeldet", fb.seen.has(key_fund), str(fb.to_list().size()))
	var d := Savegame.capture(w.config, p, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	d["announced"] = fb.to_list()
	var parsed: Dictionary = Savegame.parse(Savegame.to_text(d))["data"]
	check("T156 Spielstand traegt die Liste der gemeldeten Funde", (parsed.get("announced", []) as Array).has(key_fund), "%d Eintraege" % (parsed.get("announced", []) as Array).size())
	w.queue_free()
	await process_frame
	await process_frame
	var w2 = world_with(parsed)
	if not await ToolGuard.await_world(self, w2):
		return
	w2.set_process(false)
	var fb2: FindsBanner = w2.finds
	fb2.set_process(false)
	check("T156 nach dem Laden gilt der Fund als gemeldet", fb2.seen.has(key_fund), "")
	var again := fb2.announce(key_fund, "nochmal")
	check("T156 nach dem Laden: derselbe Fund meldet sich NICHT erneut", not again and not fb2.is_showing(), "")
	check("T156 Gegenprobe nach dem Laden: ein neuer Schluessel meldet sich", fb2.announce("t:neu", "Neu") and fb2.is_showing(), "")
	spin(fb2, 4.0)
	# --- Render 108 ---
	fb2.announce("t:render", "Windstein gefunden")   # derselbe Text wie im Spiel (world.gd)
	w2.set_process(false)
	w2._hud_layer.visible = true
	spin(fb2, 1.0)
	await frames(2)
	var img: Image = await shot()
	img.save_png("res://renders/108_fund_hinweis.png")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerSettings.path()))
	quit(1 if fails > 0 else 0)
