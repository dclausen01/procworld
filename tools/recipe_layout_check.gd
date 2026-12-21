extends SceneTree

## T473: Fensterfuellende Overlays (Rezeptmenue, Pause, Karte) zeigen weder Minikarte noch Kompass noch "Hub: online", das Rezeptmenue
## hat einen deckenden Hintergrund. Gemessen im Bild bei 1280x720, 1920x1080 und 2560x1080, die Groesse wird im laufenden Spiel gewechselt.

var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func tap(k: Key) -> void:
	for down in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = k
		ev.physical_keycode = k
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(3)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var u := a.get_pixel(x, y)
			var v := b.get_pixel(x, y)
			if absf(u.r - v.r) + absf(u.g - v.g) + absf(u.b - v.b) > 0.06:
				n += 1
	return n

## Pixel, die verschwinden, wenn `c` ausgeblendet wird (0, wenn es schon unsichtbar ist oder ganz verdeckt).
func pixels_of(c: CanvasItem) -> int:
	if not c.is_visible_in_tree():
		return 0
	var a := await shot()
	var was := c.modulate
	c.modulate = Color(was.r, was.g, was.b, 0.0)   # nicht visible: die Oberflaeche setzt das teils jedes Bild neu
	var b := await shot()
	c.modulate = was
	return diff(a, b)

func hud_gone(label: String, compass_stays := false) -> void:
	var mm := await pixels_of(w.minimap)
	var cp := 0 if compass_stays else await pixels_of(w.compass)
	var nl := await pixels_of(w._net_label)
	check("%s: keine Minikarte, %skeine Hub-Zeile im Bild" % [label, "" if compass_stays else "kein Kompass, "], not w.minimap.visible and mm == 0 and cp == 0 and nl == 0, "Minikarte sichtbar=%s, Pixel %d/%d/%d" % [w.minimap.visible, mm, cp, nl])

func hud_back(label: String) -> void:
	await frames(6)
	var want: float = w.get_viewport().get_visible_rect().size.x - Minimap.SIZE - 24.0
	var mm := await pixels_of(w.minimap)
	var cp := await pixels_of(w.compass)
	check("%s: Minikarte wieder da, rechts am Rand" % label, w.minimap.visible and mm >= 3000 and cp > 0 and absf(w.minimap.position.x - want) < 1.0, "%d/%d Pixel, x %.0f (soll %.0f)" % [mm, cp, w.minimap.position.x, want])

func _initialize() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	await frames(30)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.creatures.set_process(false)
	w.pois.funde[&"verwitterte_karte"] = true   # Minikarte und Karte brauchen den Fund
	w.hub = HubLink.new()                        # die Hub-Anzeige ohne Hub: nie verbunden
	w._hub_welcome = {"players": [], "time": {"day": 1.0, "hour": 11.0}, "modules": [], "next_uid": 1}
	w.call("_setup_mp")
	w.hub = null                                 # sonst gilt die Pause als Koop-Pause
	w._net_label.text = "Hub: online (3 Spieler)"
	for size: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080), Vector2i(2560, 1080)]:
		DisplayServer.window_set_size(size)
		root.size = size
		await frames(12)
		var s := "%dx%d" % [size.x, size.y]
		print("INFO %s: Fenster %s, Bild %s, Zeichenflaeche %s" % [s, str(DisplayServer.window_get_size()), str(root.get_texture().get_size()), str(w.get_viewport().get_visible_rect().size)])
		await hud_back("%s ohne Menue" % s)

		await tap(KEY_TAB)
		await frames(8)
		check("%s: Rezeptmenue offen" % s, w.ui.panel_open)
		(await shot()).save_png("res://renders/t473_menue_%d.png" % size.x)
		await hud_gone("%s Rezeptmenue" % s)
		var over := [await pixels_of(w.ui._hint), await pixels_of(w.ui._hand_label), await pixels_of(w.ui._hearts) if w.ui._hearts != null else 0]
		check("%s Rezeptmenue: weder Tastenzeile noch Handzeile noch Herzen ueber dem Menue" % s, over.all(func(n): return n == 0), "%s Pixel" % str(over))
		var yaw: float = w.player.yaw
		var a := await shot()
		w.player.yaw = yaw + PI * 0.5
		w.player.rotation.y = w.player.yaw
		await frames(8)
		var b := await shot()
		w.player.yaw = yaw
		w.player.rotation.y = yaw
		var through := diff(a, b)
		check("%s Rezeptmenue: nichts scheint durch (Blick um 90 Grad gedreht, gleiches Bild)" % s, through == 0, "%d Pixel anders" % through)
		var hb := await pixels_of(w.ui._hotbar.get_parent().get_parent())
		check("%s Rezeptmenue: Hotbar bleibt sichtbar" % s, hb >= 2000, "%d Pixel" % hb)
		await tap(KEY_TAB)
		check("%s: Rezeptmenue zu" % s, not w.ui.panel_open)
		await hud_back("%s nach dem Menue" % s)

		await tap(KEY_M)
		await frames(8)
		check("%s: Karte offen" % s, w.map_view.is_open)
		await hud_gone("%s Karte" % s, true)   # das Kompassband gehoert zur Karte (T240)
		await tap(KEY_M)

		await tap(KEY_ESCAPE)
		await frames(8)
		check("%s: Pause offen (Welt steht)" % s, Modals.is_open(&"pause") and paused)
		await hud_gone("%s Pause" % s)
		await tap(KEY_ESCAPE)
		await hud_back("%s nach der Pause" % s)
	print("RECIPE-LAYOUT %s (%d Fehler)" % ["OK" if fails == 0 else "ROT", fails])
	quit(1 if fails > 0 else 0)
