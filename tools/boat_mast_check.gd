extends SceneTree

## T244: Mast (und Baum) halbtransparent 0,35, solange der LOKALE Spieler im Segelboot sitzt; Segeltuch deckend; Stand daneben deckend.
## Aufruf ueber tools/boat_mast_check.sh. Teil "solo" (xvfb, Vulkan): Einstieg/Ausstieg per E (Input.parse_input_event), Deckkraftwerte,
## Pixelprobe Sitz-Bild (Mast halbtransparent gegen deckend im Pruefstand gegen ausgeblendet), Renders t244_sitz.png / t244_daneben.png.
## Teil "coop" (kopflos, echter Hub): Anna und Ben, zwei Segelboote, Anna sitzt in Boot 1. Die Deckkraft wird direkt am Material gelesen
## (nicht ueber eine neue Funktion), damit dieselbe Pruefung am alten Stand laeuft (Gegenprobe).
var fails := 0
var w
var bo: Boats

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key_e(world_ = null) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_E
	ev.keycode = KEY_E
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	var up: InputEventKey = ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()

## Bilder (process_frame) bis cond() wahr ist; -1 nach 60 Bildern. Unter llvmpipe ist die Wanduhr ~0,5 s je Bild und sagt nichts.
func frames_until(cond: Callable) -> int:
	for i in 61:
		if cond.call():
			return i
		await process_frame
	return -1

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

## Rigg-Teil: Mast = Quader 0,09 x 3,0 x 0,09, Baum = 0,06 x 0,06 x 1,5, Tuch = Knoten "Cloth" (Form, nicht Name: Gegenprobe am alten Stand).
static func rig_part(b: Boats, uid: int, part: String) -> MeshInstance3D:
	if not b._nodes.has(uid):
		return null
	var rig := (b._nodes[uid] as Node3D).get_node_or_null("Sail")
	if rig == null:
		return null
	for c in rig.get_children():
		if not c is MeshInstance3D:
			continue
		if part == "Cloth" and c.name == "Cloth":
			return c
		if c.mesh is BoxMesh:
			var s: Vector3 = (c.mesh as BoxMesh).size
			if part == "Mast" and s.is_equal_approx(Vector3(0.09, 3.0, 0.09)):
				return c
			if part == "Boom" and s.is_equal_approx(Vector3(0.06, 0.06, 1.5)):
				return c
	return null

## Deckkraft wie gezeichnet: Alpha nur, wenn das Material transparent zeichnet. -1 = Teil fehlt.
static func alpha_of(b: Boats, uid: int, part: String) -> float:
	var mi := rig_part(b, uid, part)
	if mi == null:
		return -1.0
	var m := mi.material_override as StandardMaterial3D
	return m.albedo_color.a if m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED else 1.0

## Ufer wie boat_check: Land >= 1 m ueber Wasser, 4 m daneben Wasser > 1 m, 14 und 24 m weiter > 2 m.
func find_shore() -> Array:
	var f: HeightField = w.terrain
	for gx in range(-480, 481, 4):
		for gz in range(-480, 481, 4):
			var x := float(gx)
			var z := float(gz)
			if bo.depth_at(x, z) > -1.0 or bo.depth_at(x, z) < -3.0 or f.height_at(x, z) < f.water_level + 1.0:
				continue
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				if bo.depth_at(x + d.x * 4.0, z + d.y * 4.0) > 1.0 and bo.depth_at(x + d.x * 14.0, z + d.y * 14.0) > 2.0 and bo.depth_at(x + d.x * 24.0, z + d.y * 24.0) > 2.0:
					return [Vector2(x, z), d]
	return []

## Segelboot ueber den Baumodus absetzen (wie im Spiel), Segel dazu (wie rig_sail), Knoten neu bauen.
func sail_boat(at: Vector2) -> int:
	var f: HeightField = w.terrain
	w.inventory.add(&"wood", 30)
	w.inventory.add(&"fiber", 10)
	w.builder.funde[&"verwitterte_karte"] = true
	var uid: int = w.builder.place(&"boat", Vector3(at.x, f.height_at(at.x, at.y), at.y), 0)
	print("INFO Boot bei %s: uid %d, Meldung '%s'" % [str(at), uid, w.builder.message])
	if uid >= 0:   # im Hub-Betrieb beginnt der Zaehler bei 0
		bo.sails[uid] = true
		bo.restore(bo.to_array(), bo.carried)
	return uid

