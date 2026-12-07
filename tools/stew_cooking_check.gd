extends SceneTree

## T352: Abnahme "Eintopf nur am Kamin kochen" (Aufruf ueber tools/stew_cooking_check.sh). Reine Pruefung, kein Spielcode.
## Welt Seed 1337 "klein", Zeit ueber --fixed-fps 60 (jedes Bild genau 1/60 s Spielzeit). Kochen ueber den Spielweg: Tab-Fenster
## (GameUi.open_panel), Knopf CraftBtn_stew im Bereich Verarbeiten (wie water_material_check), Kamin als echtes Modul (Builder.place &"fireplace",
## Zimmermannsplan freigeschaltet). Meldungen: jede neue Anzeige von GameUi.flash (Anzeigezeit neu gestartet) und jede neue WaterSkin.message wird mitgeschrieben.
##   1 Ohne Kamin (40 m weg): kein Eintopf in 10 s, Zutaten unveraendert, im Tab-Fenster ein Text "Kochen braucht einen Kamin".
##   2 Grenzfall: Kamin 2,7 m -> nicht kochbar (Knopf gesperrt oder kein Eintopf in 10 s, Zutaten unveraendert); 2,5 m -> kochbar.
##   3 Kochzeit (2,5 m): Zutaten beim Start je -1, Eintopf +1 nach 8 s +-0,5 s (nicht frueher).
##   4 Abbruch Weglaufen: nach 4 s Tab zu, Taste W (Input.parse_input_event, Spielerphysik an) weg vom Kamin bis > 4 m -> kein Eintopf bis 12 s,
##     Zutaten wieder da, neue Meldung nach dem Abbruch.
##   5 Abbruch Schaden: nach 4 s Vitals.damage(1) (der Weg, den Gegner nehmen) -> wie 4.
##   6 Abbruch Kamin zerstoert (Soll, nicht in der Abnahmeliste): nach 4 s Builder.remove -> wie 4.
##   7 Kalter Kamin: Kamin im Freien (Builder.sheltered = false) bei Regen (Weather.force rain) -> Meldung enthaelt "Feuer ist aus",
##     nichts verbraucht, kein Eintopf in 10 s.
##   Koop (Modus koop, zwei Clients am Hub, siehe .sh): beide am selben Kamin, gleichzeitig gestartet -> je genau +1 Eintopf nach 8 s +-0,5 s.
## T353 (Topf, Ticket Punkt 5 "Ohne Topf kein Eintopf"): an jedes Feuer stellt die Pruefung einen Topf (Modul "Topf", 1,2 m vor dem Feuer); der fertige
## Eintopf kommt in den Topf, gezaehlt wird Gepaeck + Topfinhalt (stew_n). Sonst unveraendert.
## Offen (nicht geraten): "Fortschritt sichtbar (Ring oder Balken)" wird nicht gemessen (keine Schnittstelle; nur der zeitliche Ablauf).
## Wortlaut der Abbruch-Meldung ist im Ticket nicht festgelegt: geprueft wird nur, dass nach dem Abbruch eine neue Meldung kommt (METRIC zeigt sie).
## Kamin unter Dach im Regen (bleibt an) wird nicht geprueft (braucht ein Haus; Regen-/Dachlogik ist Bestand).

const FPS := 60.0
const COOK_S := 8.0
const COOK_TOL := 0.5
const FEW := {&"water": 1, &"mushroom": 1, &"honey": 1}

var fails := 0
var w: Node
var b: Builder
var inv: Inventory
var msgs: Array[String] = []
var _last_flash_t := 0.0
var _last_ws := ""
var fire_uid := -1
var fire_pos := Vector3.ZERO
var role := ""
var sync_dir := ""

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", (role + ": ") if role != "" else "", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func poll() -> void:
	if w == null:
		return
	# neue Meldung = GameUi.flash hat die Anzeigezeit neu gestartet (auch bei gleichem Wortlaut)
	var ft := float(w.ui.get("_flash_t")) if w.ui != null else 0.0
	if ft > _last_flash_t + 1e-4 and str(w.ui.get("_flash")) != "":
		msgs.append(str(w.ui.get("_flash")))
	_last_flash_t = ft
	var m := str(w.water_skin.message) if w.water_skin != null else ""
	if m != "" and m != _last_ws:
		msgs.append(m)
	_last_ws = m

