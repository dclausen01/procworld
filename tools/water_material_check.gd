extends SceneTree

## T191 (tools/water_material_check.sh): Wasser als Material, KEIN Durst (Seed 1337, kleine Welt).
## Fuellen: am Seeufer (Blick aufs Wasser) bietet der Vermittler "Wasser schoepfen" an, E fuellt bis 3, voll kein Angebot, nach Verbrauch wieder fuellbar;
## zugefroren "Loch ins Eis hacken"; am Meer kein Angebot; Boot am Ufer gewinnt gegen das schwache Seeangebot. Brunnen/Zisterne: Vorpruefung mit einem
## eingesetzten Bauteil-Eintrag (die echten Bauteile kommen mit T190). Gepaeck: Zeile "Wasserschlauch" mit Tropfen-Symbol (Pixelprobe: blau) und "Wasser n/3".
## Rezepte (Tab - Verarbeiten, ueber die Knoepfe): Gerben, Eintopf, Lehm anruehren, Flachs roesten mit genauem Materialabzug und Ergebnis, ohne Zutat gesperrt.
## T352: Eintopf nur mit Feuer in 2,6 m (ohne: Knopf aus, Hinweis "Kochen braucht einen Kamin"); mit Kamin nach 8,5 s Spielzeit genau -1/-1/-1, +1 Eintopf.
## T353: dazu ein Topf am Kamin; der Eintopf kommt in den Topf und wird mit E (Vermittler) ins Gepaeck genommen.
## Eintopf: 1 Herz (4 Viertel) ueber 20 s, nicht sofort (Zeit von Hand, 1/60 s, gegen eine Kontrolle ohne Eintopf). Speichern/Laden ueber den echten
## Spielstand (Text-Rundreise): Wasser, Erzeugnisse und ein halb gewirkter Eintopf bleiben. Gegenprobe Durst: 10 Minuten Spielzeit mit laufender Welt -
## keine Meldung mit Durst/Trinken, Sprintgeschwindigkeit vorher/nachher gleich, Herzen und Wasser unveraendert. Render 144_wasser_tab.
var fails := 0
var w: Node
var ws: WaterSkin

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 3:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

func world_with(save: Dictionary) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	if not save.is_empty():
		ww.pending_save = save
	root.add_child(ww)
	if not await ToolGuard.await_world(self, ww):
		return null
	ww._autosave_t = -1e12   # kein Autosave in den Spielstand des Rechners
	ww.player.set_physics_process(false)
	ww.time_of_day.hours_per_second = 0.0
	ww.creatures.set_process(false)
	return ww

func stand(p: Vector3, yaw: float) -> void:
	var pl: PlayerController = w.player
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	for i in 3:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)

## Uferpunkt: Land (kein Wasser), 2 m daneben tiefer Wasser der gesuchten Art (See oder Meer); Rueckgabe [Landpunkt, yaw zum Wasser] oder [].
func shore(lake: bool, near: Vector2) -> Array:
	var f: HeightField = w.terrain
	var best := []
	var bd := 1e9
	for dx in range(-500, 501, 6):
		for dz in range(-500, 501, 6):
			var c := near + Vector2(dx, dz)
			if f.water_surface_at(c.x, c.y) > f.height_at(c.x, c.y) - 0.2:
				continue   # muss trockenes Land sein
			for k in 8:
				var a := k * TAU / 8.0
				var dir := Vector2(cos(a), sin(a))
				var q := c + dir * 2.0
				var deep := f.water_surface_at(q.x, q.y) - f.height_at(q.x, q.y)
				var is_l := f.lake_id_at(q.x, q.y) >= 0
				if deep > 0.3 and is_l == lake and f.water_surface_at(c.x + dir.x * 2.6, c.y + dir.y * 2.6) - f.height_at(c.x + dir.x * 2.6, c.y + dir.y * 2.6) > 0.3:
					var d := c.distance_to(near)
					if d < bd:
						bd = d
						best = [Vector3(c.x, f.height_at(c.x, c.y), c.y), atan2(-dir.x, -dir.y)]
	return best

