extends SceneTree

## T353 Teil 2: Abnahme mitnehmbarer Topf (Aufruf ueber tools/pot_check.sh). Reine Pruefung, kein Spielcode.
## Welt Seed 1337 "klein", kopflos, --fixed-fps 60. Feuer = Kamin (Builder.place &"fireplace", gibt es heute; das Ticket erlaubt Kamin oder Lagerfeuer).
## Der Topf wird ueber seinen Anzeigenamen gefunden: Gut "Topf" in GameUi.MAT_NAMES, Modul "Topf" in Recipes.list() (abstellen = Builder.place wie
## jedes Modul). Kochen ueber das Tab-Fenster (Knopf CraftBtn_stew), Meldungen ueber GameUi.flash (Anzeigezeit neu gestartet) und WaterSkin.message.
##   1 Ohne Topf am Kamin (2 m): Eintopf nicht angeboten oder nichts passiert in 10 s; Zutaten unveraendert.
##   2 Topf herstellen im Tab-Fenster: 2 Lehm + 1 Stein -> 1 Topf (genau).
##   3 Topf am Kamin abstellen (1,2 m vor dem Kamin): Modul gesetzt, Topf aus dem Gepaeck.
##   4 Dreimal kochen (je 1 Wasser, 1 Pilz, 1 Honig, je 8,5 s warten): je Zutaten verbraucht, nicht zurueckgegeben.
##     T541: jeder fertige Eintopf liegt im Gepaeck, der Topf bleibt leer.
##   5 Vierter Versuch: geht ebenso (T541: kein "Topf voll" mehr).
##   6 Aufnehmen ueber den Vermittler (Interact.press, wie die Taste E bzw. Shift+E): Angebot mit "Topf", danach Modul weg, Gepaeck +1 Topf.
##   7 An einem zweiten Kamin (30 m weiter) wieder abstellen und dort weiterkochen.
##   8 T541, alter Spielstand mit 2 Eintopf im Topf: Kochen geht trotzdem ins Gepaeck, E am Topf nimmt beide heraus, nichts verloren.
## Offen (nicht geraten): Inhalt direkt lesen (keine Schnittstelle; METRIC zeigt die Felder des Topf-Moduls), Eintopf aus dem Topf nehmen,
## Koop (Topf hub-autoritativ, Inhalt lokal beim Besitzer), Bildzeit.

const COOK_WAIT := 8.5
const FEW := {&"water": 1, &"mushroom": 1, &"honey": 1}

var fails := 0
var w: Node
var b: Builder
var inv: Inventory
var msgs: Array[String] = []
var _last_flash_t := 0.0
var _last_ws := ""

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func poll() -> void:
	var ft := float(w.ui.get("_flash_t"))
	if ft > _last_flash_t + 1e-4 and str(w.ui.get("_flash")) != "":
		msgs.append(str(w.ui.get("_flash")))
	_last_flash_t = ft
	var m := str(w.water_skin.message)
	if m != "" and m != _last_ws:
		msgs.append(m)
	_last_ws = m

func frames(n: int) -> void:
	for i in n:
		await process_frame
		poll()

func wait_s(s: float) -> void:
	var t := 0.0
	while t < s - 1e-6:
		await process_frame
		poll()
		t += root.get_process_delta_time()

static func mat(name: String) -> StringName:
	for k in GameUi.MAT_NAMES:
		if str(GameUi.MAT_NAMES[k]).to_lower() == name.to_lower():
			return k
	return &""

static func module(name: String) -> Dictionary:
	for r: Dictionary in Recipes.list():
		if str(r.get("name", "")).to_lower() == name.to_lower():
			return r
	return {}

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	await run(args.size() > 0 and args[0] == "attrappe")
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func flat_site(from: Vector2, avoid := Vector2.INF) -> Vector2:
	var f: HeightField = w.terrain
	var r := 0.0
	while r <= 500.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := from + Vector2.from_angle(TAU * k / steps) * r
			if avoid != Vector2.INF and p.distance_to(avoid) < 30.0:
				continue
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

func place_fire(c: Vector2) -> Vector3:
	inv.add(&"stone", 6)
	var u := b.place(Builder.FLUE_ID, Vector3(c.x, w.terrain.height_at(c.x, c.y), c.y), 0)
	return b.piece_by_uid(u)["pos"] if u > 0 else Vector3.INF

func give_few() -> void:
	for m in FEW:
		inv.items[m] = 1

func few_left() -> Dictionary:
	return {&"water": inv.count(&"water"), &"mushroom": inv.count(&"mushroom"), &"honey": inv.count(&"honey")}

