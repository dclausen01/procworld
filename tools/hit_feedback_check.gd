extends SceneTree

## T183: Treffer-Rueckmeldung (Seed 1337, kleine Welt, ein Prozess; den Koop mit zwei Clients prueft hit_feedback_coop_check.sh).
## Treffer ueber den echten Einstieg des Clients: Creatures.on_hub_damage (die Hub-Meldung cdamage; lokal laeuft dieselbe Abfrage
## "nicht geblockt und Vitals.damage"). Zeit des Rueckmeldungs-Knotens von Hand (feste Schritte), Szene eingefroren.
## Bild vor / waehrend / 200 ms nach dem Treffer: Anteil rotverschobener Pixel (R - G steigt um > 0,05) >= 15 % waehrend, 0 % danach.
## Kamera je Schritt (1/60 s): groesster Ausschlag 0,04-0,08 m, nach 0,30 s 0,000 m, Blickrichtung unveraendert (<= 0,5 Grad).
## Geblockt (Schild oben, Gegner vorn): 0 % Rot, 0,000 m. Modals: Treffer bei offenem Spickzettel (F1) - Schleier geht trotzdem aus, keine Fehler;
## Baumodus betreten: kein Wackler. Bildzeit: Schleier sichtbar gegen unsichtbar (10 Schleier uebereinander, je Schleier ein Zehntel) < 1 %.
## Render 135_treffer (Bild waehrend des Schleiers).
var fails := 0
var w: Node
var hf: HitFeedback
var cam: Camera3D

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await process_frame

func shot() -> Image:
	for i in 2:
		await RenderingServer.frame_post_draw
	return root.get_viewport().get_texture().get_image()

## Anteil der Pixel, deren Rotueberhang (R - G) gegenueber `base` um mehr als 0,05 gestiegen ist.
func red_share(img: Image, base: Image) -> float:
	var n := 0
	var tot := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var a := img.get_pixel(x, y)
			var b := base.get_pixel(x, y)
			tot += 1
			if (a.r - a.g) - (b.r - b.g) > 0.05:
				n += 1
	return float(n) / tot

## Gegner i vorn (1,5 m in Blickrichtung) und ein Treffer ueber die Hub-Meldung; Schild oben/unten.
func strike(i: int, shield: bool) -> void:
	var cr: Creatures = w.creatures
	var pl: PlayerController = w.player
	var fwd := Vector3(-sin(pl.yaw), 0, -cos(pl.yaw))
	cr.list[i]["pos"] = pl.global_position + fwd * 1.5
	cr.shield_up = shield
	cr.player_yaw = pl.yaw
	w.vitals.invuln = 0.0
	cr.on_hub_damage(i, pl.global_position)

func cam_offset() -> Vector2:
	return Vector2(cam.h_offset, cam.v_offset)

