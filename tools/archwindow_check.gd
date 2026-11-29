extends SceneTree

## T204: Rundbogen-Fenster mit Scheibe und dichten Zwickeln (Seed 1337, kleine Welt, ebener Platz). Steinhaus 4 x 4 m, vorn das Fenster.
## - Hoehe 0-3 m: je 2 cm breite Spalte die Boxen (mit Glas) vereinigt - groesste Luecke (alte Boxen als Befund daneben).
## - Pixelprobe (Ebene 20, SubViewport, weisser Grund, Fenster-Meshes schwarz): Innenansicht, Wandfeld ohne Rand. Mit Glas schwarz: 0 weisse Pixel
##   (kein Himmel ausserhalb der Scheibe); Gegenprobe Glas ausgeblendet: die Bogenoeffnung ist weiss.
## - Nacht, Licht draussen (Lampe 2 m vor dem Fenster): Bild mit gegen ohne Glas im Bogenfeld >= 300 Pixel Unterschied.
## - Regen: 0 nasse Zellen ueber dem Fenster; kein Durchgehen; Bau in Stein-, Turm- und Fachwerkwand. Render 152_rundbogen.
var fails := 0
var w: Node
var b: Builder
var f: HeightField
const MARK := 1 << 19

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

func flat_site(near: Vector2) -> Vector3:
	var best := Vector3(near.x, 0, near.y)
	var bs := 1e9
	for dx in range(-160, 161, 8):
		for dz in range(-160, 161, 8):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 2.0:
				continue
			var lo := 1e9
			var hi := -1e9
			for i in 11:
				for k in 4:
					var h := f.height_at(c.x - 4.0 + i * 4.0, c.y - 4.0 + k * 4.0)
					lo = minf(lo, h)
					hi = maxf(hi, h)
			if hi - lo < bs:
				bs = hi - lo
				best = Vector3(c.x, (lo + hi) * 0.5, c.y)
	return best

func piece(uid: int, id: StringName, pos: Vector3, rot := 0) -> Dictionary:
	return {"uid": uid, "id": id, "pos": pos, "rot": rot, "supported": true}

## Groesste Luecke (m) in 0..3 m ueber alle 2-cm-Spalten der Wand (x -1,99 .. 1,99), Boxen samt Glas.
static func max_gap(boxes: Array) -> Dictionary:
	var worst := 0.0
	var at := 0.0
	var x := -1.99
	while x <= 1.99:
		var iv := []
		for bx: Dictionary in boxes:
			var c: Vector3 = bx["c"]
			var s: Vector3 = bx["s"]
			if absf(x - c.x) <= s.x * 0.5:
				iv.append(Vector2(c.y - s.y * 0.5, c.y + s.y * 0.5))
		iv.sort_custom(func(a, bb): return a.x < bb.x)
		var top := 0.0
		var gap := 0.0
		for v: Vector2 in iv:
			if v.x > top:
				gap = maxf(gap, v.x - top)
			top = maxf(top, v.y)
		gap = maxf(gap, 3.0 - top)
		if gap > worst:
			worst = gap
			at = x
		x += 0.02
	return {"gap": worst, "x": at}

func walk(p: Vector3, yaw: float, secs: float) -> Vector3:
	var pl: PlayerController = w.player
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	pl.rotation.y = yaw
	for s in int(secs * 60.0):
		pl.step(1.0 / 60.0, Vector2(0, 1), false, false)
	return pl.position