func press_stew() -> Dictionary:
	var ui: GameUi = w.ui
	if not ui.panel_open:
		ui.open_panel()
	ui._refresh(true)
	await frames(2)
	var btn := ui._inv_box.find_child("CraftBtn_stew", true, false) as Button
	var res := {"btn": btn != null, "disabled": btn == null or btn.disabled}
	if btn != null and not btn.disabled:
		btn.pressed.emit()
	await frames(1)
	ui.close_panel()
	await frames(1)
	return res

func craft_any() -> Dictionary:
	var ui: GameUi = w.ui
	ui.open_panel()
	ui._refresh(true)
	await frames(2)
	var before := inv.items.duplicate()
	for c in ui._inv_box.find_children("CraftBtn_*", "Button", true, false):
		if not (c as Button).disabled:
			print("INFO Knopf %s" % c.name)
			(c as Button).pressed.emit()
			break
	await frames(2)
	ui.close_panel()
	await frames(1)
	var delta := {}
	for k in inv.items.keys() + before.keys():
		var dv := inv.count(k) - int(before.get(k, 0))
		if dv != 0:
			delta[k] = dv
	return delta

func stand(fire: Vector3, d: float) -> void:
	w.player.place_at(fire.x, fire.z + d)
	w.player.yaw = 0.0   # Blick zum Kamin (-z)
	await frames(2)

