extends SceneTree

## T369/T386: "Fehlt: ..." nennt die Herkunft. Welt "klein", Seed 1337. Texte Zeichen fuer Zeichen.
## T369: Topf (seit T373 nicht mehr im Baumenue - die Bau-Meldung kommt ueber builder.place) in drei Faellen, mit Topf im Gepaeck kein Hinweis;
## Schiesspulver (Lagerfeuer) und Lehm; Meldung ohne Rezept unveraendert. T386: Eintopf im Winter ohne Pilz (Verarbeiten-Fenster, Feuer + Topf stehen),
## Sommer: Pilz da -> Zeile weg; Harz, Eiskristall, Honig je ein Fall; zwei Saisonstoffe: je eine Zeile, sortiert.
## Bild: Verarbeiten-Fenster und Rezeptdetail bei 1280x720 (Hinweiszeilen liegen ganz im Fenster). Gegenprobe Stand 2941: nur "Fehlt: Topf 1".
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func season(i: int) -> void:
	var th := fposmod((Seasons.mid(i) - Seasons.START_OFFSET) * 24.0, Seasons.YEAR_DAYS * 24.0)
	w.time_of_day.day = int(th / 24.0)
	w.time_of_day.hour = fmod(th, 24.0)

func build(id: StringName, items: Dictionary) -> String:
	w.inventory.items = items
	var p: Vector3 = w.player.position + (Vector3(1.2, 0.0, 0.0) if id == &"pot" else Vector3(6.0, 0.0, 6.0))   # der Topf gehoert aufs Feuer
	w.builder.message = ""
	w.builder.place(id, Vector3(p.x, w.terrain.height_at(p.x, p.z), p.z), 0)
	return w.builder.message

## Zusatz der Meldung fuer einen Stoff; ohne die Hinweisklasse (alter Stand) nur die bisherige Saisonnotiz.
func suffix(m: StringName) -> String:
	if not ResourceLoader.exists("res://scripts/craft_hints.gd"):
		return Seasons.season_note(m)
	return load("res://scripts/craft_hints.gd").suffix(m, w.inventory)

