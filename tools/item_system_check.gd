extends SceneTree

## T412: Gegenstands-System (data/items.gd) und Pilotfall Fischernetz. Teile:
##  1 Tabelle: Vollstaendigkeit gegen Rezepte/Werkzeuge/Meldungsnamen/Funde, Kategorie/Stapel/Icon/Aktion/Quelle, genau ein Ort
##  2 Sichtbarkeit: jedes Item wird im echten UI sichtbar (Panel-Texte, Handplatz), 0 Treffer "Nichts Unsichtbares"
##  3 Netz end-to-end: herstellen (echter Knopf) -> Handplatz (Bild unten rechts), Q waehlt, am Wasser LMB, 20 s +-2, Fisch im Inventar; Phasen im Bild
##  4 Ueberschriften im Inventar (Bild, 1280x720 und 1024x768), K-Fenster
##  5 Bildzeit
## Zeit des Netzes laeuft von Hand (Fishing.advance), Bilder bei angehaltener Zeit (Engine.time_scale ~ 0). Gegenprobe: Stand 2960 hat keine Tabelle.

var fails := 0
var w: Node
var ui

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func click(down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = Vector2(640, 360)
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

## Pixel, die sich zwischen zwei Bildern in `r` unterscheiden.
static func diff(a: Image, b: Image, r: Rect2i, thr := 0.12) -> int:
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, a.get_width())):
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > thr:
				n += 1
	return n

func texts_of(n: Node, out: Array) -> void:
	if n is Label:
		out.append((n as Label).text)
	elif n is Button:
		out.append((n as Button).text)
	for c in n.get_children():
		texts_of(c, out)

func all_texts() -> Array:
	var out := []
	texts_of(ui._inv_box, out)
	if ui._hand_label != null:
		out.append(ui._hand_label.text)
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 570.0)
	await process_frame
	if load("res://data/items.gd") == null:
		check("Tabelle data/items.gd vorhanden (Gegenprobe: alter Stand hat keine)", false)
		quit(1)
		return
	await part_table()
	await part_world()
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)

# ------------------------------------------------------------------ 1 Tabelle
func part_table() -> void:
	var need := {}   # id -> Herkunft
	for r in Recipes.list():
		for m in r["cost"]:
			need[m] = "Rezept %s" % r["id"]
	for r in WaterSkin.RECIPES:
		for m in r["cost"]:
			need[m] = "Verarbeiten %s" % r["id"]
		for m in r["out"]:
			need[m] = "Verarbeiten %s" % r["id"]
	for id in HandTool.TOOLS:
		need[id] = "Werkzeug"
		var rc: Dictionary = HandTool.recipe(id) if HandTool.TOOLS[id].has("cost") or HandTool.TOOLS[id].has("recipe") else {"cost": {}}
		for m in rc["cost"]:
			need[m] = "Werkzeug %s" % id
	for m in GameUi.MAT_NAMES:
		need[m] = "Anzeigename"
	for f in Funde.ALL:
		need[f["id"]] = "Fund"
	for id in [Glider.ITEM, Cooking.POT_ID, WaterSkin.WATER, WaterSkin.STEW, WaterSkin.COCONUT, WaterSkin.BREAD, WaterSkin.HERBS, &"arrow"]:
		need[id] = "Konstante"
	need[&"fish"] = "Fang"
	var missing := []
	for id in need:
		if not Items.has(id):
			missing.append("%s (%s)" % [id, need[id]])
	check("Vollstaendigkeit: jedes Rezept-Ergebnis und jede Zutat steht in items.gd (0 fehlend)", missing.is_empty(), "%d geprueft, fehlend %s" % [need.size(), str(missing)])
	var bad := []
	for id in Items.all():
		var it: Dictionary = Items.all()[id]
		var k: int = int(it.get("kategorie", -1))
		if not Items.KAT_NAME.has(k) or str(it.get("name", "")) == "" or str(it.get("icon", "")) == "" or str(it.get("aktion", "")) == "" or str(it.get("quelle", "")) == "":
			bad.append(str(id))
		elif int(it["stapel"]) != int(Items.STAPEL_VON[k]):
			bad.append("%s Stapel %d" % [id, it["stapel"]])
	check("Jedes Item hat Kategorie, Name, Stapel (Rohstoff 99, Werkzeug 1, Verbrauch 10, Platzierbar 1), Icon, Aktion, Quelle", bad.is_empty(), "%d Items, Fehler %s" % [Items.all().size(), str(bad)])
	var places := {}
	var multi := []
	for id in Items.all():
		var cnt := 0
		for ort in [Items.Ort.INVENTAR, Items.Ort.HAND, Items.Ort.KOERPER, Items.Ort.FUNDBUCH]:
			var in_cat := 0
			for k in Items.ORT_VON:
				if Items.ORT_VON[k] == ort and Items.kat(id) == k:
					in_cat += 1
			cnt += in_cat
		places[id] = cnt
		if cnt != 1:
			multi.append(str(id))
	check("Genau ein Ort je Item (Tabelle): 0 Items an zwei oder keinem Ort", multi.is_empty() and Items.ort(&"fishnet") == Items.Ort.HAND and Items.ort(&"wood") == Items.Ort.INVENTAR and Items.ort(&"fish") == Items.Ort.INVENTAR, "%d Items, falsch %s, Netz %d, Holz %d, Fisch %d" % [places.size(), str(multi), Items.ort(&"fishnet"), Items.ort(&"wood"), Items.ort(&"fish")])
	# Grenzfall: eine Zeile, die die Tabelle nicht kennt, faellt auf
	check("Grenzfall: ein unbekanntes Item (\"geisterding\") wird als fehlend erkannt", not Items.has(&"geisterding") and Items.kat(&"geisterding") == -1 and Items.ort(&"geisterding") == -1)
	check("Fisch ist Rohstoff mit Stapel 99, Fischernetz Werkzeug mit Stapel 1", Items.kat(&"fish") == Items.Kat.ROHSTOFF and Items.get_item(&"fish")["stapel"] == 99 and Items.kat(&"fishnet") == Items.Kat.WERKZEUG and Items.get_item(&"fishnet")["stapel"] == 1)

