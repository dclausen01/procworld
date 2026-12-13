extends SceneTree

## T424: Interaktions-Register. Argument --golden: schreibt nur die Vergleichsdatei (am ALTEN Stand zu erzeugen, mit der alten Interact-Klasse).
## Teil A (ohne Welt): 10 Stellen mit den echten Texten/Tasten/Reichweiten der Systeme, Vergleich mit tools/fixtures/interact_golden.txt (alter Stand).
## Teil B: Reihenfolge, Tastenkonflikt, Reichweite, Testangebot ohne game_ui-Aenderung; Teil C: echte Welt, Pixel im Bild, Laufzeit von resolve().
var fails := 0
const GOLDEN := "res://tools/fixtures/interact_golden.txt"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func stub_player() -> Node3D:
	var sc := GDScript.new()
	sc.source_code = "extends Node3D\nvar yaw := 0.0\nvar sitting_on := -1\nvar ui_blocked := false\n"
	sc.reload()
	var n := Node3D.new()
	n.set_script(sc)
	root.add_child(n)
	return n

func offer(text: String, key: StringName, pos: Variant, reach: float, target: String = "", extra := {}) -> Dictionary:
	var o := {"text": text, "key": key, "reach": reach, "act": func(): pass}
	if pos != null:
		o["pos"] = pos
	if target != "":
		o["target"] = target
	o.merge(extra, true)
	return o

## 10 Stellen: (Name, Angebote) - Texte und Tasten wie in den Quellen (glider.gd, boats.gd, loot.gd, pony_interact.gd, pois.gd, seat.gd, water.gd, builder, gathering)
func cases() -> Array:
	var fwd := Vector3(0, 0, -2.0)
	return [
		["Drache", [offer("Losfliegen", &"e", fwd, 3.0, "glider1"), offer("Drachen aufnehmen", &"shift_e", fwd, 3.0, "glider1")]],
		["Boot am Ufer", [offer("Einsteigen", &"e", fwd, 3.5, "boat1"), offer("Boot aufnehmen", &"shift_e", fwd, 3.5, "boat1")]],
		["Beute", [offer("Beute nehmen", &"e", Vector3(0, 0, -1.5), 2.5, "loot3")]],
		["Pony", [offer("Pony", &"e", Vector3(1.0, 0, -2.5), 3.0, "pony0")]],
		["Fundstueck", [offer("Fundstueck nehmen", &"e", Vector3(0, 0, -1.2), 2.5, "relic")]],
		["Ernten", [offer("Ernten (Holz)", &"e", Vector3(0.5, 1, -2.0), 3.0, "harvest4")]],
		["Tuer und Bienenkorb", [offer("Tuer", &"e", Vector3(0, 0, -2.0), 3.0, "door7"), offer("Bienenkorb leeren", &"e", Vector3(0, 0, -3.0), 3.0, "hive2")]],
		["Boot gegen Wasser (schwach)", [offer("Wasser schoepfen", &"e", Vector3(0, 0, -1.0), 3.0, "water", {"weak": true}), offer("Einsteigen", &"e", Vector3(2.0, 0, -2.0), 3.5, "boat1")]],
		["Absteigen (force)", [offer("Beute nehmen", &"e", Vector3(0, 0, -1.0), 2.5, "loot3"), offer("Absteigen", &"e", null, 0.0, "pony0", {"force": true})]],
		["Aufstehen im Sitzen / ausser Reichweite", [offer("Aufstehen", &"e", Vector3(0, 0, -0.5), 2.0, "seat"), offer("Beute nehmen", &"e", Vector3(0, 0, -9.0), 2.5, "loot3")]],
	]

func run_case(offers: Array) -> String:
	var pl := stub_player()
	var it = Interact.new()
	it.player = pl
	root.add_child(it)
	it.add_provider(func(): return offers)
	it.resolve()
	var s := "%s | E=%s | Shift=%s" % [it.hint, str(it.winner.get("text", "-")), str(it.winner_shift.get("text", "-"))]
	root.remove_child(it)
	it.free()
	pl.free()
	return s

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	var lines_out := []
	for c in cases():
		lines_out.append("%s => %s" % [c[0], run_case(c[1])])
	if "--golden" in OS.get_cmdline_user_args() or "--golden" in OS.get_cmdline_args():
		var f := FileAccess.open(GOLDEN, FileAccess.WRITE)
		f.store_string("\n".join(lines_out) + "\n")
		f.close()
		print("GOLDEN geschrieben: ", lines_out.size(), " Zeilen")
		quit(0)
		return
	await teil_a(lines_out)
	await teil_b()
	await teil_c()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func teil_a(now: Array) -> void:
	var gold := FileAccess.get_file_as_string(GOLDEN).strip_edges().split("\n")
	var dev := 0
	var which := []
	for i in now.size():
		if i >= gold.size() or gold[i] != now[i]:
			dev += 1
			which.append("%s: '%s' statt '%s'" % [i, now[i], gold[i] if i < gold.size() else "-"])
	check("Umstellung ohne Verhaltensaenderung: %d Abweichungen an %d Stellen (Vergleich mit dem alten Stand)" % [dev, now.size()], dev == 0 and now.size() == 10 and gold.size() == 10, str(which))

