extends SceneTree

## T426 Etappe 2: Landmarken aus der Ferne (unter Xvfb, 10-km-Welt Seed 1337, 1280x720, Blick aus 150 m in Augenhoehe mit Baeumen und Nebel).
##   Rauchsaeule bei bewohnter Huette (Fischer, Einsiedler) und Signalfeuer, Mast mit Banner auf dem Aussichtsturm.
##   Gemessen: Pixelunterschied "Ort samt Landmarke an/aus" je Standpunkt; je Ort zaehlt der Median aus bis zu drei Standpunkten >= 200.
##   Standpunkte: 150 m entfernt, ueber Wasser, freie Sicht ueber das GELAENDE auf den Ort (Berge duerfen verdecken, das misst dieser Stand nicht).
##   Ausserdem: alte Welt (world2 = 0) ohne Landmarken; Abbau und Neuaufbau des Segments (clear_world/load_world) verdoppelt nichts.
## Der alte Stand (Gegenprobe) hat die Landmarken nicht: es wird nur ueber Knotennamen geprueft, die Pixelmessung laeuft dort genauso.
var fails := 0
const DIST := 150.0
const MIN_PX := 200
const SITES_PER_KIND := 2
const VIEWS := 3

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

static func diff_pixels(a: Image, b: Image) -> int:
	var n := 0
	for y in a.get_height():
		for x in a.get_width():
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.12:
				n += 1
	return n

func open_world(world2: int) -> Node:
	var w: Node = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--world", "archipel_gross", "--seed", "1337"])
	var cfg := WorldConfig.new()
	cfg.apply_preset(&"archipel_gross")
	cfg.world_seed = 1337
	cfg.set("world2", world2)
	w.config = cfg
	w.solo_path = "user://t426_landmarks.json"
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	return w

static func count_beacons(w: Node) -> Vector2i:
	return Vector2i(w.pois.find_children("Rauchsaeule", "Node3D", true, false).size(), w.pois.find_children("Mast", "Node3D", true, false).size())

## Freie Sicht ueber das Gelaende vom Auge (1,8 m) bei `q` auf den Punkt `height` m ueber dem Ort.
static func line_of_sight(t: HeightField, q: Vector2, site: Vector3, height: float) -> bool:
	var eye := Vector3(q.x, t.height_at(q.x, q.y) + 1.8, q.y)
	var goal := site + Vector3(0, height, 0)
	for i in range(1, 75):
		var p := eye.lerp(goal, float(i) / 75.0)
		if t.height_at(p.x, p.z) > p.y and Vector2(p.x - site.x, p.z - site.z).length() > 8.0:
			return false
	return true

## Standpunkt nicht in einer Steilwand (Hoehenunterschied ueber 2 m Abstand hoechstens 1,2 m, rund 30 Grad).
static func flat(t: HeightField, q: Vector2) -> bool:
	var h := t.height_at(q.x, q.y)
	for k in 8:
		var r := q + Vector2.from_angle(float(k) * TAU / 8.0) * 2.0
		if absf(t.height_at(r.x, r.y) - h) > 1.2:
			return false
	return true

static func viewpoints(t: HeightField, site: Vector3, dist: float) -> Array[Vector2]:
	var all: Array[Vector2] = []
	for k in 36:
		var q := Vector2(site.x, site.z) + Vector2.from_angle(float(k) * TAU / 36.0) * dist
		if t.above_water_at(q.x, q.y) >= 0.3 and flat(t, q) and line_of_sight(t, q, site, 6.0):
			all.append(q)
	var out: Array[Vector2] = []
	for i in mini(VIEWS, all.size()):
		out.append(all[i * all.size() / mini(VIEWS, all.size())])
	return out

func hide_ui(w: Node) -> void:
	for c in w.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false

