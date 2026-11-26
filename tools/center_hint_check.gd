extends SceneTree

## T176: Spickzettel - Haken "Hinweis in der Mitte" (PlayerSettings center_hint, Standard an, je Spieler) und Trennlinien. Echte Szene (Seed 1337, kleine Welt),
## eigene Einstellungsdatei (PW_CFG_PATH). Spieler vor einem zahmen Pony mit Flachs: Hinweis "E — Pony fuettern" in der Bildmitte.
## Haken aus (ueber die CheckBox im F1-Menue): 0 Pixel Hinweis (Bild gegen dasselbe Bild mit ausgeblendetem Hinweis), echte E-Taste fuettert trotzdem (Gaben +1,
## Flachs -1); Haken an: Hinweis wieder da. Nach Neustart (Datei neu gelesen) erhalten. Trennlinien: mindestens so viele wie Gruppen, per Pixelprobe gezaehlt,
## kein Text auf einer Linie (Rahmen der Labels und Pixel der Linienzeile). Render 131_spickzettel_linien.
var fails := 0
var w: Node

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

static func diff_in(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, a.get_width())):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

func key_e() -> void:
	var ev := InputEventKey.new()
	ev.keycode = KEY_E
	ev.physical_keycode = KEY_E
	ev.pressed = true
	root.push_input(ev)
	var up := ev.duplicate()
	up.pressed = false
	root.push_input(up)