# ------------------------------------------------------------------ 2-5 Welt
func find_shore() -> Dictionary:
	var f: HeightField = w.terrain
	var c0: Vector2 = f.find_spawn()
	for r in range(10, 700, 6):
		for k in 36:
			var d := Vector2.from_angle(TAU * k / 36.0)
			var p := c0 + d * float(r)
			var ab := f.above_water_at(p.x, p.y)
			if ab > 0.4 and ab < 1.6 and f.height_at(p.x, p.y) > f.water_level + 0.2:
				for kk in 24:
					var dd := Vector2.from_angle(TAU * kk / 24.0)
					var ok := true
					for dist in [9.0, 10.5, 12.0, 14.0]:
						var q: Vector2 = p + dd * dist
						if w.fishing.water_depth(q.x, q.y) < 0.5:
							ok = false
					if ok and f.above_water_at(p.x - dd.x * 1.0, p.y - dd.y * 1.0) > 0.0:
						return {"pos": p, "dir": dd}
	return {}

func face(shore: Dictionary) -> void:
	var p: Vector2 = shore["pos"]
	var d: Vector2 = shore["dir"]
	w.player.place_at(p.x, p.y)
	w.player.yaw = atan2(-d.x, -d.y)
	w.player.rotation.y = w.player.yaw

## T498: wirft (echte Maustaste), bis ein Wurf im Wasser liegt, der fangen wuerde; Fehlwuerfe werden vorher leer eingeholt.
func cast_hit(fishing: Fishing) -> bool:
	for k in 10:
		click(true)
		click(false)
		await frames(1)
		if fishing.get("rolled") != false and fishing.state == Fishing.S.CAST:   # Stand vor T498 kennt `rolled` nicht: jeder Wurf faengt
			return true
		for i in 60:
			fishing.advance(1.0 / 60.0)
		click(true)
		click(false)
		await frames(1)
		for i in 60:
			fishing.advance(1.0 / 60.0)
	return false

