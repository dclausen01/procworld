extends SceneTree

## T226: Flugdrachen bauen - der Geist zeigt den echten Deltafluegel (nicht die alten Rezept-Quader), nach dem Bau liegt der Drachen SICHTBAR vor dem
## Spieler (nicht still im Gepaeck), Shift+E nimmt ihn auf, nur einer. Echter Weg: B (Baumodus), Linksklick (InputEventMouseButton), Shift+E (InputEventKey),
## Physik und Bilder laufen. Die Auswahl des Bauteils setzt die Pruefung direkt (builder.select), sie ist nicht Gegenstand.
## Sichtbar = Bildflaeche des Drachens im Sichtfeld der Spielerkamera: eigener SubViewport ohne HUD, gleiche Kamera (Lage, fov), nur die Ebene des Drachens.
## Nutzt nur Schnittstellen, die es schon im Stand 2915 gab - die Gegenprobe laeuft unveraendert dort.
var fails := 0
var w: Node
var p: PlayerController
var g: Glider
var b: Builder
var t: HeightField
var log := []

const MARK := 1 << 19
const BUILT_MSG := "Flugdrachen liegt vor dir — Shift+E nimmt ihn auf"

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func key(code: Key, down: bool, shift := false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	e.shift_pressed = shift
	Input.parse_input_event(e)
	Input.flush_buffered_events()

func click_left() -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		e.position = Vector2(640, 360)
		e.global_position = Vector2(640, 360)
		Input.parse_input_event(e)
		Input.flush_buffered_events()

## Alle Gittermodelle unter n (rekursiv).
static func meshes(n: Node) -> Array:
	return n.find_children("*", "MeshInstance3D", true, false) if n != null else []

## Anzahl Quader des alten Bretts (3,2 x 0,1 x 1,4) unter n.
static func old_board(n: Node) -> int:
	var k := 0
	for mi: MeshInstance3D in meshes(n):
		if mi.mesh != null and mi.mesh.get_aabb().size.distance_to(Vector3(3.2, 0.1, 1.4)) < 0.06:
			k += 1
	return k

static func set_layers(n: Node, mask: int) -> void:
	if n is VisualInstance3D:
		(n as VisualInstance3D).layers = mask
	for c in n.get_children():
		set_layers(c, mask)

## Bildflaeche (px, 1280x720) der Drachen-Knoten im Sichtfeld der Spielerkamera, ohne HUD, ohne Gelaende.
func glider_px() -> int:
	set_layers(g, MARK)
	var vp := SubViewport.new()
	vp.size = Vector2i(1280, 720)
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var cam := Camera3D.new()
	cam.cull_mask = MARK
	cam.fov = p.camera.fov
	cam.near = p.camera.near
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color.WHITE
	cam.environment = env
	vp.add_child(cam)
	cam.global_transform = p.camera.global_transform
	cam.make_current()
	await frames(4)
	var img := vp.get_texture().get_image()
	vp.queue_free()
	p.camera.make_current()
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.r + c.g + c.b > 0.06:
				n += 1
	return n

## Gegenprobe der Probe: ein Kasten 2 m vor der Kamera auf derselben Ebene muss Flaeche geben.
func probe_px() -> int:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1, 1, 0.2)
	mi.mesh = bm
	g.add_child(mi)
	mi.global_position = p.camera.global_position - p.camera.global_transform.basis.z * 4.0
	var n := await glider_px()
	mi.free()
	return n

func drops_in_world() -> Array:
	# jeder Drachen-Knoten in der Welt ausser dem Flugmodell (Name egal: ein neu erzeugter heisst neben einem noch nicht freigegebenen anders)
	return g.get_children().filter(func(c): return c is Node3D and not c.is_queued_for_deletion() and String(c.name) != "FlightWing" and (String(c.name) == "DeltaWing" or c.find_child("DeltaWing", true, false) != null))

func flat_spot(from: Vector2) -> Vector3:
	var r := 0.0
	while r < 600.0:
		for k in 24:
			var q := from + Vector2.from_angle(TAU * k / 24.0) * r
			var h := t.height_at(q.x, q.y)
			if h > t.water_level + 2.0:
				var ok := true
				for d in [Vector2(4, 0), Vector2(-4, 0), Vector2(0, 4), Vector2(0, -4), Vector2(3, 3), Vector2(-3, -3), Vector2(3, -3), Vector2(-3, 3)]:
					if absf(t.height_at(q.x + d.x, q.y + d.y) - h) > 0.3 or t.lake_id_at(q.x + d.x, q.y + d.y) >= 0:
						ok = false
				if ok and t.lake_id_at(q.x, q.y) < 0:
					return Vector3(q.x, h, q.y)
		r += 8.0
	return Vector3.INF

