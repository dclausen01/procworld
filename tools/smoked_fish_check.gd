extends SceneTree

## T553: Räucherfisch. Welt "klein" Seed 1337, Lagerfeuer am Start; Herstellen und Essen ueber echte Mausklicks im Tab-Fenster, die 8 s laufen in
## Spielzeit. Rezept nur am brennenden Feuer (weg vom Feuer, Feuer aus, ohne Torf: gesperrt mit Grund), genau 1 Fisch + 1 Torf, Abbruch durch Weglaufen
## gibt beides zurueck, Speichern waehrend des Raeucherns verliert nichts, Essen bei 1 Viertel: sofort alle Herzen (auch im Bild), 10 min satt; volle
## Herzen: Meldung, der Fisch bleibt; laufender Eintopf stoert nicht; Brot-Restzeit wird nicht gekuerzt; zaehlt fuer Aufgaben nicht als Eintopf.

var fails := 0
var w: Node
var p: Node
var said: Array[String] = []
var quests: Array = []
var fire_at := Vector3.ZERO
const UID := 900
const ID := &"smoked_fish"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func click(c: Control) -> void:
	var at: Vector2 = root.get_final_transform() * c.get_global_rect().get_center()
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	Input.parse_input_event(move)
	Input.flush_buffered_events()
	await frames(2)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.position = at
		ev.global_position = at
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

## Tab auf, Knopf in Sicht holen, klicken, Tab zu. {found, disabled, text der Zeile, px}
func use(btn_name: String, do_click := true) -> Dictionary:
	await key(KEY_TAB)
	await frames(4)
	var out := {"found": false, "disabled": true, "row": "", "inside": false}
	var btn: Button = w.ui.find_child(btn_name, true, false)
	if btn != null:
		var scroll: Node = btn.get_parent()
		while scroll != null and not scroll is ScrollContainer:
			scroll = scroll.get_parent()
		if scroll != null:
			(scroll as ScrollContainer).ensure_control_visible(btn)
			await frames(3)
			btn = w.ui.find_child(btn_name, true, false)
		out["found"] = true
		out["disabled"] = btn.disabled
		out["inside"] = Rect2(Vector2.ZERO, root.get_visible_rect().size).encloses(btn.get_global_rect())
		var row: Node = w.ui.find_child(btn_name.replace("Btn", ""), true, false)
		if row != null:
			for l in row.find_children("*", "Label", true, false):
				out["row"] += (l as Label).text + " / "
		if do_click:
			await click(btn)
	await key(KEY_TAB)
	await frames(2)
	return out

func n(id: StringName) -> int:
	return w.inventory.count(id)

func shot() -> Image:
	await frames(2)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

