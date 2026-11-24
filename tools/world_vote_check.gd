extends SceneTree

## T146: Client gegen echten Hub mit einem Bot-Mitspieler. (1) Debug-Menue stellt im Hub einen Antrag, Bot stimmt zu -> Zeit bei mir geaendert.
## (2) Bot beantragt Regen -> Rueckfrage erscheint (Render 98), ich antworte Ja -> Wetter Regen. Aufruf ueber tools/world_vote_check.sh -- --hub host:port
var fails := 0
func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func _initialize() -> void:
	ToolGuard.watch(self, 80.0)
	await process_frame
	var a := OS.get_cmdline_user_args()
	var ep: String = a[a.find("--hub") + 1]
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--hub", ep, "--join-welt", "testwelt", "--join-pw", "test", "--join-name", "Godot", "--seed", "1337"])
	root.add_child(w)
	var t := 0
	while (w.player == null or w.hub == null or not w.hub.online) and t < 4000:
		await process_frame
		t += 1
	check("im Hub verbunden", w.hub != null and w.hub.online)
	t = 0
	while w.remote.figures.size() < 1 and t < 3000:   # der Bot tritt nach mir bei
		await process_frame
		t += 1
	check("Mitspieler (Bot) ist da", w.remote.figures.size() >= 1)
	print("INFO bereit nach Frames ", t)
	var dp: DebugPanel = w.debug_panel
	check("Debug-Menue im Hub: Antrag statt lokaler Aenderung", dp.net_request.is_valid())
	var before: float = w.time_of_day.hour
	dp.set_hour(20.0)
	await process_frame
	check("lokal sofort NICHT geaendert (wartet auf Zustimmung)", absf(w.time_of_day.hour - 20.0) > 0.5 or absf(before - 20.0) < 0.5, "%.2f" % w.time_of_day.hour)
	t = 0
	while absf(w.time_of_day.hour - 20.0) > 0.3 and t < 1200:
		await process_frame
		t += 1
	check("Bot stimmt zu -> Zeit 20:00 bei mir", absf(w.time_of_day.hour - 20.0) < 0.3, "%.2f" % w.time_of_day.hour)
	# (2) Bot beantragt Regen
	w.hub.send({"t": "chat", "text": "go"})
	t = 0
	while not w.world_vote.is_open() and t < 1200:
		await process_frame
		t += 1
	check("Rueckfrage erscheint", w.world_vote.is_open())
	for i in 4:
		await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_png("res://renders/98_world_vote.png")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_J
	ev.keycode = KEY_J
	ev.pressed = true
	Input.parse_input_event(ev)
	t = 0
	while dp.free_weather and t < 1200:
		await process_frame
		t += 1
	check("Ja (Taste J) -> Wetter Regen erzwungen, Rueckfrage zu", not dp.free_weather and w.weather.forced["rain"] > 0.5 and not w.world_vote.is_open(), str(w.weather.forced))
	quit(1 if fails > 0 else 0)
