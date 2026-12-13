extends SceneTree

## T240: Kompassband von Anfang an, Karte (M) weiterhin erst mit der Verwitterten Karte. Aufruf ueber tools/compass_map_check.sh.
## Teil "solo" (xvfb, Vulkan): frischer Stand ohne Fund - Bandpixel, Peilung N/O/S/W gegen die echte Kameraachse, rotes "N" im Bild
## an der richtigen Stelle, M ohne Fund (Hinweis, Karte zu), Aufnahme der Karte, M oeffnet. Teil "coop" (kopflos, echter Hub):
## Anna nimmt die Karte, Ben tritt ohne Fund bei - Band bei beiden, M bei Ben zu mit Hinweis, bei Anna offen.
var fails := 0
const BAND := Rect2i(430, 52, 420, 34)   ## Compass._fit bei 1280x720: x = (1280 - 420) / 2, y = 52

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

func key_m() -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_M
	ev.keycode = KEY_M
	ev.pressed = true
	Input.parse_input_event(ev)
	Input.flush_buffered_events()
	var up := ev.duplicate()
	up.pressed = false
	Input.parse_input_event(up)
	Input.flush_buffered_events()
	await process_frame
	await process_frame

func shot() -> Image:
	return root.get_viewport().get_texture().get_image()

## Pixel im Band, die sich zwischen zwei Bildern um mehr als 0,06 (Summe RGB) unterscheiden.
func band_diff(a: Image, b: Image) -> int:
	var n := 0
	for y in range(BAND.position.y, BAND.end.y):
		for x in range(BAND.position.x, BAND.end.x):
			var ca := a.get_pixel(x, y)
			var cb := b.get_pixel(x, y)
			if absf(ca.r - cb.r) + absf(ca.g - cb.g) + absf(ca.b - cb.b) > 0.06:
				n += 1
	return n

## x-Schwerpunkt der roten "N"-Schrift (Farbe 1.0/0.45/0.35) im Band; -1 wenn keine.
func red_n_x(img: Image) -> float:
	var sx := 0.0
	var n := 0
	for y in range(BAND.position.y, BAND.position.y + 20):
		for x in range(BAND.position.x, BAND.end.x):
			var c := img.get_pixel(x, y)
			if c.r > 0.75 and c.g > 0.25 and c.g < 0.55 and c.b > 0.18 and c.b < 0.45 and c.r - c.g > 0.35:
				sx += x
				n += 1
	return sx / n if n >= 6 else -1.0

## Kompassrichtung (0 = N = -z, 90 = O = +x) der echten Kamera-Blickachse.
func cam_heading(p: PlayerController) -> float:
	var f: Vector3 = -p.camera.global_transform.basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)

## Beschriftung, die dem Bandmittelpunkt am naechsten liegt, und ihr Abstand in Grad.
func center_label(yaw: float) -> Array:
	var best := ["", 999.0]
	for t in Compass.ticks(yaw):
		var dg: float = absf(float(t["x"])) * Compass.HALF_FOV
		if dg < best[1]:
			best = [t["label"], dg]
	return best

## Fundstelle der Verwitterten Karte (Aussichtsturm, data/funde.gd:12 poi tower).
func tower_relic(w) -> Vector3:
	for s in w.ruins.all_sites():
		if s.get("kind", &"") == &"tower" and s.has("relic"):
			return s["relic"]
	return Vector3.INF

