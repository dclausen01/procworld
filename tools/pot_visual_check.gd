extends SceneTree

## T372: Topf auf dem Feuer sichtbar: Sitz, Flamme, Fuellstand, Dampf, Blubbern, Fortschrittsring, vier Hinweise. Bilder unter renders/t372_*.png.
## Gemessen wird in der echten Welt am gesetzten Modul (HUD und Kaminrauch aus). Pixelzahlen = Bildunterschied > 0,06 in einem Kanal.
## Ohne Zugriff auf Klassen, die es am alten Stand nicht gibt (Gegenprobe soll rot melden, nicht abstuerzen).

const H_EMPTY := "Topf leer - Zutaten: Wasser, Pilz, Honig\nKochen: Tab, Verarbeiten"
const H_FULL := "Noch 3 Eintopf im Topf — E nimmt ihn heraus"
const H_OFF := "Feuer ist aus - Topf steht bereit"

var fails := 0
var w: Node
var b: Builder
var inv: Inventory
var cam: Camera3D
var img_size := Vector2.ZERO   ## Groesse der aufgenommenen Bilder
var backdrop: MeshInstance3D   ## neutrale Rueckwand: Wolken und Gras dahinter wuerden die Pixelzahlen verfaelschen

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

static func differs(a: Color, c: Color) -> bool:
	return absf(a.r - c.r) > 0.06 or absf(a.g - c.g) > 0.06 or absf(a.b - c.b) > 0.06

