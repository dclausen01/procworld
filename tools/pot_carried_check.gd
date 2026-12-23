extends SceneTree

## T373: der Topf ist ein getragenes Gut wie Boot und Drache. Alles ueber den echten Weg: Tab, Mausklick an der Knopfmitte ("Formen", "Auslegen"),
## Shift+E als Tastenereignis. Kochzeit wird mit Cooking.advance von Hand vorgespult. Aufruf ueber tools/pot_carried_check.sh [solo|hub].

var fails := 0
var w: Node
var b: Builder
var inv: Inventory
var msgs: Array[String] = []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func wait_s(s: float) -> void:
	var t := 0.0
	while t < s - 1e-6:
		await process_frame
		t += root.get_process_delta_time()

func key(code: Key, down: bool, shift := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	e.shift_pressed = shift
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await frames(1)
	key(code, false)
	await frames(2)

func shift_e() -> void:
	key(KEY_SHIFT, true, true)
	key(KEY_E, true, true)
	await frames(2)
	key(KEY_E, false, true)
	key(KEY_SHIFT, false)
	await frames(3)

func click(c: Control) -> void:
	var at := c.get_global_rect().get_center()
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.position = at
		e.global_position = at
		Input.parse_input_event(e)
		Input.flush_buffered_events()
		await frames(1)

## Tab auf, Knopf anklicken (ins Sichtfeld gerollt), Tab zu. false, wenn es den Knopf nicht gibt.
func press_button(name: String) -> bool:
	await tap(KEY_TAB)
	await frames(3)
	var btn := w.ui._inv_box.find_child(name, true, false) as Button
	if btn != null:
		var p: Node = btn.get_parent()
		while p != null and not p is ScrollContainer:
			p = p.get_parent()
		if p != null:
			(p as ScrollContainer).ensure_control_visible(btn)
			await frames(3)
		await click(btn)
		await frames(3)
	if w.ui.panel_open:
		await tap(KEY_TAB)
	await frames(2)
	return btn != null

## Text der Gepaeckzeile des Topfes ("" = keine Zeile).
func luggage() -> String:
	await tap(KEY_TAB)
	await frames(3)
	var row: Node = w.ui._inv_box.find_child("Luggage_pot", true, false)
	var out := ""
	if row != null:
		for l in row.find_children("*", "Label", true, false):
			if (l as Label).text.begins_with("Topf"):
				out = (l as Label).text
	await tap(KEY_TAB)
	await frames(2)
	return out

func pots() -> Array:
	return b.pieces.filter(func(p: Dictionary) -> bool: return p["id"] == &"pot")

func said(part: String) -> bool:
	return msgs.any(func(m: String) -> bool: return m.contains(part))

func flat_site(from: Vector2) -> Vector2:
	var f: HeightField = w.terrain
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := (from + Vector2.from_angle(TAU * k / steps) * r).snappedf(4.0)
			var h: float = f.height_at(p.x, p.y)
			var ok: bool = h > f.water_level + 1.5
			for gx in [-6.0, 0.0, 6.0]:
				for gz in [-6.0, 0.0, 6.0]:
					if absf(f.height_at(p.x + gx, p.y + gz) - h) > 0.4:
						ok = false
			if ok:
				return p
		r += 6.0
	return from

func fire(id: StringName, at: Vector2, rot := 0) -> Dictionary:
	inv.add(&"stone", 6)
	inv.add(&"wood", 3)
	inv.add(&"gunpowder", 1)
	var u := b.place(id, Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y), rot)
	return b.piece_by_uid(u) if u > 0 else {}

## Spieler `d` m suedlich (+z) vom Punkt, Blick nach -z.
var last_gap := Vector3.ZERO   ## T435: Abstand Spieler - Feuer nach dem Landen (x/z waagerecht, y Hoehe)