func craft(id: StringName, items: Dictionary) -> String:
	w.inventory.items = items
	return str(w.water_skin.craft_state(id)["reason"])

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	season(3)
	await frames(3)
	w.pois.funde[&"zimmermannsplan"] = true   # Kamin und Harzfackel sind sonst gesperrt
	var b: Builder = w.builder
	var at: Vector3 = w.player.position + Vector3(1.2, 0.0, 0.0)
	at.y = w.terrain.height_at(at.x, at.z)
	b.pieces.append({"uid": 8901, "id": &"campfire", "pos": at, "rot": 0, "supported": true, "burn": 600.0})
	b._spawn_node(b.piece_by_uid(8901))
	var chain := "Fehlt: Topf 1\nQuelle: Verarbeiten (Tab) - formen aus Lehm 2 (Wasser 2 + Stein 2) + Stein 1"
	var m1 := build(&"pot", {})
	check("Topf, gar nichts: ganze Kette", m1 == chain, m1)
	var m2 := build(&"pot", {&"stone": 5})
	check("Topf, nur Stein: ganze Kette", m2 == chain, m2)
	var m3 := build(&"pot", {&"stone": 5, &"water": 2})
	check("Topf, Stein und Wasser: ganze Kette", m3 == chain, m3)
	var m4 := build(&"pot", {&"clay": 2, &"stone": 1})
	check("Topf, Zutaten da: nur noch die Stelle", m4 == "Fehlt: Topf 1\nQuelle: Verarbeiten (Tab) - formen aus Lehm 2 + Stein 1", m4)
	var m5 := build(&"pot", {&"pot": 1})
	check("Topf im Gepaeck: keine Fehlt-Meldung", not m5.begins_with("Fehlt"), m5)
	var m6 := build(&"campfire", {&"wood": 3})
	check("Schiesspulver (Lagerfeuer): Stelle und Zutaten", m6 == "Fehlt: Schiesspulver 1\nQuelle: Verarbeiten (Tab) - mischen aus Schwefel 1 + Kohle 1", m6)
	var m7 := craft(&"pot", {&"stone": 1})
	check("Lehm (Topf formen): Stelle und Zutaten", m7 == "Fehlt: Lehm 2\nQuelle: Verarbeiten (Tab) - anruehren aus Wasser 2 + Stein 2", m7)
	var m8 := build(&"fireplace", {})
	check("Ohne Rezept unveraendert (Kamin)", m8 == "Fehlt: Stein 6", m8)
	b.pieces.append({"uid": 8902, "id": &"pot", "pos": at + Vector3(0, 0.6, 0), "rot": 0, "supported": true})
	b._spawn_node(b.piece_by_uid(8902))
	var s1 := craft(&"stew", {&"water": 1, &"honey": 1})
	check("Winter, Eintopf ohne Pilz: Saison, laufende Jahreszeit, Fundort", s1 == "Fehlt: Pilz 1 (Sommer/Herbst, gerade Winter)\nQuelle: Buesche (jeder 6.)", s1)
	var s2 := craft(&"stew", {&"water": 1})
	var lines := s2.trim_prefix("Fehlt: ").split("\n")
	check("Zwei Saisonstoffe: je zwei Zeilen, sortiert", lines.size() == 4 and lines[0] == "Honig 1 (Fruehling/Sommer, gerade Winter)" and lines[1].begins_with("Quelle: Bienenkorb") and lines[2].begins_with("Pilz 1 ") and lines[3].begins_with("Quelle: Buesche"), s2)
	season(2)
	await frames(3)
	var s3 := craft(&"stew", {&"water": 1, &"honey": 1})
	var s4 := craft(&"stew", {&"water": 1, &"honey": 1, &"mushroom": 1})
	check("Herbst: ohne 'gerade'; mit Pilz im Gepaeck keine Zeile", s3 == "Fehlt: Pilz 1 (Sommer/Herbst)\nQuelle: Buesche (jeder 6.)" and not s4.begins_with("Fehlt"), "%s / '%s'" % [s3, s4])
	var r1 := build(&"resintorch", {&"wood": 20, &"stone": 20, &"fiber": 20, &"wax": 9})
	check("Harz im Herbst", r1 == "Fehlt: Harz 1 (nur Fruehling, gerade Herbst)\nQuelle: Baeume", r1)
	var ice := suffix(&"ice")
	check("Eiskristall im Herbst", ice == " (nur Winter, gerade Herbst)\nQuelle: Felsen hoch oben", ice)
	var hon := suffix(&"honey")
	check("Honig im Herbst", hon == " (Fruehling/Sommer, gerade Herbst)\nQuelle: Bienenkorb (0,25/Std., max. 3)", hon)
	# Bild: Verarbeiten-Fenster im Winter
	season(3)
	w.inventory.items = {&"water": 1}
	await frames(3)
	w.ui.toggle_panel()
	await frames(8)
	var labels := []
	for id in [&"stew", &"pot"]:
		var l := w.ui.find_child("CraftState_%s" % id, true, false) as Label
		if l == null:
			check("Verarbeiten-Fenster: Zeile %s da" % id, false)
			continue
		var node: Node = l.get_parent()
		while node != null and not node is ScrollContainer:
			node = node.get_parent()
		if node != null:
			(node as ScrollContainer).ensure_control_visible(l)
		await frames(6)
		var rect := l.get_global_rect()
		var vis := root.get_visible_rect()
		var bright := -1
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			var img := root.get_texture().get_image()
			img.save_png("res://renders/t369_%s.png" % id)
			var xf: Transform2D = root.get_final_transform()
			var a: Vector2 = xf * rect.position
			var e: Vector2 = xf * rect.end
			bright = 0
			for y in range(maxi(int(a.y), 0), mini(int(e.y), img.get_height())):
				for x in range(maxi(int(a.x), 0), mini(int(e.x), img.get_width())):
					var c := img.get_pixel(x, y)
					if c.r > 0.6 and c.r - c.b > 0.15:
						bright += 1
		check("Verarbeiten-Fenster %s: Hinweis ganz im Fenster und im Bild lesbar" % id, l.text.contains("Fehlt: ") and l.text.contains("Quelle: "), "'%s' Rechteck %s, Schriftpixel %d" % [l.text, str(rect), bright])
		check("  ... %s liegt im Fenster, >= 100 Schriftpixel" % id, vis.encloses(rect) and (bright < 0 or bright >= 100), "%s in %s, %d px" % [str(rect), str(vis), bright])
	# T544: im Tab-Fenster wird keine Begruendung abgeschnitten (zwei fehlende Saisonstoffe = zwei Felder)
	var cut: Array[String] = []
	var n_state := 0
	for n in w.ui._inv_box.find_children("*State_*", "Label", true, false):
		var l := n as Label
		n_state += 1
		if l.get_line_count() > l.get_visible_line_count() or l.get_line_count() > 2:
			cut.append("%s: %d Zeilen, %d sichtbar" % [l.name, l.get_line_count(), l.get_visible_line_count()])
	check("T544 Tab-Fenster: keine Begruendung abgeschnitten, je Feld <= 2 Zeilen", n_state >= 5 and cut.is_empty(), "%d Felder; %s" % [n_state, str(cut)])
	w.ui.close_panel()
	await t544(at)
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)

# ---------------------------------------------------------------- T544: Texte kurz, zweizeilig, ganz im Bild
## Schriftzeilen im Bild: Gruppen von Pixelreihen mit heller Schrift im Rechteck des Labels (hinter dem HUD liegt eine schwarze Flaeche).
## Dazu die hellen Pixel im 2-px-Rand des Fensters (Text laeuft aus dem Bild).
func rows_of(l: Label) -> Dictionary:
	await frames(3)
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var xf: Transform2D = root.get_final_transform()
	var r := l.get_global_rect()
	var a: Vector2 = xf * r.position
	var e: Vector2 = xf * r.end
	var inside := a.x >= 0.0 and a.y >= 0.0 and e.x <= img.get_width() and e.y <= img.get_height()
	var groups := 0
	var before := false
	var px := 0
	for y in range(maxi(int(a.y), 0), mini(int(e.y) + 1, img.get_height())):
		var hit := 0
		for x in range(maxi(int(a.x), 0), mini(int(e.x) + 1, img.get_width())):
			if img.get_pixel(x, y).get_luminance() > 0.45:
				hit += 1
		px += hit
		if hit > 0 and not before:
			groups += 1
		before = hit > 0
	return {"rows": groups, "px": px, "inside": inside, "img": img, "rect": Rect2(a, e - a)}