func new_reg_case(offers: Array):
	var pl := stub_player()
	var it = Interact.new()
	it.player = pl
	root.add_child(it)
	it.add_provider(func(): return offers)
	it.resolve()
	return it

func teil_b() -> void:
	var fwd := Vector3(0, 0, -1.0)
	# drei gleichzeitige: Drache 2 m, Tausch 3 m, Ernte 1 m - Prioritaeten 50 / 30 / 10
	var it = new_reg_case([
		offer("Drachen aufnehmen", &"shift_e", Vector3(0, 0, -2.0), 3.0, "glider1", {"priority": 50, "id": "drache"}),
		offer("Tausch", &"h", Vector3(0, 0, -3.0), 4.0, "tausch", {"priority": 30, "id": "tausch"}),
		offer("Ernten (Holz)", &"e", Vector3(0, 0, -1.0), 2.0, "harvest", {"priority": 10, "id": "ernte"})])
	var ids = it.ordered_offers.map(func(o): return o["id"])
	check("3 gleichzeitige Angebote (Drache 2 m, Tausch 3 m, Ernte 1 m): Reihenfolge nach Prioritaet %s" % str(ids), ids == ["drache", "tausch", "ernte"], "")
	var keys = it.ordered_offers.map(func(o): return o["key"])
	var shown: Array = it.lines
	check("... 3 Zeilen, Tasten eindeutig (%s)" % " | ".join(shown), shown.size() == 3 and keys.size() == 3 and (keys as Array).size() == (keys as Array).filter(func(k): return (keys as Array).count(k) == 1).size() and shown[0].begins_with("Shift+E") or shown[1].begins_with("Shift+E") or shown[2].begins_with("Shift+E"), "")
	check("... Reihenfolge der Zeilen: Drache, Tausch, Ernte", shown.size() == 3 and shown[0].contains("Drachen") and shown[1].begins_with("H") and shown[2].contains("Ernten"), str(shown))
	# vierte Angebot: nur drei angezeigt
	it = new_reg_case([
		offer("A", &"e", Vector3(0, 0, -1.0), 3.0, "a", {"priority": 4}), offer("B", &"h", Vector3(0, 0, -1.0), 3.0, "b", {"priority": 3}),
		offer("C", &"shift_e", Vector3(0, 0, -1.0), 3.0, "c", {"priority": 2}), offer("D", &"x", Vector3(0, 0, -1.0), 3.0, "d", {"priority": 1})])
	check("Grenzfall vier Angebote: hoechstens %d Zeilen (%d)" % [3, it.lines.size()], it.lines.size() == 3, str(it.lines))
	# Prioritaet schlaegt Winkel
	it = new_reg_case([offer("Nah, niedrig", &"e", Vector3(0, 0, -1.0), 3.0, "n", {"priority": 1}), offer("Seitlich, hoch", &"e", Vector3(0.6, 0, -1.0), 3.0, "s", {"priority": 9})])
	check("Prioritaet vor Winkel: seitliches Angebot mit hoher Prioritaet gewinnt E", it.winner.get("text") == "Seitlich, hoch", str(it.winner.get("text")))
	# Tastenkonflikt
	var hits := []
	it = new_reg_case([
		offer("Drachen aufnehmen", &"shift_e", Vector3(0, 0, -2.0), 3.0, "g", {"priority": 50, "act": func(): hits.append("drache")}),
		offer("Boot aufnehmen", &"shift_e", Vector3(0, 0, -2.0), 3.0, "b", {"priority": 20, "act": func(): hits.append("boot")})])
	var pressed = it.press(true)
	check("Tastenkonflikt Shift+E: hoechste Prioritaet gewinnt (%s), das andere wird genannt: %s" % [str(hits), str(it.lines)], pressed and hits == ["drache"] and it.lines.size() == 2 and it.lines[1] == "(2. Angebot: Boot aufnehmen)", "")
	# Reichweite: kein Angebot ueber reach
	it = new_reg_case([offer("zu weit", &"e", Vector3(0, 0, -3.5), 3.0, "w", {"priority": 99}), offer("gerade noch", &"e", Vector3(0, 0, -2.9), 3.0, "g")])
	check("Reichweite: 3,5 m bei reach 3,0 erscheint nicht, 2,9 m schon (Grenzfall)", it.lines.size() == 1 and it.lines[0].contains("gerade noch"), str(it.lines))
	var over := 0
	for o in it.ordered_offers:
		if o.has("pos") and Vector2(o["pos"].x, o["pos"].z).length() > float(o["reach"]):
			over += 1
	check("... %d Faelle ueber reach in der Liste" % over, over == 0, "")