func stand(at: Vector3, d: float) -> void:
	# T435: das Lager liegt am Hang: 2,5 m suedlich ist das Gelaende 4,1 m hoeher als das Feuer, und die Regel (builder.gd fire_seat: waagerecht <= REACH
	# UND Hoehenunterschied < 3 m zum Zielpunkt = Spieler) lehnte wegen der HOEHE ab, nicht wegen der Entfernung. Gemessen am Spieler: aus 16 Richtungen
	# um das Feuer die mit dem kleinsten Hoehenunterschied waehlen (bei d = 0 bleibt es der Punkt selbst), Blick auf das Feuer.
	var best := Vector2(0, d)
	var best_gap := INF
	var ref_h: float = w.terrain.height_at(at.x, at.z)   # nicht at.y: manche Aufrufe geben nur x/z an (y = 0)
	for k in 16:
		var dir := Vector2.from_angle(TAU * k / 16.0) * d
		var gap := absf(w.terrain.height_at(at.x + dir.x, at.z + dir.y) - ref_h)
		if gap < best_gap:
			best_gap = gap
			best = dir
	w.player.place_at(at.x + best.x, at.z + best.y)
	w.player.yaw = atan2(best.x, best.y) if d > 0.0 else 0.0   # Blick zum Feuer (Vorwaerts = -sin/-cos der Drehung)
	w.player.rotation.y = w.player.yaw
	await frames(3)
	last_gap = Vector3(w.player.global_position.x - at.x, w.player.global_position.y - at.y, w.player.global_position.z - at.z)

## Versatz zur Feuerachse und Luft zwischen Flamme und Topfboden.
func seat(pot: Dictionary, f: Dictionary) -> Vector2:
	var top := 0.0
	var axis := Vector3.ZERO
	for bx: Dictionary in Recipes.find(f["id"])["boxes"]:
		if bx.get("emit", false):
			top = bx["c"].y + bx["s"].y * 0.5
			axis = bx["c"]
	var a: Vector3 = (f["pos"] as Vector3) + axis.rotated(Vector3.UP, int(f["rot"]) * PI * 0.5)
	return Vector2(Vector2(pot["pos"].x - a.x, pot["pos"].z - a.z).length(), pot["pos"].y - (f["pos"].y + top))

func seat_ok(v: Vector2) -> bool:
	return v.x <= 0.15 + 1e-3 and v.y >= 0.10 - 1e-3 and v.y <= 0.25 + 1e-3