func frames(n: int) -> void:
	for i in n:
		await process_frame
		poll()

## Spielzeit warten (Summe der Bilddauern; mit --fixed-fps 60 genau 1/60 s je Bild).
func wait_s(s: float) -> void:
	var t := 0.0
	while t < s - 1e-6:
		await process_frame
		poll()
		t += root.get_process_delta_time()

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	if args.has("--role"):
		await koop(args)
	else:
		await solo()
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

# ------------------------------------------------------------------ Aufbau

func setup_world(cli: PackedStringArray) -> bool:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = cli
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
	return true

func flat_site(from: Vector2) -> Vector2:
	var f: HeightField = w.terrain
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			var h: float = f.height_at(p.x, p.y)
			var ok: bool = h > f.water_level + 1.5
			for gx in [-6.0, 0.0, 6.0]:
				for gz in [-6.0, 0.0, 6.0]:
					if absf(f.height_at(p.x + gx, p.y + gz) - h) > 0.4:
						ok = false
			if ok:
				return Vector2(snappedf(p.x, 4.0), snappedf(p.y, 4.0))
		r += 6.0
	return from

func place_fire(c: Vector2) -> int:
	inv.add(&"stone", 6)
	var u := b.place(Builder.FLUE_ID, Vector3(c.x, w.terrain.height_at(c.x, c.y), c.y), 0)
	if u > 0:
		fire_uid = u
		fire_pos = b.piece_by_uid(u)["pos"]
	place_pot(Vector3(c.x, 0.0, c.y))
	return u

## T353: ohne Topf am Feuer kein Eintopf. Topf (Modul "Topf") 1,2 m vor das Feuer, wenn dort noch keiner steht; Inhalt wird mitgezaehlt (stew_n).
func place_pot(fire: Vector3) -> void:
	var pot := module_id("Topf")
	if pot == &"":
		return
	for p: Dictionary in b.pieces:
		if p["id"] == pot and Vector2(p["pos"].x - fire.x, p["pos"].z - fire.z).length() < 2.0:
			return
	inv.add(pot, 1)
	var u := b.place(pot, Vector3(fire.x, w.terrain.height_at(fire.x, fire.z + 1.2), fire.z + 1.2), 0)
	if not b.net_active:
		inv.items.erase(pot)
	print("INFO Topf am Feuer: uid %d '%s'" % [u, b.message])

static func module_id(name: String) -> StringName:
	for r: Dictionary in Recipes.list():
		if str(r.get("name", "")) == name:
			return r["id"]
	return &""

## Eintopf im Gepaeck plus Inhalt der Toepfe (T353: der fertige Eintopf kommt in den Topf am Feuer).
func stew_n() -> int:
	var n := inv.count(&"stew")
	for p: Dictionary in b.pieces:
		n += int(p.get("stew", 0))
	return n

## Spieler vor den Kamin (+z ist die offene Seite), waagerechter Abstand d zur Kamin-Mitte.
func stand(d: float) -> void:
	w.player.place_at(fire_pos.x, fire_pos.z + d)
	w.player.yaw = 0.0
	await frames(2)

func give_few() -> void:
	for m in [&"water", &"mushroom", &"honey", &"stew"]:
		inv.items[m] = int(FEW.get(m, 0))
	for p: Dictionary in b.pieces:
		if p.has("stew"):
			p["stew"] = 0   # T353: Topf leeren (Eintopf 0 wie im Gepaeck)

