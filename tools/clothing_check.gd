extends SceneTree

## T411: Kleidung (kleine Welt, Seed 1337). Herstellung (Kosten exakt, Werkbank, Meldung nennt den fehlenden Stoff), Waerme +3/+2/+1 K und Stufe "beissend"
## erst nach der Kaeltegrenze mit Kleidung, Wolfsfell (5 Wolf-Beuten), K-Fenster ueber echte Tasten mit Bildmessung, Mitspieler im Bild, Spielstand, Register.
## Alles ueber untypisierte Zugriffe (w.get / load): im alten Stand (ohne Kleidung) laeuft die Pruefung bis zum Ende und ist ROT, statt nicht zu starten.
## Hinweis (Hermes): die Bildzeit ist nur INFO; das Urteil ueber die Arbeit sind Draw Calls und Dreiecke.

const HZ := 60.0
const MAX_DCALLS := 2        ## ein Mesh "Clothes" je Mitspieler
const MAX_TRIS := 300
var fails := 0
var w: Node
var p: Node
var fr
var cl                         ## w.clothing (null im alten Stand)
var CL                         ## Skript Clothing (null im alten Stand)
var home := Vector3.ZERO

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = k
	ev.physical_keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func tap(k: Key) -> void:
	key(k, true)
	key(k, false)
	await frames(3)

func shot() -> Image:
	await frames(3)
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func diff(a: Image, b: Image, r: Rect2i, thr := 0.12) -> int:
	var n := 0
	for y in range(maxi(r.position.y, 0), mini(r.end.y, a.get_height())):
		for x in range(maxi(r.position.x, 0), mini(r.end.x, a.get_width())):
			var c := a.get_pixel(x, y)
			var d := b.get_pixel(x, y)
			if absf(c.r - d.r) + absf(c.g - d.g) + absf(c.b - d.b) > thr:
				n += 1
	return n

static func air(sd: float, h: float) -> float:
	return 10.0 + 14.0 * sin(TAU * (sd - 1.5) / 12.0) - 0.65 * maxf(h, 0.0) / 100.0

func sky(sd: float, wind: float, hour := 0.0) -> void:
	w.time_of_day.hour = hour
	w.weather.force(&"clear", 1.0)
	w.weather.forced_wind = wind
	w.weather.wind = wind
	w.weather.force_season(sd)

## Nacht, klar, voller Wind: Jahrestag so, dass OHNE Kleidung gefuehlt `t` Grad sind.
func feel(t: float) -> void:
	var c: float = (t + 3.0 - 10.0 + 0.65 * maxf(p.position.y, 0.0) / 100.0) / 14.0
	sky(1.5 + 12.0 * (PI - asin(c)) / TAU, 1.0)
	await frames(2)
	fr.update()

func pieces(list: Array) -> void:
	var typed: Array[Dictionary] = []
	typed.assign(list)
	w.builder.restore(typed, 100)

func texts_of(n: Node, out: Array) -> void:
	if n is Label:
		out.append((n as Label).text)
	for c in n.get_children():
		texts_of(c, out)

func stats() -> Vector2:
	return Vector2(RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))

func finish() -> void:
	key(KEY_W, false)
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)