func part_world() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.forced_wind = 0.0
	w.weather.wind = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	w.player.vegetation = null
	w._autosave_t = -1e12
	ui = w.ui
	var inv: Inventory = w.inventory
	var hand: HandTool = w.hand
	var fishing: Fishing = w.fishing
	fishing.set_process(false)
	hand.force_captured = true
	await frames(3)
	var res_ok := root.size == Vector2i(1280, 720)

	# ---- 2. Sichtbarkeit im echten UI: jedes Item einzeln geben, Panel lesen
	var hidden := []
	var probe := {}
	for id: StringName in Items.all():
		var it: Dictionary = Items.all()[id]
		var k: int = it["kategorie"]
		if k == Items.Kat.WISSEN or id == &"boat":
			continue
		inv.items.clear()
		hand.owned.clear()
		hand.select(&"")
		w.boats.carried = -1
		inv.add(id, 1)
		if id == &"waystone_shard" and w.waystone != null:
			inv.items[id] = 1
		if k == Items.Kat.WERKZEUG:
			hand.select(id)   # Werkzeuge ohne Panelzeile (Fackel) zeigt der Handplatz im HUD
		ui._sig = ""
		ui.open_panel()
		await frames(2)
		ui._refresh(true)
		var texts := all_texts()
		var name: String = Items.name_of(id)
		var seen := false
		for t: String in texts:
			if t.contains(name) or (id == &"pot" and t.contains("Topf")) or (id == &"drachen" and t.contains("Drache")) or (id == &"arrow" and t.contains("Pfeile")):
				seen = true
		if k == Items.Kat.WERKZEUG:
			seen = seen and hand.owned.has(id) and inv.count(id) == 0
		probe[id] = seen
		if not seen:
			hidden.append(str(id))
		ui.close_panel()
	check("Nichts Unsichtbares: jedes Item (ohne Fundbuch) taucht nach dem Geben im Panel/Handplatz auf (0 Treffer)", hidden.is_empty(), "%d geprueft, unsichtbar %s" % [probe.size(), str(hidden)])
	# Grenzfall (Gegenprobe der Sonde): ein Item, das es im UI nicht gibt, wird als unsichtbar erkannt
	inv.items.clear()
	inv.items[&"geisterding"] = 1
	ui._sig = ""
	ui.open_panel()
	await frames(2)
	var ghost := false
	for t: String in all_texts():
		ghost = ghost or t.contains("geisterding") or t.contains("Geisterding")
	ui.close_panel()
	check("Sonde-Gegenprobe: ein Item ohne UI-Platz (\"geisterding\") wird NICHT gesehen", not ghost)
	# genau ein Ort im Betrieb: jedes Item ueber inventory.add geben, an wievielen Orten steht es?
	var multi := []
	for id: StringName in Items.all():
		var k: int = Items.kat(id)
		if k == Items.Kat.WISSEN:
			continue
		inv.items.clear()
		hand.owned.clear()
		inv.add(id, 1)
		var n := (1 if inv.count(id) > 0 else 0) + (1 if hand.owned.has(id) else 0)
		if n != 1:
			multi.append("%s:%d" % [id, n])
	check("Genau ein Ort im Betrieb: add() legt jedes Item an genau einen Ort (Inventar ODER Hand)", multi.is_empty(), str(multi))
	inv.items.clear()
	hand.owned.clear()

	# ---- 3. Fischernetz end-to-end
	var shore := find_shore()
	if shore.is_empty():
		check("Ufer mit tiefem Wasser 3-6 m voraus gefunden", false)
		return
	face(shore)
	await frames(3)
	inv.items.clear()
	hand.owned.clear()
	hand.select(&"")
	inv.add(&"fiber", 3)
	inv.add(&"wood", 1)
	inv.add(&"stone", 2)
	Engine.time_scale = 0.0001
	var empty_hand := await shot()
	var br := Rect2i(Vector2i(int(root.size.x * 0.55), int(root.size.y * 0.45)), Vector2i(int(root.size.x * 0.45), int(root.size.y * 0.55)))
	Engine.time_scale = 1.0
	ui._sig = ""
	ui.open_panel()
	await frames(2)
	var btn := ui._inv_box.find_child("ToolBtn_fishnet", true, false) as Button
	var could := btn != null and not btn.disabled
	if btn != null:
		btn.pressed.emit()
	await frames(2)
	ui.close_panel()
	await frames(2)
	Engine.time_scale = 0.0001
	var with_net := await shot()
	Engine.time_scale = 1.0
	var px_hand := diff(with_net, empty_hand, br)
	check("Herstellen (Knopf im Panel): 3 Faser + 1 Holz weg, Netz im HANDPLATZ, nicht im Inventar", could and hand.owned.has(&"fishnet") and hand.current == &"fishnet" and inv.count(&"fishnet") == 0 and inv.count(&"fiber") == 0 and inv.count(&"wood") == 0, "Knopf %s, Faser %d, Holz %d, Hand %s, Inventar-Netz %d" % [str(could), inv.count(&"fiber"), inv.count(&"wood"), hand.current_name(), inv.count(&"fishnet")])
	check("Bild: Netz in der Hand >= 200 Pixel Unterschied unten rechts", px_hand >= 200, "%d Pixel" % px_hand)
	# Q waehlt das Netz (vom leeren Handplatz aus, echte Taste)
	inv.add(&"wood", 5)
	inv.add(&"fiber", 5)
	hand.select(&"")
	var presses := 0
	while hand.current != &"fishnet" and presses < 5:
		key(KEY_Q, true)
		key(KEY_Q, false)
		await frames(1)
		presses += 1
	check("Q wechselt zum Fischernetz (echte Taste)", hand.current == &"fishnet", "%d x Q" % presses)
	var hand_text: String = ui._hand_label.text
	check("HUD unten rechts nennt das Netz", hand_text.contains("Fischernetz"), hand_text)
	# Ohne Wasser: kein Wurf
	var dry := Vector2(shore["pos"]) - Vector2(shore["dir"]) * 25.0
	var back := Vector3(w.player.global_position)
	w.player.place_at(dry.x, dry.y)
	w.player.yaw = atan2(Vector2(shore["dir"]).x, Vector2(shore["dir"]).y)   # vom Wasser weg
	w.player.rotation.y = w.player.yaw
	await frames(2)
	click(true)
	click(false)
	await frames(2)
	check("Grenzfall: weg vom Wasser wirft LMB nichts aus (Meldung, Zustand ruhig)", fishing.state == Fishing.S.IDLE and fishing.casts == 0, "Zustand %d, Wuerfe %d" % [fishing.state, fishing.casts])
	face(shore)
	await frames(3)
	# Wurf: LMB (echte Maustaste)
	click(true)
	click(false)
	await frames(1)
	check("LMB am Wasser wirft aus (Zustand Wurf)", fishing.state == Fishing.S.CAST and fishing.casts == 1, "Zustand %d" % fishing.state)
	var t_total := 0.0
	var DT := 1.0 / 60.0
	# Phase Flug: Netzflaeche = Pixel, die sich beim Ein-/Ausblenden des Netzes im SELBEN Bild aendern
	Engine.time_scale = 0.0001
	var mid := Rect2i(Vector2i(int(root.size.x * 0.05), int(root.size.y * 0.1)), Vector2i(int(root.size.x * 0.9), int(root.size.y * 0.75)))
	var area_a := 0
	var area_b := 0
	var r_a := 0.0
	var r_b := 0.0
	var steps := 0
	while fishing.state == Fishing.S.CAST and t_total < 1.0:
		fishing.advance(DT)
		t_total += DT
		steps += 1
		if steps == 6:
			area_a = await net_area(fishing, mid)
			r_a = fishing.radius
		if steps == 30:
			area_b = await net_area(fishing, mid)
			r_b = fishing.radius
	check("Wurf: nach 0,6 s liegt das Netz auf dem Wasser (Zustand Warten)", fishing.state == Fishing.S.WAIT and absf(t_total - 0.6) <= 0.05, "Zustand %d nach %.2f s" % [fishing.state, t_total])
	# Perspektive: das Netz startet 0,6 m vor der Kamera, deshalb schrumpft seine Bildflaeche im Flug trotz groesserem Radius - gemessen wird die
	# Netzflaeche (Radius^2) am Modell UND dass das Netz im Flug im Bild steht (Pixel), die Bildflaeche am Boden im Block darunter.
	check("Flug: Netz oeffnet sich (Radius %.2f -> %.2f m, Flaeche %.1fx >= 3x) und steht im Flug im Bild (%d / %d Pixel)" % [r_a, r_b, (r_b * r_b) / (r_a * r_a), area_a, area_b], (r_b * r_b) >= 3.0 * (r_a * r_a) and area_a >= 400 and area_b >= 400, "")
	fishing._ring_anim(0.0)
	fishing._ring_anim(0.25)
	await frames(1)
	var net_px := await net_area(fishing, mid)
	var ring_vis_img := await shot()
	DirAccess.make_dir_recursive_absolute("res://docs/bilder/t412")
	ring_vis_img.save_png("res://docs/bilder/t412/t412_wasser.png")
	for r in fishing._rings:
		(r as Node3D).visible = false
	var ring_off_img := await shot()
	var px_rings := diff(ring_vis_img, ring_off_img, mid, 0.10)
	check("Bild Wasser: Netz liegt auf dem Wasser >= 400 Pixel Netzflaeche", net_px >= 400, "%d Pixel" % net_px)
	check("Bild Wasser: Ring-Spritzer >= 200 Pixel", px_rings >= 200, "%d Pixel" % px_rings)
	# Schwimmer wippt: Hoehe ueber eine Sekunde
	var ys := []
	var wait_t := 0.0
	for i in 60:
		fishing.advance(DT)
		wait_t += DT
		ys.append(fishing._float.global_position.y)
	var amp: float = (float(ys.max()) - float(ys.min())) * 0.5
	check("Schwimmer wippt (Amplitude ~0,02 m, 1 Hz)", fishing.state == Fishing.S.WAIT and absf(amp - Fishing.BOB_AMP) <= 0.006, "Amplitude %.3f m" % amp)
	t_total += wait_t
	# T498: ein Wurf faengt mit 75 %. Geworfen wird (echte Maustaste), bis ein Fang UND ein Fehlwurf zu Ende gespielt sind, hoechstens 10 Wuerfe;
	# welcher Wurf trifft, gibt die Pruefung nicht vor. Der erste Wurf ist der oben gemessene.
	var notes: Array[String] = []
	fishing.notice.connect(func(m: String): notes.append(m))
	var hit := {}
	var miss := {}
	var throws := 0
	while throws < 10 and (hit.is_empty() or miss.is_empty()):
		throws += 1
		if throws > 1:
			click(true)
			click(false)
			await frames(1)
			t_total = 0.0
		notes.clear()
		var had := inv.count(&"fish")
		var r := {"flop": false, "a0": 0, "a1": 0}
		while t_total < 40.0 and fishing.state != Fishing.S.IDLE:
			var before := fishing.state
			fishing.advance(DT)
			t_total += DT
			if hit.is_empty() and fishing.state == Fishing.S.HAUL and before != Fishing.S.HAUL:
				await frames(1)
				r["a0"] = await net_area(fishing, mid)
			if hit.is_empty() and fishing.state == Fishing.S.HAUL and fishing.t >= Fishing.HAUL_S - DT * 1.5 and r["a1"] == 0:
				await frames(1)
				r["a1"] = maxi(await net_area(fishing, mid), 1)
			if fishing.state == Fishing.S.FLOP:
				r["flop"] = true
		r["t"] = t_total
		r["fish"] = inv.count(&"fish") - had
		r["idle"] = fishing.state == Fishing.S.IDLE and hand.owned.has(&"fishnet") and inv.count(&"fishnet") == 0
		r["empty_note"] = notes.has("Nichts im Netz")
		r["nr"] = throws
		if int(r["fish"]) != 0 and hit.is_empty():
			hit = r
		elif int(r["fish"]) == 0 and miss.is_empty():
			miss = r
	check("LMB am Wasser: ein Fang legt nach 20 s (+-2) genau einen Fisch ins Inventar (hoechstens 10 Wuerfe)", not hit.is_empty() and hit["t"] >= 18.0 and hit["t"] <= 22.0 and hit["fish"] == 1 and not hit["empty_note"], str(hit))
	var ha: int = hit.get("a0", 0)
	var hz: int = hit.get("a1", 0)
	check("Einholen: das Netz schliesst sich, Flaeche >= 3x kleiner (%d -> %d Pixel)" % [ha, hz], ha > 0 and ha >= 3 * hz, "%d -> %d (%.1fx)" % [ha, hz, float(ha) / maxf(hz, 1)])
	check("Fang zappelt (Zustand 0,5 s) und liegt dann im Inventar als Rohstoff (Stapel 99), Netz wieder in der Hand", hit.get("flop", false) and Items.kat(&"fish") == Items.Kat.ROHSTOFF and hit.get("idle", false), "")
	check("Fehlwurf (T498): volle Wartezeit 20 s (+-2), 0 Fisch, kein Zappeln, Meldung 'Nichts im Netz', Netz wieder in der Hand", not miss.is_empty() and miss["t"] >= 18.0 and miss["t"] <= 22.0 and not miss["flop"] and miss["empty_note"] and miss["idle"], str(miss) if not miss.is_empty() else "kein Fehlwurf in %d Wuerfen" % throws)
	# Ohne Fang: LMB waehrend des Wartens holt leer ein (nur mit einem Wurf, der sonst faengt - ein Fehlwurf waere ohnehin leer)
	var fish1 := inv.count(&"fish")
	var sure1 := await cast_hit(fishing)
	for i in 120:
		fishing.advance(DT)   # Wurf + 1,4 s Warten
	click(true)
	click(false)
	await frames(1)
	for i in 120:
		fishing.advance(DT)
	check("Ohne Fang: frueh eingeholt kommt das Netz leer zurueck, 0 Items (Wurf haette getroffen)", sure1 and fishing.state == Fishing.S.IDLE and inv.count(&"fish") == fish1, "Zustand %d, Fisch %d -> %d" % [fishing.state, fish1, inv.count(&"fish")])
	# Werkzeug wechseln waehrend des Wartens bricht ab, leer
	var sure2 := await cast_hit(fishing)
	for i in 200:
		fishing.advance(DT)
	hand.select(&"")
	fishing.advance(DT)
	for i in 1500:
		fishing.advance(DT)
	check("Grenzfall: Netz weggesteckt waehrend des Wartens - kein Fang, Zustand ruhig (Wurf haette getroffen)", sure2 and fishing.state == Fishing.S.IDLE and inv.count(&"fish") == fish1, "Zustand %d, Fisch %d" % [fishing.state, inv.count(&"fish")])
	Engine.time_scale = 1.0
	# ---- 5. Bildzeit: Netz liegt im Wasser (sichtbar) gegen dasselbe Bild mit ausgeblendetem Fishing-Knoten; Code im Ruhezustand je Bild
	hand.select(&"fishnet")
	click(true)
	click(false)
	await frames(1)
	for i in 50:
		fishing.advance(DT)
	fishing._ring_anim(0.3)
	var u0 := Time.get_ticks_usec()
	for i in 6000:
		fishing.advance(0.0)   # wartet: Netz auf dem Wasser, kein Zustandswechsel
	var us := (Time.get_ticks_usec() - u0) / 6000.0
	var offs := []
	var ons := []
	var pcts := []   # T436: Prozent je Paar (on/off direkt hintereinander) - hebt langsamen Drift auf
	for cyc in 9:
		fishing.visible = true
		var a := Time.get_ticks_usec()
		await frames(6)
		var on_ms := (Time.get_ticks_usec() - a) / 6000.0
		fishing.visible = false
		a = Time.get_ticks_usec()
		await frames(6)
		var off_ms := (Time.get_ticks_usec() - a) / 6000.0
		ons.append(on_ms)
		offs.append(off_ms)
		pcts.append((on_ms - off_ms) / off_ms * 100.0)
	fishing.visible = true
	offs.sort()
	ons.sort()
	pcts.sort()
	# T436 (13.12.2026, Entscheidung Dennis: Vorschlag A): Kosten werden als ARBEIT gemessen, nicht als Uhr.
	# Grund: drei Laeufe desselben Stands ergaben Median +1,73 / +0,32 / -0,61 % bei Streuung 32 / 36 / 54 % -
	# die Wanduhr kann 2 % auf diesem Rechner prinzipiell nicht aufloesen (llvmpipe im Container).
	var d_pct: float = float(pcts[pcts.size() / 2])
	var spread: float = float(pcts[pcts.size() - 1] - pcts[0])
	# Arbeit: Draw Calls und Dreiecke je Bild, mit und ohne sichtbares Netz
	fishing.visible = true
	await frames(3)
	var dc_on := float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var pr_on := float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	fishing.visible = false
	await frames(3)
	var dc_off := float(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	var pr_off := float(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	fishing.visible = true
	await frames(1)
	var d_dc := dc_on - dc_off
	var d_pr := pr_on - pr_off
	check("Bildzeit (nur Hinweis, kein Urteil): Netz im Wasser %+.2f %% (Median aus 9 Paaren), Streuung %.2f %% - Wanduhr loest 2 %% hier nicht auf" % [d_pct, spread], true, "Paare " + str(pcts.map(func(v): return snappedf(v, 0.01))))
	check("Kosten: Netz im Wasser <= 12 Draw Calls und <= 11000 Dreiecke je Bild (%+.0f Calls, %+.0f Dreiecke; Zwischenstand, Ziel nach T439: 3 Calls / 6000), Code im Warten %.1f us je Bild (<= 80)" % [d_dc, d_pr, us], d_dc <= 12.0 and d_pr <= 11000.0 and us < 80.0, "Bild %.0f / %.0f ms" % [offs[4], ons[4]])
	fishing.cancel()
	await part_ui(inv, hand)

func net_area(fishing: Fishing, r: Rect2i) -> int:
	var on := await shot()
	var was: bool = fishing._net.visible
	fishing._net.visible = false
	var off := await shot()
	fishing._net.visible = was
	return diff(on, off, r, 0.10)

# ------------------------------------------------------------------ 4. Ueberschriften und K-Fenster
func part_ui(inv: Inventory, hand: HandTool) -> void:
	root.disable_3d = true
	inv.items.clear()
	hand.owned.clear()
	inv.add(&"wood", 5)
	inv.add(&"fish", 2)
	inv.add(&"water", 1)
	inv.add(&"pot", 1)
	for res in [Vector2i(1280, 720), Vector2i(1024, 768)]:
		root.size = res
		await frames(2)
		ui._sig = ""
		ui.open_panel()
		await frames(4)
		var out := []
		var ok := true
		for hd in [["Head_Materials", "Rohstoffe"], ["LuggageHead", "Verbrauch"], ["PlaceablesHead", "Platzierbares"]]:
			var lab := ui._inv_box.find_child(hd[0], true, false) as Label
			if lab == null or lab.text != hd[1]:
				ok = false
				out.append("%s fehlt" % hd[1])
				continue
			var sc := lab.get_parent()
			while sc != null and not (sc is ScrollContainer):
				sc = sc.get_parent()
			if sc != null:
				(sc as ScrollContainer).ensure_control_visible(lab)
			await frames(3)
			var r := Rect2i(root.get_final_transform() * lab.get_global_rect())
			var with_h := await shot()
			lab.visible = false
			var without := await shot()
			lab.visible = true
			var px := diff(with_h, without, r.grow(3), 0.2)
			out.append("%s %d" % [hd[1], px])
			ok = ok and px >= 100
		check("Inventar-Ueberschriften im Bild %dx%d: Rohstoffe, Verbrauch, Platzierbares je >= 100 Schriftpixel" % [res.x, res.y], ok, ", ".join(out))
		ui.close_panel()
		await frames(2)
	root.size = Vector2i(1280, 720)
	# K-Fenster: echte Taste
	key(KEY_K, true)
	key(KEY_K, false)
	await frames(3)
	var bw: BodyWindow = w.body_window
	var open_now := bw.is_open and Modals.is_open(&"body_window")
	var texts := []
	texts_of(bw._root, texts)
	var leer := texts.filter(func(t): return str(t).ends_with("leer")).size()
	var img_open := await shot()
	key(KEY_K, true)
	key(KEY_K, false)
	await frames(3)
	var img_closed := await shot()
	var px := diff(img_open, img_closed, Rect2i(Vector2i.ZERO, root.size), 0.12)
	check("K oeffnet das Koerperfenster: 3 leere Plaetze, im Bild sichtbar (>= 2000 Pixel), K schliesst", open_now and leer == 3 and px >= 2000 and not bw.is_open and not Modals.any_open(), "offen %s, leere Plaetze %d, %d Pixel, danach zu %s" % [str(open_now), leer, px, str(not bw.is_open)])
	root.disable_3d = false

