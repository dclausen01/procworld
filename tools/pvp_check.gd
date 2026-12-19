extends SceneTree

## T477 PvP: ein echter Spiel-Client (Anna) an einem echten Hub, der zweite Spieler (Bert) ist eine eigene Verbindung aus diesem Skript.
## Anna greift mit echten Maus-Eingaben an (Axt, Bogen, Explosivpfeil), Bert meldet Treffer an den Hub. Gemessen wird, was bei Bert ankommt,
## Annas Herzen/Ort/Inventar und das Bild (roter Rand, dunkler Schirm). Aufruf ueber tools/pvp_check.sh.

var fails := 0
var w: Node
var bot := StreamPeerTCP.new()
var bot_buf := ""
var bot_msgs: Array[Dictionary] = []
var bot_id := -1
var bot_pos := Vector3.ZERO
var bot_t := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

# ---------------------------------------------------------------- zweiter Spieler

func send(d: Dictionary) -> void:
	bot.put_data((JSON.stringify(d) + "\n").to_utf8_buffer())

func pump() -> void:
	bot.poll()
	var n := bot.get_available_bytes() if bot.get_status() == StreamPeerTCP.STATUS_CONNECTED else 0
	if n > 0:
		bot_buf += (bot.get_data(n)[1] as PackedByteArray).get_string_from_utf8()
		var lines := bot_buf.split("\n")
		bot_buf = lines[lines.size() - 1]
		for i in lines.size() - 1:
			var d: Variant = JSON.parse_string(lines[i])
			if d is Dictionary and d.get("t", "") in ["welcome", "pvp_dmg", "pvp_ok", "pvp_no", "pvp_state", "players", "module"]:
				bot_msgs.append(d)
	if bot_id >= 0 and Time.get_ticks_msec() - bot_t > 100:
		bot_t = Time.get_ticks_msec()
		send({"t": "pos", "seg": [0, 0], "x": bot_pos.x, "y": bot_pos.y, "z": bot_pos.z, "yaw": 0.0, "st": "walk"})