func setup(cli: PackedStringArray, save: Dictionary = {}) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = cli
	if not save.is_empty():
		w.pending_save = save
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return false
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.set_process(false)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	b = w.builder
	inv = w.inventory
	inv.base_cap = -1
	b.funde[&"zimmermannsplan"] = true
	w.water_skin.notice.connect(func(t: String): msgs.append(t))
	return true

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.has("--hub"):
		await hub_part(args)
	else:
		await solo()
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func solo() -> void:
	if not await setup(PackedStringArray(["--seed", "1337", "--world", "klein"])):
		check("Welt baut auf", false)
		return
	var site := flat_site(w.terrain.find_spawn())
	var home := Vector3(site.x, w.terrain.height_at(site.x, site.y), site.y)
	await stand(home, 0.0)
	# ---- Baumenue
	await tap(KEY_TAB)
	await frames(4)
	var rows: Array = w.ui._rows_box.find_children("Name_*", "Label", true, false)
	var names := rows.map(func(l): return (l as Label).text)
	var slots := []
	for i in 9:
		slots.append(str(GameUi.slot_recipe(i).get("name", "")))
	check("Baumenue ohne 'Topf' (Liste und Zahlentasten)", rows.size() > 20 and w.ui._rows_box.find_child("Row_pot", true, false) == null and not names.has("Topf") and not slots.has("Topf"), "%d Zeilen" % rows.size())
	await tap(KEY_TAB)
	# ---- Formen
	inv.items = {&"clay": 2, &"stone": 1}
	await press_button("CraftBtn_pot")
	check("Formen im Tab-Fenster: Gut 'Topf' im Gepaeck", inv.count(&"pot") == 1 and pots().is_empty(), str(inv.items))
	check("Gepaeckzeile 'Topf 0/3'", await luggage() == "Topf 0/3", await luggage())
	# ---- ohne Feuer
	msgs.clear()
	var had := await press_button("LuggageBtn_pot")
	check("Auslegen ohne Feuer: Meldung 'Der Topf braucht ein Feuer', nichts verbraucht", had and said("Der Topf braucht ein Feuer") and inv.count(&"pot") == 1 and pots().is_empty(), str(msgs))
	# ---- Grenzfall: Grenze aus Cooking.REACH (T435), gemessen wird am SPIELER (builder.place bekommt player.global_position als Zielpunkt)
	var camp := fire(&"campfire", site)
	check("Ausgangslage: Lagerfeuer brennt", not camp.is_empty(), b.message)
	if camp.is_empty():
		return
	# Ursache des alten Rot: 2,5 m suedlich ist das Gelaende am Lager 4,1 m hoeher; die Regel lehnt ab, wenn der Hoehenunterschied >= 3 m ist
	w.player.place_at(camp["pos"].x, camp["pos"].z + 2.5)
	await frames(3)
	var gap_y: float = w.player.global_position.y - camp["pos"].y
	if absf(gap_y) >= 3.0:
		msgs.clear()
		await press_button("LuggageBtn_pot")
		check("Hoehengrenze: 2,5 m waagerecht, aber %.2f m hoeher (>= 3 m): nichts ausgelegt (dieser Fall war das alte Rot, die Regel ist richtig)" % gap_y, inv.count(&"pot") == 1 and pots().is_empty() and said("Der Topf braucht ein Feuer"), str(msgs))
	await stand(camp["pos"], Cooking.REACH + 0.2)
	var h_far := Vector2(last_gap.x, last_gap.z).length()
	msgs.clear()
	await press_button("LuggageBtn_pot")
	check("Feuer REACH + 0,2 m (%.2f m waagerecht, %.2f m Hoehe) entfernt: nichts ausgelegt, Meldung, nichts verbraucht" % [h_far, last_gap.y], inv.count(&"pot") == 1 and pots().is_empty() and said("Der Topf braucht ein Feuer") and absf(last_gap.y) < 1.5, str(msgs))
	await stand(camp["pos"], Cooking.REACH - 0.1)
	var h_near := Vector2(last_gap.x, last_gap.z).length()
	await press_button("LuggageBtn_pot")
	var ok := pots().size() == 1
	check("Feuer REACH - 0,1 m (%.2f m waagerecht, %.2f m Hoehe) entfernt: ausgelegt, Gut -1, Modul +1" % [h_near, last_gap.y], ok and inv.count(&"pot") == 0 and absf(last_gap.y) < 1.5, "%d Module, %d im Gepaeck" % [pots().size(), inv.count(&"pot")])
	if not ok:
		return
	var s := seat(pots()[0], camp)
	check("Lagerfeuer: Topf auf dem Feuer (Versatz <= 0,15 m, 0,10-0,25 m ueber der Flamme)", seat_ok(s), "Versatz %.3f m, Luft %.3f m" % [s.x, s.y])
	var at: Vector3 = pots()[0]["pos"]
	await wait_s(5.0)
	check("5 s danach: Topf steht unveraendert auf dem Feuer, nicht als ungestuetzt markiert", pots().size() == 1 and (pots()[0]["pos"] as Vector3).distance_to(at) < 0.001 and pots()[0]["supported"] and seat_ok(seat(pots()[0], camp)))
	# ---- Inhalt 2/3, Shift+E
	await stand(camp["pos"], 1.5)
	for i in 2:
		inv.items.merge({&"water": 1, &"mushroom": 1, &"honey": 1}, true)
		await press_button("CraftBtn_stew")
		w.cooking.advance(8.1)
	check("T541: zweimal gekocht: 2 im Gepaeck, Topf leer", inv.count(&"stew") == 2 and w.cooking.content(pots()[0]) == 0, "%d / %d" % [inv.count(&"stew"), w.cooking.content(pots()[0])])
	w.cooking.set_content(pots()[0], 2)   # Altbestand vor T541: so viel lag im Topf
	check("Altbestand: Topf 2/3", w.cooking.content(pots()[0]) == 2, "%d" % w.cooking.content(pots()[0]))
	var rest := inv.items.duplicate()
	rest.erase(&"pot")
	rest.erase(&"pot_queue")
	await shift_e()
	check("Shift+E: Modul weg, Gut +1, Gepaeck 'Topf 2/3'", pots().is_empty() and inv.count(&"pot") == 1 and await luggage() == "Topf 2/3", "%d Module, %s" % [pots().size(), await luggage()])
	await press_button("LuggageBtn_pot")
	check("wieder ausgelegt: Inhalt 2/3 erhalten", pots().size() == 1 and w.cooking.content(pots()[0]) == 2)
	await shift_e()
	for i in 3:
		await press_button("LuggageBtn_pot")
		await wait_s(0.5)
		await shift_e()
	var after := inv.items.duplicate()
	after.erase(&"pot")
	after.erase(&"pot_queue")
	check("dreimal auslegen/aufnehmen: weiter genau 1 Topf mit 2/3, sonst nichts verbraucht", inv.count(&"pot") == 1 and pots().is_empty() and w.cooking.next_fill() == 2 and after == rest, "%s" % [inv.items])
	# ---- zwei Toepfe
	inv.items[&"clay"] = 2
	inv.items[&"stone"] = 1
	await press_button("CraftBtn_pot")
	var two := await luggage()
	check("zwei Toepfe: 'Topf 2/3 (2 im Gepaeck)'", two == "Topf 2/3 (2 im Gepaeck)", two)
	await press_button("LuggageBtn_pot")
	check("der erste (2/3) wird ausgelegt, der zweite (leer) bleibt", pots().size() == 1 and w.cooking.content(pots()[0]) == 2 and inv.count(&"pot") == 1 and await luggage() == "Topf 0/3", await luggage())
	msgs.clear()
	await press_button("LuggageBtn_pot")
	check("zweiter Topf auf dasselbe Feuer: abgelehnt, bleibt im Gepaeck", pots().size() == 1 and inv.count(&"pot") == 1 and not msgs.is_empty(), str(msgs))
	await shift_e()
	var order := await luggage()
	await press_button("LuggageBtn_pot")
	check("Reihenfolge: jetzt der leere zuerst, danach wartet der mit 2/3", order == "Topf 0/3 (2 im Gepaeck)" and pots().size() == 1 and w.cooking.content(pots()[0]) == 0 and w.cooking.next_fill() == 2, "%s, im Feuer %d" % [order, w.cooking.content(pots()[0]) if not pots().is_empty() else -1])
	# ---- Neustart: einer im Gepaeck (2/3), einer auf dem Feuer (1/3)
	await stand(camp["pos"], 1.5)
	w.cooking.set_content(pots()[0], 1)   # Altbestand vor T541
	var pos_before: Vector3 = pots()[0]["pos"]
	var d: Dictionary = JSON.parse_string(JSON.stringify(w.save_dict()))
	w.queue_free()
	await frames(10)
	if not await setup(PackedStringArray(["--seed", "1337", "--world", "klein"]), d):
		check("Spielstand laedt", false)
		return
	check("Neustart: Topf auf dem Feuer mit 1/3 an derselben Stelle", pots().size() == 1 and (pots()[0]["pos"] as Vector3).distance_to(pos_before) < 0.01 and w.cooking.content(pots()[0]) == 1 and pots()[0]["supported"])
	check("Neustart: Gepaeck-Topf mit 2/3", inv.count(&"pot") == 1 and w.cooking.next_fill() == 2, "%d, %d/3" % [inv.count(&"pot"), w.cooking.next_fill()])
	# ---- Feuer weg: der Topf bleibt in seinem Gestell
	camp = b.pieces.filter(func(p: Dictionary) -> bool: return p["id"] == &"campfire")[0]
	b.remove(int(camp["uid"]))
	await wait_s(1.0)
	check("Feuer weg: Topf bleibt, nicht ungestuetzt", pots().size() == 1 and pots()[0]["supported"] and (pots()[0]["pos"] as Vector3).distance_to(pos_before) < 0.01)
	await stand(pos_before, 1.5)
	await shift_e()
	check("aufgenommen: zwei Toepfe, Fuellstaende 2 und 1", w.cooking.carried_fills() == [2, 1], str(w.cooking.carried_fills()))
	# ---- Altbestand vor T373: Summe pot_stew
	inv.items = {&"pot": 2, &"pot_stew": 5}
	check("alter Spielstand (2 Toepfe, 5 Eintopf): 3 und 2, nichts verloren", w.cooking.carried_fills() == [3, 2] and inv.count(&"pot_stew") == 0, str(w.cooking.carried_fills()))
	# ---- Kamin, gedreht; Regen
	var s2 := flat_site(site + Vector2(30, 0))
	var kamin := fire(&"fireplace", s2, 1)
	check("Ausgangslage: Kamin (gedreht) gesetzt", not kamin.is_empty(), b.message)
	if kamin.is_empty():
		return
	inv.items = {&"pot": 1}
	w.weather.force(&"rain")
	await stand(kamin["pos"], 2.0)
	msgs.clear()
	await press_button("LuggageBtn_pot")
	check("Kamin im Regen (aus): 'Der Topf braucht ein Feuer', nichts verbraucht", said("Der Topf braucht ein Feuer") and inv.count(&"pot") == 1, str(msgs))
	w.weather.force(&"clear")
	await frames(5)
	await press_button("LuggageBtn_pot")
	var kp := pots().filter(func(p: Dictionary) -> bool: return (p["pos"] as Vector3).distance_to(kamin["pos"]) < 1.5)
	var ks := seat(kp[0], kamin) if not kp.is_empty() else Vector2(9, 9)
	check("Kamin: Topf auf dem Feuer", not kp.is_empty() and seat_ok(ks), "Versatz %.3f m, Luft %.3f m" % [ks.x, ks.y])
	if not kp.is_empty():
		check("Verschieben im Baumodus lehnt den Topf ab", not b.begin_move(int(kp[0]["uid"])), b.message)

