extends SceneTree

## T366: Hinweis "Zu steil - mit Kletterausruestung moeglich" an einem Hang ueber 45 Grad ohne Ausruestung (einmal je 10 s). Echte Physikschritte (60 Hz, ein
## Schritt je Bild) auf einer Rampe (headless) und in der echten Welt (Meldung kommt im HUD an). Aufruf ueber tools/climb_hint_check.sh.

const TEXT := "Zu steil - mit Kletterausruestung moeglich"
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func ramp(slope: float, water := -1000.0) -> HeightField:
	var cfg := WorldConfig.new()
	cfg.resolution = 64
	cfg.size_m = 126.0
	var f := HeightField.new()
	f.generate(cfg)
	var n := cfg.resolution
	for j in n:
		for i in n:
			f.heights[j * n + i] = 100.0 + slope * maxf(0.0, (j - n * 0.5) * f.cell)   # steigt nach +z ab Kartenmitte
	f.water_level = water   # Standard: kein Wasser
	f.lake_map.lake_id.fill(-1)
	return f

## Geht `seconds` lang mit W gegen den Hang. Liefert {notes: [Zeit der Meldungen], dz: Weg, up: Hoehengewinn}.
func walk(deg: float, gear: bool, seconds: float, in_water := false) -> Dictionary:
	var pl := PlayerController.new()
	pl.setup(ramp(tan(deg_to_rad(deg)), 100.4 if in_water else -1000.0), null)
	pl.can_climb = gear
	pl.place_at(0.0, 0.0)
	pl.yaw = PI   # Blick nach +z (bergauf)
	var notes := []
	var t := [0.0]
	var texts := []
	pl.notice.connect(func(s: String):
		notes.append(snappedf(t[0], 0.01))
		texts.append(s))
	var y0 := pl.position.y
	var z0 := pl.position.z
	var gain := 0.0
	var wet := false
	for i in int(seconds * 60.0):
		t[0] += 1.0 / 60.0
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		gain = maxf(gain, pl.position.y - y0)
		wet = wet or pl.in_water
	var out := {"notes": notes, "texts": texts, "dz": pl.position.z - z0, "up": gain, "wet": wet}
	pl.free()
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 500.0)
	await process_frame
	var a := walk(60.0, false, 25.0)
	var first: float = a["notes"][0] if not (a["notes"] as Array).is_empty() else -1.0
	var gaps_ok: bool = (a["notes"] as Array).size() == 3 and absf(a["notes"][1] - a["notes"][0] - 10.0) < 0.1 and absf(a["notes"][2] - a["notes"][1] - 10.0) < 0.1
	var short := walk(60.0, false, 3.0)
	check("60 Grad ohne Ausruestung: blockiert (kein Hoehengewinn > 0,2 m in 3 s)", short["up"] <= 0.2, "%.3f m, Weg %.3f m" % [short["up"], short["dz"]])
	check("... Hinweis erscheint sofort und in 25 s genau dreimal im Abstand von 10 s", first >= 0.0 and first < 0.1 and gaps_ok, str(a["notes"]))
	check("... Wortlaut woertlich", (a["texts"] as Array).all(func(s): return s == TEXT) and not (a["texts"] as Array).is_empty(), str(a["texts"].slice(0, 1)))
	var g := walk(60.0, true, 10.0)
	check("60 Grad mit Ausruestung: begehbar wie bisher (T78), kein Hinweis", g["up"] > 5.0 and (g["notes"] as Array).is_empty(), "Hoehe %.1f m, Weg %.1f m, Meldungen %s" % [g["up"], g["dz"], str(g["notes"])])
	var flat := walk(0.0, true, 3.0)
	var easy := walk(44.0, false, 3.0)
	check("44 Grad ohne Ausruestung: begehbar wie bisher, kein Hinweis (Weg %.1f m gegen %.1f m eben)" % [easy["dz"], flat["dz"]], easy["dz"] > flat["dz"] * 0.6 and (easy["notes"] as Array).is_empty(), str(easy["notes"]))
	var wall := walk(70.0, false, 12.0)
	check("Grenzfall 70 Grad ohne Ausruestung: auch mit Ausruestung unmoeglich, also KEIN Hinweis", wall["up"] <= 0.2 and (wall["notes"] as Array).is_empty(), "Meldungen %s" % str(wall["notes"]))
	var wet := walk(60.0, false, 5.0, true)
	check("Grenzfall im Wasser (0,4 m tief am Hangfuss): Ausruestung hilft dort nicht, kein Hinweis, kein Hoehengewinn", wet["wet"] and (wet["notes"] as Array).is_empty() and wet["up"] <= 0.2, "im Wasser %s, Meldungen %s, Hoehe %.2f m" % [str(wet["wet"]), str(wet["notes"]), wet["up"]])
	var rare := walk(60.0, false, 9.0)
	check("Kein Spam: 9 s gegen die Wand = eine Meldung", (rare["notes"] as Array).size() == 1, str(rare["notes"]))
	await world_part()
	print("CLIMB-HINT %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)

## In der echten Welt: eine 52 bis 63 Grad steile Flanke, W gegen den Hang, die Meldung steht im HUD.
func world_part() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 5:
		await process_frame
	var f: HeightField = w.terrain
	var pl: PlayerController = w.player
	w.time_of_day.hours_per_second = 0.0
	pl.set_physics_process(false)
	var found := false
	var spot := Vector2.ZERO
	var dir := Vector2.ZERO
	for gx in range(-400, 401, 4):
		if found:
			break
		for gz in range(-400, 401, 4):
			var x := float(gx)
			var z := float(gz)
			if f.height_at(x, z) < f.water_level + 5.0 or f.height_at(x, z) > 150.0:
				continue
			for k in 4:
				var ang := float(k) / 4.0 * TAU
				var d := Vector2(sin(ang), -cos(ang))
				var ok := true
				for seg in 4:
					var gr := (f.height_at(x + d.x * float(seg + 1) * 2.0, z + d.y * float(seg + 1) * 2.0) - f.height_at(x + d.x * float(seg) * 2.0, z + d.y * float(seg) * 2.0)) / 2.0
					ok = ok and gr > 1.3 and gr < 2.0
				if ok:
					spot = Vector2(x, z)
					dir = d
					found = true
					break
			if found:
				break
	check("Welt: steile Flanke gefunden", found, "%s" % str(spot))
	if not found:
		return
	pl.can_climb = false
	w.hand.owned.erase(&"climbing")
	pl.place_at(spot.x, spot.y)
	pl.yaw = atan2(-dir.x, -dir.y)
	pl.rotation.y = pl.yaw
	var y0 := pl.position.y
	var seen := []
	pl.notice.connect(func(s: String): seen.append(s))
	for i in 240:   # 4 s, W gehalten (echte Taste)
		if i == 0:
			var ev := InputEventKey.new()
			ev.physical_keycode = KEY_W
			ev.keycode = KEY_W
			ev.pressed = true
			Input.parse_input_event(ev)
			Input.flush_buffered_events()
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
		await process_frame
	var ev2 := InputEventKey.new()
	ev2.physical_keycode = KEY_W
	ev2.keycode = KEY_W
	ev2.pressed = false
	Input.parse_input_event(ev2)
	Input.flush_buffered_events()
	check("Welt: ohne Ausruestung am Hang nicht hinauf (<= 0,5 m)", pl.position.y - y0 <= 0.5, "%.2f m" % (pl.position.y - y0))
	check("Welt: Meldung kam genau einmal und steht im HUD", seen == [TEXT] and str(w.ui._flash) == TEXT, "%s / HUD '%s'" % [str(seen), str(w.ui._flash)])