func snap() -> Dictionary:
	return {&"water": inv.count(&"water"), &"mushroom": inv.count(&"mushroom"), &"honey": inv.count(&"honey"), &"stew": stew_n()}

func hint_text() -> String:
	var found := ""
	var stack: Array = [w.ui]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is Label and (n as Label).is_visible_in_tree() and (n as Label).text.contains("Kochen braucht einen Kamin"):
			found = (n as Label).text
		stack.append_array(n.get_children())
	return found

## Tab auf, Knopf Eintopf druecken (wenn frei). {btn, disabled, hint}
func press_stew() -> Dictionary:
	var ui: GameUi = w.ui
	if not ui.panel_open:
		ui.open_panel()
	ui._refresh(true)
	await frames(2)
	var btn := ui._inv_box.find_child("CraftBtn_stew", true, false) as Button if ui._inv_box != null else null
	var res := {"btn": btn != null, "disabled": btn == null or btn.disabled, "hint": hint_text()}
	if btn != null and not btn.disabled:
		btn.pressed.emit()
	await frames(1)
	return res

func close_tab() -> void:
	if w.ui.panel_open:
		w.ui.close_panel()
	await frames(1)

## Wartet bis `limit` s (Spielzeit) auf +1 Eintopf; Rueckgabe Sekunden bis dahin, -1 = keiner.
func wait_stew(limit: float, stew0: int) -> float:
	var t := 0.0
	while t < limit:
		if stew_n() > stew0:
			return t
		await process_frame
		poll()
		t += root.get_process_delta_time()
	return -1.0 if stew_n() <= stew0 else t

# ------------------------------------------------------------------ Einzelspieler