func solo() -> void:
	var w = load("res://scenes/world.tscn").instantiate()
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	check("T415 ab dem ersten Bild nach dem Aufbau: Band UND Karte ohne Fund", w.compass.visible and w.has_map(), "visible %s, Fund %s" % [w.compass.visible, w.has_map()])
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.vegetation.grass_material.set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	w.finds.visible = false
	var p: PlayerController = w.player
	var sp: Vector2 = w.terrain.find_spawn()
	p.place_at(sp.x, sp.y)
	await frames(10)
	# Bandpixel: dasselbe Bild mit und ohne Band (Band nur ueber modulate ausgeblendet, die Spiellogik bestimmt visible)
	var with_band := shot()
	w.compass.modulate.a = 0.0
	await frames(2)
	var without := shot()
	w.compass.modulate.a = 1.0
	await frames(2)
	var with2 := shot()
	var px := band_diff(with_band, without)
	var noise := band_diff(with_band, with2)
	with_band.save_png("res://renders/t240_compass_fresh.png")
	print("METRIC t240 bandpixel %d (Rauschen gleicher Zustand %d), compass.visible %s" % [px, noise, w.compass.visible])
	check("T240 frischer Stand: Kompassband gezeichnet (>= 100 Pixel)", px >= 100, "%d Pixel" % px)
	check("T240 Messung trennscharf (Rauschen < 20 Pixel)", noise < 20, "%d" % noise)
	# Peilung: Blickrichtung setzen, echte Physik dreht die Kamera, Band und Kamera muessen dieselbe Richtung nennen
	var want := {0.0: "N", 90.0: "O", 180.0: "S", 270.0: "W", 359.4: "N", 44.0: "NO"}   # 359,4 und 44: Uebergang ueber 360 und knapp neben einer Marke
	for h in want:
		p.yaw = -deg_to_rad(h)
		await physics_frame
		await physics_frame
		await frames(3)
		var ch := cam_heading(p)
		var cl: Array = center_label(w.compass.yaw)
		var bear := Compass.bearing_deg(w.compass.yaw)
		var err: float = absf(fposmod(bear - ch + 180.0, 360.0) - 180.0)
		print("METRIC t240 blick %.1f: Kamera %.2f, Band %.2f, Mitte '%s' %.2f Grad daneben" % [h, ch, bear, cl[0], cl[1]])
		check("T240 Blick %.1f Grad: Mitte '%s' (+-1 Grad), Band = Kamera" % [h, want[h]], cl[0] == want[h] and cl[1] <= 1.0 and err <= 1.0, "Mitte '%s' %.2f, Abweichung Kamera %.2f" % [cl[0], cl[1], err])
		if h == 0.0 or h == 359.4:
			var nx := red_n_x(shot())
			var dpx := nx - (BAND.position.x + BAND.size.x * 0.5)
			print("METRIC t240 rotes N bei Blick %.1f: x %.1f (%.1f px = %.2f Grad von der Mitte)" % [h, nx, dpx, dpx / (BAND.size.x * 0.5) * Compass.HALF_FOV])
			check("T240 rotes N im Bild an der Bandmitte (Blick %.1f, +-1 Grad = 3 px)" % h, nx > 0.0 and absf(dpx / (BAND.size.x * 0.5) * Compass.HALF_FOV - (fposmod(-h + 180.0, 360.0) - 180.0)) <= 1.0 + 0.5, "x %.1f" % nx)
	# Grenzfall 45 Grad nach Westen gedreht: N muss im Bild rechts der Mitte stehen (Vorzeichen nicht aus der Formel ablesbar)
	p.yaw = deg_to_rad(45.0)
	await physics_frame
	await frames(3)
	var nx45 := red_n_x(shot())
	var d45 := nx45 - (BAND.position.x + BAND.size.x * 0.5)
	print("METRIC t240 Blick NW (315): rotes N bei %.1f px von der Mitte (Soll +135)" % d45)
	check("T240 Blick NW: N steht rechts (+135 px +-6)", nx45 > 0.0 and absf(d45 - 135.0) <= 6.0, "%.1f" % d45)
	# M ohne Fund
	w.ui._flash = ""
	await key_m()
	check("T415 M ohne Fund: Karte offen, kein Sperrhinweis", w.map_view.is_open and not ("Verwitterte Karte" in w.ui._flash) and w.compass.visible, "offen %s, Hinweis '%s'" % [w.map_view.is_open, w.ui._flash])
	await key_m()
	await frames(3)
	check("T415 ohne Fund Minikarte sichtbar", w.minimap != null and w.minimap.visible, "")
	# Aufnahme ueber den Spielweg (try_loot am Turm)
	var got: StringName = w.pois.try_loot(tower_relic(w))
	await frames(3)
	check("T240 Verwitterte Karte aufgenommen", w.has_map(), str(got))
	await key_m()
	await frames(3)
	var after := shot()
	check("T240 mit Fund: M oeffnet die Karte, Band weiter an", w.map_view.is_open and w.compass.visible, "offen %s, Band %s" % [w.map_view.is_open, w.compass.visible])
	await key_m()
	await frames(3)
	var after2 := shot()
	w.compass.modulate.a = 0.0
	await frames(2)
	var px2 := band_diff(after2, shot())
	w.compass.modulate.a = 1.0
	print("METRIC t240 bandpixel nach Fund (Karte wieder zu) %d" % px2)
	check("T240 Band nach Fund unveraendert sichtbar (>= 100 Pixel)", px2 >= 100 and not w.map_view.is_open, "%d" % px2)
	after.save_png("res://renders/t240_map_open.png")

var base_args: PackedStringArray

func join(who: String, pid: String) -> Node:
	var w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = base_args + PackedStringArray(["--join-name", who, "--join-pid", pid])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return null
	w.player.set_physics_process(false)
	return w

func coop() -> void:
	base_args = OS.get_cmdline_user_args()
	var a = await join("Anna", "aaaa1111")
	if a == null:
		return
	var got: StringName = a.pois.try_loot(tower_relic(a))
	var b = await join("Ben", "bbbb2222")
	if b == null:
		return
	await create_timer(1.0).timeout
	check("T240 Koop: beide am Hub", a.hub != null and b.hub != null and a.hub.online and b.hub.online, "")
	check("T415 Koop: Anna und Ben haben die Karte (ab Start)", a.has_map() and b.has_map(), "Anna %s (%s), Ben %s" % [a.has_map(), got, b.has_map()])
	check("T240 Koop: Band bei beiden sichtbar", a.compass.visible and b.compass.visible, "Anna %s, Ben %s" % [a.compass.visible, b.compass.visible])
	# M geht an alle Welten im Baum; Ben bekommt den Hinweis, Anna oeffnet
	b.ui._flash = ""
	await key_m()
	print("METRIC t240 koop nach M: Anna offen %s, Ben offen %s, Ben Hinweis '%s'" % [a.map_view.is_open, b.map_view.is_open, b.ui._flash])
	check("T415 Koop: Ben ohne Fund - M oeffnet die Karte, kein Sperrhinweis", b.map_view.is_open and not ("Verwitterte Karte" in b.ui._flash), "")
	check("T240 Koop: Anna mit Fund - M oeffnet die Karte", a.map_view.is_open, "")

func _initialize() -> void:
	ToolGuard.watch(self, 280.0)
	await process_frame
	if "--coop" in OS.get_cmdline_user_args():
		await coop()
	else:
		await solo()
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