## T352: Eintopf-Zeile. Ohne Feuer in 2,6 m: Knopf aus, Hinweis "Kochen braucht einen Kamin", nichts verbraucht. Dann Kamin 2 m vor dem Spieler
## (echtes Modul), Knopf druecken, 8,5 s Spielzeit warten: Zutaten je -1, Eintopf +1. Kamin danach wieder weg (Gepaeck wie vorher).
func stew_row(ui: GameUi) -> Array:
	var inv: Inventory = w.inventory
	var b: Builder = w.builder
	var btn := ui._inv_box.find_child("CraftBtn_stew", true, false) as Button
	var lbl := ui._inv_box.find_child("CraftState_stew", true, false) as Label
	var txt := lbl.text if lbl != null else "-"
	var before0 := inv.items.duplicate()
	if btn != null and not btn.disabled:
		btn.pressed.emit()
		await frames(1)
	print("METRIC eintopf ohne Feuer: Knopf aus %s, Zeile '%s'" % [btn == null or btn.disabled, txt])
	check("Eintopf ohne Feuer in 2,6 m: Knopf aus, Hinweis 'Kochen braucht einen Kamin', nichts verbraucht", btn != null and btn.disabled and txt.contains("Kochen braucht einen Kamin") and inv.items == before0, txt)
	b.funde[&"zimmermannsplan"] = true
	var keep := inv.items.duplicate()
	inv.add(&"stone", 6)
	var p: Vector3 = w.player.position
	var uid := b.place(&"fireplace", Vector3(p.x, w.terrain.height_at(p.x, p.z - 2.0), p.z - 2.0), 0)
	inv.add(&"pot", 1)   # T353: ohne Topf am Feuer kein Eintopf; Topf 0,9 m vor dem Spieler (zwischen ihm und dem Kamin)
	var pot := b.place(&"pot", Vector3(p.x, w.terrain.height_at(p.x, p.z - 0.9), p.z - 0.9), 0)
	inv.items = keep
	ui._refresh(true)
	await frames(1)
	var before := inv.items.duplicate()
	btn = ui._inv_box.find_child("CraftBtn_stew", true, false) as Button
	var dis := btn == null or btn.disabled
	if btn != null:
		btn.pressed.emit()
	var t := 0.0
	while t < 8.5:
		await process_frame
		t += root.get_process_delta_time()
	# T353: der Eintopf liegt im Topf; mit E (Vermittler, Tab zu) heraus ins Gepaeck
	var was_open: bool = ui.panel_open
	if was_open:
		ui.close_panel()
		await frames(1)
	w.player.yaw = 0.0
	var took: bool = w.interact.press(false)
	await frames(1)
	if was_open:
		ui.open_panel()
		ui._refresh(true)
		await frames(1)
	var delta := {}
	for k in inv.items.keys() + before.keys():
		var dv := inv.count(k) - int(before.get(k, 0))
		if dv != 0:
			delta[k] = dv
	var after := inv.items.duplicate()
	if pot > 0:
		b.remove(pot)
	if uid > 0:
		b.remove(uid)
	inv.items = after
	print("METRIC eintopf am Kamin (uid %d, 2 m, Topf %d): nach %.1f s, E am Topf %s, %s" % [uid, pot, t, took, delta])
	return [&"stew", dis, delta]