## `s` Sekunden weiterspielen (Bert bleibt verbunden).
func play(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		pump()
		await process_frame

func until(cond: Callable, s := 10.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		pump()
		if cond.call():
			return true
		await process_frame
	return cond.call()

func take(t: String) -> Array:
	var out := bot_msgs.filter(func(m): return m["t"] == t)
	bot_msgs = bot_msgs.filter(func(m): return m["t"] != t)
	return out

# ---------------------------------------------------------------- echte Eingaben

func mouse(pressed: bool, at := Vector2(640, 360)) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = at
	e.global_position = at
	Input.parse_input_event(e)
	Input.flush_buffered_events()

## Echter Mausklick auf ein Bedienelement (Anteil der Groesse).
func click(c: Control, f: Vector2) -> void:
	var at: Vector2 = c.get_viewport().get_final_transform() * (c.get_global_transform_with_canvas() * (c.size * f))
	var mm := InputEventMouseMotion.new()
	mm.position = at
	mm.global_position = at
	Input.parse_input_event(mm)
	Input.flush_buffered_events()
	await play(0.3)
	mouse(true, at)
	await play(0.1)
	mouse(false, at)
	await play(0.5)

func key(k: int) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.physical_keycode = k
		e.keycode = k
		e.pressed = down
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func look_at_point(p: Vector3) -> void:
	var from: Vector3 = w.player.camera.global_position
	var d := p - from
	w.player.yaw = atan2(-d.x, -d.z)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(d.y, Vector2(d.x, d.z).length())
	w.player.camera.rotation.x = w.player.pitch

func frames(n: int) -> void:
	for i in n:
		pump()
		await process_frame

## Groesster Hoehenunterschied im 6x6-m-Feld um p.
func relief(p: Vector2) -> float:
	var lo := 1e9
	var hi := -1e9
	for dx in [-3.0, -1.5, 0.0, 1.5, 3.0]:
		for dz in [-3.0, -1.5, 0.0, 1.5, 3.0]:
			var h: float = w.terrain.height_at(p.x + dx, p.y + dz)
			lo = minf(lo, h)
			hi = maxf(hi, h)
	return hi - lo

## Ebenster trockener Platz 10-600 m vom Start (der Start dieser Welt liegt am Steilhang).
func flat_spot(sp: Vector2) -> Vector2:
	var best := sp
	var best_r := 1e9
	for r in range(10, 601, 6):
		for k in 36:
			var p := (sp + Vector2.from_angle(TAU * k / 36.0) * r).snappedf(0.5)
			if w.terrain.height_at(p.x, p.y) < 1.5:
				continue
			var d := relief(p)
			if d < best_r:
				best = p
				best_r = d
		if best_r < 0.4:
			break
	return best

## Ein Axt-Hieb auf Berts Brust. Antwort: Zahl der Treffer, die bei Bert ankommen.
func chop() -> int:
	await play(1.2)   # Schonzeit und Schwung vorbei
	take("pvp_dmg")
	look_at_point(bot_pos + Vector3(0, 1.0, 0))
	mouse(true)
	mouse(false)
	if OS.has_environment("PVP_DEBUG"):
		var o: Vector3 = w.player.camera.global_position
		var to: Vector3 = bot_pos + Vector3(0, 1.0, 0) - o
		print("INFO hieb: hand=", w.hand.current, " schwingt=", w.hand.is_swinging(), " strike=", w.hand._strike, " dmg=", w.hand.attack_damage(), " ziele=", w.pvp.targets().size() if w.get("pvp") != null else -1,
			" d=", to.length(), " cos=", to.normalized().dot(-w.player.camera.global_transform.basis.z), " sicht=", w.builder.sees_body(o, bot_pos, 1.0))
	await frames(3)
	await until(func(): return not w.hand.is_swinging(), 30.0)   # auf das Ende des Schwungs warten, nicht auf die Uhr
	await play(1.0)
	return take("pvp_dmg").size()

## Bogenschuss: Taste halten, loslassen.
func shoot(at: Vector3) -> int:
	await play(1.2)
	take("pvp_dmg")
	look_at_point(at)
	mouse(true)
	await frames(3)
	await until(func(): return w.bow.draw_t >= 1.3, 30.0)
	look_at_point(at)
	mouse(false)
	await frames(3)
	await until(func(): return w.bow.flights.is_empty(), 40.0)
	await play(1.0)
	return take("pvp_dmg").size()

## Bert schlaegt Anna (Abstand zum vorigen Treffer mind. 1,2 s).
func bert_hits() -> void:
	await play(1.2)
	await until(func(): return w.vitals.invuln <= 0.0 and (w.get("pvp") == null or w.pvp.down_t < 0.0), 30.0)
	send({"t": "pvp_hit", "to": w.hub.my_id, "kind": "axe"})

# ---------------------------------------------------------------- Bild

func shot() -> Image:
	if DisplayServer.get_name() == "headless":   # nur zum schnellen Ablauf-Pruefen; Bildzeilen sind dann rot
		return Image.create(1280, 720, false, Image.FORMAT_RGB8)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Anteil deutlich roter Pixel im linken Randstreifen.
static func red_edge(img: Image) -> float:
	var n := 0
	var red := 0
	for y in range(100, img.get_height() - 100, 4):
		for x in range(0, int(img.get_width() * 0.04), 2):
			var c := img.get_pixel(x, y)
			n += 1
			if c.r > 0.5 and c.g < 0.25 and c.b < 0.25:
				red += 1
	return float(red) / n

## (Anteil fast schwarzer Pixel, Zahl heller Pixel im mittleren Band = Schrift)
static func dark_screen(img: Image) -> Array:
	var n := 0
	var black := 0
	var text := 0
	for y in range(0, img.get_height(), 3):
		for x in range(0, img.get_width(), 3):
			var c := img.get_pixel(x, y)
			n += 1
			if c.get_luminance() < 0.1:
				black += 1
			if absf(y - img.get_height() * 0.5) < 40 and c.get_luminance() > 0.5:
				text += 1
	return [float(black) / n, text]

# ---------------------------------------------------------------- Ablauf

func _initialize() -> void:
	ToolGuard.watch(self, 800.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	var port := int(args[args.find("--hub") + 1].split(":")[1])
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = args + PackedStringArray(["--join-name", "Anna", "--join-pid", "aaaa1111"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		quit(1)
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	bot.connect_to_host("127.0.0.1", port)
	await until(func(): return bot.get_status() == StreamPeerTCP.STATUS_CONNECTED)
	send({"t": "join", "name": "Bert", "welt": "testwelt", "passwort": "test", "pid": "bbbb2222", "seg": [0, 0], "protocol": 1})
	await until(func(): return bot_msgs.any(func(m): return m["t"] == "welcome"))
	bot_id = int(take("welcome")[0]["id"])

	# --- Einstellung ---
	var has: bool = PlayerSettings.DEFAULTS.has("pvp")
	check("1 Einstellung 'PvP erlauben' vorhanden, Standard aus", has and not PlayerSettings.get_bool("pvp"), "vorhanden=%s" % has)
	key(KEY_F1)
	await play(1.0)
	var tick: CheckBox = root.find_child("TickPvp", true, false) as CheckBox
	var clicked := false
	var tab: Control = root.find_child("Tab_settings", true, false) as Control
	if tick != null and tab != null:
		await click(tab, Vector2(0.5, 0.5))
		var scroll: Node = tick
		while scroll != null and not scroll is ScrollContainer:
			scroll = scroll.get_parent()
		if scroll != null:
			(scroll as ScrollContainer).ensure_control_visible(tick)
		await play(1.0)
		await click(tick, Vector2(14.0 / maxf(tick.size.x, 14.0), 0.5))
		clicked = tick.is_visible_in_tree() and tick.button_pressed
	PlayerSettings.reload()   # "nach Neustart": neu aus der Datei gelesen
	check("1 Haken per Maus gesetzt und nach Neuladen noch an", clicked and PlayerSettings.get_bool("pvp"), "gefunden=%s geklickt=%s" % [tick != null, clicked])
	key(KEY_ESCAPE)
	await play(1.0)
	var seen: bool = await until(func(): return bot_msgs.any(func(m): return m["t"] == "pvp_state" and m["players"].any(func(p): return p["name"] == "Anna" and p.get("pvp", false))), 8.0)
	check("1 beim Hub im Spieler-Register sichtbar", seen)
	take("pvp_state")

	# --- Aufstellung: 2 m vor Anna, ebener Startplatz, etwas abseits vom Start (fuer die Aufwach-Probe) ---
	var sp: Vector2 = w.terrain.find_spawn()
	var here := flat_spot(sp)
	check("Aufbau: ebener Platz neben dem Start", relief(here) < 0.8, "%.0f m, Hoehenunterschied %.2f m" % [here.distance_to(sp), relief(here)])
	w.player.set_physics_process(false)   # sonst rutscht Anna am Hang und die Abstaende stimmen nicht mehr
	w.player.place_at(here.x, here.y)
	bot_pos = Vector3(here.x, w.terrain.height_at(here.x, here.y - 2.0), here.y - 2.0)
	w.hand.force_captured = true
	for id in [&"axe", &"bow"]:
		w.hand.grant(id)
	w.inventory.items[&"arrow"] = 20
	w.inventory.items[&"explosive_arrow"] = 3
	w.inventory.items[&"wood"] = 17
	w.hand.select(&"axe")
	await until(func(): return w.remote.position_of(bot_id).distance_to(bot_pos) < 0.5, 60.0)
	await play(1.0)
	var fig_seen: bool = w.remote.figures.has(bot_id) and (w.remote.figures[bot_id]["node"].position as Vector3).distance_to(bot_pos) < 0.5
	check("Aufbau: Bert steht 2 m vor Anna", fig_seen, "Figur %s, Soll %s, pvp %s" % [str(w.remote.position_of(bot_id)), str(bot_pos), str(PlayerSettings.get_bool("pvp"))])

	# --- Anna greift an ---
	var n: int = await chop()
	check("2 Bert PvP aus: Axt-Hieb ohne Schaden", n == 0, "%d" % n)
	send({"t": "pvp", "on": true})
	await play(1.0)
	var marks: int = w.feedback.hits_played
	n = await chop()
	check("2 beide an: Axt-Hieb (Linksklick) -> 1 Treffer bei Bert", n == 1, "%d" % n)
	check("2 Angreifer bekommt die Treffermarke wie bei Kreaturen", w.feedback.hits_played == marks + 1, "%d -> %d" % [marks, w.feedback.hits_played])
	w.hand.select(&"bow")
	n = await shoot(bot_pos + Vector3(0, 1.3, 0))
	check("2 beide an: Pfeil (halten, loslassen) -> 1 Treffer bei Bert", n == 1, "%d" % n)
	key(KEY_F)
	n = await shoot(bot_pos + Vector3(0, 0.2, 0))
	check("2 beide an: Explosivpfeil -> 1 Treffer bei Bert", n == 1, "%d, explosiv uebrig %d" % [n, w.inventory.count(&"explosive_arrow")])
	if w.bow.explosive:
		key(KEY_F)

	# --- Wand dazwischen ---
	var wz := snappedf(here.y - 1.0, 0.5)
	var wx := snappedf(here.x, 0.5)
	send({"t": "module", "op": "place", "id": "wall", "pos": [wx, w.terrain.height_at(wx, wz), wz], "rot": 0, "cell": "wall:%d:%d:%d:0" % [int(2 * wx), int(floor(w.terrain.height_at(wx, wz))), int(2 * wz)], "rid": 7})
	var built: bool = await until(func(): return w.builder.pieces.any(func(p): return p["id"] == &"wall"), 8.0)
	w.hand.select(&"axe")
	n = await chop()
	check("3 Wand dazwischen: Axt 0", built and n == 0, "Wand da=%s, %d" % [built, n])
	w.hand.select(&"bow")
	n = await shoot(bot_pos + Vector3(0, 1.3, 0))
	check("3 Wand dazwischen: Pfeil 0", built and n == 0, "%d" % n)

	# --- Anna wird getroffen (Wand weg: Bert steht jetzt seitlich daneben) ---
	bot_pos = Vector3(here.x + 2.0, w.terrain.height_at(here.x + 2.0, here.y), here.y)
	w.hand.select(&"axe")
	look_at_point(Vector3(here.x, w.player.camera.global_position.y, here.y - 10.0))
	await play(1.5)
	var h0: int = w.vitals.quarters
	var base_red := red_edge(await shot())
	var first := []
	var grab := func():
		if first.is_empty() and w.vitals.quarters < h0 and DisplayServer.get_name() != "headless":
			first.append(root.get_texture().get_image())
	RenderingServer.frame_post_draw.connect(grab)
	await bert_hits()
	var got: bool = await until(func(): return w.vitals.quarters < h0, 30.0)
	await frames(3)
	RenderingServer.frame_post_draw.disconnect(grab)
	var red: float = red_edge(first[0]) if not first.is_empty() else 0.0
	check("4 Treffer: genau 1 Herz weg", got and h0 - w.vitals.quarters == 4, "%d -> %d Viertel" % [h0, w.vitals.quarters])
	check("4 roter Bildrand im Bild", red > base_red + 0.5, "linker Rand rot: vorher %.0f %%, beim Treffer %.0f %%" % [base_red * 100.0, red * 100.0])
	var note: bool = root.find_children("*", "Label", true, false).any(func(l): return l.is_visible_in_tree() and l.text.contains("Getroffen von Bert"))
	check("4 Zeile 'Getroffen von Bert'", note)
	await play(1.0)
	check("4 Rand nach 0,25 s wieder weg", red_edge(await shot()) < base_red + 0.05)

	# --- drei Treffer -> bewusstlos ---
	var inv_before: Dictionary = w.inventory.items.duplicate()
	await bert_hits()
	await play(0.5)
	await bert_hits()
	var down: bool = await until(func(): return w.get("pvp") != null and w.pvp.down_t > 0.0, 6.0)
	var t_down := Time.get_ticks_msec()
	var scr := dark_screen(await shot())
	check("5 dritter Treffer: dunkler Schirm mit Text", down and scr[0] > 0.9 and scr[1] > 60, "schwarz %.0f %%, helle Schriftpixel %d" % [scr[0] * 100.0, scr[1]])
	var woke: bool = await until(func(): return w.get("pvp") != null and w.pvp.down_t < 0.0, 20.0)
	var waited := (Time.get_ticks_msec() - t_down) / 1000.0
	await play(0.3)
	var from_spawn := Vector2(w.player.position.x - sp.x, w.player.position.z - sp.y).length()
	check("5 nach ~2 s am Startpunkt der Heimatinsel", down and woke and from_spawn < 1.0 and here.distance_to(sp) > 5.0 and waited >= 1.7, "%.1f s, %.1f m vom Start (vorher %.0f m)" % [waited, from_spawn, here.distance_to(sp)])
	check("5 volle Herzen", w.vitals.quarters == w.vitals.max_quarters(), "%d/%d" % [w.vitals.quarters, w.vitals.max_quarters()])
	check("5 Inventar unveraendert", w.inventory.items == inv_before and w.inventory.count(&"wood") == 17, "Holz %d" % w.inventory.count(&"wood"))
	bot_pos = w.player.position + Vector3(2.0, 0, 0)
	send({"t": "pvp_hit", "to": w.hub.my_id, "kind": "axe"})
	await play(0.8)
	check("5 direkt nach dem Aufwachen unverwundbar", down and w.vitals.quarters == w.vitals.max_quarters(), "%d" % w.vitals.quarters)
	await play(3.5)
	await bert_hits()
	got = await until(func(): return w.vitals.quarters < w.vitals.max_quarters(), 6.0)
	check("5 nach 3 s wieder verwundbar", down and got, "%d" % w.vitals.quarters)

	# --- ausschalten ---
	PlayerSettings.set_bool("pvp", false)
	await play(1.0)
	w.vitals.restore()
	take("pvp_no")
	await bert_hits()
	await play(1.5)
	var no := take("pvp_no")
	check("6 Anna aus: kein Schaden, Hub lehnt ab", w.vitals.quarters == w.vitals.max_quarters() and not no.is_empty(), "%d Viertel, Antwort %s" % [w.vitals.quarters, str(no.map(func(m): return m["reason"]))])
	w.hand.select(&"axe")
	n = await chop()
	check("6 Anna aus: eigener Hieb ohne Schaden", n == 0, "%d" % n)

	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	bot.disconnect_from_host()
	quit(1 if fails > 0 else 0)
