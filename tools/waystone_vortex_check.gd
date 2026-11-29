extends SceneTree

## T208: Wirbel am Heimstein deutlich sichtbar. Seed 1337, kleine Welt, Mittag. Stein bauen, Splitter, binden, 12 m weg, Sprung - Zeit von Hand (1/60 s).
## Bildfolge in der Spielerkamera (HUD aus) bei 0,3 / 0,7 / 1,2 / 1,4 s gegen ein Bezugsbild ohne Wirbel (gleiche Kamera, kurz vorher):
## Wirbelanteil = Pixel mit Farbabstand > 0,1; Gelaendefarben = Pixel, die dem Bezugsbild bis 0,1 gleichen (Rauschen: zwei Bezugsbilder gegeneinander). 0,4 s nach dem Sprung 0 % (Bild mit gegen
## ohne Wirbel-Ebene), 0,2 s danach noch sichtbar (Gegenprobe). Im Gepaeck/Menue: Wirbel-Ebene nicht sichtbar. Keine Dauerlast: nach dem zweiten
## Sprung gleiche Knotenzahl wie nach dem ersten, Ebene unsichtbar. Renders 156_wirbel_mitte (0,7 s), 157_wirbel_vor_dem_sprung (1,4 s).
var fails := 0
var w: Node
var ws: Waystone
var pl: PlayerController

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

func small(img: Image) -> Image:
	var s := img.duplicate() as Image
	s.resize(320, 180, Image.INTERPOLATE_NEAREST)
	return s

## [Wirbelanteil, Gelaendeanteil] gegen das Bezugsbild.
func compare(img: Image, ref: Image) -> Array:
	var a := small(img)
	var b := small(ref)
	var cov := 0
	var same := 0
	for y in 180:
		for x in 320:
			var p := a.get_pixel(x, y)
			var q := b.get_pixel(x, y)
			var d := absf(p.r - q.r) + absf(p.g - q.g) + absf(p.b - q.b)
			if d > 0.1:
				cov += 1
			if d <= 0.1:
				same += 1
	return [cov / 57600.0, same / 57600.0]

func flat(near: Vector2) -> Vector3:
	var f: HeightField = w.terrain
	var best := Vector3(near.x, f.height_at(near.x, near.y), near.y)
	var bs := 1e9
	for dx in range(-60, 61, 4):
		for dz in range(-60, 61, 4):
			var c := near + Vector2(dx, dz)
			if f.above_water_at(c.x, c.y) < 3.0:
				continue
			var h0 := f.height_at(c.x, c.y)
			var sp := 0.0
			for k in 8:
				sp = maxf(sp, absf(f.height_at(c.x + cos(k * 0.785) * 3.0, c.y + sin(k * 0.785) * 3.0) - h0))
			if sp < bs:
				bs = sp
				best = Vector3(c.x, h0, c.y)
	return best

func stand(p: Vector3, yaw: float) -> void:
	pl.position = p
	pl.velocity = Vector3.ZERO
	pl.yaw = yaw
	pl.rotation.y = yaw
	pl.pitch = -0.1
	pl.camera.rotation.x = pl.pitch
	for i in 3:
		pl.step(1.0 / 60.0, Vector2.ZERO, false, false)

func adv_to(t: float) -> void:
	while ws.whirl_t >= 0.0 and ws.whirl_t < t - 1e-4:
		ws.advance(1.0 / 60.0)

func count_nodes(n: Node) -> int:
	var c := 1
	for k in n.get_children():
		c += count_nodes(k)
	return c

