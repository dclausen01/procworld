extends SceneTree

## T368: Nachtlager am Feuer. Teile: --teil allein | hub (mit --hub). Echte Taste E; Zustand ueber das Spiel, keine Klasse des Tickets
## wird genannt (die Gegenprobe am alten Stand muss laufen koennen und rot sein).

const OFFER := "Bis zum Morgen schlafen"

var fails := 0
var w: Node
var p: Node
var b: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait(sec: float) -> void:
	var t := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t < int(sec * 1000.0):
		await process_frame

func key(k: Key, shift := false) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.shift_pressed = shift
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(1)
	await frames(3)

func shot() -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Mittlere Helligkeit eines Rasters ueber das Bild.
func luma(img: Image) -> float:
	var s := 0.0
	var n := 0
	for y in range(5, img.get_height(), 20):
		for x in range(5, img.get_width(), 20):
			s += img.get_pixel(x, y).get_luminance()
			n += 1
	return s / n

func look(at: Vector3) -> void:
	var d: Vector3 = (at - (p.position + Vector3(0, p.eye_height, 0))).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

func stand(at: Vector3, to: Vector3) -> void:
	p.process_mode = Node.PROCESS_MODE_DISABLED
	p.position = at
	p.velocity = Vector3.ZERO
	look(to + Vector3(0, 0.3, 0))
	await frames(6)

## Zeile im HUD mit dem Schlaf-Angebot ("" = keines).
func offer_line() -> String:
	for l: String in w.interact.lines:
		if l.contains(OFFER):
			return l
	return ""

func clock(h: float) -> void:
	w.time_of_day.hour = h
	await frames(4)

func hours() -> float:
	return w.time_of_day.total_hours()

## Ausgangslage vor einem Schlaf: angeschlagen und ausser Puste.
func tire() -> void:
	w.vitals.quarters = 5
	w.vitals.since_hit = 0.0
	w.player.stamina.value = 10.0
	w.player.stamina._rest = 0.0
	w.ui._flash = ""
	w.ui._flash_t = 0.0

func message() -> String:
	return str(w.ui._flash)

func build_fire(at: Vector2) -> Vector3:
	var pos := Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y)
	var before: int = b.pieces.size()
	w.inventory.add(&"wood", 3)
	w.inventory.add(&"gunpowder", 1)
	b.place(&"campfire", pos, 0)
	await frames(3)
	return (b.pieces[before]["pos"] as Vector3) if b.pieces.size() > before else Vector3.INF

## Trockener, ebener Platz in Spawnnaehe.
func site() -> Vector2:
	var sp: Vector2 = w.terrain.find_spawn()
	for r in range(4, 80, 2):
		for a in 24:
			var c := sp + Vector2(cos(a * TAU / 24.0), sin(a * TAU / 24.0)) * float(r)
			var h: float = w.terrain.height_at(c.x, c.y)
			var flat: bool = h > w.terrain.water_level + 2.0
			for o in [Vector2(2.5, 0), Vector2(-2.5, 0), Vector2(0, 2.5), Vector2(0, -2.5), Vector2(1, 1)]:
				flat = flat and absf(w.terrain.height_at(c.x + o.x, c.y + o.y) - h) < 0.35
			if flat:
				return c
	return sp

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, w.terrain.height_at(x, z) + 0.05, z)

func load_world() -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	if not OS.get_cmdline_user_args().has("--hub"):
		w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	await frames(5)
	p = w.player
	b = w.builder
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	w.creatures.set_process(false)
	for cr: Dictionary in w.creatures.list:
		cr["state"] = &"dead"
		cr["respawn"] = 1e9
	w.wildlife.process_mode = Node.PROCESS_MODE_DISABLED
	w.weather.force(&"clear")
	w.hand.force_captured = true
	w.builder.force_captured = true
	return true

func part() -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find("--teil")
	return a[i + 1] if i >= 0 and a.size() > i + 1 else "allein"

