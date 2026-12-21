extends SceneTree

## T476: Der Strahl des Bauens (builder.raycast) darf nicht mit jedem Bauteil jeden Schritt teurer werden. Messung im Hub (72 Bauteile): der Strahl nach oben
## ins Freie (creatures.player_roofed, 10 Hz im pos-Versand) kostete 468 ms und hielt das Spiel bei ~2 fps fest (Rueckkopplung ueber _pos_t).
## Prueft: (1) Ergebnis Strahl fuer Strahl gleich der Referenz (raycast_slow = alle Bauteile je Schritt), auch an den Raendern der Huellkugeln, bei offener/
## geschlossener Tuer und fuer Strahlen, die im Gelaende beginnen; (2) Zeit: Strahl ins Freie >= 8 x schneller und <= 40 ms bei 80 Bauteilen.
## Aufruf ueber tools/raycast_perf_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func same(a: Dictionary, b: Dictionary) -> bool:
	return a["hit"] == b["hit"] and int(a["uid"]) == int(b["uid"]) and (a["point"] as Vector3).is_equal_approx(b["point"])

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	OS.set_environment("PW_CFG_PATH", "user://raycast_perf_check_cfg.json")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerSettings.path()))
	PlayerSettings.reload()
	await process_frame
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	var b: Builder = w.builder
	var c: Vector3 = w.player.position
	var ids: Array[StringName] = []
	for r: Dictionary in Recipes.list():
		ids.append(r["id"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 476
	var uid := 900000
	# feste Auswahl zuerst (die Rezeptliste waechst mit dem Spiel; die Zufallsauswahl allein enthielt zeitweise keine Tuer und keinen Sockel):
	# Boeden hoch ueber dem Hang (haben einen Sockel), Waende, Tuer, Dach, jeweils in beiden Drehungen
	for fixed_id in [&"floor", &"wall", &"door", &"doorleaf", &"roof", &"floor", &"floor"]:
		for rot_k in [0, 1, 3]:
			var fpos := c + Vector3(rng.randf_range(-12.0, 12.0), 0.0, rng.randf_range(-12.0, 12.0))
			fpos.y = w.terrain.height_at(fpos.x, fpos.z) + rng.randf_range(1.0, 3.0)
			uid += 1
			b.add_local_only(fixed_id, fpos, rot_k, uid)
	while b.pieces.size() < 80:
		var id: StringName = ids[rng.randi() % ids.size()]
		var pos := c + Vector3(rng.randf_range(-24.0, 24.0), 0.0, rng.randf_range(-24.0, 24.0))
		pos.y = w.terrain.height_at(pos.x, pos.z) + rng.randf_range(0.0, 3.5)
		uid += 1
		if b.add_local_only(id, pos, rng.randi() % 4, uid) < 0:
			break
	check("T476 Aufbau: >= 80 Bauteile in der Welt", b.pieces.size() >= 80, str(b.pieces.size()))

	# --- 1. Gleichheit mit der Referenz ------------------------------------------------------
	var n := 0
	var diff := 0
	var hits := 0
	var worst := ""
	for i in 320:
		var o: Vector3
		var d: Vector3
		match i % 8:
			0, 1, 2, 3:   # gezielt auf ein Bauteil (Treffer, Streifschuesse an den Huellkugeln durch Versatz des Ziels)
				var p: Dictionary = b.pieces[rng.randi() % b.pieces.size()]
				var rad := b._bound_of(p)
				var target: Vector3 = (p["pos"] as Vector3) + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)) * rad * rng.randf_range(0.0, 1.3)
				o = target + Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-0.3, 1.0), rng.randf_range(-1.0, 1.0)).normalized() * rng.randf_range(1.0, 9.0)
				d = (target - o).normalized()
			4:   # irgendwo im Gebiet, Zufallsrichtung
				o = c + Vector3(rng.randf_range(-30.0, 30.0), rng.randf_range(0.0, 8.0), rng.randf_range(-30.0, 30.0))
				d = Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
			5, 6:   # senkrecht nach oben (wie player_roofed)
				o = c + Vector3(rng.randf_range(-30.0, 30.0), 1.7, rng.randf_range(-30.0, 30.0))
				o.y += w.terrain.height_at(o.x, o.z) - c.y
				d = Vector3.UP
			_:   # im Gelaende beginnend und nach unten/seitlich
				o = c + Vector3(rng.randf_range(-30.0, 30.0), 0.0, rng.randf_range(-30.0, 30.0))
				o.y = w.terrain.height_at(o.x, o.z) - rng.randf_range(0.0, 3.0)
				d = Vector3(rng.randf_range(-1.0, 1.0), -rng.randf_range(0.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
		var a := b.raycast(o, d)
		var r0 := b.raycast_slow(o, d)
		n += 1
		if int(r0["uid"]) >= 0:
			hits += 1
		if not same(a, r0):
			diff += 1
			worst = "%s %s -> %s / %s" % [str(o), str(d), str(a), str(r0)]
	check("T476 Strahl wie Referenz (320 Strahlen, davon mit Bauteil-Treffer: ab 40)", diff == 0 and hits >= 40, "%d Abweichungen, %d Treffer %s" % [diff, hits, worst])

	# Tuer offen/geschlossen: die Quader aendern sich, die Huellkugel muss mitgehen
	var door := -1
	for p in b.pieces:
		if p.has("open"):
			door = int(p["uid"])
			break
	if door >= 0:
		var pd: Dictionary = b.piece_by_uid(door)
		var dd := 0
		for state in [true, false, true]:
			pd["open"] = state
			for i in 120:
				var o := (pd["pos"] as Vector3) + Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-1.0, 3.0), rng.randf_range(-3.0, 3.0))
				var d := Vector3(rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0), rng.randf_range(-1.0, 1.0)).normalized()
				if not same(b.raycast(o, d), b.raycast_slow(o, d)):
					dd += 1
		check("T476 Tuer offen/zu/offen: Strahl wie Referenz (360 Strahlen)", dd == 0, "%d Abweichungen" % dd)
	else:
		check("T476 Tuer vorhanden (fuer den Offen-Fall)", false, "keine Tuer unter den Bauteilen")

	# --- 1a. support_of (Zwischenspeicher) wie die Referenz, auch nach Verschieben/Drehen und beim zweiten Aufruf ---
	var bad_sup := 0
	var sup_with := 0
	for pass_n in 2:   # 1. Durchgang fuellt den Speicher, 2. Durchgang liest daraus
		for p in b.pieces:
			var a: Dictionary = b.support_of(p)
			if a != b.support_of_slow(p):
				bad_sup += 1
			if not a.is_empty():
				sup_with += 1
	var moved := 0
	for k in mini(12, b.pieces.size()):   # Lage und Drehung aendern: der Schluessel muss mitgehen (alter Eintrag darf nicht gelten)
		var p: Dictionary = b.pieces[k]
		p["pos"] = (p["pos"] as Vector3) + Vector3(rng.randf_range(-3.0, 3.0), rng.randf_range(-1.5, 1.5), rng.randf_range(-3.0, 3.0))
		p["rot"] = (int(p["rot"]) + 1) % 4
		if b.support_of(p) != b.support_of_slow(p):
			bad_sup += 1
		moved += 1
	var sup_copy_ok := true
	for p in b.pieces:
		var s1: Dictionary = b.support_of(p)
		if not s1.is_empty():
			s1["c"] = Vector3(99, 99, 99)   # Aufrufer veraendert seine Kopie ...
			sup_copy_ok = sup_copy_ok and b.support_of(p)["c"] != Vector3(99, 99, 99)   # ... der Speicher bleibt unberuehrt
	check("T476 support_of wie die Referenz (160 Aufrufe, %d mit Sockel, %d verschoben/gedreht)" % [sup_with, moved], bad_sup == 0 and sup_with > 0, "%d Abweichungen" % bad_sup)
	check("T476 support_of liefert Kopien (Aenderung beim Aufrufer verfaelscht den Speicher nicht)", sup_copy_ok, "")
	var tb := Time.get_ticks_usec()
	for i in 100:
		for p in b.pieces:
			b.support_of(p)
	var ms_sup := (Time.get_ticks_usec() - tb) / 1000.0 / 100.0
	tb = Time.get_ticks_usec()
	for i in 100:
		for p in b.pieces:
			b.support_of_slow(p)
	var ms_sup_slow := (Time.get_ticks_usec() - tb) / 1000.0 / 100.0
	check("T476 support_of >= 4 x schneller als die Referenz (alle Bauteile)", ms_sup * 4.0 <= ms_sup_slow, "%.3f ms statt %.3f ms (%.0f x)" % [ms_sup, ms_sup_slow, ms_sup_slow / maxf(ms_sup, 0.0001)])

	# --- 1b. Recipes.find wie die Referenz (auch mit zur Laufzeit registrierten Rezepten und nach extra.clear) ---
	var bad_find := 0
	var all_ids: Array = []
	for r: Dictionary in Recipes.ALL:
		all_ids.append(r["id"])
	for r: Dictionary in Recipes.HIDDEN:
		all_ids.append(r["id"])
	all_ids.append(&"gibt_es_nicht")
	for id in all_ids:
		if Recipes.find(id) != Recipes.find_slow(id):
			bad_find += 1
	var rec_a := {"id": &"t476_a", "name": "A", "place": &"wall", "shape": &"box", "stack": true, "cost": {&"wood": 1}, "unlock": {}, "color": Color(0.5, 0.5, 0.5), "boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(0.6, 3, 0.6)}]}
	check("T476 Testrezept A ist gueltig und registriert", Recipes.register(rec_a), "")
	if Recipes.find(&"t476_a") != Recipes.find_slow(&"t476_a") or Recipes.find(&"t476_a").is_empty():
		bad_find += 1
	Recipes.extra.clear()   # gleiche Groesse, andere Kennung: ein Index ueber extra wuerde hier veralten
	var rec_b := {"id": &"t476_b", "name": "B", "place": &"wall", "shape": &"box", "stack": true, "cost": {&"wood": 1}, "unlock": {}, "color": Color(0.5, 0.5, 0.5), "boxes": [{"c": Vector3(0, 1.5, 0), "s": Vector3(0.6, 3, 0.6)}]}
	check("T476 Testrezept B ist gueltig und registriert", Recipes.register(rec_b), "")
	if not Recipes.find(&"t476_a").is_empty() or Recipes.find(&"t476_b").is_empty() or Recipes.find(&"t476_b") != Recipes.find_slow(&"t476_b"):
		bad_find += 1
	Recipes.extra.clear()
	check("T476 Recipes.find wie die Referenz (%d Kennungen, Laufzeit-Rezepte, extra geleert und neu belegt)" % all_ids.size(), bad_find == 0, "%d Abweichungen" % bad_find)
	var tf := Time.get_ticks_usec()
	for i in 20000:
		Recipes.find(&"floor")
	var us_new := (Time.get_ticks_usec() - tf) / 20000.0
	tf = Time.get_ticks_usec()
	for i in 20000:
		Recipes.find_slow(&"floor")
	var us_old := (Time.get_ticks_usec() - tf) / 20000.0
	check("T476 Recipes.find >= 4 x schneller als die Referenz", us_new * 4.0 <= us_old, "%.2f us statt %.2f us (%.0f x)" % [us_new, us_old, us_old / maxf(us_new, 0.001)])

	# --- 2. Zeit: Strahl nach oben ins Freie ---------------------------------------------------
	var open_spot := c + Vector3(400.0, 0.0, 400.0)   # weit weg von allen Bauteilen
	open_spot.y = w.terrain.height_at(open_spot.x, open_spot.z) + 1.7
	var runs := 3
	var t0 := Time.get_ticks_usec()
	for i in runs:
		b.raycast_slow(open_spot, Vector3.UP)
	var ms_slow := (Time.get_ticks_usec() - t0) / 1000.0 / runs
	t0 = Time.get_ticks_usec()
	for i in runs:
		b.raycast(open_spot, Vector3.UP)
	var ms_new := (Time.get_ticks_usec() - t0) / 1000.0 / runs
	check("T476 Strahl nach oben ins Freie: >= 8 x schneller als alle Bauteile je Schritt", ms_new * 8.0 <= ms_slow, "%.1f ms statt %.1f ms (%.0f x)" % [ms_new, ms_slow, ms_slow / maxf(ms_new, 0.001)])
	check("T476 Strahl nach oben ins Freie: <= 40 ms (Bildbudget des 10-Hz-Versands)", ms_new <= 40.0, "%.1f ms bei %d Bauteilen" % [ms_new, b.pieces.size()])
	t0 = Time.get_ticks_usec()
	var roofed: bool = w.creatures.player_roofed(open_spot - Vector3(0, 1.7, 0))
	var ms_roofed := (Time.get_ticks_usec() - t0) / 1000.0
	check("T476 player_roofed im Freien: false und schnell", not roofed and ms_roofed <= 40.0, "%.1f ms" % ms_roofed)
	quit(1 if fails > 0 else 0)