func _initialize() -> void:
	ToolGuard.watch(self, 600.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337", "--world", "klein"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.time_of_day.hour = 12.0
	w.weather.force(&"clear")
	w.weather.clock_running = false
	for m in [w.vegetation.grass_material, w.vegetation.tree_material]:
		(m as ShaderMaterial).set_shader_parameter("time_override", 0.0)
	w._set_water("time_override", 0.0)
	for n in [w.ponies, w.wildlife]:
		n.process_mode = Node.PROCESS_MODE_DISABLED
	w.creatures.set_process(false)   # Gegner stehen; Treffer kommen nur ueber on_hub_damage
	hf = w.hit_fb
	cam = w.player.camera
	hf.set_process(false)   # Zeit von Hand
	var ci := -1
	for i in w.creatures.list.size():
		if not Creatures.is_giant(w.creatures.list[i]):
			ci = i
			break
	check("Rueckmeldungs-Knoten vorhanden, Gegner fuer den Treffer", hf != null and ci >= 0, "Gegner %d" % ci)
	await frames(4)
	var before := await shot()
	var basis0 := cam.global_transform.basis
	# --- Treffer (nicht geblockt)
	var t0: int = hf.triggers
	strike(ci, false)
	var during := await shot()
	var counted: bool = hf.triggers == t0 + 1
	var r_during := red_share(during, before)
	during.save_png(ProjectSettings.globalize_path("res://renders/135_treffer.png"))
	# Wackler: feste Schritte 1/60 s bis 0,30 s
	var peak := 0.0
	var samples := []
	var tt := 0.0
	while tt < 0.30 - 1e-6:
		hf.advance(1.0 / 60.0)
		tt += 1.0 / 60.0
		var o := cam_offset()
		peak = maxf(peak, o.length())
		samples.append(snappedf(o.length(), 0.001))
	var rest := cam_offset().length()
	var ang := rad_to_deg(basis0.get_rotation_quaternion().angle_to(cam.global_transform.basis.get_rotation_quaternion()))
	var after := await shot()   # 0,30 s nach dem Treffer (Schleier nach 80 ms aus)
	var r_after := red_share(after, before)
	print("METRIC treffer: gezaehlt %s; rot waehrend %.1f %%, nach 300 ms %.2f %%; Wackler je 1/60 s %s m, groesster Ausschlag %.3f m, nach 0,30 s %.4f m, Blickwinkel %.3f Grad" % [str(counted), r_during * 100.0, r_after * 100.0, str(samples), peak, rest, ang])
	check("Waehrend des Treffers mindestens 15 % der Bildflaeche rotverschoben", counted and r_during >= 0.15, "%.1f %%" % (r_during * 100.0))
	check("Nach 200 ms 0 % Rot", r_after == 0.0, "%.2f %%" % (r_after * 100.0))
	check("Wackler: groesster Ausschlag 0,04-0,08 m", peak >= 0.04 and peak <= 0.08, "%.3f m" % peak)
	check("Nach 0,30 s 0,000 m Abweichung, Blickwinkel unveraendert (<= 0,5 Grad)", rest == 0.0 and ang <= 0.5, "%.4f m, %.3f Grad" % [rest, ang])
	# Schleier-Dauer in Zeit: sichtbar bis 50 ms voll, bis 80 ms aus
	strike(ci, false)
	var vis := []
	for k in 6:
		vis.append("%d ms: %s %.2f" % [k * 20, "an" if hf.veil.visible else "aus", hf.veil.color.a if hf.veil.visible else 0.0])
		await RenderingServer.frame_post_draw
		hf.advance(0.02)
	hf.advance(1.0)
	print("METRIC schleier je 20 ms (nach dem ersten gezeichneten Bild): %s" % ", ".join(vis))
	# --- geblockt: Schild oben, Gegner vorn (Herzen vorher auffuellen: die HUD-Herzen sind rot und sollen sich zwischen den Bildern nicht aendern)
	w.vitals.restore()
	await frames(2)
	var base2 := await shot()
	var tb: int = hf.triggers
	var q0: int = w.vitals.quarters
	strike(ci, true)
	var blk := await shot()
	var peak_b := 0.0
	for k in 18:
		hf.advance(1.0 / 60.0)
		peak_b = maxf(peak_b, cam_offset().length())
	var r_blk := red_share(blk, base2)
	print("METRIC geblockt: Herzen-Viertel %d -> %d, Rueckmeldungen %d, rot %.2f %%, Ausschlag %.3f m" % [q0, w.vitals.quarters, hf.triggers - tb, r_blk * 100.0, peak_b])
	check("Geblockter Treffer: 0 % Rot, Ausschlag 0,000 m", hf.triggers == tb and r_blk == 0.0 and peak_b == 0.0 and w.vitals.quarters == q0, "%.2f %%, %.3f m" % [r_blk * 100.0, peak_b])
	# --- Modal: Treffer bei offenem Spickzettel (F1), danach ist alles wieder ruhig
	w.cheat.toggle()
	await frames(3)
	hf.set_process(true)
	strike(ci, false)
	for k in 8:
		await RenderingServer.frame_post_draw
	var calm_modal: bool = not hf.veil.visible and cam_offset() == Vector2.ZERO
	w.cheat.toggle()
	await frames(2)
	# Baumodus betreten: kein Wackler
	var tbuild: int = hf.triggers
	w.builder.toggle_build()
	var pk := 0.0
	for k in 6:
		await process_frame
		pk = maxf(pk, cam_offset().length())
	w.builder.toggle_build()
	print("METRIC modal: Schleier nach dem Treffer bei offenem Spickzettel aus %s; Baumodus: Rueckmeldungen %d, Ausschlag %.3f m" % [str(calm_modal), hf.triggers - tbuild, pk])
	check("Ueberlebt den Spickzettel (Schleier geht aus, Kamera ruhig); kein Wackler beim Baumodus", calm_modal and hf.triggers == tbuild and pk == 0.0, "")
	hf.set_process(false)
	# --- Bildzeit: Schleier sichtbar gegen unsichtbar, 10 Schleier uebereinander (Verstaerker)
	var extra: Array[ColorRect] = []
	for k in 9:
		var v := hf.veil.duplicate() as ColorRect
		hf.add_child(v)
		extra.append(v)
	var vp := root.get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(vp, true)
	var d_on := []
	var d_noise := []
	for cyc in 40:
		var v3 := []
		for kind in [0, 1, 2]:
			hf.veil.visible = kind == 0
			hf.veil.color.a = HitFeedback.VEIL_ALPHA
			for e in extra:
				e.visible = kind == 0
			await RenderingServer.frame_post_draw
			await RenderingServer.frame_post_draw
			v3.append(RenderingServer.viewport_get_measured_render_time_cpu(vp) + RenderingServer.viewport_get_measured_render_time_gpu(vp))
		var ref: float = (v3[1] + v3[2]) * 0.5
		d_on.append((v3[0] - ref) / ref)
		d_noise.append((v3[2] - v3[1]) / ref)
	RenderingServer.viewport_set_measure_render_time(vp, false)
	hf.veil.visible = false
	for e in extra:
		e.queue_free()
	d_on.sort()
	d_noise.sort()
	var d10: float = d_on[d_on.size() / 2]
	print("METRIC bildzeit (40 Zyklen an/aus/aus, Median der Paardifferenzen): 10 Schleier %+.2f %% -> je Schleier %+.3f %%; Gegenprobe aus/aus %+.2f %%" % [d10 * 100.0, d10 / 10.0 * 100.0, float(d_noise[d_noise.size() / 2]) * 100.0])
	check("Bildzeit-Delta < 1 % (je Schleier)", absf(d10 / 10.0) < 0.01, "%.3f %%" % (absf(d10 / 10.0) * 100.0))
	print("INFO Render renders/135_treffer.png (Bild waehrend des Schleiers)")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