func _initialize() -> void:
	ToolGuard.watch(self, 560.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	p = w.player
	fr = w.get("frost")
	cl = w.get("clothing")
	CL = load("res://scripts/clothing.gd") if ResourceLoader.exists("res://scripts/clothing.gd") else null
	w.time_of_day.hours_per_second = 0.0
	w._autosave_t = -1e12
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	p.vegetation = null
	check("Kleidung vorhanden (Gegenprobe: der alte Stand hat keine)", cl != null and CL != null)
	if cl == null or CL == null:
		finish()
		return
	var at: Vector3 = p.position
	pieces([{"uid": 1, "id": &"workbench", "pos": at + Vector3(2.0, 0, 0), "rot": 0, "supported": true}])

	# ---- Herstellung: Kosten wie im Ticket (hier hart eingetragen, nicht aus der Tabelle gelesen)
	var want := {&"wool_coat": {&"fiber": 4, &"leather": 2}, &"fur_cap": {&"wolf_pelt": 2, &"fiber": 1}, &"wool_gloves": {&"fiber": 2, &"wolf_pelt": 1}}
	var okc := true
	var txt := []
	for id: StringName in want:
		var cost: Dictionary = CL.PIECES[id]["cost"]
		okc = okc and cost == want[id]
		txt.append("%s %s" % [id, str(cost)])
	check("drei Rezepte mit den Kosten des Tickets (Mantel 4 Faser + 2 Leder, Muetze 2 Fell + 1 Faser, Handschuhe 2 Faser + 1 Fell)", okc, "; ".join(txt))
	w.inventory.items = {&"fiber": 4, &"leather": 0}
	var miss: Dictionary = cl.craft_state(&"wool_coat")
	var blocked: bool = not miss["ok"] and str(miss["reason"]).contains("Leder")
	check("ohne Leder nicht herstellbar, die Meldung nennt den fehlenden Stoff", blocked and not cl.craft(&"wool_coat") and w.inventory.count(&"fiber") == 4, str(miss["reason"]))
	pieces([])
	w.inventory.items = {&"fiber": 4, &"leather": 2}
	var nobench: Dictionary = cl.craft_state(&"wool_coat")
	check("ohne Werkbank in der Naehe nicht herstellbar, auch mit allen Stoffen", not nobench["ok"] and not cl.craft(&"wool_coat"), str(nobench["reason"]))
	pieces([{"uid": 1, "id": &"workbench", "pos": at + Vector3(2.0, 0, 0), "rot": 0, "supported": true}])
	w.inventory.items = {&"fiber": 4, &"leather": 2, &"wolf_pelt": 3}
	var made: bool = cl.craft(&"wool_coat") and cl.craft(&"fur_cap") and cl.craft(&"wool_gloves")
	var left := [w.inventory.count(&"fiber"), w.inventory.count(&"leather"), w.inventory.count(&"wolf_pelt")]
	check("Mantel zuerst: Faser 0, Leder 0; danach Muetze/Handschuhe scheitern an Faser, nicht still", cl.owned.has(&"wool_coat") and left[0] == 0 and left[1] == 0 and not cl.owned.has(&"fur_cap") and not made, "Rest Faser %d Leder %d Fell %d, besitzt %s" % [left[0], left[1], left[2], str(cl.owned.keys())])
	w.inventory.items = {&"fiber": 3, &"wolf_pelt": 3}
	check("Muetze (2 Fell + 1 Faser) und Handschuhe (2 Faser + 1 Fell) je 1 Stueck", cl.craft(&"fur_cap") and cl.craft(&"wool_gloves") and w.inventory.count(&"fiber") == 0 and w.inventory.count(&"wolf_pelt") == 0 and cl.owned.size() == 3 and not cl.craft(&"fur_cap"), "Rest Faser %d Fell %d" % [w.inventory.count(&"fiber"), w.inventory.count(&"wolf_pelt")])
	# Fell -> Leder (Gerben, Verarbeiten)
	w.inventory.items = {&"wolf_pelt": 1, &"water": 1}
	w.water_skin.craft(&"tan")
	check("Fell -> Leder 1 (Gerben: 1 Wolfsfell + 1 Wasser)", w.inventory.count(&"leather") == 1 and w.inventory.count(&"wolf_pelt") == 0, "Leder %d" % w.inventory.count(&"leather"))
	pieces([])

	# ---- Wirkung
	p.set_physics_process(false)
	var lane := at
	await feel(-3.0)
	p.position = lane
	var base: float = fr.measure()
	var row := []
	var okw := true
	for t in [[&"wool_coat", 3.0], [&"fur_cap", 2.0], [&"wool_gloves", 1.0]]:
		cl.put_on(t[0])
		var d: float = fr.measure() - base
		okw = okw and absf(d - float(t[1])) <= 0.3
		row.append("%s %+.2f" % [t[0], d])
		cl.take_off(t[0])
	check("gefuehlt +3 / +2 / +1 K je Teil (+-0,3)", okw, ", ".join(row))
	for id in [&"wool_coat", &"fur_cap", &"wool_gloves"]:
		cl.put_on(id)
	var all6: float = fr.measure() - base
	check("alle drei zusammen +6 K (+-0,3)", absf(all6 - 6.0) <= 0.3, "%+.2f" % all6)
	cl.take_off(&"wool_coat")
	cl.take_off(&"fur_cap")
	cl.take_off(&"wool_gloves")
	# Grenze: -5,5 ohne Kleidung = Schaden; mit allen drei keiner. Grenzfaelle: -10,5 gefuehlt-ohne ist mit Kleidung -4,5 (kein Schaden), -11,5 ist -5,5 (Schaden).
	var res := {}
	var ground_y: float = p.position.y
	for t in [-5.5, -10.5, -11.5]:
		p.position.y = ground_y if t > -6.0 else 1200.0   # so kalt wird die Luft nur im Hochgebirge (-0,65 K je 100 m)
		for on in [false, true]:
			for id in [&"wool_coat", &"fur_cap", &"wool_gloves"]:
				if on:
					cl.put_on(id)
				else:
					cl.take_off(id)
			await feel(t)
			w.vitals.quarters = w.vitals.max_quarters()
			var q0: int = w.vitals.quarters
			for k in 190:   # 47,5 s: mehr als ein Biss (40 s)
				fr.advance(0.25)
			res["%s/%s" % [str(t), str(on)]] = [fr.stage, q0 - w.vitals.quarters, fr.felt]
	p.position.y = ground_y
	var r1: Array = res["-5.5/false"]
	var r2: Array = res["-5.5/true"]
	check("-5,5 Grad: ohne Kleidung beissend mit Schaden, mit allen drei kein Schaden", r1[0] == 3 and r1[1] >= 1 and r2[0] != 3 and r2[1] == 0, "ohne Stufe %d Schaden %d (gefuehlt %.1f), mit Stufe %d Schaden %d (gefuehlt %.1f)" % [r1[0], r1[1], r1[2], r2[0], r2[1], r2[2]])
	var r3: Array = res["-10.5/true"]
	var r4: Array = res["-11.5/true"]
	check("Grenzfall mit allen drei: -10,5 Grad ohne Schaden, -11,5 Grad beissend mit Schaden (Grenze -11 statt -5)", r3[0] != 3 and r3[1] == 0 and r4[0] == 3 and r4[1] >= 1, "-10,5: Stufe %d Schaden %d; -11,5: Stufe %d Schaden %d" % [r3[0], r3[1], r4[0], r4[1]])
	for id in [&"wool_coat", &"fur_cap", &"wool_gloves"]:
		cl.take_off(id)
	w.vitals.restore()
	p.set_physics_process(true)
	p.position = lane

	# ---- Felle: 5 Wolf-Beuten -> 5 Wolfsfelle (Hirsch/Reh laesst nichts fallen: T166 "kein Loot von Wildtieren")
	var cs: Creatures = w.creatures
	var lt: Loot = w.loot
	var f: HeightField = w.terrain
	var sp: Vector2 = f.find_spawn()
	var L := sp + Vector2(25.0, 0.0)
	p.place_at(L.x + 200.0, L.y)
	var wi := -1
	for k in cs.list.size():
		if Creatures.kind_of(cs.list[k]) == &"wolf":
			wi = k
			break
	var pelts := 0
	if wi >= 0:
		for k in 5:
			var cr: Dictionary = cs.list[wi]
			var gp := Vector3(L.x, f.height_at(L.x, L.y), L.y)
			cr["pos"] = gp
			cr["state"] = &"chase"
			cr["hp"] = 1.0
			var n0 := lt.drops.size()
			cs.hit(wi, 50.0, gp + Vector3(2, 0, 0))
			if lt.drops.size() > n0 and lt.drops[-1]["item"] == &"wolf_pelt":
				pelts += int(lt.drops[-1]["n"])
			lt.advance(Creatures.FX_S + 0.1)
			lt.try_take(gp)
			for d2 in lt.drops.duplicate():
				lt.remove(d2["id"])
			cr["pos"] = gp + Vector3(500, 0, 500)
	check("Wolf laesst 1 Fell fallen (5 Wolf-Beuten gezaehlt)", pelts == 5, "%d Wolfsfelle aus 5 Beuten" % pelts)
	w.inventory.items = {}
	p.position = lane

	# ---- K-Fenster: echte Tasten, Bild, HUD-Zahl
	for id in [&"wool_coat", &"fur_cap", &"wool_gloves"]:
		cl.owned[id] = true
	await feel(-2.0)
	await frames(4)
	var hud_before: String = w.ui.get_node("Frost").text
	await tap(KEY_K)
	var bw = w.body_window
	var open_now: bool = bw.is_open
	var img0 := await shot()
	await tap(KEY_DOWN)   # Kopf -> Oberkoerper
	await tap(KEY_E)
	var coat_on: bool = cl.is_worn(&"wool_coat") and bw.slots[&"koerper"] == &"wool_coat"
	var img1 := await shot()
	var fig: Control = bw._root.find_child("Fig_coat", true, false)
	var rect := Rect2i(root.get_final_transform() * fig.get_global_rect())
	var px := diff(img0, img1, rect.grow(2))
	check("K oeffnet, Auf/Ab waehlt, E zieht den Mantel an: Teil im Bild sichtbar (>= 200 Pixel Unterschied)", open_now and coat_on and px >= 200, "offen %s, Mantel an %s, %d Pixel" % [str(open_now), str(coat_on), px])
	await tap(KEY_UP)
	await tap(KEY_E)
	await tap(KEY_DOWN)
	await tap(KEY_DOWN)
	await tap(KEY_E)
	var all_on: bool = cl.is_worn(&"fur_cap") and cl.is_worn(&"wool_coat") and cl.is_worn(&"wool_gloves")
	var texts := []
	texts_of(bw._root, texts)
	var warm_txt := texts.filter(func(t): return str(t).begins_with("Waerme"))
	check("Muetze und Handschuhe ebenso, das Fenster nennt die Waerme (+6 K)", all_on and warm_txt.size() == 1 and str(warm_txt[0]).contains("+6 K"), "%s" % str(warm_txt))
	await tap(KEY_E)   # Handschuhe wieder aus
	var off_ok: bool = not cl.is_worn(&"wool_gloves") and bw.slots[&"haende"] == &""
	await tap(KEY_E)
	await tap(KEY_K)
	check("E zieht aus und wieder an, K schliesst", off_ok and cl.is_worn(&"wool_gloves") and not bw.is_open and not Modals.any_open(), "ausgezogen ok %s, geschlossen %s" % [str(off_ok), str(not bw.is_open)])
	fr.update()
	await frames(4)
	var hud_after: String = w.ui.get_node("Frost").text
	check("HUD-Zahl am Thermometer aendert sich (+6 K), kein neues Symbol", hud_before != hud_after and int(hud_after) - int(hud_before) in [5, 6, 7] and w.ui.get_node("Frost").get_child_count() <= 1, "'%s' -> '%s'" % [hud_before, hud_after])
	await RenderingServer.frame_post_draw

	# ---- Mitspieler sehen die Kleidung (Register-Code -> EIN Mesh) im gerenderten Bild
	root.disable_3d = false
	var rp := RemotePlayers.new()   # solo gibt es keinen Hub: die Figurenverwaltung selbst anhaengen
	rp.terrain = w.terrain
	w.add_child(rp)
	rp._make(77, "Test", "#cc4040")
	var node: Node3D = rp.figures[77]["node"]
	p.place_at(lane.x, lane.z)
	p.yaw = 0.0
	p.rotation.y = 0.0
	await frames(3)
	var cam: Camera3D = p.camera
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	node.position = Vector3(p.position.x, f.height_at(p.position.x, p.position.z), p.position.z) + fwd.normalized() * 3.5
	node.visible = true
	rp.figures[77]["seen"] = true
	rp.figures[77]["target"] = node.position
	rp.set_wear(77, "")
	var s_off0 := stats()
	var im_off := await shot()
	s_off0 = stats()
	rp.set_wear(77, cl.wear_code())
	var im_on := await shot()
	var s_on := stats()
	var mi := node.find_child("Clothes", true, false) as MeshInstance3D   # T447: zweites Mesh am Skelett der Figur
	var tris := 0
	if mi != null and mi.mesh.get_surface_count() > 0:
		tris = (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
	var pxm := diff(im_off, im_on, Rect2i(Vector2i.ZERO, root.size))
	check("Mitspieler traegt Mantel, Muetze, Handschuhe im Bild (>= 200 Pixel Unterschied), alles in EINEM Mesh", pxm >= 200 and mi != null and mi.mesh.get_surface_count() == 1 and node.find_children("Clothes", "MeshInstance3D", true, false).size() == 1, "%d Pixel, %d Dreiecke, Kennung '%s'" % [pxm, tris, cl.wear_code()])
	check("Arbeit je Bild durch die Kleidung: <= %d Draw Calls, <= %d Dreiecke (Hinweis: Bildzeit ist nur INFO)" % [MAX_DCALLS, MAX_TRIS], s_on.x - s_off0.x <= MAX_DCALLS and s_on.y - s_off0.y <= MAX_TRIS, "%+d Draw Calls, %+d Dreiecke" % [int(s_on.x - s_off0.x), int(s_on.y - s_off0.y)])
	rp.set_wear(77, "wool_coat,xx,wool_coat")
	var parsed: Array = CL.parse_code("wool_coat,xx,wool_coat,fur_cap")
	check("Register-Kennung: nur bekannte Stuecke, je einmal (Muell 'xx' verworfen)", parsed == [&"wool_coat", &"fur_cap"] and cl.wear_code() == "wool_coat,fur_cap,wool_gloves", "'%s', parse %s" % [cl.wear_code(), str(parsed)])
	rp.figures[77]["node"].queue_free()
	rp.figures.erase(77)
	root.disable_3d = true

	# ---- Spielstand: nach "Neustart" gleiche Teile
	cl.take_off(&"fur_cap")
	var d: Dictionary = JSON.parse_string(JSON.stringify(w.save_dict()))
	var cl2 = CL.new()
	cl2.restore(d.get("kleidung", {}))
	var same: bool = cl2.owned.keys().size() == 3 and cl2.worn == cl.worn and cl2.wear_code() == "wool_coat,wool_gloves"
	check("Spielstand: nach Neustart gleiche Teile angezogen (Feldvergleich: 3 besessen, Muetze aus)", same, "gespeichert %s -> geladen '%s'" % [str(d.get("kleidung", {})), cl2.wear_code()])
	var cl3 = CL.new()
	cl3.restore({})
	check("aelterer Spielstand ohne Feld: nichts besessen, nichts an", cl3.owned.is_empty() and cl3.wear_code() == "")
	finish()