func face(p: PlayerController, target: Vector3) -> void:
	var d := target - p.global_position
	p.yaw = atan2(-d.x, -d.z)
	p.rotation.y = p.yaw

func lum(c: Color) -> float:
	return (0.299 * c.r + 0.587 * c.g + 0.114 * c.b) * 255.0

func solo() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	bo = w.boats
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.finds.visible = false
	var p: PlayerController = w.player
	var sh := find_shore()
	check("Ufer gefunden", not sh.is_empty(), str(sh))
	if sh.is_empty():
		return
	var shore: Vector2 = sh[0]
	var dir: Vector2 = sh[1]
	p.place_at(shore.x - dir.x * 2.0, shore.y - dir.y * 2.0)
	var uid := sail_boat(shore)
	check("Segelboot abgesetzt, Mast und Tuch vorhanden", uid > 0 and rig_part(bo, uid, "Mast") != null and rig_part(bo, uid, "Cloth") != null, "uid %d, %s" % [uid, w.builder.message])
	var bp: Vector3 = bo.by_uid(uid)["pos"]
	# Stand daneben (2 m), Blick aufs Boot
	p.place_at(bp.x - dir.x * 2.0, bp.z - dir.y * 2.0)
	face(p, bp)
	await frames(5)
	var a_side := alpha_of(bo, uid, "Mast")
	print("METRIC t244 daneben %.2f m: Mast %.2f, Tuch %.2f" % [Vector2(p.global_position.x - bp.x, p.global_position.z - bp.z).length(), a_side, alpha_of(bo, uid, "Cloth")])
	check("Stand daneben (2 m): Mast deckend 1,0", is_equal_approx(a_side, 1.0), "%.2f" % a_side)
	w._hud_layer.visible = false
	(await shot()).save_png("res://renders/t244_daneben.png")
	w._hud_layer.visible = true
	# Einsteigen per E
	key_e()
	var f_in := await frames_until(func(): return p.riding == uid and absf(alpha_of(bo, uid, "Mast") - 0.35) <= 0.02)
	var a_sit := alpha_of(bo, uid, "Mast")
	var a_boom := alpha_of(bo, uid, "Boom")
	var a_cloth := alpha_of(bo, uid, "Cloth")
	print("METRIC t244 sitz: riding %d, Mast %.3f, Baum %.3f, Tuch %.3f (nach %d Bildern)" % [p.riding, a_sit, a_boom, a_cloth, f_in])
	check("Einsteigen: Mast 0,35 innerhalb 0,1 s (<= 6 Bilder bei 60 Hz)", f_in >= 0 and f_in <= 6, "%d Bilder" % f_in)
	check("E steigt ein", p.riding == uid, "riding %d" % p.riding)
	check("Sitz: Mast 0,35 +-0,02", absf(a_sit - 0.35) <= 0.02, "%.3f" % a_sit)
	check("Sitz: Segeltuch 1,0", is_equal_approx(a_cloth, 1.0), "%.3f" % a_cloth)
	var mast := rig_part(bo, uid, "Mast")
	check("Sitz: Mast ohne Schattenwurf, weiter beleuchtet", mast != null and mast.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF and (mast.material_override as StandardMaterial3D).shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED, "")
	# Pixelprobe Sitz-Bild: Blick zum Mast (Bug), leicht nach unten, damit hinter dem unteren Mast Meer liegt
	var mp: Vector3 = mast.global_position
	face(p, mp)
	p.pitch = -0.12
	p.camera.rotation.x = p.pitch
	w._hud_layer.visible = false
	w.hand.visible = false
	await physics_frame
	await physics_frame
	bo.set_process(false)   # kein Schaukeln zwischen den Aufnahmen (Deckkraft bleibt wie gesetzt)
	p.set_physics_process(false)
	for nn in [w.ponies, w.wildlife, w.creatures]:
		nn.process_mode = Node.PROCESS_MODE_DISABLED
	for m in [w.vegetation.grass_material, w.vegetation.tree_material]:
		(m as ShaderMaterial).set_shader_parameter("time_override", 0.0)
	var img_sit := await shot()
	var mat := mast.material_override as StandardMaterial3D
	var keep_t := mat.transparency
	var keep_a := mat.albedo_color.a
	mat.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED   # Pruefstand: derselbe Blick mit deckendem Mast
	mat.albedo_color.a = 1.0
	var img_opaque := await shot()
	mast.visible = false   # und ohne Mast (Kontur)
	var img_none := await shot()
	mast.visible = true
	mat.transparency = keep_t
	mat.albedo_color.a = keep_a
	var img_sit2 := await shot()
	img_sit.save_png("res://renders/t244_sitz.png")
	img_opaque.save_png("res://renders/t244_sitz_deckend.png")
	var contour := 0
	var sky_gap := 0
	var gap := 0
	var strong := 0
	var noise := 0
	var gains: Array[float] = []
	var sea_gains: Array[float] = []
	var horizon := 0
	for y in range(0, img_sit.get_height(), 2):
		for x in range(0, img_sit.get_width(), 2):
			var o := img_opaque.get_pixel(x, y)
			var n := img_none.get_pixel(x, y)
			var s := img_sit.get_pixel(x, y)
			var s2 := img_sit2.get_pixel(x, y)
			if absf(s.r - s2.r) + absf(s.g - s2.g) + absf(s.b - s2.b) > 0.02:
				noise += 1
			if absf(o.r - n.r) + absf(o.g - n.g) + absf(o.b - n.b) <= 0.06:
				continue   # nicht in der Mastkontur
			contour += 4   # Raster 2 px
			# Luecke = der Mast traegt nichts bei, obwohl er sich vom Hintergrund deutlich abhebt (> 0,3; brauner Mast vor brauner Bank
			# ergibt halbtransparent zu Recht fast nichts). Himmel = Hintergrund hell-blaeulich in der oberen Bildhaelfte.
			var contrast := absf(o.r - n.r) + absf(o.g - n.g) + absf(o.b - n.b)
			if contrast > 0.3:
				strong += 4
				if absf(s.r - n.r) + absf(s.g - n.g) + absf(s.b - n.b) <= 0.02:
					gap += 4
					if n.b > n.r and lum(n) > 150.0 and y < img_sit.get_height() / 2:
						sky_gap += 4
			var g := lum(s) - lum(o)
			gains.append(g)
			if n.b > n.r + 0.05 and lum(n) < 200.0:   # dahinter Meer (blaeulich, nicht Himmelsweiss)
				sea_gains.append(g)
				horizon = maxi(horizon, y)
	gains.sort()
	sea_gains.sort()
	var med := gains[gains.size() / 2] if not gains.is_empty() else 0.0
	var sea_med := sea_gains[sea_gains.size() / 2] if not sea_gains.is_empty() else 0.0
	var sea_max := sea_gains[-1] if not sea_gains.is_empty() else 0.0
	print("METRIC t244 Sitz-Bild: Mastkontur %d px, davon vor Meer %d Probe-Punkte; Helligkeit halbtransparent minus deckend: Median %.1f, vor Meer Median %.1f / max %.1f Stufen; kontrastreich %d px, davon ohne Beitrag (Luecke) %d, davon Himmel %d; Rauschen %d" % [contour, sea_gains.size(), med, sea_med, sea_max, strong, gap, sky_gap, noise])
	check("Sitz-Bild: Mast sichtbar (>= 200 Pixel)", contour >= 200, "%d" % contour)
	check("Sitz-Bild: Punkt durch den Mast aufs Meer >= 15 Stufen heller als deckend (Median vor Meer)", sea_gains.size() >= 20 and sea_med >= 15.0, "%d Punkte, Median %.1f" % [sea_gains.size(), sea_med])
	check("Sitz-Bild: 0 Pixel Himmel innerhalb der Mastkontur, Luecken ohne Himmel <= 0,1 %% (Kantenglaettung), >= 1000 kontrastreiche Pixel geprueft", sky_gap == 0 and gap * 1000 <= strong and strong >= 1000, "Luecke %d, Himmel %d, geprueft %d" % [gap, sky_gap, strong])
	check("Sitz-Bild: Messung ruhig (Rauschen < 50 Probe-Punkte)", noise < 50, "%d" % noise)
	bo.set_process(true)
	p.set_physics_process(true)
	for nn in [w.ponies, w.wildlife, w.creatures]:
		nn.process_mode = Node.PROCESS_MODE_INHERIT
	w._hud_layer.visible = true
	w.hand.visible = true
	# Aussteigen per E (zurueck ans Ufer: das Boot liegt am Ufer, Ausstieg moeglich)
	key_e()
	var f_out := await frames_until(func(): return p.riding < 0 and is_equal_approx(alpha_of(bo, uid, "Mast"), 1.0))
	print("METRIC t244 aussteigen: riding %d, Mast %.2f nach %d Bildern" % [p.riding, alpha_of(bo, uid, "Mast"), f_out])
	check("E steigt aus", p.riding < 0, "riding %d" % p.riding)
	check("Aussteigen: Mast 1,0 innerhalb 0,1 s (<= 6 Bilder bei 60 Hz)", f_out >= 0 and f_out <= 6, "%d Bilder" % f_out)
	# Stand daneben nach dem Aussteigen, dann wieder einsteigen
	bp = bo.by_uid(uid)["pos"]
	p.place_at(bp.x - dir.x * 2.0, bp.z - dir.y * 2.0)
	face(p, bp)
	await frames(3)
	check("nach dem Aussteigen daneben (2 m): Mast 1,0", is_equal_approx(alpha_of(bo, uid, "Mast"), 1.0), "%.2f" % alpha_of(bo, uid, "Mast"))
	key_e()
	await process_frame
	await process_frame
	var a_re := alpha_of(bo, uid, "Mast")
	print("METRIC t244 erneut eingestiegen: riding %d, Mast %.3f" % [p.riding, a_re])
	check("erneutes Einsteigen: wieder 0,35", p.riding == uid and absf(a_re - 0.35) <= 0.02, "%.3f" % a_re)
	# Grenzfall: Segmentwechsel/Neuaufbau der Knoten (restore) waehrend man sitzt - der neue Knoten muss den Zustand behalten
	bo.restore(bo.to_array(), bo.carried)
	await process_frame
	var a_rb := alpha_of(bo, uid, "Mast")
	print("METRIC t244 Knoten neu gebaut im Sitzen: Mast %.3f" % a_rb)
	check("Grenzfall Knoten neu gebaut (restore) im Sitzen: Mast weiter 0,35", absf(a_rb - 0.35) <= 0.02, "%.3f" % a_rb)