func measure(w: Node, s: Dictionary, q: Vector2, png: String) -> int:
	var p: PlayerController = w.player
	var qy: float = w.terrain.height_at(q.x, q.y)
	p.global_position = Vector3(q.x, qy + 0.2, q.y)
	p.velocity = Vector3.ZERO
	var dd := Vector2(s["pos"].x, s["pos"].z) - q
	p.yaw = atan2(-dd.x, -dd.y)
	p.rotation.y = p.yaw
	p.pitch = clampf(atan2(s["pos"].y + 10.0 - (qy + 1.8), dd.length()), -1.2, 1.2)
	p.camera.rotation.x = p.pitch
	await frames(4)
	var t0 := Time.get_ticks_msec()
	while w.vegetation.pending_tiles() > 0 and Time.get_ticks_msec() - t0 < 40000:
		await frames(4)
	await frames(30)   # der Rauch steigt, ehe gemessen wird
	Engine.time_scale = 0.0   # Wind, Rauch und Wellen stehen: nur der Ort unterscheidet die beiden Bilder
	await frames(3)
	var on := await shot()
	var node: Node3D = w.pois.get_node(str(s["id"]))
	node.visible = false
	await frames(3)
	var off := await shot()
	node.visible = true
	Engine.time_scale = 1.0
	if png != "":
		on.save_png(png)
	return diff_pixels(on, off)

func _initialize() -> void:
	ToolGuard.watch(self, 1700.0)
	await process_frame
	var out := OS.get_environment("T426_BILDER")
	if out == "":
		out = ProjectSettings.globalize_path("res://renders")
	DirAccess.make_dir_recursive_absolute(out)
	var w := await open_world(1)
	if w == null:
		quit(1)
		return
	var p: PlayerController = w.player
	p.set_physics_process(false)
	hide_ui(w)
	var huts := 0
	var signals := 0
	var towers := 0
	for s: Dictionary in w.ruins.all_sites():
		huts += 1 if s.get("kind", &"") in [&"fisher", &"hermit"] else 0
		signals += 1 if s.get("kind", &"") == &"signal" else 0
		towers += 1 if s.get("kind", &"") == &"tower" else 0
	var have := count_beacons(w)
	check("je Huette (%d) und Signalstein (%d) eine Rauchsaeule, je Turm (%d) ein Mast: %d / %d" % [huts, signals, towers, have.x, have.y], huts > 0 and signals > 0 and towers > 0 and have == Vector2i(huts + signals, towers), "")
	var only := OS.get_environment("T426_ARTEN")   # zum Nachmessen einzelner Arten
	for kind: StringName in [&"fisher", &"hermit", &"signal", &"tower"]:
		if only != "" and not only.contains(str(kind)):
			continue
		var done := 0
		for s: Dictionary in w.ruins.all_sites():
			if s.get("kind", &"") != kind or done >= SITES_PER_KIND:
				continue
			var views := viewpoints(w.terrain, s["pos"], DIST)
			if views.is_empty():
				continue
			done += 1
			var px: Array = []
			for i in views.size():
				px.append(await measure(w, s, views[i], out.path_join("t426_%s_%d.png" % [kind, done]) if i == 0 else ""))
			var sorted := px.duplicate()
			sorted.sort()
			var med: int = sorted[sorted.size() / 2]
			print("METRIC %s %s aus %.0f m: Pixel je Standpunkt %s, Median %d" % [kind, s["id"], DIST, str(px), med])
			check("%s %s aus 150 m im Bild (Median >= %d Pixel)" % [kind, s["id"], MIN_PX], med >= MIN_PX, str(px))
		check("%s: %d Orte mit freiem Standpunkt gemessen" % [kind, done], done >= 1, "")
	# Abbau und Neuaufbau wie beim Segmentwechsel
	var disc: Array = []
	w.pois.clear_world()
	w.pois.load_world(w.terrain, w.ruins, w.segments.cur_key(), disc, [])
	await frames(5)
	check("nach Abbau und Neuaufbau dieselbe Zahl Landmarken (%s gegen %s)" % [str(count_beacons(w)), str(have)], count_beacons(w) == have and have.x > 0, "")
	root.remove_child(w)
	w.queue_free()
	await frames(10)
	var old := await open_world(0)
	if old != null:
		check("alte Welt (world2 = 0): keine Landmarken (%s)" % str(count_beacons(old)), count_beacons(old) == Vector2i.ZERO, "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
