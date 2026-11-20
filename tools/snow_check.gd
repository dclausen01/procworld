extends SceneTree

## T63: Schneetreiben abgestimmt. Kennzahlen des Standes (Flockenzahl, Fallgeschwindigkeit, Schneedecke nach 20 Spielminuten) und
## ein Bild im selben Blick; `--tag before|after` benennt das Bild renders/45_snow_<tag>.png. Dazu: Erntedauer bei klar und bei
## Schnee gleich (Schnee darf Spielmechanik nicht aendern). Aufruf ueber tools/snow_check.sh.
var fails := 0

func check(name: String, ok: bool, value: String) -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func arg_after(flag: String) -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(flag)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else ""

func _initialize() -> void:
	var tag := arg_after("--tag")
	var consts: Dictionary = Weather.new().get_script().get_script_constant_map()
	var snow_n: int = consts["SNOW_N"]
	var fall: float = consts.get("SNOW_FALL", 1.3)
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	for i in 3:
		await process_frame
	w.player.set_physics_process(false)
	w.set_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w._hud_layer.visible = false
	var wt: Weather = w.weather
	var player: PlayerController = w.player
	var sp: Vector2 = Vector2(w.terrain.find_spawn())
	player.place_at(sp.x, sp.y)
	player.yaw = 0.6
	player.pitch = 0.05
	player.camera.rotation.x = player.pitch
	player.rotation.y = player.yaw
	wt.force_season(3.0)
	wt.force(&"snow", 1.0)
	wt.clock_running = false
	wt._clock = 7.0
	# Schneedecke nach 20 Spielminuten Schneefall (Staerke 1.0), bei milder (Tauskala 1) und kalter (0,2) Lage
	var cover_mild := Weather.advance_cover(0.0, 0.0, 1.0, 20.0 / 60.0, 1.0)
	var cover_cold := Weather.advance_cover(0.0, 0.0, 1.0, 20.0 / 60.0, 0.2)
	var cover_30 := Weather.advance_cover(0.0, 0.0, 1.0, 30.0 / 60.0, 0.2)
	wt.set_cover(cover_cold)
	await frames(4)
	var cnt := wt.particle_count()
	# Fallgeschwindigkeit aus der CPU-Spiegelung (Schnee-Flocke 17, ohne Schlingern: Wind ist konstant)
	var cam := player.camera.global_position
	var p0 := Weather.particle_pos(17, 3.0, cam, false)
	var p1 := Weather.particle_pos(17, 3.1, cam, false)
	var vy := (p1.y - p0.y) / 0.1
	print("INFO T63 %s: Flocken %d (SNOW_N %d), Fallgeschwindigkeit %.2f m/s, Schneedecke nach 20 min: mild %.2f / kalt %.2f, nach 30 min kalt %.2f, SNOW_GROW %.2f" % [tag, cnt, snow_n, vy, cover_mild, cover_cold, cover_30, consts["SNOW_GROW"]])
	var img: Image = root.get_viewport().get_texture().get_image()
	if tag != "":
		img.save_png("res://renders/45_snow_%s.png" % tag)
	# Erntedauer: klar gegen Schnee (Spielmechanik unveraendert)
	var g: Gathering = w.gathering
	var hand: HandTool = w.hand
	hand.owned[&"axe"] = true
	var res := {}
	for st in [&"clear", &"snow"]:
		wt.force(st, 1.0)
		wt.set_cover(1.0 if st == &"snow" else 0.0)
		var d := []
		for mode in [&"", &"axe"]:
			hand.select(mode)
			for kd in [&"wood", &"stone", &"fiber"]:
				d.append(hand.harvest_time(kd))
		res[st] = d
	check("T63 Erntedauer bei Schnee gleich wie bei klar", res[&"clear"] == res[&"snow"], "%s" % str(res))
	# echter Ernte-Vorgang (begin_work/advance_work) unter Schnee: gleiche Dauer wie klar
	var tid := -1
	for id in g.kinds.size():
		if g.kinds[id] == &"wood":
			tid = id
			break
	var durs := {}
	for st in [&"clear", &"snow"]:
		wt.force(st, 1.0)
		g.regrow_at[tid] = 0.0
		hand.select(&"axe")
		g._work = {}
		var left := g.begin_work(tid)
		durs[st] = left
		g._work = {}
	check("T63 Ernte-Vorgang gleich lang bei klar und Schnee", durs[&"clear"] == durs[&"snow"] and durs[&"clear"] > 0.0, str(durs))
	if tag == "after":
		check("T63 Flockenzahl etwa halbiert (<= 2000 von 4000)", snow_n <= 2000, "SNOW_N %d, sichtbar %d" % [snow_n, cnt])
		check("T63 Fallgeschwindigkeit langsamer als 1,3 m/s", absf(vy) < 1.0, "%.2f m/s" % vy)
		check("T63 Schneedecke nach 20 Spielminuten >= 0,6", cover_cold >= 0.6 and cover_mild >= 0.6, "mild %.2f / kalt %.2f" % [cover_mild, cover_cold])
	print("T63 fertig, Fehler: ", fails)
	quit(1 if fails > 0 else 0)
