extends SceneTree

## T227: Bogen vom Pony aus. Echter Weg: Q waehlt den Bogen (im Sattel), linke Maustaste halten spannt / loslassen schiesst (InputEventMouseButton),
## W ueber InputEventKey (Input-Zustand, den der Spieler liest), E steigt ab, rechte Taste = Schild; Physik und Bilder laufen in Echtzeit (kopflos).
## Faelle: Spannen 0,6 s im Sattel gegen 0,6 s zu Fuss (T231: Abweichung <= 2 %, keine absolute Schwelle) und Zuwachs 0,3 s -> 0,9 s >= 0,4,
## Pfeil >= 20 m in 1 s, Treffer auf ein Ziel 15 m voraus (Schaden wie erwartet),
## W waehrend des Spannens (>= 2 m in 1 s, Spannung bleibt), Absitzen mitten im Spannen (0 Pfeile), Axt im Sattel (0 Hiebe), Schild im Sattel (0 hoch).
## Aufbau (nicht Gegenstand): Pony reitbar gemacht wie tools/pony_ride_check.gd, Ausweichen aus (Creatures.test_dodge = 0), Kreaturen-KI steht.
## Nutzt nur Schnittstellen, die es schon im Stand 2915 gab - die Gegenprobe laeuft unveraendert dort.
var fails := 0
var w: Node
var p: PlayerController
var hand: HandTool
var bow: Bow
var inv: Inventory

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

## Spielzeit warten (Summe der Bilddauern, die das Spiel sieht), gibt die gewartete Zeit zurueck. T231: das .sh startet mit --fixed-fps 60 -
## jedes Bild ist genau 1/60 s, gleiche Haltezeit heisst damit wirklich gleich (mit der Wanduhr schwankten die Bildlaengen unter Last:
## 0,49 zu Fuss gegen 0,50 im Sattel = 3,9 % Rauschen bei derselben Rate; Dennis' Lauf 0,42).
func wait_s(s: float) -> float:
	var t := 0.0
	while t < s - 1e-6:
		await process_frame
		t += root.get_process_delta_time()
	return t

func key(code: Key, down: bool) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func tap(code: Key) -> void:
	key(code, true)
	await frames(2)
	key(code, false)
	await frames(2)

var _mask := 0
func mouse(idx: MouseButton, down: bool) -> void:
	var bit := 1 << (int(idx) - 1)
	_mask = (_mask | bit) if down else (_mask & ~bit)
	var e := InputEventMouseButton.new()
	e.button_index = idx
	e.pressed = down
	e.button_mask = _mask
	e.position = Vector2(640, 360)
	e.global_position = Vector2(640, 360)
	Input.parse_input_event(e)
	Input.flush_buffered_events()

static func aim(from: Vector3, to: Vector3, v: float) -> Vector3:
	var d := to - from
	var hx := Vector2(d.x, d.z).length()
	var g := Bow.ARROW_G
	var disc := v * v * v * v - g * (g * hx * hx + 2.0 * d.y * v * v)
	var th := atan((v * v - sqrt(maxf(disc, 0.0))) / (g * hx))
	var hd := Vector2(d.x, d.z).normalized()
	return Vector3(hd.x * cos(th), sin(th), hd.y * cos(th)).normalized()

## Blick (yaw/pitch) so, dass der Kamerastrahl in Richtung dir zeigt.
func look(dir: Vector3) -> void:
	p.yaw = atan2(-dir.x, -dir.z)
	p.ride_heading = p.yaw
	p.rotation.y = p.yaw
	p.pitch = asin(clampf(dir.y, -1.0, 1.0))
	p.camera.rotation.x = p.pitch
	await frames(2)

func flat_run(from: Vector2) -> Dictionary:
	for ix in range(-300, 301, 10):
		for iz in range(-300, 301, 10):
			for dk in 8:
				var da := TAU * dk / 8.0
				var x0: float = from.x + ix
				var z0: float = from.y + iz
				var len := 0.0
				while len <= 60.0:
					var qx: float = x0 + cos(da) * len
					var qz: float = z0 + sin(da) * len
					if w.terrain.above_water_at(qx, qz) < 1.5:
						break
					var gg := Vector2((w.terrain.height_at(qx + 1.0, qz) - w.terrain.height_at(qx - 1.0, qz)) * 0.5, (w.terrain.height_at(qx, qz + 1.0) - w.terrain.height_at(qx, qz - 1.0)) * 0.5).length()
					if gg > 0.25:
						break
					len += 5.0
				if len >= 60.0:
					return {"pos": Vector2(x0, z0), "dir": da}
	return {}