var base_args: PackedStringArray

func join(who: String, pid: String) -> Node:
	var ww = load("res://scenes/world.tscn").instantiate()
	ww.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(ww)
	if not await ToolGuard.await_world(self, ww):
		return null
	return ww

func coop() -> void:
	base_args = OS.get_cmdline_user_args()
	var a = await join("Anna", "aaaa1111")
	var b = await join("Ben", "bbbb2222")
	if a == null or b == null:
		return
	await create_timer(1.0).timeout
	check("Koop: beide am Hub", a.hub != null and b.hub != null and a.hub.online and b.hub.online, "")
	w = a
	bo = a.boats
	var sh := find_shore()
	if sh.is_empty():
		check("Koop: Ufer gefunden", false, "")
		return
	var shore: Vector2 = sh[0]
	var dir: Vector2 = sh[1]
	var side := Vector2(-dir.y, dir.x)
	a.player.place_at(shore.x - dir.x * 2.0, shore.y - dir.y * 2.0)
	var u1 := sail_boat(shore)
	var u2 := sail_boat(shore + side * 8.0)
	print("INFO Anna Boote %s, Knoten %s, Segel %s" % [str(a.boats.boats.map(func(e): return e["uid"])), str(a.boats._nodes.keys()), str(a.boats.sails.keys())])
	check("Koop: Anna setzt zwei Segelboote", u1 >= 0 and u2 >= 0 and u1 != u2 and rig_part(a.boats, u1, "Mast") != null and rig_part(a.boats, u2, "Mast") != null, "%d / %d" % [u1, u2])
	# Ben setzt in SEINER Welt ein eigenes Segelboot - Boote gehen nicht ueber den Hub, im Hub-Betrieb beginnt sein Zaehler auch
	# bei 0: gleiche uid wie Annas Boot 1. Grenzfall: ein Zustand, der an der uid statt am lokalen Spieler haengt, wuerde Bens Mast mit ausblenden.
	w = b
	bo = b.boats
	b.player.place_at(shore.x - dir.x * 2.0, shore.y - dir.y * 2.0)
	var ub := sail_boat(shore)   # dieselbe Uferstelle: Bens Welt ist eine eigene, Annas Boote gibt es dort nicht
	w = a
	bo = a.boats
	# Ben steht danach 30 m landeinwaerts mit dem Ruecken zum Wasser
	b.player.place_at(shore.x - dir.x * 30.0, shore.y - dir.y * 30.0)
	b.player.yaw = atan2(dir.x, dir.y)
	b.player.rotation.y = b.player.yaw
	var bp: Vector3 = a.boats.by_uid(u1)["pos"]
	a.player.place_at(bp.x - dir.x * 1.5, bp.z - dir.y * 1.5)
	face(a.player, bp)
	await create_timer(1.5).timeout   # Hub verteilt Module
	b.process_mode = Node.PROCESS_MODE_DISABLED   # E geht im selben Prozess an beide Welten; Bens Welt wuerde die Taste zuerst verbrauchen
	key_e()
	await process_frame
	await process_frame
	b.process_mode = Node.PROCESS_MODE_INHERIT
	await create_timer(0.5).timeout
	var a1 := alpha_of(a.boats, u1, "Mast")
	var a2 := alpha_of(a.boats, u2, "Mast")
	var b1 := alpha_of(b.boats, u1, "Mast")
	var b2 := alpha_of(b.boats, u2, "Mast")
	print("METRIC t244 koop: Anna riding %d, Ben riding %d; Anna sieht Boot1 %.2f Boot2 %.2f; Ben kennt Boote %s, sieht Boot1 %.2f Boot2 %.2f (-1 = kein Boot/Mast bei Ben)" % [a.player.riding, b.player.riding, a1, a2, str(b.boats.boats.map(func(e): return e["uid"])), b1, b2])
	check("Koop: Anna sitzt in Boot 1, Ben in keinem", a.player.riding == u1 and b.player.riding < 0, "")
	check("Koop: Anna sieht Boot 1 Mast 0,35, Boot 2 Mast 1,0", absf(a1 - 0.35) <= 0.02 and is_equal_approx(a2, 1.0), "%.2f / %.2f" % [a1, a2])
	var bb := alpha_of(b.boats, ub, "Mast")
	print("METRIC t244 koop: Bens eigenes Segelboot uid %d (Annas Boot 1 uid %d): Mast %.2f" % [ub, u1, bb])
	check("Koop: Bens eigenes Segelboot mit derselben uid wie Annas Boot 1 bleibt deckend (Zustand lokal je Spieler)", ub == u1 and is_equal_approx(bb, 1.0), "uid %d/%d, %.2f" % [ub, u1, bb])
	print("INFO t244 koop: Ben kennt Annas Boote nicht (%d Boote bei Ben, nur sein eigenes) - Boote gehen nicht ueber den Hub; 'B sieht Boot 1 deckend' ist so nicht pruefbar" % b.boats.boats.size())

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	await process_frame
	if "--coop" in OS.get_cmdline_user_args():
		await coop()
	else:
		await solo()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