func sprint_speed() -> float:
	var pl: PlayerController = w.player
	var p0 := pl.position
	pl._gait_phase = 0.0   # Laufrhythmus von derselben Phase an (sonst +-5 % je nach Startzeitpunkt)
	pl.velocity = Vector3.ZERO
	for i in 60:
		pl.step(1.0 / 60.0, Vector2(0, 1), false, true)
	var v := Vector2(pl.position.x - p0.x, pl.position.z - p0.z).length()
	return v

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	w = await world_with({})
	if w == null:
		return
	ws = w.water_skin
	var inv: Inventory = w.inventory
	var vit: Vitals = w.vitals
	var f: HeightField = w.terrain
	var sp := f.find_spawn()
	print("METRIC seen: %d Seen in der Welt" % f.lake_map.lakes.size())
	# --- See: Angebot, Fuellen bis 3, voll, nachfuellbar
	var ls := shore(true, sp)
	check("Seeufer gefunden", not ls.is_empty(), str(ls))
	if ls.is_empty():
		quit(1)
		return
	stand(ls[0], ls[1])
	inv.items = {}
	var off0 := ws.offers()
	w.interact.resolve()
	var win0 := str(w.interact.winner.get("text", "-"))
	var pressed: bool = w.interact.press(false)
	var n1 := inv.count(&"water")
	w.interact.resolve()
	var win_full := str(w.interact.winner.get("text", "-"))
	var off_full := ws.offers()
	var r_full := ws.fill(&"lake")
	inv.items[&"water"] = 1
	var off_part := ws.offers()
	var r_re := ws.fill()
	print("METRIC see: Ufer %s, Hinweis '%s', E -> Wasser %d; voll: Angebote %d, Hinweis '%s', fill '%s'; bei 1/3 '%s' -> '%s' (%d)" % [str((ls[0] as Vector3).snapped(Vector3.ONE * 0.1)), win0, n1, off_full.size(), win_full, r_full, off_part[0]["text"] if not off_part.is_empty() else "-", r_re, inv.count(&"water")])
	check("Am See: E-Hinweis 'Wasser schoepfen (0/3)', E fuellt auf 3", not off0.is_empty() and win0 == "Wasser schoepfen (0/3)" and pressed and n1 == 3, win0)
	check("Schlauch voll: kein Angebot, Meldung 'voll'", off_full.is_empty() and win_full != "Wasser schoepfen (3/3)" and r_full.contains("voll"), r_full)
	check("Nachfuellbar: bei 1/3 wieder Angebot, fuellt auf 3", not off_part.is_empty() and inv.count(&"water") == 3, r_re)
	# --- Eis: im Winter zugefroren, E hackt ein Loch
	inv.items[&"water"] = 0
	w.apply_ice(true)
	var off_ice := ws.offers()
	var r_ice := ws.fill(&"lake")
	w.apply_ice(false)
	print("METRIC eis: Angebot '%s', fill '%s' (%d)" % [off_ice[0]["text"] if not off_ice.is_empty() else "-", r_ice, inv.count(&"water")])
	check("Zugefroren: 'Loch ins Eis hacken', fuellt auf 3", not off_ice.is_empty() and str(off_ice[0]["text"]).begins_with("Loch ins Eis") and inv.count(&"water") == 3, r_ice)
	# --- Boot am Ufer gewinnt gegen das Seeangebot (schwach)
	inv.items[&"water"] = 0
	var lp: Vector3 = ws.lake_point()
	var fake_boat := {"text": "Boot (Pruefung)", "key": &"e", "pos": lp + (lp - w.player.position).normalized() * 0.3, "reach": 4.0, "target": "probe", "act": func(): pass}
	var prov := func(): return [fake_boat]
	w.interact.add_provider(prov)
	w.interact.resolve()
	var win_boat := str(w.interact.winner.get("text", "-"))
	w.interact._providers.erase(prov)
	check("Anderes Angebot am Ufer (Boot) gewinnt gegen 'Wasser schoepfen'", win_boat == "Boot (Pruefung)", win_boat)
	# --- Meer: kein Angebot
	var ss := shore(false, sp)
	var off_sea := []
	if not ss.is_empty():
		stand(ss[0], ss[1])
		off_sea = ws.offers()
	var r_sea := ws.fill()
	print("METRIC meer: Ufer %s, Angebote %d, fill '%s'" % [str(ss), off_sea.size(), r_sea])
	check("Am Meer kein Angebot ('Hier gibt es kein Wasser')", not ss.is_empty() and off_sea.is_empty() and r_sea.begins_with("Hier gibt es kein Wasser"), r_sea)
	# --- Brunnen/Zisterne (Vorpruefung: Bauteil-Eintrag; echte Bauteile in T190)
	var b: Builder = w.builder
	var src_res := []
	for sid in WaterSkin.SOURCES:
		inv.items[&"water"] = 0
		var fp := {"uid": 990001, "id": sid, "pos": w.player.position + Vector3(1.5, 0, 0), "rot": 0}
		b.pieces.append(fp)
		var o := ws.offers()
		var r := ws.fill()
		b.pieces.erase(fp)
		src_res.append([sid, o[0]["text"] if not o.is_empty() else "-", r, inv.count(&"water")])
	print("METRIC quellen (Vorpruefung): %s" % str(src_res))
	check("Brunnen und Zisterne in Reichweite: Angebot, fuellt auf 3 (Vorpruefung)", src_res.all(func(e): return e[1] != "-" and e[3] == 3), str(src_res))
	# --- Rezepte ueber die Knoepfe im Tab-Menue
	stand(Vector3(sp.x, f.height_at(sp.x, sp.y), sp.y), 0.0)
	var ui: GameUi = w.ui
	inv.items = {&"water": 3, &"stone": 4, &"fiber": 6, &"wolf_pelt": 1, &"mushroom": 1, &"honey": 1}
	ui.open_panel()
	await frames(3)
	var locked := []
	inv.items[&"wolf_pelt"] = 0
	ui._refresh(true)
	await frames(1)
	var tb := ui._inv_box.find_child("CraftBtn_tan", true, false) as Button
	var tan_state := (ui._inv_box.find_child("CraftState_tan", true, false) as Label).text
	locked.append(tb != null and tb.disabled)
	inv.items[&"wolf_pelt"] = 1
	ui._refresh(true)
	await frames(1)
	var rows := []
	for id in [&"tan", &"stew", &"clay", &"flax"]:
		ui._refresh(true)
		await frames(1)
		if id == &"stew":   # T352: Eintopf nur am Feuer (Hinweis ohne Kamin, mit Kamin 8 s Kochzeit)
			rows.append(await stew_row(ui))
			inv.items[&"water"] = 3   # nachgefuellt fuer Lehm (2) und Flachs (1)
			continue
		var before := inv.items.duplicate()
		var btn := ui._inv_box.find_child("CraftBtn_%s" % id, true, false) as Button
		var dis := btn == null or btn.disabled
		if btn != null:
			btn.pressed.emit()
		await frames(1)
		var delta := {}
		for k in inv.items.keys() + before.keys():
			var dv := inv.count(k) - int(before.get(k, 0))
			if dv != 0:
				delta[k] = dv
		rows.append([id, dis, delta])
	print("METRIC rezepte: ohne Wolfsfell Gerben gesperrt %s ('%s'); %s" % [str(locked[0]), tan_state, str(rows)])
	check("Ohne Zutat gesperrt (Gerben ohne Wolfsfell, Knopf aus, 'Fehlt: Wolfsfell 1')", locked[0] and tan_state.contains("Fehlt: Wolfsfell 1"), tan_state)
	var want := {&"tan": {&"wolf_pelt": -1, &"water": -1, &"leather": 1}, &"stew": {&"water": -1, &"mushroom": -1, &"honey": -1, &"stew": 1}, &"clay": {&"water": -2, &"stone": -2, &"clay": 1}, &"flax": {&"fiber": -3, &"water": -1, &"retted_flax": 2}}
	for e in rows:
		var same: bool = (e[2] as Dictionary).size() == (want[e[0]] as Dictionary).size() and (want[e[0]] as Dictionary).keys().all(func(k): return (e[2] as Dictionary).get(k, 0) == want[e[0]][k])
		check("Rezept %s: Knopf frei, Abzug und Ergebnis genau %s" % [e[0], str(want[e[0]])], not e[1] and same, str(e[2]))
	# Gepaeck: Wasserschlauch mit Tropfen, Eintopf mit Essen
	inv.items[&"water"] = 2
	ui._refresh(true)
	await frames(2)
	var wrow := ui._inv_box.find_child("Luggage_water", true, false) as Control
	var wst := ui._inv_box.find_child("LuggageState_water", true, false) as Label
	var srow := ui._inv_box.find_child("Luggage_stew", true, false) as Control
	w._hud_layer.visible = true
	var img := await shot()
	var blue := 0
	if wrow != null:
		var r := Rect2i(wrow.get_global_rect())
		r.size.x = mini(r.size.x, 40)
		for y in range(r.position.y, r.end.y):
			for x in range(r.position.x, r.end.x):
				var c := img.get_pixel(clampi(x, 0, img.get_width() - 1), clampi(y, 0, img.get_height() - 1))
				if c.b > 0.75 and c.b > c.r + 0.3 and c.g > 0.45:
					blue += 1
	img.save_png(ProjectSettings.globalize_path("res://renders/144_wasser_tab.png"))
	print("METRIC gepaeck: Wasserschlauch %s, Zustand '%s', Tropfen %d blaue Pixel; Eintopf-Zeile %s" % [str(wrow != null), wst.text if wst != null else "-", blue, str(srow != null)])
	check("Gepaeck: 'Wasserschlauch' mit 'Wasser 2/3' und Tropfen-Symbol (Pixelprobe > 40 blaue Pixel)", wrow != null and wst != null and wst.text == "Wasser 2/3" and blue > 40, "%d" % blue)
	check("Gepaeck: Eintopf-Zeile mit Essen-Knopf", srow != null and ui._inv_box.find_child("LuggageBtn_stew", true, false) != null, "")
	# --- Eintopf: 1 Herz ueber 20 s, nicht sofort (gegen Kontrolle ohne Eintopf)
	ui.close_panel()
	vit.restore()
	inv.items[&"stew"] = 2
	w.satiety.meal(&"stew")   # T384: bei vollen Herzen wird nur abgelehnt, solange man noch satt ist
	var r_fullh := ws.eat_stew()
	vit.quarters = 4
	vit.since_hit = 0.0
	var ctrl := Vitals.new()
	ctrl.quarters = 4
	ctrl.since_hit = 0.0
	var r_eat := ws.eat_stew()
	var q0 := vit.quarters
	var r_again := ws.eat_stew()
	var curve := []
	var t := 0.0
	var marks := [0.5, 4.9, 5.1, 10.1, 15.1, 19.9, 20.1, 30.0]
	var mi := 0
	while mi < marks.size():
		vit.advance(1.0 / 60.0)
		ctrl.advance(1.0 / 60.0)
		t += 1.0 / 60.0
		if t >= marks[mi]:
			curve.append([marks[mi], vit.quarters, ctrl.quarters])
			mi += 1
	print("METRIC eintopf: bei vollen Herzen '%s'; gegessen '%s' (Eintopf jetzt %d), sofort %d Viertel, zweiter Eintopf '%s'; Verlauf [s, mit, ohne] %s" % [r_fullh, r_eat, inv.count(&"stew"), q0, r_again, str(curve)])
	var by := {}
	for e in curve:
		by[e[0]] = int(e[1]) - int(e[2])
	check("Eintopf heilt nicht sofort (Viertel direkt nach dem Essen unveraendert)", q0 == 4 and by[0.5] == 0, str(by))
	check("Eintopf: ein Viertel je 5 s, 1 Herz (4 Viertel) nach 20 s, danach nichts mehr (gegen Kontrolle)", by[4.9] == 0 and by[5.1] == 1 and by[10.1] == 2 and by[15.1] == 3 and by[19.9] == 3 and by[20.1] == 4 and by[30.0] == 4, str(by))
	check("Bei vollen Herzen und satt nicht gegessen; waehrend der Wirkung kein zweiter", r_fullh == "Du bist noch satt" and r_again == "Der Eintopf wirkt noch", r_fullh + " / " + r_again)
	# --- Speichern/Laden (echter Spielstand, Text-Rundreise) mit halb gewirktem Eintopf
	inv.items = {&"water": 2, &"leather": 1, &"clay": 1, &"retted_flax": 2, &"stew": 1}
	vit.quarters = 4
	vit.since_hit = 0.0
	ws.eat_stew()
	for i in 600:   # 10 s: 2 Viertel gewirkt, 2 offen
		vit.advance(1.0 / 60.0)
	var hb := [vit.quarters, vit.heal_left]
	var text := Savegame.to_text(w.save_dict())
	var keep := inv.items.duplicate()
	w.queue_free()
	await process_frame
	w = await world_with(Savegame.parse(text)["data"])
	if w == null:
		return
	ws = w.water_skin
	inv = w.inventory
	vit = w.vitals
	var got := {}
	for k in [&"water", &"leather", &"clay", &"retted_flax", &"stew"]:
		got[k] = inv.count(k)
	print("METRIC laden: vorher %s Heilung offen %d; nachher %s Heilung offen %d (alle %.1f s)" % [str(keep), hb[1], str(got), vit.heal_left, vit.heal_every])
	check("Nach Speichern/Laden: Wasser 2, Leder 1, Lehm 1, Roestflachs 2, Eintopf 0; der gegessene Eintopf wirkt weiter (2 Viertel offen)", got[&"water"] == 2 and got[&"leather"] == 1 and got[&"clay"] == 1 and got[&"retted_flax"] == 2 and got[&"stew"] == 0 and vit.heal_left == 2, str(got))
	# --- Gegenprobe Durst: 10 Minuten Spielzeit, Welt laeuft (Uhr, Wetter, Wildtiere, Spielerphysik)
	var pl: PlayerController = w.player
	var sp2: Vector2 = w.terrain.find_spawn()
	vit.restore()
	inv.items = {&"water": 3}
	stand(Vector3(sp2.x, w.terrain.height_at(sp2.x, sp2.y), sp2.y), 0.0)
	var start: Vector3 = pl.position
	var v0 := sprint_speed()
	stand(start, 0.0)
	pl.set_physics_process(true)
	w.time_of_day.hours_per_second = 0.02
	var h0: float = w.time_of_day.total_hours()
	RenderingServer.render_loop_enabled = false
	Engine.max_physics_steps_per_frame = 40
	Engine.time_scale = 20.0
	var seen := {}
	var game_s := 0.0
	var wall0 := Time.get_ticks_msec()
	while game_s < 600.0 and Time.get_ticks_msec() - wall0 < 900000:
		await process_frame
		game_s = (w.time_of_day.total_hours() - h0) / 0.02
		if ui_flash() != "":
			seen[ui_flash()] = true
		if w.interact.hint != "":
			seen["Hinweis: " + w.interact.hint] = true
	Engine.time_scale = 1.0
	RenderingServer.render_loop_enabled = true
	pl.set_physics_process(false)
	var banner: Array = w.finds.log if w.finds != null else []
	stand(start, 0.0)
	var v1 := sprint_speed()
	var all_txt := " ".join(PackedStringArray(seen.keys())) + " " + " ".join(PackedStringArray(banner.map(func(e): return str(e))))
	var thirst := all_txt.to_lower().contains("durst") or all_txt.to_lower().contains("trink") or all_txt.to_lower().contains("dehydr")
	print("METRIC durst-gegenprobe: %.1f s Spielzeit; Meldungen %s; Banner %s; Sprint vorher %.4f m/s, nachher %.4f m/s; Herzen %d/%d Viertel; Wasser %d" % [game_s, str(seen.keys()), str(banner), v0, v1, vit.quarters, vit.max_quarters(), inv.count(&"water")])
	check("Nach 10 min Spielzeit keine Durst-/Trink-Meldung", game_s >= 600.0 and not thirst, "%.1f s" % game_s)
	check("Sprintgeschwindigkeit unveraendert (±0,01 m/s), Herzen voll, Wasser unveraendert 3", absf(v1 - v0) <= 0.01 and v0 > 8.0 and vit.quarters == vit.max_quarters() and inv.count(&"water") == 3, "%.4f / %.4f" % [v0, v1])
	var cs := FileAccess.get_file_as_string("res://ui/cheat_sheet.gd").to_lower()
	check("F1-Spickzettel ohne Durst", not cs.contains("durst"), "")
	print("INFO Render renders/144_wasser_tab.png (Gepaeck mit Wasserschlauch und Eintopf, Bereich Verarbeiten)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func ui_flash() -> String:
	var ui: GameUi = w.ui
	return ui._flash if ui._flash_t > 0.0 else ""