func mount(at: Vector2, da: float) -> bool:
	var po: Ponies = w.ponies
	var pony: Dictionary = po.list[0]
	pony["pos"] = Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y)
	pony["trust"] = 0.9
	pony["tame"] = true
	pony["feeds"] = 5
	pony["rideable"] = true
	p.place_at(at.x + 1.0, at.y)
	w._ride_request(0)
	p.yaw = atan2(-cos(da), -sin(da))
	p.ride_heading = p.yaw
	p.position = Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y)
	await frames(3)
	return p.riding_pony == 0

## Kreatur i als ruhendes Ziel an `at` (Boden), volle Lebenspunkte.
func park(i: int, at: Vector2) -> void:
	var cr: Dictionary = w.creatures.list[i]
	cr["pos"] = Vector3(at.x, w.terrain.height_at(at.x, at.y), at.y)
	cr["home"] = cr["pos"]
	cr["state"] = &"rest"
	cr["atk"] = &""
	cr["hp"] = Creatures.HP

func _initialize() -> void:
	Creatures.test_variant = 1
	Creatures.test_dodge = 0.0
	ToolGuard.watch(self, 380.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	p = w.player
	hand = w.hand
	bow = w.bow
	inv = w.inventory
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.set_process(false)
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	hand.force_captured = true   # kopflos gibt es keinen gefangenen Mauszeiger
	hand.owned[&"bow"] = true
	hand.owned[&"axe"] = true
	hand.owned[&"shield"] = true
	inv.items[&"arrow"] = 20
	var shots := []
	bow.shot.connect(func(s, v): shots.append(s))
	var ci := -1
	for i in w.creatures.list.size():
		if Creatures.kind_of(w.creatures.list[i]) == &"":
			ci = i
			break
	var run := flat_run(w.terrain.find_spawn())
	check("flache 60-m-Strecke gefunden", not run.is_empty() and ci >= 0, str(run))
	if run.is_empty() or ci < 0:
		quit(1)
		return
	var start: Vector2 = run["pos"]
	var da: float = run["dir"]
	var fwd := Vector2(cos(da), sin(da))
	park(ci, start + Vector2(-fwd.y, fwd.x) * 80.0)   # Ziel erst einmal weit seitab
	# ---------------- T231: Vergleichswert zu Fuss - dieselbe Haltezeit (0,6 s) mit demselben Eingabeweg
	p.place_at(start.x, start.y)
	hand.select(&"bow")
	await wait_s(0.6)   # Modell hebt sich (STOW_S)
	await look(Vector3(fwd.x, 0.18, fwd.y).normalized())
	mouse(MOUSE_BUTTON_LEFT, true)
	var held_foot := await wait_s(0.6)
	var frac_foot := bow.draw_frac()
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait_s(1.5)   # Pfeil landet
	print("METRIC Spannen zu Fuss: linke Taste %.2f s -> drawing-Spannung %.2f" % [held_foot, frac_foot])
	hand.select(&"")
	var up := await mount(start, da)
	check("im Sattel", up, "riding_pony %d" % p.riding_pony)

	# ---------------- Bogen waehlen (Q) und sichtbar
	await tap(KEY_Q)
	await wait_s(0.6)   # Modell hebt sich (STOW_S)
	var bm: Node3D = hand._models.get(&"bow")
	var shown: bool = bm != null and bm.is_visible_in_tree() and hand.current == &"bow"
	print("METRIC Q im Sattel: Hand '%s', Bogenmodell sichtbar %s, Wegpack-Phase %.2f" % [hand.current, str(shown), hand._stow_phase])
	check("Im Sattel: Q waehlt den Bogen, Modell in der Hand sichtbar (nicht weggepackt)", shown and hand._stow_phase < 0.05, "'%s', Phase %.2f" % [hand.current, hand._stow_phase])

	# ---------------- Gegenprobe-Kern: 3 s linke Taste halten -> spannt (alter Stand: drawing false, 0 Pfeile)
	await look(Vector3(fwd.x, 0.18, fwd.y).normalized())   # gut 10 Grad: der Pfeil ist nach 1 s noch in der Luft
	shots.clear()
	mouse(MOUSE_BUTTON_LEFT, true)
	var held := await wait_s(0.6)
	var drawing := bow.drawing
	var frac := bow.draw_frac()
	var dev := absf(frac - frac_foot) / maxf(frac_foot, 1e-6) * 100.0
	print("METRIC Spannen im Sattel: linke Taste %.2f s -> drawing %s, Spannung %.2f" % [held, str(drawing), frac])
	print(("METRIC Spannung im Sattel %.2f gegen %.2f zu Fuss (%.1f %%)" % [frac, frac_foot, dev]).replace(".", ","))
	check("Im Sattel, Bogen, linke Taste 0,6 s: drawing true, Spannung wie zu Fuss (<= 2 % Abweichung, T231)", drawing and frac_foot > 0.0 and dev <= 2.0, "%.2f / %.2f (%.1f %%)" % [frac, frac_foot, dev])

	# ---------------- Loslassen: Pfeil >= 20 m in 1 s (Ziel nicht in der Bahn)
	mouse(MOUSE_BUTTON_LEFT, false)
	await process_frame
	var fl: Dictionary = bow.flights.back() if not bow.flights.is_empty() else {}
	var d1 := -1.0
	if not fl.is_empty():
		var s0: Vector3 = fl["start"]
		await wait_s(1.0)
		d1 = (fl["pos"] as Vector3).distance_to(s0) if bow.flights.has(fl) else -2.0
		if d1 < 0.0 and not bow.log.is_empty():
			d1 = (bow.log.back()["pos"] as Vector3).distance_to(s0)
	print("METRIC Schuss vom Pony: %d Pfeil(e), Strecke nach 1 s %.1f m, Einschlaege %s" % [shots.size(), d1, str(bow.log.map(func(e): return e["what"]))])
	check("Loslassen schiesst: 1 Pfeil, >= 20 m in 1 s", shots.size() == 1 and d1 >= 20.0, "%d, %.1f m" % [shots.size(), d1])

	# ---------------- T231: Steigung im Sattel - eine Spannung, gelesen bei 0,3 s und bei 0,9 s
	await wait_s(0.5)
	await look(Vector3(fwd.x, 0.18, fwd.y).normalized())
	mouse(MOUSE_BUTTON_LEFT, true)
	var t03 := await wait_s(0.3)
	var f03 := bow.draw_frac()
	var t09 := t03 + await wait_s(0.6)
	var f09 := bow.draw_frac()
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait_s(1.5)
	print(("METRIC Zuwachs 0,3 s -> 0,9 s: %.2f -> %.2f = %.2f (gehalten %.2f s / %.2f s)" % [f03, f09, f09 - f03, t03, t09]).replace(".", ","))
	check("Zuwachs 0,3 s -> 0,9 s >= 0,4 (im Sattel, T231)", f09 - f03 >= 0.4, "%.2f" % (f09 - f03))

	# ---------------- Treffer auf ein Ziel 15 m voraus
	var tgt := Vector2(p.global_position.x, p.global_position.z) + fwd * 15.0
	park(ci, tgt)
	var cr: Dictionary = w.creatures.list[ci]
	var hp0 := float(cr["hp"])
	var center: Vector3 = (cr["pos"] as Vector3) + Vector3(0, 0.9, 0)
	await look(aim(p.camera.global_position, center, Bow.speed_of(0.5)))
	bow.log.clear()
	shots.clear()
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait_s(0.6)
	var frac2 := bow.draw_frac()
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait_s(1.0)
	var hits := bow.log.filter(func(e): return e["what"] == "creature" and e["i"] == ci).size()
	var exp_dmg := Bow.damage_of(frac2)
	var lost := hp0 - float(cr["hp"])
	print("METRIC Ziel 15 m voraus: Spannung %.2f, Treffer %d, Leben %.1f -> %.1f (erwartet -%.1f), Einschlaege %s" % [frac2, hits, hp0, float(cr["hp"]), exp_dmg, str(bow.log.map(func(e): return e["what"]))])
	check("Ziel 15 m voraus: Treffer 1, Leben sinken um den erwarteten Betrag", hits == 1 and absf(lost - exp_dmg) < 1e-6, "%d, -%.1f / -%.1f" % [hits, lost, exp_dmg])
	park(ci, start + Vector2(-fwd.y, fwd.x) * 80.0)

	# ---------------- W waehrend des Spannens
	await look(Vector3(fwd.x, 0.0, fwd.y))
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait_s(0.2)
	key(KEY_W, true)
	var q0 := p.global_position
	var f0 := Engine.get_physics_frames()
	await wait_s(1.0)
	var moved := Vector2(p.global_position.x - q0.x, p.global_position.z - q0.z).length()
	var dt_phys := (Engine.get_physics_frames() - f0) / 60.0
	var still_draw := bow.drawing
	var frac3 := bow.draw_frac()
	key(KEY_W, false)
	print("METRIC W waehrend des Spannens: %.2f m in %.2f s Echtzeit (%.2f s Physik), drawing %s, Spannung %.2f, im Sattel %s" % [moved, 1.0, dt_phys, str(still_draw), frac3, str(p.riding_pony >= 0)])
	check("W waehrend des Spannens: Pony >= 2 m in 1 s, Spannung bleibt", moved >= 2.0 and still_draw and p.riding_pony >= 0, "%.2f m, %s" % [moved, str(still_draw)])
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait_s(0.3)

	# ---------------- Absitzen mitten im Spannen
	shots.clear()
	var arrows0 := inv.count(&"arrow")
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait_s(0.4)
	var was := bow.drawing
	await tap(KEY_E)   # im Sattel: absteigen
	await frames(3)
	var off := p.riding_pony < 0
	var draw_after := bow.drawing
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait_s(0.3)
	print("METRIC Absitzen im Spannen: vorher drawing %s, abgestiegen %s, drawing danach %s, Pfeile %d (Vorrat %d -> %d)" % [str(was), str(off), str(draw_after), shots.size(), arrows0, inv.count(&"arrow")])
	check("Absitzen mitten im Spannen: 0 Pfeile, drawing false", was and off and not draw_after and shots.is_empty() and inv.count(&"arrow") == arrows0, "%s/%s/%s, %d Pfeile" % [str(was), str(off), str(draw_after), shots.size()])

	# ---------------- Axt und Schild im Sattel
	hand.select(&"axe")
	await frames(2)
	var re := await mount(Vector2(p.global_position.x, p.global_position.z), da)
	await wait_s(0.6)
	var strikes := [0]
	hand.struck.connect(func(_d): strikes[0] += 1)
	var swings := 0
	for k in 3:
		mouse(MOUSE_BUTTON_LEFT, true)
		await frames(2)
		if hand.is_swinging():
			swings += 1
		mouse(MOUSE_BUTTON_LEFT, false)
		await wait_s(0.5)
	print("METRIC Axt im Sattel: im Sattel %s, Hand '%s' (weggepackt '%s'), 3 Klicks -> Hiebe %d, Treffer-Signale %d" % [str(re), hand.current, hand.stowed, swings, strikes[0]])
	check("Axt im Sattel: weiterhin 0 Hiebe", re and swings == 0 and strikes[0] == 0, "%d / %d" % [swings, strikes[0]])
	mouse(MOUSE_BUTTON_RIGHT, true)
	await frames(3)
	var sh := hand.shield_up
	mouse(MOUSE_BUTTON_RIGHT, false)
	print("METRIC Schild im Sattel: hoch %s" % str(sh))
	check("Schild im Sattel: weiterhin gesperrt (0 hoch)", re and not sh, str(sh))

	# ---------------- Gegenprobe-Zahl: drawing in 3 s und Pfeile (im alten Stand false / 0)
	await tap(KEY_Q)
	await wait_s(0.6)
	shots.clear()
	var any_draw := false
	mouse(MOUSE_BUTTON_LEFT, true)
	var t3 := 0.0
	while t3 < 3.0 - 1e-6:
		await process_frame
		t3 += root.get_process_delta_time()
		any_draw = any_draw or bow.drawing
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait_s(0.3)
	print("METRIC 3 s linke Taste im Sattel (nach Q): drawing je %s, Pfeile %d" % [str(any_draw), shots.size()])
	check("3 s linke Taste im Sattel: spannt und schiesst (1 Pfeil)", any_draw and shots.size() == 1, "%s, %d" % [str(any_draw), shots.size()])

	# ---------------- Grenzfall: steil nach unten vor das Pony - das eigene Reittier wird nicht getroffen (Pfeil startet am Reiter, ueber dem Pony)
	await wait_s(1.5)   # der vorige Pfeil ist gelandet
	await look(Vector3(fwd.x * 0.26, -0.97, fwd.y * 0.26).normalized())
	bow.log.clear()
	shots.clear()
	mouse(MOUSE_BUTTON_LEFT, true)
	await wait_s(0.7)
	mouse(MOUSE_BUTTON_LEFT, false)
	await wait_s(1.0)
	var what := bow.log.map(func(e): return "%s%d" % [e["what"], int(e.get("i", -1))])
	print("METRIC steil nach unten (-75 Grad) im Sattel: Pfeile %d, Einschlaege %s" % [shots.size(), str(what)])
	check("Steil nach unten: 1 Pfeil, trifft nicht das eigene Pony", shots.size() == 1 and bow.log.size() == 1 and bow.log[0]["what"] != "pony", str(what))
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