func solo() -> void:
	if not await setup_world(PackedStringArray(["--seed", "1337", "--world", "klein"])):
		return
	print("INFO Bildlaenge %.4f s (erwartet 1/60 durch --fixed-fps 60)" % root.get_process_delta_time())
	var site := flat_site(w.terrain.find_spawn())
	var u := place_fire(site)
	check("Ausgangslage: Kamin gesetzt", u > 0, "uid %d, %s" % [u, b.message])
	if u <= 0:
		return
	# 1 ohne Kamin
	give_few()
	w.player.place_at(fire_pos.x + 40.0, fire_pos.z + 40.0)
	await frames(2)
	var r1 := await press_stew()
	var t1 := await wait_stew(10.0, 0)
	print("METRIC ohne Kamin (40 m): Knopf %s gesperrt %s, Hinweis '%s', Eintopf nach %.2f s, Inventar %s" % [r1["btn"], r1["disabled"], r1["hint"], t1, snap()])
	check("Ohne Kamin: kein Eintopf, Zutaten unveraendert", t1 < 0.0 and snap() == {&"water": 1, &"mushroom": 1, &"honey": 1, &"stew": 0}, str(snap()))
	check("Ohne Kamin: Hinweis 'Kochen braucht einen Kamin' sichtbar", r1["hint"] != "", "'%s'" % r1["hint"])
	await close_tab()
	# 2 Grenzfall 2,7 m
	give_few()
	await stand(2.7)
	var r2 := await press_stew()
	var t2 := await wait_stew(10.0, 0)
	print("METRIC 2,7 m: Knopf gesperrt %s, Hinweis '%s', Eintopf nach %.2f s, Inventar %s" % [r2["disabled"], r2["hint"], t2, snap()])
	check("Grenzfall 2,7 m: nicht kochbar, Zutaten unveraendert", t2 < 0.0 and snap() == {&"water": 1, &"mushroom": 1, &"honey": 1, &"stew": 0}, str(snap()))
	await close_tab()
	# 2/3 Grenzfall 2,5 m und Kochzeit
	give_few()
	await stand(2.5)
	var r3 := await press_stew()
	var after_start := snap()
	var t3 := await wait_stew(12.0, 0)
	print("METRIC 2,5 m: Knopf gesperrt %s, direkt nach dem Start %s, Eintopf nach %.3f s, Ende %s" % [r3["disabled"], after_start, t3, snap()])
	check("Grenzfall 2,5 m: kochbar (Knopf frei, Eintopf entsteht)", not r3["disabled"] and t3 >= 0.0, "%.2f s" % t3)
	check("Zutaten beim Start entnommen (je -1, Eintopf noch 0)", after_start == {&"water": 0, &"mushroom": 0, &"honey": 0, &"stew": 0}, str(after_start))
	check("Kochzeit 8 s +-0,5 s", t3 >= COOK_S - COOK_TOL and t3 <= COOK_S + COOK_TOL, "%.3f s" % t3)
	check("Ergebnis: je -1 Zutat, Eintopf +1", snap() == {&"water": 0, &"mushroom": 0, &"honey": 0, &"stew": 1}, str(snap()))
	await close_tab()
	# 4 Abbruch Weglaufen
	await abort_case("Weglaufen", func(): await walk_away())
	# 5 Abbruch Schaden
	await abort_case("Schaden", func():
		var hit: bool = w.vitals.damage(1)
		print("INFO Schaden gesetzt: %s, Herzen-Viertel %d" % [hit, w.vitals.quarters]))
	# 6 Abbruch Kamin zerstoert
	await abort_case("Kamin zerstoert", func():
		print("INFO Kamin entfernt: %s" % b.remove(fire_uid))
		fire_uid = -1)
	if fire_uid < 0:
		var u2 := place_fire(site)
		check("Kamin neu gesetzt", u2 > 0, b.message)
	# 7 kalter Kamin (im Freien bei Regen)
	w.weather.force(&"rain")
	await frames(2)
	give_few()
	msgs.clear()
	await stand(2.0)
	var r7 := await press_stew()
	var t7 := await wait_stew(10.0, 0)
	var said := msgs.any(func(m: String) -> bool: return m.contains("Feuer ist aus"))
	print("METRIC kalter Kamin: im Freien %s, Regen %.2f, Knopf gesperrt %s, Eintopf nach %.2f s, Inventar %s, Meldungen %s" % [not b.sheltered(fire_pos + Vector3(0, 0.1, 0)), float(w.weather.rain), r7["disabled"], t7, snap(), msgs])
	check("Kalter Kamin (Regen, kein Dach): nichts verbraucht, kein Eintopf", t7 < 0.0 and snap() == {&"water": 1, &"mushroom": 1, &"honey": 1, &"stew": 0}, str(snap()))
	check("Kalter Kamin: Meldung 'Feuer ist aus'", said, str(msgs))
	await close_tab()
	w.weather.force(&"clear")

## Kochen starten (2 m), nach 4 s `act`; danach bis 12 s kein Eintopf, Zutaten zurueck, neue Meldung.
func abort_case(label: String, act: Callable) -> void:
	give_few()
	await stand(2.0)
	await press_stew()
	await wait_s(4.0)
	var mid := snap()
	msgs.clear()
	await act.call()
	await wait_s(1.0)
	var said := msgs.duplicate()
	var t := await wait_stew(7.0, 0)
	print("METRIC Abbruch %s: nach 4 s %s, Ende %s, Eintopf nach %.2f s, Meldungen nach dem Abbruch %s" % [label, mid, snap(), t, said])
	check("Abbruch %s: kein Eintopf, Zutaten wieder da (je +1)" % label, stew_n() == 0 and snap() == {&"water": 1, &"mushroom": 1, &"honey": 1, &"stew": 0} and mid[&"water"] == 0, "%s -> %s" % [mid, snap()])
	check("Abbruch %s: Meldung nennt Grund (neue Meldung, kein Eintopf)" % label, not said.is_empty() and stew_n() == 0, str(said))
	await close_tab()