func t544(at: Vector3) -> void:
	# Thymian wortgetreu, ueber den echten Verzehr
	w.inventory.items = {&"stew_thyme": 1}
	var said: String = w.water_skin.eat_herb_stew(&"stew_thyme")
	check("T544 Thymian-Text wortgetreu", said.contains("Herzen erholen sich im Sitzen doppelt so schnell - 10 min"), said)
	# Backofen ohne Feuer daneben: Hinweis am Ding und Meldung bei E
	var b: Builder = w.builder
	b.pieces = b.pieces.filter(func(p): return int(p["uid"]) < 8901)
	var oven_id: StringName = Farm.KINDS.find_key(&"oven")
	var smelt_id: StringName = Farm.KINDS.find_key(&"smelt")
	var spot: Vector3 = w.player.position + Vector3(0.6, 0.0, 0.0)
	b.pieces.append({"uid": 8910, "id": oven_id, "pos": spot, "rot": 0, "supported": true})
	w.inventory.items = {}
	check("T544 Backofen kalt: kurz", w.farm.stopped(b.piece_by_uid(8910)) == "Backofen kalt - Feuer in 3 m noetig", w.farm.stopped(b.piece_by_uid(8910)))
	b.pieces.append({"uid": 8911, "id": smelt_id, "pos": spot + Vector3(30, 0, 0), "rot": 0, "supported": true})
	var smelt_said: String = w.farm.use(8911)
	check("T544 Schmelzofen leer: kurz", smelt_said == "Schmelzofen: 3 Eisenerz + 1 Holz\n1 Torf = 10 Barren, 1 Glutstein = 20 Barren", smelt_said)
	if DisplayServer.get_name() == "headless":
		return
	var layer := CanvasLayer.new()   # schwarze Flaeche zwischen Welt und HUD
	layer.layer = -1
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = Vector2(4000, 4000)
	layer.add_child(black)
	root.add_child(layer)
	season(2)
	var win := root.get_window()
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1024, 768), Vector2i(640, 480)]:
		win.size = size
		await frames(6)
		var tag := "%dx%d" % [size.x, size.y]
		w.ui.flash("Fehlt: " + load("res://scripts/craft_hints.gd").text({&"honey": 1}, w.inventory), true)
		var st: Label = w.ui._status
		var m: Dictionary = await rows_of(st)
		check("T544 %s Meldung Honig: zwei Zeilen lesbar, ganz im Bild (%s)" % [tag, str(m["img"].get_size())], m["rows"] == 2 and m["inside"] and m["px"] >= 150, "%d Schriftzeilen, %d px, %s '%s'" % [m["rows"], m["px"], str(m["rect"]), st.text])
		m["img"].save_png("res://renders/t544_%s.png" % tag)
		check("T544 %s Aufgabe rueckt unter die Meldung" % tag, w.ui._quest_label.position.y >= st.position.y + st.size.y - 1.0, "%.0f gegen %.0f" % [w.ui._quest_label.position.y, st.position.y + st.size.y])
		var lab: Label = w.interact._label
		m = await rows_of(lab)
		check("T544 %s Backofen-Hinweis: zwei Zeilen, ganz im Bild" % tag, lab.visible and lab.text.contains("Backofen kalt") and m["rows"] == 2 and m["inside"] and m["px"] >= 150, "%d Schriftzeilen, %d px, %s '%s'" % [m["rows"], m["px"], str(m["rect"]), lab.text])
		var mid: float = m["rect"].get_center().x
		check("T544 %s Hinweis steht mittig (+- 3 px)" % tag, absf(mid - m["img"].get_width() * 0.5) <= 3.0, "%.0f von %d" % [mid, m["img"].get_width()])
		# Grenzfall: viel laengerer Text als je vorgesehen - er bricht um statt abzureissen
		w.ui.flash("Wort ".repeat(60).strip_edges(), true)
		m = await rows_of(st)
		check("T544 %s Grenzfall 300 Zeichen: umgebrochen, ganz im Bild" % tag, m["rows"] >= 2 and m["inside"] and st.get_line_count() == st.get_visible_line_count(), "%d Schriftzeilen, %s" % [m["rows"], str(m["rect"])])
		w.ui.flash("Gespeichert", true)
		m = await rows_of(st)
		check("T544 %s danach wieder einzeilig" % tag, m["rows"] == 1 and st.size.x < 300.0, "%d Zeilen, %.0f breit" % [m["rows"], st.size.x])
	layer.queue_free()
