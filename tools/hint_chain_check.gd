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
	var chain := "Fehlt: Topf 1 — im Verarbeiten-Fenster formen: Lehm 2 (Wasser 2 + Stein 2) + Stein 1"
	var m1 := build(&"pot", {})
	check("Topf, gar nichts: ganze Kette", m1 == chain, m1)
	var m2 := build(&"pot", {&"stone": 5})
	check("Topf, nur Stein: ganze Kette", m2 == chain, m2)
	var m3 := build(&"pot", {&"stone": 5, &"water": 2})
	check("Topf, Stein und Wasser: ganze Kette", m3 == chain, m3)
	var m4 := build(&"pot", {&"clay": 2, &"stone": 1})
	check("Topf, Zutaten da: nur noch die Stelle", m4 == "Fehlt: Topf 1 — im Verarbeiten-Fenster formen (Lehm 2, Stein 1)", m4)
	var m5 := build(&"pot", {&"pot": 1})
	check("Topf im Gepaeck: keine Fehlt-Meldung", not m5.begins_with("Fehlt"), m5)
	var m6 := build(&"campfire", {&"wood": 3})
	check("Schiesspulver (Lagerfeuer): Stelle und Zutaten", m6 == "Fehlt: Schiesspulver 1 — im Verarbeiten-Fenster mischen (Schwefel 1, Kohle 1)", m6)
	var m7 := craft(&"pot", {&"stone": 1})
	check("Lehm (Topf formen): Stelle und Zutaten", m7 == "Fehlt: Lehm 2 — im Verarbeiten-Fenster anruehren (Wasser 2, Stein 2)", m7)
	var m8 := build(&"fireplace", {})
	check("Ohne Rezept unveraendert (Kamin)", m8 == "Fehlt: Stein 6", m8)
	b.pieces.append({"uid": 8902, "id": &"pot", "pos": at + Vector3(0, 0.6, 0), "rot": 0, "supported": true})
	b._spawn_node(b.piece_by_uid(8902))
	var s1 := craft(&"stew", {&"water": 1, &"honey": 1})
	check("Winter, Eintopf ohne Pilz: Saison, laufende Jahreszeit, Fundort", s1 == "Fehlt: Pilz 1 (Sommer und Herbst — gerade Winter) an Bueschen (jeder 6.)", s1)
	var s2 := craft(&"stew", {&"water": 1})
	var lines := s2.trim_prefix("Fehlt: ").split("\n")
	check("Zwei Saisonstoffe: je eine Zeile, sortiert", lines.size() == 2 and lines[0].begins_with("Honig 1 (Fruehling und Sommer — gerade Winter) am Bienenkorb") and lines[1].begins_with("Pilz 1 "), s2)
	season(2)
	await frames(3)
	var s3 := craft(&"stew", {&"water": 1, &"honey": 1})
	var s4 := craft(&"stew", {&"water": 1, &"honey": 1, &"mushroom": 1})
	check("Herbst: ohne 'gerade'; mit Pilz im Gepaeck keine Zeile", s3 == "Fehlt: Pilz 1 (Sommer und Herbst) an Bueschen (jeder 6.)" and not s4.begins_with("Fehlt"), "%s / '%s'" % [s3, s4])
	var r1 := build(&"resintorch", {&"wood": 20, &"stone": 20, &"fiber": 20, &"wax": 9})
	check("Harz im Herbst", r1 == "Fehlt: Harz 1 (nur Fruehling — gerade Herbst) an Baeumen", r1)
	var ice := suffix(&"ice")
	check("Eiskristall im Herbst", ice == " (nur Winter — gerade Herbst) an Felsen hoch oben", ice)
	var hon := suffix(&"honey")
	check("Honig im Herbst", hon == " (Fruehling und Sommer — gerade Herbst) am Bienenkorb (0,125 je Spielstunde, hoechstens 3)", hon)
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
		check("Verarbeiten-Fenster %s: Hinweis ganz im Fenster und im Bild lesbar" % id, l.text.contains(" — ") or l.text.contains("(") , "'%s' Rechteck %s, Schriftpixel %d" % [l.text, str(rect), bright])
		check("  ... %s liegt im Fenster, >= 100 Schriftpixel" % id, vis.encloses(rect) and (bright < 0 or bright >= 100), "%s in %s, %d px" % [str(rect), str(vis), bright])
	print("RESULT fails=", fails)
	quit(1 if fails > 0 else 0)