func teil_c() -> void:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "klein", "--seed", "1337"])
	w.solo_path = "user://t424_check.json"
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		check("Welt startet", false, "")
		return
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	var pp: Vector3 = w.player.global_position
	var dummy_on := [true]
	var acted := []
	w.interact.add_provider(func(): return [
		{"id": "d1", "text": "Testangebot Eins", "key": &"dummy", "pos": pp, "reach": 4.0, "priority": 90, "target": "dummy1", "action": func(): acted.append(1)},
		{"id": "d2", "text": "Testangebot Zwei", "key": &"e", "pos": pp, "reach": 4.0, "priority": 80, "target": "dummy2", "action": func(): acted.append(2)},
		{"id": "d3", "text": "Testangebot Drei", "key": &"shift_e", "pos": pp, "reach": 4.0, "priority": 70, "target": "dummy3", "action": func(): acted.append(3)}] if dummy_on[0] else [])
	await frames(6)
	await RenderingServer.frame_post_draw
	var lab: Label = w.interact._label
	var n3 := lab_pixels(lab)
	var txt: String = lab.text
	dummy_on[0] = false
	await frames(6)
	await RenderingServer.frame_post_draw
	var n0 := lab_pixels(lab)
	var win := root.get_visible_rect().size
	check("Testangebot (Art dummy) erscheint im Bild ohne Aenderung an game_ui.gd: %d Schriftpixel mit, %d ohne, Text '%s' (Fenster %dx%d)" % [n3, n0, txt.replace("\n", " / "), win.x, win.y], n3 >= 300 and n0 < n3 / 4 and txt.count("\n") == 2, "")
	dummy_on[0] = true
	await frames(4)
	w.interact.press_key(&"dummy")
	check("Taste des Testangebots fuehrt es aus (Gesamtgewinner, Prioritaet 90)", acted == [1], str(acted))
	# Laufzeit resolve
	dummy_on[0] = false
	await frames(4)
	# Laufzeit: resolve gesamt minus die Quellen allein (die Quellen gab es schon vorher) = Aufschlag des Registers; Median von 7 Messungen
	var tot := []
	var src := []
	for r in 7:
		var t0 := Time.get_ticks_usec()
		for i in 300:
			w.interact.resolve()
		tot.append(float(Time.get_ticks_usec() - t0) / 300.0)
		t0 = Time.get_ticks_usec()
		for i in 300:
			for f: Callable in w.interact.reg._providers:
				f.call()
		src.append(float(Time.get_ticks_usec() - t0) / 300.0)
	tot.sort()
	src.sort()
	var over: float = tot[3] - src[3]
	print("METRIC resolve %.1f us, davon Quellen %.1f us, Register-Aufschlag %.1f us (%.3f %% einer 60-Hz-Bildzeit; alter Stand gemessen: 787 us gesamt)" % [tot[3], src[3], over, over / 166.67])
	check("Register-Aufschlag %.1f us je Bild = %.3f %% der Bildzeit (<= 1 %%); resolve gesamt %.0f us (alter Stand 787 us, Rauschen +-100)" % [over, over / 166.67, tot[3]], over <= 166.0, "")

func lab_pixels(lab: Label) -> int:
	var img := root.get_texture().get_image()
	var tr := root.get_final_transform()
	var rr := Rect2(lab.global_position, Vector2(lab.size.x, maxf(lab.size.y, lab.get_minimum_size().y)))
	var r := Rect2i(Vector2i(tr * rr.position), Vector2i(tr * rr.end - tr * rr.position))
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, img.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, img.get_width())):
			if img.get_pixel(x, y).get_luminance() > 0.93:
				n += 1
	return n
