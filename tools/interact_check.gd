extends SceneTree

## T171 (Vermittler fuer E) und T173 (Drache wie das Boot), echte Spielszene. Drei Angebote im Kreis um den Spieler (Pony, liegender Drache, Beute):
## je nach Blick fuehrt E / Shift+E nur das angesehene aus (Zustaende vorher/nachher). 30 Grad Drehung wechselt den Hinweis (Pixelprobe). 4 gegen 6 Grad:
## das naehere am Fadenkreuz gewinnt. Leerer Blick: 0 Effekte, keine Meldung. Boot am Ufer und Beute: Blick entscheidet, im Boot steigt E aus.
## Fundstueck: Pony-Futter und Flachs unveraendert. T173: Shift+E aus 2,5 m nimmt den Drachen (T207: E daran startet, siehe glider_control_check); Tab-Gepaeck
## "Flugdrache"/"Auslegen" (Pixelprobe), 1,5 m vor dem Spieler, im Wasser und am Hang > 25 Grad abgelehnt; Speichern/Laden. Echte E-Taste einmal ueber
## push_input (kein Doppel-Effekt ueber die Knoten). Render 123.
var fails := 0
var w: Node
var it: Interact
var notes := []

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func ground(p: Vector2) -> Vector3:
	return Vector3(p.x, w.terrain.height_at(p.x, p.y), p.y)

## Blick waagerecht in Richtung Winkel a (Grad, xz: 0 = +x, 90 = +z).
func look(a_deg: float) -> void:
	var v := Vector2(cos(deg_to_rad(a_deg)), sin(deg_to_rad(a_deg)))
	w.player.yaw = atan2(-v.x, -v.y)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = -0.35
	w.player.camera.rotation.x = w.player.pitch

func at(L: Vector2, a_deg: float, r: float) -> Vector2:
	return L + Vector2(cos(deg_to_rad(a_deg)), sin(deg_to_rad(a_deg))) * r