## Am echten Hub: Auslegen und Aufnehmen werden erst vom Hub bestaetigt.
func hub_part(args: PackedStringArray) -> void:
	var cli := args.duplicate()
	cli.append_array(["--join-name", "Anna", "--join-pid", "aaaa3731"])
	if not await setup(cli):
		check("Welt am Hub baut auf", false)
		return
	var until := func(cond: Callable) -> bool:
		var t0 := Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 30000:
			if cond.call():
				return true
			await process_frame
		return false
	check("Hub online", await until.call(func(): return w.hub != null and w.hub.online))
	var site := flat_site(w.terrain.find_spawn())
	await stand(Vector3(site.x, 0, site.y), 1.5)
	inv.items = {&"wood": 3, &"gunpowder": 1}
	b.place(&"campfire", Vector3(site.x, w.terrain.height_at(site.x, site.y), site.y), 0)
	check("Lagerfeuer bestaetigt", await until.call(func(): return b.pieces.any(func(p): return p["id"] == &"campfire")))
	inv.items = {&"pot": 2, &"pot_queue": 2}   # erster Topf 2/3, zweiter leer
	msgs.clear()
	await press_button("LuggageBtn_pot")
	check("Topf vom Hub bestaetigt, 2/3 drin, einer bleibt leer im Gepaeck", await until.call(func(): return pots().size() == 1) and w.cooking.content(pots()[0]) == 2 and inv.count(&"pot") == 1 and w.cooking.next_fill() == 0, "%s %s" % [str(inv.items), str(msgs)])
	await wait_s(1.0)
	await shift_e()
	check("Shift+E bestaetigt: 2 Toepfe, Fuellstaende 0 und 2", await until.call(func(): return pots().is_empty()) and w.cooking.carried_fills() == [0, 2], "%s %s" % [str(inv.items), str(w.cooking.carried_fills())])
