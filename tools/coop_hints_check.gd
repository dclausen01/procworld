extends SceneTree

## T156/T157 im Koop mit ZWEI getrennten Clients (zwei Godot-Prozesse, je eigenes Bild, eigenes user://, ein echter Hub). Aufruf ueber tools/coop_hints_check.sh.
## Rolle A (Anna): findet ein Fundstueck (Band erscheint bei A, Pixelprobe), schaltet danach die Tasten-Hinweise ab (HUD-Zeile weg, Pixelprobe).
## Rolle B (Ben): sieht von As Fund KEIN Band (Pixelprobe ueber die ganze Fundzeit + Warteschlange leer), sieht seine HUD-Zeile weiter (Pixelprobe),
## Gegenprobe: Bens eigener Fund zeigt bei Ben das Band. Abstimmung ueber Dateien im gemeinsamen Ordner PW_SYNC (A_ready, A_looted, ...).
var fails := 0
var w: Node
var role := ""
var sync_dir := ""

const PROBE := Rect2i(300, 280, 680, 160)   # Bildschirmmitte (1280 x 720), dort steht das Band

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", role, ": ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func shot() -> Image:
	await frames(3)
	return root.get_viewport().get_texture().get_image()

func region_diff(a: Image, b: Image, r: Rect2i) -> int:
	var n := 0
	for y in range(r.position.y, r.end.y, 2):
		for x in range(r.position.x, r.end.x, 2):
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			if absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b) > 0.3:
				n += 1
	return n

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

## Fundstellen mit Fundstueck, A nimmt die erste, B die zweite (verschiedene Ruinen, damit Ben As Fund nicht selbst aufnimmt).
func fund_site(idx: int) -> Dictionary:
	var n := 0
	for s in w.ruins.all_sites():
		if s["fund"] != &"":
			if n == idx:
				return s
			n += 1
	return {}

## Nimmt das Fundstueck der Stelle auf; gibt den Fundtext (oder "") zurueck.
func loot(site: Dictionary) -> String:
	var relic: Vector3 = site["relic"]
	w.player.place_at(relic.x, relic.z)
	w.player.position.y = relic.y
	var got: StringName = w.pois.try_loot(w.player.position)
	return Funde.name_of(site["fund"]) + " gefunden" if got == site["id"] else ""

## Pixelprobe Bildmitte: hinter dem Band liegt fuer die Aufnahme ein schwarzes Rechteck auf Ebene 9 (unter dem Band, ueber HUD und Szene).
## Helle Pixel dort kann nur eine Ebene ab 10 erzeugen, also das Band (Spickzettel/Abstimmung sind zu). So rauscht die Szene nicht mit,
## auch wenn zwei Prozesse mit Software-Rendering nur ~1 Bild/s schaffen.
var _backdrop: CanvasLayer

func banner_px() -> int:
	if _backdrop == null:
		_backdrop = CanvasLayer.new()
		_backdrop.layer = 9
		var r := ColorRect.new()
		r.color = Color.BLACK
		r.position = Vector2(PROBE.position)
		r.size = Vector2(PROBE.size)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_backdrop.add_child(r)
		root.add_child(_backdrop)
	_backdrop.visible = true
	var img: Image = await shot()
	_backdrop.visible = false
	var n := 0
	for y in range(PROBE.position.y, PROBE.end.y, 2):
		for x in range(PROBE.position.x, PROBE.end.x, 2):
			var p := img.get_pixel(x, y)
			if minf(p.r, minf(p.g, p.b)) > 0.6:
				n += 1
	return n

## Die Band-Zeit laeuft von Hand (fb.set_process(false)): steht ein Hinweis an, wird er auf volle Deckkraft gestellt, damit die Probe ihn sicher sieht.
func show_now() -> void:
	var fb: FindsBanner = w.finds
	if fb.is_showing() and fb._t < FindsBanner.FADE_IN + 0.05:
		fb.advance(FindsBanner.FADE_IN + 0.05 - fb._t)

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
	print("INFO ", role, ": Einstellungsdatei ", ProjectSettings.globalize_path(PlayerSettings.path()), " existiert ", FileAccess.file_exists(PlayerSettings.path()))
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = cli
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w._hud_layer.visible = true
	w.finds.set_process(false)
	var online: bool = await wait_until(func(): return w.hub != null and w.hub.online and w.remote.figures.size() >= 1, 40.0)
	check("am Hub, der andere Client ist da", online, "Spieler sichtbar: %d" % (w.remote.figures.size() if w.remote else -1))
	check("Vorgabe: beide Haken an (eigene Datei)", PlayerSettings.get_bool("hud_hints") and PlayerSettings.get_bool("find_banner"), "")
	mark("ready")
	await wait_mark(("B" if role == "A" else "A") + "_ready")
	if role == "A":
		await run_a()
	else:
		await run_b()
	mark("done")
	await wait_mark(("B" if role == "A" else "A") + "_done", 120.0)
	print("ZUSAMMENFASSUNG ", role, " ", fails, " Fehler")
	quit(1 if fails > 0 else 0)