func key_e(shift: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_E
	ev.physical_keycode = KEY_E
	ev.shift_pressed = shift
	ev.pressed = true
	root.push_input(ev)
	var ev2 := ev.duplicate()
	ev2.pressed = false
	root.push_input(ev2)

func flat_spot(near: Vector2) -> Vector2:
	var best := near
	var bs := 1e9
	for dx in range(-60, 61, 6):
		for dz in range(-60, 61, 6):
			var c := near + Vector2(dx, dz)
			if w.terrain.above_water_at(c.x, c.y) < 1.5:
				continue
			var h = w.terrain.height_at(c.x, c.y)
			var span := 0.0
			for a in 8:
				var q := at(c, a * 45.0, 4.0)
				span = maxf(span, absf(w.terrain.height_at(q.x, q.y) - h))
			if span < bs:
				bs = span
				best = c
	return best

func state() -> Dictionary:
	return {"feeds": int(w.ponies.list[0]["feeds"]), "fiber": w.inventory.count(&"fiber"), "drops_g": w.pois.glider_drops.size(), "drachen": w.inventory.count(Glider.ITEM),
		"loot": w.loot.drops.size(), "zahn": w.inventory.count(&"shadow_tooth"), "boat": w.player.riding, "funde": w.pois.funde.size()}

func _initialize() -> void:
	ToolGuard.watch(self, 500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 14.0
	w.ponies.set_process(false)
	w.wildlife.set_process(false)
	w.creatures.set_process(false)
	w.loot.set_process(false)
	it = w.interact
	for n in [w.pony_interact, w.boats, w.glider, w.loot, w.builder]:
		n.notice.connect(func(m): notes.append(m))
	check("alle Quellen am Vermittler (eigene E-Behandlung schweigt)", w.gathering.mediated and w.builder.mediated and w.boats.mediated and w.glider.mediated and w.loot.mediated and w.pois.mediated and w.pony_interact.mediated, "")
	var L = flat_spot(w.terrain.find_spawn() + Vector2(30, 0))
	w.player.place_at(L.x, L.y)
	# keine Ernteknoten im Weg: Umgebung leerraeumen (nur in diesem Test)
	for id in w.gathering.kinds.size():
		if Vector2(w.gathering.positions[id].x - L.x, w.gathering.positions[id].z - L.y).length() < 8.0:
			w.gathering.regrow_at[id] = 1e9
	# --- drei Angebote: Pony bei 0 Grad, Drache bei 120, Beute bei 240 ---
	var pony: Dictionary = w.ponies.list[0]
	pony["pos"] = ground(at(L, 0.0, 2.2))
	pony["tame"] = true
	pony["trust"] = 0.7
	pony["feeds"] = 0
	pony["rideable"] = false
	w.ponies._sync()
	var gpos := ground(at(L, 120.0, 2.0))
	w.pois.glider_drops.append(gpos)
	w.glider._spawn_drop(gpos)
	w.loot.drop(&"", ground(at(L, 240.0, 1.6)), "", 0.0)
	w.loot.advance(0.0)
	w.inventory.items = {&"fiber": 5}
	await frames(2)
	var rows := []
	# Pony ansehen
	look(0.0)
	it.resolve()
	var h_pony := it.hint
	var s0 := state()
	it.press(false)
	var s1 := state()
	rows.append("Pony: %s -> %s" % [str(s0), str(s1)])
	check("T171 Pony ansehen: Hinweis 'Pony', E fuettert, Drache und Beute unberuehrt", h_pony.begins_with("E — Pony") and s1["feeds"] == 1 and s1["fiber"] == 4 and s1["drops_g"] == s0["drops_g"] and s1["drachen"] == 0 and s1["loot"] == s0["loot"], "%s | %s" % [h_pony, str(s1)])
	# Drache ansehen: Hinweis nennt E (Losfliegen, T207 - was E dort tut, prueft glider_control_check) und Shift+E (aufnehmen)
	look(120.0)
	it.resolve()
	var h_gl := it.hint
	var s3 := state()
	check("T173/T207 Drache ansehen: Hinweis nennt E 'Losfliegen' und Shift+E 'Drachen aufnehmen'", h_gl == "E — Losfliegen     Shift+E — Drachen aufnehmen", h_gl)
	it.press(true)
	var s4 := state()
	rows.append("Drache: %s -> %s" % [str(s3), str(s4)])
	check("T171/T173 Drache ansehen, Shift+E: nur der Drache wird aufgenommen (Pony und Beute unberuehrt)", s4["drops_g"] == s3["drops_g"] - 1 and s4["drachen"] == 1 and s4["feeds"] == s3["feeds"] and s4["loot"] == s3["loot"], str(s4))
	# Beute ansehen
	look(240.0)
	it.resolve()
	var h_loot := it.hint
	var s5 := state()
	key_e(false)   # echte Taste ueber die Eingabe (alle Knoten sehen sie)
	await frames(2)
	var s6 := state()
	rows.append("Beute: %s -> %s" % [str(s5), str(s6)])
	check("T171 Beute ansehen, echte E-Taste: nur die Beute wandert ins Gepaeck (kein Doppel-Effekt)", h_loot.begins_with("E — Beute nehmen") and s6["zahn"] == 1 and s6["loot"] == s5["loot"] - 1 and s6["feeds"] == s5["feeds"] and s6["fiber"] == s5["fiber"] and s6["drachen"] == s5["drachen"], "%s | %s" % [h_loot, str(s6)])
	print("METRIC drei angebote: %s" % "; ".join(rows))
	# --- 30 Grad wechselt den Hinweis (Pixelprobe) ---
	w.loot.drop(&"", ground(at(L, 30.0, 1.8)), "", 0.0)
	w.loot.advance(0.0)
	w._hud_layer.visible = true
	look(0.0)
	await frames(4)
	var img_a: Image = root.get_viewport().get_texture().get_image()
	var hint_a := it.hint
	look(30.0)
	await frames(4)
	var img_b: Image = root.get_viewport().get_texture().get_image()
	var hint_b := it.hint
	var lab: Label = it._label
	var r := Rect2i(lab.get_global_rect()).grow(4)
	var diff := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, img_a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, img_a.get_width())):
			var p := img_a.get_pixel(x, y)
			var q := img_b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.3:
				diff += 1
	print("METRIC 30 Grad: '%s' -> '%s', %d Pixel im Hinweisfeld anders" % [hint_a, hint_b, diff])
	check("T171 Blick 30 Grad gedreht: der Hinweis wechselt (Pixelprobe auf den Hinweistext)", hint_a != hint_b and hint_b.begins_with("E — Beute") and diff > 100, "%d Pixel" % diff)
	# --- 4 gegen 6 Grad ---
	for d in w.loot.drops.duplicate():
		w.loot.remove(d["id"])
	var d4 = w.loot.drop(&"wolf", ground(at(L, 184.0, 1.9)), "", 0.0)
	var d6 = w.loot.drop(&"guard", ground(at(L, 186.0, 1.6)), "", 0.0)   # das 6-Grad-Angebot ist naeher
	w.loot.advance(0.0)
	look(180.0)
	var cs := it.candidates()
	var degs := []
	for c in cs:
		degs.append("%s %.1f Grad %.2f m" % [c["text"], c["deg"], c["dist"]])
	it.resolve()
	print("METRIC 4 gegen 6 Grad: %s -> Gewinner %s" % [str(degs), it.winner.get("text", "-")])
	check("T171 zwei Angebote fast gleichauf (4 gegen 6 Grad): das naehere am Fadenkreuz gewinnt (auch wenn das andere naeher am Spieler liegt)", it.winner.get("text", "") == "Beute nehmen: Wolfsfell", str(degs))
	# --- leerer Blick ---
	for d in w.loot.drops.duplicate():
		w.loot.remove(d["id"])
	look(300.0)
	w.inventory.items[Glider.ITEM] = 0   # ohne Drachen im Gepaeck (sonst ist "Losfliegen" ein Angebot ohne Ort, siehe unten)
	notes.clear()
	var s7 := state()
	key_e(false)
	await frames(2)
	key_e(true)
	await frames(2)
	var s8 := state()
	check("T171 leerer Blick, E und Shift+E: 0 Effekte, keine Meldung", s7 == s8 and notes.is_empty() and it.hint == "", "%s / %s" % [str(notes), it.hint])
	# T207: mit dem Drachen im Gepaeck gibt es kein Angebot mehr (kein Dauerhinweis "Losfliegen"); gestartet wird am ausgelegten Drachen
	w.inventory.items[Glider.ITEM] = 1
	it.resolve()
	var h_fly := it.hint
	w.inventory.items[Glider.ITEM] = 0
	check("T171/T207 Drachen im Gepaeck, leerer Blick: kein Hinweis (kein Dauerhinweis 'Losfliegen')", h_fly == "", h_fly)
	# --- Fundstueck: kein doppelter Verbrauch ---
	var site: Dictionary = {}
	for s in w.ruins.all_sites():
		if s.get("fund", &"") != &"" and not w.pois.is_looted(s["id"]):
			site = s
			break
	var rel: Vector3 = site["relic"]
	pony["pos"] = Vector3(rel.x + 1.6, w.terrain.height_at(rel.x + 1.6, rel.z), rel.z)
	w.ponies._sync()
	w.player.place_at(rel.x - 1.2, rel.z)
	w.player.position.y = rel.y
	look(0.0)   # Blick auf den Sockel (+x), das Pony steht dahinter
	var s9 := state()
	it.resolve()
	var h_rel := it.hint
	key_e(false)
	await frames(2)
	var s10 := state()
	print("METRIC fundstueck: '%s', %s -> %s" % [h_rel, str(s9), str(s10)])
	check("T171 E auf ein Fundstueck: genommen, Pony-Futter und Flachs unveraendert", h_rel == "E — Fundstueck nehmen" and s10["funde"] == s9["funde"] + 1 and s10["feeds"] == s9["feeds"] and s10["fiber"] == s9["fiber"], str(s10))
	# --- Boot am Ufer und Beute ---
	var shore := Vector2.INF
	var water := Vector2.INF
	var sp: Vector2 = w.terrain.find_spawn()
	for rad in range(20, 500, 8):
		for k in 36:
			var c := at(sp, k * 10.0, float(rad))
			if w.terrain.above_water_at(c.x, c.y) > 0.3 and w.terrain.above_water_at(c.x, c.y) < 2.0:
				for kk in 12:
					var q := at(c, kk * 30.0, 2.2)
					if w.boats.depth_at(q.x, q.y) > 0.6:
						shore = c
						water = q
						break
			if shore != Vector2.INF:
				break
		if shore != Vector2.INF:
			break
	var wa := rad_to_deg((water - shore).angle())
	w.player.place_at(shore.x, shore.y)
	w.boats.add(9001, Vector3(water.x, w.terrain.water_surface_at(water.x, water.y), water.y), 0.0)
	w.loot.drop(&"", ground(at(shore, wa + 150.0, 1.4)), "", 0.0)
	w.loot.advance(0.0)
	look(wa + 150.0)
	it.resolve()
	var h_bl := it.hint
	var sb0 := state()
	it.press(false)
	var sb1 := state()
	look(wa)
	it.resolve()
	var h_boat := it.hint
	it.press(false)
	var sb2 := state()
	it.resolve()
	var h_in := it.hint
	look(wa + 150.0)
	it.press(false)   # im Boot: E steigt aus, egal wohin man schaut
	var sb3 := state()
	print("METRIC boot: Beute '%s' %s -> %s; Boot '%s' -> riding %d; im Boot '%s' -> riding %d" % [h_bl, str(sb0["zahn"]), str(sb1["zahn"]), h_boat, sb2["boat"], h_in, sb3["boat"]])
	check("T171 Boot und Beute am Ufer: Blick auf die Beute nimmt sie (Boot bleibt), Blick aufs Boot steigt ein (Shift+E daneben im selben Hinweis)", sb1["zahn"] == sb0["zahn"] + 1 and sb1["boat"] < 0 and h_boat == "E — Boot einsteigen     Shift+E — Boot aufnehmen" and sb2["boat"] == 9001, "%s | %s" % [h_bl, h_boat])
	check("T171 im Boot steuert E weiter aus (Gegenprobe: Blick egal)", h_in.begins_with("E — Aussteigen") and sb3["boat"] < 0, h_in)
	w.boats.remove(9001)
	# --- T173: Shift+E aus 2,5 m, Tab-Gepaeck, Auslegen ---
	w.player.place_at(L.x, L.y)
	w.inventory.items[Glider.ITEM] = 0
	var g2 := ground(at(L, 90.0, 2.5))
	w.pois.glider_drops.append(g2)
	w.glider._spawn_drop(g2)
	look(90.0)
	var t0 := state()
	it.press(true)   # T207: E startet hier den Flug (oder meldet "Hang zu flach in Flugrichtung") - das prueft glider_control_check
	var t2 := state()
	check("T173 Shift+E aus 2,5 m: der Drache liegt im Gepaeck", t2["drachen"] == 1 and t2["drops_g"] == t0["drops_g"] - 1, "%s -> %s" % [str(t0["drachen"]), str(t2["drachen"])])
	w.ui.open_panel()
	await frames(4)
	var btn: Button = w.ui._panel.find_child("LuggageBtn_glider", true, false) as Button
	var glab = w.ui._panel.find_child("Luggage_glider", true, false)
	var img_p: Image = root.get_viewport().get_texture().get_image()
	var txt_px := 0
	if btn != null:
		var br := Rect2i(btn.get_global_rect())
		for y in range(br.position.y, br.end.y):
			for x in range(br.position.x, br.end.x):
				if img_p.get_pixel(x, y).get_luminance() > 0.7:
					txt_px += 1
	check("T173 Tab -> Gepaeck zeigt 'Flugdrache' und 'Auslegen' (Pixelprobe auf den Knopftext)", glab != null and btn != null and btn.text == "Auslegen" and txt_px > 40, "%d helle Pixel" % txt_px)
	notes.clear()
	if btn != null:
		btn.pressed.emit()
	await frames(2)
	var laid: Vector3 = w.pois.glider_drops[-1] if not w.pois.glider_drops.is_empty() else Vector3.INF
	var ahead := Vector2(laid.x - L.x, laid.z - L.y).length()
	var fwd = Vector2(-sin(w.player.yaw), -cos(w.player.yaw))
	var along := Vector2(laid.x - L.x, laid.z - L.y).dot(fwd)
	print("METRIC auslegen: %.2f m vor dem Spieler (in Blickrichtung %.2f m), Gepaeck %d, Meldung %s" % [ahead, along, w.inventory.count(Glider.ITEM), str(notes)])
	check("T173 Auslegen: 1,5 m +-0,3 vor dem Spieler, Gepaeck leer, Meldung", absf(along - 1.5) <= 0.3 and w.inventory.count(Glider.ITEM) == 0 and not notes.is_empty() and not w.ui.panel_open, "%.2f m" % along)
	# Gegenproben: Wasser, Hang
	w.inventory.items[Glider.ITEM] = 1
	w.player.place_at(shore.x, shore.y)
	look(wa)
	notes.clear()
	var okw = w.glider.place_carried()
	var steep := Vector2.INF
	for rad in range(20, 600, 6):
		for k in 24:
			var c2 := at(sp, k * 15.0, float(rad))
			for kk in 8:
				var q2 := at(c2, kk * 45.0, 1.5)
				var gx = w.terrain.height_at(q2.x + 0.5, q2.y) - w.terrain.height_at(q2.x - 0.5, q2.y)
				var gz = w.terrain.height_at(q2.x, q2.y + 0.5) - w.terrain.height_at(q2.x, q2.y - 0.5)
				if Vector2(gx, gz).length() > 0.6 and w.terrain.above_water_at(q2.x, q2.y) > 1.0:
					steep = c2
					w.player.place_at(c2.x, c2.y)
					look(kk * 45.0)
					break
			if steep != Vector2.INF:
				break
		if steep != Vector2.INF:
			break
	var oks = w.glider.place_carried()
	print("METRIC auslegen: Wasser abgelehnt %s, Hang > 31 Grad ausgelegt %s, Meldungen %s, Gepaeck %d" % [str(not okw), str(oks), str(notes), w.inventory.count(Glider.ITEM)])
	# T217: am Hang ist Auslegen erlaubt (dort startet man), nur im Wasser nicht
	check("T173/T217 Auslegen im Wasser abgelehnt ('Hier nicht auslegbar'), am Hang > 31 Grad ausgelegt (Gepaeck danach leer)", not okw and oks and notes.count("Hier nicht auslegbar") == 1 and w.inventory.count(Glider.ITEM) == 0, str(notes))
	if oks:
		w.glider.pick_index(w.glider._drops.size() - 1)   # Ausgangslage wie vorher fuer die folgenden Proben (Drache im Gepaeck, Liste wie zuvor)
	# Speichern/Laden: getragen (1) und ausgelegt (Liste)
	var n_drops = w.pois.glider_drops.size()
	var save = Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	var back := Savegame.parse(Savegame.to_text(save))
	w.inventory.items[Glider.ITEM] = 0
	w.pois.glider_drops.clear()
	var err = Savegame.apply(back["data"], w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	check("T173 Speichern/Laden: getragener Drache und ausgelegte Drachen im richtigen Zustand", err == "" and w.inventory.count(Glider.ITEM) == 1 and w.pois.glider_drops.size() == n_drops, "%d / %d" % [w.inventory.count(Glider.ITEM), w.pois.glider_drops.size()])
	# --- Render 123: Hinweis am Fadenkreuz (Pony) ---
	w.ui.close_panel()
	w.player.place_at(L.x, L.y)
	pony["pos"] = ground(at(L, 0.0, 2.4))
	w.ponies._sync()
	look(0.0)
	w.player.pitch = -0.2
	w.player.camera.rotation.x = w.player.pitch
	await frames(6)
	root.get_viewport().get_texture().get_image().save_png(ProjectSettings.globalize_path("res://renders/123_e_hinweis.png"))
	print("INFO Render renders/123_e_hinweis.png (Hinweis '%s')" % it.hint)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
