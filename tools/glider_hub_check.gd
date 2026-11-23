extends SceneTree

## T140: Mehrspieler: B sieht A in 40 m Hoehe fliegen (y +-0,5 m), ueber den echten Hub. Zwei Welten in einem Prozess. Aufruf ueber tools/glider_hub_check.sh.
var fails := 0
var base_args: PackedStringArray

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func new_world(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return w
	await frames(5)
	w.player.set_physics_process(false)
	return w

func _initialize() -> void:
	ToolGuard.watch(self, 180.0)
	await process_frame
	base_args = OS.get_cmdline_user_args()
	var a = await new_world("Anna", "aaaa1111")
	var b = await new_world("Ben", "bbbb2222")
	check("beide verbunden", a.hub != null and a.hub.online and b.hub != null and b.hub.online, "")
	await frames(30)
	var id_a: int = b.remote.id_by_name("Anna")
	check("Ben sieht Annas Figur", id_a >= 0, "id %d" % id_a)
	# Anna schwebt im Flug 40 m ueber dem Boden (Physik aus: die Stellung steht fest, so ist die Hoehe messbar), Ben steht in der Naehe
	var sp: Vector2 = a.terrain.find_spawn()
	var ground: float = a.terrain.height_at(sp.x, sp.y)
	a.player.position = Vector3(sp.x, ground + 40.0, sp.y)
	a.player.gliding = true
	b.player.place_at(sp.x + 15.0, sp.y)
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 2500:
		await process_frame
	var yb: float = b.remote.position_of(id_a).y
	var ya: float = a.player.position.y
	print("METRIC anna_y %.2f ben_sieht_y %.2f hoehe_ueber_boden_bei_ben %.2f zustand %s" % [ya, yb, yb - ground, str(b.remote.figures[id_a]["state"])])
	check("B sieht A in 40 m Hoehe (y +-0,5 m), Zustand 'glide'", absf(yb - ya) <= 0.5 and absf(yb - ground - 40.0) <= 0.5 and str(b.remote.figures[id_a]["state"]) == "glide", "%.2f gegen %.2f" % [yb, ya])
	# bewegt: Anna fliegt mit echter Physik, Bens Bild folgt (Verzug <= 0,5 s)
	a.player.set_physics_process(true)
	a.player.start_glide()
	a.player.glide_speed = 12.0
	var hist := []   # [t, x, y, z]
	var worst := 0.0
	var t1 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t1 < 3000:
		await process_frame
		var now := Time.get_ticks_msec()
		hist.append([now, a.player.position.x, a.player.position.y, a.player.position.z])
		var pb: Vector3 = b.remote.position_of(id_a)
		var best := 1e9
		for hh in hist:
			if now - hh[0] <= 600:
				best = minf(best, Vector3(hh[1], hh[2], hh[3]).distance_to(pb))
		if now - t1 > 800:
			worst = maxf(worst, best)
	print("METRIC bewegter_flug_groesste_abweichung_m %.2f" % worst)
	check("bewegt: Bens Bild liegt stets auf Annas Bahn der letzten 0,6 s (<= 0,5 m)", worst <= 0.5, "%.2f m" % worst)
	quit(1 if fails > 0 else 0)