## Hinweis-Pixel: Bild gegen dasselbe Bild mit ausgeblendetem Hinweis, im Bildband um die Mitte (wo der Hinweis steht).
## Verglichen wird das Rechteck des Hinweis-Labels (+8 px); Tiere stehen still, Gras und Wasser sind eingefroren, damit sich zwischen den Aufnahmen nur der Hinweis aendert.
func hint_pixels() -> int:
	var lbl: Label = w.interact._label
	var rect := Rect2i(Vector2i(640 - 220, 360 + 10), Vector2i(440, 60))   # Hinweiszeile unter dem Fadenkreuz (auch wenn das Label gerade aus ist)
	var with_img := await shot()
	var was := lbl.visible
	var keep_proc: Node.ProcessMode = w.interact.process_mode
	w.interact.process_mode = Node.PROCESS_MODE_DISABLED
	lbl.visible = false
	var without := await shot()
	lbl.visible = was
	w.interact.process_mode = keep_proc
	return diff_in(with_img, without, rect)

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	var cfg := PlayerSettings.path()
	if FileAccess.file_exists(cfg):
		DirAccess.remove_absolute(cfg)
	PlayerSettings.reload()
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	var pl: PlayerController = w.player
	pl.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.finds.visible = false
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	for n in [w.ponies, w.wildlife, w.creatures]:
		n.process_mode = Node.PROCESS_MODE_DISABLED   # stillstehende Szene fuer den Bildvergleich (Fuettern laeuft ueber den Vermittler)
	check("Vorgabe: 'Hinweis in der Mitte' an (neue Einstellungsdatei)", PlayerSettings.get_bool("center_hint"), "Datei %s" % cfg)
	# Spieler vor ein zahmes Pony mit Flachs
	var sp: Vector2 = w.terrain.find_spawn()
	pl.place_at(sp.x, sp.y)
	pl.yaw = 0.0
	pl.rotation.y = 0.0
	pl.pitch = -0.25
	pl.camera.rotation.x = pl.pitch
	var pony: Dictionary = w.ponies.list[0]
	var ppos := Vector2(sp.x, sp.y - 2.2)   # 2,2 m voraus (Blick nach -z)
	pony["pos"] = Vector3(ppos.x, w.terrain.height_at(ppos.x, ppos.y), ppos.y)
	pony["tame"] = true
	pony["trust"] = 0.7
	pony["feeds"] = 0
	pony["rideable"] = false
	w.inventory.items = {&"fiber": 5}
	await frames(4)
	var px_on := await hint_pixels()
	var hint_text: String = w.interact.hint
	print("METRIC hinweis an: '%s', %d Pixel in der Bildmitte" % [hint_text, px_on])
	check("Haken an: Hinweis 'E — Pony fuettern' in der Mitte sichtbar", hint_text.begins_with("E — Pony") and px_on > 200, "%d Pixel" % px_on)
	# Haken im F1-Menue aus
	var cs: CheatSheet = w.cheat
	cs.set_open(true)
	await frames(2)
	var tick: CheckBox = cs._center_check
	check("Haken steht im F1-Menue: '%s', an" % CheatSheet.TICK_CENTER, tick != null and tick.text == CheatSheet.TICK_CENTER and tick.button_pressed, "")
	tick.button_pressed = false   # wie ein Klick: toggled -> PlayerSettings
	cs.set_open(false)
	await frames(3)
	var px_off := await hint_pixels()
	var s0 := [int(pony["feeds"]), w.inventory.count(&"fiber")]
	key_e()
	await frames(3)
	var s1 := [int(pony["feeds"]), w.inventory.count(&"fiber")]
	print("METRIC haken aus: Hinweis %d Pixel (Vermittler-Hinweis intern weiter '%s'); echte E-Taste: Gaben %d -> %d, Flachs %d -> %d" % [px_off, w.interact.hint, s0[0], s1[0], s0[1], s1[1]])
	check("Haken aus: 0 Pixel Hinweis in der Mitte", px_off == 0 and not w.interact._label.visible, "%d Pixel" % px_off)
	check("Haken aus: E wirkt weiter beim Angeschauten (Pony gefuettert, Flachs sinkt)", s1[0] == s0[0] + 1 and s1[1] == s0[1] - 1, "%s -> %s" % [str(s0), str(s1)])
	# nach Neustart erhalten
	var txt := FileAccess.get_file_as_string(cfg)
	PlayerSettings.reload()
	check("Nach Neustart (Datei neu gelesen) bleibt der Haken aus; Einstellung nur in der Spieler-Datei", not PlayerSettings.get_bool("center_hint") and txt.contains("\"center_hint\": false"), txt.replace("\n", " ").replace("\t", ""))
	# wieder an
	cs.set_open(true)
	await frames(2)
	check("Nach Neustart zeigt das F1-Menue den Haken aus", not cs._center_check.button_pressed, "")
	cs._center_check.button_pressed = true
	cs.set_open(false)
	await frames(3)
	var px_back := await hint_pixels()
	print("METRIC haken wieder an: %d Pixel" % px_back)
	check("Haken an: Hinweis wieder da", px_back > 200 and PlayerSettings.get_bool("center_hint"), "%d Pixel" % px_back)
	# Trennlinien
	cs.set_open(true)
	await frames(3)
	var img := await shot()
	var seps := cs._root.find_children("*", "HSeparator", true, false)
	var groups := 4   # Einstellungen, Steuerung, Anzeigen, Meldungen
	var vp := Rect2(Vector2.ZERO, Vector2(img.get_width(), img.get_height()))
	var seen := 0
	var drawn := 0
	var on_text := 0
	var overlap := 0
	var labels := cs._root.find_children("*", "Label", true, false) + cs._root.find_children("*", "CheckBox", true, false)
	for s: HSeparator in seps:
		var r := s.get_global_rect()
		if not s.is_visible_in_tree() or not vp.encloses(r) or not (s.get_parent().get_parent() as ScrollContainer).get_global_rect().encloses(r):
			continue
		seen += 1
		var y := int(r.position.y + r.size.y * 0.5)
		var best_y := y
		var best_l := -1.0
		for dy in [-1, 0, 1]:
			var l := img.get_pixel(int(r.get_center().x), y + dy).get_luminance()
			if l > best_l:
				best_l = l
				best_y = y + dy
		y = best_y
		# Linie im Bild: auf der Mittelzeile ist die Mehrheit der Pixel heller als der abgedunkelte Hintergrund eine Zeile darueber und darunter
		var lit := 0
		var bright := 0
		var n := 0
		for x in range(int(r.position.x) + 4, int(r.end.x) - 4, 3):
			var c := img.get_pixel(x, y)
			var a := img.get_pixel(x, y - 4)
			n += 1
			if c.get_luminance() > a.get_luminance() + 0.08:
				lit += 1
			if c.get_luminance() > 0.85:
				bright += 1   # weisse Schrift auf der Linie
		if n > 0 and lit > n * 0.8:
			drawn += 1
		if bright > 0:
			on_text += 1
		for l: Control in labels:
			if l.is_visible_in_tree() and l.get_global_rect().intersects(r.grow(-1.0)):
				overlap += 1
	print("METRIC trennlinien: %d im Menue, %d ganz im Bild, davon %d per Pixelprobe als Linie erkannt; Gruppen %d; Linien mit Schriftpixeln %d, Ueberlappung mit Text-Rahmen %d" % [seps.size(), seen, drawn, groups, on_text, overlap])
	check("Trennlinien: mindestens so viele wie Gruppen (Pixelprobe)", drawn >= groups and drawn == seen, "%d erkannt von %d sichtbaren" % [drawn, seen])
	check("Layout ohne Ueberlappung: kein Text auf einer Linie", on_text == 0 and overlap == 0, "%d / %d" % [on_text, overlap])
	img.save_png(ProjectSettings.globalize_path("res://renders/131_spickzettel_linien.png"))
	print("INFO Render renders/131_spickzettel_linien.png (F1-Menue mit Trennlinien und dem neuen Haken)")
	cs.set_open(false)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
