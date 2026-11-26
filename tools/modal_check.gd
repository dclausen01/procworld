extends SceneTree

## T155: Modal-Zustand. Echte Tastenereignisse laufen ueber die Viewport-Pipeline (push_input: _input, GUI-Fokus, _unhandled_input).
## Pony-Auswahl, Chat, Debug-Menue: Ziffern landen beim Dialog, nicht in der Hotbar; nach dem Schliessen wirkt die Hotbar wieder. Render 107.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: int, unicode: int = 0) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.unicode = unicode
	ev.pressed = true
	root.push_input(ev)
	var up := InputEventKey.new()
	up.keycode = code
	up.physical_keycode = code
	up.pressed = false
	root.push_input(up)

func slot() -> String:
	return "%s/%s" % [str(w.builder.selected), str(w.builder.active)]

func _initialize() -> void:
	ToolGuard.watch(self, 240.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "archipel_gross"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.ponies.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	var p: PlayerController = w.player
	var pi: PonyInteract = w.pony_interact
	var po: Ponies = w.ponies
	check("T155 Ausgangslage: kein Modal offen", not Modals.any_open(), "")

	# --- Gegenprobe zuerst: ohne Modal wechselt 2 die Hotbar ---
	var slot0 := slot()
	key(KEY_2)
	var slot_after_plain := slot()
	check("T155 Gegenprobe (kein Dialog): 2 waehlt den Hotbar-Platz (Baumodus an)", slot_after_plain != slot0 and w.builder.active, "%s -> %s" % [slot0, slot_after_plain])
	w.builder.active = false
	w.builder.select(&"floor")
	var base := slot()

	# --- Pony-Auswahl ---
	var pony: Dictionary = po.list[0]
	pony["trust"] = 0.9
	pony["feeds"] = 5
	pony["tame"] = true       # T169: Fuettern setzt zahm voraus
	pony["rideable"] = true   # T169: fuenf Gaben haben das Reiten freigeschaltet
	var spot: Vector3 = pony["pos"]
	p.place_at(spot.x + 1.0, spot.z)
	var mounts := []
	pi.mount_requested.connect(func(i): mounts.append(i))
	var feeds := []
	pi.notice.connect(func(m): feeds.append(m))
	w.inventory.items[&"fiber"] = 3
	pi.menu_open = true
	pi.menu_pony = 0
	pi.menu_items = ["Fuettern (1 Flachs)", "Aufsteigen"]
	check("T155 Pony-Auswahl meldet sich als Modal an", Modals.is_open(&"pony_menu") and Modals.any_open(), "")
	# 3..9: nichts
	for k in range(KEY_3, KEY_9 + 1):
		key(k)
	check("T155 Auswahl offen: 3 bis 9 tun nichts (Hotbar-Platz unveraendert, Menue bleibt)", slot() == base and pi.menu_open and mounts.is_empty(), "%s vor %s nach" % [base, slot()])
	# 1: fuettert und ... Menue schliesst (close_menu vor feed); Hotbar unveraendert
	key(KEY_1)
	check("T155 Auswahl offen: 1 fuettert, Hotbar unveraendert", slot() == base and w.inventory.count(&"fiber") == 2 and not pi.menu_open, "Flachs %d, %s" % [w.inventory.count(&"fiber"), slot()])
	# 2: aufsteigen
	pi.menu_open = true
	pi.menu_pony = 0
	key(KEY_2)
	var riding: int = p.riding_pony
	check("T155 Auswahl offen: 2 steigt auf (Pony traegt den Spieler), Hotbar-Platz bleibt", mounts == [0] and riding == 0 and slot() == base, "Aufsteigen %s, riding_pony %d, Hotbar %s -> %s" % [str(mounts), riding, base, slot()])
	check("T155 Auswahl nach 2 geschlossen, kein Modal mehr", not pi.menu_open and not Modals.any_open(), "")
	w._end_ride()
	# Esc schliesst nur die Auswahl
	pi.menu_open = true
	pi.menu_pony = 0
	key(KEY_ESCAPE)
	check("T155 Esc schliesst die Pony-Auswahl (nur diese)", not pi.menu_open and not Modals.any_open(), "")
	# nach dem Schliessen: 2 schaltet wieder die Hotbar (Gegenprobe)
	key(KEY_2)
	check("T155 Gegenprobe nach dem Schliessen: 2 waehlt wieder den Hotbar-Platz", slot() != base, "%s -> %s" % [base, slot()])
	w.builder.active = false
	w.builder.select(&"floor")
	base = slot()

	# --- Chat (im Einzelspiel gibt es keinen; wie in der Welt im Hub-Betrieb angelegt) ---
	var chat := ChatBox.new()
	chat.player = p
	w._hud_layer.add_child(chat)
	chat.open()
	await frames(2)
	check("T155 Chat offen meldet sich als Modal an", chat.is_typing and Modals.is_open(&"chat"), "")
	key(KEY_2, 50)
	await frames(1)
	var typed: String = chat._edit.text
	check("T155 Chat offen, '2' getippt: Text enthaelt '2', Hotbar unveraendert", typed.contains("2") and slot() == base, "Text '%s', Hotbar %s" % [typed, slot()])
	key(KEY_ESCAPE)
	await frames(1)
	check("T155 Esc schliesst den Chat, Modal weg", not chat.is_typing and not Modals.any_open(), "")
	key(KEY_2)
	check("T155 Gegenprobe nach dem Chat: 2 waehlt wieder den Hotbar-Platz", slot() != base, "")
	w.builder.active = false
	w.builder.select(&"floor")
	base = slot()

	# --- Debug-Menue ---
	w.debug_panel.set_open(true)
	check("T155 Debug-Menue meldet sich als Modal an", Modals.is_open(&"debug"), "")
	for k in range(KEY_1, KEY_9 + 1):
		key(k)
	check("T155 Debug-Menue offen: Ziffern aendern die Hotbar nicht", slot() == base, "%s -> %s" % [base, slot()])
	key(KEY_ESCAPE)
	check("T155 Esc schliesst das Debug-Menue (nicht das Spiel)", not w.debug_panel.is_open and not Modals.any_open() and is_instance_valid(w), "")
	key(KEY_2)
	check("T155 Gegenprobe nach dem Debug-Menue: 2 waehlt wieder den Hotbar-Platz", slot() != base, "")
	w.builder.active = false
	w.builder.select(&"floor")

	# --- Esc: oberstes Modal zuerst ---
	w.debug_panel.set_open(true)
	pi.menu_open = true
	pi.menu_pony = 0
	check("T155 zwei Modale: oberstes ist die Pony-Auswahl", Modals.top() == &"pony_menu", str(Modals.top()))
	key(KEY_ESCAPE)
	check("T155 Esc schliesst nur das oberste (Pony-Auswahl), Debug-Menue bleibt", not pi.menu_open and w.debug_panel.is_open, "")
	key(KEY_ESCAPE)
	check("T155 zweiter Esc schliesst das Debug-Menue", not w.debug_panel.is_open and not Modals.any_open(), "")

	# --- Render 107 ---
	w._hud_layer.visible = true
	p.place_at(spot.x + 1.5, spot.z)
	pi.menu_open = true
	pi.menu_pony = 0
	pi.menu_items = ["Fuettern (1 Flachs)", "Aufsteigen"]
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("res://renders/107_pony_auswahl_tasten.png")
	pi.menu_open = false
	quit(1 if fails > 0 else 0)
