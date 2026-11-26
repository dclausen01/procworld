extends SceneTree

## T183 im Koop mit ZWEI getrennten Clients (zwei Godot-Prozesse, je eigenes Bild, ein echter Hub). Aufruf ueber tools/hit_feedback_coop_check.sh.
## A wird getroffen - ueber den Einstieg der Hub-Meldung cdamage (Creatures.on_hub_damage; der Hub schickt cdamage nur an den Getroffenen,
## hub.py) - und haelt den Schleier an (Zeit von Hand), bis B gemessen hat. B misst im selben Zeitfenster: 0 % Rot, keine Rueckmeldung,
## Kamera ruhig. Gegenprobe: Bs eigener Treffer zeigt bei B Rot (die Probe kann Rot sehen).
## Probe: schwarzes Vollbild auf Ebene 7 direkt unter dem Schleier (Ebene 8), gezaehlt wird Rot (R > 0,12, G und B < 0,05) - die Szene rauscht nicht mit,
## auch wenn zwei Prozesse mit Software-Rendering nur ~1 Bild/s schaffen.
var fails := 0
var w: Node
var role := ""
var sync_dir := ""
var _backdrop: CanvasLayer

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", role, ": ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func mark(what: String) -> void:
	var f := FileAccess.open(sync_dir.path_join("%s_%s" % [role, what]), FileAccess.WRITE)
	f.store_string("1")
	f.close()

func wait_mark(who_what: String, timeout_s := 90.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if FileAccess.file_exists(sync_dir.path_join(who_what)):
			return true
		await process_frame
	return false

func wait_until(cond: Callable, timeout_s := 15.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < timeout_s * 1000.0:
		if cond.call():
			return true
		await process_frame
	return cond.call()

## Anteil roter Pixel im Bild (schwarzer Hintergrund unter dem Schleier).
func red_share() -> float:
	if _backdrop == null:
		_backdrop = CanvasLayer.new()
		_backdrop.layer = 7
		var r := ColorRect.new()
		r.color = Color.BLACK
		r.set_anchors_preset(Control.PRESET_FULL_RECT)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_backdrop.add_child(r)
		root.add_child(_backdrop)
	_backdrop.visible = true
	await frames(3)
	var img := root.get_viewport().get_texture().get_image()
	_backdrop.visible = false
	var n := 0
	var tot := 0
	for y in range(0, img.get_height(), 4):
		for x in range(0, img.get_width(), 4):
			var p := img.get_pixel(x, y)
			tot += 1
			if p.r > 0.12 and p.g < 0.05 and p.b < 0.05:
				n += 1
	return float(n) / tot

func hit_me() -> void:
	w.vitals.invuln = 0.0
	w.creatures.shield_up = false
	w.creatures.on_hub_damage(-1, w.player.global_position)   # wie die Hub-Meldung cdamage (ohne bestimmten Gegner)

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	await process_frame
	var args := OS.get_cmdline_user_args()
	sync_dir = OS.get_environment("PW_SYNC")
	var i := args.find("--role")
	role = args[i + 1] if i >= 0 else "A"
	var cli := PackedStringArray()
	for k in args.size():
		if args[k] == "--role" or (k > 0 and args[k - 1] == "--role"):
			continue
		cli.append(args[k])
	cli.append_array(["--join-name", "Anna" if role == "A" else "Ben", "--join-pid", "aaaa1111" if role == "A" else "bbbb2222"])
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = cli
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	var hf: HitFeedback = w.hit_fb
	hf.set_process(false)   # Zeit von Hand: der Schleier steht, bis gemessen ist
	var online: bool = await wait_until(func(): return w.hub != null and w.hub.online and w.remote.figures.size() >= 1, 40.0)
	check("am Hub, der andere Client ist da", online, "Spieler sichtbar: %d" % (w.remote.figures.size() if w.remote else -1))
	mark("ready")
	await wait_mark(("B" if role == "A" else "A") + "_ready")
	if role == "A":
		var r0 := await red_share()
		hit_me()
		var r1 := await red_share()
		print("METRIC A_rot vorher %.1f %%, nach dem Treffer %.1f %% (Rueckmeldungen %d)" % [r0 * 100.0, r1 * 100.0, hf.triggers])
		check("A (getroffen): mindestens 15 % Rot", hf.triggers == 1 and r1 >= 0.15 and r0 == 0.0, "%.1f %%" % (r1 * 100.0))
		mark("hit")
		await wait_mark("B_watched", 90.0)
		hf.advance(0.3)
		var r2 := await red_share()
		check("A: danach 0 % Rot", r2 == 0.0, "%.2f %%" % (r2 * 100.0))
		mark("calm")
		await wait_mark("B_own", 90.0)
	else:
		await wait_mark("A_hit", 90.0)
		var worst := 0.0
		var samples := 0
		var t0 := Time.get_ticks_msec()
		while samples < 4:
			worst = maxf(worst, await red_share())
			samples += 1
		var off := Vector2(w.player.camera.h_offset, w.player.camera.v_offset).length()
		print("METRIC B_rot waehrend As Schleier hoechstens %.2f %% (%d Proben in %.1f s), Rueckmeldungen bei B %d, Kamera-Versatz %.3f m" % [worst * 100.0, samples, (Time.get_ticks_msec() - t0) / 1000.0, hf.triggers, off])
		check("B (zweiter Client): 0 % Rot im selben Zeitfenster, keine Rueckmeldung, Kamera ruhig", worst == 0.0 and hf.triggers == 0 and off == 0.0, "%.2f %%" % (worst * 100.0))
		mark("watched")
		await wait_mark("A_calm", 90.0)
		hit_me()
		var own := await red_share()
		print("METRIC B_eigener_treffer rot %.1f %%" % (own * 100.0))
		check("Gegenprobe: Bs eigener Treffer zeigt bei B Rot (die Probe sieht Rot)", hf.triggers == 1 and own >= 0.15, "%.1f %%" % (own * 100.0))
		mark("own")
	mark("done")
	await wait_mark(("B" if role == "A" else "A") + "_done", 120.0)
	print("ZUSAMMENFASSUNG ", role, " ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