static func diff(a: Image, c: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if differs(a.get_pixel(x, y), c.get_pixel(x, y)):
				n += 1
	return n

## Pixel, die verschwinden, wenn `node` ausgeblendet wird.
func mask(node: Node3D) -> Dictionary:
	var out := {}
	if node == null:
		return out
	var was := node.visible
	node.visible = true
	var a := await shot()
	node.visible = false
	var c := await shot()
	node.visible = was
	for y in a.get_height():
		for x in a.get_width():
			if differs(a.get_pixel(x, y), c.get_pixel(x, y)):
				out[Vector2i(x, y)] = true
	return out

static func yellow(c: Color) -> bool:
	return c.r > 0.75 and c.g > 0.55 and c.r - c.b > 0.30   # der Farbfilter des Bildes hellt das Ringgelb auf

static func count_yellow(a: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			if yellow(a.get_pixel(x, y)):
				n += 1
	return n

func aim_cam(eye: Vector3, target: Vector3, ortho := 0.0) -> void:
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL if ortho > 0.0 else Camera3D.PROJECTION_PERSPECTIVE
	cam.size = ortho if ortho > 0.0 else 1.0
	cam.look_at_from_position(eye, target, Vector3.UP)
	cam.current = true

var _hidden: Array[Node3D] = []
var floor_plane: MeshInstance3D

## Messbuehne: alles ausser den Bauteilen ausblenden (Meer, Wolken, Gras bewegen sich und verfaelschen Pixelzahlen), neutraler Boden darunter.
func stage(on: bool, ground := Vector3.ZERO) -> void:
	if not on:
		for n in _hidden:
			n.visible = true
		_hidden.clear()
		floor_plane.visible = false
		if backdrop != null:
			backdrop.visible = false
		return
	for n in w.get_children():
		if n is Node3D and n != b and n != cam and n != backdrop and n != floor_plane and not n is Light3D and (n as Node3D).visible:
			(n as Node3D).visible = false
			_hidden.append(n)
	if floor_plane == null:
		floor_plane = MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(40, 40)
		floor_plane.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.22, 0.28, 0.22)
		floor_plane.material_override = m
		w.add_child(floor_plane)
	floor_plane.global_position = ground + Vector3(0, -0.02, 0)
	floor_plane.visible = true

func put_backdrop(at: Vector3) -> void:
	if backdrop == null:
		backdrop = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(4, 3)
		backdrop.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Color(0.18, 0.24, 0.34)
		backdrop.material_override = m
		w.add_child(backdrop)
	backdrop.global_position = at + Vector3(0, 0.6, -0.9)
	backdrop.visible = true

## Unterschied nur auf den Pixeln der Maske.
static func diff_in(a: Image, c: Image, m: Dictionary) -> int:
	var n := 0
	for k: Vector2i in m:
		if differs(a.get_pixel(k.x, k.y), c.get_pixel(k.x, k.y)):
			n += 1
	return n

## Bildrechteck zwischen zwei Weltpunkten (links unten, rechts oben). unproject_position rechnet in der Spielaufloesung, das Bild ist kleiner.
func rect(p0: Vector3, p1: Vector3) -> Rect2i:
	var k := img_size / root.get_visible_rect().size
	var a := cam.unproject_position(p0) * k
	var c := cam.unproject_position(p1) * k
	return Rect2i(Vector2i(int(minf(a.x, c.x)), int(minf(a.y, c.y))), Vector2i(int(absf(c.x - a.x)), int(absf(c.y - a.y)))).intersection(Rect2i(Vector2i.ZERO, Vector2i(img_size)))

## Ebenster trockener Platz (13 Punkte im Umkreis von 6 m): der erste unter 0,4 m Abweichung, sonst der beste bis 900 m. Frueher fiel die Suche
## auf den Startpunkt zurueck - seit der am Hang liegt, stand das Feuer dort schief.
func flat_site(from: Vector2) -> Vector2:
	var f: HeightField = w.terrain
	var best := from
	var best_d := INF
	var r := 0.0
	while r <= 900.0:
		var steps := maxi(1, int(r / 6.0) * 2)
		for k in steps:
			var p := (from + Vector2.from_angle(TAU * k / steps) * r).snappedf(4.0)
			var h: float = f.height_at(p.x, p.y)
			if h <= f.water_level + 1.5:
				continue
			var d := 0.0
			for g: Vector2 in [Vector2(-6, -6), Vector2(0, -6), Vector2(6, -6), Vector2(-6, 0), Vector2(6, 0), Vector2(-6, 6), Vector2(0, 6), Vector2(6, 6), Vector2(0, 2), Vector2(0, -2), Vector2(2, 0), Vector2(-2, 0)]:
				d = maxf(d, absf(f.height_at(p.x + g.x, p.y + g.y) - h))
			if d < best_d:
				best_d = d
				best = p
			if d <= 0.4:
				return p
		r += 6.0
	print("INFO ebenster Platz: %.2f m Abweichung" % best_d)
	return best

func node_of(uid: int) -> Node3D:
	return b._nodes.get(uid)

func view_of(uid: int) -> Node3D:
	var n := node_of(uid)
	return n.get_node_or_null("PotView") as Node3D if n != null else null

func part(uid: int, name: String) -> Node3D:
	var v := view_of(uid)
	return v.get_node_or_null(name) as Node3D if v != null else null

func hint_of(uid: int) -> String:
	var l := part(uid, "PotHint") as Label3D
	return l.text if l != null and l.visible else ""

## Zustand setzen und die Anzeige nachziehen; danach friert die Anzeige ein, damit einzelne Teile ausgeblendet werden koennen.
func apply(pot: Dictionary, n: int) -> void:
	w.cooking.set_process(true)
	w.cooking.set_content(pot, n)
	await frames(4)
	w.cooking.set_process(false)

func show_hint(uid: int, on: bool) -> void:
	var l := part(uid, "PotHint")
	if l != null:
		l.visible = on

func _initialize() -> void:
	ToolGuard.watch(self, 1500.0)
	await process_frame
	await run()
	print("RESULT fails=%d" % fails)
	quit(1 if fails > 0 else 0)

func place_pot_at(fire: Dictionary) -> Dictionary:
	inv.add(&"pot", 1)
	var at: Vector3 = fire["pos"] + Vector3(0, 0, 1.2)
	var u := b.place(&"pot", Vector3(at.x, w.terrain.height_at(at.x, at.z), at.z), 0)
	return b.piece_by_uid(u) if u > 0 else {}

func run() -> void:
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		check("Welt baut auf", false)
		return
	w._autosave_t = -1e12
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.creatures.set_process(false)
	w.wildlife.set_process(false)
	w.ponies.set_process(false)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	for c in w.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	w.ui.visible = false
	w.player.set_physics_process(false)
	if w.vegetation != null:   # Gras, Blumen, Buesche wiegen im Wind und verfaelschen jede Pixelmaske
		w.vegetation.visible = false
		w.vegetation.process_mode = Node.PROCESS_MODE_DISABLED
	b = w.builder
	inv = w.inventory
	inv.base_cap = -1
	b.funde[&"zimmermannsplan"] = true
	cam = Camera3D.new()
	cam.fov = 45.0
	w.add_child(cam)
	var site := flat_site(w.terrain.find_spawn())
	var home := Vector3(site.x, w.terrain.height_at(site.x, site.y), site.y)
	w.player.place_at(site.x, site.y + 2.2)
	inv.items = {&"wood": 3, &"gunpowder": 1}
	var fu := b.place(&"campfire", home, 0)
	check("Ausgangslage: Lagerfeuer", fu > 0, b.message)
	var dh: float = absf(w.terrain.height_at(site.x, site.y + 2.2) - home.y)
	check("Ausgangslage: ebener Platz", dh < 1.0, "%.2f m Hoehenunterschied" % dh)
	var fire := b.piece_by_uid(fu)
	var fp: Vector3 = fire["pos"]
	var fire_node := node_of(fu)
	var smoke := fire_node.get_node_or_null("Smoke") as Node3D
	check("Ausgangslage: Rauch des Lagerfeuers fuer die Messung aus", smoke != null)
	if smoke != null:
		smoke.visible = false
	var flame: MeshInstance3D = null
	for m in fire_node.find_children("*", "MeshInstance3D", true, false):
		if m.has_meta("emit"):
			flame = m
	for a in fire_node.find_children("*", "", true, false):   # T396: Funken und Flackern laufen sonst durch jede Pixelmessung
		if a is FireAnim:
			(a as FireAnim).spark_near_override = 1e9
			await frames(3)
			a.set_process(false)
	stage(true, fp)
	img_size = Vector2((await shot()).get_size())
	print("METRIC Bildgroesse %s, Spielaufloesung %s" % [img_size, root.get_visible_rect().size])
	# ---- Flamme ohne Topf (Seitenansicht und Blick des Spielers)
	var side_eye := fp + Vector3(0, 0.55, 3.0)
	aim_cam(side_eye, fp + Vector3(0, 0.55, 0), 2.0)
	await frames(30)
	var flame_side0: int = (await mask(flame)).size()
	aim_cam(fp + Vector3(0, 1.6, 2.2), fp + Vector3(0, 0.5, 0))
	var flame_eye0: int = (await mask(flame)).size()
	var pot := place_pot_at(fire)
	check("Topf aufgestellt", not pot.is_empty(), b.message)
	if pot.is_empty():
		return
	var uid := int(pot["uid"])
	var pp: Vector3 = pot["pos"]
	var off := Vector2(pp.x - fp.x, pp.z - fp.z).length()
	var gap: float = pp.y - (fp.y + 0.45)
	check("Sitz: Versatz <= 0,15 m, Unterkante 0,10-0,25 m ueber der Flamme", off <= 0.15 and gap >= 0.10 and gap <= 0.25, "Versatz %.3f m, Luft %.3f m" % [off, gap])
	await frames(30)
	if view_of(uid) == null:
		check("sichtbarer Topf (PotView) vorhanden", false)
	# ---- Anschluss: Seitenansicht
	await apply(pot, 0)
	show_hint(uid, false)
	var crane := part(uid, "Crane")
	if crane != null:
		crane.visible = false
	aim_cam(side_eye, fp + Vector3(0, 0.55, 0), 2.0)
	var pot_mask := await mask(view_of(uid) if view_of(uid) != null else node_of(uid))
	var fire_mask := {}
	for m in fire_node.find_children("*", "MeshInstance3D", true, false):
		if (m.get_parent() == fire_node):
			fire_mask.merge(await mask(m))
	var overlap := 0
	for k in pot_mask:
		if fire_mask.has(k):
			overlap += 1
	if crane != null:
		crane.visible = true
	check("Seitenansicht: Topf und Feuer ueberlappen in 0 Pixeln", pot_mask.size() > 500 and overlap == 0, "%d Topfpixel, %d ueberlappend" % [pot_mask.size(), overlap])
	var flame_side: int = (await mask(flame)).size()
	check("Flamme bleibt sichtbar (Seitenansicht >= 60 %)", flame_side0 > 200 and flame_side >= flame_side0 * 0.6, "%d von %d px (%.0f %%)" % [flame_side, flame_side0, 100.0 * flame_side / maxi(1, flame_side0)])
	aim_cam(fp + Vector3(0, 1.6, 2.2), fp + Vector3(0, 0.5, 0))
	var flame_eye: int = (await mask(flame)).size()
	print("METRIC Flamme aus Augenhoehe (1,6 m, 2,2 m davor): %d von %d px (%.0f %%)" % [flame_eye, flame_eye0, 100.0 * flame_eye / maxi(1, flame_eye0)])
	# ---- Fuellstand
	var eye := pp + Vector3(0, 0.95, 0.85)
	var areas := []
	for n in [1, 2, 3]:
		await apply(pot, n)
		show_hint(uid, false)
		var st := part(uid, "Steam")
		if st != null:
			st.visible = false
		aim_cam(eye, pp + Vector3(0, 0.25, 0))
		areas.append((await mask(part(uid, "Stew"))).size())
	check("Fuellstand: Inhaltsflaeche steigt 1/3 < 2/3 < 3/3 (je >= 8 %)", areas[0] > 200 and areas[1] >= areas[0] * 1.08 and areas[2] >= areas[1] * 1.08, str(areas))
	# ---- Dampf: Pixel ueber dem Topf gegenueber dem leeren Topf
	aim_cam(pp + Vector3(0, 0.55, 2.0), pp + Vector3(0, 0.55, 0))
	put_backdrop(pp)
	var above := rect(pp + Vector3(-0.35, 0.43, 0), pp + Vector3(0.35, 1.05, 0))
	await apply(pot, 0)
	show_hint(uid, false)
	await frames(60)
	var empty_ref := await shot()
	await frames(20)
	print("METRIC Rauschen ueber dem leeren Topf: %d px" % diff(await shot(), empty_ref, above))
	var counts := {}
	for n in [1, 2, 3]:
		await apply(pot, n)
		show_hint(uid, false)
		await frames(60)
		counts[n] = diff(await shot(), empty_ref, above)
	check("Dampf bei 3/3: >= 100 px ueber dem Topf", counts[3] >= 100, "%d px" % counts[3])
	check("kein Dampf bei 0/3 bis 2/3 (<= 30 px)", counts[1] <= 30 and counts[2] <= 30, "1/3: %d, 2/3: %d px" % [counts[1], counts[2]])
	# ---- Hinweise
	await apply(pot, 0)
	var h0 := hint_of(uid)
	await apply(pot, 1)
	var h1 := hint_of(uid)
	await apply(pot, 3)
	var h3 := hint_of(uid)
	check("Hinweis leer (Feuer brennt)", h0 == H_EMPTY, "'%s'" % h0)
	check("Hinweis voll", h3 == H_FULL, "'%s'" % h3)
	check("1/3: keiner der vier Hinweise", h1 == "" and view_of(uid) != null, "'%s'" % h1)
	w.player.place_at(fp.x + 6.0, fp.z)
	await apply(pot, 0)
	check("6 m entfernt: kein Hinweis am Topf", hint_of(uid) == "" and view_of(uid) != null)
	w.player.place_at(site.x, site.y + 1.8)
	backdrop.visible = true
	# ---- Kochen
	await apply(pot, 0)
	inv.items.merge({&"water": 1, &"mushroom": 1, &"honey": 1}, true)
	w.cooking.set_process(false)
	w.cooking.start({&"water": 1, &"mushroom": 1, &"honey": 1})
	w.cooking.refresh_views() if w.cooking.has_method("refresh_views") else null
	var hc := hint_of(uid)
	check("Hinweis beim Kochen", hc == "Eintopf kocht (8 s)", "'%s'" % hc)
	show_hint(uid, false)
	var ring := part(uid, "Ring")
	aim_cam(pp + Vector3(0, 0.55, 2.0), pp + Vector3(0, 0.55, 0))
	var ring_rect := rect(pp + Vector3(-0.17, 0.57, 0), pp + Vector3(0.17, 0.91, 0))
	if ring != null:
		ring.visible = false
	await frames(60)
	var steam_px := diff(await shot(), empty_ref, above)
	check("Dampf beim Kochen: >= 150 px ueber dem Topf", steam_px >= 150, "%d px" % steam_px)
	var steam := part(uid, "Steam")
	if steam != null:
		steam.visible = false
	var full := 0
	if ring != null:
		w.cooking.refresh_views()
		show_hint(uid, false)
		steam.visible = false
		view_of(uid).set_ring(1.0)
		await frames(3)
		full = count_yellow(await shot(), ring_rect)
	var done := 0.0
	var samples := []
	var ring_ok := full > 200
	for t: float in [2.0, 4.0, 6.0, 7.9]:
		w.cooking.advance(t - done)
		done = t
		if w.cooking.has_method("refresh_views"):
			w.cooking.refresh_views()
		show_hint(uid, false)
		if steam != null:
			steam.visible = false
		var frac := float(count_yellow(await shot(), ring_rect)) / maxi(1, full)
		samples.append("%.1f s: %.0f %% (Soll %.0f)" % [t, frac * 100.0, t / 8.0 * 100.0])
		ring_ok = ring_ok and absf(frac - t / 8.0) <= 0.10
	check("Fortschrittsring folgt der Kochzeit (je +-10 %)", ring_ok, "%s; voll %d px" % [", ".join(samples), full])
	# ---- Oberflaeche bewegt sich (zwei Bilder 1 s auseinander)
	backdrop.visible = false
	aim_cam(eye, pp + Vector3(0, 0.25, 0))
	await frames(10)
	if ring != null:
		ring.visible = false
	var pm := await mask(view_of(uid) if view_of(uid) != null else node_of(uid))
	var area: int = pm.size()
	var a := await shot()
	await create_timer(1.0).timeout
	var moved := diff_in(await shot(), a, pm)
	check("Oberflaeche bewegt sich beim Kochen (>= 2 % der Topfflaeche)", moved >= area * 0.02, "%d von %d px (%.1f %%)" % [moved, area, 100.0 * moved / maxi(1, area)])
	w.cooking.advance(0.2)
	w.cooking.set_process(true)
	await frames(4)
	w.cooking.set_process(false)
	check("nach dem Ende: Eintopf im Gepaeck, Topf leer (T541)", w.cooking.content(pot) == 0 and inv.count(&"stew") == 1, "%d / %d" % [w.cooking.content(pot), inv.count(&"stew")])
	show_hint(uid, false)
	aim_cam(pp + Vector3(0, 0.55, 2.0), pp + Vector3(0, 0.55, 0))
	backdrop.visible = true
	await frames(60)
	var left := count_yellow(await shot(), ring_rect)
	check("nach dem Ende: Ring weg (0 px)", left == 0 and full > 200, "%d px" % left)
	var end_px := diff(await shot(), empty_ref, above)
	check("nach dem Ende: Dampf aus (<= 30 px)", end_px <= 30, "%d px" % end_px)
	backdrop.visible = false
	aim_cam(eye, pp + Vector3(0, 0.25, 0))
	a = await shot()
	await create_timer(1.0).timeout
	var still := diff_in(await shot(), a, pm)
	check("Gegenmessung: ohne Kochen steht die Oberflaeche still", still < area * 0.02, "%d px" % still)
	# ---- Bilder (wieder in der echten Welt)
	stage(false)
	aim_cam(fp + Vector3(0.45, 1.7, 1.45), fp + Vector3(0, 0.95, 0))   # Augenhoehe, 1,5 m vor dem Feuer
	for shot_def in [["leer", 0], ["1von3", 1], ["3von3", 3]]:
		await apply(pot, shot_def[1])
		await frames(40)
		(await shot()).save_png("res://renders/t372_%s.png" % shot_def[0])
	await apply(pot, 1)
	inv.items.merge({&"water": 1, &"mushroom": 1, &"honey": 1}, true)
	w.cooking.start({&"water": 1, &"mushroom": 1, &"honey": 1})
	w.cooking.advance(5.0)
	if w.cooking.has_method("refresh_views"):
		w.cooking.refresh_views()
	await frames(40)
	(await shot()).save_png("res://renders/t372_kochend.png")
	w.cooking.abort("Pruefung")
	# ---- T541: Balken ueber dem Feuer und Topf-Hinweis nennen das Gericht: der laengere Name ist im Bild breiter
	var wide := []
	for meal: StringName in [&"", &"stew_rosemary"]:
		inv.items.merge({&"water": 1}, true)
		w.cooking.start({&"water": 1}, meal)
		w.cooking.refresh_views()
		check("T541 Hinweis nennt das Gericht", hint_of(uid) == ("Eintopf kocht (8 s)" if meal == &"" else "Rosmarin-Eintopf kocht (8 s)"), "'%s'" % hint_of(uid))
		var bar: Label3D = w.cooking._bar
		aim_cam(bar.global_position + Vector3(0, 0.1, 2.5), bar.global_position)
		await frames(10)
		(await shot()).save_png("res://renders/t541_balken_%s.png" % ("eintopf" if meal == &"" else "rosmarin"))
		var img := await shot()
		var lo := 1 << 20
		var hi := 0
		var n := 0
		for q: Vector2i in await mask(bar):
			if absi(q.y - int(img_size.y) / 2) <= 14 and yellow(img.get_pixel(q.x, q.y)):   # nur die gelbe Schriftzeile in der Bildmitte
				n += 1
				lo = mini(lo, q.x)
				hi = maxi(hi, q.x)
		wide.append(hi - lo if n > 100 else 0)
		w.cooking.abort("Pruefung")
	check("T541 Balken: 'Rosmarin-Eintopf' im Bild breiter als 'Eintopf' (>= 1,15-fach)", wide[0] > 50 and wide[1] >= wide[0] * 1.15, str(wide))
	# ---- Feuer aus: Kamin im Regen
	var s2 := flat_site(site + Vector2(30, 0))
	if s2.distance_to(site) < 12.0:
		s2 = flat_site(site + Vector2(-40, 40))
	inv.items = {&"stone": 6}
	var ku := b.place(&"fireplace", Vector3(s2.x, w.terrain.height_at(s2.x, s2.y), s2.y), 0)
	var kamin := b.piece_by_uid(ku)
	w.player.place_at(s2.x, s2.y + 1.8)
	var kp := place_pot_at(kamin) if ku > 0 else {}
	check("Kamin: Topf aufgestellt", not kp.is_empty(), b.message)
	if kp.is_empty():
		return
	await apply(kp, 2)
	show_hint(int(kp["uid"]), false)
	aim_cam(kamin["pos"] + Vector3(0.35, 1.7, 1.7), kamin["pos"] + Vector3(0, 0.8, 0))
	await frames(40)
	(await shot()).save_png("res://renders/t372_kamin.png")
	w.weather.force(&"rain")
	await apply(kp, 0)
	var off_t := hint_of(int(kp["uid"]))
	check("Hinweis Feuer aus (Kamin im Regen)", off_t == H_OFF, "'%s'" % off_t)