## dummy = Selbsttest der Pruefung: Kiste statt Topf-Modul, Holz statt Topf-Gut (durchlaeuft die Schritte; Kochen/Aufnehmen muessen rot sein).
func run(dummy := false) -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.set_process(false)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.player.set_physics_process(false)
	b = w.builder
	inv = w.inventory
	inv.base_cap = -1
	b.funde[&"zimmermannsplan"] = true
	print("INFO Bildlaenge %.4f s (erwartet 1/60 durch --fixed-fps 60)" % root.get_process_delta_time())
	var s1 := flat_site(w.terrain.find_spawn())
	var f1 := place_fire(s1)
	var s2 := flat_site(s1 + Vector2(30, 0), s1)
	var f2 := place_fire(s2)
	check("Ausgangslage: zwei Kamine gesetzt", f1 != Vector3.INF and f2 != Vector3.INF, b.message)
	if f1 == Vector3.INF or f2 == Vector3.INF:
		return
	# 1 ohne Topf
	inv.items = {}
	give_few()
	await stand(f1, 2.0)
	var r1 := await press_stew()
	await wait_s(10.0)
	print("METRIC ohne Topf: Knopf %s gesperrt %s, danach %s, Eintopf %d" % [r1["btn"], r1["disabled"], few_left(), inv.count(&"stew")])
	check("Ohne Topf am Kamin: kein Eintopf, Zutaten unveraendert", inv.count(&"stew") == 0 and few_left() == FEW, "%s, Eintopf %d" % [few_left(), inv.count(&"stew")])
	# 2 Topf herstellen
	var pot := mat("Topf")
	var pot_r := module("Topf")
	if dummy:
		pot = &"wood"
		pot_r = Recipes.find(&"chest")
		print("INFO Selbsttest: Kiste statt Topf")
	check("Gut 'Topf' vorhanden (Anzeigename)", pot != &"", str(pot))
	check("Modul 'Topf' in den Rezepten (zum Abstellen)", not pot_r.is_empty(), str(pot_r.get("id", "-")))
	if pot == &"" or pot_r.is_empty():
		return
	inv.items = {&"clay": 2, &"stone": 1}
	var d := await craft_any()
	check("Topf herstellen: 2 Lehm + 1 Stein -> 1 Topf", d == {&"clay": -2, &"stone": -1, pot: 1}, str(d))
	# 3 abstellen
	inv.items = {pot: 1} if not dummy else {pot: 50, &"fiber": 50, &"stone": 50}
	var at := Vector3(f1.x, w.terrain.height_at(f1.x, f1.z + 1.2), f1.z + 1.2)
	var u := b.place(pot_r["id"], at, 0)
	print("METRIC topf abgestellt: uid %d, Meldung '%s', Gepaeck %s" % [u, b.message, inv.items])
	check("Topf am Kamin abgestellt (Modul gesetzt, Topf aus dem Gepaeck)", u > 0 and (dummy or inv.count(pot) == 0), "uid %d, '%s'" % [u, b.message])
	if u <= 0:
		return
	# 4 dreimal kochen
	var cooked := []
	for k in 3:
		give_few()
		await stand(f1, 2.2)
		var r := await press_stew()
		await wait_s(COOK_WAIT)
		cooked.append([r["disabled"], few_left()])
	print("METRIC drei Kochgaenge: %s; Topf-Modul %s" % [cooked, b.piece_by_uid(u)])
	check("Drei Kochgaenge am Topf: Zutaten je verbraucht", cooked.all(func(e: Array) -> bool: return not e[0] and e[1] == {&"water": 0, &"mushroom": 0, &"honey": 0}), str(cooked))
	check("T541: die drei Eintoepfe liegen im Gepaeck, der Topf ist leer", inv.count(&"stew") == 3 and w.cooking.content(b.piece_by_uid(u)) == 0, "Gepaeck %d, Topf %d" % [inv.count(&"stew"), w.cooking.content(b.piece_by_uid(u))])
	check("T541: Meldung nennt Gericht und Gepaeck", msgs.any(func(t: String) -> bool: return t == "Eintopf ist fertig - im Gepaeck"), str(msgs))
	# 5 vierter Versuch
	give_few()
	msgs.clear()
	await press_stew()
	await wait_s(10.0)
	print("METRIC vierter Versuch: %s, Meldungen %s" % [few_left(), msgs])
	check("T541: vierter Eintopf geht sofort weiter (4 im Gepaeck, keine Ablehnung)", inv.count(&"stew") == 4 and few_left() != FEW and not msgs.any(func(t: String) -> bool: return t.contains("voll")), "%d, %s" % [inv.count(&"stew"), msgs])
	# 6 aufnehmen
	await stand(f1, 2.2)
	var it: Interact = w.interact
	it.resolve()
	var o: Dictionary = {}
	var shift := false
	for e in [[it.winner, false], [it.winner_shift, true]]:
		if not (e[0] as Dictionary).is_empty() and str(e[0].get("text", "")).contains("Topf"):
			o = e[0]
			shift = e[1]
			break
	print("METRIC angebote: E '%s', Shift+E '%s'" % [it.winner.get("text", ""), it.winner_shift.get("text", "")])
	check("Angebot zum Aufnehmen des Topfes (E oder Shift+E)", not o.is_empty(), "")
	if o.is_empty():
		return
	it.press(shift)
	await frames(2)
	check("Topf aufgenommen: Modul weg, Gepaeck +1 Topf", b.piece_by_uid(u).is_empty() and inv.count(pot) == 1, "Gepaeck %s" % inv.items)
	# 7 am zweiten Kamin wieder abstellen, Inhalt noch da
	var at2 := Vector3(f2.x, w.terrain.height_at(f2.x, f2.z + 1.2), f2.z + 1.2)
	var u2 := b.place(pot_r["id"], at2, 0)
	print("METRIC am neuen Feuer: uid %d, Topf-Modul %s" % [u2, b.piece_by_uid(u2) if u2 > 0 else {}])
	check("Topf am zweiten Kamin abgestellt", u2 > 0, b.message)
	give_few()
	msgs.clear()
	await stand(f2, 2.2)
	await press_stew()
	await wait_s(10.0)
	check("T541: am neuen Feuer weitergekocht (5 im Gepaeck)", inv.count(&"stew") == 5, "%d, Meldungen %s" % [inv.count(&"stew"), msgs])
	# 8 alter Stand: 2 Eintopf im Topf, wie aus einem Spielstand vor T541 geladen
	var saved: Array[Dictionary] = []
	for p: Dictionary in b.pieces:
		var q: Dictionary = p.duplicate(true)
		if int(q["uid"]) == u2:
			q["stew"] = 2
		saved.append(q)
	b.restore(saved, 100)
	await stand(f2, 2.2)
	check("T541 alter Stand: Topf hat 2, E bietet sie an", w.cooking.content(b.piece_by_uid(u2)) == 2, "%d" % w.cooking.content(b.piece_by_uid(u2)))
	give_few()
	await press_stew()
	await wait_s(COOK_WAIT)
	check("T541 alter Stand: neu Gekochtes geht ins Gepaeck, der Topf behaelt seine 2", inv.count(&"stew") == 6 and w.cooking.content(b.piece_by_uid(u2)) == 2, "%d / %d" % [inv.count(&"stew"), w.cooking.content(b.piece_by_uid(u2))])
	for k in 2:
		await stand(f2, 2.2)
		w.interact.press(false)
		await frames(3)
	check("T541 alter Stand: zweimal E holt beide heraus", inv.count(&"stew") == 8 and w.cooking.content(b.piece_by_uid(u2)) == 0, "%d / %d" % [inv.count(&"stew"), w.cooking.content(b.piece_by_uid(u2))])