func _initialize() -> void:
	ToolGuard.watch(self, 900.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	pl = w.player
	pl.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.set_hour(12.0)
	w.weather.force(&"clear")
	w.weather.clock_running = false
	w.creatures.set_process(false)
	w.finds.visible = false
	ws = w.waystone
	ws.set_process(false)
	w.pois.funde[&"zimmermannsplan"] = true
	var b: Builder = w.builder
	var inv: Inventory = w.inventory
	var site := flat(w.terrain.find_spawn())
	stand(site + Vector3(0, 0, 2.2), 0.0)
	inv.items = {&"stone": 20, &"shadow_tooth": 2, &"stone_shard": 1, &"fiber": 5, &"wood": 5, &"wolf_pelt": 1}
	var uid: int = b.place(&"waystone", site + Vector3(0, 0.1, 0), 0)
	ws.use_stone(uid)
	ws.use_stone(uid)
	check("Stein gebaut, Splitter, gebunden", uid > 0 and ws.has_shard() and ws.bindings.size() == 1, "")
	var away := flat(Vector2(site.x + 14.0, site.z + 14.0))
	stand(away, PI * 0.25)
	w._hud_layer.visible = false
	await frames(3)
	var ref := await shot()
	await frames(3)
	var noise: float = compare(await shot(), ref)[0]
	print("METRIC Rauschen zweier Bezugsbilder %.2f %%" % (noise * 100))
	check("Gegenprobe: zwei Bezugsbilder ohne Wirbel unterscheiden sich in <= 3 % der Pixel (Gras/Wasser bewegen sich)", noise <= 0.03, "%.2f %%" % (noise * 100))
	# --- Sprung 1 mit Bildfolge
	var r := ws.start_jump()
	var res := {}
	var imgs := {}
	for t in [0.3, 0.7, 1.2, 1.4]:
		adv_to(t)
		var img := await shot()
		imgs[t] = img
		res[t] = compare(img, ref)
	imgs[0.7].save_png(ProjectSettings.globalize_path("res://renders/156_wirbel_mitte.png"))
	imgs[1.4].save_png(ProjectSettings.globalize_path("res://renders/157_wirbel_vor_dem_sprung.png"))
	print("METRIC Sprung '%s': Wirbelanteil 0,3 s %.1f %% / 0,7 s %.1f %% / 1,2 s %.1f %% / 1,4 s %.1f %%; Gelaendefarben 1,4 s %.1f %% (0,3 s %.1f %%)" % [r, res[0.3][0] * 100, res[0.7][0] * 100, res[1.2][0] * 100, res[1.4][0] * 100, res[1.4][1] * 100, res[0.3][1] * 100])
	check("0,3 s zart: Wirbel <= 25 %, Umgebung klar sichtbar (Gelaende >= 60 %)", res[0.3][0] <= 0.25 and res[0.3][1] >= 0.60, "%.1f %%" % (res[0.3][0] * 100))
	check("0,7 s anziehend: Wirbel 40-70 %", res[0.7][0] >= 0.40 and res[0.7][0] <= 0.70, "%.1f %%" % (res[0.7][0] * 100))
	check("1,2 s und 1,4 s: Wirbel >= 95 %", res[1.2][0] >= 0.95 and res[1.4][0] >= 0.95, "%.1f / %.1f %%" % [res[1.2][0] * 100, res[1.4][0] * 100])
	check("1,4 s: Gelaendefarben <= 5 %", res[1.4][1] <= 0.05, "%.1f %%" % (res[1.4][1] * 100))
	# --- Gepaeck/Menue offen: Ebene nicht sichtbar
	var veil: CanvasLayer = ws._veil_layer
	w.ui.open_panel()
	ws.advance(0.0)
	var vis_menu := veil.visible
	w.ui.close_panel()
	ws.advance(0.0)
	var vis_back := veil.visible
	check("Im Gepaeck nicht sichtbar, danach wieder", not vis_menu and vis_back, "%s / %s" % [str(vis_menu), str(vis_back)])
	# --- Ankunft, Ausblenden
	adv_to(9.0)
	var arrived := ws.whirl_t < 0.0 and ws.fade_t >= 0.0
	for i in 12:
		ws.advance(1.0 / 60.0)
	var mid_on := await shot()
	veil.visible = false
	var mid_off := await shot()
	veil.visible = true
	var mid_d: float = compare(mid_on, mid_off)[0]
	for i in 12:
		ws.advance(1.0 / 60.0)
	var end_on := await shot()
	var vis_end := veil.visible
	veil.visible = false
	var end_off := await shot()
	var end_d: float = compare(end_on, end_off)[0]
	print("METRIC Ankunft %s; 0,2 s danach Wirbel %.1f %% (Gegenprobe); 0,4 s danach %.2f %%, Ebene sichtbar %s" % [str(arrived), mid_d * 100, end_d * 100, str(vis_end)])
	check("Ausblenden in 0,4 s: 0,4 s nach dem Sprung Ebene aus (Abweichung nur Rauschen), 0,2 s danach noch sichtbar", arrived and not vis_end and end_d <= maxf(noise, 0.001) and mid_d > 0.05, "%.2f / %.1f %%" % [end_d * 100, mid_d * 100])
	# --- keine Dauerlast: zweiter Sprung, gleiche Knotenzahl
	var n1 := count_nodes(w)
	var calls_idle := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	ws.cooldown = 0.0
	stand(away, PI * 0.25)
	ws.start_jump()
	adv_to(1.0)
	await shot()
	var calls_whirl := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	adv_to(9.0)
	for i in 30:
		ws.advance(1.0 / 60.0)
	await shot()
	var calls_after := RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	var n2 := count_nodes(w)
	print("METRIC Knoten nach Sprung 1 %d, nach Sprung 2 %d; Zeichenaufrufe ruhig %d, im Wirbel %d, danach %d; Ebene sichtbar %s" % [n1, n2, calls_idle, calls_whirl, calls_after, str(veil.visible)])
	check("Keine Dauerlast: Knotenzahl gleich, Ebene unsichtbar, Zeichenaufrufe danach wie vorher", n1 == n2 and not veil.visible and calls_after == calls_idle, "%d / %d" % [n1, n2])
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
