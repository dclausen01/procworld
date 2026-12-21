extends SceneTree

## T481: Floete. Echte Welt, echte Tasten. Neues nur ueber get()/call(), damit der alte Stand rot wird statt nicht zu starten.

const WANT_HZ := [261.63, 293.66, 329.63, 349.23, 392.0, 440.0, 493.88, 523.25]
const KEYS := [KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8]

var fails := 0
var w: Node
var notes: Array[int] = []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK %s: %s %s" % [name, value, "OK" if ok else "FAIL"])
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key, pressed: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = code
	ev.keycode = code
	ev.pressed = pressed
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await process_frame
	key(code, false)
	await process_frame

func run(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += root.get_process_delta_time()

## Grundfrequenz aus den 16-Bit-Daten: aufsteigende Nulldurchgaenge mit Hysterese, ueber die Mitte des Tons.
func hz(st: AudioStreamWAV) -> float:
	var d := st.data
	var n := d.size() / 2
	var first := -1
	var last := -1
	var count := 0
	var low := false
	for i in range(n / 8, n * 6 / 8):
		var v := float(d.decode_s16(i * 2)) / 32768.0
		if v < -0.12:
			low = true
		elif low and v > 0.12:
			low = false
			if first < 0:
				first = i
			else:
				count += 1
			last = i
	return float(count) * st.mix_rate / float(maxi(last - first, 1))

func flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

## Pony i und Spieler im Abstand d auf ebenem Grund aufstellen; liefert Erfolg.
func stage(i: int, d: float) -> bool:
	var p: Dictionary = w.ponies.list[i]
	var f: HeightField = w.terrain
	var at: Vector3 = p["home"]
	for k in 32:
		var a := float(k) * TAU / 32.0
		var ok := true
		for s in 11:
			var x := at.x + cos(a) * d * s / 10.0
			var z := at.z + sin(a) * d * s / 10.0
			if absf(f.height_at(x, z) - at.y) > 2.0 or f.height_at(x, z) <= f.water_surface_at(x, z) + 0.3:
				ok = false
		if not ok:
			continue
		p["pos"] = at
		p["state"] = &"graze"
		p["t"] = 60.0
		p["trust"] = 0.3
		p["tame"] = false
		p["lure"] = 0.0
		w.player.place_at(at.x + cos(a) * d, at.z + sin(a) * d)
		return true
	return false

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if await ToolGuard.await_world(self, w):
		await body()
	print("FLUTE %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

func body() -> void:
	await frames(5)
	var hand: HandTool = w.hand
	check("Floete gibt es (Stand b3019: keine)", HandTool.TOOLS.has(&"flute") and Items.has(&"flute") and hand.has_method("play_note"))
	if not hand.has_method("play_note"):
		return
	hand.connect("note_played", func(i: int): notes.append(i))
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	var pl: PlayerController = w.player
	var inv: Inventory = w.inventory
	var b: Builder = w.builder
	# Rezept
	inv.items[&"wood"] = 2
	inv.items[&"fiber"] = 1
	var no_bench := hand.craft_state(&"flute")
	b.pieces.append({"uid": 8801, "id": &"workbench", "pos": pl.position + Vector3(2, 0, 0), "rot": 0, "supported": true})
	b._reg_check()
	inv.items[&"wood"] = 1
	var short := hand.craft(&"flute")
	inv.items[&"wood"] = 2
	var made := hand.craft(&"flute")
	check("Rezept: ohne Werkbank und mit 1 Holz nicht, mit Werkbank 2 Holz + 1 Faser ja", not no_bench["ok"] and not short and made and inv.count(&"wood") == 0 and inv.count(&"fiber") == 0, "%s / %s" % [no_bench["reason"], hand.message])
	check("Floete ist kein Inventarstueck und kein Q-Werkzeug", inv.count(&"flute") == 0 and not (&"flute" in HandTool.ORDER))
	# Ohne Floete in der Hand: Ziffer waehlt wie bisher, kein Ton, keine Wirkung
	w.ponies.list[0]["lure"] = 0.0
	stage(0, 10.0)
	for k in KEYS:
		await tap(k)
	check("Floete besessen, aber nicht in der Hand: kein Ton, keine Wirkung", notes.is_empty() and float(w.ponies.list[0].get("lure", 0.0)) <= 0.0, "%d Toene" % notes.size())
	# Ueber Tab - Gepaeck in die Hand
	await tap(KEY_TAB)
	await frames(3)
	var btn := w.ui.find_child("LuggageBtn_flute", true, false) as Button
	check("Gepaeck: Zeile Floete mit Knopf Spielen", btn != null and btn.text == "Spielen")
	if btn == null:
		return
	btn.pressed.emit()
	await frames(3)
	check("in der Hand, Feld zu", hand.flute_out and not w.ui.panel_open and hand.current == &"")
	var freqs: Array[float] = []
	var bad := 0
	for i in 8:
		notes.clear()
		await tap(KEYS[i])
		var played := notes == ([i] as Array[int])
		var st: AudioStreamWAV = hand._note_players[posmod(hand._note_next - 1, 3)].stream if played else null
		var f := hz(st) if st != null else 0.0
		freqs.append(snappedf(f, 0.1))
		if not played or absf(f / float(WANT_HZ[i]) - 1.0) > 0.03:
			bad += 1
	check("Tasten 1-8: acht Toene C4..C5 (+-3 %)", bad == 0, str(freqs))
	var dry: float = hand._note_players[posmod(hand._note_next - 1, 3)].volume_db
	w.weather.force(&"rain")
	await tap(KEY_1)
	var wet: float = hand._note_players[posmod(hand._note_next - 1, 3)].volume_db
	check("bei Regen leiser (Faktor 0,6)", absf(db_to_linear(wet - dry) - 0.6) < 0.01, "%.3f" % db_to_linear(wet - dry))
	w.weather.force(&"clear")
	# Bild: Floete in der Hand
	Engine.time_scale = 0.0
	await frames(3)
	await RenderingServer.frame_post_draw
	var a := root.get_texture().get_image()
	hand.flute_out = false
	hand._apply()
	await frames(3)
	await RenderingServer.frame_post_draw
	var bb := root.get_texture().get_image()
	hand.flute_out = true
	hand._apply()
	Engine.time_scale = 1.0
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := bb.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.08:
				n += 1
	a.save_png("res://renders/t481_floete.png")
	check("Floete im Bild zu sehen (Pixel)", n > 1500, "%d px" % n)
	# Ponys: ohne Toene (Gegenprobe im selben Aufbau) und mit
	var idx := -1
	for i in w.ponies.list.size():
		if stage(i, 10.0):
			idx = i
			break
	check("Pony mit ebenem Platz gefunden", idx >= 0, "%d Ponys" % w.ponies.list.size())
	if idx >= 0:
		var p: Dictionary = w.ponies.list[idx]
		var d0 := flat(pl.position, p["pos"])
		await run(8.0)
		var still := flat(pl.position, p["pos"])
		check("8 s ohne Ton: Pony kommt nicht heran", still > d0 * 0.8, "%.1f -> %.1f m" % [d0, still])
		stage(idx, 10.0)
		d0 = flat(pl.position, p["pos"])
		for i in 8:
			await tap(KEYS[i])
			await run(1.0)
		var d1 := flat(pl.position, p["pos"])
		check("8 s mit Toenen: Abstand mindestens 30 % kleiner, nicht unter 4 m", d1 <= d0 * 0.7 and d1 >= 3.9, "%.1f -> %.1f m" % [d0, d1])
		await run(7.0)
		var d2 := flat(pl.position, p["pos"])
		check("7 s nach dem letzten Ton: noch da", float(p.get("lure", 0.0)) > 0.0 and d2 <= d1 + 0.5, "%.1f m" % d2)
		await run(4.0)
		check("10 s nach dem letzten Ton: Ende der Aufmerksamkeit", float(p.get("lure", 0.0)) <= 0.0, "%.2f" % float(p.get("lure", 0.0)))
		stage(idx, 13.0)
		await tap(KEY_3)
		check("Grenzfall 13 m (> 12): keine Wirkung", float(p.get("lure", 0.0)) <= 0.0)
		stage(idx, 11.5)
		await tap(KEY_3)
		check("Grenzfall 11,5 m: Wirkung", float(p.get("lure", 0.0)) > 0.0)
	# Gegner unveraendert: ein jagender Wolf aus gleicher Ausgangslage, einmal mit, einmal ohne Toene
	pl.place_at(pl.position.x, pl.position.z)
	var base: Vector3 = w.ponies.list[maxi(idx, 0)]["home"]
	var wolf: Dictionary = w.creatures.list[w.creatures.spawn_kind(&"wolf", base)]
	wolf["scent"] = -1.0   # Feld der natuerlichen Woelfe, spawn_kind setzt es nicht
	w.time_of_day.set_hour(23.0)   # der Schattenwolf jagt nur nachts
	await run(1.0)
	var res: Array[float] = []
	for with_flute in [false, true]:
		wolf["pos"] = base
		wolf["home"] = base
		wolf["state"] = &"chase"
		wolf["atk"] = &""
		wolf["cd"] = 0.0
		stage(maxi(idx, 0), 14.0)
		hand.select(&"")
		if with_flute:
			hand.toggle_flute()
		for i in 4:
			await tap(KEYS[i])
			await run(0.5)
		res.append(flat(pl.position, wolf["pos"]))
	check("Gegner jagt mit Floete wie ohne", res[0] < 11.0 and absf(res[0] - res[1]) < 1.5, "Wolf: %.1f m ohne, %.1f m mit (Start 14 m)" % [res[0], res[1]])
	if not hand.flute_out:
		hand.toggle_flute()
	# Q steckt weg
	await tap(KEY_Q)
	notes.clear()
	await tap(KEY_2)
	check("Q steckt die Floete weg: kein Ton mehr", not hand.flute_out and notes.is_empty())
	var d: Dictionary = w.save_dict()
	check("Spielstand merkt den Besitz", "flute" in (d["hand"]["owned"] as Array))
