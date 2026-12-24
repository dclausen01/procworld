extends SceneTree

## T321: Kraeuter. Welt Seed 1337: Jahreszeiten und Inseltypen ueber alle Plaetze der Welt, Ernte mit E an der Pflanze (Bild), Nachwachsen,
## Kraeuter-Eintopf am echten Feuer mit Topf per Klick, vier Wirkungen, nur eine gleichzeitig, Spielstand. Gegenprobe: am Stand ohne T321 rot.

var fails := 0
var w: Node
var b: Node
var p: Node
var farm: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff_px(a: Image, c: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := c.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.12:
				n += 1
	return n

## n Sekunden Ofenzeit in 0,1-s-Schritten ueber dieselbe Funktion, die _process aufruft.
func run(sec: float) -> void:
	var s := 0.0
	while s < sec - 0.0001:
		farm.advance(0.1, 0.0)
		s += 0.1

func st(uid: int) -> Dictionary:
	return b.piece_by_uid(uid)

func inv(m: StringName) -> int:
	return w.inventory.count(m)

## Ersten Platz in Ringen um c, an dem sich id setzen laesst: uid oder -1.
func put(id: StringName, c: Vector3) -> int:
	for r in range(3, 150, 4):
		for k in 24:
			var q := Vector2.from_angle(TAU * k / 24.0) * float(r)
			var pt := Vector3(c.x + q.x, 0.0, c.z + q.y)
			pt.y = w.terrain.height_at(pt.x, pt.z)
			if pt.y <= w.terrain.water_level + 0.5:
				continue
			if absf(w.terrain.height_at(pt.x, pt.z + 1.7) - pt.y) > 0.35 or absf(w.terrain.height_at(pt.x + 1.5, pt.z) - pt.y) > 0.5:
				continue   # ebener Platz: der Spieler soll 1,7 m davor auf gleicher Hoehe stehen
			var uid: int = b.place(id, pt, 0)
			if uid > 0:
				return uid
	return -1

func key(k: Key, shift := false) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.shift_pressed = shift
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(3)

func mouse(btn: MouseButton, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = btn
	ev.pressed = down
	ev.position = root.get_visible_rect().size * 0.5
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func look(target: Vector3) -> void:
	var d: Vector3 = (target - (p.position + Vector3(0, p.eye_height, 0))).normalized()
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw
	p.pitch = asin(d.y)
	p.camera.rotation.x = p.pitch

func ground(x: float, z: float) -> Vector3:
	return Vector3(x, w.terrain.height_at(x, z), z)

func click_at(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = root.get_final_transform() * at
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

func n_of(m: StringName) -> int:
	return int(w.inventory.count(m))

func stand(at: Vector3) -> void:
	p.position = at + Vector3(0, 0.05, 0)
	p.velocity = Vector3.ZERO
	p.reset_fall()

func flat_spot() -> Vector2:
	var t = w.terrain
	var best := Vector2.ZERO
	var rough := 1e9
	for k in 1500:
		var q := Vector2.from_angle(k * 2.399) * (10.0 + k * 0.4) + Vector2(p.position.x, p.position.z)
		var h: float = t.height_at(q.x, q.y)
		if h < t.water_level + 2.0:
			continue
		var r := 0.0
		for dz in range(-60, 13, 6):
			for dx in [-4.0, 0.0, 4.0]:
				r = maxf(r, absf(t.height_at(q.x + dx, q.y + dz) - h))
		if r < rough:
			rough = r
			best = q
		if rough < 1.0:
			break
	return best

func open_panel() -> void:
	w.ui.close_panel()
	await frames(2)
	w.ui.open_panel()
	await frames(6)

func press_button(name: String) -> bool:
	var btn: Button = w.ui.find_child(name, true, false) as Button
	if btn == null:
		return false
	var sc: Node = btn.get_parent()
	while sc != null and not sc is ScrollContainer:
		sc = sc.get_parent()
	if sc != null:
		(sc as ScrollContainer).ensure_control_visible(btn)
		await frames(3)
	await click_at(btn.get_global_rect().get_center())
	await frames(4)
	return true

func text_of(name: String) -> String:
	var l: Label = w.ui.find_child(name, true, false) as Label
	return l.text if l != null else ""

## Alle Kraeuterplaetze der Welt, gezaehlt je Art: {"low": {art: n}, "high": {art: n}}.
func census(season: int, isle: StringName) -> Dictionary:
	var hs = load("res://scripts/herbs.gd")
	var out := {"low": {}, "high": {}}
	var patch = hs.patch_noise(w.terrain.config.world_seed)
	var half: float = w.terrain.config.size_m * 0.5
	for j in range(floori(-half / hs.CELL), ceili(half / hs.CELL)):
		for i in range(floori(-half / hs.CELL), ceili(half / hs.CELL)):
			var m: Dictionary = hs.cell_member(w.terrain, patch, "0_0", i, j)
			if m.is_empty():
				continue
			var k: StringName = hs.species(m, season, isle)
			if k == &"":
				continue
			var d: Dictionary = out["high" if (m["pos"] as Vector3).y > hs.HIGH_M else "low"]
			d[k] = int(d.get(k, 0)) + 1
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 570.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	b = w.builder
	p = w.player
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.wildlife.process_mode = Node.PROCESS_MODE_DISABLED
	var herbs = w.get("herbs")
	if herbs == null:
		check("Kraeuter vorhanden", false, "alter Stand, Rezepte mit Kraut: 0")
		print("HERBS-CHECK ROT (%d Fehler)" % fails)
		quit(1)
		return
	var hs = load("res://scripts/herbs.gd")
	var ws = w.water_skin

	# ---- Jahreszeiten und Inseltypen
	var spring := census(0, &"heimat")
	var summer := census(1, &"heimat")
	var autumn := census(2, &"heimat")
	var winter := census(3, &"heimat")
	var sum := func(d: Dictionary, k: StringName) -> int: return int(d["low"].get(k, 0)) + int(d["high"].get(k, 0))
	check("Fruehling: keine Kraeuter", spring["low"].is_empty() and spring["high"].is_empty(), str(spring))
	check("Sommer: Rosmarin und Thymian > 0, Salbei und Beifuss 0", sum.call(summer, &"rosemary") > 0 and sum.call(summer, &"thyme") > 0 and sum.call(summer, &"sage") == 0 and sum.call(summer, &"mugwort") == 0, str(summer))
	check("Herbst: Salbei und Beifuss > 0", sum.call(autumn, &"sage") > 0 and sum.call(autumn, &"mugwort") > 0 and sum.call(autumn, &"thyme") == 0, str(autumn))
	check("Winter: unter 120 m nichts, darueber nur Salbei (> 0)", winter["low"].is_empty() and winter["high"].keys() == [&"sage"], str(winter))
	var nord: int = sum.call(census(2, &"nord"), &"sage")
	var wald: int = sum.call(census(2, &"mischwald"), &"sage")
	var ratio: float = float(nord) / maxf(float(wald), 1.0)
	check("Salbei auf Nord 3,0 +- 0,6 x Mischwald (gleiche Flaeche)", absf(ratio - 3.0) <= 0.6, "%d / %d = %.2f" % [nord, wald, ratio])
	for pair in [[1, &"rosemary", &"fels"], [1, &"thyme", &"mischwald"], [2, &"mugwort", &"moor"]]:
		var a: int = sum.call(census(pair[0], pair[2]), pair[1])
		var c: int = sum.call(census(pair[0], &"heimat"), pair[1])
		check("%s haeufiger auf %s" % [pair[1], pair[2]], absf(float(a) / maxf(float(c), 1.0) - 3.0) <= 0.6, "%d / %d" % [a, c])

	# ---- Ernte mit E, Bild, Nachwachsen
	for k in 14:   # Sommer ueber die Spielzeit (die Welt rechnet die Jahreszeit jedes Bild daraus)
		w.time_of_day.day = k
		if Seasons.index(Seasons.season_day(w.time_of_day.total_hours())) == 1:
			break
	var target := {}
	var patch = hs.patch_noise(w.terrain.config.world_seed)
	var pc := Vector2(p.position.x, p.position.z)
	for r in range(0, 120):
		for k in 40:
			var q: Vector2 = pc + Vector2.from_angle(TAU * k / 40.0) * r * hs.CELL
			var m: Dictionary = hs.cell_member(w.terrain, patch, herbs.seg_key, floori(q.x / hs.CELL), floori(q.y / hs.CELL), herbs.avoid)
			if not m.is_empty() and not m["high"] and hs.species(m, 1, w.terrain.config.island_type) != &"":
				target = m
				break
		if not target.is_empty():
			break
	var at: Vector3 = target["pos"]
	var kind: StringName = hs.species(target, 1, w.terrain.config.island_type)
	stand(ground(at.x, at.z + 1.6))
	await frames(3)
	herbs.update(p.position, true)
	look(at + Vector3(0, 0.2, 0))
	await frames(8)
	var huds := w.find_children("*", "CanvasLayer", true, false)
	var hud := func(on: bool) -> void:
		for l: CanvasLayer in huds:
			l.visible = on
	hud.call(false)
	var before_img := await shot()
	before_img.save_png(OS.get_environment("TMPDIR") + "/herb_before.png")
	hud.call(true)
	await frames(2)
	w.inventory.items = {}
	print("INFO season=%d angebote=%s" % [Seasons.index(herbs.season_day), str(herbs.offers().map(func(o): return o["text"]))])
	await key(KEY_E)
	await frames(8)
	hud.call(false)
	var after_img := await shot()
	after_img.save_png(OS.get_environment("TMPDIR") + "/herb_after.png")
	hud.call(true)
	check("E an der Pflanze: genau 1 Kraut im Gepaeck", n_of(kind) == 1 and w.inventory.items.size() == 1, "%s %s" % [kind, str(w.inventory.items)])
	# nur die Farbe des Krauts an seiner Stelle zaehlen: das Gras weht, ein Ganzbild-Vergleich waere immer "anders"
	var sp: Vector2 = root.get_final_transform() * p.camera.unproject_position(at + Vector3(0, 0.15, 0))
	var box := Rect2i(Vector2i(sp) - Vector2i(70, 55), Vector2i(140, 110))
	var tinted := func(img: Image) -> int:
		var n := 0
		for y in range(box.position.y, box.end.y):
			for x in range(box.position.x, box.end.x):
				var c := img.get_pixel(x, y)
				if c.b > c.g + 0.04 or c.r > c.g + 0.15:
					n += 1
		return n
	var n0: int = tinted.call(before_img)
	var n1: int = tinted.call(after_img)
	check("... im Bild: die Blueten des Krauts sind da und nach dem Ernten weg", n0 >= 200 and n1 <= n0 / 10, "%d -> %d Pixel" % [n0, n1])
	var again: StringName = herbs.harvest(target["key"])
	w.time_of_day.day += 1
	var day1: StringName = herbs.herb_at(target)
	w.time_of_day.day += 1
	var day2: StringName = herbs.herb_at(target)
	check("Nachwachsen nach 2 Spieltagen (vorher leer)", again == &"" and day1 == &"" and day2 == kind, "nach 1 Tag '%s', nach 2 '%s'" % [day1, day2])
	w.time_of_day.day -= 2
	var st: Dictionary = herbs.state()
	herbs.restore({})
	herbs.restore(st)
	check("Spielstand: die Ernte bleibt gemerkt", herbs.herb_at(target) == &"" and w.save_dict().has("kraeuter"), str(st.keys()))

	# ---- Eintopf am Feuer mit Topf
	var spot := flat_spot()
	stand(ground(spot.x, spot.y))
	await frames(3)
	var fire := -1
	var pot := -1
	for k in 40:
		var q := spot + Vector2.from_angle(k * 2.4) * (2.0 + k * 0.5)
		w.inventory.items = {&"stone": 30, &"wood": 30, &"fiber": 30, &"gunpowder": 5, &"pot": 1}
		fire = b.place(&"campfire", ground(q.x, q.y), 0)
		if fire > 0:
			var fp: Vector3 = b.piece_by_uid(fire)["pos"]
			pot = b.place(&"pot", ground(fp.x, fp.z + 1.2), 0)
			stand(ground(fp.x, fp.z + 2.0))
			break
	w.weather.rain = 0.0
	await frames(5)
	w.inventory.items = {&"water": 1, &"mushroom": 1, &"rosemary": 1}
	await open_panel()
	var why := text_of("CraftState_stew_rosemary")
	var btn: Button = w.ui.find_child("CraftBtn_stew_rosemary", true, false) as Button
	check("Ein Kraut reicht nicht (2 gleiche noetig); Rezepte ohne Kraut unsichtbar", btn != null and btn.disabled and why.contains("Rosmarin") and w.ui.find_child("CraftBtn_stew_sage", true, false) == null, "'%s'" % why)
	w.inventory.items = {&"water": 1, &"mushroom": 1, &"rosemary": 2}
	await open_panel()
	var row := text_of("CraftState_stew_rosemary")
	check("T541: Zeile nennt das Ergebnis", row.ends_with("-> 1 Rosmarin-Eintopf"), "'%s'" % row)
	await press_button("CraftBtn_stew_rosemary")
	w.ui.close_panel()
	var hint: String = w.cooking.pot_hint(b.piece_by_uid(pot))
	check("T541: Topf-Hinweis und Balken nennen das Gericht", hint.begins_with("Rosmarin-Eintopf kocht") and w.cooking._bar.text.begins_with("Rosmarin-Eintopf"), "'%s' / '%s'" % [hint, w.cooking._bar.text])
	w.cooking.advance(8.1)
	await frames(3)
	check("Klick am Feuer: nach 8 s ein Rosmarin-Eintopf, Zutaten weg", pot > 0 and n_of(&"stew_rosemary") == 1 and n_of(&"rosemary") == 0 and n_of(&"water") == 0, str(w.inventory.items))
	w.inventory.items = {&"coconut": 1, &"mushroom": 1, &"sage": 2}
	ws.craft(&"stew_sage")
	w.cooking.advance(8.1)
	check("Kokosnuss statt Wasser", n_of(&"stew_sage") == 1 and n_of(&"coconut") == 0, str(w.inventory.items))

	# ---- Wirkungen
	var v = w.vitals
	v.restore()
	var h0: int = v.heart_slots()
	var q0: int = v.quarters
	var hb: Control = w.ui._hearts
	await frames(5)
	var img0 := await shot()
	w.inventory.items = {&"stew_rosemary": 1, &"stew_sage": 1, &"stew_thyme": 1, &"stew_mugwort": 1}
	await open_panel()
	await press_button("LuggageBtn_stew_rosemary")
	w.ui.close_panel()
	await frames(5)
	var img1 := await shot()
	img1.save_png(OS.get_environment("TMPDIR") + "/hearts.png")
	var xf: Transform2D = root.get_final_transform() * hb.get_global_transform_with_canvas()
	var rect := Rect2i((xf * Rect2(-60, 0, hb.size.x + 60, hb.size.y)).abs())
	var px := diff_px(img0.get_region(rect), img1.get_region(rect))
	check("Rosmarin (Klick 'Essen'): %d -> %d Herzen, gefuellt" % [h0, h0 + 1], v.heart_slots() == h0 + 1 and v.quarters == q0 + 4, "%d Viertel" % v.quarters)
	check("... im Bild: ein Herz mehr", px >= 250, "%d Pixel" % px)
	v.advance(479.0)
	var still: int = v.heart_slots()
	v.advance(1.5)
	check("... 8 min, danach wieder %d; Viertel darueber verfallen" % h0, still == h0 + 1 and v.heart_slots() == h0 and v.quarters == q0, "%d Herzen, %d Viertel" % [v.heart_slots(), v.quarters])
	v.set_buff(&"rosemary", 1.0)
	v.drain(v.quarters - h0 * 4)
	var at_h: int = v.quarters
	v.advance(1.1)
	check("Grenzfall: Ende bei genau %d Herzen Fuellstand -> bleibt voll, nicht 0" % h0, at_h == h0 * 4 and v.quarters == h0 * 4, "%d -> %d Viertel" % [at_h, v.quarters])
	v.set_buff(&"rosemary", 100.0)
	var said := []
	ws.notice.connect(func(t): said.append(t))
	ws.eat_herb_stew(&"stew_sage")
	check("Zweiter Eintopf ersetzt den ersten (Meldung), nichts addiert", v.buff == &"sage" and v.heart_slots() == h0 and said.any(func(t): return t.contains("ersetzt Rosmarin")), str(said))
	# Salbei: Takt des kalten Wassers
	var cold = w.cold
	w.weather.force_season(10.5)
	var was_swim: bool = p.swimming
	var ticks := func(buffed: bool) -> Array:
		v.restore()
		if buffed:
			v.set_buff(&"sage", 1000.0)
		else:
			v.set_buff(&"", 0.0)
		cold.set("_t", -1.0)
		var times := []
		var t := 0.0
		var last: int = v.quarters
		while times.size() < 3 and t < 60.0:
			p.swimming = true
			cold.advance(0.05)
			t += 0.05
			if v.quarters < last:
				times.append(t)
				last = v.quarters
		p.swimming = was_swim
		return times
	var plain: Array = ticks.call(false)
	var salbei: Array = ticks.call(true)
	var gp: float = plain[2] - plain[1]
	var gs: float = salbei[2] - salbei[1]
	check("Salbei: Schadenstakt im kalten Wasser doppelt so lang (+- 5 %)", absf(gs / gp - 2.0) <= 0.1, "%.2f s -> %.2f s" % [gp, gs])
	# Thymian: Nachwachsen im Sitzen
	var regrow := func(buff: StringName, sit: bool) -> int:
		v.restore()
		v.set_buff(buff, 1000.0 if buff != &"" else 0.0)
		v.drain(v.quarters - 1)
		v.since_hit = 1000.0
		v.sitting = sit
		for k in 800:   # T545: 40 s
			v.advance(0.05)
		return v.quarters - 1
	var r_plain: int = regrow.call(&"", true)
	var r_thyme: int = regrow.call(&"thyme", true)
	var r_stand: int = regrow.call(&"thyme", false)
	var r_stand_plain: int = regrow.call(&"", false)
	check("Thymian: im Sitzen doppeltes Nachwachsen, im Stehen normal (40 s: 4 Viertel, mit Thymian 8)", r_plain == 4 and r_thyme == 8 and r_stand == 4 and r_stand_plain == 4, "sitzend %d, sitzend mit Thymian %d, stehend mit Thymian %d, stehend %d Viertel" % [r_plain, r_thyme, r_stand, r_stand_plain])
	# T545: Zeit bis ein Herz voll ist, ab dem Treffer in 1/60-s-Schritten; Kaelte haelt an; der Eintopf heilt weiter alle 5 s
	var heart_s := func(buff: StringName, sit: bool, cold: bool) -> float:
		v.restore()
		v.set_buff(buff, 1000.0 if buff != &"" else 0.0)
		v.drain(6)
		v.sitting = sit
		v.no_regen = cold
		var start: int = v.quarters
		var t := 0.0
		while v.quarters < start + 4 and t < 120.0:
			v.advance(1.0 / 60.0)
			t += 1.0 / 60.0
		v.no_regen = false
		return t
	var h_plain: float = heart_s.call(&"", false, false)
	var h_thyme: float = heart_s.call(&"thyme", true, false)
	var h_cold: float = heart_s.call(&"thyme", true, true)
	check("T545 ein Herz nach dem Treffer: 15 + 40 s, mit Thymian im Sitzen 15 + 20 s, bei Kaelte nie", absf(h_plain - 55.0) <= 0.1 and absf(h_thyme - 35.0) <= 0.1 and h_cold >= 119.9, "%.2f / %.2f / %.2f s" % [h_plain, h_thyme, h_cold])
	v.set_buff(&"", 0.0)
	v.restore()
	v.sitting = false
	v.drain(6)   # setzt die Wartefrist: in den ersten 10 s heilt nur der Eintopf
	var hq: int = v.quarters
	v.heal_over(4, 20.0)
	for k in 612:
		v.advance(1.0 / 60.0)
	check("T545 Eintopf unveraendert: 2 Viertel in den ersten 10 s", v.quarters - hq == 2 and v.heal_left == 2, "+%d, offen %d" % [v.quarters - hq, v.heal_left])
	v.heal_left = 0
	# Beifuss: Wasserschlauch
	v.restore()
	v.set_buff(&"", 0.0)
	w.inventory.items = {}
	ws.fill(&"source")
	var f0 := n_of(&"water")
	ws.eat_herb_stew(&"stew_mugwort")
	w.inventory.items = {&"stew_mugwort": 1}
	v.set_buff(&"", 0.0)
	ws.eat_herb_stew(&"stew_mugwort")
	ws.fill(&"source")
	check("Beifuss: Schlauch fasst das Doppelte", f0 == 3 and n_of(&"water") == 6, "%d -> %d" % [f0, n_of(&"water")])
	# Wirkung im Spielstand
	v.set_buff(&"rosemary", 123.0)
	var d: Dictionary = v.to_dict()
	v.set_buff(&"", 0.0)
	v.restore()
	v.restore_heal(d)
	check("Spielstand: Wirkung mit Restzeit, Rosmarin-Herz wieder voll", v.buff == &"rosemary" and absf(v.buff_left - 123.0) < 0.01 and v.quarters == v.max_quarters(), "%s %.0f s %d" % [v.buff, v.buff_left, v.quarters])
	# Grenzfall: mit dem vierten Herz sind es fuenf - die Leiste ist fuer vier breit
	v.set_buff(&"", 0.0)
	v.set_max_hearts(4)
	await frames(6)
	var four := await shot()
	v.set_buff(&"rosemary", 100.0)
	await frames(6)
	var five := await shot()
	five.save_png(OS.get_environment("TMPDIR") + "/hearts.png")
	var left := Rect2i((root.get_final_transform() * hb.get_global_transform_with_canvas() * Rect2(hb.size.x - 5 * 34.0, 0, 34, hb.size.y)).abs())
	var lpx := diff_px(four.get_region(left), five.get_region(left))
	check("Fuenftes Herz (vier + Rosmarin) ist im Bild zu sehen", v.heart_slots() == 5 and lpx >= 250, "%d Herzen, %d Pixel links" % [v.heart_slots(), lpx])
	print("HERBS-CHECK %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