## Rote Pixel in der Herzleiste (nur die Leiste, Canvas -> Fenster).
func red() -> int:
	var c: Control = w.ui._hearts
	var xf := root.get_final_transform() * c.get_global_transform_with_canvas()
	var img := await shot()
	var q := Rect2i(xf * Rect2(Vector2.ZERO, c.size)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	var k := 0
	for y in range(q.position.y, q.end.y):
		for x in range(q.position.x, q.end.x):
			var a := img.get_pixel(x, y)
			if a.r > 0.6 and a.g < 0.4 and a.b < 0.4:
				k += 1
	return k

func stand(d: float) -> void:
	p.position = Vector3(fire_at.x, w.terrain.height_at(fire_at.x, fire_at.z + d) + 0.1, fire_at.z + d)
	p.velocity = Vector3.ZERO
	p.reset_fall()
	await frames(3)

func fire(burn: float) -> void:
	w.builder.restore([{"uid": UID, "id": &"campfire", "pos": fire_at, "rot": 0, "supported": true, "burn": burn}] as Array[Dictionary], UID + 2)
	await frames(3)

func bag(d: Dictionary) -> void:
	w.inventory.items = d
	said.clear()
	quests.clear()

## Wartet in Spielzeit (bei langsamen Bildern laeuft sie langsamer als die Uhr).
func wait_idle(max_s: float) -> float:
	var t := 0.0
	while not w.cooking.active.is_empty() and t < max_s:
		await process_frame
		t += w.get_process_delta_time()
	return t

func hurt(q: int) -> void:
	w.vitals.quarters = q
	w.vitals.heal_left = 0
	w.vitals.since_hit = 0.0   # die langsame Selbstheilung bleibt aus dem Spiel
	w.vitals.changed.emit()

func _initialize() -> void:
	ToolGuard.watch(self, 420.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	root.scaling_3d_scale = 0.25   # hier zaehlt nur die Oberflaeche
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w._autosave_t = -1e12
	w.water_skin.notice.connect(func(t: String): said.append(t))
	w.cooking.meal_done.connect(func(o: StringName): quests.append(o))
	var s: Vector2 = w.terrain.find_spawn()
	fire_at = Vector3(s.x, w.terrain.height_at(s.x, s.y), s.y)

	# 1: Sperren mit Grund
	await fire(600.0)
	await stand(1.6)
	bag({&"fish": 2, &"peat": 2})
	var r := await use("CraftBtn_smoked_fish", false)
	check("Rezept am brennenden Feuer frei, Knopf im Bild", r["found"] and not r["disabled"] and r["inside"], str(r))
	if not r["found"]:
		print("RAEUCHERFISCH ROT (%d Fehler: Rezept fehlt)" % fails)
		quit(1)
		return
	check("Name mit Umlaut, Kosten 1 Fisch + 1 Torf", str(r["row"]).contains("Räucherfisch") and str(r["row"]).contains("1 Fisch, 1 Torf"), r["row"])
	await stand(6.0)
	r = await use("CraftBtn_smoked_fish")
	check("6 m weg: gesperrt mit Grund", r["disabled"] and str(r["row"]).contains("Räuchern braucht ein Feuer") and n(&"fish") == 2, r["row"])
	await stand(1.6)
	w.builder.restore([{"uid": UID, "id": &"fireplace", "pos": fire_at, "rot": 0, "supported": true}] as Array[Dictionary], UID + 2)
	w.weather.force(&"rain")
	w.weather.rain = 1.0
	await frames(3)
	r = await use("CraftBtn_smoked_fish")
	check("Kamin im Freien bei Regen: gesperrt mit Grund", r["disabled"] and str(r["row"]).contains("Feuer ist aus") and n(&"peat") == 2, r["row"])
	w.weather.force(&"clear")
	w.weather.rain = 0.0
	await fire(600.0)
	bag({&"fish": 2})
	r = await use("CraftBtn_smoked_fish")
	check("ohne Torf gesperrt", r["disabled"] and str(r["row"]).contains("Torf") and n(&"fish") == 2, r["row"])

	# 2: Herstellen in Echtzeit
	bag({&"fish": 2, &"peat": 2})
	await use("CraftBtn_smoked_fish")
	check("Start nimmt genau 1 Fisch + 1 Torf, noch kein Ergebnis", n(&"fish") == 1 and n(&"peat") == 1 and n(ID) == 0 and not w.cooking.active.is_empty(), str(w.inventory.items))
	check("Fortschritt ueber dem Feuer", w.cooking._bar.visible and w.cooking._bar.text.contains("Räucherfisch"), w.cooking._bar.text)
	r = await use("CraftBtn_smoked_fish")
	check("waehrenddessen kein zweiter", r["disabled"] and str(r["row"]).contains("räuchert schon") and n(&"fish") == 1, r["row"])
	var d: Dictionary = w.save_dict()
	check("Speichern waehrenddessen verliert nichts (2 Fisch, 2 Torf im Stand)", int(d["inventory"].get("fish", 0)) == 2 and int(d["inventory"].get("peat", 0)) == 2, str(d["inventory"]))
	var left: float = w.cooking.active["left"]
	var took := await wait_idle(12.0)
	check("nach 8 s im Gepaeck: 1 Räucherfisch", n(ID) == 1 and n(&"fish") == 1 and n(&"peat") == 1 and absf(took - left) < 1.5, "Rest %.1f s, gewartet %.1f s, %s" % [left, took, str(w.inventory.items)])
	check("Meldung und Aufgabe: kein Eintopf", said.back() == "Räucherfisch ist fertig - im Gepaeck" and quests == [ID], "%s %s" % [str(said), str(quests)])

	# 3: Abbruch
	bag({&"fish": 1, &"peat": 1})
	await use("CraftBtn_smoked_fish")
	var gone := n(&"fish") == 0
	await stand(6.0)
	await frames(5)
	check("Weglaufen bricht ab: Fisch und Torf zurueck", gone and n(&"fish") == 1 and n(&"peat") == 1 and n(ID) == 0 and w.cooking.active.is_empty(), str(said))

	# 4: Essen
	bag({ID: 5})
	w.satiety.left = 0.0
	hurt(1)
	var low := await red()
	r = await use("LuggageBtn_smoked_fish")
	var full: int = w.vitals.max_quarters()
	check("bei 1 Viertel sofort alle Herzen, genau 1 gegessen", r["found"] and w.vitals.quarters == full and n(ID) == 4, "%d/%d, %s" % [w.vitals.quarters, full, r["row"]])
	check("10 min satt", absf(w.satiety.left - 600.0) < 5.0, "%.1f s" % w.satiety.left)
	await frames(10)
	var high := await red()
	check("Herzleiste im Bild: mehr als doppelt so viel Rot", low > 0 and high > 2 * low, "%d -> %d Pixel" % [low, high])
	said.clear()
	await use("LuggageBtn_smoked_fish")
	check("volle Herzen: Meldung, Fisch bleibt", n(ID) == 4 and said == ["Deine Herzen sind voll"], str(said))
	w.satiety.left = 0.0
	await use("LuggageBtn_smoked_fish")
	check("volle Herzen und hungrig: Fisch bleibt trotzdem", n(ID) == 4 and w.satiety.left == 0.0)
	hurt(2)
	w.vitals.heal_over(4, 20.0, true)
	await use("LuggageBtn_smoked_fish")
	check("waehrend ein Eintopf heilt: geht", w.vitals.quarters == full and n(ID) == 3)
	w.satiety.meal(&"bread")
	hurt(full - 1)
	await use("LuggageBtn_smoked_fish")
	check("nach Brot: Restzeit bleibt bei 20 min", n(ID) == 2 and w.satiety.left > 1150.0 and w.satiety.food == &"bread", "%.0f s" % w.satiety.left)

	# 5: Spielstand
	d = JSON.parse_string(JSON.stringify(w.save_dict()))
	check("Spielstand: 2 Räucherfisch reisen mit", int(d["inventory"].get("smoked_fish", 0)) == 2, str(d["inventory"]))
	print("RAEUCHERFISCH %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails else 0)
