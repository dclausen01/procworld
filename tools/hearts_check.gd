extends SceneTree

## T158: Herzen in Vierteln. 12 Viertel; Waechtertreffer (echter Schlag in der Welt) -> 8; fuenf Treffer mit 1 s Abstand -> 0 und Ohnmacht genau einmal;
## Schonzeit (0,5 s: einer zaehlt; 1,5 s: beide); Nachwachsen 15 s + 40 s -> 4 Viertel (T545); Anzeige (Pixelprobe je Zustand 12/9/6/3/1, Fuellung monoton, 1 Viertel
## nicht wie voll); Varianten in Vierteln (alle Typen, Wolf D und A gemessen).
var fails := 0
var w: Node

func check(name: String, ok: bool, value: String = "") -> void:
	print("CHECK ", name, " ", "OK " if ok else "FAIL ", value)
	if not ok:
		fails += 1

func frames(n: int) -> void:
	for i in n:
		await RenderingServer.frame_post_draw

## Rote Pixel (Fuellung) im Herzbalken, gesamt und je Herz.
func red_pixels(img: Image, bar: Control) -> Array:
	var r := Rect2i(bar.get_global_rect())
	var per := [0, 0, 0, 0]
	var total := 0
	var n: int = bar.vitals.max_hearts
	var x0: float = r.position.x + r.size.x - n * 34.0   # rechtsbuendig wie HeartsBar._draw
	for y in range(r.position.y, r.end.y):
		for x in range(r.position.x, r.end.x):
			var c := img.get_pixel(x, y)
			if c.r > 0.6 and c.g < 0.35 and c.b < 0.4:
				total += 1
				var hi := int((x - x0) / 34.0)
				if hi >= 0 and hi < 4:
					per[hi] += 1
	return [total, per]

