extends "res://tools/stamina_check.gd"

## T542: Solange der normale Eintopf wirkt (vitals.heal_left > 0), kostet nichts Ausdauer. Echte Tasten und Physikschritte, gegessen wird ueber den Knopf
## im Gepaeck. Dauersprint ueber das Ende der Wirkung hinaus, Sprung, Leiter, Schwimmen. Gegenfaelle: ohne Eintopf, Brot (heilt auch ueber Zeit),
## Kraeuter-Eintopf, ausser Atem vor dem Essen, Spielstand mitten in der Wirkung.

func eat(id: String) -> bool:
	release_all()
	w.satiety.left = 0.0
	w.vitals.heal_left = 0
	w.vitals.quarters = 4
	w.inventory.items[StringName(id)] = 1
	w.ui.open_panel()
	w.ui._refresh(true)
	await frames(2)
	var btn := w.ui.find_child("LuggageBtn_" + id, true, false) as Button
	var hit := btn != null and not btn.disabled   # der Knopf wird beim Auffrischen ersetzt
	if hit:
		btn.pressed.emit()
	w.ui.close_panel()
	await frames(2)
	return hit and w.inventory.count(StringName(id)) == 0

func sprint() -> void:
	key(KEY_W, true)
	key(KEY_SHIFT, true)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = await new_world({})
	await frames(5)
	p = w.player
	st = p.stamina
	w.creatures.list.clear()   # keine Gegner; die Kreaturen selbst laufen weiter, denn an ihnen haengt die Heilung (Vitals.advance)
	p.vegetation = null
	root.disable_3d = true
	physics_frame.connect(_on_tick)
	var lane := runway()

	await stand(lane, 0.0)
	st.value = 100.0
	sprint()
	await wait_s(5.0)
	check("ohne Eintopf: 5 s Sprint kosten wie bisher 60 (+-2)", absf(100.0 - st.value - 60.0) <= 2.0, "%.1f" % (100.0 - st.value))

	await stand(lane, 0.0)
	check("Eintopf gegessen, wirkt", await eat("stew") and w.vitals.heal_left > 0, "%d Viertel" % w.vitals.heal_left)
	st.value = 70.0
	sprint()
	var t0 := tick
	var low: float = st.value
	var v := 0.0
	while w.vitals.heal_left > 0 and tick - t0 < 30 * HZ:
		if v == 0.0 and tick - t0 > 2 * HZ:
			v = await speed_over(2.0)
		await physics_frame
		if w.vitals.heal_left > 0:
			low = minf(low, st.value)
	var secs := (tick - t0) / HZ
	check("mit Eintopf: Dauersprint ueber die ganze Wirkung, Wert sinkt nie", low >= 70.0 and secs > 15.0, "%.1f s, tiefster Wert %.1f (ohne Eintopf leer nach 8,3 s)" % [secs, low])
	check("mit Eintopf: Tempo bleibt 9 m/s", absf(v - 9.0) <= 0.5, "%.2f m/s" % v)
	var at_end: float = st.value
	await wait_s(3.0)   # Tasten bleiben gedrueckt
	check("nach dem Ende sinkt sie im selben Sprint wieder um 12/s (+-1)", absf((at_end - st.value) / 3.0 - 12.0) <= 1.0, "%.1f/s" % ((at_end - st.value) / 3.0))

	# Sprung, Leiter und Schwimmen
	await stand(lane, 0.0)
	await eat("stew")
	st.value = 70.0
	for i in 2:
		key(KEY_SPACE, true)
		await wait_s(0.1)
		key(KEY_SPACE, false)
		await wait_s(0.9)
	check("mit Eintopf: zwei Spruenge kosten nichts", st.value >= 70.0, "%.1f" % st.value)
	var base := Vector3(lane.x, w.terrain.height_at(lane.x, lane.z - 2.0), lane.z - 2.0)
	var pieces: Array[Dictionary] = [{"uid": 1, "id": &"ladder", "pos": base, "rot": 0, "supported": true}]
	w.builder.restore(pieces, 2)
	await stand(base + Vector3(0, 0, 0.7), 0.0)
	st.value = 70.0
	key(KEY_W, true)
	var n := 0
	while p.on_ladder < 0 and n < 120:
		await physics_frame
		n += 1
	var y0: float = p.position.y
	await wait_s(1.0)
	check("mit Eintopf: Leiter kostet nichts", w.vitals.heal_left > 0 and p.position.y > y0 + 0.5 and st.value >= 70.0, "%.2f m hoeher, Wert %.1f" % [p.position.y - y0, st.value])
	var none: Array[Dictionary] = []
	w.builder.restore(none, 2)
	p.on_ladder = -1
	var sea := deep_water()
	await stand(sea, 0.0)
	await eat("stew")
	st.value = 70.0
	sprint()
	await wait_s(4.0)
	check("mit Eintopf: Schwimm-Sprint kostet nichts", p.swimming and w.vitals.heal_left > 0 and st.value >= 70.0, "Wert %.1f" % st.value)

	# Gegenfaelle
	await stand(lane, 0.0)
	var ate := await eat("bread")
	st.value = 100.0
	sprint()
	await wait_s(3.0)
	check("Brot: heilt auch ueber Zeit, die Ausdauer sinkt trotzdem", ate and w.vitals.heal_left > 0 and absf(100.0 - st.value - 36.0) <= 2.0, "%.1f" % (100.0 - st.value))
	await stand(lane, 0.0)
	ate = await eat("stew_sage")
	st.value = 100.0
	sprint()
	await wait_s(3.0)
	check("Kraeuter-Eintopf: Ausdauer sinkt wie sonst", ate and w.vitals.buff == &"sage" and absf(100.0 - st.value - 36.0) <= 2.0, "%.1f" % (100.0 - st.value))
	await stand(lane, 0.0)
	st.value = 3.0
	sprint()
	await wait_s(0.1)
	var locked: float = st.lock
	await eat("stew")
	sprint()
	var slow := await speed_over(0.8)
	check("ausser Atem vor dem Essen: die Sperre gilt weiter", locked > 1.5 and st.lock > 0.0 and w.vitals.heal_left > 0 and absf(slow - 5.0) <= 0.7, "Sperre %.1f s, %.2f m/s" % [st.lock, slow])

	# Spielstand mitten in der Wirkung, auch einer von vor T542 (ohne das neue Feld)
	var d: Dictionary = JSON.parse_string(JSON.stringify(w.vitals.to_dict()))
	var old := d.duplicate()
	old.erase("heal_stew")
	var loaded := []
	for q in [d, old]:
		var x := Vitals.new()
		x.restore_heal(q)
		loaded.append(x.has_method("stew_works") and x.call("stew_works"))
	check("Spielstand mitten in der Wirkung: sie laeuft weiter (neu und alt)", loaded == [true, true], str(loaded))

	# Grenze: bei vollen Herzen endet die Heilung (T191) - und damit die Wirkung - frueher
	await stand(lane, 0.0)
	await eat("stew")
	w.vitals.quarters = w.vitals.max_quarters()
	t0 = tick
	while w.vitals.heal_left > 0 and tick - t0 < 30 * HZ:
		await physics_frame
	print("METRIC volle Herzen: Wirkung endet nach %.1f s" % ((tick - t0) / HZ))
	finish()