func run_a() -> void:
	var fb: FindsBanner = w.finds
	var site := fund_site(0)
	check("Fundstelle vorhanden", not site.is_empty(), str(site.get("id", "")))
	var hint_r := Rect2i(640, 6, 640, 36)   # HUD-Zeile oben rechts
	var hint_on: Image = await shot()
	var px0: int = await banner_px()
	var text := loot(site)
	show_now()
	var px: int = await banner_px()
	print("METRIC A_band_pixel vorher %d, mit Hinweis %d" % [px0, px])
	check("A findet '%s': Band erscheint bei A (Pixelprobe Mitte)" % text, text != "" and fb.log.has(text) and px > 300 and px0 < 20, "%d Pixel (vorher %d), log %s" % [px, px0, str(fb.log)])
	mark("looted")
	await wait_mark("B_watched", 60.0)
	# T157: A schaltet die Tasten-Hinweise ab
	PlayerSettings.set_bool("hud_hints", false)
	await frames(4)
	var hint_off: Image = await shot()
	var d := region_diff(hint_on, hint_off, hint_r)
	print("METRIC A_hud_zeile_unterschied %d" % d)
	check("A schaltet 'Tasten-Hinweise' ab: HUD-Zeile bei A weg (Pixelprobe oben rechts)", not w.ui._hint.visible and d > 150, "%d Pixel" % d)
	check("A: Datei sagt hud_hints false", FileAccess.get_file_as_string(PlayerSettings.path()).contains("\"hud_hints\": false"), "")
	mark("hints_off")
	await wait_mark("B_hints_seen", 60.0)
	save_render("110_koop_hinweise_A")

func run_b() -> void:
	var fb: FindsBanner = w.finds
	var site := fund_site(1)
	var mine := fund_site(0)
	# Ben steht 40 m neben As Ruine (A ist in Sicht), aber nicht an einer Fundstelle
	w.player.place_at(mine["pos"].x + 40.0, mine["pos"].z + 40.0)
	await frames(10)
	fb.log.clear()
	check("B: vor As Fund kein Band", not fb.is_showing(), "")
	await wait_mark("A_looted", 60.0)
	# sechs Proben nach As Fund; stuende bei B ein Hinweis an, wuerde er vor jeder Probe auf volle Deckkraft gestellt
	var worst := 0
	var samples := 0
	var showed := false
	var t0 := Time.get_ticks_msec()
	while samples < 6:
		show_now()
		showed = showed or fb.is_showing()
		worst = maxi(worst, await banner_px())
		samples += 1
		await create_timer(0.3).timeout
	print("METRIC B_band_pixel_max_nach_A_fund %d (%d Proben in %.1f s)" % [worst, samples, (Time.get_ticks_msec() - t0) / 1000.0])
	check("B sieht von As Fund KEIN Band (Warteschlange leer, Log leer)", not showed and fb.log.is_empty(), str(fb.log))
	check("B: Pixelprobe Bildmitte nach As Fund ohne Schrift", worst < 20, "%d helle Pixel max., %d Proben" % [worst, samples])
	# Gegenprobe: Bens eigener Fund zeigt bei Ben das Band
	var text := loot(site)
	show_now()
	var px: int = await banner_px()
	print("METRIC B_eigenes_band_pixel %d" % px)
	check("Gegenprobe: Bens eigener Fund '%s' zeigt bei B das Band" % text, text != "" and fb.log.has(text) and px > 300, "%d Pixel" % px)
	mark("watched")
	await wait_mark("A_hints_off", 60.0)
	await frames(10)
	var hint_r := Rect2i(640, 6, 640, 36)
	var with_hint: Image = await shot()   # Sichtbarkeit setzt game_ui je Bild aus Bens Einstellung
	var vis_b: bool = w.ui._hint.visible
	w.ui._hint.modulate.a = 0.0   # nur fuer die Vergleichsaufnahme: wie saehe es ohne Zeile aus
	var without: Image = await shot()
	w.ui._hint.modulate.a = 1.0
	var d := region_diff(with_hint, without, hint_r)
	print("METRIC B_hud_zeile_pixel %d" % d)
	check("A hat abgeschaltet, B sieht seine HUD-Zeile weiter (Pixelprobe oben rechts)", PlayerSettings.get_bool("hud_hints") and vis_b and d > 150, "%d Pixel, Einstellung %s" % [d, str(PlayerSettings.get_bool("hud_hints"))])
	check("B: eigene Datei unberuehrt (kein hud_hints false)", not FileAccess.get_file_as_string(PlayerSettings.path()).contains("\"hud_hints\": false"), "")
	mark("hints_seen")
	save_render("110_koop_hinweise_B")

func save_render(name: String) -> void:
	var img: Image = root.get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path("res://renders/%s.png" % name))