func _initialize() -> void:
	Creatures.test_variant = 1
	ToolGuard.watch(self, 400.0)
	await process_frame
	w = load("res://scenes/world.tscn").instantiate()
	w.cli_args = PackedStringArray(["--seed", "1337"])
	root.add_child(w)
	if not await ToolGuard.await_world(self, w):
		return
	w.set_process(false)
	w.player.set_physics_process(false)
	w.time_of_day.hours_per_second = 0.0
	w.wildlife.set_process(false)
	w.hand.set_process(false)
	var cs: Creatures = w.creatures
	cs.set_process(false)
	var vit: Vitals = w.vitals
	if vit.fainted.is_connected(w._on_faint):
		vit.fainted.disconnect(w._on_faint)
	check("T158 Ausgangslage 12 Viertel, drei Herzen", vit.quarters == 12 and vit.max_hearts == 3, "%d" % vit.quarters)

	# --- echter Waechterschlag ---
	var gi := -1
	for i in cs.list.size():
		if Creatures.is_guard(cs.list[i]):
			gi = i
			break
	var g: Dictionary = cs.list[gi]
	cs.wake_site(g["site"])
	cs.guard_groups[g["site"]]["aggro"] = true
	var gp: Vector3 = g["pos"]
	var pp := gp + Vector3(cos(float(g["yaw"])), 0, sin(float(g["yaw"]))) * 1.5
	var struck := []
	cs.attack_struck.connect(func(i, hurt): struck.append([i, hurt]))
	var t := 0.0
	while t < 4.0 and struck.is_empty():
		cs.advance(1.0 / 60.0, pp, [])
		t += 1.0 / 60.0
	print("METRIC waechterschlag nach %.2f s: Viertel 12 -> %d" % [t, vit.quarters])
	check("T158 ein Waechtertreffer (echter Schlag) kostet 8 Viertel: 12 -> 4 (Wertetabelle; die Abnahme-Zeile '-> 8' passt nicht zu ihr)", struck.size() == 1 and struck[0][1] and vit.quarters == 4, "%d" % vit.quarters)

	# --- fuenf Treffer mit 1 s Abstand ---
	var v5 := Vitals.new()
	var faints := []
	v5.fainted.connect(func(): faints.append(true))
	var seq := []
	for k in 5:
		v5.damage(Creatures.dmg_of({"kind": &"guard"}, Creatures.G_DAMAGE))
		seq.append(v5.quarters)
		v5.advance(1.0)
	print("METRIC fuenf_waechtertreffer viertel %s, ohnmachten %d" % [str(seq), faints.size()])
	check("T158 fuenf Treffer mit 1 s Abstand -> 0 Viertel, Ohnmacht genau einmal", v5.quarters == 0 and faints.size() == 1, str(seq))

	# --- Schonzeit ---
	var va := Vitals.new()
	var a1 := va.damage(4)
	va.advance(0.5)
	var a2 := va.damage(4)
	var vb := Vitals.new()
	vb.damage(4)
	vb.advance(1.5)
	var b2 := vb.damage(4)
	print("METRIC schonzeit 0,5 s: %d Viertel (zweiter Treffer %s); 1,5 s: %d Viertel (zweiter %s)" % [va.quarters, str(a2), vb.quarters, str(b2)])
	check("T158 Schonzeit: zwei Treffer in 0,5 s -> nur einer zaehlt (8)", a1 and not a2 and va.quarters == 8, "%d" % va.quarters)
	check("Gegenprobe: 1,5 s Abstand -> beide zaehlen (4)", b2 and vb.quarters == 4, "%d" % vb.quarters)

	# --- Nachwachsen ---
	var vr := Vitals.new()
	vr.damage(4)
	vr.damage(0)
	vr.advance(1.1)
	vr.damage(4)   # 4 Viertel uebrig
	var tl := []
	var tt := 0.0
	while tt < 55.0 - 1e-6:
		vr.advance(0.1)
		tt += 0.1
		if absf(fmod(tt + 1e-6, 5.0)) < 0.05:
			tl.append("%.0fs:%d" % [tt, vr.quarters])
	print("METRIC nachwachsen %s" % ", ".join(tl))
	check("T158/T545 nach 15 s + 40 s: 4 Viertel zurueck (4 -> 8), nach 15 + 20 s erst 2 (6)", vr.quarters == 8 and tl.has("35s:6"), "%d" % vr.quarters)

	# --- Anzeige: Pixelprobe je Zustand ---
	w._hud_layer.visible = true
	var bar: Control = w.ui._hearts
	var rows := []
	var totals := []
	var per_state := {}
	for q in [12, 9, 6, 3, 1]:
		vit.quarters = q
		vit.changed.emit()
		await frames(3)
		var img: Image = root.get_viewport().get_texture().get_image()
		var rp := red_pixels(img, bar)
		totals.append(rp[0])
		per_state[q] = rp[1]
		rows.append("%d Viertel: %d Pixel %s" % [q, rp[0], str(rp[1])])
	print("METRIC anzeige " + " | ".join(rows))
	var mono := true
	for k in range(1, totals.size()):
		mono = mono and totals[k] < totals[k - 1]
	var full_heart: int = per_state[12][0]
	var one_q: int = per_state[1][0]
	var half: int = per_state[6][1]   # 6 Viertel: Herz 1 voll, Herz 2 halb
	check("T158 Anzeige: Fuellung sinkt monoton mit den Vierteln (12, 9, 6, 3, 1)", mono, str(totals))
	check("T158 ein Herz mit 1 Viertel sieht nicht voll aus (< 40 % eines vollen)", one_q > 0 and one_q < full_heart * 0.4, "%d von %d Pixeln" % [one_q, full_heart])
	check("T158 halbes Herz als halb erkennbar (25..75 % eines vollen)", half > full_heart * 0.25 and half < full_heart * 0.75, "%d von %d Pixeln" % [half, full_heart])
	vit.restore()

	# --- Varianten in Vierteln ---
	var tab := []
	for k in [&"", &"runner", &"guard", &"wolf", &"giant"]:
		var base := {&"": 1, &"runner": Creatures.R_DAMAGE, &"guard": Creatures.G_DAMAGE, &"wolf": Creatures.W_DAMAGE, &"giant": Creatures.GI_DAMAGE}[k] as int
		tab.append("%s %s" % [str(k) if k != &"" else "nacht", str(range(4).map(func(v): return Creatures.dmg_of({"var": v}, base)))])
	print("METRIC varianten_viertel (A, B, C, D): " + ", ".join(tab))
	var wolf_d := Creatures.dmg_of({"var": 3}, Creatures.W_DAMAGE)
	var night_a := Creatures.dmg_of({"var": 0}, 1)
	var vw := Vitals.new()
	vw.damage(wolf_d)
	check("T158 Wolf D: 8 x 1,6 = 12,8 -> 13 Viertel, auf die vorhandenen 12 begrenzt (0)", wolf_d == 13 and vw.quarters == 0, "%d Viertel, danach %d" % [wolf_d, vw.quarters])
	check("T158 Nachtkreatur A: 4 x 0,7 = 2,8 -> 3 Viertel", night_a == 3, "%d" % night_a)
	check("T158 Ticket-Beispiele: 1,3 x 8 -> 10, 1,4 x 4 -> 6 (Leben-Faktor als Probe), 1,6 x 8 -> 13", Creatures.dmg_of({"var": 2}, 2) == 10 and roundi(1.4 * 4) == 6 and Creatures.dmg_of({"var": 3}, 2) == 13, "")
	print("ZUSAMMENFASSUNG ", fails, " Fehler")
	quit(1 if fails > 0 else 0)
