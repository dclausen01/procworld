extends SceneTree

## T159: Bernsteinherz. Lage (Plateau im aeussersten Ring, weiter als der Wolfsring, keine Waechter), vor dem Fund 12 Viertel / drei Herzen, nach dem Fund
## 16 Viertel / vier Herzen (Pixelprobe Herzbalken, Band laeuft), zweites Nehmen unmoeglich, Speichern/Laden: 16. Render 111.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func world_with(save: Dictionary) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = PackedStringArray(["--seed", "1337"])
	if not save.is_empty():
		ww.pending_save = save
	root.add_child(ww)
	await ToolGuard.await_world(self, ww)
	ww.set_process(false)
	ww.player.set_physics_process(false)
	ww.time_of_day.hours_per_second = 0.0
	ww.creatures.set_process(false)
	ww.wildlife.set_process(false)
	return ww

## Herz-Plaetze im Balken: [rot, bernstein] Pixel je Platz (rechtsbuendig, Platz 0 links).
func heart_slots(img: Image, bar: Control) -> Array:
	var r := Rect2i(bar.get_global_rect())
	var out := []
	for k in 4:
		out.append([0, 0])
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			var slot := int((x - r.position.x) / 34.0)
			if slot < 0 or slot > 3:
				continue
			if c.r > 0.6 and c.g < 0.35 and c.b < 0.4:
				out[slot][0] += 1
			elif c.r > 0.7 and c.g > 0.4 and c.g < 0.75 and c.b < 0.3:
				out[slot][1] += 1
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 400.0)
	await process_frame
	w = await world_with({})
	var site: Dictionary = {}
	for s in w.ruins.all_sites():
		if s.get("kind", &"") == &"plateau":
			site = s
	check("T159 Plateau mit Bernsteinherz vorhanden", not site.is_empty() and site["fund"] == &"bernsteinherz", str(site.get("id", "")))
	var st: Vector2 = w.terrain.find_spawn()
	var d := Vector2(site["pos"].x - st.x, site["pos"].z - st.y).length()
	var b: Dictionary = w.creatures.bands
	var guards_near := 0
	for cr in w.creatures.list:
		if Creatures.is_guard(cr) and Vector2(cr["home"].x - site["pos"].x, cr["home"].z - site["pos"].z).length() < 60.0:
			guards_near += 1
	print("METRIC lage plateau %.0f m vom Start (Wolfsring bis %.0f m, Riesenring ab %.0f m), Hoehe %.1f m, Waechter in 60 m: %d" % [d, b["wolf"][1], b["giant"][0], site["pos"].y, guards_near])
	check("T159 Lage im aeussersten Ring, weiter als der Ring des Schattenwolfs", d >= b["giant"][0] and d > b["wolf"][1], "%.0f m" % d)
	check("T159 keine Waechter am Plateau", guards_near == 0, "%d" % guards_near)
	var vit: Vitals = w.vitals
	var bar: Control = w.ui._hearts
	w._hud_layer.visible = true
	# --- Render 111: Plateau mit dem Herz, vor dem Fund ---
	var relic: Vector3 = site["relic"]
	var best := Vector2.ZERO
	var bs := 1e9
	for a in 16:
		var c := Vector2(relic.x, relic.z) + Vector2(cos(a * TAU / 16.0), sin(a * TAU / 16.0)) * 3.8
		var sc := absf(w.terrain.height_at(c.x, c.y) - (relic.y - 0.5))
		if sc < bs:
			bs = sc
			best = c
	w.player.place_at(best.x, best.y)
	var look := Vector2(relic.x, relic.z) - best
	w.player.yaw = atan2(-look.x, -look.y)
	w.player.rotation.y = w.player.yaw
	w.player.pitch = atan2(relic.y - (w.terrain.height_at(best.x, best.y) + 1.6), look.length())
	w.player.camera.rotation.x = w.player.pitch
	w.time_of_day.hour = 17.5
	w.finds.visible = false   # Render: das Entdecken-Band ('Felsplateau') wuerde das Herz verdecken
	await frames(8)
	var before: Image = root.get_viewport().get_texture().get_image()
	before.save_png(ProjectSettings.globalize_path("res://renders/111_bernsteinherz.png"))
	w.finds.visible = true
	var sl0 := heart_slots(before, bar)
	print("METRIC vorher %d Viertel, max %d Herzen, Herzplaetze [rot, bernstein] %s" % [vit.quarters, vit.max_hearts, str(sl0)])
	check("T159 vor dem Fund: 12 Viertel, Anzeige drei Herzen (kein viertes)", vit.quarters == 12 and vit.max_hearts == 3 and sl0[0][0] < 20 and sl0[1][0] > 200 and sl0[3][0] > 200 and sl0[0][1] < 20, str(sl0))
	# --- Fund ---
	var fb: FindsBanner = w.finds
	fb.set_process(false)
	vit.damage(5)   # angeschlagen: das Aufnehmen fuellt auf
	w.player.place_at(relic.x, relic.z)
	w.player.position.y = relic.y
	var got: StringName = w.pois.try_loot(w.player.position)
	fb.advance(0.3)
	await frames(4)
	var after: Image = root.get_viewport().get_texture().get_image()
	fb.visible = false
	await frames(3)
	var nob: Image = root.get_viewport().get_texture().get_image()
	fb.visible = true
	var band := 0
	for y in range(280, 440, 2):
		for x in range(300, 980, 2):
			var p := after.get_pixel(x, y)
			var q := nob.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.3:
				band += 1
	var sl1 := heart_slots(after, bar)
	print("METRIC nachher %d Viertel, max %d Herzen, Herzplaetze %s, Band %d Pixel, Text %s" % [vit.quarters, vit.max_hearts, str(sl1), band, str(fb.log)])
	check("T159 Fund genommen", got == site["id"], str(got))
	check("T159 nach dem Fund: 16 Viertel (aufgefuellt), vier Herzen, das vierte bernsteinfarben (Pixelprobe)", vit.quarters == 16 and vit.max_hearts == 4 and sl1[3][1] > 200 and sl1[0][0] > 200, str(sl1))
	var texts: Array = fb.log + fb._queue.map(func(e): return e["text"])   # gezeigt oder in der Warteschlange (davor laeuft ggf. 'Felsplateau entdeckt')
	check("T159 Band 'Bernsteinherz gefunden - ein viertes Herz' laeuft bzw. steht an (Pixelprobe: Band im Bild)", texts.has("Bernsteinherz gefunden - ein viertes Herz") and band > 300, "%d Pixel, %s" % [band, str(texts)])
	var got2: StringName = w.pois.try_loot(w.player.position)
	check("T159 zweites Aufnehmen unmoeglich (Fundstueck weg)", got2 == &"" and not w.pois._relic_nodes[site["id"]].visible, str(got2))
	# --- Speichern / Laden ---
	var save := Savegame.capture(w.config, w.player, w.time_of_day, w.inventory, w.builder, w.gathering, w.pois, w.quest, w.weather, w.hand, w.explore_map, w.boats, w.ponies)
	w.queue_free()
	await process_frame
	var w2: Node = await world_with(save)
	print("METRIC nach dem Laden %d Viertel, max %d Herzen" % [w2.vitals.quarters, w2.vitals.max_hearts])
	check("T159 nach Speichern/Laden: 16 Viertel, vier Herzen", w2.vitals.quarters == 16 and w2.vitals.max_hearts == 4, "")
	var w3: Node = await world_with({})
	check("Gegenprobe: neuer Spielstand hat drei Herzen", w3.vitals.max_hearts == 3 and w3.vitals.quarters == 12, "")
	print("INFO Render renders/111_bernsteinherz.png")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
