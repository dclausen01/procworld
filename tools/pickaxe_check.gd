extends SceneTree

## T441: Spitzhacke - Kopf in Hiebrichtung (Bildprobe in der Draufsicht) und Schaden wie die Axt. Zugriffe untypisiert: im alten Stand rot.
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value.replace("\n", " | "))
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func click() -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		await frames(2)

## Draufsicht (orthogonal von oben, 1 m = 600 Pixel) auf eine Kopie des Handmodells in einer eigenen Welt: Ausdehnung der Silhouette in X (Breite) und Z (Tiefe) in Metern.
func top_extent(model: Node3D) -> Vector2:
	var vp := SubViewport.new()
	vp.size = Vector2i(900, 900)
	vp.own_world_3d = true
	vp.transparent_bg = false
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(1, 0, 1)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1, 1, 1)
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = 1.5   # 900 Pixel / 1,5 m = 600 Pixel je m
	cam.position = Vector3(0, 2.0, 0)
	cam.rotation_degrees = Vector3(-90, 0, 0)   # Blick nach unten, Bild-oben = -Z (vorn)
	vp.add_child(cam)
	cam.current = true
	var copy: Node3D = model.duplicate()
	copy.position = Vector3.ZERO
	copy.rotation = Vector3.ZERO
	copy.visible = true
	vp.add_child(copy)
	await frames(4)
	await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	var minx := 9999
	var maxx := -1
	var miny := 9999
	var maxy := -1
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if absf(c.r - 1.0) + absf(c.g) + absf(c.b - 1.0) > 0.3:
				minx = mini(minx, x)
				maxx = maxi(maxx, x)
				miny = mini(miny, y)
				maxy = maxi(maxy, y)
	vp.queue_free()
	if maxx < 0:
		return Vector2.ZERO
	return Vector2(float(maxx - minx + 1) / 600.0, float(maxy - miny + 1) / 600.0)

## 3 Hiebe mit dem Werkzeug auf eine Kreatur mit 6 Trefferpunkten; liefert die Lebenspunkte nach jedem Hieb.
func hits(tool: StringName, n: int) -> Array:
	var cs = w.creatures
	var cr: Dictionary = cs.list[0]
	cs._revive(cr)
	var pl = w.player
	var out := []
	cr["hp"] = float(Creatures.HP)
	w.hand.owned[tool] = true
	w.hand.select(tool)
	w.hand.force_captured = true
	for k in n:
		var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
		cr["pos"] = pl.global_position + fwd * 1.5
		cr["state"] = &"rest"
		cr["t"] = 99.0
		pl.camera.look_at(cr["pos"] + Vector3(0, 0.9, 0))
		await frames(2)
		await click()   # echter Mausklick
		for j in 30:
			w.hand.advance(0.02)
		out.append([float(cr["hp"]), str(cr["state"])])
	return out

func _initialize() -> void:
	ToolGuard.watch(self, 200.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(5)
	w.time_of_day.hours_per_second = 0.0
	w.creatures.process_mode = Node.PROCESS_MODE_DISABLED
	var hand = w.hand
	var pick: Node3D = hand._models[&"pickaxe"]
	var axe: Node3D = hand._models[&"axe"]
	# ---------------------------------------------------------------- Bild: Draufsicht
	var ext := await top_extent(pick)
	var ext_axe := await top_extent(axe)
	check("Spitzhacke in der Draufsicht: Breite <= 0,12 m (Eisenkopf liegt nicht quer), Laenge in die Tiefe >= 0,35 m", ext.x > 0.0 and ext.x <= 0.12 and ext.y >= 0.35, "Breite %.3f m, Laenge %.3f m" % [ext.x, ext.y])
	check("Axt unveraendert (Gegenstueck zur Messung): Kopf nach vorn, Tiefe >= Breite", ext_axe.y >= ext_axe.x and ext_axe.x > 0.0, "Axt Breite %.3f m, Tiefe %.3f m" % [ext_axe.x, ext_axe.y])
	# ---------------------------------------------------------------- Schaden wie die Axt
	check("Schaden: Spitzhacke = Axt = 2 je Hieb", hand.DAMAGE.get(&"pickaxe", 0) == 2 and hand.DAMAGE.get(&"axe", 0) == 2, "Spitzhacke %s, Axt %s" % [str(hand.DAMAGE.get(&"pickaxe")), str(hand.DAMAGE.get(&"axe"))])
	var h2 := await hits(&"pickaxe", 2)
	check("2 Hiebe mit der Spitzhacke: Kreatur (6 Trefferpunkte) lebt noch mit 2", h2[1][0] == 2.0 and h2[1][1] != "dead", str(h2))
	var h3 := await hits(&"pickaxe", 3)
	check("3 Hiebe mit der Spitzhacke: Kreatur ist tot (6 -> 4 -> 2 -> 0)", h3[0][0] == 4.0 and h3[1][0] == 2.0 and h3[2][1] == "dead", str(h3))
	var ha := await hits(&"axe", 3)
	check("Axt unveraendert: 3 Hiebe, gleiche Zahlen (4, 2, tot)", ha[0][0] == 4.0 and ha[1][0] == 2.0 and ha[2][1] == "dead", str(ha))
	print("INFO fails ", fails)
	quit(1 if fails > 0 else 0)
