extends SceneTree

## T38: Tuerblatt in der echten Spielszene (Xvfb/Vulkan): Verdrahtung (E-Taste, Spieler, Kollision) und Bilder
## geschlossen / halb offen / offen. Aufruf ueber tools/door_check.sh. Schreibt Bilder nach renders/.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key(code: int) -> void:
	for pressed in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = code as Key
		ev.physical_keycode = code as Key
		ev.pressed = pressed
		root.push_input(ev)

func diff_in(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if a.get_pixel(x, y) != b.get_pixel(x, y):
				n += 1
	return n

func shot() -> Image:
	await frames(4)
	return root.get_viewport().get_texture().get_image()

func _initialize() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.set_process(false)
	var b: Builder = w.builder
	var player: PlayerController = w.player
	for m in [&"wood", &"stone", &"fiber"]:
		w.inventory.add(m, 50)
	# flache Stelle in der Naehe des Spielers suchen
	var f: HeightField = w.terrain
	var base := Vector2(player.position.x, player.position.z)
	var best := Vector2.ZERO
	var best_span := 1e9
	for oz in range(-160, 161, 8):
		for ox in range(-160, 161, 8):
			var px := snappedf(base.x + ox, 2.0)
			var pz := snappedf(base.y + oz, 2.0)
			var lo := 1e9
			var hi := -1e9
			for qz in range(-8, 9, 2):
				for qx in range(-4, 5, 2):
					var hh := f.height_at(px + qx, pz + qz)
					lo = minf(lo, hh)
					hi = maxf(hi, hh)
			if hi - lo < best_span and lo > f.water_level + 3.0 and Vector2(w.ruins.sites[0]["pos"].x - px, w.ruins.sites[0]["pos"].z - pz).length() > 20.0:
				best_span = hi - lo
				best = Vector2(px, pz)
	var h := f.height_at(best.x, best.y)
	var wu := b.place(&"wall", Vector3(best.x, h, best.y), 0)
	var aim: Vector3 = b.piece_by_uid(wu)["pos"] + Vector3(0, 1.0, 0)
	b.place(&"door", aim, 0)
	var uid := b.place(&"doorleaf", aim, 0)
	check("T38 Tuerblatt in der Szene gesetzt", uid > 0 and b.piece_by_uid(uid)["id"] == &"doorleaf", "uid %d, Flaeche %.2f m Spanne" % [uid, best_span])
	var P: Vector3 = b.piece_by_uid(uid)["pos"]
	# Slot 5 der Hotbar
	var slot_ok := false
	for l in w.ui._slot_buttons[4].find_children("*", "Label", true, false):
		if (l as Label).text == "Tuerblatt":
			slot_ok = true
	check("T38 Hotbar Platz 5 zeigt Tuerblatt", slot_ok, "")
	# Bilder: Kamera = Spielerkamera, 6 m vor der Tuer
	w._hud_layer.visible = false
	player.place_at(P.x, P.z + 6.0)
	player.yaw = 0.0
	player.pitch = -0.08
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	b.auto_animate = false
	b.advance_doors(1.0)
	var closed_img: Image = await shot()
	closed_img.save_png("res://renders/24_door_closed.png")
	# Spieler laeuft gegen die geschlossene Tuer (echte Schritte, Szenenverdrahtung)
	player.place_at(P.x, P.z + 2.5)
	for k in 90:
		player.step(1.0 / 60.0, Vector2(0, 1), false, false)
	var stop_z := player.position.z
	check("T38 geschlossene Tuer blockiert den Spieler (Szene)", stop_z >= P.z + 0.05 + 0.3 - 0.03, "Spieler bleibt bei z %.2f (Tuerebene %.2f)" % [stop_z, P.z])
	# E: oeffnet (Spieler steht an der Tuer)
	key(KEY_E)
	check("T38 E oeffnet in der Szene (player, builder verdrahtet)", b.piece_by_uid(uid)["open"] == true, "open %s" % b.piece_by_uid(uid)["open"])
	player.place_at(P.x, P.z + 6.0)
	b.advance_doors(0.1)
	var mid_img: Image = await shot()
	mid_img.save_png("res://renders/24_door_mid.png")
	b.advance_doors(1.0)
	var open_img: Image = await shot()
	open_img.save_png("res://renders/24_door_open.png")
	var door_rect := Rect2i(380, 120, 520, 480)
	var d_co := diff_in(closed_img, open_img, door_rect)
	var d_cm := diff_in(closed_img, mid_img, door_rect)
	var d_mo := diff_in(mid_img, open_img, door_rect)
	check("T38 Blatt im Bild: offen gegen geschlossen", d_co >= 4000, "%d abweichende Pixel im Tuerbereich %s" % [d_co, str(door_rect)])
	check("T38 Zwischenstellung unterscheidet sich von beiden Endlagen", d_cm >= 800 and d_mo >= 800, "geschlossen/halb %d, halb/offen %d Pixel" % [d_cm, d_mo])
	# offen: Spieler laeuft durch die Mitte
	player.place_at(P.x, P.z + 2.5)
	for k in 90:
		player.step(1.0 / 60.0, Vector2(0, 1), false, false)
	check("T38 offene Tuer: Durchgang frei (Szene)", player.position.z < P.z - 1.0 and absf(player.position.x - P.x) < 0.5, "Spieler bei z %.2f (hinter der Tuerebene %.2f)" % [player.position.z, P.z])
	# schliessen (Spieler zurueck, ausserhalb des Durchgangs)
	player.place_at(P.x, P.z + 1.5)
	key(KEY_E)
	b.advance_doors(1.0)
	check("T38 E schliesst wieder", b.piece_by_uid(uid)["open"] == false and b.door_angle(uid) == 0.0, "open %s, Winkel %.2f" % [b.piece_by_uid(uid)["open"], b.door_angle(uid)])
	# Echtzeit-Animation (auto_animate): Zustand wird ohne manuelles Vorspulen erreicht
	b.auto_animate = true
	key(KEY_E)
	await frames(3)
	check("T38 Animation laeuft von selbst (Echtzeit)", b.door_angle(uid) < 0.0 and b.door_angle(uid) >= -PI * 0.5, "Winkel %.2f nach 3 Bildern" % b.door_angle(uid))
	quit(1 if fails > 0 else 0)