func _initialize() -> void:
	ToolGuard.watch(self, 500.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	for i in 5:
		await process_frame
	p = w.player
	g = w.glider
	b = w.builder
	t = w.terrain
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)
	for pn in w.ponies.list:
		pn["pos"] = Vector3(1e5, 0, 1e5)
	g.notice.connect(func(s): log.append(s))
	b.notice.connect(func(s): log.append(s))
	var inv: Inventory = w.inventory
	var spot := flat_spot(t.find_spawn())
	check("ebener, trockener Platz gefunden", spot != Vector3.INF, str(spot))
	p.place_at(spot.x, spot.z)
	p.yaw = 0.7
	p.rotation.y = p.yaw
	p.pitch = -0.45
	p.camera.rotation.x = p.pitch
	w.pois.funde[&"verwitterter_plan"] = true
	inv.items = {&"wood": 20, &"fiber": 20, &"resin": 10}
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	await frames(3)
	key(KEY_B, true)
	key(KEY_B, false)
	await frames(2)
	b.select(&"glider")
	await frames(4)

	# ---------------- Geist
	var gh: Node3D = b._ghost
	var wing: Node = gh.find_child("DeltaWing", true, false) if gh != null else null
	var span := -1.0
	var length := -1.0
	if wing != null:
		var sail := wing.find_child("Sail", true, false) as MeshInstance3D
		if sail != null:
			span = sail.mesh.get_aabb().size.x
			length = sail.mesh.get_aabb().size.z
	var boards := old_board(gh)
	var gh_dist := Vector2(gh.global_position.x - p.global_position.x, gh.global_position.z - p.global_position.z).length() if gh != null else -1.0
	print("METRIC Geist: Baumodus %s, Geist %s sichtbar %s, DeltaWing %s, Spannweite %.2f m, Laenge %.2f m, alte Brett-Quader %d, %.2f m vor dem Spieler" % [
		str(b.active), str(gh != null), str(gh != null and gh.visible), str(wing != null), span, length, boards, gh_dist])
	check("Geist zeigt den echten Drachen: DeltaWing, Spannweite 3,20 m +-0,05, Laenge 2,40 m +-0,05", wing != null and absf(span - 3.2) <= 0.05 and absf(length - 2.4) <= 0.05, "%.2f / %.2f m" % [span, length])
	check("Geist: 0 Quader des alten Bretts (3,2 x 0,1 x 1,4)", gh != null and boards == 0, "%d" % boards)

	# ---------------- Bauen per Linksklick
	var probe := await probe_px()
	check("Probe sieht: Kasten 4 m vor der Kamera gibt Flaeche (>= 3000 px)", probe >= 3000, "%d px" % probe)
	var before := inv.items.duplicate()
	log.clear()
	var t0 := Time.get_ticks_msec()
	click_left()
	var waited := 0.0
	while drops_in_world().is_empty() and waited < 0.5:
		await process_frame
		waited = (Time.get_ticks_msec() - t0) / 1000.0
	var drops := drops_in_world()
	var d_dist := -1.0
	var nose_dot := -2.0
	if drops.size() == 1:
		var dn: Node3D = drops[0]
		var to_d := Vector2(dn.global_position.x - p.global_position.x, dn.global_position.z - p.global_position.z)
		d_dist = to_d.length()
		var nose := -dn.global_transform.basis.z   # Nase = -Z des Modells
		nose_dot = Vector2(nose.x, nose.z).normalized().dot(to_d.normalized())
	await frames(2)
	var px := await glider_px()
	var on_ground := drops.size() == 1 and absf((drops[0] as Node3D).global_position.y - t.height_at((drops[0] as Node3D).global_position.x, (drops[0] as Node3D).global_position.z)) < 0.05
	print("METRIC Bau: nach %.2f s liegend %d, Abstand %.2f m, Nase vom Spieler weg (cos) %.3f, am Boden %s, Bildflaeche %d px, Gepaeck drachen %d, Holz %d -> %d, Meldungen %s" % [
		waited, drops.size(), d_dist, nose_dot, str(on_ground), px, inv.count(&"drachen"), int(before.get(&"wood", 0)), inv.count(&"wood"), str(log)])
	check("Bauen: binnen 0,5 s 1 liegender Drachen in <= 3 m, am Boden", drops.size() == 1 and waited <= 0.5 and d_dist <= 3.0 and on_ground, "%d, %.2f m, %.2f s" % [drops.size(), d_dist, waited])
	check("Bauen: im Sichtfeld >= 3000 px (nicht unsichtbar)", px >= 3000, "%d px" % px)
	check("Bauen: Gepaeck drachen 0 (nicht doppelt), Kosten 6 Holz abgezogen", inv.count(&"drachen") == 0 and inv.count(&"wood") == int(before[&"wood"]) - 6, "drachen %d, Holz %d" % [inv.count(&"drachen"), inv.count(&"wood")])
	check("Nase vom Spieler weg (cos >= 0,99)", nose_dot >= 0.99, "%.3f" % nose_dot)
	check("Meldung '%s'" % BUILT_MSG, BUILT_MSG in log, str(log))

	# ---------------- Grenzfall: ein liegender Drachen in der Naehe -> kein zweiter
	var wood1 := inv.count(&"wood")
	log.clear()
	click_left()
	await frames(3)
	print("METRIC zweiter Bau bei liegendem Drachen: liegend %d, Holz %d -> %d, Meldung '%s'" % [drops_in_world().size(), wood1, inv.count(&"wood"), b.message])
	check("Liegt einer in der Naehe: zweiter Bau abgelehnt ('schon einen'), 0 zusaetzliche, nichts abgezogen", drops_in_world().size() == drops.size() and inv.count(&"wood") == wood1 and "schon einen" in b.message, b.message)

	# ---------------- Spielstand: Lage und Drehung bleiben
	if drops.size() == 1:
		var dn0: Node3D = drops[0]
		var y0 := dn0.rotation.y
		var pos0 := dn0.global_position
		var sd: Dictionary = w.pois.to_dict()
		w.pois.restore(sd, [])
		w.pois.funde[&"verwitterter_plan"] = true   # restore leert die Funde (Liste leer uebergeben)
		g.respawn_drops()
		await frames(2)
		var dr := drops_in_world()
		var same := dr.size() == 1 and (dr[0] as Node3D).global_position.distance_to(pos0) < 0.02 and absf(angle_difference((dr[0] as Node3D).rotation.y, y0)) < 0.01
		print("METRIC Spielstand %s -> liegend %d, Drehung %.3f -> %.3f rad" % [str(sd.get("gliders")), dr.size(), y0, (dr[0] as Node3D).rotation.y if dr.size() == 1 else -9.0])
		check("Nach Spielstand liegt der Drachen gleich (Ort < 0,02 m, Drehung < 0,01 rad)", same, str(sd.get("gliders")))

	# ---------------- Shift+E in Reichweite
	key(KEY_B, true)
	key(KEY_B, false)   # Baumodus aus
	await frames(4)
	log.clear()
	key(KEY_SHIFT, true)
	key(KEY_E, true, true)
	key(KEY_E, false, true)
	key(KEY_SHIFT, false)
	await frames(4)
	var rest := drops_in_world().size()
	print("METRIC Shift+E: Gepaeck drachen %d, liegend %d, Liste %d, Meldungen %s" % [inv.count(&"drachen"), rest, w.pois.glider_drops.size(), str(log)])
	check("Shift+E: Drachen im Gepaeck, liegender verschwindet (0 Reste)", inv.count(&"drachen") == 1 and rest == 0 and w.pois.glider_drops.is_empty(), "drachen %d, liegend %d" % [inv.count(&"drachen"), rest])

	# ---------------- Zweiter Bau bei getragenem Drachen
	key(KEY_B, true)
	key(KEY_B, false)
	await frames(2)
	b.select(&"glider")
	await frames(3)
	var wood2 := inv.count(&"wood")
	click_left()
	await frames(3)
	print("METRIC zweiter Bau mit Drachen im Gepaeck: liegend %d, Gepaeck %d, Holz %d -> %d, Meldung '%s'" % [drops_in_world().size(), inv.count(&"drachen"), wood2, inv.count(&"wood"), b.message])
	check("Getragener Drachen: zweiter Bau abgelehnt, 0 zusaetzliche Drachen, nichts abgezogen", drops_in_world().is_empty() and inv.count(&"drachen") == 1 and inv.count(&"wood") == wood2 and "schon einen" in b.message, b.message)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