## Meshes des Bauteils uid (MeshInstance3D-Kinder) und ob es Glas ist.
func meshes_of(uid: int) -> Array:
	var out := []
	var n: Node = b._nodes.get(uid)
	if n == null:
		return out
	for c in n.find_children("*", "MeshInstance3D", true, false):
		var mi := c as MeshInstance3D
		var m := mi.material_override
		out.append({"mi": mi, "glass": m != null and m.has_meta("glass")})
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.creatures.set_process(false)
	w._hud_layer.visible = false
	w.hand.visible = false
	w.finds.visible = false
	b = w.builder
	f = w.terrain
	w.pois.funde[&"verwitterter_plan"] = true
	w.pois.funde[&"alte_werkzeugkiste"] = true
	w.inventory.items = {&"stone": 200, &"wood": 60, &"fiber": 20}
	# ---------------- Geometrie: 0..3 m dicht (neu) - Befund alte Boxen
	var r: Dictionary = Recipes.find(&"archwindow")
	var old_boxes := [
		{"c": Vector3(0, 0.5, 0), "s": Vector3(4.0, 1.0, 0.3)}, {"c": Vector3(-1.5, 1.75, 0), "s": Vector3(1.0, 1.5, 0.3)}, {"c": Vector3(1.5, 1.75, 0), "s": Vector3(1.0, 1.5, 0.3)},
		{"c": Vector3(-0.85, 2.35, 0), "s": Vector3(0.3, 0.3, 0.3)}, {"c": Vector3(0.85, 2.35, 0), "s": Vector3(0.3, 0.3, 0.3)},
		{"c": Vector3(-0.6, 2.6, 0), "s": Vector3(0.2, 0.2, 0.3)}, {"c": Vector3(0.6, 2.6, 0), "s": Vector3(0.2, 0.2, 0.3)}, {"c": Vector3(0, 2.85, 0), "s": Vector3(4.0, 0.3, 0.3)}]
	var g_new := max_gap(r["boxes"])
	var g_old := max_gap(old_boxes)
	var glass: Array = (r["boxes"] as Array).filter(func(x): return x.get("glass", false))
	var glass_ok := glass.size() >= 3 and glass.all(func(x): return absf(x["s"].z - 0.06) < 1e-4)
	print("METRIC Wand 0-3 m: groesste Luecke neu %.3f m (bei x %.2f), alt %.3f m (bei x %.2f); Glasboxen %d (Dicke 0,06)" % [g_new["gap"], g_new["x"], g_old["gap"], g_old["x"], glass.size()])
	check("Wand von 0 bis 3,0 m dicht (Luecke <= 0,05 m); Scheibe aus >= 3 Glasboxen 0,06 m", g_new["gap"] <= 0.05 and glass_ok, "%.3f m" % g_new["gap"])
	# ---------------- Haus
	var o := flat_site(f.find_spawn())
	var y := snappedf(o.y, 0.25)
	var x0 := o.x
	var z0 := o.z
	var yh := y + 0.25
	var house: Array[Dictionary] = [
		piece(20, &"stonefloor", Vector3(x0, y, z0)),
		piece(1, &"stonewall", Vector3(x0, yh, z0 - 2.0)), piece(3, &"stonewall", Vector3(x0, yh, z0 + 2.0)),
		piece(5, &"stonewall", Vector3(x0 - 2.0, yh, z0), 1), piece(6, &"stonewall", Vector3(x0 + 2.0, yh, z0), 1),
		piece(13, &"towerwall", Vector3(x0 + 12.0, f.height_at(x0 + 12.0, z0), z0)),
		piece(14, &"timberwall", Vector3(x0 + 18.0, f.height_at(x0 + 18.0, z0), z0)),
	]
	b.restore(house, 100)
	await frames(2)
	var aw: int = b.place(&"archwindow", Vector3(x0, yh + 1.5, z0 - 2.0), 0)
	var awt: int = b.place(&"archwindow", Vector3(x0 + 12.0, f.height_at(x0 + 12.0, z0) + 1.5, z0), 0)
	var awf: int = b.place(&"archwindow", Vector3(x0 + 18.0, f.height_at(x0 + 18.0, z0) + 1.5, z0), 0)
	print("METRIC Bau: Steinwand uid %d, Turmwand uid %d, Fachwerkwand uid %d; ersetzt %s/%s/%s; Meldung '%s'" % [aw, awt, awf, str(b.piece_by_uid(1).is_empty()), str(b.piece_by_uid(13).is_empty()), str(b.piece_by_uid(14).is_empty()), b.message])
	check("Bau in Stein-, Turm- und Fachwerkwand erlaubt (ersetzt die Wand)", aw > 0 and awt > 0 and awf > 0 and b.piece_by_uid(1).is_empty() and b.piece_by_uid(13).is_empty() and b.piece_by_uid(14).is_empty(), b.message)
	await frames(2)
	# ---------------- Regen
	var img := Image.create(48, 48, false, Image.FORMAT_RF)
	img.fill(Color(-1000, 0, 0))
	var org := Vector2(snappedf(x0, 0.5) - 12.0, snappedf(z0 - 2.0, 0.5) - 12.0)
	b.rain_cover_into(img, org, 0.5)
	var wet := 0
	var cells := 0
	for xx in [-1.75, -1.25, -0.75, -0.25, 0.25, 0.75, 1.25, 1.75]:
		var i := int(floor((x0 + xx - org.x) / 0.5))
		var j := int(floor((z0 - 2.0 - org.y) / 0.5))
		cells += 1
		if img.get_pixel(i, j).r < yh + 3.0 - 0.01:
			wet += 1
	# ---------------- Durchgehen (von aussen gegen das Fenster)
	var end := walk(Vector3(x0, f.height_at(x0, z0 - 4.0), z0 - 4.0), PI, 3.0)
	print("METRIC Regen ueber dem Fenster: %d von %d Zellen nass; Spieler z %.2f -> %.2f (Fensterebene %.2f)" % [wet, cells, z0 - 4.0, end.z, z0 - 2.0])
	check("Regen: 0 nasse Zellen ueber dem Fenster", wet == 0, "%d" % wet)
	check("Kein Durchgehen: der Spieler bleibt vor dem Fenster", end.z < z0 - 2.0 - 0.1, "%.2f" % end.z)
	# ---------------- Pixelprobe Zwickel (Ebene 20)
	var eye := Vector3(x0, yh + 1.6, z0 + 1.2)
	var look := Vector3(x0, yh + 1.6, z0 - 2.0)
	var sv := SubViewport.new()
	sv.size = Vector2i(640, 360)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1, 1, 1)
	var we := WorldEnvironment.new()
	var pcam := Camera3D.new()
	pcam.cull_mask = MARK
	pcam.fov = 70.0
	pcam.environment = env
	sv.add_child(pcam)
	sv.world_3d = root.get_viewport().world_3d
	root.add_child(sv)
	pcam.look_at_from_position(eye, look)
	pcam.current = true
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color(0, 0, 0)
	black.cull_mode = BaseMaterial3D.CULL_DISABLED
	var copies := []
	for e in meshes_of(aw):
		var src: MeshInstance3D = e["mi"]
		var cp := MeshInstance3D.new()
		cp.mesh = src.mesh
		cp.layers = MARK
		cp.material_override = black
		w.add_child(cp)
		cp.global_transform = src.global_transform
		copies.append({"mi": cp, "glass": e["glass"]})
	# Wandfeld auf dem Bild: Ecken der Wand (innen, z0 - 2 + 0,15) projiziert, 3 px nach innen
	var zi := z0 - 2.0 + 0.15
	var p0 := pcam.unproject_position(Vector3(x0 - 2.0, yh, zi))
	var p1 := pcam.unproject_position(Vector3(x0 + 2.0, yh + 3.0, zi))
	var rect := Rect2i(Vector2i(int(minf(p0.x, p1.x)) + 3, int(minf(p0.y, p1.y)) + 3), Vector2i(int(absf(p1.x - p0.x)) - 6, int(absf(p1.y - p0.y)) - 6)).intersection(Rect2i(Vector2i.ZERO, sv.size))
	var white := func(im: Image) -> int:
		var n := 0
		for yy in range(rect.position.y, rect.end.y):
			for xx in range(rect.position.x, rect.end.x):
				if im.get_pixel(xx, yy).r > 0.5:
					n += 1
		return n
	for i in 3:
		await RenderingServer.frame_post_draw
	var with_glass: int = white.call(sv.get_texture().get_image())
	for c in copies:
		if c["glass"]:
			c["mi"].visible = false
	for i in 3:
		await RenderingServer.frame_post_draw
	var no_glass: int = white.call(sv.get_texture().get_image())
	print("METRIC Pixelprobe Wandfeld %s: Himmel mit Scheibe %d px, ohne Scheibe (Bogenoeffnung) %d px" % [str(rect), with_glass, no_glass])
	check("Zwickel dicht: 0 Pixel Himmel im Wandfeld ausserhalb der Scheibe; Gegenprobe: ohne Scheibe ist die Bogenoeffnung offen (> 2000 px)", with_glass == 0 and no_glass > 2000, "%d / %d" % [with_glass, no_glass])
	for c in copies:
		c["mi"].queue_free()
	sv.queue_free()
	# ---------------- Nacht, Licht draussen: Scheibe sichtbar
	w.time_of_day.set_hour(23.0)
	var lamp := OmniLight3D.new()
	lamp.omni_range = 8.0
	lamp.light_energy = 3.0
	lamp.light_color = Color(1.0, 0.8, 0.55)
	w.add_child(lamp)
	lamp.global_position = Vector3(x0, yh + 2.0, z0 - 4.0)
	var cam := Camera3D.new()
	cam.fov = 70.0
	w.add_child(cam)
	cam.look_at_from_position(eye, look)
	cam.current = true
	await frames(4)
	var im_on := await shot()
	var gl := meshes_of(aw).filter(func(e): return e["glass"])
	for e in gl:
		e["mi"].visible = false
	var im_off := await shot()
	for e in gl:
		e["mi"].visible = true
	im_on.save_png(ProjectSettings.globalize_path("res://renders/152_rundbogen.png"))
	# Bogenfeld: Oeffnung x +-1,0, y 1,0 .. 2,7 m
	var vp := root.get_viewport()
	var q0 := cam.unproject_position(Vector3(x0 - 1.0, yh + 1.0, zi))
	var q1 := cam.unproject_position(Vector3(x0 + 1.0, yh + 2.7, zi))
	var sc := Vector2(im_on.get_width(), im_on.get_height()) / vp.get_visible_rect().size
	var ar := Rect2i(Vector2i(int(minf(q0.x, q1.x) * sc.x), int(minf(q0.y, q1.y) * sc.y)), Vector2i(int(absf(q1.x - q0.x) * sc.x), int(absf(q1.y - q0.y) * sc.y))).intersection(Rect2i(Vector2i.ZERO, im_on.get_size()))
	var diff := 0
	for yy in range(ar.position.y, ar.end.y):
		for xx in range(ar.position.x, ar.end.x):
			var a := im_on.get_pixel(xx, yy)
			var c2 := im_off.get_pixel(xx, yy)
			if absf(a.r - c2.r) + absf(a.g - c2.g) + absf(a.b - c2.b) > 0.03:
				diff += 1
	print("METRIC Nacht, Lampe draussen: Bogenfeld %s, Unterschied mit/ohne Scheibe %d Pixel" % [str(ar), diff])
	check("Scheibe sichtbar: Bild mit/ohne Glas im Bogenfeld >= 300 Pixel Unterschied", diff >= 300, "%d" % diff)
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
