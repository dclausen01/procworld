extends SceneTree

## T212-Gegenprobe: Startet der Flug in JEDER Blickrichtung, die can_start freigibt?
## Acht Richtungen am selben Punkt, jeweils echter Weg (Auslegen, E, 2 s Physikschritte).
var w: Node
var p: PlayerController
var g: Glider

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func one(pos: Vector3, yaw: float) -> Array:
	for d in g._drops.duplicate():
		d.queue_free()
	g._drops.clear()
	g.pois.glider_drops.clear()
	p.gliding = false
	p.position = pos
	p.yaw = yaw
	p.rotation.y = yaw
	p.on_ground = true
	g.inventory.items[Glider.ITEM] = 1
	g.place_carried()
	var open: bool = g.can_start(pos, yaw)
	g.try_start()
	var t := 0.0
	var m := 0.0
	var dt := 1.0 / 60.0
	var last := p.position
	while t < 2.0 and p.gliding:
		g._process(dt)
		p.step(dt, Vector2(0, 0), false, false)
		t += dt
		m += Vector2(p.position.x - last.x, p.position.z - last.z).length()
		last = p.position
	return [open, t, m]

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	await frames(3)
	p = w.player
	g = w.glider
	p.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 11.0
	w.weather.force_wind(0.0)

	var hill := Vector3(110.0, 0, 175.0)
	hill.y = w.terrain.height_at(hill.x, hill.z)
	var short_count := 0
	for k in 8:
		var yaw: float = TAU * k / 8.0
		var r := one(hill, yaw)
		var tag := "JA " if r[1] >= 1.5 else "KURZ"
		if r[1] > 0.0 and r[1] < 1.5:
			short_count += 1
		print("METRIC Richtung ", "%.0f" % rad_to_deg(yaw), " Grad: frei ", r[0],
			" | Flugzeit ", "%.3f" % r[1], " s | Strecke ", "%.2f" % r[2], " m  -> ", tag)
	print("METRIC Kurzfluege trotz Freigabe: ", short_count, " von 8")
	quit(0)