func _initialize() -> void:
	ToolGuard.watch(self, 800.0)
	await process_frame
	if not await load_world():
		return
	if part() == "hub":
		await coop()
	else:
		await alone()
	print("SLEEP-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)

func alone() -> void:
	var s := site()
	var fx := s.x
	var fz := s.y
	var me := ground(fx, fz + 2.0)
	# --- ohne Feuer
	await stand(me, ground(fx, fz))
	await clock(23.0)
	check("Nacht ohne Feuer: kein Angebot", offer_line() == "", str(w.interact.lines))
	var fire := await build_fire(Vector2(fx, fz))
	check("Lagerfeuer gebaut", fire != Vector3.INF, str(b.message))
	await stand(me, fire)
	# --- Uhrzeit
	var seen := []
	for h in [12.0, 20.98, 21.0, 23.0, 0.5, 4.98, 5.0]:
		await clock(h)
		seen.append(offer_line() != "")
	check("Angebot nur zwischen 21:00 und 05:00 (12 / 20:59 / 21 / 23 / 0:30 / 4:59 / 5 Uhr)", seen == [false, false, true, true, true, true, false], str(seen))
	await clock(23.0)
	var line := offer_line()
	check("Hinweiszeile nennt die Taste genau einmal", line == "E — " + OFFER, line)
	# --- Entfernung
	await stand(ground(fx, fz + 2.9), fire)
	var far := offer_line()
	await stand(ground(fx, fz + 2.45), fire)
	check("Reichweite 2,6 m: bei 2,9 m kein Angebot, bei 2,45 m eines", far == "" and offer_line() != "", "'%s' / '%s'" % [far, offer_line()])
	await stand(me, fire)
	# --- Kampf
	var cr: Dictionary = w.creatures.list[0]
	cr["state"] = &"patrol"
	cr["pos"] = me + Vector3(15, 0, 0)
	tire()
	var t0 := hours()
	await key(KEY_E)
	check("Gegner in 15 m: abgelehnt mit Meldung, Zeit bleibt", hours() == t0 and message().begins_with("Kein Schlaf im Kampf"), "'%s', %.2f h" % [message(), hours() - t0])
	cr["state"] = &"chase"
	cr["pos"] = me + Vector3(60, 0, 0)
	tire()
	await key(KEY_E)
	check("Kreatur jagt aus 60 m: abgelehnt", hours() == t0 and message().begins_with("Kein Schlaf im Kampf"), message())
	cr["state"] = &"patrol"
	cr["pos"] = me + Vector3(25, 0, 0)
	# --- schlafen (Gegner 25 m weg und ruhig)
	var day0: int = w.time_of_day.day
	tire()
	var before := luma(await shot())
	await key(KEY_E)
	var dark := luma(await shot())
	check("E schlaeft: 23:00 -> 06:00 (+-2 min), naechster Tag", absf(w.time_of_day.hour - 6.0) <= 2.0 / 60.0 and w.time_of_day.day == day0 + 1, "%.2f Uhr, Tag %d -> %d" % [w.time_of_day.hour, day0, w.time_of_day.day])
	check("Ein Viertel Herz mehr (5 -> 6), Ausdauer voll", w.vitals.quarters == 6 and w.player.stamina.value >= 99.9, "%d Viertel, Ausdauer %.0f" % [w.vitals.quarters, w.player.stamina.value])
	check("Meldung 'Du schlaefst bis zum Morgen'", message() == "Du schlaefst bis zum Morgen", message())
	check("Bild wird dunkel (Helligkeit unter 0,05)", dark < 0.05, "vorher %.3f, danach %.3f" % [before, dark])
	await wait(2.6)
	var img := await shot()
	var keep: String = w.ui._flash
	w.ui._flash = ""
	w.ui._flash_t = 0.0
	var img2 := await shot()
	var px := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var c1 := img.get_pixel(x, y)
			var c2 := img2.get_pixel(x, y)
			if absf(c1.r - c2.r) + absf(c1.g - c2.g) + absf(c1.b - c2.b) > 0.3:
				px += 1
	img.save_png("res://renders/t368_morgen.png")
	check("Die Meldung steht im Bild (>= 100 Pixel)", keep != "" and px >= 100, "'%s', %d Pixel" % [keep, px])
	await wait(3.0)
	var after := luma(await shot())
	await wait(1.5)
	var ref := luma(await shot())   # derselbe Morgen, sicher ohne Abblende
	check("Nach gut 6 s wieder hell (wie 1,5 s spaeter)", absf(after - ref) < 0.1 * ref and after > dark * 2.0, "Helligkeit %.3f (spaeter %.3f, dunkel %.3f)" % [after, ref, dark])
	# weiterspielen: die Uhr laeuft, kein neues Angebot
	w.time_of_day.hours_per_second = 24.0 / 3600.0
	await wait(2.0)
	check("Danach laeuft die Zeit weiter, am Morgen kein Angebot", w.time_of_day.hour > 6.0 and w.time_of_day.hour < 6.2 and offer_line() == "", "%.3f Uhr" % w.time_of_day.hour)
	w.time_of_day.hours_per_second = 0.0
	# --- nach Mitternacht: derselbe Tag
	await clock(3.0)
	day0 = w.time_of_day.day
	tire()
	await key(KEY_E)
	check("3:00 -> 06:00 am selben Tag", w.time_of_day.hour == 6.0 and w.time_of_day.day == day0, "%.2f Uhr, Tag %d -> %d" % [w.time_of_day.hour, day0, w.time_of_day.day])
	await wait(2.2)
	# --- Regen ohne Dach
	await clock(23.0)
	w.weather.force(&"rain")
	await stand(me, fire)
	tire()
	var soaked_before := float(w.frost.get("soaked")) if w.frost.get("soaked") != null else -1.0
	await key(KEY_E)
	check("Regen ohne Dach: schlafen geht (06:00), keine Erholung", w.time_of_day.hour == 6.0 and w.vitals.quarters == 5 and w.player.stamina.value <= 11.0, "%.2f Uhr, %d Viertel, Ausdauer %.0f" % [w.time_of_day.hour, w.vitals.quarters, w.player.stamina.value])
	check("... mit Meldung, die den Grund nennt", message().contains("nass") and message().contains("Regen"), message())
	w.weather.force(&"clear")
	await frames(30)
	var wet_left := float(w.frost.get("soaked")) if w.frost.get("soaked") != null else -1.0
	check("... und man bleibt nass, auch wenn der Regen aufhoert", soaked_before == 0.0 and wet_left > 100.0 and w.frost.shown, "Rest %.0f s, Anzeige %s" % [wet_left, str(w.frost.get("shown"))])
	await wait(2.2)
	# --- Regen unter Dach
	b.pieces.append({"uid": 990001, "id": &"floor", "pos": fire + Vector3(0, 3.0, 1.0), "rot": 0, "supported": true})
	await clock(23.0)
	w.weather.force(&"rain")
	await stand(me, fire)
	tire()
	await key(KEY_E)
	check("Regen unter Dach: erholt wie sonst", w.vitals.quarters == 6 and w.player.stamina.value >= 99.9 and message() == "Du schlaefst bis zum Morgen", "%d Viertel, '%s', Dach %s" % [w.vitals.quarters, message(), str(b.sheltered(me))])
	b.pieces.pop_back()
	w.weather.force(&"clear")
	await wait(2.2)
	# --- erloschenes Feuer: ein Kamin ohne Dach ist im Regen aus (ein abgebranntes Lagerfeuer raeumt das Spiel selbst ab)
	var spot := ground(fx + 12.0, fz)
	b.pieces.append({"uid": 990004, "id": &"fireplace", "pos": spot, "rot": 0, "supported": true})
	await clock(23.0)
	await stand(ground(fx + 12.0, fz + 2.0), spot)
	var dry := offer_line()
	w.weather.force(&"rain")
	await frames(6)
	check("Kamin ohne Dach: trocken Angebot, im Regen (aus) keines", dry != "" and offer_line() == "", "'%s' / '%s'" % [dry, offer_line()])
	w.weather.force(&"clear")
	b.pieces.pop_back()
	# --- Topf am Feuer: E und Shift+E in einer Zeile, Eintopf geht vor
	b.pieces.append({"uid": 990002, "id": &"pot", "pos": fire, "rot": 0, "supported": true})
	await clock(23.0)
	await stand(me, fire)
	line = offer_line()
	check("Leerer Topf am Feuer: E schlaeft, Shift+E Topf, eine Zeile", line.begins_with("E — " + OFFER) and line.contains("Shift+E — Topf aufnehmen"), line)
	tire()
	await key(KEY_E)
	check("... E schlaeft wirklich", w.time_of_day.hour == 6.0, "%.2f Uhr" % w.time_of_day.hour)

func coop() -> void:
	await wait(1.0)
	var file := OS.get_environment("PW_TMP").path_join("ben_zeit")
	var server := func() -> float: return float(FileAccess.get_file_as_string(file))
	var pid := OS.create_process("python3", [ProjectSettings.globalize_path("res://tools/sleep_bot.py"), OS.get_environment("PW_PORT"), OS.get_environment("SRV"), file])
	await wait(4.0)
	# die Weltzeit am Hub auf 23:00 stellen: kurz vor dem Schlaf ueber den echten Weg (allein wuerde sofort gestellt, zu zweit per Zustimmung)
	w.hub.send({"t": "world_request", "what": "time", "day": 3, "hour": 23.0})
	await wait(5.0)
	w.time_of_day.hours_per_second = 24.0 / 3600.0
	print("INFO Hubzeit %.3f, eigene %.3f" % [server.call(), hours()])
	var s := site()
	var fire := Vector3(s.x, w.terrain.height_at(s.x, s.y), s.y)
	b.pieces.append({"uid": 990003, "id": &"campfire", "pos": fire, "rot": 0, "supported": true, "burn": 600.0})
	var me := ground(s.x, s.y + 2.0)
	await stand(me, fire)
	var h_server: float = server.call()
	var h_me := hours()
	var night: bool = w.time_of_day.hour >= 21.0 or w.time_of_day.hour < 5.0
	await key(KEY_E)
	await wait(6.0)
	var d_server: float = server.call() - h_server
	var d_me := hours() - h_me
	check("Koop: der Schlafende steht auch nach 6 s Hub-Uhr am Morgen (06:00 bis 06:10)", night and w.time_of_day.hour >= 6.0 and w.time_of_day.hour < 6.17, "Nacht %s, %.3f Uhr, Sprung %.2f h" % [str(night), w.time_of_day.hour, d_me])
	check("Koop: Weltzeit am Hub und beim Mitspieler ohne Sprung (unter 0,2 h in 6 s)", d_server >= 0.0 and d_server < 0.2, "%.3f h" % d_server)
	check("Koop: der eigene Vorsprung betraegt rund 7 h", absf((hours() - server.call()) - 7.0) < 0.5, "%.3f h" % (hours() - server.call()))
	# verstellt die Welt die Zeit (Abstimmung), verfaellt der Vorsprung
	var mark := FileAccess.open(file + ".vote", FileAccess.WRITE)
	mark.store_string("1")
	mark.close()
	await wait(3.0)
	await key(KEY_J)
	await wait(4.0)
	check("Koop: nach einer Zeit-Abstimmung gilt wieder die Weltzeit (Abweichung unter 0,1 h)", absf(hours() - server.call()) < 0.1 and server.call() > 50.0 * 24.0, "eigene %.3f, Hub %.3f" % [hours(), server.call()])
	OS.kill(pid)