## Echtes Weglaufen: Tab zu, Spielerphysik an, Taste W mit Blick weg vom Kamin, bis > 4 m (hoechstens 3 s).
func walk_away() -> void:
	await close_tab()
	var pl: PlayerController = w.player
	pl.yaw = PI   # vorwaerts = (-sin yaw, -cos yaw) = +z, weg vom Kamin
	pl.set_physics_process(true)
	key(KEY_W, true)
	var t := 0.0
	while t < 3.0 and Vector2(pl.position.x - fire_pos.x, pl.position.z - fire_pos.z).length() < 4.0:
		await process_frame
		poll()
		t += root.get_process_delta_time()
	key(KEY_W, false)
	await frames(2)
	pl.set_physics_process(false)
	print("INFO weggelaufen auf %.2f m in %.2f s" % [Vector2(pl.position.x - fire_pos.x, pl.position.z - fire_pos.z).length(), t])

# ------------------------------------------------------------------ Koop (zwei Clients, Hub)

func mark(what: String) -> void:
	var f := FileAccess.open(sync_dir.path_join("%s_%s" % [role, what]), FileAccess.WRITE)
	f.store_string("1")
	f.close()

func wait_mark(who_what: String, timeout_s := 120.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(sync_dir.path_join(who_what)):
			return true
		await process_frame
		poll()
	return false

func wait_until(cond: Callable, timeout_s := 30.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
		poll()
	return false

func koop(args: PackedStringArray) -> void:
	sync_dir = OS.get_environment("PW_SYNC")
	var i := args.find("--role")
	role = args[i + 1]
	var cli := PackedStringArray()
	for k in args.size():
		if args[k] == "--role" or (k > 0 and args[k - 1] == "--role"):
			continue
		cli.append(args[k])
	cli.append_array(["--join-name", "Anna" if role == "A" else "Ben", "--join-pid", "aaaa3521" if role == "A" else "bbbb3522"])
	if not await setup_world(cli):
		return
	var online: bool = await wait_until(func(): return w.hub != null and w.hub.online and w.remote.figures.size() >= 1, 60.0)
	check("am Hub, der andere Client ist da", online)
	var site := flat_site(w.terrain.find_spawn())
	if role == "A":
		place_fire(site)
	var have: bool = await wait_until(func():
		for p: Dictionary in b.pieces:
			if p["id"] == Builder.FLUE_ID and Vector2(p["pos"].x - site.x, p["pos"].z - site.y).length() < 1.0:
				fire_uid = int(p["uid"])
				fire_pos = p["pos"]
				return true
		return false, 40.0)
	check("Kamin vom Hub bestaetigt und bei beiden da", have, "uid %d" % fire_uid)
	if not have:
		return
	if role == "A":
		place_pot(fire_pos)   # T353: Topf von A, beide kochen hinein (Inhalt je Spieler lokal)
	var pot := module_id("Topf")
	var pot_ok: bool = pot == &"" or await wait_until(func():
		for p: Dictionary in b.pieces:
			if p["id"] == pot and Vector2(p["pos"].x - fire_pos.x, p["pos"].z - fire_pos.z).length() < 2.0:
				return true
		return false, 40.0)
	check("Topf vom Hub bestaetigt und bei beiden da (T353)", pot_ok)
	give_few()
	w.player.place_at(fire_pos.x + (1.5 if role == "A" else -1.5), fire_pos.z + 1.2)
	await frames(2)
	mark("ready")
	await wait_mark(("B" if role == "A" else "A") + "_ready")
	await press_stew()
	var t := await wait_stew(12.0, 0)
	await wait_s(2.0)
	print("METRIC koop %s: Eintopf nach %.3f s, Inventar %s" % [role, t, snap()])
	check("Koop: eigener Eintopf nach 8 s +-0,5 s", t >= COOK_S - COOK_TOL and t <= COOK_S + COOK_TOL, "%.3f s" % t)
	check("Koop: genau +1 Eintopf (keine Verdopplung)", stew_n() == 1, "%d" % stew_n())
	mark("done")
	await wait_mark(("B" if role == "A" else "A") + "_done", 60.0)
