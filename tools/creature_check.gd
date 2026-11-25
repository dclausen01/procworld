extends SceneTree

## T60: Kreatur in der echten Szene (Xvfb/Vulkan): im Bild, Herzen im HUD, Fackel haelt sie fern, drei Axt-Treffer ueber die echte
## Verdrahtung (HandTool.struck -> Creatures), Ohnmacht im echten World-Handler (Startpunkt, Inventar unveraendert, Herzen voll).
## Zeit der Kreaturen wird von Hand mit festem Schritt gefuehrt (Bildzeit unter llvmpipe ist zu gross). Aufruf ueber tools/creature_check.sh.
## Schreibt renders/44_creature.png (Nacht, Kreatur im Bild) und 44_creature_torch.png (mit Fackel, Abstand).
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

var win := Rect2i(0, 0, 1280, 720)

func diff_count(a: Image, b: Image) -> int:
	var n := 0
	for y in range(win.position.y, win.end.y):
		for x in range(win.position.x, win.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.05:
				n += 1
	return n

func _initialize() -> void:
	Creatures.test_variant = 1   # T154: Grundwerte des Typs (Variante B); die Varianten prueft variant_check
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 22.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.flowers.visible = false
	w.wildlife.set_process(false)
	var cs: Creatures = w.creatures
	cs.set_process(false)
	cs.night = 1.0
	var hand: HandTool = w.hand
	hand.set_process(false)
	var vit: Vitals = w.vitals
	var player: PlayerController = w.player
	var f: HeightField = w.terrain
	check("T60 Kreaturen in der Welt", cs.list.size() >= 3, "%d Kreaturen (Ruinen %d)" % [cs.list.size(), w.ruins.sites.size()])
	var cr: Dictionary = cs.list[0]
	var home: Vector3 = cr["home"]
	# Kreatur ausserhalb der Mauern, Spieler 7 m davon, Blick auf sie
	cr["pos"] = Vector3(home.x + 9.0, f.height_at(home.x + 9.0, home.z), home.z)
	cr["state"] = &"rest"
	cr["t"] = 99.0
	var px := home.x + 16.0
	player.place_at(px, home.z)
	var cam: Camera3D = player.camera
	cam.look_at(cr["pos"] + Vector3(0, 1.2, 0))
	cs._sync()
	w.inventory.items = {&"wood": 11, &"stone": 6, &"fiber": 4}
	var inv_before: Dictionary = w.inventory.items.duplicate()
	await frames(4)
	var with_c: Image = await shot()
	with_c.save_png("res://renders/44_creature.png")
	cs.visible = false
	var without_c: Image = await shot()
	cs.visible = true
	var s := cam.unproject_position(cr["pos"] + Vector3(0, 1.0, 0))
	win = Rect2i(int(s.x) - 90, int(s.y) - 110, 180, 200).intersection(Rect2i(0, 0, 1280, 720))
	var d := diff_count(with_c, without_c)
	check("T60 Kreatur im Bild (Differenz mit/ohne im Fenster)", d > 400, "%d Pixel im Fenster %s" % [d, str(win)])
	# Herzen im HUD
	win = Rect2i(560, 4, 160, 44)
	var hearts3: Image = await shot()
	vit.hearts = 2
	vit.changed.emit()
	var hearts2: Image = await shot()
	vit.restore()
	check("T60 Herzen im HUD (3 gegen 2)", diff_count(hearts3, hearts2) > 80, "%d Pixel im Fenster %s" % [diff_count(hearts3, hearts2), str(win)])
	# Fackel in der Hand: Kreatur haelt Abstand (feste Zeitschritte), Herzen bleiben
	hand.craft_state(&"torch")
	hand.owned[&"torch"] = true
	hand.select(&"torch")
	hand.set_daylight(w.time_of_day.daylight(22.0))
	cr["state"] = &"rest"
	cr["t"] = 0.1
	var dmin := 1e9
	var ppos := player.global_position
	for k in 300:
		cs.advance(0.1, ppos, Creatures.light_sources(hand, ppos, w.builder))
		vit.advance(0.1)
		dmin = minf(dmin, Vector2(ppos.x - cr["pos"].x, ppos.z - cr["pos"].z).length())
	check("T60 Fackel in der Hand: Kreatur haelt Abstand", dmin >= Creatures.LIGHT_R - 0.5 and vit.hearts == 3, "kleinster Abstand %.2f m (Lichtradius %.1f m), Herzen %d" % [dmin, Creatures.LIGHT_R, vit.hearts])
	cam.look_at(cr["pos"] + Vector3(0, 1.2, 0))
	(await shot()).save_png("res://renders/44_creature_torch.png")
	# Drei Axt-Treffer ueber die echte Verdrahtung (HandTool.struck -> Creatures.player_strike)
	hand.owned[&"axe"] = true
	hand.select(&"axe")
	cr["state"] = &"rest"
	cr["hp"] = Creatures.HP
	var hits := 0
	for k in 3:
		cr["pos"] = Vector3(px - 2.0, f.height_at(px - 2.0, home.z), home.z)
		cr["state"] = &"rest"
		cam.look_at(cr["pos"] + Vector3(0, 0.9, 0))
		hand.swing(true)
		for j in 30:
			hand.advance(0.02)
		hits += 1
		if k < 2:
			check("T60 Axt-Treffer %d: Kreatur lebt mit %d Treffern uebrig" % [k + 1, Creatures.HP - 2 * (k + 1)], cr["state"] != &"dead" and cr["hp"] == Creatures.HP - 2 * (k + 1), "hp %d, %s" % [cr["hp"], cr["state"]])
	check("T60 dritter Axt-Treffer erledigt die Kreatur", cr["state"] == &"dead", "hp %d, %s" % [cr["hp"], cr["state"]])
	# T61: Trefferrueckmeldung im Bild: Kreatur 2 m vor dem Spieler, Hieb ueber die echte Verdrahtung, Bild im Treffermoment
	cs._revive(cr)
	cr["pos"] = Vector3(px - 2.0, f.height_at(px - 2.0, home.z), home.z)
	cr["state"] = &"rest"
	cr["t"] = 99.0
	player.place_at(px, home.z)
	cam.look_at(cr["pos"] + Vector3(0, 1.0, 0))
	hand.select(&"axe")
	cs._ppos = player.global_position
	cs._update_bars(cs._ppos)
	cs._sync()
	await frames(2)
	var calm_img: Image = await shot()
	var pos0: Vector3 = cr["pos"]
	var flashes := []
	cs.hit_landed.connect(func(i, killed, _p): flashes.append(i))
	hand.swing(true)
	for j in 11:
		hand.advance(0.02)   # bis zur Mitte des Hiebs (0,2 s)
	var kb_m := Vector2(cr["pos"].x - pos0.x, cr["pos"].z - pos0.z).length()
	cam.look_at(pos0 + Vector3(0, 1.0, 0))
	var hit_img: Image = await shot()
	hit_img.save_png("res://renders/46_hit_feedback.png")
	var s2 := cam.unproject_position(pos0 + Vector3(0, 1.0, 0))
	win = Rect2i(int(s2.x) - 150, int(s2.y) - 190, 300, 330).intersection(Rect2i(0, 0, 1280, 720))
	var dflash := diff_count(calm_img, hit_img)
	check("T61 Treffer: Kreatur blitzt (Aufhellung %.2f), Rueckstoss, Signal" % cs.flash_level(0), cs.flash_level(0) > 0.9 and kb_m > 0.5 and flashes == [0] and cr["hp"] == Creatures.HP - 2, "Rueckstoss %.2f m, hp %d" % [kb_m, cr["hp"]])
	check("T61 Treffer im Bild (Differenz Ruhe/Treffer im Fenster)", dflash > 400, "%d Pixel" % dflash)
	for j in 10:
		hand.advance(0.02)
		cs.advance(0.02, player.global_position, [])
	cs.advance(0.2, Vector3(INF, 0, INF), [])
	check("T61 Aufhellung nach 0,15 s weg", cs.flash_level(0) == 0.0, "%.2f" % cs.flash_level(0))
	# T61: Linksklick erntet einen echten Erntepunkt sofort (echte Verdrahtung HandTool -> World._on_strike -> Gathering)
	var g: Gathering = w.gathering
	var tid := -1
	var best := 1e9
	for id in g.kinds.size():
		if g.kinds[id] == &"wood" and g.is_ready(id):
			var dd := Vector2(g.positions[id].x - px, g.positions[id].z - home.z).length()
			if dd < best:
				best = dd
				tid = id
	var tp: Vector3 = g.positions[tid]
	player.place_at(tp.x + 2.4, tp.z)
	cam.look_at(tp + Vector3(0, 0.9, 0))
	cs.visible = false
	var wood0: int = w.inventory.count(&"wood")
	hand.select(&"axe")
	hand.force_captured = true
	var lmb := InputEventMouseButton.new()
	lmb.button_index = MOUSE_BUTTON_LEFT
	lmb.pressed = true
	hand._unhandled_input(lmb)
	var t_click := 0.0
	while not g.is_ready(tid) == false and t_click < 1.0:
		hand.advance(0.02)
		t_click += 0.02
	check("T61 Linksklick mit Axt erntet Baum sofort (echte Welt)", not g.is_ready(tid) and w.inventory.count(&"wood") == wood0 + 3 and t_click < 0.5, "Holz %d -> %d nach %.2f s (E bruchte 0,4 s)" % [wood0, w.inventory.count(&"wood"), t_click])
	hand.force_captured = false
	cs.visible = true
	w.inventory.items = inv_before.duplicate()
	hand.select(&"")
	cr["pos"] = Vector3(px - 2.0, f.height_at(px - 2.0, home.z), home.z)
	var cr2: Dictionary = cs.list[1] if cs.list.size() > 1 else cr
	# Ohnmacht im echten World-Handler: Fackel weg, Kreatur 2 m vor dem Spieler
	cs._revive(cr)
	cr["pos"] = Vector3(px - 2.0, f.height_at(px - 2.0, home.z), home.z)
	cr["state"] = &"rest"
	cr["cd"] = 0.0
	hand.select(&"")
	player.place_at(px, home.z)
	ppos = player.global_position
	var spawn := f.find_spawn()
	var t := 0.0
	var fainted_at := -1.0
	for k in 200:
		cs.advance(0.1, player.global_position, [])
		vit.advance(0.1)
		t += 0.1
		if fainted_at < 0.0 and Vector2(player.global_position.x - px, player.global_position.z - home.z).length() > 20.0:
			fainted_at = t
			break
	var pp2 := player.global_position
	check("T60 Ohnmacht: Spieler am Startpunkt", fainted_at > 0.0 and Vector2(pp2.x - spawn.x, pp2.z - spawn.y).length() < 1.0, "nach %.1f s, Position (%.1f, %.1f), Start (%.1f, %.1f)" % [fainted_at, pp2.x, pp2.z, spawn.x, spawn.y])
	check("T60 Ohnmacht: Inventar unveraendert, Herzen voll", w.inventory.items == inv_before and vit.hearts == Vitals.MAX_HEARTS, "Inventar %s gegen %s, Herzen %d" % [str(w.inventory.items), str(inv_before), vit.hearts])
	quit(1 if fails > 0 else 0)
